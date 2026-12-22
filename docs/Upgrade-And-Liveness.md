# Module upgrades and recovery limits

Governance can replace a non-core module's address. Its records and assets stay in the original
contract. Before proposing a change, identify who can still vote, write records and move funds. The
[recovery plan](Recovery-Plan.md) lists the available actions. See [Recovery decisions](Recovery-Decisions.md)
for proposals that require further authority.

## What can change

| Component | Governed change | Dependency and continuity requirement |
| --- | --- | --- |
| Kernel, router and timelock | No replacement after setup | No administrator or emergency executor can override these contracts |
| Policies | Constitutional threshold | Match all registry and policy addresses. Active referenda and Congress elections retain their starting policies and snapshots. Country elections use current voter eligibility |
| Referendum and Congress apps | Constitutional threshold | Coordinate router and registry writer IDs. Preserve open votes, ballots and records in the app |
| Senate, office, Cabinet, decision and constitutional review authorities | Constitutional threshold | Identify all writers and affected offices, cases and pending approvals |
| Land, Company and Head of State app IDs | Ordinary threshold for an existing Application ID alone | The corresponding registry writer has a separate Authority ID. Replace both together under the constitutional threshold. Collect fresh land transfer signatures |
| Payout queue | Constitutional threshold | Requests stay in the original queue. Its OfficeExecutor address is fixed. The original accounting writer may settle its existing commitments |
| Treasury vault | Constitutional threshold and `handoffAsset(asset)` on the retired vault | Only the new vault under the same kernel can receive funds. Retain the budget ledger and old payment receipts |
| Legacy Identity Office and civic committee | Constitutional threshold | `IDENTITY_REGISTRY_AUTHORITY` selects the app and `CIVIC_APPEAL_AUTHORITY` selects the committee. Each committee is bound to one app. Approved cases keep their committee and timeout |
| Justice | Constitutional threshold | `JUSTICE_APP` and `IDENTITY_WRITER` select the Justice app. `IDENTITY_REGISTRY_AUTHORITY` selects the separate identity writer. Follow the [Justice transition rules](phase-a/JUSTICE.md) |
| Registries and country elections | Constitutional threshold | Identify every contract with a fixed registry address. Prepare and reconcile a migration for records, open elections, mandates and the country list |
| LLM custody vault | Constitutional threshold and `handoffBacking()` on the retired vault | The successor must use the same kernel, token, identity registry and stake registry |
| USDC lending pool | Constitutional threshold and settlement of the retired pool | Debt and liquidity provider shares stay in the old pool. The original lender retains each loan until closure |
| Ministry treasury | Constitutional threshold | Balances and shares stay in the original instance. Preserve office IDs, authority and compatible policy for historical operations. There is no general balance import or sweep |
| New extension ID | Constitutional threshold for registration and replacement | Registration gives no migration power or exemption from custody or authority checks |

Use `ConstitutionKernel.moduleClass(moduleId)` for each ID. Several IDs can point to the same contract.
An app with a fixed dependency can keep calling an old address after the kernel changes.

The router authenticates the current Referendum, Congress, Senate or Office app. Each app limits
what its branch can propose. The timelock requires the referendum origin for bundles and public
repeals. For a single module update it checks the replacement address and code presence, leaving
proposal authority to the app. Check every replacement origin's allowed actions before approval.

## Protect the next vote

The kernel checks changes to the referendum app, writer, registry, voting policies and their
identity, stake, electorate and Justice dependencies. It checks the complete result of a bundle
once. A failed check reverts every pointer change, the electorate rebuild and the timelock's
execution record. The previously installed contracts keep their authority.

- Replace the referendum app and its registry writer in one bundle. Changing eligibility or the
  electorate also requires a voting policy that uses the new source.
- The kernel checks the app's router and registries, policy bindings, ballot configuration and
  voting schedule. The policy must accept unanimous support for both single and bundled upgrades
  within the limits of the registered population and total staked Merit.
