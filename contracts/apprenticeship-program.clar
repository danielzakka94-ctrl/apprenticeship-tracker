;; Apprenticeship Program Contract
;; Blockchain-tracked vocational training certification system

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-unauthorized (err u101))
(define-constant err-already-exists (err u102))
(define-constant err-not-found (err u103))
(define-constant err-invalid-hours (err u104))
(define-constant err-insufficient-hours (err u105))
(define-constant err-insufficient-skills (err u106))
(define-constant err-already-certified (err u107))
(define-constant err-not-completed (err u108))
(define-constant err-invalid-skill (err u109))
(define-constant err-program-inactive (err u110))

;; Data Variables
(define-data-var minimum-training-hours uint u1000)
(define-data-var minimum-skills-required uint u5)
(define-data-var apprentice-counter uint u0)
(define-data-var training-log-counter uint u0)
(define-data-var skill-cert-counter uint u0)
(define-data-var certificate-counter uint u0)

;; Data Maps
(define-map program-administrators principal bool)

(define-map apprentices
  principal
  {
    apprentice-id: uint,
    full-name: (string-ascii 100),
    program-name: (string-ascii 100),
    enrollment-date: uint,
    total-hours: uint,
    total-skills-certified: uint,
    is-active: bool,
    is-completed: bool,
    completion-date: (optional uint)
  }
)

(define-map training-sessions
  uint
  {
    apprentice: principal,
    session-date: uint,
    hours-logged: uint,
    skill-category: (string-ascii 50),
    description: (string-ascii 200),
    supervisor: principal,
    verified: bool
  }
)

(define-map apprentice-training-logs
  principal
  (list 500 uint)
)

(define-map skill-certifications
  uint
  {
    apprentice: principal,
    skill-name: (string-ascii 100),
    certification-date: uint,
    certifying-authority: principal,
    assessment-score: uint,
    notes: (string-ascii 200)
  }
)

(define-map apprentice-skills
  principal
  (list 100 uint)
)

(define-map completion-certificates
  uint
  {
    apprentice: principal,
    certificate-date: uint,
    total-training-hours: uint,
    total-skills-certified: uint,
    final-assessment-score: uint,
    issued-by: principal,
    credential-hash: (buff 32)
  }
)

(define-map apprentice-certificate
  principal
  uint
)

;; Authorization Functions
(define-private (is-contract-owner)
  (is-eq tx-sender contract-owner)
)

(define-private (is-administrator)
  (or 
    (is-contract-owner)
    (default-to false (map-get? program-administrators tx-sender))
  )
)

(define-private (is-apprentice-registered (apprentice principal))
  (is-some (map-get? apprentices apprentice))
)

;; Administrative Functions
(define-public (add-program-administrator (admin principal))
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (ok (map-set program-administrators admin true))
  )
)

(define-public (remove-program-administrator (admin principal))
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (ok (map-delete program-administrators admin))
  )
)

(define-public (update-minimum-hours (new-minimum uint))
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (ok (var-set minimum-training-hours new-minimum))
  )
)

(define-public (update-minimum-skills (new-minimum uint))
  (begin
    (asserts! (is-contract-owner) err-owner-only)
    (ok (var-set minimum-skills-required new-minimum))
  )
)

;; Apprentice Registration
(define-public (register-apprentice (full-name (string-ascii 100)) (program-name (string-ascii 100)))
  (let
    (
      (apprentice tx-sender)
      (new-id (+ (var-get apprentice-counter) u1))
    )
    (asserts! (not (is-apprentice-registered apprentice)) err-already-exists)
    (map-set apprentices apprentice {
      apprentice-id: new-id,
      full-name: full-name,
      program-name: program-name,
      enrollment-date: stacks-block-height,
      total-hours: u0,
      total-skills-certified: u0,
      is-active: true,
      is-completed: false,
      completion-date: none
    })
    (var-set apprentice-counter new-id)
    (ok new-id)
  )
)

;; Training Hour Logging
(define-public (log-training-hours 
  (apprentice principal)
  (hours uint)
  (skill-category (string-ascii 50))
  (description (string-ascii 200))
)
  (let
    (
      (session-id (+ (var-get training-log-counter) u1))
      (apprentice-data (unwrap! (map-get? apprentices apprentice) err-not-found))
      (current-logs (default-to (list) (map-get? apprentice-training-logs apprentice)))
    )
    (asserts! (is-administrator) err-unauthorized)
    (asserts! (> hours u0) err-invalid-hours)
    (asserts! (get is-active apprentice-data) err-program-inactive)
    
    (map-set training-sessions session-id {
      apprentice: apprentice,
      session-date: stacks-block-height,
      hours-logged: hours,
      skill-category: skill-category,
      description: description,
      supervisor: tx-sender,
      verified: true
    })
    
    (map-set apprentice-training-logs apprentice (unwrap-panic (as-max-len? (append current-logs session-id) u500)))
    
    (map-set apprentices apprentice (merge apprentice-data {
      total-hours: (+ (get total-hours apprentice-data) hours)
    }))
    
    (var-set training-log-counter session-id)
    (ok session-id)
  )
)

