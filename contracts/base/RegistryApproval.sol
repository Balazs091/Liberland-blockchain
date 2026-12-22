// SPDX-License-Identifier: MIT
pragma solidity 0.9.0;

import {IConstitutionKernel} from "../interfaces/IConstitutionKernel.sol";
import {IIdentityRegistry} from "../interfaces/IIdentityRegistry.sol";
import {IKernelModule} from "../interfaces/IKernelModule.sol";
import {IOfficeRegistry} from "../interfaces/IOfficeRegistry.sol";
import {IRegistryApproval, IReviewedRegistry} from "../interfaces/IRegistryApproval.sol";
import {KernelModuleIds} from "../libraries/KernelModuleIds.sol";
import {VerifiedOfficer} from "../libraries/VerifiedOfficer.sol";
import {GovernanceTypes} from "../types/GovernanceTypes.sol";

/// @notice Requires a verified clerk and a different verified administrator for registry decisions.
abstract contract RegistryApproval is IRegistryApproval {
    IConstitutionKernel internal immutable _kernel;
    IOfficeRegistry internal immutable _officeRegistry;
    bytes32 internal immutable _registryOfficeId;

    IReviewedRegistry private immutable _ledger;
    bytes32 private immutable _ledgerId;
    bytes32 private immutable _authorityId;
    mapping(bytes32 actionHash => mapping(bytes32 stateHash => RegistryApprovalRecord)) private _approvals;

    constructor(address ledger, address offices, bytes32 officeId, bytes32 ledgerId, bytes32 authorityId) {
        // Each app reports its own error for an invalid ledger address.
        _kernel = IConstitutionKernel(ledger.code.length == 0 ? address(0) : IKernelModule(ledger).kernel());
        _officeRegistry = IOfficeRegistry(offices);
        _registryOfficeId = officeId;
        _ledger = IReviewedRegistry(ledger);
        _ledgerId = ledgerId;
        _authorityId = authorityId;
    }

    /// @inheritdoc IRegistryApproval
    function registryStateHash(bytes32[] calldata recordIds) public view returns (bytes32 stateHash) {
        if (recordIds.length == 0 || recordIds.length > 16) revert InvalidRegistryApproval();
        for (uint256 i; i < recordIds.length; ++i) {
            stateHash = _includeRecord(stateHash, recordIds[i]);
        }
    }

    /// @inheritdoc IRegistryApproval
    function getRegistryApproval(bytes32 actionHash, bytes32 stateHash)
        external
        view
        returns (RegistryApprovalRecord memory approval)
    {
        return _approvals[actionHash][stateHash];
    }

    /// @inheritdoc IRegistryApproval
    function approveRegistryAction(
        bytes32 actionHash,
        bytes32[] calldata recordIds,
        bytes32 expectedStateHash,
        uint64 expiresAt
    ) external {
        if (
            actionHash == bytes32(0) || expiresAt <= block.timestamp || expiresAt > block.timestamp + 14 days
                || expectedStateHash != registryStateHash(recordIds)
        ) revert InvalidRegistryApproval();
        (IIdentityRegistry identity, uint64 activatedAt) = _registryAuthorityContext();
        if (block.timestamp <= activatedAt) revert InactiveRegistryAuthority();
        (, bytes32 authorization) = _clerkAuthorization(identity, msg.sender, activatedAt);
        _approvals[actionHash][expectedStateHash] = RegistryApprovalRecord(msg.sender, expiresAt, authorization);
        emit RegistryActionApproved(actionHash, expectedStateHash, msg.sender, expiresAt);
    }

    /// @inheritdoc IRegistryApproval
    function withdrawRegistryApproval(bytes32 actionHash, bytes32 stateHash) external {
        if (_approvals[actionHash][stateHash].clerk != msg.sender) {
            revert MissingRegistryApproval(actionHash, stateHash);
        }
        delete _approvals[actionHash][stateHash];
        emit RegistryApprovalWithdrawn(actionHash, stateHash, msg.sender);
    }

    function _includeRecord(bytes32 prior, bytes32 recordId) internal view returns (bytes32) {
        return keccak256(abi.encode(prior, recordId, _ledger.reviewRevision(recordId)));
    }

    function _consumeRecord(bytes32 recordId) internal {
        _consumeRegistryApproval(_includeRecord(bytes32(0), recordId));
    }

    function _consumeRegistryApproval(bytes32 stateHash) internal {
        if (!_officeRegistry.isOfficeAdmin(_registryOfficeId, msg.sender)) revert InvalidRegistryOfficer(msg.sender);
        bytes32 actionHash = keccak256(msg.data);
        RegistryApprovalRecord memory approval = _approvals[actionHash][stateHash];
        if (approval.expiresAt <= block.timestamp) revert MissingRegistryApproval(actionHash, stateHash);

        (IIdentityRegistry identity, uint64 activatedAt) = _registryAuthorityContext();
        (bytes32 clerkId, bytes32 authorization) = _clerkAuthorization(identity, approval.clerk, activatedAt);
        if (authorization != approval.authorizationHash) revert StaleRegistryApproval(approval.clerk);
        bytes32 adminId = VerifiedOfficer.personId(identity, msg.sender);
        if (adminId == bytes32(0) || adminId == clerkId) revert InvalidRegistryOfficer(msg.sender);

        delete _approvals[actionHash][stateHash];
        emit RegistryApprovalUsed(actionHash, stateHash, approval.clerk, msg.sender);
    }

    function _clerkAuthorization(IIdentityRegistry identity, address clerk, uint64 activatedAt)
        private
        view
        returns (bytes32 personId, bytes32 authorization)
    {
        if (!_officeRegistry.isOfficeClerk(_registryOfficeId, clerk)) revert InvalidRegistryOfficer(clerk);
        personId = VerifiedOfficer.personId(identity, clerk);
        if (personId == bytes32(0)) revert InvalidRegistryOfficer(clerk);
        authorization = _clerkCommitment(identity, clerk, personId, activatedAt);
    }

    function _clerkCommitment(IIdentityRegistry identity, address clerk, bytes32 personId, uint64 activatedAt)
        internal
        view
        returns (bytes32)
    {
        return keccak256(
            abi.encode(
                _officeRegistry.authorizationId(_registryOfficeId, clerk),
                address(identity),
                personId,
                identity.electorateRevisionOf(personId),
                activatedAt
            )
        );
    }

    // Approvals start after the latest activation. Restoring an old module cannot revive an earlier approval.
    function _registryAuthorityContext() internal view returns (IIdentityRegistry identity, uint64 activatedAt) {
        GovernanceTypes.ModuleRecord memory authority = _kernel.getModuleRecord(_authorityId);
        GovernanceTypes.ModuleRecord memory ledger = _kernel.getModuleRecord(_ledgerId);
        GovernanceTypes.ModuleRecord memory office = _kernel.getModuleRecord(KernelModuleIds.OFFICE_REGISTRY);
        if (
            authority.moduleAddress != address(this) || ledger.moduleAddress != address(_ledger)
                || office.moduleAddress != address(_officeRegistry)
        ) revert InactiveRegistryAuthority();

        GovernanceTypes.ModuleRecord memory identities = _kernel.getModuleRecord(KernelModuleIds.IDENTITY_REGISTRY);
        identity = IIdentityRegistry(identities.moduleAddress);
        activatedAt = authority.activatedAt;
        if (ledger.activatedAt > activatedAt) activatedAt = ledger.activatedAt;
        if (office.activatedAt > activatedAt) activatedAt = office.activatedAt;
        if (identities.activatedAt > activatedAt) activatedAt = identities.activatedAt;
        uint64 policyAt = _kernel.getModuleRecord(KernelModuleIds.OFFICE_PERMISSION_POLICY).activatedAt;
        if (policyAt > activatedAt) activatedAt = policyAt;
        if (_ledgerId == KernelModuleIds.LAND_REGISTRY) {
            uint64 partyAt = _kernel.getModuleRecord(KernelModuleIds.LAND_PARTY_POLICY).activatedAt;
            if (partyAt > activatedAt) activatedAt = partyAt;
        }
    }
}
