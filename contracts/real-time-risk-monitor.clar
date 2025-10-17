
;; title: Real-Time Risk Monitor
;; version: 1.0.0
;; summary: Monitor credit risk in real-time and provide early warning alerts
;; description: This contract tracks borrower behavior changes, identifies risk indicators,
;;              coordinates risk mitigation, and prevents defaults through continuous monitoring

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u401))
(define-constant ERR_INVALID_BORROWER (err u402))
(define-constant ERR_INVALID_THRESHOLD (err u403))
(define-constant ERR_ALERT_NOT_FOUND (err u404))
(define-constant ERR_MONITORING_DISABLED (err u405))
(define-constant ERR_INVALID_RISK_LEVEL (err u406))
(define-constant ERR_DUPLICATE_ALERT (err u407))
(define-constant ERR_INVALID_RESPONSE (err u408))

;; Risk threshold constants
(define-constant LOW_RISK_THRESHOLD u750)
(define-constant MEDIUM_RISK_THRESHOLD u650)
(define-constant HIGH_RISK_THRESHOLD u550)
(define-constant CRITICAL_RISK_THRESHOLD u450)

;; Alert priority levels
(define-constant PRIORITY_LOW u1)
(define-constant PRIORITY_MEDIUM u2)
(define-constant PRIORITY_HIGH u3)
(define-constant PRIORITY_CRITICAL u4)

;; Monitoring intervals (in blocks)
(define-constant DAILY_CHECK_INTERVAL u144)    ;; ~24 hours (10 min blocks)
(define-constant WEEKLY_CHECK_INTERVAL u1008)  ;; ~7 days
(define-constant MONTHLY_CHECK_INTERVAL u4320) ;; ~30 days

;; Data Variables
(define-data-var total-monitored-borrowers uint u0)
(define-data-var total-alerts-generated uint u0)
(define-data-var monitoring-fee uint u50) ;; Fee in microSTX
(define-data-var system-active bool true)
(define-data-var alert-id-counter uint u0)
(define-data-var global-risk-score uint u500)

;; Data Maps

;; Store borrower monitoring profiles
(define-map monitoring-profiles
    { borrower: principal }
    {
        monitoring-active: bool,
        risk-level: (string-ascii 10),
        last-check: uint,
        alert-count: uint,
        behavior-score: uint,
        monitoring-start: uint
    }
)

;; Store risk thresholds for different metrics
(define-map risk-thresholds
    { borrower: principal, metric: (string-ascii 20) }
    {
        threshold-value: uint,
        alert-enabled: bool,
        threshold-type: (string-ascii 10), ;; "min" or "max"
        priority-level: uint
    }
)

;; Store behavior tracking data
(define-map borrower-behavior
    { borrower: principal }
    {
        payment-pattern-score: uint,
        spending-behavior-score: uint,
        income-stability-score: uint,
        debt-usage-score: uint,
        overall-behavior-score: uint,
        last-behavior-update: uint
    }
)

;; Store early warning alerts
(define-map early-warning-alerts
    { alert-id: uint }
    {
        borrower: principal,
        alert-type: (string-ascii 30),
        risk-metric: (string-ascii 20),
        current-value: uint,
        threshold-value: uint,
        priority-level: uint,
        alert-timestamp: uint,
        is-resolved: bool,
        response-action: (string-ascii 50)
    }
)

;; Store risk mitigation responses
(define-map risk-responses
    { borrower: principal, response-id: uint }
    {
        alert-id: uint,
        response-type: (string-ascii 30),
        action-taken: (string-ascii 100),
        response-timestamp: uint,
        effectiveness-score: uint,
        follow-up-required: bool
    }
)

;; Store monitoring performance metrics
(define-map monitoring-performance
    { borrower: principal }
    {
        alerts-triggered: uint,
        false-positives: uint,
        successful-interventions: uint,
        monitoring-accuracy: uint,
        risk-reduction-achieved: uint
    }
)

;; Store system-wide monitoring statistics
(define-map system-statistics
    { metric-type: (string-ascii 20) }
    {
        current-value: uint,
        previous-value: uint,
        trend-direction: (string-ascii 10), ;; "up", "down", "stable"
        last-updated: uint
    }
)

