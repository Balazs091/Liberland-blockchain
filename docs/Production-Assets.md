# Production assets

The production target is Ethereum mainnet, chain ID 1.

## Liberland Merit

[LiberlandMerit](../contracts/tokens/LiberlandMerit.sol) is a non-upgradeable ERC20 built from the pinned
OpenZeppelin implementation. Its symbol is LLM. Its 18 decimals match the staking, voting and lending units.

The constructor mints the full supply once to a nonzero recipient. The supply must be positive and
cannot exceed 70 million LLM. Any unused capacity expires at deployment. The token has no owner,
proxy, mint or burn entrypoint, blacklist, pause, transfer fee or transfer hook. Before deployment,
confirm the amount, allocation custodian, distribution and stake backing.

The token has no delegation or voting checkpoints. The protocol reads each person's active stake
and the relevant snapshots. Holding liquid LLM alone confers no voting rights. Recovering a protocol
wallet link leaves private LLM and other external assets at the old address.

[DeployMerit](../scripts/DeployMerit.s.sol) deploys the token separately from protocol genesis.
Use the same commit, compiler settings and dependencies for the token and both stages of protocol genesis.
Verify the following before passing the token address to [protocol genesis](Ethereum-Mainnet-Deployment.md).

1. Compare the approved allocation with `genesisRecipient`, `genesisSupply` and `genesisManifestHash`
   in `deployments/ethereum-mainnet-merit.json`. The operator supplies the allocation hash.
2. Check the mined creation transaction, receipt, constructor arguments and initial mint.
   Confirm the address matches `llmToken` and the supply equals the approved base-unit amount.
   A simulation alone can write the same manifest.
3. Hash the runtime bytecode at the confirmed address and compare it with `runtimeCodeHash`.
   Set `LLM_TOKEN` to that address and check that the staking vault uses it at completion.

Both stages of [Deploy](../scripts/Deploy.s.sol) require the exact runtime hash of `LiberlandMerit`.
The script obtains the reference hash from a local instance before broadcast. The cap is the only
immutable constructor value in the runtime. The recipient and supply come from the deployment
transaction, so two tokens with different allocations can have identical runtime code. Both stages
also require 18 decimals, a cap of `70_000_000e18` and a total supply at or below that cap.

Treasury pays rewards from existing reserves. It cannot mint LLM. After allocation,
the genesis operator must hold enough LLM to back all genesis stakes.

## USDC

The [mainnet parameters](../scripts/parameters/EthereumMainnetParameters.sol) pin Ethereum L1 USDC to
`0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48`. Confirm that address against
[Circle's official contract list](https://developers.circle.com/stablecoins/usdc-contract-addresses)
before deployment. If set, `USDC_TOKEN` must match it. The deployment script also checks for deployed
code and six decimals before sending a preparation transaction.

Circle can upgrade or pause USDC and blocklist addresses. Check the proxy implementation, controllers
and transfer behaviour on the release fork. See
[Circle's blocklisting explanation](https://help.circle.com/support/en/understand-circle-s-stablecoin-blocklisting-process?id=support_article_view&sysparm_article=KB0011513).
Verify that a refused transfer rolls back the entire transaction, including all accounting changes.
The lending pool checks the exact amount of USDC received on deposits and repayments. For withdrawals
and draws it relies on USDC to deliver the requested amount when a transfer succeeds.

## Local fixtures and release checks

The [local rehearsal](../scripts/rehearse-local-genesis.sh) uses fixed-supply LLM and installs
`MockUSDC` at the mainnet address. It cannot verify Circle's live token controls. The original
[Sepolia demo](../scripts/DeployDemo.s.sol) uses separate public-mint assets.

The compiler target remains Osaka. Ethereum's official roadmap records
[Fusaka/Osaka activation on 3 December 2025](https://ethereum.org/roadmap/fusaka/). Rehearse the release
build with the exact assets, approved genesis records and funding on a pinned mainnet fork.
