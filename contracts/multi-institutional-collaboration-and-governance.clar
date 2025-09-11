;; Multi-Institutional Collaboration and Governance Smart Contract
;; Educational Blockchain Consortium
;; SPDX-License-Identifier: MIT

;; =============================================================================
;; CONSTANTS AND ERROR CODES
;; =============================================================================

(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u100))
(define-constant ERR_ALREADY_EXISTS (err u101))
(define-constant ERR_NOT_FOUND (err u102))
(define-constant ERR_INSUFFICIENT_STAKE (err u103))
(define-constant ERR_INVALID_PROPOSAL (err u104))
(define-constant ERR_VOTING_CLOSED (err u105))
(define-constant ERR_ALREADY_VOTED (err u106))
(define-constant ERR_INVALID_VOTE (err u107))
(define-constant ERR_PROPOSAL_NOT_ACTIVE (err u108))
(define-constant ERR_MINIMUM_VOTE_THRESHOLD (err u109))

;; Governance configuration
(define-constant MINIMUM_STAKE u1000000) ;; 1 STX
(define-constant VOTING_PERIOD u144) ;; ~24 hours in blocks
(define-constant QUORUM_THRESHOLD u60) ;; 60% participation required
(define-constant APPROVAL_THRESHOLD u51) ;; 51% approval required
(define-constant MAX_PROPOSAL_LENGTH u500)

;; =============================================================================
;; DATA VARIABLES
;; =============================================================================

(define-data-var proposal-counter uint u0)
(define-data-var total-institutions uint u0)
(define-data-var total-voting-weight uint u0)

;; =============================================================================
;; DATA MAPS
;; =============================================================================

;; Institution registry
(define-map institutions
    { institution-id: principal }
    {
        name: (string-ascii 100),
        verified: bool,
        voting-weight: uint,
        contribution-score: uint,
        join-block: uint,
        active: bool
    }
)

;; Institutional membership status
(define-map membership-applications
    { applicant: principal }
    {
        institution-name: (string-ascii 100),
        application-block: uint,
        stake-amount: uint,
        status: (string-ascii 20), ;; "pending", "approved", "rejected"
        reviewer: (optional principal)
    }
)

;; Governance proposals
(define-map proposals
    { proposal-id: uint }
    {
        proposer: principal,
        title: (string-ascii 100),
        description: (string-ascii 500),
        proposal-type: (string-ascii 50), ;; "policy", "technical", "financial", "membership"
        stake-amount: uint,
        start-block: uint,
        end-block: uint,
        votes-for: uint,
        votes-against: uint,
        total-participants: uint,
        status: (string-ascii 20), ;; "active", "passed", "rejected", "executed"
        execution-block: (optional uint)
    }
)

;; Individual votes on proposals
(define-map votes
    { proposal-id: uint, voter: principal }
    {
        vote: bool, ;; true = for, false = against
        voting-weight: uint,
        vote-block: uint,
        rationale: (optional (string-ascii 200))
    }
)

;; Delegation relationships
(define-map delegations
    { delegator: principal }
    {
        delegate: principal,
        delegation-block: uint,
        active: bool
    }
)

;; Committee memberships
(define-map committees
    { committee-id: uint }
    {
        name: (string-ascii 50),
        chair: principal,
        members: (list 10 principal),
        purpose: (string-ascii 200),
        active: bool
    }
)

;; =============================================================================
;; PUBLIC FUNCTIONS - INSTITUTION MANAGEMENT
;; =============================================================================

;; Apply for consortium membership
(define-public (apply-for-membership (institution-name (string-ascii 100)) (stake-amount uint))
    (let ((applicant tx-sender))
        (asserts! (>= stake-amount MINIMUM_STAKE) ERR_INSUFFICIENT_STAKE)
        (asserts! (is-none (map-get? membership-applications {applicant: applicant})) ERR_ALREADY_EXISTS)
        (asserts! (> (len institution-name) u0) ERR_INVALID_PROPOSAL)
        
        ;; Record the application
        (map-set membership-applications
            {applicant: applicant}
            {
                institution-name: institution-name,
                application-block: block-height,
                stake-amount: stake-amount,
                status: "pending",
                reviewer: none
            }
        )
        
        (ok true)
    )
)

