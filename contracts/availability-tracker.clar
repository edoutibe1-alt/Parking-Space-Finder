;; availability-tracker
;; Crowdsource or sensor data for lot/street availability

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-invalid-capacity (err u103))
(define-constant err-unauthorized (err u104))
(define-constant err-invalid-status (err u105))

;; Data Variables
(define-data-var location-nonce uint u0)
(define-data-var total-locations uint u0)
(define-data-var total-spaces uint u0)
(define-data-var total-available uint u0)

;; Data Maps
(define-map parking-locations
  { location-id: uint }
  {
    name: (string-ascii 100),
    location-type: (string-ascii 20),
    total-capacity: uint,
    available-spaces: uint,
    owner: principal,
    latitude: int,
    longitude: int,
    price-per-hour: uint,
    is-active: bool,
    created-at: uint
  }
)

(define-map parking-spaces
  { location-id: uint, space-id: uint }
  {
    is-occupied: bool,
    occupied-by: (optional principal),
    occupied-since: (optional uint),
    last-updated: uint,
    sensor-id: (optional (string-ascii 50))
  }
)

(define-map location-operators
  { location-id: uint, operator: principal }
  { authorized: bool }
)

(define-map user-reports
  { location-id: uint, reporter: principal, timestamp: uint }
  {
    spaces-available: uint,
    confidence-score: uint
  }
)

(define-map location-statistics
  { location-id: uint }
  {
    total-reports: uint,
    total-updates: uint,
    average-occupancy: uint,
    peak-hours: (list 24 uint),
    last-full: (optional uint)
  }
)

;; Private Functions
(define-private (is-location-operator (location-id uint) (user principal))
  (default-to false
    (get authorized (map-get? location-operators { location-id: location-id, operator: user }))
  )
)

(define-private (update-statistics (location-id uint) (available uint) (capacity uint))
  (let
    (
      (stats (default-to
        { total-reports: u0, total-updates: u0, average-occupancy: u0,
          peak-hours: (list u0 u0 u0 u0 u0 u0 u0 u0 u0 u0 u0 u0 u0 u0 u0 u0 u0 u0 u0 u0 u0 u0 u0 u0),
          last-full: none }
        (map-get? location-statistics { location-id: location-id })
      ))
      (occupancy-rate (if (> capacity u0) (/ (* (- capacity available) u100) capacity) u0))
      (new-total (+ (get total-updates stats) u1))
      (new-avg (/ (+ (* (get average-occupancy stats) (get total-updates stats)) occupancy-rate) new-total))
      (current-height stacks-block-height)
    )
    (map-set location-statistics
      { location-id: location-id }
      (merge stats {
        total-updates: new-total,
        average-occupancy: new-avg,
        last-full: (if (is-eq available u0) (some current-height) (get last-full stats))
      })
    )
    (ok true)
  )
)

;; Public Functions

;; Register a new parking location
(define-public (register-location
  (name (string-ascii 100))
  (location-type (string-ascii 20))
  (capacity uint)
  (latitude int)
  (longitude int)
  (price-per-hour uint)
  )
  (let
    (
      (location-id (+ (var-get location-nonce) u1))
    )
    (asserts! (> capacity u0) err-invalid-capacity)
    (var-set location-nonce location-id)
    (var-set total-locations (+ (var-get total-locations) u1))
    (var-set total-spaces (+ (var-get total-spaces) capacity))
    (var-set total-available (+ (var-get total-available) capacity))
    (map-set parking-locations
      { location-id: location-id }
      {
        name: name,
        location-type: location-type,
        total-capacity: capacity,
        available-spaces: capacity,
        owner: tx-sender,
        latitude: latitude,
        longitude: longitude,
        price-per-hour: price-per-hour,
        is-active: true,
        created-at: stacks-block-height
      }
    )
    (map-set location-operators
      { location-id: location-id, operator: tx-sender }
      { authorized: true }
    )
    (map-set location-statistics
      { location-id: location-id }
      {
        total-reports: u0,
        total-updates: u0,
        average-occupancy: u0,
        peak-hours: (list u0 u0 u0 u0 u0 u0 u0 u0 u0 u0 u0 u0 u0 u0 u0 u0 u0 u0 u0 u0 u0 u0 u0 u0),
        last-full: none
      }
    )
    (ok location-id)
  )
)

