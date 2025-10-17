;; Decentralized Mutual Insurance Protocol
;; A community-governed insurance platform enabling peer-to-peer risk pooling with
;; democratic claims processing, multi-policy support, and transparent treasury management

(define-constant ERR-UNAUTHORIZED-ACCESS (err u401))
(define-constant ERR-INVALID-POLICY-STATE (err u402))
(define-constant ERR-INSUFFICIENT-BALANCE (err u403))
(define-constant ERR-POLICY-NOT-FOUND (err u404))
(define-constant ERR-CLAIM-NOT-FOUND (err u405))
(define-constant ERR-RESOURCE-ALREADY-EXISTS (err u406))
(define-constant ERR-INVALID-AMOUNT-PROVIDED (err u407))
(define-constant ERR-POLICY-COVERAGE-EXPIRED (err u408))
(define-constant ERR-CLAIM-ALREADY-FINALIZED (err u409))
(define-constant ERR-VOTING-WINDOW-CLOSED (err u410))
(define-constant ERR-DUPLICATE-VOTE-DETECTED (err u411))
(define-constant ERR-INSUFFICIENT-GOVERNANCE-STAKE (err u412))
(define-constant ERR-INVALID-INPUT-PARAMETERS (err u413))

(define-constant contract-deployer tx-sender)
(define-constant minimum-premium-amount u100000)
(define-constant minimum-coverage-amount u1000000)
(define-constant required-voting-stake-threshold u1000000)
(define-constant governance-voting-duration-blocks u1440)
(define-constant claim-evaluation-duration-blocks u144)

(define-constant policy-status-active u1)
(define-constant policy-status-expired u2)
(define-constant policy-status-claimed u3)
(define-constant policy-status-cancelled u4)

(define-constant claim-status-under-review u1)
(define-constant claim-status-approved u2)
(define-constant claim-status-rejected u3)
(define-constant claim-status-payment-completed u4)

(define-constant governance-proposal-fee-adjustment u1)
(define-constant governance-proposal-parameter-update u2)
(define-constant governance-proposal-treasury-disbursement u3)

(define-data-var policy-identifier-counter uint u1)
(define-data-var claim-identifier-counter uint u1)
(define-data-var proposal-identifier-counter uint u1)
(define-data-var community-treasury-balance uint u0)
(define-data-var total-policies-created uint u0)
(define-data-var currently-active-policies-count uint u0)
(define-data-var platform-fee-basis-points uint u250)

(define-map insurance-policies
  { policy-identifier: uint }
  {
    policy-holder: principal,
    insured-coverage-value: uint,
    premium-payment-amount: uint,
    coverage-initiation-block: uint,
    coverage-termination-block: uint,
    current-policy-status: uint,
    insurance-category: (string-ascii 64),
    additional-policy-metadata: (optional (string-utf8 256))
  })

(define-map insurance-claims
  { claim-identifier: uint }
  {
    associated-policy-identifier: uint,
    claim-submitter: principal,
    claimed-compensation-amount: uint,
    claim-detailed-description: (string-utf8 512),
    submission-block-height: uint,
    current-claim-status: uint,
    affirmative-vote-weight: uint,
    negative-vote-weight: uint,
    supporting-evidence-hash: (optional (buff 32))
  })

(define-map governance-participant-stakes
  { participant-address: principal }
  { 
    staked-token-amount: uint,
    stake-initialization-block: uint,
    accumulated-voting-power: uint
  })

(define-map community-governance-proposals
  { proposal-identifier: uint }
  {
    proposal-creator: principal,
    governance-action-type: uint,
    proposal-title-text: (string-utf8 128),
    proposal-description-text: (string-utf8 512),
    proposed-numerical-value: uint,
    supporting-votes-total: uint,
    opposing-votes-total: uint,
    voting-initiation-block: uint,
    voting-conclusion-block: uint,
    proposal-execution-status: bool
  })

(define-map proposal-voter-records
  { proposal-identifier: uint, voter-address: principal }
  { has-voted: bool, cast-vote-weight: uint })

(define-map claim-voter-records
  { claim-identifier: uint, voter-address: principal }
  { has-voted: bool, cast-vote-weight: uint })

(define-map insurance-category-risk-pools
  { insurance-category: (string-ascii 64) }
  { 
    accumulated-premium-total: uint,
    total-insured-coverage: uint,
    number-of-active-policies: uint
  })

