;; LeaseX Land Leasing Escrow Contract
;; A decentralized escrow system for milestone-based land lease payments

;; Error constants
(define-constant ERR-UNAUTHORIZED (err u100))
(define-constant ERR-NOT-FOUND (err u101))
(define-constant ERR-ALREADY-EXISTS (err u102))
(define-constant ERR-INVALID-AMOUNT (err u103))
(define-constant ERR-LEASE-NOT-ACTIVE (err u104))
(define-constant ERR-MILESTONE-NOT-READY (err u105))
(define-constant ERR-INSUFFICIENT-BALANCE (err u106))
(define-constant ERR-LEASE-EXPIRED (err u107))
(define-constant ERR-MILESTONE-ALREADY-VERIFIED (err u108))
(define-constant ERR-INVALID-PARAMETERS (err u109))

;; Contract constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant SECURITY-DEPOSIT-MULTIPLIER u2) ;; 2x monthly rent
(define-constant LATE-PAYMENT-PENALTY-RATE u5) ;; 5% penalty rate
(define-constant MIN-LEASE-DURATION u3) ;; Minimum 3 months
(define-constant MAX-LEASE-DURATION u60) ;; Maximum 5 years

;; Data variables
(define-data-var property-id-nonce uint u0)
(define-data-var lease-id-nonce uint u0)
(define-data-var milestone-id-nonce uint u0)
(define-data-var contract-paused bool false)

;; Property data structure
(define-map properties uint {
    landlord: principal,
    address: (string-ascii 256),
    monthly-rent: uint,
    max-lease-duration: uint,
    description: (string-ascii 512),
    is-available: bool,
    created-at: uint
})

;; Lease data structure
(define-map leases uint {
    property-id: uint,
    landlord: principal,
    tenant: principal,
    monthly-rent: uint,
    lease-duration: uint,
    security-deposit: uint,
    start-block: uint,
    end-block: uint,
    status: (string-ascii 20), ;; "pending", "active", "completed", "terminated"
    created-at: uint
})

;; Milestone data structure
(define-map milestones uint {
    lease-id: uint,
    month: uint,
    description: (string-ascii 256),
    is-verified: bool,
    verified-by: (optional principal),
    verified-at: (optional uint),
    payment-released: bool,
    due-block: uint
})

;; Escrow balances for each lease
(define-map escrow-balances uint uint)

;; Tenant applications
(define-map lease-applications uint {
    property-id: uint,
    tenant: principal,
    proposed-duration: uint,
    deposit-paid: uint,
    status: (string-ascii 20), ;; "pending", "approved", "rejected"
    applied-at: uint
})

;; Payment history
(define-map payment-history { lease-id: uint, month: uint } {
    amount: uint,
    paid-at: uint,
    milestone-id: uint,
    late-penalty: uint
})

;; Private functions

;; Calculate security deposit based on monthly rent
(define-private (calculate-security-deposit (monthly-rent uint))
    (* monthly-rent SECURITY-DEPOSIT-MULTIPLIER)
)

;; Calculate late payment penalty
(define-private (calculate-late-penalty (amount uint))
    (/ (* amount LATE-PAYMENT-PENALTY-RATE) u100)
)

;; Check if caller is authorized for property actions
(define-private (is-property-owner (property-id uint) (caller principal))
    (match (map-get? properties property-id)
        property-data (is-eq (get landlord property-data) caller)
        false
    )
)

;; Check if lease is active
(define-private (is-lease-active (lease-id uint))
    (match (map-get? leases lease-id)
        lease-data (and 
            (is-eq (get status lease-data) "active")
            (<= stacks-block-height (get end-block lease-data))
        )
        false
    )
)

;; Generate next property ID
(define-private (get-next-property-id)
    (begin
        (var-set property-id-nonce (+ (var-get property-id-nonce) u1))
        (var-get property-id-nonce)
    )
)

;; Generate next lease ID
(define-private (get-next-lease-id)
    (begin
        (var-set lease-id-nonce (+ (var-get lease-id-nonce) u1))
        (var-get lease-id-nonce)
    )
)

;; Generate next milestone ID
(define-private (get-next-milestone-id)
    (begin
        (var-set milestone-id-nonce (+ (var-get milestone-id-nonce) u1))
        (var-get milestone-id-nonce)
    )
)

;; Public functions

;; Register a new property for leasing
(define-public (register-property (address (string-ascii 256)) (monthly-rent uint) (max-duration uint) (description (string-ascii 512)))
    (let (
        (property-id (get-next-property-id))
    )
        (asserts! (not (var-get contract-paused)) ERR-UNAUTHORIZED)
        (asserts! (> monthly-rent u0) ERR-INVALID-AMOUNT)
        (asserts! (and (>= max-duration MIN-LEASE-DURATION) (<= max-duration MAX-LEASE-DURATION)) ERR-INVALID-PARAMETERS)
        
        (map-set properties property-id {
            landlord: tx-sender,
            address: address,
            monthly-rent: monthly-rent,
            max-lease-duration: max-duration,
            description: description,
            is-available: true,
            created-at: stacks-block-height
        })
        
        (ok property-id)
    )
)

