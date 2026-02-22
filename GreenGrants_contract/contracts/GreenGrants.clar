;; title: GreenGrants
;; version: 1.0.0
;; summary: Environmental research funding with community voting, proposal submission,
;;          and milestone-tracked fund release on the Stacks blockchain.
;;
;; Flow:
;;   1. Anyone deposits STX into the treasury via deposit-to-treasury.
;;   2. Any principal submits a grant proposal (submit-proposal).
;;   3. Community members vote (vote) during the specified voting window.
;;   4. After the window closes, anyone calls finalize-proposal to resolve the outcome.
;;   5. Admin approves funding for a passed proposal (fund-proposal), reserving STX.
;;   6. Grantee signals milestone completion (complete-milestone).
;;   7. Admin verifies and releases the milestone's STX to the grantee (verify-milestone).
;;   8. Repeat steps 6-7 until all milestones are done; proposal status becomes COMPLETED.

;; ============================================================
;; Constants
;; ============================================================

(define-constant CONTRACT-OWNER tx-sender)

;; Proposal status codes
(define-constant STATUS-ACTIVE     u0)   ;; Voting is open
(define-constant STATUS-PASSED     u1)   ;; Voting passed, awaiting admin funding
(define-constant STATUS-REJECTED   u2)   ;; Voting rejected
(define-constant STATUS-FUNDED     u3)   ;; Funded - milestones in progress
(define-constant STATUS-COMPLETED  u4)   ;; All milestones released

;; Error codes
(define-constant ERR-NOT-AUTHORIZED        (err u100))
(define-constant ERR-PROPOSAL-NOT-FOUND   (err u101))
(define-constant ERR-VOTING-CLOSED        (err u102))
(define-constant ERR-ALREADY-VOTED        (err u103))
(define-constant ERR-VOTING-ACTIVE        (err u104))
(define-constant ERR-WRONG-STATUS         (err u105))
(define-constant ERR-INVALID-AMOUNT       (err u106))
(define-constant ERR-MILESTONE-NOT-FOUND  (err u107))
(define-constant ERR-MILESTONE-DONE       (err u108))
(define-constant ERR-INSUFFICIENT-FUNDS   (err u109))
(define-constant ERR-INVALID-INPUT        (err u110))
(define-constant ERR-ALREADY-RELEASED     (err u111))
(define-constant ERR-MILESTONE-INCOMPLETE (err u112))

;; Governance parameters
(define-constant MIN-QUORUM         u5)   ;; Minimum total votes for a valid result
(define-constant APPROVAL-THRESHOLD u60)  ;; Percentage of yes-votes required to pass (60 %)
(define-constant MAX-MILESTONES     u10)  ;; Hard cap on milestones per proposal

;; ============================================================
;; Data Variables
;; ============================================================

(define-data-var proposal-count uint u0)  ;; Auto-incrementing proposal ID counter
(define-data-var reserved-funds uint u0)  ;; STX committed to funded (not yet released) proposals

;; ============================================================
;; Data Maps
;; ============================================================

;; Core proposal records
(define-map proposals
  { proposal-id: uint }
  {
    title:                (string-ascii 100),
    description:          (string-utf8 500),
    proposer:             principal,
    funding-amount:       uint,
    start-block:          uint,
    end-block:            uint,
    yes-votes:            uint,
    no-votes:             uint,
    status:               uint,
    milestone-count:      uint,
    milestones-completed: uint,
    amount-released:      uint
  }
)

;; Individual milestone data, keyed by (proposal-id, 0-based index)
(define-map milestones
  { proposal-id: uint, milestone-index: uint }
  {
    amount:    uint,
    completed: bool,  ;; Set by grantee when work is done
    verified:  bool,  ;; Set by admin after review
    released:  bool   ;; Set after STX transfer to grantee
  }
)

;; One vote record per (proposal, voter) pair
(define-map votes
  { proposal-id: uint, voter: principal }
  { support: bool }
)

;; ============================================================
;; Private Helpers
;; ============================================================

(define-private (is-owner)
  (is-eq tx-sender CONTRACT-OWNER)
)

;; Fold helper: writes one milestone slot when index < count.
;; The last milestone absorbs any remainder from integer division.
(define-private (init-milestone-entry
    (index uint)
    (state { proposal-id: uint, count: uint, base-amount: uint, remainder: uint }))
  (begin
    (if (< index (get count state))
      (map-set milestones
        { proposal-id: (get proposal-id state), milestone-index: index }
        {
          amount:    (+ (get base-amount state)
                        (if (is-eq index (- (get count state) u1))
                          (get remainder state)
                          u0)),
          completed: false,
          verified:  false,
          released:  false
        })
      false)
    state
  )
)

;; ============================================================
;; Public Functions
;; ============================================================

;; ----- Treasury -----

