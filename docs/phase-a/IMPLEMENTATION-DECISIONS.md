# Implementation decisions of 3 November 2026

The project owner authorized contract development. Production deployment requires separate approval.
The [Justice procedures](JUSTICE.md) record the decisions made on 10 November.

## User decision

| ID | Decision |
| --- | --- |
| O01 | Start with fresh genesis on Ethereum mainnet, chain ID 1. Verify the demo separately. |
| O02 | Develop Liberland Merit for Ethereum. The engineering team selects its precision. Use canonical Ethereum L1 USDC for lending and spending. |
| O03 | The project owner supplies the official genesis records, allocations, appointments and evidence. |

The guide and presentation describe the proposal. Confirm the controlling texts, voting rules and
official genesis records before launch. The [questions of 3 November](DECISION-MAKER-QUESTIONS.md)
show which details were still open at the time.

## Adopted implementation direction

The architecture keeps stable person-bound facts in registries, separate replaceable policies, and narrow applications for specific procedures. Citizenship, membership, individual restrictions, financial claims and honorary recognition remain separate. An exact approved effect is consumed once by its authorised writer in the same transaction as its execution. There is no generic administrator, arbitrary call executor or emergency bypass.

Membership restrictions identify their own rights, interval and decision. Staying, reversing or expiring one must preserve every unrelated restriction. Political restrictions do not automatically prevent property signing, repayment, access to a defence or other unrelated rights. Constitutional office removal follows its own competent procedure.

Appointments and ballots identify people, valid terms and mandates. Senate seat weight and distinct people are counted separately. Each procedure uses its own defined quorum, deadline, notice, finality and stay rules. Appointment shortfalls cannot be solved by an operator selecting substitutes or lowering thresholds.

Recovery requires destination consent, current link/nonce checks, independent authorised review and a defined contested hearing. Hear old-key objections before issuing a final decision. Recovery changes the protocol identity link. External assets and private keys remain outside its scope.

The proposed accounting for claims against pooled stake would preserve provenance, informed consent, finality cutoffs and existing loan rights. Later deposits cannot refill an old claim's exhausted cohort. Independent reservations must prevent double pledging. Settlement and any reversal restoration require real allocated assets. Restricted stake cannot substitute for a liquid payment. Justice uses only voluntary compensation deposits.

Land judgments and registry recording remain separate, ordinary sales keep dual consent, and independent dispute locks remain independent. Special offices, collective Cabinet acts and judicial decisions use specific authenticated powers. Fresh production genesis does not import demo proceedings by default or erase valid official process rights.

## Production assets

### Liberland Merit

Use `Liberland Merit` / `LLM`, **18 decimals**, retaining the repository's existing maximum of **70,000,000 LLM** (`70_000_000e18` base units). Eighteen decimals match existing stake, threshold and collateral arithmetic and avoid a protocol-wide denomination migration.

The non-upgradeable ERC20 constructor mints the fixed genesis supply. Supply and recipient are explicit inputs. There is no post-deployment mint authority, owner, proxy, blacklist or pause control. Unused cap is permanently unavailable. Staged issuance would require a different design before deployment. Voting weight comes from the stake registry.

### USDC

Use Ethereum's canonical USDC at `0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48`, with 6 decimals. The address was checked against [Circle's official contract list](https://developers.circle.com/stablecoins/usdc-contract-addresses) on 3 November 2026. Circle controls USDC. A release check must verify the actual chain, address, token behaviour and controller assumptions.

## Details still required

The 3 November [legal register](LEGAL-DECISIONS.md) identified open questions about headcount,
recovery, approvals, notice, public data, compensation and loan priority. For the later choices on
each procedure, use [Justice procedures](JUSTICE.md). Claims against existing pooled stake and
adjudication of land rights remain outside the implementation.

## Verification boundaries

Production release requires independent verification and separate authorisation. The demo observations apply to the recorded 29 October Sepolia block. [Release readiness](../Release-Readiness.md), [Sepolia demo snapshot](DEMO-VERIFICATION.md)
