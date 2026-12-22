// SPDX-License-Identifier: MIT
pragma solidity 0.9.0;

import {ICompanyRegistry} from "../interfaces/ICompanyRegistry.sol";
import {RegistryApproval} from "../base/RegistryApproval.sol";
import {ICompanyRegistryApp} from "../interfaces/ICompanyRegistryApp.sol";
import {IOfficePermissionPolicy} from "../interfaces/IOfficePermissionPolicy.sol";
import {KernelModuleIds} from "../libraries/KernelModuleIds.sol";
import {CompanyTypes} from "../types/CompanyTypes.sol";
import {OfficeTypes} from "../types/OfficeTypes.sol";

/// @title CompanyRegistryApp
/// @notice Anyone can apply to incorporate. A clerk and a separate administrator approve company and share changes.
/// @dev An authorized officer can record a filing without a second approval.
contract CompanyRegistryApp is ICompanyRegistryApp, RegistryApproval {
    ICompanyRegistry private immutable _companyRegistry;

    constructor(
        address companyRegistryAddress,
        address officeRegistryAddress,
        address officePermissionPolicyAddress,
        bytes32 companyRegistryOfficeId_
    )
        RegistryApproval(
            companyRegistryAddress,
            officeRegistryAddress,
            companyRegistryOfficeId_,
            KernelModuleIds.COMPANY_REGISTRY,
            KernelModuleIds.COMPANY_REGISTRY_AUTHORITY
        )
    {
        if (companyRegistryAddress == address(0) || companyRegistryAddress.code.length == 0) {
            revert InvalidCompanyRegistry(companyRegistryAddress);
        }
        if (officeRegistryAddress == address(0) || officeRegistryAddress.code.length == 0) {
            revert InvalidOfficeRegistry(officeRegistryAddress);
        }
        if (officePermissionPolicyAddress == address(0) || officePermissionPolicyAddress.code.length == 0) {
            revert InvalidOfficePermissionPolicy(officePermissionPolicyAddress);
        }
        if (companyRegistryOfficeId_ == bytes32(0)) {
            revert InvalidCompanyRegistryOffice(companyRegistryOfficeId_);
        }

        _companyRegistry = ICompanyRegistry(companyRegistryAddress);
    }

    /// @inheritdoc ICompanyRegistryApp
    function companyRegistry() external view returns (address registryAddress) {
        return address(_companyRegistry);
    }

    /// @inheritdoc ICompanyRegistryApp
    function officeRegistry() external view returns (address registryAddress) {
        return address(_officeRegistry);
    }

    /// @inheritdoc ICompanyRegistryApp
    function officePermissionPolicy() external view returns (address policyAddress) {
        return address(_currentOfficePermissionPolicy());
    }

    /// @inheritdoc ICompanyRegistryApp
    function companyRegistryOfficeId() external view returns (bytes32 officeId) {
        return _registryOfficeId;
    }

    /// @inheritdoc ICompanyRegistryApp
    function submitIncorporation(bytes32 companyId, CompanyTypes.CompanyInput calldata input) external {
        _companyRegistry.submitCompany(companyId, msg.sender, input);
    }

    /// @inheritdoc ICompanyRegistryApp
    function approveCompany(bytes32 companyId, bytes32 registrationNumberHash) external {
        _authorizeDecision(companyId);
        _companyRegistry.approveCompany(companyId, registrationNumberHash);
    }

    /// @inheritdoc ICompanyRegistryApp
    function rejectCompany(bytes32 companyId, bytes32 reasonHash) external {
        _authorizeDecision(companyId);
        _companyRegistry.rejectCompany(companyId, reasonHash);
    }

    /// @inheritdoc ICompanyRegistryApp
    function setCompanyStatus(bytes32 companyId, CompanyTypes.CompanyStatus status, bytes32 reasonHash) external {
        _authorizeDecision(companyId);
        _companyRegistry.setCompanyStatus(companyId, status, reasonHash);
    }

    /// @inheritdoc ICompanyRegistryApp
    function updateCompanyMetadata(bytes32 companyId, bytes32 metadataHash, bytes32 articlesHash) external {
        _authorizeDecision(companyId);
        _companyRegistry.updateCompanyMetadata(companyId, metadataHash, articlesHash);
    }

    /// @inheritdoc ICompanyRegistryApp
    function setDirector(bytes32 companyId, address director, bytes32 roleHash, bool active) external {
        _authorizeDecision(companyId);
        _companyRegistry.setDirector(companyId, director, roleHash, active);
    }

    /// @inheritdoc ICompanyRegistryApp
    function registerShareClass(
        bytes32 companyId,
        bytes32 classId,
        bytes32 metadataHash,
        uint256 authorizedShares,
        uint16 votingWeightBps,
        bool fractional
    ) external {
        _authorizeDecision(companyId);
        _companyRegistry.registerShareClass(
            companyId, classId, metadataHash, authorizedShares, votingWeightBps, fractional
        );
    }

    /// @inheritdoc ICompanyRegistryApp
    function setShareClassStatus(bytes32 companyId, bytes32 classId, bool active) external {
        _authorizeDecision(companyId);
        _companyRegistry.setShareClassStatus(companyId, classId, active);
    }

    /// @inheritdoc ICompanyRegistryApp
    function issueShares(bytes32 companyId, bytes32 classId, address to, uint256 amount, bytes32 documentHash)
        external
    {
        _authorizeDecision(companyId);
        _companyRegistry.issueShares(companyId, classId, to, amount, documentHash);
    }

    /// @inheritdoc ICompanyRegistryApp
    function transferShares(
        bytes32 companyId,
        bytes32 classId,
        address from,
        address to,
        uint256 amount,
        bytes32 documentHash
    ) external {
        _authorizeDecision(companyId);
        _companyRegistry.transferShares(companyId, classId, from, to, amount, documentHash);
    }

    /// @inheritdoc ICompanyRegistryApp
    function burnShares(bytes32 companyId, bytes32 classId, address from, uint256 amount, bytes32 documentHash)
        external
    {
        _authorizeDecision(companyId);
        _companyRegistry.burnShares(companyId, classId, from, amount, documentHash);
    }

    /// @inheritdoc ICompanyRegistryApp
    function recordFiling(bytes32 companyId, bytes32 filingId, CompanyTypes.FilingType filingType, bytes32 documentHash)
        external
    {
        _requireCompanyRegistryOfficeAction(msg.sender);
        _companyRegistry.recordFiling(companyId, filingId, filingType, documentHash, msg.sender);
    }

    function _authorizeDecision(bytes32 companyId) private {
        _requireCompanyRegistryOfficeAction(msg.sender);
        _consumeRecord(companyId);
    }

    function _requireCompanyRegistryOfficeAction(address caller) private view {
        OfficeTypes.OfficeActionClass actionClass = OfficeTypes.OfficeActionClass.ManageCompanyRegistry;
        if (_kernel.getModule(KernelModuleIds.OFFICE_REGISTRY) != address(_officeRegistry)) {
            revert InvalidOfficeRegistry(address(_officeRegistry));
        }
        (OfficeTypes.OfficeKind kind,) = _officeRegistry.getOfficeStatus(_registryOfficeId);
        if (kind != OfficeTypes.OfficeKind.CompanyRegistryOffice) {
            revert InvalidCompanyRegistryOffice(_registryOfficeId);
        }

        OfficeTypes.OfficeRole officeRole = _officeRegistry.roleOf(_registryOfficeId, caller);
        if (!_currentOfficePermissionPolicy().isActionAuthorized(kind, officeRole, actionClass)) {
            revert UnauthorizedCompanyRegistryOfficeAction(caller, _registryOfficeId, actionClass);
        }
    }

    function _currentOfficePermissionPolicy() private view returns (IOfficePermissionPolicy policy) {
        return IOfficePermissionPolicy(_kernel.getModule(KernelModuleIds.OFFICE_PERMISSION_POLICY));
    }
}
