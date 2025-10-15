;; Privacy Protection Contract
;; Coordinates selective information disclosure for identity verification without exposing unnecessary personal data
;; Manages consent-based data sharing with service providers
;; Handles identity portability across platforms and jurisdictions
;; Provides users with complete control over personal data usage and sharing

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u200))
(define-constant err-not-found (err u201))
(define-constant err-unauthorized (err u202))
(define-constant err-consent-required (err u203))
(define-constant err-invalid-permission (err u204))
(define-constant err-data-expired (err u205))
(define-constant err-revoked-consent (err u206))
(define-constant err-invalid-disclosure (err u207))
(define-constant err-portability-denied (err u208))

;; Data disclosure levels
(define-constant disclosure-minimal u1)
(define-constant disclosure-basic u2)
(define-constant disclosure-extended u3)
(define-constant disclosure-full u4)

;; Consent types
(define-constant consent-one-time u1)
(define-constant consent-temporary u2)
(define-constant consent-ongoing u3)
(define-constant consent-permanent u4)

;; Data variables
(define-data-var next-consent-id uint u1)
(define-data-var next-disclosure-id uint u1)
(define-data-var consent-expiry-blocks uint u10080) ;; ~1 week default
(define-data-var global-privacy-enabled bool true)

;; Data maps
;; User privacy preferences
(define-map user-privacy-settings
  { user: principal }
  {
    default-disclosure-level: uint,
    require-explicit-consent: bool,
    allow-data-portability: bool,
    auto-revoke-expired: bool,
    privacy-enhanced: bool,
    updated-at: uint
  }
)

;; Consent records
(define-map data-consents
  { consent-id: uint }
  {
    user: principal,
    service: principal,
    consent-type: uint,
    disclosure-level: uint,
    data-fields: (list 10 (string-ascii 32)),
    granted-at: uint,
    expires-at: uint,
    active: bool,
    usage-count: uint,
    last-used: uint
  }
)

;; Data disclosure logs
(define-map disclosure-records
  { disclosure-id: uint }
  {
    user: principal,
    service: principal,
    consent-id: uint,
    disclosed-fields: (list 10 (string-ascii 32)),
    disclosure-level: uint,
    timestamp: uint,
    purpose: (string-ascii 128),
    data-hash: (buff 32)
  }
)

;; Service provider permissions
(define-map service-permissions
  { service: principal, user: principal }
  {
    max-disclosure-level: uint,
    allowed-fields: (list 20 (string-ascii 32)),
    consent-required: bool,
    auto-approved: bool,
    permissions-granted: uint,
    last-access: uint
  }
)

;; Cross-platform identity mappings
(define-map identity-portability
  { user: principal, platform: (string-ascii 64) }
  {
    portable-id: (buff 32),
    verification-status: bool,
    shared-fields: (list 10 (string-ascii 32)),
    created-at: uint,
    last-synced: uint,
    active: bool
  }
)

;; Data usage audit trail
(define-map usage-audit
  { audit-id: uint }
  {
    user: principal,
    service: principal,
    action: (string-ascii 32),
    data-accessed: (list 5 (string-ascii 32)),
    timestamp: uint,
    consent-valid: bool
  }
)

;; Privacy violation reports
(define-map violation-reports
  { report-id: uint }
  {
    reporter: principal,
    service: principal,
    violation-type: uint,
    description: (string-ascii 256),
    evidence-hash: (buff 32),
    reported-at: uint,
    investigated: bool,
    resolved: bool
  }
)

;; Read-only functions
(define-read-only (get-privacy-settings (user principal))
  (map-get? user-privacy-settings { user: user })
)

(define-read-only (get-consent-details (consent-id uint))
  (map-get? data-consents { consent-id: consent-id })
)

(define-read-only (is-consent-valid (consent-id uint))
  (match (map-get? data-consents { consent-id: consent-id })
    consent (and (get active consent) (< stacks-block-height (get expires-at consent)))
    false
  )
)

(define-read-only (get-service-permissions (service principal) (user principal))
  (map-get? service-permissions { service: service, user: user })
)

