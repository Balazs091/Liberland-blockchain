// SPDX-License-Identifier: MIT
pragma solidity 0.9.0;

import {Test} from "forge-std/Test.sol";

import {IdentityApp} from "../../contracts/apps/IdentityApp.sol";
import {DecisionApp} from "../../contracts/apps/DecisionApp.sol";
import {LLMStakingVault} from "../../contracts/apps/LLMStakingVault.sol";
import {MinistryTreasury} from "../../contracts/apps/MinistryTreasury.sol";
import {ConstitutionKernel} from "../../contracts/core/ConstitutionKernel.sol";
import {IDecisionApp} from "../../contracts/interfaces/IDecisionApp.sol";
import {IMinistryTreasury} from "../../contracts/interfaces/IMinistryTreasury.sol";
import {KernelModuleIds} from "../../contracts/libraries/KernelModuleIds.sol";
import {LLMToken} from "../../contracts/mocks/LLMToken.sol";
import {MockModule} from "../../contracts/mocks/MockModule.sol";
import {MockUSDC} from "../../contracts/mocks/MockUSDC.sol";
import {CongressCandidateRegistry} from "../../contracts/registries/CongressCandidateRegistry.sol";
import {IdentityRegistry} from "../../contracts/registries/IdentityRegistry.sol";
import {OfficeRegistry} from "../../contracts/registries/OfficeRegistry.sol";
import {StakeRegistry} from "../../contracts/registries/StakeRegistry.sol";
import {DecisionTypes} from "../../contracts/types/DecisionTypes.sol";
import {ElectionTypes} from "../../contracts/types/ElectionTypes.sol";
import {IdentityTypes} from "../../contracts/types/IdentityTypes.sol";
import {OfficeTypes} from "../../contracts/types/OfficeTypes.sol";

