;; Educational Loan Management System Smart Contract
;; A decentralized platform for managing educational loans including application submission,
;; administrative approval, fund disbursement, and repayment tracking with interest calculation

;; Error constants for authorization and validation
(define-constant ERR-UNAUTHORIZED-ACCESS (err u100))
(define-constant ERR-INVALID-FUNDING-AMOUNT (err u101))
(define-constant ERR-INVALID-REPAYMENT-PERIOD (err u102))
(define-constant ERR-LOAN-RECORD-NOT-FOUND (err u103))
(define-constant ERR-ALREADY-APPROVED-LOAN (err u104))
(define-constant ERR-UNAPPROVED-LOAN-STATUS (err u105))
(define-constant ERR-CONTRACT-INSUFFICIENT-BALANCE (err u106))
(define-constant ERR-FUNDS-ALREADY-DISBURSED (err u107))
(define-constant ERR-LOAN-FULLY-REPAID (err u108))
(define-constant ERR-INVALID-INTEREST-PERCENTAGE (err u109))
(define-constant ERR-INVALID-WALLET-ADDRESS (err u110))
(define-constant ERR-INVALID-IDENTIFIER (err u111))

;; Administrative control variable
(define-data-var administrator-address principal tx-sender)

;; Comprehensive loan record structure
(define-map educational-loan-records
  { loan-identifier: uint }
  {
    student-wallet: principal,
    principal-amount: uint,
    annual-interest-rate: uint,
    repayment-duration-months: uint,
    current-loan-status: (string-ascii 20),
    funds-disbursed-block: uint,
    repayment-begins-block: uint,
    total-repaid-amount: uint,
    most-recent-payment-block: uint
  }
)

;; Loan identifier counter
(define-data-var next-available-loan-id uint u1)

;; Retrieve the next available loan identifier
(define-read-only (get-next-loan-identifier)
  (var-get next-available-loan-id)
)

;; Retrieve detailed information for a specific loan
(define-read-only (get-loan-details (loan-identifier uint))
  (map-get? educational-loan-records { loan-identifier: loan-identifier })
)

;; Verify if transaction sender has administrator privileges
(define-read-only (verify-administrator-privileges)
  (is-eq tx-sender (var-get administrator-address))
)