;; Skill Certification
(define-public (certify-skill
  (apprentice principal)
  (skill-name (string-ascii 100))
  (assessment-score uint)
  (notes (string-ascii 200))
)
  (let
    (
      (cert-id (+ (var-get skill-cert-counter) u1))
      (apprentice-data (unwrap! (map-get? apprentices apprentice) err-not-found))
      (current-skills (default-to (list) (map-get? apprentice-skills apprentice)))
    )
    (asserts! (is-administrator) err-unauthorized)
    (asserts! (get is-active apprentice-data) err-program-inactive)
    (asserts! (<= assessment-score u100) err-invalid-skill)
    
    (map-set skill-certifications cert-id {
      apprentice: apprentice,
      skill-name: skill-name,
      certification-date: stacks-block-height,
      certifying-authority: tx-sender,
      assessment-score: assessment-score,
      notes: notes
    })
    
    (map-set apprentice-skills apprentice (unwrap-panic (as-max-len? (append current-skills cert-id) u100)))
    
    (map-set apprentices apprentice (merge apprentice-data {
      total-skills-certified: (+ (get total-skills-certified apprentice-data) u1)
    }))
    
    (var-set skill-cert-counter cert-id)
    (ok cert-id)
  )
)

;; Certificate Issuance
(define-public (issue-completion-certificate
  (apprentice principal)
  (final-assessment-score uint)
  (credential-hash (buff 32))
)
  (let
    (
      (cert-id (+ (var-get certificate-counter) u1))
      (apprentice-data (unwrap! (map-get? apprentices apprentice) err-not-found))
      (min-hours (var-get minimum-training-hours))
      (min-skills (var-get minimum-skills-required))
    )
    (asserts! (is-administrator) err-unauthorized)
    (asserts! (get is-active apprentice-data) err-program-inactive)
    (asserts! (not (get is-completed apprentice-data)) err-already-certified)
    (asserts! (>= (get total-hours apprentice-data) min-hours) err-insufficient-hours)
    (asserts! (>= (get total-skills-certified apprentice-data) min-skills) err-insufficient-skills)
    
    (map-set completion-certificates cert-id {
      apprentice: apprentice,
      certificate-date: stacks-block-height,
      total-training-hours: (get total-hours apprentice-data),
      total-skills-certified: (get total-skills-certified apprentice-data),
      final-assessment-score: final-assessment-score,
      issued-by: tx-sender,
      credential-hash: credential-hash
    })
    
    (map-set apprentice-certificate apprentice cert-id)
    
    (map-set apprentices apprentice (merge apprentice-data {
      is-completed: true,
      completion-date: (some stacks-block-height)
    }))
    
    (var-set certificate-counter cert-id)
    (ok cert-id)
  )
)

;; Read-Only Functions
(define-read-only (get-apprentice-profile (apprentice principal))
  (ok (unwrap! (map-get? apprentices apprentice) err-not-found))
)

(define-read-only (get-training-session (session-id uint))
  (ok (unwrap! (map-get? training-sessions session-id) err-not-found))
)

(define-read-only (get-skill-certification (cert-id uint))
  (ok (unwrap! (map-get? skill-certifications cert-id) err-not-found))
)

(define-read-only (get-completion-certificate (cert-id uint))
  (ok (unwrap! (map-get? completion-certificates cert-id) err-not-found))
)

(define-read-only (get-apprentice-training-logs (apprentice principal))
  (ok (default-to (list) (map-get? apprentice-training-logs apprentice)))
)

(define-read-only (get-apprentice-skills (apprentice principal))
  (ok (default-to (list) (map-get? apprentice-skills apprentice)))
)

(define-read-only (get-apprentice-certificate-id (apprentice principal))
  (ok (map-get? apprentice-certificate apprentice))
)

(define-read-only (check-completion-eligibility (apprentice principal))
  (let
    (
      (apprentice-data (unwrap! (map-get? apprentices apprentice) err-not-found))
      (min-hours (var-get minimum-training-hours))
      (min-skills (var-get minimum-skills-required))
    )
    (ok {
      meets-hour-requirement: (>= (get total-hours apprentice-data) min-hours),
      meets-skill-requirement: (>= (get total-skills-certified apprentice-data) min-skills),
      is-eligible: (and 
        (>= (get total-hours apprentice-data) min-hours)
        (>= (get total-skills-certified apprentice-data) min-skills)
      ),
      current-hours: (get total-hours apprentice-data),
      current-skills: (get total-skills-certified apprentice-data),
      required-hours: min-hours,
      required-skills: min-skills
    })
  )
)

(define-read-only (is-program-administrator (address principal))
  (or 
    (is-eq address contract-owner)
    (default-to false (map-get? program-administrators address))
  )
)

(define-read-only (get-program-requirements)
  (ok {
    minimum-hours: (var-get minimum-training-hours),
    minimum-skills: (var-get minimum-skills-required),
    total-apprentices: (var-get apprentice-counter),
    total-training-sessions: (var-get training-log-counter),
    total-skill-certifications: (var-get skill-cert-counter),
    total-certificates-issued: (var-get certificate-counter)
  })
)

;; Initialize contract owner as first administrator
(map-set program-administrators contract-owner true)

;; title: apprenticeship-program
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

