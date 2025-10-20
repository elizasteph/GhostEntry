# GhostEntry

A stealth last-man-standing protocol where player addresses are encrypted until settlement, preventing sniping strategies and front-running attacks.

## Overview

GhostEntry is a competitive gaming protocol built on the Stacks blockchain using Clarity smart contracts. Players join games with encrypted identities (using cryptographic hashes), preventing other participants from identifying opponents until the game concludes. This mechanism eliminates strategic advantages based on player reputation or wallet analysis, ensuring fair competition.

The protocol implements a last-man-standing elimination game where:
- Players join by committing an entry fee with an encrypted identity
- The game creator progressively eliminates players
- The last remaining player wins the entire prize pool
- Player identities are revealed only during settlement

## Features

- **Encrypted Player Identities**: Players join using hash-based identity concealment, preventing address-based strategies
- **Anti-Sniping Mechanism**: Player addresses remain hidden until game settlement
- **Prize Pool Management**: Automatic collection and distribution of entry fees
- **Creator-Controlled Elimination**: Game creators manage player elimination during active games
- **Verifiable Settlement**: Cryptographic proof required for prize claims
- **Multi-Game Support**: Contract supports unlimited concurrent games with unique identifiers
- **Trustless Prize Distribution**: Smart contract automatically transfers winnings to verified winners

## Technical Specifications

### Blockchain Platform
- **Network**: Stacks Blockchain
- **Language**: Clarity 3.0
- **Token Standard**: STX (native Stacks token)

### Contract Architecture

**Data Structures:**
- `games`: Stores game metadata including creator, entry fee, prize pool, and game state
- `encrypted-players`: Maps player hashes to game participation data
- `player-games`: Hidden mapping linking actual addresses to encrypted identities

**Game States:**
- Not Started: Game created, accepting players
- Started: Game in progress, eliminations occurring
- Settled: Game concluded, winner can claim prize

### Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | ERR_NOT_AUTHORIZED | Caller lacks required permissions |
| u101 | ERR_GAME_NOT_FOUND | Game ID does not exist |
| u102 | ERR_GAME_ALREADY_STARTED | Cannot modify started game |
| u103 | ERR_GAME_NOT_STARTED | Operation requires started game |
| u104 | ERR_GAME_ALREADY_SETTLED | Game already concluded |
| u105 | ERR_ALREADY_JOINED | Player already participating |
| u106 | ERR_INSUFFICIENT_ENTRY_FEE | Insufficient payment |
| u107 | ERR_ALREADY_ELIMINATED | Player previously eliminated |
| u108 | ERR_NOT_PARTICIPANT | Address not in game |
| u109 | ERR_GAME_STILL_ACTIVE | Settlement not yet reached |
| u110 | ERR_NO_WINNER | No valid winner exists |
| u111 | ERR_TRANSFER_FAILED | Token transfer failed |

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) v1.0.0 or higher
- [Node.js](https://nodejs.org/) v16 or higher (for testing)
- [Stacks Wallet](https://www.hiro.so/wallet) (for mainnet deployment)

### Setup

1. Clone the repository:
```bash
git clone <repository-url>
cd GhostEntry
```

2. Navigate to the contract directory:
```bash
cd GhostEntry_contract
```

3. Install dependencies:
```bash
npm install
```

4. Verify contract syntax:
```bash
clarinet check
```

5. Run tests (if available):
```bash
clarinet test
```

## Usage Examples

### Creating a Game

```clarity
;; Create a new game with 1000 microSTX entry fee
(contract-call? .GhostEntry create-game u1000)
;; Returns: (ok u0)  ;; Game ID 0
```

### Joining a Game

Players must generate a hash combining their address and a secret salt:

```clarity
;; Generate player hash off-chain (example)
;; player-hash = sha256(principal + secret-salt)

;; Join game with encrypted identity
(contract-call? .GhostEntry join-game u0 0x1234567890abcdef...)
;; Returns: (ok true)
```

**Off-chain hash generation (example in JavaScript):**
```javascript
const crypto = require('crypto');

function generatePlayerHash(principalAddress, secretSalt) {
    const data = Buffer.concat([
        Buffer.from(principalAddress),
        Buffer.from(secretSalt, 'hex')
    ]);
    return crypto.createHash('sha256').update(data).digest();
}

const playerHash = generatePlayerHash(
    'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM',
    'deadbeefcafe...'
);
```

### Starting a Game

Only the game creator can start the game:

```clarity
(contract-call? .GhostEntry start-game u0)
;; Returns: (ok true)
```

### Eliminating Players

The game creator eliminates players using their encrypted hashes:

```clarity
(contract-call? .GhostEntry eliminate-player u0 0x1234567890abcdef...)
;; Returns: (ok true)
```

### Settling the Game

After eliminations are complete:

```clarity
(contract-call? .GhostEntry settle-game u0)
;; Returns: (ok true)
```

### Claiming Prize

The winner reveals their identity and claims the prize:

```clarity
(contract-call? .GhostEntry reveal-and-claim u0 0x1234567890abcdef...)
;; Returns: (ok u10000)  ;; Prize amount in microSTX
```

### Reading Game Data

```clarity
;; Get game information
(contract-call? .GhostEntry get-game u0)

;; Check encrypted player status
(contract-call? .GhostEntry get-encrypted-player u0 0x1234567890abcdef...)

;; Check player participation (only visible to player)
(contract-call? .GhostEntry get-player-status u0 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)

;; Get next game ID
(contract-call? .GhostEntry get-game-nonce)
```

## Contract Functions Documentation

### Public Functions

#### `create-game`
```clarity
(define-public (create-game (entry-fee uint)))
```
Creates a new game instance with specified entry fee.

**Parameters:**
- `entry-fee`: Amount in microSTX required to join

**Returns:** `(ok game-id)` on success

**Access:** Anyone

---

#### `join-game`
```clarity
(define-public (join-game (game-id uint) (player-hash (buff 32))))
```
Join an existing game with encrypted identity.

**Parameters:**
- `game-id`: Unique game identifier
- `player-hash`: SHA256 hash of (player-address + secret-salt)

**Returns:** `(ok true)` on success

**Requirements:**
- Game must not be started
- Player must not already be joined
- Must transfer entry fee

**Access:** Any address with sufficient STX

---

#### `start-game`
```clarity
(define-public (start-game (game-id uint)))
```
Initiates the game, locking the player roster.

**Parameters:**
- `game-id`: Game to start

**Returns:** `(ok true)` on success

**Access:** Game creator only

---

#### `eliminate-player`
```clarity
(define-public (eliminate-player (game-id uint) (player-hash (buff 32))))
```
Removes a player from active competition.

**Parameters:**
- `game-id`: Active game identifier
- `player-hash`: Encrypted identity of player to eliminate

**Returns:** `(ok true)` on success

**Requirements:**
- Game must be started
- Game must not be settled
- Player must not be already eliminated

**Access:** Game creator only

---

#### `settle-game`
```clarity
(define-public (settle-game (game-id uint)))
```
Concludes the game, enabling prize claims.

**Parameters:**
- `game-id`: Game to settle

**Returns:** `(ok true)` on success

**Requirements:**
- Game must be started
- Game must not be already settled

**Access:** Game creator only

---

#### `reveal-and-claim`
```clarity
(define-public (reveal-and-claim (game-id uint) (player-hash (buff 32))))
```
Reveals player identity and transfers prize to winner.

**Parameters:**
- `game-id`: Settled game identifier
- `player-hash`: Player's encrypted identity hash

**Returns:** `(ok prize-amount)` on success

**Requirements:**
- Game must be settled
- Caller's hash must match provided hash
- Player must not be eliminated
- Exactly 1 active player must remain

**Access:** Winning player only

---

### Read-Only Functions

#### `get-game`
```clarity
(define-read-only (get-game (game-id uint)))
```
Retrieves complete game information.

**Returns:** Game data structure or none

---

#### `get-encrypted-player`
```clarity
(define-read-only (get-encrypted-player (game-id uint) (player-hash (buff 32))))
```
Gets encrypted player participation data.

**Returns:** Player status (revealed, eliminated, join-block)

---

#### `get-player-status`
```clarity
(define-read-only (get-player-status (game-id uint) (player principal)))
```
Checks if an address is participating in a game.

**Returns:** Player game data or none

---

#### `get-game-nonce`
```clarity
(define-read-only (get-game-nonce))
```
Returns the next available game ID.

**Returns:** `(ok next-game-id)`

---

#### `generate-player-hash`
```clarity
(define-read-only (generate-player-hash (player principal) (salt (buff 32))))
```
Helper function to generate player hash for testing.

**Parameters:**
- `player`: Principal address
- `salt`: 32-byte secret salt

**Returns:** `(ok hash)` - SHA256 hash

**Note:** In production, generate hashes off-chain to keep salt secret

## Deployment Guide

### Testnet Deployment

1. Configure Testnet settings in `settings/Testnet.toml`

2. Deploy using Clarinet:
```bash
clarinet deployments generate --testnet
clarinet deployments apply -p deployments/default.testnet-plan.yaml
```

### Mainnet Deployment

1. Review and configure `settings/Mainnet.toml`

2. Generate deployment plan:
```bash
clarinet deployments generate --mainnet
```

3. Review the deployment plan thoroughly

4. Deploy to mainnet:
```bash
clarinet deployments apply -p deployments/default.mainnet-plan.yaml
```

### Post-Deployment Verification

1. Verify contract on Stacks Explorer
2. Test read-only functions
3. Execute a small test transaction
4. Monitor contract events and transactions

## Security Notes

### Critical Considerations

**Hash Security:**
- Player hashes use SHA256 for identity concealment
- Players MUST keep their salt secret until prize claim
- Revealing salt before settlement exposes identity
- Use cryptographically secure random salts (minimum 32 bytes)

**Game Creator Trust:**
- Game creators have unilateral elimination authority
- Players should only join games from trusted creators
- Consider implementing community reputation systems
- Future versions may implement decentralized governance

**Reentrancy Protection:**
- Contract uses Clarity's built-in reentrancy protection
- All state updates occur before external calls
- STX transfers use checked `try!` assertions

**Front-Running Mitigation:**
- Encrypted identities prevent address-based sniping
- Block height recorded for temporal ordering
- Consider mempool privacy for additional protection

**Integer Overflow:**
- Clarity prevents integer overflow by default
- Entry fees and prize pools have uint maximum bounds

### Best Practices

1. **For Players:**
   - Generate salts using cryptographically secure random generators
   - Store salt securely until game settlement
   - Verify game creator reputation before joining
   - Confirm entry fee amount before joining

2. **For Game Creators:**
   - Establish clear elimination rules before game start
   - Document elimination criteria publicly
   - Settle games promptly after last elimination
   - Consider implementing time-locks for fairness

3. **For Integrators:**
   - Validate all user inputs
   - Implement proper error handling
   - Use secure communication channels
   - Audit front-end code for salt exposure risks

### Known Limitations

- Game creator has centralized control over eliminations
- No automatic refund mechanism if game is abandoned
- Player hash collisions theoretically possible (negligible probability)
- No built-in dispute resolution mechanism

### Audit Status

This contract has not undergone a formal security audit. Use at your own risk. Community audits and contributions are welcome.

## License

MIT License - See LICENSE file for details

## Contributing

Contributions are welcome! Please submit pull requests or open issues for:
- Bug fixes
- Feature enhancements
- Documentation improvements
- Security improvements

## Support

For questions, issues, or support:
- Open an issue in the GitHub repository
- Review existing documentation
- Check Clarity language documentation

---

**Version:** 1.0.0
**Last Updated:** 2024
**Contract Language:** Clarity 3.0
**Blockchain:** Stacks
