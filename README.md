# 🏥 Healthcare Consent Management Smart Contract

A Clarity smart contract for managing healthcare data consent permissions on the Stacks blockchain. This contract enables patients to grant, revoke, and manage consent for healthcare providers to access their medical data.

## ✨ Features

- 🔐 **Patient-controlled consent** - Only patients can grant/revoke their own consent
- 🏥 **Multiple consent types** - Support for general, emergency, research, specialist, and mental health consents
- ⏰ **Expiration management** - Time-based consent with automatic expiration
- 📊 **Consent tracking** - Complete history of all consent actions
- 🔍 **Provider authorization** - Contract owner can authorize healthcare providers
- 📈 **Statistics** - Track consent counts for patients and providers

## 🎯 Consent Types

| Type | ID | Description |
|------|----|-----------| 
| General | 1 | 🩺 General healthcare access |
| Emergency | 2 | 🚨 Emergency medical situations |
| Research | 3 | 🔬 Medical research participation |
| Specialist | 4 | 👨‍⚕️ Specialist consultation |
| Mental Health | 5 | 🧠 Mental health treatment |

## 🚀 Getting Started

### Prerequisites
- Clarinet CLI installed
- Stacks wallet for testing

### Installation
```bash
git clone <repository-url>
cd healthcare-consent-management
clarinet check
```

## 📋 Usage

### Grant Consent
```clarity
(contract-call? .healthcare-consent-management grant-consent 
  'ST1PATIENT123...  ; patient principal
  'ST1PROVIDER456... ; provider principal
  u1                 ; consent type (general)
  u1000              ; duration in blocks
)
```

### Check Consent Status
```clarity
(contract-call? .healthcare-consent-management check-consent 
  'ST1PATIENT123...  ; patient principal
  'ST1PROVIDER456... ; provider principal
  u1                 ; consent type
)
```

### Revoke Consent
```clarity
(contract-call? .healthcare-consent-management revoke-consent 
  'ST1PATIENT123...  ; patient principal
  'ST1PROVIDER456... ; provider principal
  u1                 ; consent type
)
```

### Extend Consent Duration
```clarity
(contract-call? .healthcare-consent-management extend-consent 
  'ST1PATIENT123...  ; patient principal
  'ST1PROVIDER456... ; provider principal
  u1                 ; consent type
  u500               ; additional blocks
)
```

## 🔧 Admin Functions

### Authorize Provider
```clarity
(contract-call? .healthcare-consent-management authorize-provider 
  'ST1PROVIDER456... ; provider principal
)
```

### Revoke Provider Authorization
```clarity
(contract-call? .healthcare-consent-management revoke-provider-authorization 
  'ST1PROVIDER456... ; provider principal
)
```

## 📊 Read-Only Functions

### Get Consent Details
```clarity
(contract-call? .healthcare-consent-management get-consent-details 
  'ST1PATIENT123...  ; patient principal
  'ST1PROVIDER456... ; provider principal
  u1                 ; consent type
)
```

### Get Patient Summary
```clarity
(contract-call? .healthcare-consent-management get-patient-consent-summary 
  'ST1PATIENT123...  ; patient principal
)
```

### Get Provider Summary
```clarity
(contract-call? .healthcare-consent-management get-provider-consent-summary 
  'ST1PROVIDER456... ; provider principal
)
```

### Check Provider Authorization
```clarity
(contract-call? .healthcare-consent-management is-provider-authorized 
  'ST1PROVIDER456... ; provider principal
)
```

## 🧪 Testing

Run the test suite:
```bash
clarinet test
```

## 📝 Error Codes

| Code | Description |
|------|-------------|
| 100 | Unauthorized access |
| 101 | Consent not found |
| 102 | Consent expired |
| 103 | Invalid consent type |
| 104 | Consent already exists |
| 105 | Invalid duration |

## 🔒 Security Features

- ✅ Patient-only consent management
- ✅ Provider authorization system
- ✅ Automatic expiration handling
- ✅ Comprehensive audit trail
- ✅ Input validation

## 🤝 Contributing

1. Fork the repository
2. Create your feature branch
3. Commit your changes
4. Push to the branch
5. Create a Pull Request

## 📜 License

This project is licensed under the MIT License.

## 🚨 Disclaimer

This smart contract is for educational purposes. Medical data handling requires compliance with healthcare regulations like HIPAA. Consult legal experts before production use.
