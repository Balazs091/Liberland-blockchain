// SPDX-License-Identifier: MIT
pragma solidity 0.9.0;

import {Test} from "forge-std/Test.sol";

import {ActionTimelock} from "../../contracts/core/ActionTimelock.sol";
import {ReferendumApp} from "../../contracts/apps/ReferendumApp.sol";
import {PublicVetoApp} from "../../contracts/apps/PublicVetoApp.sol";
import {IPublicVetoApp} from "../../contracts/interfaces/IPublicVetoApp.sol";
import {TreasuryVault} from "../../contracts/apps/TreasuryVault.sol";
import {ConstitutionKernel} from "../../contracts/core/ConstitutionKernel.sol";
import {GovernanceRouter} from "../../contracts/core/GovernanceRouter.sol";
import {IActionTimelock} from "../../contracts/interfaces/IActionTimelock.sol";
import {ICongressElectionPolicy} from "../../contracts/interfaces/ICongressElectionPolicy.sol";
import {ICitizenEligibilityPolicy} from "../../contracts/interfaces/ICitizenEligibilityPolicy.sol";
import {IGovernanceRouter} from "../../contracts/interfaces/IGovernanceRouter.sol";
import {IIdentityRegistry} from "../../contracts/interfaces/IIdentityRegistry.sol";
import {IElectorateRegistry} from "../../contracts/interfaces/IElectorateRegistry.sol";
import {ILegislationRegistry} from "../../contracts/interfaces/ILegislationRegistry.sol";
import {IReferendumApp} from "../../contracts/interfaces/IReferendumApp.sol";
import {IReferendumPolicy} from "../../contracts/interfaces/IReferendumPolicy.sol";
import {IReferendumRegistry} from "../../contracts/interfaces/IReferendumRegistry.sol";
import {IStakeRegistry} from "../../contracts/interfaces/IStakeRegistry.sol";
import {IVotingPowerPolicy} from "../../contracts/interfaces/IVotingPowerPolicy.sol";
import {KernelModuleIds} from "../../contracts/libraries/KernelModuleIds.sol";
import {LLMToken} from "../../contracts/mocks/LLMToken.sol";
import {MockCongressAuthority} from "../../contracts/mocks/MockCongressAuthority.sol";
import {MockModule} from "../../contracts/mocks/MockModule.sol";
import {CandidateEligibilityPolicy} from "../../contracts/policies/CandidateEligibilityPolicy.sol";
import {CitizenEligibilityPolicy} from "../../contracts/policies/CitizenEligibilityPolicy.sol";
import {CongressElectionPolicy} from "../../contracts/policies/CongressElectionPolicy.sol";
import {ReferendumPolicy} from "../../contracts/policies/ReferendumPolicy.sol";
import {ITreasurySpendingPolicy} from "../../contracts/interfaces/ITreasurySpendingPolicy.sol";
import {TreasurySpendingPolicy} from "../../contracts/policies/TreasurySpendingPolicy.sol";
import {VotingPowerPolicy} from "../../contracts/policies/VotingPowerPolicy.sol";
import {BudgetEnvelopeRegistry} from "../../contracts/registries/BudgetEnvelopeRegistry.sol";
import {ElectorateRegistry} from "../../contracts/registries/ElectorateRegistry.sol";
import {IdentityRegistry} from "../../contracts/registries/IdentityRegistry.sol";
import {LegislationRegistry} from "../../contracts/registries/LegislationRegistry.sol";
import {ReferendumRegistry} from "../../contracts/registries/ReferendumRegistry.sol";
import {StakeRegistry} from "../../contracts/registries/StakeRegistry.sol";
import {GovernanceTypes} from "../../contracts/types/GovernanceTypes.sol";
import {IdentityTypes} from "../../contracts/types/IdentityTypes.sol";
import {LegislationTypes} from "../../contracts/types/LegislationTypes.sol";
import {ReferendumTypes} from "../../contracts/types/ReferendumTypes.sol";
import {SenateTypes} from "../../contracts/types/SenateTypes.sol";
import {TreasuryTypes} from "../../contracts/types/TreasuryTypes.sol";

contract MockSenateAppForReferendumFinalization {
    mapping(bytes32 referendumId => SenateTypes.ReferendumVetoRecord record) private _referendumVetoRecords;
    mapping(bytes32 actionId => SenateTypes.ActionCancellationRecord record) private _actionCancellationRecords;

    function openReferendumVeto(bytes32 referendumId, uint64 deadline) external {
        _referendumVetoRecords[referendumId] = SenateTypes.ReferendumVetoRecord({
            referendumId: referendumId,
            createdAt: uint64(block.timestamp),
            deadline: deadline,
            finalizedAt: 0,
            vetoedAt: 0,
            supportSnapshot: 0,
            requiredSupportSnapshot: 0,
            exists: true,
            finalized: false,
            vetoed: false
        });
    }

    function finalizeReferendumVeto(bytes32 referendumId) external {
        SenateTypes.ReferendumVetoRecord storage record = _referendumVetoRecords[referendumId];
        record.finalized = true;
        record.finalizedAt = uint64(block.timestamp);
    }

    function getReferendumVetoRecord(bytes32 referendumId)
        external
        view
        returns (SenateTypes.ReferendumVetoRecord memory record)
    {
        return _referendumVetoRecords[referendumId];
    }

    function getActionCancellationRecord(bytes32 actionId)
        external
        view
        returns (SenateTypes.ActionCancellationRecord memory record)
    {
        return _actionCancellationRecords[actionId];
    }

    function getDisbursementSuspension(bytes32)
        external
        pure
        returns (SenateTypes.DisbursementSuspension memory suspension)
    {
        return suspension;
    }
}

/// @dev An adversarial replacement callback used only to verify the petition reentrancy boundary.
contract ReentrantPetitionCallback {
    PublicVetoApp public immutable petition;
    bytes4 public reentryError;

    constructor(PublicVetoApp petition_) {
        petition = petition_;
    }

    function createPublicRepealReferendum(bytes32 measureId, bytes32 petitionId) external returns (bytes32) {
        (bool success, bytes memory reason) =
            address(petition).call(abi.encodeCall(PublicVetoApp.castPublicVeto, (measureId)));
        require(!success, "reentry unexpectedly succeeded");
        reentryError = bytes4(reason);
        return keccak256(abi.encode(measureId, petitionId));
    }
}

