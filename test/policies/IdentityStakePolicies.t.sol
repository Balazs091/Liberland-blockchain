// SPDX-License-Identifier: MIT
pragma solidity 0.9.0;

import {Test} from "forge-std/Test.sol";

import {ConstitutionKernel} from "../../contracts/core/ConstitutionKernel.sol";
import {ICitizenEligibilityPolicy} from "../../contracts/interfaces/ICitizenEligibilityPolicy.sol";
import {IElectorateRegistry} from "../../contracts/interfaces/IElectorateRegistry.sol";
import {IIdentityRegistry} from "../../contracts/interfaces/IIdentityRegistry.sol";
import {IStakeRegistry} from "../../contracts/interfaces/IStakeRegistry.sol";
import {IUnstakingPolicy} from "../../contracts/interfaces/IUnstakingPolicy.sol";
import {IVotingPowerPolicy} from "../../contracts/interfaces/IVotingPowerPolicy.sol";
import {KernelModuleIds} from "../../contracts/libraries/KernelModuleIds.sol";
import {MockModule} from "../../contracts/mocks/MockModule.sol";
import {CitizenEligibilityPolicy} from "../../contracts/policies/CitizenEligibilityPolicy.sol";
import {UnstakingPolicy} from "../../contracts/policies/UnstakingPolicy.sol";
import {VotingPowerPolicy} from "../../contracts/policies/VotingPowerPolicy.sol";
import {ElectorateRegistry} from "../../contracts/registries/ElectorateRegistry.sol";
import {IdentityRegistry} from "../../contracts/registries/IdentityRegistry.sol";
import {StakeRegistry} from "../../contracts/registries/StakeRegistry.sol";
import {IdentityTypes} from "../../contracts/types/IdentityTypes.sol";
import {StakeTypes} from "../../contracts/types/StakeTypes.sol";

contract GasBombElectorate {
    fallback() external {
        assembly ("memory-safe") {
            invalid()
        }
    }
}