(define-map policyholder-active-policies
  { holder-address: principal, policy-identifier: uint }
  { is-currently-active: bool })

(define-map category-risk-assessment-parameters
  { insurance-category: (string-ascii 64) }
  {
    baseline-rate-basis-points: uint,
    risk-adjustment-multiplier: uint,
    maximum-allowable-coverage: uint
  })

(define-private (is-valid-policy-identifier (policy-id uint))
  (and (> policy-id u0) (< policy-id (var-get policy-identifier-counter))))

(define-private (is-valid-claim-identifier (claim-id uint))
  (and (> claim-id u0) (< claim-id (var-get claim-identifier-counter))))

(define-private (is-valid-proposal-identifier (proposal-id uint))
  (and (> proposal-id u0) (< proposal-id (var-get proposal-identifier-counter))))

(define-private (is-valid-description-length (input-text (string-utf8 512)))
  (and (> (len input-text) u0) (<= (len input-text) u512)))

(define-private (is-valid-title-length (input-text (string-utf8 128)))
  (and (> (len input-text) u0) (<= (len input-text) u128)))

(define-private (is-valid-category-format (category-text (string-ascii 64)))
  (and (> (len category-text) u0) (<= (len category-text) u64)))

(define-private (is-valid-metadata-format (metadata-input (optional (string-utf8 256))))
  (match metadata-input
    provided-metadata (and (> (len provided-metadata) u0) (<= (len provided-metadata) u256))
    true))

(define-private (is-valid-evidence-hash-format (hash-input (optional (buff 32))))
  (match hash-input
    provided-hash (is-eq (len provided-hash) u32)
    true))

(define-private (sanitize-insurance-category (category-input (string-ascii 64)))
  (if (is-valid-category-format category-input)
    category-input
    "default"))

(define-private (sanitize-policy-metadata (metadata-input (optional (string-utf8 256))))
  (if (is-valid-metadata-format metadata-input)
    metadata-input
    none))

(define-private (sanitize-claim-description (description-input (string-utf8 512)))
  (if (is-valid-description-length description-input)
    description-input
    u"Invalid description"))

(define-private (sanitize-evidence-hash (hash-input (optional (buff 32))))
  (if (is-valid-evidence-hash-format hash-input)
    hash-input
    none))

(define-private (sanitize-proposal-title (title-input (string-utf8 128)))
  (if (is-valid-title-length title-input)
    title-input
    u"Invalid title"))

(define-private (compute-risk-adjusted-premium (coverage-value uint) (category (string-ascii 64)) (coverage-duration uint))
  (let (
    (risk-parameters (default-to 
      { baseline-rate-basis-points: u500, risk-adjustment-multiplier: u100, maximum-allowable-coverage: u100000000 }
      (map-get? category-risk-assessment-parameters { insurance-category: category })))
    (initial-premium-calculation (/ (* coverage-value (get baseline-rate-basis-points risk-parameters)) u10000))
    (duration-normalization-factor (/ coverage-duration u1440))
    (risk-modified-premium (/ (* initial-premium-calculation (get risk-adjustment-multiplier risk-parameters)) u100))
  )
    (+ risk-modified-premium (/ (* risk-modified-premium duration-normalization-factor) u10))
  ))

(define-private (validate-policy-creation-parameters (coverage-value uint) (premium-value uint) (duration uint))
  (and 
    (>= coverage-value minimum-coverage-amount)
    (>= premium-value minimum-premium-amount)
    (> duration u0)
    (<= duration u52560)))

(define-private (user-meets-voting-requirements (user-address principal))
  (match (map-get? governance-participant-stakes { participant-address: user-address })
    stake-record (>= (get staked-token-amount stake-record) required-voting-stake-threshold)
    false))