;; Transfer STX from caller into the contract treasury.
(define-public (deposit-to-treasury (amount uint))
  (begin
    (asserts! (> amount u0) ERR-INVALID-AMOUNT)
    (stx-transfer? amount tx-sender (as-contract tx-sender))
  )
)

;; ----- Proposals -----

;; Submit a new environmental grant proposal.
;; Voting opens immediately and runs for `voting-period` Stacks blocks.
;; Milestone funds are split evenly; any remainder goes to the last milestone.
(define-public (submit-proposal
    (title          (string-ascii 100))
    (description    (string-utf8 500))
    (funding-amount uint)
    (milestone-count uint)
    (voting-period  uint))
  (let (
    (proposal-id  (+ (var-get proposal-count) u1))
    (start-block  stacks-block-height)
    (end-block    (+ stacks-block-height voting-period))
    (base-amount  (/ funding-amount milestone-count))
    (remainder    (mod funding-amount milestone-count))
  )
    (begin
      (asserts! (> funding-amount u0) ERR-INVALID-AMOUNT)
      (asserts! (and (> milestone-count u0) (<= milestone-count MAX-MILESTONES)) ERR-INVALID-INPUT)
      (asserts! (> voting-period u0) ERR-INVALID-INPUT)
      (asserts! (> (len title) u0) ERR-INVALID-INPUT)

      ;; Persist proposal
      (map-set proposals
        { proposal-id: proposal-id }
        {
          title:                title,
          description:          description,
          proposer:             tx-sender,
          funding-amount:       funding-amount,
          start-block:          start-block,
          end-block:            end-block,
          yes-votes:            u0,
          no-votes:             u0,
          status:               STATUS-ACTIVE,
          milestone-count:      milestone-count,
          milestones-completed: u0,
          amount-released:      u0
        }
      )

      ;; Initialise milestone slots (indices 0-9; slots >= milestone-count are skipped)
      (fold init-milestone-entry
        (list u0 u1 u2 u3 u4 u5 u6 u7 u8 u9)
        { proposal-id: proposal-id, count: milestone-count,
          base-amount: base-amount, remainder: remainder })

      (var-set proposal-count proposal-id)
      (ok proposal-id)
    )
  )
)

;; Cast a vote on an active proposal. Each address may vote once.
(define-public (vote (proposal-id uint) (support bool))
  (let (
    (proposal (unwrap! (map-get? proposals { proposal-id: proposal-id })
                       ERR-PROPOSAL-NOT-FOUND))
  )
    (begin
      (asserts! (is-eq (get status proposal) STATUS-ACTIVE) ERR-WRONG-STATUS)
      (asserts! (<= stacks-block-height (get end-block proposal)) ERR-VOTING-CLOSED)
      (asserts! (is-none (map-get? votes { proposal-id: proposal-id, voter: tx-sender }))
                ERR-ALREADY-VOTED)

      ;; Record vote
      (map-set votes
        { proposal-id: proposal-id, voter: tx-sender }
        { support: support })

      ;; Increment the appropriate counter
      (if support
        (map-set proposals { proposal-id: proposal-id }
          (merge proposal { yes-votes: (+ (get yes-votes proposal) u1) }))
        (map-set proposals { proposal-id: proposal-id }
          (merge proposal { no-votes: (+ (get no-votes proposal) u1) })))

      (ok true)
    )
  )
)

;; Resolve a proposal after its voting window has closed.
;; Passes if quorum is met and yes-votes >= APPROVAL-THRESHOLD percent.
;; Anyone may call this once the end-block has passed.
(define-public (finalize-proposal (proposal-id uint))
  (let (
    (proposal    (unwrap! (map-get? proposals { proposal-id: proposal-id })
                          ERR-PROPOSAL-NOT-FOUND))
    (yes-votes   (get yes-votes proposal))
    (no-votes    (get no-votes proposal))
    (total-votes (+ yes-votes no-votes))
  )
    (begin
      (asserts! (is-eq (get status proposal) STATUS-ACTIVE) ERR-WRONG-STATUS)
      (asserts! (> stacks-block-height (get end-block proposal)) ERR-VOTING-ACTIVE)

      (if (and
            (>= total-votes MIN-QUORUM)
            (>= (* yes-votes u100) (* total-votes APPROVAL-THRESHOLD)))
        (map-set proposals { proposal-id: proposal-id }
          (merge proposal { status: STATUS-PASSED }))
        (map-set proposals { proposal-id: proposal-id }
          (merge proposal { status: STATUS-REJECTED })))

      (ok true)
    )
  )
)

;; ----- Funding & Milestones -----

