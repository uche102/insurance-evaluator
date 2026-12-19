# Deployment checklist

1. Target GenLayer Studionet for evaluation-only mode: chain ID `61999`, GenLayer RPC `https://studio.genlayer.com/api`, and explorer `https://explorer-studio.genlayer.com`. Do not reuse Clarke/Bradbury chain IDs, RPCs, or addresses.
2. Install the matching `genlayer-js >= 2.2.0` / `genlayer-py >= 0.19.2` release for the selected deployment.
3. Deploy `genlayer/claim_evaluator.py` through the supported GenLayer deployment tooling and record both its Intelligent Contract address and Ghost address.
4. Do not deploy or fund the Solidity settlement contracts as part of Studionet evaluation-only mode. Preserve them for a future settlement-capable network.
5. Configure the backend from `.env.example`; keep all private keys backend-only.
6. Run `scripts/preflight.sh` before any deployment. It performs validation only.
7. The backend generates exactly two historical URLs per policy: Open-Meteo archive and NASA POWER Daily Point, bound to the policy coordinates and UTC dates.
8. Run Solidity, backend, frontend, and Intelligent Contract tests. Then perform a live finalized-message verification before funding the vault.

There is intentionally no automatic deployment script: the exact GenLayer deployment command is version/tooling dependent and must be generated from the installed, pinned SDK/CLI. Studio does not implement full EVM external-message interaction, so this deployment is evaluation-only.

The evaluation path waits for parent finalization and then retrieves `get_decision(claim_id)` through `genlayer-js`. No EVM authorization or payout is inferred from that result.

Important Studionet limitation: the official GenLayer documentation states that EVM contract interaction through `@gl.evm.contract_interface` is not implemented in Studio/Studionet. Therefore the finalized Ghost-to-`InsuranceClaimsRegistry` message required for payout authorization cannot be live-verified or used for production payouts on Studionet. The application runs in evaluation-only mode there: it may evaluate claims and track parent finalization, but it must never show a claim as paid or execute payout. Use a GenLayer network whose documentation explicitly supports finalized external EVM messages for full settlement. Do not substitute an EOA, relayer signature, or backend write.

Studionet evaluation mode does not require an AddressManager or EVM RPC in this application.

There is intentionally no deployment script that submits transactions automatically.
