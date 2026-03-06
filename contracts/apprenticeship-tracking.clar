;; Apprenticeship Tracking Smart Contract
;; A blockchain-based system for recording and verifying vocational student progress and certifications

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-not-authorized (err u100))
(define-constant err-program-not-found (err u101))
(define-constant err-student-not-found (err u102))
(define-constant err-already-enrolled (err u103))
(define-constant err-not-enrolled (err u104))
(define-constant err-invalid-program-status (err u105))
(define-constant err-certificate-exists (err u106))
(define-constant err-invalid-input (err u107))
(define-constant err-progress-not-found (err u108))
(define-constant err-program-inactive (err u109))
(define-constant err-insufficient-progress (err u110))
(define-constant err-not-found (err u111))

;; Program status constants
(define-constant status-active u1)
(define-constant status-inactive u2)
(define-constant status-completed u3)
(define-constant status-suspended u4)

;; Data Variables
(define-data-var program-counter uint u0)
(define-data-var enrollment-counter uint u0)
(define-data-var progress-counter uint u0)
(define-data-var certificate-counter uint u0)

;; Data Maps

;; Program registry: stores apprenticeship program details
(define-map programs
  { program-id: uint }
  {
    coordinator: principal,
    program-name: (string-ascii 100),
    description: (string-ascii 500),
    duration-weeks: uint,
    required-hours: uint,
    skill-category: (string-ascii 50),
    status: uint,
    created-at: uint,
    updated-at: uint,
    total-enrolled: uint
  }
)

;; Student enrollment records
(define-map enrollments
  { program-id: uint, student: principal }
  {
    enrollment-id: uint,
    enrolled-at: uint,
    completion-percentage: uint,
    total-hours-logged: uint,
    status: uint,
    coordinator-notes: (string-ascii 200)
  }
)

;; Progress milestone logs
(define-map progress-logs
  { progress-id: uint }
  {
    program-id: uint,
    student: principal,
    milestone-title: (string-ascii 100),
    milestone-description: (string-ascii 300),
    hours-credited: uint,
    logged-by: principal,
    logged-at: uint,
    verified: bool
  }
)

;; Certificate issuance records
(define-map certificates
  { certificate-id: uint }
  {
    program-id: uint,
    student: principal,
    certificate-type: (string-ascii 50),
    issued-by: principal,
    issued-at: uint,
    completion-score: uint,
    verification-hash: (string-ascii 64),
    valid: bool
  }
)

;; Student progress mapping for quick lookups
(define-map student-progress-list
  { student: principal, program-id: uint }
  { progress-ids: (list 50 uint) }
)

;; Certificate lookup by student and program
(define-map student-certificates
  { student: principal, program-id: uint }
  { certificate-id: uint }
)

;; Program coordinators registry
(define-map authorized-coordinators
  { coordinator: principal }
  { active: bool, programs-managed: uint }
)

;; Read-only functions

;; Get program information
(define-read-only (get-program-info (program-id uint))
  (map-get? programs { program-id: program-id })
)

;; Get student enrollment details
(define-read-only (get-student-enrollment (program-id uint) (student principal))
  (map-get? enrollments { program-id: program-id, student: student })
)

;; Get progress log entry
(define-read-only (get-progress-log (progress-id uint))
  (map-get? progress-logs { progress-id: progress-id })
)

;; Get certificate details
(define-read-only (get-certificate (certificate-id uint))
  (map-get? certificates { certificate-id: certificate-id })
)

;; Verify if student has certificate for program
(define-read-only (verify-certificate (student principal) (program-id uint))
  (match (map-get? student-certificates { student: student, program-id: program-id })
    cert-entry (ok (get certificate-id cert-entry))
    (err err-not-found)
  )
)

;; Get student's progress log IDs
(define-read-only (get-student-progress-ids (student principal) (program-id uint))
  (default-to 
    { progress-ids: (list) }
    (map-get? student-progress-list { student: student, program-id: program-id })
  )
)

;; Check if coordinator is authorized
(define-read-only (is-authorized-coordinator (coordinator principal))
  (match (map-get? authorized-coordinators { coordinator: coordinator })
    entry (get active entry)
    false
  )
)

;; Get total programs count
(define-read-only (get-program-count)
  (ok (var-get program-counter))
)

;; Get total enrollments count
(define-read-only (get-enrollment-count)
  (ok (var-get enrollment-counter))
)

;; Get total certificates issued
(define-read-only (get-certificate-count)
  (ok (var-get certificate-counter))
)

;; Get total progress logs
(define-read-only (get-progress-count)
  (ok (var-get progress-counter))
)

;; Public functions

