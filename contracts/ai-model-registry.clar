;; AINet Model Registry
;; Smart contract for managing AI model ownership and training rights
;; Provides secure, immutable records of AI model creation and ownership

;; =============================================================================
;; CONSTANTS
;; =============================================================================

(define-constant ERR_NOT_FOUND (err u404))
(define-constant ERR_UNAUTHORIZED (err u401))
(define-constant ERR_INVALID_INPUT (err u400))
(define-constant ERR_MODEL_EXISTS (err u409))
(define-constant ERR_INSUFFICIENT_FUNDS (err u402))
(define-constant CONTRACT_OWNER tx-sender)
(define-constant REGISTRATION_FEE u1000000) ;; 1 STX in microSTX
(define-constant MAX_STRING_LENGTH u256)

;; =============================================================================
;; DATA STRUCTURES
;; =============================================================================

;; AI Model data structure
(define-map ai-models
  { model-id: uint }
  {
    owner: principal,
    name: (string-ascii 256),
    description: (string-ascii 512),
    version: (string-ascii 64),
    model-hash: (string-ascii 128),
    training-rights-enabled: bool,
    license-type: (string-ascii 64),
    creation-timestamp: uint,
    last-updated: uint,
    training-cost: uint,
    is-public: bool,
    royalty-percentage: uint
  }
)

;; Model ownership history for auditing
(define-map ownership-history
  { model-id: uint, transfer-id: uint }
  {
    previous-owner: principal,
    new-owner: principal,
    transfer-timestamp: uint,
    transfer-reason: (string-ascii 256)
  }
)

;; Authorized trainers for specific models
(define-map training-permissions
  { model-id: uint, trainer: principal }
  {
    granted-by: principal,
    permission-timestamp: uint,
    expires-at: (optional uint),
    permission-level: (string-ascii 32)
  }
)

;; Model licensing and access rights
(define-map model-licenses
  { model-id: uint, licensee: principal }
  {
    license-type: (string-ascii 64),
    granted-timestamp: uint,
    expires-at: (optional uint),
    fee-paid: uint,
    usage-restrictions: (string-ascii 256)
  }
)

;; =============================================================================
;; VARIABLES
;; =============================================================================

(define-data-var model-counter uint u0)
(define-data-var transfer-counter uint u0)
(define-data-var total-registration-fees uint u0)
(define-data-var contract-paused bool false)

;; =============================================================================
;; PRIVATE FUNCTIONS
;; =============================================================================

(define-private (is-valid-string (input (string-ascii 256)))
  (and 
    (> (len input) u0)
    (<= (len input) MAX_STRING_LENGTH)
  )
)

(define-private (increment-model-counter)
  (let ((current-count (var-get model-counter)))
    (var-set model-counter (+ current-count u1))
    (+ current-count u1)
  )
)

(define-private (increment-transfer-counter)
  (let ((current-count (var-get transfer-counter)))
    (var-set transfer-counter (+ current-count u1))
    (+ current-count u1)
  )
)

(define-private (is-model-owner (model-id uint) (user principal))
  (match (map-get? ai-models { model-id: model-id })
    model (is-eq (get owner model) user)
    false
  )
)

(define-private (collect-registration-fee (amount uint))
  (begin
    (try! (stx-transfer? amount tx-sender CONTRACT_OWNER))
    (var-set total-registration-fees (+ (var-get total-registration-fees) amount))
    (ok true)
  )
)

;; =============================================================================
;; PUBLIC FUNCTIONS - MODEL MANAGEMENT
;; =============================================================================

(define-public (register-model 
  (name (string-ascii 256))
  (description (string-ascii 512))
  (version (string-ascii 64))
  (model-hash (string-ascii 128))
  (license-type (string-ascii 64))
  (training-cost uint)
  (is-public bool)
  (royalty-percentage uint)
)
  (let (
    (new-model-id (increment-model-counter))
    (current-time u1)
  )
    (asserts! (not (var-get contract-paused)) ERR_UNAUTHORIZED)
    (asserts! (is-valid-string name) ERR_INVALID_INPUT)
    (asserts! (> (len description) u0) ERR_INVALID_INPUT)
    (asserts! (<= royalty-percentage u100) ERR_INVALID_INPUT)
    
    ;; Collect registration fee
    (try! (collect-registration-fee REGISTRATION_FEE))
    
    ;; Create new model record
    (map-set ai-models
      { model-id: new-model-id }
      {
        owner: tx-sender,
        name: name,
        description: description,
        version: version,
        model-hash: model-hash,
        training-rights-enabled: true,
        license-type: license-type,
        creation-timestamp: current-time,
        last-updated: current-time,
        training-cost: training-cost,
        is-public: is-public,
        royalty-percentage: royalty-percentage
      }
    )
    
    ;; Record initial ownership
    (map-set ownership-history
      { model-id: new-model-id, transfer-id: u0 }
      {
        previous-owner: tx-sender,
        new-owner: tx-sender,
        transfer-timestamp: current-time,
        transfer-reason: "Initial registration"
      }
    )
    
    (ok new-model-id)
  )
)

