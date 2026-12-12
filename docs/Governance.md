# Current Governance Rules

The mainnet script requires an explicit `JUSTICE_ENABLED` setting. Check the deployment manifest and
current registry authority before choosing an identity workflow. The Sepolia demo uses the legacy workflow
with a self-registration extension. See [Protocol parameters](Protocol-Parameters.md) and
[Release readiness](Release-Readiness.md).

## Identity, citizenship and wallet custody

### Justice profile

With `JUSTICE_ENABLED=true`, admission requires an Admission Commission majority, the sitting Interior
Minister, the President and the recipient's consent. Fraud annulment requires two independent Commission
majorities and at least 21 days from service. Membership discipline cannot annul citizenship.

The active wallet requests a voluntary change and the new wallet accepts it before the request expires.
For lost keys, the Council and Panel must each approve recovery, the destination must consent and at
least 30 days must pass after service. A wallet change preserves person-bound records. External tokens
remain at their original addresses. See [Justice procedures](phase-a/JUSTICE.md) for signing, private
case handling, compensation and the rules for each body.

### Legacy Identity Office profile

With `JUSTICE_ENABLED=false`, the Identity Office uses `registerIdentity`, initial `linkWallet` proposal and destination
`acceptInitialWallet`. The one-time `setCitizenship` grant requires a verified adult without final suspension or
a pending civic case. Renunciation closes that grant path. Reinstatement and other civic changes require
the two-officer procedure. Metadata correction cannot alter civic fields.

Ordinary wallet migration requires the current wallet's proposal, exact nonce-bound destination consent, officer
approval and two days. Exceptional recovery requires an admin's evidence-backed proposal, destination consent,
a distinct current officer and seven days. The old wallet can cancel the request. Request IDs bind chain,
app, person, old/new wallets and nonce. Finalization rechecks wallet bindings and the officers' appointment IDs.
Revocation/regrant, administration changes and office deactivation/reactivation invalidate earlier approvals,
including changes in the same block. Different known wallets of one person are not distinct officers.

The migration-delay constructor rejects zero or more than `uint32.max` seconds (about 136 years). Both
network configurations use two days.

### Binding civic notice and appeal

1. An Identity admin proposes exact civic fields with a nonzero evidence hash. A distinct officer approves the
   unchanged request and starts seven days' notice. Approval pins the current `CIVIC_APPEAL_AUTHORITY` committee.
2. The affected active wallet can call `appealCivicChange` once, with a nonzero evidence hash, strictly before the
   notice ends. The appeal pauses execution. The original notice clock keeps running.
3. `CivicAppealReview` has exactly five immutable reviewer accounts. Three must approve the identical
   person/request/outcome/reason-hash digest, bound to chain, committee and app. Votes may be withdrawn before
   execution. The committee cannot alter the proposed fields, create cases, recover wallets, move assets or
   execute arbitrary calls.
4. Reviewers cannot be the subject, proposing/approving officer, or a current Identity officer. Known person
   aliases cannot count twice, and historical inactive identity wallets cannot vote. These checks run again when
   a ruling executes. Independent human control and evidence quality require off-chain verification.
5. A reasoned ruling must execute strictly before 30 days from appeal filing. Dismissal closes the case without
   changing status. Upholding permits permissionless finalization after the later of the original notice deadline
   and two days after the ruling. There is no second appeal of that request.
6. At the 30-day deadline, anyone may call `expireCivicAppeal` to dismiss an unanswered appeal.
7. Current Identity officers may withdraw a case, but the subject cannot use an officer appointment to withdraw
   their own case. Renunciation takes effect immediately and invalidates pending civic requests.
   Reinstatement then requires the civic procedure.

Off-chain case records must define the grounds, evidence access, notice delivery and signed reasons. The contracts
record evidence hashes. They cannot verify that the evidence is true or available. The committee has
no power to slash stake, seize property or intervene outside a civic appeal.

Committee rotation requires a constitutional-threshold, exact-address module replacement. Existing approved
notices retain their original committee and timeout. Replacing `IdentityApp` requires a plan for moving
its records and open cases. Bind the committee to the correct app.

## Public repeal

Two currently eligible, distinct people initiate a Law-tier repeal referendum. They do not repeal the law or
automatically cast referendum votes. The normal citizen-origin quorum/majority, seven-day voting duration, pinned
policy/snapshot and standard adoption delay apply.

