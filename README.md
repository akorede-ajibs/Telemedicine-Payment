# Telemedicine Payment Smart Contract

A comprehensive Clarity smart contract for managing telemedicine consultations, payments, and escrow services on the Stacks blockchain.

## Overview

This smart contract provides a complete infrastructure for telemedicine platforms, enabling secure consultations between doctors and patients with built-in escrow protection, refund mechanisms, and rating systems.

## Features

### 🏥 Core Functionality
- **Doctor Registration & Management**: Doctors can register with specialty and consultation fees
- **Patient Registration**: Simple patient onboarding with consultation tracking
- **Consultation Booking**: Patients book and pay upfront (funds held in escrow)
- **Escrow Protection**: Payments released only after consultation completion
- **24-Hour Refund Window**: Patients can request refunds for scheduled consultations
- **Rating System**: Post-payment doctor ratings with weighted averages
- **Prescription Management**: Doctors provide digital prescriptions

### 🔒 Security Features
- Role-based access control (Patient/Doctor/Admin)
- Escrow mechanism prevents payment fraud
- Double-spending prevention
- State validation for all transitions
- Comprehensive input validation
- 12 distinct error codes for precise error handling

### 💰 Financial Controls
- Platform fee system (default 5%, adjustable 1-20%)
- Minimum consultation fee (default 1 STX)
- Maximum consultation fee (default 1000 STX)
- Automatic fee distribution
- Transaction history tracking

## Contract Architecture

### Data Structures

**Doctors Map**
```clarity
{
  name: string-ascii 50,
  specialty: string-ascii 50,
  fee-per-consultation: uint,
  total-consultations: uint,
  rating: uint (0-100 scale),
  is-active: bool
}
```

**Patients Map**
```clarity
{
  name: string-ascii 50,
  total-consultations: uint,
  total-spent: uint
}
```

**Consultations Map**
```clarity
{
  patient: principal,
  doctor: principal,
  amount: uint,
  platform-fee: uint,
  status: string (scheduled/completed/paid/refunded),
  timestamp: uint,
  completed-at: optional uint,
  prescription: optional string-ascii 500,
  is-paid: bool,
  is-refunded: bool
}
```

## Usage Guide

### For Doctors

#### 1. Register as a Doctor
```clarity
(contract-call? .telemedicine register-doctor "Dr. Jane Smith" "Cardiology" u5000000)
```
- Name: 1-50 characters
- Specialty: 1-50 characters
- Fee: Between min and max consultation fee (in microSTX)

#### 2. Update Consultation Fee
```clarity
(contract-call? .telemedicine update-doctor-fee u7000000)
```

#### 3. Toggle Active Status
```clarity
(contract-call? .telemedicine toggle-doctor-status)
```

#### 4. Complete Consultation
```clarity
(contract-call? .telemedicine complete-consultation u1 "Take medication X twice daily for 7 days")
```

### For Patients

#### 1. Register as a Patient
```clarity
(contract-call? .telemedicine register-patient "John Doe")
```

#### 2. Book a Consultation
```clarity
(contract-call? .telemedicine book-consultation 'SP2...DOCTOR_ADDRESS)
```
- Automatically transfers funds to escrow
- Returns consultation ID

#### 3. Release Payment (After Completion)
```clarity
(contract-call? .telemedicine release-payment u1)
```

#### 4. Request Refund (Within 24 Hours)
```clarity
(contract-call? .telemedicine request-refund u1)
```
- Only for "scheduled" consultations
- Must be within 144 blocks (~24 hours)

#### 5. Rate Doctor
```clarity
(contract-call? .telemedicine rate-doctor u1 u85)
```
- Rating: 1-100 scale
- Only after payment is released

### For Admins

#### 1. Set Platform Fee
```clarity
(contract-call? .telemedicine set-platform-fee u10)
```
- Range: 1-20%

#### 2. Set Minimum Consultation Fee
```clarity
(contract-call? .telemedicine set-min-fee u2000000)
```

