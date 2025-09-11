;; Shared Infrastructure and Cost Optimization Smart Contract
;; Educational Blockchain Consortium
;; SPDX-License-Identifier: MIT

;; =============================================================================
;; CONSTANTS AND ERROR CODES
;; =============================================================================

(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u200))
(define-constant ERR_ALREADY_EXISTS (err u201))
(define-constant ERR_NOT_FOUND (err u202))
(define-constant ERR_INSUFFICIENT_BALANCE (err u203))
(define-constant ERR_INVALID_AMOUNT (err u204))
(define-constant ERR_RESOURCE_UNAVAILABLE (err u205))
(define-constant ERR_ALLOCATION_EXPIRED (err u206))
(define-constant ERR_INVALID_RESOURCE (err u207))
(define-constant ERR_PAYMENT_FAILED (err u208))
(define-constant ERR_USAGE_EXCEEDED (err u209))

;; Resource configuration
(define-constant MIN_RESOURCE_UNITS u1)
(define-constant MAX_RESOURCE_UNITS u1000)
(define-constant ALLOCATION_PERIOD u1440) ;; ~10 days in blocks
(define-constant COST_PER_UNIT u1000) ;; Base cost per resource unit
(define-constant SETTLEMENT_PERIOD u2016) ;; ~2 weeks in blocks

;; =============================================================================
;; DATA VARIABLES
;; =============================================================================

(define-data-var resource-counter uint u0)
(define-data-var allocation-counter uint u0)
(define-data-var total-revenue uint u0)
(define-data-var total-expenses uint u0)
(define-data-var settlement-counter uint u0)

;; =============================================================================
;; DATA MAPS
;; =============================================================================

;; Infrastructure resources registry
(define-map resources
    { resource-id: uint }
    {
        name: (string-ascii 50),
        resource-type: (string-ascii 30), ;; "compute", "storage", "network", "facility"
        owner: principal,
        total-capacity: uint,
        available-capacity: uint,
        cost-per-unit: uint,
        maintenance-cost: uint,
        active: bool,
        creation-block: uint
    }
)

;; Resource allocations
(define-map allocations
    { allocation-id: uint }
    {
        resource-id: uint,
        requester: principal,
        allocated-units: uint,
        start-block: uint,
        end-block: uint,
        total-cost: uint,
        usage-tracked: uint,
        status: (string-ascii 20), ;; "active", "completed", "cancelled"
        payment-status: (string-ascii 20) ;; "pending", "paid", "overdue"
    }
)

;; Institution balances and contributions
(define-map institution-accounts
    { institution: principal }
    {
        balance: uint,
        total-contributions: uint,
        total-usage-costs: uint,
        total-revenue-share: uint,
        last-settlement: uint,
        reputation-score: uint
    }
)

;; Usage tracking
(define-map usage-records
    { allocation-id: uint, tracking-period: uint }
    {
        units-used: uint,
        timestamp: uint,
        cost-incurred: uint,
        verified: bool
    }
)

;; Cost sharing calculations
(define-map cost-sharing
    { settlement-id: uint }
    {
        period-start: uint,
        period-end: uint,
        total-costs: uint,
        total-revenue: uint,
        participant-count: uint,
        distributed: bool,
        calculation-block: uint
    }
)

;; Revenue distribution records
(define-map revenue-distribution
    { settlement-id: uint, institution: principal }
    {
        usage-contribution: uint,
        revenue-share: uint,
        cost-responsibility: uint,
        net-settlement: int, ;; Can be positive (receive) or negative (pay)
        processed: bool
    }
)

;; Investment tracking
(define-map infrastructure-investments
    { investment-id: uint }
    {
        investor: principal,
        resource-id: uint,
        investment-amount: uint,
        expected-roi: uint,
        investment-block: uint,
        returns-claimed: uint,
        active: bool
    }
)

;; =============================================================================
;; PUBLIC FUNCTIONS - RESOURCE MANAGEMENT
;; =============================================================================

;; Register a new infrastructure resource
(define-public (register-resource 
    (name (string-ascii 50))
    (resource-type (string-ascii 30))
    (total-capacity uint)
    (cost-per-unit uint)
    (maintenance-cost uint)
    )
    (let ((resource-id (+ (var-get resource-counter) u1)))
        (asserts! (> (len name) u0) ERR_INVALID_RESOURCE)
        (asserts! (> total-capacity u0) ERR_INVALID_AMOUNT)
        (asserts! (> cost-per-unit u0) ERR_INVALID_AMOUNT)
        
        ;; Register resource
        (map-set resources
            { resource-id: resource-id }
            {
                name: name,
                resource-type: resource-type,
                owner: tx-sender,
                total-capacity: total-capacity,
                available-capacity: total-capacity,
                cost-per-unit: cost-per-unit,
                maintenance-cost: maintenance-cost,
                active: true,
                creation-block: block-height
            }
        )
        
        ;; Update counter
        (var-set resource-counter resource-id)
        
        ;; Initialize owner account if needed
        (if (is-none (map-get? institution-accounts { institution: tx-sender }))
            (map-set institution-accounts
                { institution: tx-sender }
                {
                    balance: u0,
                    total-contributions: u0,
                    total-usage-costs: u0,
                    total-revenue-share: u0,
                    last-settlement: block-height,
                    reputation-score: u100
                }
            )
            true
        )
        
        (ok resource-id)
    )
)

