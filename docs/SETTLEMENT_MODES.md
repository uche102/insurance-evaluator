# Settlement modes

## Studionet evaluation-only

Use:

```text
GENLAYER_NETWORK_PRESET=studionet
GENLAYER_CHAIN_ID=61999
GENLAYER_RPC_URL=https://studio.genlayer.com/api
SETTLEMENT_MODE=evaluation
```

This mode supports Intelligent Contract submission, evidence assessment, and
parent transaction lifecycle tracking. It does not support the EVM contract
interface/Ghost delivery required to call `InsuranceClaimsRegistry`. Payout
execution is disabled and no claim may be represented as paid.

## Full settlement

Full settlement requires a separately verified GenLayer environment that
supports finalized external messages to EVM contracts. It must provide:

- documented finalized external-message execution;
- Ghost `msg.sender` authentication at the Solidity recipient;
- supported EVM contract interaction from Intelligent Contracts;
- protocol finality and appeal-window semantics;
- a documented GenLayer RPC and separate EVM RPC/network configuration.

The existing Solidity contracts remain unchanged for this stage. The registry
must continue to accept decisions only from the configured evaluator Ghost.
Neither the backend nor an EOA may be used as a fallback authorizer.
