(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_NOT_FOUND (err u101))
(define-constant ERR_EXPIRED (err u102))
(define-constant ERR_INVALID_CONSENT_TYPE (err u103))
(define-constant ERR_ALREADY_EXISTS (err u104))
(define-constant ERR_INVALID_DURATION (err u105))
(define-constant ERR_NOT_EMERGENCY_PROVIDER (err u106))
(define-constant ERR_INVALID_EMERGENCY_REASON (err u107))
(define-constant ERR_EMERGENCY_EXPIRED (err u108))

(define-constant CONSENT_TYPE_GENERAL u1)
(define-constant CONSENT_TYPE_EMERGENCY u2)
(define-constant CONSENT_TYPE_RESEARCH u3)
(define-constant CONSENT_TYPE_SPECIALIST u4)
(define-constant CONSENT_TYPE_MENTAL_HEALTH u5)

(define-map consents
  {patient: principal, provider: principal, consent-type: uint}
  {
    granted-at: uint,
    expires-at: uint,
    is-active: bool,
    granted-by: principal
  }
)

(define-map consent-history
  {patient: principal, provider: principal, consent-type: uint, timestamp: uint}
  {
    action: (string-ascii 10),
    granted-by: principal,
    expires-at: uint
  }
)

(define-map patient-consents
  principal
  {total-consents: uint, active-consents: uint}
)

(define-map provider-consents
  principal
  {total-consents: uint, active-consents: uint}
)

(define-map authorized-providers
  principal
  {is-authorized: bool, authorized-by: principal, authorized-at: uint}
)

(define-map emergency-providers
  principal
  {is-emergency-authorized: bool, authorized-by: principal, authorized-at: uint}
)

(define-map emergency-accesses
  {patient: principal, provider: principal, timestamp: uint}
  {
    reason: (string-ascii 50),
    expires-at: uint,
    accessed-at: uint,
    is-valid: bool
  }
)

(define-data-var consent-counter uint u0)
(define-data-var emergency-counter uint u0)

(define-private (is-valid-consent-type (consent-type uint))
  (or 
    (is-eq consent-type CONSENT_TYPE_GENERAL)
    (or 
      (is-eq consent-type CONSENT_TYPE_EMERGENCY)
      (or 
        (is-eq consent-type CONSENT_TYPE_RESEARCH)
        (or 
          (is-eq consent-type CONSENT_TYPE_SPECIALIST)
          (is-eq consent-type CONSENT_TYPE_MENTAL_HEALTH)
        )
      )
    )
  )
)

(define-private (update-patient-consent-count (patient principal) (increment bool))
  (let ((current-data (default-to {total-consents: u0, active-consents: u0} 
                                 (map-get? patient-consents patient))))
    (if increment
      (map-set patient-consents patient {
        total-consents: (+ (get total-consents current-data) u1),
        active-consents: (+ (get active-consents current-data) u1)
      })
      (map-set patient-consents patient {
        total-consents: (get total-consents current-data),
        active-consents: (- (get active-consents current-data) u1)
      })
    )
  )
)

(define-private (update-provider-consent-count (provider principal) (increment bool))
  (let ((current-data (default-to {total-consents: u0, active-consents: u0} 
                                 (map-get? provider-consents provider))))
    (if increment
      (map-set provider-consents provider {
        total-consents: (+ (get total-consents current-data) u1),
        active-consents: (+ (get active-consents current-data) u1)
      })
      (map-set provider-consents provider {
        total-consents: (get total-consents current-data),
        active-consents: (- (get active-consents current-data) u1)
      })
    )
  )
)

(define-private (record-consent-history (patient principal) (provider principal) (consent-type uint) (action (string-ascii 10)) (expires-at uint))
  (let ((timestamp (+ (var-get consent-counter) u1)))
    (var-set consent-counter timestamp)
    (map-set consent-history 
      {patient: patient, provider: provider, consent-type: consent-type, timestamp: timestamp}
      {action: action, granted-by: tx-sender, expires-at: expires-at}
    )
  )
)