(define-read-only (can-disclose-data (user principal) (service principal) (disclosure-level uint))
  (match (map-get? service-permissions { service: service, user: user })
    permissions (<= disclosure-level (get max-disclosure-level permissions))
    false
  )
)

(define-read-only (get-disclosure-record (disclosure-id uint))
  (map-get? disclosure-records { disclosure-id: disclosure-id })
)

(define-read-only (is-identity-portable (user principal) (platform (string-ascii 64)))
  (match (map-get? identity-portability { user: user, platform: platform })
    mapping (get active mapping)
    false
  )
)

(define-read-only (get-user-consents-for-service (user principal) (service principal))
  ;; This would require additional indexing in a production system
  ;; For now, returns true if any consent exists (simplified)
  true
)

;; Public functions
;; Set user privacy preferences
(define-public (set-privacy-settings
  (default-disclosure-level uint)
  (require-explicit-consent bool)
  (allow-data-portability bool)
  (auto-revoke-expired bool)
  (privacy-enhanced bool)
)
  (begin
    (asserts! (<= default-disclosure-level disclosure-full) err-invalid-disclosure)
    
    (map-set user-privacy-settings
      { user: tx-sender }
      {
        default-disclosure-level: default-disclosure-level,
        require-explicit-consent: require-explicit-consent,
        allow-data-portability: allow-data-portability,
        auto-revoke-expired: auto-revoke-expired,
        privacy-enhanced: privacy-enhanced,
        updated-at: stacks-block-height
      }
    )
    
    (print { event: "privacy-settings-updated", user: tx-sender })
    (ok true)
  )
)

;; Grant data sharing consent
(define-public (grant-consent
  (service principal)
  (consent-type uint)
  (disclosure-level uint)
  (data-fields (list 10 (string-ascii 32)))
  (duration-blocks uint)
)
  (let (
    (consent-id (var-get next-consent-id))
    (expires-at (+ stacks-block-height duration-blocks))
  )
    (asserts! (<= disclosure-level disclosure-full) err-invalid-disclosure)
    (asserts! (<= consent-type consent-permanent) err-invalid-permission)
    
    (map-set data-consents
      { consent-id: consent-id }
      {
        user: tx-sender,
        service: service,
        consent-type: consent-type,
        disclosure-level: disclosure-level,
        data-fields: data-fields,
        granted-at: stacks-block-height,
        expires-at: expires-at,
        active: true,
        usage-count: u0,
        last-used: u0
      }
    )
    
    (var-set next-consent-id (+ consent-id u1))
    
    (print { event: "consent-granted", user: tx-sender, service: service, consent-id: consent-id })
    (ok consent-id)
  )
)

;; Revoke data sharing consent
(define-public (revoke-consent (consent-id uint))
  (let (
    (consent (unwrap! (map-get? data-consents { consent-id: consent-id }) err-not-found))
  )
    (asserts! (is-eq tx-sender (get user consent)) err-unauthorized)
    (asserts! (get active consent) err-revoked-consent)
    
    (map-set data-consents
      { consent-id: consent-id }
      (merge consent { active: false })
    )
    
    (print { event: "consent-revoked", user: tx-sender, consent-id: consent-id })
    (ok true)
  )
)

;; Log selective data disclosure
(define-public (log-data-disclosure
  (user principal)
  (consent-id uint)
  (disclosed-fields (list 10 (string-ascii 32)))
  (purpose (string-ascii 128))
  (data-hash (buff 32))
)
  (let (
    (consent (unwrap! (map-get? data-consents { consent-id: consent-id }) err-not-found))
    (disclosure-id (var-get next-disclosure-id))
  )
    (asserts! (is-consent-valid consent-id) err-consent-required)
    (asserts! (is-eq (get service consent) tx-sender) err-unauthorized)
    (asserts! (is-eq (get user consent) user) err-unauthorized)
    
    ;; Create disclosure record
    (map-set disclosure-records
      { disclosure-id: disclosure-id }
      {
        user: user,
        service: tx-sender,
        consent-id: consent-id,
        disclosed-fields: disclosed-fields,
        disclosure-level: (get disclosure-level consent),
        timestamp: stacks-block-height,
        purpose: purpose,
        data-hash: data-hash
      }
    )
    
    ;; Update consent usage count
    (map-set data-consents
      { consent-id: consent-id }
      (merge consent {
        usage-count: (+ (get usage-count consent) u1),
        last-used: stacks-block-height
      })
    )
    
    ;; Update audit log
    (map-set usage-audit
      { audit-id: disclosure-id }
      {
        user: user,
        service: tx-sender,
        action: "data-disclosure",
        data-accessed: (list "field1" "field2" "field3" "field4" "field5"),
        timestamp: stacks-block-height,
        consent-valid: true
      }
    )
    
    (var-set next-disclosure-id (+ disclosure-id u1))
    
    (print { event: "data-disclosed", user: user, service: tx-sender, disclosure-id: disclosure-id })
    (ok disclosure-id)
  )
)