(define-private (adjust-risk-pool-metrics (category (string-ascii 64)) (premium-delta uint) (coverage-delta uint) (should-increase bool))
  (let (
    (existing-pool-data (default-to 
      { accumulated-premium-total: u0, total-insured-coverage: u0, number-of-active-policies: u0 }
      (map-get? insurance-category-risk-pools { insurance-category: category })))
  )
    (map-set insurance-category-risk-pools 
      { insurance-category: category }
      {
        accumulated-premium-total: (if should-increase 
          (+ (get accumulated-premium-total existing-pool-data) premium-delta)
          (if (>= (get accumulated-premium-total existing-pool-data) premium-delta)
            (- (get accumulated-premium-total existing-pool-data) premium-delta)
            u0)),
        total-insured-coverage: (if should-increase 
          (+ (get total-insured-coverage existing-pool-data) coverage-delta)
          (if (>= (get total-insured-coverage existing-pool-data) coverage-delta)
            (- (get total-insured-coverage existing-pool-data) coverage-delta)
            u0)),
        number-of-active-policies: (if should-increase 
          (+ (get number-of-active-policies existing-pool-data) u1)
          (if (> (get number-of-active-policies existing-pool-data) u0)
            (- (get number-of-active-policies existing-pool-data) u1)
            u0))
      })))

(define-public (configure-initial-risk-parameters)
  (begin
    (asserts! (is-eq tx-sender contract-deployer) ERR-UNAUTHORIZED-ACCESS)
    (map-set category-risk-assessment-parameters 
      { insurance-category: "auto" }
      { baseline-rate-basis-points: u300, risk-adjustment-multiplier: u120, maximum-allowable-coverage: u50000000 })
    (map-set category-risk-assessment-parameters 
      { insurance-category: "health" }
      { baseline-rate-basis-points: u400, risk-adjustment-multiplier: u150, maximum-allowable-coverage: u100000000 })
    (map-set category-risk-assessment-parameters 
      { insurance-category: "home" }
      { baseline-rate-basis-points: u250, risk-adjustment-multiplier: u110, maximum-allowable-coverage: u200000000 })
    (map-set category-risk-assessment-parameters 
      { insurance-category: "life" }
      { baseline-rate-basis-points: u200, risk-adjustment-multiplier: u100, maximum-allowable-coverage: u500000000 })
    (ok true)))

(define-public (deposit-governance-stake (stake-amount uint))
  (let (
    (sender-current-balance (stx-get-balance tx-sender))
    (existing-stake-record (default-to 
      { staked-token-amount: u0, stake-initialization-block: u0, accumulated-voting-power: u0 }
      (map-get? governance-participant-stakes { participant-address: tx-sender })))
  )
    (asserts! (>= sender-current-balance stake-amount) ERR-INSUFFICIENT-BALANCE)
    (asserts! (> stake-amount u0) ERR-INVALID-AMOUNT-PROVIDED)
    
    (try! (stx-transfer? stake-amount tx-sender (as-contract tx-sender)))
    
    (map-set governance-participant-stakes 
      { participant-address: tx-sender }
      {
        staked-token-amount: (+ (get staked-token-amount existing-stake-record) stake-amount),
        stake-initialization-block: stacks-block-height,
        accumulated-voting-power: (+ (get accumulated-voting-power existing-stake-record) stake-amount)
      })
    
    (var-set community-treasury-balance (+ (var-get community-treasury-balance) stake-amount))
    (ok stake-amount)))

(define-public (withdraw-governance-stake (withdrawal-amount uint))
  (let (
    (stake-record (unwrap! (map-get? governance-participant-stakes { participant-address: tx-sender }) ERR-UNAUTHORIZED-ACCESS))
    (current-staked-balance (get staked-token-amount stake-record))
    (required-cooldown-period u1440)
  )
    (asserts! (<= withdrawal-amount current-staked-balance) ERR-INSUFFICIENT-BALANCE)
    (asserts! (>= (- stacks-block-height (get stake-initialization-block stake-record)) required-cooldown-period) ERR-INVALID-INPUT-PARAMETERS)
    
    (if (is-eq withdrawal-amount current-staked-balance)
      (map-delete governance-participant-stakes { participant-address: tx-sender })
      (map-set governance-participant-stakes 
        { participant-address: tx-sender }
        {
          staked-token-amount: (- current-staked-balance withdrawal-amount),
          stake-initialization-block: (get stake-initialization-block stake-record),
          accumulated-voting-power: (- (get accumulated-voting-power stake-record) withdrawal-amount)
        }))
    
    (var-set community-treasury-balance (- (var-get community-treasury-balance) withdrawal-amount))
    (try! (as-contract (stx-transfer? withdrawal-amount tx-sender tx-sender)))
    (ok withdrawal-amount)))

