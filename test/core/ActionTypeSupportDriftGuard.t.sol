// SPDX-License-Identifier: MIT
pragma solidity 0.9.0;

import {Test} from "forge-std/Test.sol";

import {ActionTimelock} from "../../contracts/core/ActionTimelock.sol";
import {ConstitutionKernel} from "../../contracts/core/ConstitutionKernel.sol";
import {GovernanceRouter} from "../../contracts/core/GovernanceRouter.sol";
import {SenatePowersPolicy} from "../../contracts/policies/SenatePowersPolicy.sol";
import {GovernanceTypes} from "../../contracts/types/GovernanceTypes.sol";

/// @title ActionTypeSupportDriftGuardTest
/// @notice Checks that the router, timelock and Senate cancellation policy support the same action types.
contract ActionTypeSupportDriftGuardTest is Test {
    ActionTimelock internal timelock;
    ConstitutionKernel internal kernel;
    GovernanceRouter internal router;
    SenatePowersPolicy internal senatePowersPolicy;

    function setUp() public {
        kernel = new ConstitutionKernel(address(this));
        timelock = new ActionTimelock(address(kernel), _defaultDelayConfig());
        router = new GovernanceRouter(address(kernel), address(this));
        senatePowersPolicy = new SenatePowersPolicy(2, 3 days);
    }

    /// @notice Compare every enum value with the expected list, including unsupported actions.
    function test_ActionTypeSupportSets_StayIdenticalAcrossRouterTimelockAndSenate() public view {
        uint256 highestActionType = uint256(type(GovernanceTypes.ActionType).max);

        uint256 supportedSeen;
        for (uint256 raw = 0; raw <= highestActionType; ++raw) {
            GovernanceTypes.ActionType actionType = GovernanceTypes.ActionType(raw);
            bool expected = _isCanonicallySupported(actionType);

            assertEq(router.isActionTypeSupported(actionType), expected, "router support drifted");
            assertEq(timelock.isActionTypeSupported(actionType), expected, "timelock support drifted");
            assertEq(_senateCancelAllowed(actionType), expected, "senate cancellation set drifted");

            if (expected) {
                supportedSeen += 1;
            }
        }

        // Seven bounded types, including indivisible module-upgrade plans.
        assertEq(supportedSeen, 7, "canonical supported-set cardinality changed");
        assertFalse(_isCanonicallySupported(GovernanceTypes.ActionType.Undefined), "Undefined must never be supported");
    }

    /// @dev Keep this list independent of the shared router and timelock allowlist.
    function _isCanonicallySupported(GovernanceTypes.ActionType actionType) private pure returns (bool supported) {
        return actionType == GovernanceTypes.ActionType.ModulePointerUpdate
            || actionType == GovernanceTypes.ActionType.ModuleBundleUpdate
            || actionType == GovernanceTypes.ActionType.ModuleRegistration
            || actionType == GovernanceTypes.ActionType.TreasuryBudgetApproval
            || actionType == GovernanceTypes.ActionType.LegislationEnactment
            || actionType == GovernanceTypes.ActionType.LegislationRepeal
            || actionType == GovernanceTypes.ActionType.TreasuryDisbursement;
    }

    /// @dev A queued action with a nonzero ID isolates the Senate action-type check.
    function _senateCancelAllowed(GovernanceTypes.ActionType actionType) private view returns (bool allowed) {
        GovernanceTypes.ActionRecord memory actionRecord;
        actionRecord.actionId = bytes32(uint256(1));
        actionRecord.state = GovernanceTypes.ActionState.Queued;
        actionRecord.actionType = actionType;
        return senatePowersPolicy.isActionCancellationAllowed(actionRecord);
    }

    function _defaultDelayConfig() internal pure returns (GovernanceTypes.TimelockDelayConfig memory config) {
        config = GovernanceTypes.TimelockDelayConfig({
            moduleGovernanceDelay: 2 days,
            treasuryBudgetApprovalDelay: 1 days,
            legislationEnactmentDelay: 1 days,
            treasuryDisbursementDelay: 2 days,
            defaultExecutionWindow: 7 days
        });
    }
}
