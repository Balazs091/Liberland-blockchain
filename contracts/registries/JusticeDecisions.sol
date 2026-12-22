// SPDX-License-Identifier: MIT
pragma solidity 0.9.0;

import {KernelModule} from "../base/KernelModule.sol";
import {IJusticeDecisions} from "../interfaces/IJusticeDecisions.sol";
import {KernelModuleIds} from "../libraries/KernelModuleIds.sol";

/// @notice Stable decision records shared by successive justice applications.
contract JusticeDecisions is IJusticeDecisions, KernelModule {
    // An award stores its issuing escrow in the replay receipt. Other decisions use a non-contract sentinel.
    address private constant _NON_AWARD = address(1);
    mapping(bytes32 decisionId => address receipt) private _receipts;

    /// @inheritdoc IJusticeDecisions
    mapping(bytes32 subject => mapping(bytes32 member => bool signed)) public admittedBy;

    /// @inheritdoc IJusticeDecisions
    mapping(bytes32 subject => bytes32 decisionId) public annulmentOf;

    /// @inheritdoc IJusticeDecisions
    mapping(bytes32 subject => uint256 revision) public recoveryRevisionOf;

    /// @inheritdoc IJusticeDecisions
    mapping(bytes32 commitment => uint64 recordedAt) public noticeRecordedAt;

    constructor(address kernelAddress) KernelModule(kernelAddress) {}

    /// @inheritdoc IJusticeDecisions
    function recordNotice(bytes32 commitment) external {
        if (commitment == bytes32(0) || noticeRecordedAt[commitment] != 0) revert InvalidNoticeCommitment(commitment);
        noticeRecordedAt[commitment] = uint64(block.timestamp);
        emit NoticeRecorded(commitment, uint64(block.timestamp));
    }

    /// @inheritdoc IJusticeDecisions
    function consume(bytes32 decisionId) external {
        _consume(decisionId, _NON_AWARD);
    }

    /// @inheritdoc IJusticeDecisions
    function consumeAward(bytes32 decisionId) external {
        _consume(decisionId, _kernel.getModule(KernelModuleIds.JUSTICE_COMPENSATION));
    }

    /// @inheritdoc IJusticeDecisions
    function used(bytes32 decisionId) external view returns (bool) {
        return _receipts[decisionId] != address(0);
    }

    /// @inheritdoc IJusticeDecisions
    function awardEscrowOf(bytes32 decisionId) external view returns (address) {
        address receipt = _receipts[decisionId];
        return receipt == _NON_AWARD ? address(0) : receipt;
    }

    /// @inheritdoc IJusticeDecisions
    function recordAdmission(bytes32 subject, bytes32[] calldata members) external {
        _requireApp();
        for (uint256 i; i < members.length; ++i) {
            admittedBy[subject][members[i]] = true;
        }
    }

    /// @inheritdoc IJusticeDecisions
    function recordAnnulment(bytes32 subject, bytes32 decisionId) external {
        _requireApp();
        bytes32 current = annulmentOf[subject];
        if (current != bytes32(0)) revert AnnulmentMismatch(bytes32(0), current);
        annulmentOf[subject] = decisionId;
    }

    /// @inheritdoc IJusticeDecisions
    function clearAnnulment(bytes32 subject, bytes32 decisionId) external {
        _requireApp();
        bytes32 current = annulmentOf[subject];
        if (current != decisionId) revert AnnulmentMismatch(decisionId, current);
        delete annulmentOf[subject];
    }

    /// @inheritdoc IJusticeDecisions
    function advanceRecovery(bytes32 subject) external {
        _requireApp();
        ++recoveryRevisionOf[subject];
    }

    function _consume(bytes32 decisionId, address receipt) private {
        _requireApp();
        if (_receipts[decisionId] != address(0)) revert DecisionAlreadyUsed(decisionId);
        _receipts[decisionId] = receipt;
    }

    function _requireApp() private view {
        if (
            !_isModuleCaller(KernelModuleIds.JUSTICE_APP, msg.sender)
                || !_isModuleCaller(KernelModuleIds.JUSTICE_DECISIONS, address(this))
        ) revert UnauthorizedJusticeApp();
    }
}
