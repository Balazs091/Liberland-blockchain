# Contract architecture

A transaction enters an application, which checks the caller and applies the relevant policy.
The registry checks that the application can write the record. A governance action also passes
through the router and timelock. Each boundary answers a different question about authority.

See [Governance](Governance.md) for voting and office rules. A deployment keeps its installed code
and records until a valid transition replaces them.

## Solidity 0.9.0 compatibility

Deploy matching apps, policies and registries together. A fresh genesis starts with empty registries.
Changing an address cannot import old records. See [integration and storage](Gas-and-Storage.md#integration-and-storage)
for the interfaces and data to reconcile. The custody and workflow guards require EIP-1153.

## Layers

| Directory | Responsibility |
| --- | --- |
| `contracts/core` | Select active modules, authenticate proposal sources and enforce execution windows |
| `contracts/registries` | Store records, balances, checkpoints and receipts |
| `contracts/policies` | Read registry facts and apply replaceable rules |
| `contracts/apps` | Handle user and government workflows |

The router and timelock are permanent. Replacing a workflow changes neither the records it used
nor the assets it held. See [Recovery](Recovery-Plan.md) for supported transitions.

## Identity profiles

In the [Justice profile](phase-a/JUSTICE.md) the designated bodies sign the exact effects of
private proceedings. The Justice app checks their authority and records each decision once.
A dedicated writer applies identity changes. The membership registry controls restrictions and
a separate escrow holds voluntary compensation.

The separate Sepolia foundation script prepares an isolated five-contract test environment for `LiberlandMerit`
and `MembershipRegistry`. Its explicitly test-only controller can seed three fixed synthetic identities once during
bootstrap and submit restriction effects as a designated test operator. Kernel bootstrap is then retired. This
environment has no router, timelock, elections, staking, USDC or legal decision workflows; its controller is never
a production authority. Both the script and controller reject other chain IDs. See
[Sepolia foundation deployment](Sepolia-Foundation-Deployment.md).

[System scope](System-Scope.md) compares the four deployments, including the test controllers.

## Legacy civic review authority

`CivicAppealReview` represents a committee of five reviewers bound to one IdentityApp. Three must agree. It can only uphold or
dismiss an exact appealed civic request; it has no arbitrary execution or custody. Each approved notice pins its
committee. The seven-day notice, single appeal, 30-day dismissal-on-timeout and two-day post-uphold execution delay
are defined in [Governance](Governance.md). Committee replacement is Authority-class constitutional governance;
replacing the app requires a reviewed state/process migration. Independent custody, conflicts and reasoned notice
remain operational duties; the contract cannot prove that five addresses belong to five independent people.

## Network manifests

Network parameters are intentionally separate:

- `scripts/parameters/EthereumMainnetParameters.sol`: chain ID 1, seven Congress seats, 90-day recurring cycles
- `scripts/parameters/SepoliaDemoParameters.sol`: chain ID 11155111, two Congress seats, 3-day recurring cycles

Both anchor Congress election ends to `17:00 UTC` (18:00 fixed CET, not daylight-saving CEST). Production imports a configurable shortened continuity cycle from the pre-migration system. Later cycles are a full 90 days. Late next-cycle creation advances to the next occurrence of the established UTC boundary and therefore cannot permanently drift to the transaction hour.

Production genesis has two stages. Preparation funds the staking vault before each stake credit and
seeds citizens, Senate seats, a President from the Senate and offices. Setup retains the Congress
and referendum registry writers, plus the identity writer in the Justice profile. Both stages check
the exact Merit runtime code. After citizen records are confirmed, `completeGenesis(address)`
installs the seven incumbents and the live continuity cycle in one transaction. The live cycle
uses the last completed block for its snapshot. The remaining transactions activate standing
writers, seal setup and retire bootstrap. See [interrupted completion](Ethereum-Mainnet-Deployment.md#interrupted-broadcasts).

## Stake custody and electorate invariants

`LLMStakingVault` is the sole custody boundary for redeemable active political stake:

- stake increases require an existing identity and exact ERC20 receipt
- setup credits require already funded surplus
- unstaking reduces aggregate active stake before the vault transfers LLM
- during ordinary operation, `StakeRegistry.totalActiveStake()` must not exceed the canonical vault's LLM balance;
  an approved custody transition must complete the old-vault handoff before the successor is treated as operational
- liquidations transfer active stake between person IDs and do not release liquid LLM

`ElectorateRegistry` replaces population-sized snapshot loops:

- every electorate-relevant identity/stake mutation advances both a per-person revision and an aggregate source
  mutation counter
- identity and stake registries require enough gas to offer the full bounded synchronization budget; caller-induced
  underfunding reverts the canonical write atomically. If the callback fails with its full allowance,
  the source write stands and the registry needs a later synchronization
- unknown person IDs cannot be injected through permissionless synchronization
- citizen-policy replacement starts a new epoch
- anyone may rebuild a bounded identity-index range
- readiness requires every known identity and every source mutation to be synchronized, so a missed callback is
  visible and permissionless `syncPerson`/bounded `rebuild` can catch it up
- the registry checkpoints readiness, aggregate headcount, aggregate active stake, and each person's civic-roll
  eligibility by block
- `snapshotAt(blockNumber)` returns historical aggregates in O(1) for already-pinned processes and rejects blocks
  whose checkpointed readiness was incomplete
- `snapshotAtCurrentEpoch(blockNumber)` additionally certifies current source-revision synchronization and the
  current policy epoch; new process creation must use this API
- `wasEligibleAt(personId, blockNumber)` and `StakeRegistry.activeStakeAt(...)` provide the matching person-level
  historical inputs
- both eligibility profiles suspend voting during the waiting period after unstaking. The legacy policy
  keeps an otherwise qualified person on the constitutional roll. The Justice policy excludes people
  during this period and while membership is removed. Process due expiries before opening a new vote.

`VotingPowerPolicy` immutably pins its identity, stake, citizen-policy, and electorate registries. Live referendum
and election creation requires that policy's electorate to equal the current kernel electorate, then calls
`snapshotAtCurrentEpoch` for the last completed block. A policy rebuild or missed-callback catch-up completed in
block N therefore cannot authorize creation in block N, whose last completed block is N-1; creation resumes in block
N+1 using block N. Historical `snapshotAt`/`wasEligibleAt` reads remain available to already-created processes through
their pinned policy bundle even if the kernel later replaces its voting policy or electorate. Casting still requires
current good standing as well as eligibility and stake at the stored snapshot block. This prevents a later
eligibility or stake change from manufacturing weight while also preventing a currently suspended or otherwise
ineligible wallet from voting on old status.

## Governance and module evolution

The core accepts only the action types defined in `GovernanceTypes`.

- queued actions use deterministic identifiers, pin the target address, have a minimum delay and expiry, and cannot execute twice
- referendum, Congress, Senate, and office origins resolve to the current kernel-approved module and are separately authenticated by the router
- the permanent core checks action types and targets. Each approved application limits what its branch can propose
- current Congress and Senate apps expose no positive or unrestricted execution function; the current Senate remains limited to negative powers
- treasury assets leave only through the authorized ERC20 path and an exact active budget commitment
- independently approved actions can execute atomically as a batch; each member remains separately executable,
  so dependency/intermediate-state review remains necessary
- a `ModuleBundleUpdate` executes one immutable plan of at most 16 sorted existing non-Core
  replacements as a single action. A constitutional-threshold referendum commits the complete expected pointers,
  new addresses/runtime hashes and evidence hash. Queue and execution recheck all members; the kernel writes all
  pointers before its one optional citizen-policy rebuild callback. Senate/review controls remain. Senate and
  constitutional-review replacements cannot be bundled, preserving their exact self-replacement exceptions

Anyone can publish an immutable plan in `ModuleUpgradePlanRegistry`. Execution requires a vote.
The plan ID binds the chain, kernel, registry and contents. Each action keeps its original registry.
A second vote can authorize a [return to the current addresses](Recovery-Plan.md#queue-a-rollback-before-activation)
before the upgrade takes effect. At execution every expected incumbent must match. Neither plan
migrates storage, custody or pending processes.

The kernel checks the final [referendum configuration](Upgrade-And-Liveness.md#protect-the-next-vote)
when voting dependencies change. The app and its registry writer must change together.
`ReferendumApp` creates a read-only `ReferendumProposalValidator` to keep its runtime below
Ethereum's size limit. The helper has no writer or governance authority.

The permanent timelock rejects zero or greater-than-`uint32.max` configured durations for every action class and
its execution window. Schedules use widened arithmetic and reject unrepresentable timestamps. These are technical
configuration bounds, not recommended political delays; both manifests retain their documented day-scale values.

`ConstitutionKernel` assigns each known ID a module class. The following thresholds describe
the referendum path. The router authenticates the originating app. For a single pointer update,
the core relies on that app to enforce its proposal rules. Check every origin's permissions when
replacing it, even if its ordinary job has nothing to do with upgrades.

- `Core`: router and timelock; never repointable
- `State` covers registries and apps that hold records or funds. The vote requires both constitutional thresholds.
  Operators must plan and verify the migration separately.
- `Policy` and `Authority` require both constitutional thresholds. `Authority` includes
  every router origin, the constitutional-review hook, and `DecisionApp`/`CabinetApp`, whose module pointers
  directly authorize OfficeRegistry writes
- `Application`: bounded workflow pointers without direct registry authority, routing power, or review hooks; ordinary
  module-governance threshold
- `Undefined`: new extension IDs require the double threshold both to register and to replace later

Register a new ID with `ModuleRegistration`. Replace a single non-core module with `ModulePointerUpdate`.
Use `ModuleBundleUpdate` for eligible changes that must take effect together. Each proposal identifies
the exact addresses and passes through the timelock and Senate controls.

`PAYOUT_QUEUE` belongs to the State class because it stores pending payment requests. Changing a
state pointer requires a plan for the ledger, custody and pending actions. The staking vault,
Treasury vault and retired lending pools each have a specific handoff or settlement method.

The router checks the action format. The active application determines which actions its branch
may initiate. Replacing an origin therefore requires the constitutional threshold. An approved
change of origin still leaves each treasury disbursement subject to a matching budget commitment.

Optional negative-power hooks receive a bounded 100,000-gas static call with fixed return buffers and exact canonical
ABI validation. Absent, reverting, over-budget or malformed hooks are ignored; valid active cancellation,
suspension, veto and review records remain enforced. Caller underfunding reverts rather than bypassing a valid
hook. Replacement interfaces must fit this gas budget. A defective `ReferendumApp`, voting/policy dependency or
unrecoverable electorate can still disable the only public module-replacement voting route. That route includes the documented political checks; the design provides no permanent second ballot or recovery
administrator.

Two exact self-replacement exceptions remove each incumbent hook's direct control over its own replacement:

- the incumbent Senate app cannot cancel or hold open the active referendum that proposes a `SENATE_APP`
  replacement, cannot directly cancel the resulting queued action, and the timelock does not consult that app's
  pending-cancellation hook for that exact action; and
- the constitutional-review pause hook is not consulted for the exact `CONSTITUTIONAL_REVIEW` pointer replacement.

These exceptions do not bypass the referendum threshold, queue delay, pinned target, or any other validation.
They do not prevent cross-lock: constitutional review can block the Senate replacement while Senate blocks the
review replacement. Atomic batches cannot resolve a cycle in which either first action is blocked. See
[Upgrade and Liveness](Upgrade-And-Liveness.md) for explicit recovery limits and dependency/migration review.

New workflows resolve their live policy/app pointers through the kernel. Once a referendum or Congress election is
created, it stores the exact policy bundle and voting-power snapshot block used for that process, so a later module
replacement cannot change an active vote's rules. Immutable references are reserved for stable registries, custody
assets, or the internally consistent dependencies of one immutable policy bundle.

The Senate counts at most 100 seats. The seat registry records the time each occupancy ends and
checkpoints the total occupied seats on assignments and vacancies. A cancellation, referendum veto
or sub-legal repeal uses the policy minimum at opening and the seats and votes immediately before
the deadline. Later seat changes cannot alter the result. The current policy and action state still
determine whether cancellation is allowed. Disbursement suspensions and renewals use current seats,
threshold and duration. See [Senate votes](Governance.md#senate-votes).

Political authority is person-bound where continuity matters. Congress membership, Senate-seat authority, the
President, Prime Minister, ministers, and term-bound ministry-office administration follow the identity registry's
single active wallet after an approved migration. Historical records identify the original wallet.
Clients use `activeWalletOf(personId)` for the current signer. Generic office appointments remain
wallet-bound unless the appointing app explicitly supplies a person ID.

`ExecutiveRegistry.primeMinisterMandate()` advances on every appointment. Each minister record keeps
that mandate number and its winning Congress vote count. A registry migration must preserve both,
along with deputy appointment order in `PresidentRegistry`. A Cabinet app migration must account for
open dismissal motions and ballots. See [minister dismissal](Governance.md#minister-dismissal).

Justice admission binds `ministerMandateHash` to `keccak256(abi.encode(minister))` using the entire
Interior `MinisterRecord` returned by `ExecutiveRegistry.getMinister`. Its final two fields are
`uint32 appointingSupport` and `uint64 appointingMandate`. Keep the recorded wallet in the hash even
when the active signing wallet changes. The six-field encoding gives a different hash. Rebuild any
admission prepared with that encoding and collect fresh signatures. Verify the registry ABI with
Cabinet, Justice and country elections before switching registry versions.

The registry permits the same wallet or known person to administer multiple offices. Each office retains its own
roles, appointment identifiers, clerk epoch, activity and term; changing one office does not alter the others.
Shared control does not satisfy distinct-officer approval or independent-review requirements. Production genesis
separately requires distinct office-admin addresses in its deployment script; ongoing controller separation is an
operational requirement, not a registry-wide reservation.

The land and company apps share `RegistryApproval`. A verified clerk approves the exact call and
record versions. A different verified administrator finalizes it within 14 days. The ledgers keep
review counters alongside parcel and company timestamps. Drafts, applications, filings, signed land
transfers and dispute decisions follow separate procedures.

A land title identifies the legal party by type and permanent ID. The live `LandPartyPolicy` resolves current person, company, and office signers; `LandRegistryApp` requires
seller and buyer EIP-712 consent plus registrar finalization. Parcel/title versions chain content and source-document
hashes, while subdivision, merge, and boundary adjustment update their complete bounded parcel set atomically. The
stable registry stores no geometry, documents, transaction fees, or insurance funds. Those belong in reviewed
replaceable workflows or dedicated future registries once their law is defined. See `docs/Land-Cadastre.md`.

Each Congress candidacy belongs to a person for one cycle. The application wallet remains the recorded
ballot target even if a different person later receives that address. A current active wallet
may also be used as a reference while it still resolves to the candidate's person. A migration does not create a
second candidacy; withdrawal follows the caller's current active-person link, finalization checks that person's
current active wallet, and any resulting seat is assigned to it.

A seated member keeps their mandate through stake loss, unstaking welfare or citizenship suspension. Permissionless
`recallMember(wallet)` requires loss of citizenship. Election activation and runner-up promotion still require
candidate eligibility.

If an occupied seat's person has no active wallet, anyone may call `recallUnrepresentedSeat(seatIndex)` to vacate it
and attempt ordinary runner-up succession. The call proves the zero-active-wallet condition on-chain and reverts
while the person remains represented; it is not an administrative or discretionary recall power.

Term-bound office authorization expires in read paths without a cleanup transaction. After
`adminAuthorizationEndsAt`, `roleOf`, `isOfficeClerk`, and returned clerk activity all fail closed. President-election
ballots likewise cannot be cast while a President remains in term; a new election begins only after vacancy or term
expiry.

Senate seat assignment, transfer, and succession require the acquiring identity to have current `Citizen` status.
A holder who later renounces can still transfer or vacate the proprietary seat; the current app does not silently
confiscate it or leave it without an exit path.

## Elections and referenda

[Country representatives](Governance.md#country-representatives) use one State module,
`registry.country-representative-elections`. It stores seats by country and votes by election, round and
person. Each ballot updates the leader. A runoff uses the previous high score as a shared starting value,
so finalization never scans candidates or voters. Voting uses the current citizen policy and requires
its identity and stake ledgers to match the kernel. A separate membership ledger still applies on
governed Sepolia. The contract checks the executive registry for the serving Foreign Minister before
allowing a change to the country list. Each change affects future elections only. The election contract
accepts writes after bootstrap retirement while the kernel points to it and its identity registry.
Replacing it requires a plan for mandates, open races and receipts.

Congress ballots exist only inside their submitted cycle. Recasting replaces the full cycle ballot; `clearBallot(cycleId)` removes it. No preference or vote total carries into a later cycle. Person-keyed cycle receipts prevent wallet migration from producing a second vote.

Ordinary referendum voting is stake-proportional, without an equal base vote or merit cap. Constitutional amendments and
sensitive module changes require supporting voters to reach at least 50% of the snapshotted electorate and
supporting voting power to reach at least 65% of weighted votes actually cast. Constitutional aggregate electorate
values are snapshotted when the referendum is created. `StakeRegistry` also checkpoints each person's active stake.
Referenda and Congress elections use the last completed block at creation, require current-epoch electorate
certification, and pin the matching voting policy. Stake moved, unstaked, or liquidated after creation therefore
cannot be counted again by another person in the same process. The already-finalized seed office-term record uses
its setup block and has no live ballot. The production live continuity cycle requires a certified completed block
after setup citizen mutations. Production parks Congress and referendum registry writers until genesis completion;
authenticating an early seeded citizen alone does not prove the roll is complete. Demo setup overwrites snapshot fields with the
actual setup transaction block. That demo-only shortcut is illustrative: another checkpoint written later in the
same block can change the value returned for that block. Production never deploys `DemoSetupAuthority`; after its
separately documented one-time genesis import, every newly created production process uses the same
last-completed-block/current-epoch checks as Sepolia live creation.

Public-petition support is person-keyed and bounded to two people. Before submission, reads count current eligibility
and the next cast prunes stale receipts. Two supporters start a Law-tier repeal referendum.
The law stays in force until the vote passes and the timelock executes the repeal. Submitted signatures are historical; failed
or canceled rounds can reset with a new nonce and fresh signatures. The PublicVetoApp pointer is an Authority.

Congress candidate admission has no policy quota. Its candidate registry creates an immutable `CongressRankingStore`
for derived finalization state; the same governed registry writer controls both. Permissionless app calls process
at most 32 scores and consider at most 32 ranked candidates per call, continuing until the fixed outcome is complete.
Scores/ties are immutable after voting; current qualification is checked during selection and before activation.
Disqualified candidates do not re-enter that count. Only elected/runner-up ordinal ranks are materialized.

Election finalization completes only its pinned cycle. The default `finalizeElection(uint256)` workload is 32;
`finalizeElection(uint256,uint256)` accepts 1..32 to lower per-call work. Heap operations remain O(log N), and
selected outcomes are revalidated. Anyone explicitly creates the next cycle when current policy/electorate
readiness permits; failed future scheduling cannot undo an already completed count.

Congress decisions are bound to the Congress term that prepared them. ERC20 transfer and ministry-funding decisions also require the source to authorize the exact decision ID; an allowance alone is not decision consent.

## Money, offices, and lending

The protocol uses ERC-20 tokens. LLM backs voting power and serves as collateral. Stablecoins fund
spending and loans. Native ETH pays for gas. The contracts reject payments in ETH.

Deploy `LiberlandMerit` before protocol genesis. Its constructor mints the approved supply once to the
specified recipient. The token uses 18 decimals and caps supply at 70 million LLM. No administrator
can mint the unused balance. The production script checks the token's runtime code hash, decimals,
cap and supply. It selects canonical Ethereum L1 USDC as the lending asset. Confirm both addresses
and the USDC proxy implementation before funding. The treasury pays rewards from existing reserves and cannot mint tokens or
make arbitrary token calls. See [production assets](Production-Assets.md).

Treasury spending uses an explicit per-asset policy allowlist. Budget approvals use Law-tier referenda but record
budget envelopes, not LegislationRegistry entries. Ordinary public repeal therefore does not revoke an envelope
or its queued payouts; this is the retained budget lifecycle. Each payout records its proposer and a second approving officer. Both must use the active wallets of distinct
verified people. Routing rechecks those identities, their appointments and the proposer's spending policy. At execution, `TreasuryVault` independently matches the
request ID, budget ID, amount, and asset against the stable budget registry commitment and rejects tokens whose
recipient balance delta is not the exact requested amount.

The stable `BudgetEnvelopeRegistry.isRequestExecuted(requestId)` marker prevents paid-ID reuse through replacement
queues/vaults that retain the ledger. Only the current TreasuryVault marks execution, atomically with the exact token
transfer. Its vault-local receipt remains for original-queue reconciliation; queue state and committed-to-spent
accounting may lag execution until permissionless synchronization. Current and original commitment writers cannot
release paid capacity or mark unexecuted commitments spent. A registry migration must preserve consumed IDs.
`OfficeExecutor` pins its queue immutably; a queue pointer alone does not redirect that executor or copy proposals.

An authorized office may cancel a proposed payout directly. For a routed payout, `OfficeExecutor` first cancels its
timelock action, then `PayoutQueue` records cancellation and releases the budget commitment. If the action was
already canceled externally, it synchronizes the original veto outcome without canceling a second time. Permissionless
`syncPayoutState` can reconcile executed, Senate-canceled, or expired actions. Execution reconciliation verifies the
disbursement against the vault address pinned in the queued action, not a later live vault pointer.

`ContributionReward` is an LLM-only, Finance-admin-proposed, second-officer-approved disbursement class for verified donations of time, money, or
other accepted contributions. It requires a nonzero evidence hash and nonempty evidence URI, uses the sensitive queue
delay, and must draw against a referendum-approved contribution-reward budget. Verification standards remain an
operational policy represented by the evidence document rather than an on-chain adjudication system.

Every Senate suspension or renewal of a queued disbursement stores and emits a nonzero hash of its published
reasoned objection. The transaction sender must hold a seat that currently supports that suspension. The hash and
sender identify the objection and who submitted it. The contract cannot establish what the document says
or whether it remains available.

`MinistryTreasury` keeps a separate balance for each office and asset. The administrator can spend
that balance directly. Daily limits apply to each clerk separately for each office and asset.
Pool shares belong to an office and a specific pool. `poolSharesOf` and ordinary supply and
withdrawal calls use the currently governed pool.
`poolSharesAt`/`withdrawFromPoolAt` preserve access to an office's shares in a retired pool after a reviewed pool
replacement. A ministry cannot spend or redeem another office's accounting.

The lending pool resolves risk, interest and oracle policies through the kernel. Mainnet starts with
a zero maximum loan-to-value ratio, so the pool accepts deposits but rejects new borrowing. The initial
oracle quotes a fixed 2 USDC per LLM. Replacing the oracle leaves the borrowing limit unchanged.

The pool tracks each borrower's scaled debt under a single RAY-denominated borrow index. It records
the effective borrow rate and reserve factor for each interval. A cash donation or policy replacement
cannot change interest already earned. `currentDebtOf` previews pending interest. `totalBorrows` and
`borrowIndex` return stored values until `accrueInterest` or another pool operation updates them.

Rate inputs are nominal APR compounded each second, not APY. The policy and pool enforce a shared 200% nominal
annual rate ceiling and the pool requires the policy's RAY scale. The existing 113% maximum launch rate is unchanged.
When total scaled debt becomes zero, the borrow index and its interval reset to RAY without changing any remaining
claim, reserves or LP shares. Never-cleared debt retains finite precision and arithmetic headroom; see
[Lending and Treasury](Lending-And-Treasury.md) for numerical bounds and economic limitations.

Stake liens raise the required active-stake floor and slashing cannot bypass that floor. The citizenship floor is
snapshotted when a person's loan begins and cleared only when its owning pool explicitly closes the loan, even
if liquidation previously exhausted the lien. This prevents a later policy increase from
retroactively freezing liquidation. Risk-policy construction also enforces
`liquidationThreshold * (1 + liquidationBonus) <= 100%`. Liquidation transfers active stake to the liquidator.
`absorbBadDebt` rejects a write-off only while recoverable collateral can liquidate the smallest asset repayment that
actually reduces scaled debt. Reserves cover losses first. Any shortfall reduces supplier share value.
Treasury support requires separate approval.

Each draw pledges all active stake above the higher of the protected and retained floors. Later deposits
only secure the loan if the borrower calls `pledgeStake` or draws again. Health, liquidation and write-offs
use the smaller of the remaining lien and stake above both floors, even after the pool retires.

Loan ownership is pool-specific. Only the jointly selected current pool may increase liens; retired books can settle
their own existing borrowers through bounded lien-registry operations, without general stake-transfer authority.
For every pool, seized stake plus the remaining lien cannot exceed the prior lien. New origination also requires the pool's
immutable identity/stake/lien references to match canonical ledgers.
A replacement pool cannot originate another loan for that person until the old loan closes. Debt and LP claims stay
in the old pool. Budget commitments similarly retain their original accounting writer for bounded finalization or
release after queue replacement, without granting the retired writer new reservation rights.

Pending companies cannot accumulate directors, share classes, shares, or filings, so rejection/resubmission cannot
inherit hidden pre-approval state. Director and share mutations require `Active` or `ComplianceWarning` status;
already-approved `Suspended` and `Dissolving` companies may still file compliance documents. `Dissolved` is terminal.

## Operational limits

The core has no emergency key or general executor. A sensitive action must clear the queue and can
run only once. Congress ballots expire with their cycle. The production scripts exclude demo minting
and self-registration. A land record can change only through the defined registry operations.

See [User journeys](User-Journeys.md) for each role, [System scope](System-Scope.md) for omissions
and [Constitution alignment](Constitution-Alignment.md) for differences from the pinned draft.
