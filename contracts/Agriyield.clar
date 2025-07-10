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
(define-constant ERR_INSURANCE_NOT_FOUND (err u1011))
(define-constant ERR_INSURANCE_ALREADY_EXISTS (err u1012))
(define-constant ERR_INSUFFICIENT_PREMIUM (err u1013))
(define-constant ERR_CLAIM_ALREADY_PROCESSED (err u1014))
(define-constant ERR_CLAIM_PERIOD_EXPIRED (err u1015))
(define-constant ERR_INVALID_WEATHER_DATA (err u1016))
(define-constant ERR_INSURANCE_EXPIRED (err u1017))
(define-constant ERR_WEATHER_CONDITION_NOT_MET (err u1018))

(define-data-var yield-counter uint u0)
(define-data-var insurance-counter uint u0)
(define-data-var weather-oracle principal tx-sender)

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

(define-map weather-insurance
    uint
    {
        yield-id: uint,
        farmer: principal,
        coverage-amount: uint,
        premium-paid: uint,
        weather-type: (string-ascii 20),
        threshold-value: uint,
        coverage-start-block: uint,
        coverage-end-block: uint,
        claim-deadline-block: uint,
        is-active: bool,
        claim-processed: bool,
        payout-amount: uint
    }
)

(define-map weather-data
    uint
    {
        yield-id: uint,
        weather-type: (string-ascii 20),
        recorded-value: uint,
        recorded-at-block: uint,
        oracle-address: principal
    }
)

