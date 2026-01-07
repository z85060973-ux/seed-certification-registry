;; Seed Certification Registry
;; A blockchain-based system for verifying and tracing high-quality seeds

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-authorized (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-not-found (err u103))
(define-constant err-invalid-quality (err u104))
(define-constant err-expired (err u105))
(define-constant err-insufficient-quantity (err u106))
(define-constant err-invalid-status (err u107))
(define-constant err-not-owner (err u108))
(define-constant err-invalid-parameters (err u109))

;; Status constants
(define-constant status-active u1)
(define-constant status-expired u2)
(define-constant status-recalled u3)
(define-constant status-transferred u4)

;; Quality thresholds
(define-constant min-germination-rate u85)
(define-constant min-purity-percentage u98)
(define-constant max-moisture-content u12)

;; Data Variables
(define-data-var batch-counter uint u0)
(define-data-var transfer-counter uint u0)
(define-data-var authority-counter uint u0)

;; Data Maps

;; Certification authorities registry
(define-map certification-authorities
  principal
  {
    authority-id: uint,
    name: (string-ascii 100),
    license-number: (string-ascii 50),
    registered-at: uint,
    is-active: bool,
    total-certifications: uint
  }
)

;; Seed batch registry
(define-map seed-batches
  uint
  {
    batch-id: uint,
    variety-name: (string-ascii 100),
    origin-location: (string-ascii 100),
    germination-rate: uint,
    purity-percentage: uint,
    moisture-content: uint,
    quantity-kg: uint,
    certification-date: uint,
    expiration-date: uint,
    certifying-authority: principal,
    current-owner: principal,
    status: uint,
    created-at: uint
  }
)

;; Quality test records
(define-map quality-tests
  { batch-id: uint, test-index: uint }
  {
    test-date: uint,
    laboratory-name: (string-ascii 100),
    germination-test: uint,
    purity-test: uint,
    moisture-test: uint,
    disease-free: bool,
    genetic-purity: uint,
    tested-by: principal,
    notes: (string-ascii 200)
  }
)

;; Transfer history
(define-map transfers
  uint
  {
    transfer-id: uint,
    batch-id: uint,
    from-owner: principal,
    to-owner: principal,
    quantity-kg: uint,
    transfer-date: uint,
    transfer-type: (string-ascii 50),
    notes: (string-ascii 200)
  }
)

;; Batch transfer history tracking
(define-map batch-transfer-history
  { batch-id: uint, transfer-index: uint }
  uint
)

;; Transfer count per batch
(define-map batch-transfer-count
  uint
  uint
)

;; Test count per batch
(define-map batch-test-count
  uint
  uint
)

;; Owner's batch list
(define-map owner-batches
  { owner: principal, batch-index: uint }
  uint
)

;; Owner batch count
(define-map owner-batch-count
  principal
  uint
)

;; Authority batch list
(define-map authority-batches
  { authority: principal, batch-index: uint }
  uint
)

;; Authority batch count
(define-map authority-batch-count
  principal
  uint
)

;; Private Functions

(define-private (is-contract-owner)
  (is-eq tx-sender contract-owner)
)

(define-private (is-certified-authority (authority principal))
  (match (map-get? certification-authorities authority)
    auth-data (get is-active auth-data)
    false
  )
)

(define-private (is-batch-owner (batch-id uint) (owner principal))
  (match (map-get? seed-batches batch-id)
    batch-data (is-eq (get current-owner batch-data) owner)
    false
  )
)

(define-private (meets-quality-standards (germination uint) (purity uint) (moisture uint))
  (and
    (>= germination min-germination-rate)
    (>= purity min-purity-percentage)
    (<= moisture max-moisture-content)
  )
)

(define-private (is-batch-active (batch-id uint))
  (match (map-get? seed-batches batch-id)
    batch-data (is-eq (get status batch-data) status-active)
    false
  )
)

(define-private (is-certification-valid (expiration-date uint))
  (> expiration-date burn-block-height)
)

;; Public Functions

;; Register a new certification authority
(define-public (register-authority (name (string-ascii 100)) (license-number (string-ascii 50)))
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (asserts! (is-none (map-get? certification-authorities tx-sender)) err-already-exists)
    
    (let
      (
        (new-authority-id (+ (var-get authority-counter) u1))
      )
      (map-set certification-authorities tx-sender
        {
          authority-id: new-authority-id,
          name: name,
          license-number: license-number,
          registered-at: burn-block-height,
          is-active: true,
          total-certifications: u0
        }
      )
      (var-set authority-counter new-authority-id)
      (ok new-authority-id)
    )
  )
)