(define-public (update-model-info
  (model-id uint)
  (description (string-ascii 512))
  (version (string-ascii 64))
  (training-cost uint)
)
  (let (
    (model (unwrap! (map-get? ai-models { model-id: model-id }) ERR_NOT_FOUND))
    (current-time u1)
  )
    (asserts! (is-model-owner model-id tx-sender) ERR_UNAUTHORIZED)
    (asserts! (> (len description) u0) ERR_INVALID_INPUT)
    
    (map-set ai-models
      { model-id: model-id }
      (merge model {
        description: description,
        version: version,
        training-cost: training-cost,
        last-updated: current-time
      })
    )
    (ok true)
  )
)

(define-public (transfer-ownership
  (model-id uint)
  (new-owner principal)
  (transfer-reason (string-ascii 256))
)
  (let (
    (model (unwrap! (map-get? ai-models { model-id: model-id }) ERR_NOT_FOUND))
    (current-time u1)
    (transfer-id (increment-transfer-counter))
  )
    (asserts! (is-model-owner model-id tx-sender) ERR_UNAUTHORIZED)
    (asserts! (not (is-eq tx-sender new-owner)) ERR_INVALID_INPUT)
    
    ;; Update model ownership
    (map-set ai-models
      { model-id: model-id }
      (merge model { owner: new-owner, last-updated: current-time })
    )
    
    ;; Record ownership transfer
    (map-set ownership-history
      { model-id: model-id, transfer-id: transfer-id }
      {
        previous-owner: tx-sender,
        new-owner: new-owner,
        transfer-timestamp: current-time,
        transfer-reason: transfer-reason
      }
    )
    
    (ok transfer-id)
  )
)

;; =============================================================================
;; PUBLIC FUNCTIONS - TRAINING PERMISSIONS
;; =============================================================================

(define-public (grant-training-permission
  (model-id uint)
  (trainer principal)
  (expires-at (optional uint))
  (permission-level (string-ascii 32))
)
  (let (
    (current-time u1)
  )
    (asserts! (is-model-owner model-id tx-sender) ERR_UNAUTHORIZED)
    (asserts! (not (is-eq tx-sender trainer)) ERR_INVALID_INPUT)
    
    (map-set training-permissions
      { model-id: model-id, trainer: trainer }
      {
        granted-by: tx-sender,
        permission-timestamp: current-time,
        expires-at: expires-at,
        permission-level: permission-level
      }
    )
    (ok true)
  )
)

(define-public (revoke-training-permission
  (model-id uint)
  (trainer principal)
)
  (begin
    (asserts! (is-model-owner model-id tx-sender) ERR_UNAUTHORIZED)
    (map-delete training-permissions { model-id: model-id, trainer: trainer })
    (ok true)
  )
)

;; =============================================================================
;; PUBLIC FUNCTIONS - LICENSING
;; =============================================================================

(define-public (grant-license
  (model-id uint)
  (licensee principal)
  (license-type (string-ascii 64))
  (expires-at (optional uint))
  (fee uint)
  (usage-restrictions (string-ascii 256))
)
  (let (
    (current-time u1)
  )
    (asserts! (is-model-owner model-id tx-sender) ERR_UNAUTHORIZED)
    
    ;; Collect license fee if specified
    (if (> fee u0)
      (try! (stx-transfer? fee licensee tx-sender))
      true
    )
    
    (map-set model-licenses
      { model-id: model-id, licensee: licensee }
      {
        license-type: license-type,
        granted-timestamp: current-time,
        expires-at: expires-at,
        fee-paid: fee,
        usage-restrictions: usage-restrictions
      }
    )
    (ok true)
  )
)

;; =============================================================================
;; READ-ONLY FUNCTIONS
;; =============================================================================

(define-read-only (get-model-info (model-id uint))
  (map-get? ai-models { model-id: model-id })
)

(define-read-only (verify-ownership (model-id uint))
  (match (map-get? ai-models { model-id: model-id })
    model (some (get owner model))
    none
  )
)

(define-read-only (has-training-permission (model-id uint) (trainer principal))
  (match (map-get? training-permissions { model-id: model-id, trainer: trainer })
    permission 
      (match (get expires-at permission)
        expiry 
          (let ((current-time u1))
            (< current-time expiry)
          )
        true ;; No expiry means permanent permission
      )
    false
  )
)

(define-read-only (get-ownership-history (model-id uint) (transfer-id uint))
  (map-get? ownership-history { model-id: model-id, transfer-id: transfer-id })
)

(define-read-only (get-license-info (model-id uint) (licensee principal))
  (map-get? model-licenses { model-id: model-id, licensee: licensee })
)

(define-read-only (get-total-models)
  (var-get model-counter)
)

(define-read-only (get-total-fees-collected)
  (var-get total-registration-fees)
)

(define-read-only (is-contract-paused)
  (var-get contract-paused)
)

;; =============================================================================
;; ADMIN FUNCTIONS
;; =============================================================================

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