- During a rebuild these totals give an upper bound. They cannot establish how many people
  actually qualify or whether the app can finish a vote. Rehearse a full second vote against
  the intended roll and [queue a rollback](Recovery-Plan.md#queue-a-rollback-before-activation)
  before a change that could disrupt voting.

## Governance can still become unavailable

- `ReferendumApp` is the only public route for a replacement vote. It depends on identity, stake,
  eligibility, voting and referendum policies, and a certified electorate. A later fault can stop
  new votes. An approved rollback already in the timelock can still run within its window.
  There is no second upgrade ballot.
- Anyone can repair a missed electorate update with `syncPerson` or a batched `rebuild`. Wait one
  block after synchronization. A rebuild cannot repair broken code. Replacing citizen policy itself
  calls the current electorate's rebuild hook.
- The Senate cannot veto or cancel the exact replacement of `SENATE_APP`. Constitutional review
  cannot pause the exact replacement of `CONSTITUTIONAL_REVIEW`. Each can still block replacement
  of the other. Batching these actions in either order cannot break a deadlock.
- A previously approved action can still execute if its window is open and all checks pass. An
  expired action needs fresh approval. Lost keys, insufficient quorum or external token failure
  can prevent recovery.

Record who accepts these risks before launch. A failed vote does not authorize an administrator to intervene.

## Retained voting and fiscal rules

- A [public repeal](Governance.md#public-repeal) needs two petitioners. The vote itself has a stake
  quorum and no minimum number of voters. This applies on mainnet and Sepolia.
- Congress needs at least the original appointment tally to remove a Prime Minister. Vacancies can
  make that tally unreachable until the term ends if no eligible runner-up can fill them. The
  President cannot lower the threshold.
- Congress may lack enough members to match the appointing Prime Minister's election tally when dismissing
  a minister. Only the original Prime Minister can open a [majority motion](Governance.md#minister-dismissal)
  during the appointing mandate. A later Congress must obtain fresh votes.
- A Congress decision keeps its original majority threshold and expires with its Congress cycle.
  Only current members' support counts. If vacancies prevent approval, a new decision needs fresh
  support and payer consent. There is no separate way to fill a previously empty seat.
- A budget referendum creates a budget envelope outside `LegislationRegistry`. Public repeal cannot
  revoke it. Spending remains subject to budget dates and accounting limits. The Senate may cancel
  or suspend individual queued payouts.

## Optional negative-power hook safety

`BoundedGovernanceHook` gives each Senate or constitutional review read up to 100,000 gas.
The caller must supply enough gas for that allowance, including cold-call costs and the EIP-150
reserve. Otherwise the transaction reverts before the call.

The hook reads into a fixed buffer. It checks the exact response length, narrow integers and
booleans before decoding. Valid veto, cancellation, suspension and review records remain binding.
If the hook reverts, exceeds its allowance or returns malformed data, that read counts as absent.
An incompatible replacement can therefore leave an action unblocked. Verify response format and
gas use before activating each replacement.

The Senate calculates suspension deadlines in a wider integer type before capping them at action
expiry. The legislation registry accepts only Senate-origin repeals of sub-legal measures from the
Senate app, even if a replacement claims to act for a referendum.

## Coordinated activation procedure

1. Inventory every kernel ID, immutable dependency, pending process, signer binding and custody balance affected.
   Verify the exact deployed bytecode. Exclude independently upgradeable proxies and generic delegatecall executors.
2. Build and rehearse any actual record/process migration before presenting the pointer proposal. There is no
   generic migration action in the timelock. Reconcile record counts, aggregate assets, historical snapshots,
   liens, commitments, nonces and unresolved cases against a production-state fork.
3. Before changing identity, stake or Justice membership records, complete open Congress counts
   and referenda. If a rollback referendum must wait until after the change, let voting finish and
   call `ReferendumRegistry.certifyClosedVoting(id)` while its sources still match. Check
   `closedVotingCertified(id)` and keep that registry in place. The vote still needs normal
   finalization, quorum, Senate clearance and a working execution path.
4. Publish one immutable plan for up to 16 distinct, sorted, existing non-Core IDs. Include the
   evidence hash, expected incumbent, replacement address and runtime code hash. Rehearse rollback.
   Obtain one constitutional-threshold `ModuleBundle` approval. At queueing the whole plan must
   start from the current addresses or return to them. Execution always checks every expected
   incumbent. Register new IDs separately. The Senate and constitutional
   review hooks also require separate replacement actions.
5. Execute the delayed `ModuleBundleUpdate` once the applicable restrictions clear. All changes
   take effect together or the transaction reverts. Separate actions passed to `executeActions`
   can also execute individually. Check each possible intermediate state and execution window.
6. Complete the custody and retirement steps below. Verify live addresses, writers and balances
   against transaction receipts before publishing the new manifest.

## Ministry funding upgrades

Before replacing `DecisionApp` or `MinistryTreasury`, list pending decisions. Have payers revoke
outstanding token allowances to both contracts and withdraw consent for unresolved Congress transfers
and funding decisions. Revoking a decision leaves the token allowance in place.

When replacing `DecisionApp`, update `DECISION_APP` and `MINISTRY_TREASURY_FUNDING_AUTHORITY` together
in one bundle. Funding stops if the addresses differ. If governance assigns both roles to a replacement,
the treasury trusts it to verify payer consent and Congress support. Review those checks before approval.
Verify the new addresses before payers authorize any pending business again. A new decision app needs
fresh decisions. Changing only the treasury leaves pending decisions in the current app.

## LLM same-ledger custody handoff

After the `LLM_STAKING_VAULT` pointer selects the approved successor, anyone may call `handoffBacking()` on the old
vault. It checks that the kernel's identity/stake pointers still equal its original ledgers and that the successor
reports the same kernel, token and ledgers. It sends the complete old LLM balance, requires exact receipt and checks
that the successor covers aggregate active stake. The old vault cannot continue ordinary staking/unstaking once
retired. Custody can be temporarily unavailable between pointer activation and handoff. Monitor both steps.

The caller cannot choose another recipient, token or ledger. Balances, stake checkpoints, liens and
withdrawal rules stay in place. Independently check the successor's custody code. Matching getter
values alone cannot establish that it handles funds correctly.

## Treasury vault and payouts

`TreasuryVault.handoffAsset(asset)` sends the entire balance of one ERC20 to the successor selected
by the same kernel. It checks the amount received. The caller cannot choose the recipient.
The budget records stay in place. Historical receipts remain in the retired vault for payout synchronization.
Ordinary disbursement is limited to the current vault and still requires the typed budget
commitment. An accidental deposit into a retired vault may be forwarded with the same handoff. Verify all assets
individually and retain their original receipt addresses in indexers.

`BudgetEnvelopeRegistry.isRequestExecuted(requestId)` is the permanent consumed-ID record across queue/vault
replacements that keep the same budget ledger. The current vault records it atomically with payment, independently
of later `syncPayoutState` bookkeeping. Token failure rolls it back. A replacement vault's local receipt does not
replace the original vault's historical receipt. Always synchronize the original queue, which retains settlement
rights for its own old commitments. New reservations remain restricted to the current accounting authority.
Neither writer may release paid commitments or mark unexecuted commitments as spent. The consumed-ID
marker survives completed bookkeeping. Preserve these IDs explicitly when migrating the budget registry.

Drain or explicitly account for proposed/routed payouts before moving the queue/executor/vault bundle. The executor
pins its queue immutably, and old unexecuted actions pin their original vault. Once that vault pointer changes,
cancel those actions through the authorized route or wait for expiry, then synchronize the original
queue. New queues do not inherit pending proposals or their officer approvals.

## Loan-book retirement

Coordinate `USDC_LENDING_POOL_APP`, `STAKE_LIEN_REGISTRY_AUTHORITY` and `STAKE_LIQUIDATION_AUTHORITY`.
Only the pool selected by all three may add borrowing liens. Its identity, stake and lien registry
addresses must match the current kernel entries. `StakeLienRegistry.loanBookOf(personId)` identifies
the pool responsible for the loan even when liquidation leaves debt with no remaining lien. That
pool retains the loan and its original stake floor until it closes the position after full repayment
or bad-debt absorption.

A retired pool cannot lend or accept new pledges. `maxBorrowable` returns zero for retired pools,
loans owned by another pool and a zero maximum LTV. Only the current pool may accept a borrower's
`pledgeStake` for its own open loan, including while borrowing is disabled.

Both current and retired pools calculate health, liquidation and bad debt using the smaller of the
remaining lien and active stake above both floors. Staking additional LLM alone leaves that lien
unchanged. Replacing the pool alone therefore leaves the borrower's health unchanged.
The registry checks both floors and enforces `seizedStake + remainingLien <= priorLien` on each
liquidation. It transfers stake in the same transaction. Pools have no general stake-transfer
permission. A successor must wait for the original loan to close before lending to that person.

The original pool still accepts deposits, withdrawals, repayments, liquidations and bad-debt absorption
subject to liquidity, token and live policy constraints. Debt and liquidity provider claims stay in the
original pool. Ministry users can access those positions through `poolSharesAt` and `withdrawFromPoolAt`.

Retirement requires the same identity, stake and lien registries, the same asset and compatible policies.
Changing these dependencies or importing debt or custody requires a separate plan. Unencumbered
unstaking reads only the protected floor. Settlement uses the floor captured for the loan. New
borrowing requires current eligibility and matching authority addresses.

Interest-policy replacement must retain RAY scaling and a borrow rate no greater than the equivalent of 200%
nominal APR, compounded per second. An invalid rate is rejected before it becomes the stored rate for a new
interval. Governance can select a valid policy if the voting path still works. Even a valid rate
can eventually push the debt index beyond its numerical limit. When no scaled debt remains, the
pool resets the borrow index to RAY and emits `EmptyBookIndexReset`. Cash, shares and reserves
stay unchanged. Replacing a policy or resetting the index cannot erase or migrate outstanding debt.

## Election progress is separate from future scheduling

`finalizeElection(uint256)` advances only its pinned cycle, with a default workload of 32. The overload
`finalizeElection(uint256,uint256)` accepts 1 through 32 candidates and bounds both score insertion and heap-head
consideration. Each heap operation is O(log N), and selected outcomes still need bounded current-eligibility
revalidation. Open admission does not imply a constant gas cost for an arbitrarily large population.

Once the cycle reaches `Finalized`, anyone can call `createNextElectionCycle()` when current policy
and certified electorate state permit. It registers incumbents and preserves the configured UTC cadence. Failure
to create the next cycle does not undo the completed election. There is no automatic scheduler or guaranteed keeper.
