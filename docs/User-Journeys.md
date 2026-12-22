# User and Government Journeys

Check the deployment manifest and the current registry authority before sending a transaction. The
identity and recovery procedures depend on the selected profile.

## Production onboarding and citizen self-service

### Justice profile

1. A Commission majority, the sitting Interior Minister and the President approve the exact admission.
   The destination wallet consents. After final approval, anyone can submit the signed decision through
   `JusticeApp.executeIdentity`. An applicant with an active wallet keeps it.
2. To switch wallets, call `JusticeIdentityWriter.requestWalletMigration(newWallet, expiresAt)` from the
   current wallet. The destination accepts the exact request with `acceptWalletMigration(personId, requestId)`
   before expiry. The source wallet can cancel a pending request.
3. For a lost key, the Council and Panel each approve recovery after private proceedings. The destination
   consents. Allow at least 30 days after both service and the on-chain commitment. The contract
   checks the recorded dates. Officers must verify delivery. See [Justice procedures](phase-a/JUSTICE.md).
   Separately check [company roles, shares and office appointments](Land-Cadastre.md) that
   still use the old address.
4. A citizen can call `JusticeIdentityWriter.renounceCitizenship()` directly. They keep the wallet link
   needed to manage their stake.

### Legacy Identity Office profile

1. The Identity Office admin onboards a new non-citizen with `IdentityApp.registerIdentity`.
   Existing records cannot be overwritten. Metadata-only corrections use `correctMetadata`.
2. The admin proposes the first wallet with `IdentityApp.linkWallet`. That wallet calls `acceptInitialWallet`.
   `setCitizenship` only grants citizenship to a verified adult non-citizen without final suspension.
3. The person approves LLM to `LLMStakingVault` and calls `stakeFor(personId, amount)`. Eligibility follows the
   live citizen and voting-power policies.
4. The citizen can later call `requestWalletMigration(newWallet)`. The destination accepts the exact
   `walletMigrationId(personId)`. An officer approves that same nonce-bound ID, two days elapse, and anyone may
   finalize. Lost-key recovery instead needs an admin proposal, nonzero evidence hash, destination consent, a
   distinct officer and seven days. The old wallet may cancel. Anyone can finalize after the delay.
   Stake stays with the person. Any
   current Congress, Senate, President, Prime Minister, minister, or term-bound ministry-office authority follows
   the new active wallet. The revoked wallet loses that authority immediately.
5. A citizen may renounce citizenship without office consent. The wallet link remains active so the person can
   continue to manage and unstake their LLM.

Adverse civic changes and reversals of final suspension use `proposeCivicChange`, distinct-officer
`approveCivicChange`, seven-day notice and `finalizeCivicChange`. The affected active wallet may file one
evidence-backed `appealCivicChange` during notice. Three of five independent reviewers resolve the exact case.
Upholding preserves notice and adds a two-day post-ruling delay. An unanswered appeal is dismissed after 30 days.
Officers cannot withdraw their own cases. Subjects cannot delete an upheld case. Renunciation remains immediate,
but re-enrollment uses the civic procedure. See [Governance](Governance.md).

### Sepolia demo

`DemoCitizenGateway` inherits the standard `IdentityApp` office, migration,
and renunciation workflows and adds public self-registration, registrar confirmation/rejection, and demo staking.
The manifest intentionally has `identityApp == demoCitizenGateway`, leaving only one standing identity-registry
writer. The gateway's public onboarding and demo-token minting assumptions are not production authorities.

## Congress member and voter journey

- Anyone may create the next election cycle once the schedule permits.
- An eligible citizen applies during nomination. Incumbents are automatically entered and may withdraw.
- Candidacy is person-bound for the cycle. After wallet migration the original application remains the canonical
  record and durable ballot target, even if that address is later reassigned. The person cannot reapply. Withdrawal
  uses the person's current active wallet.
- An eligible voter submits one person-keyed signed-allocation ballot for that cycle. Recasting replaces the whole
  ballot and wallet migration cannot create a second ballot.
- The candidate list has no cap. Anyone may call `finalizeElection` after voting closes. Repeat until
  the cycle reports `Finalized`. The one-argument form processes up to 32 candidates per stage. The
  two-argument form accepts a limit from 1 to 32 for both insertion and selection. Each heap operation
  costs O(log N). Candidates must qualify at selection and again at activation. A candidate disqualified
  during counting cannot re-enter. The contract does not lock their stake separately.