(define-public (initiate-insurance-policy 
  (desired-coverage uint) 
  (coverage-duration uint) 
  (category (string-ascii 64))
  (supplemental-metadata (optional (string-utf8 256))))
  (let (
    (new-policy-id (var-get policy-identifier-counter))
    (validated-category (sanitize-insurance-category category))
    (validated-metadata (sanitize-policy-metadata supplemental-metadata))
    (calculated-premium-cost (compute-risk-adjusted-premium desired-coverage validated-category coverage-duration))
    (platform-service-fee (/ (* calculated-premium-cost (var-get platform-fee-basis-points)) u10000))
    (total-payment-required (+ calculated-premium-cost platform-service-fee))
  )
    (asserts! (validate-policy-creation-parameters desired-coverage calculated-premium-cost coverage-duration) ERR-INVALID-INPUT-PARAMETERS)
    (asserts! (is-valid-category-format category) ERR-INVALID-INPUT-PARAMETERS)
    (asserts! (is-valid-metadata-format supplemental-metadata) ERR-INVALID-INPUT-PARAMETERS)
    (asserts! (>= (stx-get-balance tx-sender) total-payment-required) ERR-INSUFFICIENT-BALANCE)
    
    (try! (stx-transfer? total-payment-required tx-sender (as-contract tx-sender)))
    
    (map-set insurance-policies 
      { policy-identifier: new-policy-id }
      {
        policy-holder: tx-sender,
        insured-coverage-value: desired-coverage,
        premium-payment-amount: calculated-premium-cost,
        coverage-initiation-block: stacks-block-height,
        coverage-termination-block: (+ stacks-block-height coverage-duration),
        current-policy-status: policy-status-active,
        insurance-category: validated-category,
        additional-policy-metadata: validated-metadata
      })
    
    (map-set policyholder-active-policies 
      { holder-address: tx-sender, policy-identifier: new-policy-id }
      { is-currently-active: true })
    
    (var-set policy-identifier-counter (+ new-policy-id u1))
    (var-set total-policies-created (+ (var-get total-policies-created) u1))
    (var-set currently-active-policies-count (+ (var-get currently-active-policies-count) u1))
    (var-set community-treasury-balance (+ (var-get community-treasury-balance) total-payment-required))
    
    (adjust-risk-pool-metrics validated-category calculated-premium-cost desired-coverage true)
    
    (ok new-policy-id)))

(define-public (file-insurance-claim 
  (relevant-policy-id uint) 
  (compensation-requested uint) 
  (incident-description (string-utf8 512))
  (supporting-evidence (optional (buff 32))))
  (let (
    (policy-record (unwrap! (map-get? insurance-policies { policy-identifier: relevant-policy-id }) ERR-POLICY-NOT-FOUND))
    (new-claim-id (var-get claim-identifier-counter))
    (validated-description (sanitize-claim-description incident-description))
    (validated-evidence (sanitize-evidence-hash supporting-evidence))
  )
    (asserts! (is-valid-policy-identifier relevant-policy-id) ERR-INVALID-INPUT-PARAMETERS)
    (asserts! (is-valid-description-length incident-description) ERR-INVALID-INPUT-PARAMETERS)
    (asserts! (is-valid-evidence-hash-format supporting-evidence) ERR-INVALID-INPUT-PARAMETERS)
    (asserts! (is-eq (get policy-holder policy-record) tx-sender) ERR-UNAUTHORIZED-ACCESS)
    (asserts! (is-eq (get current-policy-status policy-record) policy-status-active) ERR-INVALID-POLICY-STATE)
    (asserts! (<= stacks-block-height (get coverage-termination-block policy-record)) ERR-POLICY-COVERAGE-EXPIRED)
    (asserts! (<= compensation-requested (get insured-coverage-value policy-record)) ERR-INVALID-AMOUNT-PROVIDED)
    (asserts! (> compensation-requested u0) ERR-INVALID-AMOUNT-PROVIDED)
    
    (map-set insurance-claims 
      { claim-identifier: new-claim-id }
      {
        associated-policy-identifier: relevant-policy-id,
        claim-submitter: tx-sender,
        claimed-compensation-amount: compensation-requested,
        claim-detailed-description: validated-description,
        submission-block-height: stacks-block-height,
        current-claim-status: claim-status-under-review,
        affirmative-vote-weight: u0,
        negative-vote-weight: u0,
        supporting-evidence-hash: validated-evidence
      })
    
    (var-set claim-identifier-counter (+ new-claim-id u1))
    (ok new-claim-id)))

