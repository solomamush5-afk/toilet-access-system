;; title: toilet-access
;; version: 1.0.0
;; summary: Token-powered public toilets access system with micropayments
;; description: Manages facility registration, access token purchasing, usage tracking, and rating system for public sanitary facilities

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u100))
(define-constant ERR_FACILITY_NOT_FOUND (err u101))
(define-constant ERR_FACILITY_INACTIVE (err u102))
(define-constant ERR_INSUFFICIENT_PAYMENT (err u103))
(define-constant ERR_ACCESS_TOKEN_NOT_FOUND (err u104))
(define-constant ERR_ACCESS_TOKEN_EXPIRED (err u105))
(define-constant ERR_ACCESS_TOKEN_ALREADY_USED (err u106))
(define-constant ERR_INVALID_RATING (err u107))
(define-constant ERR_FACILITY_ALREADY_EXISTS (err u108))
(define-constant ERR_INVALID_PRICE (err u109))
(define-constant ERR_NO_EARNINGS_TO_WITHDRAW (err u110))
(define-constant ERR_INVALID_LOCATION (err u111))
(define-constant ERR_TRANSFER_FAILED (err u112))

(define-constant TOKEN_VALIDITY_PERIOD u3600) ;; 1 hour in seconds
(define-constant MIN_RATING u1)
(define-constant MAX_RATING u5)
(define-constant MIN_PRICE u1000) ;; Minimum 0.001 STX in microstacks
(define-constant MAX_PRICE u100000000) ;; Maximum 100 STX in microstacks

;; data vars
(define-data-var facility-counter uint u0)
(define-data-var access-token-counter uint u0)
(define-data-var total-facilities uint u0)
(define-data-var total-transactions uint u0)
(define-data-var platform-fee-percentage uint u5) ;; 5% platform fee

;; data maps
(define-map facilities
  { facility-id: uint }
  {
    operator: principal,
    location-name: (string-ascii 100),
    latitude: int,
    longitude: int,
    price-per-use: uint,
    is-active: bool,
    total-uses: uint,
    total-revenue: uint,
    average-rating: uint,
    total-ratings: uint,
    created-at: uint,
    amenities: (string-ascii 200)
  }
)

(define-map facility-operators
  { operator: principal, facility-id: uint }
  { authorized: bool }
)

(define-map access-tokens
  { token-id: uint }
  {
    owner: principal,
    facility-id: uint,
    purchased-at: uint,
    expires-at: uint,
    is-used: bool,
    used-at: (optional uint)
  }
)

(define-map user-tokens
  { user: principal, facility-id: uint }
  { active-token-id: (optional uint) }
)

(define-map facility-ratings
  { user: principal, facility-id: uint }
  { rating: uint, timestamp: uint }
)

(define-map operator-earnings
  { operator: principal }
  { total-earnings: uint, withdrawn: uint, pending: uint }
)

(define-map user-visit-history
  { user: principal, facility-id: uint }
  { visit-count: uint, last-visit: uint }
)

(define-map facility-location-index
  { location-name: (string-ascii 100) }
  { facility-id: uint }
)

;; private functions
(define-private (calculate-platform-fee (amount uint))
  (/ (* amount (var-get platform-fee-percentage)) u100)
)

(define-private (calculate-operator-share (amount uint))
  (- amount (calculate-platform-fee amount))
)

(define-private (is-facility-operator (facility-id uint) (caller principal))
  (match (map-get? facilities { facility-id: facility-id })
    facility (is-eq (get operator facility) caller)
    false
  )
)

(define-private (update-operator-earnings (operator principal) (amount uint))
  (let
    (
      (current-earnings (default-to
        { total-earnings: u0, withdrawn: u0, pending: u0 }
        (map-get? operator-earnings { operator: operator })
      ))
    )
    (map-set operator-earnings
      { operator: operator }
      {
        total-earnings: (+ (get total-earnings current-earnings) amount),
        withdrawn: (get withdrawn current-earnings),
        pending: (+ (get pending current-earnings) amount)
      }
    )
  )
)

(define-private (update-facility-rating (facility-id uint) (new-rating uint))
  (match (map-get? facilities { facility-id: facility-id })
    facility
      (let
        (
          (current-total (get total-ratings facility))
          (current-average (get average-rating facility))
          (new-total (+ current-total u1))
          (new-average (/ (+ (* current-average current-total) new-rating) new-total))
        )
        (map-set facilities
          { facility-id: facility-id }
          (merge facility {
            average-rating: new-average,
            total-ratings: new-total
          })
        )
        (ok true)
      )
    ERR_FACILITY_NOT_FOUND
  )
)

