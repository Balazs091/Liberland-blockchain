# Contributing to Liberland EVM

Read the [architecture](docs/Architecture.md) and [system scope](docs/System-Scope.md) before changing
how modules interact. The [build guide](docs/Build.md) lists the compiler, Foundry, Anvil and dependency
versions. Pin every first-party Solidity file to `pragma solidity 0.9.0;`.

## Contract changes

- Define the interface, implement it and add tests for the successful path and expected rejections.
  Use NatSpec for public and external functions and custom errors for failures.
- Store facts in registries. Put replaceable rules in policies and user workflows in applications.
  Keep governance execution in the core. Emit an event for each governance state change.
- Check authority at each boundary. An app checks the person calling it. Its registry checks the
  writer. Queued actions must still qualify at execution, and each action can run only once.
- Keep Senate powers limited to the defined objections, suspensions, cancellations and repeals.
  Neither Congress nor a referendum may execute arbitrary calls. Do not introduce an owner key,
  administrator override or bypass for the timelock.
- Route treasury spending through the authorized payment path. Preserve consent, custody checks,
  receipts and historical voting snapshots when changing a workflow.
- Use the existing repair procedures and bounded upgrades. A separate recovery ballot needs explicit
  approval. If the constitutional rule is unclear, record the assumption with
  `TODO-CONSTITUTIONAL-REVIEW` and avoid granting new powers.

## Before submitting

Follow the [build steps](README.md#build-and-test). Keep the change focused, compare runtime size
and gas on the same inputs, and run the [verification checks](docs/Release-Verification.md).
Share internal logic only where callers enforce the same rule. Explain any change in permissions,
storage, external interfaces or deployment scope and update the affected guides.

When an exported interface changes, regenerate the full ABI package and check it against the build.

```bash
bash scripts/export-frontend-abis.sh
python3 scripts/check-docs.py --check-abis
```

Describe any migration, unresolved policy question or remaining limitation in the pull request.
Keep private keys, live deployment manifests and local environment files out of Git.
