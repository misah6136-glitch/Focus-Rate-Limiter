;; Emergency Override Contract
;; Provides controlled bypass mechanism for urgent situations
;; Maintains complete audit trails and enforces cooldown periods

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u300))
(define-constant err-cooldown-active (err u301))
(define-constant err-override-disabled (err u302))
(define-constant err-invalid-reason (err u303))
(define-constant err-user-not-found (err u304))
(define-constant err-limit-exceeded (err u305))

;; Override cooldown period in blocks (approximately 24 hours)
(define-constant override-cooldown u144)
;; Maximum overrides per period
(define-constant max-overrides-per-period u3)
;; Period duration in blocks (approximately 7 days)
(define-constant period-duration u1008)
;; Minimum reason length
(define-constant min-reason-length u10)

;; Data Variables
(define-data-var total-overrides uint u0)
(define-data-var override-enabled bool true)
(define-data-var emergency-contact principal contract-owner)

;; Data Maps
;; User override status
(define-map user-override-status
  { user: principal }
  {
    last-override-time: uint,
    total-overrides: uint,
    current-period-overrides: uint,
    current-period-start: uint,
    cooldown-active: bool,
    override-allowed: bool
  }
)

;; Override audit log
(define-map override-audit-log
  { user: principal, override-id: uint }
  {
    timestamp: uint,
    reason: (string-ascii 200),
    duration: uint,
    location: (string-ascii 50),
    device-id: (string-ascii 50),
    verified: bool
  }
)

;; Override analytics
(define-map override-analytics
  { user: principal, period: uint }
  {
    period-start: uint,
    period-end: uint,
    override-count: uint,
    total-duration: uint,
    average-duration: uint,
    abuse-detected: bool
  }
)

;; Authorized overriders (for emergencies)
(define-map authorized-overriders
  { user: principal }
  { authorized: bool, authorized-at: uint, authorized-by: principal }
)

;; Public Functions

;; Initialize user override status
(define-public (initialize-override-status)
  (let (
    (user tx-sender)
  )
    (asserts! (is-none (map-get? user-override-status { user: user })) (err u306))
    
    (map-set user-override-status
      { user: user }
      {
        last-override-time: u0,
        total-overrides: u0,
        current-period-overrides: u0,
        current-period-start: stacks-block-height,
        cooldown-active: false,
        override-allowed: true
      }
    )
    
    (ok true)
  )
)

;; Activate emergency override
(define-public (activate-override (reason (string-ascii 200)) (location (string-ascii 50)) (device-id (string-ascii 50)))
  (let (
    (user tx-sender)
    (status (unwrap! (map-get? user-override-status { user: user }) err-user-not-found))
    (override-id (+ (get total-overrides status) u1))
    (current-period (/ stacks-block-height period-duration))
    (period-start (* current-period period-duration))
  )
    (asserts! (var-get override-enabled) err-override-disabled)
    (asserts! (get override-allowed status) (err u307))
    (asserts! (not (is-in-cooldown user)) err-cooldown-active)
    (asserts! (>= (len reason) min-reason-length) err-invalid-reason)
    
    ;; Check if new period
    (let (
      (is-new-period (> stacks-block-height (+ (get current-period-start status) period-duration)))
      (period-overrides (if is-new-period u0 (get current-period-overrides status)))
    )
      (asserts! (< period-overrides max-overrides-per-period) err-limit-exceeded)
      
      ;; Record override in audit log
      (map-set override-audit-log
        { user: user, override-id: override-id }
        {
          timestamp: stacks-block-height,
          reason: reason,
          duration: u0,
          location: location,
          device-id: device-id,
          verified: false
        }
      )
      
      ;; Update user status
      (map-set user-override-status
        { user: user }
        (merge status {
          last-override-time: stacks-block-height,
          total-overrides: override-id,
          current-period-overrides: (+ period-overrides u1),
          current-period-start: (if is-new-period stacks-block-height (get current-period-start status)),
          cooldown-active: true
        })
      )
      
      ;; Update analytics
      (update-override-analytics user current-period)
      
      ;; Update global counter
      (var-set total-overrides (+ (var-get total-overrides) u1))
      
      (ok override-id)
    )
  )
)

;; Deactivate override
(define-public (deactivate-override (override-id uint))
  (let (
    (user tx-sender)
    (status (unwrap! (map-get? user-override-status { user: user }) err-user-not-found))
    (override-log (unwrap! (map-get? override-audit-log { user: user, override-id: override-id }) (err u308)))
    (duration (- stacks-block-height (get timestamp override-log)))
  )
    ;; Update override log with duration
    (map-set override-audit-log
      { user: user, override-id: override-id }
      (merge override-log { duration: duration })
    )
    
    (ok duration)
  )
)

