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
(define-constant ERR_NOT_DELEGATE (err u109))
(define-constant ERR_DELEGATE_EXISTS (err u110))
(define-constant ERR_SELF_DELEGATION (err u111))
(define-constant ERR_REQUEST_EXISTS (err u112))
(define-constant ERR_REQUEST_NOT_FOUND (err u113))
(define-constant ERR_REQUEST_NOT_PENDING (err u114))
(define-constant ERR_PROVIDER_NOT_AUTHORIZED (err u115))
(define-constant ERR_CONSENT_ALREADY_PAUSED (err u116))
(define-constant ERR_CONSENT_NOT_PAUSED (err u117))

(define-constant REQUEST_STATUS_PENDING "PENDING")
(define-constant REQUEST_STATUS_APPROVED "APPROVED")
(define-constant REQUEST_STATUS_REJECTED "REJECTED")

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

(define-map delegates
  {patient: principal, delegate: principal}
  {
    is-active: bool,
    delegated-at: uint,
    delegated-by: principal
  }
)

(define-map delegate-actions
  {patient: principal, delegate: principal, timestamp: uint}
  {
    action: (string-ascii 15),
    provider: principal,
    consent-type: uint,
    performed-at: uint
  }
)

(define-map consent-requests
  {patient: principal, provider: principal, consent-type: uint}
  {
    status: (string-ascii 10),
    requested-at: uint,
    expires-at: uint,
    requested-by: principal
  }
)

(define-map consent-proofs
  {patient: principal, provider: principal, consent-type: uint}
  {
    doc-hash: (buff 32),
    added-at: uint,
    added-by: principal
  }
)

(define-data-var consent-counter uint u0)
(define-data-var emergency-counter uint u0)
(define-data-var delegate-action-counter uint u0)
(define-data-var request-counter uint u0)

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

(define-private (is-authorized-for-patient (patient principal) (caller principal))
  (or 
    (is-eq caller patient)
    (is-delegate-active patient caller)
  )
)

(define-private (is-delegate-active (patient principal) (delegate principal))
  (let ((delegate-data (map-get? delegates {patient: patient, delegate: delegate})))
    (match delegate-data
      data (get is-active data)
      false
    )
  )
)

