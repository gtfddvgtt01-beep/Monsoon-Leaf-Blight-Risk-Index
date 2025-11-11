;; title: blight-phenology-overlay
;; version: 1.0.0
;; summary: Pathogen life-cycle stages vs crop growth stages
;; description: Tracks and correlates pathogen development with crop vulnerability windows

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-operator-only (err u201))
(define-constant err-invalid-stage (err u202))
(define-constant err-invalid-period (err u203))
(define-constant err-no-data (err u204))
(define-constant err-already-recorded (err u205))

;; Crop growth stages (0-5)
(define-constant stage-germination u0)
(define-constant stage-vegetative u1)
(define-constant stage-flowering u2)
(define-constant stage-fruiting u3)
(define-constant stage-maturation u4)
(define-constant stage-harvest u5)

;; Pathogen life-cycle stages (0-4)
(define-constant pathogen-dormant u0)
(define-constant pathogen-spore-release u1)
(define-constant pathogen-infection u2)
(define-constant pathogen-colonization u3)
(define-constant pathogen-sporulation u4)

;; Susceptibility multipliers (in basis points, 10000 = 1.0x)
(define-constant germination-susceptibility u5000)   ;; 0.5x - low
(define-constant vegetative-susceptibility u12000)   ;; 1.2x - high
(define-constant flowering-susceptibility u15000)    ;; 1.5x - very high
(define-constant fruiting-susceptibility u13000)     ;; 1.3x - high
(define-constant maturation-susceptibility u8000)    ;; 0.8x - medium
(define-constant harvest-susceptibility u3000)       ;; 0.3x - very low

;; Risk threshold levels
(define-constant low-risk-threshold u3000)
(define-constant medium-risk-threshold u6000)
(define-constant high-risk-threshold u9000)
(define-constant critical-risk-threshold u12000)

;; data vars
(define-data-var operator principal contract-owner)
(define-data-var current-crop-stage uint stage-germination)
(define-data-var current-pathogen-stage uint pathogen-dormant)
(define-data-var total-periods uint u0)
(define-data-var active-monitoring bool false)

;; data maps
;; Track phenology windows by period (day)
(define-map phenology-records
  { period: uint }
  {
    crop-stage: uint,
    pathogen-stage: uint,
    infection-window: bool,
    susceptibility-score: uint,
    risk-level: uint,
    timestamp: uint
  }
)

;; Track stage transitions
(define-map stage-transitions
  { period: uint, transition-type: (string-ascii 20) }
  {
    from-stage: uint,
    to-stage: uint,
    timestamp: uint
  }
)

;; Store risk assessments by period
(define-map risk-assessments
  { period: uint }
  {
    base-risk: uint,
    adjusted-risk: uint,
    is-critical: bool,
    recommendation: (string-ascii 50)
  }
)

;; Track cumulative infection pressure
(define-map cumulative-pressure
  { period-range: uint }
  { total-pressure: uint, days: uint }
)

;; public functions

;; Set new operator (owner only)
(define-public (set-operator (new-operator principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set operator new-operator)
    (print { event: "operator-changed", new-operator: new-operator })
    (ok true)
  )
)

;; Start monitoring season
(define-public (start-monitoring)
  (begin
    (asserts! (is-eq tx-sender (var-get operator)) err-operator-only)
    (var-set active-monitoring true)
    (var-set current-crop-stage stage-germination)
    (var-set current-pathogen-stage pathogen-dormant)
    (print { event: "monitoring-started" })
    (ok true)
  )
)

;; Stop monitoring season
(define-public (stop-monitoring)
  (begin
    (asserts! (is-eq tx-sender (var-get operator)) err-operator-only)
    (var-set active-monitoring false)
    (print { event: "monitoring-stopped" })
    (ok true)
  )
)

;; Update crop stage
(define-public (update-crop-stage (new-stage uint))
  (begin
    (asserts! (is-eq tx-sender (var-get operator)) err-operator-only)
    (asserts! (<= new-stage stage-harvest) err-invalid-stage)
    
    ;; Record transition
    (map-set stage-transitions
      { period: (var-get total-periods), transition-type: "crop" }
      {
        from-stage: (var-get current-crop-stage),
        to-stage: new-stage,
        timestamp: stacks-block-height
      }
    )
    
    (var-set current-crop-stage new-stage)
    (print { event: "crop-stage-updated", new-stage: new-stage })
    (ok true)
  )
)

;; Update pathogen stage
(define-public (update-pathogen-stage (new-stage uint))
  (begin
    (asserts! (is-eq tx-sender (var-get operator)) err-operator-only)
    (asserts! (<= new-stage pathogen-sporulation) err-invalid-stage)
    
    ;; Record transition
    (map-set stage-transitions
      { period: (var-get total-periods), transition-type: "pathogen" }
      {
        from-stage: (var-get current-pathogen-stage),
        to-stage: new-stage,
        timestamp: stacks-block-height
      }
    )
    
    (var-set current-pathogen-stage new-stage)
    (print { event: "pathogen-stage-updated", new-stage: new-stage })
    (ok true)
  )
)

