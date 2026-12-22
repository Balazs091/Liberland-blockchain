# Frontend guide

These examples use React, `viem` and `wagmi`. Match the ABI to the deployed source before enabling
writes. The [Solidity 0.9.0 build](../docs/Build.md) adds six read methods. A quote or ballot preview
describes the block you read. The contract checks again when it processes the transaction.

## Read the rules from the deployment

| Client question | Contract |
| --- | --- |
| Who has citizenship? | `IdentityRegistry` |
| Who is in good standing? | The active citizen policy for the selected profile |
| How much voting power does this person have? | `VotingPowerPolicy` for Congress and referenda. Country elections count one vote per eligible person. |
| Who can stand for Congress? | `CandidateEligibilityPolicy` |
| When does a Congress election open or close? | `CongressElectionPolicy` and the stored cycle |
| How much can I unstake and when? | `UnstakingPolicy` and the stake registry's protected floor and liens |
| Who can acquire land or sign for a party? | `LandPartyPolicy` |

## Network configuration

1. Confirm the deployment receipts, source revision and runtime code. A simulation may also write a manifest.
   Check the [Sepolia deployment record](../docs/Sepolia-Demo-Deployment.md) for historical addresses.
2. Reject a mismatch between `config.chainId` and `walletChainId` before enabling writes.
3. Parse `treasuryPrefundUsdc`, `treasuryPrefundLlm` and `stakingBackingSurplus` with `BigInt(...)`.
   These decimal strings contain base-unit amounts that can exceed JavaScript's safe integer range.

For the original demo, copy `deployments/sepolia-demo.json` into `frontend-export/sepolia-demo.json`
after confirming the broadcast. Git ignores the generated file. `sepolia-demo.example.json` shows
the schema only. Check `config.identityApp === config.demoCitizenGateway`. Both names refer to one
contract. Keep `registerSelf` and `confirmCitizenship` on a separate demo screen.

For production, use `deployments/ethereum-mainnet.json`. The example is
`ethereum-mainnet.example.json`. At genesis, `genesisCongressSeatCount` is 7.
`genesisCongressContinuityCycleId` and `genesisCongressContinuityEnd` identify the imported cycle
and its Unix end time. Read current state from the registries.

### Network-specific onboarding

Citizenship applications and evidence stay off-chain in both profiles. Resolve the verified deployment profile
before enabling writes. Never invent a `personId`. Reserve `registerSelf` for the demo.

#### Justice-enabled production