;; Public Functions

;; Monitor borrower behavior and detect changes
(define-public (monitor-borrower-behavior (borrower principal) (check-type (string-ascii 20)))
    (let (
        (current-behavior (calculate-current-behavior-score borrower))
        (previous-behavior (get-previous-behavior-score borrower))
        (behavior-change (if (> current-behavior previous-behavior)
            (- current-behavior previous-behavior)
            (- previous-behavior current-behavior)
        ))
        (risk-level (determine-behavior-risk-level current-behavior))
    )
        (asserts! (var-get system-active) ERR_UNAUTHORIZED)
        (asserts! (is-monitoring-active borrower) ERR_MONITORING_DISABLED)
        
        ;; Update behavior tracking
        (map-set borrower-behavior
            { borrower: borrower }
            {
                payment-pattern-score: (get-payment-pattern-score borrower),
                spending-behavior-score: (get-spending-behavior-score borrower),
                income-stability-score: (get-income-stability-score borrower),
                debt-usage-score: (get-debt-usage-score borrower),
                overall-behavior-score: current-behavior,
                last-behavior-update: block-height
            }
        )
        
        ;; Update monitoring profile
        (map-set monitoring-profiles
            { borrower: borrower }
            (merge 
                (unwrap! (map-get? monitoring-profiles { borrower: borrower }) ERR_INVALID_BORROWER)
                {
                    risk-level: risk-level,
                    last-check: block-height,
                    behavior-score: current-behavior
                }
            )
        )
        
        ;; Check if alert should be generated
        (if (> behavior-change u50) ;; Significant behavior change
            (begin
                (try! (generate-behavior-alert borrower current-behavior previous-behavior))
                (ok current-behavior)
            )
            (ok current-behavior)
        )
    )
)

;; Set risk thresholds for monitoring
(define-public (set-risk-thresholds 
    (borrower principal) 
    (metric (string-ascii 20)) 
    (threshold uint) 
    (threshold-type (string-ascii 10))
    (priority uint))
    (begin
        (asserts! (var-get system-active) ERR_UNAUTHORIZED)
        (asserts! (or (is-eq tx-sender CONTRACT_OWNER) (is-eq tx-sender borrower)) ERR_UNAUTHORIZED)
        (asserts! (<= priority u4) ERR_INVALID_THRESHOLD)
        
        (map-set risk-thresholds
            { borrower: borrower, metric: metric }
            {
                threshold-value: threshold,
                alert-enabled: true,
                threshold-type: threshold-type,
                priority-level: priority
            }
        )
        
        (ok true)
    )
)

;; Generate early warning alert
(define-public (generate-early-warning 
    (borrower principal) 
    (alert-type (string-ascii 30)) 
    (metric (string-ascii 20)) 
    (current-value uint))
    (let (
        (alert-id (+ (var-get alert-id-counter) u1))
        (threshold-data (map-get? risk-thresholds { borrower: borrower, metric: metric }))
        (priority (if (is-some threshold-data) 
            (get priority-level (unwrap-panic threshold-data)) 
            PRIORITY_MEDIUM
        ))
        (threshold-value (if (is-some threshold-data)
            (get threshold-value (unwrap-panic threshold-data))
            u500
        ))
    )
        (asserts! (var-get system-active) ERR_UNAUTHORIZED)
        (asserts! (is-monitoring-active borrower) ERR_MONITORING_DISABLED)
        
        ;; Create alert record
        (map-set early-warning-alerts
            { alert-id: alert-id }
            {
                borrower: borrower,
                alert-type: alert-type,
                risk-metric: metric,
                current-value: current-value,
                threshold-value: threshold-value,
                priority-level: priority,
                alert-timestamp: block-height,
                is-resolved: false,
                response-action: "pending"
            }
        )
        
        ;; Update alert counter and borrower alert count
        (var-set alert-id-counter alert-id)
        (var-set total-alerts-generated (+ (var-get total-alerts-generated) u1))
        
        (map-set monitoring-profiles
            { borrower: borrower }
            (merge 
                (unwrap! (map-get? monitoring-profiles { borrower: borrower }) ERR_INVALID_BORROWER)
                {
                    alert-count: (+ (get-borrower-alert-count borrower) u1)
                }
            )
        )
        
        (ok alert-id)
    )
)

