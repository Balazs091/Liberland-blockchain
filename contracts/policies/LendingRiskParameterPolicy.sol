// SPDX-License-Identifier: MIT
pragma solidity 0.9.0;

import {ILendingRiskParameterPolicy} from "../interfaces/ILendingRiskParameterPolicy.sol";

/// @title LendingRiskParameterPolicy
/// @notice Sets lending limits for the stake-backed pool.
/// @dev Governance can replace the policy through a constitutional-threshold referendum and the timelock.
///      A lower threshold can make existing positions eligible for liquidation on the next interaction.
///      Check each replacement's bounds independently. The checks below apply only to this implementation.
contract LendingRiskParameterPolicy is ILendingRiskParameterPolicy {
    uint256 internal constant BPS = 10_000;

    /// @dev At the liquidation threshold, debt times the bonus multiplier cannot exceed collateral value.
    uint16 internal constant MAX_LIQUIDATION_THRESHOLD_BPS = 9_000;
    uint16 internal constant MAX_LIQUIDATION_BONUS_BPS = 2_000;
    uint16 internal constant MAX_RESERVE_FACTOR_BPS = 5_000;

    error InvalidMaxLtv(uint16 maxLtvBps);
    error InvalidLiquidationThreshold(uint16 maxLtvBps, uint16 liquidationThresholdBps);
    error InvalidLiquidationBonus(uint16 liquidationBonusBps);
    error InvalidReserveFactor(uint16 reserveFactorBps);
    error UnsafeLiquidationParameters(uint16 liquidationThresholdBps, uint16 liquidationBonusBps);

    RiskParameters private _parameters;

    /// @param maxLtvBps_ Maximum borrow-time loan-to-value, in basis points.
    /// @param liquidationThresholdBps_ Liquidation threshold, in basis points; must exceed max LTV.
    /// @param liquidationBonusBps_ Liquidation bonus, in basis points.
    /// @param reserveFactorBps_ Protocol reserve factor, in basis points.
    /// @param maxDebtPerPerson_ Per-person borrow ceiling in the borrow asset's smallest units; 0 means unlimited.
    constructor(
        uint16 maxLtvBps_,
        uint16 liquidationThresholdBps_,
        uint16 liquidationBonusBps_,
        uint16 reserveFactorBps_,
        uint256 maxDebtPerPerson_
    ) {
        if (maxLtvBps_ == 0) {
            revert InvalidMaxLtv(maxLtvBps_);
        }
        // The liquidation threshold must exceed the maximum LTV for new loans.
        if (liquidationThresholdBps_ <= maxLtvBps_ || liquidationThresholdBps_ > MAX_LIQUIDATION_THRESHOLD_BPS) {
            revert InvalidLiquidationThreshold(maxLtvBps_, liquidationThresholdBps_);
        }
        if (liquidationBonusBps_ > MAX_LIQUIDATION_BONUS_BPS) {
            revert InvalidLiquidationBonus(liquidationBonusBps_);
        }
        if (uint256(liquidationThresholdBps_) * (BPS + uint256(liquidationBonusBps_)) > BPS * BPS) {
            revert UnsafeLiquidationParameters(liquidationThresholdBps_, liquidationBonusBps_);
        }
        if (reserveFactorBps_ > MAX_RESERVE_FACTOR_BPS) {
            revert InvalidReserveFactor(reserveFactorBps_);
        }

        _parameters = RiskParameters({
            maxLtvBps: maxLtvBps_,
            liquidationThresholdBps: liquidationThresholdBps_,
            liquidationBonusBps: liquidationBonusBps_,
            reserveFactorBps: reserveFactorBps_,
            maxDebtPerPerson: maxDebtPerPerson_
        });
    }

    /// @inheritdoc ILendingRiskParameterPolicy
    function riskParameters() external view returns (RiskParameters memory parameters) {
        return _parameters;
    }

    /// @inheritdoc ILendingRiskParameterPolicy
    function maxLtvBps() external view returns (uint16 bps) {
        return _parameters.maxLtvBps;
    }

    /// @inheritdoc ILendingRiskParameterPolicy
    function liquidationThresholdBps() external view returns (uint16 bps) {
        return _parameters.liquidationThresholdBps;
    }

    /// @inheritdoc ILendingRiskParameterPolicy
    function liquidationBonusBps() external view returns (uint16 bps) {
        return _parameters.liquidationBonusBps;
    }

    /// @inheritdoc ILendingRiskParameterPolicy
    function reserveFactorBps() external view returns (uint16 bps) {
        return _parameters.reserveFactorBps;
    }

    /// @inheritdoc ILendingRiskParameterPolicy
    function maxDebtPerPerson() external view returns (uint256 amount) {
        return _parameters.maxDebtPerPerson;
    }
}
