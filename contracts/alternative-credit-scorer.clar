
;; title: Alternative Credit Scorer
;; version: 1.0.0
;; summary: Calculate alternative credit scores using non-traditional data sources
;; description: This contract analyzes payment behavior, assesses creditworthiness,
;;              predicts default risk, and improves lending decisions through
;;              alternative data integration

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u401))
(define-constant ERR_INVALID_BORROWER (err u402))
(define-constant ERR_INVALID_DATA_SOURCE (err u403))
(define-constant ERR_INSUFFICIENT_DATA (err u404))
(define-constant ERR_SCORE_CALCULATION_FAILED (err u405))
(define-constant ERR_INVALID_SCORE_RANGE (err u406))
(define-constant ERR_DATA_SOURCE_EXISTS (err u407))
(define-constant ERR_BORROWER_NOT_FOUND (err u408))

;; Score range constants
(define-constant MIN_CREDIT_SCORE u300)
(define-constant MAX_CREDIT_SCORE u850)
(define-constant DEFAULT_SCORE u500)

;; Data weight constants
(define-constant PAYMENT_HISTORY_WEIGHT u35)
(define-constant INCOME_STABILITY_WEIGHT u25)
(define-constant DEBT_TO_INCOME_WEIGHT u20)
(define-constant ALTERNATIVE_DATA_WEIGHT u20)

;; Data Variables
(define-data-var total-borrowers uint u0)
(define-data-var total-data-sources uint u0)
(define-data-var scoring-fee uint u100) ;; Fee in microSTX
(define-data-var contract-active bool true)

;; Data Maps

;; Store borrower credit profiles
(define-map borrower-profiles
    { borrower: principal }
    {
        current-score: uint,
        previous-score: uint,
        last-updated: uint,
        total-assessments: uint,
        risk-level: (string-ascii 10),
        is-active: bool
    }
)

;; Store alternative data sources for borrowers
(define-map borrower-data-sources
    { borrower: principal, data-type: (string-ascii 20) }
    {
        data-value: uint,
        reliability-score: uint,
        last-verified: uint,
        is-verified: bool
    }
)

;; Store payment history data
(define-map payment-history
    { borrower: principal }
    {
        on-time-payments: uint,
        late-payments: uint,
        missed-payments: uint,
        payment-consistency: uint,
        avg-payment-amount: uint
    }
)

;; Store income and employment data
(define-map income-data
    { borrower: principal }
    {
        monthly-income: uint,
        income-stability: uint,
        employment-length: uint,
        income-source-type: (string-ascii 15),
        verified: bool
    }
)

;; Store debt information
(define-map debt-information
    { borrower: principal }
    {
        total-debt: uint,
        monthly-obligations: uint,
        debt-to-income-ratio: uint,
        credit-utilization: uint
    }
)

;; Store scoring history
(define-map scoring-history
    { borrower: principal, assessment-id: uint }
    {
        score: uint,
        assessment-date: uint,
        data-points-used: uint,
        confidence-level: uint
    }
)

;; Private Helper Functions

;; Calculate confidence level based on available data sources
(define-private (calculate-confidence-level (borrower principal))
    (let (
        (has-payment (is-some (map-get? payment-history { borrower: borrower })))
        (has-income (is-some (map-get? income-data { borrower: borrower })))
        (has-debt (is-some (map-get? debt-information { borrower: borrower })))
    )
        (+ (if has-payment u25 u0)
           (if has-income u25 u0)
           (if has-debt u25 u0)
           u25
        )
    )
)

;; Helper functions
(define-private (is-valid-borrower (borrower principal))
    (is-some (map-get? borrower-profiles { borrower: borrower }))
)

(define-private (get-current-score (borrower principal))
    (default-to DEFAULT_SCORE
        (get current-score (map-get? borrower-profiles { borrower: borrower }))
    )
)

(define-private (get-total-assessments (borrower principal))
    (default-to u0
        (get total-assessments (map-get? borrower-profiles { borrower: borrower }))
    )
)

(define-private (get-monthly-income (borrower principal))
    (default-to u0
        (get monthly-income (map-get? income-data { borrower: borrower }))
    )
)

(define-private (determine-risk-level (score uint))
    (if (>= score u750) "low"
        (if (>= score u650) "medium"
            "high"
        )
    )
)

(define-private (calculate-payment-consistency (on-time uint) (late uint) (missed uint))
    (let (
        (total (+ on-time late missed))
    )
        (if (> total u0)
            (/ (* on-time u100) total)
            u0
        )
    )
)

