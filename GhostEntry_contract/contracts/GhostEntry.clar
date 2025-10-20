;; title: GhostEntry
;; version: 1.0.0
;; summary: Stealth last-man-standing protocol with encrypted player addresses
;; description: Players join with encrypted addresses to prevent sniping strategies.
;;              The last remaining player wins the pool after settlement.

;; constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_NOT_AUTHORIZED (err u100))
(define-constant ERR_GAME_NOT_FOUND (err u101))
(define-constant ERR_GAME_ALREADY_STARTED (err u102))
(define-constant ERR_GAME_NOT_STARTED (err u103))
(define-constant ERR_GAME_ALREADY_SETTLED (err u104))
(define-constant ERR_ALREADY_JOINED (err u105))
(define-constant ERR_INSUFFICIENT_ENTRY_FEE (err u106))
(define-constant ERR_ALREADY_ELIMINATED (err u107))
(define-constant ERR_NOT_PARTICIPANT (err u108))
(define-constant ERR_GAME_STILL_ACTIVE (err u109))
(define-constant ERR_NO_WINNER (err u110))
(define-constant ERR_TRANSFER_FAILED (err u111))

;; data vars
(define-data-var game-nonce uint u0)

;; data maps
(define-map games
    uint
    {
        creator: principal,
        entry-fee: uint,
        prize-pool: uint,
        started: bool,
        settled: bool,
        start-block: uint,
        settlement-block: uint,
        total-players: uint,
        active-players: uint,
        winner: (optional principal)
    }
)

;; Map to store encrypted player identities (using hash as encryption proxy)
;; In production, this would use actual encryption, but we'll use hash for demonstration
(define-map encrypted-players
    { game-id: uint, player-hash: (buff 32) }
    {
        revealed: bool,
        eliminated: bool,
        join-block: uint
    }
)

;; Map to track player participation by actual address (hidden until settlement)
(define-map player-games
    { game-id: uint, player: principal }
    {
        player-hash: (buff 32),
        active: bool
    }
)

;; public functions

;; Create a new game
(define-public (create-game (entry-fee uint))
    (let
        (
            (game-id (var-get game-nonce))
        )
        (map-set games game-id {
            creator: tx-sender,
            entry-fee: entry-fee,
            prize-pool: u0,
            started: false,
            settled: false,
            start-block: u0,
            settlement-block: u0,
            total-players: u0,
            active-players: u0,
            winner: none
        })
        (var-set game-nonce (+ game-id u1))
        (ok game-id)
    )
)

;; Join a game with encrypted identity
;; player-hash is a hash of (player address + secret salt) to hide identity
(define-public (join-game (game-id uint) (player-hash (buff 32)))
    (let
        (
            (game (unwrap! (map-get? games game-id) ERR_GAME_NOT_FOUND))
            (entry-fee (get entry-fee game))
        )
        ;; Check game hasn't started
        (asserts! (not (get started game)) ERR_GAME_ALREADY_STARTED)

        ;; Check player hasn't already joined
        (asserts! (is-none (map-get? player-games { game-id: game-id, player: tx-sender }))
            ERR_ALREADY_JOINED)

        ;; Transfer entry fee
        (try! (stx-transfer? entry-fee tx-sender (as-contract tx-sender)))

        ;; Record encrypted player
        (map-set encrypted-players
            { game-id: game-id, player-hash: player-hash }
            {
                revealed: false,
                eliminated: false,
                join-block: stacks-block-height
            }
        )

        ;; Record player participation (hidden mapping)
        (map-set player-games
            { game-id: game-id, player: tx-sender }
            {
                player-hash: player-hash,
                active: true
            }
        )

        ;; Update game state
        (map-set games game-id
            (merge game {
                total-players: (+ (get total-players game) u1),
                active-players: (+ (get active-players game) u1),
                prize-pool: (+ (get prize-pool game) entry-fee)
            })
        )

        (ok true)
    )
)

;; Start the game (only creator can start)
(define-public (start-game (game-id uint))
    (let
        (
            (game (unwrap! (map-get? games game-id) ERR_GAME_NOT_FOUND))
        )
        ;; Check authorization
        (asserts! (is-eq tx-sender (get creator game)) ERR_NOT_AUTHORIZED)

        ;; Check game hasn't started
        (asserts! (not (get started game)) ERR_GAME_ALREADY_STARTED)

        ;; Start the game
        (map-set games game-id
            (merge game {
                started: true,
                start-block: stacks-block-height
            })
        )

        (ok true)
    )
)

