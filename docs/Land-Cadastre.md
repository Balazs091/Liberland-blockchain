# Land Cadastre

The Land Registry stores parcel and title versions, party IDs, disputes, encumbrances and document
hashes. Keep the legal instruments, original signatures, surveys and maps in the document system.
The registrar checks the geography in GIS.

## Contract split

- `LandRegistry` stores parcels, titles, disputes and encumbrances.
- `LandRegistryApp` checks office approvals, dispute actions and transfer signatures.
- `LandPartyPolicy` resolves party IDs to current signers and checks eligibility to acquire land.
- `OfficePermissionPolicy` defines who may prepare records, finalize them and resolve disputes.

The registry accepts writes only from the kernel's current `LAND_REGISTRY_AUTHORITY`. The deployment
scripts assign this role to the app. Use the app for writes and the registry for reads and event indexing.

## Stable parties

Titles identify parties by `PartyRef(namespace, id)`. The policy supports three namespaces.

| Namespace | Stable ID | Acquisition rule | Authorized signer |
| --- | --- | --- | --- |
| `keccak256("party.person")` | Identity `personId` | `Verified` identity with active wallet | current active wallet |
| `keccak256("party.company")` | `companyId` | `Active`/`ComplianceWarning` with director | any current active director |
| `keccak256("party.office")` | `officeId` | active office with current administrator | current administrator while the office is active |

A director or office administrator may use an EIP-1271 contract wallet such as a Safe. The party
policy rejects unknown namespaces. A replacement policy can add ownership groups, trusts or
foreign entities without changing title storage.

A verified person needs an active wallet to acquire land. A company needs an eligible status and
an active director. An existing holder can sometimes sell after losing eligibility to acquire. For
example, a suspended company's current director may sign a transfer. An inactive office cannot sign
a transfer or acquire land. Its appointment may remain on record while the office is inactive.

The Company Registry rejects removal of the last active director and final dissolution while a company holds an
active title. The Land Registry tracks that count through registration, transfer, expiry closure, splits, and merges.
An expired lease remains counted until the registrar closes it. While the company is operating, the Company
Registry Office can record a replacement director before removing the last one. Historical cases with no authorized
signer still need an approved succession process before import.

An applicant may propose a registration number. Only office approval assigns and reserves it.
A pending application gives the applicant no right to sign for the company. It cannot accumulate directors,
share classes, shares or filings that survive rejection and resubmission. An authorized clerk or administrator
can record a compliance filing for an approved company even while it is suspended or dissolving.

For office actions, each app checks that its Office Registry matches the kernel's. Replacing that
registry pauses these actions until governance installs a matching app or restores the registry.
The land policy also checks the registry for the party whose signer it resolves.

An active encumbrance locks the parcel geometry, coordinate system, spatial type and area. The office
can correct the administrative record and its document references while preserving those four fields.

### Wallet changes

Personal titles follow the person's active wallet. The following records still refer to the old
address after migration or recovery.

- **Directors and shares.** Check the company's director list and share ledger. The Company
  Registry Office must record any authorized changes separately. An active director at the old
  address can still sign for the company.
- **Land and Company Registry officers.** Transfer the administrator role or revoke and replace
  clerk appointments separately. Transferring administration invalidates all clerk appointments
  in that office. The new administrator must appoint clerks again and obtain fresh approvals.

Check these records before retiring a wallet and again after any exceptional recovery.

## Versioned records

The `RecordAnchor` fields identify the source of each record.

- `schemaId` and `schemaVersion` identify the canonical serialization rules.
- `contentHash` identifies the complete off-chain record.
- `sourceDocumentHash` identifies the legal instrument, decision, or survey supporting the change.
- `lineageHash` binds the new record to its predecessor or source records.

Each parcel or title change advances the revision and stores a nonzero `transactionId`. The
`versionHash` binds the record to the chain and registry. The registry emits the content and source
hashes. Encumbrance registration emits the transaction ID without storing another copy of it.

An ordinary revision must use the previous `versionHash` as its lineage. Version the external cadastre
specification with the client and backend, including serialization, document retention and URI resolution.
For an imported/genesis record, `lineageHash` should commit to the source-system record or signed migration manifest.

## Office workflow

Genesis appoints the two office administrators. Before the first decision in either office, its
administrator must appoint a clerk with `OfficeExecutor.assignClerk(officeId, clerk)`. The Land
Registry administrator is the registrar.

For the decisions in the middle column, a clerk approves the exact call and the administrator
executes it. Both must use active wallets linked to distinct verified people. The appointment
process must check that different people control the wallets.

| Office | Decisions requiring both officers | Separate workflows |
| --- | --- | --- |
| Land | Parcel activation, revision, retirement, subdivision, merge, boundary adjustment, title registration, expired lease closure, encumbrance registration and release | Drafts, signed transfers and disputes |
| Company | Incorporation approval or rejection, status, metadata, director appointments and removals, share classes, share issues, transfers and burns | Public applications and office filings |

Use the app's `IRegistryApproval` methods for these decisions.

1. Prepare the exact call the administrator will send. Show the method, arguments, source documents
   and current records to the clerk. Compute `actionHash = keccak256(calldata)` including the four-byte selector.
2. Read `registryStateHash(recordIds)` at the same block as the reviewed records. Use the company ID
   or parcel ID. Use the parent parcel for subdivision, both parcels in argument order for a boundary
   adjustment and all source parcels in call order for a merge. For encumbrances, use the affected parcel.
3. The clerk calls `approveRegistryAction(actionHash, recordIds, stateHash, expiresAt)`. Choose a future
   timestamp at most 14 days away. Wait for a later block timestamp after a module activation.
