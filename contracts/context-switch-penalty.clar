;; Context Switch Penalty Contract
;; Monitors and penalizes frequent context switching between applications
;; Tracks focus streaks and applies increasing penalties for users who break focus frequently

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-invalid-switch (err u101))
(define-constant err-session-not-found (err u102))
(define-constant err-invalid-penalty (err u103))
(define-constant err-cooldown-active (err u104))

;; Base penalty amount in micro-STX
(define-constant base-penalty u1000000)
;; Maximum penalty multiplier
(define-constant max-penalty-multiplier u10)
;; Focus streak bonus threshold
(define-constant streak-bonus-threshold u5)
;; Cooldown period in blocks
(define-constant penalty-cooldown u144)

;; Data Variables
(define-data-var total-sessions uint u0)
(define-data-var total-switches uint u0)
(define-data-var contract-paused bool false)

;; Data Maps
;; User focus sessions
(define-map user-sessions
  { user: principal }
  {
    current-streak: uint,
    total-focus-time: uint,
    last-switch-time: uint,
    switch-count: uint,
    total-penalties-paid: uint,
    session-active: bool
  }
)

;; Focus streaks history
(define-map focus-streaks
  { user: principal, streak-id: uint }
  {
    start-time: uint,
    end-time: uint,
    duration: uint,
    switch-violations: uint,
    penalty-amount: uint
  }
)

;; Penalty cooldowns
(define-map penalty-cooldowns
  { user: principal }
  {
    last-penalty-block: uint,
    consecutive-penalties: uint
  }
)

;; Switch violations log
(define-map switch-violations
  { user: principal, violation-id: uint }
  {
    timestamp: uint,
    penalty-applied: uint,
    streak-broken: uint,
    context-from: (string-ascii 50),
    context-to: (string-ascii 50)
  }
)

;; Public Functions

;; Start a new focus session
(define-public (start-focus-session)
  (let (
    (user tx-sender)
    (current-session (default-to 
      {
        current-streak: u0,
        total-focus-time: u0,
        last-switch-time: u0,
        switch-count: u0,
        total-penalties-paid: u0,
        session-active: false
      }
      (map-get? user-sessions { user: user })
    ))
  )
    (asserts! (not (var-get contract-paused)) (err u105))
    (asserts! (not (get session-active current-session)) (err u106))
    
    ;; Update user session
    (map-set user-sessions
      { user: user }
      (merge current-session {
        session-active: true,
        last-switch-time: stacks-block-height
      })
    )
    
    ;; Increment total sessions
    (var-set total-sessions (+ (var-get total-sessions) u1))
    (ok true)
  )
)

;; End focus session
(define-public (end-focus-session)
  (let (
    (user tx-sender)
    (current-session (unwrap! (map-get? user-sessions { user: user }) err-session-not-found))
    (session-duration (- stacks-block-height (get last-switch-time current-session)))
  )
    (asserts! (get session-active current-session) err-session-not-found)
    
    ;; Update user session
    (map-set user-sessions
      { user: user }
      (merge current-session {
        session-active: false,
        total-focus-time: (+ (get total-focus-time current-session) session-duration)
      })
    )
    
    (ok session-duration)
  )
)

;; Record context switch violation
(define-public (record-context-switch (from-context (string-ascii 50)) (to-context (string-ascii 50)))
  (let (
    (user tx-sender)
    (current-session (unwrap! (map-get? user-sessions { user: user }) err-session-not-found))
    (penalty-amount (calculate-penalty user))
    (violation-id (+ (get switch-count current-session) u1))
  )
    (asserts! (get session-active current-session) err-session-not-found)
    (asserts! (not (is-in-cooldown user)) err-cooldown-active)
    
    ;; Apply penalty if user has STX to pay
    (if (>= (stx-get-balance user) penalty-amount)
      (try! (stx-transfer? penalty-amount user contract-owner))
      ;; If insufficient balance, record but don't transfer
      true
    )
    
    ;; Record violation
    (map-set switch-violations
      { user: user, violation-id: violation-id }
      {
        timestamp: stacks-block-height,
        penalty-applied: penalty-amount,
        streak-broken: (get current-streak current-session),
        context-from: from-context,
        context-to: to-context
      }
    )
    
    ;; Update user session
    (map-set user-sessions
      { user: user }
      (merge current-session {
        switch-count: violation-id,
        current-streak: u0,
        last-switch-time: stacks-block-height,
        total-penalties-paid: (+ (get total-penalties-paid current-session) penalty-amount)
      })
    )
    
    ;; Update penalty cooldown
    (update-penalty-cooldown user)
    
    ;; Update global counters
    (var-set total-switches (+ (var-get total-switches) u1))
    
    (ok penalty-amount)
  )
)

