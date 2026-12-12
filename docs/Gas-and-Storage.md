# Gas, interfaces and storage

Use Solidity 0.9.0 with the [pinned build inputs](Build.md) for fresh genesis. This version changes
four storage layouts. A running system would need an explicit migration. Keep the existing governance
roles and install compatible registries and applications together.

## Design choices

| Area | Design and reason |
| --- | --- |
| Kernel, router and timelock | One pure function lists the seven supported action types. The router and timelock each enforce it. Origin, target, delay and execution checks remain separate. |
| Congress | A ballot reads snapshot voting power once. The ranking heap stores the candidate address, application time and total. It reads the person ID from the original application when needed. This saves one storage slot on every heap entry and reduces writes when entries move. The 32-item processing limit stays in force. |
| Referenda and public veto | A vote reads only the pinned policy and snapshot block. Receipts pack the vote option beside the timestamp. Public veto checks the effective timelock state without loading the complete action. |
| Senate, Cabinet and decisions | The Senate uses the occupancy nonce from the seat it just validated. Cabinet tallying checks the candidate once and ignores obsolete ballots before looking up voters. Decisions check the active wallet for the recorded person. |
| Identity, membership and justice | A single active wallet determines whether the count is zero or one. Both identity writers use the same record conversion. Justice reuses the signed digest for destination consent and verifies signatures directly from calldata. Civic review skips unset reviewer bits. The roster, consent requirements and appeal powers stay unchanged. |
| Electorate, Merit and staking | A checkpoint packs the welfare deadline with the epoch and eligibility flag. The vault authorization check is shared. The token cap, decimals, stake release schedule, voting threshold and historical voting rules stay unchanged. |
| Treasury and offices | Short office and budget reads avoid copying metadata. A policy quote returns permission, delay and the existing commitment hash in one call. Approval, routing and payment still check current authority and applicable commitments independently. |
| Lending and liens | Borrowing computes the available surplus once. Liquidation reuses the collateral amount it valued. Replacing a debt balance subtracts the old balance before adding the new one. Retired loans retain the existing lien limit and rounding rules. |
| Land and companies | Title transfers load the parcel ID, seller and current version hash together. The registry still checks the record when writing. Current office authority, both transfer signatures, two-official disputes and company title restrictions stay in place. |
| Country elections | The country bitmap lists where the Foreign Minister can enable elections. Every eligible citizen can vote in any enabled country. The 5,000 staked Merit threshold and one vote per person per country still apply. |
| Demo and production | Both compile against the same interfaces. Synthetic controllers and demo tokens remain isolated from production. The fresh production setup keeps the two-stage bootstrap and explicit choice of justice profile. |