(define-map insurance-pool
    (string-ascii 20)
    {
        total-premium-collected: uint,
        total-claims-paid: uint,
        active-policies: uint,
        pool-balance: uint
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

(define-read-only (get-weather-insurance (insurance-id uint))
    (map-get? weather-insurance insurance-id)
)

(define-read-only (get-weather-data (yield-id uint))
    (map-get? weather-data yield-id)
)

(define-read-only (get-insurance-pool (weather-type (string-ascii 20)))
    (map-get? insurance-pool weather-type)
)

(define-read-only (get-current-insurance-counter)
    (var-get insurance-counter)
)

(define-read-only (calculate-premium (coverage-amount uint) (risk-factor uint))
    (/ (* coverage-amount risk-factor) u100)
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

(define-public (purchase-weather-insurance (yield-id uint) (coverage-amount uint) (weather-type (string-ascii 20)) (threshold-value uint) (coverage-blocks uint))
    (let
        (
            (yield-data (unwrap! (map-get? yields yield-id) ERR_YIELD_NOT_FOUND))
            (insurance-id (+ (var-get insurance-counter) u1))
            (risk-factor (get-risk-factor weather-type))
            (premium (calculate-premium coverage-amount risk-factor))
            (coverage-start (+ stacks-block-height u1))
            (coverage-end (+ coverage-start coverage-blocks))
            (claim-deadline (+ coverage-end u1440))
            (pool-data (default-to 
                { total-premium-collected: u0, total-claims-paid: u0, active-policies: u0, pool-balance: u0 }
                (map-get? insurance-pool weather-type)
            ))
        )
        (asserts! (is-eq tx-sender (get farmer yield-data)) ERR_NOT_AUTHORIZED)
        (asserts! (not (get is-harvested yield-data)) ERR_YIELD_ALREADY_HARVESTED)
        (asserts! (> coverage-amount u0) ERR_INSUFFICIENT_PREMIUM)
        (asserts! (> threshold-value u0) ERR_INVALID_WEATHER_DATA)
        (asserts! (> coverage-blocks u0) ERR_INVALID_WEATHER_DATA)
        (asserts! (> premium u0) ERR_INSUFFICIENT_PREMIUM)
        (asserts! (is-none (map-get? weather-insurance insurance-id)) ERR_INSURANCE_ALREADY_EXISTS)
        
        (try! (stx-transfer? premium tx-sender (as-contract tx-sender)))
        
        (map-set weather-insurance insurance-id
            {
                yield-id: yield-id,
                farmer: tx-sender,
                coverage-amount: coverage-amount,
                premium-paid: premium,
                weather-type: weather-type,
                threshold-value: threshold-value,
                coverage-start-block: coverage-start,
                coverage-end-block: coverage-end,
                claim-deadline-block: claim-deadline,
                is-active: true,
                claim-processed: false,
                payout-amount: u0
            }
        )
        
        (map-set insurance-pool weather-type
            {
                total-premium-collected: (+ (get total-premium-collected pool-data) premium),
                total-claims-paid: (get total-claims-paid pool-data),
                active-policies: (+ (get active-policies pool-data) u1),
                pool-balance: (+ (get pool-balance pool-data) premium)
            }
        )
        
        (var-set insurance-counter insurance-id)
        (ok insurance-id)
    )
)

(define-public (record-weather-data (yield-id uint) (weather-type (string-ascii 20)) (recorded-value uint))
    (let
        (
            (yield-data (unwrap! (map-get? yields yield-id) ERR_YIELD_NOT_FOUND))
        )
        (asserts! (is-eq tx-sender (var-get weather-oracle)) ERR_NOT_AUTHORIZED)
        (asserts! (> recorded-value u0) ERR_INVALID_WEATHER_DATA)
        
        (map-set weather-data yield-id
            {
                yield-id: yield-id,
                weather-type: weather-type,
                recorded-value: recorded-value,
                recorded-at-block: stacks-block-height,
                oracle-address: tx-sender
            }
        )
        (ok true)
    )
)

(define-public (claim-weather-insurance (insurance-id uint))
    (let
        (
            (insurance-data (unwrap! (map-get? weather-insurance insurance-id) ERR_INSURANCE_NOT_FOUND))
            (yield-id (get yield-id insurance-data))
            (weather-type (get weather-type insurance-data))
            (weather-info (unwrap! (map-get? weather-data yield-id) ERR_INVALID_WEATHER_DATA))
            (threshold (get threshold-value insurance-data))
            (recorded-value (get recorded-value weather-info))
            (coverage-amount (get coverage-amount insurance-data))
            (pool-data (unwrap! (map-get? insurance-pool weather-type) ERR_INSURANCE_NOT_FOUND))
            (payout-amount (calculate-payout coverage-amount threshold recorded-value weather-type))
        )
        (asserts! (is-eq tx-sender (get farmer insurance-data)) ERR_NOT_AUTHORIZED)
        (asserts! (get is-active insurance-data) ERR_INSURANCE_EXPIRED)
        (asserts! (not (get claim-processed insurance-data)) ERR_CLAIM_ALREADY_PROCESSED)
        (asserts! (<= stacks-block-height (get claim-deadline-block insurance-data)) ERR_CLAIM_PERIOD_EXPIRED)
        (asserts! (>= stacks-block-height (get coverage-start-block insurance-data)) ERR_INSURANCE_EXPIRED)
        (asserts! (<= stacks-block-height (get coverage-end-block insurance-data)) ERR_INSURANCE_EXPIRED)
        (asserts! (meets-claim-threshold weather-type threshold recorded-value) ERR_WEATHER_CONDITION_NOT_MET)
        (asserts! (> payout-amount u0) ERR_WEATHER_CONDITION_NOT_MET)
        (asserts! (>= (get pool-balance pool-data) payout-amount) ERR_INSUFFICIENT_PAYMENT)
        
        (try! (as-contract (stx-transfer? payout-amount tx-sender (get farmer insurance-data))))
        
        (map-set weather-insurance insurance-id (merge insurance-data {
            claim-processed: true,
            payout-amount: payout-amount,
            is-active: false
        }))
        
        (map-set insurance-pool weather-type
            {
                total-premium-collected: (get total-premium-collected pool-data),
                total-claims-paid: (+ (get total-claims-paid pool-data) payout-amount),
                active-policies: (- (get active-policies pool-data) u1),
                pool-balance: (- (get pool-balance pool-data) payout-amount)
            }
        )
        
        (ok payout-amount)
    )
)

(define-public (set-weather-oracle (new-oracle principal))
    (begin
        (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_NOT_AUTHORIZED)
        (var-set weather-oracle new-oracle)
        (ok true)
    )
)

(define-private (get-risk-factor (weather-type (string-ascii 20)))
    (if (is-eq weather-type "drought")
        u15
        (if (is-eq weather-type "flood")
            u20
            (if (is-eq weather-type "hail")
                u25
                (if (is-eq weather-type "frost")
                    u18
                    u10
                )
            )
        )
    )
)

(define-private (calculate-payout (coverage-amount uint) (threshold uint) (recorded-value uint) (weather-type (string-ascii 20)))
    (let
        (
            (severity (get-severity-factor weather-type threshold recorded-value))
        )
        (if (> severity u0)
            (/ (* coverage-amount severity) u100)
            u0
        )
    )
)

(define-private (get-severity-factor (weather-type (string-ascii 20)) (threshold uint) (recorded-value uint))
    (if (or (is-eq weather-type "drought") (is-eq weather-type "frost"))
        (if (< recorded-value threshold)
            (let
                (
                    (difference (- threshold recorded-value))
                    (severity (/ (* difference u100) threshold))
                )
                (if (> severity u100) u100 severity)
            )
            u0
        )
        (if (> recorded-value threshold)
            (let
                (
                    (difference (- recorded-value threshold))
                    (severity (/ (* difference u100) threshold))
                )
                (if (> severity u100) u100 severity)
            )
            u0
        )
    )
)

(define-private (meets-claim-threshold (weather-type (string-ascii 20)) (threshold uint) (recorded-value uint))
    (if (or (is-eq weather-type "drought") (is-eq weather-type "frost"))
        (< recorded-value threshold)
        (> recorded-value threshold)
    )
)