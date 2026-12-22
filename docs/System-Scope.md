# System scope

This repository contains the Ethereum contracts, deployment scripts, network parameters, reference
models and frontend ABIs. The [build guide](Build.md) identifies the compiler and dependencies.
Compare a deployed contract with its own source revision, constructor inputs and runtime code.

## Deployment profiles

| Component | Ethereum mainnet (1) | Governed Sepolia (11155111) | Original demo setup (11155111) |
| --- | --- | --- | --- |
| Identity, stake, elections, referenda and offices | Yes | Synthetic voters | Synthetic voters |
| Citizenship and membership decisions | Justice or legacy, chosen at genesis | Legacy with a separate membership test controller | Legacy |
| Country elections | Yes | Yes | Yes in a fresh build |
| Budgets, decisions, ministry treasuries, land and companies | Yes | Yes | Yes |
| Lending | Ethereum USDC, borrowing disabled at genesis | Mock USDC | Mock USDC |
| Merit | Fixed supply | Fixed test supply | Public-mint test token |

The [isolated foundation](Sepolia-Foundation-Deployment.md) is a fourth profile. One operator seeds three
synthetic identities and can simulate membership orders. The setup retires its bootstrap authority
without installing a governance route. [Governed Sepolia](Sepolia-Governed-Deployment.md) instead
allows Congress to record test orders and citizens to vote on controller replacement. Neither test
controller may exercise production authority.

The [recorded public demo](Sepolia-Demo-Deployment.md#recorded-public-deployment) predates the
current source. Check its recorded addresses before assuming it supports any feature in this table.

## Who can change what

- **Governance.** The kernel, router and timelock are permanent. Referenda can change eligible
  modules after the applicable vote, objections and delay. A bundle commits to at most 16 existing
  module IDs and their exact replacements. A batch of independent actions still allows individual
  execution. See [Upgrade and liveness](Upgrade-And-Liveness.md).
- **Identity.** The active wallet acts for a person. A replacement wallet must accept the link.
  Legacy procedures use officers and a five-person civic appeal committee. The [Justice profile](phase-a/JUSTICE.md)
  uses signed decisions from the designated bodies. Verify the adopted charter, active terms,
  consent, evidence commitments and the replay ledger. Parties keep private case material off-chain.
- **Elected office.** Check the active person, office term, appointment and seat history separately.
  The original application wallet identifies a Congress candidacy throughout a cycle. A reassigned
  address cannot claim another person's candidacy or erase their ballot.
- **Money.** The staking vault holds Merit. The budget registry tracks commitments and paid request IDs.
  Payment needs current officer authority, an approved budget and the correct queued action. A ministry
  can withdraw its shares from a retired pool only while its office and liquidity requirements hold.
- **Property.** Both parties sign a transfer and a registrar finalizes it. Parcel changes, title
  registration, lease closure, encumbrances, dispute decisions and company decisions each need a
  verified clerk and a different verified administrator. The two registries must agree before the
  last director can leave or the company can dissolve.

## Checks specific to elections

Production starts with seven occupied Congress seats. The initial continuity cycle must end at a
future 17:00 UTC boundary, leave the minimum nomination and voting periods, and fit in one ordinary
cycle. Recurring cycles last 90 days on mainnet and three days in the two-seat Sepolia profiles.
A late start advances to the next 17:00 UTC boundary. The setup authority retains the Congress writer
until it has seeded the initial cycle.

Check the 2,048-byte candidate URI limit, duplicate ballots, wallet reassignment and the one-to-32
candidate processing limit. Anyone can continue a count. Creating the next cycle requires a separate
call and a ready electorate. A newly completed rebuild can support a new vote starting in the next block.

For [country elections](Country-Representatives.md), check the 5,000 LLM eligibility threshold,
unstaking, sole nominees, ties, concurrent elections and partial terms. Extra stake never adds votes.
Only the serving Foreign Minister can change the list. Removing a country leaves existing elections
and mandates in place.

## Outside the contracts

The code cannot establish who controls a key, whether a document is authentic, whether notice reached
a party or whether seized Merit will sell at its quoted price. The fixed oracle and issuer controls on
USDC need separate assessment. Use [Production assets](Production-Assets.md) and
[Lending and treasury](Lending-And-Treasury.md) to check those assumptions.

A full judiciary, constitutional Agents and standalone ministry applications for Foreign Affairs,
Interior and Justice remain outside scope. The contracts use ministerial mandates for specific actions.
See [Constitution alignment](Constitution-Alignment.md) for the electoral and institutional differences.

The land registry records hashes and lineage. It omits geometric validation, document storage, shared
ownership percentages, fees, insurance and judicial enforcement. See [Land cadastre](Land-Cadastre.md)
for transfer and migration requirements.

Use [Lifecycle checks](Lifecycle-Checks.md) to test these boundaries and
[Release readiness](Release-Readiness.md) to identify decisions still needed before launch.
