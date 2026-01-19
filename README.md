# BridgeScore

A Clarity smart contract that mints non-transferable (soulbound) reputation NFTs for cross-chain bridge operators, providing a public, on-chain security and reliability derivative on the Stacks blockchain.

---

## Table of Contents

- [Overview](#overview)
- [Features](#features)
- [Technical Specifications](#technical-specifications)
- [Installation](#installation)
- [Usage Examples](#usage-examples)
- [Contract Functions](#contract-functions)
- [Deployment Guide](#deployment-guide)
- [Security Considerations](#security-considerations)
- [License](#license)

---

## Overview

BridgeScore addresses the critical need for transparency and accountability in the cross-chain bridge ecosystem. By issuing soulbound (non-transferable) NFTs that represent an operator's reputation, users and protocols can make informed decisions about which bridge operators to trust.

Each reputation NFT tracks:
- Reliability scores based on successful bridge operations
- Security scores that can be updated through audits and peer endorsements
- Historical metrics including total bridges, failures, and volume processed
- Peer endorsements from other registered operators

---

## Features

### Soulbound NFTs
- Non-transferable reputation tokens permanently bound to operator addresses
- Prevents reputation trading or transfer to bad actors
- Transfer function explicitly blocked with `ERR-TRANSFER-NOT-ALLOWED`

### Dual-Score System
- **Reliability Score (0-1000)**: Calculated automatically from success/failure ratio
- **Security Score (0-1000)**: Updated through audits and peer endorsements
- Overall score computed as weighted average (60% reliability, 40% security)

### Reputation Tracking
- Records total successful bridge operations
- Tracks failed bridge attempts with automatic score penalties
- Monitors total volume bridged (in base units)
- Timestamps all updates with block height

### Peer Endorsement System
- Registered operators can endorse other operators
- Each endorsement adds 10 points to security score (capped at 1000)
- Prevents self-endorsement and duplicate endorsements

### Role-Based Access Control
- Contract owner has full administrative privileges
- Authorized updaters can record bridge successes/failures
- Operators can only endorse others (cannot modify their own scores)

### SIP-009 Compatibility
- Implements required NFT standard functions
- Supports `get-owner`, `get-last-token-id`, and `get-token-uri`

---

## Technical Specifications

| Property | Value |
|----------|-------|
| Blockchain | Stacks |
| Language | Clarity |
| Version | 1.0.0 |
| NFT Standard | SIP-009 (with transfer disabled) |
| Score Range | 0-1000 (representing 0.0% - 100.0%) |
| Initial Scores | 500 (50%) for both reliability and security |

### Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | ERR-NOT-AUTHORIZED | Caller lacks required permissions |
| u101 | ERR-ALREADY-REGISTERED | Operator already has a reputation NFT |
| u102 | ERR-NOT-REGISTERED | Operator not found in registry |
| u103 | ERR-TRANSFER-NOT-ALLOWED | NFT transfers are disabled (soulbound) |
| u104 | ERR-INVALID-SCORE | Score exceeds maximum of 1000 |
| u105 | ERR-INVALID-PRINCIPAL | Invalid principal address provided |
| u106 | ERR-SELF-ENDORSEMENT | Operators cannot endorse themselves |

### Data Structures

```clarity
;; Operator Reputation Data
{
    reliability-score: uint,    ;; 0-1000
    security-score: uint,       ;; 0-1000
    total-bridges: uint,        ;; Successful operations count
    failed-bridges: uint,       ;; Failed operations count
    total-volume: uint,         ;; Total bridged volume
    last-updated: uint,         ;; Block height
    endorsements: uint,         ;; Endorsement count
    registered-at: uint         ;; Registration block height
}
```

---

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) - Clarity development environment
- Node.js (v16 or higher)
- npm or yarn

### Setup

1. Clone the repository:
```bash
git clone https://github.com/your-org/BridgeScore.git
cd BridgeScore
```

2. Install dependencies:
```bash
cd BridgeScore_contract
npm install
```

3. Verify Clarinet installation:
```bash
clarinet --version
```

4. Check contract syntax:
```bash
clarinet check
```

5. Run tests:
```bash
clarinet test
# or
npm test
```

---

## Usage Examples

### Register a New Operator

Only the contract owner can register operators:

```clarity
;; Register operator with address SP2J6ZY48...
(contract-call? .BridgeScore register-operator 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7)
```

### Record Bridge Operations

Authorized updaters record successful bridges with volume:

```clarity
;; Record successful bridge with 1,000,000 base units volume
(contract-call? .BridgeScore record-bridge-success
    'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7
    u1000000)

;; Record failed bridge operation
(contract-call? .BridgeScore record-bridge-failure
    'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7)
```

### Endorse Another Operator

Registered operators can endorse peers:

```clarity
;; Endorse another registered operator
(contract-call? .BridgeScore endorse-operator
    'SP3FBR2AGK5H9QBDH3EEN6DF8EK8JY7RX8QJ5SVTE)
```

### Query Reputation Data

```clarity
;; Get full reputation data
(contract-call? .BridgeScore get-operator-reputation
    'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7)

;; Get overall weighted score
(contract-call? .BridgeScore get-overall-score
    'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7)

;; Check if operator is registered
(contract-call? .BridgeScore is-registered
    'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7)
```

---

## Contract Functions

### Public Functions

| Function | Parameters | Access | Description |
|----------|------------|--------|-------------|
| `register-operator` | `(operator principal)` | Owner only | Mints reputation NFT for new operator |
| `add-authorized-updater` | `(updater principal)` | Owner only | Grants update permissions to address |
| `remove-authorized-updater` | `(updater principal)` | Owner only | Revokes update permissions |
| `record-bridge-success` | `(operator principal, volume uint)` | Owner/Updaters | Records successful bridge, updates reliability |
| `record-bridge-failure` | `(operator principal)` | Owner/Updaters | Records failure, penalizes scores |
| `update-security-score` | `(operator principal, new-score uint)` | Owner only | Manually sets security score (0-1000) |
| `endorse-operator` | `(operator principal)` | Registered operators | Endorses another operator |
| `transfer` | `(token-id uint, sender principal, recipient principal)` | None | Always fails (soulbound) |

### Read-Only Functions

| Function | Parameters | Returns | Description |
|----------|------------|---------|-------------|
| `get-operator-reputation` | `(operator principal)` | `optional {...}` | Full reputation data |
| `get-operator-token-id` | `(operator principal)` | `optional uint` | Token ID for operator |
| `get-token-operator` | `(token-id uint)` | `optional principal` | Operator for token ID |
| `is-registered` | `(operator principal)` | `bool` | Check registration status |
| `get-overall-score` | `(operator principal)` | `optional uint` | Weighted score (60/40 split) |
| `get-total-operators` | none | `uint` | Total registered operators |
| `get-current-token-id` | none | `uint` | Current token nonce |
| `has-endorsed` | `(endorser principal, endorsed principal)` | `bool` | Check endorsement status |
| `is-authorized-updater` | `(address principal)` | `bool` | Check updater permissions |
| `get-owner` | `(token-id uint)` | `response optional principal` | NFT owner (SIP-009) |
| `get-last-token-id` | none | `response uint` | Last minted token ID (SIP-009) |
| `get-token-uri` | `(token-id uint)` | `response optional string-utf8` | Metadata URI (SIP-009) |

---

## Deployment Guide

### Local Development (Clarinet Devnet)

1. Start local devnet:
```bash
cd BridgeScore_contract
clarinet devnet start
```

2. In a new terminal, open Clarinet console:
```bash
clarinet console
```

3. Deploy and test interactively:
```clarity
;; Contract is auto-deployed as .BridgeScore
(contract-call? .BridgeScore get-total-operators)
```

### Testnet Deployment

1. Configure `settings/Devnet.toml` with testnet settings

2. Generate deployment plan:
```bash
clarinet deployment generate --testnet
```

3. Deploy to testnet:
```bash
clarinet deployment apply --testnet
```

### Mainnet Deployment

1. Prepare deployment wallet with sufficient STX for fees

2. Generate mainnet deployment plan:
```bash
clarinet deployment generate --mainnet
```

3. Review and apply:
```bash
clarinet deployment apply --mainnet
```

### Post-Deployment Setup

1. Add authorized updaters for bridge monitoring systems:
```clarity
(contract-call? .BridgeScore add-authorized-updater 'SP_BRIDGE_MONITOR_ADDRESS)
```

2. Register initial bridge operators:
```clarity
(contract-call? .BridgeScore register-operator 'SP_OPERATOR_1_ADDRESS)
(contract-call? .BridgeScore register-operator 'SP_OPERATOR_2_ADDRESS)
```

---

## Security Considerations

### Access Control

- **Contract Owner**: The deploying address becomes the permanent contract owner. This address has full administrative control and cannot be changed.
- **Authorized Updaters**: Should only be granted to trusted bridge monitoring systems or oracles.
- **Operators**: Can only endorse others; cannot modify their own scores.

### Soulbound Implementation

The contract enforces non-transferability by:
1. Overriding the `transfer` function to always return `ERR-TRANSFER-NOT-ALLOWED`
2. Binding reputation data to the operator's principal, not the token ID

### Score Manipulation Prevention

- Reliability scores are calculated automatically from bridge operation records
- Security scores can only be modified by the contract owner
- Endorsements are tracked in a map to prevent duplicates
- Self-endorsement is explicitly blocked

### Recommended Practices

1. **Multi-sig for Owner**: Deploy from a multi-signature wallet for enhanced security
2. **Oracle Integration**: Use decentralized oracles for recording bridge operations
3. **Audit Trail**: All updates are timestamped with `stacks-block-height`
4. **Gradual Trust**: New operators start with 50% scores; trust is earned over time

### Known Limitations

- Contract owner cannot be transferred (consider using a DAO or multi-sig)
- No mechanism to deregister or burn operator NFTs
- Endorsements cannot be revoked once given
- Token URI is static (consider implementing dynamic metadata)

---

## License

This project is licensed under the MIT License. See the LICENSE file for details.

---

## Contributing

Contributions are welcome. Please submit pull requests with:
- Clear descriptions of changes
- Updated tests for new functionality
- Documentation updates as needed

---

## Contact

For questions or support, please open an issue in the repository.
