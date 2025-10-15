;; Supply Chain Insurer
;; Automated insurance platform for goods in transit with IoT tracking and instant claim settlements
;; Provides real-time monitoring, automated coverage, and smart contract-based payouts

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u401))
(define-constant ERR_NOT_FOUND (err u404))
(define-constant ERR_ALREADY_EXISTS (err u409))
(define-constant ERR_INVALID_AMOUNT (err u400))
(define-constant ERR_INSUFFICIENT_FUNDS (err u402))
(define-constant ERR_POLICY_EXPIRED (err u410))
(define-constant ERR_POLICY_INACTIVE (err u411))
(define-constant ERR_CLAIM_DENIED (err u412))
(define-constant ERR_INVALID_COORDINATES (err u413))

;; Platform fees and limits
(define-constant PLATFORM_FEE u300) ;; 3% in basis points
(define-constant MIN_PREMIUM u10000) ;; 10,000 microSTX minimum
(define-constant MAX_COVERAGE u100000000) ;; 100 STX maximum coverage
(define-constant BASE_PREMIUM_RATE u200) ;; 2% of coverage value

;; Data Variables
(define-data-var next-policy-id uint u1)
(define-data-var next-claim-id uint u1)
(define-data-var total-platform-fees uint u0)
(define-data-var total-policies-created uint u0)
(define-data-var total-claims-processed uint u0)
(define-data-var total-payouts uint u0)

;; Insurance Policy Structure
(define-map insurance-policies uint {
  policyholder: principal,
  shipment-id: (string-ascii 64),
  cargo-type: (string-ascii 32),
  coverage-amount: uint,
  premium-paid: uint,
  origin-lat: int,
  origin-lon: int,
  destination-lat: int,
  destination-lon: int,
  departure-time: uint,
  estimated-arrival: uint,
  policy-duration: uint, ;; in blocks
  is-active: bool,
  policy-status: (string-ascii 16), ;; "active", "expired", "claimed", "cancelled"
  created-at: uint,
  risk-score: uint, ;; 0-10000 (0-100%)
  temperature-min: int,
  temperature-max: int,
  humidity-max: uint,
  shock-threshold: uint
})

;; IoT Data Tracking
(define-map iot-data { policy-id: uint, timestamp: uint } {
  latitude: int,
  longitude: int,
  temperature: int,
  humidity: uint,
  shock-level: uint,
  battery-level: uint,
  signal-strength: uint,
  data-verified: bool
})

;; Claims Structure
(define-map insurance-claims uint {
  policy-id: uint,
  claim-type: (string-ascii 32), ;; "damage", "loss", "delay", "temperature", "shock"
  claim-amount: uint,
  evidence-hash: (buff 32),
  iot-evidence: bool,
  claim-status: (string-ascii 16), ;; "pending", "approved", "denied", "paid"
  filed-at: uint,
  processed-at: uint,
  payout-amount: uint,
  assessor: (optional principal)
})

;; Risk Assessment Data
(define-map risk-factors {
  cargo-type: (string-ascii 32),
  route-risk: uint, ;; based on origin-destination
  weather-risk: uint,
  carrier-risk: uint
} uint) ;; combined risk score

;; Policyholder Profiles
(define-map policyholder-profiles principal {
  total-policies: uint,
  total-claims: uint,
  total-payouts: uint,
  risk-rating: uint,
  is-approved: bool,
  registration-date: uint
})

;; Geofencing Zones
(define-map geofence-zones uint {
  policy-id: uint,
  zone-type: (string-ascii 16), ;; "origin", "destination", "checkpoint"
  center-lat: int,
  center-lon: int,
  radius-meters: uint,
  entered: bool,
  entry-time: uint,
  exit-time: uint
})

;; Cargo Type Risk Multipliers
(define-map cargo-risk-multipliers (string-ascii 32) uint)

;; Route Risk Assessment
(define-map route-risks { origin-lat: int, origin-lon: int, dest-lat: int, dest-lon: int } uint)

;; Private Functions

(define-private (calculate-platform-fee (amount uint))
  (/ (* amount PLATFORM_FEE) u10000)
)