(define-public (authorize-provider (provider principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (map-set authorized-providers provider {
      is-authorized: true,
      authorized-by: tx-sender,
      authorized-at: stacks-block-height
    })
    (ok true)
  )
)

(define-public (revoke-provider-authorization (provider principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (map-delete authorized-providers provider)
    (ok true)
  )
)

(define-public (authorize-emergency-provider (provider principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (map-set emergency-providers provider {
      is-emergency-authorized: true,
      authorized-by: tx-sender,
      authorized-at: stacks-block-height
    })
    (ok true)
  )
)

(define-public (revoke-emergency-provider-authorization (provider principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (map-delete emergency-providers provider)
    (ok true)
  )
)

(define-public (emergency-access (patient principal) (reason (string-ascii 50)))
  (let (
    (timestamp (+ (var-get emergency-counter) u1))
    (expires-at (+ stacks-block-height u144))
    (provider-data (map-get? emergency-providers tx-sender))
  )
    (asserts! (is-some provider-data) ERR_NOT_EMERGENCY_PROVIDER)
    (asserts! (get is-emergency-authorized (unwrap-panic provider-data)) ERR_NOT_EMERGENCY_PROVIDER)
    (asserts! (> (len reason) u0) ERR_INVALID_EMERGENCY_REASON)
    
    (var-set emergency-counter timestamp)
    (map-set emergency-accesses 
      {patient: patient, provider: tx-sender, timestamp: timestamp}
      {
        reason: reason,
        expires-at: expires-at,
        accessed-at: stacks-block-height,
        is-valid: true
      }
    )
    
    (ok timestamp)
  )
)

(define-public (grant-consent (patient principal) (provider principal) (consent-type uint) (duration-blocks uint))
  (let ((consent-key {patient: patient, provider: provider, consent-type: consent-type})
        (expires-at (+ stacks-block-height duration-blocks)))
    (asserts! (is-eq tx-sender patient) ERR_UNAUTHORIZED)
    (asserts! (is-valid-consent-type consent-type) ERR_INVALID_CONSENT_TYPE)
    (asserts! (> duration-blocks u0) ERR_INVALID_DURATION)
    (asserts! (is-none (map-get? consents consent-key)) ERR_ALREADY_EXISTS)
    
    (map-set consents consent-key {
      granted-at: stacks-block-height,
      expires-at: expires-at,
      is-active: true,
      granted-by: tx-sender
    })
    
    (update-patient-consent-count patient true)
    (update-provider-consent-count provider true)
    (record-consent-history patient provider consent-type "GRANTED" expires-at)
    
    (ok true)
  )
)

(define-public (revoke-consent (patient principal) (provider principal) (consent-type uint))
  (let ((consent-key {patient: patient, provider: provider, consent-type: consent-type}))
    (asserts! (is-eq tx-sender patient) ERR_UNAUTHORIZED)
    (asserts! (is-some (map-get? consents consent-key)) ERR_NOT_FOUND)
    
    (map-delete consents consent-key)
    (update-patient-consent-count patient false)
    (update-provider-consent-count provider false)
    (record-consent-history patient provider consent-type "REVOKED" u0)
    
    (ok true)
  )
)

(define-public (extend-consent (patient principal) (provider principal) (consent-type uint) (additional-blocks uint))
  (let ((consent-key {patient: patient, provider: provider, consent-type: consent-type}))
    (asserts! (is-eq tx-sender patient) ERR_UNAUTHORIZED)
    (asserts! (> additional-blocks u0) ERR_INVALID_DURATION)
    
    (match (map-get? consents consent-key)
      consent-data (let ((new-expires-at (+ (get expires-at consent-data) additional-blocks)))
        (map-set consents consent-key (merge consent-data {expires-at: new-expires-at}))
        (record-consent-history patient provider consent-type "EXTENDED" new-expires-at)
        (ok true)
      )
      ERR_NOT_FOUND
    )
  )
)

(define-read-only (check-consent (patient principal) (provider principal) (consent-type uint))
  (let ((consent-key {patient: patient, provider: provider, consent-type: consent-type}))
    (match (map-get? consents consent-key)
      consent-data (ok (and 
        (get is-active consent-data)
        (> (get expires-at consent-data) stacks-block-height)
      ))
      (ok false)
    )
  )
)

(define-read-only (check-emergency-access (patient principal) (provider principal) (timestamp uint))
  (let ((access-key {patient: patient, provider: provider, timestamp: timestamp}))
    (match (map-get? emergency-accesses access-key)
      access-data (ok (and 
        (get is-valid access-data)
        (> (get expires-at access-data) stacks-block-height)
      ))
      (ok false)
    )
  )
)

(define-read-only (get-consent-details (patient principal) (provider principal) (consent-type uint))
  (let ((consent-key {patient: patient, provider: provider, consent-type: consent-type}))
    (map-get? consents consent-key)
  )
)

(define-read-only (get-patient-consent-summary (patient principal))
  (map-get? patient-consents patient)
)

(define-read-only (get-provider-consent-summary (provider principal))
  (map-get? provider-consents provider)
)

(define-read-only (is-provider-authorized (provider principal))
  (let (
    (provider-data (default-to {is-authorized: false, authorized-by: CONTRACT_OWNER, authorized-at: u0}
                               (map-get? authorized-providers provider)))
  )
    (ok (get is-authorized provider-data))
  )
)

(define-read-only (is-emergency-provider-authorized (provider principal))
  (let (
    (provider-data (default-to {is-emergency-authorized: false, authorized-by: CONTRACT_OWNER, authorized-at: u0}
                               (map-get? emergency-providers provider)))
  )
    (ok (get is-emergency-authorized provider-data))
  )
)

(define-read-only (get-emergency-access-details (patient principal) (provider principal) (timestamp uint))
  (let ((access-key {patient: patient, provider: provider, timestamp: timestamp}))
    (map-get? emergency-accesses access-key)
  )
)

(define-read-only (get-consent-history (patient principal) (provider principal) (consent-type uint) (timestamp uint))
  (map-get? consent-history {patient: patient, provider: provider, consent-type: consent-type, timestamp: timestamp})
)

(define-read-only (get-consent-types)
  (ok {
    general: CONSENT_TYPE_GENERAL,
    emergency: CONSENT_TYPE_EMERGENCY,
    research: CONSENT_TYPE_RESEARCH,
    specialist: CONSENT_TYPE_SPECIALIST,
    mental-health: CONSENT_TYPE_MENTAL_HEALTH
  })
)

(define-read-only (get-contract-info)
  (ok {
    owner: CONTRACT_OWNER,
    total-consents: (var-get consent-counter),
    total-emergency-accesses: (var-get emergency-counter)
  })
)
