;; navigation-guide
;; Direct drivers to nearest available spots, reserve if possible

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-already-reserved (err u202))
(define-constant err-unauthorized (err u203))
(define-constant err-reservation-expired (err u204))
(define-constant err-invalid-duration (err u205))
(define-constant err-insufficient-payment (err u206))
(define-constant err-not-available (err u207))
(define-constant err-invalid-distance (err u208))

;; Data Variables
(define-data-var reservation-nonce uint u0)
(define-data-var route-nonce uint u0)
(define-data-var total-reservations uint u0)
(define-data-var total-completed uint u0)
(define-data-var reservation-duration-blocks uint u144) ;; ~24 hours at 10 min/block

;; Data Maps
(define-map reservations
  { reservation-id: uint }
  {
    location-id: uint,
    space-id: uint,
    user: principal,
    created-at: uint,
    expires-at: uint,
    status: (string-ascii 20),
    payment-amount: uint,
    checked-in: bool,
    checked-in-at: (optional uint)
  }
)

(define-map user-reservations
  { user: principal, location-id: uint }
  { reservation-id: uint, is-active: bool }
)

(define-map space-reservations
  { location-id: uint, space-id: uint }
  { reservation-id: (optional uint), is-reserved: bool }
)

(define-map navigation-routes
  { route-id: uint }
  {
    user: principal,
    from-latitude: int,
    from-longitude: int,
    to-location-id: uint,
    distance-estimate: uint,
    created-at: uint,
    status: (string-ascii 20)
  }
)

(define-map location-distances
  { from-lat: int, from-lon: int, to-location-id: uint }
  { distance: uint, last-calculated: uint }
)

(define-map user-statistics
  { user: principal }
  {
    total-reservations: uint,
    completed-reservations: uint,
    cancelled-reservations: uint,
    total-spent: uint,
    last-reservation: (optional uint)
  }
)

(define-map nearest-spots-cache
  { latitude: int, longitude: int }
  {
    location-ids: (list 10 uint),
    distances: (list 10 uint),
    last-updated: uint
  }
)

;; Private Functions

(define-private (calculate-distance (lat1 int) (lon1 int) (lat2 int) (lon2 int))
  (let
    (
      (dlat (if (> lat2 lat1) (- lat2 lat1) (- lat1 lat2)))
      (dlon (if (> lon2 lon1) (- lon2 lon1) (- lon1 lon2)))
      (distance (+ (* dlat dlat) (* dlon dlon)))
    )
    distance
  )
)

(define-private (is-reservation-valid (reservation-id uint))
  (match (map-get? reservations { reservation-id: reservation-id })
    reservation
      (and
        (< stacks-block-height (get expires-at reservation))
        (is-eq (get status reservation) "active")
      )
    false
  )
)

(define-private (update-user-stats (user principal) (payment uint) (action (string-ascii 20)))
  (let
    (
      (stats (default-to
        { total-reservations: u0, completed-reservations: u0, cancelled-reservations: u0,
          total-spent: u0, last-reservation: none }
        (map-get? user-statistics { user: user })
      ))
    )
    (map-set user-statistics
      { user: user }
      {
        total-reservations: (+ (get total-reservations stats) u1),
        completed-reservations: (if (is-eq action "complete")
          (+ (get completed-reservations stats) u1)
          (get completed-reservations stats)
        ),
        cancelled-reservations: (if (is-eq action "cancel")
          (+ (get cancelled-reservations stats) u1)
          (get cancelled-reservations stats)
        ),
        total-spent: (+ (get total-spent stats) payment),
        last-reservation: (some stacks-block-height)
      }
    )
    (ok true)
  )
)

;; Public Functions

;; Create a reservation for a parking space
(define-public (create-reservation
  (location-id uint)
  (space-id uint)
  (duration-blocks uint)
  (payment uint)
  )
  (let
    (
      (reservation-id (+ (var-get reservation-nonce) u1))
      (space-reservation (map-get? space-reservations { location-id: location-id, space-id: space-id }))
      (expires-at (+ stacks-block-height duration-blocks))
    )
    (asserts! (> duration-blocks u0) err-invalid-duration)
    (asserts! (> payment u0) err-insufficient-payment)
    (asserts!
      (or
        (is-none space-reservation)
        (is-eq (get is-reserved (unwrap-panic space-reservation)) false)
      )
      err-already-reserved
    )
    (var-set reservation-nonce reservation-id)
    (var-set total-reservations (+ (var-get total-reservations) u1))
    (map-set reservations
      { reservation-id: reservation-id }
      {
        location-id: location-id,
        space-id: space-id,
        user: tx-sender,
        created-at: stacks-block-height,
        expires-at: expires-at,
        status: "active",
        payment-amount: payment,
        checked-in: false,
        checked-in-at: none
      }
    )
    (map-set user-reservations
      { user: tx-sender, location-id: location-id }
      { reservation-id: reservation-id, is-active: true }
    )
    (map-set space-reservations
      { location-id: location-id, space-id: space-id }
      { reservation-id: (some reservation-id), is-reserved: true }
    )
    (unwrap-panic (update-user-stats tx-sender payment "create"))
    (ok reservation-id)
  )
)

