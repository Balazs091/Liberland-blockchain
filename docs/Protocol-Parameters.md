# Protocol Parameters

The mainnet and Sepolia demo settings come from
[EthereumMainnetParameters.sol](../scripts/parameters/EthereumMainnetParameters.sol),
[SepoliaDemoParameters.sol](../scripts/parameters/SepoliaDemoParameters.sol) and the policy constructors.
Amounts use whole tokens unless a row specifies base units. Confirm the settings of any live deployment
against its manifest and on-chain state.

## Network and Congress

| Parameter | Ethereum mainnet | Sepolia demo |
| --- | ---: | ---: |
| Chain ID | 1 | 11155111 |
| Congress seats | 7 | 2 |
| Runner-up slots | 2 | 2 |
| Candidate admission cap | None (`maxCandidateCount = 0`) | None (`maxCandidateCount = 0`) |
| Candidates ranked/considered per finalization call | Default 32 / 32 (range 1–32) | Default 32 / 32 (range 1–32) |
| Nomination minimum | 2 days | 1 day |
| Voting minimum | 3 days | 2 days |
| Maximum scheduling lead | 14 days | 3 days |
| Recurring cycle | 90 days | 3 days |
| Election end boundary | 17:00 UTC | 17:00 UTC |

Use 17:00 UTC year-round, equivalent to 18:00 CET or 19:00 CEST. Production first imports the remaining
pre-migration cycle through `GENESIS_CONGRESS_CYCLE_END_TIMESTAMP`. It must be in the future, preserve the complete
nomination/voting minimums, be no more than one 90-day cycle away, and land at 17:00 UTC. All seven production seats
are populated from the first seven of seven-to-nine ranked genesis candidates. Later cycles use the full 90 days.
Late next-cycle creation advances to the next 17:00 UTC boundary and does not drift to the transaction hour.

Finalization completes only the pinned election. A separate permissionless `createNextElectionCycle()` transaction
uses the current policy and certified electorate. Preview the window immediately before creation.

`CongressElectionPolicy.MAX_SCHEDULE_DURATION` bounds each nomination, voting, scheduling-lead and cycle duration
to `uint32.max` seconds (4,294,967,295 seconds, about 136 years). The constructor also preserves minimum-window
consistency.

## Country representatives

