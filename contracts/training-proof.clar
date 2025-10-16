;; AINet Training Proof
;; Smart contract for managing AI model training proofs and validation
;; Provides cryptographic evidence of legitimate training sessions

;; =============================================================================
;; CONSTANTS
;; =============================================================================

(define-constant ERR_NOT_FOUND (err u404))
(define-constant ERR_UNAUTHORIZED (err u401))
(define-constant ERR_INVALID_INPUT (err u400))
(define-constant ERR_PROOF_EXISTS (err u409))
(define-constant ERR_INSUFFICIENT_FUNDS (err u402))
(define-constant ERR_INVALID_PROOF (err u403))
(define-constant CONTRACT_OWNER tx-sender)
(define-constant MIN_COMPUTE_COST u100)
(define-constant MAX_COMPUTE_COST u10000000)
(define-constant PROOF_VALIDATION_FEE u500000) ;; 0.5 STX in microSTX

;; Training status constants
(define-constant STATUS_PENDING "PENDING")
(define-constant STATUS_VALIDATED "VALIDATED")
(define-constant STATUS_REJECTED "REJECTED")
(define-constant STATUS_EXPIRED "EXPIRED")

;; =============================================================================
;; DATA STRUCTURES
;; =============================================================================

;; Training proof data structure
(define-map training-proofs
  { proof-id: uint }
  {
    model-id: uint,
    trainer: principal,
    submitter: principal,
    training-parameters-hash: (string-ascii 256),
    compute-resources-used: uint,
    training-start-time: uint,
    training-end-time: uint,
    proof-hash: (string-ascii 256),
    validation-status: (string-ascii 16),
    validator: (optional principal),
    submission-timestamp: uint,
    validation-timestamp: (optional uint),
    training-cost: uint,
    computational-proof: (string-ascii 512),
    dataset-hash: (optional (string-ascii 256)),
    training-accuracy: (optional uint),
    energy-consumption: (optional uint)
  }
)

;; Training session metrics
(define-map training-metrics
  { proof-id: uint }
  {
    batch-size: uint,
    learning-rate: uint,
    epochs-completed: uint,
    loss-function: (string-ascii 64),
    optimizer: (string-ascii 64),
    hardware-specs: (string-ascii 256),
    memory-usage: uint,
    processing-time: uint,
    convergence-rate: (optional uint)
  }
)

;; Training validation records
(define-map proof-validations
  { proof-id: uint, validator: principal }
  {
    validation-result: bool,
    validation-score: uint,
    validation-timestamp: uint,
    validator-notes: (string-ascii 512),
    computational-verification: bool,
    dataset-verification: bool,
    parameters-verification: bool
  }
)

;; Resource allocation tracking
(define-map resource-allocations
  { allocation-id: uint }
  {
    model-id: uint,
    trainer: principal,
    allocated-compute: uint,
    allocated-memory: uint,
    allocation-start: uint,
    allocation-end: uint,
    cost-per-hour: uint,
    total-cost: uint,
    utilization-percentage: uint
  }
)

;; Training lineage and dependencies
(define-map training-lineage
  { proof-id: uint }
  {
    parent-model-id: (optional uint),
    base-training-proof: (optional uint),
    fine-tuning-from: (optional uint),
    transfer-learning-source: (optional uint),
    lineage-depth: uint,
    inherited-rights: bool
  }
)

;; =============================================================================
;; VARIABLES
;; =============================================================================

(define-data-var proof-counter uint u0)
(define-data-var allocation-counter uint u0)
(define-data-var total-validation-fees uint u0)
(define-data-var total-compute-hours uint u0)
(define-data-var contract-paused bool false)
(define-data-var min-validation-score uint u70)

;; =============================================================================
;; PRIVATE FUNCTIONS
;; =============================================================================

(define-private (increment-proof-counter)
  (let ((current-count (var-get proof-counter)))
    (var-set proof-counter (+ current-count u1))
    (+ current-count u1)
  )
)

(define-private (increment-allocation-counter)
  (let ((current-count (var-get allocation-counter)))
    (var-set allocation-counter (+ current-count u1))
    (+ current-count u1)
  )
)

(define-private (is-valid-hash (hash (string-ascii 256)))
  (and
    (> (len hash) u0)
    (<= (len hash) u256)
  )
)

(define-private (calculate-training-cost (compute-resources uint) (duration uint))
  (let ((base-cost (* compute-resources duration)))
    (if (> base-cost MAX_COMPUTE_COST)
      MAX_COMPUTE_COST
      (if (< base-cost MIN_COMPUTE_COST)
        MIN_COMPUTE_COST
        base-cost
      )
    )
  )
)

(define-private (collect-validation-fee)
  (begin
    (try! (stx-transfer? PROOF_VALIDATION_FEE tx-sender CONTRACT_OWNER))
    (var-set total-validation-fees (+ (var-get total-validation-fees) PROOF_VALIDATION_FEE))
    (ok true)
  )
)

