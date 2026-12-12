# Justice procedures and limits

The mainnet script selects the 10 November 2026 Justice rules with `JUSTICE_ENABLED=true`. Each
appointed body decides by simple majority. Cases stay private until the approved ruling can be
published. Anyone may submit a final decision once it takes effect. Fresh genesis starts with no
imported cases. Production requires an adopted charter, named appointees and official genesis records.

The [legacy Identity Office profile](../Governance.md#legacy-identity-office-profile) has different
rules for admission, appeals and wallet changes. [Land disputes](../Land-Cadastre.md) require two
officials. Adjudication of property rights remains outside both profiles.

## Who may decide

Each appointed body has 3 to 15 distinct verified adult citizens. A majority means more than half of the
appointed roster. Absence, abstention, conflicts and vacancies do not reduce that number. The subject cannot
vote on their own case. A signer must hold the person's current active wallet. Removed membership and a current
restriction on holding an appointment prevent service. Off-chain review handles other conflicts and recusal.

The public charter fixes the roster, term end, permitted rights and maximum duration per restriction.
The appointing authority publishes the charter and binds its hash to the application. It can choose narrower
limits. The application caps temporary restrictions at one year. Roster or charter replacement requires the
constitutional module governance route. Change `JUSTICE_APP` and `IDENTITY_WRITER` together, retain the stable
decision, membership and compensation records, and collect fresh signatures for unexecuted decisions.

| Effect | Required approval | Limit |
| --- | --- | --- |
| Citizenship acquisition | Admission Commission majority, sitting Interior Minister, sitting President and destination consent | Signed regular, descent or birth route. An existing applicant keeps their active wallet. The approved mandate is bound to the current President sequence and minister's term record. |
| Fraud annulment | Two disjoint Commission review stages, each with its own majority | At least 21 days from service. No recorded original Commission approver may vote. Preserves the person's wallet and assets. |
| Citizenship restoration | Both Commission review majorities | Reverses only the exact active annulment recorded by this system. |
| Adulthood recognition | Admission Commission majority and active wallet consent | Updates a verified minor's age classification after evidence review. |
| Exceptional wallet recovery | Council majority, separate Panel majority and destination consent | At least 30 days from service. Current active link required. Changes one protocol wallet link for the same person. The case record includes any objections and their resolution. |
| Temporary restriction | Council and Panel majorities | At least 21 days from service. Exact person, rights and exclusive end. Only charter rights may be affected. |
| Membership removal | Council and Panel majorities | At least 21 days from service. Ends membership without a timer. Citizenship and property are separate. |
| Membership restoration and order relief | Council and Panel majorities | Restore membership or stay, resume or revoke one named order. Resumption keeps its original expiry. Other orders retain their independent effects. |
| Compensation | Council and Panel majorities on a separate financial decision | At least 21 days from service. A final award can use only the signed amount of an eligible voluntary LLM deposit. |
| Funded restoration | Council and Panel majorities on a separate financial decision | Credit the original subject using funds allocated to the exact award, up to its unrestored amount. |

The admission, annulment and annulment review rosters are disjoint. The Council and Panel rosters are also
disjoint. Shortfalls require a valid appointment through governance. Expired terms stop new executions. The private
conflict check covers earlier admissions whose signers are absent from the new public ledger.
The contracts block restrictions, removal and annulment against protected office holders. Their
cases require the appropriate constitutional procedure. Ordinary voluntary wallet changes use direct old and new wallet consent, and an
active citizen can renounce citizenship through the typed identity writer.

## Private cases and public decisions

Keep the case file, service proofs, submissions and ballots in a private document store. The parties, their
authorised representatives and assigned decision makers receive access. Before signing, each deciding body
checks lawful service, the opportunity to answer, hearing and review where applicable, and any stay. A
cryptographic commitment identifies the reviewed record. The signatures attest those procedural facts.

Prepare a redacted public ruling that identifies the subject and explains the decision. Use a durable
content-addressed URI and preserve copies. Sign the exact URI hash and a salted commitment to the private
record. Submit only the public ruling URI, decision fields, typed effect and approvals to Ethereum. The
execution event publishes the ruling URI and the two commitments. Transaction submission can expose the
packet even if it reverts, so publish and relay only after the case has reached its disclosure point. Keep
private documents, witness details and unneeded identifying information out of the public packet.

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
presidency sequence and the ABI hash of the current Interior Minister record. A recipient signs the separate
destination digest.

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

The Justice policy excludes people from the constitutional headcount and voting weight after
membership removal, while their stake is below the minimum or during the waiting period after unstaking. Temporary political restrictions affect live participation.
The electorate records completed-block snapshots. Existing ballots keep their original eligibility snapshot.
A new ballot requires a certified current-epoch snapshot. Treat historical reads during an unprocessed expiry
gap as diagnostic. Process due welfare expiries with bounded `syncExpired` calls, then let a block complete
before relying on a new snapshot. Congress candidacy and Cabinet appointments also check appointment
eligibility. Other institutions read their own restriction bits. Lending keeps its separate identity, stake and welfare checks.

Compensation runs in a separate LLM escrow. A person deposits a fixed lot with a terms hash and expiry.
An award identifies one lot and an earlier completed-block cutoff. Later deposits are separate lots.
The first final award to execute uses the available balance. After expiry the depositor may withdraw what
remains. Beneficiaries claim from their current active wallet. Restoration funding is an irrevocable,
award-specific allocation and awaits a separate approved restoration. If the escrow changes, the current
Council and Panel can still approve restoration of an existing funded award. The stable decision receipt
identifies its issuing escrow. The subject claims the restored LLM there using their current wallet.
A retired escrow accepts no new lots, awards or funding. Preserve the decision ledger and its award receipts
when replacing the app or escrow. Existing pooled stake, loans and collateral remain in their original ledgers.

## Fresh genesis and review

Supply the charter hash, term end,
rights mask, duration limit and all five rosters of official genesis person IDs. The identity writer takes
standing authority at completion, and the case app requires bootstrap retirement. Admission becomes
available once the normal Cabinet process fills the Interior Ministry.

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
