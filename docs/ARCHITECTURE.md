# Architecture and trust boundaries

Policy terms are written once by the policy manager and become immutable after activation. Claims only reference a policy; claimant-supplied rainfall is stored as an untrusted hint and is never used as the authorization source.

The GenLayer contract independently fetches configured weather URLs in a nondeterministic block. Validators re-run the web operation under strict equality, then deterministic code checks location, timestamp, source freshness/reliability, agreement, and exact policy terms. A structured decision is stored with a hash and expiry. Production should use stable provider responses with signed provenance or an auditable raw-data endpoint.

The EVM registry accepts only the evaluator contract's signed/call-originated decision path, checks the claim/policy binding, status, expiry, policy version, evidence hash, and maximum payout. The vault checks the registry's approved decision and pays once. The relayer has no vault withdrawal role.

## Evidence states

`APPROVED` requires enough independent observations, matching coordinates, timestamps inside the period, fresh sources, and threshold satisfaction. `REJECTED` means reliable evidence shows the trigger is not met. `INSUFFICIENT_EVIDENCE` covers missing, stale, contradictory, malformed, or unverifiable data.

## Development limitation

`backend/src/evidenceProvider.ts` can generate deterministic fixtures for local workflow tests, but marks them `development-only`. It must not be connected to the payout path in production. Use the GenLayer result as authoritative.