When the verified deployment has `justiceEnabled: true`, use the current `justiceApp` and
`justiceIdentityWriter`. Check the kernel's Justice module and
`JusticeApp.isCurrent()` before enabling writes. On mismatch, disable these actions without falling back to an office workflow. [Justice procedures and operator handoff](../docs/phase-a/JUSTICE.md#operator-handoff)
describe the exact unsigned packet and public disclosure point. Signed identity decisions use
`JusticeApp.executeIdentity`. For restrictions and awards use `executeMembership` and `executeFinancial`.
For actions requiring notice, post only the [private case commitment](../docs/phase-a/JUSTICE.md#starting-the-notice-period)
through `JusticeDecisions.recordNotice`. Check the recorded time and private service proof before signing.
A protected office holder must leave office before exceptional recovery.
Voluntary wallet migration uses `JusticeIdentityWriter.requestWalletMigration(newWallet, expiresAt)`
from the old active wallet and `acceptWalletMigration(personId, requestId)` from the destination. The case
file, evidence, deliberation and pre-disclosure signing packet do not belong in the public UI.

#### Office-mediated deployments

For the legacy profile, follow the Identity Office procedure.

1. Resolve `identityOfficeId()` from `IdentityApp`, then read the current admin from
   `officeRegistry.getOfficeRecord(identityOfficeId)`.
2. The admin calls `identityApp.registerIdentity(personId, input)`, where `input` contains `metadataHash`,
   `metadataURI`, `verificationStatus`, `citizenshipStatus`, `ageClass`, `correctionFlag`, and `finalSuspension`.
   Use a new person ID, `None` or `EResident` citizenship status and `finalSuspension == false`.
3. The admin calls `identityApp.linkWallet(personId, wallet, WalletLinkStatus.Active)` to propose the first wallet.
   The proposed wallet must call `identityApp.acceptInitialWallet(personId)` before it becomes active.
4. `setCitizenship(personId, Citizen)` only grants a verified adult non-citizen citizenship. It cannot suspend,
   revoke, or reverse final suspension. Use the separate civic-change notice workflow below for civic edits.

Only the Identity Office admin may register identities, link wallets, or set citizenship. Identity Office clerks may
approve/cancel wallet migrations, but they cannot onboard a person. The public UI should poll
`identityRegistry.getWalletLink(wallet)` and `getWalletIdentityRecord(wallet)` after the off-chain application is
submitted.

On the full Sepolia profiles, call the inherited `IdentityApp` methods at the gateway address.

#### Voluntary wallet migration in the legacy profile

- old active wallet: `requestWalletMigration(newWallet)`
- read `requestId = walletMigrationId(personId)` and display the full person/old/new/nonce/evidence tuple
- destination wallet: `acceptWalletMigration(personId, requestId)`
- Identity Office admin or clerk: `approveWalletMigration(personId, requestId)`
- anyone after `migrationDelay()`: `finalizeWalletMigration(personId)`
- old wallet or Identity Office officer: `cancelWalletMigration(personId)`
- status read: `getWalletMigration(personId)`

The new wallet must be unlinked, and the person's stake remains attached to `personId` throughout migration.
Read the deployed `migrationDelay()`. Both network settings specify two days.

Lost-key recovery uses `proposeWalletRecovery(personId, newWallet, evidenceHash)` from the admin, destination
acceptance, a different officer's approval, and seven days after approval. The old wallet may cancel but is not
needed to finalize. `getWalletMigration` includes nonce, consent, recovery flag, proposer/approver and evidence.
Never reuse an old request ID after cancellation. A current destination may also cancel its consent/request.

For civic changes, use `proposeCivicChange(personId, proposedCivicFields, evidenceHash)`, a different officer's
`approveCivicChange(personId, requestId)`, then `finalizeCivicChange(personId, requestId)` after seven days.
Read `getCivicChange` for the pinned committee, notice and appeal state. The affected active wallet can submit one
`appealCivicChange(personId, requestId, evidenceHash)` strictly before notice expiry, staying execution. Three of five
independent `CivicAppealReview` accounts approve the identical request/outcome/reason hash using `castRulingVote`.
Anyone can `executeRuling` after sufficient support. Dismissal deletes the case. Upholding preserves the original
notice and adds two days after ruling. At 30 days without an executed ruling, anyone calls `expireCivicAppeal`
to dismiss. Officers may withdraw a case, but never the subject, even if also an officer. `correctMetadata` only
changes hash/URI. Self-renunciation remains immediate and invalidates pending civic edits. Reinstatement requires
the civic process. Show stale appointment IDs after officer revocation/regrant.

### Deployment-only demo authority

`demoAuthority` points to the `DemoSetupAuthority` contract. Its immutable `owner()` identifies the
deployment wallet. Check the contract and confirmed transactions, and document who controls that wallet.

After seeding, verify on-chain that all registry authority pointers have moved and that the kernel,
router and office executor have retired bootstrap. Only then enable the client. A retired setup
contract has no live administrative or recovery controls.

## Governance timing

- read `actionTimelock.minimumDelay(actionType)` for the currently deployed delay
- read `actionTimelock.getAction(actionId)` for `earliestExecutionTime`, `expiresAt`, `targetModuleAddress`, and final state
- use `actionTimelock.isActionExecutable(actionId)` for the execution button. It also detects a stale pinned target
- a queued action reverts if its target module changes before execution
- change the referendum app and its registry writer in one `ModuleBundleUpdate`. Separate actions
  in `executeActions` must each leave a compatible referendum configuration
- show the vote and expiry for a [preapproved return](../docs/Recovery-Plan.md#queue-a-rollback-before-activation).
  Check all expected addresses and simulate execution even when the timelock reports readiness
- for a `State` module replacement, require the migration manifest in the proposal UI. Updating a pointer leaves
  the old records and assets in place
- hide Senate veto and cancellation controls for exact `SENATE_APP` replacement and constitutional amendments,
  including the shared treaty tier. Both the referendum and its queued action ignore pending Senate votes
- the constitutional-review pause hook is skipped only for the exact `CONSTITUTIONAL_REVIEW` replacement
- optional hooks use a 100,000-gas cap, fixed output buffers and canonical ABI checks. An underfunded call reverts. Estimate transaction gas with these callback budgets included
- mutual Senate/review blocking and broken referendum dependencies
  can still halt replacement. Batch members remain independently executable. See `../docs/Upgrade-And-Liveness.md`
- For `InvalidAdoptionSchedule` and `InvalidActionSchedule`, correct the timestamps.
  The referendum end plus adoption delay, and queued execution/expiry times, must fit `uint64` seconds.

## Page 1. Finances

Show the connected wallet's liquid and active LLM, voting power, welfare end time and recent transfers.
Use `LiberlandMerit` for production and governed staging. The original demo uses `LLMToken`.

### Core reads

For the connected wallet `wallet`:

1. `identityRegistry.getWalletLink(wallet)`
2. `identityRegistry.getWalletIdentityRecord(wallet)`
3. `llmToken.decimals()`
4. `llmToken.balanceOf(wallet)`
5. If `personId != 0x0`:
   - `stakeRegistry.getStakeRecord(personId)`
   - `stakeRegistry.activeStakeOf(personId)`
   - `stakeRegistry.welfareUntilOf(personId)`
   - `stakeRegistry.isInWelfare(personId)`
   - `unstakingPolicy.unstakePortion(activeStake)`
   - `unstakingPolicy.welfarePeriod()`
   - `citizenEligibilityPolicy.isCitizenInGoodStanding(wallet)`
   - `votingPowerPolicy.votingPower(wallet)`

### Staking and withdrawals

Both profiles use a 30-day welfare period after unstaking. `unstake()` releases one portion immediately
and starts the waiting period. A stake floor or lien may reduce the amount. There is no second claim step.

LLM uses 18 decimals. Convert whole amounts to base units for calls. For example, 5,000 LLM is
`5000e18`. Use the same conversion for bonds and quorums. Both tokens have a cap of `70_000_000e18`.
Only the original demo token allows public minting.

1. Read the identity workflow above for the selected profile.
2. Call `llmToken.approve(stakingVault, amount)`, then `llmStakingVault.stakeFor(personId, amount)`.
3. To withdraw a portion, call `llmStakingVault.unstake()` from the active wallet.

The original Sepolia demo also offers `llmToken.mint(wallet, amount)` and
`llmToken.approve(demoCitizenGateway, amount)` followed by `demoCitizenGateway.stake(amount)`.
For demo withdrawals, call `demoCitizenGateway.unstake()`.

### How to read welfare end

Read `stakeRegistry.welfareUntilOf(personId)`. Treat the citizen as in welfare while `block.timestamp < welfareUntil`.

### Transaction history

Index the events for the selected profile.

- ERC-20:
  - `Transfer(address,address,uint256)` from `LLMToken`
  - `Approval(address,address,uint256)` if useful
- legacy identity app and registry
  - `WalletMigrationRequested`
  - `WalletMigrationApproved`
  - `WalletMigrationFinalized`
  - `IdentityRecordUpdated`
  - `WalletLinkUpdated`
- Justice identity writer
  - `WalletMigrationRequested`
  - `WalletMigrationExecuted`
  - `WalletMigrationCancelled`
  - `WalletRecovered`
- demo gateway
  - `DemoRegistrationSubmitted`
  - `DemoCitizenshipConfirmed`
  - `DemoMeritsStaked`
  - `DemoUnstakeExecuted`
- registry:
  - `StakeIncreased`
  - `UnstakeExecuted`

For production staking, index events from the vault, registry and token.

## Page 2. Congress elections

Allow eligible citizens to view the latest Congress election cycle, inspect candidates, and submit or replace a weighted prioritized ballot.

### Contracts

- `CongressElectionApp`
- `CongressCandidateRegistry`
- `CongressElectionPolicy`
- `CandidateEligibilityPolicy`
- `VotingPowerPolicy`
- `CitizenEligibilityPolicy`
- `IdentityRegistry`

### Core reads

1. `congressCandidateRegistry.latestCycleId()`
2. `congressCandidateRegistry.getCycle(cycleId)`
3. `congressCandidateRegistry.getCurrentOfficeTerm()`
4. `congressCandidateRegistry.currentCongressMembers()`
5. `congressElectionApp.currentCongressCycleId()`
6. `congressCandidateRegistry.getCycleCandidateCount(cycleId)`
7. For each index:
   - `congressCandidateRegistry.getCycleCandidateAt(cycleId, index)`
   - `congressCandidateRegistry.getCandidate(cycleId, candidate)`
8. For connected user:
   - `cycle.policy -> CongressElectionPolicy.isEligibleVoter(wallet)`
   - `CongressElectionPolicy.votingWeightAt(wallet, cycle.votingPowerSnapshotBlock)`
   - `candidateEligibilityPolicy.isEligibleCandidate(wallet)`
   - `votingPowerPolicy.votingPower(wallet)`
   - `congressCandidateRegistry.getBallotReceipt(cycleId, wallet)`
   - `congressCandidateRegistry.getBallotAllocationCount(cycleId, wallet)`
   - `congressCandidateRegistry.getBallotAllocationAt(cycleId, wallet, index)`

- `latestCycleId()` is the source for scheduled, nomination, voting, and recently finalized election-cycle screens
- `currentCongressCycleId()` returns the active Congress term. It stays `0` until an election is finalized and seats are activated
- a newly deployed demo can include a seeded active voting cycle. Read its id from `sepolia-demo.json.congressCycleId` as a fallback, but still prefer `latestCycleId()` on-chain
- read the current election policy from `congressElectionApp.congressElectionPolicy()` when previewing a new cycle.
  For an existing cycle use its stored `policy` and `votingPowerSnapshotBlock`
- `currentCongressMembers()` is the preferred direct getter for the active Congress directory and resolves migrated
  members to their current active wallets
- live cycle creation uses the last completed block, requires the selected voting policy's
  `electorateRegistry()` to match the current kernel electorate, and calls
  `electorateRegistry.snapshotAtCurrentEpoch(votingPowerSnapshotBlock)`. If a citizen-policy rebuild or missed source
  callback makes the electorate unready, show maintenance state. Catch-up/rebuild completion in block N permits
  creation starting in block N+1
- `snapshotAt(blockNumber)` and `wasEligibleAt(...)` remain historical reads for a process that already pinned its
  policy and electorate. Do not use `snapshotAt` as readiness certification for a new process
- an active voter needs current good standing, `electorateRegistry.wasEligibleAt(personId, snapshotBlock)`, and
  historical stake at that block
- `DemoSetupAuthority` pins them to its current transaction block, and a
  later checkpoint in that same block can change the historical read. Production uses the last completed block

### Calls and write actions

- preview the deterministic next cycle:
  - `congressElectionApp.previewNextElectionWindow()`
- create the deterministic next cycle when there is no unfinalized cycle:
  - `congressElectionApp.createNextElectionCycle()`
- create an explicit cycle window:
  - `congressElectionApp.createElectionCycle(nominationStart, votingStart, votingEnd)`
- apply as candidate:
  - `congressElectionApp.applyAsCandidate(cycleId, applicationHash, applicationURI)`
- withdraw candidacy:
  - `congressElectionApp.withdrawCandidacy(cycleId)`
- cast or replace ballot:
  - `congressElectionApp.castBallot(cycleId, candidates, allocations)`
- clear ballot:
  - `congressElectionApp.clearBallot(cycleId)`
- advance/finalize an ended cycle:
  - `congressElectionApp.finalizeElection(uint256)` with `cycleId` (default workload 32)
  - `congressElectionApp.finalizeElection(uint256,uint256)` with `cycleId, maximumCandidates` (1..32)
  - use the explicit overloaded signature when the client library requires disambiguation
- resign an active Congress seat:
  - `congressElectionApp.resignSeat()`
- fill the seat of a member who has lost citizenship:
  - `congressElectionApp.recallMember(memberWallet)`
- recover a seat whose person has no active wallet:
  - `congressElectionApp.recallUnrepresentedSeat(seatIndex)`

`recallMember` uses the member's current citizenship status. Low stake, unstaking welfare and citizenship
suspension preserve the seat. Apply candidacy checks separately when displaying eligibility for the next term.

Anyone may call `recallUnrepresentedSeat`. Show it only when the occupied seat has a nonzero
`holderPersonId` and `identityRegistry.activeWalletOf(holderPersonId) == address(0)`. The call reverts with
`CongressSeatStillRepresented` while an active wallet exists and otherwise uses the normal runner-up succession path.

### Cycle creation

After voting ends, anyone may call `finalizeElection` repeatedly. The one-argument form uses a workload
of 32. The two-argument form accepts 1–32 for insertion and selection. Heap operations cost O(log N).
Estimate gas for final activation and eligibility checks even with a small workload. Only show a final
result when `getCycle(cycleId).status == Finalized`.

Read `CongressRankingStore(congressCandidateRegistry.rankingStore()).progress(cycleId)` and index
`CongressRankingProgress` and `CongressCandidateConsidered`. A `maxCandidateCount()` of zero means
unlimited admission. Candidates must qualify at selection and activation. Disqualified candidates
cannot re-enter that count. Only winners and runners-up have a positive rank.

The demo uses 24 hours for nominations and 48 hours for voting. Voting may be scheduled up to 72 hours
ahead. Recurring cycles last 3 days on the demo and 90 days on mainnet. Both schedules end at 17:00 UTC.

- `nominationStart` equals the previous end or, for late creation, the next matching UTC boundary.
- `votingStart = nominationStart + minimumNominationDuration()`
- `votingEnd = nominationStart + cycleDuration()`

Run `previewNextElectionWindow()` immediately before `createNextElectionCycle()`. Refresh the cycle
after confirmation. An explicit `createElectionCycle(...)` must match the recurring window once a prior
cycle exists. Failure to create the next cycle leaves the completed result intact.

Read these values before displaying the creation form.

- `congressCandidateRegistry.latestCycleId()`
- `congressCandidateRegistry.getCycle(latestCycleId)`
- `congressElectionPolicy.minimumNominationDuration()`
- `congressElectionPolicy.minimumVotingDuration()`
- `congressElectionPolicy.cycleDuration()`
- `congressElectionPolicy.maxScheduleLeadTime()`
- `congressElectionPolicy.seatCount()`
- `congressElectionPolicy.runnerUpCount()`
- `congressElectionPolicy.maxCandidateCount()`

If the latest cycle has not finalized, disable creation and offer finalization once `now >= votingEnd`.
Even a cycle with no eligible winners can finalize. Congress may then have no occupied seats until a
later election. Anyone can create the next cycle when the policy and electorate are ready.

For the first explicit cycle, check all five conditions.

- `nominationStart >= now`
- `votingStart - nominationStart >= minimumNominationDuration`
- `votingEnd - votingStart >= minimumVotingDuration`
- `votingStart <= now + maxScheduleLeadTime`
- `votingEnd - nominationStart <= cycleDuration()`

For the default fast-demo button, use:

- `nominationStart = now`
- `votingStart = now + minimumNominationDuration`
- `votingEnd = votingStart + minimumVotingDuration`

### Changing election cadence by referendum

The recurring election cadence is changeable without redeploying `CongressElectionApp`.

1. Deploy a new `CongressElectionPolicy` with the desired timing values, such as `cycleDuration = 3 days` for demo or `90 days` for production.
2. Keep the non-timing parameters the same as the current policy: candidate eligibility policy, voting power policy, seat count, runner-up count, max candidate count, and candidate bond requirement.
3. Create a policy referendum with `createCitizenCongressElectionPolicyReferendum(...)` or `createCongressElectionPolicyReferendum(...)`.
4. If the referendum passes, finalization queues a bounded `ModulePointerUpdate` for `CONGRESS_ELECTION_POLICY`.
5. After the timelock executes, `congressElectionApp.congressElectionPolicy()` points at the new policy, and future cycles use the new `cycleDuration()`.

The dedicated route requires both constitutional thresholds. Matching metadata does not prove that new bytecode changes timing only. Display the stored electorate snapshot and required headcount. For changes to the checked metadata, use `createCitizenModuleGovernanceReferendum(...)` or `createCongressModuleGovernanceReferendum(...)` with target `CONGRESS_ELECTION_POLICY`.

### Candidacy

Show candidacy actions only during the nomination window:

- `now >= cycle.nominationStart`
- `now < cycle.votingStart`
- `candidateEligibilityPolicy.isEligibleCandidate(wallet) == true`

`applicationHash` should be a stable hash of the off-chain application content. `applicationURI` should point to the same content.

### Ballot model

Collect a weighted ballot for Congress.

- `candidates[]` and `allocations[]` are parallel arrays
- `castBallot` stores a ballot only for the supplied cycle. A later call replaces the previous full ballot in that cycle
- no allocation or vote total carries into a later cycle
- `clearBallot(cycleId)` clears only that cycle
- candidates must have status `Accepted`

Before submission:

- instantiate the policy stored in the cycle
- read `maxPositiveCandidates()`
- read `maxNegativeAllocationAt(wallet, cycle.votingPowerSnapshotBlock)`
- read `votingWeightAt(wallet, cycle.votingPowerSnapshotBlock)`

Validate in the UI before calling the contract.

Candidate registration is person-bound within a cycle:

- the original application wallet remains the canonical stored `CongressCandidateRecord.candidate` and a durable
  ballot target even if that address is later reassigned
- `getCandidate(cycleId, address)` resolves the same record from either that original address or the person's current
  active wallet
- wallet migration does not permit a second application
- withdrawal follows the caller's current active-person link, so a reassigned historical address cannot withdraw the
  former holder's candidacy
- finalization checks eligibility at the current active wallet and assigns any seat to that wallet
- a current active wallet can be a ballot alias while it still resolves to the candidate's person. Store and display
  the canonical application address and reject a UI ballot containing two references to that candidate

For display:

- use `getBallotReceipt(cycleId, wallet)`, `getBallotAllocationCount(cycleId, wallet)`, and `getBallotAllocationAt(cycleId, wallet, index)`
- after `castBallot` or `clearBallot`, refresh the cycle receipt and candidate totals

### Suggested election page sections

- cycle status
  - nomination window
  - voting window
  - finalized / not finalized
- voter status
  - eligible or not
  - current voting weight
  - current cycle ballot summary
- candidate list
  - candidate wallet
  - person id
  - application hash / URI
  - current vote total
  - candidate status
- cycle actions
  - preview / create deterministic next cycle when the latest cycle is finalized
  - apply / withdraw during nomination
  - advance/finalize after voting end, then separately create the next cycle when ready
- ballot builder
  - select candidates
  - assign signed allocations
  - preview total positive and negative allocation
  - submit / replace / clear

## Country representatives

Resolve `countryRepresentativeElections` from the deployment and check the kernel pointer
`keccak256("registry.country-representative-elections")`. See [the rules](../docs/Governance.md#country-representatives).

1. Split `isoCountryCodes()` on spaces. Read `enabledCountryMask()` as a BigInt. Bit zero corresponds
   to the first code. For example, encode `HU` as `0x4855`. Offer new elections only where
   `supportsCountry(code)` is true. Keep existing elections and seats visible after a code is disabled.
   Only the current Foreign Minister can call `setCountryEnabled(code, enabled)`. Refresh the list
   on `CountryStatusChanged`. The [initial roster](../docs/Country-Representatives.md) can change.
2. Read `seatOf(country)` for the recorded holder, end time and pending election ID. Use
   `representativeOf(country)` for the live holder. The first `nominate(country)` opens the election.
3. Read `election(id)` and index `Nominated` events. Use `candidate(id, personId)` for round qualification
   and votes. The original candidate count stays fixed during runoffs. Check `lastVotedRound(id, personId)`
   against the current round. Check the current citizen policy's `isCitizenInGoodStanding(wallet)` and
   any additional membership restrictions. Simulate the vote before sending. Explain that voting requires
   5,000 actively staked Merits under the current policy. Each `vote(id, round, candidateId)` is public,
   counts once and is final for that round.
4. Anyone can call `finalize(id, round)` at nomination close for a sole nominee or voting close otherwise.
   A regular successor must also wait for the previous term to end. Refresh after `RunoffOpened`,
   `ElectionLapsed` or `RepresentativeElected`. Only the holder's active wallet can call `resign(country)`.

## Page 3. Offices, treasury, land and companies

Show office records, budget envelopes, payout requests, and the office-mediated land/company registries.

### Contracts

- `OfficeRegistry`
- `DecisionApp` (deployed by both manifests and the path for creating new offices/ministries after bootstrap)
- `OfficeExecutor`
- `BudgetEnvelopeRegistry`
- `PayoutQueue`
- `TreasuryVault`
- `LandRegistry`
- `LandPartyPolicy`
- `LandRegistryApp`
- `CompanyRegistry`
- `CompanyRegistryApp`

### Office reads

- `officeRegistry.getOfficeStatus(officeId)` for office kind and active status
- `officeRegistry.getOfficeRecord(officeId)` for the full record
- `officeRegistry.roleOf(officeId, wallet)`
- `identityRegistry.activeWalletOf(officeRecord.adminPersonId)` for a term-bound political office. `admin` remains
  the appointment-time wallet and `adminAuthorizationEndsAt` is the hard authority expiry
- `officeExecutor.computeBudgetId(officeId, sequence)`

### Office admin writes

Submit office changes through `OfficeExecutor`.

- `officeExecutor.assignClerk(officeId, clerk)`
- `officeExecutor.revokeClerk(officeId, clerk)`
- `officeExecutor.transferOfficeAdmin(officeId, newAdmin)`
- `officeExecutor.renameOffice(officeId, newName)`
- `officeExecutor.setOfficeActive(officeId, active)`

`OfficeRecord.active` is mutable. Hide operational actions when an office is inactive or the term authorization has
expired. A new ministry administration invalidates prior clerks, so always re-read `roleOf` before signing.

### Decision notes

Check the `DecisionApp` address in the selected deployment. Disable these actions if it is missing.

Use `DecisionApp` for bounded Congress and ministry decisions:

- Congress ERC20 transfer:
  - `createCongressTokenTransferDecision(...)`
  - source checks `isCongressDecisionSourceAuthorized(decisionId)` and calls `authorizeCongressDecisionSource(decisionId)` when needed
  - `supportCongressDecision(decisionId)`
  - `revokeCongressDecisionSupport(decisionId)`
  - `executeCongressDecision(decisionId)`
- Congress ministry funding:
  - `createCongressFundMinistryDecision(...)`
  - source authorizes the exact decision ID and approves `MinistryTreasury` for exactly the funding amount
  - Congress support/execute uses the same functions above
- Ministry ERC20 transfer:
  - `prepareMinistryTokenTransferDecision(...)`
  - `executeMinistryDecision(decisionId)`
- Ministry LLM transfer-and-stake:
  - `prepareMinistryLlmStakeDecision(...)`
  - `executeMinistryDecision(decisionId)`
- Ministry clerk add/remove:
  - `prepareMinistryClerkDecision(...)`
  - `executeMinistryDecision(decisionId)`

Enable ministry funding only when `DECISION_APP` and `MINISTRY_TREASURY_FUNDING_AUTHORITY` both resolve to
the verified decision app. Check the current treasury's allowance for that token. An oversized or unlimited
allowance will fail. Revoke stale allowances and approve one funding amount at a time. For ordinary Congress
token transfers, the spender is `DecisionApp`. The exact allowance check applies only to ministry funding.

Both Congress paths require consent for the exact decision ID. A Congress member who creates a decision
using their own wallet as the source authorizes it at creation. Other payers must call
`authorizeCongressDecisionSource(decisionId)`. Any payer can withdraw consent before execution with
`revokeCongressDecisionSource(decisionId)`. Show token allowance revocation separately,
including [before upgrades](../docs/Upgrade-And-Liveness.md#ministry-funding-upgrades).

The current administrator can discard a prepared ministry decision with `cancelMinistryDecision(decisionId)`,
including one left by a predecessor. Only the original
source wallet can execute it while still authorized as administrator. Congress can add local offices
but cannot register another Ministry of Finance.

Congress decisions keep `getDecision(decisionId).supportRequired` from preparation and require the same Congress
cycle at execution. Support is rechecked against current members, but `requiredCongressSupport()` describes the
threshold for a new decision. Vacancies can leave an old decision short of its
recorded threshold. A fresh decision needs fresh support and exact source authorization. Do not display the new
threshold as if it modified the old decision.

### Budget-approval referendum form

The canonical creation path is
`referendumApp.createCongressBudgetApprovalReferendum(proposal)`. Only a current Congress member can submit it.
`officeExecutor.requestBudgetApproval(...)` is a compatibility stub that always reverts with
`BudgetApprovalRequiresReferendum`.

The `BudgetApprovalProposal` form requires these fields.

- `proposalMetadataHash`: commitment to the proposal metadata/evidence document
- `budgetId`: nonzero and not already registered. `officeExecutor.computeBudgetId(officeId, sequence)` is the
  deterministic helper
- `budgetLawTextHash`: nonzero commitment to the budget-law text
- `budget.officeId`: nonzero target office ID
- `budget.disbursementType`: nonzero `DisbursementType` (`Operations=1`, `Salary=2`, `Grant=3`, `Refund=4`,
  `CourtOrder=5`, `CapitalExpenditure=6`, `ContributionReward=7`)
- `budget.asset`: deployed ERC-20 contract currently allowed by `TreasurySpendingPolicy`. Read the policy instead of
  hardcoding the token list
- `budget.allocatedAmount`: positive amount in the asset's smallest units
- `budget.startsAt` and `budget.endsAt`: budget validity interval, with `endsAt > startsAt`
- `startTime` and `endTime`: referendum voting interval. Require `startTime >= latestBlock.timestamp` and
  `endTime - startTime >= referendumPolicy.minimumVotingDuration()`
- `adoptionDelay`: post-vote review delay
- `emergency`: Congress-only shortcut flag

For a normal budget referendum, default `adoptionDelay` from `referendumPolicy.standardAdoptionDelay()` (currently
7 days). The contract permits a Congress proposal up to `maximumAdoptionDelay()` (currently 7 days). For
`emergency=true`, the voting interval must be at least `emergencyVotingDuration()` (currently 3 days) and
`adoptionDelay` must be zero. After an emergency vote passes and finalizes,
`TreasuryBudgetApproval` still observes `actionTimelock.minimumDelay(...)` (currently 1 day on Sepolia).

After creation, read `referendumRegistry.getBudgetApprovalDetails(referendumId)`. After the voting window, anyone
may call `finalizeReferendum(referendumId)`. If it passes, follow
`getReferendumResult(referendumId).enactmentActionId`, wait until the timelock reports it executable, and call
`actionTimelock.executeAction(actionId)`. Only that execution creates the budget envelope.

The current design does not also create a `LegislationRegistry` enactment under `budgetId`. Although the proposal
is Law-tier and commits to budget-law text, `PublicVetoApp` cannot petition to repeal this envelope. There is no
generic budget-revocation function. Show the budget interval and remaining accounting capacity, and the separate
Senate cancellation/suspension controls over queued disbursements. Do not label a legislation repeal as canceling
the budget or reversing completed payments.

### Treasury notes

- read `getBudgetTerms(budgetId)` from the budget registry for the office, payout type and asset
- call `TreasurySpendingPolicy.quotePayout(officeId, officeRole, disbursementType, asset, amount)` for
  permission, delay and policy reference. Use the proposer's role
- contribution rewards use `DisbursementType.ContributionReward` (`7`) and must reference an active LLM-denominated budget
- only the Finance Office admin may propose a contribution reward. A distinct current officer must approve it,
  and a permitted clerk or admin may route the approved request
- require a nonzero `noteHash` and nonempty `noteURI`, and display the referenced contribution evidence before signing
- read the required token from `treasurySpendingPolicy.llmAsset()`. Treasury pays rewards from existing LLM
- Senate suspension and renewal forms must hash the published reason document and call `suspendDisbursement(actionId, supportingSeatIndex, reasonHash)` or `renewDisbursementSuspension(actionId, supportingSeatIndex, reasonHash)` from the holder of that currently supporting seat. Display the stored `reasonHash` with the suspension deadline
- Senate transfer and successor forms must resolve the recipient identity and require current `Citizen` status. A non-citizen recipient reverts with `SenateSeatRecipientNotCitizen`
- use `computeBudgetId(officeId, sequence)` for deterministic budget ids when the frontend proposes a new budget id
- every payout needs `approvePayout(officeId, requestId)` by a distinct current officer before routing. Known wallets of one
  person are not two officers. Routing revalidates both appointment IDs and the original proposer's spending policy.
  Proposer/approver may call `revokePayoutApproval(officeId, requestId)` before routing. Later revocation of office does not
  cancel an already routed action. Use `cancelPayout` and reconcile through `syncPayoutState`
- vault execution revalidates the exact active budget commitment. Read `budgetEnvelopeRegistry.getBudgetCommitment(requestId)` when diagnosing a failed execution
- read `budgetEnvelopeRegistry.isRequestExecuted(requestId)` for stable paid-ID protection across queue/vault
  replacement. A true marker may precede queue/budget synchronization. Only the vault can call `markExecution`. A token-transfer failure rolls back the stable and vault-local receipts
- `officeExecutor.cancelPayout(officeId, requestId)` also cancels a routed timelock action before queue cancellation
  releases the budget. If Senate already canceled the action, the current source reconciles that state directly
  without a second timelock cancellation. For expired/executed actions use `syncPayoutState`
- call permissionless `payoutQueue.syncPayoutState(requestId)` after the action executes, is Senate-canceled, or
  expires. Queue state may legitimately lag timelock state until synchronization
- synchronization verifies execution on `getAction(actionId).targetModuleAddress`, the pinned Treasury Vault.
  Send `syncPayoutState` to the original queue. The successor has no copied request.
  `OfficeExecutor` immutably pins its queue, so queue replacement requires a reviewed executor/authority bundle
- if a queued action's vault pointer changes before execution, it cannot follow the balance to the successor.
  Resolve authorized cancellation or expiry and synchronize the original queue before rebuilding the request.
  Pending proposals and officer approvals do not migrate automatically
- vault and ministry transfers also require the recipient to receive the exact amount. Treat
  `UnexpectedDisbursementAmount`/`UnexpectedAssetAmount` as an unsupported-token failure
- use `actionTimelock.getAction(actionId)` to show when queued payouts become executable

### Land and company notes

- use the app contracts for writes because they enforce the relevant office role checks
- use the registries for read pages and event indexing
- land titles use `PartyRef(namespace,id)`. Show the stable party and resolve current signers from
  `LandPartyPolicy`
- for [registry decisions](../docs/Land-Cadastre.md#office-workflow), encode the full typed call, including
  its selector. Show the clerk all parameters and records before hashing the calldata. Read
  `registryStateHash(recordIds)` at the same block. Use one company ID or parcel ID, the parent for a split,
  both parcels in order for a boundary change, or the ordered source IDs for a merge
- a verified clerk submits `approveRegistryAction(keccak256(calldata), recordIds, stateHash, expiresAt)`
  with up to 14 days to finalize. After a module change wait until the timestamp advances. Check
  `getRegistryApproval(actionHash, stateHash)` and simulate the administrator's exact call. A different
  verified administrator submits it unchanged. Offer `withdrawRegistryApproval(actionHash, stateHash)`
  to the approving clerk. Refresh the records and request a new approval after a state change
- drafts, applications, filings, signed title transfers and disputes have their own workflows
- read `landRegistry.getTransferContext(titleId)` for the parcel ID, seller and parcel version.
  Fetch the current title version and nonce. Use the title version for anchor lineage. Call
  `hashTitleTransferAuthorization`, collect both EIP-712 signatures and have the registrar
  submit them before the deadline. A parcel revision requires new consent from both parties
- refresh authorization immediately before submission because a person-wallet migration, company-director change,
  or office-administrator change invalidates the previous signer authority
- read `landRegistry.activeCompanyTitleCount(companyId)` before attempting to remove a company's last director or
  finalize dissolution. The Company Registry rejects either change while the count is nonzero
- index `ParcelVersionRecorded` and `TitleVersionRecorded`. Resolve their content/source hashes through the
  canonical off-chain schema. Do not treat an arbitrary JSON encoding or URI as the hashed legal record
- subdivision/merge accept at most `MAX_PARCELS_PER_OPERATION()` parcels and are atomic. Boundary adjustment updates
  exactly two parcels atomically
- filed disputes do not lock a parcel until accepted. For acceptance, dismissal or resolution, prepare the exact
  action with `hashDisputeAction` and read `disputeStateHash`. A Land Office clerk sends `approveDisputeAction` with
  those hashes and an expiry. The registrar reads `getDisputeApproval(disputeId, clerk)` and calls `acceptDispute` or
  `resolveDispute` with the exact data and that clerk's address. Both officers must use current active wallets of
  distinct verified identities. A clerk can withdraw their own approval. Refresh the state hash if execution reports
  a stale approval. Accepted disputes and active encumbrances block transfers and structural operations
- rejected company applications release their name / registration-number reservation, so a corrected application can reuse the identifiers
- director and share changes require `Active` or `ComplianceWarning`. Approved companies can also record compliance
  filings during `Suspended` or `Dissolving`
- leasehold land titles must have a future `leaseExpiresAt`, and expired leaseholds cannot be transferred,
  subdivided, or merged
- index the `transactionId` emitted by `EncumbranceRegistered` as the external dossier provenance for that fact
- use `closeExpiredLease` only for expired leases. Registrars cannot close other titles to bypass consent

Follow the [cadastre signing rules](../docs/Land-Cadastre.md). Fees, compensation, insurance, court
orders, co-ownership shares and geometry checks remain outside these contracts.

### Ministry pool replacement

- `ministryTreasury.poolSharesOf(officeId)` is only the office's balance in the current governed lending pool
- use `poolSharesAt(officeId, pool)` to enumerate a known retired-pool balance
- a current office admin may call `withdrawFromPoolAt(officeId, retiredPool, amount)` to recover it
- index events and errors by `(officeId, pool)`

## Page 4. Senate, public repeal, President and lending

For Public Veto screens, use `currentPublicVetoSupportCount(measureId)` and
`remainingRepealSupport(measureId)` while collecting petition signatures. Two signatures start a referendum. Read
`getPublicVetoRecord(...).referendumId` for its ID. Petition signatures are not referendum votes. Display the ordinary vote, passage and
adoption delay, then the typed `LegislationRepeal` timelock action. The next `castPublicVeto` prunes stale ineligible
receipts before submission. Submitted signatures are historical. `resetPublicPetition` permits fresh signatures
after defeat/cancellation or a canceled/expired unexecuted action. The next round has a fresh petition/referendum ID.

Show the pinned policy, weighted totals and 10,000-LLM quorum. The vote itself has no headcount
minimum. One eligible voter with 10,000 LLM of voting power can pass an unopposed repeal on either network.

Enable `HeadOfStateApp.voteForPresident` only during a vacancy or from the term expiry timestamp.
Use `PresidentRegistry.isPresidentInTerm()` to check the term before showing election or resignation controls.
For succession, read `PresidentRegistry.seniorVicePresidentPersonId()`. The longest continuously serving
deputy can succeed from either slot. Check their active wallet and Senate seat. If the senior deputy
is missing or ineligible, resignation opens a new election.

The Prime Minister is a separate Congress-appointed office. `CabinetApp` removal requires at least the stored
appointment tally, even after Congress shrinks. Eligible runner-up succession may maintain occupancy but is not
guaranteed. If the remaining membership cannot meet that tally, show the actual blocked removal threshold and PM
term expiry. There is no emergency dismissal control.

For minister dismissal, show `CabinetApp.dismissalVoteCount(ministry)` against
`CabinetApp.requiredDismissalVotes(ministry)`. Zero required votes means no sitting minister.
Check `CabinetApp.canDismissMinister(ministry)` before finalizing. Only the appointing Prime Minister
may call `CabinetApp.initiateMinisterDismissal(ministry)` during the same mandate, before any valid
dismissal votes count. Refresh the threshold on `MinisterDismissalInitiated` and Congress membership changes.

Decode the full `ExecutiveRegistry.getMinister(ministry)` record, including the final
`appointingSupport` and `appointingMandate` fields. For Justice admissions, hash the full ABI-encoded
Interior record for `ministerMandateHash`. Rebuild and re-sign any admission that used the six-field
encoding. See [the registry compatibility notes](../docs/Architecture.md#governance-and-module-evolution).

For lending:

- a fresh demo seeds no LP position or loan, but later transactions can change balances. Read and verify the actual
  pool's liquidity, shares, debt and reserves on-chain.
  Read-only and transactional screens must match the selected network and deployed source
- read `riskParameters()` from the current `LENDING_RISK_PARAMETER_POLICY`. Mainnet starts with
  `maxLtvBps == 0` and a 100,000 USDC per-person cap. Disable draws at zero LTV and handle
  `BorrowingDisabled()` if the policy changes before submission. Keep withdrawals and loan settlement available
- the Sepolia demo starts at 30% maximum LTV with `maxDebtPerPerson == 0`, meaning no per-person cap.
  Both profiles start with a 40% liquidation threshold, 15% bonus, 15% reserve factor and
  1,000,000 USDC total borrow cap. Label the initial fixed quote of `2_000_000` USDC base units
  per LLM as a configured price. Refresh the quote and policy addresses after governance changes
- `currentDebtOf(personId)` previews the current compounded debt
- `totalBorrows()` and `borrowIndex()` return stored checkpoints. Refresh them after `accrueInterest()` or another
  mutating pool transaction and do not expect a time-only block to change them
- interest uses global RAY-scaled debt and the effective rate/reserve configuration for the elapsed interval
- label the configured rates as nominal APR compounded each second. The source caps the policy's
  combined maximum nominal APR at 200% and rejects a live policy with another RAY scale or an out-of-range borrow
  rate (`UnsupportedInterestRateScale` / `UnsupportedBorrowRate`)
- on `EmptyBookIndexReset`, total scaled debt is zero and the checkpoint resets `borrowIndex` to RAY. Refresh
  cached index/rate data. Cash, LP shares and reserves do not change, and outstanding debt is never reset this way
- display `StakeLienRegistry.retainedStakeFloorOf(personId)` and `loanBookOf(personId)`. Ownership and floor persist
  until the originating pool explicitly closes the loan, even if liquidation previously reduced its lien to zero
- show `lienedStakeOf(personId)` separately from total stake. Each draw locks all stake above both floors.
  Adding stake alone leaves loan health unchanged. Offer `pledgeStake(amount)` only to the active wallet
  of a borrower with an open loan in the current pool, even when draws are disabled. Use LLM base units
  (18 decimals). Simulate the pledge, then refresh the lien and `healthFactorOf(personId)` after confirmation
- retired pools cannot add borrowing. The current pool cannot take another pool's open loan. New origination also
  requires the pool's immutable identity/stake/lien registries to equal canonical ledger IDs. Show old-pool repay,
  liquidation, bad-debt and LP withdrawal paths against the original address, subject to liquidity/policy constraints
- allow zero maximum LTV in risk-policy forms. Require a liquidation threshold above maximum LTV
  and `liquidationThreshold * (1 + liquidationBonus) <= 100%`
- `absorbBadDebt(personId)` is permissionless but rejects while recoverable collateral can cover the rounded seizure
  for the smallest repayment that actually reduces scaled debt. Current and retired pools both limit
  collateral to the smaller of the remaining lien and stake above the higher of the two floors

## Authority continuity and signing requirements

- `DecisionApp` and `CabinetApp` are authority-class module IDs. Their replacement requires the constitutional
  headcount and stake threshold. Read the kernel classification instead of treating every named app as ordinary.
- Congress decision supports and Cabinet ballots remain keyed by the casting wallet and also bind its person ID.
  A migrated member recasts from the current wallet. Another person assigned the old address inherits no support.
  Cabinet and presidential candidate ballots bind the candidate's person ID as well. Recast after candidate migration.
  Raw ballot getters retain the recorded wallet. Use the live tally getters to display effective support.
- Congress election `clearBallot(cycleId)` uses the caller's active person link to remove that person's ballot,
  including a receipt cast from a prior wallet. Read old receipts as historical records.
- New ministry decisions use the current minister wallet after migration. Prepared decisions keep their exact
  original funding source. Prepare a fresh decision after migration.
- Use `SenateApp.requiredSupport()` for a new vote or disbursement suspension. For an open cancellation, veto
  or sub-legal repeal, `requiredSupportSnapshot` holds the opening minimum. Show the higher of that minimum and
  a strict majority of occupied seats. At and after the deadline, use
  `SenateSeatRegistry.occupiedSeatCountBefore(deadline)` and the vote's support count. Once finalized, display
  `supportSnapshot` and `requiredSupportSnapshot` as the final tally and threshold.
- The President cannot cast proxy votes. `PresidentRegistry.presidencyNonce()` identifies presidential terms.
- Senate repeal is sub-legal-only. The legislation registry rejects a Senate caller claiming another repeal
  origin. One person may control more than one seat.
- The land transfer request and EIP-712 type include `expectedParcelVersionHash` after `expectedVersionHash`.
  Use the [signing schema](../docs/Land-Cadastre.md) and ABI for the deployed version. Collect new signatures
  if either version changes.
