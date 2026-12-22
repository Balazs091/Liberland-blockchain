# Liberland EVM documentation

For a local build, start with the [repository README](../README.md). To follow a transaction from a
person's wallet to a recorded decision, see [User journeys](User-Journeys.md). Check which network,
genesis profile and contract version the wallet uses before relying on any rule below.

## Rules and records

| Guide | What it explains |
| --- | --- |
| [Decisions before launch](Legal-Decisions.md) | Questions for decision makers and recommended rules |
| [Governance](Governance.md) | Voting rights, elections, offices, legislation and appeals |
| [Country representatives](Country-Representatives.md) | Which countries hold elections and who can vote, stand or manage the list |
| [Justice](phase-a/JUSTICE.md) | Who signs each decision, what stays private and how a decision takes effect |
| [Protocol parameters](Protocol-Parameters.md) | Thresholds, amounts and deadlines on mainnet and Sepolia |
| [Lending and treasury](Lending-And-Treasury.md) | Stake, loans, reserves, budgets and payouts |
| [Land and company records](Land-Cadastre.md) | Ownership, transfer signatures, parcel history, company directors and disputes |
| [Constitutional source](constitutional-sources/README.md) and [alignment](Constitution-Alignment.md) | The pinned draft and differences between the draft and the contracts |
| [Phase A](phase-a/README.md) | Design decisions, authority tables and migration proposals. Some procedures still need legal approval. |

## Development and operations

| Guide | What it explains |
| --- | --- |
| [Architecture](Architecture.md) and [system scope](System-Scope.md) | Which contracts hold records, make decisions and authorize changes |
| [Build](Build.md) and [gas and storage](Gas-and-Storage.md) | Exact compiler inputs, dependency preparation, runtime sizes and storage compatibility |
| [Frontend functions](Public-API.csv) | Signatures, selectors and mutability for the 64 exported contract interfaces |
| [Release verification](Release-Verification.md) | How to reproduce a build and run the complete checks |
| [Lifecycle checks](Lifecycle-Checks.md) and [static analysis](Static-Analysis.md) | Cases to exercise and how to interpret Slither reports |
| [Upgrades](Upgrade-And-Liveness.md) | What a replacement can change and which dependencies can block it |
| [Recovery plan](Recovery-Plan.md) and [open decisions](Recovery-Decisions.md) | Procedures available now and additional powers that would need approval |
| [Frontend checklist](../frontend-export/INTEGRATION-CHECKLIST.md) and [contract calls](../frontend-export/FRONTEND-HOWTO.md) | Matching addresses to ABIs and handling wallet requests |

## Deployments

- [Mainnet](Ethereum-Mainnet-Deployment.md) requires [production assets](Production-Assets.md),
  approved genesis inputs and [release sign-off](Release-Readiness.md).
- [Governed Sepolia](Sepolia-Governed-Deployment.md) supports votes, upgrades and rollback with synthetic accounts.
- [Sepolia foundation](Sepolia-Foundation-Deployment.md) isolates the token and membership registry.
- [Sepolia demo](Sepolia-Demo-Deployment.md) records the public deployment and explains how to set up a new demo.
