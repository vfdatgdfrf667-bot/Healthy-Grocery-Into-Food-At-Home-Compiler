;; Fridge Archaeology Index
;; Dates forgotten leftovers by cultural layer

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-invalid-value (err u102))
(define-constant err-already-excavated (err u103))
(define-constant err-unauthorized (err u104))

;; Cultural layer classifications
(define-constant layer-surface u1)      ;; Fresh items (0-3 days)
(define-constant layer-upper u2)        ;; Recent items (4-7 days)
(define-constant layer-middle u3)       ;; Aging items (8-14 days)
(define-constant layer-lower u4)        ;; Old items (15-30 days)
(define-constant layer-archaeological u5) ;; Ancient items (30+ days)

;; Freshness status
(define-constant status-fresh u1)
(define-constant status-acceptable u2)
(define-constant status-questionable u3)
(define-constant status-expired u4)
(define-constant status-biohazard u5)

;; Data Variables
(define-data-var item-counter uint u0)
(define-data-var excavation-counter uint u0)
(define-data-var total-items-stored uint u0)
(define-data-var total-items-consumed uint u0)
(define-data-var total-items-discarded uint u0)

;; Data Maps
;; Stored food items with archaeological metadata
(define-map fridge-items
    { item-id: uint }
    {
        name: (string-ascii 100),
        category: (string-ascii 50),
        storage-date: uint,
        expiry-date: uint,
        cultural-layer: uint,
        location: (string-ascii 50),
        owner: principal,
        is-excavated: bool,
        freshness-score: uint
    }
)

;; Excavation events - when items are discovered/removed
(define-map excavations
    { excavation-id: uint }
    {
        item-id: uint,
        excavator: principal,
        excavation-date: uint,
        days-buried: uint,
        outcome: (string-ascii 20),
        notes: (string-ascii 200)
    }
)

;; User fridge statistics
(define-map user-fridge-stats
    { user: principal }
    {
        items-stored: uint,
        items-consumed: uint,
        items-discarded: uint,
        survival-rate: uint,
        average-burial-days: uint,
        total-excavations: uint
    }
)

;; Cultural layer analysis by category
(define-map category-layer-data
    { category: (string-ascii 50), layer: uint }
    {
        item-count: uint,
        average-freshness: uint
    }
)

;; Location tracking (shelf, drawer, back corner, etc.)
(define-map location-registry
    { user: principal, location: (string-ascii 50) }
    {
        item-count: uint,
        forgotten-count: uint,
        discovery-rate: uint
    }
)

;; Read-only functions

;; Get item details
(define-read-only (get-item (item-id uint))
    (ok (map-get? fridge-items { item-id: item-id }))
)

;; Get excavation record
(define-read-only (get-excavation (excavation-id uint))
    (ok (map-get? excavations { excavation-id: excavation-id }))
)

;; Get user statistics
(define-read-only (get-user-stats (user principal))
    (ok (map-get? user-fridge-stats { user: user }))
)

;; Calculate freshness score based on days stored
(define-read-only (calculate-freshness (storage-date uint) (current-date uint))
    (let
        (
            (days-stored (- current-date storage-date))
        )
        (if (<= days-stored u3)
            (ok u100)
            (if (<= days-stored u7)
                (ok u80)
                (if (<= days-stored u14)
                    (ok u50)
                    (if (<= days-stored u30)
                        (ok u20)
                        (ok u0)
                    )
                )
            )
        )
    )
)

;; Determine cultural layer based on age
(define-read-only (determine-layer (days-stored uint))
    (if (<= days-stored u3)
        (ok layer-surface)
        (if (<= days-stored u7)
            (ok layer-upper)
            (if (<= days-stored u14)
                (ok layer-middle)
                (if (<= days-stored u30)
                    (ok layer-lower)
                    (ok layer-archaeological)
                )
            )
        )
    )
)

;; Get survival rate for user
(define-read-only (get-survival-rate (user principal))
    (let
        (
            (stats (unwrap! (map-get? user-fridge-stats { user: user }) (ok u0)))
            (consumed (get items-consumed stats))
            (total (get items-stored stats))
        )
        (if (is-eq total u0)
            (ok u0)
            (ok (/ (* consumed u100) total))
        )
    )
)

;; Get category layer data
(define-read-only (get-category-layer (category (string-ascii 50)) (layer uint))
    (ok (map-get? category-layer-data { category: category, layer: layer }))
)

;; Get location stats
(define-read-only (get-location-stats (user principal) (location (string-ascii 50)))
    (ok (map-get? location-registry { user: user, location: location }))
)

;; Get item count
(define-read-only (get-item-count)
    (ok (var-get item-counter))
)

;; Get excavation count
(define-read-only (get-excavation-count)
    (ok (var-get excavation-counter))
)

;; Public functions

