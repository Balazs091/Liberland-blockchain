#!/usr/bin/env bash
set -euo pipefail
# Disposable localhost chain ONLY. This publicly known Anvil key must never hold real assets.
genesis_source_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
python3 "$genesis_source_root/scripts/prepare-solidity-deps.py"
genesis_work="$(mktemp -d -t liberland-genesis-rehearsal.XXXXXX)"
mkdir -p "$genesis_work/source" "$genesis_work/evidence"
tar -C "$genesis_source_root" -cf - contracts scripts foundry.toml remappings.txt | tar -C "$genesis_work/source" -xf -
ln -s "$genesis_source_root/lib" "$genesis_work/source/lib"
cd "$genesis_work/source"
# Never load the source checkout's .env or connect to a public RPC.
anvil --host 127.0.0.1 --port 18560 --chain-id 1 --hardfork osaka --silent > ../evidence/anvil.log 2>&1 &
genesis_anvil_pid=$!
trap 'kill "$genesis_anvil_pid" 2>/dev/null || true' EXIT
sleep 1
kill -0 "$genesis_anvil_pid"
genesis_rpc='http://127.0.0.1:18560'
export PRIVATE_KEY='0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80'
genesis_deployer=$(cast wallet address --private-key "$PRIVATE_KEY")
export LLM_GENESIS_RECIPIENT="$genesis_deployer"
export LLM_GENESIS_SUPPLY=100000000000000000000000
export LLM_GENESIS_MANIFEST_HASH=$(cast keccak 'synthetic-local-genesis-not-production')
forge script scripts/DeployMerit.s.sol:DeployMerit --rpc-url "$genesis_rpc" --broadcast --slow -vv > ../evidence/rehearsal-llm.log 2>&1
export LLM_TOKEN=$(jq -r .llmToken deployments/ethereum-mainnet-merit.json)
export USDC_TOKEN='0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48'
# LOCAL ONLY: install a test double at the pinned address. This is not a fork or verification of real USDC.
genesis_usdc_runtime=$(forge inspect contracts/mocks/MockUSDC.sol:MockUSDC deployedBytecode)
cast rpc anvil_setCode "$USDC_TOKEN" "$genesis_usdc_runtime" --rpc-url "$genesis_rpc" > ../evidence/rehearsal-usdc-fixture.json
test "$(cast call "$LLM_TOKEN" 'totalSupply()(uint256)' --rpc-url "$genesis_rpc" | cut -d ' ' -f 1)" = "$LLM_GENESIS_SUPPLY"
# This rehearsal checks the legacy civic appeal committee after completion.
export JUSTICE_ENABLED=false
export FINANCE_ADMIN=$(printf '0x%040x' 4097)
export IDENTITY_ADMIN=$(printf '0x%040x' 4098)
export LAND_ADMIN=$(printf '0x%040x' 4099)
export COMPANY_REGISTRY_ADMIN=$(printf '0x%040x' 4100)
for genesis_index in {0..4}; do
  export "CIVIC_REVIEWER_${genesis_index}=$(printf '0x%040x' "$((12288+genesis_index))")"
done
export TREASURY_ASSET_COUNT=2
export TREASURY_ASSET_0_ADDRESS="$LLM_TOKEN"
export TREASURY_ASSET_0_CLERK_OPERATIONS_LIMIT=3000000000000000000000
export TREASURY_ASSET_0_CLERK_SALARY_LIMIT=2000000000000000000000
export TREASURY_ASSET_1_ADDRESS="$USDC_TOKEN"
export TREASURY_ASSET_1_CLERK_OPERATIONS_LIMIT=3000000000
export TREASURY_ASSET_1_CLERK_SALARY_LIMIT=2000000000
export GENESIS_CITIZEN_COUNT=7
for genesis_index in {0..6}; do
  export "GENESIS_CITIZEN_${genesis_index}_PERSON_ID=$(printf '0x%064x' "$((genesis_index+1))")"
  export "GENESIS_CITIZEN_${genesis_index}_WALLET=$(printf '0x%040x' "$((8192+genesis_index))")"
  export "GENESIS_CITIZEN_${genesis_index}_ACTIVE_STAKE=10000000000000000000000"
  export "GENESIS_CITIZEN_${genesis_index}_METADATA_HASH=$(printf '0x%064x' "$((genesis_index+100))")"
  export "GENESIS_CITIZEN_${genesis_index}_METADATA_URI=ipfs://synthetic-local-citizen-$genesis_index"
  export "GENESIS_CONGRESS_MEMBER_${genesis_index}_CITIZEN_INDEX=$genesis_index"
