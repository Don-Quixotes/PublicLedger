# PublicLedger

A Clarity smart contract for participatory budgeting on the Stacks blockchain. PublicLedger enables residents to rank local spending priorities and project proposals through weighted voting within structured budget cycles.

## Overview

PublicLedger provides a transparent, on-chain system for community-driven budget allocation. Administrators create budget cycles with defined funding pools, community members submit project proposals, and residents cast ranked votes to determine spending priorities. Votes are weighted by rank position, producing a scored list of proposals that reflects collective priorities.

## Features

- **Budget Cycle Management**: Create time-bound budget cycles with defined total funding amounts and block-based durations.
- **Proposal Submission**: Any community member can submit project proposals during the active phase of a cycle, specifying a title, description, and requested funding amount.
- **Ranked Voting**: Residents rank their top 3 proposals per cycle. Rankings are converted to weighted scores (Rank 1 = 10 points, Rank 2 = 9 points, Rank 3 = 8 points).
- **Phased Lifecycle**: Each cycle moves through three phases -- Active (proposal submission), Voting (ranked vote casting), and Finalized (results locked).
- **Admin Controls**: Role-based access for cycle creation, phase transitions, and finalization. The contract owner can add or remove admins.
- **Duplicate Prevention**: Voters can only vote once per cycle, and all three ranked proposals must be distinct.
- **On-Chain Transparency**: All proposals, votes, scores, and cycle metadata are stored on-chain and queryable by anyone.

## Architecture

### Cycle Lifecycle

```
ACTIVE (u1) --> VOTING (u2) --> FINALIZED (u3)
```

1. **Active**: Admin creates the cycle. Community members submit proposals (up to 50 per cycle).
2. **Voting**: Admin opens voting. Residents cast ranked votes for 3 proposals.
3. **Finalized**: Admin finalizes the cycle after the end block is reached. Results are permanently recorded.

### Scoring System

Each voter ranks 3 proposals. Scores are calculated using the formula:

```
score = MAX_RANKS - rank + 1
```

| Rank Position | Points Awarded |
|---------------|----------------|
| 1 (highest)   | 10             |
| 2             | 9              |
| 3             | 8              |

A proposal's total score is the sum of all weighted votes it receives across all voters.

## Contract Functions

### Administrative Functions

#### `add-admin`

```clarity
(define-public (add-admin (new-admin principal)))
```

Grants admin privileges to a new principal. Caller must be an existing admin or the contract owner.

**Parameters:**
- `new-admin`: The principal to grant admin rights to.

**Returns:** `(ok true)` on success.

**Errors:**
- `ERR-NOT-AUTHORIZED (u100)`: Caller is not an admin.

---

#### `remove-admin`

```clarity
(define-public (remove-admin (admin-to-remove principal)))
```

Revokes admin privileges from a principal. Only the contract owner can remove admins.

**Parameters:**
- `admin-to-remove`: The principal to revoke admin rights from.

**Returns:** `(ok true)` on success.

**Errors:**
- `ERR-NOT-AUTHORIZED (u100)`: Caller is not the contract owner.

---

### Cycle Management Functions

#### `create-cycle`

```clarity
(define-public (create-cycle
    (title (string-ascii 64))
    (description (string-ascii 256))
    (total-budget uint)
    (duration-blocks uint)))
```

Creates a new budget cycle. The cycle begins at the current block height and ends after the specified duration. Only admins can create cycles.

**Parameters:**
- `title`: Name of the budget cycle (1-64 ASCII characters).
- `description`: Description of the cycle purpose (up to 256 ASCII characters).
- `total-budget`: Total funding available in the cycle (must be greater than 0).
- `duration-blocks`: Number of Stacks blocks the cycle remains open.

**Returns:** `(ok uint)` containing the new cycle ID.

**Errors:**
- `ERR-NOT-AUTHORIZED (u100)`: Caller is not an admin.
- `ERR-INVALID-BUDGET (u108)`: Budget is zero.
- `ERR-INVALID-TITLE (u109)`: Title is empty.

---

#### `open-voting`

```clarity
(define-public (open-voting (cycle-id uint)))
```

Transitions a cycle from the Active phase (proposal submission) to the Voting phase. Only admins can open voting.

**Parameters:**
- `cycle-id`: The ID of the cycle to advance.

**Returns:** `(ok true)` on success.

**Errors:**
- `ERR-CYCLE-NOT-FOUND (u101)`: Cycle does not exist.
- `ERR-NOT-AUTHORIZED (u100)`: Caller is not an admin.
- `ERR-CYCLE-NOT-ACTIVE (u102)`: Cycle is not in the Active phase.

---

#### `finalize-cycle`

```clarity
(define-public (finalize-cycle (cycle-id uint)))
```

