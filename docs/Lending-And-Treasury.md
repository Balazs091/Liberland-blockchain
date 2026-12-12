# Lending and Treasury

The contracts use ERC20 tokens. LLM supplies stake and rewards. The lending pool uses USDC.
Use ETH only for gas. The protocol does not accept `msg.value`.

The [production assets](Production-Assets.md) are Liberland Merit (18 decimals, maximum 70 million LLM)
and canonical Ethereum USDC. `LiberlandMerit` mints its entire supply at deployment. Treasury can spend
its balance but cannot issue tokens. Verify the exact code and controllers before release.

## Treasury vault and spending

- `TreasuryVault` holds and disburses ERC20 assets only.
- Budget envelopes and disbursement payloads bind a nonzero asset address.
- `TreasurySpendingPolicy` is an explicit per-asset allowlist with per-asset clerk limits.
- Referendum proposal fees are pulled in the policy's fee asset into the treasury.
- Treasury disbursements execute only through the typed router/timelock path.
- The current vault independently requires the payload request ID, budget ID, amount, and asset to match an active
  stable-registry budget commitment. It marks `BudgetEnvelopeRegistry.isRequestExecuted(requestId)` before the
  transfer. Token failure rolls back both this permanent marker and the vault-local execution receipt.
- Outbound transfers require the recipient's balance to increase by the exact requested amount. A transfer fee
  that leaves the recipient short causes the whole transaction to revert.
- The proposer and approver each sign from the active wallet of a different verified person. The executor rechecks
  both identities and appointments before routing. Each approval records the identity registry, person and appointment
  together. Reassigning a wallet to a new person requires fresh approval.
- An office cancellation of a routed payout first cancels its queued timelock action. Only then may `PayoutQueue`
  mark it canceled and release the budget commitment. If the Senate has already canceled the action,
  `OfficeExecutor.cancelPayout` instead synchronizes the existing cancellation, preserves the `Vetoed` outcome,
  and releases the commitment without attempting to cancel twice.
- Anyone may call `syncPayoutState` to reconcile an executed, Senate-canceled, or expired timelock action. For
  execution, it checks `isDisbursementExecuted(requestId)` on the vault named in that action, even after a replacement.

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

Call `syncPayoutState(requestId)` on the queue that owns the request. That queue checks the action's pinned
vault-local receipt before moving committed budget to spent. Replacement vaults may correctly return false for an
old payment while the stable ledger returns true. Only the current accounting authority can reserve new funds.
The original writer can still settle its outstanding commitments. For both writers, `releaseBudget`
rejects paid requests and `recordDisbursement` requires proof of payment.

Before replacing an office registry, finish or cancel pending requests. Office actions require the executor’s
pinned office registry to remain current. After a replacement, switch to its compatible executor. Anyone can still
synchronize a previously routed request on its original queue.

Before queue/executor/vault replacement, inventory proposed and routed requests. `OfficeExecutor` immutably pins
its queue, so moving only the kernel `PAYOUT_QUEUE` ID does not redirect it. Prefer completing/canceling requests
before transition. Unexecuted actions pinned to a replaced vault cannot execute on its successor. Cancel
through an available authorized route or wait for expiry, then synchronize the original queue. Pending proposals
and officer approvals are not copied into a new queue. A budget-registry migration must separately preserve consumed
request IDs as well as envelopes and commitments.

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

`LLMStakingVault` holds the LLM backing every redeemable active-stake unit in `StakeRegistry`.

- deposits, credits and withdrawals require the vault and both its identity and stake registries to be current
- deposits check the exact token balance delta
- a person ID must already exist before stake can be credited
- genesis credits can consume only already funded backing surplus
- unstaking reduces aggregate active stake before transferring the exact LLM amount to the active wallet
- unstaking, liquidation, and slashing cannot move active stake below the required protected/lien floor
- `StakeRegistry.totalActiveStake()` is the aggregate accounting side of the backing invariant
- liquidation transfers active stake between person IDs and never releases liquid LLM

During normal operation, verify this condition.

`LLM.balanceOf(stakingVault) >= StakeRegistry.totalActiveStake()`

Backing may remain in the retired vault during replacement. Complete and verify the handoff before
opening the successor for use.

## Stake-backed lending pool

Anyone can supply USDC to `USDCLendingPoolApp`. Eligible citizens can borrow against active LLM
above the retained floor. A lien prevents unstaking or slashing the pledged amount. Anyone may call
`repayFor(personId, amount)` even if the borrower has lost or changed wallets.

Suppliers can set the minimum shares they accept with `depositWithMinShares` and the maximum they will burn with `withdrawWithMaxShares`. The pool applies the limit after updating accrued interest. The two-argument deposit and withdrawal accept the execution-time exchange rate.

