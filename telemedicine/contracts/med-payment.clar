;; Telemedicine Payment Smart Contract
;; A robust contract for managing telemedicine consultations and payments

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-amount (err u104))
(define-constant err-already-paid (err u105))
(define-constant err-consultation-not-completed (err u106))
(define-constant err-refund-not-allowed (err u107))
(define-constant err-invalid-status (err u108))
(define-constant err-insufficient-balance (err u109))
(define-constant err-transfer-failed (err u110))
(define-constant err-invalid-input (err u111))

;; Data Variables
(define-data-var consultation-counter uint u0)
(define-data-var platform-fee-percentage uint u5) ;; 5% platform fee
(define-data-var min-consultation-fee uint u1000000) ;; 1 STX minimum
(define-data-var max-consultation-fee uint u1000000000) ;; 1000 STX maximum

;; Data Maps
(define-map doctors principal 
  {
    name: (string-ascii 50),
    specialty: (string-ascii 50),
    fee-per-consultation: uint,
    total-consultations: uint,
    rating: uint,
    is-active: bool
  }
)

(define-map patients principal
  {
    name: (string-ascii 50),
    total-consultations: uint,
    total-spent: uint
  }
)

(define-map consultations uint
  {
    patient: principal,
    doctor: principal,
    amount: uint,
    platform-fee: uint,
    status: (string-ascii 20),
    timestamp: uint,
    completed-at: (optional uint),
    prescription: (optional (string-ascii 500)),
    is-paid: bool,
    is-refunded: bool
  }
)

(define-map patient-consultations principal (list 100 uint))
(define-map doctor-consultations principal (list 100 uint))
(define-map escrow uint uint) ;; consultation-id -> amount held

;; Private Functions
(define-private (calculate-platform-fee (amount uint))
  (/ (* amount (var-get platform-fee-percentage)) u100)
)

(define-private (is-valid-string (str (string-ascii 50)))
  (and (> (len str) u0) (<= (len str) u50))
)

(define-private (is-valid-fee (fee uint))
  (and (>= fee (var-get min-consultation-fee)) 
       (<= fee (var-get max-consultation-fee)))
)

;; Public Functions - Doctor Management
(define-public (register-doctor (name (string-ascii 50)) (specialty (string-ascii 50)) (fee uint))
  (begin
    (asserts! (is-valid-string name) err-invalid-input)
    (asserts! (is-valid-string specialty) err-invalid-input)
    (asserts! (is-valid-fee fee) err-invalid-amount)
    (asserts! (is-none (map-get? doctors tx-sender)) err-already-exists)
    (ok (map-set doctors tx-sender {
      name: name,
      specialty: specialty,
      fee-per-consultation: fee,
      total-consultations: u0,
      rating: u50,
      is-active: true
    }))
  )
)

(define-public (update-doctor-fee (new-fee uint))
  (let ((doctor-data (unwrap! (map-get? doctors tx-sender) err-not-found)))
    (asserts! (is-valid-fee new-fee) err-invalid-amount)
    (ok (map-set doctors tx-sender (merge doctor-data {fee-per-consultation: new-fee})))
  )
)

(define-public (toggle-doctor-status)
  (let ((doctor-data (unwrap! (map-get? doctors tx-sender) err-not-found)))
    (ok (map-set doctors tx-sender (merge doctor-data {is-active: (not (get is-active doctor-data))})))
  )
)

;; Public Functions - Patient Management
(define-public (register-patient (name (string-ascii 50)))
  (begin
    (asserts! (is-valid-string name) err-invalid-input)
    (asserts! (is-none (map-get? patients tx-sender)) err-already-exists)
    (ok (map-set patients tx-sender {
      name: name,
      total-consultations: u0,
      total-spent: u0
    }))
  )
)

;; Public Functions - Consultation Management
(define-public (book-consultation (doctor principal))
  (let (
    (doctor-data (unwrap! (map-get? doctors doctor) err-not-found))
    (consultation-id (+ (var-get consultation-counter) u1))
    (amount (get fee-per-consultation doctor-data))
    (fee (calculate-platform-fee amount))
    (total-amount (+ amount fee))
    (patient-history (default-to (list) (map-get? patient-consultations tx-sender)))
  )
    (asserts! (get is-active doctor-data) err-invalid-status)
    (asserts! (not (is-eq tx-sender doctor)) err-invalid-input)
    (try! (stx-transfer? total-amount tx-sender (as-contract tx-sender)))
    (map-set escrow consultation-id total-amount)
    (map-set consultations consultation-id {
      patient: tx-sender,
      doctor: doctor,
      amount: amount,
      platform-fee: fee,
      status: "scheduled",
      timestamp: block-height,
      completed-at: none,
      prescription: none,
      is-paid: false,
      is-refunded: false
    })
    (map-set patient-consultations tx-sender (unwrap-panic (as-max-len? (append patient-history consultation-id) u100)))
    (var-set consultation-counter consultation-id)
    (ok consultation-id)
  )
)

(define-public (complete-consultation (consultation-id uint) (prescription (string-ascii 500)))
  (let ((consultation (unwrap! (map-get? consultations consultation-id) err-not-found)))
    (asserts! (is-eq tx-sender (get doctor consultation)) err-unauthorized)
    (asserts! (is-eq (get status consultation) "scheduled") err-invalid-status)
    (asserts! (> (len prescription) u0) err-invalid-input)
    (ok (map-set consultations consultation-id (merge consultation {
      status: "completed",
      completed-at: (some block-height),
      prescription: (some prescription)
    })))
  )
)

