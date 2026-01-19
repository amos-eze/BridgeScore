;; title: BridgeScore
;; version: 1.0.0
;; summary: Non-transferable reputation NFTs for cross-chain bridge operators
;; description: Mints soulbound (non-transferable) reputation NFTs that serve as
;;              on-chain security and reliability credentials for bridge operators

;; traits
;;

;; token definitions
(define-non-fungible-token bridge-operator-reputation uint)

;; constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-ALREADY-REGISTERED (err u101))
(define-constant ERR-NOT-REGISTERED (err u102))
(define-constant ERR-TRANSFER-NOT-ALLOWED (err u103))
(define-constant ERR-INVALID-SCORE (err u104))
(define-constant ERR-INVALID-PRINCIPAL (err u105))
(define-constant ERR-SELF-ENDORSEMENT (err u106))

;; Maximum reputation score (0-1000 scale, where 1000 = 100.0%)
(define-constant MAX-SCORE u1000)

;; data vars
(define-data-var token-id-nonce uint u0)
(define-data-var total-operators uint u0)

;; data maps

;; Maps operator principal to their token ID
(define-map operator-to-token principal uint)

;; Maps token ID to operator principal
(define-map token-to-operator uint principal)

;; Stores reputation data for each operator
(define-map operator-reputation
    principal
    {
        reliability-score: uint,      ;; 0-1000 (percentage * 10)
        security-score: uint,         ;; 0-1000 (percentage * 10)
        total-bridges: uint,          ;; Total successful bridge operations
        failed-bridges: uint,         ;; Failed bridge operations
        total-volume: uint,           ;; Total volume bridged (in base units)
        last-updated: uint,           ;; Block height of last update
        endorsements: uint,           ;; Number of endorsements from other operators
        registered-at: uint           ;; Block height when registered
    }
)

;; Tracks endorsements between operators (endorser -> endorsed -> bool)
(define-map endorsement-records {endorser: principal, endorsed: principal} bool)

;; Authorized updaters who can modify reputation scores
(define-map authorized-updaters principal bool)

;; public functions

;; Register a new bridge operator and mint their reputation NFT
(define-public (register-operator (operator principal))
    (let
        (
            (new-token-id (+ (var-get token-id-nonce) u1))
        )
        ;; Only contract owner can register operators
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        ;; Check operator isn't already registered
        (asserts! (is-none (map-get? operator-to-token operator)) ERR-ALREADY-REGISTERED)

        ;; Mint the soulbound NFT
        (try! (nft-mint? bridge-operator-reputation new-token-id operator))

        ;; Update mappings
        (map-set operator-to-token operator new-token-id)
        (map-set token-to-operator new-token-id operator)

        ;; Initialize reputation data
        (map-set operator-reputation operator {
            reliability-score: u500,    ;; Start at 50%
            security-score: u500,       ;; Start at 50%
            total-bridges: u0,
            failed-bridges: u0,
            total-volume: u0,
            last-updated: stacks-block-height,
            endorsements: u0,
            registered-at: stacks-block-height
        })

        ;; Update counters
        (var-set token-id-nonce new-token-id)
        (var-set total-operators (+ (var-get total-operators) u1))

        (ok new-token-id)
    )
)

;; Add an authorized updater (only contract owner)
(define-public (add-authorized-updater (updater principal))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        (ok (map-set authorized-updaters updater true))
    )
)

;; Remove an authorized updater (only contract owner)
(define-public (remove-authorized-updater (updater principal))
    (begin
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        (ok (map-delete authorized-updaters updater))
    )
)

;; Record a successful bridge operation
(define-public (record-bridge-success (operator principal) (volume uint))
    (let
        (
            (current-rep (unwrap! (map-get? operator-reputation operator) ERR-NOT-REGISTERED))
            (new-total (+ (get total-bridges current-rep) u1))
            (new-volume (+ (get total-volume current-rep) volume))
            (new-reliability (calculate-reliability new-total (get failed-bridges current-rep)))
        )
        ;; Only authorized updaters or contract owner can record
        (asserts! (or (is-eq tx-sender CONTRACT-OWNER)
                      (default-to false (map-get? authorized-updaters tx-sender)))
                  ERR-NOT-AUTHORIZED)

        (map-set operator-reputation operator
            (merge current-rep {
                total-bridges: new-total,
                total-volume: new-volume,
                reliability-score: new-reliability,
                last-updated: stacks-block-height
            })
        )
        (ok true)
    )
)

;; Record a failed bridge operation
(define-public (record-bridge-failure (operator principal))
    (let
        (
            (current-rep (unwrap! (map-get? operator-reputation operator) ERR-NOT-REGISTERED))
            (new-failed (+ (get failed-bridges current-rep) u1))
            (new-reliability (calculate-reliability (get total-bridges current-rep) new-failed))
            ;; Reduce security score on failure (minimum 0)
            (security-penalty (/ (get security-score current-rep) u20))
            (new-security (if (> (get security-score current-rep) security-penalty)
                             (- (get security-score current-rep) security-penalty)
                             u0))
        )
        ;; Only authorized updaters or contract owner can record
        (asserts! (or (is-eq tx-sender CONTRACT-OWNER)
                      (default-to false (map-get? authorized-updaters tx-sender)))
                  ERR-NOT-AUTHORIZED)

        (map-set operator-reputation operator
            (merge current-rep {
                failed-bridges: new-failed,
                reliability-score: new-reliability,
                security-score: new-security,
                last-updated: stacks-block-height
            })
        )
        (ok true)
    )
)