;; Request resource allocation
(define-public (request-resource-allocation 
    (resource-id uint)
    (requested-units uint)
    (duration-blocks uint)
    )
    (let 
        (
            (resource (unwrap! (map-get? resources { resource-id: resource-id }) ERR_NOT_FOUND))
            (allocation-id (+ (var-get allocation-counter) u1))
            (total-cost (* requested-units (get cost-per-unit resource) (/ duration-blocks u144)))
        )
        (asserts! (get active resource) ERR_RESOURCE_UNAVAILABLE)
        (asserts! (and (>= requested-units MIN_RESOURCE_UNITS) (<= requested-units MAX_RESOURCE_UNITS)) ERR_INVALID_AMOUNT)
        (asserts! (>= (get available-capacity resource) requested-units) ERR_RESOURCE_UNAVAILABLE)
        (asserts! (> duration-blocks u0) ERR_INVALID_AMOUNT)
        
        ;; Create allocation
        (map-set allocations
            { allocation-id: allocation-id }
            {
                resource-id: resource-id,
                requester: tx-sender,
                allocated-units: requested-units,
                start-block: block-height,
                end-block: (+ block-height duration-blocks),
                total-cost: total-cost,
                usage-tracked: u0,
                status: "active",
                payment-status: "pending"
            }
        )
        
        ;; Update resource availability
        (map-set resources
            { resource-id: resource-id }
            (merge resource { available-capacity: (- (get available-capacity resource) requested-units) })
        )
        
        ;; Update counter
        (var-set allocation-counter allocation-id)
        
        ;; Initialize requester account if needed
        (if (is-none (map-get? institution-accounts { institution: tx-sender }))
            (map-set institution-accounts
                { institution: tx-sender }
                {
                    balance: u0,
                    total-contributions: u0,
                    total-usage-costs: u0,
                    total-revenue-share: u0,
                    last-settlement: block-height,
                    reputation-score: u100
                }
            )
            true
        )
        
        (ok allocation-id)
    )
)

;; Record usage for an allocation
(define-public (record-usage 
    (allocation-id uint)
    (units-used uint)
    (tracking-period uint)
    )
    (let 
        (
            (allocation (unwrap! (map-get? allocations { allocation-id: allocation-id }) ERR_NOT_FOUND))
            (resource (unwrap! (map-get? resources { resource-id: (get resource-id allocation) }) ERR_NOT_FOUND))
        )
        (asserts! (or (is-eq tx-sender (get requester allocation)) (is-eq tx-sender (get owner resource))) ERR_NOT_AUTHORIZED)
        (asserts! (is-eq (get status allocation) "active") ERR_ALLOCATION_EXPIRED)
        (asserts! (<= block-height (get end-block allocation)) ERR_ALLOCATION_EXPIRED)
        (asserts! (<= units-used (get allocated-units allocation)) ERR_USAGE_EXCEEDED)
        
        (let ((cost-incurred (* units-used (get cost-per-unit resource))))
            ;; Record usage
            (map-set usage-records
                { allocation-id: allocation-id, tracking-period: tracking-period }
                {
                    units-used: units-used,
                    timestamp: block-height,
                    cost-incurred: cost-incurred,
                    verified: false
                }
            )
            
            ;; Update allocation usage tracking
            (map-set allocations
                { allocation-id: allocation-id }
                (merge allocation { usage-tracked: (+ (get usage-tracked allocation) units-used) })
            )
            
            (ok true)
        )
    )
)

;; =============================================================================
;; PUBLIC FUNCTIONS - PAYMENT AND SETTLEMENT
;; =============================================================================

;; Process payment for resource usage
(define-public (process-payment (allocation-id uint))
    (let 
        (
            (allocation (unwrap! (map-get? allocations { allocation-id: allocation-id }) ERR_NOT_FOUND))
            (requester-account (unwrap! (map-get? institution-accounts { institution: (get requester allocation) }) ERR_NOT_FOUND))
        )
        (asserts! (is-eq tx-sender (get requester allocation)) ERR_NOT_AUTHORIZED)
        (asserts! (is-eq (get payment-status allocation) "pending") ERR_PAYMENT_FAILED)
        (asserts! (>= (get balance requester-account) (get total-cost allocation)) ERR_INSUFFICIENT_BALANCE)
        
        ;; Process payment
        (map-set institution-accounts
            { institution: (get requester allocation) }
            (merge requester-account 
                {
                    balance: (- (get balance requester-account) (get total-cost allocation)),
                    total-usage-costs: (+ (get total-usage-costs requester-account) (get total-cost allocation))
                }
            )
        )
        
        ;; Update payment status
        (map-set allocations
            { allocation-id: allocation-id }
            (merge allocation { payment-status: "paid" })
        )
        
        ;; Update total revenue
        (var-set total-revenue (+ (var-get total-revenue) (get total-cost allocation)))
        
        (ok true)
    )
)

