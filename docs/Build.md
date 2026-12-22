# Solidity 0.9.0 build

The release build targets Osaka with 200 optimizer runs and the standard code generator.
See the [gas and storage guide](Gas-and-Storage.md) for execution costs, storage compatibility and release limits.

## Inputs

| Component | Pin |
| --- | --- |
| [Solidity](https://www.soliditylang.org/blog/2026/12/08/solidity-0.9.0-release-announcement/) | `0.9.0+commit.e1c1dafd` |
| [Foundry](https://github.com/foundry-rs/foundry/releases/tag/v1.11.0) | 1.11.0 |
| [forge-std](https://github.com/foundry-rs/forge-std/releases/tag/v1.18.0) | 1.18.0 at `429be6ed31a005436cf769b5919680a53d3cefac` |
| [OpenZeppelin Contracts](https://github.com/OpenZeppelin/openzeppelin-contracts/releases/tag/v5.7.0) | 5.7.0 at `cab19933c33c2ad1d4c7a84864a3601dddfd16f3` with local compiler declarations |
| [Slither](https://github.com/crytic/slither/releases/tag/0.11.6) and [crytic-compile](https://pypi.org/project/crytic-compile/0.4.2/) | 0.11.6 and 0.4.2 |
| Python | 3.10 or later for project checks, 3.15.3 for CI analysis |

The [Linux AMD64 compiler manifest](https://binaries.soliditylang.org/linux-amd64/list.json) gives SHA-256
`6e88607e4b42b2bf5094d2e4722c2b0f00da68221887f2a65ceaec6e68e1e08c` for this compiler.
All first-party contracts, tests and scripts use `pragma solidity 0.9.0;`. The pinned forge-std version supports 0.9.0.
The compiler still warns about the upstream `Checkpoints.at` name. Review it again before the next
breaking compiler update. This build retains the upstream function and its callers.

## Compiler checks before release

[SOL-2026-10](https://docs.soliditylang.org/en/latest/bugs.html) can remove a necessary write.
The build uses Solidity 0.9.0's [standard optimizer sequence](https://github.com/argotorg/solidity/blob/v0.9.0/libsolidity/interface/OptimiserSettings.h#L48-L66)
with one step removed, [`UnusedStoreEliminator` (`S`)](https://github.com/argotorg/solidity/blob/v0.9.0/libyul/optimiser/Suite.cpp#L307).
Keep the explicit sequence in `foundry.toml` when reproducing or verifying bytecode. The separate
`SOL-2026-11` issue requires the IR pipeline, which this build disables.

The release check reads compiler metadata from the built artifacts. It rejects the default
sequence or a sequence that enables `S`. When adopting a fixed stable compiler, update the exact
pragmas, dependency preparation and build checks together. Repeat the size, behavior and source
verification checks and regenerate deployment hashes.

## Reproduce the build

From a clean checkout of the candidate revision, run the following commands at the repository root.

```bash
git submodule update --init --recursive
git submodule status --recursive
python3 scripts/prepare-solidity-deps.py
python3 scripts/prepare-solidity-deps.py --check
forge fmt --check
forge build --sizes
python3 scripts/check-compiler-settings.py
forge test --fuzz-seed 0x090 -vv
```

[Release verification](Release-Verification.md#reproduce-the-checks) covers invariant campaigns, coverage, ABI parity,
source verification and the unsuppressed [Slither report](Static-Analysis.md).

## OpenZeppelin compatibility

Some 5.7.0 files specify `^0.8.x`, which excludes Solidity 0.9.0. The preparation script follows the project's
imports into the original submodule. It writes the 36 required files under `lib/oz-solc-090/contracts/`.
It replaces 25 version declarations with the exact compiler pin. The other 11 files are byte-for-byte copies.
License headers and implementation code are unchanged. The remapping points only to this generated directory.
The submodule remains intact. This is a local adaptation of the upstream release.

The script hashes the relative path, a zero byte and the binary SHA-256 digest of each output in sorted path
order. It checks the aggregate against
`d6a1bdb0cb9e347ea72ac0b0a5d8e784200aa47dde55ff71a997bb6c9a33474b` before writing.
The check mode also rejects edited, missing or extra Solidity files without writing. Review dependency and
import changes before changing the expected hash. Use LF source files to reproduce the pinned bytes.

Include the generated source paths, settings and file contents in standard JSON for source verification.
The hash identifies the exact inputs. The project still needs to verify that the adapted code behaves
correctly with this compiler. Prefer a released dependency with native 0.9 support before production.
If it becomes available, remove the adapter and its CI steps, restore the direct remapping, compare the code,
repeat the entire test suite and submit the resulting build for review.

## Reproducing an older deployment

Use the deployed revision, including its original compiler, optimizer settings and submodule revisions.
The [recorded Sepolia demo](Sepolia-Demo-Deployment.md#recorded-public-deployment) uses Solidity 0.8.36.
Source edits, even comment changes, can change metadata and therefore the runtime hash. Rebuild the
release manifest from the exact published sources before deploying.