;; Add operator authorization for a location
(define-public (authorize-operator (location-id uint) (operator principal))
  (let
    (
      (location (unwrap! (map-get? parking-locations { location-id: location-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get owner location)) err-owner-only)
    (ok (map-set location-operators
      { location-id: location-id, operator: operator }
      { authorized: true }
    ))
  )
)

;; Update parking space availability for a specific space
(define-public (update-space-status
  (location-id uint)
  (space-id uint)
  (is-occupied bool)
  (occupant (optional principal))
  (sensor-id (optional (string-ascii 50)))
  )
  (let
    (
      (location (unwrap! (map-get? parking-locations { location-id: location-id }) err-not-found))
      (space (default-to { is-occupied: false, occupied-by: none, occupied-since: none, last-updated: u0, sensor-id: none }
                         (map-get? parking-spaces { location-id: location-id, space-id: space-id })))
      (was-occupied (get is-occupied space))
    )
    (asserts! (or (is-eq tx-sender (get owner location)) (is-location-operator location-id tx-sender)) err-unauthorized)
    (asserts! (< space-id (get total-capacity location)) err-invalid-status)
    (map-set parking-spaces
      { location-id: location-id, space-id: space-id }
      {
        is-occupied: is-occupied,
        occupied-by: occupant,
        occupied-since: (if is-occupied (some stacks-block-height) none),
        last-updated: stacks-block-height,
        sensor-id: sensor-id
      }
    )
    (let
      (
        (available-change (if (and (not was-occupied) is-occupied)
          (- u0 u1)
          (if (and was-occupied (not is-occupied)) u1 u0)
        ))
        (new-available (+ (get available-spaces location) available-change))
      )
      (map-set parking-locations
        { location-id: location-id }
        (merge location { available-spaces: new-available })
      )
      (var-set total-available (+ (var-get total-available) available-change))
      (unwrap-panic (update-statistics location-id new-available (get total-capacity location)))
      (ok true)
    )
  )
)

;; Submit crowdsourced availability report
(define-public (submit-availability-report
  (location-id uint)
  (spaces-available uint)
  (confidence-score uint)
  )
  (let
    (
      (location (unwrap! (map-get? parking-locations { location-id: location-id }) err-not-found))
      (stats (unwrap! (map-get? location-statistics { location-id: location-id }) err-not-found))
    )
    (asserts! (<= spaces-available (get total-capacity location)) err-invalid-status)
    (asserts! (<= confidence-score u100) err-invalid-status)
    (map-set user-reports
      { location-id: location-id, reporter: tx-sender, timestamp: stacks-block-height }
      {
        spaces-available: spaces-available,
        confidence-score: confidence-score
      }
    )
    (map-set location-statistics
      { location-id: location-id }
      (merge stats { total-reports: (+ (get total-reports stats) u1) })
    )
    (ok true)
  )
)

;; Toggle location active status
(define-public (toggle-location-status (location-id uint))
  (let
    (
      (location (unwrap! (map-get? parking-locations { location-id: location-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get owner location)) err-owner-only)
    (ok (map-set parking-locations
      { location-id: location-id }
      (merge location { is-active: (not (get is-active location)) })
    ))
  )
)

;; Read-only Functions

;; Get location details
(define-read-only (get-location (location-id uint))
  (map-get? parking-locations { location-id: location-id })
)

;; Get space status
(define-read-only (get-space-status (location-id uint) (space-id uint))
  (map-get? parking-spaces { location-id: location-id, space-id: space-id })
)

;; Get location statistics
(define-read-only (get-location-stats (location-id uint))
  (map-get? location-statistics { location-id: location-id })
)

;; Get global statistics
(define-read-only (get-global-stats)
  {
    total-locations: (var-get total-locations),
    total-spaces: (var-get total-spaces),
    total-available: (var-get total-available),
    occupancy-rate: (if (> (var-get total-spaces) u0)
      (/ (* (- (var-get total-spaces) (var-get total-available)) u100) (var-get total-spaces))
      u0
    )
  }
)

;; Check if user is authorized operator
(define-read-only (is-authorized-operator (location-id uint) (operator principal))
  (is-location-operator location-id operator)
)

;; Get user report
(define-read-only (get-user-report (location-id uint) (reporter principal) (timestamp uint))
  (map-get? user-reports { location-id: location-id, reporter: reporter, timestamp: timestamp })
)

;; title: availability-tracker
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

