// SPDX-License-Identifier: MIT
pragma solidity 0.9.0;

import {IConstitutionalReview} from "../interfaces/IConstitutionalReview.sol";

/// @title MockConstitutionalReview
/// @notice Test double that can pause or release individual timelock actions.
contract MockConstitutionalReview is IConstitutionalReview {
    mapping(bytes32 actionId => bool paused) private _paused;

    function setActionPaused(bytes32 actionId, bool paused) external {
        _paused[actionId] = paused;
    }

    /// @inheritdoc IConstitutionalReview
    function isActionExecutionPaused(bytes32 actionId) external view returns (bool paused) {
        return _paused[actionId];
    }
}
