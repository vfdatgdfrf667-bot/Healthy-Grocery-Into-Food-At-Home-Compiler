;; Recipe Ambition vs Weeknight Energy Model
;; Converts YouTube chef confidence into cereal dinners

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-invalid-value (err u102))
(define-constant err-already-exists (err u103))

;; Recipe complexity levels
(define-constant complexity-simple u1)
(define-constant complexity-moderate u2)
(define-constant complexity-advanced u3)
(define-constant complexity-chef-level u4)

;; Energy levels
(define-constant energy-exhausted u1)
(define-constant energy-low u2)
(define-constant energy-moderate u3)
(define-constant energy-high u4)

;; Data Variables
(define-data-var recipe-counter uint u0)
(define-data-var cooking-event-counter uint u0)
(define-data-var total-recipes-saved uint u0)
(define-data-var total-recipes-cooked uint u0)

;; Data Maps
;; Recipe storage with complexity ratings
(define-map recipes
    { recipe-id: uint }
    {
        name: (string-ascii 100),
        complexity: uint,
        prep-time: uint,
        cook-time: uint,
        saved-at: uint,
        youtube-confidence: uint,
        creator: principal,
        times-cooked: uint
    }
)

;; User energy tracking by day
(define-map user-energy
    { user: principal, day: uint }
    {
        energy-level: uint,
        work-stress: uint,
        commute-time: uint,
        meetings-count: uint
    }
)

;; Cooking events - actual meals prepared
(define-map cooking-events
    { event-id: uint }
    {
        user: principal,
        recipe-id: uint,
        cooked-at: uint,
        actual-time: uint,
        energy-before: uint,
        energy-after: uint,
        success: bool
    }
)

;; Ambition vs reality tracking
(define-map user-stats
    { user: principal }
    {
        recipes-saved: uint,
        recipes-actually-cooked: uint,
        total-youtube-hours: uint,
        total-cooking-hours: uint,
        cereal-dinners: uint,
        takeout-count: uint
    }
)

;; Recipe complexity vs energy feasibility
(define-map feasibility-matrix
    { complexity: uint, energy: uint }
    { success-rate: uint }
)

;; Read-only functions

;; Get recipe details
(define-read-only (get-recipe (recipe-id uint))
    (ok (map-get? recipes { recipe-id: recipe-id }))
)

;; Get user energy for a specific day
(define-read-only (get-user-energy (user principal) (day uint))
    (ok (map-get? user-energy { user: user, day: day }))
)

;; Get cooking event details
(define-read-only (get-cooking-event (event-id uint))
    (ok (map-get? cooking-events { event-id: event-id }))
)

;; Get user statistics
(define-read-only (get-user-stats (user principal))
    (ok (map-get? user-stats { user: user }))
)

;; Calculate ambition gap percentage
(define-read-only (calculate-ambition-gap (user principal))
    (let
        (
            (stats (unwrap! (map-get? user-stats { user: user }) (ok u0)))
            (saved (get recipes-saved stats))
            (cooked (get recipes-actually-cooked stats))
        )
        (if (is-eq saved u0)
            (ok u0)
            (ok (/ (* (- saved cooked) u100) saved))
        )
    )
)

;; Get feasibility score for recipe complexity and current energy
(define-read-only (get-feasibility (complexity uint) (energy uint))
    (ok (map-get? feasibility-matrix { complexity: complexity, energy: energy }))
)

;; Calculate average energy level for user
(define-read-only (get-average-energy (user principal) (days uint))
    (ok u2) ;; Simplified - returns moderate energy
)

;; Get recipe count
(define-read-only (get-recipe-count)
    (ok (var-get recipe-counter))
)

;; Get cooking event count
(define-read-only (get-cooking-event-count)
    (ok (var-get cooking-event-counter))
)

;; Public functions

;; Save a recipe from YouTube
(define-public (save-recipe (name (string-ascii 100)) (complexity uint) (prep-time uint) (cook-time uint) (youtube-confidence uint))
    (let
        (
            (recipe-id (+ (var-get recipe-counter) u1))
            (current-stats (default-to 
                { recipes-saved: u0, recipes-actually-cooked: u0, total-youtube-hours: u0, 
                  total-cooking-hours: u0, cereal-dinners: u0, takeout-count: u0 }
                (map-get? user-stats { user: tx-sender })))
        )
        (asserts! (and (>= complexity u1) (<= complexity u4)) err-invalid-value)
        (asserts! (and (>= youtube-confidence u1) (<= youtube-confidence u10)) err-invalid-value)
        
        (map-set recipes
            { recipe-id: recipe-id }
            {
                name: name,
                complexity: complexity,
                prep-time: prep-time,
                cook-time: cook-time,
                saved-at: stacks-block-height,
                youtube-confidence: youtube-confidence,
                creator: tx-sender,
                times-cooked: u0
            }
        )
        
        (map-set user-stats
            { user: tx-sender }
            (merge current-stats { recipes-saved: (+ (get recipes-saved current-stats) u1) })
        )
        
        (var-set recipe-counter recipe-id)
        (var-set total-recipes-saved (+ (var-get total-recipes-saved) u1))
        (ok recipe-id)
    )
)