(define-private (calculate-premium (coverage uint) (risk-score uint) (duration uint))
  (let (
    (base-premium (/ (* coverage BASE_PREMIUM_RATE) u10000))
    (risk-multiplier (+ u10000 risk-score)) ;; 100% + risk percentage
    (duration-factor (if (> duration u1440) u12000 u10000)) ;; 20% extra for >1 day
  )
    (/ (* (* base-premium risk-multiplier) duration-factor) (* u10000 u10000))
  )
)

(define-private (assess-risk (cargo-type (string-ascii 32)) (origin-lat int) (origin-lon int) (dest-lat int) (dest-lon int))
  (let (
    (cargo-risk (default-to u1000 (map-get? cargo-risk-multipliers cargo-type)))
    (route-risk (default-to u500 (map-get? route-risks { origin-lat: origin-lat, origin-lon: origin-lon, dest-lat: dest-lat, dest-lon: dest-lon })))
  )
    (if (> (+ cargo-risk route-risk) u5000)
      u5000 ;; Cap at 50% risk
      (+ cargo-risk route-risk)
    )
  )
)

(define-private (is-within-geofence (lat int) (lon int) (center-lat int) (center-lon int) (radius uint))
  ;; Simplified distance calculation for demonstration
  (let (
    (lat-diff (if (> lat center-lat) (- lat center-lat) (- center-lat lat)))
    (lon-diff (if (> lon center-lon) (- lon center-lon) (- center-lon lon)))
    (distance-squared (+ (* lat-diff lat-diff) (* lon-diff lon-diff)))
  )
    ;; Rough approximation - in production would use proper haversine formula
    (< distance-squared (* (to-int radius) (to-int radius)))
  )
)

(define-private (validate-iot-data (temperature int) (humidity uint) (shock uint))
  (and 
    (>= temperature -40) ;; -40C minimum
    (<= temperature 80)  ;; 80C maximum
    (<= humidity u100)   ;; 100% max humidity
    (<= shock u1000)     ;; shock level cap
  )
)

;; Public Functions

;; Initialize platform with cargo risk multipliers
(define-public (initialize-platform)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    
    ;; Set cargo type risk multipliers
    (map-set cargo-risk-multipliers "Electronics" u800)
    (map-set cargo-risk-multipliers "Pharmaceuticals" u1200)
    (map-set cargo-risk-multipliers "Perishables" u1500)
    (map-set cargo-risk-multipliers "Machinery" u600)
    (map-set cargo-risk-multipliers "Textiles" u400)
    (map-set cargo-risk-multipliers "Chemicals" u2000)
    (map-set cargo-risk-multipliers "Automotive" u700)
    
    (ok true)
  )
)

