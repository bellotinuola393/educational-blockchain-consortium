# Development branch: Add governance and infrastructure contracts

## Summary
This PR introduces two core smart contracts for the Educational Blockchain Consortium:

- multi-institutional-collaboration-and-governance.clar: Implements institution onboarding, proposal submission, voting, and governance finalization.
- shared-infrastructure-and-cost-optimization.clar: Implements resource registration, allocation, usage tracking, account balances, payments, and periodic settlements.

## Details
- Clear separation of concerns: governance vs. infrastructure.
- No cross-contract calls or trait usage.
- Logical, syntactically valid Clarity code (>150 LOC each) with robust data models (maps and vars) and read-only views.
- Defensive checks for authorization, state transitions, and parameter validation.
- Contracts pass clarinet check.

## Testing
- Validated with `clarinet check`.
- Scaffolded test files are included for future unit tests (vitest/clarinet-js).

## Risks & Considerations
- Parameter values (e.g., voting period, cost units) are configurable constants and may need tuning in production.
- Warnings from `clarinet check` are due to untrusted inputs by design; these can be suppressed or handled in tests.
- Economic parameters (COST_PER_UNIT, ROI) require governance decisions.

## Rollout Plan
- Deploy to testnet after merging to main.
- Observe metrics and iterate on constants.

## Checklist
- [x] Contracts compile successfully
- [x] README present on main branch
- [x] No cross-contract calls or trait usage
- [x] PR description written separately from README

