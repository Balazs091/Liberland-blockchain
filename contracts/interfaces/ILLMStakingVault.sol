// SPDX-License-Identifier: MIT
pragma solidity 0.9.0;

import {IKernelModule} from "./IKernelModule.sol";

/// @title ILLMStakingVault
/// @notice Canonical custody contract backing every redeemable unit recorded by the stake registry.
interface ILLMStakingVault is IKernelModule {
    error BackingInvariantViolated(uint256 tokenBalance, uint256 activeStake);
    error InvalidStakeAmount(uint256 amount);
    error InvalidStakingAddress(address account);
    error StakeTransferAmountMismatch(uint256 requestedAmount, uint256 receivedAmount);
    error UnknownStakePerson(bytes32 personId);
    error UnknownActiveWallet(address wallet);
    error UnauthorizedBackingCredit(address caller);
    error UnauthorizedStakeGateway(address caller);
    error InactiveStakingVault(address vault);
    error IncompatibleVaultSuccessor(address successor);

    event BackingFunded(address indexed source, uint256 amount, uint256 newTokenBalance);
    event BackingHandedOff(address indexed successor, uint256 amount, uint256 activeStake);
    event BackedStakeCredited(
        bytes32 indexed personId, address indexed source, uint256 amount, uint256 newActiveStake, uint64 timestamp
    );
    event LLMStaked(
        address indexed source, bytes32 indexed personId, uint256 amount, uint256 newActiveStake, uint64 timestamp
    );
    event LLMUnstaked(
        address indexed recipient,
        bytes32 indexed personId,
        uint256 amount,
        uint256 remainingActiveStake,
        uint64 welfareUntil,
        uint64 timestamp
    );

    /// @notice Returns the LLM token held by the vault.
    function token() external view returns (address tokenAddress);

    /// @notice Returns the canonical stake registry backed by the vault.
    function stakeRegistry() external view returns (address registryAddress);

    /// @notice Returns the identity registry used to resolve current withdrawal recipients.
    function identityRegistry() external view returns (address registryAddress);

    /// @notice Transfers this retired vault's complete LLM balance to the current governed vault.
    /// @dev Anyone can complete a transfer to the governed successor. The recipient must report the same
    ///      kernel, token, identity and stake registries. The transfer leaves all stake records in place.
    ///      Governance must verify the successor's code independently of these getters.
    function handoffBacking() external returns (uint256 amount);

    /// @notice Returns token backing in excess of aggregate active stake.
    function backingSurplus() external view returns (uint256 amount);

    /// @notice Adds unallocated LLM backing, primarily for an atomic genesis migration.
    function fundBacking(uint256 amount) external;

    /// @notice Pulls the caller's LLM and credits stake to a person identifier.
    function stakeFor(bytes32 personId, uint256 amount) external;

    /// @notice Credits stake from the vault's unallocated LLM balance.
    /// @dev Only the active setup authority or the registered stake authority can call this function.
    function creditBackedStake(bytes32 personId, uint256 amount) external;

    /// @notice Releases the allowed portion of the caller's stake and pays their active wallet.
    function unstake() external returns (uint256 releasedAmount, uint64 welfareUntil);

    /// @notice Lets the registered gateway trigger a withdrawal payable only to the supplied active wallet.
    function unstakeFor(address wallet) external returns (uint256 releasedAmount, uint64 welfareUntil);
}