;; Coordinate risk response actions
(define-public (coordinate-risk-response 
    (borrower principal) 
    (alert-id uint) 
    (response-type (string-ascii 30)) 
    (action (string-ascii 100)))
    (let (
        (response-id (+ (get-borrower-response-count borrower) u1))
        (alert-data (map-get? early-warning-alerts { alert-id: alert-id }))
    )
        (asserts! (var-get system-active) ERR_UNAUTHORIZED)
        (asserts! (is-some alert-data) ERR_ALERT_NOT_FOUND)
        (asserts! (is-eq borrower (get borrower (unwrap-panic alert-data))) ERR_INVALID_BORROWER)
        
        ;; Record response action
        (map-set risk-responses
            { borrower: borrower, response-id: response-id }
            {
                alert-id: alert-id,
                response-type: response-type,
                action-taken: action,
                response-timestamp: block-height,
                effectiveness-score: u0, ;; To be updated later
                follow-up-required: true
            }
        )
        
        ;; Update alert as having response
        (map-set early-warning-alerts
            { alert-id: alert-id }
            (merge
                (unwrap-panic alert-data)
                {
                    response-action: response-type
                }
            )
        )
        
        (ok response-id)
    )
)

;; Enable monitoring for a borrower
(define-public (enable-monitoring (borrower principal))
    (begin
        (asserts! (var-get system-active) ERR_UNAUTHORIZED)
        
        (map-set monitoring-profiles
            { borrower: borrower }
            {
                monitoring-active: true,
                risk-level: "medium",
                last-check: block-height,
                alert-count: u0,
                behavior-score: u500,
                monitoring-start: block-height
            }
        )
        
        (var-set total-monitored-borrowers (+ (var-get total-monitored-borrowers) u1))
        (ok true)
    )
)

;; Disable monitoring for a borrower
(define-public (disable-monitoring (borrower principal))
    (begin
        (asserts! (or (is-eq tx-sender CONTRACT_OWNER) (is-eq tx-sender borrower)) ERR_UNAUTHORIZED)
        
        (map-set monitoring-profiles
            { borrower: borrower }
            (merge 
                (unwrap! (map-get? monitoring-profiles { borrower: borrower }) ERR_INVALID_BORROWER)
                {
                    monitoring-active: false
                }
            )
        )
        
        (ok true)
    )
)

;; Read-Only Functions

;; Get borrower's monitoring profile
(define-read-only (get-monitoring-profile (borrower principal))
    (map-get? monitoring-profiles { borrower: borrower })
)

;; Get borrower's behavior data
(define-read-only (get-borrower-behavior (borrower principal))
    (map-get? borrower-behavior { borrower: borrower })
)

;; Get alert details
(define-read-only (get-alert-details (alert-id uint))
    (map-get? early-warning-alerts { alert-id: alert-id })
)

;; Get risk threshold settings
(define-read-only (get-risk-threshold (borrower principal) (metric (string-ascii 20)))
    (map-get? risk-thresholds { borrower: borrower, metric: metric })
)

;; Track monitoring performance and effectiveness
(define-read-only (track-monitoring-performance (borrower principal))
    (let (
        (performance-data (map-get? monitoring-performance { borrower: borrower }))
        (monitoring-profile (map-get? monitoring-profiles { borrower: borrower }))
    )
        (if (and (is-some performance-data) (is-some monitoring-profile))
            (some {
                alerts-triggered: (default-to u0 (get alerts-triggered performance-data)),
                monitoring-accuracy: (default-to u0 (get monitoring-accuracy performance-data)),
                risk-reduction: (default-to u0 (get risk-reduction-achieved performance-data)),
                monitoring-duration: (- block-height 
                    (get monitoring-start (unwrap-panic monitoring-profile)))
            })
            none
        )
    )
)