The ordinary citizen quorum is 10,000 LLM of turnout and passage requires more voting weight for than against. There is no
separate ordinary headcount quorum. Consequently, two eligible people with at least 5,000 LLM each at the snapshot
can also pass the resulting referendum if everyone else abstains, subject to the usual delays and negative checks.
This low-turnout rule applies on mainnet as well as Sepolia. Changing the turnout threshold requires a governance decision.

Passage queues the exact `(measureId, referendumId)` as a typed `LegislationRepeal` action. The timelock verifies
the referendum and its reference. The Senate may cancel the queued action. It can execute only once. The
legislation registry accepts this public-origin repeal only from the timelock and only for Law tier. Constitutional,
Treaty and sub-legal exclusions remain. `PublicVetoApp` is an Authority-class module.

Only one petition can be live for a measure. Before submission, eligibility is rechecked and stale signatures are
pruned. Submitted signatures are historical. After defeat/cancellation, or cancellation/expiry of an unexecuted
successful action, `resetPublicPetition` clears the bounded two-signature collection, advances its nonce and requires
fresh signatures. An active vote or executable successful action cannot be reset.

## Country representatives

Each [participating country](Country-Representatives.md) elects one representative. A citizen in good
standing can vote in every country regardless of nationality or residence. Voting requires at least
**5,000 actively staked Merits** under the current policy. Additional stake gives no extra votes.
The contract checks eligibility each time a person votes, including in runoffs. A verified adult citizen
must use their active wallet and have no final suspension, active unstaking waiting period, membership
removal or political restriction. Votes already cast stand.

The serving Minister of Foreign Affairs can enable or disable new elections in any supported country.
Removing a country leaves existing mandates and open elections intact. A citizen may nominate themselves
in one country at a time and may stand for re-election there as often as they wish.

- The first nomination opens a seven-day window. A sole eligible nominee wins when it closes. Anyone can
  record the result. No vote, quorum or official approval is required.
- With multiple nominees, citizens have seven days to cast one public vote each. The candidate with the
  most votes wins. Tied leaders alone enter another seven-day round with fresh votes. If nobody votes,
  all remaining candidates tie.
- A regular term lasts 365 days from finalization. Nominations for the next term may start during the final
  14 days. The successor cannot take office before the previous term ends.
- Resignation leaves the seat vacant. If more than 14 days remain when nominations open, the winner serves
  only the remainder. Otherwise the election fills the next term. A late result cannot extend a partial term.
- Anyone may finalize a round. A race lapses if the winner is no longer eligible, a full runoff no longer
  fits before the deadline, or the deadline has passed. The deadline is the original term end for a replacement
  and 365 days after nominations close for a regular race. A new nomination can then start a fresh election.

Wallet changes preserve candidacy, votes and seats. Standing and serving require verified citizenship
without final suspension, membership removal, a political restriction or a representation restriction.
The voting stake and age checks apply only to voters. The contract checks the winner again at finalization.
A later restriction makes the mandate inactive while it applies. The recorded term continues until
resignation or expiry. Representatives receive no power to spend funds or change government records.

## Congress admission and counting

Congress candidacy has no numerical cap. The policy returns `maxCandidateCount() == 0`. Production has
seven seats and two runner-up slots. Candidates need 6,000 LLM. Incumbents enter automatically. The
one-time genesis import accepts seven to nine ranked members.

Each candidate registry creates one immutable `CongressRankingStore`. It has no owner key, replacement setter or
arbitrary-call surface. The registry's authorized writer controls both contracts. Anyone can call
`CongressElectionApp.finalizeElection`.

- Voting closes under the pinned cycle window. Finalization freezes the candidate set and reads fixed-width scores.
- `finalizeElection(uint256)` processes at most 32 candidates into a durable maximum heap, then considers at most 32 heap heads
  once insertion is complete. Each heap insertion or removal costs O(log N).
  The overload `finalizeElection(uint256,uint256)` accepts a workload of 1 through 32 for each phase. Use a smaller
  workload when gas estimates require it. Selected outcomes are still revalidated before completion.
- Ordering is net votes descending, application time ascending, then canonical application address ascending.
  Negative-score candidates receive no seat. Only winners and runners-up have a positive rank.
  Other candidates read as Lost with rank zero.