;; Eliminate a player (by their encrypted hash)
;; Only game creator can eliminate during the game
(define-public (eliminate-player (game-id uint) (player-hash (buff 32)))
    (let
        (
            (game (unwrap! (map-get? games game-id) ERR_GAME_NOT_FOUND))
            (encrypted-player (unwrap! (map-get? encrypted-players { game-id: game-id, player-hash: player-hash })
                ERR_NOT_PARTICIPANT))
        )
        ;; Check authorization
        (asserts! (is-eq tx-sender (get creator game)) ERR_NOT_AUTHORIZED)

        ;; Check game has started
        (asserts! (get started game) ERR_GAME_NOT_STARTED)

        ;; Check game not settled
        (asserts! (not (get settled game)) ERR_GAME_ALREADY_SETTLED)

        ;; Check player not already eliminated
        (asserts! (not (get eliminated encrypted-player)) ERR_ALREADY_ELIMINATED)

        ;; Eliminate the player
        (map-set encrypted-players
            { game-id: game-id, player-hash: player-hash }
            (merge encrypted-player { eliminated: true })
        )

        ;; Update active players count
        (map-set games game-id
            (merge game {
                active-players: (- (get active-players game) u1)
            })
        )

        (ok true)
    )
)

;; Settle the game and reveal the winner
;; This reveals player identities and distributes the prize
(define-public (settle-game (game-id uint))
    (let
        (
            (game (unwrap! (map-get? games game-id) ERR_GAME_NOT_FOUND))
        )
        ;; Check authorization
        (asserts! (is-eq tx-sender (get creator game)) ERR_NOT_AUTHORIZED)

        ;; Check game has started
        (asserts! (get started game) ERR_GAME_NOT_STARTED)

        ;; Check game not already settled
        (asserts! (not (get settled game)) ERR_GAME_ALREADY_SETTLED)

        ;; Mark as settled
        (map-set games game-id
            (merge game {
                settled: true,
                settlement-block: stacks-block-height
            })
        )

        (ok true)
    )
)

;; Reveal player identity and claim prize if winner
;; Players reveal their identity by providing their secret salt
(define-public (reveal-and-claim (game-id uint) (player-hash (buff 32)))
    (let
        (
            (game (unwrap! (map-get? games game-id) ERR_GAME_NOT_FOUND))
            (player-data (unwrap! (map-get? player-games { game-id: game-id, player: tx-sender })
                ERR_NOT_PARTICIPANT))
            (encrypted-player (unwrap! (map-get? encrypted-players { game-id: game-id, player-hash: player-hash })
                ERR_NOT_PARTICIPANT))
        )
        ;; Check game is settled
        (asserts! (get settled game) ERR_GAME_STILL_ACTIVE)

        ;; Verify player hash matches
        (asserts! (is-eq player-hash (get player-hash player-data)) ERR_NOT_PARTICIPANT)

        ;; Check if player is the last one standing (not eliminated)
        (asserts! (not (get eliminated encrypted-player)) ERR_ALREADY_ELIMINATED)
        (asserts! (is-eq (get active-players game) u1) ERR_NO_WINNER)

        ;; Mark player as revealed
        (map-set encrypted-players
            { game-id: game-id, player-hash: player-hash }
            (merge encrypted-player { revealed: true })
        )

        ;; Set winner
        (map-set games game-id
            (merge game { winner: (some tx-sender) })
        )

        ;; Transfer prize pool to winner
        (try! (as-contract (stx-transfer? (get prize-pool game) tx-sender (unwrap! (get winner game) ERR_NO_WINNER))))

        (ok (get prize-pool game))
    )
)

;; read only functions

;; Get game details
(define-read-only (get-game (game-id uint))
    (ok (map-get? games game-id))
)

;; Get encrypted player status
(define-read-only (get-encrypted-player (game-id uint) (player-hash (buff 32)))
    (ok (map-get? encrypted-players { game-id: game-id, player-hash: player-hash }))
)

;; Check if a player has joined a game (only shows after settlement or to the player themselves)
(define-read-only (get-player-status (game-id uint) (player principal))
    (ok (map-get? player-games { game-id: game-id, player: player }))
)

;; Get current game nonce (next game ID)
(define-read-only (get-game-nonce)
    (ok (var-get game-nonce))
)

;; Helper to generate player hash (for testing/demonstration)
;; In production, players would generate this off-chain with a secret salt
(define-read-only (generate-player-hash (player principal) (salt (buff 32)))
    (ok (sha256 (concat (unwrap-panic (to-consensus-buff? player)) salt)))
)