done
export GENESIS_CONGRESS_MEMBER_COUNT=7
export GENESIS_SENATE_SEAT_COUNT=2
export GENESIS_SENATE_SEAT_0_CITIZEN_INDEX=0
export GENESIS_SENATE_SEAT_1_CITIZEN_INDEX=1
export GENESIS_PRESIDENT_CITIZEN_INDEX=0
export GENESIS_PRESIDENT_MANDATE_HASH=$(printf '0x%064x' 456)
genesis_timestamp=$(cast block latest --rpc-url "$genesis_rpc" --json | jq -r '(.data // .).timestamp')
export GENESIS_CONGRESS_CYCLE_END_TIMESTAMP=$(( (genesis_timestamp / 86400 + 30) * 86400 + 61200 ))
forge script scripts/Deploy.s.sol:Deploy --sig 'run()' --rpc-url "$genesis_rpc" --broadcast --slow --gas-estimate-multiplier 200 -vv > ../evidence/rehearsal-prepare.log 2>&1
genesis_kernel=$(jq -r .constitutionKernel deployments/ethereum-mainnet.json)
jq -e '.genesisComplete == false and .genesisCongressSeatCount == 0' deployments/ethereum-mainnet.json
cast call "$genesis_kernel" 'bootstrapAuthority()(address)' --rpc-url "$genesis_rpc" > ../evidence/rehearsal-bootstrap-before.log
cast rpc evm_mine --rpc-url "$genesis_rpc" > /dev/null
forge script scripts/Deploy.s.sol:Deploy --sig 'completeGenesis(address)' "$genesis_kernel" --rpc-url "$genesis_rpc" --broadcast --slow --gas-estimate-multiplier 200 -vv > ../evidence/rehearsal-complete.log 2>&1
jq -e '.genesisComplete == true and .genesisCongressSeatCount == 7 and .genesisCongressContinuityCycleId == 2' deployments/ethereum-mainnet.json
genesis_bootstrap=$(cast call "$genesis_kernel" 'bootstrapAuthority()(address)' --rpc-url "$genesis_rpc")
test "$genesis_bootstrap" = '0x0000000000000000000000000000000000000000'
genesis_router=$(jq -r .governanceRouter deployments/ethereum-mainnet.json)
test "$(cast call "$genesis_router" 'bootstrapAuthority()(address)' --rpc-url "$genesis_rpc")" = '0x0000000000000000000000000000000000000000'
genesis_setup=$(jq -r .initialSetupAuthority deployments/ethereum-mainnet.json)
test "$(cast call "$genesis_setup" 'isSealed()(bool)' --rpc-url "$genesis_rpc")" = true
genesis_candidates=$(jq -r .congressCandidateRegistry deployments/ethereum-mainnet.json)
genesis_ranking=$(cast call "$genesis_candidates" 'rankingStore()(address)' --rpc-url "$genesis_rpc")
test "$(cast call "$genesis_ranking" 'registry()(address)' --rpc-url "$genesis_rpc")" = "$genesis_candidates"
cast call "$genesis_candidates" 'getCurrentOfficeTerm()((uint256,uint32,uint32,uint32,uint32,uint64,uint64))' --rpc-url "$genesis_rpc" > ../evidence/rehearsal-congress-term.log
cast code "$genesis_candidates" --rpc-url "$genesis_rpc" > ../evidence/rehearsal-candidate-runtime.hex
genesis_committee=$(jq -r .civicAppealReview deployments/ethereum-mainnet.json)
genesis_identity=$(jq -r .identityApp deployments/ethereum-mainnet.json)
test "$(cast call "$genesis_committee" 'identityApp()(address)' --rpc-url "$genesis_rpc")" = "$genesis_identity"
for genesis_index in {0..4}; do
  genesis_expected=$(jq -r ".civicReviewer$genesis_index" deployments/ethereum-mainnet.json)
  test "$(cast call "$genesis_committee" 'reviewerAt(uint256)(address)' "$genesis_index" --rpc-url "$genesis_rpc")" = "$genesis_expected"
