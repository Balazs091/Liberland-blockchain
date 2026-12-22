# Current Frontend Integration Checklist

Use the [frontend guide](FRONTEND-HOWTO.md) for call sequences. Check deployed addresses and runtime code before
enabling writes.

## Configuration and authority

- Display the decoded call and each item in a batch before signing. Show the chain, verifying
  contract, recipient, amount, spender and expiry where applicable. Provide the data required
  for [independent verification](../docs/Release-Readiness.md#signing-and-monitoring).

- Check `chainId` against the connected wallet (mainnet 1 or Sepolia 11155111).
  Use a confirmed deployment manifest. Example JSON files show the schema only. Production requires `genesisComplete == true` and on-chain bootstrap retirement.
- For the legacy identity profile, verify `civicAppealReview`, its five reviewer addresses and its IdentityApp
  binding against the kernel. An appealed case keeps its pinned committee after replacement.
- When `justiceEnabled` is true, verify the current Justice app and identity writer before enabling writes. Follow
  the [Justice operator handoff](../docs/phase-a/JUSTICE.md#operator-handoff) for signed decisions.
- Match every ABI to the deployed bytecode/source. Read module classes and live addresses from the kernel. Every
  policy, authority, state or extension replacement needs the constitutional threshold, including election policies.
- Keep a process's pinned policy and completed-block snapshot. Do not replace them with the latest policy when
  displaying a live vote. For timed Senate votes, use the policy minimum at opening and the seats held
  immediately before the deadline. Disbursement suspensions and renewals use current seats and policy.
- Use one typed module bundle for paired app and authority changes after reviewing the migration.
  Append-only enum values are referendum class `ModuleBundle = 7` and action type `ModuleBundleUpdate = 13`.
  Publish an immutable `ModuleUpgradePlanRegistry` plan, then call the citizen/Congress bundle proposal method with
  its exact registry and plan ID. Show all expected incumbents, successors, runtime hashes and evidence commitment.
  Publishing the plan grants no execution authority. Bundles always require constitutional thresholds and contain at most
  16 sorted distinct non-Core IDs, excluding Senate and constitutional review.
- Show an early rollback as queued until all expected replacements are active. Display the
  separate vote, timelock, vetoes and expiry. Anyone may execute an approved rollback during its
  window even if the new version is healthy. See [rollback rules](../docs/Recovery-Plan.md#queue-a-rollback-before-activation).
- Legacy `executeActions` batches retain individually executable members. A bundle has one indivisible action.
  Senate and review exceptions apply only to their own exact replacement. They can still block each other.
  A broken referendum dependency or electorate can stop all replacement voting. See
  [Upgrade and Liveness](../docs/Upgrade-And-Liveness.md) and [Recovery Plan](../docs/Recovery-Plan.md).

## Identity, stake and authority continuity

- Legacy onboarding uses `registerIdentity`, `linkWallet`, destination `acceptInitialWallet`, then an eligible
  citizenship grant. The Justice profile uses signed identity decisions and a separate voluntary wallet migration.
- Legacy wallet migration requires the exact `walletMigrationId`, destination acceptance, officer approval and a two-day delay.
  Exceptional recovery needs evidence, a distinct second officer and seven days. Show cancellation and notice state.
- Legacy civic notices allow one `appealCivicChange` before the seven-day deadline. Display the pinned committee, evidence,
  reviewer votes, 30-day ruling deadline and dismissal-on-timeout. Upholding retains the original notice and adds
  two days after the ruling. See [Governance](../docs/Governance.md). The subject cannot cancel their own case.
- In the legacy profile, renunciation retires initial citizenship granting. Reinstatement needs the civic process. Show appointment-bound
  approvals as stale after revocation and reappointment or office reactivation.
- Resolve elected/executive signers through `IdentityRegistry.activeWalletOf(personId)`.
  Executive/Congress support receipts may require recasting after migration. Reassigned wallets inherit no support.
- LLM has 18 decimals and a 70,000,000-token cap. `unstake()` immediately releases a portion and starts
  welfare. Ordinary partial repayments leave lending liens in place. Full repayment clears them.
- New vote creation requires a ready current-epoch electorate and the last completed block. Allow the full bounded
  electorate callback gas budget. After catch-up/rebuild, wait for the next block before retrying creation.

## Country representatives

- Check `countryRepresentativeElections` against the kernel before enabling [country elections](FRONTEND-HOWTO.md#country-representatives).
  Older deployments lack this module. Check live voting eligibility, including the 5,000 LLM active stake
  minimum and unstaking waiting period. Each person has one vote per country per round.
- Refresh the Foreign Minister's country list on changes. Preserve open races and active seats in the UI.
- Show a public ballot only for contested rounds. With one nominee, show the result and the earliest time anyone
  can record it. Read `representativeOf` for the current mandate.

## Elections, referenda and public repeal

- Zero `maxCandidateCount` means open admission. Candidate metadata URIs are limited to 2,048 bytes.
- Preserve the canonical application address across migration. Use person identity for withdrawal and current
  qualification. Handle `BallotWalletOwnedByAnotherPerson`. Old live receipts cannot be overwritten by reassignment.
- Ballots apply to one cycle. Recasting replaces that cycle's entire ballot. A clear operation follows the current
  person's prior receipt. Do not carry preferences into the next cycle without a new user submission.
- Check the ranking store after each counting call. Wait for `Finalized` before displaying a result.
  `finalizeElection(uint256)` defaults to 32. The overload accepts a workload of 1–32. Select explicit overloaded
  signatures and estimate mandatory final activation/revalidation too. After Finalized, separately call
  `createNextElectionCycle()` when current policy and electorate permit. Display the on-chain timestamps.
- Voters must qualify at the snapshot and when voting. Weight comes from the snapshot.
- Optional Senate/review probes require canonical ABI and fit within 100,000 gas. Deliberately underfunded callers
  revert. Valid active records cannot be bypassed by lowering transaction gas.
- Two public signatures initiate a repeal referendum. Signing does not cast a vote. Show the
  vote, queue delay, action execution and registry result. Failed/canceled rounds need fresh petition signatures.
  Show the 10,000-LLM turnout requirement separately from the two petition signatures.
  One eligible voter can supply all the required voting power.
- Senate suspensions/renewals require a supporting seat index and published reason hash. Read `requiredSupport()`.
  Every negative power needs a strict occupied-seat majority and at least two direct votes. No President proxy
  functions exist. Seats need not belong to distinct people. Acquiring a Senate seat requires current citizenship.
  Senate repeal-origin metadata cannot bypass the registry's sub-legal scope.
- Congress decisions use their stored `supportRequired` and same-cycle lock.
  PM removal uses the historical appointment tally. Show unavailable removal when vacancies leave too few members.
  A runner-up must still qualify to fill a vacancy. PM and President are distinct offices.
- Use `CabinetApp.requiredDismissalVotes(ministry)` for minister dismissal and the complete eight-field
  Interior Minister record for Justice admission signatures.
- Check presidential term expiry before enabling election ballots. Read the senior deputy by appointment
  order and verify their wallet and Senate seat before displaying an expected successor.
- Use loss of citizenship for `recallMember`. Low stake and unstaking affect candidacy and voting eligibility
  under their respective rules. A sitting member keeps their seat.
- Handle `InvalidAdoptionSchedule` / `InvalidActionSchedule` by correcting timestamp inputs.

## Treasury, lending and registries

- Payouts need an approved budget envelope and exact current permissions. A Finance admin proposes an LLM
  contribution reward (`DisbursementType.ContributionReward == 7`) with evidence. Another officer approves
  it. Treasury pays from existing reserves.
- Budget approvals are Law-tier referendum decisions but do not create `LegislationRegistry` records. Public
  repeal cannot revoke an envelope. Keep budget expiry/accounting and
  Senate controls over individual queued payouts distinct from legislation repeal.
- Show proposer, approver and their appointment IDs. Call `approvePayout(officeId, requestId)` before routing. A clerk may review or route
  a sensitive admin proposal. Revalidate the original proposer's limits and the routing signer's role.
  Removing an officer after routing does not cancel the action. Use the cancellation path.
- Reconcile payouts with `syncPayoutState` on their original queue after execution/cancellation/expiry. The stable
  budget-ledger `isRequestExecuted(requestId)` marker may already be true while queue state remains `Queued`.
  The pinned old vault receipt remains the synchronization evidence. Preserve consumed IDs across any budget-ledger
  migration and do not treat a replacement vault's false local receipt as proof that an old request was unpaid.
  `cancelPayout` in the current source also reconciles an already Senate-canceled action without canceling it twice.
- Show the distinction between central budget payouts and ministry spending. An administrator
  can spend the ministry's balance directly. Each clerk has a separate daily allowance per asset.
- For ministry funding, check both authority pointers and the exact finite allowance to
  `MinistryTreasury`. For Congress token transfers the spender is `DecisionApp`. Show the
  payer's decision consent separately from the token allowance.
- For direct pool transactions, use `depositWithMinShares` and `withdrawWithMaxShares` with
  user-approved limits. Simulate the call again before signing. The shorter methods set no
  meaningful limit on the share price.
- Check the current risk policy. Zero `maxLtvBps` disables borrowing at mainnet genesis.
  The pool still accepts deposits. Do not present this as a freeze on all activity.
  Zero `maxDebtPerPerson` removes the individual cap on the Sepolia demo. Keep these settings distinct.
- Pool positions are keyed by office and pool. Support `poolSharesAt`/`withdrawFromPoolAt` for retired pools. Read `loanBookOf(personId)` and keep old
  loans tied to their originating pool until explicit closure, even if the lien reaches zero. Health,
  liquidation and bad debt use only pledged stake above both floors in every pool.
- A stake deposit alone leaves collateral unchanged. Offer `pledgeStake(amount)` to the active borrower
  in the current pool even when borrowing is disabled. A new draw pledges all eligible surplus.
  New origination requires matching canonical identity/stake/lien registries and all three authority pointers.
  There is no debt/LP import.
- `currentDebtOf` previews interest. `totalBorrows` and `borrowIndex` return stored checkpoints.
  `totalManagedAssets` uses the current cash balance and stored debt and reserves.
  `maxBorrowable` includes pending interest/reserves and scaled-debt rounding for the same state.
  Simulate before submission because other transactions or elapsed time can change capacity. There is no reserve claim.
- Rates are nominal APR compounded per second. The combined nominal ceiling is 200%. Replacement
  policies must report RAY and an accepted borrow rate. Handle `UnsupportedInterestRateScale` / `UnsupportedBorrowRate`.
  `EmptyBookIndexReset` returns the index to RAY only at zero scaled debt without changing cash, shares or reserves.
- Land transfers bind both title and parcel version hashes, parties, nonce, deadline, chain and app. Follow the
  exact [cadastre signing schema](../docs/Land-Cadastre.md), with current EOA/EIP-1271 signers and registrar execution.
- Check [registry decisions](../docs/Land-Cadastre.md#office-workflow) against the ordered record IDs,
  state hash and exact encoded call. Show the clerk approval, withdrawal option and expiry. Require a
  different verified administrator for finalization. Refresh client ABIs for the record review counters.
- Land dispute acceptance and resolution require an exact approval from a verified clerk and finalization by a
  verified registrar with a different person ID. Refresh the case state before requesting approval.
- Director and share changes require `Active` or `ComplianceWarning`. Approved companies can record compliance
  filings while `Suspended` or `Dissolving`. Check the active title count before removing the last director or
  finalizing dissolution. Office role reads must reflect term expiry,
  per-office clerk epochs and current signer authority. One wallet may administer several offices. Display every
  appointment separately and never count shared control as a second approving officer.

## Handoff verification

Run `python3 scripts/check-docs.py --check-abis` from the repository root after the optimized build. Regenerate with
`bash scripts/export-frontend-abis.sh` when needed. Verify the generated public manifest on-chain. Both full Sepolia
profiles require `identityApp == demoCitizenGateway`. Check the workflows before handoff.
