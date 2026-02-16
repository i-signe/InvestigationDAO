;; title: InvestigationDAO
;; version: 1.0.0
;; summary: Scholarly capital governance platform for academic investigation prioritization
;; description: A DAO enabling proposal scoring, peer review voting, and transparent
;;              subsidy distribution for academic research funding.

;; ============================================================
;; CONSTANTS
;; ============================================================

;; Contract deployer / administrator
(define-constant CONTRACT_OWNER tx-sender)

;; Error codes
(define-constant ERR_NOT_AUTHORIZED (err u1000))
(define-constant ERR_ALREADY_MEMBER (err u1001))
(define-constant ERR_NOT_MEMBER (err u1002))
(define-constant ERR_PROPOSAL_NOT_FOUND (err u1003))
(define-constant ERR_ALREADY_VOTED (err u1004))
(define-constant ERR_VOTING_CLOSED (err u1005))
(define-constant ERR_VOTING_STILL_OPEN (err u1006))
(define-constant ERR_INVALID_SCORE (err u1007))
(define-constant ERR_ALREADY_REVIEWED (err u1008))
(define-constant ERR_INSUFFICIENT_FUNDS (err u1009))
(define-constant ERR_PROPOSAL_ALREADY_FUNDED (err u1010))
(define-constant ERR_PROPOSAL_NOT_APPROVED (err u1011))
(define-constant ERR_INVALID_AMOUNT (err u1012))
(define-constant ERR_CANNOT_REVIEW_OWN (err u1013))
(define-constant ERR_MIN_REVIEWS_NOT_MET (err u1014))
(define-constant ERR_INVALID_INPUT (err u1015))

;; Proposal status values
(define-constant STATUS_OPEN u0)
(define-constant STATUS_UNDER_REVIEW u1)
(define-constant STATUS_APPROVED u2)
(define-constant STATUS_REJECTED u3)
(define-constant STATUS_FUNDED u4)

;; Governance parameters
(define-constant VOTING_DURATION u144)          ;; ~1 day in blocks (144 blocks)
(define-constant APPROVAL_THRESHOLD u60)        ;; 60% votes required for approval
(define-constant MIN_PEER_REVIEWS u2)           ;; Minimum peer reviews before vote
(define-constant MAX_SCORE u100)                ;; Maximum peer review score
(define-constant MIN_REVIEW_SCORE_AVG u50)      ;; Minimum average review score to proceed

;; ============================================================
;; DATA VARIABLES
;; ============================================================

;; Auto-incrementing proposal counter
(define-data-var proposal-counter uint u0)

;; Treasury balance tracking
(define-data-var treasury-balance uint u0)

;; Total DAO member count
(define-data-var member-count uint u0)

;; ============================================================
;; DATA MAPS
;; ============================================================

;; DAO Membership registry
(define-map members
  principal
  {
    joined-at: uint,
    reputation: uint
  }
)

;; Research proposals
(define-map proposals
  uint  ;; proposal-id
  {
    proposer: principal,
    title: (string-ascii 80),
    description: (string-ascii 256),
    funding-amount: uint,
    status: uint,
    created-at: uint,
    voting-ends-at: uint,
    votes-for: uint,
    votes-against: uint,
    total-voters: uint,
    review-count: uint,
    review-score-sum: uint,
    funded: bool
  }
)

;; Tracks whether a member has voted on a specific proposal
(define-map votes
  { proposal-id: uint, voter: principal }
  { in-favor: bool }
)

;; Tracks peer reviews submitted for proposals
(define-map peer-reviews
  { proposal-id: uint, reviewer: principal }
  {
    score: uint,
    comments: (string-ascii 256),
    reviewed-at: uint
  }
)

;; ============================================================
;; PRIVATE FUNCTIONS
;; ============================================================

;; Check if caller is a registered DAO member
(define-private (is-member (account principal))
  (is-some (map-get? members account))
)