;; Approve or reject membership application (admin only)
(define-public (review-membership-application (applicant principal) (approved bool) (voting-weight uint))
    (let ((application (unwrap! (map-get? membership-applications {applicant: applicant}) ERR_NOT_FOUND)))
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
        (asserts! (is-eq (get status application) "pending") ERR_INVALID_PROPOSAL)
        
        (if approved
            (begin
                ;; Approve membership
                (map-set institutions
                    {institution-id: applicant}
                    {
                        name: (get institution-name application),
                        verified: true,
                        voting-weight: voting-weight,
                        contribution-score: u100,
                        join-block: block-height,
                        active: true
                    }
                )
                (var-set total-institutions (+ (var-get total-institutions) u1))
                (var-set total-voting-weight (+ (var-get total-voting-weight) voting-weight))
                (map-set membership-applications
                    {applicant: applicant}
                    (merge application {status: "approved", reviewer: (some tx-sender)})
                )
            )
            ;; Reject membership
            (map-set membership-applications
                {applicant: applicant}
                (merge application {status: "rejected", reviewer: (some tx-sender)})
            )
        )
        
        (ok approved)
    )
)

;; Update institution information
(define-public (update-institution-info (new-name (string-ascii 100)))
    (let ((institution (unwrap! (map-get? institutions {institution-id: tx-sender}) ERR_NOT_AUTHORIZED)))
        (asserts! (get active institution) ERR_NOT_AUTHORIZED)
        (asserts! (> (len new-name) u0) ERR_INVALID_PROPOSAL)
        
        (map-set institutions
            {institution-id: tx-sender}
            (merge institution {name: new-name})
        )
        
        (ok true)
    )
)

;; =============================================================================
;; PUBLIC FUNCTIONS - GOVERNANCE
;; =============================================================================

;; Submit a governance proposal
(define-public (submit-proposal 
    (title (string-ascii 100)) 
    (description (string-ascii 500))
    (proposal-type (string-ascii 50))
    (stake-amount uint)
    )
    (let 
        (
            (proposer tx-sender)
            (proposal-id (+ (var-get proposal-counter) u1))
            (institution (unwrap! (map-get? institutions {institution-id: proposer}) ERR_NOT_AUTHORIZED))
        )
        (asserts! (get active institution) ERR_NOT_AUTHORIZED)
        (asserts! (>= stake-amount MINIMUM_STAKE) ERR_INSUFFICIENT_STAKE)
        (asserts! (and (> (len title) u0) (<= (len title) u100)) ERR_INVALID_PROPOSAL)
        (asserts! (and (> (len description) u0) (<= (len description) MAX_PROPOSAL_LENGTH)) ERR_INVALID_PROPOSAL)
        
        ;; Create proposal
        (map-set proposals
            {proposal-id: proposal-id}
            {
                proposer: proposer,
                title: title,
                description: description,
                proposal-type: proposal-type,
                stake-amount: stake-amount,
                start-block: block-height,
                end-block: (+ block-height VOTING_PERIOD),
                votes-for: u0,
                votes-against: u0,
                total-participants: u0,
                status: "active",
                execution-block: none
            }
        )
        
        ;; Update counter
        (var-set proposal-counter proposal-id)
        
        (ok proposal-id)
    )
)

