# Phase A genesis and conditional migration plan

The project selected fresh mainnet genesis. Verify the demo separately. Justice starts with no
imported cases. The live migration procedures below apply only if an existing production system must
move to another deployment.

This plan records the 3 November 2026 design at `dd0005c15d20754c50a0495cf6d48298b795e1a4`.
For the release sequence, use [mainnet deployment](../Ethereum-Mainnet-Deployment.md) and
[Justice genesis](JUSTICE.md#fresh-genesis-and-verification). Activation requires a verified
[inventory](DEPLOYMENT-INVENTORY.csv), L09/L10 records and separate release approval.

## Preconditions and branch selection

| Branch | Required fact | Treatment |
| --- | --- | --- |
| G | No live production deployment with rights/assets to preserve | Fresh genesis under an approved import manifest |
| T | Existing testnet/demo only | Preserve the demo records. Announce a fresh demo where permitted. |
| L | Live state or assets exist | Release-specific governance, state/process/custody migration and rehearsal |
| U | Deployment facts unavailable or inconsistent | Confirm the inventory before selecting a branch. |

The 29 October decision selected branch G on Ethereum mainnet, chain ID 1. Verify the demo separately and use
official production records and parameters for genesis. Liberland Merit uses 18 decimals and a 70 million cap.
Production validation requires canonical Ethereum L1 USDC with 6 decimals. The genesis input owner supplies the
official records, fixed LLM supply and recipient, appointments and manifest. [Implementation decisions](IMPLEMENTATION-DECISIONS.md#user-decision)

For each actual network record chain ID, finalized inventory block/hash, kernel/core addresses, runtime/constructor identity, every authority and immutable dependency, tokens/proxies, source revision and confirmation evidence. Record setup/kernel/router bootstrap state independently. Verify operational controllers and signer availability. Different addresses do not prove different people.

## Required state inventory

| State category | Required export and reconciliation | Decision |
| --- | --- | --- |
| Identity | All person IDs, raw enum ordinals, verification/age/finalSuspension, metadata commitments, active/revoked links, mutation counters | L09 |
| Membership | Approved target membership/rights mapping and source evidence; unknown grounds quarantined for review | L02/L09 |
| Proceedings | Pending civic notices, appeals, recovery/migration nonces, consent, pinned reviewers and deadlines | L05/L06/L10 |
| Political processes | Active referenda/cycles, policies/snapshot blocks, candidate/person ballots and institutional mandates | L04/L10 |
| Stake/custody | Per-person/aggregate stake, protected floors, backing, source checkpoints and every mutation authority | L07/L08 |
| Lending | Each original pool, cash/shares/scaled debt/index, loan-book ownership, lien and captured retained floor | L08 |
| Treasury | Budget envelopes, commitments, consumed request IDs, routed actions and original reconciliation writers | Existing commitments preserved |
| Land | Titles/parties/versions, accepted dispute counts, pending claims, encumbrances, signature nonces | L12 |
| Governance | Queued targets/payloads, independent executability, cancellation/review hooks and expiry | S07 |

Exports must reconcile to the selected finalized block. Private case evidence stays in an access-controlled evidence store. Publish only approved commitments.

## Import manifest design

The [template](MIGRATION-MANIFEST.template.json) and [schema](MIGRATION-MANIFEST.schema.json)
describe a draft manifest with execution disabled. Validation checks its structure only. Verify
approvals, cryptographic proofs and live state separately.

Keep unknown addresses, blocks and roots null. `targetChainId` is `1`. Record missing rules and
evidence in `openLegalDecisions`. The approval rows apply to this exact release. The schema has no
asset section. Use the [decision record](IMPLEMENTATION-DECISIONS.md) for asset choices.

The future enforced import must bind chain, release, source block/hash, source and target addresses, input mapping version and legal-rules hash. Per-person leaves bind the exact old relevant state hash, target typed facts and unique import index. Canonical ABI leaf encoding and domain separation must be specified before root generation. Never substitute JSON serialization for this encoding.

Approval covers the exact facts and root. Proof submission may be permissionless once facts are committed. Consume each leaf once, bound batches, reconcile expected counts/totals, preserve replay markers and close the importer permanently. Repeated identical work is either an explicit harmless no-op or a defined already-consumed error. Altered payloads can never overwrite accepted facts.

While setup is open, its owner can configure genesis facts. The setup contract does not verify
manifest proofs. Review and approve the exact script and inputs before signing. An automated importer
would need separate approval.

## Genesis sequence

1. Confirm Ethereum mainnet, chain ID 1. Check the [production assets](../Production-Assets.md),
   including the recipient and fixed supply of up to 70 million LLM and the canonical six-decimal USDC
   at `0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48`. Keep demo inputs separate.
2. Approve the controlling texts, mapping and exact genesis manifest. Record the signers and source hashes.
3. Rehearse preparation and completion for the selected profile. Verify constructor arguments, registry
   bindings, policies and authorities. For Justice, supply the charter and all five rosters.
4. Fund stake before crediting balances. Import only authorized people, rights and appointments.
5. Reconcile the records, wallets, custody totals, mandates, receipts and nonces. Check electorate
   readiness, including deferred callbacks and any overdue welfare expiries. Use a completed block.
6. Run `completeGenesis` after the preparation blocks are confirmed. Verify the standing writers,
   sealed setup and retirement of bootstrap authority.
7. Enable the approved workflows after legal, security and operational checks. Demo and production
   release require separate approval.

## Live transition policy

Where lawful and practical, finish open political processes under the rules they started with.
Document any exception under L10. If waiting cannot produce a valid transition, review a specific
compatibility or import plan. A migration decision alone cannot cancel a process or compel repayment.

| Existing item | Recommended treatment for decision | Forbidden shortcut |
| --- | --- | --- |
| Citizen record | Preserve proven citizenship; map membership under approved rules | Reinterpret existing enum ordinals |
| Suspended/Revoked/finalSuspension | Approved category/evidence mapping with review of unknown grounds | Guess fraud versus discipline or auto-promote |
| Civic appeal | Finish in original pinned process or carry exact procedural rights into approved replacement | Blanket cancellation with an event |
| Recovery/voluntary migration | Preserve consent/nonces/deadlines or lawfully reopen with notice | Execute an obsolete destination or reset objection rights |
| Referendum/election | Finish under pinned bundle, or approved restart/adapter with notice | Change snapshots/thresholds silently |
| Final unused decision | Exact recognised old completion path or constrained imported receipt | Indefinite arbitrary old-issuer allowlist |
| Loan/LP position | Retain original accounting and permitted settlement or a consensual, independently reviewed migration | Pointer swap interpreted as debt migration |
| Land dispute | Preserve version, lock count, standing and response/appeal rights | Clear all locks during writer replacement |
| Treasury queued request | Respect pinned targets and permanent paid markers | Release paid budget capacity or replay a consumed request |

## Pointer and authority cutover

Queued actions grouped with `executeActions` can still execute individually. When eligible pointers
must change together, use a single `ModuleBundleUpdate`. The following stages describe the required
conditions. Under S07, check every permitted ordering against the live dependency graph before branch L.

| State | Permitted powers and operations | Evidence required before advancing |
| --- | --- | --- |
| M0 Baseline | Existing approved procedures remain active | Finalized inventory and legal transition policy |
| M1 Staged | New modules registered but have no standing fact/custody authority; no new legal effects | Bytecode, interfaces, exact modules, complete reviewed action set |
| M2 Transition | Old/new authority states may coexist across domains; new paths reject incompatible dependencies; unaffected approved operations preserved | S07 state matrix, legal treatment of any unavoidable interruption and valid queued recovery route |
| M3 Imported | Exact records reconciled, old writer retired in migrated domain, import closed | Counts, old/new hashes, receipts/nonces, no surviving bootstrap bypass |
| M4 Certified | Bundle internally consistent, current sources synchronized, historical gap boundaries valid | Completed-block certificate and consumer checks |
| M5 Activated | Only legally approved, reviewed workflows operational | Per-feature legal/security/operator acceptance |

For identity, inventory and prepare changes to the standing identity authority, membership source, electorate and all four policy dependencies. Verify existing referendum/election registry authorities and router-origin module references independently; they are separate IDs. For land and finance, transition only their approved domains. A partial Phase B release must not unexpectedly move collateral or alter land authority.

Check the actual module addresses, registry bindings, migration status and policy references. A release
identifier alone cannot establish compatibility. Require a fixed readiness condition or an approved
certificate. Reject operations when required dependencies disagree.

Retiring a writer can leave local requests open. Hiding an action in the frontend does not disable a
contract. List all remaining calls, including queued targets and pinned reviewers. Preserve each
approved path or verify that the retired app can no longer change the record. Any exception needs a
specific scope and end condition.

Check the effects of either voting or electorate pointer changing first, citizen policy changing before
candidate and election policies, a new writer before import, body apps before appointment authority,
a vault replacement before backing moves, old pools reading replaced registries, land procedures before
the writer changes, and separate actions that execute, expire or get cancelled. Reject a transition
that requires an unsafe intermediate state.

## Custody and original settlement

Transfer and verify vault backing separately. A pointer update does not move tokens. New withdrawals/credits must be unavailable until the successor has verified backing and compatible accounting. Preserve old LP shares/debt, captured floors, original loan-book settlement and treasury paid receipts. Check both the original and current accounting authorities.

Phase D requires the feasibility choice in [Financial and land design](FINANCIAL-AND-LAND-DESIGN.md). Before genesis, unified accounting is preferred. For live books, compatible hooks, run-off/refinance or a segregated migration need explicit proof. Loan run-off is not a guaranteed finite schedule. Restoration requires independent real funding.

## Stop conditions and recovery

Pause before the next transaction if any of the following occurs.

- The chain, block hash, constructor, runtime, token assumptions or manifest differ from the approved inputs.
- An authority is unknown, dependencies disagree, or records or backing fail reconciliation.
- A decision is stayed or a required legal answer is missing.
- A queued action expires or is cancelled, a receipt can replay or certification has an unexplained gap.

Before M2, stage inactive modules without affecting the old release. During M2, do not assume the broken electorate can authorise a repair vote. Any exact governance recovery actions must already be valid, approved, unexpired and compatible. Deadlocks may still prevent execution. There is no guaranteed recovery route or emergency administrator. If no safe continuation exists, reject the plan before execution.

After people change the new records, a pointer reversal cannot restore the old state. Produce a new reconciliation and forward correction under the lawful governance path. Preserve original ledgers and evidence. Do not migrate an asset twice or reinstate a retired authorisation to bypass review.

## Rehearsal and release evidence

Rehearse from the inventory block on the correct chain/fork with realistic values and active processes. Include adversarial transaction order, interruption, repeated leaves, hostile old requests, expired approvals, late expiry processing, non-signing recipients and token failures. Record gas, bytecode, output state hashes, all pointer states, custody totals and permissions before/during/after.

Before any live migration, review the actual manifest, root, proofs and rehearsal evidence. [Acceptance](ACCEPTANCE.md)
