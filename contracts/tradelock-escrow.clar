;; TradeLock Escrow Contract - Blockchain B2B Escrow System
;; Secure contract-bound supplier payments with dispute resolution

;; ===================================
;; CONSTANTS
;; ===================================

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u1001))
(define-constant ERR-ESCROW-NOT-FOUND (err u1002))
(define-constant ERR-INVALID-STATE (err u1003))
(define-constant ERR-INSUFFICIENT-FUNDS (err u1004))
(define-constant ERR-ALREADY-FUNDED (err u1005))
(define-constant ERR-DEADLINE-PASSED (err u1006))
(define-constant ERR-INVALID-AMOUNT (err u1007))
(define-constant ERR-ESCROW-EXPIRED (err u1008))
(define-constant ERR-DISPUTE-ACTIVE (err u1009))
(define-constant ERR-INVALID-PARTICIPANT (err u1010))

;; Escrow states
(define-constant STATE-CREATED u0)
(define-constant STATE-FUNDED u1)
(define-constant STATE-ACTIVE u2)
(define-constant STATE-DISPUTED u3)
(define-constant STATE-COMPLETED u4)
(define-constant STATE-CANCELLED u5)
(define-constant STATE-EXPIRED u6)

;; Minimum escrow amount (0.1 STX)
(define-constant MIN-ESCROW-AMOUNT u100000)

;; Maximum deadline (30 days in blocks - ~4320 blocks)
(define-constant MAX-DEADLINE-BLOCKS u4320)

;; Contract owner
(define-constant CONTRACT-OWNER tx-sender)

;; ===================================
;; DATA STORAGE
;; ===================================

;; Escrow counter for unique IDs
(define-data-var escrow-counter uint u0)

;; Main escrow data structure
(define-map escrows
  { escrow-id: uint }
  {
    buyer: principal,
    supplier: principal,
    amount: uint,
    state: uint,
    deadline: uint,
    created-at: uint,
    funded-at: (optional uint),
    completed-at: (optional uint),
    description: (string-ascii 256),
    dispute-reason: (optional (string-ascii 256))
  }
)

;; Track escrow funds separately for security
(define-map escrow-funds
  { escrow-id: uint }
  { amount: uint }
)

;; User escrow lists for easy querying
(define-map user-escrows
  { user: principal, role: (string-ascii 10) }
  { escrow-ids: (list 100 uint) }
)

;; Dispute tracking
(define-map disputes
  { escrow-id: uint }
  {
    initiated-by: principal,
    initiated-at: uint,
    reason: (string-ascii 256),
    resolved: bool
  }
)

;; ===================================
;; PRIVATE FUNCTIONS
;; ===================================

;; Check if caller is buyer or supplier of escrow
(define-private (is-escrow-participant (escrow-id uint) (caller principal))
  (match (map-get? escrows { escrow-id: escrow-id })
    escrow-data
      (or 
        (is-eq caller (get buyer escrow-data))
        (is-eq caller (get supplier escrow-data))
      )
    false
  )
)

;; Check if escrow has expired
(define-private (is-escrow-expired (escrow-id uint))
  (match (map-get? escrows { escrow-id: escrow-id })
    escrow-data
      (> stacks-block-height (get deadline escrow-data))
    false
  )
)

;; Validate escrow amount
(define-private (is-valid-amount (amount uint))
  (>= amount MIN-ESCROW-AMOUNT)
)

;; Validate deadline
(define-private (is-valid-deadline (deadline uint))
  (and
    (> deadline stacks-block-height)
    (<= (- deadline stacks-block-height) MAX-DEADLINE-BLOCKS)
  )
)

;; Add escrow to user's list
(define-private (add-escrow-to-user-list (user principal) (role (string-ascii 10)) (escrow-id uint))
  (let
    (
      (current-list (default-to (list) (get escrow-ids (map-get? user-escrows { user: user, role: role }))))
      (updated-list (unwrap! (as-max-len? (append current-list escrow-id) u100) (err u999)))
    )
    (map-set user-escrows
      { user: user, role: role }
      { escrow-ids: updated-list }
    )
    (ok true)
  )
)

