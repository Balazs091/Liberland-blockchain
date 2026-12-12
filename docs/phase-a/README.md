# Phase A design records

For the implemented rules, start with [Justice procedures](JUSTICE.md), [Governance](../Governance.md)
and [Architecture](../Architecture.md). The remaining files record the October design at
`dd0005c15d20754c50a0495cf6d48298b795e1a4` and the 3 November 2026 decisions. They include proposed
interfaces, authorities and scenarios that differ from the implementation. Source line numbers and
CSV status labels refer to those revisions.

## Documents

| Deliverable | Purpose |
| --- | --- |
| [Justice procedures](JUSTICE.md) | Implemented decision powers, charter and case handling |
| [Architecture](ARCHITECTURE.md) | Components, authority boundaries, alternatives, state ownership and gas constraints |
| [Authority map](AUTHORITY-MAP.md) and [CSV](AUTHORITY-MAP.csv) | Writers at the design revision, retained settlement powers and proposed changes |
| [Interfaces and proposals](INTERFACES.md) | Token and restriction interfaces alongside proposed workflows |
| [Rights consumers](RIGHTS-CONSUMERS.csv) | Readers at the design revision and proposed permission checks |
| [Migration plan](MIGRATION.md) | Fresh genesis, demo verification and conditional migration of live records and assets |
| [Manifest template](MIGRATION-MANIFEST.template.json) and [schema](MIGRATION-MANIFEST.schema.json) | Review structure for a genesis or migration manifest |
| [Legal decisions](LEGAL-DECISIONS.md) | Accepted L01–L14 principles and concrete rule/evidence inputs still needed |
| [Accepted implementation decisions](IMPLEMENTATION-DECISIONS.md) | Development approval, mainnet, production assets and release requirements |
| [Financial and land design](FINANCIAL-AND-LAND-DESIGN.md) | Canonical mutation coverage, provenance, loan compatibility and supported remedies |
| [Deployment inventory](DEPLOYMENT-INVENTORY.csv) | Source declarations and historical demo observations at a fixed block |
| [Separate demo verification](DEMO-VERIFICATION.md) | Block-pinned Sepolia observations and their limits |
| [Acceptance](ACCEPTANCE.md) | Worked scenarios, proof obligations and implementation/activation gates |
| [Provenance](PROVENANCE.json) | Source revisions, original input hashes, production inputs and the public Sepolia snapshot |
| [Foundation contracts](ENGINEERING-PROGRESS.md) | Foundation contracts, reference models and integration limits |
| [Decision-maker questions](DECISION-MAKER-QUESTIONS.md) | Rule choices and genesis inputs requested on 3 November 2026 |

The original implementation guide and presentation supplied design requirements. The legal review still needs
the controlling texts and their effective dates. See [System scope](../System-Scope.md) for the current contract list.

Production starts with fresh genesis on Ethereum mainnet, chain ID 1. Verify the existing demo separately.
Liberland Merit uses 18 decimals and the existing 70 million cap. Canonical Ethereum USDC uses 6 decimals.
Genesis requires official records, allocations and backing supplied for production.

## Production responsibilities

Assign a named owner for each responsibility before release.

| Work | Proposed accountable role | Evidence to return |
| --- | --- | --- |
| Verify production assets and separate demo | Operator with independent reviewer | Mainnet asset/code/controller verification and official source records; separate block-pinned demo facts |
| Supply genesis inputs | [Genesis input owner](IMPLEMENTATION-DECISIONS.md#user-decision) and independent checker | Official people/stake/appointment records, allocation/backing, applicable process rights and source evidence |
| Authenticate controlling rules | Legal lead and constitution reviewer | Full versioned text, enactment/commencement evidence, approvals for affected L items |
| Assign legal/technical decision owners | Project lead | Named owners, target dates and decision records |
| Verify interfaces and write permissions | Engineering lead and independent security reviewer | Reviewed effect schemas, caller/writer map and dependency graph |
| Verify S01–S07 | Engineering lead | Reference model, integration and scaling evidence for each affected workflow |
| Complete selected genesis plan | Operator, legal lead and engineering lead | Reconciled records, process-rights treatment, safe staged setup and manifest commitment |
| Review privacy and operations | Privacy/service owner | Approved public fields, evidence access, service proof and keeper responsibilities |

For Justice, supply the adopted charter, five appointed rosters and genesis evidence. Rehearse the
release with those inputs and obtain independent review before requesting deployment approval.