;; Add funds to institution account
(define-public (add-funds (amount uint))
    (let ((account (default-to 
        {
            balance: u0,
            total-contributions: u0,
            total-usage-costs: u0,
            total-revenue-share: u0,
            last-settlement: block-height,
            reputation-score: u100
        }
        (map-get? institution-accounts { institution: tx-sender })
    )))
        (asserts! (> amount u0) ERR_INVALID_AMOUNT)
        
        ;; Update account balance and contributions
        (map-set institution-accounts
            { institution: tx-sender }
            (merge account 
                {
                    balance: (+ (get balance account) amount),
                    total-contributions: (+ (get total-contributions account) amount)
                }
            )
        )
        
        (ok true)
    )
)

;; Calculate and distribute revenue sharing
(define-public (process-settlement-period (period-start uint) (period-end uint))
    (let 
        (
            (settlement-id (+ (var-get settlement-counter) u1))
            (current-total-costs (var-get total-expenses))
            (current-total-revenue (var-get total-revenue))
        )
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
        (asserts! (< period-start period-end) ERR_INVALID_AMOUNT)
        (asserts! (< period-end block-height) ERR_INVALID_AMOUNT)
        
        ;; Create settlement record
        (map-set cost-sharing
            { settlement-id: settlement-id }
            {
                period-start: period-start,
                period-end: period-end,
                total-costs: current-total-costs,
                total-revenue: current-total-revenue,
                participant-count: u0,
                distributed: false,
                calculation-block: block-height
            }
        )
        
        ;; Update settlement counter
        (var-set settlement-counter settlement-id)
        
        ;; Reset counters for next period
        (var-set total-revenue u0)
        (var-set total-expenses u0)
        
        (ok settlement-id)
    )
)

;; =============================================================================
;; PUBLIC FUNCTIONS - INVESTMENT TRACKING
;; =============================================================================

;; Invest in infrastructure development
(define-public (invest-in-infrastructure 
    (resource-id uint)
    (investment-amount uint)
    (expected-roi uint)
    )
    (let 
        (
            (resource (unwrap! (map-get? resources { resource-id: resource-id }) ERR_NOT_FOUND))
            (investor-account (unwrap! (map-get? institution-accounts { institution: tx-sender }) ERR_NOT_FOUND))
            (investment-id (+ (var-get resource-counter) u1000))
        )
        (asserts! (get active resource) ERR_RESOURCE_UNAVAILABLE)
        (asserts! (> investment-amount u0) ERR_INVALID_AMOUNT)
        (asserts! (>= (get balance investor-account) investment-amount) ERR_INSUFFICIENT_BALANCE)
        
        ;; Record investment
        (map-set infrastructure-investments
            { investment-id: investment-id }
            {
                investor: tx-sender,
                resource-id: resource-id,
                investment-amount: investment-amount,
                expected-roi: expected-roi,
                investment-block: block-height,
                returns-claimed: u0,
                active: true
            }
        )
        
        ;; Deduct investment from balance
        (map-set institution-accounts
            { institution: tx-sender }
            (merge investor-account { balance: (- (get balance investor-account) investment-amount) })
        )
        
        ;; Add to total expenses
        (var-set total-expenses (+ (var-get total-expenses) investment-amount))
        
        (ok investment-id)
    )
)

;; =============================================================================
;; READ-ONLY FUNCTIONS
;; =============================================================================

;; Get resource information
(define-read-only (get-resource-info (resource-id uint))
    (map-get? resources { resource-id: resource-id })
)

;; Get allocation details
(define-read-only (get-allocation-info (allocation-id uint))
    (map-get? allocations { allocation-id: allocation-id })
)

;; Get institution account details
(define-read-only (get-account-info (institution principal))
    (map-get? institution-accounts { institution: institution })
)

;; Get usage record
(define-read-only (get-usage-record (allocation-id uint) (tracking-period uint))
    (map-get? usage-records { allocation-id: allocation-id, tracking-period: tracking-period })
)

;; Get cost sharing information
(define-read-only (get-settlement-info (settlement-id uint))
    (map-get? cost-sharing { settlement-id: settlement-id })
)

;; Get system statistics
(define-read-only (get-system-stats)
    {
        total-resources: (var-get resource-counter),
        total-allocations: (var-get allocation-counter),
        total-revenue: (var-get total-revenue),
        total-expenses: (var-get total-expenses),
        total-settlements: (var-get settlement-counter)
    }
)

;; Check resource availability
(define-read-only (check-resource-availability (resource-id uint))
    (match (map-get? resources { resource-id: resource-id })
        resource (if (get active resource) (get available-capacity resource) u0)
        u0
    )
)

;; Calculate estimated cost
(define-read-only (estimate-allocation-cost (resource-id uint) (units uint) (duration-blocks uint))
    (match (map-get? resources { resource-id: resource-id })
        resource (* units (get cost-per-unit resource) (/ duration-blocks u144))
        u0
    )
)


;; title: shared-infrastructure-and-cost-optimization
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

