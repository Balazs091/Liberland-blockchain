// SPDX-License-Identifier: MIT
pragma solidity 0.9.0;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {ReentrancyGuardTransient} from "@openzeppelin/contracts/utils/ReentrancyGuardTransient.sol";

import {KernelModule} from "../base/KernelModule.sol";
import {IMinistryTreasury} from "../interfaces/IMinistryTreasury.sol";
import {IOfficeRegistry} from "../interfaces/IOfficeRegistry.sol";
import {IUSDCLendingPoolApp} from "../interfaces/IUSDCLendingPoolApp.sol";
import {KernelModuleIds} from "../libraries/KernelModuleIds.sol";
import {OfficeTypes} from "../types/OfficeTypes.sol";

/// @title MinistryTreasury
/// @notice Holds ERC20 balances by office ID. Congress authorizes funding through its decision app.
///         Office admins can spend, set daily clerk limits and supply or withdraw stablecoins in the lending pool.
/// @dev OfficeRegistry determines each caller's current role. New offices can use the same treasury.
contract MinistryTreasury is KernelModule, ReentrancyGuardTransient, IMinistryTreasury {
    using SafeERC20 for IERC20;

    struct DailySpend {
        uint64 day;
        uint256 spent;
    }

    mapping(bytes32 officeId => mapping(address asset => uint256 balance)) private _balances;
    mapping(bytes32 officeId => mapping(address pool => uint256 shares)) private _poolShares;
    mapping(bytes32 officeId => mapping(address asset => uint256 dailyLimit)) private _clerkDailyLimit;
    mapping(bytes32 officeId => mapping(address clerk => mapping(address asset => DailySpend spend))) private
        _clerkSpend;

    constructor(address kernelAddress) KernelModule(kernelAddress) {}

    /// @inheritdoc IMinistryTreasury
    function balanceOf(bytes32 officeId, address asset) external view returns (uint256 amount) {
        return _balances[officeId][asset];
    }

    /// @inheritdoc IMinistryTreasury
    function poolSharesOf(bytes32 officeId) external view returns (uint256 shares) {
        return _poolShares[officeId][address(_lendingPool())];
    }

    /// @inheritdoc IMinistryTreasury
    function poolSharesAt(bytes32 officeId, address pool) external view returns (uint256 shares) {
        return _poolShares[officeId][pool];
    }

    /// @inheritdoc IMinistryTreasury
    function clerkDailyLimit(bytes32 officeId, address asset) external view returns (uint256 dailyLimit) {
        return _clerkDailyLimit[officeId][asset];
    }

    /// @inheritdoc IMinistryTreasury
    function clerkSpentToday(bytes32 officeId, address clerk, address asset) external view returns (uint256 amount) {
        DailySpend storage record = _clerkSpend[officeId][clerk][asset];
        return record.day == _currentDay() ? record.spent : 0;
    }

    /// @inheritdoc IMinistryTreasury
    function fund(bytes32 officeId, address asset, address from, uint256 amount) external nonReentrant {
        if (
            msg.sender != _kernel.getModule(KernelModuleIds.MINISTRY_TREASURY_FUNDING_AUTHORITY)
                || msg.sender != _kernel.getModule(KernelModuleIds.DECISION_APP)
        ) {
            revert UnauthorizedFundingAuthority(msg.sender);
        }
        _requireAsset(asset);
        _requireAmount(amount);
        if (from == address(0)) {
            revert InvalidRecipient(from);
        }
        _requireActiveOffice(officeId);

        // DecisionApp checks consent for the decision. The treasury accepts only a matching finite allowance.
        IERC20 token = IERC20(asset);
        uint256 approved = token.allowance(from, address(this));
        if (approved != amount || approved == type(uint256).max) revert InvalidFundingAllowance(amount, approved);

        uint256 balanceBefore = token.balanceOf(address(this));
        token.safeTransferFrom(from, address(this), amount);
        uint256 received = token.balanceOf(address(this)) - balanceBefore;
        if (received != amount) {
            revert UnexpectedAssetAmount(amount, received);
        }

        _balances[officeId][asset] += received;

        emit MinistryFunded(officeId, asset, received, from, uint64(block.timestamp));
    }

    /// @inheritdoc IMinistryTreasury
    function setClerkDailyLimit(bytes32 officeId, address asset, uint256 dailyLimit) external {
        _requireAsset(asset);
        _requireMinister(officeId, msg.sender);

        _clerkDailyLimit[officeId][asset] = dailyLimit;

        emit ClerkDailyLimitSet(officeId, asset, dailyLimit, msg.sender, uint64(block.timestamp));
    }

    /// @inheritdoc IMinistryTreasury
    function spend(bytes32 officeId, address asset, address recipient, uint256 amount) external nonReentrant {
        _requireAsset(asset);
        _requireAmount(amount);
        if (recipient == address(0)) {
            revert InvalidRecipient(recipient);
        }

        // Daily limits apply to clerks only, separately for each asset.
        OfficeTypes.OfficeRole role = _resolveActiveOfficeRole(officeId, msg.sender);
        if (role == OfficeTypes.OfficeRole.Clerk) {
            _consumeClerkDailyAllowance(officeId, msg.sender, asset, amount);
        }

        uint256 balance = _balances[officeId][asset];
        if (balance < amount) {
            revert InsufficientMinistryBalance(officeId, asset, balance, amount);
        }

        _balances[officeId][asset] = balance - amount;
        IERC20 token = IERC20(asset);
        uint256 recipientBalanceBefore = token.balanceOf(recipient);
        token.safeTransfer(recipient, amount);
        uint256 received = token.balanceOf(recipient) - recipientBalanceBefore;
        if (received != amount) {
            revert UnexpectedAssetAmount(amount, received);
        }

        emit MinistrySpent(officeId, asset, recipient, amount, msg.sender, uint64(block.timestamp));
    }

    /// @inheritdoc IMinistryTreasury
    function supplyToPool(bytes32 officeId, uint256 amount) external nonReentrant returns (uint256 shares) {
        _requireAmount(amount);
        _requireMinister(officeId, msg.sender);

        IUSDCLendingPoolApp pool = _lendingPool();
        address asset = pool.usdc();

        uint256 balance = _balances[officeId][asset];
        if (balance < amount) {
            revert InsufficientMinistryBalance(officeId, asset, balance, amount);
        }

        _balances[officeId][asset] = balance - amount;
        IERC20(asset).forceApprove(address(pool), amount);
        shares = pool.deposit(amount, address(this));
        _poolShares[officeId][address(pool)] += shares;

        emit MinistrySuppliedToPool(officeId, address(pool), amount, shares, uint64(block.timestamp));
    }

    /// @inheritdoc IMinistryTreasury
    function withdrawFromPool(bytes32 officeId, uint256 amount) external nonReentrant returns (uint256 shares) {
        _requireAmount(amount);
        _requireMinister(officeId, msg.sender);

        return _withdrawFromPool(officeId, _lendingPool(), amount);
    }

    /// @inheritdoc IMinistryTreasury
    function withdrawFromPoolAt(bytes32 officeId, address pool, uint256 amount)
        external
        nonReentrant
        returns (uint256 shares)
    {
        _requireAmount(amount);
        _requireMinister(officeId, msg.sender);

        return _withdrawFromPool(officeId, IUSDCLendingPoolApp(pool), amount);
    }

    function _withdrawFromPool(bytes32 officeId, IUSDCLendingPoolApp pool, uint256 amount)
        private
        returns (uint256 shares)
    {
        address poolAddress = address(pool);
        uint256 officeShares = _poolShares[officeId][poolAddress];
        if (officeShares == 0) {
            revert NoMinistryPoolShares(officeId, poolAddress);
        }

        address asset = pool.usdc();

        uint256 balanceBefore = IERC20(asset).balanceOf(address(this));
        shares = pool.withdraw(amount, address(this));

        if (officeShares < shares) {
            revert InsufficientMinistryPoolShares(officeId, poolAddress, officeShares, shares);
        }
        _poolShares[officeId][poolAddress] = officeShares - shares;

        uint256 received = IERC20(asset).balanceOf(address(this)) - balanceBefore;
        _balances[officeId][asset] += received;

        emit MinistryWithdrewFromPool(officeId, poolAddress, received, shares, uint64(block.timestamp));
    }

    /// Spending resets at midnight UTC for each clerk and asset.
    function _consumeClerkDailyAllowance(bytes32 officeId, address clerk, address asset, uint256 amount) private {
        uint256 dailyLimit = _clerkDailyLimit[officeId][asset];
        uint64 today = _currentDay();
        DailySpend storage record = _clerkSpend[officeId][clerk][asset];

        uint256 spentToday = record.day == today ? record.spent : 0;
        uint256 newSpent = spentToday + amount;
        if (newSpent > dailyLimit) {
            revert ClerkDailyLimitExceeded(officeId, clerk, asset, spentToday, dailyLimit, amount);
        }

        record.day = today;
        record.spent = newSpent;
    }

    function _resolveActiveOfficeRole(bytes32 officeId, address caller)
        private
        view
        returns (OfficeTypes.OfficeRole role)
    {
        role = _requireActiveOffice(officeId).roleOf(officeId, caller);
        if (role == OfficeTypes.OfficeRole.None) {
            revert UnauthorizedMinistryCaller(officeId, caller);
        }
    }

    function _requireMinister(bytes32 officeId, address caller) private view {
        if (_resolveActiveOfficeRole(officeId, caller) != OfficeTypes.OfficeRole.Admin) {
            revert UnauthorizedMinistryCaller(officeId, caller);
        }
    }

    function _requireActiveOffice(bytes32 officeId) private view returns (IOfficeRegistry registry) {
        registry = IOfficeRegistry(_kernel.getModule(KernelModuleIds.OFFICE_REGISTRY));
        (OfficeTypes.OfficeKind kind, bool active) = registry.getOfficeStatus(officeId);
        if (kind == OfficeTypes.OfficeKind.Undefined || !active) {
            revert InvalidMinistryOffice(officeId);
        }
    }

    function _lendingPool() private view returns (IUSDCLendingPoolApp pool) {
        return IUSDCLendingPoolApp(_kernel.getModule(KernelModuleIds.USDC_LENDING_POOL_APP));
    }

    function _currentDay() private view returns (uint64 day) {
        return uint64(block.timestamp / 1 days);
    }

    function _requireAsset(address asset) private view {
        if (asset == address(0) || asset.code.length == 0) {
            revert InvalidAsset(asset);
        }
    }

    function _requireAmount(uint256 amount) private pure {
        if (amount == 0) {
            revert InvalidAmount(amount);
        }
    }
}
