;; YieldPredictionMarket - Crop Yield Forecasting Market Contract
;; Enables prediction markets for agricultural yield outcomes

;; Error constants
(define-constant ERR_NOT_AUTHORIZED (err u2000))
(define-constant ERR_MARKET_NOT_FOUND (err u2001))
(define-constant ERR_MARKET_CLOSED (err u2002))
(define-constant ERR_INVALID_BET_AMOUNT (err u2003))
(define-constant ERR_MARKET_NOT_RESOLVED (err u2004))
(define-constant ERR_MARKET_ALREADY_RESOLVED (err u2005))
(define-constant ERR_INSUFFICIENT_FUNDS (err u2006))
(define-constant ERR_YIELD_NOT_HARVESTED (err u2007))
(define-constant ERR_PREDICTION_PERIOD_ENDED (err u2008))
(define-constant ERR_ALREADY_CLAIMED (err u2009))
(define-constant ERR_NO_WINNING_PREDICTION (err u2010))

;; Data variables
(define-data-var market-counter uint u0)
(define-data-var min-bet-amount uint u100000) ;; 0.1 STX minimum

;; Market outcomes enum: 0 = Under, 1 = Exact, 2 = Over
(define-map prediction-markets
    uint
    {
        yield-id: uint,
        creator: principal,
        expected-quantity: uint,
        created-at-block: uint,
        betting-ends-at-block: uint,
        resolution-deadline: uint,
        total-pool: uint,
        under-pool: uint,
        exact-pool: uint,
        over-pool: uint,
        is-resolved: bool,
        winning-outcome: (optional uint),
        actual-quantity: uint,
        market-fee-rate: uint
    }
)

;; User predictions in each market
(define-map user-predictions
    { market-id: uint, user: principal }
    {
        under-bet: uint,
        exact-bet: uint,
        over-bet: uint,
        total-bet: uint,
        winnings-claimed: bool
    }
)

;; Aggregated prediction data
(define-map market-statistics
    uint
    {
        total-participants: uint,
        confidence-score: uint,
        predicted-range-low: uint,
        predicted-range-high: uint,
        community-consensus: uint
    }
)

;; Read-only functions

(define-read-only (get-prediction-market (market-id uint))
    (map-get? prediction-markets market-id))

(define-read-only (get-user-prediction (market-id uint) (user principal))
    (map-get? user-predictions { market-id: market-id, user: user }))

(define-read-only (get-market-statistics (market-id uint))
    (map-get? market-statistics market-id))

(define-read-only (get-current-market-counter)
    (var-get market-counter))

(define-read-only (calculate-payout-odds (market-id uint) (outcome uint))
    (match (map-get? prediction-markets market-id)
        market
            (let
                ((total-pool (get total-pool market))
                 (outcome-pool (get-outcome-pool market outcome)))
                (if (and (> total-pool u0) (> outcome-pool u0))
                    (/ (* total-pool u100) outcome-pool)
                    u100))
        u100))

;; Public functions

(define-public (create-prediction-market 
    (yield-id uint) 
    (expected-quantity uint) 
    (betting-duration-blocks uint))
    (let
        ((market-id (+ (var-get market-counter) u1))
         (betting-ends (+ stacks-block-height betting-duration-blocks))
         (resolution-deadline (+ betting-ends u2880))) ;; 5 days after betting ends
        
        (asserts! (> expected-quantity u0) ERR_INVALID_BET_AMOUNT)
        (asserts! (> betting-duration-blocks u0) ERR_INVALID_BET_AMOUNT)
        
        (map-set prediction-markets market-id
            {
                yield-id: yield-id,
                creator: tx-sender,
                expected-quantity: expected-quantity,
                created-at-block: stacks-block-height,
                betting-ends-at-block: betting-ends,
                resolution-deadline: resolution-deadline,
                total-pool: u0,
                under-pool: u0,
                exact-pool: u0,
                over-pool: u0,
                is-resolved: false,
                winning-outcome: none,
                actual-quantity: u0,
                market-fee-rate: u300 ;; 3% fee
            })
        
        (map-set market-statistics market-id
            {
                total-participants: u0,
                confidence-score: u50,
                predicted-range-low: expected-quantity,
                predicted-range-high: expected-quantity,
                community-consensus: expected-quantity
            })
        
        (var-set market-counter market-id)
        (ok market-id)))

