# Ethereum Mainnet Deployment

Use `scripts/Deploy.s.sol` for a fresh Ethereum mainnet deployment. It requires chain ID `1` and reads
[specific mainnet parameters](../scripts/parameters/EthereumMainnetParameters.sol). Keep the
[Sepolia demo](Sepolia-Demo-Deployment.md) configuration separate.

Follow the [build instructions](Build.md) before running either stage. If you have existing state,
check the [storage changes](Gas-and-Storage.md) and plan a migration first. Verify the bytecode and
writer address of the child contract returned by `CongressCandidateRegistry.rankingStore()`.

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

For both deployment profiles, link the Land Office administrator to a verified identity's active wallet and appoint
a Land Office clerk from a different verified identity with an independently controlled active wallet. Use the
normal clerk appointment workflow before accepting or resolving disputes. See [Land Cadastre](Land-Cadastre.md#office-workflow).

## Production Congress continuity

Production has seven Congress seats and all seven must be populated at genesis. The recurring Congress cycle is 90 days.

Because this deployment continues an existing Congress term, genesis creates two records:

1. a finalized seed record that installs the seven incumbent office holders; and
2. a live continuity election cycle ending at the imported pre-migration boundary.

Deployment now requires two invocations. `run()` prepares contracts and seeds citizens, stake, Senate, President
and offices. It leaves Congress and referendum registry authority parked on `InitialSetupAuthority` and outputs
`genesisComplete: false`. This is **not a live deployment** and bootstrap is intentionally still present.

After preparation transactions are confirmed, `completeGenesis(address)` creates the finalized seed term and live
continuity election using the already-seeded citizen order. The live cycle requires a certified last-completed-block
snapshot; completion must be in a block strictly after the last setup citizen mutation, so the snapshot may be that
mutation block or a later completed block. Same-block completion reverts. Only the already-finalized
seed term retains its setup block (it has no live vote). Completion activates the standing Congress/referendum
writers, checks readiness, seals setup and retires bootstrap. Do not leave preparation unattended or launch a
frontend against it.

Set `GENESIS_CONGRESS_CYCLE_END_TIMESTAMP` to the absolute Unix timestamp at which the remaining imported cycle should end. It must:

- be in the future;
- leave at least the full two-day nomination window and three-day voting window;
- be no more than 90 days after deployment; and
- land exactly at `17:00 UTC`, which is `18:00` in fixed CET (`UTC+1`).

This deliberately means CET, not daylight-saving CEST. Ethereum contracts do not have a reliable civil-time/DST oracle. If the intended requirement is always 18:00 in a European local timezone, seasonal boundary updates need a separately governed design.

After the continuity cycle, each newly created cycle has the full 90-day duration. Finalization completes only the
pinned cycle; anyone separately calls `createNextElectionCycle()` when the current policy/electorate permit. Preview
the window at creation: late creation advances the anchor to the next daily `17:00 UTC` boundary instead of drifting
to an arbitrary transaction hour.

## Required environment

Copy `.env.example` to `.env`. Set the profile and its inputs as described above, then provide the following.

- `MAINNET_RPC_URL`, `PRIVATE_KEY` and `ETHERSCAN_API_KEY`
- The deployed `LLM_TOKEN` with 18 decimals and an immutable `cap()` of `70_000_000e18`. Include it in the treasury asset allowlist.
- Canonical Ethereum L1 USDC at `0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48` (6 decimals). If supplied, the legacy `USDC_TOKEN` entry must match.
- All other treasury assets and per-payout limits
- A deployer LLM balance covering the sum of all `GENESIS_CITIZEN_*_ACTIVE_STAKE` values
- At least seven eligible genesis citizens and the Senate seat assignments
- Seven to nine ranked Congress candidates. The first seven take office.
- `GENESIS_CONGRESS_CYCLE_END_TIMESTAMP`
- The genesis President and mandate hash
- The four office administrators. Each must differ from the deployer.

Do not commit secrets or real genesis personal metadata to the repository.

## Production LLM deployment

Deploy [Liberland Merit](../contracts/tokens/LiberlandMerit.sol) with the
[token deployment script](../scripts/DeployMerit.s.sol). The token uses 18 decimals. Its constructor mints
the entire supply once, up to 70 million LLM. Use the recipient and amount in the approved genesis allocation.
Any unused capacity is permanently lost. The token has no owner, minter, proxy or pause function.

Before running that script, supply `LLM_GENESIS_RECIPIENT`, `LLM_GENESIS_SUPPLY` in base units, and
`LLM_GENESIS_MANIFEST_HASH` for the reviewed allocation record. It rejects other chains and invalid inputs before
broadcast. The output `deployments/ethereum-mainnet-merit.json` records constructor arguments and runtime hash;
simulation output alone is not evidence of a successful deployment. Verify the broadcast receipt and exact runtime,
then use that token address as `LLM_TOKEN` for protocol genesis. If the recipient and deployer differ, transfer enough LLM to the deployer to cover all genesis stakes.

The `JUSTICE_ENABLED=true` profile wires the membership registry and its authorized writer at genesis. Use the
Justice genesis option above when preparing that profile. See [Production assets](Production-Assets.md) and
[Justice procedures](phase-a/JUSTICE.md).

During genesis, the script temporarily approves `LLMStakingVault`, pulls each citizen's configured stake from the deployer, credits the matching person ID, and clears the approval. Deployment reverts if the token transfer is short or aggregate backing would be insufficient.

The deployment also verifies `decimals() == 18`, `cap() == 70_000_000e18`, and `totalSupply() <= cap()` on the
external LLM token. Verify separately that the deployed code cannot change or bypass the cap. `TreasuryVault` receives only pre-existing LLM through
`receiveTokenDeposit`; it has no mint function or arbitrary token-call path.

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

The script writes the address manifest to `deployments/ethereum-mainnet.json`. Treat `deployments/` and `broadcast/` as environment-specific generated output.

The command above completes **preparation only**. Confirm its receipts and review the partial manifest, then set
`GENESIS_KERNEL` to that manifest's exact `constitutionKernel`. Keep the same operator and genesis rank inputs.
Simulate the second stage against that prepared chain, review it, and then broadcast:

```bash
forge script scripts/Deploy.s.sol:Deploy \
  --sig 'completeGenesis(address)' "$GENESIS_KERNEL" \
  --rpc-url "$MAINNET_RPC_URL" -vvvv

forge script scripts/Deploy.s.sol:Deploy \
  --sig 'completeGenesis(address)' "$GENESIS_KERNEL" \
  --rpc-url "$MAINNET_RPC_URL" --broadcast --slow --gas-estimate-multiplier 200 -vvvv
```

Completion writes `ethereum-mainnet-activation.json` and, if the matching preparation manifest is present, updates
its Congress fields and `genesisComplete`. Scripts also write files during simulation: **neither file proves a
broadcast occurred**. Before enabling clients, independently verify confirmed receipts, exact module pointers,
seven occupied seats, the continuity snapshot, setup sealing and all bootstrap-authority addresses equal to zero.
Archive both stages' transaction bundles. For a partially broadcast stage use its reviewed Foundry `--resume`
bundle; do not blindly rerun the non-idempotent preparation or reseed an existing continuity cycle.

Use the shown gas-estimate margin and sequential broadcast. Source mutations reserve gas for the electorate
callback. A same-block simulation can underestimate checkpoint allocation when transactions land in separate
blocks. Check each prepared transaction against the target chain's gas cap.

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

The initial lending configuration is fixed at 1 LLM = 2 USDC, 30% maximum LTV, 40% liquidation threshold, 15%
liquidation bonus, 15% reserve factor, 1,000,000 USDC aggregate borrow cap, 100,000 USDC debt cap per person, 5%
base APR, 13% APR at the 80% utilization kink, and 113% APR at full utilization. These are launch parameters, not
immutable constitutional rules: the oracle, risk, and interest policies are governed replaceable modules. The pool
contract and custody state still require an explicit migration plan if the pool app itself is ever replaced.

APR is nominal and compounded per second, not an effective annual yield. The interest policy's combined maximum
nominal rate must be at most 200%; the pool also rejects an incompatible RAY scale or out-of-range rate from a
replacement policy. These are numerical safety bounds, not permission to skip economic review or a guarantee of
perpetual loan-book liveness. The two-day migration and 30-day welfare settings are unchanged; their constructors
reject zero or values above `uint32.max` seconds. Timelock delays and its default execution window have the same
nonzero numerical ceiling. Referendum and action timestamps must remain representable in `uint64`.

Debt uses one RAY-scaled global borrow index, and the effective rate/reserve inputs are checkpointed by elapsed
interval. The risk policy rejects a threshold/bonus pair whose full-threshold liquidation could exceed all quoted
collateral. A borrower's citizenship retained-stake floor is fixed when the lien begins and cleared only when the
loan is explicitly closed after full debt repayment or bad-debt absorption, even if collateral/liquidation already
reduced the lien to zero.
When total scaled debt reaches zero, a pool checkpoint may reset the borrow index to RAY, emitting
`EmptyBookIndexReset`; cash, shares and reserves are unchanged, and outstanding debt cannot be reset this way.

The land deployment includes `LandRegistry`, `LandPartyPolicy`, and `LandRegistryApp`. Production title parties are
stable identity/company/office IDs, while current signers are resolved at execution time. Use a reviewed EIP-1271
multisig as the Land Registry Office administrator where operationally appropriate. Publish the cadastral schema and
canonical hashing rules before importing records, preserve predecessor lineage, and independently reconcile every
parcel, active title, dispute, and encumbrance. Transaction fees, insurance/compensation, and judicial settlement are
not launch placeholders; add them only as reviewed modules once their law is defined. See `docs/Land-Cadastre.md`.

## Module replacement release procedure

Before proposing a replacement address, archive its deployed bytecode and compiler metadata, confirm it is not an independently upgradeable proxy or generic delegatecall executor, review every immutable dependency, and rehearse the migration on a fork with copied production state. A replacement app must preserve the interfaces needed during the transition or be deployed as part of an explicitly reviewed breaking migration. For a state-bearing module, prove how every required record and asset reaches the replacement before activating its canonical pointer; the kernel deliberately cannot infer or perform this migration.

List every kernel pointer that must move. Many workflows have both an app pointer and registry-authority pointers.
For related eligible pointers, use one `ModuleBundleUpdate` with the exact incumbent addresses and replacement
runtime hashes. This is the atomic path for a coordinated land/company cutover after reconciling titles, company
title counts and all dependent records. Separate queued actions passed to `ActionTimelock.executeActions` remain
independently executable. Check the applicable governance delays and cancellation status before executing either
path. Rehearse a rollback with records as well as addresses.

Treat `ReferendumApp` replacement as a special release: it is the only current referendum-creation path. A defective approved replacement cannot be repaired without an already functioning governance origin or a new trust root. Its full create, vote, finalize, enact, veto-integration, and module-routing lifecycle must pass on a production-state fork before the address is proposed.

Optional Senate/review probes have a 100,000-gas budget and require exact canonical ABI responses. A genuine
over-budget/reverting/malformed hook is ignored; deliberate caller underfunding reverts rather than bypassing a
valid record. Replacement bytecode must fit that interface and budget.

The incumbent Senate cannot cancel or hold open the active referendum proposing its exact `SENATE_APP` replacement,
cannot cancel the resulting queued action, and its pending-cancellation hook is skipped only for that action. The
constitutional-review pause hook is likewise skipped only for the exact `CONSTITUTIONAL_REVIEW` replacement. These
liveness exceptions do not bypass the referendum vote, delay, pinned-target, or execution-window checks; release
review remains mandatory.

These are not complete recovery guarantees: the review module may block the Senate replacement while Senate
blocks the review replacement, and broken referendum/policy/electorate dependencies can stop new replacement
votes. The design provides no additional permanent ballot system. An action
batch is atomic when submitted, but individually queued members remain independently executable. Review every
intermediate state, not only the intended batch. See [Upgrade and Liveness](Upgrade-And-Liveness.md) for supported
custody handoff, retired-loan settlement and the limits of arbitrary state migration.

Before launch, obtain an independent security review, confirm the genesis inputs through a separate
channel and rehearse on a mainnet fork. Archive the compiler settings, deployment transactions, manifest
and verification results. Follow the [release checklist](Release-Readiness.md).
