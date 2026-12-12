// SPDX-License-Identifier: MIT
pragma solidity 0.9.0;

import {IConstitutionKernel} from "../interfaces/IConstitutionKernel.sol";
import {IKernelModule} from "../interfaces/IKernelModule.sol";
import {KernelModuleIds} from "../libraries/KernelModuleIds.sol";

/// @title KernelModule
/// @notice Validates the kernel address at construction and exposes it through IKernelModule.
/// @dev The immutable kernel address occupies no storage slot.
abstract contract KernelModule is IKernelModule {
    IConstitutionKernel internal immutable _kernel;

    /// @param kernelAddress The canonical kernel registry address.
    constructor(address kernelAddress) {
        if (kernelAddress == address(0) || kernelAddress.code.length == 0) {
            revert IConstitutionKernel.InvalidModuleAddress(bytes32(0), kernelAddress);
        }

        _kernel = IConstitutionKernel(kernelAddress);
    }

    /// @inheritdoc IKernelModule
    function kernel() external view returns (address kernelAddress) {
        return address(_kernel);
    }

    /// @notice Returns whether `caller` is the module currently registered under `moduleId`.
    /// @dev A failed lookup returns false so callers can check another allowed authority. Use
    ///      `_kernel.getModule` directly when a missing registration must revert.
    /// @param moduleId The kernel module identifier to resolve.
    /// @param caller The address to compare against the resolved module.
    /// @return authorized Whether `caller` equals the resolved module address.
    function _isModuleCaller(bytes32 moduleId, address caller) internal view returns (bool authorized) {
        try _kernel.getModule(moduleId) returns (address moduleAddress) {
            return caller == moduleAddress;
        } catch {
            return false;
        }
    }

    /// @notice Returns whether the caller is the setup authority during bootstrap.
    /// @dev Disabling bootstrap closes this fallback even if the setup authority remains registered.
    function _isActiveSetupAuthority(address caller) internal view returns (bool authorized) {
        return
            _kernel.bootstrapAuthority() != address(0)
                && _isModuleCaller(KernelModuleIds.INITIAL_SETUP_AUTHORITY, caller);
    }
}