;; Log daily energy level
(define-public (log-energy (day uint) (energy-level uint) (work-stress uint) (commute-time uint) (meetings-count uint))
    (begin
        (asserts! (and (>= energy-level u1) (<= energy-level u4)) err-invalid-value)
        (asserts! (and (>= work-stress u1) (<= work-stress u10)) err-invalid-value)
        
        (map-set user-energy
            { user: tx-sender, day: day }
            {
                energy-level: energy-level,
                work-stress: work-stress,
                commute-time: commute-time,
                meetings-count: meetings-count
            }
        )
        (ok true)
    )
)

;; Record actual cooking event
(define-public (record-cooking (recipe-id uint) (actual-time uint) (energy-before uint) (energy-after uint) (success bool))
    (let
        (
            (event-id (+ (var-get cooking-event-counter) u1))
            (recipe (unwrap! (map-get? recipes { recipe-id: recipe-id }) err-not-found))
            (current-stats (default-to 
                { recipes-saved: u0, recipes-actually-cooked: u0, total-youtube-hours: u0, 
                  total-cooking-hours: u0, cereal-dinners: u0, takeout-count: u0 }
                (map-get? user-stats { user: tx-sender })))
        )
        (asserts! (and (>= energy-before u1) (<= energy-before u4)) err-invalid-value)
        (asserts! (and (>= energy-after u1) (<= energy-after u4)) err-invalid-value)
        
        (map-set cooking-events
            { event-id: event-id }
            {
                user: tx-sender,
                recipe-id: recipe-id,
                cooked-at: stacks-block-height,
                actual-time: actual-time,
                energy-before: energy-before,
                energy-after: energy-after,
                success: success
            }
        )
        
        (map-set recipes
            { recipe-id: recipe-id }
            (merge recipe { times-cooked: (+ (get times-cooked recipe) u1) })
        )
        
        (map-set user-stats
            { user: tx-sender }
            (merge current-stats { 
                recipes-actually-cooked: (+ (get recipes-actually-cooked current-stats) u1),
                total-cooking-hours: (+ (get total-cooking-hours current-stats) actual-time)
            })
        )
        
        (var-set cooking-event-counter event-id)
        (var-set total-recipes-cooked (+ (var-get total-recipes-cooked) u1))
        (ok event-id)
    )
)

;; Record cereal dinner (the reality)
(define-public (record-cereal-dinner)
    (let
        (
            (current-stats (default-to 
                { recipes-saved: u0, recipes-actually-cooked: u0, total-youtube-hours: u0, 
                  total-cooking-hours: u0, cereal-dinners: u0, takeout-count: u0 }
                (map-get? user-stats { user: tx-sender })))
        )
        (map-set user-stats
            { user: tx-sender }
            (merge current-stats { cereal-dinners: (+ (get cereal-dinners current-stats) u1) })
        )
        (ok true)
    )
)

;; Record takeout order
(define-public (record-takeout)
    (let
        (
            (current-stats (default-to 
                { recipes-saved: u0, recipes-actually-cooked: u0, total-youtube-hours: u0, 
                  total-cooking-hours: u0, cereal-dinners: u0, takeout-count: u0 }
                (map-get? user-stats { user: tx-sender })))
        )
        (map-set user-stats
            { user: tx-sender }
            (merge current-stats { takeout-count: (+ (get takeout-count current-stats) u1) })
        )
        (ok true)
    )
)

;; Set feasibility success rate (owner only)
(define-public (set-feasibility (complexity uint) (energy uint) (success-rate uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (and (>= complexity u1) (<= complexity u4)) err-invalid-value)
        (asserts! (and (>= energy u1) (<= energy u4)) err-invalid-value)
        (asserts! (<= success-rate u100) err-invalid-value)
        
        (map-set feasibility-matrix
            { complexity: complexity, energy: energy }
            { success-rate: success-rate }
        )
        (ok true)
    )
)