#### 3. Set Maximum Consultation Fee
```clarity
(contract-call? .telemedicine set-max-fee u500000000)
```

## Read-Only Functions

Query contract data without transactions:

```clarity
;; Get doctor information
(contract-call? .telemedicine get-doctor 'SP2...DOCTOR_ADDRESS)

;; Get patient information
(contract-call? .telemedicine get-patient 'SP2...PATIENT_ADDRESS)

;; Get consultation details
(contract-call? .telemedicine get-consultation u1)

;; Get patient consultation history
(contract-call? .telemedicine get-patient-history 'SP2...PATIENT_ADDRESS)

;; Get doctor consultation history
(contract-call? .telemedicine get-doctor-history 'SP2...DOCTOR_ADDRESS)

;; Get platform settings
(contract-call? .telemedicine get-platform-fee-percentage)
(contract-call? .telemedicine get-min-consultation-fee)
(contract-call? .telemedicine get-max-consultation-fee)
(contract-call? .telemedicine get-consultation-count)

;; Check escrow balance
(contract-call? .telemedicine get-escrow-balance u1)
```

## Consultation Workflow

```
1. Patient books consultation
   ↓ (Funds transferred to escrow)
2. Doctor completes consultation + adds prescription
   ↓
3. Patient releases payment
   ↓ (Doctor receives fee, platform receives commission)
4. Patient rates doctor
   ↓
   Consultation complete
```

**Alternative Flow:**
```
1. Patient books consultation
   ↓
2. Within 24 hours, patient requests refund
   ↓ (Full refund issued)
   Consultation cancelled
```

## Error Codes

| Code | Error | Description |
|------|-------|-------------|
| u100 | err-owner-only | Caller is not contract owner |
| u101 | err-not-found | Resource not found |
| u102 | err-unauthorized | Unauthorized access |
| u103 | err-already-exists | Resource already exists |
| u104 | err-invalid-amount | Invalid amount specified |
| u105 | err-already-paid | Payment already processed |
| u106 | err-consultation-not-completed | Consultation not completed |
| u107 | err-refund-not-allowed | Refund not allowed |
| u108 | err-invalid-status | Invalid status transition |
| u109 | err-insufficient-balance | Insufficient balance |
| u110 | err-transfer-failed | Transfer failed |
| u111 | err-invalid-input | Invalid input data |

## Security Considerations

1. **Escrow Protection**: All payments held until consultation completion
2. **Time-Lock Refunds**: 24-hour window prevents abuse
3. **Input Validation**: All user inputs validated before storage
4. **Access Control**: Function-level permission checks
5. **State Validation**: Prevents invalid state transitions
6. **Anti-Self-Booking**: Doctors cannot book themselves

## Configuration Defaults

- **Platform Fee**: 5%
- **Minimum Fee**: 1 STX (1,000,000 microSTX)
- **Maximum Fee**: 1000 STX (1,000,000,000 microSTX)
- **Refund Window**: 144 blocks (~24 hours)
- **Default Doctor Rating**: 50/100
- **Max Consultation History**: 100 per user

## Contract Limits

- **Name/Specialty Length**: 1-50 ASCII characters
- **Prescription Length**: 1-500 ASCII characters
- **Consultation History**: 100 entries per user
- **Platform Fee Range**: 1-20%
- **Rating Range**: 1-100

## Deployment

1. Deploy contract to Stacks blockchain
2. Contract deployer becomes admin (contract-owner)
3. Configure platform fees and limits via admin functions
4. Doctors and patients can begin registration

## Testing Recommendations

1. Test doctor registration with valid/invalid inputs
2. Test consultation booking and escrow functionality
3. Test refund mechanism within and beyond 24-hour window
4. Test payment release and fee distribution
5. Test rating system with multiple consultations
6. Test admin functions with owner and non-owner accounts
7. Test state transitions (scheduled → completed → paid)