;; Verify an override (admin or emergency contact)
(define-public (verify-override (user principal) (override-id uint))
  (let (
    (override-log (unwrap! (map-get? override-audit-log { user: user, override-id: override-id }) (err u309)))
  )
    (asserts! (or 
      (is-eq tx-sender contract-owner) 
      (is-eq tx-sender (var-get emergency-contact))
    ) err-owner-only)
    
    (map-set override-audit-log
      { user: user, override-id: override-id }
      (merge override-log { verified: true })
    )
    
    (ok true)
  )
)

;; Reset cooldown (admin only)
(define-public (reset-cooldown (user principal))
  (let (
    (status (unwrap! (map-get? user-override-status { user: user }) err-user-not-found))
  )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set user-override-status
      { user: user }
      (merge status { cooldown-active: false })
    )
    
    (ok true)
  )
)

;; Authorize special overrider (admin only)
(define-public (authorize-overrider (user principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set authorized-overriders
      { user: user }
      { authorized: true, authorized-at: stacks-block-height, authorized-by: tx-sender }
    )
    
    (ok true)
  )
)

;; Revoke override permission (admin only)
(define-public (revoke-override-permission (user principal))
  (let (
    (status (unwrap! (map-get? user-override-status { user: user }) err-user-not-found))
  )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set user-override-status
      { user: user }
      (merge status { override-allowed: false })
    )
    
    (ok true)
  )
)

;; Toggle override system (admin only)
(define-public (toggle-override-system)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set override-enabled (not (var-get override-enabled)))
    (ok (var-get override-enabled))
  )
)

;; Update emergency contact (admin only)
(define-public (update-emergency-contact (new-contact principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set emergency-contact new-contact)
    (ok new-contact)
  )
)

;; Read-only Functions

;; Get user override status
(define-read-only (get-user-status (user principal))
  (map-get? user-override-status { user: user })
)

;; Get override audit log entry
(define-read-only (get-override-log (user principal) (override-id uint))
  (map-get? override-audit-log { user: user, override-id: override-id })
)

;; Get override analytics
(define-read-only (get-override-analytics (user principal) (period uint))
  (map-get? override-analytics { user: user, period: period })
)

;; Check if user is in cooldown
(define-read-only (is-in-cooldown (user principal))
  (match (map-get? user-override-status { user: user })
    status (and
      (get cooldown-active status)
      (< stacks-block-height (+ (get last-override-time status) override-cooldown))
    )
    false
  )
)

;; Get remaining cooldown time
(define-read-only (get-remaining-cooldown (user principal))
  (match (map-get? user-override-status { user: user })
    status 
      (if (is-in-cooldown user)
        (some (- (+ (get last-override-time status) override-cooldown) stacks-block-height))
        none
      )
    none
  )
)

;; Check if user is authorized
(define-read-only (is-authorized (user principal))
  (match (map-get? authorized-overriders { user: user })
    auth (get authorized auth)
    false
  )
)

;; Get contract statistics
(define-read-only (get-contract-stats)
  {
    total-overrides: (var-get total-overrides),
    override-enabled: (var-get override-enabled),
    emergency-contact: (var-get emergency-contact)
  }
)

;; Check if override is available for user
(define-read-only (is-override-available (user principal))
  (match (map-get? user-override-status { user: user })
    status (and
      (var-get override-enabled)
      (get override-allowed status)
      (not (is-in-cooldown user))
      (< (get current-period-overrides status) max-overrides-per-period)
    )
    false
  )
)

;; Private Functions

;; Update override analytics
(define-private (update-override-analytics (user principal) (period uint))
  (let (
    (period-start (* period period-duration))
    (period-end (+ period-start period-duration))
    (current-analytics (default-to 
      { period-start: period-start, period-end: period-end, override-count: u0, total-duration: u0, average-duration: u0, abuse-detected: false }
      (map-get? override-analytics { user: user, period: period })
    ))
    (new-count (+ (get override-count current-analytics) u1))
  )
    (map-set override-analytics
      { user: user, period: period }
      (merge current-analytics {
        override-count: new-count,
        abuse-detected: (>= new-count max-overrides-per-period)
      })
    )
  )
)

;; Calculate abuse score
(define-private (calculate-abuse-score (user principal))
  (let (
    (status (default-to 
      { last-override-time: u0, total-overrides: u0, current-period-overrides: u0, current-period-start: u0, cooldown-active: false, override-allowed: true }
      (map-get? user-override-status { user: user })
    ))
    (period-overrides (get current-period-overrides status))
  )
    ;; Simple abuse score based on frequency
    (if (>= period-overrides max-overrides-per-period)
      u100
      (* period-overrides u33)
    )
  )
)
