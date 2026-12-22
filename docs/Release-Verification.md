# Release verification

Use a fresh checkout of the exact commit you intend to release. Record the commit and tree hashes,
the recursive submodule revisions and the [pinned build inputs](Build.md). Keep logs, secrets and
generated deployment manifests outside the source package.

## Reproduce the checks

Install Foundry 1.11.0. Use Python 3.10 or later for the project scripts. CI uses Python 3.15.3 and GCC
for Slither because the `ckzg` dependency may need to compile from source.

In a clean clone, set `RELEASE_COMMIT` to the full Git SHA, then run the following in Bash.

```bash
set -euo pipefail
git checkout --detach "${RELEASE_COMMIT:?Set RELEASE_COMMIT to the full Git SHA}"
git submodule update --init --recursive
evidence=$(mktemp -d)
git submodule status --recursive > "$evidence/submodules.txt"
python3 -m venv "$evidence/slither"
CC=gcc "$evidence/slither/bin/python" -m pip install slither-analyzer==0.11.6 crytic-compile==0.4.2
SLITHER_PYTHON="$evidence/slither/bin/python" \
  bash scripts/verify-release.sh 2>&1 | tee "$evidence/verification.log"
```

[The script](../scripts/verify-release.sh) checks the source tree before and after the run. It verifies
dependency versions, scans files and Git history for credentials, checks the constitutional PDF and
prepares the compiler inputs. It runs the Python checks, build, tests, coverage and invariant campaigns.
It also regenerates all 64 frontend ABIs, compares each with the compiled contract and checks the
[Slither baseline](Static-Analysis.md). Investigate differences before changing the baseline.

### Run individual checks

These commands also work from an extracted source package with the exact dependency sources included.
Install the pinned analyzer in the active environment or set `SLITHER_PYTHON` to its Python executable.

```bash
set -e
bash scripts/verify-constitution-source.sh
python3 scripts/prepare-solidity-deps.py
python3 scripts/prepare-solidity-deps.py --check
python3 -m unittest discover -s scripts -p 'test_*.py'
python3 -m unittest discover -s test/reference -p 'test_*.py'
forge fmt --check
forge build --sizes
python3 scripts/check-compiler-settings.py
forge test -vvv
forge coverage --report summary --no-match-test test_Governance_OpenAdmissionFinalizes1000CandidatesInBoundedChunks
for seed in 0x709 0x110338 0x381; do
  FOUNDRY_PROFILE=extended forge test --match-path 'test/invariant/*.t.sol' --fuzz-seed "$seed" -vvv
done
python3 scripts/check-docs.py --check-abis
python3 scripts/check-slither-baseline.py
```

The optimized suite includes the 1,000-candidate count. Coverage instrumentation exceeds that fixture's
gas budget, so coverage uses the 100-candidate version. Foundry sometimes cannot map source ranges to
instructions. Keep those warnings and check the affected branches against traces.

Each seed runs 256 sequences of 256 calls in each of eight invariant contracts. Check all 24 predicates.
Foundry groups related predicates in the output and lists a single predicate separately. A handler can
catch an expected rejection. Check the independent models and failure flags as well as the call counts.

## Rehearse genesis and upgrades

These scripts use disposable local Anvil chains, public test keys and synthetic inputs. The local mainnet
profile uses a USDC test double. Keep real keys and public RPC credentials out of these rehearsals.

```bash
bash scripts/rehearse-local-genesis.sh
bash scripts/rehearse-sepolia-governed.sh
bash scripts/rehearse-sepolia-foundation.sh
forge test --match-path test/scripts/DeployGenesis.t.sol --match-test test_DeploySeedsDeterministicGenesisBeforeSeal -vv
```

The first script exercises legacy genesis. For collective decisions, also follow the
[Justice genesis procedure](phase-a/JUSTICE.md#reproduce-the-source-level-genesis-fixture). Verify both
stages with the selected roster and writer. Save the receipts, addresses and runtime hashes for each run.

## Record the release

Include the exact contracts, scripts, tests, parameter files, submodules, generated dependency inputs,
frontend exports and documentation. Record the CI run, verification log, size and layout comparisons,
coverage warnings, raw Slither output and any unresolved issues. For each issue record its impact, the
conditions that trigger it and how to reproduce it.

For an archive, record its SHA-256 separately and provide a checksum inventory of the source and dependency
files. Identify any changes outside the base commit. An archive cannot reproduce Git history or confirm
a clean checkout. Use the actual deployment revision when comparing live bytecode.

[System scope](System-Scope.md) lists the contracts and authority boundaries to check. See
[Release readiness](Release-Readiness.md) for the additional mainnet requirements.