/// @title DecisionsTest
/// @notice Covers bounded Congress and ministry decisions for ERC20 movement, clerk decisions, and LLM staking.
contract DecisionsTest is Test {
    bytes32 internal constant FINANCE_OFFICE_ID = keccak256("office.ministry-finance");
    bytes32 internal constant RECIPIENT_PERSON_ID = bytes32(uint256(100));

    address internal constant CONGRESS_MEMBER_ONE = address(0xA11CE);
    address internal constant CONGRESS_MEMBER_TWO = address(0xB0B);
    address internal constant CONGRESS_MEMBER_THREE = address(0xCAFE);
    address internal constant CONGRESS_RUNNER_UP = address(0xD00D);
    address internal constant CONGRESS_SOURCE = address(0xC010);
    address internal constant MINISTER_OF_FINANCE = address(0xF1A0);
    address internal constant FINANCE_CLERK = address(0xF1A1);
    address internal constant TREASURY_RECIPIENT = address(0xBEEF);

    ConstitutionKernel internal kernel;
    MockModule internal congressAuthority;
    MockModule internal identityAuthority;
    MockModule internal officeAuthority;
    MockModule internal stakeAuthority;
    CongressCandidateRegistry internal congressCandidateRegistry;
    IdentityRegistry internal identityRegistry;
    OfficeRegistry internal officeRegistry;
    StakeRegistry internal stakeRegistry;
    LLMToken internal llmToken;
    LLMStakingVault internal stakingVault;
    MockUSDC internal usdc;
    DecisionApp internal decisionApp;

    function setUp() public {
        kernel = new ConstitutionKernel(address(this));
        congressAuthority = new MockModule(keccak256("decision.congress-authority"));
        identityAuthority = new MockModule(keccak256("decision.identity-authority"));
        officeAuthority = new MockModule(keccak256("decision.office-authority"));
        stakeAuthority = new MockModule(keccak256("decision.stake-authority"));

        congressCandidateRegistry = new CongressCandidateRegistry(address(kernel));
        identityRegistry = new IdentityRegistry(address(kernel));
        officeRegistry = new OfficeRegistry(address(kernel));
        stakeRegistry = new StakeRegistry(address(kernel));
        llmToken = new LLMToken();
        stakingVault =
            new LLMStakingVault(address(kernel), address(identityRegistry), address(stakeRegistry), address(llmToken));
        usdc = new MockUSDC();
        decisionApp = new DecisionApp(
            address(congressCandidateRegistry),
            address(identityRegistry),
            address(officeRegistry),
            address(stakingVault)
        );

        kernel.bootstrapSetModule(KernelModuleIds.CONGRESS_CANDIDATE_REGISTRY_AUTHORITY, address(congressAuthority));
        kernel.bootstrapSetModule(KernelModuleIds.IDENTITY_REGISTRY_AUTHORITY, address(identityAuthority));
        kernel.bootstrapSetModule(KernelModuleIds.OFFICE_REGISTRY_AUTHORITY, address(officeAuthority));
        kernel.bootstrapSetModule(KernelModuleIds.STAKE_REGISTRY_AUTHORITY, address(stakeAuthority));
        kernel.bootstrapSetModule(KernelModuleIds.LLM_STAKING_VAULT, address(stakingVault));
        kernel.bootstrapSetModule(KernelModuleIds.DECISION_APP, address(decisionApp));

        _registerIdentity(RECIPIENT_PERSON_ID, TREASURY_RECIPIENT);
        _registerOffice(FINANCE_OFFICE_ID, OfficeTypes.OfficeKind.MinistryOfFinance, "Ministry of Finance");
        kernel.bootstrapSetModule(KernelModuleIds.IDENTITY_REGISTRY, address(identityRegistry));
        kernel.bootstrapSetModule(KernelModuleIds.OFFICE_REGISTRY, address(officeRegistry));
        kernel.bootstrapSetModule(KernelModuleIds.STAKE_REGISTRY, address(stakeRegistry));
        kernel.bootstrapSetModule(KernelModuleIds.CONGRESS_CANDIDATE_REGISTRY, address(congressCandidateRegistry));
        _registerIdentity(bytes32(uint256(1)), CONGRESS_MEMBER_ONE);
        _registerIdentity(bytes32(uint256(2)), CONGRESS_MEMBER_TWO);
        _registerIdentity(bytes32(uint256(3)), CONGRESS_MEMBER_THREE);
        _registerIdentity(bytes32(uint256(4)), CONGRESS_RUNNER_UP);
        _seedCongressTerm(1);
    }

    function test_CongressDecisionSupportCannotBeInheritedByReassignedWallet() public {
        bytes32 decisionId = keccak256("votes.reassigned-congress-voter");
        vm.prank(CONGRESS_MEMBER_ONE);
        decisionApp.createCongressTokenTransferDecision(
            decisionId, CONGRESS_SOURCE, address(usdc), TREASURY_RECIPIENT, 1e6, keccak256("terms"), ""
        );
        vm.startPrank(address(identityAuthority));
        identityRegistry.setWalletLink(bytes32(uint256(1)), CONGRESS_MEMBER_ONE, IdentityTypes.WalletLinkStatus.Revoked);
        identityRegistry.setWalletLink(bytes32(uint256(1)), address(0xA120), IdentityTypes.WalletLinkStatus.Active);
        identityRegistry.setWalletLink(bytes32(uint256(2)), CONGRESS_MEMBER_TWO, IdentityTypes.WalletLinkStatus.Revoked);
        identityRegistry.setWalletLink(bytes32(uint256(2)), CONGRESS_MEMBER_ONE, IdentityTypes.WalletLinkStatus.Active);
        vm.stopPrank();
        vm.prank(address(0xA120));
        decisionApp.supportCongressDecision(decisionId);
        vm.expectRevert(abi.encodeWithSelector(IDecisionApp.CongressDecisionNotApproved.selector, decisionId, 1, 2));
        decisionApp.executeCongressDecision(decisionId);
        assertFalse(decisionApp.hasCongressSupported(decisionId, CONGRESS_MEMBER_ONE));
        vm.prank(CONGRESS_MEMBER_ONE);
        decisionApp.supportCongressDecision(decisionId);
        assertTrue(decisionApp.hasCongressSupported(decisionId, CONGRESS_MEMBER_ONE));
        usdc.mint(CONGRESS_SOURCE, 1e6);
        vm.startPrank(CONGRESS_SOURCE);
        usdc.approve(address(decisionApp), 1e6);
        decisionApp.authorizeCongressDecisionSource(decisionId);
        vm.stopPrank();
        decisionApp.executeCongressDecision(decisionId);
        assertEq(usdc.balanceOf(TREASURY_RECIPIENT), 1e6);
    }

    function test_MigratedMinisterCanPrepareAndExecuteAllDecisionTypes() public {
        bytes32 ministerPerson = keccak256("roles.minister");
        address newWallet = address(0xF100);
        _registerIdentity(ministerPerson, MINISTER_OF_FINANCE);
        vm.prank(address(officeAuthority));
        officeRegistry.transferOfficeAdminForTerm(
            FINANCE_OFFICE_ID, MINISTER_OF_FINANCE, ministerPerson, uint64(block.timestamp + 30 days)
        );
        IdentityApp identityApp =
            new IdentityApp(address(identityRegistry), address(officeRegistry), FINANCE_OFFICE_ID, 1 days);
        kernel.bootstrapSetModule(KernelModuleIds.IDENTITY_REGISTRY_AUTHORITY, address(identityApp));
        kernel.disableBootstrapAuthority();
        vm.startPrank(MINISTER_OF_FINANCE);
        identityApp.requestWalletMigration(newWallet);
        vm.stopPrank();
        bytes32 migrationId = identityApp.walletMigrationId(ministerPerson);
        vm.prank(newWallet);
        identityApp.acceptWalletMigration(ministerPerson, migrationId);
        vm.prank(MINISTER_OF_FINANCE);
        identityApp.approveWalletMigration(ministerPerson, migrationId);
        vm.warp(block.timestamp + 1 days);
        identityApp.finalizeWalletMigration(ministerPerson);
        assertEq(uint256(officeRegistry.roleOf(FINANCE_OFFICE_ID, newWallet)), uint256(OfficeTypes.OfficeRole.Admin));
        bytes32 clerkDecision = keccak256("roles.clerk");
        bytes32 transferDecision = keccak256("funds.transfer");
        bytes32 stakeDecision = keccak256("funds.stake");
        usdc.mint(newWallet, 10e6);
        llmToken.mint(newWallet, 10e18);
        vm.startPrank(newWallet);
        decisionApp.prepareMinistryClerkDecision(
            FINANCE_OFFICE_ID, clerkDecision, FINANCE_CLERK, true, keccak256("terms"), "terms"
        );
        decisionApp.executeMinistryDecision(clerkDecision);
        decisionApp.prepareMinistryTokenTransferDecision(
            FINANCE_OFFICE_ID, transferDecision, address(usdc), TREASURY_RECIPIENT, 10e6, keccak256("terms"), "terms"
        );
        usdc.approve(address(decisionApp), 10e6);
        decisionApp.executeMinistryDecision(transferDecision);
        decisionApp.prepareMinistryLlmStakeDecision(
            FINANCE_OFFICE_ID, stakeDecision, RECIPIENT_PERSON_ID, 10e18, keccak256("terms"), "terms"
        );
        llmToken.approve(address(decisionApp), 10e18);
        decisionApp.executeMinistryDecision(stakeDecision);
        vm.stopPrank();
        assertEq(decisionApp.getDecision(clerkDecision).source, newWallet);
        assertTrue(officeRegistry.isOfficeClerk(FINANCE_OFFICE_ID, FINANCE_CLERK));
        assertEq(usdc.balanceOf(TREASURY_RECIPIENT), 10e6);
        assertEq(stakeRegistry.activeStakeOf(RECIPIENT_PERSON_ID), 10e18);
    }

    function test_CongressDecision_TransfersERC20AfterMajoritySupport() public {
        bytes32 decisionId = keccak256("decision.congress.usdc-ministry-budget");
        uint256 amount = 250_000e6;
        usdc.mint(CONGRESS_SOURCE, amount);

        vm.prank(CONGRESS_MEMBER_ONE);
        decisionApp.createCongressTokenTransferDecision(
            decisionId,
            CONGRESS_SOURCE,
            address(usdc),
            MINISTER_OF_FINANCE,
            amount,
            keccak256("budget-to-finance"),
            "ipfs://budget-to-finance"
        );

        DecisionTypes.DecisionRecord memory prepared = decisionApp.getDecision(decisionId);
        assertEq(uint256(prepared.scope), uint256(DecisionTypes.DecisionScope.Congress));
        assertEq(uint256(prepared.action), uint256(DecisionTypes.DecisionAction.ERC20Transfer));
        assertEq(prepared.supportCount, 1);
        assertEq(prepared.supportRequired, 2);
        assertTrue(decisionApp.hasCongressSupported(decisionId, CONGRESS_MEMBER_ONE));

        vm.expectRevert(abi.encodeWithSelector(IDecisionApp.CongressDecisionNotApproved.selector, decisionId, 1, 2));
        decisionApp.executeCongressDecision(decisionId);

        vm.prank(CONGRESS_MEMBER_TWO);
        decisionApp.supportCongressDecision(decisionId);

        vm.prank(CONGRESS_SOURCE);
        usdc.approve(address(decisionApp), amount);
        vm.prank(CONGRESS_SOURCE);
        decisionApp.authorizeCongressDecisionSource(decisionId);

        decisionApp.executeCongressDecision(decisionId);

        assertEq(usdc.balanceOf(MINISTER_OF_FINANCE), amount);
        DecisionTypes.DecisionRecord memory executed = decisionApp.getDecision(decisionId);
        assertEq(uint256(executed.status), uint256(DecisionTypes.DecisionStatus.Executed));
        assertEq(executed.executedBy, address(this));
    }

    function test_RetiredDecisionAppRefusesExecutionAndPreservesSourceRevocation() public {
        bytes32 decisionId = keccak256("decision.cutover");
        vm.prank(CONGRESS_MEMBER_ONE);
        decisionApp.createCongressTokenTransferDecision(
            decisionId, CONGRESS_SOURCE, address(usdc), TREASURY_RECIPIENT, 1e6, keccak256("budget"), ""
        );
        vm.prank(CONGRESS_MEMBER_TWO);
        decisionApp.supportCongressDecision(decisionId);
        vm.prank(CONGRESS_SOURCE);
        decisionApp.authorizeCongressDecisionSource(decisionId);
        kernel.bootstrapSetModule(KernelModuleIds.DECISION_APP, address(new MockModule(keccak256("successor"))));
        vm.expectRevert(
            abi.encodeWithSelector(IDecisionApp.InactiveDecisionModule.selector, KernelModuleIds.DECISION_APP)
        );
        decisionApp.executeCongressDecision(decisionId);
        vm.prank(CONGRESS_SOURCE);
        decisionApp.revokeCongressDecisionSource(decisionId);
        assertFalse(decisionApp.isCongressDecisionSourceAuthorized(decisionId));
    }

    function test_MinistryDecisionRequiresCurrentOfficeRegistry() public {
        bytes32 decisionId = keccak256("decision.office-cutover");
        vm.prank(MINISTER_OF_FINANCE);
        decisionApp.prepareMinistryTokenTransferDecision(
            FINANCE_OFFICE_ID, decisionId, address(usdc), TREASURY_RECIPIENT, 1e6, keccak256("budget"), ""
        );
        kernel.bootstrapSetModule(KernelModuleIds.OFFICE_REGISTRY, address(new OfficeRegistry(address(kernel))));
        vm.prank(MINISTER_OF_FINANCE);
        vm.expectRevert(
            abi.encodeWithSelector(IDecisionApp.InactiveDecisionModule.selector, KernelModuleIds.OFFICE_REGISTRY)
        );
        decisionApp.executeMinistryDecision(decisionId);
        assertEq(uint256(decisionApp.getDecision(decisionId).status), uint256(DecisionTypes.DecisionStatus.Prepared));
    }

    function test_PreparedTransferAndStakeCannotFollowAnOfficeToANewMinister() public {
        bytes32 transferId = keccak256("prior transfer");
        bytes32 stakeId = keccak256("prior stake");
        usdc.mint(MINISTER_OF_FINANCE, 1e6);
        llmToken.mint(MINISTER_OF_FINANCE, 1e18);
        vm.startPrank(MINISTER_OF_FINANCE);
        decisionApp.prepareMinistryTokenTransferDecision(
            FINANCE_OFFICE_ID, transferId, address(usdc), TREASURY_RECIPIENT, 1e6, "transfer", ""
        );
        decisionApp.prepareMinistryLlmStakeDecision(FINANCE_OFFICE_ID, stakeId, RECIPIENT_PERSON_ID, 1e18, "stake", "");
        usdc.approve(address(decisionApp), 1e6);
        llmToken.approve(address(decisionApp), 1e18);
        vm.stopPrank();

        address successor = address(0x4444);
        vm.prank(address(officeAuthority));
        officeRegistry.transferOfficeAdmin(FINANCE_OFFICE_ID, successor);
        assertTrue(officeRegistry.isOfficeAdmin(FINANCE_OFFICE_ID, successor));
        address[2] memory callers = [MINISTER_OF_FINANCE, successor];
        for (uint256 i; i < callers.length; ++i) {
            bytes memory reason =
                abi.encodeWithSelector(IDecisionApp.NotMinistrySigner.selector, FINANCE_OFFICE_ID, callers[i]);
            vm.startPrank(callers[i]);
            vm.expectRevert(reason);
            decisionApp.executeMinistryDecision(transferId);
            vm.expectRevert(reason);
            decisionApp.executeMinistryDecision(stakeId);
            vm.stopPrank();
        }
        assertEq(usdc.balanceOf(MINISTER_OF_FINANCE), 1e6);
        assertEq(llmToken.balanceOf(MINISTER_OF_FINANCE), 1e18);
        assertEq(stakeRegistry.activeStakeOf(RECIPIENT_PERSON_ID), 0);
    }

    function test_CongressDecision_SourceCanRevokeExactDecisionBeforeExecution() public {
        bytes32 decisionId = keccak256("decision.congress.revoked-source");
        uint256 amount = 100_000e6;
        usdc.mint(CONGRESS_SOURCE, amount);

        vm.prank(CONGRESS_MEMBER_ONE);
        decisionApp.createCongressTokenTransferDecision(
            decisionId,
            CONGRESS_SOURCE,
            address(usdc),
            MINISTER_OF_FINANCE,
            amount,
            keccak256("revoked-source"),
            "ipfs://revoked-source"
        );
        vm.prank(CONGRESS_MEMBER_TWO);
        decisionApp.supportCongressDecision(decisionId);

        vm.startPrank(CONGRESS_SOURCE);
        usdc.approve(address(decisionApp), amount);
        decisionApp.authorizeCongressDecisionSource(decisionId);
        decisionApp.revokeCongressDecisionSource(decisionId);
        vm.stopPrank();

        assertFalse(decisionApp.isCongressDecisionSourceAuthorized(decisionId));
        vm.expectRevert(
            abi.encodeWithSelector(
                IDecisionApp.CongressDecisionSourceNotAuthorized.selector, decisionId, CONGRESS_SOURCE
            )
        );
        decisionApp.executeCongressDecision(decisionId);
    }

    function test_CongressDecision_FundsMinistryTreasuryAfterMajoritySupport() public {
        MinistryTreasury ministryTreasury = new MinistryTreasury(address(kernel));
        kernel.bootstrapSetModule(KernelModuleIds.MINISTRY_TREASURY, address(ministryTreasury));
        // DecisionApp is the Congress-decision funding authority the ministry treasury accepts.
        kernel.bootstrapSetModule(KernelModuleIds.MINISTRY_TREASURY_FUNDING_AUTHORITY, address(decisionApp));

        bytes32 decisionId = keccak256("decision.congress.fund-finance");
        uint256 amount = 500_000e6;
        usdc.mint(CONGRESS_SOURCE, amount);

        vm.prank(CONGRESS_MEMBER_ONE);
        decisionApp.createCongressFundMinistryDecision(
            decisionId,
            FINANCE_OFFICE_ID,
            CONGRESS_SOURCE,
            address(usdc),
            amount,
            keccak256("fund-finance"),
            "ipfs://fund-finance"
        );

        DecisionTypes.DecisionRecord memory prepared = decisionApp.getDecision(decisionId);
        assertEq(uint256(prepared.action), uint256(DecisionTypes.DecisionAction.FundMinistry));
        assertEq(prepared.officeId, FINANCE_OFFICE_ID);
        assertEq(prepared.supportCount, 1);
        assertEq(prepared.supportRequired, 2);

        // Majority not yet reached.
        vm.expectRevert(abi.encodeWithSelector(IDecisionApp.CongressDecisionNotApproved.selector, decisionId, 1, 2));
        decisionApp.executeCongressDecision(decisionId);

        vm.prank(CONGRESS_MEMBER_TWO);
        decisionApp.supportCongressDecision(decisionId);

        // The treasury allowance alone cannot authorize a Congress decision.
        vm.prank(CONGRESS_SOURCE);
        usdc.approve(address(ministryTreasury), amount);
        vm.expectRevert(
            abi.encodeWithSelector(
                IDecisionApp.CongressDecisionSourceNotAuthorized.selector, decisionId, CONGRESS_SOURCE
            )
        );
        decisionApp.executeCongressDecision(decisionId);
        assertEq(usdc.allowance(CONGRESS_SOURCE, address(ministryTreasury)), amount);

        vm.prank(CONGRESS_SOURCE);
        decisionApp.authorizeCongressDecisionSource(decisionId);

        // A failed pull leaves the authorized decision available for retry.
        vm.prank(CONGRESS_SOURCE);
        usdc.approve(address(ministryTreasury), 0);
        vm.expectRevert(abi.encodeWithSelector(IMinistryTreasury.InvalidFundingAllowance.selector, amount, 0));
        decisionApp.executeCongressDecision(decisionId);
        assertEq(uint8(decisionApp.getDecision(decisionId).status), uint8(DecisionTypes.DecisionStatus.Prepared));
        assertEq(usdc.balanceOf(CONGRESS_SOURCE), amount);
        assertEq(ministryTreasury.balanceOf(FINANCE_OFFICE_ID, address(usdc)), 0);
        vm.prank(CONGRESS_SOURCE);
        usdc.approve(address(ministryTreasury), amount);
        decisionApp.executeCongressDecision(decisionId);

        assertEq(usdc.allowance(CONGRESS_SOURCE, address(ministryTreasury)), 0);
        assertEq(ministryTreasury.balanceOf(FINANCE_OFFICE_ID, address(usdc)), amount);
        assertEq(usdc.balanceOf(CONGRESS_SOURCE), 0);
        assertEq(uint256(decisionApp.getDecision(decisionId).status), uint256(DecisionTypes.DecisionStatus.Executed));
    }

    function test_CongressFundMinistryDecision_RevertsForUnknownOffice() public {
        vm.prank(CONGRESS_MEMBER_ONE);
        vm.expectRevert(abi.encodeWithSelector(IDecisionApp.MinistryOfficeNotFound.selector, keccak256("office.ghost")));
        decisionApp.createCongressFundMinistryDecision(
            keccak256("decision.ghost"),
            keccak256("office.ghost"),
            CONGRESS_SOURCE,
            address(usdc),
            1e6,
            keccak256("x"),
            "ipfs://x"
        );
    }

    function test_CongressFundMinistryDecision_RevertsWhenFundingNotWiredToDecisionApp() public {
        MinistryTreasury ministryTreasury = new MinistryTreasury(address(kernel));
        kernel.bootstrapSetModule(KernelModuleIds.MINISTRY_TREASURY, address(ministryTreasury));
        // Reject the proposal before Congress votes if the treasury uses a different funding authority.
        kernel.bootstrapSetModule(KernelModuleIds.MINISTRY_TREASURY_FUNDING_AUTHORITY, address(officeRegistry));

        vm.prank(CONGRESS_MEMBER_ONE);
        vm.expectRevert(
            abi.encodeWithSelector(
                IDecisionApp.MinistryFundingAuthorityMismatch.selector, address(decisionApp), address(officeRegistry)
            )
        );
        decisionApp.createCongressFundMinistryDecision(
            keccak256("decision.unwired"),
            FINANCE_OFFICE_ID,
            CONGRESS_SOURCE,
            address(usdc),
            1e6,
            keccak256("x"),
            "ipfs://x"
        );
    }

    function test_CongressDecision_CannotBeApprovedByLaterCongressTerm() public {
        bytes32 decisionId = keccak256("decision.congress.stale");
        uint256 amount = 100_000e6;
        usdc.mint(CONGRESS_SOURCE, amount);

        vm.prank(CONGRESS_MEMBER_ONE);
        decisionApp.createCongressTokenTransferDecision(
            decisionId,
            CONGRESS_SOURCE,
            address(usdc),
            MINISTER_OF_FINANCE,
            amount,
            keccak256("stale-budget"),
            "ipfs://stale-budget"
        );

        _seedCongressTerm(2);

        vm.prank(CONGRESS_MEMBER_ONE);
        vm.expectRevert(abi.encodeWithSelector(IDecisionApp.CongressDecisionTermChanged.selector, decisionId, 1, 2));
        decisionApp.supportCongressDecision(decisionId);
    }

    function test_CongressDecisionRetainsPreparingMajorityAfterSameTermVacancies() public {
        bytes32 decisionId = keccak256("decision.historical-majority");
        vm.prank(CONGRESS_MEMBER_ONE);
        decisionApp.createCongressRegisterOfficeDecision(
            decisionId,
            keccak256("office.historical-majority"),
            OfficeTypes.OfficeKind.IdentityOffice,
            "New office",
            MINISTER_OF_FINANCE,
            keccak256("current-rule"),
            ""
        );
        vm.startPrank(address(congressAuthority));
        congressCandidateRegistry.vacateAndFillSeat(CONGRESS_MEMBER_TWO, false, 0);
        congressCandidateRegistry.vacateAndFillSeat(CONGRESS_MEMBER_THREE, false, 0);
        vm.stopPrank();

        assertEq(decisionApp.requiredCongressSupport(), 1);
        assertEq(decisionApp.getDecision(decisionId).supportRequired, 2);
        vm.expectRevert(abi.encodeWithSelector(IDecisionApp.CongressDecisionNotApproved.selector, decisionId, 1, 2));
        decisionApp.executeCongressDecision(decisionId);
    }

    function test_CongressDecision_RegistersNewOfficeAfterMajoritySupport() public {
        bytes32 decisionId = keccak256("decision.congress.new-land-office");
        bytes32 newOfficeId = keccak256("office.land-registry.west");
        address newOfficeAdmin = address(0x0FF1);

        vm.prank(CONGRESS_MEMBER_ONE);
        decisionApp.createCongressRegisterOfficeDecision(
            decisionId,
            newOfficeId,
            OfficeTypes.OfficeKind.LandRegistryOffice,
            "Western Land Registry Office",
            newOfficeAdmin,
            keccak256("new-land-office"),
            "ipfs://new-land-office"
        );

        DecisionTypes.DecisionRecord memory prepared = decisionApp.getDecision(decisionId);
        assertEq(uint256(prepared.scope), uint256(DecisionTypes.DecisionScope.Congress));
        assertEq(uint256(prepared.action), uint256(DecisionTypes.DecisionAction.RegisterOffice));
        assertEq(prepared.officeId, newOfficeId);
        assertEq(prepared.recipient, newOfficeAdmin);
        assertEq(uint256(prepared.officeKind), uint256(OfficeTypes.OfficeKind.LandRegistryOffice));
        assertEq(prepared.supportCount, 1);
        assertEq(prepared.supportRequired, 2);

        // Majority not yet reached.
        vm.expectRevert(abi.encodeWithSelector(IDecisionApp.CongressDecisionNotApproved.selector, decisionId, 1, 2));
        decisionApp.executeCongressDecision(decisionId);

        vm.prank(CONGRESS_MEMBER_TWO);
        decisionApp.supportCongressDecision(decisionId);

        decisionApp.executeCongressDecision(decisionId);

        OfficeTypes.OfficeRecord memory office = officeRegistry.getOfficeRecord(newOfficeId);
        assertEq(office.officeId, newOfficeId);
        assertEq(uint256(office.kind), uint256(OfficeTypes.OfficeKind.LandRegistryOffice));
        assertEq(office.admin, newOfficeAdmin);
        assertTrue(office.active);
        assertEq(office.name, "Western Land Registry Office");
        assertEq(uint256(officeRegistry.roleOf(newOfficeId, newOfficeAdmin)), uint256(OfficeTypes.OfficeRole.Admin));

        DecisionTypes.DecisionRecord memory executed = decisionApp.getDecision(decisionId);
        assertEq(uint256(executed.status), uint256(DecisionTypes.DecisionStatus.Executed));
    }

    function test_CongressRegisterOffice_RevertsForNonCongressMember() public {
        vm.prank(CONGRESS_SOURCE);
        vm.expectRevert(abi.encodeWithSelector(IDecisionApp.NotActiveCongressMember.selector, CONGRESS_SOURCE));
        decisionApp.createCongressRegisterOfficeDecision(
            keccak256("decision.congress.unauthorized-office"),
            keccak256("office.unauthorized"),
            OfficeTypes.OfficeKind.CompanyRegistryOffice,
            "Rogue Office",
            address(0x0FF2),
            keccak256("rogue-office"),
            "ipfs://rogue-office"
        );
    }

    function test_CongressRegisterOffice_RevertsWhenOfficeAlreadyExists() public {
        vm.prank(CONGRESS_MEMBER_ONE);
        vm.expectRevert(abi.encodeWithSelector(IDecisionApp.OfficeAlreadyRegistered.selector, FINANCE_OFFICE_ID));
        decisionApp.createCongressRegisterOfficeDecision(
            keccak256("decision.congress.duplicate-office"),
            FINANCE_OFFICE_ID,
            OfficeTypes.OfficeKind.MinistryOfFinance,
            "Duplicate Finance Office",
            address(0x0FF3),
            keccak256("duplicate-office"),
            "ipfs://duplicate-office"
        );
    }

    function test_CongressCannotDuplicateFinanceOffice() public {
        vm.prank(CONGRESS_MEMBER_ONE);
        vm.expectRevert(
            abi.encodeWithSelector(IDecisionApp.InvalidOfficeKind.selector, OfficeTypes.OfficeKind.MinistryOfFinance)
        );
        decisionApp.createCongressRegisterOfficeDecision(
            "duplicate",
            "finance-2",
            OfficeTypes.OfficeKind.MinistryOfFinance,
            "Finance",
            MINISTER_OF_FINANCE,
            "metadata",
            ""
        );
    }

    function test_MinistryAdministratorCanCancelWithoutExecuting() public {
        bytes32 id = "discard";
        vm.prank(MINISTER_OF_FINANCE);
        decisionApp.prepareMinistryClerkDecision(FINANCE_OFFICE_ID, id, FINANCE_CLERK, true, "metadata", "");
        vm.prank(FINANCE_CLERK);
        vm.expectRevert(
            abi.encodeWithSelector(IDecisionApp.NotMinistrySigner.selector, FINANCE_OFFICE_ID, FINANCE_CLERK)
        );
        decisionApp.cancelMinistryDecision(id);
        vm.prank(MINISTER_OF_FINANCE);
        decisionApp.cancelMinistryDecision(id);
        assertEq(uint8(decisionApp.getDecision(id).status), uint8(DecisionTypes.DecisionStatus.Canceled));
        vm.prank(MINISTER_OF_FINANCE);
        vm.expectRevert(abi.encodeWithSelector(IDecisionApp.DecisionAlreadyFinalized.selector, id));
        decisionApp.executeMinistryDecision(id);
        assertFalse(officeRegistry.isOfficeClerk(FINANCE_OFFICE_ID, FINANCE_CLERK));
    }

    function test_MinistryDecision_AddsClerkAndClerkPreparesTokenTransfer() public {
        bytes32 clerkDecisionId = keccak256("decision.ministry.add-clerk");

        vm.prank(MINISTER_OF_FINANCE);
        decisionApp.prepareMinistryClerkDecision(
            FINANCE_OFFICE_ID,
            clerkDecisionId,
            FINANCE_CLERK,
            true,
            keccak256("add-finance-clerk"),
            "ipfs://add-finance-clerk"
        );

        vm.prank(FINANCE_CLERK);
        vm.expectRevert(
            abi.encodeWithSelector(IDecisionApp.NotMinistrySigner.selector, FINANCE_OFFICE_ID, FINANCE_CLERK)
        );
        decisionApp.executeMinistryDecision(clerkDecisionId);

        vm.prank(MINISTER_OF_FINANCE);
        decisionApp.executeMinistryDecision(clerkDecisionId);
        assertEq(
            uint256(officeRegistry.roleOf(FINANCE_OFFICE_ID, FINANCE_CLERK)), uint256(OfficeTypes.OfficeRole.Clerk)
        );

        bytes32 transferDecisionId = keccak256("decision.ministry.usdc-transfer");
        uint256 amount = 75_000e6;
        usdc.mint(MINISTER_OF_FINANCE, amount);

        vm.prank(FINANCE_CLERK);
        decisionApp.prepareMinistryTokenTransferDecision(
            FINANCE_OFFICE_ID,
            transferDecisionId,
            address(usdc),
            TREASURY_RECIPIENT,
            amount,
            keccak256("clerk-prepared-transfer"),
            "ipfs://clerk-prepared-transfer"
        );

        DecisionTypes.DecisionRecord memory prepared = decisionApp.getDecision(transferDecisionId);
        assertEq(prepared.preparedBy, FINANCE_CLERK);
        assertEq(prepared.source, MINISTER_OF_FINANCE);

        vm.prank(MINISTER_OF_FINANCE);
        usdc.approve(address(decisionApp), amount);

        vm.prank(MINISTER_OF_FINANCE);
        decisionApp.executeMinistryDecision(transferDecisionId);

        assertEq(usdc.balanceOf(TREASURY_RECIPIENT), amount);
        assertEq(usdc.balanceOf(MINISTER_OF_FINANCE), 0);
    }

    function test_MinistryDecision_TransfersAndStakesLLMForRecipientPerson() public {
        bytes32 decisionId = keccak256("decision.ministry.llm-stake");
        uint256 amount = 1_250;
        llmToken.mint(MINISTER_OF_FINANCE, amount);

        vm.prank(MINISTER_OF_FINANCE);
        decisionApp.prepareMinistryLlmStakeDecision(
            FINANCE_OFFICE_ID,
            decisionId,
            RECIPIENT_PERSON_ID,
            amount,
            keccak256("stake-recipient-llm"),
            "ipfs://stake-recipient-llm"
        );

        vm.prank(MINISTER_OF_FINANCE);
        llmToken.approve(address(decisionApp), amount);

        vm.prank(MINISTER_OF_FINANCE);
        decisionApp.executeMinistryDecision(decisionId);

        assertEq(stakeRegistry.activeStakeOf(RECIPIENT_PERSON_ID), amount);
        assertEq(llmToken.balanceOf(address(decisionApp)), 0);
        assertEq(llmToken.balanceOf(address(stakingVault)), amount);
        assertEq(llmToken.balanceOf(MINISTER_OF_FINANCE), 0);
    }

    function _seedCongressTerm(uint256 cycleId) internal {
        uint64 nominationStart = uint64(block.timestamp);
        ElectionTypes.CongressCycleInput memory cycleInput = ElectionTypes.CongressCycleInput({
            nominationStart: nominationStart,
            votingStart: nominationStart + 1,
            votingEnd: nominationStart + 2,
            votingPowerSnapshotBlock: uint48(block.number),
            seatCount: 3,
            runnerUpCount: 1,
            maxCandidateCount: 4,
            policy: address(decisionApp),
            policyReference: keccak256(abi.encode("decision.test.policy", cycleId))
        });

        address[] memory rankedCandidates = new address[](4);
        rankedCandidates[0] = CONGRESS_MEMBER_ONE;
        rankedCandidates[1] = CONGRESS_MEMBER_TWO;
        rankedCandidates[2] = CONGRESS_MEMBER_THREE;
        rankedCandidates[3] = CONGRESS_RUNNER_UP;

        int256[] memory rankedVoteTotals = new int256[](4);

        vm.startPrank(address(congressAuthority));
        congressCandidateRegistry.createCycle(cycleId, cycleInput);
        congressCandidateRegistry.registerCandidate(
            cycleId, CONGRESS_MEMBER_ONE, bytes32(uint256(1)), keccak256("candidate-one"), "ipfs://candidate-one"
        );
        congressCandidateRegistry.registerCandidate(
            cycleId, CONGRESS_MEMBER_TWO, bytes32(uint256(2)), keccak256("candidate-two"), "ipfs://candidate-two"
        );
        congressCandidateRegistry.registerCandidate(
            cycleId, CONGRESS_MEMBER_THREE, bytes32(uint256(3)), keccak256("candidate-three"), "ipfs://candidate-three"
        );
        congressCandidateRegistry.registerCandidate(
            cycleId,
            CONGRESS_RUNNER_UP,
            bytes32(uint256(4)),
            keccak256("candidate-runner-up"),
            "ipfs://candidate-runner-up"
        );
        congressCandidateRegistry.finalizeCycle(
            cycleId,
            ElectionTypes.CongressFinalizationInput({
                rankedCandidates: rankedCandidates,
                rankedVoteTotals: rankedVoteTotals,
                electedCount: 3,
                runnerUpCount: 1
            })
        );
        vm.stopPrank();
    }

    function _registerIdentity(bytes32 personId, address wallet) internal {
        vm.startPrank(address(identityAuthority));
        identityRegistry.setIdentityRecord(personId, _defaultIdentityInput());
        identityRegistry.setWalletLink(personId, wallet, IdentityTypes.WalletLinkStatus.Active);
        vm.stopPrank();
    }

    function _registerOffice(bytes32 officeId, OfficeTypes.OfficeKind kind, string memory name) internal {
        vm.prank(address(officeAuthority));
        officeRegistry.registerOffice(officeId, kind, name, MINISTER_OF_FINANCE);
    }

    function _defaultIdentityInput() internal pure returns (IdentityTypes.IdentityRecordInput memory input) {
        return IdentityTypes.IdentityRecordInput({
            metadataHash: keccak256("decision.identity"),
            metadataURI: "ipfs://decision-identity",
            verificationStatus: IdentityTypes.VerificationStatus.Verified,
            citizenshipStatus: IdentityTypes.CitizenshipStatus.Citizen,
            ageClass: IdentityTypes.AgeClass.Adult,
            correctionFlag: false,
            finalSuspension: false
        });
    }
}