;; Check if a proposal exists
(define-private (is-valid-proposal (proposal-id uint))
  (is-some (map-get? proposals proposal-id))
)

;; ============================================================
;; PUBLIC FUNCTIONS - MEMBERSHIP
;; ============================================================

;; Join the DAO as a member
(define-public (join-dao)
  (let
    (
      (caller tx-sender)
    )
    (asserts! (not (is-member caller)) ERR_ALREADY_MEMBER)
    (map-set members caller
      {
        joined-at: stacks-block-height,
        reputation: u0
      }
    )
    (var-set member-count (+ (var-get member-count) u1))
    (ok true)
  )
)

;; ============================================================
;; PUBLIC FUNCTIONS - TREASURY
;; ============================================================

;; Deposit STX into the DAO treasury
(define-public (deposit-to-treasury (amount uint))
  (begin
    (asserts! (> amount u0) ERR_INVALID_AMOUNT)
    (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))
    (var-set treasury-balance (+ (var-get treasury-balance) amount))
    (ok amount)
  )
)

;; ============================================================
;; PUBLIC FUNCTIONS - PROPOSALS
;; ============================================================

;; Submit a new research proposal
(define-public (submit-proposal
    (title (string-ascii 80))
    (description (string-ascii 256))
    (funding-amount uint)
  )
  (let
    (
      (caller tx-sender)
      (new-id (+ (var-get proposal-counter) u1))
    )
    ;; Must be a DAO member
    (asserts! (is-member caller) ERR_NOT_MEMBER)
    ;; Funding amount must be positive
    (asserts! (> funding-amount u0) ERR_INVALID_AMOUNT)
    ;; Title must not be empty
    (asserts! (> (len title) u0) ERR_INVALID_INPUT)

    (map-set proposals new-id
      {
        proposer: caller,
        title: title,
        description: description,
        funding-amount: funding-amount,
        status: STATUS_OPEN,
        created-at: stacks-block-height,
        voting-ends-at: u0,
        votes-for: u0,
        votes-against: u0,
        total-voters: u0,
        review-count: u0,
        review-score-sum: u0,
        funded: false
      }
    )
    (var-set proposal-counter new-id)
    (ok new-id)
  )
)

;; ============================================================
;; PUBLIC FUNCTIONS - PEER REVIEW
;; ============================================================

;; Submit a peer review score and comments for a proposal
(define-public (submit-peer-review
    (proposal-id uint)
    (score uint)
    (comments (string-ascii 256))
  )
  (let
    (
      (caller tx-sender)
      (proposal (unwrap! (map-get? proposals proposal-id) ERR_PROPOSAL_NOT_FOUND))
    )
    ;; Must be a DAO member
    (asserts! (is-member caller) ERR_NOT_MEMBER)
    ;; Cannot review own proposal
    (asserts! (not (is-eq caller (get proposer proposal))) ERR_CANNOT_REVIEW_OWN)
    ;; Proposal must be in OPEN status
    (asserts! (is-eq (get status proposal) STATUS_OPEN) ERR_VOTING_CLOSED)
    ;; Score must be within valid range (1-100)
    (asserts! (and (>= score u1) (<= score MAX_SCORE)) ERR_INVALID_SCORE)
    ;; Must not have already reviewed this proposal
    (asserts! (is-none (map-get? peer-reviews { proposal-id: proposal-id, reviewer: caller }))
              ERR_ALREADY_REVIEWED)

    ;; Store the review
    (map-set peer-reviews
      { proposal-id: proposal-id, reviewer: caller }
      {
        score: score,
        comments: comments,
        reviewed-at: stacks-block-height
      }
    )

    ;; Update proposal review aggregates
    (map-set proposals proposal-id
      (merge proposal
        {
          review-count: (+ (get review-count proposal) u1),
          review-score-sum: (+ (get review-score-sum proposal) score)
        }
      )
    )

    ;; Increase reviewer reputation
    (match (map-get? members caller)
      member-data
        (map-set members caller
          (merge member-data { reputation: (+ (get reputation member-data) u1) })
        )
      false
    )

    (ok true)
  )
)

