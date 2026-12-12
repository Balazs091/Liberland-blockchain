# Mainnet release requirements

A mainnet launch needs an independent security review, verified genesis inputs, a rehearsal on a fork
of Ethereum and approval from the people responsible for legal procedures, custody and operations.
Use the [release checks](Release-Verification.md) on the exact commit proposed for deployment.

## Before signing

| Responsible team | What to confirm |
| --- | --- |
| Engineering | Match the compiler, submodule revisions, generated OpenZeppelin sources and code hashes to the [build inputs](Build.md). Use a version of OpenZeppelin with native Solidity 0.9 support or include the exact compatibility change in the independent review. Confirm EIP-1153 support. |
| Genesis operators | Reconcile identities, stake backing, seven Congress incumbents, Senate seats, President, office administrators, reward funding and the end of the continuity cycle. Rehearse preparation and completion in separate blocks. |
| Legal and membership | Choose the legacy or Justice profile for both stages. For Justice, supply the charter, terms, rights mask, independent rosters and procedures for notice and evidence. For legacy, verify the five civic reviewers and appoint the Identity Office clerk. |
| Treasury | Check the Merit supply, recipient, actual token code, Ethereum USDC proxy and issuer powers. Confirm asset limits, available liquidity, collateral pricing, liquidation incentives and reserve funding. |
| Office administrators | Verify control of each key and the separation of duties. Distinct addresses can belong to one person. Ensure two verified Finance officers and two distinct verified Land Office officials can act. |
| Operations | Check wallet behavior, contract addresses, deployment receipts and timed tasks. Assign responsibility for finishing counts, processing expiries and monitoring failed callbacks. Rehearse rollback and key succession. |

This build assumes fresh genesis. For any existing installation, reconcile the
[changed storage layouts](Gas-and-Storage.md#integration-and-storage) and every affected module
before switching writers. Preserve outstanding votes, rights, liabilities and evidence.

## What can still block a decision

**Governance dependencies.** A broken referendum app, identity registry, policy or electorate can
prevent the vote required to replace it. A missed callback can be repaired through synchronization.
A broken module may require a working replacement route. The kernel, router and timelock are permanent.

**Mutual veto.** The Senate cannot stop its own exact replacement through the exempted controls.
Constitutional review cannot pause its own exact replacement. Each can still block replacement of the
other. There is no separate recovery ballot or administrator override.

**Optional checks.** Senate and constitutional review reads receive at most 100,000 gas and must
return a valid fixed-size response. A caller that supplies too little gas causes a revert. A hook that
fails with its full allowance, runs out of gas or returns malformed data counts as absent. Recheck
this behavior on each replacement and after any material change in network gas costs.

**Voting and vacancies.** A repeal petition starts an ordinary referendum. Two eligible supporters
can also pass that vote if their stake satisfies quorum and opposition is insufficient. Ordinary votes
have no headcount quorum. Congress vacancies can leave too few votes to dismiss a Prime Minister or
complete a pending decision. Dismissal uses the original appointment support. A pending decision
keeps its threshold and cannot carry into the next term.

## Records, funds and legal rights

- A bundle changes up to 16 related module addresses together. Separate actions in a batch can also
  execute individually. Neither operation copies records, moves balances or transfers open cases.
  Check authority, accounting and asset handoff separately.
- A budget approval creates an envelope. Repealing a law does not revoke that budget or its queued
  payments. A paid request ID stays consumed. Officers must still prevent the same invoice from
  being submitted under another ID.
- The fixed Merit price can exceed the amount obtainable in a sale. Check the market depth and
  expected time to sell seized collateral. At high interest rates the debt index has a finite
  arithmetic range. Closing one of several loans can still require working rate and risk policies.
- A company needs a lawful route to replace a director who loses a key. Check unresolved titles
  and expired leases awaiting closure. Reconcile title counts, signers, parcels, encumbrances and
  disputes before moving either registry. A mismatch can block final dissolution and last-director
  removal. Collect fresh signatures and approvals bound to the new app.
- A land dispute stays locked until a competent authority resolves it. The contracts cannot establish
  a legal basis for a decision, deliver private notice or recover evidence that was never retained.

## Engineering checks

Use the [cold-state election scenarios](../test/security/CongressFinalization.t.sol) to measure heap
insertion, revalidation, succession and seat activation separately. Smaller insertion batches do not
reduce the separate cost of activating seats. Check the 24,576-byte limit with `forge build --sizes`.

Run the [lifecycle checks](Lifecycle-Checks.md), including the financial and land transitions.
Record unresolved issues, who accepts each risk and what would stop the launch. The
[recovery plan](Recovery-Plan.md) covers existing routes. [Open decisions](Recovery-Decisions.md)
lists procedures that would need additional authority.
