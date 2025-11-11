;; title: canopy-wetness-oracle
;; version: 1.0.0
;; summary: Leaf wetness duration oracle from humidity, rainfall, and wind
;; description: Calculates and stores canopy wetness index based on environmental factors

;; constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-operator-only (err u101))
(define-constant err-invalid-parameters (err u102))
(define-constant err-day-already-recorded (err u103))
(define-constant err-no-data (err u104))
(define-constant err-invalid-day (err u105))

;; Maximum values for validation
(define-constant max-humidity u10000) ;; 100.00%
(define-constant max-rainfall u100000) ;; 1000mm x100
(define-constant max-wind-speed u10000) ;; 100 m/s x100
(define-constant max-temperature 5000) ;; 50C x100
(define-constant min-temperature -2000) ;; -20C x100

;; Weighting factors for CWI calculation (in basis points)
(define-constant humidity-weight u4000) ;; 40%
(define-constant rainfall-weight u3500) ;; 35%
(define-constant wind-weight u1500) ;; 15%
(define-constant temp-weight u1000) ;; 10%

;; data vars
(define-data-var operator principal contract-owner)
(define-data-var total-observations uint u0)
(define-data-var latest-day uint u0)
(define-data-var cumulative-cwi uint u0)

;; data maps
;; Store daily observations
(define-map daily-observations
  { day: uint }
  {
    humidity: uint,
    rainfall: uint,
    wind-speed: uint,
    night-min-temp: int,
    cwi: uint,
    timestamp: uint
  }
)

;; Store aggregated statistics
(define-map cwi-statistics
  { period: uint }
  {
    min-cwi: uint,
    max-cwi: uint,
    avg-cwi: uint,
    count: uint
  }
)

