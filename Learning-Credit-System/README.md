# Educational Loan Management System

A decentralized smart contract platform built on Stacks blockchain for managing educational loans. This system handles the complete loan lifecycle including application submission, administrative approval, fund disbursement, and repayment tracking with automated interest calculation.

## Overview

This smart contract provides a transparent and automated system for managing educational loans on the blockchain. It enables students to apply for loans, allows administrators to approve and disburse funds, and tracks repayments with interest calculations.

## Features

- Decentralized loan application and management
- Administrative approval workflow
- Automated fund disbursement
- Repayment tracking with interest calculation
- Grace period support (180 days after disbursement)
- Outstanding balance computation with accrued interest
- Loan ownership verification
- Student loan portfolio retrieval

## Contract Architecture

### Data Structures

**Loan Record Structure**
- `student-wallet`: Principal address of the loan recipient
- `principal-amount`: Original loan amount requested
- `annual-interest-rate`: Interest rate in basis points (1/10000)
- `repayment-duration-months`: Loan term in months (max 240)
- `current-loan-status`: Current state of the loan
- `funds-disbursed-block`: Block height when funds were transferred
- `repayment-begins-block`: Block height when repayment period starts
- `total-repaid-amount`: Cumulative amount repaid by student
- `most-recent-payment-block`: Block height of last payment

### Loan Status States

- `PENDING`: Application submitted, awaiting approval
- `APPROVED`: Approved by administrator, pending disbursement
- `DISBURSED`: Funds transferred to student, active loan
- `PAID`: Loan fully repaid

## Functions

### Read-Only Functions

#### `get-next-loan-identifier`
Returns the next available loan ID.

**Returns**: `uint`

#### `get-loan-details (loan-identifier uint)`
Retrieves complete information for a specific loan.

**Parameters**:
- `loan-identifier`: Unique loan ID

**Returns**: Loan record or none

#### `verify-administrator-privileges`
Checks if the transaction sender is the contract administrator.

**Returns**: `bool`

#### `compute-outstanding-balance (loan-identifier uint)`
Calculates the current outstanding balance including accrued interest.

**Parameters**:
- `loan-identifier`: Unique loan ID

**Returns**: `(response uint uint)` - Outstanding balance with interest

#### `verify-loan-ownership (loan-identifier uint) (wallet-address principal)`
Verifies if a wallet address owns a specific loan.

**Parameters**:
- `loan-identifier`: Unique loan ID
- `wallet-address`: Principal address to verify

**Returns**: `bool`

#### `get-student-loan-list (student-wallet principal)`
Retrieves all loan IDs owned by a specific student (currently supports up to 5 loans).

**Parameters**:
- `student-wallet`: Student's principal address

**Returns**: `(list 5 uint)` - List of loan identifiers

### Public Functions

#### `update-administrator-address (new-administrator principal)`
Transfers administrative control to a new address.

**Parameters**:
- `new-administrator`: Principal address of new administrator

**Authorization**: Current administrator only

**Returns**: `(response bool uint)`

#### `submit-loan-application (principal-amount uint) (repayment-duration-months uint) (annual-interest-rate uint)`
Submits a new educational loan application.

**Parameters**:
- `principal-amount`: Loan amount requested (must be > 0)
- `repayment-duration-months`: Loan term in months (1-240)
- `annual-interest-rate`: Interest rate in basis points (max 10000 = 100%)

**Returns**: `(response uint uint)` - Assigned loan identifier

#### `authorize-loan-application (loan-identifier uint)`
Approves a pending loan application.

**Parameters**:
- `loan-identifier`: Unique loan ID

**Authorization**: Administrator only

**Returns**: `(response bool uint)`

#### `transfer-loan-funds (loan-identifier uint)`
Disburses approved loan funds to the student's wallet.

**Parameters**:
- `loan-identifier`: Unique loan ID

**Authorization**: Administrator only

**Notes**: 
- Contract must have sufficient STX balance
- Automatically sets 180-day grace period (approximately 144 blocks per day)

**Returns**: `(response bool uint)`

#### `process-loan-repayment (loan-identifier uint) (installment-amount uint)`
Processes a repayment installment from the student.

**Parameters**:
- `loan-identifier`: Unique loan ID
- `installment-amount`: Amount to repay (must be > 0)

**Authorization**: Loan owner only

**Returns**: `(response bool uint)`

## Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | ERR-UNAUTHORIZED-ACCESS | Transaction sender lacks required permissions |
| u101 | ERR-INVALID-FUNDING-AMOUNT | Loan or payment amount is invalid |
| u102 | ERR-INVALID-REPAYMENT-PERIOD | Repayment duration outside valid range |
| u103 | ERR-LOAN-RECORD-NOT-FOUND | Specified loan ID does not exist |
| u104 | ERR-ALREADY-APPROVED-LOAN | Loan has already been approved |
| u105 | ERR-UNAPPROVED-LOAN-STATUS | Loan status does not permit this action |
| u106 | ERR-CONTRACT-INSUFFICIENT-BALANCE | Contract lacks funds for disbursement |
| u107 | ERR-FUNDS-ALREADY-DISBURSED | Loan funds have already been transferred |
| u108 | ERR-LOAN-FULLY-REPAID | Loan has been completely repaid |
| u109 | ERR-INVALID-INTEREST-PERCENTAGE | Interest rate exceeds maximum allowed |
| u110 | ERR-INVALID-WALLET-ADDRESS | Provided wallet address is invalid |
| u111 | ERR-INVALID-IDENTIFIER | Loan identifier is invalid |

## Usage Examples

### Student Workflow

1. **Apply for a loan**:
```clarity
(contract-call? .loan-contract submit-loan-application u50000000 u48 u500)
;; Applies for 50 STX loan, 48 months term, 5% interest rate
```

2. **Check loan status**:
```clarity
(contract-call? .loan-contract get-loan-details u1)
```

3. **Make a payment**:
```clarity
(contract-call? .loan-contract process-loan-repayment u1 u2000000)
;; Repays 2 STX toward loan ID 1
```

4. **Check outstanding balance**:
```clarity
(contract-call? .loan-contract compute-outstanding-balance u1)
```

### Administrator Workflow

1. **Approve a loan**:
```clarity
(contract-call? .loan-contract authorize-loan-application u1)
```

2. **Disburse funds**:
```clarity
(contract-call? .loan-contract transfer-loan-funds u1)
```

3. **Transfer admin rights**:
```clarity
(contract-call? .loan-contract update-administrator-address 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7)
```

## Interest Calculation

Interest is calculated on a daily basis using the formula:

```
Accrued Interest = (Remaining Principal × Annual Rate × Days Elapsed) / (10000 × 365)
```

Where:
- Annual Rate is expressed in basis points (e.g., 500 = 5%)
- Days are approximated as blocks/144 (assuming 10-minute block times)

## Grace Period

After funds are disbursed, a 180-day grace period is automatically applied before repayment begins. This is calculated as:

```
Repayment Start Block = Disbursement Block + (144 blocks/day × 180 days)
```

## Security Considerations

- Only the contract administrator can approve loans and disburse funds
- Only loan owners can make repayments on their loans
- Administrator address can only be changed by the current administrator
- Contract validates all inputs and loan states before executing transactions
- Contract must be funded with STX before loans can be disbursed

## Limitations

- Maximum repayment period: 240 months (20 years)
- Maximum interest rate: 10000 basis points (100%)
- Student loan list function currently supports up to 5 loans per student
- Grace period is fixed at 180 days

## Deployment Requirements

- Stacks blockchain
- Clarity smart contract support
- Administrator must fund the contract with STX for loan disbursements