(define-private (is-authorized-trainer (model-id uint) (trainer principal))
  ;; This would normally check with the ai-model-registry contract
  ;; For simplicity, we assume all trainers are authorized for now
  true
)

(define-private (validate-computational-proof (proof-hash (string-ascii 256)) (parameters-hash (string-ascii 256)))
  ;; Simplified validation - in reality would involve complex cryptographic verification
  (and
    (is-valid-hash proof-hash)
    (is-valid-hash parameters-hash)
    (not (is-eq proof-hash parameters-hash))
  )
)

;; =============================================================================
;; PUBLIC FUNCTIONS - PROOF SUBMISSION
;; =============================================================================

(define-public (submit-training-proof
  (model-id uint)
  (training-parameters-hash (string-ascii 256))
  (compute-resources-used uint)
  (training-start-time uint)
  (training-end-time uint)
  (proof-hash (string-ascii 256))
  (computational-proof (string-ascii 512))
  (dataset-hash (optional (string-ascii 256)))
)
  (let (
    (new-proof-id (increment-proof-counter))
    (current-time u1)
    (training-duration (- training-end-time training-start-time))
    (calculated-cost (calculate-training-cost compute-resources-used training-duration))
  )
    (asserts! (not (var-get contract-paused)) ERR_UNAUTHORIZED)
    (asserts! (is-authorized-trainer model-id tx-sender) ERR_UNAUTHORIZED)
    (asserts! (is-valid-hash training-parameters-hash) ERR_INVALID_INPUT)
    (asserts! (is-valid-hash proof-hash) ERR_INVALID_INPUT)
    (asserts! (< training-start-time training-end-time) ERR_INVALID_INPUT)
    (asserts! (validate-computational-proof proof-hash training-parameters-hash) ERR_INVALID_PROOF)
    
    ;; Collect validation fee
    (try! (collect-validation-fee))
    
    ;; Create training proof record
    (map-set training-proofs
      { proof-id: new-proof-id }
      {
        model-id: model-id,
        trainer: tx-sender,
        submitter: tx-sender,
        training-parameters-hash: training-parameters-hash,
        compute-resources-used: compute-resources-used,
        training-start-time: training-start-time,
        training-end-time: training-end-time,
        proof-hash: proof-hash,
        validation-status: STATUS_PENDING,
        validator: none,
        submission-timestamp: current-time,
        validation-timestamp: none,
        training-cost: calculated-cost,
        computational-proof: computational-proof,
        dataset-hash: dataset-hash,
        training-accuracy: none,
        energy-consumption: none
      }
    )
    
    ;; Update total compute hours
    (var-set total-compute-hours (+ (var-get total-compute-hours) training-duration))
    
    (ok new-proof-id)
  )
)

(define-public (submit-training-metrics
  (proof-id uint)
  (batch-size uint)
  (learning-rate uint)
  (epochs-completed uint)
  (loss-function (string-ascii 64))
  (optimizer (string-ascii 64))
  (hardware-specs (string-ascii 256))
  (memory-usage uint)
  (processing-time uint)
)
  (let (
    (proof (unwrap! (map-get? training-proofs { proof-id: proof-id }) ERR_NOT_FOUND))
  )
    (asserts! (is-eq (get trainer proof) tx-sender) ERR_UNAUTHORIZED)
    (asserts! (> batch-size u0) ERR_INVALID_INPUT)
    (asserts! (> epochs-completed u0) ERR_INVALID_INPUT)
    
    (map-set training-metrics
      { proof-id: proof-id }
      {
        batch-size: batch-size,
        learning-rate: learning-rate,
        epochs-completed: epochs-completed,
        loss-function: loss-function,
        optimizer: optimizer,
        hardware-specs: hardware-specs,
        memory-usage: memory-usage,
        processing-time: processing-time,
        convergence-rate: none
      }
    )
    (ok true)
  )
)

;; =============================================================================
;; PUBLIC FUNCTIONS - PROOF VALIDATION
;; =============================================================================

(define-public (validate-training-proof
  (proof-id uint)
  (validation-result bool)
  (validation-score uint)
  (validator-notes (string-ascii 512))
  (computational-verification bool)
  (dataset-verification bool)
  (parameters-verification bool)
)
  (let (
    (proof (unwrap! (map-get? training-proofs { proof-id: proof-id }) ERR_NOT_FOUND))
    (current-time u1)
  )
    (asserts! (not (is-eq (get trainer proof) tx-sender)) ERR_UNAUTHORIZED)
    (asserts! (<= validation-score u100) ERR_INVALID_INPUT)
    (asserts! (is-eq (get validation-status proof) STATUS_PENDING) ERR_INVALID_INPUT)
    
    ;; Record validation
    (map-set proof-validations
      { proof-id: proof-id, validator: tx-sender }
      {
        validation-result: validation-result,
        validation-score: validation-score,
        validation-timestamp: current-time,
        validator-notes: validator-notes,
        computational-verification: computational-verification,
        dataset-verification: dataset-verification,
        parameters-verification: parameters-verification
      }
    )
    
    ;; Update proof status
    (let (
      (new-status (if (and validation-result (>= validation-score (var-get min-validation-score)))
                    STATUS_VALIDATED
                    STATUS_REJECTED))
    )
      (map-set training-proofs
        { proof-id: proof-id }
        (merge proof {
          validation-status: new-status,
          validator: (some tx-sender),
          validation-timestamp: (some current-time)
        })
      )
    )
    
    (ok validation-result)
  )
)

