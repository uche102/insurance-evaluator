#!/usr/bin/env bash
set -euo pipefail
if [[ "${DEPLOY:-0}" != "1" ]]; then echo "Dry run only. Set DEPLOY=1 explicitly to submit deployment transactions."; exec "$(dirname "$0")/preflight.sh"; fi
: "${GENLAYER_NETWORK_PRESET:?Set GENLAYER_NETWORK_PRESET}"
: "${SETTLEMENT_MODE:?Set SETTLEMENT_MODE}"
if [[ "$GENLAYER_NETWORK_PRESET" == "studionet" || "$SETTLEMENT_MODE" != "full" ]]; then echo "Refusing Solidity settlement deployment: Studionet is evaluation-only and does not support the required Ghost-to-EVM contract messages." >&2; exit 1; fi
: "${EVM_RPC_URL:?Set EVM_RPC_URL}"; : "${DEPLOYER_PRIVATE_KEY:?Set DEPLOYER_PRIVATE_KEY}"; : "${PAYOUT_TOKEN_ADDRESS:?Set PAYOUT_TOKEN_ADDRESS}"; : "${EVALUATOR_GHOST_ADDRESS:?Set EVALUATOR_GHOST_ADDRESS}"
cd "$(dirname "$0")/../contracts"
forge build
pm=$(forge create --rpc-url "$EVM_RPC_URL" --private-key "$DEPLOYER_PRIVATE_KEY" src/Insurance.sol:InsurancePolicyManager --json | jq -r .deployedTo)
cr=$(forge create --rpc-url "$EVM_RPC_URL" --private-key "$DEPLOYER_PRIVATE_KEY" src/Insurance.sol:InsuranceClaimsRegistry --constructor-args "$pm" "$EVALUATOR_GHOST_ADDRESS" --json | jq -r .deployedTo)
vault=$(forge create --rpc-url "$EVM_RPC_URL" --private-key "$DEPLOYER_PRIVATE_KEY" src/Insurance.sol:InsurancePayoutVault --constructor-args "$PAYOUT_TOKEN_ADDRESS" "$cr" --json | jq -r .deployedTo)
cast send --rpc-url "$EVM_RPC_URL" --private-key "$DEPLOYER_PRIVATE_KEY" "$cr" "setPayoutVault(address)" "$vault"
echo "POLICY_MANAGER_ADDRESS=$pm"
echo "CLAIMS_REGISTRY_ADDRESS=$cr"
echo "PAYOUT_VAULT_ADDRESS=$vault"
