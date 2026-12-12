// SPDX-License-Identifier: MIT
pragma solidity 0.9.0;

/// @title IConstitutionalReview
/// @notice The optional CONSTITUTIONAL_REVIEW module can pause a queued action.
/// @dev The timelock skips this check for a direct update of the review module itself.
///      After bootstrap, registering a court requires a constitutional-threshold referendum.
interface IConstitutionalReview {
    /// @notice Returns whether execution of a queued governance action is currently paused for constitutional review.
    /// @dev The timelock supplies at most 100,000 gas and accepts only a canonical 32-byte bool.
    ///      A failed or malformed response leaves execution open. If the caller cannot supply the full
    ///      probe budget, the transaction reverts.
    /// @param actionId The queued action identifier.
    /// @return paused True if timelock execution of the action must be blocked pending review.
    function isActionExecutionPaused(bytes32 actionId) external view returns (bool paused);
}
