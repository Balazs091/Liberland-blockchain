// SPDX-License-Identifier: MIT
pragma solidity 0.8.38;

import {Test} from "forge-std/Test.sol";

import {InitialSetupAuthority} from "../../contracts/apps/InitialSetupAuthority.sol";
import {LLMStakingVault} from "../../contracts/apps/LLMStakingVault.sol";
import {ConstitutionKernel} from "../../contracts/core/ConstitutionKernel.sol";
import {KernelModuleIds} from "../../contracts/libraries/KernelModuleIds.sol";
import {LLMToken} from "../../contracts/mocks/LLMToken.sol";
import {CandidateEligibilityPolicy} from "../../contracts/policies/CandidateEligibilityPolicy.sol";
import {CitizenEligibilityPolicy} from "../../contracts/policies/CitizenEligibilityPolicy.sol";
import {CongressElectionPolicy} from "../../contracts/policies/CongressElectionPolicy.sol";
import {VotingPowerPolicy} from "../../contracts/policies/VotingPowerPolicy.sol";
import {CongressCandidateRegistry} from "../../contracts/registries/CongressCandidateRegistry.sol";
import {ElectorateRegistry} from "../../contracts/registries/ElectorateRegistry.sol";
import {IdentityRegistry} from "../../contracts/registries/IdentityRegistry.sol";
import {OfficeRegistry} from "../../contracts/registries/OfficeRegistry.sol";
import {SenateSeatRegistry} from "../../contracts/registries/SenateSeatRegistry.sol";
import {StakeRegistry} from "../../contracts/registries/StakeRegistry.sol";
import {ElectionTypes} from "../../contracts/types/ElectionTypes.sol";
import {IdentityTypes} from "../../contracts/types/IdentityTypes.sol";
import {OfficeTypes} from "../../contracts/types/OfficeTypes.sol";