;; Admin approves and reserves STX for a passed proposal, moving it to FUNDED status.
(define-public (fund-proposal (proposal-id uint))
  (let (
    (proposal       (unwrap! (map-get? proposals { proposal-id: proposal-id })
                             ERR-PROPOSAL-NOT-FOUND))
    (funding-amount (get funding-amount proposal))
    (balance        (stx-get-balance (as-contract tx-sender)))
    (reserved       (var-get reserved-funds))
    (available      (if (>= balance reserved) (- balance reserved) u0))
  )
    (begin
      (asserts! (is-owner) ERR-NOT-AUTHORIZED)
      (asserts! (is-eq (get status proposal) STATUS-PASSED) ERR-WRONG-STATUS)
      (asserts! (>= available funding-amount) ERR-INSUFFICIENT-FUNDS)

      (var-set reserved-funds (+ reserved funding-amount))
      (map-set proposals { proposal-id: proposal-id }
        (merge proposal { status: STATUS-FUNDED }))

      (ok true)
    )
  )
)

;; Grantee marks a specific milestone as complete, requesting admin verification.
(define-public (complete-milestone (proposal-id uint) (milestone-index uint))
  (let (
    (proposal  (unwrap! (map-get? proposals { proposal-id: proposal-id })
                        ERR-PROPOSAL-NOT-FOUND))
    (milestone (unwrap! (map-get? milestones
                          { proposal-id: proposal-id, milestone-index: milestone-index })
                        ERR-MILESTONE-NOT-FOUND))
  )
    (begin
      (asserts! (is-eq tx-sender (get proposer proposal)) ERR-NOT-AUTHORIZED)
      (asserts! (is-eq (get status proposal) STATUS-FUNDED) ERR-WRONG-STATUS)
      (asserts! (not (get completed milestone)) ERR-MILESTONE-DONE)

      (map-set milestones
        { proposal-id: proposal-id, milestone-index: milestone-index }
        (merge milestone { completed: true }))

      (ok true)
    )
  )
)

;; Admin verifies a completed milestone and releases its allocated STX to the grantee.
;; If this is the final milestone, the proposal status advances to COMPLETED.
(define-public (verify-milestone (proposal-id uint) (milestone-index uint))
  (let (
    (proposal         (unwrap! (map-get? proposals { proposal-id: proposal-id })
                               ERR-PROPOSAL-NOT-FOUND))
    (milestone        (unwrap! (map-get? milestones
                                 { proposal-id: proposal-id, milestone-index: milestone-index })
                               ERR-MILESTONE-NOT-FOUND))
    (milestone-amount (get amount milestone))
    (new-completed    (+ (get milestones-completed proposal) u1))
    (new-released     (+ (get amount-released proposal) milestone-amount))
    (all-done         (is-eq new-completed (get milestone-count proposal)))
  )
    (begin
      (asserts! (is-owner) ERR-NOT-AUTHORIZED)
      (asserts! (is-eq (get status proposal) STATUS-FUNDED) ERR-WRONG-STATUS)
      (asserts! (get completed milestone) ERR-MILESTONE-INCOMPLETE)
      (asserts! (not (get released milestone)) ERR-ALREADY-RELEASED)

      ;; Transfer milestone funds from contract to grantee
      (try! (as-contract (stx-transfer? milestone-amount tx-sender (get proposer proposal))))

      ;; Reduce global reservation tracker
      (var-set reserved-funds (- (var-get reserved-funds) milestone-amount))

      ;; Mark milestone as verified and released
      (map-set milestones
        { proposal-id: proposal-id, milestone-index: milestone-index }
        (merge milestone { verified: true, released: true }))

      ;; Update proposal totals and - if all milestones done - advance to COMPLETED
      (map-set proposals { proposal-id: proposal-id }
        (merge proposal
          {
            milestones-completed: new-completed,
            amount-released:      new-released,
            status:               (if all-done STATUS-COMPLETED STATUS-FUNDED)
          }))

      (ok milestone-amount)
    )
  )
)

;; ============================================================
;; Read-Only Functions
;; ============================================================

;; Full proposal record; returns none if proposal-id does not exist.
(define-read-only (get-proposal (proposal-id uint))
  (map-get? proposals { proposal-id: proposal-id })
)

;; Milestone record for a given proposal and 0-based index.
(define-read-only (get-milestone (proposal-id uint) (milestone-index uint))
  (map-get? milestones { proposal-id: proposal-id, milestone-index: milestone-index })
)

;; Vote record for a specific voter on a proposal (none if not yet voted).
(define-read-only (get-vote (proposal-id uint) (voter principal))
  (map-get? votes { proposal-id: proposal-id, voter: voter })
)

;; Total STX balance held by the contract.
(define-read-only (get-treasury-balance)
  (stx-get-balance (as-contract tx-sender))
)

;; STX available for new grants (treasury minus already-reserved amounts).
(define-read-only (get-available-funds)
  (let (
    (balance  (stx-get-balance (as-contract tx-sender)))
    (reserved (var-get reserved-funds))
  )
    (if (>= balance reserved) (- balance reserved) u0)
  )
)

;; Total number of proposals ever submitted.
(define-read-only (get-proposal-count)
  (var-get proposal-count)
)