;; ============================================================
;; PUBLIC FUNCTIONS - VOTING LIFECYCLE
;; ============================================================

;; Advance a proposal from OPEN to UNDER_REVIEW (starts voting period)
;; Requires minimum peer reviews and adequate average score
(define-public (advance-to-voting (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) ERR_PROPOSAL_NOT_FOUND))
      (avg-score (if (> (get review-count proposal) u0)
                   (/ (get review-score-sum proposal) (get review-count proposal))
                   u0))
    )
    ;; Only the contract owner or the proposer can advance
    (asserts! (or (is-eq tx-sender CONTRACT_OWNER)
                  (is-eq tx-sender (get proposer proposal)))
              ERR_NOT_AUTHORIZED)
    ;; Must still be in OPEN status
    (asserts! (is-eq (get status proposal) STATUS_OPEN) ERR_VOTING_CLOSED)
    ;; Must meet minimum peer review count
    (asserts! (>= (get review-count proposal) MIN_PEER_REVIEWS) ERR_MIN_REVIEWS_NOT_MET)
    ;; Must meet minimum average review score
    (asserts! (>= avg-score MIN_REVIEW_SCORE_AVG) ERR_INVALID_SCORE)

    (map-set proposals proposal-id
      (merge proposal
        {
          status: STATUS_UNDER_REVIEW,
          voting-ends-at: (+ stacks-block-height VOTING_DURATION)
        }
      )
    )
    (ok true)
  )
)

;; Cast a vote on a proposal under review
(define-public (cast-vote (proposal-id uint) (in-favor bool))
  (let
    (
      (caller tx-sender)
      (proposal (unwrap! (map-get? proposals proposal-id) ERR_PROPOSAL_NOT_FOUND))
    )
    ;; Must be a DAO member
    (asserts! (is-member caller) ERR_NOT_MEMBER)
    ;; Proposal must be in UNDER_REVIEW status
    (asserts! (is-eq (get status proposal) STATUS_UNDER_REVIEW) ERR_VOTING_CLOSED)
    ;; Voting window must still be open
    (asserts! (<= stacks-block-height (get voting-ends-at proposal)) ERR_VOTING_CLOSED)
    ;; Must not have already voted
    (asserts! (is-none (map-get? votes { proposal-id: proposal-id, voter: caller }))
              ERR_ALREADY_VOTED)

    ;; Record vote
    (map-set votes
      { proposal-id: proposal-id, voter: caller }
      { in-favor: in-favor }
    )

    ;; Update tally
    (map-set proposals proposal-id
      (merge proposal
        {
          votes-for: (if in-favor (+ (get votes-for proposal) u1) (get votes-for proposal)),
          votes-against: (if in-favor (get votes-against proposal) (+ (get votes-against proposal) u1)),
          total-voters: (+ (get total-voters proposal) u1)
        }
      )
    )
    (ok true)
  )
)

;; Finalize a proposal after voting period ends
(define-public (finalize-proposal (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) ERR_PROPOSAL_NOT_FOUND))
      (total (get total-voters proposal))
      (votes-for (get votes-for proposal))
      ;; Calculate approval percentage (multiply first to avoid integer truncation)
      (approval-pct (if (> total u0) (/ (* votes-for u100) total) u0))
    )
    ;; Must be in UNDER_REVIEW status
    (asserts! (is-eq (get status proposal) STATUS_UNDER_REVIEW) ERR_VOTING_CLOSED)
    ;; Voting period must have ended
    (asserts! (> stacks-block-height (get voting-ends-at proposal)) ERR_VOTING_STILL_OPEN)

    (if (>= approval-pct APPROVAL_THRESHOLD)
      ;; Approved
      (begin
        (map-set proposals proposal-id
          (merge proposal { status: STATUS_APPROVED })
        )
        (ok STATUS_APPROVED)
      )
      ;; Rejected
      (begin
        (map-set proposals proposal-id
          (merge proposal { status: STATUS_REJECTED })
        )
        (ok STATUS_REJECTED)
      )
    )
  )
)

