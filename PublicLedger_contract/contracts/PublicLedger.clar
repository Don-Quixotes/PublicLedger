;; title: PublicLedger
;; version: 1.0.0
;; summary: Participatory budgeting where residents rank local spending priorities
;; description: PublicLedger enables community members to create budget cycles,
;;   submit project proposals, and rank spending priorities through weighted voting.

;; =====================
;; Constants
;; =====================

;; Contract deployer is the initial admin
(define-constant CONTRACT-OWNER tx-sender)

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-CYCLE-NOT-FOUND (err u101))
(define-constant ERR-CYCLE-NOT-ACTIVE (err u102))
(define-constant ERR-CYCLE-ALREADY-FINALIZED (err u103))
(define-constant ERR-PROPOSAL-NOT-FOUND (err u104))
(define-constant ERR-ALREADY-VOTED (err u105))
(define-constant ERR-INVALID-RANK (err u106))
(define-constant ERR-PROPOSAL-LIMIT-REACHED (err u107))
(define-constant ERR-INVALID-BUDGET (err u108))
(define-constant ERR-INVALID-TITLE (err u109))
(define-constant ERR-CYCLE-NOT-ENDED (err u110))
(define-constant ERR-DUPLICATE-PROPOSAL (err u111))
(define-constant ERR-VOTING-CLOSED (err u112))

;; Limits
(define-constant MAX-PROPOSALS-PER-CYCLE u50)
(define-constant MAX-RANKS u10)

;; Cycle status values
(define-constant STATUS-ACTIVE u1)
(define-constant STATUS-VOTING u2)
(define-constant STATUS-FINALIZED u3)

;; =====================
;; Data Variables
;; =====================

;; Auto-incrementing counters
(define-data-var next-cycle-id uint u1)
(define-data-var next-proposal-id uint u1)

;; =====================
;; Data Maps
;; =====================

;; Budget cycle information
(define-map budget-cycles
  { cycle-id: uint }
  {
    title: (string-ascii 64),
    description: (string-ascii 256),
    total-budget: uint,
    creator: principal,
    status: uint,
    proposal-count: uint,
    start-block: uint,
    end-block: uint,
    created-at: uint
  }
)

;; Proposals within a budget cycle
(define-map proposals
  { proposal-id: uint }
  {
    cycle-id: uint,
    title: (string-ascii 64),
    description: (string-ascii 256),
    requested-amount: uint,
    proposer: principal,
    vote-score: uint,
    vote-count: uint,
    created-at: uint
  }
)

;; Track which proposals belong to a cycle (by index)
(define-map cycle-proposals
  { cycle-id: uint, index: uint }
  { proposal-id: uint }
)

;; Track whether a resident has voted in a cycle
(define-map voter-records
  { cycle-id: uint, voter: principal }
  { has-voted: bool, voted-at: uint }
)

;; Individual vote rankings: voter -> cycle -> rank position -> proposal
(define-map vote-rankings
  { cycle-id: uint, voter: principal, rank: uint }
  { proposal-id: uint }
)

;; Admin list
(define-map admins
  { admin: principal }
  { is-admin: bool }
)

;; =====================
;; Private Functions
;; =====================

;; Check if caller is an admin or the contract owner
(define-private (is-admin (caller principal))
  (or
    (is-eq caller CONTRACT-OWNER)
    (default-to false (get is-admin (map-get? admins { admin: caller })))
  )
)

;; Calculate weighted score from rank position (higher rank = more points)
;; Rank 1 (top priority) = 10 points, Rank 2 = 9 points, etc.
(define-private (rank-to-score (rank uint))
  (if (<= rank MAX-RANKS)
    (+ (- MAX-RANKS rank) u1)
    u0
  )
)

;; =====================
;; Public Functions
;; =====================

;; Add a new admin
(define-public (add-admin (new-admin principal))
  (begin
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (ok (map-set admins { admin: new-admin } { is-admin: true }))
  )
)

;; Remove an admin
(define-public (remove-admin (admin-to-remove principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
    (ok (map-set admins { admin: admin-to-remove } { is-admin: false }))
  )
)

;; Create a new budget cycle
(define-public (create-cycle
    (title (string-ascii 64))
    (description (string-ascii 256))
    (total-budget uint)
    (duration-blocks uint)
  )
  (let
    (
      (cycle-id (var-get next-cycle-id))
      (current-block stacks-block-height)
      (start current-block)
      (end (+ current-block duration-blocks))
    )
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (> total-budget u0) ERR-INVALID-BUDGET)
    (asserts! (> (len title) u0) ERR-INVALID-TITLE)
    (map-set budget-cycles
      { cycle-id: cycle-id }
      {
        title: title,
        description: description,
        total-budget: total-budget,
        creator: tx-sender,
        status: STATUS-ACTIVE,
        proposal-count: u0,
        start-block: start,
        end-block: end,
        created-at: stacks-block-height
      }
    )
    (var-set next-cycle-id (+ cycle-id u1))
    (ok cycle-id)
  )
)