(define-private (record-delegate-action (patient principal) (action (string-ascii 15)) (provider principal) (consent-type uint))
  (let ((timestamp (+ (var-get delegate-action-counter) u1)))
    (var-set delegate-action-counter timestamp)
    (map-set delegate-actions
      {patient: patient, delegate: tx-sender, timestamp: timestamp}
      {
        action: action,
        provider: provider,
        consent-type: consent-type,
        performed-at: stacks-block-height
      }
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

(define-public (designate-delegate (delegate principal))
  (let ((delegate-key {patient: tx-sender, delegate: delegate}))
    (asserts! (not (is-eq tx-sender delegate)) ERR_SELF_DELEGATION)
    (asserts! (is-none (map-get? delegates delegate-key)) ERR_DELEGATE_EXISTS)
    
    (map-set delegates delegate-key {
      is-active: true,
      delegated-at: stacks-block-height,
      delegated-by: tx-sender
    })
    
    (ok true)
  )
)

(define-public (revoke-delegate (delegate principal))
  (let ((delegate-key {patient: tx-sender, delegate: delegate}))
    (asserts! (is-some (map-get? delegates delegate-key)) ERR_NOT_FOUND)
    
    (map-delete delegates delegate-key)
    (ok true)
  )
)

(define-public (request-consent (patient principal) (consent-type uint) (duration-blocks uint))
  (let (
    (provider tx-sender)
    (consent-key {patient: patient, provider: provider, consent-type: consent-type})
    (expires-at (+ stacks-block-height duration-blocks))
    (provider-data (map-get? authorized-providers provider))
  )
    (asserts! (is-some provider-data) ERR_PROVIDER_NOT_AUTHORIZED)
    (asserts! (get is-authorized (unwrap-panic provider-data)) ERR_PROVIDER_NOT_AUTHORIZED)
    (asserts! (is-valid-consent-type consent-type) ERR_INVALID_CONSENT_TYPE)
    (asserts! (> duration-blocks u0) ERR_INVALID_DURATION)
    (asserts! (is-none (map-get? consent-requests consent-key)) ERR_REQUEST_EXISTS)
    
    (map-set consent-requests consent-key {
      status: REQUEST_STATUS_PENDING,
      requested-at: stacks-block-height,
      expires-at: expires-at,
      requested-by: provider
    })
    (var-set request-counter (+ (var-get request-counter) u1))
    (ok true)
  )
)

(define-public (approve-consent-request (patient principal) (provider principal) (consent-type uint) (duration-blocks uint))
  (let ((consent-key {patient: patient, provider: provider, consent-type: consent-type}))
    (asserts! (is-eq tx-sender patient) ERR_UNAUTHORIZED)
    (match (map-get? consent-requests consent-key)
      req-data (begin
        (asserts! (is-eq (get status req-data) REQUEST_STATUS_PENDING) ERR_REQUEST_NOT_PENDING)
        (asserts! (> (get expires-at req-data) stacks-block-height) ERR_EXPIRED)
        (begin
          (try! (grant-consent patient provider consent-type duration-blocks))
          (map-set consent-requests consent-key (merge req-data {status: REQUEST_STATUS_APPROVED}))
          (ok true)
        )
      )
      ERR_REQUEST_NOT_FOUND
    )
  )
)

(define-public (reject-consent-request (patient principal) (provider principal) (consent-type uint))
  (let ((consent-key {patient: patient, provider: provider, consent-type: consent-type}))
    (asserts! (is-eq tx-sender patient) ERR_UNAUTHORIZED)
    (match (map-get? consent-requests consent-key)
      req-data (begin
        (asserts! (is-eq (get status req-data) REQUEST_STATUS_PENDING) ERR_REQUEST_NOT_PENDING)
        (map-set consent-requests consent-key (merge req-data {status: REQUEST_STATUS_REJECTED}))
        (ok true)
      )
      ERR_REQUEST_NOT_FOUND
    )
  )
)

(define-read-only (get-consent-request-details (patient principal) (provider principal) (consent-type uint))
  (let ((consent-key {patient: patient, provider: provider, consent-type: consent-type}))
    (map-get? consent-requests consent-key)
  )
)

(define-public (delegate-grant-consent (patient principal) (provider principal) (consent-type uint) (duration-blocks uint))
  (let ((consent-key {patient: patient, provider: provider, consent-type: consent-type})
        (expires-at (+ stacks-block-height duration-blocks)))
    (asserts! (is-delegate-active patient tx-sender) ERR_NOT_DELEGATE)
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
    (record-delegate-action patient "GRANT" provider consent-type)
    
    (ok true)
  )
)

(define-public (delegate-revoke-consent (patient principal) (provider principal) (consent-type uint))
  (let ((consent-key {patient: patient, provider: provider, consent-type: consent-type}))
    (asserts! (is-delegate-active patient tx-sender) ERR_NOT_DELEGATE)
    (asserts! (is-some (map-get? consents consent-key)) ERR_NOT_FOUND)
    
    (map-delete consents consent-key)
    (update-patient-consent-count patient false)
    (update-provider-consent-count provider false)
    (record-consent-history patient provider consent-type "REVOKED" u0)
    (record-delegate-action patient "REVOKE" provider consent-type)
    
    (ok true)
  )
)

(define-public (delegate-extend-consent (patient principal) (provider principal) (consent-type uint) (additional-blocks uint))
  (let ((consent-key {patient: patient, provider: provider, consent-type: consent-type}))
    (asserts! (is-delegate-active patient tx-sender) ERR_NOT_DELEGATE)
    (asserts! (> additional-blocks u0) ERR_INVALID_DURATION)
    
    (match (map-get? consents consent-key)
      consent-data (let ((new-expires-at (+ (get expires-at consent-data) additional-blocks)))
        (map-set consents consent-key (merge consent-data {expires-at: new-expires-at}))
        (record-consent-history patient provider consent-type "EXTENDED" new-expires-at)
        (record-delegate-action patient "EXTEND" provider consent-type)
        (ok true)
      )
      ERR_NOT_FOUND
    )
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

(define-read-only (is-delegate (patient principal) (delegate principal))
  (is-delegate-active patient delegate)
)

(define-read-only (get-delegate-details (patient principal) (delegate principal))
  (let ((delegate-key {patient: patient, delegate: delegate}))
    (map-get? delegates delegate-key)
  )
)

(define-read-only (get-delegate-action (patient principal) (delegate principal) (timestamp uint))
  (let ((action-key {patient: patient, delegate: delegate, timestamp: timestamp}))
    (map-get? delegate-actions action-key)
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
    total-emergency-accesses: (var-get emergency-counter),
    total-delegate-actions: (var-get delegate-action-counter),
    total-consent-requests: (var-get request-counter)
  })
)

(define-public (set-consent-proof (patient principal) (provider principal) (consent-type uint) (doc-hash (buff 32)))
  (let (
    (key {patient: patient, provider: provider, consent-type: consent-type})
    (consent (map-get? consents key))
  )
    (asserts! (is-authorized-for-patient patient tx-sender) ERR_UNAUTHORIZED)
    (asserts! (is-some consent) ERR_NOT_FOUND)
    (asserts! (get is-active (unwrap-panic consent)) ERR_NOT_FOUND)
    (asserts! (> (get expires-at (unwrap-panic consent)) stacks-block-height) ERR_EXPIRED)
    (asserts! (is-none (map-get? consent-proofs key)) ERR_ALREADY_EXISTS)
    (map-set consent-proofs key {
      doc-hash: doc-hash,
      added-at: stacks-block-height,
      added-by: tx-sender
    })
    (ok true)
  )
)

(define-public (update-consent-proof (patient principal) (provider principal) (consent-type uint) (doc-hash (buff 32)))
  (let ((key {patient: patient, provider: provider, consent-type: consent-type}))
    (asserts! (is-authorized-for-patient patient tx-sender) ERR_UNAUTHORIZED)
    (asserts! (is-some (map-get? consent-proofs key)) ERR_NOT_FOUND)
    (map-set consent-proofs key {
      doc-hash: doc-hash,
      added-at: stacks-block-height,
      added-by: tx-sender
    })
    (ok true)
  )
)

(define-read-only (get-consent-proof (patient principal) (provider principal) (consent-type uint))
  (let ((key {patient: patient, provider: provider, consent-type: consent-type}))
    (map-get? consent-proofs key)
  )
)

(define-read-only (verify-consent-proof (patient principal) (provider principal) (consent-type uint) (doc-hash (buff 32)))
  (let ((key {patient: patient, provider: provider, consent-type: consent-type}))
    (match (map-get? consent-proofs key)
      proof (ok (is-eq (get doc-hash proof) doc-hash))
      (ok false)
    )
  )
)

(define-public (pause-consent (patient principal) (provider principal) (consent-type uint))
  (let ((consent-key {patient: patient, provider: provider, consent-type: consent-type}))
    (asserts! (is-eq tx-sender patient) ERR_UNAUTHORIZED)
    (match (map-get? consents consent-key)
      consent-data 
      (begin
        (asserts! (get is-active consent-data) ERR_CONSENT_ALREADY_PAUSED)
        (map-set consents consent-key (merge consent-data {is-active: false}))
        (record-consent-history patient provider consent-type "PAUSED" (get expires-at consent-data))
        (ok true)
      )
      ERR_NOT_FOUND
    )
  )
)

(define-public (resume-consent (patient principal) (provider principal) (consent-type uint))
  (let ((consent-key {patient: patient, provider: provider, consent-type: consent-type}))
    (asserts! (is-eq tx-sender patient) ERR_UNAUTHORIZED)
    (match (map-get? consents consent-key)
      consent-data 
      (begin
        (asserts! (not (get is-active consent-data)) ERR_CONSENT_NOT_PAUSED)
        (asserts! (> (get expires-at consent-data) stacks-block-height) ERR_EXPIRED)
        (map-set consents consent-key (merge consent-data {is-active: true}))
        (record-consent-history patient provider consent-type "RESUMED" (get expires-at consent-data))
        (ok true)
      )
      ERR_NOT_FOUND
    )
  )
)

(define-public (delegate-pause-consent (patient principal) (provider principal) (consent-type uint))
  (let ((consent-key {patient: patient, provider: provider, consent-type: consent-type}))
    (asserts! (is-delegate-active patient tx-sender) ERR_NOT_DELEGATE)
    (match (map-get? consents consent-key)
      consent-data 
      (begin
        (asserts! (get is-active consent-data) ERR_CONSENT_ALREADY_PAUSED)
        (map-set consents consent-key (merge consent-data {is-active: false}))
        (record-consent-history patient provider consent-type "PAUSED" (get expires-at consent-data))
        (record-delegate-action patient "PAUSE" provider consent-type)
        (ok true)
      )
      ERR_NOT_FOUND
    )
  )
)

(define-public (delegate-resume-consent (patient principal) (provider principal) (consent-type uint))
  (let ((consent-key {patient: patient, provider: provider, consent-type: consent-type}))
    (asserts! (is-delegate-active patient tx-sender) ERR_NOT_DELEGATE)
    (match (map-get? consents consent-key)
      consent-data 
      (begin
        (asserts! (not (get is-active consent-data)) ERR_CONSENT_NOT_PAUSED)
        (asserts! (> (get expires-at consent-data) stacks-block-height) ERR_EXPIRED)
        (map-set consents consent-key (merge consent-data {is-active: true}))
        (record-consent-history patient provider consent-type "RESUMED" (get expires-at consent-data))
        (record-delegate-action patient "RESUME" provider consent-type)
        (ok true)
      )
      ERR_NOT_FOUND
    )
  )
)
