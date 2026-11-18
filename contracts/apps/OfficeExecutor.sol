// SPDX-License-Identifier: MIT
pragma solidity 0.8.38;

import {IGovernanceRouter} from "../interfaces/IGovernanceRouter.sol";
import {IActionTimelock} from "../interfaces/IActionTimelock.sol";
import {IConstitutionKernel} from "../interfaces/IConstitutionKernel.sol";
import {IOfficeExecutor} from "../interfaces/IOfficeExecutor.sol";
import {IOfficePermissionPolicy} from "../interfaces/IOfficePermissionPolicy.sol";
import {IOfficeRegistry} from "../interfaces/IOfficeRegistry.sol";
import {IIdentityRegistry} from "../interfaces/IIdentityRegistry.sol";
import {IPayoutQueue} from "../interfaces/IPayoutQueue.sol";
import {ITreasurySpendingPolicy} from "../interfaces/ITreasurySpendingPolicy.sol";
import {GovernanceTypes} from "../types/GovernanceTypes.sol";
import {OfficeTypes} from "../types/OfficeTypes.sol";
import {TreasuryTypes} from "../types/TreasuryTypes.sol";
import {VerifiedOfficer} from "../libraries/VerifiedOfficer.sol";
import {KernelModuleIds} from "../libraries/KernelModuleIds.sol";

