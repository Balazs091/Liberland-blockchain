# Open recovery decisions

The current system uses ordinary governance, planned rollback and limited custody transfers.
A separate recovery ballot remains deferred. The options below would require approval before
they could change anyone's rights or move funds. See the [recovery plan](Recovery-Plan.md)
for procedures available today.

| ID | Question | Options and recommendation |
| --- | --- | --- |
| RC01 | What if citizens cannot vote on a repair because voting itself has stopped working? | Keep ordinary governance and preplanned rollback for now. If a separate ballot is later authorized, limit it to restoring named modules with exact replacement code. |
| RC02 | Who decides when the Senate and constitutional review block each other's replacement? | Either accept the deadlock or name a competent body to decide it. Define a hearing, deadline and the effect on each veto. Silence should never count as approval. |
| RC03 | What terms apply if a lending policy fails while loans remain open? | The pool can wait for repair or use approved temporary exit terms. Define an exit period, interest, reserves and how to handle unavailable prices. Keep new borrowing closed during the failure. |
| RC04 | Who resolves a land dispute if the appointed officials cannot act? | Keep the lock until a lawful decision. Define an independent escalation route with notice and reasons. Any expiry should identify exactly which lock it releases. |
| RC05 | Which proceedings must continue during an upgrade? | Finish open work first where practical. For every case that must move, specify how to preserve rights, deadlines, evidence and approvals already used. |
| RC06 | What happens when required officials lose their keys or too few can act? | Specify succession for each office. If ordinary succession cannot work, define who may appoint a reserve or call a new election and what proof they need. Preserve the voting threshold. |
| RC07 | Who recognizes and funds claims if the permanent core or a token cannot be repaired? | Keep the core permanent and agree on a claims procedure. Name the responsible body, source records, funding and duplicate-claim checks. Redeployment cannot unlock frozen USDC or recover a lost key. |

## If a separate ballot is authorized

Specify which citizens qualify, how to handle wallet changes, and how to establish voting weight
without relying on the failed module. Define who certifies the last valid snapshot, how old it may be
and how citizens can challenge it. No single operator should choose the electorate.

List the permitted targets and require approval of the replacement code and its exact manifest.
Exclude core replacement, spending and changes to individual records. Define notice, voting, delay,
expiry, objection and appeal rules, including the decision under RC02. Preserve completed actions
and identify what happens to open ballots.

## If temporary loan terms are authorized

Today the pool can process debt-free withdrawals and repayment that closes all remaining debt
without choosing a future rate. Partial repayment, closing one of several loans and withdrawal with
outstanding debt still require working policies.

Before adopting temporary terms, calculate interest, lender claims and reserves before, during and
after a policy failure. Include a borrower who has lost eligibility and a loan in a retired pool.
Specify what happens when the temporary period ends.

For each decision record its ID, approving body, exact rule, effective date, affected rights, exceptions,
supporting document and responsible operator.