/// @title InitialSetupAuthorityTest
/// @notice Covers the explicit, sealable genesis setup path used to avoid production deployment deadlocks.
contract InitialSetupAuthorityTest is Test {
    uint256 internal constant MINIMUM_CITIZEN_STAKE = 5_000;
    uint256 internal constant MINIMUM_CANDIDATE_STAKE = 6_000;
    uint256 internal constant CANDIDATE_BOND_REQUIREMENT = 6_000;
    uint32 internal constant SEAT_COUNT = 2;
    uint32 internal constant RUNNER_UP_COUNT = 1;
    uint32 internal constant MAX_CANDIDATE_COUNT = 4;

    bytes32 internal constant PERSON_ONE_ID = bytes32(uint256(1));
    bytes32 internal constant PERSON_TWO_ID = bytes32(uint256(2));
    bytes32 internal constant FINANCE_OFFICE_ID = keccak256("office.ministry-finance");

    address internal constant WALLET_ONE = address(0xA11CE);
    address internal constant WALLET_TWO = address(0xB0B);
    address internal constant FINANCE_ADMIN = address(0xF1A0);

    ConstitutionKernel internal kernel;
    IdentityRegistry internal identityRegistry;
    StakeRegistry internal stakeRegistry;
    LLMStakingVault internal stakingVault;
    LLMToken internal llmToken;
    CongressCandidateRegistry internal congressCandidateRegistry;
    SenateSeatRegistry internal senateSeatRegistry;
    OfficeRegistry internal officeRegistry;
    InitialSetupAuthority internal setupAuthority;

    function setUp() public {
        kernel = new ConstitutionKernel(address(this));
        identityRegistry = new IdentityRegistry(address(kernel));
        stakeRegistry = new StakeRegistry(address(kernel));
        llmToken = new LLMToken();
        stakingVault =
            new LLMStakingVault(address(kernel), address(identityRegistry), address(stakeRegistry), address(llmToken));
        congressCandidateRegistry = new CongressCandidateRegistry(address(kernel));
        senateSeatRegistry = new SenateSeatRegistry(address(kernel));
        officeRegistry = new OfficeRegistry(address(kernel));

        CitizenEligibilityPolicy citizenEligibilityPolicy =
            new CitizenEligibilityPolicy(address(identityRegistry), address(stakeRegistry), MINIMUM_CITIZEN_STAKE);
        ElectorateRegistry electorateRegistry =
            new ElectorateRegistry(address(kernel), address(identityRegistry), address(stakeRegistry));
        kernel.bootstrapSetModule(KernelModuleIds.ELECTORATE_REGISTRY, address(electorateRegistry));
        kernel.bootstrapSetModule(KernelModuleIds.CITIZEN_ELIGIBILITY_POLICY, address(citizenEligibilityPolicy));
        VotingPowerPolicy votingPowerPolicy = new VotingPowerPolicy(
            address(identityRegistry),
            address(stakeRegistry),
            address(citizenEligibilityPolicy),
            address(electorateRegistry)
        );
        CandidateEligibilityPolicy candidateEligibilityPolicy = new CandidateEligibilityPolicy(
            address(identityRegistry),
            address(stakeRegistry),
            address(citizenEligibilityPolicy),
            MINIMUM_CANDIDATE_STAKE
        );
        CongressElectionPolicy congressElectionPolicy = new CongressElectionPolicy(
            address(candidateEligibilityPolicy),
            address(votingPowerPolicy),
            SEAT_COUNT,
            RUNNER_UP_COUNT,
            MAX_CANDIDATE_COUNT,
            CANDIDATE_BOND_REQUIREMENT,
            1 days,
            2 days,
            3 days,
            3 days
        );

        setupAuthority = new InitialSetupAuthority(
            address(this),
            address(identityRegistry),
            address(stakeRegistry),
            address(stakingVault),
            address(congressCandidateRegistry),
            address(congressElectionPolicy),
            address(senateSeatRegistry),
            address(officeRegistry)
        );

        _wireSetupAuthority();
        llmToken.mint(address(stakingVault), 100_000);
    }

    function test_SetupAuthority_SeedsGovernanceAndCanBeSealed() public {
        _configureCitizen(PERSON_ONE_ID, WALLET_ONE, 10_000);
        _configureCitizen(PERSON_TWO_ID, WALLET_TWO, 12_000);

        setupAuthority.assignSenateSeat(0, WALLET_ONE);

        address[] memory members = new address[](2);
        members[0] = WALLET_ONE;
        members[1] = WALLET_TWO;
        uint256 cycleId = setupAuthority.seedCongressTerm(members);

        setupAuthority.createOffice(
            FINANCE_OFFICE_ID, OfficeTypes.OfficeKind.MinistryOfFinance, "Ministry of Finance", FINANCE_ADMIN
        );

        bytes32[] memory requiredOfficeIds = new bytes32[](1);
        requiredOfficeIds[0] = FINANCE_OFFICE_ID;
        setupAuthority.assertReadyForBootstrapDisable(2, 1, 2, requiredOfficeIds);

        assertEq(cycleId, 1);
        assertEq(senateSeatRegistry.occupiedSeatCount(), 1);
        assertEq(congressCandidateRegistry.getCurrentOfficeTerm().occupiedSeatCount, 2);
        assertEq(officeRegistry.getOfficeRecord(FINANCE_OFFICE_ID).admin, FINANCE_ADMIN);

        setupAuthority.seal();

        vm.expectRevert(InitialSetupAuthority.SetupAuthorityAlreadySealed.selector);
        setupAuthority.increaseStake(PERSON_ONE_ID, 1);
    }

    function test_PredeploymentApi_SetupConfiguresStakeAndOfficeThenPermanentlyRetiresItsWrites() public {
        address clerk = address(0xF1C1);
        address nextAdmin = address(0xF1A2);
        _configureCitizen(PERSON_ONE_ID, WALLET_ONE, 10_000);
        setupAuthority.createOffice(
            FINANCE_OFFICE_ID, OfficeTypes.OfficeKind.MinistryOfFinance, "Genesis Finance", FINANCE_ADMIN
        );

        vm.roll(block.number + 1);
        setupAuthority.setProtectedStakeFloor(PERSON_ONE_ID, 6_000);
        assertEq(stakeRegistry.protectedStakeFloorOf(PERSON_ONE_ID), 6_000);
        assertEq(setupAuthority.lastCitizenMutationBlock(), block.number);
        setupAuthority.setOfficeClerk(FINANCE_OFFICE_ID, clerk, true);
        assertEq(uint8(officeRegistry.roleOf(FINANCE_OFFICE_ID, clerk)), uint8(OfficeTypes.OfficeRole.Clerk));
        setupAuthority.renameOffice(FINANCE_OFFICE_ID, "Reviewed Genesis Finance");
        assertEq(officeRegistry.getOfficeRecord(FINANCE_OFFICE_ID).name, "Reviewed Genesis Finance");
        setupAuthority.transferOfficeAdmin(FINANCE_OFFICE_ID, nextAdmin);
        assertEq(uint8(officeRegistry.roleOf(FINANCE_OFFICE_ID, FINANCE_ADMIN)), uint8(OfficeTypes.OfficeRole.None));
        assertEq(uint8(officeRegistry.roleOf(FINANCE_OFFICE_ID, nextAdmin)), uint8(OfficeTypes.OfficeRole.Admin));
        // Changing administration invalidates the previous clerk roster; setup must appoint the intended clerk again.
        assertEq(uint8(officeRegistry.roleOf(FINANCE_OFFICE_ID, clerk)), uint8(OfficeTypes.OfficeRole.None));
        setupAuthority.setOfficeClerk(FINANCE_OFFICE_ID, clerk, true);
        setupAuthority.setOfficeActive(FINANCE_OFFICE_ID, false);
        assertFalse(officeRegistry.getOfficeRecord(FINANCE_OFFICE_ID).active);
        assertEq(uint8(officeRegistry.roleOf(FINANCE_OFFICE_ID, nextAdmin)), uint8(OfficeTypes.OfficeRole.None));
        setupAuthority.setOfficeActive(FINANCE_OFFICE_ID, true);
        assertEq(uint8(officeRegistry.roleOf(FINANCE_OFFICE_ID, nextAdmin)), uint8(OfficeTypes.OfficeRole.Admin));

        setupAuthority.seal();
        kernel.disableBootstrapAuthority();
        assertTrue(setupAuthority.isSealed());
        vm.expectRevert(InitialSetupAuthority.SetupAuthorityAlreadySealed.selector);
        setupAuthority.setProtectedStakeFloor(PERSON_ONE_ID, 1);
        vm.expectRevert(InitialSetupAuthority.SetupAuthorityAlreadySealed.selector);
        setupAuthority.setOfficeClerk(FINANCE_OFFICE_ID, clerk, false);
        vm.expectRevert(InitialSetupAuthority.SetupAuthorityAlreadySealed.selector);
        setupAuthority.transferOfficeAdmin(FINANCE_OFFICE_ID, FINANCE_ADMIN);
        vm.expectRevert(InitialSetupAuthority.SetupAuthorityAlreadySealed.selector);
        setupAuthority.renameOffice(FINANCE_OFFICE_ID, "Unauthorized late rewrite");
        vm.expectRevert(InitialSetupAuthority.SetupAuthorityAlreadySealed.selector);
        setupAuthority.setOfficeActive(FINANCE_OFFICE_ID, false);
        assertEq(stakeRegistry.protectedStakeFloorOf(PERSON_ONE_ID), 6_000);
        assertEq(officeRegistry.getOfficeRecord(FINANCE_OFFICE_ID).admin, nextAdmin);
        assertEq(officeRegistry.getOfficeRecord(FINANCE_OFFICE_ID).name, "Reviewed Genesis Finance");
        assertTrue(officeRegistry.getOfficeRecord(FINANCE_OFFICE_ID).active);
    }

    function test_SeedCongressTerm_RevertsWhenLatestCycleIsUnfinalized() public {
        _configureCitizen(PERSON_ONE_ID, WALLET_ONE, 10_000);

        kernel.bootstrapSetModule(KernelModuleIds.CONGRESS_CANDIDATE_REGISTRY_AUTHORITY, address(this));
        congressCandidateRegistry.createCycle(
            1,
            ElectionTypes.CongressCycleInput({
                nominationStart: uint64(block.timestamp),
                votingStart: uint64(block.timestamp + 1),
                votingEnd: uint64(block.timestamp + 2),
                votingPowerSnapshotBlock: uint48(block.number),
                seatCount: SEAT_COUNT,
                runnerUpCount: RUNNER_UP_COUNT,
                maxCandidateCount: MAX_CANDIDATE_COUNT,
                policy: address(setupAuthority),
                policyReference: keccak256("unfinalized-cycle")
            })
        );
        kernel.bootstrapSetModule(KernelModuleIds.CONGRESS_CANDIDATE_REGISTRY_AUTHORITY, address(setupAuthority));

        address[] memory members = new address[](1);
        members[0] = WALLET_ONE;

        vm.expectRevert(InitialSetupAuthority.InvalidSetupInput.selector);
        setupAuthority.seedCongressTerm(members);
    }

    function test_SeedCongressContinuityTerm_InstallsIncumbentsAndCreatesLiveCycle() public {
        _configureCitizen(PERSON_ONE_ID, WALLET_ONE, 10_000);
        _configureCitizen(PERSON_TWO_ID, WALLET_TWO, 12_000);

        address[] memory members = new address[](2);
        members[0] = WALLET_ONE;
        members[1] = WALLET_TWO;
        uint64 continuityEnd = uint64(block.timestamp + 3 days);

        vm.expectRevert(
            abi.encodeWithSelector(
                InitialSetupAuthority.GenesisSnapshotNotCompleted.selector, block.number, block.number
            )
        );
        setupAuthority.seedCongressContinuityTerm(members, continuityEnd);
        vm.roll(block.number + 1);

        (uint256 officeTermCycleId, uint256 continuityCycleId) =
            setupAuthority.seedCongressContinuityTerm(members, continuityEnd);

        ElectionTypes.CongressCycleRecord memory cycle = congressCandidateRegistry.getCycle(continuityCycleId);
        assertEq(officeTermCycleId, 1);
        assertEq(continuityCycleId, 2);
        assertEq(congressCandidateRegistry.getCurrentOfficeTerm().occupiedSeatCount, 2);
        assertEq(uint256(cycle.status), uint256(ElectionTypes.ElectionStatus.CandidateRegistration));
        assertEq(cycle.nominationStart, block.timestamp);
        assertEq(cycle.votingStart, block.timestamp + 1 days);
        assertEq(cycle.votingEnd, continuityEnd);
        assertEq(cycle.candidateCount, 2);
        assertEq(cycle.votingPowerSnapshotBlock, block.number - 1);
    }

    function test_SeedCongressContinuityTerm_RejectsCycleLongerThanPolicyCadence() public {
        _configureCitizen(PERSON_ONE_ID, WALLET_ONE, 10_000);
        _configureCitizen(PERSON_TWO_ID, WALLET_TWO, 12_000);

        address[] memory members = new address[](2);
        members[0] = WALLET_ONE;
        members[1] = WALLET_TWO;

        vm.roll(block.number + 1);

        vm.expectRevert(InitialSetupAuthority.InvalidSetupInput.selector);
        setupAuthority.seedCongressContinuityTerm(members, uint64(block.timestamp + 3 days + 1));
    }

    function _configureCitizen(bytes32 personId, address wallet, uint256 activeStake) private {
        setupAuthority.configureCitizen(
            personId,
            wallet,
            IdentityTypes.IdentityRecordInput({
                metadataHash: keccak256(abi.encode(personId, wallet)),
                metadataURI: "ipfs://citizen",
                verificationStatus: IdentityTypes.VerificationStatus.Verified,
                citizenshipStatus: IdentityTypes.CitizenshipStatus.Citizen,
                ageClass: IdentityTypes.AgeClass.Adult,
                correctionFlag: false,
                finalSuspension: false
            }),
            activeStake
        );
    }

    function _wireSetupAuthority() private {
        kernel.bootstrapSetModule(KernelModuleIds.IDENTITY_REGISTRY, address(identityRegistry));
        kernel.bootstrapSetModule(KernelModuleIds.INITIAL_SETUP_AUTHORITY, address(setupAuthority));
        kernel.bootstrapSetModule(KernelModuleIds.IDENTITY_REGISTRY_AUTHORITY, address(setupAuthority));
        kernel.bootstrapSetModule(KernelModuleIds.STAKE_REGISTRY_AUTHORITY, address(setupAuthority));
        kernel.bootstrapSetModule(KernelModuleIds.STAKE_REGISTRY, address(stakeRegistry));
        kernel.bootstrapSetModule(KernelModuleIds.LLM_STAKING_VAULT, address(stakingVault));
        kernel.bootstrapSetModule(KernelModuleIds.CONGRESS_CANDIDATE_REGISTRY_AUTHORITY, address(setupAuthority));
        kernel.bootstrapSetModule(KernelModuleIds.SENATE_SEAT_REGISTRY_AUTHORITY, address(setupAuthority));
        kernel.bootstrapSetModule(KernelModuleIds.OFFICE_REGISTRY_AUTHORITY, address(setupAuthority));
    }
}
