# Static analysis

Run `python3 scripts/check-slither-baseline.py` from the repository root with the
[pinned compiler and dependencies](Build.md). The script runs Slither without suppressions. It
compares severity counts and report fingerprints with `scripts/slither-baseline.json`. A fingerprint
includes the detector, impact, confidence and description. Line numbers and whitespace can change.
Every occurrence still counts.

The baseline identifies the expected output for this build. A match does not establish that a warning
is harmless. If the output changes, inspect each added, removed or changed report before updating the
baseline. Record the affected rule and a way to exercise it.

## Expected output

| Severity | Reports | Detectors |
| --- | ---: | --- |
| High | 4 | `arbitrary-send-erc20` (2), `weak-prng` (1), `incorrect-exp` (1) |
| Medium | 86 | `unused-return` (34), `incorrect-equality` (23), `uninitialized-local` (10), `divide-before-multiply` (10), `reentrancy-no-eth` (9) |
| Low | 365 | `calls-loop` (164), `timestamp` (144), `reentrancy-events` (50), `reentrancy-benign` (6), `shadowing-local` (1) |
| Informational | 193 | `assembly` (104), `costly-loop` (63), `too-many-digits` (7), `cyclomatic-complexity` (6), `solc-version` (4), `low-level-calls` (4), `naming-convention` (3), `pragma` (1), `unimplemented-functions` (1) |
| Optimization | 0 | None |

There are 648 reports and 643 distinct fingerprints.

## High reports

- **Congress transfers.** Anyone can execute an approved decision. The payer must authorize that
  decision ID. Check that a payer who revokes consent blocks execution even with a token allowance.
- **Ministry funding.** The treasury pulls from the payer when the caller holds both the DecisionApp
  and funding authority roles. Its allowance must equal the payment and be finite. Test a partial
  upgrade, a revoked allowance and a retry. The treasury relies on DecisionApp to verify the vote
  and the payer's consent. Review a replacement before assigning it both roles.
- **Election timing.** `CongressElectionApp._nextDailyBoundary` uses timestamp arithmetic to find a
  fixed UTC boundary. The remainder determines the schedule. It never selects a winner.
- **Math.** OpenZeppelin's `Math.mulDiv` uses XOR to seed a modular inverse. Substituting
  exponentiation would change the calculation. Check the dependency inputs against the original
  submodule, including the local compiler declarations.

## Medium reports

**Callbacks and accounting.** Inspect the ordering of debt and lien updates, budget commitments,
vault receipts and token transfers. The payment path consumes the request in the canonical budget
registry and records a local receipt before paying. Failure must roll back both records. A quote
read during a callback may describe an intermediate balance. Check guarded calls in the same
transaction and the transient lock on each affected module.

**Partial reads.** Several methods return a tuple. The land digest needs the seller, election
ranking needs the sort key, and the treasury vault needs the budget asset. At decision time check
which fields the caller actually consumes. A new success flag or permission field needs explicit
handling. The membership heap's removal method reverts when the entry is missing.

The Senate seat registry writes a checkpoint on assignment and vacancy. The returned old and new counts
are redundant. An unsuccessful write reverts. The deadline tests check both the recorded seat count
and the vote of a holder who later leaves. Encumbrance registration reads the parcel ID to bind clerk
approval to the parcel revision. The registry checks the title itself. Justice checks citizenship when
imposing or resuming an order and allows relief after citizenship ends.

**Exact comparisons and defaults.** Check zero debt, balances, appointment IDs, nonces and record
states against their defined values. Verify that sorted signer and module lists start with the correct
sentinel and failed typed reads cannot leave a local default in use. The civic committee has five
positions. Only selected, independent reviewers count.

**Arithmetic.** OpenZeppelin uses integer division in modular arithmetic. Country lookup calculates a
whole entry index before multiplying by the three-byte stride. Check rounding at the ends of the list.

## Other reports to check

- **Loops.** Congress processes up to 32 entries at a time, module plans contain at most 16 entries,
  and Justice rosters contain 3 to 15 people. Review the cost of electorate rebuilds, welfare expiries,
  initial seeding and caller-sized batches on representative inputs. A registry approval covers at
  most 16 records. Senate counting visits at most 100 seats, even after a change of occupants.
  The timelock reads the kernel for each bundle member. At queueing the whole set must match
  one direction. At execution every expected address must match.
- **Time.** Office terms, country nominations, ballots, civic notices, land approvals and membership
  orders each have their own deadline. Check immediately before, at and after it. Country removal
  must leave open elections intact. A land approval must follow module activation. The kernel's
  referendum configuration check reads the module address from a record that also stores
  timestamps. The address check itself has no deadline.
- **Event order.** Identity and Justice events can follow a successful external write. Check that
  failure restores the decision receipt and leaves no apparent completed event. The foundation and
  governed Sepolia controllers use different authorities and callback paths.
- **Low-level calls and assembly.** Check the fixed-size governance responses, gas budget, electorate
  callbacks and signature handling. The generated OpenZeppelin sources include the heap, transient
  slot accessors and cryptographic utilities. Check the actual chain's EVM support.
- **Compiler and interface reports.** The dependency declarations span several versions. Confirm
  the exact compiler pin, the concrete `LiberlandMerit.cap()` override and the runtime sizes of the
  election and referendum contracts.

See [Lifecycle checks](Lifecycle-Checks.md) for the corresponding scenarios and
[Release readiness](Release-Readiness.md) for decisions that depend on the operators and asset issuers.
