# CryptoVentures DAO Governance System

Production-grade DAO governance system for a decentralized investment fund with:

- Weighted voting (square-root stake weighting)
- Proposal lifecycle state machine
- Per-proposal delegation with revocation
- Multi-tier treasury allocations and thresholds
- Timelocked execution + grace period
- Guardian emergency cancellation + pause controls
- Role-based access control (proposer, voter, executor, guardian)

## Architecture

### Contracts

- `contracts/governance/DAOGovernance.sol`
  - proposal creation, voting, delegation, state transitions, queue/execute/cancel
  - role checks (`PROPOSER_ROLE`, `VOTER_ROLE`, `EXECUTOR_ROLE`, `GUARDIAN_ROLE`)
  - timelock and grace period enforcement
- `contracts/governance/VotingPowerCalculator.sol`
  - deterministic square-root voting power calculation
- `contracts/treasury/Treasury.sol`
  - category allocation accounting (60/30/10)
  - spend tracking and guarded transfer execution
- `contracts/interfaces/IGovernance.sol`
- `contracts/interfaces/ITreasury.sol`

### Proposal State Machine

`Pending -> Active -> [Defeated | Succeeded] -> Queued -> [Executed | Canceled | Expired]`

### Category Rules

| Proposal Type | Treasury Allocation | Approval | Quorum | Timelock |
|---|---:|---:|---:|---:|
| HighConviction | 60% | 60% | 40% | 7 days |
| Experimental | 30% | 50% | 25% | 3 days |
| Operational | 10% | 50% | 15% | 1 day |

Operational proposals below `operationalFastTrackLimit` use shorter voting period for faster approvals.

## Setup

### Prerequisites

- Node.js 20+
- npm 10+

### Install

```bash
npm install
```

### Environment

Copy `.env.example` to `.env` and fill values:

```bash
DEPLOYER_PRIVATE_KEY=0x...
RPC_URL=http://127.0.0.1:8545
```

## Compile and Test

```bash
npm run compile
npm run test
```

## Deployment

Start a local node:

```bash
npx hardhat node
```

Deploy contracts:

```bash
npm run deploy:localhost
```

After deploy, export addresses and seed state:

```bash
set GOVERNANCE_ADDRESS=0x... 
set TREASURY_ADDRESS=0x... 
npm run seed:localhost
```

## Usage Examples

### Deposit ETH for voting power

```solidity
governance.deposit{value: 10 ether}();
```

### Create proposal

```solidity
governance.propose(
    ITreasury.ProposalType.Experimental,
    recipient,
    3 ether,
    "Fund early-stage protocol"
);
```

### Delegate (per proposal)

```solidity
governance.delegate(proposalId, delegatee);
governance.delegate(proposalId, address(0)); // revoke
```

### Queue and execute after timelock

```solidity
governance.queue(proposalId);
// wait timelock...
governance.execute(proposalId);
```

## Tests Included

- `test/governance.test.ts` lifecycle, thresholds, edge states (zero-vote, tie)
- `test/voting.test.ts` weighted voting, one-vote rule, delegation and loop protection
- `test/timelock.test.ts` queue, delay enforcement, cancel, expiry
- `test/treasury.test.ts` allocations, over-allocation prevention, insufficient category funds

## Design Decisions and Trade-offs

- **Square-root weighting** reduces whale dominance while keeping stake relevance.
- **Per-proposal delegation** avoids retroactive manipulation and double-spend of voting power.
- **Treasury category accounting** enforces 60/30/10 strategy on-chain.
- **Timelock + guardian** provides security review window and emergency intervention.

## Security Notes

- Uses Solidity `^0.8.24` overflow checks.
- Uses OpenZeppelin `AccessControl`, `Pausable`, `ReentrancyGuard`.
- Follows checks-effects-interactions by marking execution state before treasury transfer.
- Blocks double voting and double execution.