`CountryRepresentativeElections` uses the same calendar on both networks. Nominations last seven days,
each contested round lasts seven days and a full term lasts 365 days. The next election may open 14 days
before expiry. Each eligible voter has one vote per round. The citizen policy currently requires 5,000
actively staked LLM. The [initial roster](Country-Representatives.md) enables 75 of the 249 supported
ISO codes. See [eligibility and vacancies](Governance.md#country-representatives).

## LLM, identity, and stake

| Parameter | Both networks |
| --- | ---: |
| LLM decimals | 18 |
| LLM hard cap | 70,000,000 LLM |
| Minimum citizen stake | 5,000 LLM |
| Minimum candidate stake | 6,000 LLM |
| Candidate bond requirement | 6,000 LLM |
| Citizen referendum proposal bond | 6,000 LLM |
| Unstake welfare period | 30 days |
| Annual unstake rate input | 1,064 bps |

### Justice profile

The mainnet script selects [Justice](phase-a/JUSTICE.md) with `JUSTICE_ENABLED=true`.

| Parameter | Limit |
| --- | --- |
| Appointed body size | 3–15 people |
| Approval per body | More than half the appointed roster |
| Ordinary wallet migration | Both wallets consent before the request expires |
| Exceptional recovery | Council and Panel majorities, destination consent and at least 30 days from the signed notice date |
| Fraud annulment, restriction, membership removal or compensation | At least 21 days from the signed notice date |
| Temporary restriction | Charter limit, at most 365 days |

Use the later of delivery and the [on-chain notice timestamp](phase-a/JUSTICE.md#starting-the-notice-period)
as the signed notice date. The contract checks the timestamp. Officers verify delivery.

### Legacy identity profile

These settings apply to `JUSTICE_ENABLED=false` and the Sepolia demo.

| Parameter | Limit |
| --- | --- |
| Wallet-migration delay | 2 days |
| Exceptional lost-key recovery delay | 7 days after destination consent and distinct-officer approval |
| Civic adverse/reversal notice | 7 days after distinct-officer approval |
| Civic review committee | 3 matching approvals from 5 appointed accounts |
| Civic appeal filing | Once, strictly before notice expiry |
| Civic ruling deadline | 30 days after appeal. Unanswered appeals are dismissed. |
| Upheld civic execution delay | Later of original notice end and 2 days after ruling |

`IdentityApp.MAX_MIGRATION_DELAY` and `UnstakingPolicy.MAX_WELFARE_PERIOD` are both `uint32.max`
seconds. Both constructors reject zero or larger values and check that each deadline fits its field.

### Unstaking in both profiles

The annual rate input of 1,064 bps releases about 0.875% of the remaining stake per 30-day operation,
or roughly 10% of the original stake over twelve operations. A protected floor or lending lien can
reduce the release. Treasury pays contribution rewards from existing reserves.

## Referenda and constitutional thresholds

| Parameter | Both networks |
| --- | ---: |
| Citizen-origin ordinary quorum | 10,000 LLM turnout |
| Congress-origin ordinary quorum | 8,000 LLM turnout |
| Citizen proposal fee | 0 LLM |
| Congress proposal fee | 0 LLM |
| Ordinary voting minimum | 7 days |
| Emergency voting duration | 3 days |
| Standard/maximum adoption delay | 7 days |
| Constitutional supporting headcount | max(2, 50% of electorate, rounded up) |
| Constitutional supporting stake | 65% of weighted turnout, rounded up |

State-bearing modules, policies, authorities, and new extension IDs use the constitutional double threshold. Router
origins and the constitutional-review hook are authorities. Only bounded workflow apps without routing or review
power use the ordinary module-governance threshold. Every Congress-election-policy replacement, including the
dedicated metadata-matching route, uses the constitutional threshold. Metadata cannot constrain arbitrary bytecode.
Each referendum and election stores its starting policy and the last completed block used for individual historical
stake weight. New creation requires the voting policy's immutable electorate pointer to match the current kernel
electorate and `snapshotAtCurrentEpoch` to certify that block against the current policy epoch and live identity/stake
source revisions. A voter must also be in current good standing and have been eligible at that block. Completion of
a policy rebuild or missed-callback catch-up takes effect for creation in the following block because the completion
block is not yet the last completed block. Historical `snapshotAt`/`wasEligibleAt` reads are retained for processes
that already pinned an older policy/electorate. `DemoSetupAuthority` pins illustrative seeded records to its current
transaction block, where a later same-block checkpoint can still change the read. Production never deploys that demo
path. After setup, new live processes on both networks use the current-epoch last-completed-block path.

## Senate, executive, and public veto

| Parameter | Both networks |
| --- | ---: |
| Senate capacity | 100 seats |
| Senate negative-power support | Strict occupied-seat majority, at least 2 direct votes |
| Disbursement suspension period | 30 days, bounded by action expiry |
| Public repeal petition threshold | 2 eligible citizens initiate a referendum |
| President term | 1,825 days from election. A successor serves the remainder. |
| Minister dismissal | Majority of occupied Congress seats and the appointing Prime Minister's election tally. If the appointing Prime Minister opens the motion, a majority alone suffices. |
| Prime Minister term | 1,825 days |
| Minister term | 1,825 days |

The President cannot substitute votes for silent seats. Production genesis requires at least two
occupied Senate seats, including one held by the President. Political role authority
follows the person's current active wallet after an approved migration. President-election ballots cannot be cast
while a President remains in term. Public-petition support counts currently eligible supporters until submission.
The signatures then remain historical. Repeal requires an ordinary citizen-origin referendum (10,000 LLM turnout,
weighted For > Against), seven days of voting, the ordinary adoption delay and typed timelock execution. Only Law
tier is eligible. A failed/canceled petition may restart with
fresh signatures and a fresh nonce. See [Governance](Governance.md) for operational limits.

The two signatures open the vote. The vote itself has no headcount minimum. One eligible
voter with 10,000 LLM of voting power can pass an unopposed repeal if everyone else abstains.
This applies on both networks.
The Senate requires 51 direct votes when all 100 seats are occupied.

## Timelocks and treasury

| Parameter | Both networks |
| --- | ---: |
| Module governance delay | 2 days |
| Budget approval delay | 1 day |
| Legislation enactment delay | 1 day |
| Treasury disbursement delay | 2 days |
| Default execution window | 7 days |
| Optional Senate/review hook gas budget | 100,000 gas per probe with exact-length canonical ABI |
| Standard office payout pre-route delay | 6 hours |
| Sensitive payout pre-route delay | 1 day |

Every budget payout requires two distinct current Finance officers, with approval tied to their appointments.
These limits do not cover a ministry administrator spending the ministry's own balance. A Finance admin must
propose grants, contribution rewards and capital expenditure. These payouts take at least 3 days
(1 day at the office plus 2 days in the timelock). Standard payouts take at least 54 hours. Every asset is explicitly allowlisted, and production clerk limits are environment inputs in the asset's
smallest unit. The following clerk limits apply per payment in the Sepolia demo.

| Demo clerk limit | Operations/refund | Salary |
| --- | ---: | ---: |
| LLM | 3,000 LLM | 2,000 LLM |
| Mock USDC | 3,000 USDC | 2,000 USDC |

## Launch lending

| Parameter | Ethereum mainnet | Sepolia demo |
| --- | ---: | ---: |
| Borrow asset | [Canonical Ethereum USDC](Production-Assets.md) | Deployed `MockUSDC` |
| Fixed launch price | 1 LLM = 2 USDC | 1 LLM = 2 USDC |
| Maximum loan-to-value ratio (LTV) | 0% (borrowing disabled) | 30% |
| Liquidation threshold | 40% | 40% |
| Liquidation bonus | 15% | 15% |
| Reserve factor | 15% | 15% |
| Aggregate borrow cap | 1,000,000 USDC | 1,000,000 USDC |
| Per-person debt cap | 100,000 USDC | Unlimited (0) |
| Utilization kink | 80% | 80% |
| Borrow APR at 0% utilization | 5% | 5% |
| Borrow APR at kink | 13% | 13% |
| Borrow APR at 100% utilization | 113% | 113% |

The rate inputs are nominal annual rates compounded per second. Effective yields vary. The
constructor caps the sum of base rate and both slopes at 20,000 bps (200% nominal APR), and the pool independently
checks the matching per-second ceiling and RAY scale when reading replacement rate policies. At the ceiling, long accrual periods can still exceed the supported numerical range. Review the
proposed rates and the economics of the pool before changing them.

At zero maximum LTV the pool rejects new borrowing, including additional draws on existing loans.
Deposits, withdrawals and loan settlement keep their usual rules. A zero per-person debt cap has a
different meaning. It removes that individual limit, as in the Sepolia demo.

The launch oracle does not track the market. Its fixed price can diverge from the price available to
liquidators. On the demo, borrowing at 30% LTV requires collateral worth about 333% of the loan.
The 40% threshold corresponds to 250% collateralization at liquidation. Oracle, interest, and risk
policies can be replaced by governance. Replacing the state-bearing pool requires a reviewed retirement or
migration plan. Existing debt and LP shares remain in the old pool. Its limited own-loan settlement rights survive,
while only the jointly selected current pool may add loans. Changing a pointer does not copy state.

The 15% bonus makes a fixed-price liquidation break even at an external LLM price of approximately 1.74 USDC before
gas, execution risk, and the active-stake release delay. Until the oracle is replaced or repriced, falling external LLM value alone does not lower on-chain health factors.

The risk-policy constructor also requires
`liquidationThreshold * (1 + liquidationBonus) <= 100%`. The configured values satisfy it at 46%. Debt is stored as
per-person scaled debt under one global `1e27` borrow index. The rate and reserve factor effective for an elapsed
interval are checkpointed, so later cash donations or policy replacement do not retroactively reprice that interval.
The citizenship retained-stake floor and originating pool are retained until explicit loan closure after full
repayment, liquidation or bad-debt absorption, even if a liquidation has already exhausted the lien.
Each draw pledges all stake above the higher of the protected and retained floors. Later deposits
only count after the borrower calls `pledgeStake` or draws again. Current and retired pools use the
smaller of the remaining lien and the stake above both floors for health, liquidation and write-offs.
`absorbBadDebt` rejects only while recoverable collateral can cover the rounded seizure for the smallest asset
repayment that actually reduces scaled debt.

## Production values supplied at deployment

Obtain independent approval for the following inputs before broadcast.

- Exact LLM and USDC addresses, bytecode and proxy status
- Four distinct, nonzero office-admin wallets, all different from the deployer. The Land and
  Company Registry administrators must use active wallets on the verified genesis roll.
- For Justice, supply the adopted charter hash, term end, rights mask, duration limit and five rosters
  of eligible genesis person IDs
- For the legacy profile, supply `CIVIC_REVIEWER_0` through `CIVIC_REVIEWER_4`, five independently controlled
  addresses distinct from one another, the deployer and all office admins
- Treasury asset allowlist and per-asset clerk limits
- At least seven genesis citizens, with enough eligible people to fill all roles under the selected
  profile, and the complete person, wallet, metadata and stake-backing records
- Senate occupants, seven to nine ranked Congress candidates, a President selected from the Senate
  and a nonzero mandate hash
- Imported Congress cycle end timestamp
- Treasury LLM contribution-reward reserve and the first enacted budget envelopes