;; =============================================================================
;; PUBLIC FUNCTIONS - RESOURCE MANAGEMENT
;; =============================================================================

(define-public (allocate-compute-resources
  (model-id uint)
  (allocated-compute uint)
  (allocated-memory uint)
  (allocation-duration uint)
  (cost-per-hour uint)
)
  (let (
    (new-allocation-id (increment-allocation-counter))
    (current-time u1)
    (allocation-end (+ current-time allocation-duration))
    (total-cost (* cost-per-hour allocation-duration))
  )
    (asserts! (is-authorized-trainer model-id tx-sender) ERR_UNAUTHORIZED)
    (asserts! (> allocated-compute u0) ERR_INVALID_INPUT)
    (asserts! (> allocation-duration u0) ERR_INVALID_INPUT)
    
    ;; Collect resource allocation fee
    (try! (stx-transfer? total-cost tx-sender CONTRACT_OWNER))
    
    (map-set resource-allocations
      { allocation-id: new-allocation-id }
      {
        model-id: model-id,
        trainer: tx-sender,
        allocated-compute: allocated-compute,
        allocated-memory: allocated-memory,
        allocation-start: current-time,
        allocation-end: allocation-end,
        cost-per-hour: cost-per-hour,
        total-cost: total-cost,
        utilization-percentage: u0
      }
    )
    
    (ok new-allocation-id)
  )
)

;; =============================================================================
;; PUBLIC FUNCTIONS - LINEAGE TRACKING
;; =============================================================================

(define-public (establish-training-lineage
  (proof-id uint)
  (parent-model-id (optional uint))
  (base-training-proof (optional uint))
  (fine-tuning-from (optional uint))
  (transfer-learning-source (optional uint))
)
  (let (
    (proof (unwrap! (map-get? training-proofs { proof-id: proof-id }) ERR_NOT_FOUND))
  )
    (asserts! (is-eq (get trainer proof) tx-sender) ERR_UNAUTHORIZED)
    
    (map-set training-lineage
      { proof-id: proof-id }
      {
        parent-model-id: parent-model-id,
        base-training-proof: base-training-proof,
        fine-tuning-from: fine-tuning-from,
        transfer-learning-source: transfer-learning-source,
        lineage-depth: (if (is-some parent-model-id) u1 u0),
        inherited-rights: (is-some base-training-proof)
      }
    )
    (ok true)
  )
)

;; =============================================================================
;; READ-ONLY FUNCTIONS
;; =============================================================================

(define-read-only (get-training-proof (proof-id uint))
  (map-get? training-proofs { proof-id: proof-id })
)

(define-read-only (get-training-metrics (proof-id uint))
  (map-get? training-metrics { proof-id: proof-id })
)

(define-read-only (get-validation-info (proof-id uint) (validator principal))
  (map-get? proof-validations { proof-id: proof-id, validator: validator })
)

(define-read-only (get-resource-allocation (allocation-id uint))
  (map-get? resource-allocations { allocation-id: allocation-id })
)

(define-read-only (get-training-lineage (proof-id uint))
  (map-get? training-lineage { proof-id: proof-id })
)

(define-read-only (is-proof-validated (proof-id uint))
  (match (map-get? training-proofs { proof-id: proof-id })
    proof (is-eq (get validation-status proof) STATUS_VALIDATED)
    false
  )
)

(define-read-only (get-total-proofs)
  (var-get proof-counter)
)

(define-read-only (get-total-compute-hours)
  (var-get total-compute-hours)
)

(define-read-only (get-total-validation-fees)
  (var-get total-validation-fees)
)

(define-read-only (get-min-validation-score)
  (var-get min-validation-score)
)

;; =============================================================================
;; ADMIN FUNCTIONS
;; =============================================================================

(define-public (set-min-validation-score (new-score uint))
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (<= new-score u100) ERR_INVALID_INPUT)
    (var-set min-validation-score new-score)
    (ok true)
  )
)

(define-public (pause-contract)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (var-set contract-paused true)
    (ok true)
  )
)

(define-public (unpause-contract)
  (begin
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (var-set contract-paused false)
    (ok true)
  )
)

