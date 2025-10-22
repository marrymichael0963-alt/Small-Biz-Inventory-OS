;; title: replenishment-engine
;; version: 1.0.0
;; summary: Forecast demand and generate purchase orders (threshold-based)
;; description: Minimal reorder policy engine with independent inventory snapshots (no cross-contract calls).

;; No traits or cross-contract calls are used.

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; constants and errors
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-constant ERR-NOT-AUTHORIZED (err u950))
(define-constant ERR-NO-POLICY (err u951))
(define-constant ERR-BAD-QTY (err u952))
(define-constant ERR-NO-NEED (err u953))

(define-data-var admin (optional principal) none)

(define-private (ensure-admin)
  (match (var-get admin)
    a (if (is-eq tx-sender a) (ok true) ERR-NOT-AUTHORIZED)
    (begin (var-set admin (some tx-sender)) (ok true))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; data vars and maps
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-data-var next-po-id uint u1)

;; Policy per SKU
(define-map policy
  { sku: uint }
  { threshold: uint, reorder-qty: uint })

;; Inventory snapshots maintained locally (manually synced)
(define-map onhand
  { sku: uint, loc: uint }
  { qty: uint })

;; Total onhand per sku (maintained by updates)
(define-map totals
  { sku: uint }
  { qty: uint })

;; Purchase orders ledger
(define-map purchase-orders
  { id: uint }
  { sku: uint, qty: uint })

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; helpers
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-private (get-total (sku uint))
  (get qty (default-to { qty: u0 } (map-get? totals { sku: sku }))))

(define-private (set-total (sku uint) (qty uint))
  (map-set totals { sku: sku } { qty: qty }))

(define-private (set-onhand (sku uint) (loc uint) (qty uint))
  (map-set onhand { sku: sku, loc: loc } { qty: qty }))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; admin: configure and sync
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-public (set-policy (sku uint) (threshold uint) (reorder-qty uint))
  (begin
    (unwrap! (ensure-admin) ERR-NOT-AUTHORIZED)
    (map-set policy { sku: sku } { threshold: threshold, reorder-qty: reorder-qty })
    (ok true)))

;; Update a specific location snapshot and keep running total consistent
(define-public (update-onhand (sku uint) (loc uint) (qty uint))
  (begin
    (unwrap! (ensure-admin) ERR-NOT-AUTHORIZED)
    (let (
          (prev (get qty (default-to { qty: u0 } (map-get? onhand { sku: sku, loc: loc }))))
          (total (get-total sku))
          (new-total (+ (- total prev) qty))
        )
      (set-onhand sku loc qty)
      (set-total sku new-total)
      (ok new-total))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; read-only: decision support
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-read-only (get-policy (sku uint))
  (match (map-get? policy { sku: sku })
    p (ok p)
    ERR-NO-POLICY))

(define-read-only (get-onhand-total (sku uint))
  (ok (get-total sku)))

(define-read-only (should-reorder? (sku uint))
  (match (map-get? policy { sku: sku })
    p (ok (< (get-total sku) (get threshold p)))
    ERR-NO-POLICY))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; public: generate purchase orders
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-public (generate-po (sku uint))
  (begin
    (unwrap! (ensure-admin) ERR-NOT-AUTHORIZED)
    (match (map-get? policy { sku: sku })
      p
      (if (not (< (get-total sku) (get threshold p)))
          ERR-NO-NEED
          (let (
                (id (var-get next-po-id))
                (qty (get reorder-qty p))
              )
            (if (is-eq qty u0)
                ERR-BAD-QTY
                (begin
                  (map-set purchase-orders { id: id } { sku: sku, qty: qty })
                  (var-set next-po-id (+ id u1))
                  (ok id)))))
      ERR-NO-POLICY)))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; read-only: PO lookup
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-read-only (get-po (id uint))
  (match (map-get? purchase-orders { id: id })
    po (ok po)
    (err u404)))