The pool scales each person's debt by a global borrow index in RAY (`1e27`). Interest compounds
through this index. `currentDebtOf(personId)` includes interest through the current timestamp.
`totalBorrows()` and `borrowIndex()` return stored values until `accrueInterest()` or another pool
operation updates them.

`maxBorrowable` previews aggregate debt, borrower limits and reserve-adjusted cash at one current borrow index.
It conservatively inverts scaled-debt rounding and returns zero for ineligible people. A quote can change with time or other transactions.
Simulate `borrow` before submission.

Ordinary partial repayment leaves the lien in place. Full repayment clears it. Liquidation
recalculates it against remaining debt and collateral.

The pool reads three modules from the kernel.

| Module | Inputs |
| --- | --- |
| `LendingRiskParameterPolicy` | Maximum LTV, liquidation threshold and bonus, reserve factor and per-person cap |
| `KinkedInterestRatePolicy` | Borrow and supply rates by utilization |
| `LLM_USDC_PRICE_ORACLE_POLICY` | Collateral price |

The pool checkpoints the borrow rate and reserve factor governing each elapsed interval. A direct USDC donation,
utilization change, or governed policy replacement affects only future intervals. The six-argument pool constructor leaves
the interest policy replaceable.

### Interest units and numerical operating bounds

Annual rate parameters are nominal APR, divided into a per-second rate and compounded every second.
They are not effective annual yields (APY), and debt does not follow a simple-interest formula. At a constant
rate for a full 365-day year, the configured 5%, 13% and 113% nominal APR correspond to approximately 5.13%,
13.88% and 209.57% effective debt growth, respectively. Actual utilization can change the rate between checkpoints.
Frontends must label both units accurately. The 113% high-utilization ceiling needs explicit economic review.

`InterestRateBounds` caps the sum of the three policy rate inputs at 20,000 basis points (200% nominal APR).
This numerical ceiling preserves the existing 113% launch configuration. The pool independently requires the
policy's `ray()` to equal `1e27` and rejects a per-second borrow rate above the same ceiling before storing it.
If a replacement fails these checks, governance must install a compatible policy. Until then,
operations that depend on the policy may stop. Accrual resumes under the last accepted rate.

The numerical limit considered here is 50 years of accrual at the maximum rate on 1,000,000 USDC,
followed by full repayment. A large index makes scaled-debt rounding coarser. When the last loan is repaid,
liquidated or absorbed, the pool resets the index to `1e27` and emits `EmptyBookIndexReset`. Cash, LP shares
and reserves stay unchanged. A pool with continuously outstanding debt needs a separate review of rounding,
overflow limits and possible migration.

Both launch manifests use 30% LTV, a 40% liquidation threshold, a 15% liquidation bonus, a 15% reserve factor, a
1,000,000 USDC total borrow cap, and a fixed 1 LLM = 2 USDC oracle. Production additionally caps debt at 100,000
USDC per person. The demo has no per-person cap. The fixed oracle ignores market prices, so borrowers
can remain eligible even if market prices fall. Governance can replace the oracle without redeploying
the pool.

`LendingRiskParameterPolicy` rejects a configuration where
`liquidationThreshold * (1 + liquidationBonus) > 100%`. This ensures a liquidation performed exactly at the
threshold cannot require more collateral, including bonus, than the position's full quoted collateral value.

That constructor condition does not guarantee recovery after a large price fall or prolonged unliquidated
interest. For an already deeply underwater position, fixed-bonus partial liquidation can lower the remaining
collateral-to-debt ratio even though it returns USDC and reduces debt. The pool allows this.
Requiring every partial liquidation to improve that ratio would block recovery precisely when no repayment can
satisfy it. Seizure remains limited to recoverable collateral and retained floors. Changing the bonus, introducing
an auction or mandating an atomic collateral-exhaustion/write-off procedure would change loss allocation and needs
separate economic approval. Suppliers are not promised full principal recovery.

When a person's first lien is created, `StakeLienRegistry` snapshots the current citizenship retained-stake floor.
That floor and the originating pool remain on record until the loan closes. A liquidation can exhaust
the lien while leaving debt. Later increases in the citizenship minimum do not change the recorded
floor. A higher personal protected floor still applies, but updates cannot push required stake above
active stake.

Liquidators receive active stake. `absorbBadDebt(personId)` computes the smallest USDC repayment that
reduces scaled debt. It applies the same bonus, price conversion and rounding as liquidation. The call
reverts while the resulting seizure fits within recoverable collateral.

The active pool can use all active stake above the protected and retained floors. A retired pool can
use at most its remaining lien. When the required seizure exceeds recoverable collateral,
absorption clears the remaining debt. Reserves cover losses first. Any shortfall
reduces LP share value. Treasury support would require separate approval.