- After finalization, anyone can call `createNextElectionCycle()` when the current policy and
  certified electorate permit. Failure to create a future cycle does not undo the completed election.
- A member may resign. Anyone may recall a member who has lost citizenship, after which the next eligible
  runner-up can fill the vacancy. A member keeps their seat through low stake, unstaking welfare, or suspension.
  Candidate eligibility still applies when entering the next term or taking a vacant seat.
- If a seated person's identity has no active wallet, anyone may call
  `recallUnrepresentedSeat(seatIndex)`. The call reverts while the person has an active wallet. After a successful
  recall, the next eligible runner-up can take the vacant seat.
- Congress members can propose eligible referenda, appoint or remove the Prime Minister, dismiss ministers, and take
  the actions defined in `DecisionApp`.

Election endpoints remain anchored to 17:00 UTC in both manifests. Production uses seven seats and 90-day cycles.
Sepolia uses two seats and 3-day cycles.

Voters must qualify at the snapshot and when voting. Each person's weight comes from the snapshot.
The eligibility check reads fixed-size fields, so a long metadata URI does not raise voting costs.

Prime Minister ballots and Congress decisions record the signing wallet and the person's ID. A new
ballot replaces the old one. Returning to a previous wallet cannot revive an earlier vote or withdrawn
support. A minister must resign or finish their term before becoming Prime Minister.

## Country representatives

