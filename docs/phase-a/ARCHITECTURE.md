# Phase A architecture proposal

The 3 November 2026 design used source `dd0005c15d20754c50a0495cf6d48298b795e1a4`.
It proposed separate applications for each procedure. The [implemented Justice profile](JUSTICE.md)
uses signed decisions, one case app, a separate identity writer, a stable decision ledger and
voluntary compensation escrow. For current deployment details, see [Architecture](../Architecture.md).

## Design decisions

| ID | Engineering recommendation | Condition |
| --- | --- | --- |
| A01 | Keep stable facts in registries, rules in policies and legal procedure in fixed-purpose applications | Preserve existing enum ordinals and person IDs |
| A02 | One standing typed identity writer and one standing typed land writer | No ordinary office/admin write bypass |
| A03 | Separate citizenship from membership and individual rights orders | L01, L02 and L14 determine legal effects |
| A04 | Share internal threshold, hashing, signature and deadline helpers | No configurable universal judicial engine or arbitrary-call executor |
| A05 | Keep exact receipt consumption in the issuing workflow, atomic with effect execution | Stateful issuer replacement must preserve receipts and open cases |
| A06 | Replace complete immutable policy dependencies together as a reviewed bundle | Every intermediate pointer state must be safe |
| A07 | Prove time-dependent eligibility and snapshot certification before choosing the final implementation | L02 determines whether membership changes roll denominators |
| A08 | Integrate provenance at every canonical stake mutation | Phase D feasibility remains open; a vault-only hook is rejected |
| A09 | Separate land adjudication from one authoritative land writer | L12 and supported registry remedies define scope |
| A10 | Limit each migration to its approved release | L09, L10 and verified live inventory are prerequisites |

The legal register identifies the rules and evidence each design choice needs. [Legal decisions](LEGAL-DECISIONS.md)

## Implemented foundation and production assets

[MembershipRegistry](../../contracts/registries/MembershipRegistry.sol) stores independent restriction
orders for known people. The kernel's `IDENTITY_WRITER` can record, stay, resume or revoke them.
The registry checks scope, interval, status and revision. The first implementation in November stored
restriction facts only. In Justice, `JusticeApp` checks the decision and consumes its receipt in the
same transaction as the write. `JusticeIdentityWriter` handles separate identity changes.

The [membership interface](../../contracts/interfaces/IMembershipRegistry.sol) reports current
restrictions. Finite expiry changes the result without a write. Mutation counters alone cannot prove
that a snapshot reflects every change in eligibility.

Production uses Ethereum mainnet, chain ID 1. [LiberlandMerit](../../contracts/tokens/LiberlandMerit.sol)
mints the approved genesis supply once, up to 70 million LLM with 18 decimals. The production script
requires canonical Ethereum USDC at `0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48`, with 6 decimals.
Verify [token code and controllers](../Production-Assets.md) and rehearse the full genesis before release.

## Components and boundaries

The following diagram shows the original proposal. Use the current module list when preparing a deployment.

```mermaid
flowchart TD
    P[Person or accredited provider] --> AD[AdmissionPipeline]
    P --> AN[AnnulmentApp]
    P --> DC[DisciplineCaseApp]
    P --> RC[RecoveryApp]
    AP[BodyAppointmentApp] --> BR[Body membership facts]
    BR --> CD[CommissionDecisionApp]
    CD --> AD
    CD --> AN
    CD --> RC
    BR --> DC
    AD --> IW[IdentityWriter]
    AN --> IW
    DC --> IW
    RC --> IW
    IW --> IR[IdentityRegistry]
    IW --> MR[MembershipRegistry]
    IR --> ER[Electorate certification]
    MR --> ER
    SR[Canonical stake facts] --> ER
    IR --> RP[Right specific policies]
    MR --> RP
    RP --> VP[Voting and candidate policy bundle]
    ER --> VP
    DC --> CR[Financial determinations]
    CR --> CS[Compensation settlement]
    CS --> FA[Canonical custody and provenance]
    LD[LandDisputeCaseApp] --> LW[LandRegistryAppV2]
    LW --> LR[LandRegistry]
```

Arrows show specific calls or reads. Each writer must check the caller and the permitted effect.

