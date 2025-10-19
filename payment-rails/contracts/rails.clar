;; Enterprise Payment Rails Smart Contract
;; A robust payment processing system for enterprise-level transactions

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-authorized (err u101))
(define-constant err-invalid-amount (err u102))
(define-constant err-insufficient-balance (err u103))
(define-constant err-payment-not-found (err u104))
(define-constant err-payment-already-processed (err u105))
(define-constant err-invalid-status (err u106))
(define-constant err-merchant-not-registered (err u107))
(define-constant err-merchant-suspended (err u108))
(define-constant err-refund-window-expired (err u109))
(define-constant err-already-refunded (err u110))
(define-constant err-escrow-locked (err u111))

;; Data Variables
(define-data-var payment-counter uint u0)
(define-data-var platform-fee-percentage uint u250) ;; 2.5% (basis points)
(define-data-var refund-window uint u259200) ;; 72 hours in blocks
(define-data-var escrow-release-delay uint u144) ;; ~24 hours in blocks

;; Payment Status
(define-constant status-pending u0)
(define-constant status-completed u1)
(define-constant status-refunded u2)
(define-constant status-disputed u3)
(define-constant status-cancelled u4)

;; Data Maps
(define-map payments 
  uint 
  {
    payer: principal,
    merchant: principal,
    amount: uint,
    fee: uint,
    status: uint,
    created-at: uint,
    completed-at: (optional uint),
    metadata: (string-ascii 256)
  }
)

(define-map merchant-profiles
  principal
  {
    name: (string-ascii 100),
    is-active: bool,
    total-volume: uint,
    transaction-count: uint,
    rating: uint,
    joined-at: uint
  }
)

(define-map escrow-balances uint uint)

(define-map payment-disputes
  uint
  {
    initiator: principal,
    reason: (string-ascii 500),
    created-at: uint,
    resolved: bool
  }
)

(define-map authorized-operators principal bool)

;; Authorization Check
(define-private (is-contract-owner)
  (is-eq tx-sender contract-owner)
)

(define-private (is-authorized-operator)
  (default-to false (map-get? authorized-operators tx-sender))
)

;; Merchant Registration
(define-public (register-merchant (name (string-ascii 100)))
  (let ((merchant tx-sender))
    (asserts! (is-none (map-get? merchant-profiles merchant)) err-not-authorized)
    (map-set merchant-profiles merchant {
      name: name,
      is-active: true,
      total-volume: u0,
      transaction-count: u0,
      rating: u100,
      joined-at: block-height
    })
    (ok true)
  )
)

;; Update Merchant Status
(define-public (update-merchant-status (merchant principal) (active bool))
  (begin
    (asserts! (or (is-contract-owner) (is-authorized-operator)) err-owner-only)
    (match (map-get? merchant-profiles merchant)
      profile (ok (map-set merchant-profiles merchant (merge profile {is-active: active})))
      err-merchant-not-registered
    )
  )
)

;; Create Payment
(define-public (create-payment (merchant principal) (amount uint) (metadata (string-ascii 256)))
  (let (
    (payment-id (+ (var-get payment-counter) u1))
    (fee (/ (* amount (var-get platform-fee-percentage)) u10000))
    (merchant-profile (unwrap! (map-get? merchant-profiles merchant) err-merchant-not-registered))
  )
    (asserts! (get is-active merchant-profile) err-merchant-suspended)
    (asserts! (> amount u0) err-invalid-amount)
    
    ;; Transfer funds to contract escrow
    (try! (stx-transfer? (+ amount fee) tx-sender (as-contract tx-sender)))
    
    ;; Record payment
    (map-set payments payment-id {
      payer: tx-sender,
      merchant: merchant,
      amount: amount,
      fee: fee,
      status: status-pending,
      created-at: block-height,
      completed-at: none,
      metadata: metadata
    })
    
    ;; Update escrow balance
    (map-set escrow-balances payment-id amount)
    
    ;; Update counter
    (var-set payment-counter payment-id)
    
    (ok payment-id)
  )
)

;; Complete Payment
(define-public (complete-payment (payment-id uint))
  (let (
    (payment (unwrap! (map-get? payments payment-id) err-payment-not-found))
    (escrow-amount (default-to u0 (map-get? escrow-balances payment-id)))
    (merchant-profile (unwrap! (map-get? merchant-profiles (get merchant payment)) err-merchant-not-registered))
  )
    (asserts! (is-eq tx-sender (get payer payment)) err-not-authorized)
    (asserts! (is-eq (get status payment) status-pending) err-payment-already-processed)
    (asserts! (>= block-height (+ (get created-at payment) (var-get escrow-release-delay))) err-escrow-locked)
    
    ;; Transfer from escrow to merchant
    (try! (as-contract (stx-transfer? escrow-amount tx-sender (get merchant payment))))
    
    ;; Transfer fee to platform
    (try! (as-contract (stx-transfer? (get fee payment) tx-sender contract-owner)))
    
    ;; Update payment status
    (map-set payments payment-id (merge payment {
      status: status-completed,
      completed-at: (some block-height)
    }))
    
    ;; Clear escrow
    (map-delete escrow-balances payment-id)
    
    ;; Update merchant stats
    (map-set merchant-profiles (get merchant payment) (merge merchant-profile {
      total-volume: (+ (get total-volume merchant-profile) (get amount payment)),
      transaction-count: (+ (get transaction-count merchant-profile) u1)
    }))
    
    (ok true)
  )
)

