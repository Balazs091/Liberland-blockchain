# Liberland EVM

Ethereum contracts for Liberland's elections, citizenship, public finances, land titles and companies.
Citizens vote on proposals. The contracts check the result, apply the required delay and allow only the
actions the proposal specifies.

**Deployment status.** This source targets a fresh Ethereum mainnet launch. The
[public Sepolia demo](docs/Sepolia-Demo-Deployment.md#recorded-public-deployment) runs an older build.
Before launch, the project needs an independent security review, approved procedures, verified genesis
records and sign-off on the [remaining risks](docs/Release-Readiness.md).

## How the contracts fit together

Registries keep records. Policies decide who qualifies and which limits apply. Applications use those
rules to carry out transactions. The kernel identifies the active modules. The router and timelock
check who can propose an action and when it can run.

| Area | How it works |
| --- | --- |
| [Governance](docs/Governance.md) | Constitutional votes require both a headcount and a stake threshold. The Senate can block certain actions. A public repeal petition starts a vote. |
| Congress and Cabinet | Citizens can stand for Congress. Counting can pause and resume. Members keep their seats if their stake falls below the candidacy minimum. Congress appoints the Prime Minister. |
| [Country representatives](docs/Country-Representatives.md) | Eligible adult citizens with at least 5,000 staked Merits can vote once per country per round, regardless of nationality. A sole eligible candidate wins without a ballot. The Foreign Minister manages the country list. |
| [Identity and Justice](docs/phase-a/JUSTICE.md) | Each person has one active wallet at most. At genesis the operator selects either collective Justice decisions or the legacy officer and civic appeal process. The choice determines who handles admission, restrictions and lost keys. |
| [Merit and staking](docs/Production-Assets.md) | Liberland Merit (LLM) has 18 decimals and a 70 million cap. Supply is fixed at creation. The staking vault holds the tokens that back recorded stake. |
| [Treasury and lending](docs/Lending-And-Treasury.md) | Two Finance officers authorize budget payouts. A ministry administrator can spend the ministry's own balance directly. Mainnet starts with deposits open and borrowing disabled. |
| [Land and companies](docs/Land-Cadastre.md) | Both parties sign a land title transfer. Two officials must approve dispute actions. Company records track directors, filings and shares. |

Governance can replace several related modules in one transaction. The kernel rejects incompatible
voting configurations. A separate vote can [authorize a return to the original contracts](docs/Recovery-Plan.md#queue-a-rollback-before-activation)
before the switch. Replacing a module leaves its records, assets and open cases where they are. See [Architecture](docs/Architecture.md) and
[Upgrade and recovery](docs/Upgrade-And-Liveness.md) before planning a change.

## Build and test

Use Foundry 1.11.0, Solidity 0.9.0 and Python 3.10 or later. Run these commands from the repository root.

```bash
git submodule update --init --recursive
python3 scripts/prepare-solidity-deps.py
forge fmt --check
forge build --sizes
forge test -vvv
```

OpenZeppelin Contracts 5.7.0 limits some source files to Solidity 0.8.x. The preparation script copies
the imported files and changes only the incompatible compiler declarations. It checks the resulting
files against a pinned hash. Review the [build inputs](docs/Build.md) and the
[storage and migration requirements](docs/Gas-and-Storage.md#integration-and-storage) before using this version.

The [verification guide](docs/Release-Verification.md) covers Slither, coverage, invariant tests,
Python checks and frontend ABI checks. See [Contributing](CONTRIBUTING.md) for change guidelines.

## Choose a deployment

| Network and profile | Use it for |
| --- | --- |
| [Ethereum mainnet](docs/Ethereum-Mainnet-Deployment.md) | Two-stage genesis with verified people, offices, stake, fixed-supply LLM and Ethereum USDC |
| [Governed Sepolia](docs/Sepolia-Governed-Deployment.md) | Elections, upgrades and rollback with synthetic accounts, fixed-supply test LLM and mock USDC |
| [Sepolia foundation](docs/Sepolia-Foundation-Deployment.md) | An isolated token and membership setup with three synthetic identities and no governance route |
| [Sepolia demo](docs/Sepolia-Demo-Deployment.md) | Demo onboarding and public-mint test tokens |

A simulation can write files under `deployments/`. Check the mined receipts, chain ID and runtime
code before using an address. The [frontend checklist](frontend-export/INTEGRATION-CHECKLIST.md)
explains how to pair a deployment with its ABI files.

See the [documentation index](docs/README.md) for contract rules, user workflows and operating procedures.