| Component | Owns | Must not own |
| --- | --- | --- |
| Existing `IdentityRegistry` | Stable person records, wallet links and source revisions | New legal procedures or repurposed enum values |
| `MembershipRegistry` | Independent restriction orders, current summaries and write revisions | Citizenship changes, eligibility grants or financial custody |
| `IdentityWriter` | Fixed transition checks and authorised registry writes | Evidence evaluation, parliamentary tallying, broad status setters |
| `BodyMembershipRegistry` instances | People, terms, appointment nonces and roster facts for fixed body kinds | Runtime-configurable body powers |
| `BodyAppointmentApp` | Exact nominations, votes, appointment/removal/veto certificates | Civic status or free-form office administration |
| `CommissionDecisionApp` | Commission case/general decisions, assignment, conflicts and voting | Unrestricted state execution |
| `AdmissionPipeline` | Regular, descent and birth route procedures and final admission receipt | Treating accreditation as citizenship approval |
| `AnnulmentApp` | Annulment procedure, response/review/stays and lawful finding | Ordinary disciplinary revocation |
| `DisciplineCaseApp` | Council/Panel case procedure and separate membership/financial approvals | Citizenship or raw slashing |
| `RecoveryApp` | Exceptional recovery, consent, notice, objection/hearing and exact destination | External assets or private keys |
| `HonoraryRegistry` and minimal authorised workflow | Honorary recognition under its own approval rule | Political citizenship |
| Rights/policy bundle | Explicit eligibility rules over stable facts | Another mutable administration layer |
| Electorate successor if required | Source synchronization, aggregate certification and historical reads | Unbounded per-vote population scans |
| Financial modules | Exposure, case reservations, priority and exact funded settlement | General disciplinary asset confiscation |
| `LandDisputeCaseApp` | Land-law decision procedure | Direct discretionary registry edits |
| `LandRegistryAppV2` | Owner-consented acts and exact approved remedies | Choosing dispute outcomes |

The [interface sketches](INTERFACES.md) and [authority map](AUTHORITY-MAP.md) describe these roles.
Where bodies keep identical records, share an implementation and fix the body kind at deployment.
Avoid deploying a contract per case. Add another writer only for a separate authority or code-size limit.

## Existing core and policy dependencies

The router and timelock cannot be replaced. New module IDs require constitutional approval.
Registration alone grants no permission to update a registry. Each case uses a specific procedure.

The proposed dependency chain was as follows.

```text
MembershipRegistry and fixed right readers
    -> CitizenEligibilityPolicy successor with an explicitly defined legacy ABI meaning
    -> VotingPowerPolicy successor (pins citizen/right policy and electorate)
    -> CandidateEligibilityPolicy successor (pins citizen/right policy)
    -> CongressElectionPolicy successor (pins candidate and voting policies)
```

The electorate must use the same approved eligibility rules. Referenda and election cycles pin their starting policies. Changing only `CITIZEN_ELIGIBILITY_POLICY` leaves existing immutable dependencies in place. Current immutable dependencies are in [VotingPowerPolicy](../../contracts/policies/VotingPowerPolicy.sol), [CandidateEligibilityPolicy](../../contracts/policies/CandidateEligibilityPolicy.sol) and [CongressElectionPolicy](../../contracts/policies/CongressElectionPolicy.sol).

Every use of current good standing must be assigned a specific legal purpose in [Rights consumers](RIGHTS-CONSUMERS.csv). Political restriction does not automatically imply loss of property signing, repayment, or credit rights. Preserve the distinction between historical voting weight and current permission to cast.

## Proposed receipt flow

An approval binds its issuer/domain, subject/matter, kind/stage/revision, rules version, body context, reason commitment and every affected value.

1. The application records an approved effect. Provisional, immediately effective and final effects have separate permitted execution conditions under L05.
2. Anyone, including a voter, can submit the decision. The caller cannot change the approved effect.
3. The application invokes the named writer method. The writer verifies that the caller is the recognised issuer for that effect category.
4. The writer asks that same recognised issuer to consume the exact receipt through its category-specific consume method. The issuer authenticates the writer and checks current effective/final/stay conditions and one-shot use.
5. The writer checks the previous relevant state/version and makes the fixed transition. Any failure rolls back consumption and writes together.

Do not replace category-specific receipt methods with arbitrary `target`, `selector` or `calldata`. Keep consumption canonical in case state. Issuer replacement cannot discard consumed IDs or leave old issuers with indefinite standing powers. Positive authorisation fails closed, including on malformed return data or failed signature checks.

Scope expected-state hashes/nonces to the affected transition. An unrelated metadata edit, wallet migration or concurrent independent order must not permanently strand an otherwise valid approved effect. Any permitted retry or refreshed execution quote preserves the exact authorised legal effect. It cannot change its subject, scope or amount.

## Membership representation

Keep the base membership lifecycle separate from independent orders. Each order identifies the source decision, scope, effect interval and stay/revocation status. A reversal names the affected order. It cannot clear unrelated measures.

For example, one order restricts voting until 10 November and another restricts representation until
1 December. A third order restricts voting until 20 November. Cancelling the third order restores the
10 November voting deadline and leaves the representation order untouched.

The five rights are `Political`, `Community`, `Appointive`, `Representation` and `AppointmentEligibility`.
These labels do not establish which restrictions are lawful. L02 and L14 address those limits.

