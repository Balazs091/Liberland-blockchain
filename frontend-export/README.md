# Frontend Export

Use the ABIs and configuration examples here to connect a frontend. Confirm the deployed revision and use the
matching ABIs. The [deployment record](../docs/Sepolia-Demo-Deployment.md) identifies the historical Sepolia build.

## Contents

| File | Purpose |
| --- | --- |
| [Demo example](sepolia-demo.example.json) | Addresses and seeded identifiers |
| [Mainnet example](ethereum-mainnet.example.json) | Production addresses and imported Congress cycle |
| [Frontend guide](FRONTEND-HOWTO.md) | Call sequences by role and screen |
| [Integration checklist](INTEGRATION-CHECKLIST.md) | Configuration, consent, voting, counting, custody and signing checks |
| [ABIs](abis/) | Generated from the selected source. CI checks the whole directory. |
| [Example config](example-config.ts) | React, `viem` and `wagmi` setup |

## Deployment profiles

| Profile | Chain ID | Frontend boundary |
| --- | ---: | --- |
| [Production](../docs/Ethereum-Mainnet-Deployment.md) | `1` | Two-stage genesis with separately deployed fixed-supply Liberland Merit and canonical Ethereum USDC |
| [Original demo](../docs/Sepolia-Demo-Deployment.md) | `11155111` | Full demo with public-mint `LLMToken` and mock USDC |
| [Governed staging](../docs/Sepolia-Governed-Deployment.md) | `11155111` | Full synthetic governance with fixed-supply `LiberlandMerit`, mock USDC and a replaceable restriction controller |
| [Isolated foundation](../docs/Sepolia-Foundation-Deployment.md) | `11155111` | Fixed-supply token and synthetic restrictions only |

