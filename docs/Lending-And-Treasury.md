# Lending and treasury

The contracts use ERC20 tokens. LLM supplies stake and rewards. The lending pool uses USDC.
Use ETH only for gas. The protocol does not accept `msg.value`.

The [production assets](Production-Assets.md) are Liberland Merit (18 decimals, maximum 70 million LLM)
and canonical Ethereum USDC. `LiberlandMerit` mints its entire supply at deployment. Treasury can spend
its balance but cannot issue tokens. Verify the exact code and controllers before release.

## Treasury vault and spending

`TreasuryVault` holds ERC20 assets, including referendum proposal fees in the policy's fee asset.
Finance payouts require two officers and the governance timelock. [Ministry balances](#ministry-treasury)
have separate spending rules.

1. A Finance officer proposes a payment against an approved budget. The budget and payment must
   specify the same nonzero ERC20 address.
2. A second verified officer approves. Both officers must use their active wallets. The queue stores
   an authorization hash for each officer covering the identity registry, person ID and appointment.
   The executor rechecks both hashes before routing. Reassigning a wallet to another person requires
   fresh authorization.
3. After the office delay, an authorized officer routes the request to the timelock. The queue checks
   the budget's office, payment type and asset, then reserves the amount. At execution the vault
   checks the request ID, budget ID, amount and asset against an active commitment in
   `BudgetEnvelopeRegistry`.
4. The vault records payment in both the registry and its local receipts before transferring tokens.
   If the transfer fails or the recipient receives less or more than requested, the transaction
   reverts, including both receipts.

To cancel a routed payout, `OfficeExecutor.cancelPayout` cancels the timelock action before
`PayoutQueue` releases the commitment. If the Senate has already canceled it, the executor
preserves the `Vetoed` outcome and releases the commitment.

### Cash and delegated limits

A budget authorizes an amount. It does not reserve tokens in the vault. Check the actual cash balance
before routing. A cancellation covers its request ID. Review a replacement request independently,
even if it names the same recipient and amount.

`TreasurySpendingPolicy` lists the allowed assets and limits each Finance clerk proposal by asset
and payment type. Operations and refunds share a per-request limit. Salaries have a separate limit.
Only a Finance admin can propose a grant, capital expenditure or LLM contribution reward.

### Execution receipts and deferred reconciliation

| Stage | Stable execution marker | Budget accounting / queue |
| --- | --- | --- |
| Routed, not executed | False | Amount committed. Request `Queued` |
| Executed, not synchronized | True | Amount still committed. Request may still read `Queued` |
| Executed and synchronized | True permanently | Amount spent. Request `Executed` |
| Canceled/expired and synchronized without payment | False | Commitment released. Request canceled, vetoed or expired |

`BudgetEnvelopeRegistry.isRequestExecuted(requestId)` prevents a paid ID from being reserved or paid again through
replacement queues and vaults that retain this ledger. It cannot detect a duplicate invoice submitted under a different ID.
A cancellation before payment leaves the ID unused in the ledger. The original queue still enforces
its own uniqueness rules. Only the current vault can call `markExecution` during payment.

Anyone can call `syncPayoutState(requestId)` on the original queue after execution, a Senate cancellation
or expiry. The queue checks `isDisbursementExecuted(requestId)` on the vault named in the action
before moving committed budget to spent. Replacement vaults may correctly return false for an
old payment while the stable ledger returns true. Only the current accounting authority can reserve new funds.
The original writer can still settle its outstanding commitments. For both writers, `releaseBudget`
rejects paid requests and `recordDisbursement` requires proof of payment.

Before replacing the office registry, executor, queue or vault, list all pending requests and
complete or cancel them where possible. `OfficeExecutor` uses the queue and office registry set at
construction. Changing only `PAYOUT_QUEUE` does not redirect it. Replacing the office registry
requires a compatible executor.

Pending proposals and approvals stay in the old queue. A routed action can pay only through its
original vault. If that vault is retired, cancel the action or wait for expiry, then synchronize
the original queue. A budget registry migration must preserve consumed request IDs, envelopes and
commitments.

### Contribution rewards

1. The responsible office verifies the time or money contributed and publishes the evidence. Include
   the office name in the document. Officials determine the value of the contribution.
2. A referendum approves an LLM `ContributionReward` budget. The Finance admin proposes the recipient,
   amount, evidence hash and URI. A different Finance officer approves.
3. After the one-day office delay, an authorized officer routes the payment. The executor checks both
   appointments and the proposer's spending policy again. A clerk may approve or route a reward.
4. The vault transfers existing LLM after the treasury timelock. The Senate can cancel or suspend the
   payment. A stablecoin donation never triggers an automatic exchange for LLM.

## Political stake custody

`LLMStakingVault` holds the LLM backing active stake in `StakeRegistry`. Deposits, credits and
withdrawals require the current vault, identity registry and stake registry. Anyone can deposit
LLM for an existing person ID. The vault checks the exact amount received. The active setup
authority or registered stake authority can credit only the surplus already in the vault.

On mainnet, each withdrawal releases at most `10.64% × 30 / 365`, about **0.875% of current
active stake**, rounded down to whole base units. The vault pays the active wallet immediately
after reducing aggregate stake. A 30-day welfare period then blocks the next withdrawal.
Waiting longer does not accumulate extra withdrawals.

Unstaking and slashing must leave the personal protected floor intact. For an open loan, the
minimum remaining stake is the outstanding lien plus the higher of the protected floor and
the loan's retained floor. Liquidation transfers pledged stake between person IDs without
releasing liquid LLM.

During normal operation, check the following balance after each change.

`LLM.balanceOf(stakingVault) >= StakeRegistry.totalActiveStake()`

Backing may remain in the retired vault during replacement. Complete and verify the handoff before
opening the successor for use.

## Stake-backed lending pool

**Mainnet starts with borrowing disabled.** The risk policy sets the maximum loan-to-value ratio
(LTV) to zero. `maxBorrowable` returns zero and `borrow` reverts with `BorrowingDisabled()` before
consulting the oracle. Anyone can still supply USDC. A zero LTV also leaves withdrawals, repayments,
collateral pledges, liquidation and loss settlement available under their usual rules.

The credit policy requires an active wallet, verified adult citizenship, at least 5,000 active LLM,
no final suspension and no current welfare period. Under the Justice policy, membership removal and
political or appointment restrictions alone do not revoke credit eligibility. If the credit query
reverts, the pool falls back to `isCitizenInGoodStanding`. Check both paths before replacing the policy.

When borrowing is enabled, each draw pledges all of the eligible citizen's active LLM above the
higher of the protected floor and the loan's retained floor. The lien prevents unstaking or
slashing that amount. Staking more LLM alone leaves the lien and loan health unchanged.
The borrower's active wallet can call `pledgeStake(amount)` on the current pool to lock additional
active LLM against an open loan without taking on more debt.

For example, with 10,000 LLM staked and a 5,000 LLM floor, a draw pledges 5,000 LLM. If the
borrower then stakes another 2,000 LLM and pledges 500 LLM, the loan has 5,500 LLM of collateral.
The remaining 1,500 LLM stays outside the lien unless the borrower pledges it or borrows again.

Suppliers can set a minimum number of shares to receive with `depositWithMinShares` and a maximum
to burn with `withdrawWithMaxShares`. The pool applies these limits after updating interest. The
two-argument deposit and withdrawal functions accept the exchange rate at execution.

The pool scales each person's debt by a global borrow index in RAY (`1e27`). Interest compounds
through this index. `currentDebtOf(personId)` includes interest through the current timestamp.
`totalBorrows()` and `borrowIndex()` return stored values until `accrueInterest()` or another pool
operation updates them.

`maxBorrowable` accounts for interest, debt limits, rounding and cash available after reserves.
It returns zero for ineligible people. Simulate `borrow` before submission because the quote can
change with time or other transactions.

Anyone may call `repayFor(personId, amount)` even if the borrower has lost or changed wallets.
Ordinary partial repayment leaves the lien in place. Full repayment clears it. Liquidation
reduces the lien by the stake seized and releases any remainder if it clears the debt.

The pool reads the following lending policies from the kernel.

| Module | Inputs |
| --- | --- |
| `LendingRiskParameterPolicy` | Maximum LTV, liquidation threshold and bonus, reserve factor and per-person cap |
| `KinkedInterestRatePolicy` | Borrow and supply rates by utilization |
| `LLM_USDC_PRICE_ORACLE_POLICY` | Collateral price |

The pool records the borrow rate and reserve factor for each interval. A direct USDC donation,
utilization change or policy replacement affects only future intervals.

### Interest units and numerical operating bounds

Interest compounds every second. If utilization stays constant for a 365-day year, the launch rates
give the following debt growth.

| Utilization | Nominal APR | Effective annual debt growth |
| --- | ---: | ---: |
| 0% | 5% | 5.13% |
| 80% | 13% | 13.88% |
| 100% | 113% | 209.57% |

Label nominal rates and effective yields separately in the interface. Confirm that the 113%
rate at full utilization is acceptable before enabling loans.

`InterestRateBounds` caps the sum of the three policy rate inputs at 20,000 basis points (200% nominal APR).
The pool requires the policy's `ray()` to equal `1e27` and rejects a per-second borrow rate above
the same ceiling before storing it.
If a replacement fails these checks, governance must install a compatible policy. Until then,
operations that depend on the policy may stop. Accrual resumes under the last accepted rate.

The [numerical scenario](../test/security/LendingRateBounds.t.sol) uses 50 years of accrual at
the maximum rate on 1,000,000 USDC followed by full repayment with synthetic USDC. A large index
makes scaled-debt rounding coarser. When the last loan closes, the pool resets the index to `1e27`
and emits `EmptyBookIndexReset` if the index changed. The reset itself leaves cash, LP shares and
reserves unchanged. If debt remains outstanding continuously, assess rounding, overflow limits
and migration separately.

### Pricing and lending limits

The Sepolia demo allows borrowing at 30% maximum LTV with no per-person cap. Mainnet starts at
0% LTV with a 100,000 USDC per-person cap. Both profiles configure a 40% liquidation threshold,
15% liquidation bonus, 15% reserve factor and 1,000,000 USDC total borrow cap.

The initial oracle always quotes 2 USDC per LLM. A market price drop alone cannot change that quote
or trigger liquidation. The pool checks the oracle's asset address. Governance must verify quote units,
freshness and exposure limits before enabling loans. One whole LLM is `1e18` stake units and one USDC
is `1e6` asset units.

**Install and verify the approved oracle before raising the maximum LTV.** Replacing the oracle alone
leaves borrowing disabled. A positive maximum LTV enables draws even with the fixed oracle in place.
See the [mainnet procedure](Ethereum-Mainnet-Deployment.md).

`LendingRiskParameterPolicy` rejects a configuration where
`liquidationThreshold * (1 + liquidationBonus) > 100%`. This ensures a liquidation performed exactly at the
threshold cannot require more collateral, including bonus, than the position's full quoted collateral value.

Suppliers can lose principal after a large price fall or prolonged interest accrual. When debt
already exceeds collateral value, a partial liquidation with a fixed bonus can reduce debt while
leaving a lower collateral-to-debt ratio. The pool permits this so liquidators can still return
some USDC. Changing the bonus, introducing an auction or requiring liquidation and write-off in
one transaction would change who bears losses and requires separate economic approval.

When a person's first lien is created, `StakeLienRegistry` records the current citizenship stake minimum.
That floor and the originating pool remain on record until the loan closes. A liquidation can exhaust
the lien while leaving debt. Later increases in the citizenship minimum do not change the recorded
floor. A higher personal protected floor still applies, but updates cannot push required stake above
active stake.

Liquidation requires a health factor below `1e18`. The liquidator must use an active wallet linked
to a person other than the borrower and receives active stake. `absorbBadDebt(personId)` computes
the smallest USDC repayment that reduces scaled debt. It applies the same bonus, price conversion
and rounding as liquidation. The call reverts while the resulting seizure fits within recoverable
collateral.

Both current and retired pools use the smaller of the remaining lien and active stake above both
floors for loan health, liquidation and write-offs. When the required seizure exceeds that amount,
absorption clears the remaining debt. Reserves cover losses first. Any shortfall
reduces LP share value. Treasury support would require separate approval.

Protocol reserves accrue from interest and stay in the pool to cover losses. There is no reserve
withdrawal function. Introducing one would require a new governance action with explicit limits.

## Retirement and custody transitions

`StakeLienRegistry.loanBookOf(personId)` identifies the sole pool for that person's open loan.
New borrowing requires the same pool under all three kernel IDs for lending, lien authority and
liquidation authority. The pool's identity, stake and lien registries must also be current.
A retired pool cannot issue or increase loans. `maxBorrowable` returns zero on a retired pool and
for a borrower with an open loan elsewhere. The borrower must close that loan before borrowing
from the successor. Debt and LP shares stay in their original pool.

A retired pool can process repayments, liquidations and write-offs for its own loans through the lien registry.
It cannot accept new pledges. A borrower can still improve a retired loan's health by repaying debt.
The registry checks both floors and enforces `seizedStake + remainingLien <= priorLien` before every
liquidation transfer, including those by the current pool. Replacing a pool alone leaves loan health unchanged.
Pools have no general direct stake-transfer permission. Old deposits/withdrawals remain callable, subject to
liquidity, token and policy constraints. Do not market a retired pool as the current source of new loans.

If a replacement rate or risk policy fails, a supplier can still withdraw available cash from a
debt-free pool. A payer can also repay the last loan in full. The pool applies the last valid
rate and reserve factor through repayment, checks the incoming USDC and releases the lien.
It then clears its rate configuration until it can read valid policies again.

Partial repayment, closing one of several loans and withdrawing while debt remains still require
working policies. Deposits, new borrowing and liquidation also need them. Restore compatible policies
through governance. A fallback for outstanding debt requires a separate decision under
[Recovery decisions](Recovery-Decisions.md).

After a staking vault replacement, anyone can call `handoffBacking()` on the retired vault. The
successor must report the same kernel, token, identity registry and stake registry. It must receive
the entire balance and hold enough LLM to cover active stake. Verify the successor's code before
switching. Staking and withdrawals can stop between activation and handoff.

For `TreasuryVault`, call `handoffAsset(asset)` once per asset. The current vault must use the same
kernel and receive the entire balance. Historical payment receipts stay on the original vault.
Neither handoff migrates registry data, loans or pool shares. Follow the
[upgrade procedure](Upgrade-And-Liveness.md) for ordering and recovery limits.

Congress and ministry wallet-funded decisions require the current DecisionApp and identity registry, plus the
current Congress or office registry for the respective decision. Congress office actions also require the current
office registry. Follow the [funding upgrade procedure](Upgrade-And-Liveness.md#ministry-funding-upgrades)
before replacing `DecisionApp` or `MinistryTreasury`.

## Ministry treasury

`MinistryTreasury` holds ERC20 balances by office and asset. Sending tokens directly to the
contract credits no office and provides no recovery right.

**Funding.** Only the contract registered under both `DECISION_APP` and
`MINISTRY_TREASURY_FUNDING_AUTHORITY` can call `fund(officeId, asset, from, amount)`.
`DecisionApp` checks Congress support and payer consent for that decision ID. The payer must
separately approve the treasury for exactly the funding amount. Insufficient, excess and unlimited
allowances fail. The treasury checks the exact amount received.

**Spending.** The office admin may spend the full office balance directly without a second approval.
The admin sets a daily limit per asset for clerks. Zero blocks clerk spending. Spending resets at
midnight UTC and counts separately for each office, clerk address and asset. Several clerks can
each spend the full limit.

**Pool deposits.** The admin can supply and withdraw USDC at the exchange rate when the transaction
executes. The ministry functions do not accept minimum or maximum share limits. Keep cash for
upcoming bills outside the pool because withdrawals depend on available liquidity.

The treasury tracks shares by office and pool address. `poolSharesOf(officeId)` and the ordinary
supply and withdrawal functions use the current pool. After replacement, check
`poolSharesAt(officeId, oldPool)` and use `withdrawFromPoolAt(officeId, oldPool, amount)` to
withdraw against the office's remaining shares in that pool.

## Deployment

Both `scripts/Deploy.s.sol` and `scripts/DeployDemo.s.sol` deploy the lending pool, fixed oracle,
risk and interest policies, stake lien registry, `MinistryTreasury` and `DecisionApp`. Production
pins [Ethereum USDC](Production-Assets.md). The Sepolia demo deploys `MockUSDC`.

Before launch, obtain an independent review of the economics and accounting invariants. Rehearse
deployment on a mainnet fork. If governance later proposes a market oracle, review the averaging window,
staleness checks, spot-price deviation and cost of manipulating the feed. Consider an auction only if
the fixed bonus proves insufficient.
