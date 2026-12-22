# Gas, interfaces and storage

Use the [pinned build inputs](Build.md) for fresh genesis. Run the measurements again if the compiler,
settings or sources change.

## Execution costs

These figures come from successful call frames in Forge traces. They exclude the transaction base
cost, calldata charges and refunds. Account access costs vary with earlier calls in the transaction.
For land and company approvals, the clerk and administrator submit separate transactions.

| Call | Gas |
| --- | ---: |
| First referendum vote | 225,419 |
| Borrow USDC | 347,517 |
| Partial liquidation | 260,358 |
| Appoint the Prime Minister | 359,724 |
| Remove the Finance Minister | 269,668 |
| Title transfer with both parties' signatures | 225,453 |
| Register a title | 524,344 |
| Clerk approval for registering that title | 176,231 |
| Approve incorporation | 220,723 |
| Clerk approval for that incorporation | 167,732 |
| Record a private notice commitment | 45,737 |
| Execute a temporary restriction | 511,033 |
| Recover a wallet | 447,464 |

```bash
forge test --match-test 'TitleTransferRequires|CongressAppointsPrimeMinister_Majority|UnderwaterPartialLiquidation|VoteAndFinalize_Succeeds|BorrowUsesOnlyStake|DisciplineRequiresBoth|DismissFinanceMinister_Deactivates|RecoveryNeedsDestination|CompanyWithLandCanReplace' --fuzz-seed 0x090 -vvvv
```

## Capacity and gas limits

All optimized runtimes fit the 24,576-byte limit. The largest is `CongressCandidateRegistry`
at 23,818 bytes with 758 bytes free. The Senate app uses 21,075, the land registry 20,940, the
land app 19,612 and the company app 9,432. Check these numbers with `forge build --sizes` on
every release. Runtime size and transaction gas are separate limits.

Congress can process up to 32 entries in each counting step. Smaller batches reduce that step's cost.
They cannot reduce the cost of activating the seats. Measure both operations with
[the cold-state scenarios](../test/security/CongressFinalization.t.sol). Checking a ballot for
duplicate candidates compares each allocation with all earlier entries, so long ballots cost more
per entry than short ones.

The staking vault, lien registry, lending pool, treasury vault, ministry treasury, compensation
escrow, public veto and decision app use OpenZeppelin's
[transient reentrancy guard](https://docs.openzeppelin.com/contracts/5.x/api/utils#ReentrancyGuardTransient).
Each guard locks its own protected calls and clears the lock on return. The chain must support
[EIP-1153](https://eips.ethereum.org/EIPS/eip-1153).

## Integration and storage

Deploy compatible apps, policies and registries together. These reads return the fields needed by
their callers without copying entire records.

| Read | Consumer |
| --- | --- |
| `CongressElectionPolicy.ballotLimitsAt(address,uint48)` | CongressElectionApp |
| `ReferendumRegistry.getVotingContext(bytes32)` | ReferendumApp |
| `OfficeRegistry.getOfficeStatus(bytes32)` | OfficeExecutor, MinistryTreasury, LandRegistryApp and CompanyRegistryApp |
| `BudgetEnvelopeRegistry.getBudgetTerms(bytes32)` | PayoutQueue and TreasuryVault |
| `TreasurySpendingPolicy.quotePayout(bytes32,uint8,uint8,address,uint256)` | OfficeExecutor |
| `LandRegistry.getTransferContext(bytes32)` | LandRegistryApp |

Use the [matching ABIs](../frontend-export/README.md) to encode records. Justice admission
signatures cover the full Interior Minister record. Collect fresh signatures when the verifying
contract changes.

A module update changes addresses. It cannot convert existing data. For an existing installation,
compare both compiler storage layouts, including nested structs. Reconcile these records before
switching authority.

| Area | Records to preserve |
| --- | --- |
| Identity and electorate | Active wallet links, revision counters, eligibility checkpoints, welfare deadlines and the electorate each open vote uses |
| Elections and referenda | Candidate rankings, heap positions, selection progress, ballot receipts and tallies. Finish open votes on their original contracts where possible. |
| Cabinet and Presidency | Congress cycle, Prime Minister mandate and support, minister appointments and Vice President seniority |
| Senate | Seat occupancy history, departures and votes tied to the deadline |
| Land and companies | Parcel and company revisions, title counts, transfer nonces, dispute status and approvals tied to the app and record version |
| Justice | Notice timestamps, consumed decisions, restrictions and compensation balances |
| Treasury and lending | Budgets, queued payments, paid request IDs, reserves, deposit shares, loan balances and liens |

Follow the [upgrade procedure](Upgrade-And-Liveness.md) and [release checks](Release-Verification.md).