(define-public (cast-claim-verdict (target-claim-id uint) (approve-claim bool))
  (let (
    (claim-record (unwrap! (map-get? insurance-claims { claim-identifier: target-claim-id }) ERR-CLAIM-NOT-FOUND))
    (voter-influence (get accumulated-voting-power 
      (unwrap! (map-get? governance-participant-stakes { participant-address: tx-sender }) ERR-INSUFFICIENT-GOVERNANCE-STAKE)))
    (prior-vote-check (map-get? claim-voter-records { claim-identifier: target-claim-id, voter-address: tx-sender }))
    (updated-affirmative-votes (if approve-claim (+ (get affirmative-vote-weight claim-record) voter-influence) (get affirmative-vote-weight claim-record)))
    (updated-negative-votes (if approve-claim (get negative-vote-weight claim-record) (+ (get negative-vote-weight claim-record) voter-influence)))
  )
    (asserts! (is-valid-claim-identifier target-claim-id) ERR-INVALID-INPUT-PARAMETERS)
    (asserts! (user-meets-voting-requirements tx-sender) ERR-INSUFFICIENT-GOVERNANCE-STAKE)
    (asserts! (is-eq (get current-claim-status claim-record) claim-status-under-review) ERR-CLAIM-ALREADY-FINALIZED)
    (asserts! (<= (- stacks-block-height (get submission-block-height claim-record)) claim-evaluation-duration-blocks) ERR-VOTING-WINDOW-CLOSED)
    (asserts! (is-none prior-vote-check) ERR-DUPLICATE-VOTE-DETECTED)
    
    (map-set claim-voter-records 
      { claim-identifier: target-claim-id, voter-address: tx-sender }
      { has-voted: true, cast-vote-weight: voter-influence })
    
    (map-set insurance-claims 
      { claim-identifier: target-claim-id }
      (merge claim-record { affirmative-vote-weight: updated-affirmative-votes, negative-vote-weight: updated-negative-votes }))
    
    (ok true)))

(define-public (finalize-claim-outcome (target-claim-id uint))
  (let (
    (claim-record (unwrap! (map-get? insurance-claims { claim-identifier: target-claim-id }) ERR-CLAIM-NOT-FOUND))
    (associated-policy (unwrap! (map-get? insurance-policies { policy-identifier: (get associated-policy-identifier claim-record) }) ERR-POLICY-NOT-FOUND))
    (affirmative-vote-total (get affirmative-vote-weight claim-record))
    (negative-vote-total (get negative-vote-weight claim-record))
    (claim-receives-approval (> affirmative-vote-total negative-vote-total))
  )
    (asserts! (is-valid-claim-identifier target-claim-id) ERR-INVALID-INPUT-PARAMETERS)
    (asserts! (is-eq (get current-claim-status claim-record) claim-status-under-review) ERR-CLAIM-ALREADY-FINALIZED)
    (asserts! (> (- stacks-block-height (get submission-block-height claim-record)) claim-evaluation-duration-blocks) ERR-VOTING-WINDOW-CLOSED)
    
    (if claim-receives-approval
      (begin
        (map-set insurance-claims 
          { claim-identifier: target-claim-id }
          (merge claim-record { current-claim-status: claim-status-approved }))
        
        (try! (as-contract (stx-transfer? (get claimed-compensation-amount claim-record) tx-sender (get claim-submitter claim-record))))
        
        (map-set insurance-policies 
          { policy-identifier: (get associated-policy-identifier claim-record) }
          (merge associated-policy { current-policy-status: policy-status-claimed }))
        
        (var-set currently-active-policies-count (- (var-get currently-active-policies-count) u1))
        (var-set community-treasury-balance (- (var-get community-treasury-balance) (get claimed-compensation-amount claim-record)))
        
        (adjust-risk-pool-metrics 
          (get insurance-category associated-policy)
          (get premium-payment-amount associated-policy)
          (get insured-coverage-value associated-policy)
          false)
        
        (map-set insurance-claims { claim-identifier: target-claim-id } (merge claim-record { current-claim-status: claim-status-payment-completed }))
        (ok true))
      (begin
        (map-set insurance-claims 
          { claim-identifier: target-claim-id }
          (merge claim-record { current-claim-status: claim-status-rejected }))
        (ok false)))))

