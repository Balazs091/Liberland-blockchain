// SPDX-License-Identifier: MIT
pragma solidity 0.8.38;

import {TreasuryTypes} from "../types/TreasuryTypes.sol";
import {OfficeTypes} from "../types/OfficeTypes.sol";

/// @title IOfficeExecutor
/// @notice Interface for explicit office-admin actions and office-origin treasury routing.
interface IOfficeExecutor {
    error BootstrapAlreadyDisabled();
    error BudgetApprovalRequiresReferendum(bytes32 budgetId);
    error InvalidBootstrapAuthority(address authority);
    error ContributionRewardEvidenceRequired(bytes32 requestId);
    error NotBootstrapAuthority(address caller);
    error UnauthorizedOfficeAction(address caller, bytes32 officeId, OfficeTypes.OfficeActionClass actionClass);
    error OfficeActionOfficeMismatch(bytes32 expectedOfficeId, bytes32 actualOfficeId);
    error DistinctPayoutOfficerRequired(bytes32 requestId);
    error UnverifiedPayoutOfficer(address officer);
    error InactiveOfficeRegistry(address registry);
    error PayoutApprovalRequired(bytes32 requestId);
    error StalePayoutAuthorization(bytes32 requestId, address officer);

    event OfficeBootstrapAuthorityDisabled(address indexed disabledBy);

    function bootstrapAuthority() external view returns (address authority);
    function bootstrapCreateOffice(bytes32 officeId, OfficeTypes.OfficeKind kind, string calldata name, address admin)
        external;
    function disableBootstrapAuthority() external;
    function assignClerk(bytes32 officeId, address clerk) external;
    function revokeClerk(bytes32 officeId, address clerk) external;
    function transferOfficeAdmin(bytes32 officeId, address newAdmin) external;
    function renameOffice(bytes32 officeId, string calldata newName) external;
    function setOfficeActive(bytes32 officeId, bool active) external;
    function computeBudgetId(bytes32 officeId, uint256 sequence) external pure returns (bytes32 budgetId);

    function requestBudgetApproval(
        bytes32 officeId,
        bytes32 budgetId,
        TreasuryTypes.DisbursementType disbursementType,
        address asset,
        uint256 allocatedAmount,
        uint64 startsAt,
        uint64 endsAt
    ) external returns (bytes32 actionId);

    function proposePayout(bytes32 officeId, TreasuryTypes.DisbursementRequestInput calldata input) external;
    /// @notice Records a second verified person's approval of the exact immutable payout, including evidence.
    /// @dev Sensitive payouts retain the proposing admin's spending authorization; the second reviewer may be a clerk.
    function approvePayout(bytes32 officeId, bytes32 requestId) external;
    /// @notice Withdraws a proposed payout's approval. The recorded approver or proposer may withdraw it.
    function revokePayoutApproval(bytes32 officeId, bytes32 requestId) external;

    function routePayout(bytes32 officeId, bytes32 requestId) external returns (bytes32 actionId);
    /// @notice Cancels an office payout before execution, including its routed timelock action when already queued.
    function cancelPayout(bytes32 officeId, bytes32 requestId) external;
}