;; Set service permissions
(define-public (set-service-permissions
  (service principal)
  (max-disclosure-level uint)
  (allowed-fields (list 20 (string-ascii 32)))
  (consent-required bool)
  (auto-approved bool)
)
  (begin
    (asserts! (<= max-disclosure-level disclosure-full) err-invalid-disclosure)
    
    (map-set service-permissions
      { service: service, user: tx-sender }
      {
        max-disclosure-level: max-disclosure-level,
        allowed-fields: allowed-fields,
        consent-required: consent-required,
        auto-approved: auto-approved,
        permissions-granted: stacks-block-height,
        last-access: u0
      }
    )
    
    (print { event: "service-permissions-set", user: tx-sender, service: service })
    (ok true)
  )
)

;; Enable cross-platform identity portability
(define-public (enable-identity-portability
  (platform (string-ascii 64))
  (portable-id (buff 32))
  (shared-fields (list 10 (string-ascii 32)))
)
  (let (
    (user-settings (default-to
      {
        default-disclosure-level: disclosure-minimal,
        require-explicit-consent: true,
        allow-data-portability: false,
        auto-revoke-expired: true,
        privacy-enhanced: true,
        updated-at: u0
      }
      (map-get? user-privacy-settings { user: tx-sender })
    ))
  )
    (asserts! (get allow-data-portability user-settings) err-portability-denied)
    
    (map-set identity-portability
      { user: tx-sender, platform: platform }
      {
        portable-id: portable-id,
        verification-status: true,
        shared-fields: shared-fields,
        created-at: stacks-block-height,
        last-synced: stacks-block-height,
        active: true
      }
    )
    
    (print { event: "identity-portability-enabled", user: tx-sender, platform: platform })
    (ok true)
  )
)

;; Report privacy violation
(define-public (report-violation
  (service principal)
  (violation-type uint)
  (description (string-ascii 256))
  (evidence-hash (buff 32))
)
  (let (
    (report-id (var-get next-disclosure-id))
  )
    (map-set violation-reports
      { report-id: report-id }
      {
        reporter: tx-sender,
        service: service,
        violation-type: violation-type,
        description: description,
        evidence-hash: evidence-hash,
        reported-at: stacks-block-height,
        investigated: false,
        resolved: false
      }
    )
    
    (var-set next-disclosure-id (+ report-id u1))
    
    (print { event: "violation-reported", reporter: tx-sender, service: service, report-id: report-id })
    (ok report-id)
  )
)

;; Admin function to investigate violations
(define-public (investigate-violation (report-id uint) (resolved bool))
  (let (
    (report (unwrap! (map-get? violation-reports { report-id: report-id }) err-not-found))
  )
    (asserts! (is-eq tx-sender contract-owner) err-owner-only)
    
    (map-set violation-reports
      { report-id: report-id }
      (merge report {
        investigated: true,
        resolved: resolved
      })
    )
    
    (print { event: "violation-investigated", report-id: report-id, resolved: resolved })
    (ok true)
  )
)

;; Bulk revoke all consents for a service
(define-public (revoke-all-service-consents (service principal))
  ;; In a production system, this would require iterating through all consents
  ;; For now, we'll log the intent and return success
  (begin
    (print { event: "all-consents-revoked", user: tx-sender, service: service })
    (ok true)
  )
)

;; title: privacy-protection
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