;; Update security score (e.g., after audit)
(define-public (update-security-score (operator principal) (new-score uint))
    (let
        (
            (current-rep (unwrap! (map-get? operator-reputation operator) ERR-NOT-REGISTERED))
        )
        ;; Only contract owner can update security scores
        (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-NOT-AUTHORIZED)
        ;; Validate score range
        (asserts! (<= new-score MAX-SCORE) ERR-INVALID-SCORE)

        (map-set operator-reputation operator
            (merge current-rep {
                security-score: new-score,
                last-updated: stacks-block-height
            })
        )
        (ok true)
    )
)

;; Endorse another operator (registered operators only)
(define-public (endorse-operator (operator principal))
    (let
        (
            (endorser-token (unwrap! (map-get? operator-to-token tx-sender) ERR-NOT-REGISTERED))
            (operator-rep (unwrap! (map-get? operator-reputation operator) ERR-NOT-REGISTERED))
            (endorsement-key {endorser: tx-sender, endorsed: operator})
        )
        ;; Cannot endorse yourself
        (asserts! (not (is-eq tx-sender operator)) ERR-SELF-ENDORSEMENT)
        ;; Check if already endorsed
        (asserts! (is-none (map-get? endorsement-records endorsement-key)) ERR-ALREADY-REGISTERED)

        ;; Record endorsement
        (map-set endorsement-records endorsement-key true)

        ;; Update operator's endorsement count and security score
        (let
            (
                (new-endorsements (+ (get endorsements operator-rep) u1))
                ;; Each endorsement adds 10 points to security score (max 1000)
                (endorsement-bonus u10)
                (new-security (if (> (+ (get security-score operator-rep) endorsement-bonus) MAX-SCORE)
                                 MAX-SCORE
                                 (+ (get security-score operator-rep) endorsement-bonus)))
            )
            (map-set operator-reputation operator
                (merge operator-rep {
                    endorsements: new-endorsements,
                    security-score: new-security,
                    last-updated: stacks-block-height
                })
            )
        )
        (ok true)
    )
)

;; Override transfer to prevent NFT transfers (soulbound)
(define-public (transfer (token-id uint) (sender principal) (recipient principal))
    (begin
        ;; Always fail - these NFTs are non-transferable
        ERR-TRANSFER-NOT-ALLOWED
    )
)

;; read only functions

;; Get operator reputation data
(define-read-only (get-operator-reputation (operator principal))
    (map-get? operator-reputation operator)
)

;; Get token ID for an operator
(define-read-only (get-operator-token-id (operator principal))
    (map-get? operator-to-token operator)
)

;; Get operator for a token ID
(define-read-only (get-token-operator (token-id uint))
    (map-get? token-to-operator token-id)
)

;; Check if an operator is registered
(define-read-only (is-registered (operator principal))
    (is-some (map-get? operator-to-token operator))
)

;; Get the overall reputation score (weighted average of reliability and security)
(define-read-only (get-overall-score (operator principal))
    (match (map-get? operator-reputation operator)
        rep (some (/ (+ (* (get reliability-score rep) u6) (* (get security-score rep) u4)) u10))
        none
    )
)

;; Get total number of registered operators
(define-read-only (get-total-operators)
    (var-get total-operators)
)

;; Get current token nonce
(define-read-only (get-current-token-id)
    (var-get token-id-nonce)
)

;; Check if address has endorsed another
(define-read-only (has-endorsed (endorser principal) (endorsed principal))
    (default-to false (map-get? endorsement-records {endorser: endorser, endorsed: endorsed}))
)

;; Check if address is an authorized updater
(define-read-only (is-authorized-updater (address principal))
    (default-to false (map-get? authorized-updaters address))
)

;; Get NFT owner
(define-read-only (get-owner (token-id uint))
    (ok (nft-get-owner? bridge-operator-reputation token-id))
)

;; Get last token ID (for SIP-009 compatibility)
(define-read-only (get-last-token-id)
    (ok (var-get token-id-nonce))
)

;; Get token URI (for SIP-009 compatibility)
(define-read-only (get-token-uri (token-id uint))
    (ok (some u"https://bridgescore.io/api/metadata/"))
)

;; private functions

;; Calculate reliability score based on success/failure ratio
(define-private (calculate-reliability (total-bridges uint) (failed-bridges uint))
    (if (is-eq total-bridges u0)
        u500  ;; Default 50% for new operators
        (let
            (
                (successful (- total-bridges failed-bridges))
                (ratio (/ (* successful u1000) total-bridges))
            )
            (if (> ratio MAX-SCORE)
                MAX-SCORE
                ratio
            )
        )
    )
)
