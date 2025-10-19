# Enterprise Payment Rails Smart Contract

A robust, production-ready payment processing system built on the Stacks blockchain using Clarity smart contracts. This contract provides enterprise-grade payment rails with escrow protection, dispute resolution, and merchant management.

## Features

### 🏪 Merchant Management
- **Registration System**: Merchants can register with their business name
- **Profile Tracking**: Automatic tracking of transaction volume, count, and ratings
- **Status Control**: Admin can activate/suspend merchant accounts
- **Performance Metrics**: Real-time monitoring of merchant activities

### 💰 Payment Processing
- **Escrow Protection**: All payments held in smart contract escrow
- **Configurable Fees**: Platform fee system (default 2.5%, max 10%)
- **Multi-Status Workflow**: Pending → Completed/Refunded/Disputed/Cancelled
- **Auto-Completion**: Payments auto-release after configurable delay (~24 hours)
- **Metadata Support**: Custom 256-character metadata per transaction

### 🔒 Security Features
- **Authorization System**: Role-based access control (Owner & Operators)
- **Escrow Lock Period**: Prevents premature withdrawals
- **Double-Spend Protection**: Status checks prevent duplicate processing
- **Merchant Validation**: All payments verified against active merchants

### 🔄 Refund System
- **Time-Window Based**: Refunds allowed within 72-hour window (configurable)
- **Full Refund**: Includes platform fees
- **Automatic Validation**: Status and timing checks prevent abuse
- **Instant Processing**: No admin approval needed within window

### ⚖️ Dispute Resolution
- **Two-Party Disputes**: Either payer or merchant can initiate
- **Admin Resolution**: Authorized operators resolve disputes
- **Flexible Outcomes**: Refund to payer or release to merchant
- **Audit Trail**: Complete dispute history and reasoning

## Contract Architecture

### Data Structures

```clarity
Payment {
  payer: principal,
  merchant: principal,
  amount: uint,
  fee: uint,
  status: uint,
  created-at: uint,
  completed-at: optional uint,
  metadata: string-ascii 256
}

Merchant Profile {
  name: string-ascii 100,
  is-active: bool,
  total-volume: uint,
  transaction-count: uint,
  rating: uint,
  joined-at: uint
}
```

### Payment Status Codes
- `0` - Pending (in escrow)
- `1` - Completed (funds released)
- `2` - Refunded (returned to payer)
- `3` - Disputed (under review)
- `4` - Cancelled

## Usage Guide

### For Merchants

**1. Register as Merchant**
```clarity
(contract-call? .payment-rails register-merchant "My Business Name")
```

**2. Receive Payments**
Merchants receive payments automatically after the escrow delay or when payers complete payments manually.

### For Payers

**1. Create Payment**
```clarity
(contract-call? .payment-rails create-payment 
  merchant-principal 
  u1000000  ;; 1 STX in micro-STX
  "Invoice #12345")
```

**2. Complete Payment Early**
```clarity
(contract-call? .payment-rails complete-payment payment-id)
```

**3. Request Refund (within 72 hours)**
```clarity
(contract-call? .payment-rails request-refund payment-id)
```

**4. Raise Dispute**
```clarity
(contract-call? .payment-rails raise-dispute 
  payment-id 
  "Product not as described")
```

### For Platform Operators

**1. Resolve Disputes**
```clarity
(contract-call? .payment-rails resolve-dispute payment-id true) ;; true = refund
```

**2. Manage Merchants**
```clarity
(contract-call? .payment-rails update-merchant-status merchant-principal false)
```

**3. Configure Platform**
```clarity
;; Set platform fee (in basis points, 250 = 2.5%)
(contract-call? .payment-rails set-platform-fee u250)

;; Set refund window (in blocks)
(contract-call? .payment-rails set-refund-window u259200)

;; Set escrow delay (in blocks)
(contract-call? .payment-rails set-escrow-delay u144)
```

## Read-Only Functions

Query contract state without transactions:

```clarity
;; Get payment details
(contract-call? .payment-rails get-payment payment-id)

;; Get merchant profile
(contract-call? .payment-rails get-merchant-profile merchant-principal)

;; Get escrow balance for payment
(contract-call? .payment-rails get-escrow-balance payment-id)

;; Get dispute details
(contract-call? .payment-rails get-dispute payment-id)

;; Get current platform fee
(contract-call? .payment-rails get-platform-fee)

;; Get total payment count
(contract-call? .payment-rails get-payment-count)
```

## Error Codes

| Code | Error | Description |
|------|-------|-------------|
| 100 | `err-owner-only` | Action restricted to contract owner |
| 101 | `err-not-authorized` | User not authorized for this action |
| 102 | `err-invalid-amount` | Invalid payment amount |
| 103 | `err-insufficient-balance` | Insufficient STX balance |
| 104 | `err-payment-not-found` | Payment ID doesn't exist |
| 105 | `err-payment-already-processed` | Payment already completed/refunded |
| 106 | `err-invalid-status` | Invalid payment status for action |
| 107 | `err-merchant-not-registered` | Merchant not found |
| 108 | `err-merchant-suspended` | Merchant account suspended |
| 109 | `err-refund-window-expired` | Refund period has passed |
| 110 | `err-already-refunded` | Payment already refunded |
| 111 | `err-escrow-locked` | Escrow still in lock period |

## Configuration Parameters

### Platform Fee
- **Default**: 2.5% (250 basis points)
- **Maximum**: 10% (1000 basis points)
- **Applied to**: All completed transactions

### Refund Window
- **Default**: 259,200 blocks (~72 hours on Stacks)
- **Configurable**: Yes, by contract owner
- **Purpose**: Time limit for payer-initiated refunds

### Escrow Release Delay
- **Default**: 144 blocks (~24 hours on Stacks)
- **Configurable**: Yes, by contract owner
- **Purpose**: Minimum time before payment completion

## Security Considerations

1. **Escrow Safety**: All funds held by contract, not externally
2. **Role Separation**: Owner vs Operators for administrative tasks
3. **Time Locks**: Prevent premature fund access
4. **Status Validation**: Prevents double-spending and invalid state transitions
5. **Merchant Verification**: Only active merchants can receive payments

## Deployment

1. Deploy contract to Stacks blockchain
2. Contract deployer becomes owner automatically
3. Configure platform parameters as needed
4. Add authorized operators for dispute resolution
5. Merchants can begin registration

## Testing Checklist

- [ ] Merchant registration and profile creation
- [ ] Payment creation with various amounts
- [ ] Escrow lock period enforcement
- [ ] Manual payment completion by payer
- [ ] Auto-completion after delay
- [ ] Refund within time window
- [ ] Refund rejection after window expires
- [ ] Dispute creation by both parties
- [ ] Dispute resolution (refund vs release)
- [ ] Merchant suspension effects
- [ ] Platform fee calculations
- [ ] Authorization checks for admin functions

