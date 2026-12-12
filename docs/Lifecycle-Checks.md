# Contract lifecycle checks

Run these scenarios against the same source, configuration and dependency versions you intend to use.
The [verification guide](Release-Verification.md) lists the commands. Test both a successful transition
and a rejected one. On rejection compare balances, nonces, receipts and pending actions with their
values before the call.

## Identity and elections

| Scenario | Expected result |
| --- | --- |
| A citizen changes wallets and later returns to the first address | Only the person's latest ballot counts. Withdrawn support stays withdrawn. Reassignment cannot erase another person's receipt. |
| A minister stands for Prime Minister | The appointment fails while the ministry appointment remains active. Check both the readiness query and the transaction. |
| An identity or stake callback fails despite enough gas | The registry records the source change. New votes wait for synchronization and a completed block. An underfunded call must revert the write. |
| A new policy takes effect during a vote | The open process keeps its pinned rules. New processes use the replacement after any required electorate rebuild. Check live eligibility separately. |
| A Congress member unstakes | The person keeps the seat. Verify the separate rules for losing citizenship, losing the active wallet, candidacy and voting. |
| A petition succeeds but its repeal action remains queued | A reset fails through the exact expiry timestamp. A missing action also blocks reset. After expiry a new petition needs fresh support. |
| An official is reappointed during an open decision | Check the appointment identifier and the rules for that decision. A reused address alone cannot prove uninterrupted authority. |

Check [Cabinet and identity](../test/security/CabinetAndIdentityTransitions.t.sol),
[governance transitions](../test/security/GovernanceTransitions.t.sol) and
[Congress elections](../test/apps/CongressElections.t.sol). For collective decisions, repeat consent,
expiry, membership restrictions and restoration across wallet and Justice app changes.

## Governance and upgrades

1. Submit an ordinary amendment to a constitutional measure. The target must require a constitutional
   proposal. Check the same rule for a treaty.
2. Create a budget that would expire before voting and the longer of the adoption and queue delays
   can finish. Creation must reject it. A valid approval can still leave too little time for a payout.
3. Rehearse a replacement and a reverse plan. Verify the old pointer, new code hash and voting window.
   A queued action against a stale target must fail. A pre-opened reverse ballot still needs a working
   finalizer and the right target at queue time.
4. Force one member of a bundle to fail. All its changes must roll back. For separate actions, also
   check every order in which the members can execute independently.
5. Check vetoes, suspensions and cancellations at their deadlines. The Senate uses its live policy.
   Verify the exact self-replacement exceptions and the remaining risk that the Senate and constitutional
   review can block each other.

Use the [governance hook scenarios](../test/security/GovernanceUpgradeHooks.t.sol) and
[recovery plan](Recovery-Plan.md) when a dependency is unavailable.

## Custody and settlement

- Verify that the staking vault's balance covers aggregate active stake. A transfer to the named
  successor must deliver the exact amount. Changing the vault pointer alone moves no tokens.
- Cancel a queued payout and check that its budget commitment releases once. Settle a paid request
  through its original writer after replacing the queue. A new queue cannot reuse a paid request ID.
- Authorize a decision for an exact funding source and amount. Revoke consent before execution.
  Verify that a stale app cannot transfer funds and that failure rolls back the payment record.
- Check debt and reserves after a rate change, donation, partial liquidation and final repayment.
  The recorded loan book retains ownership until explicit closure even when the remaining lien is zero.
- For a retired book, check `seizedStake + remainingLien <= priorLien`. A later stake deposit cannot
  increase the old book's claim. Check the smallest effective repayment before absorbing bad debt.
  Debt-free withdrawals and the final global repayment have special handling when policy reads fail.
  Partial exits while debt remains still depend on working policy modules.

See [pool retirement](../test/security/LendingPoolRetirement.t.sol),
[retired collateral](../test/security/RetiredLoanCollateral.t.sol) and
[finance and property transitions](../test/security/LendingAndPropertyUpgrades.t.sol).

## Land and companies

Check transfer signatures before and after a wallet, director, office, title, parcel or app change.
A removed director cannot sign as the company's representative. Reappointing the same address may
make an unexpired signature valid again if the title, parcel and nonce still match. Use short deadlines
and check outstanding consents before reappointment.

Reconcile active titles, expired leases awaiting closure, director counts, pending filings and each
dispute or encumbrance. A partial cutover must block final dissolution and last-director removal
until the land ledger and writer agree. The new app requires fresh signatures and dispute approvals.
Verify approval withdrawal, expiry and the first block after activation. See
[Land records](Land-Cadastre.md) and [the transfer tests](../test/apps/LandRegistry.t.sol).
