# Ethereum Mainnet Deployment

Use `scripts/Deploy.s.sol` for a fresh Ethereum mainnet deployment. It requires chain ID `1` and reads
[specific mainnet parameters](../scripts/parameters/EthereumMainnetParameters.sol). Keep the
[Sepolia demo](Sepolia-Demo-Deployment.md) configuration separate.

Follow the [build instructions](Build.md) before running either stage. If you have existing state,
check the [storage changes](Gas-and-Storage.md) and plan a migration first. Verify the bytecode and
writer address of the child contract returned by `CongressCandidateRegistry.rankingStore()`.

Deploy Merit separately. For a fresh protocol deployment, run preparation once, then complete
genesis against the confirmed kernel address. If any transaction has already been sent, follow
[Interrupted broadcasts](#interrupted-broadcasts) before sending another one.

## Justice genesis option

Set `JUSTICE_ENABLED` explicitly in both stages. Use the same profile and inputs for preparation and completion.

- **Justice** (`true`). Supply the charter settings and five rosters of genesis person IDs listed in
  [the environment example](../.env.example). Verify the identity writer, Justice app, membership registry,
  decision and compensation addresses in the manifest. The app accepts signed decisions once bootstrap
  ends. See [Justice procedures](phase-a/JUSTICE.md).
- **Legacy civic review** (`false`). Supply the five reviewer addresses below. Appoint an independent
  Identity Office clerk for two-officer recovery and civic notices.

In both profiles, use four distinct, nonzero office administrator addresses. Verify that nobody controls
more than one office through shared signers. See [governance rules](Governance.md).

## Legacy civic review and officer readiness

The distinct-office-admin requirement is a production genesis preflight. The registry permits shared admins and
does not enforce continuing cross-office separation after deployment; maintain independent controllers through
appointment policy and monitoring. Two-officer approvals and civic-reviewer exclusions remain enforced.

Set `CIVIC_REVIEWER_0` through `CIVIC_REVIEWER_4` for legacy mainnet and Sepolia demo runs. These profiles require five nonzero,
pairwise-distinct public addresses, each different from the deployer and all four office admins. No reviewer private
key is needed for deployment. Verify disjoint real controllers, conflicts of interest, signing capability, notice
publication and evidence retention off-chain; different addresses alone are not sufficient independence.

The manifest exports `civicAppealReview` and `civicReviewer0` through `civicReviewer4`. Verify the kernel's
`CIVIC_APPEAL_AUTHORITY` pointer, the committee's `identityApp()` binding and all five `reviewerAt(i)` values.
Appoint operational, independently controlled Identity and Finance clerks through the normal authorized workflow
before starting two-officer cases or payments. For payouts, the proposer and approver each need the active wallet
of a different verified person. Confirm both identities on the genesis roll or complete ordinary verification
before the first payment. A Finance clerk can approve and route a sensitive admin proposal. If an officer uses a
multisig, the appointing authority must verify that its signers cannot also control the other officer’s wallet.
See [Governance](Governance.md) for ruling deadlines and rotation.

In both profiles, set `LAND_ADMIN` and `COMPANY_REGISTRY_ADMIN` to active wallets on the verified
genesis roll. Completion checks both administrators before sealing setup.
Appoint an independently controlled clerk in each office through the ordinary appointment process.
Each clerk and administrator needs a different verified identity and active wallet before the office
can finalize decisions. See [Registry approvals](Land-Cadastre.md#office-workflow).

## Production Congress continuity

Preparation (`run()`) creates a new set of contracts and seeds citizens, stake, Senate, President
and offices. The Congress and referendum registry writers remain on `InitialSetupAuthority`.
The Justice profile also keeps the identity writer there. The manifest records `genesisComplete: false`.
Keep clients offline and the operator available while bootstrap remains active.

Completion (`completeGenesis(address)`) uses the citizen order already on chain. One transaction
creates both Congress cycles. Cycle 1 installs the seven incumbents and is already final. Cycle 2
opens the election for the remaining term. Its electorate snapshot uses the last completed block,
so that transaction must land after the last citizen setup block. Completion then activates the
standing writers, checks readiness, seals setup and retires bootstrap.

Set `GENESIS_CONGRESS_CYCLE_END_TIMESTAMP` to the absolute Unix timestamp at which the remaining imported cycle should end. It must:

- be in the future;
- leave at least the full two-day nomination window and three-day voting window;
- be no more than 90 days after the transaction that creates the cycles; and
- land exactly at `17:00 UTC`, which is `18:00` in fixed CET (`UTC+1`).

This deliberately means CET, not daylight-saving CEST. Ethereum contracts do not have a reliable civil-time/DST oracle. If the intended requirement is always 18:00 in a European local timezone, seasonal boundary updates need a separately governed design.

After the continuity cycle, each newly created cycle has the full 90-day duration. Finalization completes only the
pinned cycle; anyone separately calls `createNextElectionCycle()` when the current policy/electorate permit. Preview
the window at creation: late creation advances the anchor to the next daily `17:00 UTC` boundary instead of drifting
to an arbitrary transaction hour.

## Required environment

Use `.env.example` as a list of input names. Both stages read the same operator's raw
`PRIVATE_KEY` from the process environment. The operator controls bootstrap until completion.
Use an isolated signing environment and a dedicated deployment key. Keep secrets out of source
files, shell history, screenshots and shared logs. Independently verify the [signing checklist](Release-Readiness.md#signing-and-monitoring)
before either stage. If custody policy requires hardware signing, adapt and rehearse that workflow first.

Supply these inputs for the selected profile.

- `MAINNET_RPC_URL`, `PRIVATE_KEY` and `ETHERSCAN_API_KEY`
- The confirmed `LLM_TOKEN` address from the [Merit deployment](#production-llm-deployment).
  Include it in the treasury asset allowlist.
- Canonical Ethereum L1 USDC at `0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48` (6 decimals). If supplied, the legacy `USDC_TOKEN` entry must match.
- All other treasury assets and per-payout limits
- A deployer LLM balance covering the sum of all `GENESIS_CITIZEN_*_ACTIVE_STAKE` values
- At least seven distinct genesis citizens with at least 5,000 LLM of active stake each
- Two to 100 Senate seats, each assigned to a different genesis citizen
- Seven to nine distinct ranked Congress candidates with at least 6,000 LLM of active stake each.
  The first seven take office.
- `GENESIS_CONGRESS_CYCLE_END_TIMESTAMP`
- Set `GENESIS_PRESIDENT_CITIZEN_INDEX` to one of the `GENESIS_SENATE_SEAT_*_CITIZEN_INDEX`
  values and supply a nonzero `GENESIS_PRESIDENT_MANDATE_HASH`. The President must hold an active
  Senate seat at appointment and at completion. In the Justice profile, exclude the President
  from the Admission roster.
- The four office administrators. Each must differ from the deployer.

Do not commit secrets or real genesis personal metadata to the repository.

## Production LLM deployment

Deploy [Liberland Merit](../contracts/tokens/LiberlandMerit.sol) with the
[token deployment script](../scripts/DeployMerit.s.sol). The token uses 18 decimals. Its constructor mints
the entire supply once, up to 70 million LLM. Use the recipient and amount in the approved genesis allocation.
Any unused capacity is permanently lost. The token has no owner, minter, proxy or pause function.

Supply `LLM_GENESIS_RECIPIENT`, `LLM_GENESIS_SUPPLY` in base units and `LLM_GENESIS_MANIFEST_HASH`
for the approved allocation. Use the same reviewed build for the token and both protocol stages.
Compare the confirmed creation receipt, constructor arguments, supply and deployed runtime hash with
`deployments/ethereum-mainnet-merit.json` and the allocation record. Set `LLM_TOKEN` to that exact
address. The deployer needs enough LLM to cover every genesis stake.

Preparation checks the runtime code of `LLM_TOKEN`. Completion repeats the check on the token
returned by `LLMStakingVault.token()`. Both require the exact runtime hash of the locally compiled
`LiberlandMerit`, 18 decimals, a cap of `70_000_000e18` and supply at or below the cap. The hash
cannot identify a particular deployment or its initial allocation. Verify both independently as
described in [Production assets](Production-Assets.md).

## Contribution-reward reserve

Before contribution rewards begin:

1. Transfer the approved institutional LLM reserve into `TreasuryVault` through `receiveTokenDeposit`.
2. Approve an LLM-denominated `ContributionReward` budget envelope by referendum and execute its queued action.
3. Publish the operational standard for verifying donated time, money, or other accepted contributions.

Only the active Finance Office admin may propose a `ContributionReward`. Every request must include a nonzero hash
and nonempty URI for its evidence document. Rewards use the sensitive one-day office queue, the normal treasury
timelock, the exact budget commitment, and Senate cancellation/suspension controls. A distinct current officer must approve; a permitted clerk may then route this admin-proposed
reward. Revoking an appointment after routing does not cancel the queued action.

Budget approval creates the envelope, not a `LegislationRegistry` enactment. The retained lifecycle does not let
public repeal revoke the envelope; budget validity/accounting and Senate controls over queued payouts are separate.
See [Governance](Governance.md) before representing budget cancellation powers to operators.

## Dry run and broadcast

Use the pinned Solidity 0.9.0/Osaka build profile in `foundry.toml`; changing compiler or target settings requires
fresh bytecode, size and verification evidence.

```bash
python3 scripts/prepare-solidity-deps.py --check
forge build
forge test -vvv
```

Use the same source revision for coverage, Slither, runtime size and deployment checks. See
[Release Readiness](Release-Readiness.md).

`JUSTICE_ENABLED=false bash scripts/rehearse-local-genesis.sh` exercises the legacy civic review profile on
localhost with synthetic identities and mock assets. For the Justice profile, the [tracked Forge integration
test](phase-a/JUSTICE.md#reproduce-the-source-level-genesis-fixture) exercises both stages with synthetic inputs.
Verify token addresses and official genesis inputs on a mainnet fork. Obtain authorization before broadcasting.

Simulate without broadcasting:

```bash
forge script scripts/Deploy.s.sol:Deploy \
  --rpc-url "$MAINNET_RPC_URL" \
  -vvvv
```

After reviewing the complete simulation output and generated addresses, broadcast and verify:

```bash
forge script scripts/Deploy.s.sol:Deploy \
  --rpc-url "$MAINNET_RPC_URL" \
  --broadcast \
  --slow --gas-estimate-multiplier 200 \
  --verify \
  --etherscan-api-key "$ETHERSCAN_API_KEY" \
  -vvvv
```

### Check preparation before completion

The command above completes **preparation only**. Wait for all preparation transactions to confirm.
Archive the receipts, broadcast bundle and `deployments/ethereum-mainnet.json` before simulating
completion. Simulations also write manifests.

1. Compare the manifest's `constitutionKernel` with the confirmed contract creation and set
   `GENESIS_KERNEL` to that address. Verify the operator still holds kernel bootstrap and owns
   `InitialSetupAuthority`. Use the same build, operator, profile and approved inputs for both stages.
2. Verify the citizen order, person IDs, wallets, stake and metadata against the approved roll.
   The deployer temporarily approves the staking vault to pull backing before each citizen credit.
   Check that the allowance returned to zero, the vault holds the approved token and its balance
   covers the registry's total active stake.
3. Check all Senate assignments and the President's person ID, wallet and mandate. Verify the four
   office administrators, authority pointers and the roster for the selected profile.
4. Simulate completion against the prepared chain. Review the expected transactions before
   authorizing the second broadcast.

The completion script checks the citizen IDs and wallets in order. Each active stake must still
cover its approved amount. Additional stake is allowed. The script also checks the token address,
Senate count and assignments, the seated President and the selected profile.

```bash
forge script scripts/Deploy.s.sol:Deploy \
  --sig 'completeGenesis(address)' "$GENESIS_KERNEL" \
  --rpc-url "$MAINNET_RPC_URL" -vvvv

forge script scripts/Deploy.s.sol:Deploy \
  --sig 'completeGenesis(address)' "$GENESIS_KERNEL" \
  --rpc-url "$MAINNET_RPC_URL" --broadcast --slow --gas-estimate-multiplier 200 -vvvv
```

Use the shown gas-estimate margin and sequential broadcast. Source mutations reserve gas for the electorate
callback. A same-block simulation can underestimate checkpoint allocation when transactions land in separate
blocks. Check each prepared transaction against the target chain's gas cap.

### Interrupted broadcasts

Stop sending transactions. Preserve the original bundles and receipts. Check the operator's pending
transactions, confirmed nonces and on-chain state before choosing how to continue.

| Confirmed state | Operator action |
| --- | --- |
| Token creation or preparation only partly sent | Reconcile the original transactions and addresses. Use the original reviewed Foundry `--resume` bundle only if the remaining transactions and nonces still match. A fresh `run()` would create new contracts. Check for any outstanding vault allowance. |
| Preparation confirmed and the original operator still holds kernel bootstrap | Simulate `completeGenesis(address)` again with the same kernel and inputs. Review the remaining actions against confirmed receipts before broadcasting them. |
| Kernel bootstrap is zero | Completion cannot run again. Verify activation from confirmed receipts and contract state, even if a local manifest is missing or incomplete. |
| Unexpected operator, writer, roll, cycle or contract address | Stop and reconcile the discrepancy with the approved deployment record. Keep clients offline. |

On a completion retry, the script creates the two Congress cycles only if none exist. Otherwise
it requires cycle 2 to be the latest, cycle 1 to be the current office term, the same ranked
candidate list and the same future cycle end. It accepts a writer on setup or on its expected
standing contract. It skips an existing setup seal and bootstrap roles already cleared on the
office executor or router. The kernel loses bootstrap last. A retry cannot reopen setup, replace
the slate or extend the election deadline.

### Verify activation

Completion writes `deployments/ethereum-mainnet-activation.json` and updates the Congress fields and
`genesisComplete` in a matching preparation manifest if present. Neither file proves a broadcast.
Before enabling clients, check the following at a confirmed block and archive both transaction bundles.

- Match both manifests to the same kernel, mined code, module addresses, asset balances and approved roll.
- Confirm seven incumbents in term 1, the ordered candidates and the end time of cycle 2. Its snapshot
  must be the block immediately before the transaction that created both cycles.
- Verify the standing Congress and referendum writers and, for Justice, its identity writer.
  Confirm the President's person ID still holds a Senate seat.
- Confirm `InitialSetupAuthority.isSealed()` is true. Read `bootstrapAuthority()` on
  `OfficeExecutor`, `GovernanceRouter` and `ConstitutionKernel`. All three must return the zero address.

## Deployment scope

The production script deploys the core governance, identity/stake (including `LLMStakingVault` and
`ElectorateRegistry`), elections, referenda, Senate/public veto, bounded `DecisionApp`, treasury/offices,
`MinistryTreasury`, land/company registries, and the stake-backed USDC lending stack. It does not deploy demo
helpers, mock tokens, demo balances, or seeded demo workflows.

Both profiles export `countryRepresentativeElections`. Check the kernel's
`registry.country-representative-elections` pointer and the registry's `kernel()` and `identityRegistry()`
bindings. Check the [75 initial countries](Country-Representatives.md), the 5,000 LLM citizen threshold
and the executive registry binding. Seats start vacant. The first nomination opens a [country election](Governance.md#country-representatives)
after bootstrap retirement.

Fresh deployments also install `ModuleUpgradePlanRegistry` as the kernel's `registry.module-upgrade-plan` State
module. Permissionless publication stores an immutable plan and its review-evidence commitment; it grants no
execution authority. Ordinary referendum governance, waiting periods and the timelock approve and execute an exact
atomic bundle of dependent pointer replacements. Bundles validate the expected old addresses and replacement
runtime hashes; they neither migrate storage nor replace the core router/timelock. Review each state migration
separately. The preparation manifest exports `moduleUpgradePlanRegistry` and its runtime hash, plus the referendum
app's immutable read-only `referendumProposalValidator` and its runtime hash. Verify both against mined code and
check the registry's `kernel()` binding and the app's `proposalValidator()` getter before activation. The helper is
part of that app's bytecode review, with no independent administrator or module pointer. See
[Upgrade and liveness](Upgrade-And-Liveness.md) and [Recovery plan](Recovery-Plan.md).

Live referendum and Congress election creation after genesis uses the last completed block. It requires the selected
`VotingPowerPolicy` to pin the current kernel electorate and calls
`ElectorateRegistry.snapshotAtCurrentEpoch` to certify the current policy epoch and live identity/stake mutation
revisions. A citizen-policy rebuild or missed-callback catch-up pauses new process creation through its completion
block; because creation selects the last completed block, it resumes in the next block. Historical
`snapshotAt`/`wasEligibleAt` reads and the policy/electorate already pinned by an active process are not changed by a
later replacement.

**Mainnet borrowing starts disabled.** Verify that the kernel's `LENDING_RISK_PARAMETER_POLICY`
returns zero from `maxLtvBps()`. An eligible borrower should see zero from `maxBorrowable` and
`BorrowingDisabled()` when simulating a positive draw. Deposits and withdrawals remain available
under the usual pool rules.

The initial oracle always quotes 2 USDC per LLM. Before enabling loans, review the price source,
quote units, handling of stale prices, available liquidity and exposure limits. Install and verify
the approved oracle before governance activates a positive maximum LTV through a replacement risk
policy. The contracts allow these changes independently. The pool checks the oracle's asset address
but cannot tell whether its price reflects the market.

The initial policy sets a 40% liquidation threshold, 15% liquidation bonus, 15% reserve factor and
100,000 USDC debt cap per person. The pool caps total borrowing at 1,000,000 USDC. Rates run from
5% base APR to 13% at 80% utilization and 113% at full utilization. Governance can replace the oracle,
risk and interest policies. Replacing the pool itself requires a plan for custody and outstanding loans.

APR is nominal and compounded per second, not an effective annual yield. The interest policy's combined maximum
nominal rate must be at most 200%; the pool also rejects an incompatible RAY scale or out-of-range rate from a
replacement policy. These are numerical safety bounds, not permission to skip economic review or a guarantee of
perpetual loan-book liveness. The two-day migration and 30-day welfare settings are unchanged; their constructors
reject zero or values above `uint32.max` seconds. Timelock delays and its default execution window have the same
nonzero numerical ceiling. Referendum and action timestamps must remain representable in `uint64`.

Debt uses one RAY-scaled global borrow index, and the effective rate/reserve inputs are checkpointed by elapsed
interval. The risk policy rejects a threshold/bonus pair whose full-threshold liquidation could exceed all quoted
collateral. A borrower's citizenship retained-stake floor is fixed when the lien begins and cleared only when the
loan closes, even if liquidation already reduced the lien to zero. Both current and retired pools
count only pledged stake above the protected and retained floors. See [Lending and Treasury](Lending-And-Treasury.md).
When total scaled debt reaches zero, a pool checkpoint may reset the borrow index to RAY, emitting
`EmptyBookIndexReset`; cash, shares and reserves are unchanged, and outstanding debt cannot be reset this way.

The land deployment includes `LandRegistry`, `LandPartyPolicy`, and `LandRegistryApp`. Production title parties are
stable identity/company/office IDs, while current signers are resolved at execution time. Use a reviewed EIP-1271
multisig as the Land Registry Office administrator where operationally appropriate. Publish the cadastral schema and
canonical hashing rules before importing records, preserve predecessor lineage, and independently reconcile every
parcel, active title, dispute, and encumbrance. Transaction fees, insurance/compensation, and judicial settlement are
not launch placeholders; add them only as reviewed modules once their law is defined. See `docs/Land-Cadastre.md`.

## Module replacement release procedure

Archive the deployed bytecode and compiler metadata. Reject independently upgradeable proxies
and generic delegatecall executors. Check each immutable dependency and the interfaces that must
work during the transition. Rehearse on a fork with production state. Account for each record and
asset before switching authority. The kernel cannot perform the migration.

List every kernel pointer that must move. Many workflows have both an app pointer and registry-authority pointers.
For related eligible pointers, use one `ModuleBundleUpdate` with the exact incumbent addresses and replacement
runtime hashes. This is the atomic path for a coordinated land/company cutover after reconciling titles, company
title counts and all dependent records. Separate queued actions passed to `ActionTimelock.executeActions` remain
independently executable. Check the applicable governance delays and cancellation status before executing either
path. Rehearse a rollback with records as well as addresses.

Check every app that can originate governance actions. The router trusts those apps to limit
which single-module updates they propose. Test both authorized and rejected actions.
`ReferendumApp` is the only path to create a referendum. Change the app and registry writer
in one bundle. Rehearse creation, voting, finalization, enactment, vetoes and a second upgrade
through the proposed app. [Queue a separate approved return](Recovery-Plan.md#queue-a-rollback-before-activation)
before activation so a later repair need not depend on the replacement app.

Optional Senate/review probes have a 100,000-gas budget and require exact canonical ABI responses. A genuine
over-budget/reverting/malformed hook is ignored; deliberate caller underfunding reverts rather than bypassing a
valid record. Replacement bytecode must fit that interface and budget.

Verify that the Senate cannot veto or delay the exact replacement of `SENATE_APP` or a constitutional
amendment. Both the referendum and its queued action skip the Senate's pending-vote checks. Treaties use
the same path as amendments. The constitutional-review pause still applies except to the exact
`CONSTITUTIONAL_REVIEW` replacement. Confirm the vote, delay, pinned target and execution window in each case.

These are not complete recovery guarantees: the review module may block the Senate replacement while Senate
blocks the review replacement, and broken referendum/policy/electorate dependencies can stop new replacement
votes. The design provides no additional permanent ballot system. An action
batch is atomic when submitted, but individually queued members remain independently executable. Review every
intermediate state, not only the intended batch. See [Upgrade and Liveness](Upgrade-And-Liveness.md) for supported
custody handoff, retired-loan settlement and the limits of arbitrary state migration.

Before launch, obtain an independent security review, confirm the genesis inputs through a separate
channel and rehearse on a mainnet fork. Archive the compiler settings, deployment transactions, manifest
and verification results. Follow the [release checklist](Release-Readiness.md).