4. Check `getRegistryApproval(actionHash, stateHash)`. The administrator sends the original typed call
   to the same app before expiry. Success consumes the approval. A reverted transaction leaves it intact.
   The approving clerk can call `withdrawRegistryApproval(actionHash, stateHash)`. There is one approval per
   call and state. A second clerk can replace a matching approval. If that clerk withdraws, obtain fresh approval.

The state hash covers each ID and its `reviewRevision`. Review again if a company decision, new
application, parcel revision, title change, dispute lock or encumbrance changes the record. A
company filing leaves the revision unchanged. Check recent filings separately. The app rechecks
the clerk's appointment, identity and the relevant module activations at execution.

The contracts check the two officers and the recorded hashes. The office must check any required owner,
beneficiary or shareholder consent against the underlying documents. Ordinary title transfers require the
two parties' signatures and registrar submission as described below.

A clerk or registrar can prepare or update drafts. Only an expired lease can be closed. An
encumbrance's `validUntil` records evidence of its term. The lock stays in place until the clerk
approves release and the registrar records it.

### Disputes

A current party signer can file a dispute. Filing creates no lock. Acceptance locks
transfers and structural changes. The office may resolve or dismiss a filed or accepted dispute.
Closing an accepted dispute releases only that dispute's lock. A ruling never transfers title.
Court orders, surrender and compensation need separate procedures.

For a dispute, the clerk approves the action, case, evidence or ruling hash, and transaction ID. Use an
unpredictable transaction ID and keep the underlying documents in the case file. The app also binds approval to
the dispute record, parcel and title versions and active dispute count. Each clerk has one approval
per dispute. Use `approveDisputeAction` for the chosen action. The registrar must name the approving
clerk in `acceptDispute` or `resolveDispute`. A clerk may withdraw their own approval.

Obtain fresh approval if the state changes, the clerk changes wallets or appointments, or governance
replaces a relevant module. In the last case, wait for a later block timestamp before approving.
The deadline is exclusive and no more than 14 days after approval.

## Title transfers

The registrar submits one transaction through `LandRegistryApp`. The buyer must qualify under the
current party policy. Each party's authorized signer signs the same EIP-712 digest. The request names
the current title and parcel versions, the title nonce, a deadline and a new anchor whose lineage is
the current title version.

The EIP-712 domain uses the name `Liberland Land Registry`, version `1`, the connected chain ID and the
deployed app address. Both signatures cover the following fields in order.

```text
TitleTransfer(
  bytes32 titleId,
  bytes32 expectedVersionHash,
  bytes32 expectedParcelVersionHash,
  bytes32 sellerPartyKey,
  bytes32 newHolderPartyKey,
  bytes32 anchorHash,
  bytes32 transactionId,
  uint256 nonce,
  uint64 deadline
)
```

Use `hashTitleTransferAuthorization(request)` to reproduce the digest and
`titleTransferNonce(titleId)` immediately before signing. The app reads the seller from
the current title. The registrar supplies both signer addresses and signatures. The app accepts
EOA and EIP-1271 signatures through the deadline, including the deadline timestamp itself.

`getTransferContext(titleId)` returns the parcel ID, current holder and `expectedParcelVersionHash`.
Read `getTitle(titleId).versionHash` for the title version. Any parcel revision, including boundary
adjustment, invalidates the signed request. Refresh both versions and obtain both signatures again.

Removing a signer blocks execution while that signer lacks authority. Reappointing the same director
or administrator can make an unexpired signature usable again if the versions and nonce remain
current. The signed request omits the appointment period. Use short deadlines and check outstanding
consents before reappointment. Permanent cancellation would require changing the authorization rules.

`sellerPartyKey` and `newHolderPartyKey` are `keccak256(abi.encode(namespace, id))`. `anchorHash` is
`keccak256(abi.encode(schemaId, schemaVersion, contentHash, sourceDocumentHash, lineageHash))`. Frontends should call
the app's digest helper instead of duplicating EIP-712 encoding when possible.

## Parcel operations

Each operation succeeds or reverts as a whole.

- Subdivision replaces one parcel and title with 2–16 child parcels and titles for the same holder and tenure.
- Merge replaces 2–16 active parcels and titles with one. All titles must share the same holder and tenure.
- Boundary adjustment revises exactly two active parcels together while leaving their titles unchanged.

The registry checks source revisions and lineage before writing. Close expired leases before splitting
or merging parcels. The registrar must verify geometry, non-overlap, area conservation and coordinate
transformations in GIS before recording the result.

## Deferred extensions

The registry records title rights directly. It issues no NFTs, holds no fees or insurance funds
and provides no general executor or administrator override. Fees, insurance, compensation, court
remedies and co-ownership need legal and operational rules. New modules require independent
review and registration through kernel governance. Changes to storage also require a plan to move
and verify the records.

## Deployment compatibility

Fresh deployments connect `LandRegistry`, `LandPartyPolicy` and `LandRegistryApp`. A compatible
app replacement can retain the ledger. Verify the writer addresses, regenerate client ABIs and
obtain fresh approvals. A new land app has its own signature domain and title transfer nonces.
Check outstanding consents before restoring an earlier app.

Both registries must expose `reviewRevision`. Both reject writes after their canonical address
changes. Removing the last company director or completing dissolution also requires the current
land writer to point to the canonical land ledger. Before cutover, reconcile company title counts
against the migrated records. Matching addresses alone cannot establish that the counts are correct.

A replacement Company Registry needs a `LandPartyPolicy` that uses the new address. Verify the
migration and activate the affected registries, policy, apps and writers in one atomic module
upgrade. See [Upgrade and liveness](Upgrade-And-Liveness.md).