/// @title IdentityStakePoliciesTest
/// @notice Covers identity, stake, discrete unstaking, and welfare-based rights.
contract IdentityStakePoliciesTest is Test {
    uint256 internal constant MINIMUM_CITIZEN_STAKE = 5_000;
    uint64 internal constant WELFARE_PERIOD = 30 days;
    uint16 internal constant ANNUAL_UNSTAKE_RATE_BPS = 1_000;

    bytes32 internal constant PERSON_ID = bytes32(uint256(1));
    bytes32 internal constant PERSON_TWO_ID = bytes32(uint256(2));

    address internal constant WALLET = address(0xA11CE);
    address internal constant WALLET_TWO = address(0xB0B);
    address internal constant WALLET_NEW = address(0xCAFE);

    event IdentityRecordUpdated(
        bytes32 indexed personId,
        bytes32 metadataHash,
        string metadataURI,
        IdentityTypes.VerificationStatus verificationStatus,
        IdentityTypes.CitizenshipStatus citizenshipStatus,
        IdentityTypes.AgeClass ageClass,
        bool correctionFlag,
        bool finalSuspension,
        uint64 updatedAt,
        address indexed updatedBy
    );

    event CitizenshipStatusUpdated(
        bytes32 indexed personId,
        IdentityTypes.CitizenshipStatus previousStatus,
        IdentityTypes.CitizenshipStatus newStatus,
        uint64 updatedAt,
        address indexed updatedBy
    );

    event WalletLinkUpdated(
        address indexed wallet,
        bytes32 indexed personId,
        IdentityTypes.WalletLinkStatus status,
        uint64 linkedAt,
        uint64 unlinkedAt,
        address indexed updatedBy
    );

    event UnstakeExecuted(
        bytes32 indexed personId,
        uint256 releasedAmount,
        uint256 remainingActiveStake,
        uint64 welfareUntil,
        uint64 timestamp,
        address indexed caller
    );

    ConstitutionKernel internal kernel;
    MockModule internal identityAuthority;
    MockModule internal stakeAuthority;
    IdentityRegistry internal identityRegistry;
    StakeRegistry internal stakeRegistry;
    CitizenEligibilityPolicy internal citizenEligibilityPolicy;
    VotingPowerPolicy internal votingPowerPolicy;
    UnstakingPolicy internal unstakingPolicy;
    ElectorateRegistry internal electorateRegistry;

    function setUp() public {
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
        unstakingPolicy = new UnstakingPolicy(address(stakeRegistry), WELFARE_PERIOD, ANNUAL_UNSTAKE_RATE_BPS);
        electorateRegistry = new ElectorateRegistry(address(kernel), address(identityRegistry), address(stakeRegistry));
        votingPowerPolicy = new VotingPowerPolicy(
            address(identityRegistry),
            address(stakeRegistry),
            address(citizenEligibilityPolicy),
            address(electorateRegistry)
        );

        kernel.bootstrapSetModule(KernelModuleIds.UNSTAKING_POLICY, address(unstakingPolicy));
        kernel.bootstrapSetModule(KernelModuleIds.CITIZEN_ELIGIBILITY_POLICY, address(citizenEligibilityPolicy));
        kernel.bootstrapSetModule(KernelModuleIds.VOTING_POWER_POLICY, address(votingPowerPolicy));
        kernel.bootstrapSetModule(KernelModuleIds.ELECTORATE_REGISTRY, address(electorateRegistry));
    }

    function test_InterfacesExposeSelectors() public pure {
        assertTrue(IIdentityRegistry.getIdentityRecord.selector != bytes4(0));
        assertTrue(IIdentityRegistry.setIdentityRecord.selector != bytes4(0));
        assertTrue(IStakeRegistry.unstake.selector != bytes4(0));
        assertTrue(IStakeRegistry.isInWelfare.selector != bytes4(0));
        assertTrue(ICitizenEligibilityPolicy.isCitizenInGoodStanding.selector != bytes4(0));
        assertTrue(IVotingPowerPolicy.votingPower.selector != bytes4(0));
        assertTrue(IVotingPowerPolicy.electorateRegistry.selector != bytes4(0));
        assertTrue(IUnstakingPolicy.canUnstake.selector != bytes4(0));
    }

    function test_FactWritesSurviveGasBombElectorateAndExposeMissedSynchronization() public {
        _registerCitizen(PERSON_ID, WALLET, MINIMUM_CITIZEN_STAKE);
        assertTrue(electorateRegistry.isReady());

        uint256 identityMutationsBefore = identityRegistry.electorateMutationCount();
        uint256 stakeMutationsBefore = stakeRegistry.electorateMutationCount();
        GasBombElectorate gasBomb = new GasBombElectorate();
        kernel.bootstrapSetModule(KernelModuleIds.ELECTORATE_REGISTRY, address(gasBomb));

        IdentityTypes.IdentityRecordInput memory suspendedInput = _defaultIdentityInput();
        suspendedInput.finalSuspension = true;
        _setIdentityRecord(PERSON_ID, suspendedInput);
        _increaseStake(PERSON_ID, 1_000);

        assertTrue(identityRegistry.getIdentityRecord(PERSON_ID).finalSuspension);
        assertEq(stakeRegistry.activeStakeOf(PERSON_ID), MINIMUM_CITIZEN_STAKE + 1_000);
        assertEq(identityRegistry.electorateMutationCount(), identityMutationsBefore + 1);
        assertEq(stakeRegistry.electorateMutationCount(), stakeMutationsBefore + 1);
        assertFalse(electorateRegistry.isReady());

        kernel.bootstrapSetModule(KernelModuleIds.ELECTORATE_REGISTRY, address(electorateRegistry));
        electorateRegistry.syncPerson(PERSON_ID);

        assertTrue(electorateRegistry.isReady());
        vm.expectRevert(
            abi.encodeWithSelector(
                IElectorateRegistry.ElectorateCurrentEpochUnavailable.selector,
                uint48(block.number - 1),
                uint48(block.number),
                uint64(1)
            )
        );
        electorateRegistry.snapshotAtCurrentEpoch(uint48(block.number - 1));
        (uint256 citizenCount, uint256 votingPower) = electorateRegistry.snapshot();
        assertEq(citizenCount, 0);
        assertEq(votingPower, 0);
    }

    function test_UnstakingPolicy_ExposesConfiguredDefaults() public view {
        assertEq(unstakingPolicy.welfarePeriod(), WELFARE_PERIOD);
        assertEq(unstakingPolicy.annualUnstakeRateBps(), ANNUAL_UNSTAKE_RATE_BPS);
        assertEq(unstakingPolicy.stakeRegistry(), address(stakeRegistry));
    }

    function test_CitizenEligibility_LargeMetadataDoesNotBreakBoundedSynchronization() public {
        _registerCitizen(PERSON_ID, WALLET, MINIMUM_CITIZEN_STAKE);
        IdentityTypes.IdentityRecordInput memory input = _defaultIdentityInput();
        input.metadataURI = string(new bytes(32_768));
        _setIdentityRecord(PERSON_ID, input);
        // A full URI read from cold storage would exceed the callback budget.
        vm.cool(address(identityRegistry));
        _increaseStake(PERSON_ID, 1);
        assertTrue(electorateRegistry.isReady());
        vm.cool(address(identityRegistry));
        (bool success, bytes memory result) = address(citizenEligibilityPolicy).staticcall{gas: 50_000}(
            abi.encodeCall(ICitizenEligibilityPolicy.isCitizenInGoodStanding, (WALLET))
        );
        assertTrue(success, "eligibility must not read dynamic metadata");
        assertTrue(abi.decode(result, (bool)));
    }

    function test_ElectorateRebuild_ClampsOversizedWorkloadBeforeAddition() public {
        _registerCitizen(PERSON_ID, WALLET, MINIMUM_CITIZEN_STAKE);
        _registerCitizen(PERSON_TWO_ID, WALLET_TWO, MINIMUM_CITIZEN_STAKE);
        assertEq(electorateRegistry.rebuild(1, type(uint256).max), 2);
        assertTrue(electorateRegistry.isReady());
    }

    function test_UnstakingPolicy_RejectsOverflowingWelfareConfiguration() public {
        vm.expectRevert(abi.encodeWithSelector(UnstakingPolicy.InvalidWelfarePeriod.selector, type(uint64).max));
        new UnstakingPolicy(address(stakeRegistry), type(uint64).max, ANNUAL_UNSTAKE_RATE_BPS);
        uint64 overMaximum = unstakingPolicy.MAX_WELFARE_PERIOD() + 1;
        vm.expectRevert(abi.encodeWithSelector(UnstakingPolicy.InvalidWelfarePeriod.selector, overMaximum));
        new UnstakingPolicy(address(stakeRegistry), overMaximum, ANNUAL_UNSTAKE_RATE_BPS);
    }

    function test_UnstakingPolicy_MaximumPeriodAndCheckpointStakeRemainArithmeticSafe() public {
        uint64 maximumPeriod = unstakingPolicy.MAX_WELFARE_PERIOD();
        UnstakingPolicy policy = new UnstakingPolicy(address(stakeRegistry), maximumPeriod, 10_000);
        assertEq(policy.previewWelfareUntil(uint64(block.timestamp)), block.timestamp + maximumPeriod);
        assertEq(policy.unstakePortion(type(uint208).max), uint256(type(uint208).max) * maximumPeriod / policy.YEAR());
    }

    function test_IdentityRegistry_EmitsIdentityUpdatesAndStoresWalletLink() public {
        IdentityTypes.IdentityRecordInput memory input = _defaultIdentityInput();

        vm.expectEmit(true, false, false, true, address(identityRegistry));
        emit IdentityRecordUpdated(
            PERSON_ID,
            input.metadataHash,
            input.metadataURI,
            input.verificationStatus,
            input.citizenshipStatus,
            input.ageClass,
            input.correctionFlag,
            input.finalSuspension,
            uint64(block.timestamp),
            address(identityAuthority)
        );
        vm.expectEmit(true, false, false, true, address(identityRegistry));
        emit CitizenshipStatusUpdated(
            PERSON_ID,
            IdentityTypes.CitizenshipStatus.Undefined,
            IdentityTypes.CitizenshipStatus.Citizen,
            uint64(block.timestamp),
            address(identityAuthority)
        );

        _setIdentityRecord(PERSON_ID, input);

        vm.expectEmit(true, true, false, true, address(identityRegistry));
        emit WalletLinkUpdated(
            WALLET,
            PERSON_ID,
            IdentityTypes.WalletLinkStatus.Active,
            uint64(block.timestamp),
            0,
            address(identityAuthority)
        );

        _setWalletLink(PERSON_ID, WALLET, IdentityTypes.WalletLinkStatus.Active);

        IdentityTypes.IdentityRecord memory record = identityRegistry.getIdentityRecord(PERSON_ID);
        IdentityTypes.WalletLink memory walletLink = identityRegistry.getWalletLink(WALLET);

        assertEq(record.personId, PERSON_ID);
        assertEq(record.metadataHash, input.metadataHash);
        assertEq(record.metadataURI, input.metadataURI);
        assertEq(uint256(record.verificationStatus), uint256(IdentityTypes.VerificationStatus.Verified));
        assertEq(uint256(record.citizenshipStatus), uint256(IdentityTypes.CitizenshipStatus.Citizen));
        assertEq(uint256(record.ageClass), uint256(IdentityTypes.AgeClass.Adult));
        assertFalse(record.correctionFlag);
        assertFalse(record.finalSuspension);
        assertEq(walletLink.personId, PERSON_ID);
        assertEq(uint256(walletLink.status), uint256(IdentityTypes.WalletLinkStatus.Active));
        assertTrue(identityRegistry.hasActiveWalletLink(WALLET));
    }

    function test_IdentityRegistry_RequiresAuthorizedModule() public {
        vm.expectRevert(
            abi.encodeWithSelector(IIdentityRegistry.UnauthorizedIdentityRegistryCaller.selector, address(this))
        );
        identityRegistry.setIdentityRecord(PERSON_ID, _defaultIdentityInput());
    }

    function test_IdentityRegistry_RequiresRevocationBeforeWalletReassignment() public {
        _setIdentityRecord(PERSON_ID, _defaultIdentityInput());
        _setIdentityRecord(PERSON_TWO_ID, _defaultIdentityInput());
        _setWalletLink(PERSON_ID, WALLET, IdentityTypes.WalletLinkStatus.Active);

        vm.expectRevert(
            abi.encodeWithSelector(
                IIdentityRegistry.WalletLinkPersonMismatch.selector, WALLET, PERSON_ID, PERSON_TWO_ID
            )
        );
        _setWalletLink(PERSON_TWO_ID, WALLET, IdentityTypes.WalletLinkStatus.Active);

        _setWalletLink(PERSON_ID, WALLET, IdentityTypes.WalletLinkStatus.Revoked);
        _setWalletLink(PERSON_TWO_ID, WALLET, IdentityTypes.WalletLinkStatus.Active);

        assertEq(identityRegistry.resolveWalletToPersonId(WALLET), PERSON_TWO_ID);
        assertTrue(identityRegistry.hasActiveWalletLink(WALLET));
    }

    /// @notice A person may activate a different wallet only after revoking their current one.
    function test_IdentityRegistry_RejectsSecondActiveWalletButAllowsMigration() public {
        _setIdentityRecord(PERSON_ID, _defaultIdentityInput());
        _setWalletLink(PERSON_ID, WALLET, IdentityTypes.WalletLinkStatus.Active);
        assertEq(identityRegistry.activeWalletCountOf(PERSON_ID), 1);

        // A second, different wallet cannot become active while the first is active.
        vm.expectRevert(abi.encodeWithSelector(IIdentityRegistry.PersonAlreadyHasActiveWallet.selector, PERSON_ID));
        _setWalletLink(PERSON_ID, WALLET_TWO, IdentityTypes.WalletLinkStatus.Active);

        // Re-activating the same wallet is idempotent and does not revert.
        _setWalletLink(PERSON_ID, WALLET, IdentityTypes.WalletLinkStatus.Active);
        assertEq(identityRegistry.activeWalletCountOf(PERSON_ID), 1);

        // Revoke the old wallet before activating the new one.
        _setWalletLink(PERSON_ID, WALLET, IdentityTypes.WalletLinkStatus.Revoked);
        assertEq(identityRegistry.activeWalletCountOf(PERSON_ID), 0);
        _setWalletLink(PERSON_ID, WALLET_TWO, IdentityTypes.WalletLinkStatus.Active);

        assertEq(identityRegistry.activeWalletCountOf(PERSON_ID), 1);
        assertTrue(identityRegistry.hasActiveWalletLink(WALLET_TWO));
        assertFalse(identityRegistry.hasActiveWalletLink(WALLET));
        assertEq(identityRegistry.activeWalletOf(PERSON_ID), WALLET_TWO);
    }

    function test_PendingWalletDoesNotCountOrDisplaceItsActiveReplacement() public {
        _registerCitizen(PERSON_ID, WALLET, MINIMUM_CITIZEN_STAKE);
        _setWalletLink(PERSON_ID, WALLET, IdentityTypes.WalletLinkStatus.Pending);
        assertEq(identityRegistry.activeWalletCountOf(PERSON_ID), 0);
        assertEq(identityRegistry.activeWalletOf(PERSON_ID), address(0));
        (uint256 citizens, uint256 power) = electorateRegistry.snapshot();
        assertEq(citizens, 0);
        assertEq(power, 0);

        _setWalletLink(PERSON_ID, WALLET_TWO, IdentityTypes.WalletLinkStatus.Active);
        vm.expectRevert(abi.encodeWithSelector(IIdentityRegistry.PersonAlreadyHasActiveWallet.selector, PERSON_ID));
        _setWalletLink(PERSON_ID, WALLET, IdentityTypes.WalletLinkStatus.Active);
        _setWalletLink(PERSON_ID, WALLET, IdentityTypes.WalletLinkStatus.Revoked);
        assertEq(identityRegistry.activeWalletOf(PERSON_ID), WALLET_TWO);
        assertEq(identityRegistry.activeWalletCountOf(PERSON_ID), 1);
        (citizens, power) = electorateRegistry.snapshot();
        assertEq(citizens, 1);
        assertEq(power, MINIMUM_CITIZEN_STAKE);
    }

    function test_StakeRegistry_RequiresAuthorizedModule() public {
        vm.expectRevert(abi.encodeWithSelector(IStakeRegistry.UnauthorizedStakeRegistryCaller.selector, address(this)));
        stakeRegistry.increaseStake(PERSON_ID, 1);
    }

    function test_CitizenEligibilityAndVotingPower_FollowV1Defaults() public {
        _registerCitizen(PERSON_ID, WALLET, MINIMUM_CITIZEN_STAKE);

        assertTrue(citizenEligibilityPolicy.isCitizenInGoodStanding(WALLET));
        assertEq(votingPowerPolicy.votingPower(WALLET), MINIMUM_CITIZEN_STAKE);
    }

    function test_VotingPowerSnapshot_DoesNotFollowTransferredStake() public {
        _registerCitizen(PERSON_ID, WALLET, 9_000);
        _registerCitizen(PERSON_TWO_ID, WALLET_TWO, 5_000);
        uint48 snapshotBlock = uint48(block.number);

        vm.roll(block.number + 1);
        vm.prank(address(stakeAuthority));
        stakeRegistry.transferActiveStake(PERSON_ID, PERSON_TWO_ID, 3_000);

        assertEq(votingPowerPolicy.votingPower(WALLET), 6_000);
        assertEq(votingPowerPolicy.votingPower(WALLET_TWO), 8_000);
        assertEq(votingPowerPolicy.votingPowerAt(WALLET, snapshotBlock), 9_000);
        assertEq(votingPowerPolicy.votingPowerAt(WALLET_TWO, snapshotBlock), 5_000);
    }

    function test_VotingPowerSnapshot_RejectsCitizenAddedAfterSnapshot() public {
        IdentityTypes.IdentityRecordInput memory input = _defaultIdentityInput();
        input.citizenshipStatus = IdentityTypes.CitizenshipStatus.EResident;
        _setIdentityRecord(PERSON_ID, input);
        _setWalletLink(PERSON_ID, WALLET, IdentityTypes.WalletLinkStatus.Active);
        _increaseStake(PERSON_ID, 9_000);

        uint48 snapshotBlock = uint48(block.number);
        assertFalse(electorateRegistry.wasEligibleAt(PERSON_ID, snapshotBlock));

        vm.roll(block.number + 1);
        input.citizenshipStatus = IdentityTypes.CitizenshipStatus.Citizen;
        _setIdentityRecord(PERSON_ID, input);

        assertTrue(citizenEligibilityPolicy.isCitizenInGoodStanding(WALLET));
        assertEq(votingPowerPolicy.votingPower(WALLET), 9_000);
        assertEq(votingPowerPolicy.votingPowerAt(WALLET, snapshotBlock), 0);
    }

    function test_VotingPowerSnapshot_CurrentCitizenshipLossDisqualifiesHistoricalVoter() public {
        _registerCitizen(PERSON_ID, WALLET, 9_000);
        uint48 snapshotBlock = uint48(block.number);

        vm.roll(block.number + 1);
        IdentityTypes.IdentityRecordInput memory input = _defaultIdentityInput();
        input.citizenshipStatus = IdentityTypes.CitizenshipStatus.Revoked;
        _setIdentityRecord(PERSON_ID, input);

        assertTrue(electorateRegistry.wasEligibleAt(PERSON_ID, snapshotBlock));
        assertEq(votingPowerPolicy.votingPowerAt(WALLET, snapshotBlock), 0);
    }

    function test_VotingPowerSnapshot_FollowsPersonAcrossWalletMigration() public {
        _registerCitizen(PERSON_ID, WALLET, 9_000);
        uint48 snapshotBlock = uint48(block.number);

        vm.roll(block.number + 1);
        _setWalletLink(PERSON_ID, WALLET, IdentityTypes.WalletLinkStatus.Revoked);
        _setWalletLink(PERSON_ID, WALLET_NEW, IdentityTypes.WalletLinkStatus.Active);

        assertEq(votingPowerPolicy.votingPowerAt(WALLET, snapshotBlock), 0);
        assertEq(votingPowerPolicy.votingPowerAt(WALLET_NEW, snapshotBlock), 9_000);
    }

    function test_CitizenEligibility_ReturnsFalseForFinalSuspension() public {
        _registerCitizen(PERSON_ID, WALLET, MINIMUM_CITIZEN_STAKE + 1_000);

        IdentityTypes.IdentityRecordInput memory input = _defaultIdentityInput();
        input.finalSuspension = true;
        _setIdentityRecord(PERSON_ID, input);

        assertFalse(citizenEligibilityPolicy.isCitizenInGoodStanding(WALLET));
        assertEq(votingPowerPolicy.votingPower(WALLET), 0);
    }

    /// @notice One unstake releases the 30-day share and suspends voting during welfare.
    function test_Unstake_ReleasesDiscretePortionAndSuspendsVotingDuringWelfare() public {
        _registerCitizen(PERSON_ID, WALLET, 7_300);

        // 10%/yr * 30/365 of 7,300 == 60 exactly (7300 * 1000 * 30 days / (10_000 * 365 days)).
        assertEq(unstakingPolicy.unstakePortion(7_300), 60);
        assertTrue(unstakingPolicy.canUnstake(PERSON_ID));

        uint64 expectedWelfareUntil = uint64(block.timestamp) + WELFARE_PERIOD;

        vm.expectEmit(true, false, false, true, address(stakeRegistry));
        emit UnstakeExecuted(
            PERSON_ID, 60, 7_240, expectedWelfareUntil, uint64(block.timestamp), address(stakeAuthority)
        );

        (uint256 releasedAmount, uint64 welfareUntil) = _unstake(PERSON_ID);

        assertEq(releasedAmount, 60);
        assertEq(welfareUntil, expectedWelfareUntil);
        assertEq(stakeRegistry.activeStakeOf(PERSON_ID), 7_240);
        assertEq(stakeRegistry.getStakeRecord(PERSON_ID).totalUnstaked, 60);

        // During welfare the person cannot vote or unstake again.
        assertTrue(stakeRegistry.isInWelfare(PERSON_ID));
        assertEq(stakeRegistry.welfareUntilOf(PERSON_ID), welfareUntil);
        assertFalse(citizenEligibilityPolicy.isCitizenInGoodStanding(WALLET));
        assertEq(votingPowerPolicy.votingPower(WALLET), 0);
        assertFalse(unstakingPolicy.canUnstake(PERSON_ID));

        vm.expectRevert(abi.encodeWithSelector(IStakeRegistry.InWelfarePeriod.selector, PERSON_ID, welfareUntil));
        vm.prank(address(stakeAuthority));
        stakeRegistry.unstake(PERSON_ID);

        // Voting and unstaking resume at expiry.
        vm.warp(welfareUntil);
        assertFalse(stakeRegistry.isInWelfare(PERSON_ID));
        assertTrue(citizenEligibilityPolicy.isCitizenInGoodStanding(WALLET));
        assertEq(votingPowerPolicy.votingPower(WALLET), 7_240);
        assertTrue(unstakingPolicy.canUnstake(PERSON_ID));

        (uint256 secondRelease,) = _unstake(PERSON_ID);
        assertEq(secondRelease, unstakingPolicy.unstakePortion(7_240));
    }

    /// @notice A non-borrower can exit down to their own protected floor.
    function test_Unstake_RespectsProtectedFloorForNonBorrower() public {
        _registerCitizen(PERSON_ID, WALLET, 9_000);
        _setProtectedStakeFloor(PERSON_ID, 8_950);

        // Without a lien registry configured, the required floor equals the protected floor.
        assertEq(stakeRegistry.requiredActiveStakeFloorOf(PERSON_ID), 8_950);

        // Surplus above the floor is only 50, so the 30-day portion (73) is capped to 50.
        (uint256 releasedAmount,) = _unstake(PERSON_ID);
        assertEq(releasedAmount, 50);
        assertEq(stakeRegistry.activeStakeOf(PERSON_ID), 8_950);
    }

    function test_Unstake_RevertsWhenNoReleasableSurplus() public {
        _registerCitizen(PERSON_ID, WALLET, 9_000);
        _setProtectedStakeFloor(PERSON_ID, 9_000);

        assertFalse(unstakingPolicy.canUnstake(PERSON_ID));

        vm.expectRevert(abi.encodeWithSelector(IStakeRegistry.NothingToUnstake.selector, PERSON_ID));
        vm.prank(address(stakeAuthority));
        stakeRegistry.unstake(PERSON_ID);
    }

    function test_StakeRegistry_SlashReducesActiveStake() public {
        _registerCitizen(PERSON_ID, WALLET, 9_000);
        _slashStake(PERSON_ID, 2_000);

        StakeTypes.StakeRecord memory stakeRecord = stakeRegistry.getStakeRecord(PERSON_ID);

        assertEq(stakeRecord.activeStake, 7_000);
        assertEq(stakeRecord.totalSlashed, 2_000);
        assertFalse(stakeRegistry.isInWelfare(PERSON_ID));
        assertTrue(citizenEligibilityPolicy.isCitizenInGoodStanding(WALLET));
        assertEq(votingPowerPolicy.votingPower(WALLET), 7_000);
    }

    function test_StakeRegistry_SlashRevertsAboveActiveStake() public {
        _registerCitizen(PERSON_ID, WALLET, 5_000);

        vm.expectRevert(
            abi.encodeWithSelector(IStakeRegistry.InsufficientSlashableStake.selector, PERSON_ID, 5_000, 6_000)
        );
        vm.prank(address(stakeAuthority));
        stakeRegistry.slashStake(PERSON_ID, 6_000);
    }

    function test_StakeRegistry_RecordsRecoveryAccounting() public {
        _registerCitizen(PERSON_ID, WALLET, 6_000);
        _slashStake(PERSON_ID, 1_000);
        _recoverStake(PERSON_ID, 500);

        StakeTypes.StakeRecord memory stakeRecord = stakeRegistry.getStakeRecord(PERSON_ID);

        assertEq(stakeRecord.activeStake, 5_500);
        assertEq(stakeRecord.totalSlashed, 1_000);
        assertEq(stakeRecord.totalRecovered, 500);
        assertTrue(citizenEligibilityPolicy.isCitizenInGoodStanding(WALLET));
        assertEq(votingPowerPolicy.votingPower(WALLET), 5_500);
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

    function _setProtectedStakeFloor(bytes32 personId, uint256 amount) internal {
        vm.prank(address(stakeAuthority));
        stakeRegistry.setProtectedStakeFloor(personId, amount);
    }

    function _unstake(bytes32 personId) internal returns (uint256 releasedAmount, uint64 welfareUntil) {
        vm.prank(address(stakeAuthority));
        return stakeRegistry.unstake(personId);
    }

    function _slashStake(bytes32 personId, uint256 amount) internal {
        vm.prank(address(stakeAuthority));
        stakeRegistry.slashStake(personId, amount);
    }

    function _recoverStake(bytes32 personId, uint256 amount) internal {
        vm.prank(address(stakeAuthority));
        stakeRegistry.recoverStake(personId, amount);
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