;; Register a new apprenticeship program
(define-public (register-program 
  (program-name (string-ascii 100))
  (description (string-ascii 500))
  (duration-weeks uint)
  (required-hours uint)
  (skill-category (string-ascii 50))
)
  (let
    (
      (new-program-id (+ (var-get program-counter) u1))
    )
    (asserts! (> duration-weeks u0) err-invalid-input)
    (asserts! (> required-hours u0) err-invalid-input)
    (asserts! (> (len program-name) u0) err-invalid-input)
    
    (map-set programs
      { program-id: new-program-id }
      {
        coordinator: tx-sender,
        program-name: program-name,
        description: description,
        duration-weeks: duration-weeks,
        required-hours: required-hours,
        skill-category: skill-category,
        status: status-active,
        created-at: stacks-block-height,
        updated-at: stacks-block-height,
        total-enrolled: u0
      }
    )
    
    ;; Update coordinator registry
    (match (map-get? authorized-coordinators { coordinator: tx-sender })
      existing-coord
        (map-set authorized-coordinators
          { coordinator: tx-sender }
          { active: true, programs-managed: (+ (get programs-managed existing-coord) u1) }
        )
      (map-set authorized-coordinators
        { coordinator: tx-sender }
        { active: true, programs-managed: u1 }
      )
    )
    
    (var-set program-counter new-program-id)
    (ok new-program-id)
  )
)

;; Enroll a student in a program
(define-public (enroll-student (program-id uint) (student principal) (notes (string-ascii 200)))
  (let
    (
      (program (unwrap! (map-get? programs { program-id: program-id }) err-program-not-found))
      (new-enrollment-id (+ (var-get enrollment-counter) u1))
    )
    ;; Verify coordinator permission
    (asserts! (is-eq tx-sender (get coordinator program)) err-not-authorized)
    
    ;; Verify program is active
    (asserts! (is-eq (get status program) status-active) err-program-inactive)
    
    ;; Check if student already enrolled
    (asserts! (is-none (map-get? enrollments { program-id: program-id, student: student })) err-already-enrolled)
    
    ;; Create enrollment record
    (map-set enrollments
      { program-id: program-id, student: student }
      {
        enrollment-id: new-enrollment-id,
        enrolled-at: stacks-block-height,
        completion-percentage: u0,
        total-hours-logged: u0,
        status: status-active,
        coordinator-notes: notes
      }
    )
    
    ;; Update program enrollment count
    (map-set programs
      { program-id: program-id }
      (merge program { 
        total-enrolled: (+ (get total-enrolled program) u1),
        updated-at: stacks-block-height 
      })
    )
    
    (var-set enrollment-counter new-enrollment-id)
    (ok new-enrollment-id)
  )
)

;; Log progress milestone for a student
(define-public (log-progress
  (program-id uint)
  (student principal)
  (milestone-title (string-ascii 100))
  (milestone-description (string-ascii 300))
  (hours-credited uint)
)
  (let
    (
      (program (unwrap! (map-get? programs { program-id: program-id }) err-program-not-found))
      (enrollment (unwrap! (map-get? enrollments { program-id: program-id, student: student }) err-not-enrolled))
      (new-progress-id (+ (var-get progress-counter) u1))
      (new-total-hours (+ (get total-hours-logged enrollment) hours-credited))
      (new-completion-pct (/ (* new-total-hours u100) (get required-hours program)))
      (current-progress-list (get progress-ids (default-to { progress-ids: (list) } 
        (map-get? student-progress-list { student: student, program-id: program-id }))))
    )
    ;; Verify coordinator permission
    (asserts! (is-eq tx-sender (get coordinator program)) err-not-authorized)
    
    ;; Verify enrollment is active
    (asserts! (is-eq (get status enrollment) status-active) err-not-enrolled)
    
    ;; Create progress log entry
    (map-set progress-logs
      { progress-id: new-progress-id }
      {
        program-id: program-id,
        student: student,
        milestone-title: milestone-title,
        milestone-description: milestone-description,
        hours-credited: hours-credited,
        logged-by: tx-sender,
        logged-at: stacks-block-height,
        verified: true
      }
    )
    
    ;; Update enrollment record with new hours and percentage
    (map-set enrollments
      { program-id: program-id, student: student }
      (merge enrollment {
        total-hours-logged: new-total-hours,
        completion-percentage: (if (> new-completion-pct u100) u100 new-completion-pct)
      })
    )
    
    ;; Update student progress list
    (map-set student-progress-list
      { student: student, program-id: program-id }
      { progress-ids: (unwrap! (as-max-len? (append current-progress-list new-progress-id) u50) err-invalid-input) }
    )
    
    (var-set progress-counter new-progress-id)
    (ok new-progress-id)
  )
)