;; Auto-complete after delay
(define-public (auto-complete-payment (payment-id uint))
  (let (
    (payment (unwrap! (map-get? payments payment-id) err-payment-not-found))
    (escrow-amount (default-to u0 (map-get? escrow-balances payment-id)))
    (merchant-profile (unwrap! (map-get? merchant-profiles (get merchant payment)) err-merchant-not-registered))
  )
    (asserts! (is-eq (get status payment) status-pending) err-payment-already-processed)
    (asserts! (>= block-height (+ (get created-at payment) (var-get escrow-release-delay))) err-escrow-locked)
    
    ;; Transfer from escrow to merchant
    (try! (as-contract (stx-transfer? escrow-amount tx-sender (get merchant payment))))
    
    ;; Transfer fee to platform
    (try! (as-contract (stx-transfer? (get fee payment) tx-sender contract-owner)))
    
    ;; Update payment status
    (map-set payments payment-id (merge payment {
      status: status-completed,
      completed-at: (some block-height)
    }))
    
    ;; Clear escrow
    (map-delete escrow-balances payment-id)
    
    ;; Update merchant stats
    (map-set merchant-profiles (get merchant payment) (merge merchant-profile {
      total-volume: (+ (get total-volume merchant-profile) (get amount payment)),
      transaction-count: (+ (get transaction-count merchant-profile) u1)
    }))
    
    (ok true)
  )
)

;; Request Refund
(define-public (request-refund (payment-id uint))
  (let (
    (payment (unwrap! (map-get? payments payment-id) err-payment-not-found))
    (escrow-amount (default-to u0 (map-get? escrow-balances payment-id)))
  )
    (asserts! (is-eq tx-sender (get payer payment)) err-not-authorized)
    (asserts! (is-eq (get status payment) status-pending) err-already-refunded)
    (asserts! (<= block-height (+ (get created-at payment) (var-get refund-window))) err-refund-window-expired)
    
    ;; Refund from escrow to payer
    (try! (as-contract (stx-transfer? (+ escrow-amount (get fee payment)) tx-sender (get payer payment))))
    
    ;; Update payment status
    (map-set payments payment-id (merge payment {
      status: status-refunded,
      completed-at: (some block-height)
    }))
    
    ;; Clear escrow
    (map-delete escrow-balances payment-id)
    
    (ok true)
  )
)

;; Raise Dispute
(define-public (raise-dispute (payment-id uint) (reason (string-ascii 500)))
  (let (
    (payment (unwrap! (map-get? payments payment-id) err-payment-not-found))
  )
    (asserts! (or (is-eq tx-sender (get payer payment)) (is-eq tx-sender (get merchant payment))) err-not-authorized)
    (asserts! (is-eq (get status payment) status-pending) err-invalid-status)
    
    ;; Create dispute
    (map-set payment-disputes payment-id {
      initiator: tx-sender,
      reason: reason,
      created-at: block-height,
      resolved: false
    })
    
    ;; Update payment status
    (map-set payments payment-id (merge payment {status: status-disputed}))
    
    (ok true)
  )
)

;; Resolve Dispute
(define-public (resolve-dispute (payment-id uint) (refund-to-payer bool))
  (let (
    (payment (unwrap! (map-get? payments payment-id) err-payment-not-found))
    (dispute (unwrap! (map-get? payment-disputes payment-id) err-payment-not-found))
    (escrow-amount (default-to u0 (map-get? escrow-balances payment-id)))
  )
    (asserts! (or (is-contract-owner) (is-authorized-operator)) err-owner-only)
    (asserts! (is-eq (get status payment) status-disputed) err-invalid-status)
    
    (if refund-to-payer
      ;; Refund to payer
      (try! (as-contract (stx-transfer? (+ escrow-amount (get fee payment)) tx-sender (get payer payment))))
      ;; Pay to merchant
      (begin
        (try! (as-contract (stx-transfer? escrow-amount tx-sender (get merchant payment))))
        (try! (as-contract (stx-transfer? (get fee payment) tx-sender contract-owner)))
      )
    )
    
    ;; Update payment and dispute
    (map-set payments payment-id (merge payment {
      status: (if refund-to-payer status-refunded status-completed),
      completed-at: (some block-height)
    }))
    
    (map-set payment-disputes payment-id (merge dispute {resolved: true}))
    (map-delete escrow-balances payment-id)
    
    (ok true)
  )
)

;; Admin Functions
(define-public (set-platform-fee (new-fee uint))
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (asserts! (<= new-fee u1000) err-invalid-amount) ;; Max 10%
    (ok (var-set platform-fee-percentage new-fee))
  )
)

(define-public (set-refund-window (new-window uint))
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (ok (var-set refund-window new-window))
  )
)

(define-public (set-escrow-delay (new-delay uint))
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (ok (var-set escrow-release-delay new-delay))
  )
)

(define-public (add-operator (operator principal))
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (ok (map-set authorized-operators operator true))
  )
)

(define-public (remove-operator (operator principal))
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (ok (map-delete authorized-operators operator))
  )
)

;; Read-only Functions
(define-read-only (get-payment (payment-id uint))
  (map-get? payments payment-id)
)

(define-read-only (get-merchant-profile (merchant principal))
  (map-get? merchant-profiles merchant)
)

(define-read-only (get-escrow-balance (payment-id uint))
  (default-to u0 (map-get? escrow-balances payment-id))
)

(define-read-only (get-dispute (payment-id uint))
  (map-get? payment-disputes payment-id)
)

(define-read-only (get-platform-fee)
  (var-get platform-fee-percentage)
)

(define-read-only (get-payment-count)
  (var-get payment-counter)
)

(define-read-only (get-refund-window)
  (var-get refund-window)
)

(define-read-only (is-operator (operator principal))
  (default-to false (map-get? authorized-operators operator))
)