/// @title OfficeExecutor
/// @notice Explicit office-role executor for office administration and treasury payout routing.
contract OfficeExecutor is IOfficeExecutor {
    IConstitutionKernel private immutable _kernel;
    IOfficeRegistry private immutable _officeRegistry;
    IPayoutQueue private immutable _payoutQueue;
    IGovernanceRouter private immutable _governanceRouter;

    address private _bootstrapAuthority;

    constructor(
        address officeRegistryAddress,
        address officePermissionPolicyAddress,
        address treasurySpendingPolicyAddress,
        address payoutQueueAddress,
        address governanceRouterAddress,
        address bootstrapAuthority_
    ) {
        if (officeRegistryAddress == address(0) || officeRegistryAddress.code.length == 0) {
            revert InvalidBootstrapAuthority(officeRegistryAddress);
        }
        if (officePermissionPolicyAddress == address(0) || officePermissionPolicyAddress.code.length == 0) {
            revert InvalidBootstrapAuthority(officePermissionPolicyAddress);
        }
        if (treasurySpendingPolicyAddress == address(0) || treasurySpendingPolicyAddress.code.length == 0) {
            revert InvalidBootstrapAuthority(treasurySpendingPolicyAddress);
        }
        if (payoutQueueAddress == address(0) || payoutQueueAddress.code.length == 0) {
            revert InvalidBootstrapAuthority(payoutQueueAddress);
        }
        if (governanceRouterAddress == address(0) || governanceRouterAddress.code.length == 0) {
            revert InvalidBootstrapAuthority(governanceRouterAddress);
        }
        if (bootstrapAuthority_ == address(0)) {
            revert InvalidBootstrapAuthority(bootstrapAuthority_);
        }

        _kernel = IConstitutionKernel(IGovernanceRouter(governanceRouterAddress).kernel());
        _officeRegistry = IOfficeRegistry(officeRegistryAddress);
        _payoutQueue = IPayoutQueue(payoutQueueAddress);
        _governanceRouter = IGovernanceRouter(governanceRouterAddress);
        _bootstrapAuthority = bootstrapAuthority_;
    }

    /// @inheritdoc IOfficeExecutor
    function bootstrapAuthority() external view returns (address authority) {
        return _bootstrapAuthority;
    }

    /// @inheritdoc IOfficeExecutor
    function bootstrapCreateOffice(bytes32 officeId, OfficeTypes.OfficeKind kind, string calldata name, address admin)
        external
    {
        _requireBootstrapAuthority(msg.sender);
        _requireCurrentOfficeRegistry();
        _officeRegistry.registerOffice(officeId, kind, name, admin);
    }

    /// @inheritdoc IOfficeExecutor
    function disableBootstrapAuthority() external {
        _requireBootstrapAuthority(msg.sender);
        _bootstrapAuthority = address(0);

        emit OfficeBootstrapAuthorityDisabled(msg.sender);
    }

    /// @inheritdoc IOfficeExecutor
    function assignClerk(bytes32 officeId, address clerk) external {
        _authorizeOfficeAction(officeId, msg.sender, OfficeTypes.OfficeActionClass.ManageClerks);
        _officeRegistry.setClerkStatus(officeId, clerk, true);
    }

    /// @inheritdoc IOfficeExecutor
    function revokeClerk(bytes32 officeId, address clerk) external {
        _authorizeOfficeAction(officeId, msg.sender, OfficeTypes.OfficeActionClass.ManageClerks);
        _officeRegistry.setClerkStatus(officeId, clerk, false);
    }

    /// @inheritdoc IOfficeExecutor
    function transferOfficeAdmin(bytes32 officeId, address newAdmin) external {
        _authorizeOfficeAction(officeId, msg.sender, OfficeTypes.OfficeActionClass.TransferAdmin);
        _officeRegistry.transferOfficeAdmin(officeId, newAdmin);
    }

    /// @inheritdoc IOfficeExecutor
    function renameOffice(bytes32 officeId, string calldata newName) external {
        _authorizeOfficeAdminIncludingInactive(officeId, msg.sender, OfficeTypes.OfficeActionClass.ManageOfficeMetadata);
        _officeRegistry.renameOffice(officeId, newName);
    }

    /// @inheritdoc IOfficeExecutor
    function setOfficeActive(bytes32 officeId, bool active) external {
        _authorizeOfficeAdminIncludingInactive(officeId, msg.sender, OfficeTypes.OfficeActionClass.SetOfficeActive);
        _officeRegistry.setOfficeActive(officeId, active);
    }

    /// @inheritdoc IOfficeExecutor
    function computeBudgetId(bytes32 officeId, uint256 sequence) external pure returns (bytes32 budgetId) {
        return keccak256(abi.encode("budget-envelope", officeId, sequence));
    }

    /// @inheritdoc IOfficeExecutor
    function requestBudgetApproval(
        bytes32,
        bytes32 budgetId,
        TreasuryTypes.DisbursementType,
        address,
        uint256,
        uint64,
        uint64
    ) external pure returns (bytes32) {
        revert BudgetApprovalRequiresReferendum(budgetId);
    }

    /// @inheritdoc IOfficeExecutor
    function proposePayout(bytes32 officeId, TreasuryTypes.DisbursementRequestInput calldata input) external {
        (, OfficeTypes.OfficeRole officeRole) =
            _authorizeOfficeAction(officeId, msg.sender, OfficeTypes.OfficeActionClass.ProposePayout);

        if (input.officeId != officeId) {
            revert OfficeActionOfficeMismatch(officeId, input.officeId);
        }
        ITreasurySpendingPolicy spendingPolicy = _currentTreasurySpendingPolicy();
        if (!spendingPolicy.isPayoutAllowed(officeId, officeRole, input.disbursementType, input.asset, input.amount)) {
            revert UnauthorizedOfficeAction(msg.sender, officeId, OfficeTypes.OfficeActionClass.ProposePayout);
        }
        if (
            input.disbursementType == TreasuryTypes.DisbursementType.ContributionReward
                && (input.noteHash == bytes32(0) || bytes(input.noteURI).length == 0)
        ) {
            revert ContributionRewardEvidenceRequired(input.requestId);
        }

        TreasuryTypes.DisbursementRequestInput memory normalizedInput = TreasuryTypes.DisbursementRequestInput({
            requestId: input.requestId,
            budgetId: input.budgetId,
            officeId: input.officeId,
            disbursementType: input.disbursementType,
            asset: input.asset,
            recipient: input.recipient,
            amount: input.amount,
            policyReference: spendingPolicy.computePolicyReference(
                officeId, officeRole, input.disbursementType, input.asset, input.amount
            ),
            noteHash: input.noteHash,
            noteURI: input.noteURI
        });

        (, bytes32 authorizationId) = _payoutOfficerAuthorization(officeId, msg.sender);
        _payoutQueue.proposePayout(
            normalizedInput,
            uint64(block.timestamp)
                + spendingPolicy.minimumQueueDelay(
                    officeId, officeRole, input.disbursementType, input.asset, input.amount
                ),
            msg.sender,
            authorizationId
        );
    }

    /// @inheritdoc IOfficeExecutor
    function approvePayout(bytes32 officeId, bytes32 requestId) external {
        _authorizeOfficeAction(officeId, msg.sender, OfficeTypes.OfficeActionClass.RoutePayout);
        TreasuryTypes.DisbursementRequest memory request = _payoutQueue.getDisbursementRequest(requestId);
        if (request.officeId != officeId) revert OfficeActionOfficeMismatch(officeId, request.officeId);
        bytes32 authorizationId = _reviewPayoutOfficers(request, msg.sender);
        _payoutQueue.setPayoutApproval(requestId, msg.sender, authorizationId);
    }

    /// @inheritdoc IOfficeExecutor
    function revokePayoutApproval(bytes32 officeId, bytes32 requestId) external {
        TreasuryTypes.DisbursementRequest memory request = _payoutQueue.getDisbursementRequest(requestId);
        if (request.officeId != officeId) revert OfficeActionOfficeMismatch(officeId, request.officeId);
        if (msg.sender != request.approver && msg.sender != request.proposer) revert PayoutApprovalRequired(requestId);
        _payoutQueue.setPayoutApproval(requestId, address(0), bytes32(0));
    }

    /// @inheritdoc IOfficeExecutor
    function routePayout(bytes32 officeId, bytes32 requestId) external returns (bytes32 actionId) {
        _authorizeOfficeAction(officeId, msg.sender, OfficeTypes.OfficeActionClass.RoutePayout);

        TreasuryTypes.DisbursementRequest memory request = _payoutQueue.getDisbursementRequest(requestId);
        if (request.officeId != officeId) {
            revert OfficeActionOfficeMismatch(officeId, request.officeId);
        }
        if (request.approver == address(0)) revert PayoutApprovalRequired(requestId);
        _authorizeOfficeAction(officeId, request.approver, OfficeTypes.OfficeActionClass.RoutePayout);
        if (_reviewPayoutOfficers(request, request.approver) != request.approverAuthorizationId) {
            revert StalePayoutAuthorization(requestId, request.approver);
        }

        GovernanceTypes.TreasuryDisbursementPayload memory payload = _payoutQueue.prepareRouting(requestId);

        actionId = _governanceRouter.routeAction(
            GovernanceTypes.ActionRequest({
                actionType: GovernanceTypes.ActionType.TreasuryDisbursement,
                origin: GovernanceTypes.ActionOrigin.Office,
                originReference: officeId,
                policyReference: request.policyReference,
                targetModule: KernelModuleIds.TREASURY_VAULT,
                payload: abi.encode(payload),
                requestedExecutionTime: 0,
                expiresAt: 0
            })
        );

        _payoutQueue.confirmRouted(requestId, actionId);
    }

    function _reviewPayoutOfficers(TreasuryTypes.DisbursementRequest memory request, address approver)
        private
        view
        returns (bytes32)
    {
        (, OfficeTypes.OfficeRole role) =
            _authorizeOfficeAction(request.officeId, request.proposer, OfficeTypes.OfficeActionClass.ProposePayout);
        (bytes32 proposerPerson, bytes32 proposerId) = _payoutOfficerAuthorization(request.officeId, request.proposer);
        if (proposerId != request.proposerAuthorizationId) {
            revert StalePayoutAuthorization(request.requestId, request.proposer);
        }
        ITreasurySpendingPolicy policy = _currentTreasurySpendingPolicy();
        if (
            !policy.isPayoutAllowed(request.officeId, role, request.disbursementType, request.asset, request.amount)
                || request.policyReference
                    != policy.computePolicyReference(
                        request.officeId, role, request.disbursementType, request.asset, request.amount
                    )
        ) {
            revert StalePayoutAuthorization(request.requestId, request.proposer);
        }
        (bytes32 approverPerson, bytes32 approverId) = _payoutOfficerAuthorization(request.officeId, approver);
        if (proposerPerson == approverPerson) revert DistinctPayoutOfficerRequired(request.requestId);
        return approverId;
    }

    function _payoutOfficerAuthorization(bytes32 officeId, address officer)
        private
        view
        returns (bytes32 personId, bytes32 authorizationId)
    {
        IIdentityRegistry registry = IIdentityRegistry(_kernel.getModule(KernelModuleIds.IDENTITY_REGISTRY));
        personId = VerifiedOfficer.personId(registry, officer);
        if (personId == bytes32(0)) revert UnverifiedPayoutOfficer(officer);
        authorizationId = keccak256(abi.encode(registry, personId, _officeRegistry.authorizationId(officeId, officer)));
    }

    /// @inheritdoc IOfficeExecutor
    function cancelPayout(bytes32 officeId, bytes32 requestId) external {
        _authorizeOfficeAction(officeId, msg.sender, OfficeTypes.OfficeActionClass.CancelPayout);

        TreasuryTypes.DisbursementRequest memory request = _payoutQueue.getDisbursementRequest(requestId);
        if (request.officeId != officeId) {
            revert OfficeActionOfficeMismatch(officeId, request.officeId);
        }

        if (request.state == TreasuryTypes.DisbursementState.Queued) {
            IActionTimelock timelock = IActionTimelock(_kernel.getModule(KernelModuleIds.ACTION_TIMELOCK));
            if (timelock.getActionState(request.actionId) == GovernanceTypes.ActionState.Canceled) {
                // Preserve the external veto outcome and release its budget without attempting cancellation twice.
                _payoutQueue.syncPayoutState(requestId);
                return;
            }
            _governanceRouter.cancelAction(request.actionId);
        }
        _payoutQueue.cancelPayout(requestId);
    }

    function _authorizeOfficeAction(bytes32 officeId, address caller, OfficeTypes.OfficeActionClass actionClass)
        private
        view
        returns (OfficeTypes.OfficeRecord memory officeRecord, OfficeTypes.OfficeRole officeRole)
    {
        _requireCurrentOfficeRegistry();
        officeRecord = _officeRegistry.getOfficeRecord(officeId);
        officeRole = _officeRegistry.roleOf(officeId, caller);

        if (
            officeRecord.officeId == bytes32(0) || !officeRecord.active
                || !_currentOfficePermissionPolicy().isActionAuthorized(officeRecord.kind, officeRole, actionClass)
        ) {
            revert UnauthorizedOfficeAction(caller, officeId, actionClass);
        }
    }

    function _authorizeOfficeAdminIncludingInactive(
        bytes32 officeId,
        address caller,
        OfficeTypes.OfficeActionClass actionClass
    ) private view {
        _requireCurrentOfficeRegistry();
        OfficeTypes.OfficeRecord memory officeRecord = _officeRegistry.getOfficeRecord(officeId);
        if (
            officeRecord.officeId == bytes32(0) || !_officeRegistry.isOfficeAdminAppointment(officeId, caller)
                || !_currentOfficePermissionPolicy()
                    .isActionAuthorized(officeRecord.kind, OfficeTypes.OfficeRole.Admin, actionClass)
        ) {
            revert UnauthorizedOfficeAction(caller, officeId, actionClass);
        }
    }

    function _requireCurrentOfficeRegistry() private view {
        if (_kernel.getModule(KernelModuleIds.OFFICE_REGISTRY) != address(_officeRegistry)) {
            revert InactiveOfficeRegistry(address(_officeRegistry));
        }
    }

    function _requireBootstrapAuthority(address caller) private view {
        if (_bootstrapAuthority == address(0)) {
            revert BootstrapAlreadyDisabled();
        }
        if (caller != _bootstrapAuthority) {
            revert NotBootstrapAuthority(caller);
        }
    }

    function _currentOfficePermissionPolicy() private view returns (IOfficePermissionPolicy policy) {
        return IOfficePermissionPolicy(_kernel.getModule(KernelModuleIds.OFFICE_PERMISSION_POLICY));
    }

    function _currentTreasurySpendingPolicy() private view returns (ITreasurySpendingPolicy policy) {
        return ITreasurySpendingPolicy(_kernel.getModule(KernelModuleIds.TREASURY_SPENDING_POLICY));
    }
}
