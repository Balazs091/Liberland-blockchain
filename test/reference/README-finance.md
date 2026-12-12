# Stake and compensation examples

The [financial model](test_exposure_model.py) tracks deposits in integer units. Each lot records when the
units entered the system, when the holder acquired them and when they became exposed to a claim. For a given
cutoff, the model counts only units acquired and exposed by then that the holder still owns.

Run the model from the repository root with Python's standard library.

```sh
python3 -B test/reference/test_exposure_model.py
```

## Which deposits count

A scenario labels a deposit `Legacy` or `Exposed`. Converting Legacy units requires explicit acceptance.
Exposure starts at conversion. The model does not authenticate consent or interpret legal terms.

Suppose a holder has 100 Exposed units at the cutoff. They withdraw all 100 and later deposit another 100.
The balance at both dates is 100, but none of the original units remain. A cap based on the two balances
would include all 100 new units. Tracking the lots gives zero. If the holder instead withdraws 40 and later
deposits 500, only 60 qualify.

A transfer moves active stake without changing custody. The recipient always acquires the units at the
transfer step. The two scenarios either keep the original class or record the units as Legacy for the
recipient. Neither lets the recipient count those units toward an earlier cutoff.

## Withdrawal rounding

The model divides each withdrawal between classes, then among lots within each class. With 700 Legacy and
300 Exposed units, a withdrawal of 100 takes 70 and 30. Splitting a deposit into smaller lots leaves the
class totals for a single withdrawal unchanged. Rounding within a class can still affect which lots remain.

The model rounds each share down and assigns the units left over to the largest remainders. Each scenario
chooses which class wins a tie. The examples check both tie orders against `fractions.Fraction` for all
pairs of balances from 0 to 10 and every positive withdrawal up to their sum.

Splitting a withdrawal can change the result. Start with one Legacy and three Exposed units and break ties
in favour of Legacy.

| Withdrawal | Legacy left | Exposed left |
| --- | ---: | ---: |
| 2 units once | 0 | 2 |
| 1 unit twice | 1 | 1 |

## Reservations and payment

Each reservation has its own receipt. Releasing one leaves the others in place. Both ways of combining
reservations with a loan preserve a minimum balance of `max(protected, retained) + lien`. For protected
stake of 10, retained stake of 20, a lien of 30 and two reservations of 40 and 15, the additive rule
requires 95 units and the overlapping rule requires 85. These scenarios leave creditor priority, the
specific units pledged and court stays outside the model.

The restoration fund pays a receipt once and only from funds on hand. If the balance falls short, the
receipt remains available for retry. This example assumes no treasury guarantee and checks neither the
recipient's identity nor their right to payment.

Four fixed seeds generate 500 steps each. After each step the model compares all balances and backing
with net deposits, checks that lot IDs are unique and amounts positive, and verifies that the eligible
balance at a recorded cutoff never increases.

The [legal decision register](../../docs/phase-a/LEGAL-DECISIONS.md) covers transfer, rounding and priority
rules. The model omits interest, lender losses, token callbacks, registry permissions, execution costs and
legal finality.