;; Apply for a lease with deposit payment
(define-public (apply-for-lease (property-id uint) (lease-duration uint))
    (let (
        (property-data (unwrap! (map-get? properties property-id) ERR-NOT-FOUND))
        (security-deposit (calculate-security-deposit (get monthly-rent property-data)))
        (total-deposit (+ (get monthly-rent property-data) security-deposit))
        (lease-id (get-next-lease-id))
    )
        (asserts! (not (var-get contract-paused)) ERR-UNAUTHORIZED)
        (asserts! (get is-available property-data) ERR-NOT-FOUND)
        (asserts! (and (>= lease-duration MIN-LEASE-DURATION) (<= lease-duration (get max-lease-duration property-data))) ERR-INVALID-PARAMETERS)
        
        ;; Transfer deposit to contract
        (try! (stx-transfer? total-deposit tx-sender (as-contract tx-sender)))
        
        ;; Create lease application
        (map-set lease-applications lease-id {
            property-id: property-id,
            tenant: tx-sender,
            proposed-duration: lease-duration,
            deposit-paid: total-deposit,
            status: "pending",
            applied-at: stacks-block-height
        })
        
        (ok lease-id)
    )
)

;; Approve lease application (landlord only)
(define-public (approve-lease (lease-id uint))
    (let (
        (application-data (unwrap! (map-get? lease-applications lease-id) ERR-NOT-FOUND))
        (property-data (unwrap! (map-get? properties (get property-id application-data)) ERR-NOT-FOUND))
        (lease-end-block (+ stacks-block-height (* (get proposed-duration application-data) u4320))) ;; Approx blocks per month
    )
        (asserts! (not (var-get contract-paused)) ERR-UNAUTHORIZED)
        (asserts! (is-eq tx-sender (get landlord property-data)) ERR-UNAUTHORIZED)
        (asserts! (is-eq (get status application-data) "pending") ERR-INVALID-PARAMETERS)
        
        ;; Update property availability
        (map-set properties (get property-id application-data)
            (merge property-data { is-available: false })
        )
        
        ;; Create active lease
        (map-set leases lease-id {
            property-id: (get property-id application-data),
            landlord: (get landlord property-data),
            tenant: (get tenant application-data),
            monthly-rent: (get monthly-rent property-data),
            lease-duration: (get proposed-duration application-data),
            security-deposit: (calculate-security-deposit (get monthly-rent property-data)),
            start-block: stacks-block-height,
            end-block: lease-end-block,
            status: "active",
            created-at: stacks-block-height
        })
        
        ;; Update application status
        (map-set lease-applications lease-id
            (merge application-data { status: "approved" })
        )
        
        ;; Set initial escrow balance
        (map-set escrow-balances lease-id (get deposit-paid application-data))
        
        ;; Create first milestone
        (let ((milestone-id (get-next-milestone-id)))
            (map-set milestones milestone-id {
                lease-id: lease-id,
                month: u1,
                description: "First month occupancy and property condition verification",
                is-verified: false,
                verified-by: none,
                verified-at: none,
                payment-released: false,
                due-block: (+ stacks-block-height u4320) ;; One month from start
            })
        )
        
        (ok lease-id)
    )
)

;; Create milestone for lease period
(define-public (create-milestone (lease-id uint) (month uint) (description (string-ascii 256)))
    (let (
        (lease-data (unwrap! (map-get? leases lease-id) ERR-NOT-FOUND))
        (milestone-id (get-next-milestone-id))
        (due-block (+ (get start-block lease-data) (* month u4320)))
    )
        (asserts! (not (var-get contract-paused)) ERR-UNAUTHORIZED)
        (asserts! (or 
            (is-eq tx-sender (get landlord lease-data))
            (is-eq tx-sender (get tenant lease-data))
        ) ERR-UNAUTHORIZED)
        (asserts! (is-lease-active lease-id) ERR-LEASE-NOT-ACTIVE)
        (asserts! (<= month (get lease-duration lease-data)) ERR-INVALID-PARAMETERS)
        
        (map-set milestones milestone-id {
            lease-id: lease-id,
            month: month,
            description: description,
            is-verified: false,
            verified-by: none,
            verified-at: none,
            payment-released: false,
            due-block: due-block
        })
        
        (ok milestone-id)
    )
)