;; Histogram buckets for percentile approximation
(define-map cwi-histogram
  { bucket: uint }
  { count: uint }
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

;; Submit daily observation (operator only)
(define-public (submit-observation (day uint) (humidity uint) (rainfall uint) (wind-speed uint) (night-min-temp int))
  (let
    (
      (cwi (calculate-cwi humidity rainfall wind-speed night-min-temp))
    )
    (asserts! (is-eq tx-sender (var-get operator)) err-operator-only)
    (asserts! (> day u0) err-invalid-day)
    (asserts! (is-none (map-get? daily-observations { day: day })) err-day-already-recorded)
    (asserts! (and 
      (<= humidity max-humidity)
      (<= rainfall max-rainfall)
      (<= wind-speed max-wind-speed)
      (<= night-min-temp max-temperature)
      (>= night-min-temp min-temperature)
    ) err-invalid-parameters)
    
    ;; Store observation
    (map-set daily-observations
      { day: day }
      {
        humidity: humidity,
        rainfall: rainfall,
        wind-speed: wind-speed,
        night-min-temp: night-min-temp,
        cwi: cwi,
        timestamp: stacks-block-height
      }
    )
    
    ;; Update statistics
    (var-set total-observations (+ (var-get total-observations) u1))
    (var-set latest-day day)
    (var-set cumulative-cwi (+ (var-get cumulative-cwi) cwi))
    
    ;; Update histogram
    (update-histogram cwi)
    
    (print { 
      event: "observation-submitted", 
      day: day, 
      cwi: cwi,
      humidity: humidity,
      rainfall: rainfall,
      wind-speed: wind-speed,
      night-min-temp: night-min-temp
    })
    (ok cwi)
  )
)

;; read only functions

;; Get observation by day
(define-read-only (get-observation (day uint))
  (map-get? daily-observations { day: day })
)

;; Get latest observation
(define-read-only (get-latest-observation)
  (let
    (
      (latest (var-get latest-day))
    )
    (if (> latest u0)
      (ok (map-get? daily-observations { day: latest }))
      err-no-data
    )
  )
)

;; Get rolling average CWI for last N days
(define-read-only (get-rolling-average (days uint))
  (let
    (
      (latest (var-get latest-day))
      (start-day (if (> latest days) (- latest days) u0))
    )
    (if (> latest u0)
      (ok (calculate-rolling-average start-day latest))
      err-no-data
    )
  )
)

;; Get overall average CWI
(define-read-only (get-average-cwi)
  (let
    (
      (total (var-get total-observations))
      (cumulative (var-get cumulative-cwi))
    )
    (if (> total u0)
      (ok (/ cumulative total))
      err-no-data
    )
  )
)

;; Get total number of observations
(define-read-only (get-total-observations)
  (ok (var-get total-observations))
)

;; Get current operator
(define-read-only (get-operator)
  (ok (var-get operator))
)

;; Get histogram bucket count
(define-read-only (get-histogram-bucket (bucket uint))
  (default-to { count: u0 } (map-get? cwi-histogram { bucket: bucket }))
)

;; private functions

;; Calculate Canopy Wetness Index from inputs
(define-private (calculate-cwi (humidity uint) (rainfall uint) (wind-speed uint) (night-min-temp int))
  (let
    (
      ;; Normalize humidity (0-10000 to 0-10000)
      (humidity-score humidity)
      
      ;; Normalize rainfall (cap at 50mm, scale to 10000)
      (rainfall-score (if (> rainfall u5000) u10000 (/ (* rainfall u10000) u5000)))
      
      ;; Wind reduces wetness duration (inverse relationship)
      ;; Higher wind = lower score
      (wind-score (if (> wind-speed u2000) u0 (- u10000 (/ (* wind-speed u10000) u2000))))
      
      ;; Temperature effect: warmer nights = higher evaporation = lower wetness
      ;; Optimal pathogen temp ~15-25C, scale accordingly
      (temp-score (calculate-temp-score night-min-temp))
      
      ;; Weighted sum
      (weighted-sum (+
        (/ (* humidity-score humidity-weight) u10000)
        (/ (* rainfall-score rainfall-weight) u10000)
        (/ (* wind-score wind-weight) u10000)
        (/ (* temp-score temp-weight) u10000)
      ))
    )
    weighted-sum
  )
)

;; Calculate temperature score
(define-private (calculate-temp-score (temp int))
  (if (and (>= temp 1500) (<= temp 2500)) ;; 15-25C optimal
    u10000
    (if (< temp 1500)
      (if (< temp 500) u2000 u6000) ;; Cold reduces pathogen activity
      (if (> temp 3000) u3000 u7000) ;; Heat reduces wetness duration
    )
  )
)

;; Calculate rolling average
(define-private (calculate-rolling-average (start-day uint) (end-day uint))
  (let
    (
      (sum (fold + (map get-cwi-for-day (generate-day-list start-day end-day)) u0))
      (count (- end-day start-day))
    )
    (if (> count u0)
      (/ sum count)
      u0
    )
  )
)

;; Helper to get CWI for a specific day
(define-private (get-cwi-for-day (day uint))
  (match (map-get? daily-observations { day: day })
    obs (get cwi obs)
    u0
  )
)

;; Generate list of days (simplified for up to 30 days)
(define-private (generate-day-list (start uint) (end uint))
  (list start (+ start u1) (+ start u2) (+ start u3) (+ start u4)
        (+ start u5) (+ start u6) (+ start u7) (+ start u8) (+ start u9)
        (+ start u10) (+ start u11) (+ start u12) (+ start u13) (+ start u14)
        (+ start u15) (+ start u16) (+ start u17) (+ start u18) (+ start u19)
        (+ start u20) (+ start u21) (+ start u22) (+ start u23) (+ start u24)
        (+ start u25) (+ start u26) (+ start u27) (+ start u28) (+ start u29)
  )
)

;; Update histogram for percentile tracking
(define-private (update-histogram (cwi uint))
  (let
    (
      (bucket (/ cwi u1000)) ;; 10% buckets
      (current (default-to { count: u0 } (map-get? cwi-histogram { bucket: bucket })))
    )
    (map-set cwi-histogram
      { bucket: bucket }
      { count: (+ (get count current) u1) }
    )
  )
)