;; Submit a project proposal to a budget cycle
(define-public (submit-proposal
    (cycle-id uint)
    (title (string-ascii 64))
    (description (string-ascii 256))
    (requested-amount uint)
  )
  (let
    (
      (cycle (unwrap! (map-get? budget-cycles { cycle-id: cycle-id }) ERR-CYCLE-NOT-FOUND))
      (proposal-id (var-get next-proposal-id))
      (current-count (get proposal-count cycle))
    )
    ;; Cycle must be in ACTIVE status (proposal submission phase)
    (asserts! (is-eq (get status cycle) STATUS-ACTIVE) ERR-CYCLE-NOT-ACTIVE)
    ;; Must not exceed proposal limit
    (asserts! (< current-count MAX-PROPOSALS-PER-CYCLE) ERR-PROPOSAL-LIMIT-REACHED)
    ;; Requested amount must be positive and within budget
    (asserts! (and (> requested-amount u0) (<= requested-amount (get total-budget cycle))) ERR-INVALID-BUDGET)
    ;; Title must not be empty
    (asserts! (> (len title) u0) ERR-INVALID-TITLE)

    ;; Store the proposal
    (map-set proposals
      { proposal-id: proposal-id }
      {
        cycle-id: cycle-id,
        title: title,
        description: description,
        requested-amount: requested-amount,
        proposer: tx-sender,
        vote-score: u0,
        vote-count: u0,
        created-at: stacks-block-height
      }
    )
    ;; Link proposal to cycle
    (map-set cycle-proposals
      { cycle-id: cycle-id, index: current-count }
      { proposal-id: proposal-id }
    )
    ;; Update proposal count in cycle
    (map-set budget-cycles
      { cycle-id: cycle-id }
      (merge cycle { proposal-count: (+ current-count u1) })
    )
    (var-set next-proposal-id (+ proposal-id u1))
    (ok proposal-id)
  )
)

;; Advance cycle from ACTIVE (proposals) to VOTING phase
(define-public (open-voting (cycle-id uint))
  (let
    (
      (cycle (unwrap! (map-get? budget-cycles { cycle-id: cycle-id }) ERR-CYCLE-NOT-FOUND))
    )
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status cycle) STATUS-ACTIVE) ERR-CYCLE-NOT-ACTIVE)
    (map-set budget-cycles
      { cycle-id: cycle-id }
      (merge cycle { status: STATUS-VOTING })
    )
    (ok true)
  )
)