;; Update authority status
(define-public (update-authority-status (authority principal) (is-active bool))
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (let
      (
        (auth-data (unwrap! (map-get? certification-authorities authority) err-not-found))
      )
      (map-set certification-authorities authority
        (merge auth-data { is-active: is-active })
      )
      (ok true)
    )
  )
)

;; Register a new seed batch
(define-public (register-seed-batch
  (variety-name (string-ascii 100))
  (origin-location (string-ascii 100))
  (germination-rate uint)
  (purity-percentage uint)
  (moisture-content uint)
  (quantity-kg uint)
  (expiration-date uint)
)
  (begin
    (asserts! (is-certified-authority tx-sender) err-not-authorized)
    (asserts! (meets-quality-standards germination-rate purity-percentage moisture-content) err-invalid-quality)
    (asserts! (> quantity-kg u0) err-invalid-parameters)
    (asserts! (> expiration-date burn-block-height) err-invalid-parameters)
    
    (let
      (
        (new-batch-id (+ (var-get batch-counter) u1))
        (auth-data (unwrap! (map-get? certification-authorities tx-sender) err-not-found))
        (current-authority-batches (default-to u0 (map-get? authority-batch-count tx-sender)))
      )
      ;; Create batch record
      (map-set seed-batches new-batch-id
        {
          batch-id: new-batch-id,
          variety-name: variety-name,
          origin-location: origin-location,
          germination-rate: germination-rate,
          purity-percentage: purity-percentage,
          moisture-content: moisture-content,
          quantity-kg: quantity-kg,
          certification-date: burn-block-height,
          expiration-date: expiration-date,
          certifying-authority: tx-sender,
          current-owner: tx-sender,
          status: status-active,
          created-at: burn-block-height
        }
      )
      
      ;; Update authority stats
      (map-set certification-authorities tx-sender
        (merge auth-data { total-certifications: (+ (get total-certifications auth-data) u1) })
      )
      
      ;; Add to authority's batch list
      (map-set authority-batches { authority: tx-sender, batch-index: current-authority-batches } new-batch-id)
      (map-set authority-batch-count tx-sender (+ current-authority-batches u1))
      
      ;; Add to owner's batch list
      (map-set owner-batches { owner: tx-sender, batch-index: u0 } new-batch-id)
      (map-set owner-batch-count tx-sender u1)
      
      ;; Initialize counters
      (map-set batch-transfer-count new-batch-id u0)
      (map-set batch-test-count new-batch-id u0)
      
      (var-set batch-counter new-batch-id)
      (ok new-batch-id)
    )
  )
)

;; Add quality test results
(define-public (add-quality-test
  (batch-id uint)
  (laboratory-name (string-ascii 100))
  (germination-test uint)
  (purity-test uint)
  (moisture-test uint)
  (disease-free bool)
  (genetic-purity uint)
  (notes (string-ascii 200))
)
  (begin
    (asserts! (is-certified-authority tx-sender) err-not-authorized)
    (asserts! (is-some (map-get? seed-batches batch-id)) err-not-found)
    
    (let
      (
        (test-index (default-to u0 (map-get? batch-test-count batch-id)))
      )
      (map-set quality-tests { batch-id: batch-id, test-index: test-index }
        {
          test-date: burn-block-height,
          laboratory-name: laboratory-name,
          germination-test: germination-test,
          purity-test: purity-test,
          moisture-test: moisture-test,
          disease-free: disease-free,
          genetic-purity: genetic-purity,
          tested-by: tx-sender,
          notes: notes
        }
      )
      (map-set batch-test-count batch-id (+ test-index u1))
      (ok test-index)
    )
  )
)

;; Transfer seed batch ownership
(define-public (transfer-batch (batch-id uint) (to-owner principal) (quantity uint) (transfer-type (string-ascii 50)) (notes (string-ascii 200)))
  (begin
    (asserts! (is-batch-owner batch-id tx-sender) err-not-owner)
    (asserts! (is-batch-active batch-id) err-invalid-status)
    
    (let
      (
        (batch-data (unwrap! (map-get? seed-batches batch-id) err-not-found))
        (new-transfer-id (+ (var-get transfer-counter) u1))
        (transfer-index (default-to u0 (map-get? batch-transfer-count batch-id)))
        (new-owner-batch-count (default-to u0 (map-get? owner-batch-count to-owner)))
      )
      (asserts! (>= (get quantity-kg batch-data) quantity) err-insufficient-quantity)
      (asserts! (is-certification-valid (get expiration-date batch-data)) err-expired)
      
      ;; Create transfer record
      (map-set transfers new-transfer-id
        {
          transfer-id: new-transfer-id,
          batch-id: batch-id,
          from-owner: tx-sender,
          to-owner: to-owner,
          quantity-kg: quantity,
          transfer-date: burn-block-height,
          transfer-type: transfer-type,
          notes: notes
        }
      )
      
      ;; Update batch transfer history
      (map-set batch-transfer-history { batch-id: batch-id, transfer-index: transfer-index } new-transfer-id)
      (map-set batch-transfer-count batch-id (+ transfer-index u1))
      
      ;; Update batch owner
      (map-set seed-batches batch-id
        (merge batch-data { current-owner: to-owner })
      )
      
      ;; Add to new owner's batch list
      (map-set owner-batches { owner: to-owner, batch-index: new-owner-batch-count } batch-id)
      (map-set owner-batch-count to-owner (+ new-owner-batch-count u1))
      
      (var-set transfer-counter new-transfer-id)
      (ok new-transfer-id)
    )
  )
)