(define-public (release-payment (consultation-id uint))
  (let (
    (consultation (unwrap! (map-get? consultations consultation-id) err-not-found))
    (escrowed-amount (unwrap! (map-get? escrow consultation-id) err-not-found))
    (doctor (get doctor consultation))
    (patient (get patient consultation))
    (doctor-data (unwrap! (map-get? doctors doctor) err-not-found))
    (patient-data (default-to {name: "", total-consultations: u0, total-spent: u0} (map-get? patients patient)))
    (doctor-history (default-to (list) (map-get? doctor-consultations doctor)))
  )
    (asserts! (is-eq (get status consultation) "completed") err-consultation-not-completed)
    (asserts! (not (get is-paid consultation)) err-already-paid)
    (asserts! (or (is-eq tx-sender patient) (is-eq tx-sender contract-owner)) err-unauthorized)
    
    (try! (as-contract (stx-transfer? (get amount consultation) tx-sender doctor)))
    (try! (as-contract (stx-transfer? (get platform-fee consultation) tx-sender contract-owner)))
    
    (map-delete escrow consultation-id)
    (map-set consultations consultation-id (merge consultation {is-paid: true, status: "paid"}))
    (map-set doctors doctor (merge doctor-data {total-consultations: (+ (get total-consultations doctor-data) u1)}))
    (map-set patients patient (merge patient-data {
      total-consultations: (+ (get total-consultations patient-data) u1),
      total-spent: (+ (get total-spent patient-data) escrowed-amount)
    }))
    (map-set doctor-consultations doctor (unwrap-panic (as-max-len? (append doctor-history consultation-id) u100)))
    (ok true)
  )
)

(define-public (request-refund (consultation-id uint))
  (let (
    (consultation (unwrap! (map-get? consultations consultation-id) err-not-found))
    (escrowed-amount (unwrap! (map-get? escrow consultation-id) err-not-found))
  )
    (asserts! (is-eq tx-sender (get patient consultation)) err-unauthorized)
    (asserts! (is-eq (get status consultation) "scheduled") err-refund-not-allowed)
    (asserts! (not (get is-refunded consultation)) err-already-paid)
    (asserts! (< (- block-height (get timestamp consultation)) u144) err-refund-not-allowed) ;; 24 hours
    
    (try! (as-contract (stx-transfer? escrowed-amount tx-sender (get patient consultation))))
    (map-delete escrow consultation-id)
    (map-set consultations consultation-id (merge consultation {is-refunded: true, status: "refunded"}))
    (ok true)
  )
)

(define-public (rate-doctor (consultation-id uint) (rating uint))
  (let (
    (consultation (unwrap! (map-get? consultations consultation-id) err-not-found))
    (doctor-data (unwrap! (map-get? doctors (get doctor consultation)) err-not-found))
    (current-rating (get rating doctor-data))
    (total-consults (get total-consultations doctor-data))
    (new-rating (/ (+ (* current-rating total-consults) rating) (+ total-consults u1)))
  )
    (asserts! (is-eq tx-sender (get patient consultation)) err-unauthorized)
    (asserts! (is-eq (get status consultation) "paid") err-invalid-status)
    (asserts! (and (>= rating u1) (<= rating u100)) err-invalid-amount)
    (ok (map-set doctors (get doctor consultation) (merge doctor-data {rating: new-rating})))
  )
)

;; Admin Functions
(define-public (set-platform-fee (new-fee uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (and (>= new-fee u1) (<= new-fee u20)) err-invalid-amount)
    (ok (var-set platform-fee-percentage new-fee))
  )
)

(define-public (set-min-fee (new-min uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (and (> new-min u0) (<= new-min (var-get max-consultation-fee))) err-invalid-amount)
    (ok (var-set min-consultation-fee new-min))
  )
)

(define-public (set-max-fee (new-max uint))
  (begin
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    (asserts! (and (>= new-max (var-get min-consultation-fee)) (> new-max u0)) err-invalid-amount)
    (ok (var-set max-consultation-fee new-max))
  )
)

;; Read-Only Functions
(define-read-only (get-doctor (doctor principal))
  (ok (map-get? doctors doctor))
)

(define-read-only (get-patient (patient principal))
  (ok (map-get? patients patient))
)

(define-read-only (get-consultation (consultation-id uint))
  (ok (map-get? consultations consultation-id))
)

(define-read-only (get-patient-history (patient principal))
  (ok (map-get? patient-consultations patient))
)

(define-read-only (get-doctor-history (doctor principal))
  (ok (map-get? doctor-consultations doctor))
)

(define-read-only (get-platform-fee-percentage)
  (ok (var-get platform-fee-percentage))
)

(define-read-only (get-consultation-count)
  (ok (var-get consultation-counter))
)

(define-read-only (get-escrow-balance (consultation-id uint))
  (ok (map-get? escrow consultation-id))
)

(define-read-only (get-min-consultation-fee)
  (ok (var-get min-consultation-fee))
)

(define-read-only (get-max-consultation-fee)
  (ok (var-get max-consultation-fee))
)