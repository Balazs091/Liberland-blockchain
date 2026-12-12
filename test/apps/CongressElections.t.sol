// SPDX-License-Identifier: MIT
pragma solidity 0.9.0;

import {Test} from "forge-std/Test.sol";

import {CongressElectionApp} from "../../contracts/apps/CongressElectionApp.sol";
import {ConstitutionKernel} from "../../contracts/core/ConstitutionKernel.sol";
import {ICandidateEligibilityPolicy} from "../../contracts/interfaces/ICandidateEligibilityPolicy.sol";
import {ICitizenEligibilityPolicy} from "../../contracts/interfaces/ICitizenEligibilityPolicy.sol";
import {ICongressCandidateRegistry} from "../../contracts/interfaces/ICongressCandidateRegistry.sol";
import {ICongressElectionApp} from "../../contracts/interfaces/ICongressElectionApp.sol";
import {ICongressRankingStore} from "../../contracts/interfaces/ICongressRankingStore.sol";
import {ICongressElectionPolicy} from "../../contracts/interfaces/ICongressElectionPolicy.sol";
import {IIdentityRegistry} from "../../contracts/interfaces/IIdentityRegistry.sol";
import {IStakeRegistry} from "../../contracts/interfaces/IStakeRegistry.sol";
import {IVotingPowerPolicy} from "../../contracts/interfaces/IVotingPowerPolicy.sol";
import {KernelModuleIds} from "../../contracts/libraries/KernelModuleIds.sol";
import {MockModule} from "../../contracts/mocks/MockModule.sol";
import {CandidateEligibilityPolicy} from "../../contracts/policies/CandidateEligibilityPolicy.sol";
import {MembershipRegistry} from "../../contracts/registries/MembershipRegistry.sol";
import {JusticeCitizenEligibilityPolicy} from "../../contracts/policies/JusticeCitizenEligibilityPolicy.sol";
import {CitizenEligibilityPolicy} from "../../contracts/policies/CitizenEligibilityPolicy.sol";
import {CongressElectionPolicy} from "../../contracts/policies/CongressElectionPolicy.sol";
import {UnstakingPolicy} from "../../contracts/policies/UnstakingPolicy.sol";
import {VotingPowerPolicy} from "../../contracts/policies/VotingPowerPolicy.sol";
import {CongressCandidateRegistry} from "../../contracts/registries/CongressCandidateRegistry.sol";
import {ElectorateRegistry} from "../../contracts/registries/ElectorateRegistry.sol";
import {IdentityRegistry} from "../../contracts/registries/IdentityRegistry.sol";
import {StakeRegistry} from "../../contracts/registries/StakeRegistry.sol";
import {ElectionTypes} from "../../contracts/types/ElectionTypes.sol";
import {IdentityTypes} from "../../contracts/types/IdentityTypes.sol";

