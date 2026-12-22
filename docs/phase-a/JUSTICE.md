# Justice procedures and limits

The mainnet script selects the 10 November 2026 Justice rules with `JUSTICE_ENABLED=true`. Each
appointed body decides by simple majority. Cases stay private until the approved ruling can be
published. Anyone may submit a final decision once it takes effect. Fresh genesis starts with no
imported cases. Production requires an adopted charter, named appointees and official genesis records.

The [legacy Identity Office profile](../Governance.md#legacy-identity-office-profile) has different
rules for admission, appeals and wallet changes. [Land disputes](../Land-Cadastre.md) require two
officials. Adjudication of property rights remains outside both profiles.

## Who may decide

Each body has 3 to 15 appointed members. A decision needs more than half of the full roster.
Absences, abstentions, conflicts and vacancies leave the threshold unchanged. The subject cannot
vote on their case. At execution each signer must be a verified adult citizen with an active
wallet, no final suspension, intact membership and no current `Appointive` restriction. The bodies
handle other conflicts and recusals privately.

The charter sets the term end, permitted rights and maximum restriction duration, up to 365 days.
Publish the charter and supply its hash and the five rosters when deploying the app. Each decision
must execute **before** its signed deadline. The deadline cannot exceed the term end. Renew the
rosters in time to handle pending cases, including those still in their notice period.

To replace a roster or the charter, use constitutional module governance. Point `JUSTICE_APP` and
`IDENTITY_WRITER` at the same new `JusticeApp`. Keep `IDENTITY_REGISTRY_AUTHORITY` pointed at the
`JusticeIdentityWriter` used by that app. Preserve the decision, membership and compensation
records and collect fresh signatures for pending decisions.

| Effect | Required approval | Limit |
| --- | --- | --- |
| Citizenship acquisition | Admission Commission majority, sitting Interior Minister, sitting President and destination consent | Signed regular, descent or birth route. An existing applicant keeps their active wallet. The approved mandate is bound to the current President sequence and minister's term record. |
| Fraud annulment | Two disjoint Commission review stages, each with its own majority | At least 21 days from service. No recorded original Commission approver may vote. Preserves the person's wallet and assets. |
| Citizenship restoration | Both Commission review majorities | Reverses only the exact active annulment recorded by this system. |
| Adulthood recognition | Admission Commission majority and active wallet consent | Recognizes a verified minor who is a citizen or e-resident as an adult. |
| Exceptional wallet recovery | Council majority, separate Panel majority and destination consent | At least 30 days from service. Current active link required. Changes one protocol wallet link for the same person. The case record includes any objections and their resolution. |
| Temporary restriction | Council and Panel majorities | At least 21 days from service. Exact person, rights and exclusive end. Only charter rights may be affected. |
| Membership removal | Council and Panel majorities | At least 21 days from service. Ends membership without a timer. Citizenship and property are separate. |
| Membership restoration and order relief | Council and Panel majorities | Restore membership or stay, resume or revoke one named order. Resumption keeps its original expiry. Other orders retain their independent effects. |
| Compensation | Council and Panel majorities on a separate financial decision | At least 21 days from service. A final award can use only the signed amount of an eligible voluntary LLM deposit. |
| Funded restoration | Council and Panel majorities on a separate financial decision | Credit the original subject using funds allocated to the exact award, up to its unrestored amount. |

The three Commission rosters must be disjoint. The Council and Panel must also have separate
members. Check that the President and Interior Minister are different people and that neither
sits on the Admission Commission. Even if they abstain, that overlap blocks admissions. The
deployment script checks the genesis President. Repeat the check before each new appointment.
For admissions that predate the public ledger, check the original signers privately before
appointing the annulment panels.

Justice cannot annul a protected official's citizenship, recover their wallet, remove their
membership or impose or resume a restriction. This protection covers the President and both
Vice Presidents during the presidential term, serving Prime Minister and ministers, and active
Senate and Congress members. Follow the relevant constitutional procedure. Voluntary wallet
changes require the old and new wallets' consent. An active citizen can renounce citizenship
through `JusticeIdentityWriter`. Check [address-based registry records](../Land-Cadastre.md#wallet-changes)
separately. Recovery cannot transfer tokens held directly in a wallet.

Neither the subject nor the beneficiary may sign a compensation decision as a Council or Panel member.
A person who has lost citizenship can still have an order stayed or revoked, or a membership removal
reversed. None of those remedies grants citizenship. Imposing or resuming a restriction requires
current citizenship.

## Private cases and public decisions

Keep the case file, service proofs, submissions and ballots in a private document store. The parties, their
authorised representatives and assigned decision makers receive access. Before signing, each deciding body
checks lawful service, the opportunity to answer, hearing and review where applicable, and any stay. A
cryptographic commitment identifies the reviewed record. The signatures attest those procedural facts.

### Starting the notice period

For annulment, recovery, restriction, membership removal and compensation, choose a fresh random 32-byte
decision ID. Keep it secret. Compute `effectHash` locally and send only the following commitment to
`JusticeDecisions.recordNotice` through a neutral relayer.

```solidity
keccak256(abi.encode(decisionId, personId, uint8(action), effectHash))
```

Record the service evidence privately. Set `noticeAt` to the later of actual service and the confirmed
`noticeRecordedAt(commitment)` time. A timestamp proves when the commitment existed. It cannot prove
who received the papers. A missing commitment or an earlier signed date prevents execution. Changing
the subject, action or effect requires fresh notice. Replacing the decision makers alone requires fresh
signatures and preserves the original notice. Anyone can submit a hash, but this gives them no authority
over the case. Avoid predictable IDs and public RPC calls containing case data.

A temporary restriction expires no later than `noticeAt + 21 days + maxRestrictionDuration`.
A delay in execution shortens the remaining restriction. A stay cannot extend it.

### Public ruling

Prepare a redacted public ruling that identifies the subject and explains the decision. Use a durable,
content-addressed URI of at most 256 UTF-8 bytes and preserve copies. Sign the exact URI hash and
a salted commitment to the private record. Submit only the public ruling URI, decision fields,
typed effect and approvals to Ethereum. The execution event publishes the ruling URI and the
two commitments. Submission can expose the packet even if the transaction reverts. Wait until
disclosure is authorized before publishing or relaying. Keep private documents, witness details
and unnecessary identifying information out of the public packet.

Each certificate is signed under the `Liberland Justice` EIP-712 domain, version `1`, with the target chain ID
and application address. The ABI exposes `decisionDigest` and `destinationConsentDigest`. Use the field order
in `JusticeTypes.Decision`, with `action` encoded as `uint8`. Compute `effectHash` as
`keccak256(abi.encode(effect))` with the typed entry point's effect tuple, and `reasonHash` as the Keccak hash
of the UTF-8 URI. Use unpredictable unique decision IDs and sort each body's signatures by ascending person
ID. Read `stateRevision` using `decisionStateRevision`. Every change of the registered Justice app starts
a new signing period, even if governance returns to a previous app in the same block. Read the revision
again and collect fresh signatures. Within one period, admission and adulthood recognition follow identity
and wallet changes. Exceptional recovery follows completed recoveries for the same person. Annulment,
citizenship restoration and membership decisions follow changes of citizenship status. Membership relief
also checks the specified order or membership revision. Financial rulings bind the exact lot or award.
A person can change their active wallet while a person-directed ruling is pending. Admission also binds the
presidency sequence and the ABI hash of the full current Interior Minister record, including
`appointingSupport` and `appointingMandate`. If the mandate changes, collect fresh signatures.
The destination wallet signs its own consent digest.

Any relayer can execute the final signed decision once its notice window has elapsed. All checks, replay
recording and the effect run in the same transaction. Reverted effects leave the decision available for
retry until its deadline. Sign only after legal finality. A signed final certificate can execute immediately.
The bodies decide objections and stays before issuing that certificate. Executed temporary orders have
separate stay and relief effects. The stable ledger preserves decision IDs across app replacements.

### Operator handoff

Use the [synthetic packet example](../../frontend-export/justice-decision.example.json) for the field layout.
Replace every example value with the reviewed public inputs. Never sign or submit the example. Take the
chain ID and Justice address from the verified deployment and read `decisionStateRevision(action, personId)`.
For admission, also read the current presidency nonce and Interior Minister record as described above.
The `effect` object must use the fields of `IdentityEffect`, `MembershipEffect` or `FinancialEffect` from
[JusticeTypes](../../contracts/types/JusticeTypes.sol), according to the action.

Prepare the unsigned packet with Python 3 and Foundry `cast`.

```sh
python3 scripts/prepare-justice-decision.py public-decision.json > unsigned-decision.json
```

For decisions requiring notice, compare the helper's `noticeCommitment` with the recorded hash before signing.
The helper computes the effect, reason and decision hashes and outputs `authorityTypedData`, plus
`destinationTypedData` when the action requires wallet consent. It rejects unknown fields and ruling URLs
with credentials, queries or fragments. It runs offline and produces unsigned output. Check redaction, salting,
signer authority and executability separately. Keep private files, salt, evidence, credentials and private notes
out of its input and output.

After disclosure is authorised, check the chain and address against the verified deployment, confirm
`isCurrent()`, and compare the local digest against the contract on a trusted node.

```sh
cast call "$JUSTICE_ADDRESS" \
  'decisionDigest((uint8,bytes32,bytes32,bytes32,bytes32,bytes32,uint64,uint64,uint256))(bytes32)' \
  "$(jq -r '.decisionTuple' unsigned-decision.json)" --rpc-url "$TRUSTED_RPC_URL"
jq -r '.decisionDigest' unsigned-decision.json
```

When destination consent is required, compare `destinationConsentDigest` with the same tuple and return
type. An RPC call reveals its arguments to the provider. Only collect signatures over the exact reviewed
typed data. Do not change the effect, ruling URI, revision or destination after signing. Keep the signed
packet private until the approved submission point and simulate the complete call only on a trusted node.

## Voting, stake and custody

Membership removal, insufficient pooled stake and the waiting period after unstaking exclude
a citizen from the Justice profile's constitutional headcount and voting weight. Temporary
restrictions leave the headcount unchanged. Their effects depend on the action.

| Right | Effect while restricted |
| --- | --- |
| `Political` | Blocks actions requiring current good standing. Also prevents voting in country representative elections and serving as a representative. |
| `Community` | The registry records the order. No contract enforces this bit. Leave it out of the charter mask unless a community service will enforce it. |
| `Appointive` | Blocks signing as a Justice decision maker, including the President and Interior Minister on admissions. |
| `Representation` | Blocks standing and serving as a country representative. The person may still vote if otherwise eligible. |
| `AppointmentEligibility` | Blocks actions that check appointment eligibility, including Congress candidacy and Cabinet appointments. |

Existing ballots retain their original snapshots. Check live participation rules separately.
A new snapshot ballot requires a certified completed block in the current electorate epoch.
Process due welfare expiries with bounded `syncExpired` calls, then let a block complete
before requesting a new snapshot. Treat historical reads during an unprocessed expiry gap as
diagnostic. Lending applies separate identity, stake and welfare checks.

Compensation runs in a separate LLM escrow. A person deposits a fixed lot with a terms hash and expiry.
An award identifies one lot and an earlier completed-block cutoff. Later deposits are separate lots.
The first final award to execute uses the available balance. After expiry the depositor may withdraw what
remains. Beneficiaries claim from their current active wallet. Restoration funding is an irrevocable,
award-specific allocation and awaits a separate approved restoration. If the escrow changes, the current
Council and Panel can still approve restoration of an existing funded award. The stable decision receipt
identifies its issuing escrow. The subject claims the restored LLM there using their current wallet.
A retired escrow accepts no new lots, awards or funding. Preserve the decision ledger and its award receipts
when replacing the app or escrow. Existing pooled stake, loans and collateral remain in their original ledgers.

## Fresh genesis and verification

Supply the charter hash, term end, rights mask, duration limit and five rosters of official
genesis person IDs. The identity writer takes standing authority at completion. The case app
requires bootstrap retirement. The Cabinet must fill the Interior Ministry before the first
admission.

Verify the complete genesis, canonical module bindings, private case operations and control of appointed
wallets before public activation.

### Reproduce the source-level genesis fixture

From the repository root, run the tracked [Forge integration test](../../test/scripts/DeployGenesis.t.sol).

```bash
forge test --match-path test/scripts/DeployGenesis.t.sol \
  --match-test test_DeploySeedsDeterministicGenesisBeforeSeal -vv
```

The test runs both stages for the Justice profile with nine synthetic citizens, five rosters and mock assets.
It rejects changed stage-one inputs at completion and checks the parked setup authority, final module
bindings, electorate initialization, retirement of bootstrap and the typed renunciation path. It invokes
the deployment helpers in Forge without RPC or transaction broadcasts. The release checklist covers the
separate transaction rehearsal and production inputs. [Release readiness](../Release-Readiness.md)
