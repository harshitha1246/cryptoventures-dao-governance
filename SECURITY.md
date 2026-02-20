# Security Considerations

## Threats and Mitigations

### Reentrancy during execution
- Mitigation: `ReentrancyGuard` on `execute`.
- Execution state set before external treasury call.

### Unauthorized privileged actions
- Mitigation: OpenZeppelin `AccessControl` roles for proposer/voter/executor/guardian/admin.

### Fast malicious governance execution
- Mitigation: category timelock + grace period + guardian cancellation.

### Proposal spam
- Mitigation: proposal creation requires minimum weighted voting power and proposer role.

### Whale dominance
- Mitigation: square-root weighted voting power.

### Delegation abuse / loops
- Mitigation: per-proposal delegation loop checks and one-way vote receipt locking.

### Double vote / double execute
- Mitigation: vote receipts with `hasVoted`, proposal flags for `queued/executed/canceled`.

### Insufficient category funds
- Mitigation: checked at proposal creation and transfer execution.

## Operational Recommendations

- Use multisig for `DEFAULT_ADMIN_ROLE` and `GUARDIAN_ROLE` in production.
- Add on-chain monitoring for queued proposals approaching execution ETA.
- Consider snapshot-based stake checkpoints for flash-loan resistance in production versions.