;; Get system monitoring statistics
(define-read-only (get-system-statistics)
    {
        total-monitored-borrowers: (var-get total-monitored-borrowers),
        total-alerts-generated: (var-get total-alerts-generated),
        monitoring-fee: (var-get monitoring-fee),
        system-active: (var-get system-active),
        global-risk-score: (var-get global-risk-score)
    }
)

;; Check if borrower has active high-priority alerts
(define-read-only (has-high-priority-alerts (borrower principal))
    (let (
        (alert-count (get-borrower-alert-count borrower))
    )
        (> alert-count u0) ;; Simplified check - would need more complex logic for production
    )
)

;; Private Helper Functions

;; Calculate current behavior score
(define-private (calculate-current-behavior-score (borrower principal))
    (let (
        (payment-score (get-payment-pattern-score borrower))
        (spending-score (get-spending-behavior-score borrower))
        (income-score (get-income-stability-score borrower))
        (debt-score (get-debt-usage-score borrower))
    )
        (/ (+ payment-score spending-score income-score debt-score) u4)
    )
)

;; Get payment pattern score
(define-private (get-payment-pattern-score (borrower principal))
    ;; Simplified scoring - in production would integrate with external data
    u650
)

;; Get spending behavior score
(define-private (get-spending-behavior-score (borrower principal))
    ;; Simplified scoring - in production would integrate with spending data
    u600
)

;; Get income stability score
(define-private (get-income-stability-score (borrower principal))
    ;; Simplified scoring - in production would integrate with income data
    u700
)

;; Get debt usage score
(define-private (get-debt-usage-score (borrower principal))
    ;; Simplified scoring - in production would integrate with debt utilization data
    u550
)

;; Get previous behavior score
(define-private (get-previous-behavior-score (borrower principal))
    (default-to u500
        (get overall-behavior-score (map-get? borrower-behavior { borrower: borrower }))
    )
)

;; Determine behavior risk level
(define-private (determine-behavior-risk-level (score uint))
    (if (>= score LOW_RISK_THRESHOLD) "low"
        (if (>= score MEDIUM_RISK_THRESHOLD) "medium"
            (if (>= score HIGH_RISK_THRESHOLD) "high"
                "critical"
            )
        )
    )
)

;; Check if monitoring is active for borrower
(define-private (is-monitoring-active (borrower principal))
    (default-to false
        (get monitoring-active (map-get? monitoring-profiles { borrower: borrower }))
    )
)

;; Get borrower alert count
(define-private (get-borrower-alert-count (borrower principal))
    (default-to u0
        (get alert-count (map-get? monitoring-profiles { borrower: borrower }))
    )
)

;; Get borrower response count  
(define-private (get-borrower-response-count (borrower principal))
    ;; Simplified - would need counter in production
    u0
)

;; Generate behavior change alert
(define-private (generate-behavior-alert (borrower principal) (current uint) (previous uint))
    (let (
        (alert-type "behavior-change")
        (metric "behavior-score")
    )
        (generate-early-warning borrower alert-type metric current)
    )
)

;; Update monitoring performance metrics
(define-private (update-performance-metrics (borrower principal) (alert-effectiveness uint))
    (let (
        (current-performance (map-get? monitoring-performance { borrower: borrower }))
        (alerts-triggered (if (is-some current-performance)
            (+ (get alerts-triggered (unwrap-panic current-performance)) u1)
            u1
        ))
    )
        (map-set monitoring-performance
            { borrower: borrower }
            {
                alerts-triggered: alerts-triggered,
                false-positives: (default-to u0 (get false-positives current-performance)),
                successful-interventions: (default-to u0 (get successful-interventions current-performance)),
                monitoring-accuracy: (calculate-monitoring-accuracy borrower),
                risk-reduction-achieved: (default-to u0 (get risk-reduction-achieved current-performance))
            }
        )
        true
    )
)

;; Calculate monitoring accuracy
(define-private (calculate-monitoring-accuracy (borrower principal))
    ;; Simplified calculation - would be more complex in production
    u75
)