;; Record phenology observation for a period
(define-public (record-phenology (period uint))
  (let
    (
      (crop-stage (var-get current-crop-stage))
      (pathogen-stage (var-get current-pathogen-stage))
      (is-infection-window (check-infection-window pathogen-stage))
      (susceptibility (get-susceptibility-score crop-stage))
      (risk (calculate-risk-level susceptibility pathogen-stage))
    )
    (asserts! (is-eq tx-sender (var-get operator)) err-operator-only)
    (asserts! (var-get active-monitoring) err-invalid-period)
    (asserts! (is-none (map-get? phenology-records { period: period })) err-already-recorded)
    
    ;; Store phenology record
    (map-set phenology-records
      { period: period }
      {
        crop-stage: crop-stage,
        pathogen-stage: pathogen-stage,
        infection-window: is-infection-window,
        susceptibility-score: susceptibility,
        risk-level: risk,
        timestamp: stacks-block-height
      }
    )
    
    ;; Store risk assessment
    (store-risk-assessment period risk susceptibility)
    
    (var-set total-periods (+ (var-get total-periods) u1))
    
    (print {
      event: "phenology-recorded",
      period: period,
      crop-stage: crop-stage,
      pathogen-stage: pathogen-stage,
      risk-level: risk
    })
    (ok risk)
  )
)

;; read only functions

;; Get phenology record for period
(define-read-only (get-phenology (period uint))
  (map-get? phenology-records { period: period })
)

;; Get current stages
(define-read-only (get-current-stages)
  (ok {
    crop-stage: (var-get current-crop-stage),
    pathogen-stage: (var-get current-pathogen-stage),
    monitoring-active: (var-get active-monitoring)
  })
)

;; Get risk assessment for period
(define-read-only (get-risk-assessment (period uint))
  (map-get? risk-assessments { period: period })
)

;; Check if currently in infection window
(define-read-only (is-infection-window)
  (ok (check-infection-window (var-get current-pathogen-stage)))
)

;; Get susceptibility for current crop stage
(define-read-only (get-current-susceptibility)
  (ok (get-susceptibility-score (var-get current-crop-stage)))
)

;; Get operator
(define-read-only (get-operator)
  (ok (var-get operator))
)

;; private functions

;; Check if pathogen stage represents infection window
(define-private (check-infection-window (pathogen-stage uint))
  (or
    (is-eq pathogen-stage pathogen-spore-release)
    (is-eq pathogen-stage pathogen-infection)
  )
)

;; Get susceptibility score based on crop stage
(define-private (get-susceptibility-score (crop-stage uint))
  (if (is-eq crop-stage stage-germination)
    germination-susceptibility
    (if (is-eq crop-stage stage-vegetative)
      vegetative-susceptibility
      (if (is-eq crop-stage stage-flowering)
        flowering-susceptibility
        (if (is-eq crop-stage stage-fruiting)
          fruiting-susceptibility
          (if (is-eq crop-stage stage-maturation)
            maturation-susceptibility
            harvest-susceptibility
          )
        )
      )
    )
  )
)

;; Calculate risk level based on susceptibility and pathogen stage
(define-private (calculate-risk-level (susceptibility uint) (pathogen-stage uint))
  (let
    (
      (pathogen-multiplier (get-pathogen-multiplier pathogen-stage))
      (combined-risk (/ (* susceptibility pathogen-multiplier) u10000))
    )
    combined-risk
  )
)

;; Get pathogen stage multiplier
(define-private (get-pathogen-multiplier (pathogen-stage uint))
  (if (is-eq pathogen-stage pathogen-dormant)
    u2000
    (if (is-eq pathogen-stage pathogen-spore-release)
      u12000
      (if (is-eq pathogen-stage pathogen-infection)
        u15000
        (if (is-eq pathogen-stage pathogen-colonization)
          u10000
          u8000
        )
      )
    )
  )
)

;; Store risk assessment with recommendation
(define-private (store-risk-assessment (period uint) (risk uint) (susceptibility uint))
  (let
    (
      (is-critical (>= risk critical-risk-threshold))
      (recommendation (get-recommendation risk))
    )
    (map-set risk-assessments
      { period: period }
      {
        base-risk: susceptibility,
        adjusted-risk: risk,
        is-critical: is-critical,
        recommendation: recommendation
      }
    )
  )
)

;; Get recommendation based on risk level
(define-private (get-recommendation (risk uint))
  (if (< risk low-risk-threshold)
    "Monitor only"
    (if (< risk medium-risk-threshold)
      "Increase surveillance"
      (if (< risk high-risk-threshold)
        "Consider preventive measures"
        (if (< risk critical-risk-threshold)
          "Apply fungicide treatment"
          "Emergency intervention required"
        )
      )
    )
  )
)