;; Calculate weighted score from all data sources
(define-private (calculate-weighted-score (payment-score uint) (income-score uint) (debt-score uint) (alt-score uint))
    (let (
        (weighted-payment (/ (* payment-score PAYMENT_HISTORY_WEIGHT) u100))
        (weighted-income (/ (* income-score INCOME_STABILITY_WEIGHT) u100))
        (weighted-debt (/ (* debt-score DEBT_TO_INCOME_WEIGHT) u100))
        (weighted-alt (/ (* alt-score ALTERNATIVE_DATA_WEIGHT) u100))
        (total-score (+ weighted-payment weighted-income weighted-debt weighted-alt))
    )
        (if (< total-score MIN_CREDIT_SCORE)
            MIN_CREDIT_SCORE
            (if (> total-score MAX_CREDIT_SCORE)
                MAX_CREDIT_SCORE
                total-score
            )
        )
    )
)

;; Get payment behavior score
(define-private (get-payment-score (borrower principal))
    (match (map-get? payment-history { borrower: borrower })
        payment-data
        (let (
            (total-payments (+ (get on-time-payments payment-data) 
                              (get late-payments payment-data) 
                              (get missed-payments payment-data)))
            (on-time-ratio (if (> total-payments u0)
                (/ (* (get on-time-payments payment-data) u100) total-payments)
                u50
            ))
        )
            (+ u400 (/ (* on-time-ratio u4) u1)) ;; Score range 400-800
        )
        DEFAULT_SCORE
    )
)

;; Get income stability score
(define-private (get-income-score (borrower principal))
    (match (map-get? income-data { borrower: borrower })
        income-info
        (let (
            (stability (get income-stability income-info))
            (employment-months (get employment-length income-info))
            (stability-score (+ u400 (* stability u3))) ;; Base score + stability bonus
            (employment-bonus (if (>= employment-months u24) u50 u0)) ;; 2+ years employment bonus
        )
            (+ stability-score employment-bonus)
        )
        DEFAULT_SCORE
    )
)

;; Get debt management score
(define-private (get-debt-score (borrower principal))
    (match (map-get? debt-information { borrower: borrower })
        debt-info
        (let (
            (debt-ratio (get debt-to-income-ratio debt-info))
            (utilization (get credit-utilization debt-info))
            (debt-score (if (<= debt-ratio u30) u750    ;; Excellent debt ratio
                (if (<= debt-ratio u40) u650            ;; Good debt ratio
                    (if (<= debt-ratio u50) u550        ;; Fair debt ratio
                        u400                            ;; Poor debt ratio
                    )
                )
            ))
            (util-penalty (if (> utilization u30) (/ utilization u2) u0))
        )
            (if (> debt-score util-penalty)
                (- debt-score util-penalty)
                u300
            )
        )
        DEFAULT_SCORE
    )
)

;; Get alternative data score
(define-private (get-alternative-data-score (borrower principal))
    (let (
        (utility-data (map-get? borrower-data-sources { borrower: borrower, data-type: "utility" }))
        (rent-data (map-get? borrower-data-sources { borrower: borrower, data-type: "rent" }))
        (social-data (map-get? borrower-data-sources { borrower: borrower, data-type: "social" }))
        (base-score u500)
    )
        (+ base-score
           (if (is-some utility-data) u50 u0)
           (if (is-some rent-data) u50 u0)
           (if (is-some social-data) u25 u0)
        )
    )
)

;; Public Functions

;; Calculate alternative credit score for a borrower
(define-public (calculate-alternative-score (borrower principal) (assessment-type (string-ascii 20)))
    (let (
        (payment-data (get-payment-score borrower))
        (income-score (get-income-score borrower))
        (debt-data (get-debt-score borrower))
        (alt-data (get-alternative-data-score borrower))
        (weighted-score (calculate-weighted-score payment-data income-score debt-data alt-data))
        (assessment-id (+ (get-total-assessments borrower) u1))
    )
        (asserts! (var-get contract-active) ERR_UNAUTHORIZED)
        (asserts! (is-valid-borrower borrower) ERR_INVALID_BORROWER)
        (asserts! (>= weighted-score MIN_CREDIT_SCORE) ERR_INVALID_SCORE_RANGE)
        (asserts! (<= weighted-score MAX_CREDIT_SCORE) ERR_INVALID_SCORE_RANGE)
        
        ;; Update borrower profile
        (map-set borrower-profiles
            { borrower: borrower }
            {
                current-score: weighted-score,
                previous-score: (get-current-score borrower),
                last-updated: block-height,
                total-assessments: assessment-id,
                risk-level: (determine-risk-level weighted-score),
                is-active: true
            }
        )
        
        ;; Store scoring history
        (map-set scoring-history
            { borrower: borrower, assessment-id: assessment-id }
            {
                score: weighted-score,
                assessment-date: block-height,
                data-points-used: u4, ;; payment, income, debt, alternative
                confidence-level: (calculate-confidence-level borrower)
            }
        )
        
        (ok weighted-score)
    )
)