;; Cast a ranked vote: submit your top-ranked proposals (rank 1 = highest priority)
;; Accepts up to 5 ranked proposals in a single call
(define-public (cast-ranked-vote
    (cycle-id uint)
    (rank1-proposal uint)
    (rank2-proposal uint)
    (rank3-proposal uint)
  )
  (let
    (
      (cycle (unwrap! (map-get? budget-cycles { cycle-id: cycle-id }) ERR-CYCLE-NOT-FOUND))
      (p1 (unwrap! (map-get? proposals { proposal-id: rank1-proposal }) ERR-PROPOSAL-NOT-FOUND))
      (p2 (unwrap! (map-get? proposals { proposal-id: rank2-proposal }) ERR-PROPOSAL-NOT-FOUND))
      (p3 (unwrap! (map-get? proposals { proposal-id: rank3-proposal }) ERR-PROPOSAL-NOT-FOUND))
    )
    ;; Cycle must be in VOTING status
    (asserts! (is-eq (get status cycle) STATUS-VOTING) ERR-VOTING-CLOSED)
    ;; Voter must not have already voted
    (asserts! (is-none (map-get? voter-records { cycle-id: cycle-id, voter: tx-sender })) ERR-ALREADY-VOTED)
    ;; All proposals must belong to this cycle
    (asserts! (is-eq (get cycle-id p1) cycle-id) ERR-PROPOSAL-NOT-FOUND)
    (asserts! (is-eq (get cycle-id p2) cycle-id) ERR-PROPOSAL-NOT-FOUND)
    (asserts! (is-eq (get cycle-id p3) cycle-id) ERR-PROPOSAL-NOT-FOUND)
    ;; All proposals must be different
    (asserts! (and
      (not (is-eq rank1-proposal rank2-proposal))
      (not (is-eq rank1-proposal rank3-proposal))
      (not (is-eq rank2-proposal rank3-proposal))
    ) ERR-DUPLICATE-PROPOSAL)

    ;; Record rankings
    (map-set vote-rankings { cycle-id: cycle-id, voter: tx-sender, rank: u1 } { proposal-id: rank1-proposal })
    (map-set vote-rankings { cycle-id: cycle-id, voter: tx-sender, rank: u2 } { proposal-id: rank2-proposal })
    (map-set vote-rankings { cycle-id: cycle-id, voter: tx-sender, rank: u3 } { proposal-id: rank3-proposal })

    ;; Update vote scores: rank 1 = 10pts, rank 2 = 9pts, rank 3 = 8pts
    (map-set proposals { proposal-id: rank1-proposal }
      (merge p1 {
        vote-score: (+ (get vote-score p1) (rank-to-score u1)),
        vote-count: (+ (get vote-count p1) u1)
      })
    )
    (map-set proposals { proposal-id: rank2-proposal }
      (merge p2 {
        vote-score: (+ (get vote-score p2) (rank-to-score u2)),
        vote-count: (+ (get vote-count p2) u1)
      })
    )
    (map-set proposals { proposal-id: rank3-proposal }
      (merge p3 {
        vote-score: (+ (get vote-score p3) (rank-to-score u3)),
        vote-count: (+ (get vote-count p3) u1)
      })
    )

    ;; Mark voter as having voted
    (map-set voter-records
      { cycle-id: cycle-id, voter: tx-sender }
      { has-voted: true, voted-at: stacks-block-height }
    )
    (ok true)
  )
)

;; Finalize a budget cycle (admin only, after end-block)
(define-public (finalize-cycle (cycle-id uint))
  (let
    (
      (cycle (unwrap! (map-get? budget-cycles { cycle-id: cycle-id }) ERR-CYCLE-NOT-FOUND))
    )
    (asserts! (is-admin tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (is-eq (get status cycle) STATUS-VOTING) ERR-CYCLE-NOT-ACTIVE)
    (asserts! (>= stacks-block-height (get end-block cycle)) ERR-CYCLE-NOT-ENDED)
    (map-set budget-cycles
      { cycle-id: cycle-id }
      (merge cycle { status: STATUS-FINALIZED })
    )
    (ok true)
  )
)

;; =====================
;; Read-Only Functions
;; =====================

;; Get budget cycle details
(define-read-only (get-cycle (cycle-id uint))
  (map-get? budget-cycles { cycle-id: cycle-id })
)

;; Get proposal details
(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals { proposal-id: proposal-id })
)

;; Get a proposal id by its index in a cycle
(define-read-only (get-cycle-proposal (cycle-id uint) (index uint))
  (map-get? cycle-proposals { cycle-id: cycle-id, index: index })
)

;; Check if a voter has voted in a cycle
(define-read-only (has-voted (cycle-id uint) (voter principal))
  (is-some (map-get? voter-records { cycle-id: cycle-id, voter: voter }))
)

;; Get a voter's ranking for a specific rank position
(define-read-only (get-voter-rank (cycle-id uint) (voter principal) (rank uint))
  (map-get? vote-rankings { cycle-id: cycle-id, voter: voter, rank: rank })
)

;; Get the current cycle counter (next id to be assigned)
(define-read-only (get-next-cycle-id)
  (var-get next-cycle-id)
)

;; Get the current proposal counter (next id to be assigned)
(define-read-only (get-next-proposal-id)
  (var-get next-proposal-id)
)

;; Check if a principal is an admin
(define-read-only (is-contract-admin (who principal))
  (is-admin who)
)

;; Get cycle status as a human-readable string
(define-read-only (get-cycle-status (cycle-id uint))
  (match (map-get? budget-cycles { cycle-id: cycle-id })
    cycle (some (get status cycle))
    none
  )
)

;; Get total budget for a cycle
(define-read-only (get-cycle-budget (cycle-id uint))
  (match (map-get? budget-cycles { cycle-id: cycle-id })
    cycle (some (get total-budget cycle))
    none
  )
)

;; Get proposal score and vote count
(define-read-only (get-proposal-results (proposal-id uint))
  (match (map-get? proposals { proposal-id: proposal-id })
    prop (some { score: (get vote-score prop), votes: (get vote-count prop) })
    none
  )
)