;; Update escrow state
(define-private (update-escrow-state (escrow-id uint) (new-state uint))
  (match (map-get? escrows { escrow-id: escrow-id })
    escrow-data
      (begin
        (map-set escrows
          { escrow-id: escrow-id }
          (merge escrow-data { state: new-state })
        )
        (ok true)
      )
    ERR-ESCROW-NOT-FOUND
  )
)

;; ===================================
;; READ-ONLY FUNCTIONS
;; ===================================

;; Get escrow details
(define-read-only (get-escrow (escrow-id uint))
  (map-get? escrows { escrow-id: escrow-id })
)

;; Get escrow funds
(define-read-only (get-escrow-funds (escrow-id uint))
  (map-get? escrow-funds { escrow-id: escrow-id })
)

;; Get user's escrows by role
(define-read-only (get-user-escrows (user principal) (role (string-ascii 10)))
  (map-get? user-escrows { user: user, role: role })
)

;; Get current escrow counter
(define-read-only (get-escrow-counter)
  (var-get escrow-counter)
)

;; Check if escrow exists
(define-read-only (escrow-exists (escrow-id uint))
  (is-some (map-get? escrows { escrow-id: escrow-id }))
)

;; Get dispute details
(define-read-only (get-dispute (escrow-id uint))
  (map-get? disputes { escrow-id: escrow-id })
)

;; ===================================
;; PUBLIC FUNCTIONS
;; ===================================

;; Create new escrow
(define-public (create-escrow 
    (supplier principal) 
    (amount uint) 
    (deadline uint) 
    (description (string-ascii 256))
  )
  (let
    (
      (escrow-id (+ (var-get escrow-counter) u1))
      (buyer tx-sender)
    )
    ;; Validate inputs
    (asserts! (not (is-eq buyer supplier)) ERR-INVALID-PARTICIPANT)
    (asserts! (is-valid-amount amount) ERR-INVALID-AMOUNT)
    (asserts! (is-valid-deadline deadline) ERR-DEADLINE-PASSED)
    
    ;; Create escrow record
    (map-set escrows
      { escrow-id: escrow-id }
      {
        buyer: buyer,
        supplier: supplier,
        amount: amount,
        state: STATE-CREATED,
        deadline: deadline,
        created-at: stacks-block-height,
        funded-at: none,
        completed-at: none,
        description: description,
        dispute-reason: none
      }
    )
    
    ;; Update counter
    (var-set escrow-counter escrow-id)
    
    ;; Add to user lists
    (try! (add-escrow-to-user-list buyer "buyer" escrow-id))
    (try! (add-escrow-to-user-list supplier "supplier" escrow-id))
    
    (print {
      event: "escrow-created",
      escrow-id: escrow-id,
      buyer: buyer,
      supplier: supplier,
      amount: amount
    })
    
    (ok escrow-id)
  )
)

;; Fund escrow (buyer deposits STX)
(define-public (fund-escrow (escrow-id uint))
  (let
    (
      (caller tx-sender)
      (escrow-data (unwrap! (map-get? escrows { escrow-id: escrow-id }) ERR-ESCROW-NOT-FOUND))
      (amount (get amount escrow-data))
    )
    ;; Validate caller is buyer
    (asserts! (is-eq caller (get buyer escrow-data)) ERR-NOT-AUTHORIZED)
    
    ;; Check escrow state
    (asserts! (is-eq (get state escrow-data) STATE-CREATED) ERR-INVALID-STATE)
    
    ;; Check deadline
    (asserts! (not (is-escrow-expired escrow-id)) ERR-ESCROW-EXPIRED)
    
    ;; Transfer funds to contract
    (try! (stx-transfer? amount caller (as-contract tx-sender)))
    
    ;; Store fund record
    (map-set escrow-funds
      { escrow-id: escrow-id }
      { amount: amount }
    )
    
    ;; Update escrow state and timestamp
    (map-set escrows
      { escrow-id: escrow-id }
      (merge escrow-data 
        { 
          state: STATE-FUNDED,
          funded-at: (some stacks-block-height)
        }
      )
    )
    
    (print {
      event: "escrow-funded",
      escrow-id: escrow-id,
      amount: amount,
      buyer: caller
    })
    
    (ok true)
  )
)

