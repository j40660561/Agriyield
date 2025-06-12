;; Agriyield - Farm Yield Tokenization Contract

(define-constant CONTRACT_OWNER tx-sender)

(define-constant ERR_NOT_AUTHORIZED (err u1000))
(define-constant ERR_YIELD_NOT_FOUND (err u1001))
(define-constant ERR_YIELD_ALREADY_EXISTS (err u1002))
(define-constant ERR_INSUFFICIENT_PAYMENT (err u1003))
(define-constant ERR_YIELD_NOT_FOR_SALE (err u1004))
(define-constant ERR_YIELD_EXPIRED (err u1005))
(define-constant ERR_CANNOT_BUY_OWN_YIELD (err u1006))
(define-constant ERR_YIELD_ALREADY_HARVESTED (err u1007))
(define-constant ERR_HARVEST_TOO_EARLY (err u1008))
(define-constant ERR_NOT_YIELD_OWNER (err u1009))
(define-constant ERR_YIELD_NOT_MATURE (err u1010))

(define-data-var yield-counter uint u0)

(define-map yields
    uint
    {
        farmer: principal,
        crop-type: (string-ascii 50),
        expected-quantity: uint,
        harvest-block: uint,
        price-per-unit: uint,
        total-value: uint,
        is-for-sale: bool,
        buyer: (optional principal),
        is-harvested: bool,
        actual-quantity: uint,
        location: (string-ascii 100)
    }
)

(define-map farmer-yields principal (list 50 uint))

(define-map yield-metadata
    uint
    {
        farm-size: uint,
        soil-type: (string-ascii 30),
        irrigation-method: (string-ascii 30),
        organic-certified: bool,
        planting-block: uint
    }
)

(define-map marketplace-listings
    uint
    {
        seller: principal,
        price: uint,
        listed-at-block: uint,
        expires-at-block: uint
    }
)

(define-map farmer-reputation
    principal
    {
        total-yields: uint,
        successful-harvests: uint,
        average-accuracy: uint,
        reputation-score: uint
    }
)

(define-read-only (get-yield (yield-id uint))
    (map-get? yields yield-id)
)

(define-read-only (get-yield-metadata (yield-id uint))
    (map-get? yield-metadata yield-id)
)

(define-read-only (get-farmer-yields (farmer principal))
    (default-to (list) (map-get? farmer-yields farmer))
)

(define-read-only (get-marketplace-listing (yield-id uint))
    (map-get? marketplace-listings yield-id)
)

(define-read-only (get-farmer-reputation (farmer principal))
    (map-get? farmer-reputation farmer)
)

(define-read-only (get-current-yield-counter)
    (var-get yield-counter)
)

(define-read-only (calculate-yield-value (expected-quantity uint) (price-per-unit uint))
    (* expected-quantity price-per-unit)
)

(define-read-only (is-yield-mature (yield-id uint))
    (match (map-get? yields yield-id)
        yield-data (>= stacks-block-height (get harvest-block yield-data))
        false
    )
)

(define-read-only (get-time-to-harvest (yield-id uint))
    (match (map-get? yields yield-id)
        yield-data 
            (if (>= stacks-block-height (get harvest-block yield-data))
                u0
                (- (get harvest-block yield-data) stacks-block-height))
        u0
    )
)


(define-public (list-yield-for-sale (yield-id uint) (sale-price uint) (expires-in-blocks uint))
    (let
        (
            (yield-data (unwrap! (map-get? yields yield-id) ERR_YIELD_NOT_FOUND))
            (expires-at (+ stacks-block-height expires-in-blocks))
        )
        (asserts! (is-eq tx-sender (get farmer yield-data)) ERR_NOT_AUTHORIZED)
        (asserts! (not (get is-harvested yield-data)) ERR_YIELD_ALREADY_HARVESTED)
        (asserts! (> (get harvest-block yield-data) stacks-block-height) ERR_YIELD_EXPIRED)
        (asserts! (> sale-price u0) ERR_INSUFFICIENT_PAYMENT)
        (asserts! (> expires-in-blocks u0) ERR_INSUFFICIENT_PAYMENT)
        
        (map-set yields yield-id (merge yield-data { is-for-sale: true }))
        (map-set marketplace-listings yield-id
            {
                seller: tx-sender,
                price: sale-price,
                listed-at-block: stacks-block-height,
                expires-at-block: expires-at
            }
        )
        (ok true)
    )
)

