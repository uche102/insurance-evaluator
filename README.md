# Insurance Evaluator

An end-to-end MVP for parametric crop insurance whose claim decision is made by a GenLayer Intelligent Contract and whose funds are protected by Solidity contracts.

## Architecture

```text
Farmer wallet -> React dashboard -> TypeScript API/relayer
                                  |-> EVM PolicyManager / ClaimsRegistry / PayoutVault
                                  `-> GenLayer ClaimEvaluator (consensus-critical web evidence)
GenLayer finalized external message -> ClaimsRegistry.receiveGenLayerDecision -> PayoutVault.payout
```

Studionet is evaluation-only. The backend submits the five `evaluate` arguments, waits for finalization, and then reads the stored `get_decision(claim_id)` result. An approved evaluation is not a payout authorization; no registry, Ghost, EVM, or payout operation is performed on Studionet.

## Current status

This repository is a deployment-preparation build. No network deployment or transaction is performed by the repository. The Intelligent Contract uses the documented web and custom validator primitives, and the EVM contracts now expose a ghost-only decision receiver. Production payout authorization remains blocked until the pinned GenLayer release exposes an authenticated protocol decision identifier to the IC message path; the project does not substitute an EOA signature or backend attestation.

See [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md), [.env.example](.env.example), and [docs/DEPLOYMENT.md](docs/DEPLOYMENT.md).

## Quick start

```bash
cd contracts && forge test
cd ../backend && npm install && npm test
cd ../frontend && npm install && npm run dev
```

Real GenLayer execution requires a deployed Intelligent Contract, its verified Ghost address, a pinned `genlayer-js`/RPC configuration, funded fees, and configured evidence URLs. Studionet (`chainId=61999`, `https://studio.genlayer.com/api`) is supported here for evaluation-only operation. Studionet does not implement the EVM contract interface/Ghost delivery required for payout settlement, so payout execution is disabled and claims cannot be shown as paid. Use a separately verified settlement-capable GenLayer environment for the full EVM path. Run `scripts/preflight.sh` after supplying evaluation deployment values; it performs validation only.