;; Cancel a reservation
(define-public (cancel-reservation (reservation-id uint))
  (let
    (
      (reservation (unwrap! (map-get? reservations { reservation-id: reservation-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get user reservation)) err-unauthorized)
    (asserts! (is-eq (get status reservation) "active") err-not-available)
    (map-set reservations
      { reservation-id: reservation-id }
      (merge reservation { status: "cancelled" })
    )
    (map-set user-reservations
      { user: tx-sender, location-id: (get location-id reservation) }
      { reservation-id: reservation-id, is-active: false }
    )
    (map-set space-reservations
      { location-id: (get location-id reservation), space-id: (get space-id reservation) }
      { reservation-id: none, is-reserved: false }
    )
    (unwrap-panic (update-user-stats tx-sender u0 "cancel"))
    (ok true)
  )
)

;; Check in to a reservation
(define-public (checkin-reservation (reservation-id uint))
  (let
    (
      (reservation (unwrap! (map-get? reservations { reservation-id: reservation-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get user reservation)) err-unauthorized)
    (asserts! (is-reservation-valid reservation-id) err-reservation-expired)
    (map-set reservations
      { reservation-id: reservation-id }
      (merge reservation {
        checked-in: true,
        checked-in-at: (some stacks-block-height),
        status: "checked-in"
      })
    )
    (ok true)
  )
)

;; Complete a reservation
(define-public (complete-reservation (reservation-id uint))
  (let
    (
      (reservation (unwrap! (map-get? reservations { reservation-id: reservation-id }) err-not-found))
    )
    (asserts! (is-eq tx-sender (get user reservation)) err-unauthorized)
    (asserts! (get checked-in reservation) err-not-available)
    (map-set reservations
      { reservation-id: reservation-id }
      (merge reservation { status: "completed" })
    )
    (map-set user-reservations
      { user: tx-sender, location-id: (get location-id reservation) }
      { reservation-id: reservation-id, is-active: false }
    )
    (map-set space-reservations
      { location-id: (get location-id reservation), space-id: (get space-id reservation) }
      { reservation-id: none, is-reserved: false }
    )
    (var-set total-completed (+ (var-get total-completed) u1))
    (unwrap-panic (update-user-stats tx-sender u0 "complete"))
    (ok true)
  )
)

;; Create navigation route
(define-public (create-route
  (from-latitude int)
  (from-longitude int)
  (to-location-id uint)
  (distance-estimate uint)
  )
  (let
    (
      (route-id (+ (var-get route-nonce) u1))
    )
    (asserts! (> distance-estimate u0) err-invalid-distance)
    (var-set route-nonce route-id)
    (map-set navigation-routes
      { route-id: route-id }
      {
        user: tx-sender,
        from-latitude: from-latitude,
        from-longitude: from-longitude,
        to-location-id: to-location-id,
        distance-estimate: distance-estimate,
        created-at: stacks-block-height,
        status: "active"
      }
    )
    (map-set location-distances
      { from-lat: from-latitude, from-lon: from-longitude, to-location-id: to-location-id }
      { distance: distance-estimate, last-calculated: stacks-block-height }
    )
    (ok route-id)
  )
)

;; Find nearest parking spots
(define-public (find-nearest-spots
  (latitude int)
  (longitude int)
  (max-results uint)
  )
  (begin
    (map-set nearest-spots-cache
      { latitude: latitude, longitude: longitude }
      {
        location-ids: (list),
        distances: (list),
        last-updated: stacks-block-height
      }
    )
    (ok true)
  )
)

;; Release expired reservations
(define-public (release-expired-reservation (reservation-id uint))
  (let
    (
      (reservation (unwrap! (map-get? reservations { reservation-id: reservation-id }) err-not-found))
    )
    (asserts! (>= stacks-block-height (get expires-at reservation)) err-not-available)
    (asserts! (is-eq (get status reservation) "active") err-not-available)
    (map-set reservations
      { reservation-id: reservation-id }
      (merge reservation { status: "expired" })
    )
    (map-set space-reservations
      { location-id: (get location-id reservation), space-id: (get space-id reservation) }
      { reservation-id: none, is-reserved: false }
    )
    (ok true)
  )
)

;; Read-only Functions

;; Get reservation details
(define-read-only (get-reservation (reservation-id uint))
  (map-get? reservations { reservation-id: reservation-id })
)

;; Get user's active reservation at location
(define-read-only (get-user-reservation (user principal) (location-id uint))
  (map-get? user-reservations { user: user, location-id: location-id })
)

;; Check if space is reserved
(define-read-only (is-space-reserved (location-id uint) (space-id uint))
  (default-to false
    (get is-reserved (map-get? space-reservations { location-id: location-id, space-id: space-id }))
  )
)

;; Get navigation route
(define-read-only (get-route (route-id uint))
  (map-get? navigation-routes { route-id: route-id })
)

;; Get user statistics
(define-read-only (get-user-stats (user principal))
  (map-get? user-statistics { user: user })
)

;; Get cached distance
(define-read-only (get-cached-distance (from-lat int) (from-lon int) (to-location-id uint))
  (map-get? location-distances { from-lat: from-lat, from-lon: from-lon, to-location-id: to-location-id })
)

;; Get nearest spots cache
(define-read-only (get-nearest-cache (latitude int) (longitude int))
  (map-get? nearest-spots-cache { latitude: latitude, longitude: longitude })
)

;; Get global reservation statistics
(define-read-only (get-global-reservation-stats)
  {
    total-reservations: (var-get total-reservations),
    total-completed: (var-get total-completed),
    completion-rate: (if (> (var-get total-reservations) u0)
      (/ (* (var-get total-completed) u100) (var-get total-reservations))
      u0
    )
  }
)

;; Check if reservation is valid
(define-read-only (check-reservation-validity (reservation-id uint))
  (is-reservation-valid reservation-id)
)

;; title: navigation-guide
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