;; Create insurance policy
(define-public (create-policy
  (shipment-id (string-ascii 64))
  (cargo-type (string-ascii 32))
  (coverage-amount uint)
  (origin-lat int)
  (origin-lon int)
  (destination-lat int)
  (destination-lon int)
  (estimated-duration uint)
  (temperature-min int)
  (temperature-max int)
  (humidity-max uint)
)
  (let (
    (policy-id (var-get next-policy-id))
    (risk-score (assess-risk cargo-type origin-lat origin-lon destination-lat destination-lon))
    (premium (calculate-premium coverage-amount risk-score estimated-duration))
    (platform-fee (calculate-platform-fee premium))
    (total-cost (+ premium platform-fee))
  )
    (asserts! (> coverage-amount u0) ERR_INVALID_AMOUNT)
    (asserts! (<= coverage-amount MAX_COVERAGE) ERR_INVALID_AMOUNT)
    (asserts! (>= premium MIN_PREMIUM) ERR_INVALID_AMOUNT)
    (asserts! (> estimated-duration u0) ERR_INVALID_AMOUNT)
    
    ;; Transfer premium and fee
    (try! (stx-transfer? total-cost tx-sender (as-contract tx-sender)))
    
    ;; Create policy
    (map-set insurance-policies policy-id {
      policyholder: tx-sender,
      shipment-id: shipment-id,
      cargo-type: cargo-type,
      coverage-amount: coverage-amount,
      premium-paid: premium,
      origin-lat: origin-lat,
      origin-lon: origin-lon,
      destination-lat: destination-lat,
      destination-lon: destination-lon,
      departure-time: block-height,
      estimated-arrival: (+ block-height estimated-duration),
      policy-duration: estimated-duration,
      is-active: true,
      policy-status: "active",
      created-at: block-height,
      risk-score: risk-score,
      temperature-min: temperature-min,
      temperature-max: temperature-max,
      humidity-max: humidity-max,
      shock-threshold: u100
    })
    
    ;; Update platform statistics
    (var-set total-platform-fees (+ (var-get total-platform-fees) platform-fee))
    (var-set next-policy-id (+ policy-id u1))
    (var-set total-policies-created (+ (var-get total-policies-created) u1))
    
    ;; Update policyholder profile
    (let ((profile (default-to { total-policies: u0, total-claims: u0, total-payouts: u0, risk-rating: u5000, is-approved: true, registration-date: block-height } 
                                (map-get? policyholder-profiles tx-sender))))
      (map-set policyholder-profiles tx-sender (merge profile {
        total-policies: (+ (get total-policies profile) u1)
      }))
    )
    
    (print {
      event: "policy-created",
      policy-id: policy-id,
      policyholder: tx-sender,
      coverage: coverage-amount,
      premium: premium
    })
    
    (ok policy-id)
  )
)

;; Submit IoT sensor data
(define-public (submit-iot-data
  (policy-id uint)
  (latitude int)
  (longitude int)
  (temperature int)
  (humidity uint)
  (shock-level uint)
  (battery-level uint)
)
  (let (
    (policy-data (unwrap! (map-get? insurance-policies policy-id) ERR_NOT_FOUND))
    (timestamp block-height)
  )
    ;; Verify policy is active
    (asserts! (get is-active policy-data) ERR_POLICY_INACTIVE)
    (asserts! (validate-iot-data temperature humidity shock-level) ERR_INVALID_AMOUNT)
    
    ;; Store IoT data
    (map-set iot-data { policy-id: policy-id, timestamp: timestamp } {
      latitude: latitude,
      longitude: longitude,
      temperature: temperature,
      humidity: humidity,
      shock-level: shock-level,
      battery-level: battery-level,
      signal-strength: u80, ;; Default signal strength
      data-verified: true
    })
    
    ;; Check for automatic claim triggers
    (let ((auto-claim-triggered
           (or 
             (< temperature (get temperature-min policy-data))
             (> temperature (get temperature-max policy-data))
             (> humidity (get humidity-max policy-data))
             (> shock-level (get shock-threshold policy-data))
           )))
      (if auto-claim-triggered
        (begin
          (try! (auto-process-claim policy-id "environmental" (/ (get coverage-amount policy-data) u2)))
          (ok true)
        )
        (ok true)
      )
    )
  )
)

;; File insurance claim
(define-public (file-claim
  (policy-id uint)
  (claim-type (string-ascii 32))
  (claim-amount uint)
  (evidence-hash (buff 32))
)
  (let (
    (policy-data (unwrap! (map-get? insurance-policies policy-id) ERR_NOT_FOUND))
    (claim-id (var-get next-claim-id))
  )
    (asserts! (is-eq tx-sender (get policyholder policy-data)) ERR_UNAUTHORIZED)
    (asserts! (get is-active policy-data) ERR_POLICY_INACTIVE)
    (asserts! (<= claim-amount (get coverage-amount policy-data)) ERR_INVALID_AMOUNT)
    
    ;; Create claim record
    (map-set insurance-claims claim-id {
      policy-id: policy-id,
      claim-type: claim-type,
      claim-amount: claim-amount,
      evidence-hash: evidence-hash,
      iot-evidence: false,
      claim-status: "pending",
      filed-at: block-height,
      processed-at: u0,
      payout-amount: u0,
      assessor: none
    })
    
    (var-set next-claim-id (+ claim-id u1))
    
    (print {
      event: "claim-filed",
      policy-id: policy-id,
      claim-id: claim-id,
      claim-type: claim-type,
      amount: claim-amount
    })
    
    (ok claim-id)
  )
)

