# Production assets

The production target is Ethereum mainnet, chain ID 1.

## Liberland Merit

[LiberlandMerit](../contracts/tokens/LiberlandMerit.sol) is a non-upgradeable ERC20 built from the pinned
OpenZeppelin implementation. Its symbol is LLM. Its 18 decimals match the staking, voting and lending units.

The cap is 70 million whole LLM. Construction requires an explicit nonzero recipient and a positive supply
at or below that cap. The constructor mints the entire supply once. There is no subsequent issuance, burn entrypoint,
owner, proxy, blacklist, pause, transfer fee or transfer hook. Any unused cap is permanently unavailable. Before deployment, supply the amount, allocation custodian, distribution and stake backing.

The token has no delegation or voting checkpoints. The protocol reads each person's active stake
and the relevant snapshots. Holding liquid LLM alone confers no voting rights. Recovering a protocol
wallet link leaves private LLM and other external assets at the old address.

[DeployMerit](../scripts/DeployMerit.s.sol) deploys the asset separately from protocol genesis. It records the supplied
allocation-document hash, constructor arguments and runtime hash in a token manifest. The operator supplies the document hash. The contract does not judge the allocation's legality.
Check the broadcast receipts and runtime code before passing the token address to the protocol script.
A simulation can also write a manifest. A substitute token could report the expected `cap()`, `decimals()`
and `totalSupply()` while allowing additional minting.

Treasury pays rewards from existing reserves. It cannot mint LLM. After allocation,
the genesis operator must hold or receive the exact LLM needed to back genesis stake.

## USDC

The production lending asset is native Ethereum L1 USDC at
`0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48`, checked against
[Circle's official contract list](https://developers.circle.com/stablecoins/usdc-contract-addresses) on 3 November 2026.
The mainnet parameter manifest pins the address. An optional legacy environment value must match it. The production
preflight also requires deployed code and 6 decimals before sending a preparation transaction. A different token with the same symbol or decimals fails the address check.

Circle can upgrade or pause USDC and blocklist addresses. Review current controllers and transfer behaviour at the release fork. See
[Circle's blocklisting explanation](https://help.circle.com/support/en/understand-circle-s-stablecoin-blocklisting-process?id=support_article_view&sysparm_article=KB0011513).
If the issuer refuses a transfer, the entire transaction must revert, including all accounting changes.

## Local fixtures and release checks

The localhost fixture uses the fixed-supply LLM contract and installs a USDC test double at the canonical address.
Use real token bytecode and inspect the live proxy and controller state on the release fork. The original Sepolia
demo uses separate public-mint assets.

The compiler target remains Osaka. Ethereum's official roadmap records
[Fusaka/Osaka activation on 3 December 2025](https://ethereum.org/roadmap/fusaka/). Rehearse the release
build with the exact assets, approved genesis records and funding on a pinned mainnet fork.
