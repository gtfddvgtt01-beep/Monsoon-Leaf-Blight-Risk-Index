;; title: severity-payouts
;; version: 1.0.0
;; summary: Tiered payouts when infection pressure exceeds thresholds
;; description: Parametric insurance contract for automated blight risk payouts

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u300))
(define-constant err-not-authorized (err u301))
(define-constant err-already-has-policy (err u302))
(define-constant err-no-policy (err u303))
(define-constant err-insufficient-premium (err u304))
(define-constant err-already-claimed (err u305))
(define-constant err-below-threshold (err u306))
(define-constant err-paused (err u307))
(define-constant err-insufficient-funds (err u308))
(define-constant err-invalid-threshold (err u309))

;; Payout tiers (in microSTX)
(define-constant tier1-payout u1000000) ;; 1 STX
(define-constant tier2-payout u2500000) ;; 2.5 STX
(define-constant tier3-payout u5000000) ;; 5 STX

;; Default threshold scores
(define-constant tier1-threshold u5000) ;; Low risk
(define-constant tier2-threshold u8000) ;; Medium risk
(define-constant tier3-threshold u12000) ;; High risk

;; Premium amount (in microSTX)
(define-constant base-premium u100000) ;; 0.1 STX

;; data vars
(define-data-var claims-paused bool false)
(define-data-var total-policies uint u0)
(define-data-var total-claims uint u0)
(define-data-var total-payouts uint u0)
(define-data-var reserve-balance uint u0)
(define-data-var claim-nonce uint u0)

;; Configurable thresholds
(define-data-var tier1-min-score uint tier1-threshold)
(define-data-var tier2-min-score uint tier2-threshold)
(define-data-var tier3-min-score uint tier3-threshold)

;; Configurable payout amounts
(define-data-var tier1-amount uint tier1-payout)
(define-data-var tier2-amount uint tier2-payout)
(define-data-var tier3-amount uint tier3-payout)

;; data maps
;; Track policies by holder
(define-map policies
  { holder: principal }
  {
    premium-paid: uint,
    coverage-start: uint,
    coverage-end: uint,
    max-coverage: uint,
    active: bool
  }
)

;; Track claims by holder
(define-map claims
  { holder: principal }
  {
    severity-score: uint,
    payout-amount: uint,
    payout-tier: uint,
    claim-block: uint,
    settled: bool
  }
)

;; Track claim history
(define-map claim-history
  { claim-id: uint }
  {
    holder: principal,
    severity-score: uint,
    payout-amount: uint,
    payout-tier: uint,
    timestamp: uint
  }
)

;; Track policy statistics
(define-map policy-stats
  { period: uint }
  {
    policies-issued: uint,
    claims-filed: uint,
    total-premiums: uint,
    total-payouts: uint
  }
)

;; public functions

;; Purchase a policy
(define-public (buy-policy (coverage-duration uint))
  (let
    (
      (premium base-premium)
      (max-coverage tier3-payout)
    )
    (asserts! (is-none (map-get? policies { holder: tx-sender })) err-already-has-policy)
    
    ;; Transfer premium to contract
    (try! (stx-transfer? premium tx-sender (as-contract tx-sender)))
    
    ;; Create policy
    (map-set policies
      { holder: tx-sender }
      {
        premium-paid: premium,
        coverage-start: stacks-block-height,
        coverage-end: (+ stacks-block-height coverage-duration),
        max-coverage: max-coverage,
        active: true
      }
    )
    
    ;; Update statistics
    (var-set total-policies (+ (var-get total-policies) u1))
    (var-set reserve-balance (+ (var-get reserve-balance) premium))
    
    (print {
      event: "policy-purchased",
      holder: tx-sender,
      premium: premium,
      coverage-duration: coverage-duration
    })
    (ok true)
  )
)

;; File a claim with severity score
(define-public (file-claim (severity-score uint))
  (let
    (
      (policy (unwrap! (map-get? policies { holder: tx-sender }) err-no-policy))
      (payout-tier (calculate-payout-tier severity-score))
      (payout-amount (get-payout-amount payout-tier))
    )
    (asserts! (not (var-get claims-paused)) err-paused)
    (asserts! (get active policy) err-no-policy)
    (asserts! (<= stacks-block-height (get coverage-end policy)) err-no-policy)
    (asserts! (is-none (map-get? claims { holder: tx-sender })) err-already-claimed)
    (asserts! (> payout-tier u0) err-below-threshold)
    (asserts! (>= (var-get reserve-balance) payout-amount) err-insufficient-funds)
    
    ;; Record claim
    (map-set claims
      { holder: tx-sender }
      {
        severity-score: severity-score,
        payout-amount: payout-amount,
        payout-tier: payout-tier,
        claim-block: stacks-block-height,
        settled: false
      }
    )
    
    (print {
      event: "claim-filed",
      holder: tx-sender,
      severity-score: severity-score,
      payout-tier: payout-tier
    })
    (ok payout-tier)
  )
)

