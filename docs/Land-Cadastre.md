# Land Cadastre

The Land Registry stores parcel and title versions, party IDs, disputes, encumbrances and document
hashes. Keep the legal instruments, original signatures, surveys and maps in the document system.
The registrar checks the geography in GIS.

## Contract split

- `LandRegistry` is the stable source of truth for parcels, titles, disputes, and encumbrances.
- `LandRegistryApp` is the replaceable, bounded workflow used by the Land Registry Office and title parties.
- `LandPartyPolicy` is the replaceable rule layer that resolves stable legal-party IDs to current authorized
  signers and decides whether a party may acquire land.
- `OfficePermissionPolicy` separates preparation, finalization, and dispute-resolution permissions.

The registry accepts writes only from the current kernel `LAND_REGISTRY_AUTHORITY`. The deployment scripts assign this role to the app. Frontends must use the app for writes and the registry for canonical reads and event indexing.

## Stable parties

Titles identify parties by `PartyRef(namespace, id)`. The policy supports three namespaces.

| Namespace | Stable ID | Acquisition rule | Authorized signer |
| --- | --- | --- | --- |
| `keccak256("party.person")` | Identity `personId` | `Verified` identity with active wallet | current active wallet |
| `keccak256("party.company")` | `companyId` | `Active`/`ComplianceWarning` with director | any current active director |
| `keccak256("party.office")` | `officeId` | active office with current administrator | current office administrator |

A director or office administrator may be an EIP-1271 contract wallet such as a Safe. A person's wallet migration
changes authorization for their personal title without rewriting it. The Company Registry Office records changes to
a director's registered wallet separately. The policy rejects unknown namespaces. A replacement
`LandPartyPolicy` can recognize ownership groups, trusts, foreign entities, or another legal-party registry without
changing existing title storage.

Acquisition and sale have different requirements. A person/company/office must have a
current signer to acquire, and a company must have at least one active director. An existing holder's authorized
signer remains recognized if the party later becomes ineligible to acquire, so it can dispose of property.

The Company Registry rejects removal of the last active director and final dissolution while a company holds an
active title. The Land Registry tracks that count through registration, transfer, expiry closure, splits, and merges.
An expired lease remains counted until the registrar closes it. During suspension or dissolution in progress, a
current director may still sign a disposition with an eligible buyer. While the company is operating, the Company
Registry Office can record a replacement director before removing the last one. Historical cases with no authorized
signer still need an approved succession process before import.

An applicant may propose a registration number. Only office approval assigns and reserves it.
A public incorporation request grants no
director or land-acquisition authority. Pending submissions cannot accumulate directors, share classes, shares or
filings that survive rejection and resubmission. Compliance filings remain possible for previously approved
suspended or dissolving companies. Company-office administrators and clerks can record directors under the current
office permission policy. Land registrars rely on those appointments when checking signatures.

Person acquisition checks read the fixed-size citizenship summary, identity existence and active-wallet link.
They do not copy the person's unrelated dynamic metadata URI into a land-authorization call.

Ordinary land and company office actions require the office registry used by the app to match the kernel. A replacement pauses those actions until governance installs the matching app or restores the registry. Land signer checks also require the policy’s source for that party to be current.

An active encumbrance locks the parcel geometry, coordinate system, spatial type and area. Registrars may correct the administrative record and its document references while preserving those four fields.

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

- A Land Registry clerk may submit and update parcel drafts and approve exact dispute actions.
- The Land Registry administrator acts as registrar and may activate/revise/retire parcels, register titles, close
  expired leaseholds, finalize transfers, perform structural parcel operations and register/release encumbrances.
- A party may file a dispute only through a signer currently authorized for that stable party.
- Acceptance, dismissal and resolution each require a Land Office clerk's approval and the registrar's
  finalization. Both must be current, verified identity holders using their active wallets, with distinct person IDs.
- A filed dispute becomes a transfer and structural lock only on acceptance. Resolution releases only that dispute's
  lock and records the outcome. A lock persists until resolution. Active encumbrances have their own release path.

A registrar can close only an expired lease. Closing a live freehold, provisional, customary or
communal title and recreating it for a new party would bypass dual consent. Court orders, surrender
and compensation require separate legal procedures. An encumbrance's `validUntil` records evidence.
The lock stays in place until the registrar records its release.

The clerk approves a commitment to the action, case, evidence or ruling hash, and transaction ID. Use an
unpredictable transaction ID and keep the underlying documents in the case file. The app also binds approval to
the current dispute, parcel and title state. Record a fresh approval if that state changes, the clerk's mandate or
wallet changes, a relevant module changes, or the approval is withdrawn or expires. After a module change, wait
until a later block to approve. An approval expires at the chosen deadline, at most 14 days after it was recorded.
Office appointment procedures must ensure that the two wallets have independent controllers.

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
the current title. The registrar submits both signer addresses and
signatures. EOAs and EIP-1271 wallets are supported. `getTransferContext(titleId)` returns the parcel ID,
current holder and `expectedParcelVersionHash`. Read `getTitle(titleId).versionHash` for the title version. Any parcel revision, including boundary adjustment, invalidates
existing transfer intent even if the title itself is unchanged. Refresh both versions and obtain both signatures again.

Removing a signer blocks execution while the signer lacks authority. If the same director or office administrator is reappointed before the deadline, an old consent can
become usable again when its versions and nonce are still current. There is no appointment epoch in the signed
payload. Use short consent deadlines and review outstanding signatures before reappointment. Permanent cancellation
would require changing the authorization rules.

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

Fees, insurance, compensation, court remedies and co-ownership need legal and operational rules.
A future app could require a fee receipt, escrow settlement, insurance proof or court order before
writing a record. A party policy could recognize ownership groups. New registries could track fee
schedules, claims, judgments and additional rights or restrictions. An OGC-compatible backend could
serve the geometry and documents identified by `RecordAnchor`.

Titles are not NFTs. The contracts have no generic executor, administrator override or fee and insurance
custody. New modules require independent review and normal kernel registration or replacement. Changes
to storage also require a plan to move and verify the records.

## Deployment compatibility

Fresh deployments wire `LandRegistry`, `LandPartyPolicy` and `LandRegistryApp` together. A compatible app-only
replacement can keep stable registry facts, but app-domain signatures, pending transfer nonces and every authority
pointer still need review. The company title count and final-director safeguard require the new versions of both
stable registries. An existing deployment needs reconciled title counts and a reviewed record migration before it
can adopt those safeguards. Both registries reject writes after their canonical address changes. Removing the last
director or finalizing dissolution also requires the current Land Registry writer to point to the canonical land
ledger. This keeps an incomplete cutover from treating an empty replacement as evidence of zero titles.

Replacing the Company Registry also requires a LandPartyPolicy built against the new registry. Reconcile records,
then activate the affected registries, policy, apps and writers together through a reviewed atomic module upgrade
plan. A matching set of addresses does not prove that the records were migrated. See
[Upgrade and liveness](Upgrade-And-Liveness.md).