/// @notice Shared setup for Congress elections, voter registration and ballots.
abstract contract CongressElectionFixture is Test {
    uint256 internal constant MINIMUM_CITIZEN_STAKE = 5_000;
    uint256 internal constant MINIMUM_CANDIDATE_STAKE = 6_000;
    uint256 internal constant CANDIDATE_BOND_REQUIREMENT = 6_000;
    uint32 internal constant SEAT_COUNT = 2;
    uint32 internal constant RUNNER_UP_COUNT = 2;
    uint32 internal constant MAX_CANDIDATE_COUNT = 8;
    uint64 internal constant MINIMUM_NOMINATION_DURATION = 2 days;
    uint64 internal constant MINIMUM_VOTING_DURATION = 3 days;
    uint64 internal constant MAX_SCHEDULE_LEAD_TIME = 14 days;
    uint64 internal constant ELECTION_CYCLE_DURATION = 5 days;

    bytes32 internal constant PERSON_ONE_ID = bytes32(uint256(1));
    bytes32 internal constant PERSON_TWO_ID = bytes32(uint256(2));
    bytes32 internal constant PERSON_THREE_ID = bytes32(uint256(3));
    bytes32 internal constant PERSON_FOUR_ID = bytes32(uint256(4));
    bytes32 internal constant PERSON_FIVE_ID = bytes32(uint256(5));
    bytes32 internal constant PERSON_SIX_ID = bytes32(uint256(6));
    bytes32 internal constant PERSON_SEVEN_ID = bytes32(uint256(7));

    address internal constant WALLET_ONE = address(0xA11CE);
    address internal constant WALLET_TWO = address(0xB0B);
    address internal constant WALLET_THREE = address(0xCAFE);
    address internal constant WALLET_FOUR = address(0xD00D);
    address internal constant WALLET_FIVE = address(0xE111);
    address internal constant WALLET_SIX = address(0xF222);
    address internal constant WALLET_ONE_NEW = address(0x9999);
    address internal constant WALLET_TWO_NEW = address(0x8888);
    address internal constant WALLET_SEVEN = address(0x7777);

    uint256 internal arbitraryExecutionCount;

    ConstitutionKernel internal kernel;
    MockModule internal identityAuthority;
    MockModule internal stakeAuthority;
    IdentityRegistry internal identityRegistry;
    StakeRegistry internal stakeRegistry;
    CitizenEligibilityPolicy internal citizenEligibilityPolicy;
    CandidateEligibilityPolicy internal candidateEligibilityPolicy;
    VotingPowerPolicy internal votingPowerPolicy;
    ElectorateRegistry internal electorateRegistry;
    CongressCandidateRegistry internal congressCandidateRegistry;
    CongressElectionPolicy internal congressElectionPolicy;
    CongressElectionApp internal congressElectionApp;

    function setUp() public virtual {
        _deployFoundation();
        _deployCongressElectionSystem();
        _registerDefaultCitizens();
        vm.roll(block.number + 1);
    }

    function _deployFoundation() internal {
        kernel = new ConstitutionKernel(address(this));

        identityAuthority = new MockModule(keccak256("identity-authority"));
        stakeAuthority = new MockModule(keccak256("stake-authority"));

        kernel.bootstrapSetModule(KernelModuleIds.IDENTITY_REGISTRY_AUTHORITY, address(identityAuthority));
        kernel.bootstrapSetModule(KernelModuleIds.STAKE_REGISTRY_AUTHORITY, address(stakeAuthority));
        kernel.bootstrapSetModule(KernelModuleIds.LLM_STAKING_VAULT, address(stakeAuthority));

        identityRegistry = new IdentityRegistry(address(kernel));
        stakeRegistry = new StakeRegistry(address(kernel));
        citizenEligibilityPolicy =
            new CitizenEligibilityPolicy(address(identityRegistry), address(stakeRegistry), MINIMUM_CITIZEN_STAKE);
        candidateEligibilityPolicy = new CandidateEligibilityPolicy(
            address(identityRegistry),
            address(stakeRegistry),
            address(citizenEligibilityPolicy),
            MINIMUM_CANDIDATE_STAKE
        );
        electorateRegistry = new ElectorateRegistry(address(kernel), address(identityRegistry), address(stakeRegistry));
        votingPowerPolicy = new VotingPowerPolicy(
            address(identityRegistry),
            address(stakeRegistry),
            address(citizenEligibilityPolicy),
            address(electorateRegistry)
        );

        kernel.bootstrapSetModule(KernelModuleIds.IDENTITY_REGISTRY, address(identityRegistry));
        kernel.bootstrapSetModule(KernelModuleIds.STAKE_REGISTRY, address(stakeRegistry));
    }

    function _deployCongressElectionSystem() internal {
        congressCandidateRegistry = new CongressCandidateRegistry(address(kernel));
        congressElectionPolicy = new CongressElectionPolicy(
            address(candidateEligibilityPolicy),
            address(votingPowerPolicy),
            SEAT_COUNT,
            RUNNER_UP_COUNT,
            MAX_CANDIDATE_COUNT,
            CANDIDATE_BOND_REQUIREMENT,
            MINIMUM_NOMINATION_DURATION,
            MINIMUM_VOTING_DURATION,
            MAX_SCHEDULE_LEAD_TIME,
            ELECTION_CYCLE_DURATION
        );
        congressElectionApp = new CongressElectionApp(
            address(identityRegistry),
            address(congressCandidateRegistry),
            address(candidateEligibilityPolicy),
            address(congressElectionPolicy)
        );

        kernel.bootstrapSetModule(KernelModuleIds.CONGRESS_CANDIDATE_REGISTRY_AUTHORITY, address(congressElectionApp));
        kernel.bootstrapSetModule(KernelModuleIds.CITIZEN_ELIGIBILITY_POLICY, address(citizenEligibilityPolicy));
        kernel.bootstrapSetModule(KernelModuleIds.CANDIDATE_ELIGIBILITY_POLICY, address(candidateEligibilityPolicy));
        kernel.bootstrapSetModule(KernelModuleIds.VOTING_POWER_POLICY, address(votingPowerPolicy));
        kernel.bootstrapSetModule(KernelModuleIds.ELECTORATE_REGISTRY, address(electorateRegistry));
        kernel.bootstrapSetModule(KernelModuleIds.CONGRESS_ELECTION_POLICY, address(congressElectionPolicy));
    }

    function _registerDefaultCitizens() internal {
        _registerCitizen(PERSON_ONE_ID, WALLET_ONE, 9_000);
        _registerCitizen(PERSON_TWO_ID, WALLET_TWO, 8_000);
        _registerCitizen(PERSON_THREE_ID, WALLET_THREE, 7_000);
        _registerCitizen(PERSON_FOUR_ID, WALLET_FOUR, 6_500);
        _registerCitizen(PERSON_FIVE_ID, WALLET_FIVE, 5_500);
        _registerCitizen(PERSON_SIX_ID, WALLET_SIX, 5_000);
    }

    function bump() external {
        arbitraryExecutionCount += 1;
    }

    function _assertOpenAdmissionCount(uint256 count) internal {
        // Exclude citizen registration from the gas count. Meter candidate admission and each counting batch.
        vm.pauseGasMetering();
        for (uint256 i; i < count; ++i) {
            _registerCitizen(bytes32(1000 + i), address(uint160(1000 + i)), 6_000);
        }
        vm.resumeGasMetering();
        vm.roll(block.number + 1);
        (uint256 cycleId, ElectionTypes.CongressCycleRecord memory cycle) = _createCycle();
        vm.warp(cycle.nominationStart);
        // Admit candidates in reverse order. The canonical address breaks ties on application time.
        for (uint256 i = count; i > 0; --i) {
            _applyCandidate(cycleId, address(uint160(999 + i)), "open candidate");
        }
        assertEq(congressCandidateRegistry.getCycleCandidateCount(cycleId), count);
        assertEq(congressCandidateRegistry.getCycle(cycleId).maxCandidateCount, 0);
        vm.warp(cycle.votingEnd);
        uint256 rounds;
        while (congressCandidateRegistry.getCycle(cycleId).status != ElectionTypes.ElectionStatus.Finalized) {
            uint256 beforeCount = _rankingProgress(cycleId).processedCount;
            vm.cool(address(congressCandidateRegistry));
            vm.cool(address(identityRegistry));
            vm.cool(address(stakeRegistry));
            uint256 gasBefore = gasleft();
            congressElectionApp.finalizeElection(cycleId);
            uint256 gasUsed = gasBefore - gasleft();
            assertLt(gasUsed, 12_000_000, "bounded finalization chunk must fit a capped transaction");
            emit log_named_uint("finalization chunk execution gas", gasUsed);
            uint256 afterCount = _rankingProgress(cycleId).processedCount;
            assertLe(afterCount - beforeCount, 32);
            ++rounds;
            assertLe(rounds, (count + 31) / 32 + 2);
        }
        assertEq(rounds, (count + 31) / 32);
        assertEq(congressCandidateRegistry.getElectedCandidateAt(cycleId, 0), address(1000));
        assertEq(congressCandidateRegistry.getElectedCandidateAt(cycleId, 1), address(1001));
        assertEq(congressCandidateRegistry.getRunnerUpAt(cycleId, 0), address(1002));
        assertEq(congressElectionApp.createNextElectionCycle(), cycleId + 1);
        assertEq(congressCandidateRegistry.getCycleCandidateCount(cycleId + 1), SEAT_COUNT);
        ElectionTypes.CongressCycleRecord memory next = congressCandidateRegistry.getCycle(cycleId + 1);
        vm.warp(next.nominationStart);
        for (uint256 i = 2; i < 20; ++i) {
            _applyCandidate(cycleId + 1, address(uint160(1000 + i)), "challenger");
        }
        assertEq(congressCandidateRegistry.getCycleCandidateCount(cycleId + 1), 20);
    }

    function _createCycle() internal returns (uint256 cycleId, ElectionTypes.CongressCycleRecord memory cycleRecord) {
        uint64 nominationStart = uint64(block.timestamp + 1 days);
        uint64 votingStart = nominationStart + MINIMUM_NOMINATION_DURATION;
        uint64 votingEnd = votingStart + MINIMUM_VOTING_DURATION;

        cycleId = congressElectionApp.createElectionCycle(nominationStart, votingStart, votingEnd);
        cycleRecord = congressCandidateRegistry.getCycle(cycleId);
    }

    function _rankingProgress(uint256 cycleId) internal view returns (ElectionTypes.FinalizationProgress memory) {
        return ICongressRankingStore(congressCandidateRegistry.rankingStore()).progress(cycleId);
    }

    function _finalizeDefaultCongressTerm() internal returns (uint256 cycleId) {
        ElectionTypes.CongressCycleRecord memory cycleRecord;
        (cycleId, cycleRecord) = _createCycle();

        vm.warp(cycleRecord.nominationStart);
        _applyAllDefaultCandidates(cycleId);

        vm.warp(cycleRecord.votingStart);
        _castFullWeightBallot(WALLET_ONE, cycleId, WALLET_THREE);
        _castFullWeightBallot(WALLET_TWO, cycleId, WALLET_ONE);
        _castFullWeightBallot(WALLET_THREE, cycleId, WALLET_ONE);
        _castFullWeightBallot(WALLET_FOUR, cycleId, WALLET_TWO);
        _castFullWeightBallot(WALLET_FIVE, cycleId, WALLET_THREE);
        _castFullWeightBallot(WALLET_SIX, cycleId, WALLET_FOUR);

        vm.warp(cycleRecord.votingEnd);
        congressElectionApp.finalizeElection(cycleId);
    }

    function _applyAllDefaultCandidates(uint256 cycleId) internal {
        _applyCandidate(cycleId, WALLET_ONE, "candidate-1");
        _applyCandidate(cycleId, WALLET_TWO, "candidate-2");
        _applyCandidate(cycleId, WALLET_THREE, "candidate-3");
        _applyCandidate(cycleId, WALLET_FOUR, "candidate-4");
    }

    function _applyCandidate(uint256 cycleId, address candidate, string memory seed) internal {
        vm.prank(candidate);
        congressElectionApp.applyAsCandidate(cycleId, keccak256(bytes(seed)), string.concat("ipfs://", seed));
    }

    function _castFullWeightBallot(address voter, uint256 cycleId, address candidate) internal {
        vm.startPrank(voter);
        congressElectionApp.castBallot(cycleId, _asAddressArray(candidate), _asIntArray(_voterWeight(voter)));
        vm.stopPrank();
    }

    function _castBallot(address voter, uint256 cycleId, address[] memory candidates, int256[] memory allocations)
        internal
    {
        vm.startPrank(voter);
        congressElectionApp.castBallot(cycleId, candidates, allocations);
        vm.stopPrank();
    }

    function _assertCandidateOutcome(
        uint256 cycleId,
        address candidate,
        ElectionTypes.CandidateStatus expectedStatus,
        uint32 expectedRank,
        int256 expectedVoteTotal
    ) internal view {
        ElectionTypes.CongressCandidateRecord memory candidateRecord =
            congressCandidateRegistry.getCandidate(cycleId, candidate);
        assertEq(uint256(candidateRecord.status), uint256(expectedStatus));
        assertEq(candidateRecord.rank, expectedRank);
        assertEq(candidateRecord.voteTotal, expectedVoteTotal);
    }

    function _assertCandidateStatus(uint256 cycleId, address candidate, ElectionTypes.CandidateStatus expectedStatus)
        internal
        view
    {
        ElectionTypes.CongressCandidateRecord memory candidateRecord =
            congressCandidateRegistry.getCandidate(cycleId, candidate);
        assertEq(uint256(candidateRecord.status), uint256(expectedStatus));
    }

    function _assertAutoIncumbentCandidate(uint256 cycleId, address candidate) internal view {
        ElectionTypes.CongressCandidateRecord memory candidateRecord =
            congressCandidateRegistry.getCandidate(cycleId, candidate);
        assertEq(uint256(candidateRecord.status), uint256(ElectionTypes.CandidateStatus.Accepted));
        assertEq(
            candidateRecord.applicationHash,
            keccak256(
                abi.encode(
                    keccak256("LiberlandCongressIncumbentCandidacy(uint256 cycleId,address incumbent)"),
                    cycleId,
                    candidate
                )
            )
        );
        assertEq(candidateRecord.applicationURI, "liberland://congress/incumbent-candidacy");
    }

    function _assertSeatHolder(
        uint32 seatIndex,
        uint256 cycleId,
        address expectedHolder,
        uint32 expectedRank,
        bool expectedFilledFromRunnerUp
    ) internal view {
        ElectionTypes.CongressSeatRecord memory seatRecord = congressCandidateRegistry.getSeatRecord(seatIndex);
        assertEq(seatRecord.cycleId, cycleId);
        assertEq(seatRecord.holder, expectedHolder);
        assertEq(seatRecord.seatIndex, seatIndex);
        assertEq(seatRecord.sourceRank, expectedRank);
        assertEq(seatRecord.filledFromRunnerUp, expectedFilledFromRunnerUp);
    }

    function _voterWeight(address voter) internal view returns (int256 weight) {
        return int256(uint256(votingPowerPolicy.votingPower(voter)));
    }

    function _asAddressArray(address first) internal pure returns (address[] memory values) {
        values = new address[](1);
        values[0] = first;
    }

    function _asAddressArray(address first, address second) internal pure returns (address[] memory values) {
        values = new address[](2);
        values[0] = first;
        values[1] = second;
    }

    function _asAddressArray(address first, address second, address third)
        internal
        pure
        returns (address[] memory values)
    {
        values = new address[](3);
        values[0] = first;
        values[1] = second;
        values[2] = third;
    }

    function _asIntArray(int256 first) internal pure returns (int256[] memory values) {
        values = new int256[](1);
        values[0] = first;
    }

    function _asIntArray(int256 first, int256 second) internal pure returns (int256[] memory values) {
        values = new int256[](2);
        values[0] = first;
        values[1] = second;
    }

    function _asIntArray(int256 first, int256 second, int256 third) internal pure returns (int256[] memory values) {
        values = new int256[](3);
        values[0] = first;
        values[1] = second;
        values[2] = third;
    }

    function _registerCitizen(bytes32 personId, address wallet, uint256 activeStake) internal {
        _setIdentityRecord(personId, _defaultIdentityInput());
        _setWalletLink(personId, wallet, IdentityTypes.WalletLinkStatus.Active);
        _increaseStake(personId, activeStake);
    }

    function _setIdentityRecord(bytes32 personId, IdentityTypes.IdentityRecordInput memory input) internal {
        vm.prank(address(identityAuthority));
        identityRegistry.setIdentityRecord(personId, input);
    }

    function _setWalletLink(bytes32 personId, address wallet, IdentityTypes.WalletLinkStatus status) internal {
        vm.prank(address(identityAuthority));
        identityRegistry.setWalletLink(personId, wallet, status);
    }

    function _increaseStake(bytes32 personId, uint256 amount) internal {
        vm.prank(address(stakeAuthority));
        stakeRegistry.increaseStake(personId, amount);
    }

    function _defaultIdentityInput() internal pure returns (IdentityTypes.IdentityRecordInput memory input) {
        return IdentityTypes.IdentityRecordInput({
            metadataHash: keccak256("citizen-metadata"),
            metadataURI: "ipfs://citizen",
            verificationStatus: IdentityTypes.VerificationStatus.Verified,
            citizenshipStatus: IdentityTypes.CitizenshipStatus.Citizen,
            ageClass: IdentityTypes.AgeClass.Adult,
            correctionFlag: false,
            finalSuspension: false
        });
    }
}

