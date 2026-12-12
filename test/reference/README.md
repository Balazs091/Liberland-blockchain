# Voting and financial reference models

The Python models use small populations and integer balances to compare rules. They run independently of the
Solidity contracts and can scan every person or deposit. They do not measure gas or exercise deployed permissions.

Run both models from the repository root.

```sh
PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s test/reference -p 'test_*.py' -v
```

## Voting eligibility

The [snapshot model](test_snapshot_model.py) compares two ways to handle a temporary restriction. Both block the
person from voting until expiry. One also removes them from the roll and its total voting weight. The other
leaves both totals unchanged. For these examples, citizenship and a positive stake are enough to qualify. The
model omits age, verification, wallet links, the minimum stake and welfare rules.

A restriction can expire without a registry write. The source counters can still agree while the stored roll
is out of date. The model blocks certification until all due expiries and missed updates have been processed.
A late update cannot certify an earlier block.

Starting a vote requires a certificate for the last completed block under the current policy. A change in the
same block invalidates a tentative certificate. The examples cover changes of policy, including a rebuild with nobody on
the roll. For each restriction rule, a fixed sequence of 300 updates compares the certificate's members and
weight with a fresh count of the whole population. The model stops at vote creation. It does not show whether
an existing vote can finish after a contract replacement. The [legal decision register](../../docs/phase-a/LEGAL-DECISIONS.md)
records the choices about voting rights and the electorate.

The voting examples also distinguish seats from people. One person can hold eight of ten seats and still count
as one supporter. Abstention leaves the majority threshold unchanged when it depends on everyone eligible.
When a voter changes wallets, a new ballot replaces the same person's earlier vote.

## Stake and compensation

The [financial model](test_exposure_model.py) tracks which deposits remain eligible at a cutoff, how transfers
affect that eligibility and how reservations limit withdrawals. The [worked examples](README-finance.md) show
where a balance cap can include later deposits and how splitting a withdrawal can change the rounding.

## Solidity comparisons

[DecisionPrimitives.t.sol](../unit/DecisionPrimitives.t.sol) checks majority thresholds, who can consume an
approval receipt and whether a failed write leaves it available for retry.
[TimedRestrictionSet.t.sol](../unit/TimedRestrictionSet.t.sol) compares restriction expiry against a linear
scan. The writers and approval records in these fixtures are test-only.