;; Release payment to supplier (buyer releases funds)
(define-public (release-payment (escrow-id uint))
  (let
    (
      (caller tx-sender)
      (escrow-data (unwrap! (map-get? escrows { escrow-id: escrow-id }) ERR-ESCROW-NOT-FOUND))
      (fund-data (unwrap! (map-get? escrow-funds { escrow-id: escrow-id }) ERR-ESCROW-NOT-FOUND))
      (amount (get amount fund-data))
      (supplier (get supplier escrow-data))
    )
    ;; Only buyer can release payment
    (asserts! (is-eq caller (get buyer escrow-data)) ERR-NOT-AUTHORIZED)
    
    ;; Check escrow is funded
    (asserts! (is-eq (get state escrow-data) STATE-FUNDED) ERR-INVALID-STATE)
    
    ;; Transfer funds to supplier
    (try! (as-contract (stx-transfer? amount tx-sender supplier)))
    
    ;; Update escrow state
    (map-set escrows
      { escrow-id: escrow-id }
      (merge escrow-data 
        {
          state: STATE-COMPLETED,
          completed-at: (some stacks-block-height)
        }
      )
    )
    
    ;; Remove fund record
    (map-delete escrow-funds { escrow-id: escrow-id })
    
    (print {
      event: "payment-released",
      escrow-id: escrow-id,
      amount: amount,
      supplier: supplier
    })
    
    (ok true)
  )
)

;; Cancel escrow (only if not funded or expired)
(define-public (cancel-escrow (escrow-id uint))
  (let
    (
      (caller tx-sender)
      (escrow-data (unwrap! (map-get? escrows { escrow-id: escrow-id }) ERR-ESCROW-NOT-FOUND))
    )
    ;; Only buyer can cancel
    (asserts! (is-eq caller (get buyer escrow-data)) ERR-NOT-AUTHORIZED)
    
    ;; Can only cancel if not funded or if expired
    (asserts! 
      (or 
        (is-eq (get state escrow-data) STATE-CREATED)
        (is-escrow-expired escrow-id)
      ) 
      ERR-INVALID-STATE
    )
    
    ;; If funded and expired, refund buyer
    (if (and (is-eq (get state escrow-data) STATE-FUNDED) (is-escrow-expired escrow-id))
      (let
        (
          (fund-data (unwrap! (map-get? escrow-funds { escrow-id: escrow-id }) ERR-ESCROW-NOT-FOUND))
          (amount (get amount fund-data))
        )
        (try! (as-contract (stx-transfer? amount tx-sender caller)))
        (map-delete escrow-funds { escrow-id: escrow-id })
        true
      )
      true
    )
    
    ;; Update state
    (try! (update-escrow-state escrow-id STATE-CANCELLED))
    
    (print {
      event: "escrow-cancelled",
      escrow-id: escrow-id,
      caller: caller
    })
    
    (ok true)
  )
)

