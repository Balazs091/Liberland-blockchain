// SPDX-License-Identifier: MIT
pragma solidity 0.9.0;

import {IActionTimelock} from "../interfaces/IActionTimelock.sol";
import {IConstitutionKernel} from "../interfaces/IConstitutionKernel.sol";
import {IGovernanceRouter} from "../interfaces/IGovernanceRouter.sol";
import {IIdentityRegistry} from "../interfaces/IIdentityRegistry.sol";
import {ILegislationRegistry} from "../interfaces/ILegislationRegistry.sol";
import {IReferendumApp} from "../interfaces/IReferendumApp.sol";
import {IReferendumRegistry} from "../interfaces/IReferendumRegistry.sol";
import {ISenateApp} from "../interfaces/ISenateApp.sol";
import {ISenatePowersPolicy} from "../interfaces/ISenatePowersPolicy.sol";
import {ISenateSeatRegistry} from "../interfaces/ISenateSeatRegistry.sol";
import {KernelModuleIds} from "../libraries/KernelModuleIds.sol";
import {IdentityTypes} from "../types/IdentityTypes.sol";
import {GovernanceTypes} from "../types/GovernanceTypes.sol";
import {LegislationTypes} from "../types/LegislationTypes.sol";
import {ReferendumTypes} from "../types/ReferendumTypes.sol";
import {SenateTypes} from "../types/SenateTypes.sol";