;; public functions
(define-public (register-facility
  (location-name (string-ascii 100))
  (latitude int)
  (longitude int)
  (price-per-use uint)
  (amenities (string-ascii 200))
)
  (let
    (
      (new-facility-id (+ (var-get facility-counter) u1))
      (caller tx-sender)
    )
    (asserts! (and (>= price-per-use MIN_PRICE) (<= price-per-use MAX_PRICE)) ERR_INVALID_PRICE)
    (asserts! (> (len location-name) u0) ERR_INVALID_LOCATION)
    (asserts! (is-none (map-get? facility-location-index { location-name: location-name })) ERR_FACILITY_ALREADY_EXISTS)
    
    (map-set facilities
      { facility-id: new-facility-id }
      {
        operator: caller,
        location-name: location-name,
        latitude: latitude,
        longitude: longitude,
        price-per-use: price-per-use,
        is-active: true,
        total-uses: u0,
        total-revenue: u0,
        average-rating: u0,
        total-ratings: u0,
        created-at: burn-block-height,
        amenities: amenities
      }
    )
    
    (map-set facility-operators
      { operator: caller, facility-id: new-facility-id }
      { authorized: true }
    )
    
    (map-set facility-location-index
      { location-name: location-name }
      { facility-id: new-facility-id }
    )
    
    (var-set facility-counter new-facility-id)
    (var-set total-facilities (+ (var-get total-facilities) u1))
    
    (ok new-facility-id)
  )
)

(define-public (update-facility-price (facility-id uint) (new-price uint))
  (let
    (
      (caller tx-sender)
    )
    (asserts! (is-facility-operator facility-id caller) ERR_UNAUTHORIZED)
    (asserts! (and (>= new-price MIN_PRICE) (<= new-price MAX_PRICE)) ERR_INVALID_PRICE)
    
    (match (map-get? facilities { facility-id: facility-id })
      facility
        (begin
          (map-set facilities
            { facility-id: facility-id }
            (merge facility { price-per-use: new-price })
          )
          (ok true)
        )
      ERR_FACILITY_NOT_FOUND
    )
  )
)

(define-public (deactivate-facility (facility-id uint))
  (let
    (
      (caller tx-sender)
    )
    (asserts! (is-facility-operator facility-id caller) ERR_UNAUTHORIZED)
    
    (match (map-get? facilities { facility-id: facility-id })
      facility
        (begin
          (map-set facilities
            { facility-id: facility-id }
            (merge facility { is-active: false })
          )
          (ok true)
        )
      ERR_FACILITY_NOT_FOUND
    )
  )
)

(define-public (activate-facility (facility-id uint))
  (let
    (
      (caller tx-sender)
    )
    (asserts! (is-facility-operator facility-id caller) ERR_UNAUTHORIZED)
    
    (match (map-get? facilities { facility-id: facility-id })
      facility
        (begin
          (map-set facilities
            { facility-id: facility-id }
            (merge facility { is-active: true })
          )
          (ok true)
        )
      ERR_FACILITY_NOT_FOUND
    )
  )
)

(define-public (purchase-access (facility-id uint))
  (let
    (
      (caller tx-sender)
      (facility (unwrap! (map-get? facilities { facility-id: facility-id }) ERR_FACILITY_NOT_FOUND))
      (price (get price-per-use facility))
      (operator (get operator facility))
      (operator-share (calculate-operator-share price))
      (new-token-id (+ (var-get access-token-counter) u1))
      (current-block burn-block-height)
      (expiry-block (+ current-block TOKEN_VALIDITY_PERIOD))
    )
    (asserts! (get is-active facility) ERR_FACILITY_INACTIVE)
    
    (try! (stx-transfer? price caller (as-contract tx-sender)))
    
    (map-set access-tokens
      { token-id: new-token-id }
      {
        owner: caller,
        facility-id: facility-id,
        purchased-at: current-block,
        expires-at: expiry-block,
        is-used: false,
        used-at: none
      }
    )
    
    (map-set user-tokens
      { user: caller, facility-id: facility-id }
      { active-token-id: (some new-token-id) }
    )
    
    (update-operator-earnings operator operator-share)
    
    (map-set facilities
      { facility-id: facility-id }
      (merge facility {
        total-revenue: (+ (get total-revenue facility) price)
      })
    )
    
    (var-set access-token-counter new-token-id)
    (var-set total-transactions (+ (var-get total-transactions) u1))
    
    (ok new-token-id)
  )
)

(define-public (verify-access (token-id uint))
  (let
    (
      (caller tx-sender)
      (token (unwrap! (map-get? access-tokens { token-id: token-id }) ERR_ACCESS_TOKEN_NOT_FOUND))
      (facility-id (get facility-id token))
      (facility (unwrap! (map-get? facilities { facility-id: facility-id }) ERR_FACILITY_NOT_FOUND))
      (current-block burn-block-height)
    )
    (asserts! (is-eq (get owner token) caller) ERR_UNAUTHORIZED)
    (asserts! (not (get is-used token)) ERR_ACCESS_TOKEN_ALREADY_USED)
    (asserts! (<= current-block (get expires-at token)) ERR_ACCESS_TOKEN_EXPIRED)
    (asserts! (get is-active facility) ERR_FACILITY_INACTIVE)
    
    (map-set access-tokens
      { token-id: token-id }
      (merge token {
        is-used: true,
        used-at: (some current-block)
      })
    )
    
    (map-set facilities
      { facility-id: facility-id }
      (merge facility {
        total-uses: (+ (get total-uses facility) u1)
      })
    )
    
    (let
      (
        (visit-history (default-to
          { visit-count: u0, last-visit: u0 }
          (map-get? user-visit-history { user: caller, facility-id: facility-id })
        ))
      )
      (map-set user-visit-history
        { user: caller, facility-id: facility-id }
        {
          visit-count: (+ (get visit-count visit-history) u1),
          last-visit: current-block
        }
      )
    )
    
    (map-set user-tokens
      { user: caller, facility-id: facility-id }
      { active-token-id: none }
    )
    
    (ok true)
  )
)