(define-public (submit-governance-proposal 
  (action-type uint)
  (proposal-title (string-utf8 128))
  (proposal-details (string-utf8 512))
  (numerical-parameter uint))
  (let (
    (new-proposal-id (var-get proposal-identifier-counter))
    (validated-title (sanitize-proposal-title proposal-title))
    (validated-details (sanitize-claim-description proposal-details))
  )
    (asserts! (user-meets-voting-requirements tx-sender) ERR-INSUFFICIENT-GOVERNANCE-STAKE)
    (asserts! (<= action-type governance-proposal-treasury-disbursement) ERR-INVALID-INPUT-PARAMETERS)
    (asserts! (is-valid-title-length proposal-title) ERR-INVALID-INPUT-PARAMETERS)
    (asserts! (is-valid-description-length proposal-details) ERR-INVALID-INPUT-PARAMETERS)
    (asserts! (> numerical-parameter u0) ERR-INVALID-INPUT-PARAMETERS)
    
    (map-set community-governance-proposals 
      { proposal-identifier: new-proposal-id }
      {
        proposal-creator: tx-sender,
        governance-action-type: action-type,
        proposal-title-text: validated-title,
        proposal-description-text: validated-details,
        proposed-numerical-value: numerical-parameter,
        supporting-votes-total: u0,
        opposing-votes-total: u0,
        voting-initiation-block: stacks-block-height,
        voting-conclusion-block: (+ stacks-block-height governance-voting-duration-blocks),
        proposal-execution-status: false
      })
    
    (var-set proposal-identifier-counter (+ new-proposal-id u1))
    (ok new-proposal-id)))

(define-public (cast-proposal-vote (target-proposal-id uint) (support-proposal bool))
  (let (
    (proposal-record (unwrap! (map-get? community-governance-proposals { proposal-identifier: target-proposal-id }) ERR-INVALID-INPUT-PARAMETERS))
    (voter-influence (get accumulated-voting-power 
      (unwrap! (map-get? governance-participant-stakes { participant-address: tx-sender }) ERR-INSUFFICIENT-GOVERNANCE-STAKE)))
    (prior-vote-check (map-get? proposal-voter-records { proposal-identifier: target-proposal-id, voter-address: tx-sender }))
    (updated-supporting-votes (if support-proposal (+ (get supporting-votes-total proposal-record) voter-influence) (get supporting-votes-total proposal-record)))
    (updated-opposing-votes (if support-proposal (get opposing-votes-total proposal-record) (+ (get opposing-votes-total proposal-record) voter-influence)))
  )
    (asserts! (is-valid-proposal-identifier target-proposal-id) ERR-INVALID-INPUT-PARAMETERS)
    (asserts! (user-meets-voting-requirements tx-sender) ERR-INSUFFICIENT-GOVERNANCE-STAKE)
    (asserts! (<= stacks-block-height (get voting-conclusion-block proposal-record)) ERR-VOTING-WINDOW-CLOSED)
    (asserts! (is-none prior-vote-check) ERR-DUPLICATE-VOTE-DETECTED)
    
    (map-set proposal-voter-records 
      { proposal-identifier: target-proposal-id, voter-address: tx-sender }
      { has-voted: true, cast-vote-weight: voter-influence })
    
    (map-set community-governance-proposals 
      { proposal-identifier: target-proposal-id }
      (merge proposal-record { supporting-votes-total: updated-supporting-votes, opposing-votes-total: updated-opposing-votes }))
    
    (ok true)))

