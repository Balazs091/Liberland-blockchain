# Mainnet release requirements

A mainnet launch needs an independent security review, verified genesis inputs, a rehearsal on a fork
of Ethereum and approval from the people responsible for legal procedures, custody and operations.
Use the [release checks](Release-Verification.md) on the exact commit proposed for deployment.

## Before signing

| Responsible team | What to confirm |
| --- | --- |
| Engineering | Match the compiler, submodule revisions, generated OpenZeppelin sources and code hashes to the [build inputs](Build.md). Verify the [optimizer settings](Build.md#compiler-checks-before-release) in the artifacts. Verify the compiler declarations in the adapted dependency or use a compatible upstream release. Confirm EIP-1153 support. |
| Genesis operators | Reconcile identities, stake backing, seven Congress incumbents, the seated President, Senate roster, office administrators, reward funding and the end of the continuity cycle. Rehearse the two stages in separate blocks and [interrupted completion](Ethereum-Mainnet-Deployment.md#interrupted-broadcasts). |
| Legal and membership | Choose the legacy or Justice profile for both stages. For Justice, supply the charter, terms, rights mask, independent rosters and procedures for notice and evidence. For legacy, verify the five civic reviewers and appoint the Identity Office clerk. |
| Treasury | Check the Merit supply, recipient, actual token code, Ethereum USDC proxy and issuer powers. Confirm asset limits, available liquidity, collateral pricing, liquidation incentives and reserve funding. |
| Office administrators | Verify control of each key and the separation of duties. Distinct addresses can belong to one person. Verify separate clerk and administrator identities for Finance, Land and the Company Registry. |
| Operations | Check wallet behavior, contract addresses, deployment receipts and timed tasks. Assign responsibility for finishing counts, processing expiries and monitoring failed callbacks. Rehearse rollback and key succession. |

This build assumes fresh genesis. For any existing installation, reconcile the
[storage layouts](Gas-and-Storage.md#integration-and-storage) and every affected module
before switching writers. Preserve outstanding votes, rights, liabilities and evidence.

## Signing and monitoring

1. Assign separate people and signing devices to each required approval. Check who controls
   the recovery keys as well. A second address on the same device offers little protection.
2. Decode each transaction on a second trusted system. Check the chain, target, function, amount,
   recipient, spender, deadline and every call in a batch against the approved record. For module
   changes, compare the incumbent, replacement code and writer permissions. Stop on any mismatch.
3. Assign someone to monitor role changes, wallet recovery, queued actions, office spending,
   unfilled seats and approaching deadlines. Alert on unexpected code or policy changes, a positive
   lending limit, failed transfers and a backlog of requests. Test the alert route before launch.
4. Rehearse a compromised signing key and a broken upgrade with the [incident procedure](Recovery-Plan.md#incident-procedure).
   Operators can stop their own submissions. The system has no global pause.

## What can still block a decision

**Governance dependencies.** The kernel rejects incompatible voting configurations. Before changing
voting dependencies, rehearse a second vote and [queue the approved return](Recovery-Plan.md#queue-a-rollback-before-activation).
A later fault can still prevent new votes. A missed callback can be repaired through synchronization.
The kernel, router and timelock are permanent.

**Mutual veto.** The Senate cannot stop its own exact replacement through the exempted controls.
Constitutional review cannot pause its own exact replacement. Each can still block replacement of the
other. There is no separate recovery ballot or administrator override.

**Optional checks.** Senate and constitutional review reads receive at most 100,000 gas and must
return a valid fixed-size response. A caller that supplies too little gas causes a revert. A hook that
fails with its full allowance, runs out of gas or returns malformed data counts as absent. Recheck
this behavior on each replacement and after any material change in network gas costs.

**Voting and vacancies.** Two eligible supporters can start a repeal referendum. One eligible
voter with 10,000 LLM of voting power can pass it unopposed. Ordinary votes have no headcount
quorum. At genesis, check that each Senate seat has a succession plan. A vacancy without a
nominated successor can persist indefinitely. Senate votes count seats. One person can hold
more than one after a transfer. Congress vacancies can leave too few votes to remove a Prime Minister,
dismiss a minister or complete a pending decision. Prime Minister removal requires the original
election tally. [Minister dismissal](Governance.md#minister-dismissal) also depends on who opened
the motion. A pending decision keeps its threshold and cannot carry into the next term.

## Records, funds and legal rights

- A bundle changes up to 16 related module addresses together. Separate actions in a batch can also
  execute individually. Neither operation copies records, moves balances or transfers open cases.
  Check authority, accounting and asset handoff separately.
- A budget approval creates an envelope. Repealing a law does not revoke that budget or its queued
  payments. A paid request ID stays consumed. Officers must still prevent the same invoice from
  being submitted under another ID.
- Keep ministry balances within the amount each administrator may spend alone. Clerk limits apply
  separately to each clerk and asset. They do not cap total spending by an office.
- Verify that mainnet starts with `maxLtvBps() == 0`. This still allows deposits. A risk policy
  with a positive limit can enable borrowing against the fixed quote. Verify the oracle, its units,
  failure behavior and lending limits before enabling loans. The fixed Merit price can exceed the amount obtainable in a
  sale. Check market depth and the expected time to sell seized collateral. At high interest rates
  the debt index has a finite arithmetic range. Closing one of several loans can still require
  working rate and risk policies.
- Wallet recovery leaves company directorships, shares and address-based office appointments
  on the old address. Establish a lawful way to replace a director and transfer affected rights.
  Check unresolved titles and expired leases. Reconcile title counts, signers, parcels, encumbrances and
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