;; Initiate dispute
(define-public (initiate-dispute (escrow-id uint) (reason (string-ascii 256)))
  (let
    (
      (caller tx-sender)
      (escrow-data (unwrap! (map-get? escrows { escrow-id: escrow-id }) ERR-ESCROW-NOT-FOUND))
    )
    ;; Only participants can initiate dispute
    (asserts! (is-escrow-participant escrow-id caller) ERR-NOT-AUTHORIZED)
    
    ;; Can only dispute funded escrows
    (asserts! (is-eq (get state escrow-data) STATE-FUNDED) ERR-INVALID-STATE)
    
    ;; Check not expired
    (asserts! (not (is-escrow-expired escrow-id)) ERR-ESCROW-EXPIRED)
    
    ;; Create dispute record
    (map-set disputes
      { escrow-id: escrow-id }
      {
        initiated-by: caller,
        initiated-at: stacks-block-height,
        reason: reason,
        resolved: false
      }
    )
    
    ;; Update escrow state
    (map-set escrows
      { escrow-id: escrow-id }
      (merge escrow-data 
        {
          state: STATE-DISPUTED,
          dispute-reason: (some reason)
        }
      )
    )
    
    (print {
      event: "dispute-initiated",
      escrow-id: escrow-id,
      initiated-by: caller,
      reason: reason
    })
    
    (ok true)
  )
)

;; Resolve dispute (for now, manual resolution by contract owner)
(define-public (resolve-dispute (escrow-id uint) (release-to-supplier bool))
  (let
    (
      (caller tx-sender)
      (escrow-data (unwrap! (map-get? escrows { escrow-id: escrow-id }) ERR-ESCROW-NOT-FOUND))
      (dispute-data (unwrap! (map-get? disputes { escrow-id: escrow-id }) ERR-ESCROW-NOT-FOUND))
      (fund-data (unwrap! (map-get? escrow-funds { escrow-id: escrow-id }) ERR-ESCROW-NOT-FOUND))
      (amount (get amount fund-data))
    )
    ;; Only contract owner can resolve disputes (in real implementation, this could be an arbitrator)
    (asserts! (is-eq caller CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    
    ;; Check escrow is disputed
    (asserts! (is-eq (get state escrow-data) STATE-DISPUTED) ERR-INVALID-STATE)
    
    ;; Transfer funds based on resolution
    (if release-to-supplier
      (try! (as-contract (stx-transfer? amount tx-sender (get supplier escrow-data))))
      (try! (as-contract (stx-transfer? amount tx-sender (get buyer escrow-data))))
    )
    
    ;; Update records
    (map-set disputes
      { escrow-id: escrow-id }
      (merge dispute-data { resolved: true })
    )
    
    (map-set escrows
      { escrow-id: escrow-id }
      (merge escrow-data 
        {
          state: STATE-COMPLETED,
          completed-at: (some stacks-block-height)
        }
      )
    )
    
    (map-delete escrow-funds { escrow-id: escrow-id })
    
    (print {
      event: "dispute-resolved",
      escrow-id: escrow-id,
      release-to-supplier: release-to-supplier,
      resolved-by: caller
    })
    
    (ok true)
  )
)

;; Emergency refund (contract owner only, for stuck funds)
(define-public (emergency-refund (escrow-id uint))
  (let
    (
      (caller tx-sender)
      (escrow-data (unwrap! (map-get? escrows { escrow-id: escrow-id }) ERR-ESCROW-NOT-FOUND))
      (fund-data (unwrap! (map-get? escrow-funds { escrow-id: escrow-id }) ERR-ESCROW-NOT-FOUND))
      (amount (get amount fund-data))
    )
    ;; Only contract owner
    (asserts! (is-eq caller CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    
    ;; Refund to buyer
    (try! (as-contract (stx-transfer? amount tx-sender (get buyer escrow-data))))
    
    ;; Update state
    (try! (update-escrow-state escrow-id STATE-CANCELLED))
    
    ;; Remove fund record
    (map-delete escrow-funds { escrow-id: escrow-id })
    
    (print {
      event: "emergency-refund",
      escrow-id: escrow-id,
      amount: amount,
      refunded-to: (get buyer escrow-data)
    })
    
    (ok true)
  )
)