Each right uses an indexed maximum heap. A read checks at most five roots. Updating an order costs
logarithmic work per affected right. An explicit flag distinguishes an indefinite order from zero
expiry. Staying an order removes only its entries. Resuming restores the original end if it has not
passed. Revocation keeps the ID and source record. Expired entries can remain in storage without
affecting current eligibility.

The registry rejects future and expired orders at insertion. See [measurements](ENGINEERING-PROGRESS.md)
for the cost of reads and writes.

## Time and electorate certification

The original design considered two options. The Justice policy now excludes people from the roll
after membership removal, during unstaking welfare and below the stake minimum. Temporary political
restrictions affect the right to vote at the time of casting.

| Branch | Legal condition | Design consequence |
| --- | --- | --- |
| R0 | Membership restrictions do not alter constitutional roll/headcount | Keep roll semantics; apply rights in current cast/candidacy checks. Prove all direct consumers and historical rules still agree |
| R1 | Restrictions or restoration alter constitutional roll/headcount | Explicit membership source revisions plus bounded timed transitions and certified aggregates are required |

Under R1, the proposed electorate reads identity, stake and membership. Direct rights reads reflect the clock even without a keeper. A global queue can track the next relevant person transition and permit bounded processing. The queue alone cannot certify historical state.

Candidate certification records block/time, source revisions, policy epoch, aggregate totals and a time-validity horizon. Certification is unavailable while due work or synchronization gaps exist. Same-block source mutations refresh or invalidate that block's certificate. Catch-up in block N cannot certify N-1 retrospectively. Keep new process creation on a valid completed-block certificate; selecting an older block instead of the existing last-completed-block rule needs explicit API/legal review. Do not infer snapshots for unprocessed gaps.

The existing registries' 500,000-gas source-callback budget is a constraint on the successor. Keep callbacks to bounded fixed-size facts; no expiry sweeps or history scans inside them. Preserve detectable deferred synchronization and underfunding protections. Historical old-electorate support needs the active-process choice in L10 and S02.

## Proposed body rules

Commission case panels use fixed assigned participants and compact ballots. Congress fallback counts people across bounded seats. Senate fallback, if authorised, counts seat weight and distinct people separately. One person with many seats cannot satisfy a minimum-person rule.

Use separate mode epoch, roster revision and appointment nonce. Check terms when reading records and finalising decisions. A transaction-updated epoch cannot detect time expiry alone. L04 defines whether an incomplete stage restarts and which votes/deadlines survive. Do not turn this into a configurable majority engine.

Maintain canonical Commission ordering on authorised roster changes. Define sorting and tie-breaking rules. Hashing a name is not alphabetical ordering. Bound or resume assignment against a pinned roster revision, report exhaustion, and use only a legally approved shortfall remedy. Seven commissioners do not guarantee enough eligible disjoint reviewers. L03 and L11 govern exclusions, publication and remedies.

## Gas and storage requirements

- No unbounded history read from a vote, stake operation, rights check or mandatory execution.
- No per-case deployment or full-population snapshot calculation.
- Bound voter/signature, parcel, migration, expiry and claim-allocation work; allow progress across transactions where legally permissible.
- Use fixed-size eligibility views, compact headers and indexed retrieval-only events. Do not copy metadata strings to trigger a rights update.
- Pack fields by actual access pattern. Keep financial values full-width and specify rounding.
- Benchmark cold persisted state, maximum supported rosters, many historical orders and failed callbacks. Enforce chain bytecode limits. The proposal suggested a 22 KiB warning level for new modules.
- Keep the current compiler/dependency configuration for baseline comparison. A separate upgrade needs its own review.

## Specification gates

| ID | Decision or proof needed | Evidence for closure |
| --- | --- | --- |
| S01 | Membership overlap, activation, stay and expiry structure | Executable reference model and boundary/growth scenarios after L02/L05 |
| S02 | R0/R1 denominator choice and certified history | No-keeper, late-keeper, same-block mutation and policy-replacement proof after L02/L10 |
| S03 | Collective voting and rota | Full denominator examples, changing mandates, conflict exhaustion and maximum-size measurements after L03/L04 |
| S04 | Receipt/issuer continuity | Replay, interim/final/stayed effect and rollback scenarios; exact consume protocol |
| S05 | Exposure and loan compatibility | Every mutation reconciles, later deposits protected, loan terms preserved after L07/L08 |
| S06 | Supported land remedy catalog | Each approved remedy maps to a legal registry operation without unlocking unrelated disputes after L12 |
| S07 | Partial governance cutover | Every permitted independent execution order is safe; unsupported states explicitly stop affected operations |

Apply each gate to the affected workflow, including its integration with the token, restriction registry and decision primitives. [Acceptance scenarios](ACCEPTANCE.md), [foundation contracts and models](ENGINEERING-PROGRESS.md)