;; Reset user session (admin only)
(define-public (reset-user-session (user principal))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-delete user-sessions { user: user })
    (map-delete penalty-cooldowns { user: user })
    (ok true)
  )
)

;; Pause/unpause contract (admin only)
(define-public (toggle-contract-pause)
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (var-set contract-paused (not (var-get contract-paused)))
    (ok (var-get contract-paused))
  )
)

;; Read-only Functions

;; Get user session info
(define-read-only (get-user-session (user principal))
  (map-get? user-sessions { user: user })
)

;; Get focus streak info
(define-read-only (get-focus-streak (user principal) (streak-id uint))
  (map-get? focus-streaks { user: user, streak-id: streak-id })
)

;; Get switch violation info
(define-read-only (get-switch-violation (user principal) (violation-id uint))
  (map-get? switch-violations { user: user, violation-id: violation-id })
)

;; Calculate current penalty for user
(define-read-only (calculate-penalty (user principal))
  (let (
    (current-session (default-to 
      { current-streak: u0, total-focus-time: u0, last-switch-time: u0, switch-count: u0, total-penalties-paid: u0, session-active: false }
      (map-get? user-sessions { user: user })
    ))
    (cooldown-data (default-to 
      { last-penalty-block: u0, consecutive-penalties: u0 }
      (map-get? penalty-cooldowns { user: user })
    ))
    (consecutive-penalties (get consecutive-penalties cooldown-data))
    (penalty-multiplier (if (> (+ u1 consecutive-penalties) max-penalty-multiplier) max-penalty-multiplier (+ u1 consecutive-penalties)))
  )
    (* base-penalty penalty-multiplier)
  )
)

;; Check if user is in penalty cooldown
(define-read-only (is-in-cooldown (user principal))
  (match (map-get? penalty-cooldowns { user: user })
    cooldown-data (< stacks-block-height (+ (get last-penalty-block cooldown-data) penalty-cooldown))
    false
  )
)

;; Get contract statistics
(define-read-only (get-contract-stats)
  {
    total-sessions: (var-get total-sessions),
    total-switches: (var-get total-switches),
    contract-paused: (var-get contract-paused)
  }
)

;; Private Functions

;; Record a focus streak
(define-private (record-focus-streak (user principal) (duration uint) (violations uint) (penalty uint))
  (let (
    (current-session (unwrap-panic (map-get? user-sessions { user: user })))
    (streak-id (+ (get current-streak current-session) u1))
  )
    (map-set focus-streaks
      { user: user, streak-id: streak-id }
      {
        start-time: (- stacks-block-height duration),
        end-time: stacks-block-height,
        duration: duration,
        switch-violations: violations,
        penalty-amount: penalty
      }
    )
    
    ;; Update current streak in user session
    (map-set user-sessions
      { user: user }
      (merge current-session {
        current-streak: streak-id
      })
    )
    
    (ok streak-id)
  )
)

;; Update penalty cooldown information
(define-private (update-penalty-cooldown (user principal))
  (let (
    (current-cooldown (default-to 
      { last-penalty-block: u0, consecutive-penalties: u0 }
      (map-get? penalty-cooldowns { user: user })
    ))
  )
    (map-set penalty-cooldowns
      { user: user }
      {
        last-penalty-block: stacks-block-height,
        consecutive-penalties: (+ (get consecutive-penalties current-cooldown) u1)
      }
    )
  )
)
