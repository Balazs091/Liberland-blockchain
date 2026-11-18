# Sepolia Demo Deployment

Use `scripts/DeployDemo.s.sol` when you want a Sepolia deployment with seeded read-state plus live demo onboarding and merit staking.

The script is guarded to Sepolia chain ID `11155111` and reads its governance constants from `scripts/parameters/SepoliaDemoParameters.sol`.

The current [governance rules](Governance.md) cover identity consent and recovery,
public repeal, and Congress counting. Election finalization may now require repeated bounded transactions; an
intermediate successful transaction is not a finalized election. Use the regenerated frontend ABIs for a fresh
deployment. Earlier deployed demo addresses do not acquire these changes automatically.

## Recorded public deployment

Deployed on **8 September 2026**, Sepolia chain ID **11155111**, from source commit
`33f501417b7fd5cbba1f43f044d9f8348acd1c7c`, compiled with **Solidity 0.8.36**. All **92 transactions succeeded**, creating **51 contracts**
(including the candidate registry's child ranking store), in blocks **11661434–11661650**.
Transaction fees totaled **0.113412787493617145 Sepolia ETH**. This is a testnet demonstration with mock tokens
and seeded records, not a production deployment or mainnet authorization.

The current source is pinned to **Solidity 0.8.38** and also contains contract-level changes to configuration bounds,
governance validation, payout reconciliation and lending arithmetic. These local changes have **not** been deployed
to the addresses below. Reproducing the recorded deployment requires its source revision and 0.8.36 compiler, not
the current checkout. [Toolchain Upgrade](Toolchain-Upgrade.md) records the current compiler/dependency update;
[Compiler Upgrade](Compiler-Upgrade.md) retains the earlier compiler-only comparison;
[Release Readiness](Release-Readiness.md) describes the current candidate.

The September deployment checks recorded identical `deployments/sepolia-demo.json` and
`frontend-export/sepolia-demo.json` manifests containing that deployment's complete address/seed configuration.
Retain those checks as deployment provenance, not proof of current-source deployment. No fresh chain or explorer
verification is claimed by this source review; confirm live state again before handing a client to users.

| Contract | Current Sepolia address and source |
| --- | --- |
| ConstitutionKernel | [0xb23e1b6186cCF3E270bcab888467834Ba1e51818](https://sepolia.etherscan.io/address/0xb23e1b6186cCF3E270bcab888467834Ba1e51818#code) |
| ActionTimelock | [0x412A0d1a0b54324ce53f74d694E513b166e01E32](https://sepolia.etherscan.io/address/0x412A0d1a0b54324ce53f74d694E513b166e01E32#code) |
| GovernanceRouter | [0x0b0837206d59283f4e4dA5Cd9392d66249a5F6EE](https://sepolia.etherscan.io/address/0x0b0837206d59283f4e4dA5Cd9392d66249a5F6EE#code) |
| OfficeRegistry | [0xa9a34da20AE49a1BCBaFdda4D850C619Ec2af811](https://sepolia.etherscan.io/address/0xa9a34da20AE49a1BCBaFdda4D850C619Ec2af811#code) |
| DemoCitizenGateway / IdentityApp | [0xF79741031fEcf4b19143012347f3c03ff2457bDf](https://sepolia.etherscan.io/address/0xF79741031fEcf4b19143012347f3c03ff2457bDf#code) |
| CivicAppealReview | [0x3a0beB2Bb9B2a0AC30fE0Cac1f666298d45FBDB9](https://sepolia.etherscan.io/address/0x3a0beB2Bb9B2a0AC30fE0Cac1f666298d45FBDB9#code) |
| TreasuryVault | [0x25b155d0944b77B75261fe5Bdd781a888778aC56](https://sepolia.etherscan.io/address/0x25b155d0944b77B75261fe5Bdd781a888778aC56#code) |
| LLMToken (public-mint demo token) | [0xd85512FEa2a3fC98d67D5a7A6c31f54b88611Ca3](https://sepolia.etherscan.io/address/0xd85512FEa2a3fC98d67D5a7A6c31f54b88611Ca3#code) |

At deployment, reads confirmed all 50 top-level manifest contract addresses, 63 kernel pointers, three configured
router origins, all office appointments, the Finance clerk, stake backing, treasury prefunding, election timestamps
and electorate readiness. Kernel, router and office-executor bootstrap authorities are zero; the temporary
`DemoSetupAuthority` is no longer an authorized kernel module. The gateway/identity address equality and the
civic committee's IdentityApp binding were checked on-chain.

The deployment-time checks recorded Etherscan source matching the deployed revision for all 51 contracts:
**48 Exact Match and 3 Similar Match**. These historical records do not certify the current source.
The three addresses recorded as Similar Match were:

| Contract | Similar Match address |
| --- | --- |
| MockUSDC | [0xD6D6299565fC6ad520e543A525b2274CFbdEa1F3](https://sepolia.etherscan.io/address/0xD6D6299565fC6ad520e543A525b2274CFbdEa1F3#code) |
| OfficePermissionPolicy | [0x2e34197fce34b2aa6fcb0b2a9fcfa46c291e0a31](https://sepolia.etherscan.io/address/0x2e34197fce34b2aa6fcb0b2a9fcfa46c291e0a31#code) |
| LendingRiskParameterPolicy | [0x67ae34a03620221f6c5dbb04da05f456775aea37](https://sepolia.etherscan.io/address/0x67ae34a03620221f6c5dbb04da05f456775aea37#code) |

Direct submissions returned Already Verified but retained those three Similar Match records. Etherscan documents
an [approval process for Similar Match reverification](https://info.etherscan.com/update-on-similar-match-contract-verification/).
This remains an explorer-verification action; do not describe all 51 as Exact Match. Separately, all creation
bytecodes and constructor data were checked against confirmed transactions, and all deployed runtimes matched
the deployed revision's 0.8.36 build outside compiler-designated immutable slots. Similar Match does not certify constructor values;
the handoff records their actual transaction bytes rather than borrowing them from another deployment.

The deployed reviewer order, checked through all five `reviewerAt(i)` reads, is:

| Index | Reviewer |
| --- | --- |
| 0 | `0x3Eb08E01848c92C928C59e11f3a58Ac1f506EEC6` |
| 1 | `0x36d56588B9387D46B87fFa45077497d1c7E66d13` |
| 2 | `0x725151460Dd50c333A20D837a8aD9E58Cce19D65` |
| 3 | `0xD5466f1ECC07f7e06d61eaea25c740AB5f7C3060` |
| 4 | `0xd8A2082530f892Ef2b3597d2ED505b658a181705` |

At the recorded deployment, Finance, Identity and Land administration shared deployer address
`0x6319d5531045fdA2E91fe43f363eE80b8BCD7DDc`. Company Registry administration and the Finance clerk used
`0x1d421beC4bD2BC2F9875928b1f3480b74C1039F5`. The configured Finance officer addresses were distinct.
These are configuration facts, not attestations of independent human control or reviewer signing readiness.
Live-wallet frontend journeys have not been certified by these deployment checks.

## Civic review and officer readiness

Set `CIVIC_REVIEWER_0` through `CIVIC_REVIEWER_4` before running this script. Both networks require five nonzero,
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

## What it seeds

- 4 demo citizens with active wallet links and stake
- 2 enacted laws
- 1 active referendum with votes already recorded
- 1 finalized defeated referendum
- 1 active Congress election cycle with 4 seeded candidates and starter cycle ballots
- 2 occupied Senate seats
- 1 public veto support record
- 4 offices seeded at genesis:
  - `Ministry of Finance`
  - `Identity Office`
  - `Land Registry Office`
  - `Company Registry Office`
- 1 finance clerk
- 1 active Ministry of Finance operations budget envelope
- deployed land and company registries plus their office-authorized app workflows
- deployed `DecisionApp` for Congress and ministry ERC20 decisions, clerk decisions, LLM transfer-and-stake decisions, and Congress-approved creation of new offices and ministries

> **Adding offices after genesis.** The four offices above are seeded at bootstrap, but the office set is not frozen. Congress can create additional offices through `DecisionApp.createCongressRegisterOfficeDecision(...)`. The decision records the preparing majority threshold and Congress cycle; current-member support must still meet that threshold at execution. No redeploy or bootstrap re-enable is needed. Vacancies can make an old decision's recorded threshold unreachable; a fresh decision needs fresh support.

- 1 `LLM` demo merit token with public `mint(address,uint256)`, standard `decimals() == 18`, and the same
  `70_000_000e18` hard cap as production (amounts are base units: 1 whole LLM = `1e18`)
- 1 `DemoCitizenGateway` for:
  - self-registration from the frontend
  - registrar-confirmed citizenship
  - the standard Identity Office lifecycle inherited from `IdentityApp`, including wallet migration and renunciation
  - staking demo merits
  - executing the same discrete unstake and welfare flow as production

## Important property

The seeding path uses an explicit demo-only authority contract during bootstrap, then installs the final module
wiring before bootstrap is disabled. `DemoCitizenGateway` remains the intentional standing identity authority and
inherits `IdentityApp`, so `identityApp` and `demoCitizenGateway` in the output manifest are the same address.
Seeded active stake is fully backed by LLM held in `LLMStakingVault`.

That means the final demo deployment does not keep a hidden mutable demo admin path through the kernel module registry.
It does intentionally keep the documented public demo registration and minting surfaces; neither is deployed by the
production script.

## Deployment rehearsal

`DeployDemo.s.sol` is transaction-heavy. Rehearse it locally with the Sepolia chain ID before relying on a rate-limited public RPC. The script always sends one treasury prefund transaction that mints demo USDC covering the seeded finance budget; `TREASURY_PREFUND_USDC` and `TREASURY_PREFUND_LLM` can add optional prefunding.

Configure the required `COMPANY_REGISTRY_ADMIN` and all five `CIVIC_REVIEWER_*` public addresses first, using
independent test signers for an interactive rehearsal. To re-check the count after changing the deploy script:

```bash
anvil --silent --chain-id 11155111

PRIVATE_KEY=0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80 \
forge script scripts/DeployDemo.s.sol:DeployDemo \
  --rpc-url http://127.0.0.1:8545 \
  --broadcast --slow --gas-estimate-multiplier 200 \
  -q

jq '.transactions | length' broadcast/DeployDemo.s.sol/11155111/run-latest.json
```

## Fast demo timing

The demo deployment is intentionally faster than the production configuration:

- unstake/welfare period: 30 days (same as production)
- Congress nomination window: 24 hours
- Congress voting window: 48 hours
- total Congress election cycle: 72 hours
- Congress voting start may be scheduled up to 72 hours ahead

The current source rejects zero or above-`uint32.max` migration/welfare durations and timelock delays/execution
windows. Those numerical checks do not alter the listed launch settings. Senate suspension deadlines remain
capped to the queued action's expiry, including when a replacement policy returns an extreme duration.

The seeded election and every recurring demo election end at exactly `17:00 UTC`. The seed calculation leaves between 24 and 48 hours of active voting time, depending on the deployment hour. Late next-cycle creation advances to the next `17:00 UTC` boundary, so future cycles cannot drift to the transaction time.

The election contracts enforce one unfinalized cycle at a time. Finalization advances only the ended cycle;
after it reaches canonical Finalized status, anyone explicitly calls `createNextElectionCycle()` when the current
policy and certified electorate permit. A failed next-cycle creation cannot undo the completed result.

The EVM cannot call itself at a timestamp, so counting and next-cycle creation require public transactions. If
creation is on the prior boundary, the next cycle uses that `votingEnd` as its anchor. A later creation advances
to the next occurrence of the same UTC time-of-day. Always preview immediately before creation:

- `nominationStart = previousCycle.votingEnd`, or the next matching UTC daily boundary after late next-cycle creation
- `votingStart = nominationStart + minimumNominationDuration()`
- `votingEnd = nominationStart + cycleDuration()`

For the demo policy, this means a cycle ending at 17:00 UTC is followed by a cycle ending 72 hours later, also at 17:00 UTC.

## Office configuration and optional environment variables

`COMPANY_REGISTRY_ADMIN` is required. Sepolia office-admin addresses may be shared, including the deployer;
roles and appointment changes remain scoped to each office. The Finance clerk must differ from the Finance admin,
and all five civic reviewers must still be distinct from each other, the deployer and every office admin. Shared
admins concentrate control and do not bypass two-officer approvals. The following other values remain optional in addition to `SEPOLIA_RPC_URL`,
`PRIVATE_KEY`, and `ETHERSCAN_API_KEY`:

- `FINANCE_ADMIN`
- `IDENTITY_ADMIN`
- `LAND_ADMIN`
- `FINANCE_CLERK`
- `TREASURY_PREFUND_USDC`
- `TREASURY_PREFUND_LLM`

If you do not set them:

- the deployer becomes the finance admin
- `0x...0B0b` becomes the identity office admin
- `0x...cafE` becomes the land registry office admin
- the company registry admin is the explicitly supplied nonzero address
- `0x...D00d` becomes the finance clerk
- the treasury is prefunded with exactly the seeded demo budget amount of mock USDC and no extra LLM

## Live onboarding demo note

`DemoCitizenGateway` uses `IDENTITY_ADMIN` as the registrar wallet.

If you want to show live onboarding in the frontend, set `IDENTITY_ADMIN` to a wallet you actually control in MetaMask. That wallet will be able to confirm or reject citizenship after users self-register.

The live flow is:

1. User connects wallet and calls `registerSelf(...)`
2. Registrar wallet calls `confirmCitizenship(wallet, approved, adult)`
3. User mints demo `LLM`
4. User approves `DemoCitizenGateway`
5. User stakes or executes a discrete unstake through `DemoCitizenGateway`
6. Existing eligibility-based systems then read the updated identity and stake state

The same deployed gateway also exposes the standard `IdentityApp` office functions. Frontends should use the
`demoCitizenGateway` ABI/address as the write entrypoint and treat the equal `identityApp` field as an explicit
manifest invariant, not as a second authority.

Frontend note: demo `LLM` uses 18 decimals. Convert user-entered whole LLM to base units before mint, approve, or stake calls.

## Congress election demo note

The demo deployment seeds Congress cycle `1` as an active voting cycle:

- nomination starts exactly 72 hours before the seeded 17:00 UTC endpoint
- voting starts exactly 48 hours before that endpoint
- deployment occurs during voting, with between 24 and 48 hours remaining
- voting ends at 17:00 UTC
- the seeded cycle has a 72 hour total window
- 4 seeded citizens are accepted candidates
- starter cycle ballots are recorded so the election page has immediate read-state

For election screens, use `CongressCandidateRegistry.latestCycleId()` as the main cycle pointer. `CongressElectionApp.currentCongressCycleId()` returns the active office term and remains `0` until an election is finalized.

After the seeded cycle ends, anyone advances `CongressElectionApp.finalizeElection(uint256)` with cycle `1` until
the registry reports Finalized. The overload `finalizeElection(uint256,uint256)` accepts a workload of 1..32;
the original selector defaults to 32. Read ranking-store progress, estimate gas and lower the workload if needed.
Next, preview the window and explicitly call `createNextElectionCycle()`; newly active Congress members are
automatically registered for the new cycle unless they withdraw during nomination. Late creation changes the
previewed anchor, so do not assume `cycle1.votingEnd` remains the next nomination start.

New live demo users cannot acquire voting weight in an already-snapshotted election merely by onboarding:

1. User self-registers through `DemoCitizenGateway`
2. Registrar confirms citizenship
3. User mints and stakes enough demo `LLM`
4. Wait for a new election whose completed-block snapshot includes the citizen and their active stake
5. User calls `CongressElectionApp.castBallot(cycleId, candidates, allocations)` during that election's voting window,
   while still in current good standing

`castBallot` stores a ballot only for the supplied cycle. A later call in that cycle replaces the entire ballot, and `clearBallot(cycleId)` removes it. Nothing carries into later cycles. Read `getBallotReceipt(cycleId, wallet)` and `getBallotAllocationAt(cycleId, wallet, index)`.

Candidate applications are person-bound within the cycle. If an accepted candidate migrates wallets, the original
application address remains the canonical registry record and durable ballot target, even if that address is later
reassigned. `getCandidate` resolves from either the canonical address or the person's current active address, and
the person cannot apply again. Withdrawal follows the caller's current active-person link. Ballots may use the
current active address while it still resolves to that person, but they are stored against the canonical candidate;
the contract rejects a ballot containing two references that resolve to the same candidate.

## How to add or change a demo-seeded election cycle

The seeded election is intentionally in demo bootstrap code, not the production election contracts.
`DemoSetupAuthority` replaces any caller-supplied referendum/election snapshot field with the actual setup
transaction's `block.number`. A later checkpoint written in that same block can still change the historical value
returned for the block, so seeded vote state is illustrative rather than a production snapshot guarantee.
Production never deploys `DemoSetupAuthority`; newly created live processes use the last completed block.
After the seeded setup, Sepolia live creation uses the same checks as production: the voting policy must pin the
current kernel electorate and `snapshotAtCurrentEpoch(lastCompletedBlock)` must certify current source-revision
synchronization. A bounded rebuild or missed-callback catch-up completes for creation only in the following block.
Historical `snapshotAt`/`wasEligibleAt` remain for already-pinned processes.

To change it:

1. Edit `_seedCongressElection(...)` in `scripts/DeployDemo.s.sol`
2. Adjust the cycle timestamps, candidates, and starter ballots; the default fast-demo shape is 24 hours nomination plus 48 hours voting
3. Keep `CONGRESS_CANDIDATE_REGISTRY_AUTHORITY` pointed at `DemoSetupAuthority` during `_seedDemoState`
4. Keep `_switchToFinalDemoWiring()` switching `CONGRESS_CANDIDATE_REGISTRY_AUTHORITY` back to `CongressElectionApp`
5. Run `forge fmt`, `forge build`, and `forge test -vvv`
6. Redeploy the demo and copy the new `deployments/sepolia-demo.json` into `frontend-export/sepolia-demo.json`

The production election contracts do not need to change to seed demo state. A new deployment is required because the seeded cycle is written during bootstrap before bootstrap authority is permanently disabled. Deployment JSON files are generated outputs and are intentionally ignored by Git; commit only examples or documentation, not stale live addresses.

## Land and company registry demo note

The demo script deploys and wires `LandRegistry`, `LandPartyPolicy`, `LandRegistryApp`, `CompanyRegistry`, and
`CompanyRegistryApp`, but it does not seed parcel or company records.

The Land Registry clerk may prepare parcel drafts; the office admin/registrar finalizes live parcel/title changes.
Titles reference a registered person, active company, or active office, and a transfer requires current seller and
buyer EIP-712 signatures plus registrar submission. Only a current authorized signer for a registered party may
file a dispute. The recorded historical deployment permits the registrar to accept or resolve alone. A fresh run
with the current source requires an approval from a distinct verified Land Office clerk, plus registrar finalization.
Incorporation submissions remain public through
`CompanyRegistryApp.submitIncorporation(...)`, with approval/rejection handled by the Company Registry Office. See
`docs/Land-Cadastre.md` before constructing demo land data or signatures.

## How to change recurring election cadence

The recurring cadence lives in `CongressElectionPolicy.cycleDuration()`. The demo deploy sets it to 72 hours; the production deploy script sets it to 90 days.

To change it after deployment:

1. Deploy a new `CongressElectionPolicy` with the desired `cycleDuration`
2. Keep the non-timing parameters equal to the current policy: candidate eligibility policy, voting power policy, seat count, runner-up count, max candidate count, and candidate bond requirement
3. Create a policy referendum using `ReferendumApp.createCitizenCongressElectionPolicyReferendum(...)` or `ReferendumApp.createCongressElectionPolicyReferendum(...)`
4. If the referendum passes, `ReferendumApp.finalizeReferendum(...)` queues a bounded `ModulePointerUpdate` for `CONGRESS_ELECTION_POLICY`
5. After the timelock delay and applicable negative-power checks, call `ActionTimelock.executeAction(actionId)`
6. Future election cycles read the new policy from the kernel module pointer

This path changes the election timing policy without giving referenda arbitrary calldata execution.

The treasury is always prefunded with enough mock USDC to execute the seeded demo budget. Set `TREASURY_PREFUND_USDC` (6-decimal base units) or `TREASURY_PREFUND_LLM` (18-decimal base units) for extra demo money. Example:

```bash
export TREASURY_PREFUND_USDC=5000000000
export TREASURY_PREFUND_LLM=1000000000000000000000
```

## Commands

Load your environment:

```bash
set -a
source .env
set +a
```

Dry run:

```bash
forge script scripts/DeployDemo.s.sol:DeployDemo \
  --rpc-url "$SEPOLIA_RPC_URL" \
  -vvvv
```

Broadcast and verify once, after reviewing the simulation:

```bash
forge script scripts/DeployDemo.s.sol:DeployDemo \
  --rpc-url "$SEPOLIA_RPC_URL" \
  --broadcast \
  --slow --gas-estimate-multiplier 200 \
  --verify \
  --etherscan-api-key "$ETHERSCAN_API_KEY" \
  -vvvv
```

Do not rerun this non-idempotent deployment merely to verify existing addresses. Use address-specific verification
or the reviewed existing broadcast bundle. For a partial broadcast, inspect confirmed receipts and the exact
Foundry `--resume` bundle before resuming; do not blindly deploy again. The gas-estimate margin and sequential
broadcast account for real separate-block checkpoint allocation, but each transaction still needs target-chain
gas-limit review. Simulation also writes a manifest, which is not evidence of a broadcast.

## Output

The script writes:

- `deployments/sepolia-demo.json`

Use that file for the frontend demo environment by copying it to `frontend-export/sepolia-demo.json`. Do not use `broadcast/` files as frontend config.

Useful fields inside it:

- `demoCitizenGateway`
- `identityApp`, which must equal `demoCitizenGateway` in this deployment
- `decisionApp`
- `llmToken`
- `congressCycleId`
- `congressNominationStart`
- `congressVotingStart`
- `congressVotingEnd`
- `landRegistry`
- `landPartyPolicy`
- `landRegistryApp`
- `companyRegistry`
- `companyRegistryApp`
- office IDs for finance, identity, land, and company registry
- the seeded finance budget ID
- the seeded office admin and finance clerk addresses
- the prefunded treasury amount, if any
- `stakingBackingSurplus`, the LLM vault balance above aggregate active stake (normally zero immediately after seeding)

After every contract change, regenerate the whole ABI directory from the same source revision. After every demo
redeployment, replace the ignored live manifest and smoke-test registration/confirmation, stake, candidacy,
wallet-migration continuity, ballot submission, public-veto counts, payout state synchronization, and lending reads.
The example JSON is a schema only and must never be presented as a live deployment.
