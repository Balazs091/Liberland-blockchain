// SPDX-License-Identifier: MIT
pragma solidity 0.9.0;

import {ICabinetApp} from "../interfaces/ICabinetApp.sol";
import {ICitizenEligibilityPolicy} from "../interfaces/ICitizenEligibilityPolicy.sol";
import {ICongressCandidateRegistry} from "../interfaces/ICongressCandidateRegistry.sol";
import {IConstitutionKernel} from "../interfaces/IConstitutionKernel.sol";
import {IExecutiveRegistry} from "../interfaces/IExecutiveRegistry.sol";
import {IIdentityRegistry} from "../interfaces/IIdentityRegistry.sol";
import {IOfficeRegistry} from "../interfaces/IOfficeRegistry.sol";
import {KernelModuleIds} from "../libraries/KernelModuleIds.sol";
import {ExecutiveTypes} from "../types/ExecutiveTypes.sol";

/// @title CabinetApp
/// @notice Congress appoints the Prime Minister by a strict majority of occupied seats (Constitution Art V §1-2).
///         Removal requires at least the original winning vote count, even if occupancy changes.
///         The Prime Minister fills vacant or expired Cabinet seats. Only Congress can dismiss a minister,
///         subject to the appointing vote count unless the appointing Prime Minister opens the motion.
/// @dev Anyone may finalize a vote. Only active members' ballots from the current Congress term count.
///      Each appointment, removal or dismissal has a separate nonce to prevent ballot reuse.
///      CabinetApp writes the Executive registry and manages office authority for mapped ministries.
contract CabinetApp is ICabinetApp {
    /// @dev Five 365-day years, independent of leap days.
    uint64 internal constant PRIME_MINISTER_TERM = 1825 days;
    uint64 internal constant MINISTER_TERM = 1825 days;

    IExecutiveRegistry private immutable _executiveRegistry;
    ICongressCandidateRegistry private immutable _congressCandidateRegistry;
    IIdentityRegistry private immutable _identityRegistry;
    IOfficeRegistry private immutable _officeRegistry;
    address private immutable _kernel;

    /// @dev A zero office ID means the ministry has no operational office here.
    mapping(ExecutiveTypes.MinistryKind ministry => bytes32 officeId) private _ministryOfficeId;

    struct CongressBallot {
        address target;
        bytes32 voterPersonId;
        bytes32 targetPersonId;
        uint256 congressCycleId;
        uint64 ballotNonce;
        uint64 castAt;
    }

    mapping(address voter => CongressBallot ballot) private _appointmentBallots;
    // Only the last wallet to cast a ballot for this person counts, even if they return to an earlier wallet.
    mapping(bytes32 voterPersonId => address latestWallet) private _appointmentVoterWallets;
    mapping(address voter => CongressBallot ballot) private _removalBallots;
    mapping(ExecutiveTypes.MinistryKind ministry => mapping(address voter => CongressBallot ballot)) private
        _dismissalBallots;

    uint64 private _appointmentNonce;
    uint64 private _removalNonce;
    mapping(ExecutiveTypes.MinistryKind ministry => uint64 nonce) private _dismissalNonce;
    mapping(ExecutiveTypes.MinistryKind ministry => uint256 congressCycle) private _pmMotionCycle;

    /// @param executiveRegistryAddress The Executive registry mutated as the standing authority.
    /// @param congressCandidateRegistryAddress The Congress candidate registry used to resolve members and cycles.
    /// @param citizenEligibilityPolicyAddress The policy used to validate Prime Minister and minister appointees.
    /// @param financeOfficeId The Finance office ID. The other three ministries have no office mapping.
    /// @param officeRegistryAddress The office registry whose ministry offices track cabinet appointments.
    constructor(
        address executiveRegistryAddress,
        address congressCandidateRegistryAddress,
        address citizenEligibilityPolicyAddress,
        bytes32 financeOfficeId,
        address officeRegistryAddress
    ) {
        if (executiveRegistryAddress == address(0) || executiveRegistryAddress.code.length == 0) {
            revert InvalidExecutiveRegistry(executiveRegistryAddress);
        }
        if (congressCandidateRegistryAddress == address(0) || congressCandidateRegistryAddress.code.length == 0) {
            revert InvalidCongressCandidateRegistry(congressCandidateRegistryAddress);
        }
        if (citizenEligibilityPolicyAddress == address(0) || citizenEligibilityPolicyAddress.code.length == 0) {
            revert InvalidCitizenEligibilityPolicy(citizenEligibilityPolicyAddress);
        }
        if (officeRegistryAddress == address(0) || officeRegistryAddress.code.length == 0) {
            revert InvalidOfficeRegistry(officeRegistryAddress);
        }

        address executiveKernel = IExecutiveRegistry(executiveRegistryAddress).kernel();
        if (executiveKernel == address(0) || executiveKernel.code.length == 0) {
            revert KernelMismatch(executiveKernel, executiveKernel);
        }

        address congressKernel = ICongressCandidateRegistry(congressCandidateRegistryAddress).kernel();
        if (congressKernel != executiveKernel) {
            revert KernelMismatch(executiveKernel, congressKernel);
        }

        // The citizen eligibility policy is not a kernel-gated registry, so its kernel is resolved through the
        // identity registry it reads, which must share the Executive registry's kernel.
        address identityRegistryAddress = ICitizenEligibilityPolicy(citizenEligibilityPolicyAddress).identityRegistry();
        if (identityRegistryAddress == address(0) || identityRegistryAddress.code.length == 0) {
            revert InvalidIdentityRegistry(identityRegistryAddress);
        }
        address identityKernel = IIdentityRegistry(identityRegistryAddress).kernel();
        if (identityKernel != executiveKernel) {
            revert KernelMismatch(executiveKernel, identityKernel);
        }

        address officeKernel = IOfficeRegistry(officeRegistryAddress).kernel();
        if (officeKernel != executiveKernel) {
            revert KernelMismatch(executiveKernel, officeKernel);
        }

        _executiveRegistry = IExecutiveRegistry(executiveRegistryAddress);
        _congressCandidateRegistry = ICongressCandidateRegistry(congressCandidateRegistryAddress);
        _identityRegistry = IIdentityRegistry(identityRegistryAddress);
        _officeRegistry = IOfficeRegistry(officeRegistryAddress);
        _kernel = executiveKernel;

        _ministryOfficeId[ExecutiveTypes.MinistryKind.Finance] = financeOfficeId;

        // Start book nonces at 1 so a never-voted member's default (zero) ballot never matches an open book.
        _appointmentNonce = 1;
        _removalNonce = 1;
    }

    /// @inheritdoc ICabinetApp
    function executiveRegistry() external view returns (address registryAddress) {
        return address(_executiveRegistry);
    }

    /// @inheritdoc ICabinetApp
    function congressCandidateRegistry() external view returns (address registryAddress) {
        return address(_congressCandidateRegistry);
    }

    /// @inheritdoc ICabinetApp
    function citizenEligibilityPolicy() external view returns (address policyAddress) {
        return address(_currentCitizenEligibilityPolicy());
    }

    /// @inheritdoc ICabinetApp
    function officeRegistry() external view returns (address registryAddress) {
        return address(_officeRegistry);
    }

    /// @inheritdoc ICabinetApp
    function ministryOfficeId(ExecutiveTypes.MinistryKind ministry) external view returns (bytes32 officeId) {
        return _ministryOfficeId[ministry];
    }

    /// @inheritdoc ICabinetApp
    function identityRegistry() external view returns (address registryAddress) {
        return address(_identityRegistry);
    }

    /// @inheritdoc ICabinetApp
    function kernel() external view returns (address kernelAddress) {
        return _kernel;
    }

    /// @inheritdoc ICabinetApp
    function primeMinisterTerm() external pure returns (uint64 termSeconds) {
        return PRIME_MINISTER_TERM;
    }

    /// @inheritdoc ICabinetApp
    function ministerTerm() external pure returns (uint64 termSeconds) {
        return MINISTER_TERM;
    }

    /// @inheritdoc ICabinetApp
    function primeMinister() external view returns (address primeMinisterAddress) {
        return _executiveRegistry.primeMinister();
    }

    /// @inheritdoc ICabinetApp
    function getPrimeMinister() external view returns (ExecutiveTypes.PrimeMinisterRecord memory record) {
        return _executiveRegistry.getPrimeMinister();
    }

    /// @inheritdoc ICabinetApp
    function isPrimeMinisterInTerm() external view returns (bool inTerm) {
        return _executiveRegistry.isPrimeMinisterInTerm();
    }

    /// @inheritdoc ICabinetApp
    function primeMinisterAppointmentSupport() external view returns (uint32 appointmentSupport) {
        return _executiveRegistry.primeMinisterAppointmentSupport();
    }

    /// @inheritdoc ICabinetApp
    function getMinister(ExecutiveTypes.MinistryKind ministry)
        external
        view
        returns (ExecutiveTypes.MinisterRecord memory record)
    {
        return _executiveRegistry.getMinister(ministry);
    }

    /// @inheritdoc ICabinetApp
    function isMinisterInTerm(ExecutiveTypes.MinistryKind ministry) external view returns (bool inTerm) {
        return _executiveRegistry.isMinisterInTerm(ministry);
    }

    /// @inheritdoc ICabinetApp
    function appointmentVoteCount(address candidate) external view returns (uint256 voteCount) {
        return _appointmentVoteCount(candidate);
    }

    /// @inheritdoc ICabinetApp
    function removalVoteCount() external view returns (uint256 voteCount) {
        return _countCurrentCongressBallots(_removalBallots, _removalNonce);
    }

    /// @inheritdoc ICabinetApp
    function dismissalVoteCount(ExecutiveTypes.MinistryKind ministry) external view returns (uint256 voteCount) {
        return _countCurrentCongressBallots(_dismissalBallots[ministry], _dismissalNonce[ministry]);
    }

    /// @inheritdoc ICabinetApp
    function getAppointmentBallot(address voter)
        external
        view
        returns (address candidate, uint256 congressCycleId, uint64 appointmentNonce)
    {
        CongressBallot memory ballot = _appointmentBallots[voter];
        return (ballot.target, ballot.congressCycleId, ballot.ballotNonce);
    }

    /// @inheritdoc ICabinetApp
    function getRemovalBallot(address voter)
        external
        view
        returns (address targetPrimeMinister, uint256 congressCycleId, uint64 removalNonce)
    {
        CongressBallot memory ballot = _removalBallots[voter];
        return (ballot.target, ballot.congressCycleId, ballot.ballotNonce);
    }

    /// @inheritdoc ICabinetApp
    function getDismissalBallot(ExecutiveTypes.MinistryKind ministry, address voter)
        external
        view
        returns (address targetMinister, uint256 congressCycleId, uint64 dismissalNonce)
    {
        CongressBallot memory ballot = _dismissalBallots[ministry][voter];
        return (ballot.target, ballot.congressCycleId, ballot.ballotNonce);
    }

    /// @inheritdoc ICabinetApp
    function canAppointPrimeMinister(address candidate) external view returns (bool appointable) {
        if (_executiveRegistry.isPrimeMinisterInTerm()) {
            return false;
        }
        if (!_currentCitizenEligibilityPolicy().isEligibleForAppointment(candidate)) {
            return false;
        }
        if (_isSittingMinister(candidate)) {
            return false;
        }

        return _appointmentVoteCount(candidate) * 2 > _occupiedSeatCount();
    }

    /// @inheritdoc ICabinetApp
    function canRemovePrimeMinister() external view returns (bool removable) {
        if (!_executiveRegistry.isPrimeMinisterInTerm()) {
            return false;
        }

        return _countCurrentCongressBallots(_removalBallots, _removalNonce)
            >= _executiveRegistry.primeMinisterAppointmentSupport();
    }

    /// @inheritdoc ICabinetApp
    function canDismissMinister(ExecutiveTypes.MinistryKind ministry) external view returns (bool dismissable) {
        uint256 required = requiredDismissalVotes(ministry);
        return required != 0
            && _countCurrentCongressBallots(_dismissalBallots[ministry], _dismissalNonce[ministry]) >= required;
    }

    /// @inheritdoc ICabinetApp
    function requiredDismissalVotes(ExecutiveTypes.MinistryKind ministry) public view returns (uint256) {
        if (ministry == ExecutiveTypes.MinistryKind.Undefined || !_executiveRegistry.isMinisterInTerm(ministry)) {
            return 0;
        }
        return _dismissalThreshold(_executiveRegistry.getMinister(ministry), _occupiedSeatCount());
    }

    function _dismissalThreshold(ExecutiveTypes.MinisterRecord memory record, uint256 seats)
        private
        view
        returns (uint256)
    {
        uint256 majority = seats / 2 + 1;
        if (record.appointingSupport <= majority) return majority;
        uint256 motion = _pmMotionCycle[record.ministry];
        return motion != 0 && motion == _currentCongressCycleId() ? majority : record.appointingSupport;
    }

    /// @inheritdoc ICabinetApp
    function initiateMinisterDismissal(ExecutiveTypes.MinistryKind ministry) external {
        _requireSittingPrimeMinister(msg.sender);
        if (!_executiveRegistry.isMinisterInTerm(ministry)) revert MinisterNotInTerm(ministry);
        ExecutiveTypes.MinisterRecord memory record = _executiveRegistry.getMinister(ministry);
        if (record.appointingMandate == 0 || record.appointingMandate != _executiveRegistry.primeMinisterMandate()) {
            revert NotAppointingPrimeMinister();
        }
        uint256 cycleId = _currentCongressCycleId();
        // An endorsement cannot retroactively lower the threshold of a Congress motion.
        if (
            _pmMotionCycle[ministry] == cycleId
                || _countCurrentCongressBallots(_dismissalBallots[ministry], _dismissalNonce[ministry]) != 0
        ) {
            revert DismissalAlreadyStarted();
        }
        _pmMotionCycle[ministry] = cycleId;
        emit MinisterDismissalInitiated(ministry, cycleId);
    }

    /// @inheritdoc ICabinetApp
    function voteForPrimeMinister(address candidate) external {
        _requireActiveCongressMember(msg.sender);
        if (!_currentCitizenEligibilityPolicy().isEligibleForAppointment(candidate)) {
            revert CandidateNotInGoodStanding(candidate);
        }

        uint256 cycleId = _currentCongressCycleId();
        uint64 nonce = _appointmentNonce;
        uint64 castAt = uint64(block.timestamp);
        bytes32 voterPersonId = _identityRegistry.resolveWalletToPersonId(msg.sender);
        _appointmentVoterWallets[voterPersonId] = msg.sender;

        _appointmentBallots[msg.sender] = CongressBallot({
            target: candidate,
            voterPersonId: voterPersonId,
            targetPersonId: _identityRegistry.resolveWalletToPersonId(candidate),
            congressCycleId: cycleId,
            ballotNonce: nonce,
            castAt: castAt
        });

        emit PrimeMinisterVoteCast(msg.sender, candidate, cycleId, nonce, castAt);
    }

    /// @inheritdoc ICabinetApp
    function appointPrimeMinister(address candidate) external {
        if (_executiveRegistry.isPrimeMinisterInTerm()) {
            revert PrimeMinisterAlreadyInTerm(_executiveRegistry.primeMinister());
        }
        if (!_currentCitizenEligibilityPolicy().isEligibleForAppointment(candidate)) {
            revert CandidateNotInGoodStanding(candidate);
        }
        // Enforce the same person-bound incompatibility in both appointment directions, including migration.
        if (_isSittingMinister(candidate)) {
            revert MinisterAlreadyServing(candidate);
        }

        uint256 voteCount = _appointmentVoteCount(candidate);
        uint256 occupiedSeats = _occupiedSeatCount();
        if (voteCount * 2 <= occupiedSeats) {
            revert AppointmentMajorityNotReached(candidate, voteCount, occupiedSeats);
        }

        bytes32 personId = _identityRegistry.resolveWalletToPersonId(candidate);
        uint64 termStart = uint64(block.timestamp);
        uint64 termEnd = termStart + PRIME_MINISTER_TERM;
        // forge-lint: disable-next-line(unsafe-typecast)
        uint32 appointmentSupport = uint32(voteCount);

        // Void every appointment ballot for the next contest and reset the removal book for the fresh tenure.
        _appointmentNonce += 1;
        _removalNonce += 1;

        _executiveRegistry.setPrimeMinister(candidate, personId, termStart, termEnd, appointmentSupport);

        emit PrimeMinisterAppointed(
            candidate, personId, voteCount, occupiedSeats, termStart, termEnd, uint64(block.timestamp)
        );
    }

    /// @inheritdoc ICabinetApp
    function voteToRemovePrimeMinister() external {
        _requireActiveCongressMember(msg.sender);
        if (!_executiveRegistry.isPrimeMinisterInTerm()) {
            revert NoPrimeMinisterInTerm();
        }

        address sittingPrimeMinister = _executiveRegistry.primeMinister();
        uint256 cycleId = _currentCongressCycleId();
        uint64 nonce = _removalNonce;
        uint64 castAt = uint64(block.timestamp);

        _removalBallots[msg.sender] = CongressBallot({
            target: sittingPrimeMinister,
            voterPersonId: _identityRegistry.resolveWalletToPersonId(msg.sender),
            targetPersonId: _executiveRegistry.getPrimeMinister().personId,
            congressCycleId: cycleId,
            ballotNonce: nonce,
            castAt: castAt
        });

        emit PrimeMinisterRemovalVoteCast(msg.sender, sittingPrimeMinister, cycleId, nonce, castAt);
    }

    /// @inheritdoc ICabinetApp
    function removePrimeMinister() external {
        if (!_executiveRegistry.isPrimeMinisterInTerm()) {
            revert NoPrimeMinisterInTerm();
        }

        address sittingPrimeMinister = _executiveRegistry.primeMinister();
        uint256 removalVotes = _countCurrentCongressBallots(_removalBallots, _removalNonce);
        uint256 appointmentSupport = _executiveRegistry.primeMinisterAppointmentSupport();
        if (removalVotes < appointmentSupport) {
            revert RemovalThresholdNotReached(removalVotes, appointmentSupport);
        }

        // Void the removal book so stale removal ballots never carry into a future tenure.
        _removalNonce += 1;

        _executiveRegistry.clearPrimeMinister();

        emit PrimeMinisterRemoved(sittingPrimeMinister, removalVotes, appointmentSupport, uint64(block.timestamp));
    }

    /// @inheritdoc ICabinetApp
    function resignPrimeMinister() external {
        ExecutiveTypes.PrimeMinisterRecord memory record = _executiveRegistry.getPrimeMinister();
        if (!record.active || !_isActiveWalletForPerson(msg.sender, record.personId)) {
            revert NotPrimeMinister(msg.sender);
        }

        _removalNonce += 1;

        _executiveRegistry.clearPrimeMinister();

        emit PrimeMinisterResigned(msg.sender, uint64(block.timestamp));
    }

    /// @inheritdoc ICabinetApp
    function appointMinister(ExecutiveTypes.MinistryKind ministry, address minister) external {
        _requireSittingPrimeMinister(msg.sender);
        if (ministry == ExecutiveTypes.MinistryKind.Undefined) {
            revert InvalidMinistry(ministry);
        }
        // Only Congress may dismiss a serving minister. The Prime Minister cannot replace one by appointment.
        if (_executiveRegistry.isMinisterInTerm(ministry)) {
            revert MinisterSlotOccupied(ministry, _executiveRegistry.getMinister(ministry).minister);
        }
        if (!_currentCitizenEligibilityPolicy().isEligibleForAppointment(minister)) {
            revert CandidateNotInGoodStanding(minister);
        }
        if (_identityRegistry.resolveWalletToPersonId(minister) == _executiveRegistry.getPrimeMinister().personId) {
            revert InvalidMinisterCandidate(minister);
        }
        if (_isSittingMinister(minister)) {
            revert MinisterAlreadyServing(minister);
        }

        bytes32 personId = _identityRegistry.resolveWalletToPersonId(minister);
        uint64 termStart = uint64(block.timestamp);
        uint64 termEnd = termStart + MINISTER_TERM;

        // Reset this ministry's dismissal book for the fresh minister tenure.
        _dismissalNonce[ministry] += 1;

        delete _pmMotionCycle[ministry];
        _executiveRegistry.setMinister(ministry, minister, personId, termStart, termEnd);

        emit MinisterAppointed(ministry, minister, personId, msg.sender, termStart, termEnd, uint64(block.timestamp));

        // Grant the minister operational control of the ministry's office (admin + active) where one is wired.
        _syncMinisterOffice(ministry, minister, termEnd, true);
    }

    /// @inheritdoc ICabinetApp
    function voteToDismissMinister(ExecutiveTypes.MinistryKind ministry) external {
        _requireActiveCongressMember(msg.sender);
        if (ministry == ExecutiveTypes.MinistryKind.Undefined) {
            revert InvalidMinistry(ministry);
        }
        if (!_executiveRegistry.isMinisterInTerm(ministry)) {
            revert MinisterNotInTerm(ministry);
        }

        address sittingMinister = _executiveRegistry.getMinister(ministry).minister;
        uint256 cycleId = _currentCongressCycleId();
        uint64 nonce = _dismissalNonce[ministry];
        uint64 castAt = uint64(block.timestamp);

        _dismissalBallots[ministry][msg.sender] = CongressBallot({
            target: sittingMinister,
            voterPersonId: _identityRegistry.resolveWalletToPersonId(msg.sender),
            targetPersonId: _executiveRegistry.getMinister(ministry).personId,
            congressCycleId: cycleId,
            ballotNonce: nonce,
            castAt: castAt
        });

        emit MinisterDismissalVoteCast(ministry, msg.sender, sittingMinister, cycleId, nonce, castAt);
    }

    /// @inheritdoc ICabinetApp
    function dismissMinister(ExecutiveTypes.MinistryKind ministry) external {
        if (ministry == ExecutiveTypes.MinistryKind.Undefined) {
            revert InvalidMinistry(ministry);
        }
        if (!_executiveRegistry.isMinisterInTerm(ministry)) {
            revert MinisterNotInTerm(ministry);
        }

        ExecutiveTypes.MinisterRecord memory record = _executiveRegistry.getMinister(ministry);
        address sittingMinister = record.minister;
        uint256 dismissalVotes = _countCurrentCongressBallots(_dismissalBallots[ministry], _dismissalNonce[ministry]);
        uint256 occupiedSeats = _occupiedSeatCount();
        if (dismissalVotes * 2 <= occupiedSeats) {
            revert DismissalMajorityNotReached(ministry, dismissalVotes, occupiedSeats);
        }

        uint256 required = _dismissalThreshold(record, occupiedSeats);
        if (dismissalVotes < required) revert AppointingSupportNotReached(dismissalVotes, required);

        // Void this ministry's dismissal book; the slot is left vacant for the Prime Minister to re-appoint.
        _dismissalNonce[ministry] += 1;

        _executiveRegistry.clearMinister(ministry);

        emit MinisterDismissed(ministry, sittingMinister, dismissalVotes, occupiedSeats, uint64(block.timestamp));

        // Deactivate the ministry's office (where one is wired): no operations run without a sitting minister.
        _syncMinisterOffice(ministry, address(0), 0, false);
    }

    /// @inheritdoc ICabinetApp
    function retireExpiredMinister(ExecutiveTypes.MinistryKind ministry) external {
        if (ministry == ExecutiveTypes.MinistryKind.Undefined) {
            revert InvalidMinistry(ministry);
        }

        ExecutiveTypes.MinisterRecord memory record = _executiveRegistry.getMinister(ministry);
        if (!record.active) {
            revert NotMinister(ministry, address(0));
        }
        // Only an out-of-term minister can be retired this way; an in-term minister is removable only by Congress.
        if (_executiveRegistry.isMinisterInTerm(ministry)) {
            revert MinisterStillInTerm(ministry);
        }

        _dismissalNonce[ministry] += 1;
        _executiveRegistry.clearMinister(ministry);

        emit MinisterTermRetired(ministry, record.minister, uint64(block.timestamp), msg.sender);

        // Deactivate the ministry's office (where one is wired): out-of-term officials keep no operational authority.
        _syncMinisterOffice(ministry, address(0), 0, false);
    }

    /// @inheritdoc ICabinetApp
    function resignMinister(ExecutiveTypes.MinistryKind ministry) external {
        if (ministry == ExecutiveTypes.MinistryKind.Undefined) {
            revert InvalidMinistry(ministry);
        }

        ExecutiveTypes.MinisterRecord memory record = _executiveRegistry.getMinister(ministry);
        if (!record.active || !_isActiveWalletForPerson(msg.sender, record.personId)) {
            revert NotMinister(ministry, msg.sender);
        }

        _dismissalNonce[ministry] += 1;

        _executiveRegistry.clearMinister(ministry);

        emit MinisterResigned(ministry, msg.sender, uint64(block.timestamp));

        // Deactivate the ministry's office (where one is wired): no operations run without a sitting minister.
        _syncMinisterOffice(ministry, address(0), 0, false);
    }

    function _appointmentVoteCount(address candidate) private view returns (uint256 voteCount) {
        if (candidate == address(0)) {
            return 0;
        }

        bytes32 candidateId = _identityRegistry.resolveWalletToPersonId(candidate);
        if (!_isActiveWalletForPerson(candidate, candidateId)) return 0;
        uint256 cycleId = _currentCongressCycleId();
        uint64 nonce = _appointmentNonce;
        address[] memory members = _congressCandidateRegistry.currentCongressMembers();
        for (uint256 index = 0; index < members.length; ++index) {
            CongressBallot storage ballot = _appointmentBallots[members[index]];
            if (
                ballot.congressCycleId == cycleId && ballot.ballotNonce == nonce && ballot.target == candidate
                    && ballot.targetPersonId == candidateId
                    && _appointmentVoterWallets[ballot.voterPersonId] == members[index]
                    && _isActiveWalletForPerson(members[index], ballot.voterPersonId)
            ) {
                voteCount += 1;
            }
        }
    }

    function _countCurrentCongressBallots(mapping(address => CongressBallot) storage ballots, uint64 nonce)
        private
        view
        returns (uint256 voteCount)
    {
        uint256 cycleId = _currentCongressCycleId();
        address[] memory members = _congressCandidateRegistry.currentCongressMembers();
        for (uint256 index = 0; index < members.length; ++index) {
            CongressBallot storage ballot = ballots[members[index]];
            if (
                ballot.congressCycleId == cycleId && ballot.ballotNonce == nonce
                    && _isActiveWalletForPerson(members[index], ballot.voterPersonId)
            ) {
                voteCount += 1;
            }
        }
    }

    function _isSittingMinister(address wallet) private view returns (bool serving) {
        bytes32 personId = _identityRegistry.resolveWalletToPersonId(wallet);
        ExecutiveTypes.MinistryKind[4] memory ministries = [
            ExecutiveTypes.MinistryKind.Finance,
            ExecutiveTypes.MinistryKind.ForeignAffairs,
            ExecutiveTypes.MinistryKind.Interior,
            ExecutiveTypes.MinistryKind.Justice
        ];
        for (uint256 index = 0; index < ministries.length; ++index) {
            // Use the term check from isMinisterInTerm without a second registry read.
            ExecutiveTypes.MinisterRecord memory record = _executiveRegistry.getMinister(ministries[index]);
            if (record.active && block.timestamp < record.termEnd && record.personId == personId) {
                return true;
            }
        }

        return false;
    }

    /// @dev Appointment grants office authority until the term ends. Dismissal, resignation and retirement
    ///      revoke the admin and deactivate the office. Skip unchanged flags because setOfficeActive rejects them.
    function _syncMinisterOffice(
        ExecutiveTypes.MinistryKind ministry,
        address minister,
        uint64 authorizationEndsAt,
        bool appointed
    ) private {
        bytes32 officeId = _ministryOfficeId[ministry];
        if (officeId == bytes32(0)) {
            return;
        }

        if (appointed) {
            _officeRegistry.transferOfficeAdminForTerm(
                officeId, minister, _identityRegistry.resolveWalletToPersonId(minister), authorizationEndsAt
            );
            if (!_officeRegistry.getOfficeRecord(officeId).active) {
                _officeRegistry.setOfficeActive(officeId, true);
            }
        } else {
            _officeRegistry.revokeOfficeAdmin(officeId);
            if (_officeRegistry.getOfficeRecord(officeId).active) {
                _officeRegistry.setOfficeActive(officeId, false);
            }
        }
    }

    function _requireActiveCongressMember(address caller) private view {
        if (!_congressCandidateRegistry.isActiveCongressMember(caller)) {
            revert NotCongressMember(caller);
        }
    }

    function _requireSittingPrimeMinister(address caller) private view {
        ExecutiveTypes.PrimeMinisterRecord memory record = _executiveRegistry.getPrimeMinister();
        if (!_isActiveWalletForPerson(caller, record.personId) || !_executiveRegistry.isPrimeMinisterInTerm()) {
            revert NotPrimeMinister(caller);
        }
    }

    function _isActiveWalletForPerson(address wallet, bytes32 personId) private view returns (bool active) {
        return wallet != address(0) && personId != bytes32(0) && _identityRegistry.activeWalletOf(personId) == wallet;
    }

    function _currentCongressCycleId() private view returns (uint256 cycleId) {
        return _congressCandidateRegistry.getCurrentOfficeTerm().cycleId;
    }

    function _occupiedSeatCount() private view returns (uint256 occupiedSeats) {
        return _congressCandidateRegistry.getCurrentOfficeTerm().occupiedSeatCount;
    }

    function _currentCitizenEligibilityPolicy() private view returns (ICitizenEligibilityPolicy policy) {
        return
            ICitizenEligibilityPolicy(
                IConstitutionKernel(_kernel).getModule(KernelModuleIds.CITIZEN_ELIGIBILITY_POLICY)
            );
    }
}