(define-public (place-prediction-bet 
    (market-id uint) 
    (outcome uint) 
    (bet-amount uint))
    (let
        ((market (unwrap! (map-get? prediction-markets market-id) ERR_MARKET_NOT_FOUND))
         (current-prediction (default-to 
             { under-bet: u0, exact-bet: u0, over-bet: u0, total-bet: u0, winnings-claimed: false }
             (map-get? user-predictions { market-id: market-id, user: tx-sender })))
         (stats (unwrap! (map-get? market-statistics market-id) ERR_MARKET_NOT_FOUND)))
        
        (asserts! (<= stacks-block-height (get betting-ends-at-block market)) ERR_MARKET_CLOSED)
        (asserts! (not (get is-resolved market)) ERR_MARKET_ALREADY_RESOLVED)
        (asserts! (>= bet-amount (var-get min-bet-amount)) ERR_INVALID_BET_AMOUNT)
        (asserts! (<= outcome u2) ERR_INVALID_BET_AMOUNT)
        
        (try! (stx-transfer? bet-amount tx-sender (as-contract tx-sender)))
        
        (let
            ((new-under-bet (if (is-eq outcome u0) (+ (get under-bet current-prediction) bet-amount) (get under-bet current-prediction)))
             (new-exact-bet (if (is-eq outcome u1) (+ (get exact-bet current-prediction) bet-amount) (get exact-bet current-prediction)))
             (new-over-bet (if (is-eq outcome u2) (+ (get over-bet current-prediction) bet-amount) (get over-bet current-prediction)))
             (new-total-bet (+ (get total-bet current-prediction) bet-amount))
             (new-market-pool (+ (get total-pool market) bet-amount))
             (new-outcome-pool (+ (get-outcome-pool market outcome) bet-amount))
             (is-new-participant (is-eq (get total-bet current-prediction) u0)))
            
            ;; Update user prediction
            (map-set user-predictions { market-id: market-id, user: tx-sender }
                {
                    under-bet: new-under-bet,
                    exact-bet: new-exact-bet,
                    over-bet: new-over-bet,
                    total-bet: new-total-bet,
                    winnings-claimed: false
                })
            
            ;; Update market totals
            (map-set prediction-markets market-id (merge market
                {
                    total-pool: new-market-pool,
                    under-pool: (if (is-eq outcome u0) new-outcome-pool (get under-pool market)),
                    exact-pool: (if (is-eq outcome u1) new-outcome-pool (get exact-pool market)),
                    over-pool: (if (is-eq outcome u2) new-outcome-pool (get over-pool market))
                }))
            
            ;; Update statistics
            (if is-new-participant
                (map-set market-statistics market-id (merge stats
                    { total-participants: (+ (get total-participants stats) u1) }))
                true)
            
            (ok true))))

(define-public (resolve-prediction-market (market-id uint) (actual-quantity uint))
    (let
        ((market (unwrap! (map-get? prediction-markets market-id) ERR_MARKET_NOT_FOUND))
         (expected (get expected-quantity market))
         (winning-outcome (determine-winning-outcome expected actual-quantity)))
        
        (asserts! (is-eq tx-sender (get creator market)) ERR_NOT_AUTHORIZED)
        (asserts! (> stacks-block-height (get betting-ends-at-block market)) ERR_PREDICTION_PERIOD_ENDED)
        (asserts! (not (get is-resolved market)) ERR_MARKET_ALREADY_RESOLVED)
        (asserts! (> actual-quantity u0) ERR_INVALID_BET_AMOUNT)
        
        (map-set prediction-markets market-id (merge market
            {
                is-resolved: true,
                winning-outcome: (some winning-outcome),
                actual-quantity: actual-quantity
            }))
        
        (ok winning-outcome)))

(define-public (claim-winnings (market-id uint))
    (let
        ((market (unwrap! (map-get? prediction-markets market-id) ERR_MARKET_NOT_FOUND))
         (user-pred (unwrap! (map-get? user-predictions { market-id: market-id, user: tx-sender }) ERR_NO_WINNING_PREDICTION))
         (winning-outcome (unwrap! (get winning-outcome market) ERR_MARKET_NOT_RESOLVED)))
        
        (asserts! (get is-resolved market) ERR_MARKET_NOT_RESOLVED)
        (asserts! (not (get winnings-claimed user-pred)) ERR_ALREADY_CLAIMED)
        
        (let
            ((user-winning-bet (get-user-outcome-bet user-pred winning-outcome))
             (total-winning-pool (get-outcome-pool market winning-outcome))
             (total-pool (get total-pool market))
             (market-fee (/ (* total-pool (get market-fee-rate market)) u10000))
             (prize-pool (- total-pool market-fee))
             (user-payout (if (> total-winning-pool u0)
                             (/ (* user-winning-bet prize-pool) total-winning-pool)
                             u0)))
            
            (asserts! (> user-winning-bet u0) ERR_NO_WINNING_PREDICTION)
            (asserts! (> user-payout u0) ERR_NO_WINNING_PREDICTION)
            
            (try! (as-contract (stx-transfer? user-payout tx-sender tx-sender)))
            
            (map-set user-predictions { market-id: market-id, user: tx-sender }
                (merge user-pred { winnings-claimed: true }))
            
            (ok user-payout))))

;; Private helper functions

(define-private (get-outcome-pool (market { yield-id: uint, creator: principal, expected-quantity: uint, created-at-block: uint, betting-ends-at-block: uint, resolution-deadline: uint, total-pool: uint, under-pool: uint, exact-pool: uint, over-pool: uint, is-resolved: bool, winning-outcome: (optional uint), actual-quantity: uint, market-fee-rate: uint }) (outcome uint))
    (if (is-eq outcome u0) (get under-pool market)
        (if (is-eq outcome u1) (get exact-pool market)
            (get over-pool market))))

(define-private (get-user-outcome-bet (user-pred { under-bet: uint, exact-bet: uint, over-bet: uint, total-bet: uint, winnings-claimed: bool }) (outcome uint))
    (if (is-eq outcome u0) (get under-bet user-pred)
        (if (is-eq outcome u1) (get exact-bet user-pred)
            (get over-bet user-pred))))

(define-private (determine-winning-outcome (expected uint) (actual uint))
    (let
        ((variance-threshold (/ expected u20))) ;; 5% threshold for "exact"
        (if (< actual (- expected variance-threshold)) u0 ;; Under
            (if (> actual (+ expected variance-threshold)) u2 ;; Over  
                u1)))) ;; Exact