;; Store new item in fridge
(define-public (store-item (name (string-ascii 100)) (category (string-ascii 50)) (expiry-date uint) (location (string-ascii 50)))
    (let
        (
            (item-id (+ (var-get item-counter) u1))
            (current-stats (default-to 
                { items-stored: u0, items-consumed: u0, items-discarded: u0, 
                  survival-rate: u0, average-burial-days: u0, total-excavations: u0 }
                (map-get? user-fridge-stats { user: tx-sender })))
            (location-stats (default-to
                { item-count: u0, forgotten-count: u0, discovery-rate: u0 }
                (map-get? location-registry { user: tx-sender, location: location })))
        )
        (map-set fridge-items
            { item-id: item-id }
            {
                name: name,
                category: category,
                storage-date: stacks-block-height,
                expiry-date: expiry-date,
                cultural-layer: layer-surface,
                location: location,
                owner: tx-sender,
                is-excavated: false,
                freshness-score: u100
            }
        )
        
        (map-set user-fridge-stats
            { user: tx-sender }
            (merge current-stats { items-stored: (+ (get items-stored current-stats) u1) })
        )
        
        (map-set location-registry
            { user: tx-sender, location: location }
            (merge location-stats { item-count: (+ (get item-count location-stats) u1) })
        )
        
        (var-set item-counter item-id)
        (var-set total-items-stored (+ (var-get total-items-stored) u1))
        (ok item-id)
    )
)

;; Update item cultural layer (called periodically)
(define-public (update-item-layer (item-id uint))
    (let
        (
            (item (unwrap! (map-get? fridge-items { item-id: item-id }) err-not-found))
            (days-stored (- stacks-block-height (get storage-date item)))
            (new-layer (unwrap! (determine-layer days-stored) err-invalid-value))
            (new-freshness (unwrap! (calculate-freshness (get storage-date item) stacks-block-height) err-invalid-value))
        )
        (asserts! (not (get is-excavated item)) err-already-excavated)
        
        (map-set fridge-items
            { item-id: item-id }
            (merge item { 
                cultural-layer: new-layer,
                freshness-score: new-freshness
            })
        )
        (ok true)
    )
)

;; Excavate item (consume it)
(define-public (excavate-consume (item-id uint) (notes (string-ascii 200)))
    (let
        (
            (item (unwrap! (map-get? fridge-items { item-id: item-id }) err-not-found))
            (excavation-id (+ (var-get excavation-counter) u1))
            (days-buried (- stacks-block-height (get storage-date item)))
            (current-stats (default-to 
                { items-stored: u0, items-consumed: u0, items-discarded: u0, 
                  survival-rate: u0, average-burial-days: u0, total-excavations: u0 }
                (map-get? user-fridge-stats { user: tx-sender })))
        )
        (asserts! (is-eq (get owner item) tx-sender) err-unauthorized)
        (asserts! (not (get is-excavated item)) err-already-excavated)
        
        (map-set excavations
            { excavation-id: excavation-id }
            {
                item-id: item-id,
                excavator: tx-sender,
                excavation-date: stacks-block-height,
                days-buried: days-buried,
                outcome: "consumed",
                notes: notes
            }
        )
        
        (map-set fridge-items
            { item-id: item-id }
            (merge item { is-excavated: true })
        )
        
        (map-set user-fridge-stats
            { user: tx-sender }
            (merge current-stats { 
                items-consumed: (+ (get items-consumed current-stats) u1),
                total-excavations: (+ (get total-excavations current-stats) u1)
            })
        )
        
        (var-set excavation-counter excavation-id)
        (var-set total-items-consumed (+ (var-get total-items-consumed) u1))
        (ok excavation-id)
    )
)

;; Excavate item (discard it)
(define-public (excavate-discard (item-id uint) (notes (string-ascii 200)))
    (let
        (
            (item (unwrap! (map-get? fridge-items { item-id: item-id }) err-not-found))
            (excavation-id (+ (var-get excavation-counter) u1))
            (days-buried (- stacks-block-height (get storage-date item)))
            (current-stats (default-to 
                { items-stored: u0, items-consumed: u0, items-discarded: u0, 
                  survival-rate: u0, average-burial-days: u0, total-excavations: u0 }
                (map-get? user-fridge-stats { user: tx-sender })))
            (location-stats (unwrap! (map-get? location-registry 
                { user: tx-sender, location: (get location item) }) err-not-found))
        )
        (asserts! (is-eq (get owner item) tx-sender) err-unauthorized)
        (asserts! (not (get is-excavated item)) err-already-excavated)
        
        (map-set excavations
            { excavation-id: excavation-id }
            {
                item-id: item-id,
                excavator: tx-sender,
                excavation-date: stacks-block-height,
                days-buried: days-buried,
                outcome: "discarded",
                notes: notes
            }
        )
        
        (map-set fridge-items
            { item-id: item-id }
            (merge item { is-excavated: true })
        )
        
        (map-set user-fridge-stats
            { user: tx-sender }
            (merge current-stats { 
                items-discarded: (+ (get items-discarded current-stats) u1),
                total-excavations: (+ (get total-excavations current-stats) u1)
            })
        )
        
        (map-set location-registry
            { user: tx-sender, location: (get location item) }
            (merge location-stats { forgotten-count: (+ (get forgotten-count location-stats) u1) })
        )
        
        (var-set excavation-counter excavation-id)
        (var-set total-items-discarded (+ (var-get total-items-discarded) u1))
        (ok excavation-id)
    )
)

;; Update category layer statistics (owner only)
(define-public (update-category-stats (category (string-ascii 50)) (layer uint) (item-count uint) (avg-freshness uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (and (>= layer u1) (<= layer u5)) err-invalid-value)
        
        (map-set category-layer-data
            { category: category, layer: layer }
            {
                item-count: item-count,
                average-freshness: avg-freshness
            }
        )
        (ok true)
    )
)