(define-public (rate-facility (facility-id uint) (rating uint))
  (let
    (
      (caller tx-sender)
      (facility (unwrap! (map-get? facilities { facility-id: facility-id }) ERR_FACILITY_NOT_FOUND))
      (visit-history (unwrap! (map-get? user-visit-history { user: caller, facility-id: facility-id }) ERR_UNAUTHORIZED))
    )
    (asserts! (and (>= rating MIN_RATING) (<= rating MAX_RATING)) ERR_INVALID_RATING)
    (asserts! (> (get visit-count visit-history) u0) ERR_UNAUTHORIZED)
    
    (map-set facility-ratings
      { user: caller, facility-id: facility-id }
      { rating: rating, timestamp: burn-block-height }
    )
    
    (update-facility-rating facility-id rating)
  )
)

(define-public (withdraw-earnings)
  (let
    (
      (caller tx-sender)
      (earnings (unwrap! (map-get? operator-earnings { operator: caller }) ERR_NO_EARNINGS_TO_WITHDRAW))
      (pending-amount (get pending earnings))
    )
    (asserts! (> pending-amount u0) ERR_NO_EARNINGS_TO_WITHDRAW)
    
    (try! (as-contract (stx-transfer? pending-amount tx-sender caller)))
    
    (map-set operator-earnings
      { operator: caller }
      {
        total-earnings: (get total-earnings earnings),
        withdrawn: (+ (get withdrawn earnings) pending-amount),
        pending: u0
      }
    )
    
    (ok pending-amount)
  )
)

(define-public (update-amenities (facility-id uint) (new-amenities (string-ascii 200)))
  (let
    (
      (caller tx-sender)
    )
    (asserts! (is-facility-operator facility-id caller) ERR_UNAUTHORIZED)
    
    (match (map-get? facilities { facility-id: facility-id })
      facility
        (begin
          (map-set facilities
            { facility-id: facility-id }
            (merge facility { amenities: new-amenities })
          )
          (ok true)
        )
      ERR_FACILITY_NOT_FOUND
    )
  )
)

;; read only functions
(define-read-only (get-facility-info (facility-id uint))
  (ok (map-get? facilities { facility-id: facility-id }))
)

(define-read-only (get-access-token-info (token-id uint))
  (ok (map-get? access-tokens { token-id: token-id }))
)

(define-read-only (get-user-active-token (user principal) (facility-id uint))
  (ok (map-get? user-tokens { user: user, facility-id: facility-id }))
)

(define-read-only (get-facility-rating (user principal) (facility-id uint))
  (ok (map-get? facility-ratings { user: user, facility-id: facility-id }))
)

(define-read-only (get-operator-earnings-info (operator principal))
  (ok (map-get? operator-earnings { operator: operator }))
)

(define-read-only (get-user-visit-history (user principal) (facility-id uint))
  (ok (map-get? user-visit-history { user: user, facility-id: facility-id }))
)

(define-read-only (get-facility-by-location (location-name (string-ascii 100)))
  (match (map-get? facility-location-index { location-name: location-name })
    location-data (ok (map-get? facilities { facility-id: (get facility-id location-data) }))
    (ok none)
  )
)

(define-read-only (get-total-facilities)
  (ok (var-get total-facilities))
)

(define-read-only (get-total-transactions)
  (ok (var-get total-transactions))
)

(define-read-only (get-facility-counter)
  (ok (var-get facility-counter))
)

(define-read-only (get-access-token-counter)
  (ok (var-get access-token-counter))
)

(define-read-only (check-token-validity (token-id uint))
  (match (map-get? access-tokens { token-id: token-id })
    token
      (ok {
        is-valid: (and
          (not (get is-used token))
          (<= burn-block-height (get expires-at token))
        ),
        is-used: (get is-used token),
        is-expired: (> burn-block-height (get expires-at token))
      })
    ERR_ACCESS_TOKEN_NOT_FOUND
  )
)

(define-read-only (get-platform-fee-percentage)
  (ok (var-get platform-fee-percentage))
)

(define-read-only (calculate-access-cost (facility-id uint))
  (match (map-get? facilities { facility-id: facility-id })
    facility
      (ok {
        total-cost: (get price-per-use facility),
        operator-share: (calculate-operator-share (get price-per-use facility)),
        platform-fee: (calculate-platform-fee (get price-per-use facility))
      })
    ERR_FACILITY_NOT_FOUND
  )
)