;; Update data sources for borrower scoring
(define-public (update-data-sources (borrower principal) (data-type (string-ascii 20)) (data-value uint) (reliability uint))
    (begin
        (asserts! (var-get contract-active) ERR_UNAUTHORIZED)
        (asserts! (is-valid-borrower borrower) ERR_INVALID_BORROWER)
        (asserts! (<= reliability u100) ERR_INVALID_DATA_SOURCE)
        
        (map-set borrower-data-sources
            { borrower: borrower, data-type: data-type }
            {
                data-value: data-value,
                reliability-score: reliability,
                last-verified: block-height,
                is-verified: (>= reliability u70)
            }
        )
        
        (var-set total-data-sources (+ (var-get total-data-sources) u1))
        (ok true)
    )
)

;; Register new borrower profile
(define-public (register-borrower (borrower principal))
    (begin
        (asserts! (var-get contract-active) ERR_UNAUTHORIZED)
        (asserts! (is-none (map-get? borrower-profiles { borrower: borrower })) ERR_DATA_SOURCE_EXISTS)
        
        (map-set borrower-profiles
            { borrower: borrower }
            {
                current-score: DEFAULT_SCORE,
                previous-score: u0,
                last-updated: block-height,
                total-assessments: u0,
                risk-level: "medium",
                is-active: true
            }
        )
        
        (var-set total-borrowers (+ (var-get total-borrowers) u1))
        (ok true)
    )
)

;; Update payment history data
(define-public (update-payment-history 
    (borrower principal) 
    (on-time uint) 
    (late uint) 
    (missed uint) 
    (avg-amount uint))
    (begin
        (asserts! (var-get contract-active) ERR_UNAUTHORIZED)
        (asserts! (is-valid-borrower borrower) ERR_INVALID_BORROWER)
        
        (map-set payment-history
            { borrower: borrower }
            {
                on-time-payments: on-time,
                late-payments: late,
                missed-payments: missed,
                payment-consistency: (calculate-payment-consistency on-time late missed),
                avg-payment-amount: avg-amount
            }
        )
        
        (ok true)
    )
)

;; Update income data
(define-public (update-income-data 
    (borrower principal) 
    (monthly-income uint) 
    (stability uint) 
    (employment-months uint)
    (source-type (string-ascii 15)))
    (begin
        (asserts! (var-get contract-active) ERR_UNAUTHORIZED)
        (asserts! (is-valid-borrower borrower) ERR_INVALID_BORROWER)
        
        (map-set income-data
            { borrower: borrower }
            {
                monthly-income: monthly-income,
                income-stability: stability,
                employment-length: employment-months,
                income-source-type: source-type,
                verified: (>= stability u70)
            }
        )
        
        (ok true)
    )
)

;; Update debt information
(define-public (update-debt-info 
    (borrower principal) 
    (total-debt uint) 
    (monthly-obligations uint) 
    (utilization uint))
    (begin
        (asserts! (var-get contract-active) ERR_UNAUTHORIZED)
        (asserts! (is-valid-borrower borrower) ERR_INVALID_BORROWER)
        
        (let (
            (monthly-income (get-monthly-income borrower))
            (debt-to-income (if (> monthly-income u0) 
                (/ (* monthly-obligations u100) monthly-income) u100))
        )
            (map-set debt-information
                { borrower: borrower }
                {
                    total-debt: total-debt,
                    monthly-obligations: monthly-obligations,
                    debt-to-income-ratio: debt-to-income,
                    credit-utilization: utilization
                }
            )
            
            (ok true)
        )
    )
)

;; Read-Only Functions

;; Get borrower's current credit profile
(define-read-only (get-credit-profile (borrower principal))
    (map-get? borrower-profiles { borrower: borrower })
)

;; Get borrower's credit history
(define-read-only (get-credit-history (borrower principal) (assessment-id uint))
    (map-get? scoring-history { borrower: borrower, assessment-id: assessment-id })
)

;; Assess creditworthiness based on current score
(define-read-only (assess-creditworthiness (borrower principal))
    (let (
        (current-score (get-current-score borrower))
    )
        (if (>= current-score u750)
            "excellent"
            (if (>= current-score u700)
                "good"
                (if (>= current-score u650)
                    "fair"
                    (if (>= current-score u600)
                        "poor"
                        "very-poor"
                    )
                )
            )
        )
    )
)

;; Predict default risk percentage
(define-read-only (predict-default-risk (borrower principal))
    (let (
        (current-score (get-current-score borrower))
        (payment-data (map-get? payment-history { borrower: borrower }))
        (debt-data (map-get? debt-information { borrower: borrower }))
    )
        (if (>= current-score u750)
            u2  ;; 2% default risk
            (if (>= current-score u700)
                u5  ;; 5% default risk
                (if (>= current-score u650)
                    u10 ;; 10% default risk
                    (if (>= current-score u600)
                        u20 ;; 20% default risk
                        u35 ;; 35% default risk
                    )
                )
            )
        )
    )
)

;; Get platform statistics
(define-read-only (get-platform-stats)
    {
        total-borrowers: (var-get total-borrowers),
        total-data-sources: (var-get total-data-sources),
        scoring-fee: (var-get scoring-fee),
        contract-active: (var-get contract-active)
    }
)



