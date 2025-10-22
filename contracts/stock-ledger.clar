;; title: stock-ledger
;; version: 1.0.0
;; summary: Track SKUs, batches, and multi-location counts
;; description: Simple inventory ledger for registering SKUs/locations and adjusting balances.

;; No traits or cross-contract calls are used.

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; constants and helpers
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-constant ERR-NOT-AUTHORIZED (err u900))
(define-constant ERR-SKU-EXISTS (err u901))
(define-constant ERR-LOC-EXISTS (err u902))
(define-constant ERR-SKU-NOT-FOUND (err u903))
(define-constant ERR-LOC-NOT-FOUND (err u904))
(define-constant ERR-BAD-QTY (err u905))
(define-constant ERR-INSUFFICIENT (err u906))

(define-data-var admin (optional principal) none)

(define-read-only (is-admin (who principal))
  (ok (match (var-get admin)
        a (is-eq who a)
        false)))

(define-private (ensure-admin)
  (match (var-get admin)
    a (if (is-eq tx-sender a) (ok true) ERR-NOT-AUTHORIZED)
    (begin (var-set admin (some tx-sender)) (ok true))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; data maps
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

;; Products keyed by numeric SKU id for simplicity
(define-map products
  { sku: uint }
  { name: (string-ascii 64), active: bool })

;; Locations keyed by numeric id
(define-map locations
  { loc: uint }
  { name: (string-ascii 64), active: bool })

;; Aggregate on-hand quantity per SKU per location
(define-map balances
  { sku: uint, loc: uint }
  { qty: uint })

;; Optional batch-level balances
(define-map batch-balances
  { sku: uint, batch: uint, loc: uint }
  { qty: uint })

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; private utilities
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-private (get-balance-tuple (sku uint) (loc uint))
  (default-to { qty: u0 }
    (map-get? balances { sku: sku, loc: loc })))

(define-private (get-batch-balance-tuple (sku uint) (batch uint) (loc uint))
  (default-to { qty: u0 }
    (map-get? batch-balances { sku: sku, batch: batch, loc: loc })))

(define-private (inc-balance (sku uint) (loc uint) (delta uint))
  (let (
        (cur (get qty (get-balance-tuple sku loc)))
        (new (+ cur delta))
      )
    (map-set balances { sku: sku, loc: loc } { qty: new })
    (ok new)))

(define-private (dec-balance (sku uint) (loc uint) (delta uint))
  (let (
        (cur (get qty (get-balance-tuple sku loc)))
      )
    (if (< cur delta)
        ERR-INSUFFICIENT
        (let ((new (- cur delta)))
          (map-set balances { sku: sku, loc: loc } { qty: new })
          (ok new)))))

(define-private (inc-batch (sku uint) (batch uint) (loc uint) (delta uint))
  (let (
        (cur (get qty (get-batch-balance-tuple sku batch loc)))
        (new (+ cur delta))
      )
    (map-set batch-balances { sku: sku, batch: batch, loc: loc } { qty: new })
    (ok new)))

(define-private (dec-batch (sku uint) (batch uint) (loc uint) (delta uint))
  (let (
        (cur (get qty (get-batch-balance-tuple sku batch loc)))
      )
    (if (< cur delta)
        ERR-INSUFFICIENT
        (let ((new (- cur delta)))
          (map-set batch-balances { sku: sku, batch: batch, loc: loc } { qty: new })
          (ok new)))))

(define-read-only (sku-exists (sku uint))
  (is-some (map-get? products { sku: sku })))

(define-read-only (loc-exists (loc uint))
  (is-some (map-get? locations { loc: loc })))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; public: administration
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-public (register-sku (sku uint) (name (string-ascii 64)))
  (begin
    (unwrap! (ensure-admin) ERR-NOT-AUTHORIZED)
    (if (sku-exists sku)
        ERR-SKU-EXISTS
        (begin
          (map-insert products { sku: sku } { name: name, active: true })
          (ok true)))))

(define-public (register-location (loc uint) (name (string-ascii 64)))
  (begin
    (unwrap! (ensure-admin) ERR-NOT-AUTHORIZED)
    (if (loc-exists loc)
        ERR-LOC-EXISTS
        (begin
          (map-insert locations { loc: loc } { name: name, active: true })
          (ok true)))))

(define-public (deactivate-sku (sku uint))
  (begin
    (unwrap! (ensure-admin) ERR-NOT-AUTHORIZED)
    (match (map-get? products { sku: sku })
      product (begin (map-set products { sku: sku } { name: (get name product), active: false }) (ok true))
      ERR-SKU-NOT-FOUND)))

(define-public (deactivate-location (loc uint))
  (begin
    (unwrap! (ensure-admin) ERR-NOT-AUTHORIZED)
    (match (map-get? locations { loc: loc })
      place (begin (map-set locations { loc: loc } { name: (get name place), active: false }) (ok true))
      ERR-LOC-NOT-FOUND)))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; public: stock movements
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-public (receive-stock (sku uint) (loc uint) (qty uint) (batch (optional uint)))
  (if (not (sku-exists sku))
      ERR-SKU-NOT-FOUND
      (if (not (loc-exists loc))
          ERR-LOC-NOT-FOUND
          (if (is-eq qty u0)
              ERR-BAD-QTY
              (begin
                (unwrap! (inc-balance sku loc qty) ERR-BAD-QTY)
                (match batch
                  batch-id (begin (unwrap! (inc-batch sku batch-id loc qty) ERR-BAD-QTY) (ok true))
                  (ok true)))))))

(define-public (consume-stock (sku uint) (loc uint) (qty uint) (batch (optional uint)))
  (if (not (sku-exists sku))
      ERR-SKU-NOT-FOUND
      (if (not (loc-exists loc))
          ERR-LOC-NOT-FOUND
          (if (is-eq qty u0)
              ERR-BAD-QTY
              (begin
                (unwrap! (dec-balance sku loc qty) ERR-INSUFFICIENT)
                (match batch
                  batch-id (begin (unwrap! (dec-batch sku batch-id loc qty) ERR-INSUFFICIENT) (ok true))
                  (ok true)))))))

(define-public (move-stock (sku uint) (from uint) (to uint) (qty uint))
  (if (is-eq from to)
      ERR-BAD-QTY
      (if (not (sku-exists sku))
          ERR-SKU-NOT-FOUND
          (if (not (loc-exists from))
              ERR-LOC-NOT-FOUND
              (if (not (loc-exists to))
                  ERR-LOC-NOT-FOUND
                  (if (is-eq qty u0)
                      ERR-BAD-QTY
                      (begin
                        (unwrap! (dec-balance sku from qty) ERR-INSUFFICIENT)
                        (unwrap! (inc-balance sku to qty) ERR-BAD-QTY)
                        (ok true))))))))

;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;
;; read-only: queries
;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;;

(define-read-only (get-balance (sku uint) (loc uint))
  (ok (get qty (get-balance-tuple sku loc))))

(define-read-only (get-batch-balance (sku uint) (batch uint) (loc uint))
  (ok (get qty (get-batch-balance-tuple sku batch loc))))

(define-read-only (get-product (sku uint))
  (match (map-get? products { sku: sku })
    val (ok val)
    ERR-SKU-NOT-FOUND))

(define-read-only (get-location (loc uint))
  (match (map-get? locations { loc: loc })
    val (ok val)
    ERR-LOC-NOT-FOUND))
