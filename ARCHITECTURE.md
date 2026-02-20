# Architecture Notes

## Components

1. **DAOGovernance**
   - Records member stakes and voting power.
   - Creates and tracks proposals.
   - Handles voting and per-proposal delegation.
   - Computes proposal outcome from quorum + approval rules.
   - Queues successful proposals with timelock ETA.
   - Executes queued proposals via Treasury.

2. **Treasury**
   - Holds ETH and tracks category spending.
   - Enforces 60/30/10 category allocation limits.
   - Only accepts transfer execution from governance role.

3. **VotingPowerCalculator**
   - Provides deterministic square-root voting power formula.

## Data Flow

1. Member deposits ETH through governance.
2. Governance forwards ETH to treasury and updates stake/voting power.
3. Proposer creates proposal with category and amount.
4. Members vote/delegate during active window.
5. If passed, proposal is queued with category timelock ETA.
6. Executor runs proposal after ETA and before grace expiry.
7. Treasury validates category availability and transfers funds.

## Proposal Outcome Formula

- Participation = `for + against + abstain`
- Quorum check = `participation / totalVotingPower >= quorumThreshold`
- Approval check = `for / totalCast >= approvalThreshold` and `for > against`