Use the confirmed manifest for the selected profile. Reject a configuration whose `chainId` differs from the
connected wallet chain. Sepolia transactions can be checked on [Etherscan](https://sepolia.etherscan.io).
The full Sepolia profiles share an address for `identityApp` and `demoCitizenGateway`. The original
demo uses `IDENTITY_ADMIN` as registrar. Governed staging assigns the role to tester 1. Neither
synthetic restriction controller implements Justice procedures.

## Integration rules

- Use the confirmed deployment manifest. Files under `broadcast/` are raw transaction output.
  Examples contain no usable addresses. A simulation may also write a manifest.
- For Justice, verify the current `justiceApp` and `justiceIdentityWriter`. Use the
  [operator instructions](../docs/phase-a/JUSTICE.md#operator-handoff) for decisions.
  The legacy profile uses `IdentityApp`. Keep public minting on the original demo only.
- LLM has 18 decimals and a cap of 70 million. Convert amounts to base units for calls. The demo
  starts 30 days of welfare after an unstake. Display the actual amount released and the next date.
- Congress cycles end at 17:00 UTC. Production uses 90 days and the demo uses 72 hours.
  Preview the next window on-chain. Counting may need several calls to `finalizeElection`.
  Once the latest cycle finalizes, anyone may call `createNextElectionCycle()` when the electorate is ready.
- For [country representatives](FRONTEND-HOWTO.md#country-representatives), each eligible person has
  one vote per country per round. Voting requires at least 5,000 actively staked LLM. A sole eligible
  nominee wins at nomination close. Check that the selected deployment includes this module.
- For Congress and referenda, use the policy and completed-block snapshot stored with the process.
  Creation requires a current electorate and `snapshotAtCurrentEpoch`. After a deferred callback or
  rebuild, wait for the next block. A repeal petition needs two supporters. One eligible voter
  with 10,000 LLM of voting power can meet the turnout threshold in the subsequent vote.
- Check [user journeys](../docs/User-Journeys.md) for role permissions. The active wallet controls
  person-bound mandates. Keep the original application address for Congress ballot targets.
  Show `recallUnrepresentedSeat(seatIndex)` only when the seated person has no active wallet.
- Finance handles office payouts. Show budget validity, the original proposal and the second officer's
  approval. Public repeal cannot revoke a budget. For Senate suspensions show the published reason
  hash and deadline. Treasury pays contribution rewards from existing LLM.
- Follow the [integration checklist](INTEGRATION-CHECKLIST.md) for upgrade thresholds, exact
  self-replacement exceptions, hook gas limits and atomic module bundles. Read the
  [upgrade rules](../docs/Upgrade-And-Liveness.md) before enabling any migration.

## Suggested first screens

- protocol status
  - `ConstitutionKernel`
  - `GovernanceRouter`
  - `ActionTimelock`
- identity and stake reads
  - `IdentityRegistry`
  - `StakeRegistry`
  - `LLMStakingVault`
  - `ElectorateRegistry`
  - `CitizenEligibilityPolicy`
  - `VotingPowerPolicy`
- Justice admission and wallet changes
  - `JusticeApp`
  - `JusticeIdentityWriter`
  - `JusticeDecisions`
  - `MembershipRegistry`
- original demo onboarding and staking
  - `DemoCitizenGateway`
  - `LLMToken`
- referendum reads
  - `ReferendumApp`
  - `ReferendumRegistry`
  - `ReferendumPolicy`
  - `LegislationRegistry`
  - `ModuleUpgradePlanRegistry` and `ReferendumProposalValidator` where installed. Verify their manifest bindings
- country representative elections
  - `CountryRepresentativeElections`
- Congress reads
  - `CongressElectionApp`
  - `CongressCandidateRegistry`
  - `CongressElectionPolicy`
  - `CongressRankingStore` (resolve the immutable address with `rankingStore()`)
  - use `currentCongressMembers()` for the active member list
- Senate and veto reads
  - `SenateApp`
  - `SenateSeatRegistry`
  - `SenatePowersPolicy`
  - `PresidentRegistry`
  - `PublicVetoApp`
  - use `currentPublicVetoSupportCount(measureId)` for pending support. Stale ineligible receipts are excluded
- executive and treasury reads
  - `OfficeRegistry`
  - `BudgetEnvelopeRegistry`
  - `DecisionApp`
  - `OfficeExecutor`
  - `PayoutQueue`
  - `TreasuryVault`
  - call `syncPayoutState(requestId)` on the original queue after execution, cancellation or expiry. Do not infer queue
    state solely from the timelock. `BudgetEnvelopeRegistry.isRequestExecuted(requestId)` is the stable paid-ID
    marker across queue/vault replacements, while the original vault receipt remains synchronization evidence
- land and company reads
  - `LandPartyPolicy`
  - `LandRegistry`
  - `LandRegistryApp`
  - `CompanyRegistry`
  - `CompanyRegistryApp`
- lending reads
  - `USDCLendingPoolApp`
  - `StakeLienRegistry`
  - resolve the current pricing, interest and risk policies through the kernel. A zero `maxLtvBps()`
    disables draws at mainnet genesis. Keep repayment and withdrawal controls available
  - show the current lien and loan health separately from total stake. A borrower may use
    `pledgeStake(amount)` on the current pool to increase collateral without borrowing more USDC
  - use `repayFor(personId, amount)` when repayment must survive borrower-wallet revocation
  - use `currentDebtOf(personId)` for current debt. `totalBorrows()` and `borrowIndex()` are stored checkpoints
  - label rates as nominal APR compounded per second. `EmptyBookIndexReset` resets the debt unit only when
    no scaled debt remains. It neither forgives an outstanding loan nor changes cash, shares or reserves
  - do not expose a protocol-reserve claim action. Reserves are locked first-loss capital
  - expose `absorbBadDebt(personId)` for loss reconciliation. It rejects while the smallest
    repayment that reduces scaled debt remains liquidatable. Both current and retired pools count only
    pledged stake above the protected and retained floors
  - ministry positions are keyed by office and pool. Expose `poolSharesAt`/`withdrawFromPoolAt` for retired pools
  - show `loanBookOf(personId)` and route existing-loan operations to that originating pool. A replacement cannot
    originate another loan for the same person until explicit closure. Debt/LP shares are not migrated

## ABI guidance

- [ConstitutionKernel.json](abis/ConstitutionKernel.json)
- [GovernanceRouter.json](abis/GovernanceRouter.json)
- [ActionTimelock.json](abis/ActionTimelock.json)
- [JusticeApp.json](abis/JusticeApp.json)
- [JusticeIdentityWriter.json](abis/JusticeIdentityWriter.json)
- [CountryRepresentativeElections.json](abis/CountryRepresentativeElections.json)
- [ReferendumApp.json](abis/ReferendumApp.json)
- [CongressElectionApp.json](abis/CongressElectionApp.json)
- [SenateApp.json](abis/SenateApp.json)
- [PublicVetoApp.json](abis/PublicVetoApp.json)
- [PresidentRegistry.json](abis/PresidentRegistry.json)
- [DecisionApp.json](abis/DecisionApp.json)
- [OfficeExecutor.json](abis/OfficeExecutor.json)
- [LandRegistryApp.json](abis/LandRegistryApp.json)
- [LandPartyPolicy.json](abis/LandPartyPolicy.json)
- [CompanyRegistryApp.json](abis/CompanyRegistryApp.json)
- [USDCLendingPoolApp.json](abis/USDCLendingPoolApp.json)

Use registry and policy ABIs for detailed reads. Run the export script from the source revision in the deployment
manifest.

The full protocol manifests expose `DecisionApp`, `MinistryTreasury`, the lending pool, lien registry, lending
policies and `LandPartyPolicy`. The isolated foundation manifest covers its five test contracts only.
Validate every required address and `chainId` against the intended deployment. Do not silently omit current modules.

## Original demo flow

The original public-mint demo follows these steps. Governed staging uses fixed-supply LLM. Give testers an allocation
or transfer tokens to them instead of offering a mint action.

1. User connects a fresh wallet
2. User calls `registerSelf` on `DemoCitizenGateway`
3. Registrar calls `confirmCitizenship`
4. User calls `mint` on `LLMToken` with base-unit amounts (whole LLM * `1e18`, standard 18 decimals)
5. User approves `DemoCitizenGateway` to spend the same LLM amount in base units
6. User calls `stake` or the discrete `unstake` flow
7. The election screen reads the latest Congress cycle from `CongressCandidateRegistry.latestCycleId()`
8. Citizens may apply during nomination. Voting also requires eligibility/stake at that cycle's stored snapshot.
   Newly onboarded users cannot vote in an earlier-snapshotted seed cycle merely because they are eligible now
9. Continue bounded finalization until canonical Finalized status, then explicitly create the next cycle once ready
10. For the ballot UI, read `getBallotReceipt(cycleId, wallet)` and `getBallotAllocationAt(cycleId, wallet, index)`. Clear the displayed ballot when moving to another cycle
11. After candidate wallet migration, retain the original application address as the stable ballot target and treat
    a still-linked current active wallet as an alias of that candidate
12. The existing governance screens read the updated citizen status, voting power, and candidate eligibility from the main registries and policies

## Refreshing the handoff package

Regenerate ABIs after contract changes. Copy a manifest only after confirming the selected deployment's receipts
and runtime code. To package the original demo on Linux or macOS, run these commands.

```bash
cp deployments/sepolia-demo.json frontend-export/sepolia-demo.json
bash scripts/export-frontend-abis.sh
```

Use these commands in Windows PowerShell.

```powershell
Copy-Item deployments/sepolia-demo.json frontend-export/sepolia-demo.json
& scripts/export-frontend-abis.ps1
```

For that profile, validate that the manifest has `identityApp == demoCitizenGateway`, reject zero/unexpected addresses,
and smoke-test the write flows before handing the package to another team.

For distribution outside Git, archive only the verified public files.

```bash
zip -r frontend-export.zip frontend-export
```