;; ============================================================
;; PUBLIC FUNCTIONS - SUBSIDY DISTRIBUTION
;; ============================================================

;; Distribute subsidy funds to an approved proposal's proposer
(define-public (distribute-subsidy (proposal-id uint))
  (let
    (
      (proposal (unwrap! (map-get? proposals proposal-id) ERR_PROPOSAL_NOT_FOUND))
      (amount (get funding-amount proposal))
      (recipient (get proposer proposal))
    )
    ;; Only contract owner can distribute
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
    ;; Proposal must be approved
    (asserts! (is-eq (get status proposal) STATUS_APPROVED) ERR_PROPOSAL_NOT_APPROVED)
    ;; Must not have been funded already
    (asserts! (not (get funded proposal)) ERR_PROPOSAL_ALREADY_FUNDED)
    ;; Treasury must have sufficient balance
    (asserts! (>= (var-get treasury-balance) amount) ERR_INSUFFICIENT_FUNDS)

    ;; Transfer STX from contract to recipient
    (try! (as-contract (stx-transfer? amount tx-sender recipient)))

    ;; Update treasury and proposal state
    (var-set treasury-balance (- (var-get treasury-balance) amount))
    (map-set proposals proposal-id
      (merge proposal
        {
          status: STATUS_FUNDED,
          funded: true
        }
      )
    )
    (ok amount)
  )
)

;; ============================================================
;; READ-ONLY FUNCTIONS
;; ============================================================

;; Get proposal details
(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals proposal-id)
)

;; Get member info
(define-read-only (get-member (account principal))
  (map-get? members account)
)

;; Check if an account is a DAO member
(define-read-only (check-membership (account principal))
  (ok (is-member account))
)

;; Get the total number of proposals
(define-read-only (get-proposal-count)
  (ok (var-get proposal-counter))
)

;; Get the current treasury balance
(define-read-only (get-treasury-balance)
  (ok (var-get treasury-balance))
)

;; Get total member count
(define-read-only (get-member-count)
  (ok (var-get member-count))
)

;; Get a peer review for a given proposal and reviewer
(define-read-only (get-peer-review (proposal-id uint) (reviewer principal))
  (map-get? peer-reviews { proposal-id: proposal-id, reviewer: reviewer })
)

;; Check if a member has voted on a proposal
(define-read-only (get-vote (proposal-id uint) (voter principal))
  (map-get? votes { proposal-id: proposal-id, voter: voter })
)

;; Calculate the current average review score for a proposal
(define-read-only (get-average-review-score (proposal-id uint))
  (match (map-get? proposals proposal-id)
    proposal
      (if (> (get review-count proposal) u0)
        (ok (/ (get review-score-sum proposal) (get review-count proposal)))
        (ok u0)
      )
    ERR_PROPOSAL_NOT_FOUND
  )
)

;; Get the current voting status / approval percentage for a proposal
(define-read-only (get-voting-status (proposal-id uint))
  (match (map-get? proposals proposal-id)
    proposal
      (let
        (
          (total (get total-voters proposal))
          (pct (if (> total u0) (/ (* (get votes-for proposal) u100) total) u0))
        )
        (ok {
          status: (get status proposal),
          votes-for: (get votes-for proposal),
          votes-against: (get votes-against proposal),
          total-voters: total,
          approval-percentage: pct,
          voting-ends-at: (get voting-ends-at proposal)
        })
      )
    ERR_PROPOSAL_NOT_FOUND
  )
)