;; Settle claim and transfer payout
(define-public (settle-claim)
  (let
    (
      (claim (unwrap! (map-get? claims { holder: tx-sender }) err-no-policy))
      (payout-amount (get payout-amount claim))
    )
    (asserts! (not (get settled claim)) err-already-claimed)
    (asserts! (>= (var-get reserve-balance) payout-amount) err-insufficient-funds)
    
    ;; Transfer payout
    (try! (as-contract (stx-transfer? payout-amount tx-sender tx-sender)))
    
    ;; Update claim status
    (map-set claims
      { holder: tx-sender }
      (merge claim { settled: true })
    )
    
    ;; Record in history
    (let
      (
        (claim-id (var-get claim-nonce))
      )
      (map-set claim-history
        { claim-id: claim-id }
        {
          holder: tx-sender,
          severity-score: (get severity-score claim),
          payout-amount: payout-amount,
          payout-tier: (get payout-tier claim),
          timestamp: stacks-block-height
        }
      )
      (var-set claim-nonce (+ claim-id u1))
    )
    
    ;; Update statistics
    (var-set total-claims (+ (var-get total-claims) u1))
    (var-set total-payouts (+ (var-get total-payouts) payout-amount))
    (var-set reserve-balance (- (var-get reserve-balance) payout-amount))
    
    ;; Deactivate policy
    (map-set policies
      { holder: tx-sender }
      (merge (unwrap-panic (map-get? policies { holder: tx-sender })) { active: false })
    )
    
    (print {
      event: "claim-settled",
      holder: tx-sender,
      payout-amount: payout-amount
    })
    (ok payout-amount)
  )
)

;; Pause claims (owner only)
(define-public (pause-claims)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set claims-paused true)
    (print { event: "claims-paused" })
    (ok true)
  )
)

;; Resume claims (owner only)
(define-public (resume-claims)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set claims-paused false)
    (print { event: "claims-resumed" })
    (ok true)
  )
)

;; Update tier thresholds (owner only)
(define-public (update-thresholds (tier1 uint) (tier2 uint) (tier3 uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (and (< tier1 tier2) (< tier2 tier3)) err-invalid-threshold)
    (var-set tier1-min-score tier1)
    (var-set tier2-min-score tier2)
    (var-set tier3-min-score tier3)
    (print { event: "thresholds-updated", tier1: tier1, tier2: tier2, tier3: tier3 })
    (ok true)
  )
)

;; Update payout amounts (owner only)
(define-public (update-payouts (tier1 uint) (tier2 uint) (tier3 uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (and (< tier1 tier2) (< tier2 tier3)) err-invalid-threshold)
    (var-set tier1-amount tier1)
    (var-set tier2-amount tier2)
    (var-set tier3-amount tier3)
    (print { event: "payouts-updated", tier1: tier1, tier2: tier2, tier3: tier3 })
    (ok true)
  )
)

;; Withdraw reserves (owner only)
(define-public (withdraw-reserves (amount uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (<= amount (var-get reserve-balance)) err-insufficient-funds)
    (try! (as-contract (stx-transfer? amount tx-sender contract-owner)))
    (var-set reserve-balance (- (var-get reserve-balance) amount))
    (print { event: "reserves-withdrawn", amount: amount })
    (ok true)
  )
)

;; read only functions

;; Get policy details
(define-read-only (get-policy (holder principal))
  (map-get? policies { holder: holder })
)

;; Get claim details
(define-read-only (get-claim (holder principal))
  (map-get? claims { holder: holder })
)

;; Get claim from history
(define-read-only (get-claim-history (claim-id uint))
  (map-get? claim-history { claim-id: claim-id })
)

;; Get contract statistics
(define-read-only (get-statistics)
  (ok {
    total-policies: (var-get total-policies),
    total-claims: (var-get total-claims),
    total-payouts: (var-get total-payouts),
    reserve-balance: (var-get reserve-balance),
    claims-paused: (var-get claims-paused)
  })
)

;; Get current thresholds
(define-read-only (get-thresholds)
  (ok {
    tier1: (var-get tier1-min-score),
    tier2: (var-get tier2-min-score),
    tier3: (var-get tier3-min-score)
  })
)

;; Get current payout amounts
(define-read-only (get-payout-amounts)
  (ok {
    tier1: (var-get tier1-amount),
    tier2: (var-get tier2-amount),
    tier3: (var-get tier3-amount)
  })
)

;; Calculate expected payout for a score
(define-read-only (calculate-expected-payout (severity-score uint))
  (let
    (
      (tier (calculate-payout-tier severity-score))
    )
    (ok (get-payout-amount tier))
  )
)

;; private functions

;; Calculate payout tier based on severity score
(define-private (calculate-payout-tier (severity-score uint))
  (if (>= severity-score (var-get tier3-min-score))
    u3
    (if (>= severity-score (var-get tier2-min-score))
      u2
      (if (>= severity-score (var-get tier1-min-score))
        u1
        u0
      )
    )
  )
)

;; Get payout amount for tier
(define-private (get-payout-amount (tier uint))
  (if (is-eq tier u3)
    (var-get tier3-amount)
    (if (is-eq tier u2)
      (var-get tier2-amount)
      (if (is-eq tier u1)
        (var-get tier1-amount)
        u0
      )
    )
  )
)