Eight modules use OpenZeppelin's [transient reentrancy guard](https://docs.openzeppelin.com/contracts/5.x/api/utils#ReentrancyGuardTransient).
They are the staking vault, stake lien registry, lending pool, treasury vault, ministry treasury, justice
compensation escrow, public veto and decision app. They set a transaction-scoped lock and clear it on
successful return. The same entry points remain protected. This requires [EIP-1153](https://eips.ethereum.org/EIPS/eip-1153)
on the target chain. This optimization was available before Solidity 0.9.

## Measured execution gas

The 0.8.38 comparison includes country elections, which were absent from the published base revision.
Reproducing the figures requires that source snapshot. Both builds use Foundry 1.9.0, Osaka, the
standard pipeline, 200 optimizer runs and seed `0x090`.

The first five rows use gas counters inside the existing fixtures. The remaining rows use successful
application call frames in Forge traces. These figures exclude transaction base cost, calldata pricing and
settlement refunds. A production transaction may have different access patterns and inputs.

| Operation | 0.8.38 before | 0.9.0 revised | Saved |
| --- | ---: | ---: | ---: |
| Count 1,000 candidates, sum of 32 calls | 97,686,284 | 66,728,017 | 31.7% |
| Most expensive call in that count | 3,216,782 | 2,198,164 | 31.7% |
| Insert 32 candidates into a cold 960-entry heap | 3,907,370 | 2,903,152 | 25.7% |
| Finalize 32 ranked outcomes with 31 seat appointments, cold | 12,694,351 | 11,170,447 | 12.0% |
| Finalize nine maximum-size candidate records, cold | 3,145,016 | 2,727,895 | 13.3% |
| First referendum vote in the fixture | 286,927 | 225,419 | 21.4% |
| Transfer a land title with both signatures | 257,503 | 219,873 | 14.6% |
| Appoint the Prime Minister after majority support | 389,451 | 335,259 | 13.9% |
| Partial liquidation | 313,455 | 282,047 | 10.0% |
| Link an active wallet in the staking fixture | 254,308 | 230,186 | 9.5% |
| Replace a Congress ballot | 285,299 | 267,466 | 6.3% |
| Borrow USDC | 369,359 | 347,483 | 5.9% |
| Approve a payout | 220,735 | 209,572 | 5.1% |
| Cast the first Congress ballot in the fixture | 583,784 | 563,685 | 3.4% |

Some calls cost slightly more. Creating the measured election cycle rose from 266,421 to 266,608 gas,
creating a referendum from 480,218 to 480,325, and casting a Prime Minister vote from 218,407 to 218,481.
These increases are each below 0.1%. The cold activation scenario still needs over 11 million gas. Keep
the cold tests separate from the repeated-call fixture when estimating the cost of operating an election.

Reproduce the counts and selected traces on equivalent inputs with the following commands.

```bash
forge test --match-test 'OpenAdmissionFinalizes|CongressFinalization_Cold|ProductionNineMaximumMetadataCandidatesFinalizeWithinCap' --fuzz-seed 0x090 -vv
forge test --match-test 'CastBallot_Replaces|VoteAndFinalize_Succeeds|TitleTransferRequires|CongressAppointsPrimeMinister_Majority|UnderwaterPartialLiquidation|FinanceClerkCanRoute|Unstake_Releases' --fuzz-seed 0x090 -vvvv
```

## Compiler choice and size

Each row compiles the same revised contract sources. The runtime limit is 24,576 bytes per contract.
The total sums the 161 compiler outputs, including mocks, libraries and alternative profiles. It is a
comparison metric. No single deployment includes that whole set.

| Pipeline | Optimizer runs | Total bytes | Largest runtime | Bytes free |
| --- | ---: | ---: | --- | ---: |
| Standard | 1 | 523,258 | CongressCandidateRegistry, 23,417 | 1,159 |
| Standard | 100 | 525,750 | CongressCandidateRegistry, 23,598 | 978 |
| **Standard** | **200** | **528,831** | **CongressCandidateRegistry, 23,818** | **758** |
| Standard | 500 | 532,445 | CongressCandidateRegistry, 24,061 | 515 |
| Via IR | 1 | 479,040 | ReferendumApp, 24,346 | 230 |
| Via IR | 200 | 481,829 | ReferendumApp, 24,537 | 39 |

At 200 runs the total fell by 5,035 bytes from 533,866. The ranking store shrank by 1,029 bytes, the
lending app by 862, and the land app by 722. The six additional views add code to several registries and policies.
Reducing the optimizer to one run adds 401 bytes of space to the largest contract but increases the sampled
cost of borrowing by 6,535 gas and of the land transfer by 3,604. Keep the existing 200 runs for repeated use.
The via-IR build leaves too little room for routine changes. The experimental SSA backend is outside the
release profile.

## Integration and storage

The 0.9.0 build keeps the public functions in the 0.8.38 comparison source. The six new reads below require matching implementations.
The table uses ABI types, including `uint8` for the two enums in the payout quote.
`CongressElectionPolicy.maxCandidateCount()` is now pure. The public veto ABI includes the timelock's
`ActionNotFound(bytes32)` error so clients can decode the existing failure. Regenerate addresses, code
hashes, deployment manifests and signatures tied to a new verifying address.

| New read | Consumer |
| --- | --- |
| `CongressElectionPolicy.ballotLimitsAt(address,uint48)` | CongressElectionApp |
| `ReferendumRegistry.getVotingContext(bytes32)` | ReferendumApp |
| `OfficeRegistry.getOfficeStatus(bytes32)` | OfficeExecutor, MinistryTreasury, LandRegistryApp and CompanyRegistryApp |
| `BudgetEnvelopeRegistry.getBudgetTerms(bytes32)` | PayoutQueue and TreasuryVault |
| `TreasurySpendingPolicy.quotePayout(bytes32,uint8,uint8,address,uint256)` | OfficeExecutor |
| `LandRegistry.getTransferContext(bytes32)` | LandRegistryApp |

A comparison of compiler storage layouts, including nested struct members, found four changed contracts.

| Contract | Change | Existing-state implications |
| --- | --- | --- |
| IdentityRegistry | Removed the separate active-wallet counter mapping | Later mapping and array roots shift. Reconstruct wallet links and revisions from verified records. |
| ElectorateRegistry | Person checkpoint uses five slots instead of six | Rebuild and reconcile eligibility, historical snapshots and outstanding welfare deadlines. |
| CongressRankingStore | Heap and selection entries use two slots instead of three | The array stride changes. Finish active counts under the original registry or reconstruct from frozen inputs. |
| ReferendumRegistry | Private receipt uses two slots instead of three | A live process would need its original votes and tallies preserved. Keep unfinished votes on their original contracts. |

For the planned fresh genesis, initialize the compatible modules together. There is no automatic conversion
of persistent records, signatures, escrow balances or pending cases. Do not mix the revised apps with old
registries or policies. The existing public demo continues to use its original contracts.

## Capacity planning

`CongressCandidateRegistry` has 758 bytes of runtime space left under the standard build. Put display-only
aggregation in an indexer or a read-only helper if needed. Keep vote mutation and seat ownership checks in
the registry.

The ballot code checks each allocation against all earlier allocations. This costs little for short
ballots but grows quadratically with ballot length. Measure typical lengths before requiring sorted
input. A sorting requirement would affect wallets, candidate resolution and ordering.

For verification commands, see [Release verification](Release-Verification.md). For constraints on
governance, staking, custody and collateral pricing, see [Release readiness](Release-Readiness.md).
