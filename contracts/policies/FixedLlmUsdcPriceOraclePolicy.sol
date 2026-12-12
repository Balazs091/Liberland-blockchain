// SPDX-License-Identifier: MIT
pragma solidity 0.9.0;

import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";

import {ILLMPriceOraclePolicy} from "../interfaces/ILLMPriceOraclePolicy.sol";

/// @title FixedLlmUsdcPriceOraclePolicy
/// @notice Quotes a fixed USDC price per whole LLM.
contract FixedLlmUsdcPriceOraclePolicy is ILLMPriceOraclePolicy {
    error InvalidAsset(address assetAddress);
    error InvalidPrice(uint256 assetUnitsPerLlm);

    /// @dev Stake balances use 18 decimal places. The oracle prices one whole LLM.
    uint256 private constant LLM_UNIT = 1e18;

    address private immutable _asset;
    uint256 private immutable _assetUnitsPerLlm;

    /// @param assetAddress The USDC token address.
    /// @param assetUnitsPerLlm_ Price of one whole LLM in the smallest USDC units.
    constructor(address assetAddress, uint256 assetUnitsPerLlm_) {
        if (assetAddress == address(0) || assetAddress.code.length == 0) {
            revert InvalidAsset(assetAddress);
        }
        if (assetUnitsPerLlm_ == 0) {
            revert InvalidPrice(assetUnitsPerLlm_);
        }

        _asset = assetAddress;
        _assetUnitsPerLlm = assetUnitsPerLlm_;
    }

    /// @inheritdoc ILLMPriceOraclePolicy
    function asset() external view returns (address assetAddress) {
        return _asset;
    }

    /// @notice Returns the fixed price per whole LLM.
    /// @return amount Price in the smallest USDC units.
    function assetUnitsPerLlm() external view returns (uint256 amount) {
        return _assetUnitsPerLlm;
    }

    /// @inheritdoc ILLMPriceOraclePolicy
    function quoteLlmToAsset(uint256 llmStakeAmount) external view returns (uint256 assetAmount) {
        // Round collateral value down to the nearest USDC base unit.
        return Math.mulDiv(llmStakeAmount, _assetUnitsPerLlm, LLM_UNIT);
    }

    /// @inheritdoc ILLMPriceOraclePolicy
    function quoteAssetToLlm(uint256 assetAmount) external view returns (uint256 llmStakeAmount) {
        // Round required or seized stake up to the nearest LLM base unit.
        return Math.mulDiv(assetAmount, LLM_UNIT, _assetUnitsPerLlm, Math.Rounding.Ceil);
    }
}
