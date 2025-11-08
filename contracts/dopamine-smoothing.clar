;; Dopamine Smoothing Contract
;; Manages timing and distribution of rewarding events to prevent addictive behavior patterns
;; Ensures notifications and rewards are spaced appropriately

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-queue-full (err u201))
(define-constant err-invalid-event (err u202))
(define-constant err-event-not-ready (err u203))
(define-constant err-user-not-found (err u204))

;; Minimum spacing between rewards (in blocks)
(define-constant min-reward-spacing u50)
;; Maximum queue size per user
(define-constant max-queue-size u20)
;; Optimal spacing multiplier
(define-constant optimal-spacing-multiplier u2)
;; Dopamine spike threshold
(define-constant dopamine-spike-threshold u5)

;; Data Variables
(define-data-var total-events-queued uint u0)
(define-data-var total-rewards-distributed uint u0)
(define-data-var contract-enabled bool true)

;; Data Maps
;; User reward profiles
(define-map user-profiles
  { user: principal }
  {
    last-reward-time: uint,
    total-rewards-received: uint,
    current-streak: uint,
    dopamine-score: uint,
    events-in-queue: uint,
    optimal-spacing: uint
  }
)

;; Reward event queue
(define-map reward-queue
  { user: principal, event-id: uint }
  {
    event-type: (string-ascii 30),
    reward-amount: uint,
    queued-at: uint,
    scheduled-for: uint,
    delivered: bool,
    priority: uint
  }
)

;; Dopamine metrics tracking
(define-map dopamine-metrics
  { user: principal, period: uint }
  {
    period-start: uint,
    period-end: uint,
    events-count: uint,
    total-dopamine: uint,
    spike-detected: bool
  }
)

;; Event distribution history
(define-map distribution-history
  { user: principal, distribution-id: uint }
  {
    event-type: (string-ascii 30),
    delivered-at: uint,
    actual-spacing: uint,
    planned-spacing: uint,
    dopamine-impact: uint
  }
)

;; Public Functions

;; Initialize user profile
(define-public (initialize-profile)
  (let (
    (user tx-sender)
  )
    (asserts! (is-none (map-get? user-profiles { user: user })) (err u205))
    
    (map-set user-profiles
      { user: user }
      {
        last-reward-time: u0,
        total-rewards-received: u0,
        current-streak: u0,
        dopamine-score: u0,
        events-in-queue: u0,
        optimal-spacing: min-reward-spacing
      }
    )
    
    (ok true)
  )
)

;; Queue a reward event
(define-public (queue-reward-event (event-type (string-ascii 30)) (reward-amount uint) (priority uint))
  (let (
    (user tx-sender)
    (profile (unwrap! (map-get? user-profiles { user: user }) err-user-not-found))
    (event-id (+ (get events-in-queue profile) u1))
    (optimal-spacing (calculate-optimal-spacing user))
    (scheduled-time (+ stacks-block-height optimal-spacing))
  )
    (asserts! (var-get contract-enabled) (err u206))
    (asserts! (< (get events-in-queue profile) max-queue-size) err-queue-full)
    
    ;; Add event to queue
    (map-set reward-queue
      { user: user, event-id: event-id }
      {
        event-type: event-type,
        reward-amount: reward-amount,
        queued-at: stacks-block-height,
        scheduled-for: scheduled-time,
        delivered: false,
        priority: priority
      }
    )
    
    ;; Update user profile
    (map-set user-profiles
      { user: user }
      (merge profile {
        events-in-queue: event-id,
        optimal-spacing: optimal-spacing
      })
    )
    
    ;; Update global counter
    (var-set total-events-queued (+ (var-get total-events-queued) u1))
    
    (ok event-id)
  )
)

;; Claim a reward when ready
(define-public (claim-reward (event-id uint))
  (let (
    (user tx-sender)
    (profile (unwrap! (map-get? user-profiles { user: user }) err-user-not-found))
    (event (unwrap! (map-get? reward-queue { user: user, event-id: event-id }) err-invalid-event))
    (actual-spacing (- stacks-block-height (get last-reward-time profile)))
  )
    (asserts! (not (get delivered event)) (err u207))
    (asserts! (>= stacks-block-height (get scheduled-for event)) err-event-not-ready)
    
    ;; Mark event as delivered
    (map-set reward-queue
      { user: user, event-id: event-id }
      (merge event { delivered: true })
    )
    
    ;; Update user profile
    (map-set user-profiles
      { user: user }
      (merge profile {
        last-reward-time: stacks-block-height,
        total-rewards-received: (+ (get total-rewards-received profile) u1),
        current-streak: (+ (get current-streak profile) u1)
      })
    )
    
    ;; Update dopamine metrics
    (update-dopamine-metrics user (get reward-amount event))
    
    ;; Update global counter
    (var-set total-rewards-distributed (+ (var-get total-rewards-distributed) u1))
    
    (ok (get reward-amount event))
  )
)