(define-public (execute-approved-proposal (target-proposal-id uint))
  (let (
    (proposal-record (unwrap! (map-get? community-governance-proposals { proposal-identifier: target-proposal-id }) ERR-INVALID-INPUT-PARAMETERS))
    (affirmative-votes (get supporting-votes-total proposal-record))
    (negative-votes (get opposing-votes-total proposal-record))
    (proposal-passes (> affirmative-votes negative-votes))
  )
    (asserts! (is-valid-proposal-identifier target-proposal-id) ERR-INVALID-INPUT-PARAMETERS)
    (asserts! (> stacks-block-height (get voting-conclusion-block proposal-record)) ERR-VOTING-WINDOW-CLOSED)
    (asserts! (not (get proposal-execution-status proposal-record)) ERR-INVALID-INPUT-PARAMETERS)
    (asserts! proposal-passes ERR-UNAUTHORIZED-ACCESS)
    
    (map-set community-governance-proposals 
      { proposal-identifier: target-proposal-id }
      (merge proposal-record { proposal-execution-status: true }))
    
    (if (is-eq (get governance-action-type proposal-record) governance-proposal-fee-adjustment)
      (begin
        (var-set platform-fee-basis-points (get proposed-numerical-value proposal-record))
        (ok "Fee rate updated"))
      (if (is-eq (get governance-action-type proposal-record) governance-proposal-treasury-disbursement)
        (begin
          (try! (as-contract (stx-transfer? (get proposed-numerical-value proposal-record) tx-sender (get proposal-creator proposal-record))))
          (var-set community-treasury-balance (- (var-get community-treasury-balance) (get proposed-numerical-value proposal-record)))
          (ok "Treasury withdrawal executed"))
        (ok "Parameter updated")))))

(define-public (terminate-expired-coverage (target-policy-id uint))
  (let (
    (policy-record (unwrap! (map-get? insurance-policies { policy-identifier: target-policy-id }) ERR-POLICY-NOT-FOUND))
  )
    (asserts! (is-valid-policy-identifier target-policy-id) ERR-INVALID-INPUT-PARAMETERS)
    (asserts! (> stacks-block-height (get coverage-termination-block policy-record)) ERR-INVALID-POLICY-STATE)
    (asserts! (is-eq (get current-policy-status policy-record) policy-status-active) ERR-INVALID-POLICY-STATE)
    
    (map-set insurance-policies 
      { policy-identifier: target-policy-id }
      (merge policy-record { current-policy-status: policy-status-expired }))
    
    (var-set currently-active-policies-count (- (var-get currently-active-policies-count) u1))
    
    (adjust-risk-pool-metrics 
      (get insurance-category policy-record)
      (get premium-payment-amount policy-record)
      (get insured-coverage-value policy-record)
      false)
    
    (ok true)))

(define-read-only (retrieve-policy-details (policy-id uint))
  (map-get? insurance-policies { policy-identifier: policy-id }))

(define-read-only (retrieve-claim-details (claim-id uint))
  (map-get? insurance-claims { claim-identifier: claim-id }))

(define-read-only (retrieve-participant-stake (participant principal))
  (map-get? governance-participant-stakes { participant-address: participant }))

(define-read-only (retrieve-proposal-details (proposal-id uint))
  (map-get? community-governance-proposals { proposal-identifier: proposal-id }))

(define-read-only (retrieve-risk-pool-status (category (string-ascii 64)))
  (map-get? insurance-category-risk-pools { insurance-category: category }))

(define-read-only (retrieve-protocol-statistics)
  {
    total-policies-created: (var-get total-policies-created),
    currently-active-policies-count: (var-get currently-active-policies-count),
    community-treasury-balance: (var-get community-treasury-balance),
    platform-fee-basis-points: (var-get platform-fee-basis-points),
    policy-identifier-counter: (var-get policy-identifier-counter),
    claim-identifier-counter: (var-get claim-identifier-counter),
    proposal-identifier-counter: (var-get proposal-identifier-counter)
  })

(define-read-only (retrieve-category-risk-parameters (category (string-ascii 64)))
  (map-get? category-risk-assessment-parameters { insurance-category: category }))

(define-read-only (calculate-premium-estimate (coverage-value uint) (category (string-ascii 64)) (duration uint))
  (let (
    (validated-category (sanitize-insurance-category category))
    (base-premium (compute-risk-adjusted-premium coverage-value validated-category duration))
    (service-fee (/ (* base-premium (var-get platform-fee-basis-points)) u10000))
  )
    {
      base-premium: base-premium,
      dao-fee: service-fee,
      total-cost: (+ base-premium service-fee)
    }))

(define-read-only (verify-active-policy-status (holder principal) (policy-id uint))
  (default-to false 
    (get is-currently-active (map-get? policyholder-active-policies { holder-address: holder, policy-identifier: policy-id }))))