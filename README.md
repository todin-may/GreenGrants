# GreenGrants

GreenGrants is a decentralized grant management protocol built on the Stacks blockchain. It enables transparent environmental research funding through community-driven governance, structured proposal submission, on-chain voting, and milestone-tracked fund disbursement. Every step of the grant lifecycle, from initial treasury deposit to final payment release, is enforced by smart contract logic with no intermediaries.

---

## Table of Contents

- [Features](#features)
- [Technical Specifications](#technical-specifications)
- [How It Works](#how-it-works)
- [Installation](#installation)
- [Usage Examples](#usage-examples)
- [Contract Functions](#contract-functions)
  - [Public Functions](#public-functions)
  - [Read-Only Functions](#read-only-functions)
- [Data Structures](#data-structures)
- [Error Codes](#error-codes)
- [Governance Parameters](#governance-parameters)
- [Deployment Guide](#deployment-guide)
- [Security Notes](#security-notes)

---

## Features

- **Open Treasury**: Any principal can contribute STX directly to the contract treasury to fund environmental research grants.
- **Permissionless Proposal Submission**: Any Stacks address may submit a grant proposal specifying a title, description, requested funding amount, number of milestones, and voting duration.
- **Community Voting**: Token holders vote for or against proposals within a configurable block-height window. Each address receives exactly one vote per proposal.
- **Quorum and Threshold Enforcement**: A proposal passes only when a minimum number of votes is cast (quorum) and at least 60% of those votes are in favour.
- **Admin-Controlled Funding Approval**: After a proposal passes, the contract owner reserves the required STX from the treasury, moving the proposal into the funded state.
- **Milestone-Based Disbursement**: Funding is split across up to ten milestones. The grantee signals completion of each milestone; the admin then verifies and releases the corresponding STX directly to the grantee.
- **Automatic Completion Tracking**: Once the final milestone is verified and paid, the proposal status automatically advances to COMPLETED.
- **Transparent Fund Accounting**: On-chain variables track the total treasury balance and the portion already reserved for active grants, so available funds are always auditable.

---

## Technical Specifications

| Property            | Value                          |
|---------------------|--------------------------------|
| Blockchain          | Stacks                         |
| Smart Contract Lang | Clarity 3                      |
| Epoch               | Latest                         |
| Toolchain           | Clarinet                       |
| Test Framework      | Vitest (TypeScript)            |
| STX Denomination    | microSTX (1 STX = 1,000,000 uSTX) |
| Min Quorum          | 5 votes                        |
| Approval Threshold  | 60% yes-votes                  |
| Max Milestones      | 10 per proposal                |

---

## How It Works

The contract enforces a strict seven-step lifecycle for every grant:

```
1. deposit-to-treasury   Anyone funds the contract treasury with STX.

2. submit-proposal       A researcher submits a proposal with a title,
                         description, requested amount, milestone count,
                         and voting period (in blocks).

3. vote                  Community members vote yes or no during the
                         voting window. One vote per address, enforced
                         on-chain.

4. finalize-proposal     After the voting window closes, anyone calls
                         this function to record the outcome (PASSED or
                         REJECTED) based on quorum and threshold rules.

5. fund-proposal         The contract owner verifies the treasury has
                         sufficient available funds and reserves the
                         grant amount, moving the proposal to FUNDED.

6. complete-milestone    The grantee (original proposer) signals that
                         a specific milestone's deliverable is ready for
                         review.

7. verify-milestone      The contract owner confirms the work, releases
                         the milestone's STX to the grantee, and
                         advances the proposal to COMPLETED when the
                         last milestone is paid.
```

---

## Installation

### Prerequisites

- [Clarinet](https://docs.hiro.so/clarinet) v2.x or later
- [Node.js](https://nodejs.org/) v18 or later (for tests)
- [npm](https://www.npmjs.com/) v9 or later

### Setup

```bash
# Clone the repository
git clone <repository-url>
cd GreenGrants

# Enter the contract directory
cd GreenGrants_contract

# Install JavaScript test dependencies
npm install

# Verify the contract compiles without errors
clarinet check
```

### Running Tests

```bash
# Run the full test suite
npm test

# Or use clarinet's built-in test runner
clarinet test
```

### Starting the Local REPL

```bash
clarinet console
```

---

## Usage Examples

All examples use the Clarinet console or a compatible Stacks transaction library such as `@stacks/transactions`.

### Deposit Funds to the Treasury

```clarity
;; Deposit 500 STX (500,000,000 microSTX) to the grant treasury
(contract-call? .GreenGrants deposit-to-treasury u500000000)
```

### Submit a Grant Proposal

```clarity
;; Submit a proposal for ocean plastic research
;; - 3 milestones, each receives approximately 33,333,333 uSTX
;;   (the last milestone absorbs the 1 uSTX remainder)
;; - Voting window: 1440 blocks (~10 days on Stacks mainnet)
(contract-call? .GreenGrants submit-proposal
  "Ocean Plastic Remediation Study"
  u"Research project targeting microplastic accumulation in coastal ecosystems."
  u100000000
  u3
  u1440)
;; Returns: (ok u1)  -- the new proposal ID
```

### Vote on a Proposal

```clarity
;; Vote in favour of proposal #1
(contract-call? .GreenGrants vote u1 true)

;; Vote against proposal #1
(contract-call? .GreenGrants vote u1 false)
```

### Finalize a Proposal (After Voting Closes)

```clarity
;; Resolve outcome of proposal #1 once its end-block has passed
(contract-call? .GreenGrants finalize-proposal u1)
;; Returns: (ok true)
```

### Fund an Approved Proposal (Admin Only)

```clarity
;; Reserve treasury funds for passed proposal #1
(contract-call? .GreenGrants fund-proposal u1)
;; Returns: (ok true)
```

### Complete a Milestone (Grantee)

```clarity
;; Mark milestone 0 (first milestone) of proposal #1 as complete
(contract-call? .GreenGrants complete-milestone u1 u0)
;; Returns: (ok true)
```

### Verify and Release a Milestone (Admin Only)

```clarity
;; Verify milestone 0 of proposal #1 and release its STX to the grantee
(contract-call? .GreenGrants verify-milestone u1 u0)
;; Returns: (ok <milestone-amount-in-uSTX>)
```

### Query the Treasury

```clarity
;; Get total STX balance held by the contract
(contract-call? .GreenGrants get-treasury-balance)

;; Get STX available for new grants (total minus reserved)
(contract-call? .GreenGrants get-available-funds)
```

### Read Proposal Data

```clarity
;; Fetch the full record for proposal #1
(contract-call? .GreenGrants get-proposal u1)

;; Fetch milestone 2 of proposal #1
(contract-call? .GreenGrants get-milestone u1 u2)

;; Check whether a specific address has voted on proposal #1
(contract-call? .GreenGrants get-vote u1 'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7)

;; Get the total number of proposals ever submitted
(contract-call? .GreenGrants get-proposal-count)
```

---

## Contract Functions

### Public Functions

#### `deposit-to-treasury`

Transfers STX from the caller into the contract treasury. Anyone may call this function.

| Parameter | Type   | Description                  |
|-----------|--------|------------------------------|
| `amount`  | `uint` | Amount of microSTX to deposit |

Returns `(ok true)` on success. Fails with `ERR-INVALID-AMOUNT` if `amount` is zero.

---

#### `submit-proposal`

Creates a new grant proposal. Voting begins immediately at the current block height.

| Parameter        | Type              | Description                                          |
|------------------|-------------------|------------------------------------------------------|
| `title`          | `string-ascii 100`| Human-readable proposal title (non-empty)            |
| `description`    | `string-utf8 500` | Detailed description of the research initiative      |
| `funding-amount` | `uint`            | Total microSTX requested                             |
| `milestone-count`| `uint`            | Number of milestones (1 to 10)                       |
| `voting-period`  | `uint`            | Duration of the voting window in Stacks blocks       |

Returns `(ok <proposal-id>)` where `proposal-id` is the new proposal's unique identifier.

Milestone funds are distributed evenly across milestones. Any remainder from integer division is added to the final milestone.

Fails with:
- `ERR-INVALID-AMOUNT` if `funding-amount` is zero
- `ERR-INVALID-INPUT` if `milestone-count` is zero or exceeds 10, `voting-period` is zero, or `title` is empty

---

#### `vote`

Casts a vote on an active proposal. Each address may vote exactly once per proposal.

| Parameter     | Type   | Description                             |
|---------------|--------|-----------------------------------------|
| `proposal-id` | `uint` | ID of the proposal to vote on           |
| `support`     | `bool` | `true` for yes, `false` for no          |

Returns `(ok true)` on success.

Fails with:
- `ERR-PROPOSAL-NOT-FOUND` if the proposal ID does not exist
- `ERR-WRONG-STATUS` if the proposal is not in ACTIVE status
- `ERR-VOTING-CLOSED` if the current block height exceeds the proposal's `end-block`
- `ERR-ALREADY-VOTED` if the caller has already voted on this proposal

---

#### `finalize-proposal`

Resolves a proposal's outcome after its voting window has closed. Anyone may call this function. The proposal is marked PASSED if:

- Total votes cast (yes + no) is greater than or equal to `MIN-QUORUM` (5), **and**
- Yes votes represent at least `APPROVAL-THRESHOLD` percent (60%) of total votes.

Otherwise the proposal is marked REJECTED.

| Parameter     | Type   | Description                        |
|---------------|--------|------------------------------------|
| `proposal-id` | `uint` | ID of the proposal to finalize     |

Returns `(ok true)` on success.

Fails with:
- `ERR-PROPOSAL-NOT-FOUND` if the proposal ID does not exist
- `ERR-WRONG-STATUS` if the proposal is not in ACTIVE status
- `ERR-VOTING-ACTIVE` if the voting window has not yet closed (current block is not past `end-block`)

---

#### `fund-proposal`

**Admin only.** Reserves treasury STX for a PASSED proposal, moving it to FUNDED status.

| Parameter     | Type   | Description                       |
|---------------|--------|-----------------------------------|
| `proposal-id` | `uint` | ID of the proposal to fund        |

Returns `(ok true)` on success.

Fails with:
- `ERR-NOT-AUTHORIZED` if the caller is not the contract owner
- `ERR-PROPOSAL-NOT-FOUND` if the proposal ID does not exist
- `ERR-WRONG-STATUS` if the proposal is not in PASSED status
- `ERR-INSUFFICIENT-FUNDS` if the treasury does not have enough unreserved STX

---

#### `complete-milestone`

**Grantee only.** Signals that a specific milestone's work is complete and ready for admin review.

| Parameter         | Type   | Description                               |
|-------------------|--------|-------------------------------------------|
| `proposal-id`     | `uint` | ID of the funded proposal                 |
| `milestone-index` | `uint` | Zero-based index of the milestone (0 – 9) |

Returns `(ok true)` on success.

Fails with:
- `ERR-NOT-AUTHORIZED` if the caller is not the original proposer
- `ERR-PROPOSAL-NOT-FOUND` if the proposal ID does not exist
- `ERR-WRONG-STATUS` if the proposal is not in FUNDED status
- `ERR-MILESTONE-NOT-FOUND` if the milestone index does not exist
- `ERR-MILESTONE-DONE` if the milestone was already marked complete

---

#### `verify-milestone`

**Admin only.** Verifies a completed milestone and transfers its allocated STX to the grantee. If this is the final milestone, the proposal status advances to COMPLETED.

| Parameter         | Type   | Description                               |
|-------------------|--------|-------------------------------------------|
| `proposal-id`     | `uint` | ID of the funded proposal                 |
| `milestone-index` | `uint` | Zero-based index of the milestone to release |

Returns `(ok <milestone-amount>)` with the number of microSTX released.

Fails with:
- `ERR-NOT-AUTHORIZED` if the caller is not the contract owner
- `ERR-PROPOSAL-NOT-FOUND` if the proposal ID does not exist
- `ERR-WRONG-STATUS` if the proposal is not in FUNDED status
- `ERR-MILESTONE-NOT-FOUND` if the milestone index does not exist
- `ERR-MILESTONE-INCOMPLETE` if the grantee has not yet marked the milestone complete
- `ERR-ALREADY-RELEASED` if the milestone funds have already been released

---

### Read-Only Functions

#### `get-proposal`

Returns the full proposal record for a given ID, or `none` if it does not exist.

```clarity
(get-proposal (proposal-id uint))
;; Returns: (optional { title, description, proposer, funding-amount, start-block,
;;                      end-block, yes-votes, no-votes, status, milestone-count,
;;                      milestones-completed, amount-released })
```

---

#### `get-milestone`

Returns the milestone record for a specific proposal and milestone index, or `none` if not found.

```clarity
(get-milestone (proposal-id uint) (milestone-index uint))
;; Returns: (optional { amount, completed, verified, released })
```

---

#### `get-vote`

Returns the vote record for a specific voter on a proposal, or `none` if the voter has not voted.

```clarity
(get-vote (proposal-id uint) (voter principal))
;; Returns: (optional { support: bool })
```

---

#### `get-treasury-balance`

Returns the total STX balance (in microSTX) currently held by the contract.

```clarity
(get-treasury-balance)
;; Returns: uint
```

---

#### `get-available-funds`

Returns the unreserved STX balance (total treasury minus funds already committed to FUNDED proposals).

```clarity
(get-available-funds)
;; Returns: uint
```

---

#### `get-proposal-count`

Returns the total number of proposals ever submitted (equivalent to the highest proposal ID issued).

```clarity
(get-proposal-count)
;; Returns: uint
```

---

## Data Structures

### Proposal Record

Stored in the `proposals` map, keyed by `{ proposal-id: uint }`.

| Field                 | Type               | Description                                       |
|-----------------------|--------------------|---------------------------------------------------|
| `title`               | `string-ascii 100` | Short title of the proposal                       |
| `description`         | `string-utf8 500`  | Full description of the research initiative       |
| `proposer`            | `principal`        | Address of the submitting researcher (grantee)    |
| `funding-amount`      | `uint`             | Total microSTX requested                          |
| `start-block`         | `uint`             | Block height at which voting opened               |
| `end-block`           | `uint`             | Block height at which voting closes               |
| `yes-votes`           | `uint`             | Number of yes votes cast                          |
| `no-votes`            | `uint`             | Number of no votes cast                           |
| `status`              | `uint`             | Current lifecycle status (see status codes below) |
| `milestone-count`     | `uint`             | Total number of milestones                        |
| `milestones-completed`| `uint`             | Number of milestones verified and paid            |
| `amount-released`     | `uint`             | Total microSTX paid to the grantee so far         |

### Proposal Status Codes

| Code | Constant          | Meaning                                      |
|------|-------------------|----------------------------------------------|
| `0`  | `STATUS-ACTIVE`   | Voting window is open                        |
| `1`  | `STATUS-PASSED`   | Voting passed; awaiting admin funding approval |
| `2`  | `STATUS-REJECTED` | Proposal did not meet quorum or threshold    |
| `3`  | `STATUS-FUNDED`   | Funds reserved; milestones in progress       |
| `4`  | `STATUS-COMPLETED`| All milestones verified and paid out         |

### Milestone Record

Stored in the `milestones` map, keyed by `{ proposal-id: uint, milestone-index: uint }`.

| Field       | Type   | Description                                               |
|-------------|--------|-----------------------------------------------------------|
| `amount`    | `uint` | microSTX allocated to this milestone                      |
| `completed` | `bool` | `true` after the grantee calls `complete-milestone`       |
| `verified`  | `bool` | `true` after the admin calls `verify-milestone`           |
| `released`  | `bool` | `true` after the STX transfer to the grantee is executed  |

### Vote Record

Stored in the `votes` map, keyed by `{ proposal-id: uint, voter: principal }`.

| Field     | Type   | Description                       |
|-----------|--------|-----------------------------------|
| `support` | `bool` | `true` for yes, `false` for no    |

---

## Error Codes

| Code   | Constant                  | Trigger Condition                                                     |
|--------|---------------------------|-----------------------------------------------------------------------|
| `u100` | `ERR-NOT-AUTHORIZED`      | Caller is not the contract owner when an admin action is required     |
| `u101` | `ERR-PROPOSAL-NOT-FOUND`  | The specified `proposal-id` does not exist                            |
| `u102` | `ERR-VOTING-CLOSED`       | Current block height is past the proposal's `end-block`               |
| `u103` | `ERR-ALREADY-VOTED`       | The caller has already voted on this proposal                         |
| `u104` | `ERR-VOTING-ACTIVE`       | Voting window has not closed yet; cannot finalize                     |
| `u105` | `ERR-WRONG-STATUS`        | Proposal is not in the expected status for the requested action       |
| `u106` | `ERR-INVALID-AMOUNT`      | A required amount parameter is zero                                   |
| `u107` | `ERR-MILESTONE-NOT-FOUND` | The specified `milestone-index` does not exist for the proposal       |
| `u108` | `ERR-MILESTONE-DONE`      | Grantee already marked this milestone complete                        |
| `u109` | `ERR-INSUFFICIENT-FUNDS`  | Available treasury balance is less than the proposal's funding amount |
| `u110` | `ERR-INVALID-INPUT`       | A required parameter (title, milestone count, voting period) is invalid |
| `u111` | `ERR-ALREADY-RELEASED`    | Milestone funds have already been transferred to the grantee          |
| `u112` | `ERR-MILESTONE-INCOMPLETE`| Admin attempted to verify a milestone the grantee has not completed   |

---

## Governance Parameters

These constants are defined at the top of `GreenGrants.clar` and cannot be changed after deployment without redeploying the contract.

| Constant             | Value | Description                                                    |
|----------------------|-------|----------------------------------------------------------------|
| `MIN-QUORUM`         | `5`   | Minimum total votes required for a valid result                |
| `APPROVAL-THRESHOLD` | `60`  | Percentage of yes-votes required for a proposal to pass        |
| `MAX-MILESTONES`     | `10`  | Maximum number of milestones allowed per proposal              |

---

## Deployment Guide

### Deploying to Devnet (Local)

1. Start the local Clarinet devnet:

   ```bash
   cd GreenGrants_contract
   clarinet devnet start
   ```

2. In a separate terminal, deploy the contract to devnet:

   ```bash
   clarinet deployments apply --devnet
   ```

3. Interact with the deployed contract via the Clarinet console:

   ```bash
   clarinet console
   ```

### Deploying to Testnet

1. Configure your testnet account in `settings/Testnet.toml`. Add your mnemonic under `[accounts.deployer]`.

2. Generate a deployment plan:

   ```bash
   clarinet deployments generate --testnet --low-cost
   ```

3. Apply the deployment:

   ```bash
   clarinet deployments apply --testnet
   ```

4. Verify the deployment on the [Stacks Testnet Explorer](https://explorer.hiro.so/?chain=testnet).

### Deploying to Mainnet

1. Configure your mainnet account in `settings/Mainnet.toml`. Ensure the deployer account holds sufficient STX for transaction fees.

2. Generate a mainnet deployment plan and review it carefully:

   ```bash
   clarinet deployments generate --mainnet
   ```

3. Apply the deployment:

   ```bash
   clarinet deployments apply --mainnet
   ```

4. Verify the deployment on the [Stacks Mainnet Explorer](https://explorer.hiro.so/).

5. Record the deployed contract address for all future interaction.

> **Note**: The deployer address becomes the permanent `CONTRACT-OWNER`. This address is the only principal authorised to call `fund-proposal` and `verify-milestone`. Keep its private key secure.

---

## Security Notes

**Single Admin Key**
The contract owner is set to `tx-sender` at deploy time and is immutable. Loss of the owner's private key means `fund-proposal` and `verify-milestone` can never be called again, permanently locking any reserved funds. Secure the deploying wallet with hardware-level key management.

**No Multisig or Timelock**
Admin actions (`fund-proposal`, `verify-milestone`) are controlled by a single principal with no time delay. Consider deploying behind a multisig contract (e.g., a Stacks DAO contract) if decentralised governance of the admin role is required.

**Governance Sybil Resistance**
Voting is one address, one vote. There is no token-weighting or staking requirement. A single actor who controls many wallets can accumulate disproportionate voting power. Integrate an off-chain allowlist or token gate if Sybil resistance is critical.

**Integer Arithmetic**
Clarity uses unsigned integer arithmetic. Milestone amounts are computed via integer division; the remainder is assigned to the last milestone rather than being discarded. Proposals with `funding-amount` values that do not divide evenly will have one milestone that is slightly larger than the others.

**Block-Based Timing**
Voting windows are specified in Stacks blocks, not wall-clock time. Stacks mainnet targets approximately one block per 10 minutes, making 1,440 blocks roughly 10 days. Block times can vary; do not rely on exact wall-clock durations.

**Re-entrancy**
Clarity is not susceptible to re-entrancy in the traditional sense because inter-contract calls do not allow state mutation after a `try!` returns control. The `verify-milestone` function transfers STX before updating state variables, which is safe under Clarity's post-condition and execution model.

**Treasury Exposure**
The contract holds all treasury funds in a single pool. Anyone can contribute; only the admin can allocate. Ensure the contract address and its balance are monitored continuously.

**Audit Status**
This contract has not undergone a third-party security audit. Conduct a formal audit before deploying to mainnet with significant funds.

---

## License

This project is provided as-is. See the repository for licensing details.