;; Adjust user's optimal spacing (admin or self)
(define-public (adjust-spacing (user principal) (new-spacing uint))
  (let (
    (profile (unwrap! (map-get? user-profiles { user: user }) err-user-not-found))
  )
    (asserts! (or (is-eq tx-sender contract-owner) (is-eq tx-sender user)) err-owner-only)
    (asserts! (>= new-spacing min-reward-spacing) (err u208))
    
    (map-set user-profiles
      { user: user }
      (merge profile { optimal-spacing: new-spacing })
    )
    
    (ok new-spacing)
  )
)

;; Clear delivered events from queue
(define-public (clear-delivered-events (event-ids (list 10 uint)))
  (let (
    (user tx-sender)
  )
    (ok (map clear-single-event event-ids))
  )
)

;; Toggle contract enabled state (admin only)
(define-public (toggle-contract-state)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set contract-enabled (not (var-get contract-enabled)))
    (ok (var-get contract-enabled))
  )
)

;; Read-only Functions

;; Get user profile
(define-read-only (get-user-profile (user principal))
  (map-get? user-profiles { user: user })
)

;; Get queued event details
(define-read-only (get-queued-event (user principal) (event-id uint))
  (map-get? reward-queue { user: user, event-id: event-id })
)

;; Get dopamine metrics for period
(define-read-only (get-dopamine-metrics (user principal) (period uint))
  (map-get? dopamine-metrics { user: user, period: period })
)

;; Get distribution history
(define-read-only (get-distribution-history (user principal) (distribution-id uint))
  (map-get? distribution-history { user: user, distribution-id: distribution-id })
)

;; Calculate optimal spacing for user
(define-read-only (calculate-optimal-spacing (user principal))
  (let (
    (profile (default-to 
      { last-reward-time: u0, total-rewards-received: u0, current-streak: u0, dopamine-score: u0, events-in-queue: u0, optimal-spacing: min-reward-spacing }
      (map-get? user-profiles { user: user })
    ))
    (base-spacing (get optimal-spacing profile))
    (queue-multiplier (if (> (get events-in-queue profile) u5) u2 u1))
  )
    (* base-spacing queue-multiplier optimal-spacing-multiplier)
  )
)

;; Check if event is ready to claim
(define-read-only (is-event-ready (user principal) (event-id uint))
  (match (map-get? reward-queue { user: user, event-id: event-id })
    event (and 
      (not (get delivered event))
      (>= stacks-block-height (get scheduled-for event))
    )
    false
  )
)

;; Get contract statistics
(define-read-only (get-contract-stats)
  {
    total-events-queued: (var-get total-events-queued),
    total-rewards-distributed: (var-get total-rewards-distributed),
    contract-enabled: (var-get contract-enabled)
  }
)

;; Check for dopamine spike
(define-read-only (has-dopamine-spike (user principal))
  (let (
    (profile (default-to 
      { last-reward-time: u0, total-rewards-received: u0, current-streak: u0, dopamine-score: u0, events-in-queue: u0, optimal-spacing: min-reward-spacing }
      (map-get? user-profiles { user: user })
    ))
  )
    (> (get dopamine-score profile) dopamine-spike-threshold)
  )
)

;; Private Functions

;; Record distribution event
(define-private (record-distribution 
  (user principal) 
  (distribution-id uint) 
  (event-type (string-ascii 30)) 
  (actual-spacing uint) 
  (planned-spacing uint)
)
  (begin
    (map-set distribution-history
      { user: user, distribution-id: distribution-id }
      {
        event-type: event-type,
        delivered-at: stacks-block-height,
        actual-spacing: actual-spacing,
        planned-spacing: planned-spacing,
        dopamine-impact: (if (< actual-spacing planned-spacing) u2 u1)
      }
    )
    (ok distribution-id)
  )
)

;; Update dopamine metrics
(define-private (update-dopamine-metrics (user principal) (reward-amount uint))
  (let (
    (profile (unwrap-panic (map-get? user-profiles { user: user })))
    (current-period (/ stacks-block-height u1000))
    (current-metrics (default-to 
      { period-start: (* current-period u1000), period-end: (* (+ current-period u1) u1000), events-count: u0, total-dopamine: u0, spike-detected: false }
      (map-get? dopamine-metrics { user: user, period: current-period })
    ))
    (new-dopamine (+ (get dopamine-score profile) u1))
  )
    ;; Update period metrics
    (map-set dopamine-metrics
      { user: user, period: current-period }
      (merge current-metrics {
        events-count: (+ (get events-count current-metrics) u1),
        total-dopamine: (+ (get total-dopamine current-metrics) reward-amount),
        spike-detected: (> new-dopamine dopamine-spike-threshold)
      })
    )
    
    ;; Update user dopamine score
    (map-set user-profiles
      { user: user }
      (merge profile {
        dopamine-score: new-dopamine
      })
    )
  )
)

;; Clear a single delivered event
(define-private (clear-single-event (event-id uint))
  (let (
    (user tx-sender)
    (event (map-get? reward-queue { user: user, event-id: event-id }))
  )
    (match event
      evt (if (get delivered evt)
        (begin
          (map-delete reward-queue { user: user, event-id: event-id })
          true
        )
        false
      )
      false
    )
  )
)