;; Transfer administrative control to a new wallet address
(define-public (update-administrator-address (new-administrator principal))
  (begin
    ;; Ensure the new administrator address is valid
    (asserts! (not (is-eq new-administrator 'SP000000000000000000002Q6VF78)) ERR-INVALID-WALLET-ADDRESS)
    ;; Verify current administrator is making the change
    (asserts! (verify-administrator-privileges) ERR-UNAUTHORIZED-ACCESS)
    ;; Update administrator address
    (ok (var-set administrator-address new-administrator))
  )
)

;; Submit a new educational loan application
(define-public (submit-loan-application (principal-amount uint) (repayment-duration-months uint) (annual-interest-rate uint))
  (let
    (
      (new-loan-identifier (var-get next-available-loan-id))
    )
    ;; Validate loan parameters meet requirements
    (asserts! (> principal-amount u0) ERR-INVALID-FUNDING-AMOUNT)
    (asserts! (and (> repayment-duration-months u0) (<= repayment-duration-months u240)) ERR-INVALID-REPAYMENT-PERIOD)
    (asserts! (<= annual-interest-rate u10000) ERR-INVALID-INTEREST-PERCENTAGE)
    
    ;; Store loan application in records
    (map-set educational-loan-records
      { loan-identifier: new-loan-identifier }
      {
        student-wallet: tx-sender,
        principal-amount: principal-amount,
        annual-interest-rate: annual-interest-rate,
        repayment-duration-months: repayment-duration-months,
        current-loan-status: "PENDING",
        funds-disbursed-block: u0,
        repayment-begins-block: u0,
        total-repaid-amount: u0,
        most-recent-payment-block: u0
      }
    )
    
    ;; Increment identifier for subsequent applications
    (var-set next-available-loan-id (+ new-loan-identifier u1))
    
    ;; Return assigned loan identifier
    (ok new-loan-identifier)
  )
)

;; Administrator approves a pending loan application
(define-public (authorize-loan-application (loan-identifier uint))
  (begin
    ;; Validate loan identifier is within valid range
    (asserts! (> loan-identifier u0) ERR-INVALID-IDENTIFIER)
    (asserts! (< loan-identifier (var-get next-available-loan-id)) ERR-INVALID-IDENTIFIER)
    
    (let
      (
        (loan-record (unwrap! (map-get? educational-loan-records { loan-identifier: loan-identifier }) ERR-LOAN-RECORD-NOT-FOUND))
      )
      ;; Verify administrator privileges
      (asserts! (verify-administrator-privileges) ERR-UNAUTHORIZED-ACCESS)
      ;; Ensure loan is awaiting approval
      (asserts! (is-eq (get current-loan-status loan-record) "PENDING") ERR-ALREADY-APPROVED-LOAN)
      
      ;; Update loan status to approved
      (map-set educational-loan-records
        { loan-identifier: loan-identifier }
        (merge loan-record { current-loan-status: "APPROVED" })
      )
      
      (ok true)
    )
  )
)

;; Disburse approved loan funds to student wallet
(define-public (transfer-loan-funds (loan-identifier uint))
  (begin
    ;; Validate loan identifier is within valid range
    (asserts! (> loan-identifier u0) ERR-INVALID-IDENTIFIER)
    (asserts! (< loan-identifier (var-get next-available-loan-id)) ERR-INVALID-IDENTIFIER)
    
    (let
      (
        (loan-record (unwrap! (map-get? educational-loan-records { loan-identifier: loan-identifier }) ERR-LOAN-RECORD-NOT-FOUND))
        (current-block-time (get-block-info? time block-height))
      )
      ;; Verify administrator privileges
      (asserts! (verify-administrator-privileges) ERR-UNAUTHORIZED-ACCESS)
      ;; Confirm loan has been approved
      (asserts! (is-eq (get current-loan-status loan-record) "APPROVED") ERR-UNAPPROVED-LOAN-STATUS)
      ;; Verify contract has sufficient balance
      (asserts! (>= (stx-get-balance (as-contract tx-sender)) (get principal-amount loan-record)) ERR-CONTRACT-INSUFFICIENT-BALANCE)
      
      ;; Calculate when repayment period begins
      (let
        (
          (grace-period-end-block (+ (default-to u0 current-block-time) (* u144 u180)))
        )
        ;; Execute fund transfer to student
        (try! (as-contract (stx-transfer? (get principal-amount loan-record) tx-sender (get student-wallet loan-record))))
        
        ;; Update loan record with disbursement details
        (map-set educational-loan-records
          { loan-identifier: loan-identifier }
          (merge loan-record {
            current-loan-status: "DISBURSED",
            funds-disbursed-block: (default-to u0 current-block-time),
            repayment-begins-block: grace-period-end-block
          })
        )
        
        (ok true)
      )
    )
  )
)

;; Process a repayment installment from student
(define-public (process-loan-repayment (loan-identifier uint) (installment-amount uint))
  (begin
    ;; Validate loan identifier and payment amount
    (asserts! (> loan-identifier u0) ERR-INVALID-IDENTIFIER)
    (asserts! (< loan-identifier (var-get next-available-loan-id)) ERR-INVALID-IDENTIFIER)
    (asserts! (> installment-amount u0) ERR-INVALID-FUNDING-AMOUNT)
    
    (let
      (
        (loan-record (unwrap! (map-get? educational-loan-records { loan-identifier: loan-identifier }) ERR-LOAN-RECORD-NOT-FOUND))
        (current-block-time (get-block-info? time block-height))
      )
      ;; Verify sender is the loan recipient
      (asserts! (is-eq tx-sender (get student-wallet loan-record)) ERR-UNAUTHORIZED-ACCESS)
      ;; Confirm loan has been disbursed
      (asserts! (is-eq (get current-loan-status loan-record) "DISBURSED") ERR-UNAPPROVED-LOAN-STATUS)
      
      ;; Calculate updated repayment totals
      (let
        (
          (updated-repaid-total (+ (get total-repaid-amount loan-record) installment-amount))
          (original-principal (get principal-amount loan-record))
          (updated-loan-status (if (>= updated-repaid-total original-principal) "PAID" "DISBURSED"))
        )
        ;; Transfer payment to contract
        (try! (stx-transfer? installment-amount tx-sender (as-contract tx-sender)))
        
        ;; Update loan record with payment information
        (map-set educational-loan-records
          { loan-identifier: loan-identifier }
          (merge loan-record {
            total-repaid-amount: updated-repaid-total,
            most-recent-payment-block: (default-to u0 current-block-time),
            current-loan-status: updated-loan-status
          })
        )
        
        (ok true)
      )
    )
  )
)

;; Calculate outstanding balance including accrued interest
(define-read-only (compute-outstanding-balance (loan-identifier uint))
  (let
    (
      (loan-record (unwrap! (map-get? educational-loan-records { loan-identifier: loan-identifier }) ERR-LOAN-RECORD-NOT-FOUND))
      (current-block-time (get-block-info? time block-height))
      (original-principal (get principal-amount loan-record))
      (amount-already-repaid (get total-repaid-amount loan-record))
      (interest-percentage (get annual-interest-rate loan-record))
      (disbursement-block (get funds-disbursed-block loan-record))
    )
    ;; Return original principal if not yet disbursed
    (if (is-eq disbursement-block u0)
      (ok original-principal)
      ;; Calculate balance with accrued interest
      (let
        (
          (blocks-since-disbursement (- (default-to u0 current-block-time) disbursement-block))
          (approximate-days-elapsed (/ blocks-since-disbursement u144))
          (remaining-principal (- original-principal amount-already-repaid))
          (accrued-interest-amount (/ (* remaining-principal interest-percentage approximate-days-elapsed) (* u10000 u365)))
        )
        (ok (+ remaining-principal accrued-interest-amount))
      )
    )
  )
)

;; Verify loan ownership by wallet address
(define-read-only (verify-loan-ownership (loan-identifier uint) (wallet-address principal))
  (let
    (
      (loan-record (map-get? educational-loan-records { loan-identifier: loan-identifier }))
    )
    (if (is-some loan-record)
      (is-eq (get student-wallet (unwrap-panic loan-record)) wallet-address)
      false
    )
  )
)

;; Retrieve all loan identifiers for a specific student
(define-read-only (get-student-loan-list (student-wallet principal))
  (let
    (
      (first-loan-check (if (verify-loan-ownership u1 student-wallet) (some u1) none))
      (second-loan-check (if (verify-loan-ownership u2 student-wallet) (some u2) none))
      (third-loan-check (if (verify-loan-ownership u3 student-wallet) (some u3) none))
      (fourth-loan-check (if (verify-loan-ownership u4 student-wallet) (some u4) none))
      (fifth-loan-check (if (verify-loan-ownership u5 student-wallet) (some u5) none))
      (initial-empty-list (list))
    )
    ;; Build list of owned loans using nested let bindings
    (let
      (
        (list-after-first (if (is-some first-loan-check) (append initial-empty-list (unwrap-panic first-loan-check)) initial-empty-list))
      )
      (let
        (
          (list-after-second (if (is-some second-loan-check) (append list-after-first (unwrap-panic second-loan-check)) list-after-first))
        )
        (let
          (
            (list-after-third (if (is-some third-loan-check) (append list-after-second (unwrap-panic third-loan-check)) list-after-second))
          )
          (let
            (
              (list-after-fourth (if (is-some fourth-loan-check) (append list-after-third (unwrap-panic fourth-loan-check)) list-after-third))
            )
            (let
              (
                (final-loan-list (if (is-some fifth-loan-check) (append list-after-fourth (unwrap-panic fifth-loan-check)) list-after-fourth))
              )
              final-loan-list
            )
          )
        )
      )
    )
  )
)