;; Auto-process claim (internal function for IoT triggers)
(define-private (auto-process-claim (policy-id uint) (claim-type (string-ascii 32)) (payout-amount uint))
  (let (
    (policy-data (unwrap! (map-get? insurance-policies policy-id) ERR_NOT_FOUND))
    (claim-id (var-get next-claim-id))
  )
    ;; Create claim record
    (map-set insurance-claims claim-id {
      policy-id: policy-id,
      claim-type: claim-type,
      claim-amount: payout-amount,
      evidence-hash: 0x00,
      iot-evidence: true,
      claim-status: "approved",
      filed-at: block-height,
      processed-at: block-height,
      payout-amount: payout-amount,
      assessor: (some tx-sender)
    })
    
    ;; Process payout
    (try! (as-contract (stx-transfer? payout-amount tx-sender (get policyholder policy-data))))
    
    ;; Update policy status
    (map-set insurance-policies policy-id (merge policy-data { policy-status: "claimed" }))
    
    ;; Update statistics
    (var-set next-claim-id (+ claim-id u1))
    (var-set total-claims-processed (+ (var-get total-claims-processed) u1))
    (var-set total-payouts (+ (var-get total-payouts) payout-amount))
    
    (ok claim-id)
  )
)

;; Approve claim (manual assessment)
(define-public (approve-claim (claim-id uint) (payout-amount uint))
  (let (
    (claim-data (unwrap! (map-get? insurance-claims claim-id) ERR_NOT_FOUND))
    (policy-data (unwrap! (map-get? insurance-policies (get policy-id claim-data)) ERR_NOT_FOUND))
  )
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (is-eq (get claim-status claim-data) "pending") ERR_CLAIM_DENIED)
    (asserts! (<= payout-amount (get claim-amount claim-data)) ERR_INVALID_AMOUNT)
    
    ;; Update claim
    (map-set insurance-claims claim-id (merge claim-data {
      claim-status: "approved",
      processed-at: block-height,
      payout-amount: payout-amount,
      assessor: (some tx-sender)
    }))
    
    ;; Process payout
    (try! (as-contract (stx-transfer? payout-amount tx-sender (get policyholder policy-data))))
    
    ;; Update policy status if full coverage paid
    (if (>= payout-amount (get coverage-amount policy-data))
      (map-set insurance-policies (get policy-id claim-data) (merge policy-data { policy-status: "claimed" }))
      true
    )
    
    ;; Update statistics
    (var-set total-claims-processed (+ (var-get total-claims-processed) u1))
    (var-set total-payouts (+ (var-get total-payouts) payout-amount))
    
    (print {
      event: "claim-approved",
      claim-id: claim-id,
      payout-amount: payout-amount
    })
    
    (ok true)
  )
)

;; Read-only functions

(define-read-only (get-policy (policy-id uint))
  (map-get? insurance-policies policy-id)
)

(define-read-only (get-claim (claim-id uint))
  (map-get? insurance-claims claim-id)
)

(define-read-only (get-iot-data (policy-id uint) (timestamp uint))
  (map-get? iot-data { policy-id: policy-id, timestamp: timestamp })
)

(define-read-only (get-policyholder-profile (holder principal))
  (map-get? policyholder-profiles holder)
)

(define-read-only (calculate-quote (coverage uint) (cargo-type (string-ascii 32)) (duration uint))
  (let ((risk-score (default-to u1000 (map-get? cargo-risk-multipliers cargo-type))))
    (calculate-premium coverage risk-score duration)
  )
)

(define-read-only (get-platform-stats)
  {
    total-policies: (- (var-get next-policy-id) u1),
    total-claims: (- (var-get next-claim-id) u1),
    total-platform-fees: (var-get total-platform-fees),
    policies-created: (var-get total-policies-created),
    claims-processed: (var-get total-claims-processed),
    total-payouts: (var-get total-payouts)
  }
)