Protocol reserves accrue from borrow interest and remain locked in the pool as first-loss capital. There is no reserve-withdrawal entrypoint. A future withdrawal would require a new bounded governance action and separate review.

## Retirement and custody transitions

`StakeLienRegistry.loanBookOf(personId)` identifies the sole pool for an open loan. Only the pool jointly selected
by the current pool, lien-authority and liquidation-authority IDs may add borrowing, and its immutable
identity/stake/lien registries must match the canonical ledger IDs. Retired pools cannot originate
or top up loans. `maxBorrowable` returns zero for retirement or an open loan owned by another pool. A successor must
wait for the old book to close. Debt and LP shares remain in their original pool.

A retired pool can process repayments, liquidations and write-offs for its own loans through the lien registry.
A retired origin's settlement requires `seizedStake + remainingLien <= priorLien` and checks retained/protected
floors before the atomic collateral transfer. Its health/liquidation/bad-debt calculations use at most the lesser of
current surplus and recorded lien, so newly added unpledged stake cannot revive or enlarge old liquidation rights.
Pools have no general direct stake-transfer permission. Old deposits/withdrawals remain callable, subject to
liquidity, token and policy constraints. Do not market a retired pool as the current source of new loans.

A debt-free withdrawal and a repayment closing the entire global loan book do not need to select future rate/risk
terms. They accrue the already validated interval, preserve reserves, require exact receipt and close the lien
normally, then invalidate future configuration until valid policies are checked again. This permits those bounded
exits if a replaceable future policy is broken. Partial repayment, closing only one of several borrowers and
withdrawal with outstanding debt remain strict. New deposits/borrowing/liquidation do not gain a policy bypass.
An ongoing-debt fallback requires the separate economic/legal decision in [Recovery Decisions](Recovery-Decisions.md).

After approved same-ledger LLM vault replacement, anyone may call the retired vault's `handoffBacking()` to send its
complete balance to the exact current governed successor, with matching kernel, token and identity/stake ledgers,
exact receipt and aggregate-backing checks. Treasury `handoffAsset(asset)` similarly has one exact same-kernel
successor and exact token receipt. The old vault retains historical disbursement receipts. Neither operation
imports facts, debt, LP shares or cases. Original budget accounting writers can reconcile their own existing
commitments after replacement. Only the current writer can reserve new funds.

See [Upgrade and Liveness](Upgrade-And-Liveness.md) for dependency closure, temporary transition availability,
individually executable batch members and the retained governance recovery limits.

Congress and ministry wallet-funded decisions require the current DecisionApp and identity registry, plus the
current Congress or office registry for the respective decision. Congress office actions also require the current
office registry. Before replacing DecisionApp, list pending decisions and revoke unspent token allowances. The
source can still withdraw its explicit consent on the retired app. Prepare outstanding business on the successor.

## Ministry treasury

`MinistryTreasury` is a shared ERC20 treasury keyed by office ID.

- Both configurations assign `MINISTRY_TREASURY_FUNDING_AUTHORITY` to `DecisionApp`.
  `fund(officeId, asset, from, amount)` pulls tokens only after the source has authorized the exact Congress decision
  and approved the treasury.
- The office admin may spend the office's balance.
- Clerks are limited by a minister-configured per-asset UTC-day allowance. Zero blocks clerk spending.
- Clerk spend accounting uses full-width values and resets by UTC day bucket.
- The minister may supply stablecoin balances to the lending pool and withdraw them.
- Idle balances are isolated by office ID. Pool shares are isolated by both office ID and lending-pool address.
- `poolSharesOf(officeId)` and the ordinary supply/withdraw functions use the current kernel-governed pool.
- After a pool replacement, `poolSharesAt(officeId, oldPool)` and
  `withdrawFromPoolAt(officeId, oldPool, amount)` let the office recover its own remaining old-pool shares without
  mixing them with another office or the replacement pool.

Pool withdrawals remain limited by available pool liquidity. An office that needs guaranteed short-term liquidity must retain an operating-cash buffer outside the pool.

## Deployment

Both `scripts/Deploy.s.sol` and `scripts/DeployDemo.s.sol` deploy the lending pool, launch oracle, risk/interest
policies, stake-lien registry, `MinistryTreasury`, and `DecisionApp`. Production pins [Ethereum USDC](Production-Assets.md). The Sepolia
demo deploys `MockUSDC`.

Before launch, obtain an independent review of the economics and accounting invariants. Rehearse
deployment on a mainnet fork. If governance later proposes a market oracle, review the averaging window,
staleness checks, spot-price deviation and cost of manipulating the feed. Consider an auction only if
the fixed bonus proves insufficient.