Finalizes a cycle after its end block has been reached. Locks all results permanently. Only admins can finalize.

**Parameters:**
- `cycle-id`: The ID of the cycle to finalize.

**Returns:** `(ok true)` on success.

**Errors:**
- `ERR-CYCLE-NOT-FOUND (u101)`: Cycle does not exist.
- `ERR-NOT-AUTHORIZED (u100)`: Caller is not an admin.
- `ERR-CYCLE-NOT-ACTIVE (u102)`: Cycle is not in the Voting phase.
- `ERR-CYCLE-NOT-ENDED (u110)`: Current block height has not reached the cycle's end block.

---

### Proposal Functions

#### `submit-proposal`

```clarity
(define-public (submit-proposal
    (cycle-id uint)
    (title (string-ascii 64))
    (description (string-ascii 256))
    (requested-amount uint)))
```

Submits a project proposal to an active budget cycle. Any principal can submit proposals during the Active phase.

**Parameters:**
- `cycle-id`: The budget cycle to submit the proposal to.
- `title`: Name of the proposed project (1-64 ASCII characters).
- `description`: Details of the proposal (up to 256 ASCII characters).
- `requested-amount`: Funding requested (must be greater than 0 and at most the cycle's total budget).

**Returns:** `(ok uint)` containing the new proposal ID.

**Errors:**
- `ERR-CYCLE-NOT-FOUND (u101)`: Cycle does not exist.
- `ERR-CYCLE-NOT-ACTIVE (u102)`: Cycle is not in the Active phase.
- `ERR-PROPOSAL-LIMIT-REACHED (u107)`: Cycle already has 50 proposals.
- `ERR-INVALID-BUDGET (u108)`: Requested amount is zero or exceeds the cycle budget.
- `ERR-INVALID-TITLE (u109)`: Title is empty.

---

### Voting Functions

#### `cast-ranked-vote`

```clarity
(define-public (cast-ranked-vote
    (cycle-id uint)
    (rank1-proposal uint)
    (rank2-proposal uint)
    (rank3-proposal uint)))
```

Casts a ranked vote for 3 proposals in a cycle that is in the Voting phase. Each voter may only vote once per cycle. All three proposals must be distinct and must belong to the specified cycle.

**Parameters:**
- `cycle-id`: The budget cycle to vote in.
- `rank1-proposal`: Proposal ID for the voter's top priority (receives 10 points).
- `rank2-proposal`: Proposal ID for the voter's second priority (receives 9 points).
- `rank3-proposal`: Proposal ID for the voter's third priority (receives 8 points).

**Returns:** `(ok true)` on success.

**Errors:**
- `ERR-CYCLE-NOT-FOUND (u101)`: Cycle does not exist.
- `ERR-PROPOSAL-NOT-FOUND (u104)`: One or more proposal IDs are invalid or do not belong to the cycle.
- `ERR-VOTING-CLOSED (u112)`: Cycle is not in the Voting phase.
- `ERR-ALREADY-VOTED (u105)`: Caller has already voted in this cycle.
- `ERR-DUPLICATE-PROPOSAL (u111)`: Two or more ranked proposals are the same.

---

### Read-Only Functions

| Function | Parameters | Returns | Purpose |
|---|---|---|---|
| `get-cycle` | `cycle-id: uint` | `(optional {...})` | Returns full details of a budget cycle. |
| `get-proposal` | `proposal-id: uint` | `(optional {...})` | Returns full details of a proposal. |
| `get-cycle-proposal` | `cycle-id: uint, index: uint` | `(optional {proposal-id: uint})` | Returns the proposal ID at a given index within a cycle. |
| `has-voted` | `cycle-id: uint, voter: principal` | `bool` | Checks whether a voter has voted in a specific cycle. |
| `get-voter-rank` | `cycle-id: uint, voter: principal, rank: uint` | `(optional {proposal-id: uint})` | Returns the proposal a voter placed at a specific rank position. |
| `get-next-cycle-id` | none | `uint` | Returns the next cycle ID that will be assigned. |
| `get-next-proposal-id` | none | `uint` | Returns the next proposal ID that will be assigned. |
| `is-contract-admin` | `who: principal` | `bool` | Checks whether a principal has admin privileges. |
| `get-cycle-status` | `cycle-id: uint` | `(optional uint)` | Returns the numeric status of a cycle (1=Active, 2=Voting, 3=Finalized). |
| `get-cycle-budget` | `cycle-id: uint` | `(optional uint)` | Returns the total budget for a cycle. |
| `get-proposal-results` | `proposal-id: uint` | `(optional {score: uint, votes: uint})` | Returns the accumulated score and vote count for a proposal. |

## Error Reference

| Code | Constant | Description |
|------|----------|-------------|
| u100 | `ERR-NOT-AUTHORIZED` | Caller lacks required permissions. |
| u101 | `ERR-CYCLE-NOT-FOUND` | The specified cycle ID does not exist. |
| u102 | `ERR-CYCLE-NOT-ACTIVE` | The cycle is not in the expected phase. |
| u103 | `ERR-CYCLE-ALREADY-FINALIZED` | The cycle has already been finalized. |
| u104 | `ERR-PROPOSAL-NOT-FOUND` | The specified proposal ID does not exist or does not belong to the cycle. |
| u105 | `ERR-ALREADY-VOTED` | The caller has already voted in this cycle. |
| u106 | `ERR-INVALID-RANK` | The rank value is out of the valid range. |
| u107 | `ERR-PROPOSAL-LIMIT-REACHED` | The cycle has reached the maximum of 50 proposals. |
| u108 | `ERR-INVALID-BUDGET` | The budget or requested amount is invalid. |
| u109 | `ERR-INVALID-TITLE` | The title is empty. |
| u110 | `ERR-CYCLE-NOT-ENDED` | The cycle's end block has not been reached yet. |
| u111 | `ERR-DUPLICATE-PROPOSAL` | Duplicate proposal IDs were provided in a ranked vote. |
| u112 | `ERR-VOTING-CLOSED` | Voting is not open for this cycle. |

## Installation

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) (v2.0 or later)
- [Stacks CLI](https://docs.stacks.co/references/stacks-cli) (for mainnet/testnet deployment)

### Setup

1. Install Clarinet:

```bash
brew install clarinet
```

Or via cargo:

```bash
cargo install clarinet-cli
```

2. Create a new Clarinet project:

```bash
clarinet new public-ledger
cd public-ledger
```

3. Add the contract to your project:

```bash
cp PublicLedger.clar contracts/
```

4. Register the contract in `Clarinet.toml`:

```toml
[contracts.PublicLedger]
path = "contracts/PublicLedger.clar"
clarity_version = 2
epoch = 2.5
```

5. Validate the contract:

```bash
clarinet check
```

6. Launch the interactive console for local testing:

```bash
clarinet console
```

## Testing

### Console Testing

Start the Clarinet console and interact with the contract using test wallets provided by Clarinet:

```clarity
;; Create a budget cycle (as deployer/admin)
(contract-call? .PublicLedger create-cycle "Q1 Infrastructure" "First quarter infrastructure budget" u1000000 u1440)

;; Submit proposals
(contract-call? .PublicLedger submit-proposal u1 "Road Repairs" "Fix potholes on Main Street" u250000)
(contract-call? .PublicLedger submit-proposal u1 "Park Renovation" "Upgrade playground equipment" u150000)
(contract-call? .PublicLedger submit-proposal u1 "Library Expansion" "Add new community room" u300000)

;; Open voting phase
(contract-call? .PublicLedger open-voting u1)

;; Cast a ranked vote
(contract-call? .PublicLedger cast-ranked-vote u1 u1 u3 u2)

;; Check results
(contract-call? .PublicLedger get-proposal-results u1)
(contract-call? .PublicLedger get-proposal-results u2)
(contract-call? .PublicLedger get-proposal-results u3)
```

### Unit Tests

Create test files in the `tests/` directory using the Clarinet testing framework:

```bash
clarinet test
```

## Deployment

### Testnet Deployment

1. Configure your deployment plan in `settings/Testnet.toml` with your testnet account details.

2. Generate a deployment plan:

```bash
clarinet deployments generate --testnet
```

3. Apply the deployment:

```bash
clarinet deployments apply --testnet
```

### Mainnet Deployment

1. Configure your deployment plan in `settings/Mainnet.toml` with your mainnet account details and STX fee parameters.

2. Generate and review the deployment plan:

```bash
clarinet deployments generate --mainnet
```

3. Apply the deployment:

```bash
clarinet deployments apply --mainnet
```

Confirm the transaction on a Stacks block explorer such as [Stacks Explorer](https://explorer.stacks.co) or [Hiro Platform](https://platform.hiro.so).

## Security Considerations

- **Admin Privileges**: Only the contract owner (deployer) can remove admins. Any admin can add new admins, so grant this role carefully.
- **Single Vote Enforcement**: Each principal can only vote once per cycle. There is no mechanism to change or revoke a vote after submission.
- **No Token Gating**: Any principal can submit proposals and vote. If Sybil resistance is required, consider adding token-gating or identity verification in a wrapper contract.
- **No Fund Transfers**: This contract tracks budgets and scores on-chain but does not hold or transfer STX. Fund disbursement must be handled externally or by a separate contract.
- **Immutable Results**: Once a cycle is finalized, proposal scores and vote records cannot be altered.

## License

This project is open source. See the LICENSE file for details.