;; Verify milestone completion
(define-public (verify-milestone (milestone-id uint))
    (let (
        (milestone-data (unwrap! (map-get? milestones milestone-id) ERR-NOT-FOUND))
        (lease-data (unwrap! (map-get? leases (get lease-id milestone-data)) ERR-NOT-FOUND))
    )
        (asserts! (not (var-get contract-paused)) ERR-UNAUTHORIZED)
        (asserts! (or 
            (is-eq tx-sender (get landlord lease-data))
            (is-eq tx-sender (get tenant lease-data))
        ) ERR-UNAUTHORIZED)
        (asserts! (not (get is-verified milestone-data)) ERR-MILESTONE-ALREADY-VERIFIED)
        (asserts! (is-lease-active (get lease-id milestone-data)) ERR-LEASE-NOT-ACTIVE)
        
        ;; Update milestone as verified
        (map-set milestones milestone-id
            (merge milestone-data {
                is-verified: true,
                verified-by: (some tx-sender),
                verified-at: (some stacks-block-height)
            })
        )
        
        (ok milestone-id)
    )
)

;; Release payment to landlord after milestone verification
(define-public (release-payment (milestone-id uint))
    (let (
        (milestone-data (unwrap! (map-get? milestones milestone-id) ERR-NOT-FOUND))
        (lease-data (unwrap! (map-get? leases (get lease-id milestone-data)) ERR-NOT-FOUND))
        (escrow-balance (default-to u0 (map-get? escrow-balances (get lease-id milestone-data))))
        (payment-amount (get monthly-rent lease-data))
    )
        (asserts! (not (var-get contract-paused)) ERR-UNAUTHORIZED)
        (asserts! (get is-verified milestone-data) ERR-MILESTONE-NOT-READY)
        (asserts! (not (get payment-released milestone-data)) ERR-MILESTONE-ALREADY-VERIFIED)
        (asserts! (>= escrow-balance payment-amount) ERR-INSUFFICIENT-BALANCE)
        
        ;; Transfer payment to landlord
        (try! (as-contract (stx-transfer? payment-amount tx-sender (get landlord lease-data))))
        
        ;; Update escrow balance
        (map-set escrow-balances (get lease-id milestone-data) (- escrow-balance payment-amount))
        
        ;; Mark payment as released
        (map-set milestones milestone-id
            (merge milestone-data { payment-released: true })
        )
        
        ;; Record payment history
        (map-set payment-history 
            { lease-id: (get lease-id milestone-data), month: (get month milestone-data) }
            {
                amount: payment-amount,
                paid-at: stacks-block-height,
                milestone-id: milestone-id,
                late-penalty: u0
            }
        )
        
        (ok payment-amount)
    )
)

;; Terminate lease early
(define-public (terminate-lease (lease-id uint))
    (let (
        (lease-data (unwrap! (map-get? leases lease-id) ERR-NOT-FOUND))
        (escrow-balance (default-to u0 (map-get? escrow-balances lease-id)))
    )
        (asserts! (not (var-get contract-paused)) ERR-UNAUTHORIZED)
        (asserts! (or 
            (is-eq tx-sender (get landlord lease-data))
            (is-eq tx-sender (get tenant lease-data))
        ) ERR-UNAUTHORIZED)
        (asserts! (is-eq (get status lease-data) "active") ERR-LEASE-NOT-ACTIVE)
        
        ;; Update lease status
        (map-set leases lease-id
            (merge lease-data { status: "terminated" })
        )
        
        ;; Return remaining escrow to tenant
        (if (> escrow-balance u0)
            (try! (as-contract (stx-transfer? escrow-balance tx-sender (get tenant lease-data))))
            true
        )
        
        ;; Make property available again
        (let ((property-data (unwrap! (map-get? properties (get property-id lease-data)) ERR-NOT-FOUND)))
            (map-set properties (get property-id lease-data)
                (merge property-data { is-available: true })
            )
        )
        
        (ok lease-id)
    )
)

;; Read-only functions

;; Get property details
(define-read-only (get-property (property-id uint))
    (map-get? properties property-id)
)

;; Get lease details
(define-read-only (get-lease (lease-id uint))
    (map-get? leases lease-id)
)

;; Get milestone details
(define-read-only (get-milestone (milestone-id uint))
    (map-get? milestones milestone-id)
)

;; Get escrow balance for lease
(define-read-only (get-escrow-balance (lease-id uint))
    (default-to u0 (map-get? escrow-balances lease-id))
)

;; Get lease application
(define-read-only (get-lease-application (lease-id uint))
    (map-get? lease-applications lease-id)
)

;; Administrative functions (contract owner only)

;; Pause contract in emergency
(define-public (pause-contract)
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
        (var-set contract-paused true)
        (ok true)
    )
)

;; Unpause contract
(define-public (unpause-contract)
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-UNAUTHORIZED)
        (var-set contract-paused false)
        (ok true)
    )
)
