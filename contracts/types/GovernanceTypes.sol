// SPDX-License-Identifier: MIT
pragma solidity 0.9.0;

import {LegislationTypes} from "./LegislationTypes.sol";
import {TreasuryTypes} from "./TreasuryTypes.sol";

/// @title GovernanceTypes
/// @notice Shared enums and structs for the queued governance action lifecycle.
library GovernanceTypes {
    enum ActionType {
        Undefined,
        ModulePointerUpdate,
        PolicyPointerUpdate,
        RegistryRoleChange,
        OfficePermissionChange,
        TreasuryDisbursement,
        TreasuryBudgetApproval,
        CourtOrderExecution,
        EmergencyPause,
        EmergencyUnpause,
        LegislationEnactment,
        LegislationRepeal,
        ModuleRegistration,
        ModuleBundleUpdate
    }

    enum ActionOrigin {
        Undefined,
        Referendum,
        Congress,
        Senate,
        Court,
        Office
    }

    enum ActionState {
        Undefined,
        Queued,
        Canceled,
        Executed,
        Expired
    }

    enum ModuleStatus {
        Undefined,
        Active,
        Deprecated
    }

    enum ModuleClass {
        Undefined,
        Core,
        State,
        Policy,
        Application,
        Authority
    }

    struct ActionRequest {
        ActionType actionType;
        ActionOrigin origin;
        bytes32 originReference;
        bytes32 policyReference;
        bytes32 targetModule;
        bytes payload;
        uint64 requestedExecutionTime;
        uint64 expiresAt;
    }

    struct ModuleUpdatePayload {
        address newModuleAddress;
    }

    /// @notice One module replacement in an atomic upgrade plan.
    struct ModuleUpdate {
        bytes32 moduleId;
        address expectedCurrentAddress;
        address newModuleAddress;
        bytes32 newRuntimeCodeHash;
    }

    /// @notice Immutable plan reference; the plan ID binds its complete contents and evidence.
    struct ModuleBundleUpdatePayload {
        address planRegistry;
        bytes32 planId;
    }

    struct LegislationEnactmentPayload {
        bytes32 measureId;
        LegislationTypes.LegislationTier tier;
        bytes32 textHash;
        bytes32 proposerReference;
        bytes32 enactedByReferendumId;
        bytes32 amendsMeasureId;
    }

    /// @notice Exact Law-tier target and successful public-petition referendum; never arbitrary calldata.
    struct LegislationRepealPayload {
        bytes32 measureId;
        bytes32 referendumId;
    }

    struct TreasuryDisbursementPayload {
        bytes32 requestId;
        bytes32 budgetId;
        address asset;
        address recipient;
        uint256 amount;
        bytes32 noteHash;
    }

    struct TreasuryBudgetApprovalPayload {
        bytes32 budgetId;
        bytes32 officeId;
        TreasuryTypes.DisbursementType disbursementType;
        address asset;
        uint256 allocatedAmount;
        uint64 startsAt;
        uint64 endsAt;
        bytes32 policyReference;
    }

    struct TimelockDelayConfig {
        uint64 moduleGovernanceDelay;
        uint64 treasuryBudgetApprovalDelay;
        uint64 legislationEnactmentDelay;
        uint64 treasuryDisbursementDelay;
        uint64 defaultExecutionWindow;
    }

    struct ActionRecord {
        bytes32 actionId;
        ActionType actionType;
        ActionOrigin origin;
        bytes32 originReference;
        bytes32 policyReference;
        bytes32 targetModule;
        address targetModuleAddress;
        bytes payload;
        uint64 createdAt;
        uint64 earliestExecutionTime;
        uint64 expiresAt;
        ActionState state;
    }

    struct ModuleRecord {
        bytes32 moduleId;
        address moduleAddress;
        ModuleStatus status;
        uint64 activatedAt;
        uint64 lastUpdatedAt;
    }

    /// @dev For queued LegislationEnactment actions only. The timelock has validated the payload.
    function isProtectedEnactment(ActionOrigin origin, bytes memory payload) internal pure returns (bool) {
        if (origin != ActionOrigin.Referendum) return false;
        return LegislationTypes.isConstitutionalTier(abi.decode(payload, (LegislationEnactmentPayload)).tier);
    }

    /// @dev The router and timelock each enforce this allowlist independently.
    function isActionTypeSupported(ActionType actionType) internal pure returns (bool) {
        return actionType == ActionType.ModulePointerUpdate || actionType == ActionType.ModuleBundleUpdate
            || actionType == ActionType.ModuleRegistration || actionType == ActionType.TreasuryBudgetApproval
            || actionType == ActionType.LegislationEnactment || actionType == ActionType.LegislationRepeal
            || actionType == ActionType.TreasuryDisbursement;
    }
}
