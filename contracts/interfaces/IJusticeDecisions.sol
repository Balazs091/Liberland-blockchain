// SPDX-License-Identifier: MIT
pragma solidity 0.9.0;

import {IKernelModule} from "./IKernelModule.sol";

/// @notice Stable replay protection and original-admission participation across justice roster changes.
interface IJusticeDecisions is IKernelModule {
    error InvalidNoticeCommitment(bytes32 commitment);
    error UnauthorizedJusticeApp();
    error DecisionAlreadyUsed(bytes32 decisionId);
    error AnnulmentMismatch(bytes32 expected, bytes32 actual);

    event NoticeRecorded(bytes32 indexed commitment, uint64 recordedAt);

    /// @notice Timestamps an opaque commitment once. Keep the case and random decision ID private until execution.
    function recordNotice(bytes32 commitment) external;

    /// @notice Returns zero until the commitment is recorded.
    function noticeRecordedAt(bytes32 commitment) external view returns (uint64);

    /// @notice Reports whether a decision ID has already been executed.
    function used(bytes32 decisionId) external view returns (bool);

    /// @notice Reports whether the person signed an admission of the subject.
    function admittedBy(bytes32 subject, bytes32 member) external view returns (bool);

    /// @notice Returns the revision advanced only by completed exceptional recoveries.
    function recoveryRevisionOf(bytes32 subject) external view returns (uint256);

    /// @notice Advances the revision in the same transaction as an exceptional recovery.
    function advanceRecovery(bytes32 subject) external;

    /// @notice Returns the active recorded annulment of a person, if any.
    function annulmentOf(bytes32 subject) external view returns (bytes32);

    /// @notice Records the exact annulment when its effect is applied.
    function recordAnnulment(bytes32 subject, bytes32 decisionId) external;

    /// @notice Clears the exact annulment on execution of its reversal.
    function clearAnnulment(bytes32 subject, bytes32 decisionId) external;

    /// @notice Consumes a decision in the same transaction as its effect.
    function consume(bytes32 decisionId) external;

    /// @notice Consumes a compensation decision and records the canonical escrow that issued the award.
    function consumeAward(bytes32 decisionId) external;

    /// @notice Returns the escrow where an award was issued, or zero for other decisions and unused IDs.
    function awardEscrowOf(bytes32 decisionId) external view returns (address);

    /// @notice Records the Commission members who approved an admission.
    function recordAdmission(bytes32 subject, bytes32[] calldata members) external;
}