;; Update batch status
(define-public (update-batch-status (batch-id uint) (new-status uint))
  (begin
    (let
      (
        (batch-data (unwrap! (map-get? seed-batches batch-id) err-not-found))
      )
      (asserts! (or (is-eq tx-sender (get certifying-authority batch-data)) (is-contract-owner)) err-not-authorized)
      (asserts! (or (is-eq new-status status-active) (is-eq new-status status-expired) (is-eq new-status status-recalled)) err-invalid-status)
      
      (map-set seed-batches batch-id
        (merge batch-data { status: new-status })
      )
      (ok true)
    )
  )
)

;; Read-only Functions

;; Get batch information
(define-read-only (get-batch-info (batch-id uint))
  (map-get? seed-batches batch-id)
)

;; Get authority information
(define-read-only (get-authority-info (authority principal))
  (map-get? certification-authorities authority)
)

;; Get quality test
(define-read-only (get-quality-test (batch-id uint) (test-index uint))
  (map-get? quality-tests { batch-id: batch-id, test-index: test-index })
)

;; Get transfer information
(define-read-only (get-transfer-info (transfer-id uint))
  (map-get? transfers transfer-id)
)

;; Get batch transfer by index
(define-read-only (get-batch-transfer (batch-id uint) (transfer-index uint))
  (match (map-get? batch-transfer-history { batch-id: batch-id, transfer-index: transfer-index })
    transfer-id (map-get? transfers transfer-id)
    none
  )
)

;; Get total batches
(define-read-only (get-total-batches)
  (ok (var-get batch-counter))
)

;; Get total transfers
(define-read-only (get-total-transfers)
  (ok (var-get transfer-counter))
)

;; Get total authorities
(define-read-only (get-total-authorities)
  (ok (var-get authority-counter))
)

;; Get batch transfer count
(define-read-only (get-batch-transfer-count (batch-id uint))
  (ok (default-to u0 (map-get? batch-transfer-count batch-id)))
)

;; Get batch test count
(define-read-only (get-batch-test-count (batch-id uint))
  (ok (default-to u0 (map-get? batch-test-count batch-id)))
)

;; Get owner batch count
(define-read-only (get-owner-batch-count (owner principal))
  (ok (default-to u0 (map-get? owner-batch-count owner)))
)

;; Get owner batch by index
(define-read-only (get-owner-batch (owner principal) (batch-index uint))
  (map-get? owner-batches { owner: owner, batch-index: batch-index })
)

;; Get authority batch count
(define-read-only (get-authority-batch-count (authority principal))
  (ok (default-to u0 (map-get? authority-batch-count authority)))
)

;; Get authority batch by index
(define-read-only (get-authority-batch (authority principal) (batch-index uint))
  (map-get? authority-batches { authority: authority, batch-index: batch-index })
)

;; Verify certification authenticity
(define-read-only (verify-certification (batch-id uint))
  (match (map-get? seed-batches batch-id)
    batch-data
      (ok {
        is-valid: (and
          (is-certified-authority (get certifying-authority batch-data))
          (is-certification-valid (get expiration-date batch-data))
          (is-eq (get status batch-data) status-active)
        ),
        batch-id: batch-id,
        certifying-authority: (get certifying-authority batch-data),
        certification-date: (get certification-date batch-data),
        expiration-date: (get expiration-date batch-data),
        status: (get status batch-data)
      })
    err-not-found
  )
)

;; Check if batch meets quality standards
(define-read-only (check-quality-standards (batch-id uint))
  (match (map-get? seed-batches batch-id)
    batch-data
      (ok (meets-quality-standards
        (get germination-rate batch-data)
        (get purity-percentage batch-data)
        (get moisture-content batch-data)
      ))
    err-not-found
  )
)

;; title: seed-registry
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

