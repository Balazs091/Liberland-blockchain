# Sepolia token and membership test deployment

Follow the [build instructions](Build.md) to prepare the dependencies for Solidity 0.9.0.
Use a fresh deployment because the [storage layouts](Gas-and-Storage.md) differ from older builds.

This profile isolates Liberland Merit and membership restrictions. A public deployment requires a funded,
dedicated Sepolia operator and a Sepolia RPC endpoint.

## What this deployment contains

| Component | Purpose in this test environment |
| --- | --- |
| `LiberlandMerit` | The actual fixed-supply token implementation, with 18 decimals and the existing 70 million cap |
| `ConstitutionKernel` | Pins this test environment's registries and controller; temporary setup authority is retired |
| `IdentityRegistry` | Holds exactly three synthetic people and their dummy wallet links |
| `MembershipRegistry` | Stores independent restrictions, stays, resumptions, revocations and expiry |
| `SepoliaMembershipController` | Explicit test-only operator for creating those synthetic restriction scenarios |

The entry point is `scripts/DeploySepoliaFoundation.s.sol:DeploySepoliaFoundation`. It requires Sepolia chain ID
`11155111`. The controller has its own Sepolia-only construction guard. The mainnet token deployment guard and the
existing [Sepolia governance demo](Sepolia-Demo-Deployment.md) remain separate.

This environment does not deploy voting, staking, lending, USDC, a citizenship admission procedure, a recovery
procedure or a disciplinary decision body. A token balance here is liquid test LLM, not active stake or proof of
political rights. Restriction scenarios test storage and execution behaviour; they do not represent real legal
decisions. Real genesis records and final legal procedure tables are not required for these synthetic fixtures.

## Synthetic people, balances and control

The token's fixed test supply is **1,000,000 LLM**. Each of three fixed dummy wallet addresses receives **10,000 LLM**;
the deployment operator retains **970,000 LLM**. No additional LLM can be minted after construction. The amount below
the 70 million cap is deliberate test configuration; unused capacity is permanently unmintable in this contract.

The dummy wallets are deterministic fixture addresses derived from public labels. No private keys are provided or
assumed for them. Their balances make test records visible; they are not ready-made signing accounts. The operator
can transfer reserve LLM to real tester-controlled addresses through the ordinary token `transfer` function.
Those transfers do not create additional synthetic identities or grant membership rights.

The controller's operator is the address derived from `SEPOLIA_FOUNDATION_PRIVATE_KEY`. It can submit only the
controller's named restriction operations for the fixed synthetic subjects. It has no arbitrary call, token mint,
custody or production legal authority. Each operation produces a distinct synthetic receipt commitment; these are
test provenance, not signed legal judgments.

Synthetic identity seeding occurs once while the kernel's temporary setup authority is active. The script then
retires that authority. The controller cannot seed again or rewrite identities after setup retirement. This isolated
kernel has no standing governance router/timelock, so it is not an upgradeable governance deployment; start a fresh
test environment when its deployment configuration must change.

## Prepare the operator environment

Use the repository's pinned Foundry/compiler configuration and a Sepolia-funded test operator. Configure
`SEPOLIA_RPC_URL` and `SEPOLIA_FOUNDATION_PRIVATE_KEY` locally using
[the example configuration](../sepolia-foundation.env.example). `.env.local` is ignored by Git. If it already exists,
merge the needed values instead of replacing it.

```bash
cp -n sepolia-foundation.env.example .env.local
# Edit .env.local locally to replace the placeholders.
set -a
source .env.local
set +a
```

The script reads the dedicated Sepolia key variable. It does not reuse the production `PRIVATE_KEY` setting.
Explorer credentials are optional for a later source-verification submission; they are not needed for the local
rehearsal or deployment simulation.

## Check and rehearse

Run from the repository root:

```bash
forge fmt --check
python3 scripts/prepare-solidity-deps.py --check
forge build --sizes
forge test --fuzz-seed 0x1103 -vv
python3 -m unittest discover -s test/reference -p 'test_*.py' -v
bash scripts/rehearse-sepolia-foundation.sh
```

The rehearsal runs on localhost Anvil with Sepolia's chain ID and synthetic accounts. Check module bindings,
allocation, setup retirement, independent orders and expiry before broadcasting to public Sepolia.

## Simulate against Sepolia

```bash
forge script scripts/DeploySepoliaFoundation.s.sol:DeploySepoliaFoundation \
  --rpc-url "$SEPOLIA_RPC_URL" --slow -vv
```

The simulation sends no transactions. Check the chain ID, operator, addresses, balances and gas estimate.
Label the generated `deployments/sepolia-foundation.json` as a simulation until you have confirmed receipts.

## Public deployment

Choose **one** of the commands below. Each sends deployment transactions to Sepolia. Use this version
if you plan to verify the source separately.

```bash
forge script scripts/DeploySepoliaFoundation.s.sol:DeploySepoliaFoundation \
  --rpc-url "$SEPOLIA_RPC_URL" --broadcast --slow -vv
```

For explorer verification during deployment, set `ETHERSCAN_API_KEY` locally and use this version instead.

```bash
forge script scripts/DeploySepoliaFoundation.s.sol:DeploySepoliaFoundation \
  --rpc-url "$SEPOLIA_RPC_URL" --broadcast --slow --verify -vv
```

Save the confirmed receipts, constructor arguments, source revision, compiler settings and runtime code
hashes with the foundation manifest. Check the explorer for an exact match on each of the five contracts.
Confirm that the manifest lists the correct operator, fixture version, supply and test allocations.

## Check the initial state

Set `FOUNDATION_KERNEL` and `FOUNDATION_LLM` from the confirmed receipts. Check the controller and
registry addresses, the three synthetic records, their balances and the removal of bootstrap authority.

```bash
forge script scripts/DeploySepoliaFoundation.s.sol:DeploySepoliaFoundation \
  --sig 'verify(address,address)' "$FOUNDATION_KERNEL" "$FOUNDATION_LLM" \
  --rpc-url "$SEPOLIA_RPC_URL" -vv
```

This read-only call needs no deployment key. Run it before anyone transfers LLM. Transfers change
the balances and can cause the initial allocation check to fail.

## Token transfers and membership restrictions

Use the operator reserve to fund test wallets. LLM supports transfers and allowances. The supply is fixed.
All transactions, order subjects and receipt references are public. Use synthetic data only.

Encode these calls with the [controller ABI](../frontend-export/abis/SepoliaMembershipController.json).
The first argument to `recordRestriction` is a tuple.

```solidity
recordRestriction((bytes32 personId, bytes32 orderId, uint16 restrictedMask,
    uint64 effectiveAt, uint64 expiresAt, bool indefinite))
stayRestriction(bytes32 personId, bytes32 orderId, uint256 expectedRevision)
resumeRestriction(bytes32 personId, bytes32 orderId, uint256 expectedRevision)
revokeRestriction(bytes32 personId, bytes32 orderId, uint256 expectedRevision)
```

Each successful call returns a synthetic receipt ID. Read `MembershipRegistry.rightsNow` and
`orderOf` after each change. To stay, resume or revoke an order, supply its ID and current revision.
These calls leave other orders alone. The controller exposes the operator, registry and kernel addresses,
seed status and next receipt nonce. A failed write rolls back the nonce and the change.

A finite order stops applying at its expiry timestamp. A stay preserves that deadline. Expired orders
cannot resume. Expiry needs no transaction and does not advance the change counter, so the counter
cannot prove who qualified to vote at a past block.

An empty list of restrictions alone does not establish citizenship, membership or eligibility to vote
or borrow. Use the [Justice profile](phase-a/JUSTICE.md) for collective appointment, admission,
recovery and discipline procedures.