/// @title SenateApp
/// @notice Handles Senate succession, action cancellation, referendum veto, sub-legal repeal and
///         temporary suspension of treasury disbursements. Each vote requires a majority of occupied seats
///         and at least two direct seat approvals. The President cannot vote for absent seats.
/// @dev Each process uses SenateTypes.VoteSupport. Only a repeatable repeal vote uses attemptNonce.
contract SenateApp is ISenateApp {
    uint64 internal constant SUB_LEGAL_REPEAL_VOTING_PERIOD = 7 days;

    IIdentityRegistry private immutable _identityRegistry;
    ILegislationRegistry private immutable _legislationRegistry;
    ISenateSeatRegistry private immutable _senateSeatRegistry;
    IGovernanceRouter private immutable _governanceRouter;
    IActionTimelock private immutable _actionTimelock;
    IConstitutionKernel private immutable _kernel;

    mapping(bytes32 actionId => SenateTypes.ActionCancellationRecord actionCancellationRecord) private
        _actionCancellationRecords;
    mapping(bytes32 actionId => mapping(uint32 seatIndex => SenateTypes.VoteSupport support)) private
        _actionCancellationSupports;
    mapping(bytes32 referendumId => SenateTypes.ReferendumVetoRecord referendumVetoRecord) private
        _referendumVetoRecords;
    mapping(bytes32 referendumId => mapping(uint32 seatIndex => SenateTypes.VoteSupport support)) private
        _referendumVetoSupports;
    mapping(bytes32 measureId => SenateTypes.SubLegalMeasureRepealRecord repealRecord) private
        _subLegalMeasureRepealRecords;
    mapping(bytes32 measureId => mapping(uint32 seatIndex => SenateTypes.VoteSupport support)) private
        _subLegalMeasureRepealSupports;
    mapping(bytes32 actionId => SenateTypes.DisbursementSuspension suspension) private _disbursementSuspensions;
    mapping(bytes32 actionId => mapping(uint32 seatIndex => SenateTypes.VoteSupport support)) private
        _disbursementSuspensionSupports;

    /// @param identityRegistryAddress The identity registry used to resolve holder and successor person references.
    /// @param senateSeatRegistryAddress The Senate seat registry address.
    /// @param senatePowersPolicyAddress The Senate powers policy address.
    /// @param governanceRouterAddress The governance router address.
    /// @param actionTimelockAddress The action timelock address used to inspect queued actions.
    /// @param referendumAppAddress The referendum app used for active referendum vetoes.
    constructor(
        address identityRegistryAddress,
        address senateSeatRegistryAddress,
        address senatePowersPolicyAddress,
        address governanceRouterAddress,
        address actionTimelockAddress,
        address referendumAppAddress
    ) {
        if (identityRegistryAddress == address(0) || identityRegistryAddress.code.length == 0) {
            revert InvalidRegistry(identityRegistryAddress);
        }
        if (senateSeatRegistryAddress == address(0) || senateSeatRegistryAddress.code.length == 0) {
            revert InvalidRegistry(senateSeatRegistryAddress);
        }
        if (senatePowersPolicyAddress == address(0) || senatePowersPolicyAddress.code.length == 0) {
            revert InvalidPolicy(senatePowersPolicyAddress);
        }
        if (governanceRouterAddress == address(0) || governanceRouterAddress.code.length == 0) {
            revert InvalidRouter(governanceRouterAddress);
        }
        if (actionTimelockAddress == address(0) || actionTimelockAddress.code.length == 0) {
            revert InvalidTimelock(actionTimelockAddress);
        }
        if (referendumAppAddress == address(0) || referendumAppAddress.code.length == 0) {
            revert InvalidReferendumApp(referendumAppAddress);
        }

        ISenateSeatRegistry senateSeatRegistry_ = ISenateSeatRegistry(senateSeatRegistryAddress);
        ISenatePowersPolicy senatePowersPolicy_ = ISenatePowersPolicy(senatePowersPolicyAddress);
        IGovernanceRouter governanceRouter_ = IGovernanceRouter(governanceRouterAddress);
        IReferendumApp referendumApp_ = IReferendumApp(referendumAppAddress);
        address legislationRegistryAddress = referendumApp_.legislationRegistry();
        if (legislationRegistryAddress == address(0) || legislationRegistryAddress.code.length == 0) {
            revert InvalidRegistry(legislationRegistryAddress);
        }
        ILegislationRegistry legislationRegistry_ = ILegislationRegistry(legislationRegistryAddress);

        address kernelAddress = senateSeatRegistry_.kernel();
        if (kernelAddress == address(0) || kernelAddress.code.length == 0) {
            revert InvalidRegistry(kernelAddress);
        }
        if (governanceRouter_.kernel() != kernelAddress) {
            revert InvalidRouter(governanceRouterAddress);
        }
        if (governanceRouter_.timelock() != actionTimelockAddress) {
            revert InvalidTimelock(actionTimelockAddress);
        }
        if (referendumApp_.governanceRouter() != governanceRouterAddress) {
            revert InvalidReferendumApp(referendumAppAddress);
        }
        if (legislationRegistry_.kernel() != kernelAddress) {
            revert InvalidRegistry(legislationRegistryAddress);
        }
        if (senateSeatRegistry_.totalSeats() != senatePowersPolicy_.seatCount()) {
            revert InvalidPolicy(senatePowersPolicyAddress);
        }

        _identityRegistry = IIdentityRegistry(identityRegistryAddress);
        _legislationRegistry = legislationRegistry_;
        _senateSeatRegistry = senateSeatRegistry_;
        _governanceRouter = governanceRouter_;
        _actionTimelock = IActionTimelock(actionTimelockAddress);
        _kernel = IConstitutionKernel(kernelAddress);
    }

    /// @inheritdoc ISenateApp
    function identityRegistry() external view returns (address registryAddress) {
        return address(_identityRegistry);
    }

    /// @inheritdoc ISenateApp
    function senateSeatRegistry() external view returns (address registryAddress) {
        return address(_senateSeatRegistry);
    }

    /// @inheritdoc ISenateApp
    function legislationRegistry() external view returns (address registryAddress) {
        return address(_legislationRegistry);
    }

    /// @inheritdoc ISenateApp
    function senatePowersPolicy() external view returns (address policyAddress) {
        return address(_currentSenatePowersPolicy());
    }

    /// @inheritdoc ISenateApp
    function governanceRouter() external view returns (address routerAddress) {
        return address(_governanceRouter);
    }

    /// @inheritdoc ISenateApp
    function actionTimelock() external view returns (address timelockAddress) {
        return address(_actionTimelock);
    }

    /// @inheritdoc ISenateApp
    function referendumApp() external view returns (address appAddress) {
        return address(_currentReferendumApp());
    }

    /// @inheritdoc ISenateApp
    function getActionCancellationRecord(bytes32 actionId)
        external
        view
        returns (SenateTypes.ActionCancellationRecord memory record)
    {
        return _actionCancellationRecords[actionId];
    }

    /// @inheritdoc ISenateApp
    function getActionCancellationSupport(bytes32 actionId, uint32 seatIndex)
        external
        view
        returns (SenateTypes.VoteSupport memory support)
    {
        support = _actionCancellationSupports[actionId][seatIndex];
        if (!_isSupportActive(seatIndex, support, 0, _actionCancellationRecords[actionId].deadline)) {
            support.supported = false;
            support.option = SenateTypes.VoteOption.Undefined;
        }
    }

    /// @inheritdoc ISenateApp
    function actionCancellationSupportCount(bytes32 actionId) external view returns (uint256 count) {
        return _supportCount(_actionCancellationSupports[actionId], 0, _actionCancellationRecords[actionId].deadline);
    }

    /// @inheritdoc ISenateApp
    function getReferendumVetoRecord(bytes32 referendumId)
        external
        view
        returns (SenateTypes.ReferendumVetoRecord memory record)
    {
        return _referendumVetoRecords[referendumId];
    }

    /// @inheritdoc ISenateApp
    function getReferendumVetoSupport(bytes32 referendumId, uint32 seatIndex)
        external
        view
        returns (SenateTypes.VoteSupport memory support)
    {
        support = _referendumVetoSupports[referendumId][seatIndex];
        if (!_isSupportActive(seatIndex, support, 0, _referendumVetoRecords[referendumId].deadline)) {
            support.supported = false;
            support.option = SenateTypes.VoteOption.Undefined;
        }
    }

    /// @inheritdoc ISenateApp
    function referendumVetoSupportCount(bytes32 referendumId) external view returns (uint256 count) {
        return _supportCount(_referendumVetoSupports[referendumId], 0, _referendumVetoRecords[referendumId].deadline);
    }

    /// @inheritdoc ISenateApp
    function getSubLegalMeasureRepealRecord(bytes32 measureId)
        external
        view
        returns (SenateTypes.SubLegalMeasureRepealRecord memory record)
    {
        return _subLegalMeasureRepealRecords[measureId];
    }

    /// @inheritdoc ISenateApp
    function getSubLegalMeasureRepealSupport(bytes32 measureId, uint32 seatIndex)
        external
        view
        returns (SenateTypes.VoteSupport memory support)
    {
        SenateTypes.SubLegalMeasureRepealRecord memory repealRecord = _subLegalMeasureRepealRecords[measureId];
        support = _subLegalMeasureRepealSupports[measureId][seatIndex];
        if (
            !repealRecord.exists || repealRecord.finalized
                || !_isSupportActive(seatIndex, support, repealRecord.attemptNonce, repealRecord.deadline)
        ) {
            support.supported = false;
            support.option = SenateTypes.VoteOption.Undefined;
        }
    }

    /// @inheritdoc ISenateApp
    function subLegalMeasureRepealSupportCount(bytes32 measureId) external view returns (uint256 count) {
        SenateTypes.SubLegalMeasureRepealRecord memory repealRecord = _subLegalMeasureRepealRecords[measureId];
        if (!repealRecord.exists || repealRecord.finalized) {
            return 0;
        }

        return
            _supportCount(_subLegalMeasureRepealSupports[measureId], repealRecord.attemptNonce, repealRecord.deadline);
    }

    /// @inheritdoc ISenateApp
    function bootstrapAssignSeat(uint32 seatIndex, address holder) external {
        _requireBootstrapAuthority(msg.sender);

        bytes32 holderPersonId = _resolveCitizenPersonId(holder);
        _senateSeatRegistry.assignSeat(seatIndex, holder, holderPersonId, false);
    }

    /// @inheritdoc ISenateApp
    function vacateMySeat(uint32 seatIndex) external {
        _requireSeatHolder(seatIndex, msg.sender);
        _senateSeatRegistry.vacateSeat(seatIndex);
    }

    /// @inheritdoc ISenateApp
    function transferMySeat(uint32 seatIndex, address recipient) external {
        _requireSeatHolder(seatIndex, msg.sender);

        bytes32 recipientPersonId = _resolveCitizenPersonId(recipient);
        _senateSeatRegistry.transferSeat(seatIndex, recipient, recipientPersonId);
    }

    /// @inheritdoc ISenateApp
    function nominateSuccessor(uint32 seatIndex, address nominee) external {
        _requireSeatHolder(seatIndex, msg.sender);

        bytes32 nomineePersonId = _resolveCitizenPersonId(nominee);
        _senateSeatRegistry.nominateSuccessor(seatIndex, nominee, nomineePersonId);
    }

    /// @inheritdoc ISenateApp
    function clearSuccessor(uint32 seatIndex) external {
        _requireSeatHolder(seatIndex, msg.sender);
        _senateSeatRegistry.clearSuccessor(seatIndex);
    }

    /// @inheritdoc ISenateApp
    function claimSeatBySuccession(uint32 seatIndex) external {
        SenateTypes.SenateSeatRecord memory seatRecord = _senateSeatRegistry.getSeatRecord(seatIndex);
        if (!seatRecord.vacant) {
            revert SeatNotVacant(seatIndex);
        }

        bytes32 claimantPersonId = _resolveCitizenPersonId(msg.sender);
        if (
            seatRecord.nominatedSuccessorPersonId == bytes32(0)
                || seatRecord.nominatedSuccessorPersonId != claimantPersonId
        ) {
            revert NotNominatedSuccessor(seatIndex, msg.sender);
        }

        _senateSeatRegistry.assignSeat(seatIndex, msg.sender, claimantPersonId, true);
    }

    /// @inheritdoc ISenateApp
    function supportActionCancellation(bytes32 actionId, uint32 seatIndex) external {
        _castActionCancellationVote(actionId, seatIndex);
    }

    /// @inheritdoc ISenateApp
    function removeActionCancellationSupport(bytes32 actionId, uint32 seatIndex) external {
        uint64 currentOccupancyNonce = _requireSeatHolder(seatIndex, msg.sender);

        SenateTypes.ActionCancellationRecord storage actionCancellationRecord = _actionCancellationRecords[actionId];
        if (actionCancellationRecord.finalized) {
            revert SenateProcessAlreadyFinalized(actionId);
        }
        _requireVoteOpen(actionCancellationRecord.deadline);

        SenateTypes.VoteSupport storage support = _actionCancellationSupports[actionId][seatIndex];
        if (support.option == SenateTypes.VoteOption.Undefined || support.seatOccupancyNonce != currentOccupancyNonce) {
            revert SenateSupportNotActive(actionId, seatIndex);
        }

        uint64 currentTimestamp = uint64(block.timestamp);
        support.supported = false;
        support.option = SenateTypes.VoteOption.Undefined;
        support.updatedAt = currentTimestamp;

        uint256 supportCount =
            _supportCount(_actionCancellationSupports[actionId], 0, actionCancellationRecord.deadline);
        emit SenateActionSupportRemoved(actionId, seatIndex, msg.sender, supportCount, currentTimestamp);
    }

    /// @inheritdoc ISenateApp
    function finalizeActionCancellation(bytes32 actionId) external {
        SenateTypes.ActionCancellationRecord storage actionCancellationRecord = _actionCancellationRecords[actionId];
        if (actionCancellationRecord.finalized) {
            revert SenateProcessAlreadyFinalized(actionId);
        }
        _requireVoteFinalizable(actionCancellationRecord.deadline);

        uint256 supportCount =
            _supportCount(_actionCancellationSupports[actionId], 0, actionCancellationRecord.deadline);
        uint32 threshold = _threshold(
            _senateSeatRegistry.occupiedSeatCountBefore(actionCancellationRecord.deadline),
            actionCancellationRecord.requiredSupportSnapshot
        );
        uint64 currentTimestamp = uint64(block.timestamp);

        actionCancellationRecord.finalized = true;
        actionCancellationRecord.finalizedAt = currentTimestamp;
        // forge-lint: disable-next-line(unsafe-typecast)
        actionCancellationRecord.supportSnapshot = uint32(supportCount);
        actionCancellationRecord.requiredSupportSnapshot = threshold;

        // Close the vote even if the action expired or left the queue before cancellation.
        if (supportCount >= threshold && _isActionCancelable(actionId)) {
            actionCancellationRecord.canceled = true;
            actionCancellationRecord.canceledAt = currentTimestamp;

            emit SenateActionCanceled(actionId, supportCount, msg.sender, currentTimestamp);
        }

        emit SenateActionCancellationFinalized(
            actionId, supportCount, threshold, actionCancellationRecord.canceled, msg.sender, currentTimestamp
        );

        if (actionCancellationRecord.canceled) {
            _governanceRouter.cancelAction(actionId);
        }
    }

    /// @inheritdoc ISenateApp
    function supportReferendumVeto(bytes32 referendumId, uint32 seatIndex) external {
        _castReferendumVetoVote(referendumId, seatIndex);
    }

    /// @inheritdoc ISenateApp
    function removeReferendumVetoSupport(bytes32 referendumId, uint32 seatIndex) external {
        uint64 currentOccupancyNonce = _requireSeatHolder(seatIndex, msg.sender);

        SenateTypes.ReferendumVetoRecord storage referendumVetoRecord = _referendumVetoRecords[referendumId];
        if (referendumVetoRecord.finalized) {
            revert SenateProcessAlreadyFinalized(referendumId);
        }
        _requireVoteOpen(referendumVetoRecord.deadline);

        SenateTypes.VoteSupport storage support = _referendumVetoSupports[referendumId][seatIndex];
        if (support.option == SenateTypes.VoteOption.Undefined || support.seatOccupancyNonce != currentOccupancyNonce) {
            revert SenateSupportNotActive(referendumId, seatIndex);
        }

        uint64 currentTimestamp = uint64(block.timestamp);
        support.supported = false;
        support.option = SenateTypes.VoteOption.Undefined;
        support.updatedAt = currentTimestamp;

        uint256 supportCount = _supportCount(_referendumVetoSupports[referendumId], 0, referendumVetoRecord.deadline);
        emit SenateReferendumSupportRemoved(referendumId, seatIndex, msg.sender, supportCount, currentTimestamp);
    }

    /// @inheritdoc ISenateApp
    function finalizeReferendumVeto(bytes32 referendumId) external {
        SenateTypes.ReferendumVetoRecord storage referendumVetoRecord = _referendumVetoRecords[referendumId];
        if (referendumVetoRecord.finalized) {
            revert SenateProcessAlreadyFinalized(referendumId);
        }
        _requireVoteFinalizable(referendumVetoRecord.deadline);

        uint256 supportCount = _supportCount(_referendumVetoSupports[referendumId], 0, referendumVetoRecord.deadline);
        uint32 threshold = _threshold(
            _senateSeatRegistry.occupiedSeatCountBefore(referendumVetoRecord.deadline),
            referendumVetoRecord.requiredSupportSnapshot
        );
        uint64 currentTimestamp = uint64(block.timestamp);

        referendumVetoRecord.finalized = true;
        referendumVetoRecord.finalizedAt = currentTimestamp;
        // forge-lint: disable-next-line(unsafe-typecast)
        referendumVetoRecord.supportSnapshot = uint32(supportCount);
        referendumVetoRecord.requiredSupportSnapshot = threshold;

        if (supportCount >= threshold) {
            referendumVetoRecord.vetoed = true;
            referendumVetoRecord.vetoedAt = currentTimestamp;

            emit SenateReferendumVetoed(referendumId, supportCount, msg.sender, currentTimestamp);
        }

        emit SenateReferendumVetoFinalized(
            referendumId, supportCount, threshold, referendumVetoRecord.vetoed, msg.sender, currentTimestamp
        );

        if (referendumVetoRecord.vetoed) {
            _currentReferendumApp().cancelReferendumBySenate(referendumId);
        }
    }

    /// @inheritdoc ISenateApp
    function supportSubLegalMeasureRepeal(bytes32 measureId, uint32 seatIndex) external {
        _castSubLegalMeasureRepealVote(measureId, seatIndex);
    }

    /// @inheritdoc ISenateApp
    function removeSubLegalMeasureRepealSupport(bytes32 measureId, uint32 seatIndex) external {
        uint64 currentOccupancyNonce = _requireSeatHolder(seatIndex, msg.sender);

        SenateTypes.SubLegalMeasureRepealRecord storage repealRecord = _subLegalMeasureRepealRecords[measureId];
        if (repealRecord.finalized) {
            revert SenateProcessAlreadyFinalized(measureId);
        }
        _requireVoteOpen(repealRecord.deadline);

        SenateTypes.VoteSupport storage support = _subLegalMeasureRepealSupports[measureId][seatIndex];
        if (
            support.option == SenateTypes.VoteOption.Undefined || support.attemptNonce != repealRecord.attemptNonce
                || support.seatOccupancyNonce != currentOccupancyNonce
        ) {
            revert SenateSupportNotActive(measureId, seatIndex);
        }

        uint64 currentTimestamp = uint64(block.timestamp);
        support.supported = false;
        support.option = SenateTypes.VoteOption.Undefined;
        support.updatedAt = currentTimestamp;

        uint256 supportCount =
            _supportCount(_subLegalMeasureRepealSupports[measureId], repealRecord.attemptNonce, repealRecord.deadline);
        emit SenateSubLegalMeasureRepealSupportRemoved(measureId, seatIndex, msg.sender, supportCount, currentTimestamp);
    }

    /// @inheritdoc ISenateApp
    function finalizeSubLegalMeasureRepeal(bytes32 measureId) external {
        SenateTypes.SubLegalMeasureRepealRecord storage repealRecord = _subLegalMeasureRepealRecords[measureId];
        if (repealRecord.finalized) {
            revert SenateProcessAlreadyFinalized(measureId);
        }
        _requireVoteFinalizable(repealRecord.deadline);

        uint256 supportCount =
            _supportCount(_subLegalMeasureRepealSupports[measureId], repealRecord.attemptNonce, repealRecord.deadline);
        uint32 threshold = _threshold(
            _senateSeatRegistry.occupiedSeatCountBefore(repealRecord.deadline), repealRecord.requiredSupportSnapshot
        );
        uint64 currentTimestamp = uint64(block.timestamp);

        repealRecord.finalized = true;
        repealRecord.finalizedAt = currentTimestamp;
        // forge-lint: disable-next-line(unsafe-typecast)
        repealRecord.supportSnapshot = uint32(supportCount);
        repealRecord.requiredSupportSnapshot = threshold;

        // Close the vote even if the measure became inactive or another vote already repealed it.
        if (supportCount >= threshold && _isSubLegalMeasureRepealable(measureId)) {
            repealRecord.repealed = true;
            repealRecord.repealedAt = currentTimestamp;

            emit SenateSubLegalMeasureRepealed(
                measureId, repealRecord.repealId, supportCount, msg.sender, currentTimestamp
            );
        }

        emit SenateSubLegalMeasureRepealFinalized(
            measureId, supportCount, threshold, repealRecord.repealed, msg.sender, currentTimestamp
        );

        if (repealRecord.repealed) {
            _legislationRegistry.recordRepeal(measureId, LegislationTypes.RepealOrigin.Senate, repealRecord.repealId);
        }
    }

    /// @inheritdoc ISenateApp
    function getDisbursementSuspension(bytes32 actionId)
        external
        view
        returns (SenateTypes.DisbursementSuspension memory suspension)
    {
        return _disbursementSuspensions[actionId];
    }

    /// @inheritdoc ISenateApp
    function supportDisbursementSuspension(bytes32 actionId, uint32 seatIndex) external {
        uint64 currentOccupancyNonce = _requireSeatHolder(seatIndex, msg.sender);
        _requireSuspendableDisbursement(actionId);

        SenateTypes.VoteSupport storage support = _disbursementSuspensionSupports[actionId][seatIndex];
        if (
            support.supported && support.option == SenateTypes.VoteOption.For
                && support.seatOccupancyNonce == currentOccupancyNonce
        ) {
            revert SenateSupportAlreadyActive(actionId, seatIndex);
        }

        uint64 currentTimestamp = uint64(block.timestamp);
        support.supported = true;
        support.option = SenateTypes.VoteOption.For;
        support.seatOccupancyNonce = currentOccupancyNonce;
        support.updatedAt = currentTimestamp;

        emit SenateDisbursementSuspensionSupportRecorded(actionId, seatIndex, msg.sender, currentTimestamp);
    }

    /// @inheritdoc ISenateApp
    function removeDisbursementSuspensionSupport(bytes32 actionId, uint32 seatIndex) external {
        uint64 currentOccupancyNonce = _requireSeatHolder(seatIndex, msg.sender);

        SenateTypes.VoteSupport storage support = _disbursementSuspensionSupports[actionId][seatIndex];
        if (support.option == SenateTypes.VoteOption.Undefined || support.seatOccupancyNonce != currentOccupancyNonce) {
            revert SenateSupportNotActive(actionId, seatIndex);
        }

        uint64 currentTimestamp = uint64(block.timestamp);
        support.supported = false;
        support.option = SenateTypes.VoteOption.Undefined;
        support.updatedAt = currentTimestamp;

        emit SenateDisbursementSuspensionSupportRemoved(actionId, seatIndex, msg.sender, currentTimestamp);
    }

    /// @inheritdoc ISenateApp
    function suspendDisbursement(bytes32 actionId, uint32 supportingSeatIndex, bytes32 reasonHash) external {
        if (reasonHash == bytes32(0)) {
            revert InvalidDisbursementSuspensionReason(reasonHash);
        }
        GovernanceTypes.ActionRecord memory actionRecord = _requireSuspendableDisbursement(actionId);
        _requireDisbursementSuspensionReasonAuthor(actionId, supportingSeatIndex, msg.sender);

        SenateTypes.DisbursementSuspension storage suspension = _disbursementSuspensions[actionId];
        if (suspension.exists && block.timestamp < suspension.suspendedUntil) {
            revert DisbursementAlreadySuspended(actionId, suspension.suspendedUntil);
        }

        uint256 supportCount = _supportCount(_disbursementSuspensionSupports[actionId], 0, 0);
        uint256 threshold = requiredSupport();
        if (supportCount < threshold) revert SenateSupportNotReached(actionId, supportCount, threshold);

        uint64 currentTimestamp = uint64(block.timestamp);
        uint64 suspendedUntil = _boundedSuspensionDeadline(currentTimestamp, actionRecord.expiresAt);
        suspension.exists = true;
        suspension.suspendedUntil = suspendedUntil;
        suspension.renewalCount = 0;
        suspension.reasonHash = reasonHash;

        emit SenateDisbursementSuspended(
            actionId, reasonHash, suspendedUntil, supportCount, threshold, msg.sender, currentTimestamp
        );
    }

    /// @inheritdoc ISenateApp
    function renewDisbursementSuspension(bytes32 actionId, uint32 supportingSeatIndex, bytes32 reasonHash) external {
        if (reasonHash == bytes32(0)) {
            revert InvalidDisbursementSuspensionReason(reasonHash);
        }
        GovernanceTypes.ActionRecord memory actionRecord = _requireSuspendableDisbursement(actionId);
        _requireDisbursementSuspensionReasonAuthor(actionId, supportingSeatIndex, msg.sender);

        SenateTypes.DisbursementSuspension storage suspension = _disbursementSuspensions[actionId];
        if (!suspension.exists || block.timestamp >= suspension.suspendedUntil) {
            revert DisbursementSuspensionNotRenewable(actionId, suspension.suspendedUntil);
        }

        uint256 supportCount = _supportCount(_disbursementSuspensionSupports[actionId], 0, 0);
        uint256 threshold = requiredSupport();
        if (supportCount < threshold) revert SenateSupportNotReached(actionId, supportCount, threshold);

        uint64 currentTimestamp = uint64(block.timestamp);
        uint64 suspendedUntil = _boundedSuspensionDeadline(currentTimestamp, actionRecord.expiresAt);
        suspension.suspendedUntil = suspendedUntil;
        suspension.renewalCount += 1;
        suspension.reasonHash = reasonHash;

        emit SenateDisbursementSuspensionRenewed(
            actionId, reasonHash, suspendedUntil, suspension.renewalCount, msg.sender, currentTimestamp
        );
    }

    function _requireBootstrapAuthority(address caller) private view {
        if (_kernel.bootstrapAuthority() != caller || caller == address(0)) {
            revert UnauthorizedBootstrapCaller(caller);
        }
    }

    function _requireSeatHolder(uint32 seatIndex, address caller) private view returns (uint64 occupancyNonce) {
        SenateTypes.SenateSeatRecord memory seatRecord = _senateSeatRegistry.getSeatRecord(seatIndex);
        if (seatRecord.vacant || !_isActiveWalletForPerson(caller, seatRecord.holderPersonId)) {
            revert NotSeatHolder(seatIndex, caller);
        }
        return seatRecord.occupancyNonce;
    }

    function _isActiveWalletForPerson(address wallet, bytes32 personId) private view returns (bool active) {
        return wallet != address(0) && personId != bytes32(0) && _identityRegistry.activeWalletOf(personId) == wallet;
    }

    function _resolveCitizenPersonId(address wallet) private view returns (bytes32 personId) {
        IdentityTypes.WalletLink memory walletLink = _identityRegistry.getWalletLink(wallet);
        if (walletLink.personId == bytes32(0) || walletLink.status != IdentityTypes.WalletLinkStatus.Active) {
            revert UnknownPersonReference(wallet);
        }

        personId = walletLink.personId;
        (, IdentityTypes.CitizenshipStatus citizenshipStatus,,) = _identityRegistry.getCitizenshipSummary(personId);
        if (citizenshipStatus != IdentityTypes.CitizenshipStatus.Citizen) {
            revert SenateSeatRecipientNotCitizen(wallet, personId);
        }
    }

    function _castActionCancellationVote(bytes32 actionId, uint32 seatIndex) private {
        uint64 currentOccupancyNonce = _requireSeatHolder(seatIndex, msg.sender);

        GovernanceTypes.ActionRecord memory actionRecord = _requireCancelableAction(actionId);
        SenateTypes.ActionCancellationRecord storage actionCancellationRecord = _actionCancellationRecords[actionId];
        uint64 currentTimestamp = uint64(block.timestamp);
        if (actionCancellationRecord.finalized) {
            revert SenateProcessAlreadyFinalized(actionId);
        }

        bool newlyOpened = !actionCancellationRecord.exists;
        _openActionCancellationIfNeeded(actionCancellationRecord, actionRecord, currentTimestamp);
        _requireVoteOpen(actionCancellationRecord.deadline);

        SenateTypes.VoteSupport storage support = _actionCancellationSupports[actionId][seatIndex];
        if (support.option == SenateTypes.VoteOption.For && support.seatOccupancyNonce == currentOccupancyNonce) {
            revert SenateSupportAlreadyActive(actionId, seatIndex);
        }

        support.supported = true;
        support.option = SenateTypes.VoteOption.For;
        support.seatOccupancyNonce = currentOccupancyNonce;
        support.updatedAt = currentTimestamp;

        if (newlyOpened) {
            emit SenateActionCancellationOpened(actionId, seatIndex, msg.sender, currentTimestamp);
        }

        uint256 supportCount =
            _supportCount(_actionCancellationSupports[actionId], 0, actionCancellationRecord.deadline);
        emit SenateActionSupportRecorded(actionId, seatIndex, msg.sender, supportCount, currentTimestamp);
    }

    function _castReferendumVetoVote(bytes32 referendumId, uint32 seatIndex) private {
        uint64 currentOccupancyNonce = _requireSeatHolder(seatIndex, msg.sender);

        ReferendumTypes.ReferendumRecord memory referendumRecord = _requireVetoEligibleReferendum(referendumId);
        SenateTypes.ReferendumVetoRecord storage referendumVetoRecord = _referendumVetoRecords[referendumId];
        uint64 currentTimestamp = uint64(block.timestamp);
        if (referendumVetoRecord.finalized) {
            revert SenateProcessAlreadyFinalized(referendumId);
        }

        bool newlyOpened = !referendumVetoRecord.exists;
        _openReferendumVetoIfNeeded(referendumVetoRecord, referendumRecord, currentTimestamp);
        _requireVoteOpen(referendumVetoRecord.deadline);

        SenateTypes.VoteSupport storage support = _referendumVetoSupports[referendumId][seatIndex];
        if (support.option == SenateTypes.VoteOption.For && support.seatOccupancyNonce == currentOccupancyNonce) {
            revert SenateSupportAlreadyActive(referendumId, seatIndex);
        }

        support.supported = true;
        support.option = SenateTypes.VoteOption.For;
        support.seatOccupancyNonce = currentOccupancyNonce;
        support.updatedAt = currentTimestamp;

        if (newlyOpened) {
            emit SenateReferendumVetoOpened(referendumId, seatIndex, msg.sender, currentTimestamp);
        }

        uint256 supportCount = _supportCount(_referendumVetoSupports[referendumId], 0, referendumVetoRecord.deadline);
        emit SenateReferendumSupportRecorded(referendumId, seatIndex, msg.sender, supportCount, currentTimestamp);
    }

    function _castSubLegalMeasureRepealVote(bytes32 measureId, uint32 seatIndex) private {
        uint64 currentOccupancyNonce = _requireSeatHolder(seatIndex, msg.sender);

        LegislationTypes.LegislationRecord memory legislationRecord = _requireSubLegalMeasureRepealable(measureId);
        SenateTypes.SubLegalMeasureRepealRecord storage repealRecord = _subLegalMeasureRepealRecords[measureId];
        uint64 currentTimestamp = uint64(block.timestamp);

        bool newlyOpened = !repealRecord.exists || repealRecord.finalized;
        _openSubLegalMeasureRepealIfNeeded(repealRecord, legislationRecord, currentTimestamp);
        _requireVoteOpen(repealRecord.deadline);

        SenateTypes.VoteSupport storage support = _subLegalMeasureRepealSupports[measureId][seatIndex];
        if (
            support.option == SenateTypes.VoteOption.For && support.attemptNonce == repealRecord.attemptNonce
                && support.seatOccupancyNonce == currentOccupancyNonce
        ) {
            revert SenateSupportAlreadyActive(measureId, seatIndex);
        }

        support.supported = true;
        support.option = SenateTypes.VoteOption.For;
        support.attemptNonce = repealRecord.attemptNonce;
        support.seatOccupancyNonce = currentOccupancyNonce;
        support.updatedAt = currentTimestamp;

        if (newlyOpened) {
            emit SenateSubLegalMeasureRepealOpened(
                measureId, repealRecord.repealId, seatIndex, msg.sender, currentTimestamp, repealRecord.deadline
            );
        }

        uint256 supportCount =
            _supportCount(_subLegalMeasureRepealSupports[measureId], repealRecord.attemptNonce, repealRecord.deadline);
        emit SenateSubLegalMeasureRepealSupportRecorded(
            measureId, seatIndex, msg.sender, supportCount, currentTimestamp
        );
    }

    function _openActionCancellationIfNeeded(
        SenateTypes.ActionCancellationRecord storage actionCancellationRecord,
        GovernanceTypes.ActionRecord memory actionRecord,
        uint64 currentTimestamp
    ) private {
        if (actionCancellationRecord.exists) {
            return;
        }

        actionCancellationRecord.actionId = actionRecord.actionId;
        actionCancellationRecord.createdAt = currentTimestamp;
        actionCancellationRecord.deadline = actionRecord.earliestExecutionTime;
        actionCancellationRecord.requiredSupportSnapshot = _minimumSupport();
        actionCancellationRecord.exists = true;
    }

    function _openReferendumVetoIfNeeded(
        SenateTypes.ReferendumVetoRecord storage referendumVetoRecord,
        ReferendumTypes.ReferendumRecord memory referendumRecord,
        uint64 currentTimestamp
    ) private {
        if (referendumVetoRecord.exists) {
            return;
        }

        referendumVetoRecord.referendumId = referendumRecord.referendumId;
        referendumVetoRecord.createdAt = currentTimestamp;
        referendumVetoRecord.deadline = referendumRecord.endTime;
        referendumVetoRecord.requiredSupportSnapshot = _minimumSupport();
        referendumVetoRecord.exists = true;
    }

    function _openSubLegalMeasureRepealIfNeeded(
        SenateTypes.SubLegalMeasureRepealRecord storage repealRecord,
        LegislationTypes.LegislationRecord memory legislationRecord,
        uint64 currentTimestamp
    ) private {
        if (repealRecord.exists && !repealRecord.finalized) {
            return;
        }

        uint64 attemptNonce = repealRecord.attemptNonce + 1;
        repealRecord.measureId = legislationRecord.measureId;
        repealRecord.repealId = _subLegalMeasureRepealId(legislationRecord.measureId, attemptNonce);
        repealRecord.attemptNonce = attemptNonce;
        repealRecord.createdAt = currentTimestamp;
        repealRecord.deadline = currentTimestamp + SUB_LEGAL_REPEAL_VOTING_PERIOD;
        repealRecord.finalizedAt = 0;
        repealRecord.repealedAt = 0;
        repealRecord.supportSnapshot = 0;
        repealRecord.requiredSupportSnapshot = _minimumSupport();
        repealRecord.exists = true;
        repealRecord.finalized = false;
        repealRecord.repealed = false;
    }

    function _requireCancelableAction(bytes32 actionId)
        private
        view
        returns (GovernanceTypes.ActionRecord memory actionRecord)
    {
        actionRecord = _actionTimelock.getAction(actionId);
        if (!_currentSenatePowersPolicy().isActionCancellationAllowed(actionRecord)) {
            revert SenateProcessNotAllowed(actionId);
        }
    }

    /// @dev A failed cancellation check must still allow the vote to close.
    function _isActionCancelable(bytes32 actionId) private view returns (bool cancelable) {
        GovernanceTypes.ActionRecord memory actionRecord = _actionTimelock.getAction(actionId);
        return _currentSenatePowersPolicy().isActionCancellationAllowed(actionRecord);
    }

    function _requireVetoEligibleReferendum(bytes32 referendumId)
        private
        view
        returns (ReferendumTypes.ReferendumRecord memory referendumRecord)
    {
        IReferendumRegistry referendumRegistry = IReferendumRegistry(_currentReferendumApp().referendumRegistry());
        referendumRecord = referendumRegistry.getReferendum(referendumId);
        if (
            referendumRecord.referendumId == bytes32(0)
                || referendumRecord.status != ReferendumTypes.ReferendumStatus.Active
                || block.timestamp < referendumRecord.startTime || block.timestamp >= referendumRecord.endTime
                || referendumRecord.referendumClass == ReferendumTypes.ReferendumClass.ConstitutionalAmendment
                || (referendumRecord.referendumClass == ReferendumTypes.ReferendumClass.ModuleGovernance
                    && referendumRecord.targetModule == KernelModuleIds.SENATE_APP)
        ) {
            revert SenateProcessNotAllowed(referendumId);
        }
    }

    function _requireSubLegalMeasureRepealable(bytes32 measureId)
        private
        view
        returns (LegislationTypes.LegislationRecord memory legislationRecord)
    {
        legislationRecord = _legislationRegistry.getLegislationRecord(measureId);
        if (
            legislationRecord.measureId == bytes32(0) || !legislationRecord.active || legislationRecord.repealed
                || !LegislationTypes.isSubLegalTier(legislationRecord.tier)
        ) {
            revert SenateProcessNotAllowed(measureId);
        }
    }

    /// @dev A failed repeal check must still allow the vote to close.
    function _isSubLegalMeasureRepealable(bytes32 measureId) private view returns (bool repealable) {
        LegislationTypes.LegislationRecord memory legislationRecord =
            _legislationRegistry.getLegislationRecord(measureId);
        return legislationRecord.measureId != bytes32(0) && legislationRecord.active && !legislationRecord.repealed
            && LegislationTypes.isSubLegalTier(legislationRecord.tier);
    }

    function _requireVoteOpen(uint64 deadline) private view {
        if (deadline == 0 || block.timestamp >= deadline) {
            revert SenateVoteNotOpen(deadline, uint64(block.timestamp));
        }
    }

    function _requireVoteFinalizable(uint64 deadline) private view {
        if (deadline == 0 || block.timestamp < deadline) {
            revert SenateVoteNotFinalizable(deadline, uint64(block.timestamp));
        }
    }

    /// @dev Suspensions and renewals end no later than the action's expiry. Cancellation is a separate vote.
    function _boundedSuspensionDeadline(uint64 currentTimestamp, uint64 actionExpiresAt)
        private
        view
        returns (uint64 suspendedUntil)
    {
        // Widen before adding: even a replacement policy's maximum uint64 duration cannot overflow before the
        // existing action-expiry cap applies. The narrowed branch is proven no greater than a uint64 expiry.
        uint256 requestedDeadline =
            uint256(currentTimestamp) + _currentSenatePowersPolicy().disbursementSuspensionPeriod();
        suspendedUntil = requestedDeadline > actionExpiresAt ? actionExpiresAt : uint64(requestedDeadline);
    }

    function _requireSuspendableDisbursement(bytes32 actionId)
        private
        view
        returns (GovernanceTypes.ActionRecord memory actionRecord)
    {
        actionRecord = _actionTimelock.getAction(actionId);
        if (
            actionRecord.actionType != GovernanceTypes.ActionType.TreasuryDisbursement
                || actionRecord.state != GovernanceTypes.ActionState.Queued
        ) {
            revert SenateProcessNotAllowed(actionId);
        }
    }

    function _requireDisbursementSuspensionReasonAuthor(bytes32 actionId, uint32 seatIndex, address caller)
        private
        view
    {
        _requireSeatHolder(seatIndex, caller);
        if (!_isSupportActive(seatIndex, _disbursementSuspensionSupports[actionId][seatIndex], 0, 0)) {
            revert SenateSupportNotActive(actionId, seatIndex);
        }
    }

    /// @inheritdoc ISenateApp
    function requiredSupport() public view returns (uint256 count) {
        return _threshold(_senateSeatRegistry.occupiedSeatCount(), _minimumSupport());
    }

    function _minimumSupport() private view returns (uint32 floor) {
        floor = _currentSenatePowersPolicy().minimumActionCancellationSupport();
        if (floor < 2) floor = 2;
    }

    function _threshold(uint32 occupied, uint32 floor) private pure returns (uint32 count) {
        count = occupied / 2 + 1;
        if (count < floor) count = floor;
    }

    /// @dev Only repeatable sub-legal votes use an attempt nonce. Suspensions have no voting deadline.
    function _supportCount(
        mapping(uint32 => SenateTypes.VoteSupport) storage seatSupports,
        uint64 attemptNonce,
        uint64 deadline
    ) private view returns (uint256 count) {
        // Read the seat count from the registry so a replacement policy cannot hide seats or extend the loop.
        uint32 seatCount = _senateSeatRegistry.totalSeats();
        for (uint32 seatIndex = 0; seatIndex < seatCount; ++seatIndex) {
            if (
                seatSupports[seatIndex].supported
                    && _isSupportActive(seatIndex, seatSupports[seatIndex], attemptNonce, deadline)
            ) {
                count += 1;
            }
        }
    }

    /// @dev A change of holder invalidates a vote only while voting is open.
    function _isSupportActive(
        uint32 seatIndex,
        SenateTypes.VoteSupport memory support,
        uint64 attemptNonce,
        uint64 deadline
    ) private view returns (bool active) {
        if (!support.supported || support.option != SenateTypes.VoteOption.For || support.attemptNonce != attemptNonce)
        {
            return false;
        }

        return _senateSeatRegistry.occupancyContinued(seatIndex, support.seatOccupancyNonce, deadline);
    }

    function _subLegalMeasureRepealId(bytes32 measureId, uint64 attemptNonce) private view returns (bytes32 repealId) {
        return keccak256(abi.encode(block.chainid, address(this), "senate-sub-legal-repeal", measureId, attemptNonce));
    }

    function _currentSenatePowersPolicy() private view returns (ISenatePowersPolicy policy) {
        return ISenatePowersPolicy(_kernel.getModule(KernelModuleIds.SENATE_POWERS_POLICY));
    }

    function _currentReferendumApp() private view returns (IReferendumApp referendumApp_) {
        return IReferendumApp(_kernel.getModule(KernelModuleIds.REFERENDUM_APP));
    }
}
