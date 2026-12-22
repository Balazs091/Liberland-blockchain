# Country representative elections

## Starting roster on 11 December 2026

The [Liberland directory](https://liberland.org/contact#representative-offices) listed representatives
for 75 of 77 offices. Those entries contained 71 distinct full names. One
name appeared for Ethiopia, Somalia and South Sudan, another for Nepal and Pakistan, and another for
Andorra and Spain. Names alone cannot establish how many distinct people held these roles.

The [directory data](https://api.liberland.org/continents/embassies) supplies the country codes and
names. Each entry was checked against its country page. Only the designated representative counts.
[Romania](https://liberland.org/contact/romania) and [Slovenia](https://liberland.org/contact/slovenia)
had no representative listed. The [government overview](https://liberland.org/government) describes a
larger network of offices. The starting roster uses only entries that identify a representative.

The contract enables elections in these 75 places. Every seat starts vacant. No names or wallet
addresses are imported. An eligible voter can vote in any of these elections, regardless of nationality
or residence. Voting currently requires 5,000 actively staked Merits. Each person has one vote per
country per round. See [eligibility and term rules](Governance.md#country-representatives).

### Africa (14)

Burkina Faso (BF), Chad (TD), Egypt (EG), Ethiopia (ET), Kenya (KE), Liberia (LR), Libya (LY), Mauritius
(MU), Morocco (MA), Niger (NE), Somalia (SO), South Sudan (SS), Togo (TG), Uganda (UG).

### Asia (15)

Afghanistan (AF), Armenia (AM), Bangladesh (BD), China (CN), Hong Kong (HK), India (IN), Israel (IL),
Japan (JP), Lebanon (LB), Nepal (NP), Pakistan (PK), Philippines (PH), Singapore (SG), South Korea (KR),
Taiwan (TW).

### Oceania (1)

Australia (AU).

### Europe (33)

Andorra (AD), Austria (AT), Belarus (BY), Belgium (BE), Bulgaria (BG), Czechia (CZ), Finland (FI),
France (FR), Germany (DE), Greece (GR), Guernsey (GG), Hungary (HU), Iceland (IS), Ireland (IE), Italy
(IT), Latvia (LV), Lithuania (LT), Luxembourg (LU), Malta (MT), Monaco (MC), Netherlands (NL), Norway
(NO), Poland (PL), Portugal (PT), Russia (RU), Serbia (RS), Slovakia (SK), Spain (ES), Sweden (SE),
Switzerland (CH), Turkey (TR), Ukraine (UA), United Kingdom (GB).

### North America (7)

Canada (CA), Dominican Republic (DO), El Salvador (SV), Guatemala (GT), Mexico (MX), Nicaragua (NI),
United States (US).

### South America (5)

Argentina (AR), Chile (CL), Colombia (CO), Ecuador (EC), Uruguay (UY).

## Updating the list

Only the serving Minister of Foreign Affairs can call `setCountryEnabled(country, enabled)`.
The minister must use their active wallet and a code from `isoCountryCodes()`. Removing a country
prevents the next election from opening. Current mandates continue, as do nominations, voting and
runoffs for elections already open.

Use `supportsCountry(code)` to check whether a new election can open there and `representativeOf(code)`
to check who currently serves. The website does not update the contract automatically.
Each change emits `CountryStatusChanged` with the country code, new status and minister's person ID.
See the [frontend guide](../frontend-export/FRONTEND-HOWTO.md#country-representatives).

## Checking the starting roster

In `contracts/registries/CountryRepresentativeElections.sol`, bit zero of `enabledCountryMask` corresponds
to the first entry in `isoCountryCodes()`. The test in `test/apps/CountryRepresentativeElections.t.sol`
compares the enabled entries with the full list of 75 codes and checks that every other code is disabled.

```sh
forge test --match-test testDefaultRosterMatchesNamedRepresentatives
```
