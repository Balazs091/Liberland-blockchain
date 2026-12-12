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
| High | 6 | `arbitrary-send-erc20` (4), `weak-prng` (1), `incorrect-exp` (1) |
| Medium | 87 | `unused-return` (31), `incorrect-equality` (23), `uninitialized-local` (14), `divide-before-multiply` (10), `reentrancy-no-eth` (9) |
| Low | 354 | `calls-loop` (158), `timestamp` (139), `reentrancy-events` (50), `reentrancy-benign` (6), `shadowing-local` (1) |
| Informational | 193 | `assembly` (104), `costly-loop` (63), `too-many-digits` (7), `cyclomatic-complexity` (6), `solc-version` (4), `low-level-calls` (4), `naming-convention` (3), `pragma` (1), `unimplemented-functions` (1) |
| Optimization | 0 | None |

There are 640 reports and 635 distinct fingerprints.

## High reports

- **Token sources.** Three reports involve `DecisionApp` and one involves `MinistryTreasury.fund`.
  Check the source's approval for the exact Congress decision, the current minister's authority over
  the ministry source, and the funding caller selected in the kernel. Verify the amount, recipient,
  allowance and consent after revocation or replacement. Use exact token allowances.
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

**Exact comparisons and defaults.** Check zero debt, balances, appointment IDs, nonces and record
states against their defined values. Verify that sorted signer and module lists start with the correct
sentinel and failed typed reads cannot leave a local default in use. The civic committee has five
positions. Only selected, independent reviewers count.

**Arithmetic.** OpenZeppelin uses integer division in modular arithmetic. Country lookup calculates a
whole entry index before multiplying by the three-byte stride. Check rounding at the ends of the list.

## Other reports to check

- **Loops.** Congress processes up to 32 entries at a time, module plans contain at most 16 entries,
  and Justice rosters contain 3 to 15 people. Review the cost of electorate rebuilds, welfare expiries,
  initial seeding and caller-sized batches on representative inputs.
- **Time.** Office terms, country nominations, ballots, civic notices, land approvals and membership
  orders each have their own deadline. Check immediately before, at and after it. Country removal
  must leave open elections intact. A land approval must follow module activation.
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