;; Cast vote on a proposal
(define-public (cast-vote (proposal-id uint) (vote bool) (rationale (optional (string-ascii 200))))
    (let 
        (
            (voter tx-sender)
            (proposal (unwrap! (map-get? proposals {proposal-id: proposal-id}) ERR_NOT_FOUND))
            (institution (unwrap! (map-get? institutions {institution-id: voter}) ERR_NOT_AUTHORIZED))
            (voting-weight (get voting-weight institution))
        )
        (asserts! (get active institution) ERR_NOT_AUTHORIZED)
        (asserts! (is-eq (get status proposal) "active") ERR_PROPOSAL_NOT_ACTIVE)
        (asserts! (<= block-height (get end-block proposal)) ERR_VOTING_CLOSED)
        (asserts! (is-none (map-get? votes {proposal-id: proposal-id, voter: voter})) ERR_ALREADY_VOTED)
        
        ;; Record vote
        (map-set votes
            {proposal-id: proposal-id, voter: voter}
            {
                vote: vote,
                voting-weight: voting-weight,
                vote-block: block-height,
                rationale: rationale
            }
        )
        
        ;; Update proposal vote counts
        (map-set proposals
            {proposal-id: proposal-id}
            (merge proposal
                {
                    votes-for: (if vote (+ (get votes-for proposal) voting-weight) (get votes-for proposal)),
                    votes-against: (if vote (get votes-against proposal) (+ (get votes-against proposal) voting-weight)),
                    total-participants: (+ (get total-participants proposal) u1)
                }
            )
        )
        
        (ok true)
    )
)

;; Finalize proposal after voting period
(define-public (finalize-proposal (proposal-id uint))
    (let 
        (
            (proposal (unwrap! (map-get? proposals {proposal-id: proposal-id}) ERR_NOT_FOUND))
            (total-votes (+ (get votes-for proposal) (get votes-against proposal)))
            (participation-rate (* (/ total-votes (var-get total-voting-weight)) u100))
            (approval-rate (if (> total-votes u0) (* (/ (get votes-for proposal) total-votes) u100) u0))
        )
        (asserts! (is-eq (get status proposal) "active") ERR_PROPOSAL_NOT_ACTIVE)
        (asserts! (> block-height (get end-block proposal)) ERR_VOTING_CLOSED)
        
        ;; Check if proposal passes
        (let ((proposal-passed (and 
            (>= participation-rate QUORUM_THRESHOLD)
            (>= approval-rate APPROVAL_THRESHOLD)
        )))
            (map-set proposals
                {proposal-id: proposal-id}
                (merge proposal
                    {
                        status: (if proposal-passed "passed" "rejected"),
                        execution-block: (if proposal-passed (some block-height) none)
                    }
                )
            )
            
            (ok proposal-passed)
        )
    )
)

;; =============================================================================
;; READ-ONLY FUNCTIONS
;; =============================================================================

;; Get institution details
(define-read-only (get-institution-info (institution-id principal))
    (map-get? institutions {institution-id: institution-id})
)

;; Get proposal details
(define-read-only (get-proposal-info (proposal-id uint))
    (map-get? proposals {proposal-id: proposal-id})
)

;; Get vote details
(define-read-only (get-vote-info (proposal-id uint) (voter principal))
    (map-get? votes {proposal-id: proposal-id, voter: voter})
)

;; Get membership application status
(define-read-only (get-application-status (applicant principal))
    (map-get? membership-applications {applicant: applicant})
)

;; Get current proposal counter
(define-read-only (get-proposal-counter)
    (var-get proposal-counter)
)

;; Get consortium statistics
(define-read-only (get-consortium-stats)
    {
        total-institutions: (var-get total-institutions),
        total-voting-weight: (var-get total-voting-weight),
        total-proposals: (var-get proposal-counter)
    }
)

;; Check if address is verified institution
(define-read-only (is-verified-institution (address principal))
    (match (map-get? institutions {institution-id: address})
        institution (and (get verified institution) (get active institution))
        false
    )
)

;; Get voting power of an institution
(define-read-only (get-voting-power (institution-id principal))
    (match (map-get? institutions {institution-id: institution-id})
        institution (if (get active institution) (get voting-weight institution) u0)
        u0
    )
)


;; title: multi-institutional-collaboration-and-governance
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