done
genesis_office_executor=$(jq -r .officeExecutor deployments/ethereum-mainnet.json)
test "$(cast call "$genesis_office_executor" 'bootstrapAuthority()(address)' --rpc-url "$genesis_rpc")" = '0x0000000000000000000000000000000000000000'
# Confirm the recorded immutable helper/token runtimes against code mined on this disposable chain.
: > ../evidence/runtime-hashes.jsonl
for genesis_pair in 'moduleUpgradePlanRegistry:moduleUpgradePlanRegistryRuntimeHash' 'referendumProposalValidator:referendumProposalValidatorRuntimeHash'; do
  genesis_address=$(jq -r ".${genesis_pair%%:*}" deployments/ethereum-mainnet.json)
  genesis_expected=$(jq -r ".${genesis_pair##*:}" deployments/ethereum-mainnet.json)
  genesis_runtime=$(cast code "$genesis_address" --rpc-url "$genesis_rpc")
  test "$genesis_runtime" != '0x'
  genesis_observed=$(cast keccak "$genesis_runtime")
  test "${genesis_observed,,}" = "${genesis_expected,,}"
  jq -nc --arg address "$genesis_address" --arg expected "$genesis_expected" --arg observed "$genesis_observed" \
    '{address:$address,expected:$expected,observed:$observed}' >> ../evidence/runtime-hashes.jsonl
done
genesis_expected=$(jq -r .runtimeCodeHash deployments/ethereum-mainnet-merit.json)
genesis_observed=$(cast keccak "$(cast code "$LLM_TOKEN" --rpc-url "$genesis_rpc")")
test "${genesis_observed,,}" = "${genesis_expected,,}"
jq -nc --arg address "$LLM_TOKEN" --arg expected "$genesis_expected" --arg observed "$genesis_observed" \
  '{address:$address,expected:$expected,observed:$observed}' >> ../evidence/runtime-hashes.jsonl
cp deployments/ethereum-mainnet.json deployments/ethereum-mainnet-merit.json ../evidence/
cp broadcast/DeployMerit.s.sol/1/run-latest.json ../evidence/merit-deployment-receipts.json
cp broadcast/Deploy.s.sol/1/run-latest.json ../evidence/genesis-prepare-receipts.json
# Foundry 1.9 records each entry point under its own latest alias.
genesis_completion_receipts='broadcast/Deploy.s.sol/1/completeGenesis-latest.json'
if [[ ! -f "$genesis_completion_receipts" ]]; then
  genesis_completion_receipts='broadcast/Deploy.s.sol/1/run-latest.json'
fi
cp "$genesis_completion_receipts" ../evidence/genesis-completion-receipts.json
# Retain both timestamped stage records as well.
for genesis_broadcast in broadcast/Deploy.s.sol/1/run-*.json; do
  [[ "$genesis_broadcast" == */run-latest.json ]] && continue
  cp "$genesis_broadcast" "../evidence/genesis-$(basename "$genesis_broadcast")"
done
echo "Synthetic rehearsal evidence: $genesis_work/evidence"
echo 'PASS: fixed-supply LLM, local-only USDC fixture, two-stage deployment, seven seats, setup sealed, kernel/router bootstrap retired; Osaka transaction gas cap enforced.'