(define-public (buy-yield (yield-id uint))
    (let
        (
            (yield-data (unwrap! (map-get? yields yield-id) ERR_YIELD_NOT_FOUND))
            (listing-data (unwrap! (map-get? marketplace-listings yield-id) ERR_YIELD_NOT_FOR_SALE))
            (sale-price (get price listing-data))
            (seller (get seller listing-data))
        )
        (asserts! (get is-for-sale yield-data) ERR_YIELD_NOT_FOR_SALE)
        (asserts! (not (is-eq tx-sender seller)) ERR_CANNOT_BUY_OWN_YIELD)
        (asserts! (<= stacks-block-height (get expires-at-block listing-data)) ERR_YIELD_EXPIRED)
        (asserts! (not (get is-harvested yield-data)) ERR_YIELD_ALREADY_HARVESTED)
        
        (try! (stx-transfer? sale-price tx-sender seller))
        
        (map-set yields yield-id (merge yield-data { 
            buyer: (some tx-sender),
            is-for-sale: false
        }))
        (map-delete marketplace-listings yield-id)
        (ok true)
    )
)





(define-private (update-farmer-reputation (farmer principal))
    (let
        (
            (current-rep (default-to 
                { total-yields: u0, successful-harvests: u0, average-accuracy: u100, reputation-score: u100 }
                (map-get? farmer-reputation farmer)
            ))
            (new-total (+ (get total-yields current-rep) u1))
        )
        (map-set farmer-reputation farmer (merge current-rep { total-yields: new-total }))
        (ok true)
    )
)

(define-private (update-farmer-reputation-after-harvest (farmer principal) (expected uint) (actual uint))
    (let
        (
            (current-rep (unwrap-panic (map-get? farmer-reputation farmer)))
            (new-successful (+ (get successful-harvests current-rep) u1))
            (accuracy (if (> expected u0) (/ (* actual u100) expected) u0))
            (current-avg (get average-accuracy current-rep))
            (new-avg (/ (+ current-avg accuracy) u2))
            (new-score (calculate-reputation-score new-successful (get total-yields current-rep) new-avg))
        )
        (map-set farmer-reputation farmer (merge current-rep {
            successful-harvests: new-successful,
            average-accuracy: new-avg,
            reputation-score: new-score
        }))
        (ok true)
    )
)

(define-private (calculate-reputation-score (successful uint) (total uint) (accuracy uint))
    (let
        (
            (success-rate (if (> total u0) (/ (* successful u100) total) u0))
            (score (/ (+ success-rate accuracy) u2))
        )
        (if (> score u100) u100 score)
    )
)



(define-public (cancel-listing (yield-id uint))
    (let
        (
            (yield-data (unwrap! (map-get? yields yield-id) ERR_YIELD_NOT_FOUND))
            (listing-data (unwrap! (map-get? marketplace-listings yield-id) ERR_YIELD_NOT_FOR_SALE))
        )
        (asserts! (is-eq tx-sender (get seller listing-data)) ERR_NOT_AUTHORIZED)
        
        (map-set yields yield-id (merge yield-data { is-for-sale: false }))
        (map-delete marketplace-listings yield-id)
        (ok true)
    )
)

(define-read-only (get-yield-roi (yield-id uint))
    (match (map-get? yields yield-id)
        yield-data
            (if (get is-harvested yield-data)
                (let
                    (
                        (expected (get expected-quantity yield-data))
                        (actual (get actual-quantity yield-data))
                    )
                    (if (> expected u0)
                        (/ (* actual u100) expected)
                        u0
                    )
                )
                u0
            )
        u0
    )
)