- Current eligibility is checked on selection and immediately before activation. A candidate disqualified during
  counting cannot re-enter that count. Candidates can lose eligibility if their stake falls below the threshold during counting.
- Check `rankingStore()` on the candidate registry
  and `progress(cycleId)` on that helper, and continue until the canonical cycle is Finalized.
- Final activation completes only the pinned cycle. Anyone then explicitly calls `createNextElectionCycle()` once
  current policy and electorate are ready with a certified completed-block snapshot. If creation fails, the completed result stands. Synchronize or rebuild the electorate as needed.
- An old seat wallet cannot act when the identity registry is unavailable.

Before release, check interrupted counts, policy changes, wallet migration, eligibility changes,
ordering and gas costs with larger candidate lists.

Voters must qualify at the completed-block snapshot and when they vote. Eligibility checks read only
fixed-size civic fields, so a long metadata URI does not raise synchronization costs. Anyone can rebuild
the electorate in batches. The registry limits each batch to the remaining identities. Choose a batch
size that fits the gas budget.

Congress and unstaking policy constructors reject periods above `uint32.max` seconds. Production uses a
90-day Congress cycle and 30 days of welfare after unstaking. Changing those periods requires replacing
the relevant policy.

An incumbent keeps their seat after unstaking or falling below the candidate minimum. Eligibility is
checked again for the next term and for runner-up succession.

Removing a Prime Minister requires the number of votes recorded at appointment. If vacancies leave
fewer members than that and no eligible runner-up can fill them, removal may be impossible until
representation recovers or the term ends. A Congress decision also retains its original threshold for
that term. Execution counts only current supporters. Congress can prepare a new decision under its
current membership, but a new term cannot reuse the old approval.

## Office appointments, Finance and Senate

One wallet or known person may administer multiple offices. Roles, clerk epochs, appointment identifiers,
revocation, activity and expiry remain specific to each office. Generic appointments belong to a wallet. Term-bound executive appointments
follow the person's active wallet and expire automatically.

Holding several offices does not turn one person into two approving officers or an independent civic reviewer.
Shared administration concentrates the powers of the appointed offices. The mainnet deployment script requires
distinct initial admin addresses and production operations require independent controllers. The registry does not
enforce continuing cross-office separation. Different addresses alone do not prove independent control.

Every Finance payout requires an immutable proposal plus `approvePayout` from a second officer. Both must act
through the active wallets of distinct verified people.
The original proposer's spending class, asset limits, exact policy reference and appointment must remain valid
at routing. The second officer may be a clerk, including for admin-proposed sensitive payouts. Grants,
contribution rewards and capital expenditure still require an admin proposal. Ordinary clerk proposals retain
their per-payout limits. Routing rechecks the original people, their wallet links, verification and appointment IDs.
The proposer or approver may withdraw the second approval before routing. Once routed, cancel the queued action
through the timelock. Revoking an officer leaves previously queued actions in place.

The office delay starts at proposal. The timelock starts at routing. The vault still checks the exact
budget commitment before transferring funds.

All Senate negative powers require `max(2, configuredMinimum, floor(occupiedSeats / 2) + 1)` direct seat approvals.
The current implementation counts each occupied seat once and has no President proxy substitution entry points.
At 100 occupied seats, 51 direct approvals are required. At two occupied seats, both are required. Transfers and
vacancies invalidate the previous occupancy's receipt. Thresholds and occupancy are rechecked at finalization
or when a suspension starts or renews. Records and events preserve the tally and threshold. The registry
limits counting to 100 seats.

## Compatibility and release

There is no second upgrade ballot. Optional hooks have gas and ABI limits. A broken referendum
dependency or a deadlock between Senate and constitutional review can still prevent an upgrade.
See [Upgrade and liveness](Upgrade-And-Liveness.md).

Start with a fresh deployment or document how records, assets and open processes will move. Include
committee addresses, appointment nonces, payout approvals and Senate interfaces in the manifest,
frontend package and migration plan. Updating a pointer leaves the old code and its storage in place.

Before production, verify genesis inputs, office administrators' independence and Finance staffing.
The legacy profile also requires Identity clerks and five independent civic reviewers. Justice requires
an adopted charter and five appointed rosters. Both profiles need independent security and economic
review, token verification, a mainnet fork rehearsal and separate authorization to deploy.