;; Issue certificate upon program completion
(define-public (issue-certificate
  (program-id uint)
  (student principal)
  (certificate-type (string-ascii 50))
  (completion-score uint)
  (verification-hash (string-ascii 64))
)
  (let
    (
      (program (unwrap! (map-get? programs { program-id: program-id }) err-program-not-found))
      (enrollment (unwrap! (map-get? enrollments { program-id: program-id, student: student }) err-not-enrolled))
      (new-certificate-id (+ (var-get certificate-counter) u1))
    )
    ;; Verify coordinator permission
    (asserts! (is-eq tx-sender (get coordinator program)) err-not-authorized)
    
    ;; Verify student has sufficient progress
    (asserts! (>= (get completion-percentage enrollment) u80) err-insufficient-progress)
    
    ;; Check if certificate already exists
    (asserts! (is-none (map-get? student-certificates { student: student, program-id: program-id })) err-certificate-exists)
    
    ;; Create certificate record
    (map-set certificates
      { certificate-id: new-certificate-id }
      {
        program-id: program-id,
        student: student,
        certificate-type: certificate-type,
        issued-by: tx-sender,
        issued-at: stacks-block-height,
        completion-score: completion-score,
        verification-hash: verification-hash,
        valid: true
      }
    )
    
    ;; Map certificate to student and program
    (map-set student-certificates
      { student: student, program-id: program-id }
      { certificate-id: new-certificate-id }
    )
    
    ;; Update enrollment status to completed
    (map-set enrollments
      { program-id: program-id, student: student }
      (merge enrollment { status: status-completed })
    )
    
    (var-set certificate-counter new-certificate-id)
    (ok new-certificate-id)
  )
)

;; Update program status
(define-public (update-program-status (program-id uint) (new-status uint))
  (let
    (
      (program (unwrap! (map-get? programs { program-id: program-id }) err-program-not-found))
    )
    ;; Verify coordinator permission
    (asserts! (is-eq tx-sender (get coordinator program)) err-not-authorized)
    
    ;; Validate status value
    (asserts! (or (is-eq new-status status-active)
                  (or (is-eq new-status status-inactive)
                      (or (is-eq new-status status-completed)
                          (is-eq new-status status-suspended)))) err-invalid-program-status)
    
    ;; Update program status
    (map-set programs
      { program-id: program-id }
      (merge program {
        status: new-status,
        updated-at: stacks-block-height
      })
    )
    
    (ok true)
  )
)

;; Update enrollment notes
(define-public (update-enrollment-notes
  (program-id uint)
  (student principal)
  (new-notes (string-ascii 200))
)
  (let
    (
      (program (unwrap! (map-get? programs { program-id: program-id }) err-program-not-found))
      (enrollment (unwrap! (map-get? enrollments { program-id: program-id, student: student }) err-not-enrolled))
    )
    ;; Verify coordinator permission
    (asserts! (is-eq tx-sender (get coordinator program)) err-not-authorized)
    
    ;; Update enrollment notes
    (map-set enrollments
      { program-id: program-id, student: student }
      (merge enrollment { coordinator-notes: new-notes })
    )
    
    (ok true)
  )
)

;; Revoke certificate (in case of fraud or policy violation)
(define-public (revoke-certificate (certificate-id uint))
  (let
    (
      (certificate (unwrap! (map-get? certificates { certificate-id: certificate-id }) err-not-found))
      (program (unwrap! (map-get? programs { program-id: (get program-id certificate) }) err-program-not-found))
    )
    ;; Verify coordinator permission
    (asserts! (is-eq tx-sender (get coordinator program)) err-not-authorized)
    
    ;; Mark certificate as invalid
    (map-set certificates
      { certificate-id: certificate-id }
      (merge certificate { valid: false })
    )
    
    (ok true)
  )
)

;; Update program details
(define-public (update-program-details
  (program-id uint)
  (new-description (string-ascii 500))
  (new-duration uint)
  (new-required-hours uint)
)
  (let
    (
      (program (unwrap! (map-get? programs { program-id: program-id }) err-program-not-found))
    )
    ;; Verify coordinator permission
    (asserts! (is-eq tx-sender (get coordinator program)) err-not-authorized)
    
    ;; Validate inputs
    (asserts! (> new-duration u0) err-invalid-input)
    (asserts! (> new-required-hours u0) err-invalid-input)
    
    ;; Update program details
    (map-set programs
      { program-id: program-id }
      (merge program {
        description: new-description,
        duration-weeks: new-duration,
        required-hours: new-required-hours,
        updated-at: stacks-block-height
      })
    )
    
    (ok true)
  )
)

;; title: apprenticeship-tracking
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

