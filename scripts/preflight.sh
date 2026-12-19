#!/usr/bin/env bash
set -euo pipefail

: "${GENLAYER_NETWORK_PRESET:=studionet}"
: "${GENLAYER_CHAIN_ID:=61999}"
: "${SETTLEMENT_MODE:=evaluation}"
: "${GENLAYER_INTELLIGENT_CONTRACT_ADDRESS:?Set GENLAYER_INTELLIGENT_CONTRACT_ADDRESS}"

test "$GENLAYER_NETWORK_PRESET" = "studionet"
test "$GENLAYER_CHAIN_ID" = "61999"
test "$SETTLEMENT_MODE" = "evaluation"
for value in "$GENLAYER_INTELLIGENT_CONTRACT_ADDRESS"; do
  case "$value" in 0x????????????????????????????????????????) ;; *) echo "invalid address: $value" >&2; exit 1;; esac
done

echo "Preflight passed for Studionet (chain 61999)."
echo "No deployment or transaction was submitted."
echo "Evaluation-only mode: settlement contract addresses are intentionally not required or used."
