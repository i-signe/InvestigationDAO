# InvestigationDAO

Scholarly capital governance platform for academic investigation prioritization featuring proposal scoring, peer review voting, and transparent subsidy distribution mechanics.

InvestigationDAO is a decentralized autonomous organization built on the Stacks blockchain using the Clarity smart contract language. It provides a structured, transparent framework for academic communities to collaboratively evaluate, prioritize, and fund research proposals through on-chain peer review and democratic voting.

---

## Table of Contents

- [Features](#features)
- [Technical Specifications](#technical-specifications)
- [Architecture Overview](#architecture-overview)
- [Prerequisites](#prerequisites)
- [Installation](#installation)
- [Contract Functions Documentation](#contract-functions-documentation)
- [Usage Examples](#usage-examples)
- [Proposal Lifecycle](#proposal-lifecycle)
- [Deployment Guide](#deployment-guide)
- [Testing](#testing)
- [Error Reference](#error-reference)
- [Security Notes](#security-notes)
- [License](#license)

---

## Features

- **Open Membership** -- Any Stacks address can join the DAO permissionlessly, with on-chain registration and reputation tracking.
- **Research Proposal Submission** -- DAO members can submit detailed research proposals specifying title, description, and requested funding amount.
- **Peer Review Scoring** -- Members review proposals by assigning a numeric score (1--100) with written commentary. Reviewers cannot review their own proposals, and each member may only review a given proposal once.
- **Reputation System** -- Reviewers earn on-chain reputation points for each peer review submitted, incentivizing participation.
- **Minimum Review Threshold** -- Proposals require a configurable minimum number of peer reviews (default: 2) with a sufficient average score (default: 50) before advancing to a community vote.
- **Time-Bounded Voting** -- Once advanced, proposals enter a voting window of 144 blocks (approximately one day), during which DAO members cast binary approve/reject votes.
- **Approval Threshold** -- Proposals are approved only when the percentage of favorable votes meets or exceeds the 60% threshold.
- **On-Chain Treasury** -- The DAO maintains an STX treasury funded by member deposits. All balances and transfers are tracked transparently on-chain.
- **Subsidy Distribution** -- Approved proposals receive their requested funding directly from the treasury, distributed by the contract administrator to the proposer's address.
- **Comprehensive Read-Only Queries** -- The contract exposes functions for querying proposals, members, votes, peer reviews, treasury balance, voting status, and average review scores.

---

## Technical Specifications

| Property               | Value                                  |
|------------------------|----------------------------------------|
| Blockchain             | Stacks                                 |
| Smart Contract Language| Clarity (version 3)                    |
| Epoch                  | Latest                                 |
| Toolchain              | Clarinet SDK v3.6.0+                   |
| Test Framework         | Vitest with clarinet-js-sdk            |
| Voting Duration        | 144 blocks (~1 day)                    |
| Approval Threshold     | 60%                                    |
| Minimum Peer Reviews   | 2                                      |
| Maximum Review Score   | 100                                    |
| Minimum Avg Score      | 50                                     |
| Treasury Currency      | STX                                    |

---

## Architecture Overview

```
                    +-------------------+
                    |   DAO Members     |
                    +--------+----------+
                             |
              +--------------+--------------+
              |              |              |
        +-----v----+  +-----v-----+  +----v-------+
        | Submit    |  | Peer      |  | Cast       |
        | Proposal  |  | Review    |  | Vote       |
        +-----+----+  +-----+-----+  +----+-------+
              |              |              |
              v              v              v
        +--------------------------------------------+
        |         InvestigationDAO Contract           |
        |                                            |
        |  Maps: members, proposals, votes,          |
        |        peer-reviews                        |
        |                                            |
        |  Treasury: STX deposits & distributions    |
        +---------------------+----------------------+
                              |
                    +---------v---------+
                    |  Contract Owner   |
                    |  (Admin)          |
                    |  - Distribute     |
                    |    subsidies      |
                    +-------------------+
```

### Data Maps

- **members** -- Maps principal addresses to membership records containing join timestamp and reputation score.
- **proposals** -- Maps auto-incrementing proposal IDs to full proposal records including status, vote tallies, review aggregates, and funding state.
- **votes** -- Maps (proposal-id, voter) tuples to vote direction, preventing duplicate voting.
- **peer-reviews** -- Maps (proposal-id, reviewer) tuples to review records containing score, comments, and timestamp.

### State Variables

- `proposal-counter` -- Auto-incrementing proposal ID counter.
- `treasury-balance` -- Current STX balance held by the contract.
- `member-count` -- Total number of registered DAO members.

---

## Prerequisites

- [Clarinet](https://docs.hiro.so/stacks/clarinet) (v2.0 or later)
- [Node.js](https://nodejs.org/) (v18 or later)
- npm (included with Node.js)
- [Docker](https://www.docker.com/) (for devnet deployment)

---

## Installation

1. **Clone the repository:**

```bash
git clone <repository-url>
cd InvestigationDAO
```

2. **Install test dependencies:**

```bash
cd InvestigationDAO_contract
npm install
```

3. **Verify the Clarinet project:**

```bash
clarinet check
```

This validates the Clarity contract syntax and runs static analysis checks.

---

## Contract Functions Documentation

### Membership

#### `join-dao`

Register the calling address as a DAO member.

```
(define-public (join-dao) -> (response bool uint))
```

- **Access:** Public, anyone may call
- **Preconditions:** Caller must not already be a member
- **Effects:** Creates a member record with `joined-at` set to the current block height and `reputation` set to 0; increments the global member count
- **Returns:** `(ok true)` on success

---

### Treasury

#### `deposit-to-treasury`

Deposit STX into the DAO treasury.

```
(define-public (deposit-to-treasury (amount uint)) -> (response uint uint))
```

- **Parameters:**
  - `amount` -- Amount of STX (in microSTX) to deposit; must be greater than 0
- **Access:** Public, anyone may call
- **Effects:** Transfers STX from the caller to the contract; updates the treasury balance
- **Returns:** `(ok amount)` echoing the deposited amount

---

### Proposals

#### `submit-proposal`

Submit a new research funding proposal.

```
(define-public (submit-proposal
    (title (string-ascii 80))
    (description (string-ascii 256))
    (funding-amount uint)) -> (response uint uint))
```

- **Parameters:**
  - `title` -- Proposal title (1--80 ASCII characters)
  - `description` -- Proposal description (up to 256 ASCII characters)
  - `funding-amount` -- Requested STX funding amount (must be > 0)
- **Access:** DAO members only
- **Effects:** Creates a new proposal with status `OPEN`, assigns an auto-incremented proposal ID
- **Returns:** `(ok proposal-id)` with the newly assigned ID

---

### Peer Review

#### `submit-peer-review`

Submit a peer review with a numeric score and written comments.

```
(define-public (submit-peer-review
    (proposal-id uint)
    (score uint)
    (comments (string-ascii 256))) -> (response bool uint))
```

- **Parameters:**
  - `proposal-id` -- ID of the proposal to review
  - `score` -- Numeric score from 1 to 100
  - `comments` -- Review commentary (up to 256 ASCII characters)
- **Access:** DAO members only; cannot review own proposal
- **Preconditions:** Proposal must be in `OPEN` status; reviewer must not have previously reviewed this proposal
- **Effects:** Stores the review; updates proposal review count and score sum; increments reviewer reputation by 1
- **Returns:** `(ok true)` on success

---

### Voting Lifecycle

#### `advance-to-voting`

Transition a proposal from `OPEN` to `UNDER_REVIEW` status, initiating the voting period.

```
(define-public (advance-to-voting (proposal-id uint)) -> (response bool uint))
```

- **Access:** Contract owner or the proposal's original submitter
- **Preconditions:**
  - Proposal must be in `OPEN` status
  - Must have at least 2 peer reviews (configurable via `MIN_PEER_REVIEWS`)
  - Average review score must be >= 50 (configurable via `MIN_REVIEW_SCORE_AVG`)
- **Effects:** Sets status to `UNDER_REVIEW`; sets `voting-ends-at` to current block height + 144 blocks
- **Returns:** `(ok true)` on success

#### `cast-vote`

Cast a vote on a proposal that is under review.

```
(define-public (cast-vote (proposal-id uint) (in-favor bool)) -> (response bool uint))
```

- **Parameters:**
  - `proposal-id` -- ID of the proposal to vote on
  - `in-favor` -- `true` to approve, `false` to reject
- **Access:** DAO members only
- **Preconditions:** Proposal must be in `UNDER_REVIEW` status; voting window must still be open; caller must not have already voted
- **Effects:** Records the vote; increments the appropriate tally (`votes-for` or `votes-against`) and total voter count
- **Returns:** `(ok true)` on success

#### `finalize-proposal`

Finalize a proposal after its voting period has ended, setting its final status.

```
(define-public (finalize-proposal (proposal-id uint)) -> (response uint uint))
```

- **Access:** Public, anyone may call
- **Preconditions:** Proposal must be in `UNDER_REVIEW` status; current block height must exceed `voting-ends-at`
- **Effects:** Calculates approval percentage; sets status to `APPROVED` (if >= 60%) or `REJECTED`
- **Returns:** `(ok STATUS_APPROVED)` (u2) or `(ok STATUS_REJECTED)` (u3)

---

### Subsidy Distribution

#### `distribute-subsidy`

Distribute treasury funds to the proposer of an approved proposal.

```
(define-public (distribute-subsidy (proposal-id uint)) -> (response uint uint))
```

- **Access:** Contract owner only
- **Preconditions:** Proposal must be in `APPROVED` status; must not have been previously funded; treasury must have sufficient balance
- **Effects:** Transfers the requested funding amount from the contract to the proposer; updates treasury balance; sets proposal status to `FUNDED` with `funded: true`
- **Returns:** `(ok amount)` with the disbursed amount

---

### Read-Only Functions

| Function | Parameters | Returns |
|----------|-----------|---------|
| `get-proposal` | `(proposal-id uint)` | Optional proposal record |
| `get-member` | `(account principal)` | Optional member record |
| `check-membership` | `(account principal)` | `(ok bool)` |
| `get-proposal-count` | none | `(ok uint)` |
| `get-treasury-balance` | none | `(ok uint)` |
| `get-member-count` | none | `(ok uint)` |
| `get-peer-review` | `(proposal-id uint, reviewer principal)` | Optional review record |
| `get-vote` | `(proposal-id uint, voter principal)` | Optional vote record |
| `get-average-review-score` | `(proposal-id uint)` | `(ok uint)` or error |
| `get-voting-status` | `(proposal-id uint)` | `(ok { status, votes-for, votes-against, total-voters, approval-percentage, voting-ends-at })` |

---

## Usage Examples

The following examples use `clarinet console` for interactive contract calls. Launch it from the `InvestigationDAO_contract` directory:

```bash
cd InvestigationDAO_contract
clarinet console
```

### 1. Join the DAO

```clarity
(contract-call? .InvestigationDAO join-dao)
;; Returns: (ok true)
```

### 2. Deposit STX to the Treasury

```clarity
(contract-call? .InvestigationDAO deposit-to-treasury u5000000)
;; Returns: (ok u5000000)
```

### 3. Submit a Research Proposal

```clarity
(contract-call? .InvestigationDAO submit-proposal
    "Quantum Error Correction in Topological Systems"
    "A study of fault-tolerant quantum computation using topological codes with applications to near-term quantum hardware."
    u2000000)
;; Returns: (ok u1)
```

### 4. Submit a Peer Review

```clarity
;; Switch to a different member account in clarinet console
;; then call:
(contract-call? .InvestigationDAO submit-peer-review u1 u78
    "Strong methodology and clear objectives. Budget justification is adequate.")
;; Returns: (ok true)
```

### 5. Advance a Proposal to Voting

After the required number of peer reviews with sufficient average score:

```clarity
(contract-call? .InvestigationDAO advance-to-voting u1)
;; Returns: (ok true)
```

### 6. Cast a Vote

```clarity
(contract-call? .InvestigationDAO cast-vote u1 true)
;; Returns: (ok true)
```

### 7. Finalize a Proposal

After the voting window has elapsed (144 blocks):

```clarity
(contract-call? .InvestigationDAO finalize-proposal u1)
;; Returns: (ok u2) for APPROVED, or (ok u3) for REJECTED
```

### 8. Distribute Subsidy

As the contract deployer/owner:

```clarity
(contract-call? .InvestigationDAO distribute-subsidy u1)
;; Returns: (ok u2000000)
```

### 9. Query Voting Status

```clarity
(contract-call? .InvestigationDAO get-voting-status u1)
;; Returns: (ok { status: u2, votes-for: u5, votes-against: u2,
;;               total-voters: u7, approval-percentage: u71,
;;               voting-ends-at: u288 })
```

---

## Proposal Lifecycle

A proposal progresses through the following on-chain states:

```
  OPEN (u0)
    |
    | [peer reviews submitted -- min 2 reviews, avg score >= 50]
    |
    v
  UNDER_REVIEW (u1)
    |
    | [voting period: 144 blocks (~1 day)]
    |
    +---- >= 60% approval ----> APPROVED (u2)
    |                               |
    |                               | [admin distributes subsidy]
    |                               v
    |                           FUNDED (u4)
    |
    +---- < 60% approval ----> REJECTED (u3)
```

| Status Code | Name           | Description                                      |
|-------------|----------------|--------------------------------------------------|
| u0          | OPEN           | Proposal accepting peer reviews                  |
| u1          | UNDER_REVIEW   | Voting period is active                          |
| u2          | APPROVED       | Voting concluded with >= 60% approval            |
| u3          | REJECTED       | Voting concluded with < 60% approval             |
| u4          | FUNDED         | Subsidy has been distributed to the proposer     |

---

## Deployment Guide

### Local Development (Devnet)

1. Start the Clarinet devnet environment:

```bash
cd InvestigationDAO_contract
clarinet devnet start
```

This launches a local Stacks node with Docker, pre-configured with 9 funded test wallets (deployer + wallet_1 through wallet_8 + faucet), each with 100,000,000 STX.

2. The contract deploys automatically based on the `Clarinet.toml` configuration.

3. Access the Stacks Explorer at `http://localhost:8000` and the Stacks API at `http://localhost:3999`.

### Testnet Deployment

1. Edit the testnet settings file at `InvestigationDAO_contract/settings/Testnet.toml`:

```toml
[network]
name = "testnet"
stacks_node_rpc_address = "https://api.testnet.hiro.so"
deployment_fee_rate = 10

[accounts.deployer]
mnemonic = "<YOUR PRIVATE TESTNET MNEMONIC HERE>"
```

2. Generate a deployment plan:

```bash
cd InvestigationDAO_contract
clarinet deployments generate --testnet
```

3. Apply the deployment:

```bash
clarinet deployments apply --testnet
```

### Mainnet Deployment

1. Edit the mainnet settings file at `InvestigationDAO_contract/settings/Mainnet.toml`:

```toml
[network]
name = "mainnet"
stacks_node_rpc_address = "https://api.hiro.so"
deployment_fee_rate = 10

[accounts.deployer]
mnemonic = "<YOUR PRIVATE MAINNET MNEMONIC HERE>"
```

2. Generate and review the deployment plan:

```bash
clarinet deployments generate --mainnet
```

3. Apply the deployment:

```bash
clarinet deployments apply --mainnet
```

**Important:** The `CONTRACT_OWNER` is permanently set to `tx-sender` at deployment time. The deploying address becomes the administrator with exclusive authority over subsidy distribution. This cannot be changed after deployment.

---

## Testing

The project uses Vitest with the Clarinet JS SDK for unit testing.

### Run Tests

```bash
cd InvestigationDAO_contract
npm install
npm test
```

### Run Tests with Coverage and Cost Reporting

```bash
npm run test:report
```

### Watch Mode

Automatically re-runs tests when contract or test files change:

```bash
npm run test:watch
```

### Test Configuration

Tests use the `simnet` environment provided by the Clarinet SDK. The test harness exposes pre-funded accounts from the devnet configuration for simulating multi-party interactions.

---

## Error Reference

| Error Code | Constant                    | Description                                              |
|------------|-----------------------------|----------------------------------------------------------|
| u1000      | ERR_NOT_AUTHORIZED          | Caller lacks permission for this operation               |
| u1001      | ERR_ALREADY_MEMBER          | Address is already a registered DAO member               |
| u1002      | ERR_NOT_MEMBER              | Caller is not a registered DAO member                    |
| u1003      | ERR_PROPOSAL_NOT_FOUND      | No proposal exists with the given ID                     |
| u1004      | ERR_ALREADY_VOTED           | Member has already voted on this proposal                |
| u1005      | ERR_VOTING_CLOSED           | Proposal is not in a votable state or voting has ended   |
| u1006      | ERR_VOTING_STILL_OPEN       | Cannot finalize; voting period has not yet elapsed       |
| u1007      | ERR_INVALID_SCORE           | Review score is outside the valid range (1--100)         |
| u1008      | ERR_ALREADY_REVIEWED        | Member has already submitted a review for this proposal  |
| u1009      | ERR_INSUFFICIENT_FUNDS      | Treasury balance is below the requested funding amount   |
| u1010      | ERR_PROPOSAL_ALREADY_FUNDED | Subsidy has already been distributed for this proposal   |
| u1011      | ERR_PROPOSAL_NOT_APPROVED   | Proposal has not reached APPROVED status                 |
| u1012      | ERR_INVALID_AMOUNT          | Amount parameter must be greater than zero               |
| u1013      | ERR_CANNOT_REVIEW_OWN       | Members cannot peer review their own proposals           |
| u1014      | ERR_MIN_REVIEWS_NOT_MET     | Proposal has fewer than the required minimum reviews     |
| u1015      | ERR_INVALID_INPUT           | Input validation failed (e.g., empty title)              |

---

## Security Notes

- **Immutable Administrator:** The `CONTRACT_OWNER` is set to `tx-sender` at contract deployment and cannot be changed. Exercise caution when selecting the deploying wallet, as this address will have exclusive control over subsidy distribution.

- **No Upgradability:** Clarity contracts on Stacks are immutable once deployed. All governance parameters (voting duration, approval threshold, minimum reviews, score bounds) are compile-time constants and cannot be modified post-deployment.

- **Integer Arithmetic:** The contract uses unsigned integer division for percentage calculations. Due to Clarity's integer-only arithmetic, approval percentages are truncated (floored), which slightly favors rejection in edge cases. For example, 3 votes for out of 5 total yields `(3 * 100) / 5 = 60`, which meets the 60% threshold exactly.

- **Single-Vote Enforcement:** The `votes` map enforces one vote per member per proposal at the protocol level. Duplicate votes are rejected with `ERR_ALREADY_VOTED`.

- **Self-Review Prevention:** The contract explicitly prevents proposal authors from reviewing their own submissions, maintaining peer review integrity.

- **Treasury Security:** STX transfers are executed using `as-contract`, meaning the contract itself holds custody of treasury funds. Only the contract owner can initiate outbound transfers via `distribute-subsidy`, and only for proposals that have been approved and not yet funded.

- **No Re-Entrancy Risk:** Clarity's execution model does not permit re-entrancy. All state mutations are atomic within a single transaction.

- **Block Height Dependence:** Voting windows are measured in Stacks block heights. Block times can vary, so the 144-block voting window approximates but does not guarantee exactly 24 hours.

- **Devnet Mnemonics:** The mnemonics in `settings/Devnet.toml` are for local development only. Never use devnet mnemonics on testnet or mainnet. Replace all mnemonic values in `Testnet.toml` and `Mainnet.toml` with securely generated keys before deployment.

- **Input Validation:** The contract validates that titles are non-empty, funding amounts are positive, and review scores fall within the 1--100 range. However, description content is not validated beyond the 256-character length limit imposed by the type system.

- **Proposal Finalization:** Anyone can call `finalize-proposal` after the voting period ends. This is by design -- it allows permissionless settlement of proposal outcomes without depending on a single party.

---

## License

ISC