/// @notice Covers Congress election scheduling, signed ballots, ranked outcomes, and runner-up replacement.
contract CongressElectionsTest is CongressElectionFixture {
    function test_RecallAfterCitizenshipLossUpdatesThePublicReadSurface() public {
        // Read the current module addresses before submitting a ballot.
        assertEq(congressElectionApp.identityRegistry(), address(identityRegistry));
        assertEq(congressElectionApp.congressCandidateRegistry(), address(congressCandidateRegistry));
        assertEq(congressElectionApp.candidateEligibilityPolicy(), address(candidateEligibilityPolicy));
        assertEq(congressElectionApp.congressElectionPolicy(), address(congressElectionPolicy));
        assertEq(congressElectionApp.votingPowerPolicy(), address(votingPowerPolicy));
        assertEq(congressElectionApp.currentCongressCycleId(), 0);
        uint256 cycleId = _finalizeDefaultCongressTerm();
        assertEq(congressElectionApp.currentCongressCycleId(), cycleId);
        assertTrue(congressElectionApp.isCongressMember(WALLET_ONE));

        vm.expectRevert(abi.encodeWithSelector(ICongressElectionApp.MemberStillEligible.selector, WALLET_ONE));
        congressElectionApp.recallMember(WALLET_ONE);
        IdentityTypes.IdentityRecordInput memory changed = _defaultIdentityInput();
        changed.citizenshipStatus = IdentityTypes.CitizenshipStatus.Revoked;
        _setIdentityRecord(PERSON_ONE_ID, changed);
        vm.prank(address(0xBEEF));
        (uint32 seatIndex, address replacement) = congressElectionApp.recallMember(WALLET_ONE);
        assertEq(seatIndex, 0);
        assertEq(replacement, WALLET_TWO);
        assertFalse(congressElectionApp.isCongressMember(WALLET_ONE));
        assertTrue(congressElectionApp.isCongressMember(WALLET_TWO));
        assertEq(congressElectionApp.currentCongressCycleId(), cycleId);
        _assertSeatHolder(0, cycleId, WALLET_TWO, 3, true);
        vm.expectRevert(abi.encodeWithSelector(ICongressElectionApp.NotActiveCongressMember.selector, WALLET_ONE));
        congressElectionApp.recallMember(WALLET_ONE);
    }

    function test_Recall_DoesNotVacateSeatAfterStakeFallsBelowMinimum() public {
        uint256 cycleId = _finalizeDefaultCongressTerm();
        uint256 stake = stakeRegistry.activeStakeOf(PERSON_ONE_ID);
        vm.prank(address(stakeAuthority));
        stakeRegistry.slashStake(PERSON_ONE_ID, stake);
        assertFalse(stakeRegistry.isInWelfare(PERSON_ONE_ID));
        assertFalse(congressElectionPolicy.isEligibleCandidate(WALLET_ONE));

        _assertRecallKeepsSeat(cycleId);
    }

    function test_Recall_DoesNotVacateSeatDuringUnstakingWelfare() public {
        uint256 cycleId = _finalizeDefaultCongressTerm();
        UnstakingPolicy unstakingPolicy = new UnstakingPolicy(address(stakeRegistry), 30 days, 10_000);
        kernel.bootstrapSetModule(KernelModuleIds.UNSTAKING_POLICY, address(unstakingPolicy));
        vm.prank(address(stakeAuthority));
        stakeRegistry.unstake(PERSON_ONE_ID);
        assertGt(stakeRegistry.activeStakeOf(PERSON_ONE_ID), MINIMUM_CANDIDATE_STAKE);
        assertTrue(stakeRegistry.isInWelfare(PERSON_ONE_ID));
        assertFalse(congressElectionPolicy.isEligibleCandidate(WALLET_ONE));

        _assertRecallKeepsSeat(cycleId);
    }

    function test_Recall_DoesNotVacateSeatDuringCitizenshipSuspension() public {
        uint256 cycleId = _finalizeDefaultCongressTerm();
        IdentityTypes.IdentityRecordInput memory changed = _defaultIdentityInput();
        changed.citizenshipStatus = IdentityTypes.CitizenshipStatus.Suspended;
        _setIdentityRecord(PERSON_ONE_ID, changed);
        assertFalse(congressElectionPolicy.isEligibleCandidate(WALLET_ONE));

        _assertRecallKeepsSeat(cycleId);
    }

    function _assertRecallKeepsSeat(uint256 cycleId) private {
        vm.expectRevert(abi.encodeWithSelector(ICongressElectionApp.MemberStillEligible.selector, WALLET_ONE));
        vm.prank(address(0xBEEF));
        congressElectionApp.recallMember(WALLET_ONE);
        assertTrue(congressElectionApp.isCongressMember(WALLET_ONE));
        assertFalse(congressElectionApp.isCongressMember(WALLET_TWO));
        _assertSeatHolder(0, cycleId, WALLET_ONE, 1, false);
    }

    function testFuzz_Constructor_RejectsOverflowingScheduleDuration(uint8 field, uint64 duration) public {
        field = uint8(bound(field, 0, 3));
        duration = uint64(bound(duration, uint256(type(uint32).max) + 1, type(uint64).max));
        uint64[4] memory durations =
            [MINIMUM_NOMINATION_DURATION, MINIMUM_VOTING_DURATION, MAX_SCHEDULE_LEAD_TIME, ELECTION_CYCLE_DURATION];
        durations[field] = duration;
        if (field < 2) {
            vm.expectRevert(abi.encodeWithSelector(CongressElectionPolicy.InvalidDuration.selector, duration));
        } else if (field == 2) {
            vm.expectRevert(
                abi.encodeWithSelector(
                    CongressElectionPolicy.InvalidScheduleLeadTime.selector, duration, MINIMUM_NOMINATION_DURATION
                )
            );
        } else {
            vm.expectRevert(
                abi.encodeWithSelector(
                    CongressElectionPolicy.InvalidCycleDuration.selector,
                    duration,
                    MINIMUM_NOMINATION_DURATION,
                    MINIMUM_VOTING_DURATION
                )
            );
        }
        new CongressElectionPolicy(
            address(candidateEligibilityPolicy),
            address(votingPowerPolicy),
            SEAT_COUNT,
            RUNNER_UP_COUNT,
            MAX_CANDIDATE_COUNT,
            CANDIDATE_BOND_REQUIREMENT,
            durations[0],
            durations[1],
            durations[2],
            durations[3]
        );
    }

    function test_InterfacesExposeSelectors() public pure {
        assertTrue(ICandidateEligibilityPolicy.isEligibleCandidate.selector != bytes4(0));
        assertTrue(ICongressCandidateRegistry.createCycle.selector != bytes4(0));
        assertTrue(ICongressCandidateRegistry.recordBallot.selector != bytes4(0));
        assertTrue(ICongressCandidateRegistry.vacateAndFillSeatForPerson.selector != bytes4(0));
        assertTrue(ICongressElectionPolicy.cycleDuration.selector != bytes4(0));
        assertTrue(ICongressElectionPolicy.votingWeight.selector != bytes4(0));
        assertTrue(ICongressElectionApp.createElectionCycle.selector != bytes4(0));
        assertTrue(ICongressElectionApp.createNextElectionCycle.selector != bytes4(0));
        assertTrue(ICongressElectionApp.previewNextElectionWindow.selector != bytes4(0));
        assertTrue(ICongressElectionApp.castBallot.selector != bytes4(0));
        assertTrue(ICongressElectionApp.resignSeat.selector != bytes4(0));
        assertTrue(ICongressElectionApp.recallUnrepresentedSeat.selector != bytes4(0));
        assertTrue(ICitizenEligibilityPolicy.isCitizenInGoodStanding.selector != bytes4(0));
        assertTrue(IIdentityRegistry.resolveWalletToPersonId.selector != bytes4(0));
        assertTrue(IStakeRegistry.activeStakeOf.selector != bytes4(0));
        assertTrue(IVotingPowerPolicy.votingPower.selector != bytes4(0));
    }

    function test_CreateVoteFinalize_ResolvesTopNAndRunnerUps() public {
        (uint256 cycleId, ElectionTypes.CongressCycleRecord memory cycleRecord) = _createCycle();

        vm.warp(cycleRecord.nominationStart);
        _applyCandidate(cycleId, WALLET_ONE, "candidate-1");
        _applyCandidate(cycleId, WALLET_TWO, "candidate-2");
        _applyCandidate(cycleId, WALLET_THREE, "candidate-3");
        _applyCandidate(cycleId, WALLET_FOUR, "candidate-4");

        vm.warp(cycleRecord.votingStart);
        _castFullWeightBallot(WALLET_ONE, cycleId, WALLET_THREE);
        _castFullWeightBallot(WALLET_TWO, cycleId, WALLET_ONE);
        _castFullWeightBallot(WALLET_THREE, cycleId, WALLET_ONE);
        _castFullWeightBallot(WALLET_FOUR, cycleId, WALLET_TWO);
        _castFullWeightBallot(WALLET_FIVE, cycleId, WALLET_THREE);
        _castFullWeightBallot(WALLET_SIX, cycleId, WALLET_FOUR);

        vm.warp(cycleRecord.votingEnd);
        congressElectionApp.finalizeElection(cycleId);

        ElectionTypes.CongressCycleRecord memory finalizedCycle = congressCandidateRegistry.getCycle(cycleId);
        assertEq(uint256(finalizedCycle.status), uint256(ElectionTypes.ElectionStatus.Finalized));
        assertEq(finalizedCycle.electedCount, SEAT_COUNT);
        assertEq(finalizedCycle.runnerUpSlotCount, RUNNER_UP_COUNT);

        _assertCandidateOutcome(cycleId, WALLET_ONE, ElectionTypes.CandidateStatus.Elected, 1, 15_000);
        _assertCandidateOutcome(cycleId, WALLET_THREE, ElectionTypes.CandidateStatus.Elected, 2, 14_500);
        _assertCandidateOutcome(cycleId, WALLET_TWO, ElectionTypes.CandidateStatus.RunnerUp, 3, 6_500);
        _assertCandidateOutcome(cycleId, WALLET_FOUR, ElectionTypes.CandidateStatus.RunnerUp, 4, 5_000);

        assertEq(congressCandidateRegistry.getElectedCandidateCount(cycleId), 2);
        assertEq(congressCandidateRegistry.getElectedCandidateAt(cycleId, 0), WALLET_ONE);
        assertEq(congressCandidateRegistry.getElectedCandidateAt(cycleId, 1), WALLET_THREE);
        assertEq(congressCandidateRegistry.getRunnerUpCount(cycleId), 2);
        assertEq(congressCandidateRegistry.getRunnerUpAt(cycleId, 0), WALLET_TWO);
        assertEq(congressCandidateRegistry.getRunnerUpAt(cycleId, 1), WALLET_FOUR);

        ElectionTypes.CongressOfficeTerm memory officeTerm = congressCandidateRegistry.getCurrentOfficeTerm();
        assertEq(officeTerm.cycleId, cycleId);
        assertEq(officeTerm.seatCount, SEAT_COUNT);
        assertEq(officeTerm.occupiedSeatCount, SEAT_COUNT);
        assertEq(officeTerm.runnerUpCount, RUNNER_UP_COUNT);
        assertEq(officeTerm.nextRunnerUpIndex, 0);

        _assertSeatHolder(0, cycleId, WALLET_ONE, 1, false);
        _assertSeatHolder(1, cycleId, WALLET_THREE, 2, false);
        assertTrue(congressElectionApp.isCongressMember(WALLET_ONE));
        assertTrue(congressElectionApp.isCongressMember(WALLET_THREE));
        assertFalse(congressElectionApp.isCongressMember(WALLET_TWO));

        address[] memory currentMembers = congressCandidateRegistry.currentCongressMembers();
        assertEq(currentMembers.length, 2);
        assertEq(currentMembers[0], WALLET_ONE);
        assertEq(currentMembers[1], WALLET_THREE);

        assertEq(congressCandidateRegistry.latestCycleId(), cycleId);
        assertEq(congressElectionApp.createNextElectionCycle(), cycleId + 1);
        ElectionTypes.CongressCycleRecord memory nextCycle = congressCandidateRegistry.getCycle(cycleId + 1);
        assertEq(congressCandidateRegistry.latestCycleId(), cycleId + 1);
        assertEq(uint256(nextCycle.status), uint256(ElectionTypes.ElectionStatus.CandidateRegistration));
        assertEq(nextCycle.nominationStart, cycleRecord.votingEnd);
        assertEq(nextCycle.votingStart, cycleRecord.votingEnd + MINIMUM_NOMINATION_DURATION);
        assertEq(nextCycle.votingEnd, cycleRecord.votingEnd + ELECTION_CYCLE_DURATION);
    }

    function test_InitialElectionWindow_RejectsMaximumVotingEndFromUnregisteredCaller() public {
        address caller = address(0xBAD);
        assertFalse(identityRegistry.hasActiveWalletLink(caller));
        uint64 nominationStart = uint64(block.timestamp);
        uint64 votingStart = nominationStart + MINIMUM_NOMINATION_DURATION;
        vm.prank(caller);
        vm.expectRevert(
            abi.encodeWithSelector(
                ICongressElectionApp.InvalidElectionWindow.selector, nominationStart, votingStart, type(uint64).max
            )
        );
        congressElectionApp.createElectionCycle(nominationStart, votingStart, type(uint64).max);
        assertEq(congressCandidateRegistry.latestCycleId(), 0);
    }

    function test_InitialElectionWindow_RejectsOneSecondOverPolicyDuration() public {
        uint64 nominationStart = uint64(block.timestamp);
        uint64 votingStart = nominationStart + MINIMUM_NOMINATION_DURATION;
        uint64 votingEnd = nominationStart + ELECTION_CYCLE_DURATION + 1;
        vm.expectRevert(
            abi.encodeWithSelector(
                ICongressElectionApp.InvalidElectionWindow.selector, nominationStart, votingStart, votingEnd
            )
        );
        congressElectionApp.createElectionCycle(nominationStart, votingStart, votingEnd);
        assertEq(congressCandidateRegistry.latestCycleId(), 0);
    }

    function test_InitialElectionWindow_AcceptsExactPolicyDuration() public {
        uint64 nominationStart = uint64(block.timestamp);
        uint64 votingStart = nominationStart + MINIMUM_NOMINATION_DURATION;
        uint64 votingEnd = nominationStart + ELECTION_CYCLE_DURATION;
        uint256 cycleId = congressElectionApp.createElectionCycle(nominationStart, votingStart, votingEnd);
        ElectionTypes.CongressCycleRecord memory cycle = congressCandidateRegistry.getCycle(cycleId);
        assertEq(cycle.nominationStart, nominationStart);
        assertEq(cycle.votingStart, votingStart);
        assertEq(cycle.votingEnd, votingEnd);
        vm.warp(votingEnd);
        congressElectionApp.finalizeElection(cycleId);
        assertEq(congressElectionApp.createNextElectionCycle(), cycleId + 1);
    }

    function test_InitialElectionWindow_AcceptsShorterCycleAndKeepsRecurringCadence() public {
        uint64 recurringDuration = ELECTION_CYCLE_DURATION + 1 days;
        CongressElectionPolicy policy = new CongressElectionPolicy(
            address(candidateEligibilityPolicy),
            address(votingPowerPolicy),
            SEAT_COUNT,
            RUNNER_UP_COUNT,
            MAX_CANDIDATE_COUNT,
            CANDIDATE_BOND_REQUIREMENT,
            MINIMUM_NOMINATION_DURATION,
            MINIMUM_VOTING_DURATION,
            MAX_SCHEDULE_LEAD_TIME,
            recurringDuration
        );
        kernel.bootstrapSetModule(KernelModuleIds.CONGRESS_ELECTION_POLICY, address(policy));
        (uint256 cycleId, ElectionTypes.CongressCycleRecord memory cycle) = _createCycle();
        assertLt(cycle.votingEnd - cycle.nominationStart, recurringDuration);
        vm.warp(cycle.votingEnd);
        congressElectionApp.finalizeElection(cycleId);
        uint256 nextCycleId = congressElectionApp.createNextElectionCycle();
        ElectionTypes.CongressCycleRecord memory next = congressCandidateRegistry.getCycle(nextCycleId);
        assertEq(next.votingEnd - next.nominationStart, recurringDuration);
    }

    function test_InitialElectionWindow_StillRejectsShortNominationAndVotingPeriods() public {
        uint64 nominationStart = uint64(block.timestamp);
        uint64 votingStart = nominationStart + MINIMUM_NOMINATION_DURATION - 1;
        uint64 votingEnd = nominationStart + ELECTION_CYCLE_DURATION;
        vm.expectRevert(
            abi.encodeWithSelector(
                ICongressElectionApp.InvalidElectionWindow.selector, nominationStart, votingStart, votingEnd
            )
        );
        congressElectionApp.createElectionCycle(nominationStart, votingStart, votingEnd);

        votingStart = nominationStart + MINIMUM_NOMINATION_DURATION;
        votingEnd = votingStart + MINIMUM_VOTING_DURATION - 1;
        vm.expectRevert(
            abi.encodeWithSelector(
                ICongressElectionApp.InvalidElectionWindow.selector, nominationStart, votingStart, votingEnd
            )
        );
        congressElectionApp.createElectionCycle(nominationStart, votingStart, votingEnd);
        assertEq(congressCandidateRegistry.latestCycleId(), 0);
    }

    function test_CreateNextElectionCycle_UsesPolicyCadenceForInitialCycle() public {
        uint64 expectedNominationStart = uint64(block.timestamp);
        uint64 expectedVotingStart = expectedNominationStart + MINIMUM_NOMINATION_DURATION;
        uint64 expectedVotingEnd = expectedNominationStart + ELECTION_CYCLE_DURATION;

        (uint64 nominationStart, uint64 votingStart, uint64 votingEnd) = congressElectionApp.previewNextElectionWindow();
        assertEq(nominationStart, expectedNominationStart);
        assertEq(votingStart, expectedVotingStart);
        assertEq(votingEnd, expectedVotingEnd);

        uint256 cycleId = congressElectionApp.createNextElectionCycle();
        ElectionTypes.CongressCycleRecord memory cycleRecord = congressCandidateRegistry.getCycle(cycleId);

        assertEq(cycleId, 1);
        assertEq(cycleRecord.nominationStart, expectedNominationStart);
        assertEq(cycleRecord.votingStart, expectedVotingStart);
        assertEq(cycleRecord.votingEnd, expectedVotingEnd);
        assertEq(cycleRecord.votingPowerSnapshotBlock, block.number - 1);
        assertEq(cycleRecord.policy, address(congressElectionPolicy));
    }

    function test_BallotLimitsMatchIndividualSnapshotReads() public {
        (, ElectionTypes.CongressCycleRecord memory cycle) = _createCycle();
        uint48 snapshot = cycle.votingPowerSnapshotBlock;
        (uint256 weight, uint32 positive, uint256 negative) =
            congressElectionPolicy.ballotLimitsAt(WALLET_ONE, snapshot);
        assertGt(weight, 0);
        assertEq(weight, congressElectionPolicy.votingWeightAt(WALLET_ONE, snapshot));
        assertEq(positive, congressElectionPolicy.maxPositiveCandidates());
        assertEq(negative, congressElectionPolicy.maxNegativeAllocationAt(WALLET_ONE, snapshot));
        (weight,, negative) = congressElectionPolicy.ballotLimitsAt(address(0xBAAD), snapshot);
        assertEq(weight, 0);
        assertEq(negative, 0);
    }

    function test_ActiveElectionKeepsItsStartingPolicyAfterKernelReplacement() public {
        (uint256 cycleId, ElectionTypes.CongressCycleRecord memory cycleRecord) = _createCycle();
        CongressElectionPolicy replacementPolicy = new CongressElectionPolicy(
            address(candidateEligibilityPolicy),
            address(votingPowerPolicy),
            1,
            1,
            2,
            CANDIDATE_BOND_REQUIREMENT,
            MINIMUM_NOMINATION_DURATION,
            MINIMUM_VOTING_DURATION,
            MAX_SCHEDULE_LEAD_TIME,
            ELECTION_CYCLE_DURATION
        );
        kernel.bootstrapSetModule(KernelModuleIds.CONGRESS_ELECTION_POLICY, address(replacementPolicy));
        ElectorateRegistry replacementElectorate =
            new ElectorateRegistry(address(kernel), address(identityRegistry), address(stakeRegistry));
        kernel.bootstrapSetModule(KernelModuleIds.ELECTORATE_REGISTRY, address(replacementElectorate));

        vm.warp(cycleRecord.nominationStart);
        _applyCandidate(cycleId, WALLET_ONE, "candidate-1");
        _applyCandidate(cycleId, WALLET_TWO, "candidate-2");

        vm.warp(cycleRecord.votingStart);
        address[] memory candidates = new address[](2);
        candidates[0] = WALLET_ONE;
        candidates[1] = WALLET_TWO;
        int256[] memory allocations = new int256[](2);
        allocations[0] = 4_500;
        allocations[1] = 4_500;
        _castBallot(WALLET_ONE, cycleId, candidates, allocations);

        assertEq(congressCandidateRegistry.getCycle(cycleId).policy, address(congressElectionPolicy));
        assertEq(congressCandidateRegistry.getBallotReceipt(cycleId, WALLET_ONE).ballotWeight, 9_000);
    }

    function testCountKeepsItsPlaceAcrossMembershipRegistryMaintenance() public {
        MembershipRegistry membership = new MembershipRegistry(address(kernel), address(identityRegistry));
        kernel.bootstrapSetModule(KernelModuleIds.MEMBERSHIP_REGISTRY, address(membership));
        kernel.bootstrapSetModule(KernelModuleIds.JUSTICE_APP, address(this));
        kernel.bootstrapSetModule(KernelModuleIds.IDENTITY_WRITER, address(this));
        JusticeCitizenEligibilityPolicy justice = new JusticeCitizenEligibilityPolicy(
            address(identityRegistry), address(stakeRegistry), MINIMUM_CITIZEN_STAKE, address(membership)
        );
        kernel.bootstrapSetModule(KernelModuleIds.CITIZEN_ELIGIBILITY_POLICY, address(justice));
        CandidateEligibilityPolicy candidates = new CandidateEligibilityPolicy(
            address(identityRegistry), address(stakeRegistry), address(justice), MINIMUM_CANDIDATE_STAKE
        );
        VotingPowerPolicy votes = new VotingPowerPolicy(
            address(identityRegistry), address(stakeRegistry), address(justice), address(electorateRegistry)
        );
        CongressElectionPolicy rules = new CongressElectionPolicy(
            address(candidates),
            address(votes),
            SEAT_COUNT,
            RUNNER_UP_COUNT,
            MAX_CANDIDATE_COUNT,
            CANDIDATE_BOND_REQUIREMENT,
            MINIMUM_NOMINATION_DURATION,
            MINIMUM_VOTING_DURATION,
            MAX_SCHEDULE_LEAD_TIME,
            ELECTION_CYCLE_DURATION
        );
        kernel.bootstrapSetModule(KernelModuleIds.CONGRESS_ELECTION_POLICY, address(rules));
        electorateRegistry.rebuild(0, identityRegistry.totalIdentityCount());
        vm.roll(block.number + 1);
        (uint256 cycle, ElectionTypes.CongressCycleRecord memory record) = _createCycle();
        vm.warp(record.nominationStart);
        _applyCandidate(cycle, WALLET_ONE, "first");
        _applyCandidate(cycle, WALLET_TWO, "second");
        vm.warp(record.votingEnd);
        congressElectionApp.finalizeElection(cycle, 1);
        ElectionTypes.FinalizationProgress memory progress = _rankingProgress(cycle);
        assertEq(progress.processedCount, 1);

        MembershipRegistry replacement = new MembershipRegistry(address(kernel), address(identityRegistry));
        kernel.bootstrapSetModule(KernelModuleIds.MEMBERSHIP_REGISTRY, address(replacement));
        vm.expectRevert(abi.encodeWithSelector(VotingPowerPolicy.InvalidPolicy.selector, address(justice)));
        congressElectionApp.finalizeElection(cycle, 1);
        assertEq(_rankingProgress(cycle).processedCount, progress.processedCount);
        assertEq(congressElectionApp.currentCongressCycleId(), 0);

        kernel.bootstrapSetModule(KernelModuleIds.MEMBERSHIP_REGISTRY, address(membership));
        congressElectionApp.finalizeElection(cycle);
        assertTrue(congressElectionApp.isCongressMember(WALLET_ONE));
        assertTrue(congressElectionApp.isCongressMember(WALLET_TWO));
    }

    function test_CreateCycleRejectsVotingPolicyBoundToPreviousElectorate() public {
        ElectorateRegistry replacementElectorate =
            new ElectorateRegistry(address(kernel), address(identityRegistry), address(stakeRegistry));
        kernel.bootstrapSetModule(KernelModuleIds.ELECTORATE_REGISTRY, address(replacementElectorate));

        vm.expectRevert(
            abi.encodeWithSelector(
                ICongressElectionApp.VotingPowerElectorateMismatch.selector,
                address(votingPowerPolicy),
                address(electorateRegistry),
                address(replacementElectorate)
            )
        );
        congressElectionApp.createNextElectionCycle();
    }

    function test_LateFinalizationPreservesUtcBoundaryAndFullCycleDuration() public {
        (uint256 cycleId, ElectionTypes.CongressCycleRecord memory cycleRecord) = _createCycle();

        vm.warp(cycleRecord.nominationStart);
        _applyCandidate(cycleId, WALLET_ONE, "candidate-1");
        _applyCandidate(cycleId, WALLET_TWO, "candidate-2");
        _applyCandidate(cycleId, WALLET_THREE, "candidate-3");
        _applyCandidate(cycleId, WALLET_FOUR, "candidate-4");

        vm.warp(cycleRecord.votingEnd + 3 hours);
        congressElectionApp.finalizeElection(cycleId);
        congressElectionApp.createNextElectionCycle();

        ElectionTypes.CongressCycleRecord memory nextCycle = congressCandidateRegistry.getCycle(cycleId + 1);
        uint64 currentTimestamp = uint64(block.timestamp);
        uint64 expectedBoundary = currentTimestamp - currentTimestamp % 1 days + cycleRecord.votingEnd % 1 days;
        if (expectedBoundary < currentTimestamp) {
            expectedBoundary += 1 days;
        }

        assertEq(nextCycle.nominationStart, expectedBoundary);
        assertEq(nextCycle.votingEnd, expectedBoundary + ELECTION_CYCLE_DURATION);
        assertEq(nextCycle.votingEnd % 1 days, cycleRecord.votingEnd % 1 days);
    }

    function test_AutoRegisteredIncumbents_ReelectWhenNoOneActs() public {
        (uint256 cycleId, ElectionTypes.CongressCycleRecord memory cycleRecord) = _createCycle();

        vm.warp(cycleRecord.nominationStart);
        _applyCandidate(cycleId, WALLET_ONE, "candidate-1");
        vm.warp(cycleRecord.nominationStart + 1);
        _applyCandidate(cycleId, WALLET_TWO, "candidate-2");

        vm.warp(cycleRecord.votingEnd);
        congressElectionApp.finalizeElection(cycleId);

        uint256 nextCycleId = congressElectionApp.createNextElectionCycle();
        ElectionTypes.CongressCycleRecord memory nextCycle = congressCandidateRegistry.getCycle(nextCycleId);

        assertEq(congressCandidateRegistry.getCycleCandidateCount(nextCycleId), 2);
        _assertAutoIncumbentCandidate(nextCycleId, WALLET_ONE);
        _assertAutoIncumbentCandidate(nextCycleId, WALLET_TWO);

        vm.warp(nextCycle.votingEnd);
        congressElectionApp.finalizeElection(nextCycleId);

        ElectionTypes.CongressOfficeTerm memory officeTerm = congressCandidateRegistry.getCurrentOfficeTerm();
        assertEq(officeTerm.cycleId, nextCycleId);
        assertEq(officeTerm.occupiedSeatCount, 2);
        assertTrue(congressElectionApp.isCongressMember(WALLET_ONE));
        assertTrue(congressElectionApp.isCongressMember(WALLET_TWO));
    }

    function test_AutoRegisteredIncumbent_CanWithdrawCandidacy() public {
        (uint256 cycleId, ElectionTypes.CongressCycleRecord memory cycleRecord) = _createCycle();

        vm.warp(cycleRecord.nominationStart);
        _applyCandidate(cycleId, WALLET_ONE, "candidate-1");
        _applyCandidate(cycleId, WALLET_TWO, "candidate-2");

        vm.warp(cycleRecord.votingEnd);
        congressElectionApp.finalizeElection(cycleId);

        uint256 nextCycleId = congressElectionApp.createNextElectionCycle();
        ElectionTypes.CongressCycleRecord memory nextCycle = congressCandidateRegistry.getCycle(nextCycleId);

        vm.prank(WALLET_ONE);
        congressElectionApp.withdrawCandidacy(nextCycleId);

        assertEq(congressCandidateRegistry.getCycleCandidateCount(nextCycleId), 1);
        _assertCandidateStatus(nextCycleId, WALLET_ONE, ElectionTypes.CandidateStatus.Withdrawn);
        _assertCandidateStatus(nextCycleId, WALLET_TWO, ElectionTypes.CandidateStatus.Accepted);

        vm.warp(nextCycle.votingEnd);
        congressElectionApp.finalizeElection(nextCycleId);

        ElectionTypes.CongressOfficeTerm memory officeTerm = congressCandidateRegistry.getCurrentOfficeTerm();
        assertEq(officeTerm.cycleId, nextCycleId);
        assertEq(officeTerm.occupiedSeatCount, 1);
        assertFalse(congressElectionApp.isCongressMember(WALLET_ONE));
        assertTrue(congressElectionApp.isCongressMember(WALLET_TWO));
    }

    function test_CastBallot_ReplacesEntireSignedBallot() public {
        (uint256 cycleId, ElectionTypes.CongressCycleRecord memory cycleRecord) = _createCycle();

        vm.warp(cycleRecord.nominationStart);
        _applyAllDefaultCandidates(cycleId);

        vm.warp(cycleRecord.votingStart);
        _castBallot(
            WALLET_ONE,
            cycleId,
            _asAddressArray(WALLET_ONE, WALLET_TWO, WALLET_THREE),
            _asIntArray(int256(4_000), int256(3_000), int256(-2_000))
        );

        ElectionTypes.BallotReceipt memory firstReceipt =
            congressCandidateRegistry.getBallotReceipt(cycleId, WALLET_ONE);
        assertEq(firstReceipt.ballotWeight, 9_000);
        assertEq(firstReceipt.positiveAllocationTotal, 7_000);
        assertEq(firstReceipt.negativeAllocationTotal, 2_000);
        assertEq(firstReceipt.allocationCount, 3);
        assertEq(congressCandidateRegistry.getCandidate(cycleId, WALLET_ONE).voteTotal, 4_000);
        assertEq(congressCandidateRegistry.getCandidate(cycleId, WALLET_TWO).voteTotal, 3_000);
        assertEq(congressCandidateRegistry.getCandidate(cycleId, WALLET_THREE).voteTotal, -2_000);

        _castBallot(
            WALLET_ONE, cycleId, _asAddressArray(WALLET_THREE, WALLET_FOUR), _asIntArray(int256(7_000), int256(2_000))
        );

        ElectionTypes.BallotReceipt memory secondReceipt =
            congressCandidateRegistry.getBallotReceipt(cycleId, WALLET_ONE);
        assertEq(secondReceipt.ballotWeight, 9_000);
        assertEq(secondReceipt.positiveAllocationTotal, 9_000);
        assertEq(secondReceipt.negativeAllocationTotal, 0);
        assertEq(secondReceipt.allocationCount, 2);
        assertEq(congressCandidateRegistry.getCandidate(cycleId, WALLET_ONE).voteTotal, 0);
        assertEq(congressCandidateRegistry.getCandidate(cycleId, WALLET_TWO).voteTotal, 0);
        assertEq(congressCandidateRegistry.getCandidate(cycleId, WALLET_THREE).voteTotal, 7_000);
        assertEq(congressCandidateRegistry.getCandidate(cycleId, WALLET_FOUR).voteTotal, 2_000);
    }

    function test_BallotRemovalFollowsPersonAfterMigrationAndAddressReassignment() public {
        (uint256 cycleId, ElectionTypes.CongressCycleRecord memory cycleRecord) = _createCycle();
        vm.warp(cycleRecord.nominationStart);
        _applyAllDefaultCandidates(cycleId);
        vm.warp(cycleRecord.votingStart);
        _castFullWeightBallot(WALLET_ONE, cycleId, WALLET_THREE);
        _setWalletLink(PERSON_ONE_ID, WALLET_ONE, IdentityTypes.WalletLinkStatus.Revoked);
        _setWalletLink(PERSON_ONE_ID, WALLET_ONE_NEW, IdentityTypes.WalletLinkStatus.Active);
        vm.prank(WALLET_ONE);
        vm.expectRevert(abi.encodeWithSelector(ICongressCandidateRegistry.InvalidVoter.selector, WALLET_ONE));
        congressElectionApp.clearBallot(cycleId);
        _setWalletLink(PERSON_TWO_ID, WALLET_TWO, IdentityTypes.WalletLinkStatus.Revoked);
        _setWalletLink(PERSON_TWO_ID, WALLET_ONE, IdentityTypes.WalletLinkStatus.Active);
        vm.prank(WALLET_ONE);
        vm.expectRevert(abi.encodeWithSelector(ICongressCandidateRegistry.VoteNotFound.selector, cycleId, WALLET_ONE));
        congressElectionApp.clearBallot(cycleId);
        assertEq(congressCandidateRegistry.getCandidate(cycleId, WALLET_THREE).voteTotal, 9_000);
        vm.prank(WALLET_ONE_NEW);
        congressElectionApp.clearBallot(cycleId);
        assertEq(congressCandidateRegistry.getCandidate(cycleId, WALLET_THREE).voteTotal, 0);
    }

    function test_CastBallot_WalletMigrationCannotDoubleVote() public {
        (uint256 cycleId, ElectionTypes.CongressCycleRecord memory cycleRecord) = _createCycle();

        vm.warp(cycleRecord.nominationStart);
        _applyAllDefaultCandidates(cycleId);

        vm.warp(cycleRecord.votingStart);
        // PERSON_ONE (stake 9,000) votes from WALLET_ONE for candidate WALLET_THREE.
        _castBallot(WALLET_ONE, cycleId, _asAddressArray(WALLET_THREE), _asIntArray(int256(9_000)));
        assertEq(congressCandidateRegistry.getCandidate(cycleId, WALLET_THREE).voteTotal, 9_000);

        // Revoke WALLET_ONE and activate a new wallet for the same person.
        _setWalletLink(PERSON_ONE_ID, WALLET_ONE, IdentityTypes.WalletLinkStatus.Revoked);
        _setWalletLink(PERSON_ONE_ID, WALLET_ONE_NEW, IdentityTypes.WalletLinkStatus.Active);

        // The new ballot replaces the earlier 9,000 votes.
        _castBallot(WALLET_ONE_NEW, cycleId, _asAddressArray(WALLET_THREE), _asIntArray(int256(9_000)));
        assertEq(congressCandidateRegistry.getCandidate(cycleId, WALLET_THREE).voteTotal, 9_000);

        assertEq(congressCandidateRegistry.getBallotReceipt(cycleId, WALLET_ONE).voter, address(0));
        assertEq(congressCandidateRegistry.getBallotReceipt(cycleId, WALLET_ONE_NEW).ballotWeight, 9_000);
    }

    function test_Candidacy_WalletMigrationCannotDuplicateAndCurrentWalletCanWithdraw() public {
        (uint256 cycleId, ElectionTypes.CongressCycleRecord memory cycleRecord) = _createCycle();

        vm.warp(cycleRecord.nominationStart);
        _applyCandidate(cycleId, WALLET_ONE, "candidate-1");
        _setWalletLink(PERSON_ONE_ID, WALLET_ONE, IdentityTypes.WalletLinkStatus.Revoked);
        _setWalletLink(PERSON_ONE_ID, WALLET_ONE_NEW, IdentityTypes.WalletLinkStatus.Active);

        ElectionTypes.CongressCandidateRecord memory migratedRecord =
            congressCandidateRegistry.getCandidate(cycleId, WALLET_ONE_NEW);
        assertEq(migratedRecord.candidate, WALLET_ONE);
        assertEq(migratedRecord.personId, PERSON_ONE_ID);
        assertEq(congressCandidateRegistry.getCycleCandidateCount(cycleId), 1);

        vm.prank(WALLET_ONE_NEW);
        vm.expectRevert(
            abi.encodeWithSelector(ICongressCandidateRegistry.CandidateAlreadyExists.selector, cycleId, WALLET_ONE)
        );
        congressElectionApp.applyAsCandidate(cycleId, keccak256("duplicate"), "ipfs://duplicate");

        vm.prank(WALLET_ONE);
        vm.expectRevert(abi.encodeWithSelector(ICongressElectionApp.NotActiveCandidateWallet.selector, WALLET_ONE));
        congressElectionApp.withdrawCandidacy(cycleId);

        vm.prank(WALLET_ONE_NEW);
        congressElectionApp.withdrawCandidacy(cycleId);

        assertEq(congressCandidateRegistry.getCycleCandidateCount(cycleId), 0);
        _assertCandidateStatus(cycleId, WALLET_ONE_NEW, ElectionTypes.CandidateStatus.Withdrawn);
    }

    function test_Candidacy_ReassignedHistoricalAddressCannotOverwriteCycleRecord() public {
        (uint256 cycleId, ElectionTypes.CongressCycleRecord memory cycleRecord) = _createCycle();

        vm.warp(cycleRecord.nominationStart);
        _applyCandidate(cycleId, WALLET_ONE, "candidate-1");

        _setWalletLink(PERSON_ONE_ID, WALLET_ONE, IdentityTypes.WalletLinkStatus.Revoked);
        _setWalletLink(PERSON_ONE_ID, WALLET_ONE_NEW, IdentityTypes.WalletLinkStatus.Active);
        _setWalletLink(PERSON_TWO_ID, WALLET_TWO, IdentityTypes.WalletLinkStatus.Revoked);
        _setWalletLink(PERSON_TWO_ID, WALLET_ONE, IdentityTypes.WalletLinkStatus.Active);

        vm.prank(WALLET_ONE);
        vm.expectRevert(
            abi.encodeWithSelector(ICongressCandidateRegistry.CandidateAlreadyExists.selector, cycleId, WALLET_ONE)
        );
        congressElectionApp.applyAsCandidate(cycleId, keccak256("reassigned-address"), "ipfs://reassigned-address");

        ElectionTypes.CongressCandidateRecord memory originalRecord =
            congressCandidateRegistry.getCandidate(cycleId, WALLET_ONE_NEW);
        assertEq(originalRecord.candidate, WALLET_ONE);
        assertEq(originalRecord.personId, PERSON_ONE_ID);
        assertEq(uint8(originalRecord.status), uint8(ElectionTypes.CandidateStatus.Accepted));
        assertEq(congressCandidateRegistry.getCycleCandidateCount(cycleId), 1);
    }

    function test_Candidacy_ReassignedHistoricalAddressWithdrawsCurrentPersonsRecord() public {
        (uint256 cycleId, ElectionTypes.CongressCycleRecord memory cycleRecord) = _createCycle();

        vm.warp(cycleRecord.nominationStart);
        _applyCandidate(cycleId, WALLET_ONE, "candidate-1");
        _applyCandidate(cycleId, WALLET_TWO, "candidate-2");

        _setWalletLink(PERSON_ONE_ID, WALLET_ONE, IdentityTypes.WalletLinkStatus.Revoked);
        _setWalletLink(PERSON_ONE_ID, WALLET_ONE_NEW, IdentityTypes.WalletLinkStatus.Active);
        _setWalletLink(PERSON_TWO_ID, WALLET_TWO, IdentityTypes.WalletLinkStatus.Revoked);
        _setWalletLink(PERSON_TWO_ID, WALLET_ONE, IdentityTypes.WalletLinkStatus.Active);

        vm.prank(WALLET_ONE);
        congressElectionApp.withdrawCandidacy(cycleId);

        _assertCandidateStatus(cycleId, WALLET_TWO, ElectionTypes.CandidateStatus.Withdrawn);
        _assertCandidateStatus(cycleId, WALLET_ONE_NEW, ElectionTypes.CandidateStatus.Accepted);
        assertEq(congressCandidateRegistry.getCycleCandidateCount(cycleId), 1);
    }

    function test_Ballot_ReassignedHistoricalAddressRemainsCanonicalCandidateTarget() public {
        (uint256 cycleId, ElectionTypes.CongressCycleRecord memory cycleRecord) = _createCycle();

        vm.warp(cycleRecord.nominationStart);
        _applyCandidate(cycleId, WALLET_ONE, "candidate-1");
        _applyCandidate(cycleId, WALLET_TWO, "candidate-2");

        _setWalletLink(PERSON_ONE_ID, WALLET_ONE, IdentityTypes.WalletLinkStatus.Revoked);
        _setWalletLink(PERSON_ONE_ID, WALLET_ONE_NEW, IdentityTypes.WalletLinkStatus.Active);
        _setWalletLink(PERSON_TWO_ID, WALLET_TWO, IdentityTypes.WalletLinkStatus.Revoked);
        _setWalletLink(PERSON_TWO_ID, WALLET_ONE, IdentityTypes.WalletLinkStatus.Active);

        vm.warp(cycleRecord.votingStart);
        _castFullWeightBallot(WALLET_THREE, cycleId, WALLET_ONE);

        assertEq(congressCandidateRegistry.getCandidate(cycleId, WALLET_TWO).voteTotal, 0);
        assertEq(congressCandidateRegistry.getCandidate(cycleId, WALLET_ONE_NEW).voteTotal, 7_000);
    }

    function test_CandidateWalletMigration_PreservesBallotTargetAndFinalizationEligibility() public {
        (uint256 cycleId, ElectionTypes.CongressCycleRecord memory cycleRecord) = _createCycle();

        vm.warp(cycleRecord.nominationStart);
        _applyCandidate(cycleId, WALLET_ONE, "candidate-1");
        _applyCandidate(cycleId, WALLET_TWO, "candidate-2");
        _setWalletLink(PERSON_ONE_ID, WALLET_ONE, IdentityTypes.WalletLinkStatus.Revoked);
        _setWalletLink(PERSON_ONE_ID, WALLET_ONE_NEW, IdentityTypes.WalletLinkStatus.Active);

        vm.warp(cycleRecord.votingStart);
        _castFullWeightBallot(WALLET_THREE, cycleId, WALLET_ONE_NEW);
        assertEq(congressCandidateRegistry.getCandidate(cycleId, WALLET_ONE).voteTotal, 7_000);
        assertEq(congressCandidateRegistry.getCandidate(cycleId, WALLET_ONE_NEW).voteTotal, 7_000);

        vm.prank(WALLET_FOUR);
        vm.expectRevert(
            abi.encodeWithSelector(
                ICongressCandidateRegistry.DuplicateBallotCandidate.selector, cycleId, WALLET_FOUR, WALLET_ONE
            )
        );
        congressElectionApp.castBallot(
            cycleId, _asAddressArray(WALLET_ONE, WALLET_ONE_NEW), _asIntArray(int256(3_000), int256(3_500))
        );
        _castFullWeightBallot(WALLET_FOUR, cycleId, WALLET_TWO);

        vm.warp(cycleRecord.votingEnd);
        congressElectionApp.finalizeElection(cycleId);

        _assertCandidateOutcome(cycleId, WALLET_ONE_NEW, ElectionTypes.CandidateStatus.Elected, 1, 7_000);
        assertTrue(congressElectionApp.isCongressMember(WALLET_ONE_NEW));
        assertFalse(congressElectionApp.isCongressMember(WALLET_ONE));
    }

    function test_CastBallot_RejectsPreStakedCitizenAddedAfterCycleSnapshot() public {
        IdentityTypes.IdentityRecordInput memory input = _defaultIdentityInput();
        input.citizenshipStatus = IdentityTypes.CitizenshipStatus.EResident;
        _setIdentityRecord(PERSON_SEVEN_ID, input);
        _setWalletLink(PERSON_SEVEN_ID, WALLET_SEVEN, IdentityTypes.WalletLinkStatus.Active);
        _increaseStake(PERSON_SEVEN_ID, 7_000);

        vm.roll(block.number + 1);
        (uint256 cycleId, ElectionTypes.CongressCycleRecord memory cycleRecord) = _createCycle();
        vm.warp(cycleRecord.nominationStart);
        _applyCandidate(cycleId, WALLET_ONE, "candidate-1");

        input.citizenshipStatus = IdentityTypes.CitizenshipStatus.Citizen;
        _setIdentityRecord(PERSON_SEVEN_ID, input);
        assertTrue(citizenEligibilityPolicy.isCitizenInGoodStanding(WALLET_SEVEN));

        vm.warp(cycleRecord.votingStart);
        vm.prank(WALLET_SEVEN);
        vm.expectRevert(abi.encodeWithSelector(ICongressElectionApp.NoVotingPower.selector, WALLET_SEVEN));
        congressElectionApp.castBallot(cycleId, _asAddressArray(WALLET_ONE), _asIntArray(int256(7_000)));
    }

    function test_CongressSeatAuthorityFollowsActiveWalletMigration() public {
        (uint256 cycleId, ElectionTypes.CongressCycleRecord memory cycleRecord) = _createCycle();

        vm.warp(cycleRecord.nominationStart);
        _applyCandidate(cycleId, WALLET_ONE, "candidate-1");
        _applyCandidate(cycleId, WALLET_TWO, "candidate-2");

        vm.warp(cycleRecord.votingStart);
        _castFullWeightBallot(WALLET_THREE, cycleId, WALLET_ONE);
        _castFullWeightBallot(WALLET_FOUR, cycleId, WALLET_TWO);

        vm.warp(cycleRecord.votingEnd);
        congressElectionApp.finalizeElection(cycleId);
        assertTrue(congressElectionApp.isCongressMember(WALLET_ONE));

        _setWalletLink(PERSON_ONE_ID, WALLET_ONE, IdentityTypes.WalletLinkStatus.Revoked);
        _setWalletLink(PERSON_ONE_ID, WALLET_ONE_NEW, IdentityTypes.WalletLinkStatus.Active);

        assertFalse(congressElectionApp.isCongressMember(WALLET_ONE));
        assertTrue(congressElectionApp.isCongressMember(WALLET_ONE_NEW));
        address[] memory currentMembers = congressCandidateRegistry.currentCongressMembers();
        assertEq(currentMembers[0], WALLET_ONE_NEW);

        vm.prank(WALLET_ONE_NEW);
        congressElectionApp.resignSeat();
        assertFalse(congressElectionApp.isCongressMember(WALLET_ONE_NEW));
    }

    function test_CurrentCongressMembers_CompactsHolderWithoutActiveWallet() public {
        _finalizeDefaultCongressTerm();

        _setWalletLink(PERSON_ONE_ID, WALLET_ONE, IdentityTypes.WalletLinkStatus.Revoked);

        address[] memory currentMembers = congressCandidateRegistry.currentCongressMembers();
        assertEq(currentMembers.length, 1);
        assertEq(currentMembers[0], WALLET_THREE);
    }

    function test_RecallUnrepresentedSeat_IsPermissionlessAndPersonKeyed() public {
        uint256 cycleId = _finalizeDefaultCongressTerm();

        vm.expectRevert(
            abi.encodeWithSelector(ICongressElectionApp.CongressSeatStillRepresented.selector, uint32(0), WALLET_ONE)
        );
        congressElectionApp.recallUnrepresentedSeat(0);

        _setWalletLink(PERSON_ONE_ID, WALLET_ONE, IdentityTypes.WalletLinkStatus.Revoked);
        _setWalletLink(PERSON_SIX_ID, WALLET_SIX, IdentityTypes.WalletLinkStatus.Revoked);
        _setWalletLink(PERSON_SIX_ID, WALLET_ONE, IdentityTypes.WalletLinkStatus.Active);

        vm.prank(address(0xBEEF));
        (uint32 seatIndex, address replacement) = congressElectionApp.recallUnrepresentedSeat(0);

        assertEq(seatIndex, 0);
        assertEq(replacement, WALLET_TWO);
        assertFalse(congressElectionApp.isCongressMember(WALLET_ONE));
        assertTrue(congressElectionApp.isCongressMember(WALLET_TWO));
        _assertSeatHolder(0, cycleId, WALLET_TWO, 3, true);
    }

    function test_CastBallot_RejectsMinimumSignedAllocation() public {
        (uint256 cycleId, ElectionTypes.CongressCycleRecord memory cycleRecord) = _createCycle();

        vm.warp(cycleRecord.nominationStart);
        _applyAllDefaultCandidates(cycleId);

        vm.warp(cycleRecord.votingStart);
        vm.expectRevert(
            abi.encodeWithSelector(
                ICongressCandidateRegistry.InvalidSignedAllocation.selector, WALLET_TWO, type(int256).min
            )
        );
        _castBallot(WALLET_ONE, cycleId, _asAddressArray(WALLET_TWO), _asIntArray(type(int256).min));
    }

    function test_CycleBallot_DoesNotCarryIntoNextCycle() public {
        (uint256 cycleId, ElectionTypes.CongressCycleRecord memory cycleRecord) = _createCycle();

        vm.warp(cycleRecord.nominationStart);
        _applyAllDefaultCandidates(cycleId);

        vm.warp(cycleRecord.votingStart);
        _castFullWeightBallot(WALLET_FIVE, cycleId, WALLET_ONE);

        vm.warp(cycleRecord.votingEnd);
        congressElectionApp.finalizeElection(cycleId);

        uint256 nextCycleId = congressElectionApp.createNextElectionCycle();
        ElectionTypes.CongressCycleRecord memory nextCycle = congressCandidateRegistry.getCycle(nextCycleId);
        vm.warp(nextCycle.nominationStart);

        assertEq(congressCandidateRegistry.getCycleCandidateCount(nextCycleId), 2);
        _assertCandidateStatus(nextCycleId, WALLET_ONE, ElectionTypes.CandidateStatus.Accepted);
        _assertCandidateStatus(nextCycleId, WALLET_TWO, ElectionTypes.CandidateStatus.Accepted);
        assertEq(congressCandidateRegistry.getCandidate(nextCycleId, WALLET_ONE).voteTotal, 0);
        assertEq(congressCandidateRegistry.getCandidate(nextCycleId, WALLET_TWO).voteTotal, 0);

        vm.warp(nextCycle.votingStart);
        _castFullWeightBallot(WALLET_FIVE, nextCycleId, WALLET_TWO);

        assertEq(congressCandidateRegistry.getCandidate(nextCycleId, WALLET_ONE).voteTotal, 0);
        assertEq(congressCandidateRegistry.getCandidate(nextCycleId, WALLET_TWO).voteTotal, 5_500);
    }

    function test_ResignSeat_PromotesRunnerUpsInOrder() public {
        (uint256 cycleId, ElectionTypes.CongressCycleRecord memory cycleRecord) = _createCycle();

        vm.warp(cycleRecord.nominationStart);
        _applyAllDefaultCandidates(cycleId);

        vm.warp(cycleRecord.votingStart);
        _castFullWeightBallot(WALLET_ONE, cycleId, WALLET_THREE);
        _castFullWeightBallot(WALLET_TWO, cycleId, WALLET_ONE);
        _castFullWeightBallot(WALLET_THREE, cycleId, WALLET_ONE);
        _castFullWeightBallot(WALLET_FOUR, cycleId, WALLET_TWO);
        _castFullWeightBallot(WALLET_FIVE, cycleId, WALLET_THREE);
        _castFullWeightBallot(WALLET_SIX, cycleId, WALLET_FOUR);

        vm.warp(cycleRecord.votingEnd);
        congressElectionApp.finalizeElection(cycleId);

        vm.prank(WALLET_ONE);
        (uint32 firstSeat, address firstReplacement) = congressElectionApp.resignSeat();
        assertEq(firstSeat, 0);
        assertEq(firstReplacement, WALLET_TWO);
        assertFalse(congressElectionApp.isCongressMember(WALLET_ONE));
        assertTrue(congressElectionApp.isCongressMember(WALLET_TWO));
        _assertSeatHolder(0, cycleId, WALLET_TWO, 3, true);
        _assertCandidateStatus(cycleId, WALLET_TWO, ElectionTypes.CandidateStatus.Elected);

        vm.prank(WALLET_THREE);
        (uint32 secondSeat, address secondReplacement) = congressElectionApp.resignSeat();
        assertEq(secondSeat, 1);
        assertEq(secondReplacement, WALLET_FOUR);
        assertFalse(congressElectionApp.isCongressMember(WALLET_THREE));
        assertTrue(congressElectionApp.isCongressMember(WALLET_FOUR));
        _assertSeatHolder(1, cycleId, WALLET_FOUR, 4, true);
        _assertCandidateStatus(cycleId, WALLET_FOUR, ElectionTypes.CandidateStatus.Elected);

        ElectionTypes.CongressOfficeTerm memory officeTerm = congressCandidateRegistry.getCurrentOfficeTerm();
        assertEq(officeTerm.occupiedSeatCount, SEAT_COUNT);
        assertEq(officeTerm.nextRunnerUpIndex, RUNNER_UP_COUNT);
    }

    function test_ResignSeat_PromotesRunnerUpAtTheirCurrentWallet() public {
        (uint256 cycleId, ElectionTypes.CongressCycleRecord memory cycleRecord) = _createCycle();

        vm.warp(cycleRecord.nominationStart);
        _applyCandidate(cycleId, WALLET_ONE, "candidate-1");
        _applyCandidate(cycleId, WALLET_TWO, "candidate-2");
        _applyCandidate(cycleId, WALLET_THREE, "candidate-3");

        vm.warp(cycleRecord.votingStart);
        _castFullWeightBallot(WALLET_THREE, cycleId, WALLET_ONE);
        _castFullWeightBallot(WALLET_FOUR, cycleId, WALLET_THREE);
        _castFullWeightBallot(WALLET_FIVE, cycleId, WALLET_TWO);

        vm.warp(cycleRecord.votingEnd);
        congressElectionApp.finalizeElection(cycleId);
        _assertCandidateStatus(cycleId, WALLET_TWO, ElectionTypes.CandidateStatus.RunnerUp);

        _setWalletLink(PERSON_TWO_ID, WALLET_TWO, IdentityTypes.WalletLinkStatus.Revoked);
        _setWalletLink(PERSON_TWO_ID, WALLET_TWO_NEW, IdentityTypes.WalletLinkStatus.Active);

        vm.prank(WALLET_ONE);
        (uint32 seatIndex, address replacement) = congressElectionApp.resignSeat();

        assertEq(seatIndex, 0);
        assertEq(replacement, WALLET_TWO_NEW);
        assertTrue(congressElectionApp.isCongressMember(WALLET_TWO_NEW));
        assertFalse(congressElectionApp.isCongressMember(WALLET_TWO));
        _assertSeatHolder(0, cycleId, WALLET_TWO_NEW, 3, true);
        _assertCandidateStatus(cycleId, WALLET_TWO_NEW, ElectionTypes.CandidateStatus.Elected);
    }

    function test_ApplyAsCandidate_RejectsIneligibleCandidate() public {
        (uint256 cycleId, ElectionTypes.CongressCycleRecord memory cycleRecord) = _createCycle();

        vm.warp(cycleRecord.nominationStart);
        vm.prank(WALLET_FIVE);
        vm.expectRevert(abi.encodeWithSelector(ICongressElectionApp.NotEligibleCandidate.selector, WALLET_FIVE));
        congressElectionApp.applyAsCandidate(cycleId, keccak256("candidate-5"), "ipfs://candidate-5");
    }

    function test_CongressElectionApp_HasNoRawArbitraryExecutionPath() public {
        bytes memory callData = abi.encodeWithSignature("bump()");

        (bool successExecuteBytes,) = address(congressElectionApp)
            .call(abi.encodeWithSignature("execute(address,bytes)", address(this), callData));
        (bool successExecuteValueBytes,) = address(congressElectionApp)
            .call(abi.encodeWithSignature("execute(address,uint256,bytes)", address(this), 0, callData));

        assertFalse(successExecuteBytes);
        assertFalse(successExecuteValueBytes);
        assertEq(arbitraryExecutionCount, 0);
    }

    function test_Governance_OpenAdmissionFinalizes100CandidatesInBoundedChunks() public {
        _assertOpenAdmissionCount(100);
    }

    function test_Governance_OpenAdmissionFinalizes1000CandidatesInBoundedChunks() public {
        _assertOpenAdmissionCount(1000);
    }

    function test_Governance_CountFreezesVotesAndSkipsCurrentlyDisqualifiedCandidates() public {
        for (uint256 i; i < 70; ++i) {
            _registerCitizen(bytes32(1000 + i), address(uint160(1000 + i)), 6_000);
        }
        vm.roll(block.number + 1);
        (uint256 cycleId, ElectionTypes.CongressCycleRecord memory cycle) = _createCycle();
        vm.warp(cycle.nominationStart);
        for (uint256 i; i < 70; ++i) {
            _applyCandidate(cycleId, address(uint160(1000 + i)), "candidate");
        }
        vm.warp(cycle.votingEnd);
        congressElectionApp.finalizeElection(cycleId);
        assertEq(_rankingProgress(cycleId).processedCount, 32);
        vm.prank(address(1000));
        vm.expectRevert();
        congressElectionApp.castBallot(cycleId, _asAddressArray(address(1000)), _asIntArray(6000));
        vm.prank(address(1000));
        vm.expectRevert();
        congressElectionApp.withdrawCandidacy(cycleId);
        IdentityTypes.IdentityRecordInput memory suspended = _defaultIdentityInput();
        suspended.finalSuspension = true;
        for (uint256 i; i < 65; ++i) {
            _setIdentityRecord(bytes32(1000 + i), suspended);
        }
        vm.roll(block.number + 1);
        uint256 calls;
        while (congressCandidateRegistry.getCycle(cycleId).status != ElectionTypes.ElectionStatus.Finalized) {
            congressElectionApp.finalizeElection(cycleId);
            assertLe(++calls, 6);
        }
        assertEq(congressCandidateRegistry.getElectedCandidateAt(cycleId, 0), address(1065));
        assertEq(congressCandidateRegistry.getElectedCandidateAt(cycleId, 1), address(1066));
        assertEq(
            uint8(congressCandidateRegistry.getCandidate(cycleId, address(1000)).status),
            uint8(ElectionTypes.CandidateStatus.Disqualified)
        );
    }

    function testFuzz_Governance_HeapMatchesReferenceVoteOrdering(uint256 seed) public {
        uint256 count = 40;
        address[] memory expected = new address[](count);
        int256[] memory scores = new int256[](count);
        for (uint256 i; i < count; ++i) {
            expected[i] = address(uint160(1000 + i));
            scores[i] = 6000 + int256(uint256(keccak256(abi.encode(seed, i))) % 6000);
            _registerCitizen(bytes32(1000 + i), expected[i], uint256(scores[i]));
        }
        vm.roll(block.number + 1);
        (uint256 cycleId, ElectionTypes.CongressCycleRecord memory cycle) = _createCycle();
        vm.warp(cycle.nominationStart);
        for (uint256 i; i < count; ++i) {
            _applyCandidate(cycleId, expected[i], "candidate");
        }
        vm.warp(cycle.votingStart);
        for (uint256 i; i < count; ++i) {
            if (scores[i] != 0) {
                _castBallot(expected[i], cycleId, _asAddressArray(expected[i]), _asIntArray(scores[i]));
            }
        }
        for (uint256 i = 1; i < count; ++i) {
            address candidate = expected[i];
            int256 score = scores[i];
            uint256 pos = i;
            while (
                pos > 0 && (score > scores[pos - 1] || (score == scores[pos - 1] && candidate < expected[pos - 1]))
            ) {
                scores[pos] = scores[pos - 1];
                expected[pos] = expected[pos - 1];
                --pos;
            }
            scores[pos] = score;
            expected[pos] = candidate;
        }
        vm.warp(cycle.votingEnd);
        congressElectionApp.finalizeElection(cycleId);
        congressElectionApp.finalizeElection(cycleId);
        for (uint256 i; i < SEAT_COUNT; ++i) {
            assertEq(congressCandidateRegistry.getElectedCandidateAt(cycleId, i), expected[i]);
        }
        for (uint256 i; i < RUNNER_UP_COUNT; ++i) {
            assertEq(congressCandidateRegistry.getRunnerUpAt(cycleId, i), expected[SEAT_COUNT + i]);
        }
    }

    function test_Governance_RankingStoreRejectsUnauthorisedMutation() public {
        (uint256 cycleId, ElectionTypes.CongressCycleRecord memory cycle) = _createCycle();
        vm.warp(cycle.votingEnd);
        ICongressRankingStore store_ = ICongressRankingStore(congressCandidateRegistry.rankingStore());
        assertEq(store_.registry(), address(congressCandidateRegistry));
        vm.expectRevert(ICongressRankingStore.RegistryOnly.selector);
        store_.process(cycleId, 32);
        vm.expectRevert(ICongressRankingStore.RegistryOnly.selector);
        store_.consider(cycleId, true);
        vm.expectRevert(ICongressRankingStore.RegistryOnly.selector);
        store_.removeSelected(cycleId, 0);
        assertFalse(store_.progress(cycleId).started);
    }

    function test_Governance_ProvisionalWinnersAreRecheckedBeforeActivation() public {
        for (uint256 i; i < 70; ++i) {
            _registerCitizen(bytes32(1000 + i), address(uint160(1000 + i)), 6_000);
        }
        vm.roll(block.number + 1);
        (uint256 cycleId, ElectionTypes.CongressCycleRecord memory cycle) = _createCycle();
        vm.warp(cycle.nominationStart);
        for (uint256 i; i < 70; ++i) {
            _applyCandidate(cycleId, address(uint160(1000 + i)), "candidate");
        }
        IdentityTypes.IdentityRecordInput memory suspended = _defaultIdentityInput();
        suspended.finalSuspension = true;
        for (uint256 i = 3; i < 65; ++i) {
            _setIdentityRecord(bytes32(1000 + i), suspended);
        }
        vm.roll(block.number + 1);
        vm.warp(cycle.votingEnd);
        congressElectionApp.finalizeElection(cycleId);
        congressElectionApp.finalizeElection(cycleId);
        congressElectionApp.finalizeElection(cycleId);
        assertEq(_rankingProgress(cycleId).selectedCount, 3);
        _setIdentityRecord(bytes32(uint256(1000)), suspended);
        vm.roll(block.number + 1);
        for (
            uint256 i;
            i < 3 && congressCandidateRegistry.getCycle(cycleId).status != ElectionTypes.ElectionStatus.Finalized;
            ++i
        ) {
            congressElectionApp.finalizeElection(cycleId);
        }
        assertEq(congressCandidateRegistry.getElectedCandidateAt(cycleId, 0), address(1001));
        assertEq(congressCandidateRegistry.getElectedCandidateAt(cycleId, 1), address(1002));
        assertFalse(congressElectionApp.isCongressMember(address(1000)));
    }
}