A citizen in good standing with 5,000 actively staked LLM can vote in every participating country.
Each person gets one vote per round. Extra stake gives no extra votes. A single eligible nominee wins
when nominations close. In a contested race, the highest vote count wins. Tied leaders enter a runoff.
See [election rules](Governance.md#country-representatives) for terms and eligibility.

## Prime Minister, ministers, and clerks

- A strict majority of the current occupied Congress seats appoints the Prime Minister. The recorded winning tally
  is the later removal threshold. Runner-ups ordinarily restore vacancies, but if too few eligible replacements
  exist and Congress shrinks below that tally, the ordinary removal route cannot meet it. Removal then depends on filling
  seats before the term expires.
- The Prime Minister appoints the four ministers. A minister can resign. Congress can dismiss a minister
  by reaching both a majority of occupied seats and the appointing Prime Minister's election tally.
  If that Prime Minister opens the [dismissal motion](Governance.md#minister-dismissal), a majority suffices.
- The Finance ministry is the only ministry with an operational office. Appointing the Finance
  Minister transfers that office's admin role to the minister and activates it. Dismissal or resignation
  deactivates it.
- The Finance Minister can appoint or revoke clerks, spend the ministry balance directly,
  set one daily limit per asset that applies separately to each clerk, and supply to or withdraw
  from the lending pool.
- Finance clerks can prepare and route policy-permitted treasury payouts and spend ministry balances only within
  the minister's daily limit. A clerk may prepare a ministry decision, but only the current minister can
  execute it. The current administrator can cancel a pending decision left by a predecessor.
- The Foreign Minister manages the [country election roster](Country-Representatives.md) from their active
  wallet. Removing a country leaves current races and terms intact. This authority ends with the appointment.
  Foreign Affairs, Interior and Justice have no general operational office or clerk permissions.
- Ministry-office admin authority expires at the minister's term end even if nobody submits the cleanup transaction.
  Dismissal, resignation, expiry retirement, or replacement revokes the old admin and invalidates every clerk from
  that administration in a single operation.

## Other office workflows

- An office admin controls clerks, admin transfer, metadata, and active status according to the live office policy.
  The Finance Ministry admin cannot self-transfer that political office. Cabinet succession controls it.
- A Land Registry clerk prepares and revises parcel drafts. For parcel changes, new titles, expired
  lease closures and encumbrances, a clerk approves the exact change and the registrar finalizes it.
  Dispute decisions also require two officers. Each needs a different verified identity and active wallet.
- Structural parcel operations reject expired leaseholds. `EncumbranceRegistered` emits the supplied transaction ID
  so indexers can match the record to the underlying documents.
- Titles use person, company or office IDs. Transfers require EIP-712 or EIP-1271 signatures from both
  parties, the current title and parcel versions, a nonce, a deadline and registrar approval.
  A currently authorized party signer may file a dispute. An accepted dispute or active encumbrance locks transfer
  and structural parcel changes. See [Land cadastre](Land-Cadastre.md).
- Anyone can submit an incorporation request. A Company Registry clerk approves the exact call and
  a different administrator finalizes each incorporation decision, status change, metadata update,
  director appointment or removal, and share change. Both officers must be verified. Either can record a filing.
- A pending company cannot receive directors, share classes, shares, or filings, preventing rejected/resubmitted
  applications from inheriting hidden pre-approval state. Director and share-ledger changes require `Active` or
  `ComplianceWarning` status. Approved companies may also file compliance records while `Suspended` or
  `Dissolving`. `Rejected` and `Dissolved` records cannot accept new filings.
- A company with an active land title must retain at least one director and clear its titles before final dissolution.
- Finance payouts require an enacted budget envelope, a policy-permitted request, a second officer's
  approval and a queued timelock action. The Treasury Vault verifies the exact commitment independently.
- An authorized office can cancel a proposal. If already routed, `OfficeExecutor.cancelPayout` first cancels the
  timelock action, then records queue cancellation and releases the budget. Anyone may call
  `PayoutQueue.syncPayoutState` after execution, Senate cancellation, or expiry. The original queue checks
  the vault pinned in the action. A replacement queue has no record of the request. The budget ledger's permanent `isRequestExecuted(requestId)` marker prevents paid-ID replay
  across replacements. The marker may already be true before synchronization.

## Contributors receiving LLM

1. The responsible operational office verifies the donated time, money, or other accepted contribution and publishes
   an evidence document.
2. The Finance Office admin proposes an LLM `ContributionReward` against an active referendum-approved reward budget,
   supplying the evidence hash and URI.
3. A distinct current Finance officer approves the exact proposal. After the one-day sensitive office delay from
   proposal, a permitted officer routes it into the normal treasury timelock. Both appointments and the proposer's
   spending policy must still be valid.
4. Senate cancellation and temporary disbursement suspension remain available while the action is pending.
5. Execution transfers existing LLM from `TreasuryVault` to the contributor's wallet. The contributor may stake it
   separately after an identity record exists.

A Finance clerk can approve or route a reward proposed by an admin. Treasury must fund rewards from
existing reserves. Neither the office nor the vault can mint LLM. Officials judge the contribution
and set the amount. The contract records the evidence hash and URI.

## Senate and Head of State

- Senate seat holders manage transfer, vacancy, and nominated succession through `SenateApp`. Every recipient or
  successor must be a current citizen. A holder who later renounces can still transfer or vacate the seat.
- Senators can cancel queued actions, veto eligible referenda, repeal sub-legal measures and temporarily
  suspend treasury payments. Creating or renewing a suspension requires its
  publisher to hold a currently supporting seat and supply the hash of a published reasoned objection. Clients should
  display the referenced document with the deadline.
- Senators elect the President upon vacancy or term expiry. The President appoints two Vice Presidents
  from Senate seat holders. On resignation, the longest-serving deputy serves the rest of the term if
  they still hold a seat and have an active wallet. Otherwise the Senate can elect a new President.
  See [presidential elections and succession](Governance.md#presidential-elections-and-succession).
- A citizen may add or remove person-keyed Public Veto support for active Law-tier legislation. Before submission,
  support reads count only currently eligible people. The next cast prunes stale receipts and emits
  `PublicVetoEligibilityExpired`. Two signatures initiate a typed ordinary repeal referendum. They do not cast
  referendum votes or repeal the law. After passage and the normal delay, execute the queued repeal. Failed or
  canceled rounds can be reset for fresh petition signatures.
  The ordinary vote needs 10,000 LLM of turnout and has no minimum number of voters. On mainnet
  and Sepolia, one eligible voter with that weight can pass the vote if everyone else abstains.
- The current Senate and Congress apps expose no unrestricted execution function. Core routing authenticates the
  current module and the type of action.

## Lending users

- Mainnet starts with borrowing disabled. Any account may still deposit USDC and receive pool shares.
  Share owners may withdraw available liquidity. Use `depositWithMinShares` to set the fewest
  shares you will accept and `withdrawWithMaxShares` to cap the shares you will give up.
- When borrowing is enabled, each draw by an eligible citizen locks all active LLM above the higher
  of the protected and retained floors. Staking more LLM alone leaves the loan's health unchanged.
  The borrower can call `pledgeStake(amount)` to lock more stake without increasing debt, even while
  borrowing is disabled, as long as the original pool is still current.
- Partial repayments leave the lien in place. The original pool retains
  responsibility for the loan and its citizenship floor until it closes the debt after full repayment,
  liquidation or bad-debt absorption. A zero lien alone does not prove that the loan has closed.
- Anyone may repay for a person ID, even after the borrower loses their wallet. A broken rate
  or risk policy can still block repayment while other borrowers owe money. See the
  [recovery procedure](Recovery-Plan.md#select-a-supported-route).
- Another person with an active wallet can liquidate an unhealthy position within the policy limits. Irrecoverable collateral dust follows the
  explicit bad-debt path, with reserves acting as first-loss capital.
- Debt compounds through one RAY-scaled global borrow index. `currentDebtOf` previews pending interest. Displayed
  `totalBorrows` and `borrowIndex` are stored checkpoints until someone calls `accrueInterest` or performs another
  state-changing pool operation.
- Read `StakeLienRegistry.loanBookOf(personId)` before switching pool UI. Existing debt remains with its originating
  pool until closure. Both current and retired pools count only pledged stake above both floors toward
  loan health, liquidation and bad debt. After retirement, borrowers can still repay to improve health.
  The successor cannot take over that open position or import the debt or pool shares.
- A minister's pool position is keyed by both office and pool. After governance replaces the live lending pool, the
  admin uses `poolSharesAt` and `withdrawFromPoolAt` to recover that office's shares from the retired pool.

Mainnet uses [canonical Ethereum USDC](Production-Assets.md). The Sepolia demo uses `MockUSDC`.
Before launch, complete the economic review and rehearse on a pinned mainnet fork.

## Upgrade and migration operations

- Core router and timelock pointers are immutable. The kernel has no replacement mechanism.
- Stable fact/custody modules are canonically replaceable under the constitutional double threshold, but require a
  reviewed migration because changing a pointer does not copy storage or move assets.
- Router origins (`ReferendumApp`, `CongressElectionApp`, `SenateApp`, and `OfficeExecutor`) and the
  constitutional-review hook are authorities and use the constitutional double threshold. Only bounded apps without
  routing or review power use the ordinary module threshold. Policies and other authorities also use the double
  threshold.
- A new unclassified extension requires the double threshold to register and to replace later.
- The dedicated Congress-election-policy referendum checks matching metadata but also requires the constitutional
  threshold. A full breaking replacement uses constitutional module governance. Both routes require the same approval.
- Use a `ModuleBundleUpdate` for eligible modules that must change together. For actions that can
  execute independently, `ActionTimelock.executeActions(actionIds)` can execute a batch atomically.
  Each action is still individually executable, so check every intermediate state.
- Optional Senate and constitutional-review probes use a 100,000-gas cap and canonical exact-length ABI validation.
  Absent, reverting, over-budget or malformed hooks fail open, but caller underfunding reverts. Valid active records
  remain enforced. This technical protection does not eliminate governance deadlocks.
- The incumbent Senate cannot cancel or hold open the active referendum for its exact replacement, cannot cancel the
  resulting `SENATE_APP` action, and its cancellation hook is not consulted for that action. The
  constitutional-review hook cannot pause the exact action replacing `CONSTITUTIONAL_REVIEW`. All other referendum,
  threshold, delay, target, and execution checks still apply.

A review module can pause Senate replacement while the Senate blocks review replacement. Broken
referendum dependencies or an electorate that cannot be rebuilt can also halt upgrades. There is no
second ballot. Check exact addresses, non-proxy bytecode, interfaces and any migration plan. Rehearse
the sequence on a fork. The staking and Treasury handoffs, budget reconciliation and retired-loan
settlement each cover specific assets or records. A pointer change cannot move arbitrary storage.
See [Upgrade and liveness](Upgrade-And-Liveness.md).