/// @title ReferendaTest
/// @notice Covers referendum proposal, mutable fixed-weight voting, queued enactment, and constitutional routing.
contract ReferendaTest is Test {
    struct ExpectedReferendumOutcome {
        ReferendumTypes.ReferendumStatus status;
        bytes32 measureId;
        uint256 forVotes;
        uint256 againstVotes;
        uint256 forVoterCount;
        uint256 againstVoterCount;
        uint256 turnout;
        uint256 quorumRequired;
        uint256 headcountQuorumRequired;
        uint256 electorateVotingPower;
        bool quorumMet;
        bool passed;
    }

    uint256 internal constant MINIMUM_CITIZEN_STAKE = 5_000;
    uint256 internal constant MINIMUM_CANDIDATE_STAKE = 6_000;
    uint256 internal constant CANDIDATE_BOND_REQUIREMENT = 6_000;
    uint256 internal constant CITIZEN_PROPOSAL_BOND = 6_000;
    uint64 internal constant MINIMUM_VOTING_DURATION = 7 days;
    uint64 internal constant STANDARD_ADOPTION_DELAY = 7 days;
    uint32 internal constant CONGRESS_SEAT_COUNT = 2;
    uint32 internal constant CONGRESS_RUNNER_UP_COUNT = 2;
    uint32 internal constant CONGRESS_MAX_CANDIDATE_COUNT = 8;
    uint64 internal constant MINIMUM_NOMINATION_DURATION = 2 days;
    uint64 internal constant MINIMUM_ELECTION_VOTING_DURATION = 3 days;
    uint64 internal constant MAX_SCHEDULE_LEAD_TIME = 14 days;
    uint64 internal constant ELECTION_CYCLE_DURATION = 5 days;
    uint256 internal constant CITIZEN_QUORUM = 10_000;
    uint256 internal constant CONGRESS_QUORUM = 8_000;
    uint256 internal constant CONSTITUTIONAL_FOR_VOTER_QUORUM = 2;
    uint16 internal constant CONSTITUTIONAL_FOR_STAKE_BPS = 6_500;

    bytes32 internal constant FINANCE_OFFICE_ID = keccak256("office.ministry-finance");

    bytes32 internal constant PERSON_ONE_ID = bytes32(uint256(1));
    bytes32 internal constant PERSON_TWO_ID = bytes32(uint256(2));
    bytes32 internal constant PERSON_THREE_ID = bytes32(uint256(3));
    bytes32 internal constant PERSON_FOUR_ID = bytes32(uint256(4));

    address internal constant WALLET_ONE = address(0xA11CE);
    address internal constant WALLET_TWO = address(0xB0B);
    address internal constant WALLET_THREE = address(0xCAFE);
    address internal constant WALLET_FOUR = address(0xD00D);

    uint256 internal arbitraryExecutionCount;

    ConstitutionKernel internal kernel;
    ActionTimelock internal timelock;
    GovernanceRouter internal router;
    MockModule internal identityAuthority;
    MockModule internal stakeAuthority;
    MockCongressAuthority internal congressAuthority;
    IdentityRegistry internal identityRegistry;
    StakeRegistry internal stakeRegistry;
    CitizenEligibilityPolicy internal citizenEligibilityPolicy;
    CandidateEligibilityPolicy internal candidateEligibilityPolicy;
    VotingPowerPolicy internal votingPowerPolicy;
    ElectorateRegistry internal electorateRegistry;
    CongressElectionPolicy internal congressElectionPolicy;
    LegislationRegistry internal legislationRegistry;
    ReferendumRegistry internal referendumRegistry;
    TreasuryVault internal treasuryVault;
    LLMToken internal llmToken;
    BudgetEnvelopeRegistry internal budgetEnvelopeRegistry;
    TreasurySpendingPolicy internal treasurySpendingPolicy;
    ReferendumPolicy internal referendumPolicy;
    ReferendumApp internal referendumApp;
    PublicVetoApp internal publicVetoApp;
    MockSenateAppForReferendumFinalization internal mockSenateApp;

    function setUp() public {
        _deployFoundation();
        _deployReferendumSystem();
        _registerDefaultCitizens();
        vm.roll(block.number + 1);
        router.disableBootstrapAuthority();
        kernel.disableBootstrapAuthority();
    }

    function _deployFoundation() internal {
        kernel = new ConstitutionKernel(address(this));
        timelock = new ActionTimelock(address(kernel), _defaultDelayConfig());
        router = new GovernanceRouter(address(kernel), address(this));

        identityAuthority = new MockModule(keccak256("identity-authority"));
        stakeAuthority = new MockModule(keccak256("stake-authority"));
        congressAuthority = new MockCongressAuthority();

        kernel.bootstrapSetModule(KernelModuleIds.GOVERNANCE_ROUTER, address(router));
        kernel.bootstrapSetModule(KernelModuleIds.ACTION_TIMELOCK, address(timelock));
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
        kernel.bootstrapSetModule(KernelModuleIds.CITIZEN_ELIGIBILITY_POLICY, address(citizenEligibilityPolicy));
        kernel.bootstrapSetModule(KernelModuleIds.CANDIDATE_ELIGIBILITY_POLICY, address(candidateEligibilityPolicy));
        kernel.bootstrapSetModule(KernelModuleIds.VOTING_POWER_POLICY, address(votingPowerPolicy));
        kernel.bootstrapSetModule(KernelModuleIds.ELECTORATE_REGISTRY, address(electorateRegistry));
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

    function _deployReferendumSystem() internal {
        legislationRegistry = new LegislationRegistry(address(kernel));
        referendumRegistry = new ReferendumRegistry(address(kernel));
        treasuryVault = new TreasuryVault(address(kernel));
        llmToken = new LLMToken();
        budgetEnvelopeRegistry = new BudgetEnvelopeRegistry(address(kernel));
        congressElectionPolicy = _deployCongressElectionPolicy(ELECTION_CYCLE_DURATION);
        // Budget proposals require an allowed asset. Register a spending policy that accepts LLM.
        ITreasurySpendingPolicy.AssetSpendingLimit[] memory spendingLimits =
            new ITreasurySpendingPolicy.AssetSpendingLimit[](1);
        spendingLimits[0] = ITreasurySpendingPolicy.AssetSpendingLimit({
            asset: address(llmToken), clerkOperationsLimit: 1_000 ether, clerkSalaryLimit: 1_000 ether
        });
        treasurySpendingPolicy = new TreasurySpendingPolicy(FINANCE_OFFICE_ID, address(llmToken), spendingLimits);
        kernel.bootstrapSetModule(KernelModuleIds.LEGISLATION_REGISTRY, address(legislationRegistry));
        kernel.bootstrapSetModule(KernelModuleIds.TREASURY_VAULT, address(treasuryVault));
        kernel.bootstrapSetModule(KernelModuleIds.BUDGET_ENVELOPE_REGISTRY, address(budgetEnvelopeRegistry));
        kernel.bootstrapSetModule(KernelModuleIds.TREASURY_SPENDING_POLICY, address(treasurySpendingPolicy));
        kernel.bootstrapSetModule(KernelModuleIds.CONGRESS_ELECTION_POLICY, address(congressElectionPolicy));
        referendumPolicy = new ReferendumPolicy(
            address(citizenEligibilityPolicy),
            address(votingPowerPolicy),
            address(congressAuthority),
            address(llmToken),
            0,
            0,
            CITIZEN_QUORUM,
            CONGRESS_QUORUM,
            CITIZEN_PROPOSAL_BOND,
            CONSTITUTIONAL_FOR_VOTER_QUORUM,
            CONSTITUTIONAL_FOR_STAKE_BPS
        );
        referendumApp = new ReferendumApp(
            address(identityRegistry),
            address(legislationRegistry),
            address(referendumRegistry),
            address(referendumPolicy),
            address(router),
            address(votingPowerPolicy)
        );
        mockSenateApp = new MockSenateAppForReferendumFinalization();
        publicVetoApp = new PublicVetoApp(address(legislationRegistry), address(citizenEligibilityPolicy), 2);
        kernel.bootstrapSetModule(KernelModuleIds.PUBLIC_VETO_APP, address(publicVetoApp));

        kernel.bootstrapSetModule(KernelModuleIds.LEGISLATION_REGISTRY_AUTHORITY, address(timelock));
        kernel.bootstrapSetModule(KernelModuleIds.BUDGET_ENVELOPE_REGISTRY_AUTHORITY, address(timelock));
        kernel.bootstrapSetModule(KernelModuleIds.REFERENDUM_REGISTRY_AUTHORITY, address(referendumApp));
        kernel.bootstrapSetModule(KernelModuleIds.REFERENDUM_REGISTRY, address(referendumRegistry));
        kernel.bootstrapSetModule(KernelModuleIds.REFERENDUM_POLICY, address(referendumPolicy));
        kernel.bootstrapSetModule(KernelModuleIds.REFERENDUM_APP, address(referendumApp));
        kernel.bootstrapSetModule(KernelModuleIds.CONGRESS_ELECTION_APP, address(congressAuthority));
        kernel.bootstrapSetModule(KernelModuleIds.SENATE_APP, address(mockSenateApp));

        router.configureOriginAuthority(GovernanceTypes.ActionOrigin.Referendum, address(referendumApp));
    }

    function _deployCongressElectionPolicy(uint64 cycleDuration) internal returns (CongressElectionPolicy policy) {
        policy = new CongressElectionPolicy(
            address(candidateEligibilityPolicy),
            address(votingPowerPolicy),
            CONGRESS_SEAT_COUNT,
            CONGRESS_RUNNER_UP_COUNT,
            CONGRESS_MAX_CANDIDATE_COUNT,
            CANDIDATE_BOND_REQUIREMENT,
            MINIMUM_NOMINATION_DURATION,
            MINIMUM_ELECTION_VOTING_DURATION,
            MAX_SCHEDULE_LEAD_TIME,
            cycleDuration
        );
    }

    function _queueSuccessfulPublicPetition()
        private
        returns (bytes32 measure, bytes32 referendumId, GovernanceTypes.ActionRecord memory action)
    {
        measure = _enactPublicPetitionLaw();
        vm.prank(WALLET_ONE);
        publicVetoApp.castPublicVeto(measure);
        vm.prank(WALLET_TWO);
        publicVetoApp.castPublicVeto(measure);
        referendumId = publicVetoApp.getPublicVetoRecord(measure).referendumId;
        assertNotEq(referendumId, bytes32(0));
        assertFalse(legislationRegistry.getLegislationRecord(measure).repealed);
        ReferendumTypes.ReferendumRecord memory record = referendumRegistry.getReferendum(referendumId);
        assertEq(uint8(record.referendumClass), uint8(ReferendumTypes.ReferendumClass.LegislationRepeal));
        assertEq(record.endTime - record.startTime, MINIMUM_VOTING_DURATION);
        assertEq(record.voterCount, 0); // Petition signatures are not automatically referendum votes.
        vm.prank(WALLET_ONE);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.For);
        vm.prank(WALLET_TWO);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.For);
        vm.expectRevert(
            abi.encodeWithSelector(
                IReferendumApp.ReferendumNotEnded.selector, referendumId, record.endTime, uint64(block.timestamp)
            )
        );
        referendumApp.finalizeReferendum(referendumId);
        vm.warp(record.endTime);
        referendumApp.finalizeReferendum(referendumId);
        // These two voters meet the ordinary stake quorum even if everyone else abstains.
        ReferendumTypes.ReferendumRecord memory finalized = referendumRegistry.getReferendum(referendumId);
        assertEq(finalized.forVoterCount, 2);
        assertEq(finalized.againstVoterCount, 0);
        assertEq(referendumRegistry.getReferendumResult(referendumId).headcountQuorumRequired, 0);
        action = timelock.getAction(finalized.enactmentActionId);
        assertEq(uint8(action.actionType), uint8(GovernanceTypes.ActionType.LegislationRepeal));
        assertGe(action.earliestExecutionTime, record.endTime + STANDARD_ADOPTION_DELAY);
        assertTrue(legislationRegistry.getLegislationRecord(measure).active);
    }

    function test_Governance_PublicPetitionRequiresVotingAndDelayedTypedExecution() public {
        (bytes32 measure, bytes32 referendumId, GovernanceTypes.ActionRecord memory action) =
            _queueSuccessfulPublicPetition();
        vm.warp(action.earliestExecutionTime);
        timelock.executeAction(action.actionId);
        assertTrue(publicVetoApp.getPublicVetoRecord(measure).repealed);
        assertEq(legislationRegistry.getLegislationRecord(measure).repealReference, referendumId);
        vm.expectRevert();
        timelock.executeAction(action.actionId);
    }

    function test_PetitionResetRequiresKnownActionPastExactExpiry() public {
        (bytes32 measure, bytes32 referendumId, GovernanceTypes.ActionRecord memory action) =
            _queueSuccessfulPublicPetition();
        assertGt(action.expiresAt, 0);
        vm.warp(action.expiresAt);
        vm.expectRevert(abi.encodeWithSelector(IPublicVetoApp.PetitionStillLive.selector, referendumId));
        publicVetoApp.resetPublicPetition(measure);

        vm.warp(uint256(action.expiresAt) + 1);
        vm.mockCall(
            address(timelock),
            abi.encodeCall(IActionTimelock.getActionState, (action.actionId)),
            abi.encode(GovernanceTypes.ActionState.Undefined)
        );
        vm.expectRevert(abi.encodeWithSelector(IActionTimelock.ActionNotFound.selector, action.actionId));
        publicVetoApp.resetPublicPetition(measure);
        vm.clearMockedCalls();

        publicVetoApp.resetPublicPetition(measure);
        assertEq(publicVetoApp.currentPublicVetoSupportCount(measure), 0);
        assertEq(publicVetoApp.getPublicVetoRecord(measure).referendumId, bytes32(0));
        assertTrue(legislationRegistry.getLegislationRecord(measure).active);
    }

    function test_Governance_UnvotedPublicPetitionCannotRepealOrSubmitTwice() public {
        bytes32 measure = _enactPublicPetitionLaw();
        vm.prank(WALLET_ONE);
        publicVetoApp.castPublicVeto(measure);
        vm.prank(WALLET_TWO);
        publicVetoApp.castPublicVeto(measure);
        bytes32 referendumId = publicVetoApp.getPublicVetoRecord(measure).referendumId;
        vm.prank(WALLET_THREE);
        vm.expectRevert(abi.encodeWithSelector(IPublicVetoApp.PetitionAlreadySubmitted.selector, measure, referendumId));
        publicVetoApp.castPublicVeto(measure);
        vm.warp(referendumRegistry.getReferendum(referendumId).endTime);
        referendumApp.finalizeReferendum(referendumId);
        assertEq(
            uint8(referendumRegistry.getReferendum(referendumId).status),
            uint8(ReferendumTypes.ReferendumStatus.Defeated)
        );
        assertEq(referendumRegistry.getReferendum(referendumId).enactmentActionId, bytes32(0));
        assertTrue(legislationRegistry.getLegislationRecord(measure).active);
    }

    function test_Governance_PublicVetoCannotDirectlyRepealOrForgeReferendum() public {
        bytes32 measure = _enactPublicPetitionLaw();
        vm.prank(WALLET_ONE);
        vm.expectRevert(abi.encodeWithSelector(IReferendumApp.UnauthorizedPublicPetition.selector, WALLET_ONE));
        referendumApp.createPublicRepealReferendum(measure, keccak256("forged petition"));
        vm.prank(address(publicVetoApp));
        vm.expectRevert(
            abi.encodeWithSelector(
                ILegislationRegistry.UnauthorizedLegislationRepealCaller.selector, address(publicVetoApp)
            )
        );
        legislationRegistry.recordRepeal(measure, LegislationTypes.RepealOrigin.PublicVeto, keccak256("forged result"));
        assertTrue(legislationRegistry.getLegislationRecord(measure).active);
    }

    function test_Governance_DefeatedPetitionCanRestartWithoutReusingSignatures() public {
        bytes32 measure = _enactPublicPetitionLaw();
        vm.prank(WALLET_ONE);
        publicVetoApp.castPublicVeto(measure);
        vm.prank(WALLET_TWO);
        publicVetoApp.castPublicVeto(measure);
        bytes32 firstId = publicVetoApp.getPublicVetoRecord(measure).referendumId;
        vm.expectRevert(abi.encodeWithSelector(IPublicVetoApp.PetitionStillLive.selector, firstId));
        publicVetoApp.resetPublicPetition(measure);
        vm.warp(referendumRegistry.getReferendum(firstId).endTime);
        referendumApp.finalizeReferendum(firstId);
        publicVetoApp.resetPublicPetition(measure);
        assertEq(publicVetoApp.currentPublicVetoSupportCount(measure), 0);
        assertFalse(publicVetoApp.hasActivePublicVeto(measure, PERSON_ONE_ID));
        vm.prank(WALLET_ONE);
        publicVetoApp.castPublicVeto(measure);
        vm.prank(WALLET_TWO);
        publicVetoApp.castPublicVeto(measure);
        assertNotEq(publicVetoApp.getPublicVetoRecord(measure).referendumId, firstId);
    }

    function test_Governance_PublicPetitionBlocksMutatingCallbackReentry() public {
        bytes32 measure = _enactPublicPetitionLaw();
        ReentrantPetitionCallback callback = new ReentrantPetitionCallback(publicVetoApp);
        vm.mockCall(
            address(kernel),
            abi.encodeWithSignature("getModule(bytes32)", KernelModuleIds.REFERENDUM_APP),
            abi.encode(address(callback))
        );
        vm.prank(WALLET_ONE);
        publicVetoApp.castPublicVeto(measure);
        vm.prank(WALLET_TWO);
        publicVetoApp.castPublicVeto(measure);
        assertEq(callback.reentryError(), bytes4(keccak256("ReentrancyGuardReentrantCall()")));
        assertEq(publicVetoApp.getPublicVetoRecord(measure).supportCount, 2);
    }

    function _enactPublicPetitionLaw() internal returns (bytes32 measure) {
        measure = keccak256("public petition test law");
        vm.prank(address(timelock));
        legislationRegistry.recordEnactment(
            measure,
            LegislationTypes.LegislationRecordInput({
                tier: LegislationTypes.LegislationTier.Law,
                textHash: keccak256("text"),
                proposerReference: keccak256("law proposer"),
                enactedByReferendumId: keccak256("previous law vote"),
                amendsMeasureId: bytes32(0)
            })
        );
    }

    function _registerDefaultCitizens() internal {
        _registerCitizen(PERSON_ONE_ID, WALLET_ONE, 6_000);
        _registerCitizen(PERSON_TWO_ID, WALLET_TWO, 5_000);
        _registerCitizen(PERSON_THREE_ID, WALLET_THREE, 8_000);
    }

    function bump() external {
        arbitraryExecutionCount += 1;
    }

    function test_InterfacesExposeSelectors() public pure {
        assertTrue(IActionTimelock.executeAction.selector != bytes4(0));
        assertTrue(ILegislationRegistry.recordEnactment.selector != bytes4(0));
        assertTrue(IGovernanceRouter.routeAction.selector != bytes4(0));
        assertTrue(IReferendumRegistry.createReferendum.selector != bytes4(0));
        assertTrue(IReferendumRegistry.recordVote.selector != bytes4(0));
        assertTrue(IReferendumPolicy.evaluateOutcome.selector != bytes4(0));
        assertTrue(IReferendumApp.createCitizenLegislationReferendum.selector != bytes4(0));
        assertTrue(IReferendumApp.createCitizenCongressElectionPolicyReferendum.selector != bytes4(0));
        assertTrue(IReferendumApp.createCongressConstitutionalAmendmentReferendum.selector != bytes4(0));
        assertTrue(IReferendumApp.createCongressBudgetApprovalReferendum.selector != bytes4(0));
        assertTrue(IReferendumApp.createCitizenModuleGovernanceReferendum.selector != bytes4(0));
        assertTrue(IReferendumApp.createCongressModuleGovernanceReferendum.selector != bytes4(0));
        assertTrue(IReferendumApp.finalizeReferendum.selector != bytes4(0));
        assertTrue(ICongressElectionPolicy.cycleDuration.selector != bytes4(0));
        assertTrue(ICitizenEligibilityPolicy.isCitizenInGoodStanding.selector != bytes4(0));
        assertTrue(IIdentityRegistry.resolveWalletToPersonId.selector != bytes4(0));
        assertTrue(IStakeRegistry.activeStakeOf.selector != bytes4(0));
        assertTrue(IVotingPowerPolicy.votingPower.selector != bytes4(0));
        assertTrue(IElectorateRegistry.snapshotAt.selector != bytes4(0));
        assertTrue(IElectorateRegistry.snapshotAtCurrentEpoch.selector != bytes4(0));
        assertTrue(IElectorateRegistry.wasEligibleAt.selector != bytes4(0));
    }

    function test_ConstitutionalThreshold_AllowsExactHalfHeadcountWithWeightedSupermajority() public view {
        ReferendumTypes.PolicyOutcome memory outcome = referendumPolicy.evaluateOutcome(
            ReferendumTypes.ReferendumClass.ConstitutionalAmendment,
            ReferendumTypes.ProposalOrigin.Congress,
            650,
            350,
            2,
            2,
            4,
            1_000,
            false
        );

        assertEq(outcome.headcountQuorumRequired, 2);
        assertEq(outcome.quorumRequired, 650);
        assertTrue(outcome.quorumMet);
        assertTrue(outcome.passed);
    }

    function _pairedUpdates(bytes32 firstId, address first, bytes32 secondId, address second)
        private
        view
        returns (GovernanceTypes.ModuleUpdate[] memory updates)
    {
        updates = new GovernanceTypes.ModuleUpdate[](2);
        updates[firstId < secondId ? 0 : 1] =
            GovernanceTypes.ModuleUpdate(firstId, kernel.getModule(firstId), first, first.codehash);
        updates[firstId < secondId ? 1 : 0] =
            GovernanceTypes.ModuleUpdate(secondId, kernel.getModule(secondId), second, second.codehash);
    }

    function _citizenUpdates(uint256 minimum) private returns (GovernanceTypes.ModuleUpdate[] memory) {
        CitizenEligibilityPolicy citizen =
            new CitizenEligibilityPolicy(address(identityRegistry), address(stakeRegistry), minimum);
        VotingPowerPolicy voting = new VotingPowerPolicy(
            address(identityRegistry), address(stakeRegistry), address(citizen), address(electorateRegistry)
        );
        return _pairedUpdates(
            KernelModuleIds.CITIZEN_ELIGIBILITY_POLICY,
            address(citizen),
            KernelModuleIds.VOTING_POWER_POLICY,
            address(voting)
        );
    }

    function _raiseCitizenStakeMinimum() private {
        GovernanceTypes.ModuleUpdate[] memory updates = _citizenUpdates(7_000);
        vm.prank(address(timelock));
        kernel.governanceUpdateModules(updates);
    }

    function test_ImpossibleStakeMinimumRollsBackBothPoliciesAndRebuild() public {
        GovernanceTypes.ModuleUpdate[] memory updates = _citizenUpdates(10_000);
        uint64 epoch = electorateRegistry.epoch();
        vm.expectRevert(ConstitutionKernel.InvalidReferendumConfiguration.selector);
        vm.prank(address(timelock));
        kernel.governanceUpdateModules(updates);
        assertEq(electorateRegistry.epoch(), epoch);
        assertTrue(electorateRegistry.isReady());
        assertEq(kernel.getModule(KernelModuleIds.CITIZEN_ELIGIBILITY_POLICY), address(citizenEligibilityPolicy));
        assertEq(kernel.getModule(KernelModuleIds.VOTING_POWER_POLICY), address(votingPowerPolicy));
    }

    function test_ElectorateCheckpoint_RebuildsAfterCitizenPolicyReplacement() public {
        (uint256 citizenCount, uint256 votingPower) = electorateRegistry.snapshot();
        assertEq(citizenCount, 3);
        assertEq(votingPower, 19_000);

        _raiseCitizenStakeMinimum();

        vm.expectRevert(
            abi.encodeWithSelector(IElectorateRegistry.ElectorateCheckpointIncomplete.selector, 0, 3, uint64(2))
        );
        electorateRegistry.snapshot();

        assertEq(electorateRegistry.rebuild(0, 2), 2);
        vm.expectRevert(
            abi.encodeWithSelector(IElectorateRegistry.ElectorateCheckpointIncomplete.selector, 2, 3, uint64(2))
        );
        electorateRegistry.snapshot();

        assertEq(electorateRegistry.rebuild(2, 10), 3);
        (citizenCount, votingPower) = electorateRegistry.snapshot();
        assertEq(citizenCount, 1);
        assertEq(votingPower, 8_000);
    }

    function test_CreateReferendum_RejectsSnapshotBlockInsideIncompleteElectorateRebuild() public {
        _raiseCitizenStakeMinimum();
        uint48 incompleteBlock = uint48(block.number);
        vm.roll(block.number + 1);

        ReferendumTypes.LegislationProposal memory proposal =
            _defaultProposal("measure-incomplete-roll", "proposal-incomplete-roll", "law-incomplete-roll");
        vm.prank(WALLET_THREE);
        vm.expectRevert(
            abi.encodeWithSelector(
                IElectorateRegistry.ElectorateCurrentEpochUnavailable.selector, incompleteBlock, uint48(0), uint64(2)
            )
        );
        referendumApp.createCitizenLegislationReferendum(proposal);
    }

    function test_CreateReferendum_WaitsUntilBlockAfterPolicyRebuildCompletion() public {
        _raiseCitizenStakeMinimum();
        electorateRegistry.rebuild(0, 10);

        uint48 completionBlock = uint48(block.number);
        ReferendumTypes.LegislationProposal memory proposal =
            _defaultProposal("measure-current-epoch", "proposal-current-epoch", "law-current-epoch");
        vm.prank(WALLET_THREE);
        vm.expectRevert(
            abi.encodeWithSelector(
                IElectorateRegistry.ElectorateCurrentEpochUnavailable.selector,
                completionBlock - 1,
                completionBlock,
                uint64(2)
            )
        );
        referendumApp.createCitizenLegislationReferendum(proposal);

        vm.roll(block.number + 1);
        vm.prank(WALLET_THREE);
        bytes32 referendumId = referendumApp.createCitizenLegislationReferendum(proposal);
        assertEq(referendumRegistry.getReferendum(referendumId).votingPowerSnapshotBlock, completionBlock);
        assertEq(
            referendumRegistry.getReferendum(referendumId).votingPowerPolicy,
            kernel.getModule(KernelModuleIds.VOTING_POWER_POLICY)
        );
    }

    function test_ElectorateReplacement_BlocksMismatchedNewProcessButNotActiveVoting() public {
        ReferendumTypes.LegislationProposal memory activeProposal =
            _defaultProposal("measure-pinned-electorate", "proposal-pinned-electorate", "law-pinned-electorate");
        bytes32 activeReferendumId = _createCitizenReferendum(WALLET_ONE, activeProposal);

        ElectorateRegistry replacementElectorate =
            new ElectorateRegistry(address(kernel), address(identityRegistry), address(stakeRegistry));
        vm.expectRevert(ConstitutionKernel.InvalidReferendumConfiguration.selector);
        vm.prank(address(timelock));
        kernel.governanceUpdateModule(KernelModuleIds.ELECTORATE_REGISTRY, address(replacementElectorate));
        assertEq(kernel.getModule(KernelModuleIds.ELECTORATE_REGISTRY), address(electorateRegistry));

        // Simulate an existing mismatch to exercise the app's own check independently of the kernel.
        vm.mockCall(
            address(kernel),
            abi.encodeCall(kernel.getModule, (KernelModuleIds.ELECTORATE_REGISTRY)),
            abi.encode(address(replacementElectorate))
        );
        ReferendumTypes.LegislationProposal memory newProposal =
            _defaultProposal("measure-mismatched-electorate", "proposal-mismatched-electorate", "law-mismatched");
        vm.prank(WALLET_ONE);
        vm.expectRevert(
            abi.encodeWithSelector(
                IReferendumApp.VotingPowerElectorateMismatch.selector,
                address(votingPowerPolicy),
                address(electorateRegistry),
                address(replacementElectorate)
            )
        );
        referendumApp.createCitizenLegislationReferendum(newProposal);

        vm.prank(WALLET_ONE);
        referendumApp.castVote(activeReferendumId, ReferendumTypes.VoteOption.For);
        assertEq(referendumRegistry.getVoteReceipt(activeReferendumId, PERSON_ONE_ID).weight, 6_000);
        vm.clearMockedCalls();
    }

    function testReplacementReferendumAppCannotUseAnotherLedgerForExistingReceipts() public {
        bytes32 id = _createCitizenReferendum(WALLET_ONE, _defaultProposal("receipt", "proposal", "law"));
        IdentityRegistry other = new IdentityRegistry(address(kernel));
        ReferendumApp replacement = new ReferendumApp(
            address(other),
            address(legislationRegistry),
            address(referendumRegistry),
            address(referendumPolicy),
            address(router),
            address(votingPowerPolicy)
        );
        GovernanceTypes.ModuleUpdate[] memory updates = _pairedUpdates(
            KernelModuleIds.REFERENDUM_APP,
            address(replacement),
            KernelModuleIds.REFERENDUM_REGISTRY_AUTHORITY,
            address(replacement)
        );
        vm.expectRevert(ConstitutionKernel.InvalidReferendumConfiguration.selector);
        vm.prank(address(timelock));
        kernel.governanceUpdateModules(updates);
        assertEq(kernel.getModule(KernelModuleIds.REFERENDUM_APP), address(referendumApp));
        assertEq(kernel.getModule(KernelModuleIds.REFERENDUM_REGISTRY_AUTHORITY), address(referendumApp));
        vm.expectRevert(abi.encodeWithSelector(VotingPowerPolicy.InvalidRegistry.selector, address(other)));
        vm.prank(WALLET_ONE);
        replacement.castVote(id, ReferendumTypes.VoteOption.For);
        assertFalse(referendumRegistry.hasVoted(id, PERSON_ONE_ID));
    }

    function testOpenReferendumKeepsReceiptsAndBlocksFinalizationDuringIdentityCutover() public {
        ReferendumTypes.LegislationProposal memory proposal = _defaultProposal("maintained-source", "proposal", "law");
        bytes32 referendumId = _createCitizenReferendum(WALLET_ONE, proposal);
        vm.prank(WALLET_ONE);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.For);

        IdentityRegistry next = new IdentityRegistry(address(kernel));
        vm.expectRevert(ConstitutionKernel.InvalidReferendumConfiguration.selector);
        vm.prank(address(timelock));
        kernel.governanceUpdateModule(KernelModuleIds.IDENTITY_REGISTRY, address(next));
        assertEq(kernel.getModule(KernelModuleIds.IDENTITY_REGISTRY), address(identityRegistry));
        vm.mockCall(
            address(kernel),
            abi.encodeCall(kernel.getModule, (KernelModuleIds.IDENTITY_REGISTRY)),
            abi.encode(address(next))
        );
        vm.expectRevert(abi.encodeWithSelector(VotingPowerPolicy.InvalidRegistry.selector, address(identityRegistry)));
        vm.prank(WALLET_TWO);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.For);
        assertFalse(referendumRegistry.hasVoted(referendumId, PERSON_TWO_ID));
        assertEq(referendumRegistry.getVoteReceipt(referendumId, PERSON_ONE_ID).weight, 6_000);

        vm.clearMockedCalls();
        vm.prank(WALLET_TWO);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.For);
        vm.warp(proposal.endTime);
        vm.mockCall(
            address(citizenEligibilityPolicy),
            abi.encodeCall(citizenEligibilityPolicy.electorateConfigurationValid, ()),
            abi.encode(false)
        );
        vm.expectRevert(
            abi.encodeWithSelector(VotingPowerPolicy.InvalidPolicy.selector, address(citizenEligibilityPolicy))
        );
        referendumRegistry.certifyClosedVoting(referendumId);
        assertFalse(referendumRegistry.closedVotingCertified(referendumId));
        vm.expectRevert(
            abi.encodeWithSelector(VotingPowerPolicy.InvalidPolicy.selector, address(citizenEligibilityPolicy))
        );
        referendumApp.finalizeReferendum(referendumId);
        assertEq(
            uint8(referendumRegistry.getReferendum(referendumId).status), uint8(ReferendumTypes.ReferendumStatus.Active)
        );
        vm.clearMockedCalls();
        referendumApp.finalizeReferendum(referendumId);
        assertEq(
            uint8(referendumRegistry.getReferendum(referendumId).status),
            uint8(ReferendumTypes.ReferendumStatus.Succeeded)
        );
    }

    function test_ElectorateCheckpoint_RejectsUnknownPermissionlessSync() public {
        bytes32 unknownPersonId = keccak256("not-an-identity");
        vm.expectRevert(abi.encodeWithSelector(IElectorateRegistry.UnknownElectoratePerson.selector, unknownPersonId));
        electorateRegistry.syncPerson(unknownPersonId);

        (uint256 citizenCount, uint256 votingPower) = electorateRegistry.snapshot();
        assertEq(citizenCount, 3);
        assertEq(votingPower, 19_000);
    }

    function test_CreateReferendum_StoresCitizenProposalPathAndMetadata() public {
        ReferendumTypes.LegislationProposal memory proposal = _defaultProposal("measure-1", "proposal-1", "law-1");

        vm.prank(WALLET_ONE);
        bytes32 referendumId = referendumApp.createCitizenLegislationReferendum(proposal);

        ReferendumTypes.ReferendumRecord memory referendumRecord = referendumRegistry.getReferendum(referendumId);
        _assertCreatedReferendum(referendumId, referendumRecord, proposal, PERSON_ONE_ID);
        assertEq(referendumRecord.votingPowerSnapshotBlock, block.number - 1);
        assertEq(referendumRecord.referendumPolicy, address(referendumPolicy));
        assertEq(referendumRecord.votingPowerPolicy, address(votingPowerPolicy));

        (address policy, uint48 snapshotBlock) = referendumRegistry.getVotingContext(referendumId);
        assertEq(policy, referendumRecord.votingPowerPolicy);
        assertEq(snapshotBlock, referendumRecord.votingPowerSnapshotBlock);
    }

    function test_CastVote_RejectsUnknownReferendum() public {
        bytes32 unknownId = keccak256("unknown-referendum");
        vm.expectRevert(abi.encodeWithSelector(IReferendumRegistry.ReferendumNotFound.selector, unknownId));
        vm.prank(WALLET_ONE);
        referendumApp.castVote(unknownId, ReferendumTypes.VoteOption.For);
    }

    function test_CreateReferendum_RejectsOverflowingAdoptionScheduleBeforeRecordingVotes() public {
        ReferendumTypes.LegislationProposal memory proposal =
            _defaultProposal("overflow-measure", "overflow-proposal", "overflow-law");
        proposal.endTime = type(uint64).max;
        vm.prank(WALLET_ONE);
        vm.expectRevert(
            abi.encodeWithSelector(
                IReferendumRegistry.InvalidAdoptionSchedule.selector, proposal.endTime, proposal.adoptionDelay
            )
        );
        referendumApp.createCitizenLegislationReferendum(proposal);

        // The longest duration that fits still passes.
        proposal.endTime = type(uint64).max - proposal.adoptionDelay;
        vm.prank(WALLET_ONE);
        bytes32 referendumId = referendumApp.createCitizenLegislationReferendum(proposal);
        assertEq(referendumRegistry.getReferendum(referendumId).endTime, proposal.endTime);
    }

    function test_CreateReferendum_TransfersProposalFeeToTreasury() public {
        uint256 proposalFee = 1 ether;
        ReferendumPolicy feePolicy = new ReferendumPolicy(
            address(citizenEligibilityPolicy),
            address(votingPowerPolicy),
            address(congressAuthority),
            address(llmToken),
            proposalFee,
            0,
            CITIZEN_QUORUM,
            CONGRESS_QUORUM,
            CITIZEN_PROPOSAL_BOND,
            CONSTITUTIONAL_FOR_VOTER_QUORUM,
            CONSTITUTIONAL_FOR_STAKE_BPS
        );
        vm.prank(address(timelock));
        kernel.governanceUpdateModule(KernelModuleIds.REFERENDUM_POLICY, address(feePolicy));

        ReferendumTypes.LegislationProposal memory proposal = _defaultProposal("measure-fee", "proposal-fee", "law-fee");
        uint256 treasuryBalanceBefore = llmToken.balanceOf(address(treasuryVault));

        llmToken.mint(WALLET_ONE, proposalFee);
        vm.prank(WALLET_ONE);
        llmToken.approve(address(referendumApp), proposalFee);
        vm.prank(WALLET_ONE);
        bytes32 referendumId = referendumApp.createCitizenLegislationReferendum(proposal);

        assertEq(llmToken.balanceOf(address(treasuryVault)), treasuryBalanceBefore + proposalFee);
        assertEq(llmToken.balanceOf(WALLET_ONE), 0);
        ReferendumTypes.ReferendumRecord memory referendumRecord = referendumRegistry.getReferendum(referendumId);
        _assertCreatedReferendum(referendumId, referendumRecord, proposal, PERSON_ONE_ID);
    }

    function test_CreateReferendum_RejectsInvalidCongressProposalOrigin() public {
        ReferendumTypes.LegislationProposal memory proposal = _defaultProposal("measure-2", "proposal-2", "law-2");

        vm.prank(WALLET_ONE);
        vm.expectRevert(
            abi.encodeWithSelector(
                IReferendumApp.InvalidProposerOrigin.selector, WALLET_ONE, ReferendumTypes.ProposalOrigin.Congress
            )
        );
        referendumApp.createCongressLegislationReferendum(proposal);
    }

    function test_CreateCongressConstitutionalReferendum_UsesDedicatedClass() public {
        ReferendumTypes.LegislationProposal memory proposal =
            _constitutionalProposal("measure-2b", "proposal-2b", "constitution-2b");
        congressAuthority.setMember(WALLET_TWO, true);

        vm.prank(WALLET_TWO);
        bytes32 referendumId = referendumApp.createCongressConstitutionalAmendmentReferendum(proposal);

        ReferendumTypes.ReferendumRecord memory referendumRecord = referendumRegistry.getReferendum(referendumId);
        assertEq(
            uint256(referendumRecord.referendumClass), uint256(ReferendumTypes.ReferendumClass.ConstitutionalAmendment)
        );
        assertEq(uint256(referendumRecord.proposalOrigin), uint256(ReferendumTypes.ProposalOrigin.Congress));
        assertEq(referendumRecord.proposerReference, bytes32(uint256(uint160(WALLET_TWO))));
    }

    function test_ConstitutionalAmendmentIgnoresPendingSenateVetoThroughEnactment() public {
        ReferendumTypes.LegislationProposal memory proposal =
            _constitutionalProposal("amendment", "amendment-proposal", "amendment-text");
        congressAuthority.setMember(WALLET_TWO, true);
        vm.prank(WALLET_TWO);
        bytes32 id = referendumApp.createCongressConstitutionalAmendmentReferendum(proposal);

        vm.prank(address(mockSenateApp));
        vm.expectRevert(abi.encodeWithSelector(IReferendumApp.InvalidReferendumCancellation.selector, id));
        referendumApp.cancelReferendumBySenate(id);
        mockSenateApp.openReferendumVeto(id, proposal.endTime);

        vm.prank(WALLET_ONE);
        referendumApp.castVote(id, ReferendumTypes.VoteOption.For);
        vm.prank(WALLET_THREE);
        referendumApp.castVote(id, ReferendumTypes.VoteOption.For);
        vm.warp(proposal.endTime);
        referendumApp.finalizeReferendum(id);

        bytes32 actionId = referendumRegistry.getReferendumResult(id).enactmentActionId;
        vm.prank(address(mockSenateApp));
        vm.expectRevert(
            abi.encodeWithSelector(IGovernanceRouter.UnauthorizedGovernanceOrigin.selector, address(mockSenateApp))
        );
        router.cancelAction(actionId);
        vm.warp(timelock.getAction(actionId).earliestExecutionTime);
        timelock.executeAction(actionId);
        assertTrue(legislationRegistry.legislationExists(proposal.proposedMeasureId));
    }

    function test_CreateCongressConstitutionalReferendum_RevertsForEmergencySchedule() public {
        ReferendumTypes.LegislationProposal memory proposal =
            _constitutionalProposal("measure-2c", "proposal-2c", "constitution-2c");
        proposal.endTime = uint64(block.timestamp + 3 days);
        proposal.adoptionDelay = 0;
        proposal.emergency = true;
        congressAuthority.setMember(WALLET_TWO, true);

        vm.prank(WALLET_TWO);
        vm.expectRevert(
            abi.encodeWithSelector(
                IReferendumApp.InvalidEmergencyReferendumClass.selector,
                ReferendumTypes.ReferendumClass.ConstitutionalAmendment
            )
        );
        referendumApp.createCongressConstitutionalAmendmentReferendum(proposal);
    }

    function test_VoteAndFinalize_SucceedsWhenQuorumAndPassConditionsAreMet() public {
        ReferendumTypes.LegislationProposal memory proposal = _defaultProposal("measure-3", "proposal-3", "law-3");
        bytes32 referendumId = _createCitizenReferendum(WALLET_ONE, proposal);

        vm.prank(WALLET_ONE);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.For);

        vm.prank(WALLET_TWO);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.For);

        vm.warp(proposal.endTime);
        referendumApp.finalizeReferendum(referendumId);

        _assertReferendumOutcome(
            referendumId,
            ExpectedReferendumOutcome({
                status: ReferendumTypes.ReferendumStatus.Succeeded,
                measureId: proposal.proposedMeasureId,
                forVotes: 11_000,
                againstVotes: 0,
                forVoterCount: 2,
                againstVoterCount: 0,
                turnout: 11_000,
                quorumRequired: CITIZEN_QUORUM,
                headcountQuorumRequired: 0,
                electorateVotingPower: 0,
                quorumMet: true,
                passed: true
            })
        );

        ReferendumTypes.ReferendumResult memory referendumResult = referendumRegistry.getReferendumResult(referendumId);
        assertFalse(legislationRegistry.legislationExists(proposal.proposedMeasureId));
        assertTrue(referendumResult.enactmentActionId != bytes32(0));
        assertEq(
            uint256(timelock.getActionState(referendumResult.enactmentActionId)),
            uint256(GovernanceTypes.ActionState.Queued)
        );

        GovernanceTypes.ActionRecord memory actionRecord = timelock.getAction(referendumResult.enactmentActionId);
        vm.warp(actionRecord.earliestExecutionTime);
        timelock.executeAction(referendumResult.enactmentActionId);

        LegislationTypes.LegislationRecord memory legislationRecord =
            legislationRegistry.getLegislationRecord(proposal.proposedMeasureId);
        _assertLegislationRecord(legislationRecord, proposal, referendumId, PERSON_ONE_ID);
    }

    function test_ReferendumWeightCannotBeReusedAfterStakeTransfer() public {
        ReferendumTypes.LegislationProposal memory proposal =
            _defaultProposal("measure-snapshot", "proposal-snapshot", "law-snapshot");
        bytes32 referendumId = _createCitizenReferendum(WALLET_ONE, proposal);

        vm.prank(WALLET_ONE);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.For);

        vm.roll(block.number + 1);
        vm.prank(address(stakeAuthority));
        stakeRegistry.transferActiveStake(PERSON_ONE_ID, PERSON_TWO_ID, 1_000);

        vm.prank(WALLET_TWO);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.For);

        assertEq(referendumRegistry.getVoteReceipt(referendumId, PERSON_ONE_ID).weight, 6_000);
        assertEq(referendumRegistry.getVoteReceipt(referendumId, PERSON_TWO_ID).weight, 5_000);
        assertEq(referendumRegistry.getReferendum(referendumId).forVotes, 11_000);
    }

    function test_ConstitutionalSnapshot_RejectsPreStakedCitizenAddedAfterCreation() public {
        IdentityTypes.IdentityRecordInput memory input = _defaultIdentityInput();
        input.citizenshipStatus = IdentityTypes.CitizenshipStatus.EResident;
        _setIdentityRecord(PERSON_FOUR_ID, input);
        _setWalletLink(PERSON_FOUR_ID, WALLET_FOUR, IdentityTypes.WalletLinkStatus.Active);
        _increaseStake(PERSON_FOUR_ID, 9_000);

        vm.roll(block.number + 1);
        ReferendumTypes.LegislationProposal memory proposal =
            _constitutionalProposal("measure-historical-roll", "proposal-historical-roll", "constitution-roll");
        congressAuthority.setMember(WALLET_ONE, true);
        vm.prank(WALLET_ONE);
        bytes32 referendumId = referendumApp.createCongressConstitutionalAmendmentReferendum(proposal);

        ReferendumTypes.ReferendumRecord memory record = referendumRegistry.getReferendum(referendumId);
        assertEq(record.electorateHeadcountSnapshot, 3);
        assertEq(record.electorateVotingPowerSnapshot, 19_000);

        vm.roll(block.number + 1);
        input.citizenshipStatus = IdentityTypes.CitizenshipStatus.Citizen;
        _setIdentityRecord(PERSON_FOUR_ID, input);
        assertTrue(citizenEligibilityPolicy.isCitizenInGoodStanding(WALLET_FOUR));

        vm.prank(WALLET_FOUR);
        vm.expectRevert(abi.encodeWithSelector(IReferendumApp.NoVotingPower.selector, WALLET_FOUR));
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.For);
    }

    function test_ActiveReferendumKeepsItsStartingPolicyAfterKernelReplacement() public {
        ReferendumTypes.LegislationProposal memory proposal =
            _defaultProposal("measure-policy-snapshot", "proposal-policy-snapshot", "law-policy-snapshot");
        bytes32 referendumId = _createCitizenReferendum(WALLET_ONE, proposal);

        ReferendumPolicy replacementPolicy = new ReferendumPolicy(
            address(citizenEligibilityPolicy),
            address(votingPowerPolicy),
            address(congressAuthority),
            address(llmToken),
            0,
            0,
            1_000_000,
            1_000_000,
            CITIZEN_PROPOSAL_BOND,
            CONSTITUTIONAL_FOR_VOTER_QUORUM,
            CONSTITUTIONAL_FOR_STAKE_BPS
        );
        vm.prank(address(timelock));
        kernel.governanceUpdateModule(KernelModuleIds.REFERENDUM_POLICY, address(replacementPolicy));

        vm.prank(WALLET_ONE);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.For);
        vm.prank(WALLET_TWO);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.For);
        vm.warp(proposal.endTime);
        referendumApp.finalizeReferendum(referendumId);

        ReferendumTypes.ReferendumRecord memory record = referendumRegistry.getReferendum(referendumId);
        assertEq(record.referendumPolicy, address(referendumPolicy));
        assertEq(uint256(record.status), uint256(ReferendumTypes.ReferendumStatus.Succeeded));
        assertTrue(referendumRegistry.getReferendumResult(referendumId).passed);

        GovernanceTypes.ActionRecord memory actionRecord = timelock.getAction(record.enactmentActionId);
        assertEq(
            actionRecord.policyReference,
            keccak256(
                abi.encode(
                    record.referendumPolicy,
                    record.votingPowerPolicy,
                    record.votingPowerSnapshotBlock,
                    record.referendumClass,
                    record.proposalOrigin,
                    record.legislationTier,
                    record.targetModule,
                    record.proposedModuleAddress,
                    record.registerNewModule
                )
            )
        );
    }

    function test_CongressElectionPolicyReferendum_QueuesAndExecutesPolicyPointerUpdate() public {
        CongressElectionPolicy newPolicy = _deployCongressElectionPolicy(7 days);
        ReferendumTypes.CongressElectionPolicyProposal memory proposal = ReferendumTypes.CongressElectionPolicyProposal({
            proposalMetadataHash: keccak256("proposal-election-policy"),
            proposalId: keccak256("change-election-cycle-duration"),
            newPolicy: address(newPolicy),
            startTime: uint64(block.timestamp),
            endTime: uint64(block.timestamp + MINIMUM_VOTING_DURATION),
            adoptionDelay: STANDARD_ADOPTION_DELAY
        });

        vm.prank(WALLET_ONE);
        bytes32 referendumId = referendumApp.createCitizenCongressElectionPolicyReferendum(proposal);

        ReferendumTypes.ReferendumRecord memory referendumRecord = referendumRegistry.getReferendum(referendumId);
        assertEq(
            uint256(referendumRecord.referendumClass), uint256(ReferendumTypes.ReferendumClass.CongressElectionPolicy)
        );
        assertEq(referendumRecord.targetModule, KernelModuleIds.CONGRESS_ELECTION_POLICY);
        assertEq(referendumRecord.proposedModuleAddress, address(newPolicy));

        vm.prank(WALLET_ONE);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.For);
        vm.prank(WALLET_THREE);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.For);

        vm.warp(proposal.endTime);
        referendumApp.finalizeReferendum(referendumId);

        ReferendumTypes.ReferendumResult memory result = referendumRegistry.getReferendumResult(referendumId);
        assertTrue(result.passed);
        assertTrue(result.enactmentActionId != bytes32(0));

        GovernanceTypes.ActionRecord memory actionRecord = timelock.getAction(result.enactmentActionId);
        assertEq(uint256(actionRecord.actionType), uint256(GovernanceTypes.ActionType.ModulePointerUpdate));
        assertEq(actionRecord.targetModule, KernelModuleIds.CONGRESS_ELECTION_POLICY);

        vm.warp(actionRecord.earliestExecutionTime);
        timelock.executeAction(result.enactmentActionId);

        assertEq(kernel.getModule(KernelModuleIds.CONGRESS_ELECTION_POLICY), address(newPolicy));
        assertEq(
            ICongressElectionPolicy(kernel.getModule(KernelModuleIds.CONGRESS_ELECTION_POLICY)).cycleDuration(), 7 days
        );
    }

    function test_FullCongressElectionPolicyReplacement_UsesConstitutionalModulePath() public {
        CongressElectionPolicy newPolicy = new CongressElectionPolicy(
            address(candidateEligibilityPolicy),
            address(votingPowerPolicy),
            5,
            2,
            7,
            CANDIDATE_BOND_REQUIREMENT,
            MINIMUM_NOMINATION_DURATION,
            MINIMUM_ELECTION_VOTING_DURATION,
            MAX_SCHEDULE_LEAD_TIME,
            60 days
        );
        ReferendumTypes.ModuleGovernanceProposal memory proposal = _defaultModuleGovernanceProposal(
            "proposal-replace-full-election-policy",
            "module-replace-full-election-policy",
            KernelModuleIds.CONGRESS_ELECTION_POLICY,
            address(newPolicy),
            false
        );

        vm.prank(WALLET_ONE);
        bytes32 referendumId = referendumApp.createCitizenModuleGovernanceReferendum(proposal);
        ReferendumTypes.ReferendumRecord memory referendumRecord = referendumRegistry.getReferendum(referendumId);
        assertTrue(referendumRecord.requiresSupermajority);

        vm.prank(WALLET_ONE);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.For);
        vm.prank(WALLET_TWO);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.For);
        vm.prank(WALLET_THREE);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.For);

        vm.warp(proposal.endTime);
        referendumApp.finalizeReferendum(referendumId);
        ReferendumTypes.ReferendumResult memory result = referendumRegistry.getReferendumResult(referendumId);
        vm.warp(timelock.getAction(result.enactmentActionId).earliestExecutionTime);
        timelock.executeAction(result.enactmentActionId);

        ICongressElectionPolicy installed =
            ICongressElectionPolicy(kernel.getModule(KernelModuleIds.CONGRESS_ELECTION_POLICY));
        assertEq(installed.seatCount(), 5);
        assertEq(installed.cycleDuration(), 60 days);
    }

    function test_ModuleGovernanceReferendum_QueuesAndExecutesModuleRegistration() public {
        bytes32 spaceshipRegistry = keccak256("registry.spaceship");
        MockModule newModule = new MockModule(keccak256("spaceship-registry"));
        ReferendumTypes.ModuleGovernanceProposal memory proposal = _defaultModuleGovernanceProposal(
            "proposal-register-spaceship", "module-register-spaceship", spaceshipRegistry, address(newModule), true
        );

        vm.prank(WALLET_ONE);
        bytes32 referendumId = referendumApp.createCitizenModuleGovernanceReferendum(proposal);

        ReferendumTypes.ReferendumRecord memory referendumRecord = referendumRegistry.getReferendum(referendumId);
        assertEq(uint256(referendumRecord.referendumClass), uint256(ReferendumTypes.ReferendumClass.ModuleGovernance));
        assertEq(referendumRecord.targetModule, spaceshipRegistry);
        assertEq(referendumRecord.proposedModuleAddress, address(newModule));
        assertTrue(referendumRecord.registerNewModule);

        vm.prank(WALLET_ONE);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.For);
        vm.prank(WALLET_THREE);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.For);

        vm.warp(proposal.endTime);
        referendumApp.finalizeReferendum(referendumId);

        ReferendumTypes.ReferendumResult memory result = referendumRegistry.getReferendumResult(referendumId);
        assertTrue(result.passed);

        GovernanceTypes.ActionRecord memory actionRecord = timelock.getAction(result.enactmentActionId);
        assertEq(uint256(actionRecord.actionType), uint256(GovernanceTypes.ActionType.ModuleRegistration));
        assertEq(actionRecord.targetModule, spaceshipRegistry);

        vm.warp(actionRecord.earliestExecutionTime);
        timelock.executeAction(result.enactmentActionId);

        assertEq(kernel.getModule(spaceshipRegistry), address(newModule));
    }

    function test_UnclassifiedExtensionCanBeRepointedUnderDoubleThreshold() public {
        bytes32 extensionId = keccak256("extension.future-workflow");
        MockModule firstModule = new MockModule(keccak256("future-workflow-v1"));
        MockModule replacement = new MockModule(keccak256("future-workflow-v2"));
        vm.prank(address(timelock));
        kernel.governanceRegisterModule(extensionId, address(firstModule));

        ReferendumTypes.ModuleGovernanceProposal memory proposal = _defaultModuleGovernanceProposal(
            "proposal-replace-extension", "module-replace-extension", extensionId, address(replacement), false
        );
        vm.prank(WALLET_ONE);
        bytes32 referendumId = referendumApp.createCitizenModuleGovernanceReferendum(proposal);
        assertTrue(referendumRegistry.getReferendum(referendumId).requiresSupermajority);

        vm.prank(WALLET_ONE);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.For);
        vm.prank(WALLET_TWO);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.For);
        vm.prank(WALLET_THREE);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.For);

        vm.warp(proposal.endTime);
        referendumApp.finalizeReferendum(referendumId);
        bytes32 actionId = referendumRegistry.getReferendumResult(referendumId).enactmentActionId;
        vm.warp(timelock.getAction(actionId).earliestExecutionTime);
        timelock.executeAction(actionId);

        assertEq(kernel.getModule(extensionId), address(replacement));
    }

    function test_ModuleGovernanceReferendum_QueuesAndExecutesModulePointerUpdate() public {
        congressAuthority.setMember(WALLET_TWO, true);
        MockModule replacementTreasuryPolicy = new MockModule(keccak256("replacement-treasury-policy"));
        ReferendumTypes.ModuleGovernanceProposal memory proposal = _defaultModuleGovernanceProposal(
            "proposal-replace-treasury-policy",
            "module-replace-treasury-policy",
            KernelModuleIds.TREASURY_SPENDING_POLICY,
            address(replacementTreasuryPolicy),
            false
        );

        vm.prank(WALLET_TWO);
        bytes32 referendumId = referendumApp.createCongressModuleGovernanceReferendum(proposal);

        vm.prank(WALLET_ONE);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.For);
        vm.prank(WALLET_THREE);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.For);

        vm.warp(proposal.endTime);
        referendumApp.finalizeReferendum(referendumId);

        ReferendumTypes.ReferendumResult memory result = referendumRegistry.getReferendumResult(referendumId);
        GovernanceTypes.ActionRecord memory actionRecord = timelock.getAction(result.enactmentActionId);
        assertEq(uint256(actionRecord.actionType), uint256(GovernanceTypes.ActionType.ModulePointerUpdate));
        assertEq(actionRecord.targetModule, KernelModuleIds.TREASURY_SPENDING_POLICY);

        vm.warp(actionRecord.earliestExecutionTime);
        timelock.executeAction(result.enactmentActionId);

        assertEq(kernel.getModule(KernelModuleIds.TREASURY_SPENDING_POLICY), address(replacementTreasuryPolicy));
    }

    function test_SensitiveModuleGovernanceReferendum_TakesSnapshotAndFailsWithoutSupermajority() public {
        MockModule replacementVotingPolicy = new MockModule(keccak256("replacement-voting-policy"));
        ReferendumTypes.ModuleGovernanceProposal memory proposal = _defaultModuleGovernanceProposal(
            "proposal-repoint-voting-policy",
            "module-repoint-voting-policy",
            KernelModuleIds.VOTING_POWER_POLICY,
            address(replacementVotingPolicy),
            false
        );

        vm.prank(WALLET_ONE);
        bytes32 referendumId = referendumApp.createCitizenModuleGovernanceReferendum(proposal);

        // A rule-defining `policy.*` target flags the supermajority path and snapshots the electorate.
        ReferendumTypes.ReferendumRecord memory referendumRecord = referendumRegistry.getReferendum(referendumId);
        assertTrue(referendumRecord.requiresSupermajority);
        assertEq(referendumRecord.electorateHeadcountSnapshot, 3);
        assertEq(referendumRecord.electorateVotingPowerSnapshot, 19_000);

        // 11_000 For / 8_000 Against of 19_000 cast clears the ordinary absolute quorum (For > Against and
        // turnout >= CITIZEN_QUORUM) but is only ~58% of cast, below the 65% supermajority threshold.
        vm.prank(WALLET_ONE);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.For);
        vm.prank(WALLET_TWO);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.For);
        vm.prank(WALLET_THREE);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.Against);

        vm.warp(proposal.endTime);
        referendumApp.finalizeReferendum(referendumId);

        ReferendumTypes.ReferendumResult memory result = referendumRegistry.getReferendumResult(referendumId);
        assertEq(result.forVotes, 11_000);
        assertEq(result.againstVotes, 8_000);
        assertGe(result.turnout, CITIZEN_QUORUM);
        assertGt(result.forVotes, result.againstVotes);
        assertEq(result.headcountQuorumRequired, 2);
        assertEq(result.quorumRequired, 12_350);
        assertFalse(result.quorumMet);
        assertFalse(result.passed);

        ReferendumTypes.ReferendumRecord memory finalizedRecord = referendumRegistry.getReferendum(referendumId);
        assertEq(uint256(finalizedRecord.status), uint256(ReferendumTypes.ReferendumStatus.Defeated));
        assertEq(result.enactmentActionId, bytes32(0));
        assertEq(kernel.getModule(KernelModuleIds.VOTING_POWER_POLICY), address(votingPowerPolicy));
    }

    function test_SensitiveModuleGovernanceReferendum_PassesUnderDoubleThresholdAndExecutesRepoint() public {
        MockModule replacementStakeAuthority = new MockModule(keccak256("replacement-stake-authority"));
        ReferendumTypes.ModuleGovernanceProposal memory proposal = _defaultModuleGovernanceProposal(
            "proposal-repoint-stake-authority",
            "module-repoint-stake-authority",
            KernelModuleIds.STAKE_REGISTRY_AUTHORITY,
            address(replacementStakeAuthority),
            false
        );

        vm.prank(WALLET_ONE);
        bytes32 referendumId = referendumApp.createCitizenModuleGovernanceReferendum(proposal);

        // A rule-defining `authority.*` target likewise flags the supermajority path and snapshots.
        ReferendumTypes.ReferendumRecord memory referendumRecord = referendumRegistry.getReferendum(referendumId);
        assertTrue(referendumRecord.requiresSupermajority);
        assertEq(referendumRecord.electorateHeadcountSnapshot, 3);
        assertEq(referendumRecord.electorateVotingPowerSnapshot, 19_000);

        // All three citizens vote For with a combined weight of 19,000.
        vm.prank(WALLET_ONE);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.For);
        vm.prank(WALLET_TWO);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.For);
        vm.prank(WALLET_THREE);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.For);

        vm.warp(proposal.endTime);
        referendumApp.finalizeReferendum(referendumId);

        ReferendumTypes.ReferendumResult memory result = referendumRegistry.getReferendumResult(referendumId);
        assertEq(result.headcountQuorumRequired, 2);
        assertEq(result.quorumRequired, 12_350);
        assertEq(result.electorateVotingPower, 19_000);
        assertTrue(result.quorumMet);
        assertTrue(result.passed);

        GovernanceTypes.ActionRecord memory actionRecord = timelock.getAction(result.enactmentActionId);
        assertEq(uint256(actionRecord.actionType), uint256(GovernanceTypes.ActionType.ModulePointerUpdate));
        assertEq(actionRecord.targetModule, KernelModuleIds.STAKE_REGISTRY_AUTHORITY);

        vm.warp(actionRecord.earliestExecutionTime);
        timelock.executeAction(result.enactmentActionId);

        assertEq(kernel.getModule(KernelModuleIds.STAKE_REGISTRY_AUTHORITY), address(replacementStakeAuthority));
    }

    function test_RouterOriginReplacement_RequiresConstitutionalThreshold() public {
        MockModule replacementSenateApp = new MockModule(keccak256("replacement-senate-app"));
        ReferendumTypes.ModuleGovernanceProposal memory proposal = _defaultModuleGovernanceProposal(
            "proposal-repoint-senate-app",
            "module-repoint-senate-app",
            KernelModuleIds.SENATE_APP,
            address(replacementSenateApp),
            false
        );

        vm.prank(WALLET_ONE);
        bytes32 referendumId = referendumApp.createCitizenModuleGovernanceReferendum(proposal);

        // A router origin can submit every supported typed action, so replacing one must clear the same constitutional
        // threshold as replacing a policy, authority, or state module.
        ReferendumTypes.ReferendumRecord memory referendumRecord = referendumRegistry.getReferendum(referendumId);
        assertTrue(referendumRecord.requiresSupermajority);
        assertEq(referendumRecord.electorateHeadcountSnapshot, 3);
        assertEq(referendumRecord.electorateVotingPowerSnapshot, 19_000);

        // The incumbent Senate cannot directly cancel or fabricate a pending veto against its own replacement.
        vm.prank(address(mockSenateApp));
        vm.expectRevert(abi.encodeWithSelector(IReferendumApp.InvalidReferendumCancellation.selector, referendumId));
        referendumApp.cancelReferendumBySenate(referendumId);
        mockSenateApp.openReferendumVeto(referendumId, proposal.endTime);

        // The 11_000-of-19_000 (~58%) supporting tally clears ordinary quorum but not the 65% constitutional threshold.
        vm.prank(WALLET_ONE);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.For);
        vm.prank(WALLET_TWO);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.For);
        vm.prank(WALLET_THREE);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.Against);

        vm.warp(proposal.endTime);
        referendumApp.finalizeReferendum(referendumId);

        ReferendumTypes.ReferendumResult memory result = referendumRegistry.getReferendumResult(referendumId);
        assertEq(result.quorumRequired, 12_350);
        assertEq(result.headcountQuorumRequired, 2);
        assertEq(result.electorateVotingPower, 19_000);
        assertFalse(result.quorumMet);
        assertFalse(result.passed);
        assertEq(result.enactmentActionId, bytes32(0));
        assertEq(kernel.getModule(KernelModuleIds.SENATE_APP), address(mockSenateApp));
    }

    function test_ImplicitOfficeAuthoritiesRequireConstitutionalThreshold() public {
        bytes32[2] memory moduleIds = [KernelModuleIds.DECISION_APP, KernelModuleIds.CABINET_APP];
        congressAuthority.setMember(WALLET_TWO, true);
        for (uint256 index = 0; index < moduleIds.length; ++index) {
            MockModule currentApp = new MockModule(moduleIds[index]);
            MockModule replacementApp = new MockModule(keccak256(abi.encode(moduleIds[index], "replacement")));
            vm.prank(address(timelock));
            kernel.governanceRegisterModule(moduleIds[index], address(currentApp));
            ReferendumTypes.ModuleGovernanceProposal memory proposal = _defaultModuleGovernanceProposal(
                "roles-authority", "roles-authority", moduleIds[index], address(replacementApp), false
            );
            vm.prank(WALLET_TWO);
            bytes32 referendumId = referendumApp.createCongressModuleGovernanceReferendum(proposal);
            assertTrue(referendumRegistry.getReferendum(referendumId).requiresSupermajority);
            vm.prank(WALLET_THREE);
            referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.For);
            vm.warp(proposal.endTime);
            referendumApp.finalizeReferendum(referendumId);
            ReferendumTypes.ReferendumResult memory result = referendumRegistry.getReferendumResult(referendumId);
            assertFalse(result.passed);
            assertEq(result.headcountQuorumRequired, 2);
            assertEq(result.enactmentActionId, bytes32(0));
            assertEq(kernel.getModule(moduleIds[index]), address(currentApp));
        }
    }

    function test_BoundedNonOriginAppReplacement_StaysAtOrdinaryThreshold() public {
        MockModule currentApp = new MockModule(keccak256("current-company-app"));
        MockModule replacementApp = new MockModule(keccak256("replacement-company-app"));
        vm.prank(address(timelock));
        kernel.governanceRegisterModule(KernelModuleIds.COMPANY_REGISTRY_APP, address(currentApp));

        ReferendumTypes.ModuleGovernanceProposal memory proposal = _defaultModuleGovernanceProposal(
            "proposal-repoint-company-app",
            "module-repoint-company-app",
            KernelModuleIds.COMPANY_REGISTRY_APP,
            address(replacementApp),
            false
        );
        vm.prank(WALLET_ONE);
        bytes32 referendumId = referendumApp.createCitizenModuleGovernanceReferendum(proposal);

        ReferendumTypes.ReferendumRecord memory referendumRecord = referendumRegistry.getReferendum(referendumId);
        assertFalse(referendumRecord.requiresSupermajority);
        assertEq(referendumRecord.electorateHeadcountSnapshot, 0);
        assertEq(referendumRecord.electorateVotingPowerSnapshot, 0);

        vm.prank(WALLET_ONE);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.For);
        vm.prank(WALLET_TWO);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.For);
        vm.prank(WALLET_THREE);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.Against);

        vm.warp(proposal.endTime);
        referendumApp.finalizeReferendum(referendumId);
        ReferendumTypes.ReferendumResult memory result = referendumRegistry.getReferendumResult(referendumId);
        assertTrue(result.quorumMet);
        assertTrue(result.passed);

        GovernanceTypes.ActionRecord memory actionRecord = timelock.getAction(result.enactmentActionId);
        vm.warp(actionRecord.earliestExecutionTime);
        timelock.executeAction(result.enactmentActionId);
        assertEq(kernel.getModule(KernelModuleIds.COMPANY_REGISTRY_APP), address(replacementApp));
    }

    function test_BreakingSenateInterfaceCannotBrickReferendumFinalization() public {
        MockModule incompatibleSenate = new MockModule(keccak256("future-senate-interface"));
        vm.prank(address(timelock));
        kernel.governanceUpdateModule(KernelModuleIds.SENATE_APP, address(incompatibleSenate));

        ReferendumTypes.LegislationProposal memory proposal =
            _defaultProposal("proposal-after-senate-change", "law-after-senate-change", "text-after-senate-change");
        vm.prank(WALLET_ONE);
        bytes32 referendumId = referendumApp.createCitizenLegislationReferendum(proposal);
        vm.prank(WALLET_ONE);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.For);
        vm.prank(WALLET_THREE);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.For);

        vm.warp(proposal.endTime);
        referendumApp.finalizeReferendum(referendumId);
        ReferendumTypes.ReferendumResult memory result = referendumRegistry.getReferendumResult(referendumId);
        assertTrue(result.passed);
        assertTrue(result.enactmentActionId != bytes32(0));
    }

    function test_ModuleGovernanceReferendum_RevertsOnlyForCoreRouterAndTimelockTargets() public {
        MockModule replacement = new MockModule(keccak256("core-replacement"));

        ReferendumTypes.ModuleGovernanceProposal memory routerProposal = _defaultModuleGovernanceProposal(
            "proposal-repoint-router",
            "module-repoint-router",
            KernelModuleIds.GOVERNANCE_ROUTER,
            address(replacement),
            false
        );
        vm.prank(WALLET_ONE);
        vm.expectRevert(
            abi.encodeWithSelector(
                IReferendumApp.InvalidModuleGovernanceProposal.selector,
                KernelModuleIds.GOVERNANCE_ROUTER,
                address(replacement),
                false
            )
        );
        referendumApp.createCitizenModuleGovernanceReferendum(routerProposal);

        ReferendumTypes.ModuleGovernanceProposal memory timelockProposal = _defaultModuleGovernanceProposal(
            "proposal-repoint-timelock",
            "module-repoint-timelock",
            KernelModuleIds.ACTION_TIMELOCK,
            address(replacement),
            false
        );
        vm.prank(WALLET_ONE);
        vm.expectRevert(
            abi.encodeWithSelector(
                IReferendumApp.InvalidModuleGovernanceProposal.selector,
                KernelModuleIds.ACTION_TIMELOCK,
                address(replacement),
                false
            )
        );
        referendumApp.createCitizenModuleGovernanceReferendum(timelockProposal);
    }

    function test_StateModuleMigration_UsesConstitutionalThresholdAndUpdatesCanonicalPointer() public {
        MockModule replacement = new MockModule(keccak256("migrated-budget-registry"));
        ReferendumTypes.ModuleGovernanceProposal memory stateProposal = _defaultModuleGovernanceProposal(
            "proposal-repoint-state",
            "module-repoint-state",
            KernelModuleIds.BUDGET_ENVELOPE_REGISTRY,
            address(replacement),
            false
        );
        vm.prank(WALLET_ONE);
        bytes32 referendumId = referendumApp.createCitizenModuleGovernanceReferendum(stateProposal);

        ReferendumTypes.ReferendumRecord memory referendumRecord = referendumRegistry.getReferendum(referendumId);
        assertTrue(referendumRecord.requiresSupermajority);
        assertEq(referendumRecord.electorateHeadcountSnapshot, 3);
        assertEq(referendumRecord.electorateVotingPowerSnapshot, 19_000);

        vm.prank(WALLET_ONE);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.For);
        vm.prank(WALLET_TWO);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.For);
        vm.prank(WALLET_THREE);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.For);

        vm.warp(stateProposal.endTime);
        referendumApp.finalizeReferendum(referendumId);
        bytes32 actionId = referendumRegistry.getReferendumResult(referendumId).enactmentActionId;
        vm.warp(timelock.getAction(actionId).earliestExecutionTime);
        timelock.executeAction(actionId);

        assertEq(kernel.getModule(KernelModuleIds.BUDGET_ENVELOPE_REGISTRY), address(replacement));
    }

    function test_CongressBudgetApprovalReferendum_QueuesBudgetLawAfterAdoptionDelay() public {
        congressAuthority.setMember(WALLET_TWO, true);
        ReferendumTypes.BudgetApprovalProposal memory proposal =
            _defaultBudgetProposal("budget-operations", "proposal-budget", "budget-law");

        vm.prank(WALLET_TWO);
        bytes32 referendumId = referendumApp.createCongressBudgetApprovalReferendum(proposal);

        ReferendumTypes.ReferendumRecord memory referendumRecord = referendumRegistry.getReferendum(referendumId);
        assertEq(uint256(referendumRecord.referendumClass), uint256(ReferendumTypes.ReferendumClass.BudgetApproval));
        assertEq(uint256(referendumRecord.proposalOrigin), uint256(ReferendumTypes.ProposalOrigin.Congress));
        assertEq(referendumRecord.proposedMeasureId, proposal.budgetId);
        assertEq(referendumRecord.targetModule, KernelModuleIds.BUDGET_ENVELOPE_REGISTRY);
        ReferendumTypes.BudgetApprovalDetails memory budgetDetails =
            referendumRegistry.getBudgetApprovalDetails(referendumId);
        assertEq(budgetDetails.officeId, proposal.budget.officeId);
        assertEq(budgetDetails.allocatedAmount, proposal.budget.allocatedAmount);

        vm.prank(WALLET_TWO);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.For);
        vm.prank(WALLET_THREE);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.For);

        vm.warp(proposal.endTime);
        referendumApp.finalizeReferendum(referendumId);

        ReferendumTypes.ReferendumResult memory result = referendumRegistry.getReferendumResult(referendumId);
        assertTrue(result.passed);
        assertTrue(result.enactmentActionId != bytes32(0));
        assertFalse(budgetEnvelopeRegistry.budgetExists(proposal.budgetId));

        GovernanceTypes.ActionRecord memory actionRecord = timelock.getAction(result.enactmentActionId);
        assertEq(uint256(actionRecord.actionType), uint256(GovernanceTypes.ActionType.TreasuryBudgetApproval));
        assertEq(actionRecord.targetModule, KernelModuleIds.BUDGET_ENVELOPE_REGISTRY);
        assertEq(actionRecord.earliestExecutionTime, proposal.endTime + proposal.adoptionDelay);

        vm.warp(actionRecord.earliestExecutionTime);
        timelock.executeAction(result.enactmentActionId);

        TreasuryTypes.BudgetEnvelope memory budgetEnvelope = budgetEnvelopeRegistry.getBudgetEnvelope(proposal.budgetId);
        assertEq(budgetEnvelope.budgetId, proposal.budgetId);
        assertEq(budgetEnvelope.officeId, FINANCE_OFFICE_ID);
        assertEq(budgetEnvelope.allocatedAmount, proposal.budget.allocatedAmount);
    }

    function test_FinalizeReferendum_FailsWhenQuorumIsNotMet() public {
        ReferendumTypes.LegislationProposal memory proposal = _defaultProposal("measure-4", "proposal-4", "law-4");
        bytes32 referendumId = _createCitizenReferendum(WALLET_ONE, proposal);

        vm.prank(WALLET_ONE);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.For);

        vm.warp(proposal.endTime);
        referendumApp.finalizeReferendum(referendumId);

        _assertReferendumOutcome(
            referendumId,
            ExpectedReferendumOutcome({
                status: ReferendumTypes.ReferendumStatus.Defeated,
                measureId: bytes32(0),
                forVotes: 6_000,
                againstVotes: 0,
                forVoterCount: 1,
                againstVoterCount: 0,
                turnout: 6_000,
                quorumRequired: CITIZEN_QUORUM,
                headcountQuorumRequired: 0,
                electorateVotingPower: 0,
                quorumMet: false,
                passed: false
            })
        );
        assertFalse(legislationRegistry.legislationExists(proposal.proposedMeasureId));
    }

    function test_FinalizeReferendum_FailsWhenPassConditionIsNotMet() public {
        ReferendumTypes.LegislationProposal memory proposal = _defaultProposal("measure-5", "proposal-5", "law-5");
        bytes32 referendumId = _createCitizenReferendum(WALLET_ONE, proposal);

        vm.prank(WALLET_ONE);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.For);

        vm.prank(WALLET_THREE);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.Against);

        vm.warp(proposal.endTime);
        referendumApp.finalizeReferendum(referendumId);

        _assertReferendumOutcome(
            referendumId,
            ExpectedReferendumOutcome({
                status: ReferendumTypes.ReferendumStatus.Defeated,
                measureId: bytes32(0),
                forVotes: 6_000,
                againstVotes: 8_000,
                forVoterCount: 1,
                againstVoterCount: 1,
                turnout: 14_000,
                quorumRequired: CITIZEN_QUORUM,
                headcountQuorumRequired: 0,
                electorateVotingPower: 0,
                quorumMet: true,
                passed: false
            })
        );
        assertFalse(legislationRegistry.legislationExists(proposal.proposedMeasureId));
    }

    function test_FinalizeReferendum_WaitsForOpenedSenateVetoAtDeadline() public {
        ReferendumTypes.LegislationProposal memory proposal =
            _defaultProposal("measure-veto-wait", "proposal-veto-wait", "law-veto-wait");
        bytes32 referendumId = _createCitizenReferendum(WALLET_ONE, proposal);

        vm.prank(WALLET_ONE);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.For);
        vm.prank(WALLET_THREE);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.For);

        mockSenateApp.openReferendumVeto(referendumId, proposal.endTime);
        vm.warp(proposal.endTime);

        vm.expectRevert(
            abi.encodeWithSelector(IReferendumApp.SenateVetoPending.selector, referendumId, proposal.endTime)
        );
        referendumApp.finalizeReferendum(referendumId);

        mockSenateApp.finalizeReferendumVeto(referendumId);
        referendumApp.finalizeReferendum(referendumId);

        ReferendumTypes.ReferendumRecord memory referendumRecord = referendumRegistry.getReferendum(referendumId);
        assertEq(uint256(referendumRecord.status), uint256(ReferendumTypes.ReferendumStatus.Succeeded));
    }

    function test_CastVote_AllowsOptionChangesWhileKeepingStoredWeight() public {
        ReferendumTypes.LegislationProposal memory proposal = _defaultProposal("measure-6", "proposal-6", "law-6");
        bytes32 referendumId = _createCitizenReferendum(WALLET_ONE, proposal);

        vm.prank(WALLET_ONE);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.For);

        _increaseStake(PERSON_ONE_ID, 2_000);
        vm.warp(proposal.startTime + 1);

        vm.prank(WALLET_ONE);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.Against);

        ReferendumTypes.ReferendumRecord memory referendumRecord = referendumRegistry.getReferendum(referendumId);
        ReferendumTypes.VoteReceipt memory receipt = referendumRegistry.getVoteReceipt(referendumId, PERSON_ONE_ID);
        assertEq(uint256(receipt.option), uint256(ReferendumTypes.VoteOption.Against));
        assertEq(receipt.weight, 6_000);
        assertEq(receipt.votedAt, proposal.startTime + 1);
        assertEq(referendumRecord.forVotes, 0);
        assertEq(referendumRecord.againstVotes, 6_000);
        assertEq(referendumRecord.forVoterCount, 0);
        assertEq(referendumRecord.againstVoterCount, 1);
        assertEq(referendumRecord.voterCount, 1);
    }

    function test_CastVote_CurrentCitizenshipLossPreventsOptionChange() public {
        ReferendumTypes.LegislationProposal memory proposal =
            _defaultProposal("measure-current-status", "proposal-current-status", "law-current-status");
        bytes32 referendumId = _createCitizenReferendum(WALLET_ONE, proposal);

        vm.prank(WALLET_ONE);
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.For);

        IdentityTypes.IdentityRecordInput memory input = _defaultIdentityInput();
        input.citizenshipStatus = IdentityTypes.CitizenshipStatus.Revoked;
        _setIdentityRecord(PERSON_ONE_ID, input);

        vm.prank(WALLET_ONE);
        vm.expectRevert(abi.encodeWithSelector(IReferendumApp.NoVotingPower.selector, WALLET_ONE));
        referendumApp.castVote(referendumId, ReferendumTypes.VoteOption.Against);

        ReferendumTypes.VoteReceipt memory receipt = referendumRegistry.getVoteReceipt(referendumId, PERSON_ONE_ID);
        assertEq(uint256(receipt.option), uint256(ReferendumTypes.VoteOption.For));
        assertEq(receipt.weight, 6_000);
    }

    function test_ReferendumApp_HasNoRawArbitraryExecutionPath() public {
        bytes memory callData = abi.encodeWithSignature("bump()");

        (bool successExecuteBytes,) =
            address(referendumApp).call(abi.encodeWithSignature("execute(address,bytes)", address(this), callData));
        (bool successExecuteValueBytes,) = address(referendumApp)
            .call(abi.encodeWithSignature("execute(address,uint256,bytes)", address(this), 0, callData));

        assertFalse(successExecuteBytes);
        assertFalse(successExecuteValueBytes);
        assertEq(arbitraryExecutionCount, 0);
    }

    function _createCitizenReferendum(address proposer, ReferendumTypes.LegislationProposal memory proposal)
        internal
        returns (bytes32 referendumId)
    {
        vm.prank(proposer);
        referendumId = referendumApp.createCitizenLegislationReferendum(proposal);
    }

    function _assertCreatedReferendum(
        bytes32 referendumId,
        ReferendumTypes.ReferendumRecord memory referendumRecord,
        ReferendumTypes.LegislationProposal memory proposal,
        bytes32 proposerReference
    ) internal view {
        assertEq(referendumRecord.referendumId, referendumId);
        assertEq(uint256(referendumRecord.referendumClass), uint256(ReferendumTypes.ReferendumClass.Legislation));
        assertEq(uint256(referendumRecord.proposalOrigin), uint256(ReferendumTypes.ProposalOrigin.Citizen));
        assertEq(referendumRecord.proposedMeasureId, proposal.proposedMeasureId);
        assertEq(referendumRecord.proposalMetadataHash, proposal.proposalMetadataHash);
        assertEq(referendumRecord.legislationTextHash, proposal.legislationTextHash);
        assertEq(referendumRecord.proposerReference, proposerReference);
        assertEq(referendumRecord.startTime, proposal.startTime);
        assertEq(referendumRecord.endTime, proposal.endTime);
        assertEq(referendumRegistry.adoptionDelayOf(referendumId), proposal.adoptionDelay);
        assertEq(uint256(referendumRecord.status), uint256(ReferendumTypes.ReferendumStatus.Active));
    }

    function _assertReferendumOutcome(bytes32 referendumId, ExpectedReferendumOutcome memory expected) internal view {
        ReferendumTypes.ReferendumRecord memory referendumRecord = referendumRegistry.getReferendum(referendumId);
        ReferendumTypes.ReferendumResult memory referendumResult = referendumRegistry.getReferendumResult(referendumId);

        assertEq(uint256(referendumRecord.status), uint256(expected.status));
        assertEq(referendumRecord.enactedMeasureId, expected.measureId);
        assertEq(referendumRecord.forVotes, expected.forVotes);
        assertEq(referendumRecord.againstVotes, expected.againstVotes);
        assertEq(referendumRecord.forVoterCount, expected.forVoterCount);
        assertEq(referendumRecord.againstVoterCount, expected.againstVoterCount);
        assertEq(referendumResult.turnout, expected.turnout);
        assertEq(referendumResult.quorumRequired, expected.quorumRequired);
        assertEq(referendumResult.headcountQuorumRequired, expected.headcountQuorumRequired);
        assertEq(referendumResult.electorateVotingPower, expected.electorateVotingPower);
        assertEq(referendumResult.quorumMet, expected.quorumMet);
        assertEq(referendumResult.passed, expected.passed);
        assertEq(referendumResult.forVotes, expected.forVotes);
        assertEq(referendumResult.againstVotes, expected.againstVotes);
        assertEq(referendumResult.forVoterCount, expected.forVoterCount);
        assertEq(referendumResult.againstVoterCount, expected.againstVoterCount);
    }

    function _assertLegislationRecord(
        LegislationTypes.LegislationRecord memory legislationRecord,
        ReferendumTypes.LegislationProposal memory proposal,
        bytes32 referendumId,
        bytes32 proposerReference
    ) internal pure {
        assertEq(legislationRecord.measureId, proposal.proposedMeasureId);
        assertEq(uint256(legislationRecord.tier), uint256(LegislationTypes.LegislationTier.Law));
        assertEq(legislationRecord.textHash, proposal.legislationTextHash);
        assertEq(legislationRecord.proposerReference, proposerReference);
        assertEq(legislationRecord.enactedByReferendumId, referendumId);
        assertEq(legislationRecord.amendsMeasureId, bytes32(0));
        assertTrue(legislationRecord.active);
        assertFalse(legislationRecord.repealed);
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

    function _defaultProposal(string memory measureSeed, string memory proposalSeed, string memory lawSeed)
        internal
        view
        returns (ReferendumTypes.LegislationProposal memory proposal)
    {
        return ReferendumTypes.LegislationProposal({
            proposalMetadataHash: keccak256(bytes(proposalSeed)),
            proposedMeasureId: keccak256(bytes(measureSeed)),
            amendsMeasureId: bytes32(0),
            legislationTextHash: keccak256(bytes(lawSeed)),
            legislationTier: LegislationTypes.LegislationTier.Law,
            startTime: uint64(block.timestamp),
            endTime: uint64(block.timestamp + MINIMUM_VOTING_DURATION),
            adoptionDelay: STANDARD_ADOPTION_DELAY,
            emergency: false
        });
    }

    function _constitutionalProposal(string memory measureSeed, string memory proposalSeed, string memory lawSeed)
        internal
        view
        returns (ReferendumTypes.LegislationProposal memory proposal)
    {
        proposal = _defaultProposal(measureSeed, proposalSeed, lawSeed);
        proposal.legislationTier = LegislationTypes.LegislationTier.ConstitutionalOrInternationalTreaty;
    }

    function _defaultBudgetProposal(string memory budgetSeed, string memory proposalSeed, string memory lawSeed)
        internal
        view
        returns (ReferendumTypes.BudgetApprovalProposal memory proposal)
    {
        return ReferendumTypes.BudgetApprovalProposal({
            proposalMetadataHash: keccak256(bytes(proposalSeed)),
            budgetId: keccak256(bytes(budgetSeed)),
            budgetLawTextHash: keccak256(bytes(lawSeed)),
            budget: ReferendumTypes.BudgetApprovalDetails({
                officeId: FINANCE_OFFICE_ID,
                disbursementType: TreasuryTypes.DisbursementType.Operations,
                asset: address(llmToken),
                allocatedAmount: 8 ether,
                startsAt: uint64(block.timestamp),
                endsAt: uint64(block.timestamp + 90 days)
            }),
            startTime: uint64(block.timestamp),
            endTime: uint64(block.timestamp + MINIMUM_VOTING_DURATION),
            adoptionDelay: STANDARD_ADOPTION_DELAY,
            emergency: false
        });
    }

    function _defaultModuleGovernanceProposal(
        string memory proposalSeed,
        string memory proposalIdSeed,
        bytes32 targetModule,
        address newModuleAddress,
        bool registerNewModule
    ) internal view returns (ReferendumTypes.ModuleGovernanceProposal memory proposal) {
        return ReferendumTypes.ModuleGovernanceProposal({
                proposalMetadataHash: keccak256(bytes(proposalSeed)),
                proposalId: keccak256(bytes(proposalIdSeed)),
                targetModule: targetModule,
                newModuleAddress: newModuleAddress,
                registerNewModule: registerNewModule,
                startTime: uint64(block.timestamp),
                endTime: uint64(block.timestamp + MINIMUM_VOTING_DURATION),
                adoptionDelay: STANDARD_ADOPTION_DELAY
            });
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
