// SPDX-License-Identifier: MIT
pragma solidity 0.9.0;

import {Test} from "forge-std/Test.sol";

import {USDCLendingPoolApp} from "../../contracts/apps/USDCLendingPoolApp.sol";
import {ConstitutionKernel} from "../../contracts/core/ConstitutionKernel.sol";
import {IIdentityRegistry} from "../../contracts/interfaces/IIdentityRegistry.sol";
import {IInterestRatePolicy} from "../../contracts/interfaces/IInterestRatePolicy.sol";
import {IStakeLienRegistry} from "../../contracts/interfaces/IStakeLienRegistry.sol";
import {IStakeRegistry} from "../../contracts/interfaces/IStakeRegistry.sol";
import {IUSDCLendingPoolApp} from "../../contracts/interfaces/IUSDCLendingPoolApp.sol";
import {KernelModuleIds} from "../../contracts/libraries/KernelModuleIds.sol";
import {MockModule} from "../../contracts/mocks/MockModule.sol";
import {MockUSDC} from "../../contracts/mocks/MockUSDC.sol";
import {CitizenEligibilityPolicy} from "../../contracts/policies/CitizenEligibilityPolicy.sol";
import {FixedLlmUsdcPriceOraclePolicy} from "../../contracts/policies/FixedLlmUsdcPriceOraclePolicy.sol";
import {KinkedInterestRatePolicy} from "../../contracts/policies/KinkedInterestRatePolicy.sol";
import {LendingRiskParameterPolicy} from "../../contracts/policies/LendingRiskParameterPolicy.sol";
import {UnstakingPolicy} from "../../contracts/policies/UnstakingPolicy.sol";
import {IdentityRegistry} from "../../contracts/registries/IdentityRegistry.sol";
import {StakeLienRegistry} from "../../contracts/registries/StakeLienRegistry.sol";
import {StakeRegistry} from "../../contracts/registries/StakeRegistry.sol";
import {IdentityTypes} from "../../contracts/types/IdentityTypes.sol";
import {LendingTypes} from "../../contracts/types/LendingTypes.sol";

contract ConstantInterestRatePolicy is IInterestRatePolicy {
    uint256 private constant RAY = 1e27;
    uint256 private constant BPS = 10_000;

    uint256 private immutable _ratePerSecondRay;

    constructor(uint256 ratePerSecondRay_) {
        _ratePerSecondRay = ratePerSecondRay_;
    }

    /// @inheritdoc IInterestRatePolicy
    function ray() external pure returns (uint256 ray_) {
        return RAY;
    }

    /// @inheritdoc IInterestRatePolicy
    function borrowRatePerSecond(uint256) external view returns (uint256 rateRay) {
        return _ratePerSecondRay;
    }

    /// @inheritdoc IInterestRatePolicy
    function supplyRatePerSecond(uint256 utilizationRay, uint16 reserveFactorBps)
        external
        view
        returns (uint256 rateRay)
    {
        return (_ratePerSecondRay * utilizationRay / RAY) * (BPS - reserveFactorBps) / BPS;
    }
}

/// @notice Shared setup for the lending pool, citizens and supplier deposits.
abstract contract LlmBackedUSDCFixture is Test {
    uint256 internal constant ONE_LLM = 1e18;
    uint256 internal constant MINIMUM_RETAINED_STAKE = 5_000 * ONE_LLM;
    uint256 internal constant USDC_UNIT = 1_000_000;
    uint256 internal constant BORROW_CAP = 1_000_000 * USDC_UNIT;
    uint64 internal constant WELFARE_PERIOD = 30 days;
    uint16 internal constant ANNUAL_UNSTAKE_RATE_BPS = 1_000;

    bytes32 internal constant BORROWER_PERSON_ID = bytes32(uint256(1));
    bytes32 internal constant LIQUIDATOR_PERSON_ID = bytes32(uint256(2));

    address internal constant BORROWER = address(0xB0AA);
    address internal constant LIQUIDATOR = address(0x1A11D);
    address internal constant LP = address(0x1EAD);

    ConstitutionKernel internal kernel;
    MockModule internal identityAuthority;
    MockModule internal stakeAuthority;
    MockModule internal treasury;
    IdentityRegistry internal identityRegistry;
    StakeRegistry internal stakeRegistry;
    StakeLienRegistry internal stakeLienRegistry;
    CitizenEligibilityPolicy internal citizenEligibilityPolicy;
    UnstakingPolicy internal unstakingPolicy;
    MockUSDC internal usdc;
    FixedLlmUsdcPriceOraclePolicy internal oraclePolicy;
    KinkedInterestRatePolicy internal interestRatePolicy;
    LendingRiskParameterPolicy internal riskParameterPolicy;
    USDCLendingPoolApp internal lendingPool;

    function setUp() public virtual {
        kernel = new ConstitutionKernel(address(this));

        identityAuthority = new MockModule(keccak256("identity-authority"));
        stakeAuthority = new MockModule(keccak256("stake-authority"));
        treasury = new MockModule(keccak256("treasury"));

        identityRegistry = new IdentityRegistry(address(kernel));
        stakeRegistry = new StakeRegistry(address(kernel));
        stakeLienRegistry = new StakeLienRegistry(address(kernel));
        // The lien registry sources the retained floor from the citizenship policy, so it must be registered.
        citizenEligibilityPolicy =
            new CitizenEligibilityPolicy(address(identityRegistry), address(stakeRegistry), MINIMUM_RETAINED_STAKE);
        unstakingPolicy = new UnstakingPolicy(address(stakeRegistry), WELFARE_PERIOD, ANNUAL_UNSTAKE_RATE_BPS);
        usdc = new MockUSDC();
        oraclePolicy = new FixedLlmUsdcPriceOraclePolicy(address(usdc), USDC_UNIT);
        interestRatePolicy = new KinkedInterestRatePolicy(500, 800, 10_000, 8e26);
        // The fixture uses 30% LTV, a 40% liquidation threshold, a 15% bonus, a 15% reserve factor
        // and no per-person borrow cap.
        riskParameterPolicy = new LendingRiskParameterPolicy(3_000, 4_000, 1_500, 1_500, 0);
        lendingPool = new USDCLendingPoolApp(
            address(kernel),
            address(usdc),
            address(identityRegistry),
            address(stakeRegistry),
            address(stakeLienRegistry),
            BORROW_CAP
        );

        bytes32[] memory moduleIds = new bytes32[](12);
        address[] memory moduleAddresses = new address[](12);

        moduleIds[0] = KernelModuleIds.IDENTITY_REGISTRY;
        moduleAddresses[0] = address(identityRegistry);
        moduleIds[1] = KernelModuleIds.IDENTITY_REGISTRY_AUTHORITY;
        moduleAddresses[1] = address(identityAuthority);
        moduleIds[2] = KernelModuleIds.STAKE_REGISTRY;
        moduleAddresses[2] = address(stakeRegistry);
        moduleIds[3] = KernelModuleIds.STAKE_REGISTRY_AUTHORITY;
        moduleAddresses[3] = address(stakeAuthority);
        moduleIds[4] = KernelModuleIds.STAKE_LIEN_REGISTRY;
        moduleAddresses[4] = address(stakeLienRegistry);
        moduleIds[5] = KernelModuleIds.STAKE_LIEN_REGISTRY_AUTHORITY;
        moduleAddresses[5] = address(lendingPool);
        moduleIds[6] = KernelModuleIds.STAKE_LIQUIDATION_AUTHORITY;
        moduleAddresses[6] = address(lendingPool);
        moduleIds[7] = KernelModuleIds.TREASURY_VAULT;
        moduleAddresses[7] = address(treasury);
        moduleIds[8] = KernelModuleIds.LLM_USDC_PRICE_ORACLE_POLICY;
        moduleAddresses[8] = address(oraclePolicy);
        moduleIds[9] = KernelModuleIds.USDC_INTEREST_RATE_POLICY;
        moduleAddresses[9] = address(interestRatePolicy);
        moduleIds[10] = KernelModuleIds.LENDING_RISK_PARAMETER_POLICY;
        moduleAddresses[10] = address(riskParameterPolicy);
        moduleIds[11] = KernelModuleIds.CITIZEN_ELIGIBILITY_POLICY;
        moduleAddresses[11] = address(citizenEligibilityPolicy);

        kernel.bootstrapSetModules(moduleIds, moduleAddresses);
        kernel.bootstrapSetModule(KernelModuleIds.LLM_STAKING_VAULT, address(stakeAuthority));
        kernel.bootstrapSetModule(KernelModuleIds.USDC_LENDING_POOL_APP, address(lendingPool));
        kernel.bootstrapSetModule(KernelModuleIds.UNSTAKING_POLICY, address(unstakingPolicy));

        _registerCitizen(BORROWER_PERSON_ID, BORROWER, 10_000 * ONE_LLM);
        _registerCitizen(LIQUIDATOR_PERSON_ID, LIQUIDATOR, MINIMUM_RETAINED_STAKE);
        _fundAndDeposit(LP, 10_000 * USDC_UNIT);
    }

    function _assertExactBorrowQuote(bytes32 personId, address borrower) internal {
        uint256 quoted = lendingPool.maxBorrowable(personId);
        assertGt(quoted, 0);
        // One more unit must fail, but the quote itself must be executable before an explicit checkpoint.
        vm.prank(borrower);
        vm.expectRevert();
        lendingPool.borrow(quoted + 1);
        vm.prank(borrower);
        lendingPool.borrow(quoted);
        assertEq(lendingPool.maxBorrowable(personId), 0);
    }

    function _fundAndDeposit(address liquidityProvider, uint256 amount) internal {
        usdc.mint(liquidityProvider, amount);

        vm.startPrank(liquidityProvider);
        usdc.approve(address(lendingPool), amount);
        lendingPool.deposit(amount, liquidityProvider);
        vm.stopPrank();
    }

    function _registerCitizen(bytes32 personId, address wallet, uint256 stakeAmount) internal {
        vm.prank(address(identityAuthority));
        identityRegistry.setIdentityRecord(personId, _defaultIdentityInput());

        vm.prank(address(identityAuthority));
        identityRegistry.setWalletLink(personId, wallet, IdentityTypes.WalletLinkStatus.Active);

        vm.prank(address(stakeAuthority));
        stakeRegistry.increaseStake(personId, stakeAmount);

        vm.prank(address(stakeAuthority));
        stakeRegistry.setProtectedStakeFloor(personId, MINIMUM_RETAINED_STAKE);
    }

    function _defaultIdentityInput() internal pure returns (IdentityTypes.IdentityRecordInput memory input) {
        input = IdentityTypes.IdentityRecordInput({
            metadataHash: keccak256("metadata"),
            metadataURI: "ipfs://metadata",
            verificationStatus: IdentityTypes.VerificationStatus.Verified,
            citizenshipStatus: IdentityTypes.CitizenshipStatus.Citizen,
            ageClass: IdentityTypes.AgeClass.Adult,
            correctionFlag: false,
            finalSuspension: false
        });
    }
}

/// @notice Covers USDC lending backed by active LLM above the captured retained floor.
contract LlmBackedUSDCTest is LlmBackedUSDCFixture {
    function test_SuppliersCanBoundMintedAndBurnedShares() public {
        uint256 assets = 100 * USDC_UNIT;
        usdc.mint(LP, assets);
        uint256 sharesBefore = lendingPool.balanceOf(LP);
        vm.startPrank(LP);
        usdc.approve(address(lendingPool), assets);
        vm.expectPartialRevert(IUSDCLendingPoolApp.ShareLimitViolated.selector);
        lendingPool.depositWithMinShares(assets, LP, assets + 1);
        assertEq(lendingPool.balanceOf(LP), sharesBefore);
        assertEq(lendingPool.depositWithMinShares(assets, LP, assets), assets);
        vm.expectPartialRevert(IUSDCLendingPoolApp.ShareLimitViolated.selector);
        lendingPool.withdrawWithMaxShares(assets, LP, assets - 1);
        assertEq(lendingPool.withdrawWithMaxShares(assets, LP, assets), assets);
        vm.stopPrank();
        assertEq(lendingPool.balanceOf(LP), sharesBefore);
        assertEq(usdc.balanceOf(LP), assets);
    }

    function test_MaxBorrowableUsesAccruedAggregateCapBeforeCheckpoint() public {
        vm.startPrank(address(stakeAuthority));
        stakeRegistry.increaseStake(BORROWER_PERSON_ID, 4_000_000 * ONE_LLM);
        stakeRegistry.increaseStake(LIQUIDATOR_PERSON_ID, 5_000 * ONE_LLM);
        vm.stopPrank();
        _fundAndDeposit(LP, 2_000_000 * USDC_UNIT);
        vm.prank(BORROWER);
        lendingPool.borrow(BORROW_CAP - 100 * USDC_UNIT);
        skip(1 days);

        uint256 quoted = lendingPool.maxBorrowable(LIQUIDATOR_PERSON_ID);
        assertEq(quoted, 0);
        assertGt(lendingPool.currentDebtOf(BORROWER_PERSON_ID), BORROW_CAP);
        vm.prank(LIQUIDATOR);
        vm.expectPartialRevert(IUSDCLendingPoolApp.BorrowCapExceeded.selector);
        lendingPool.borrow(100 * USDC_UNIT);
        lendingPool.accrueInterest();
        assertEq(lendingPool.maxBorrowable(LIQUIDATOR_PERSON_ID), 0);
    }

    function test_MaxBorrowableIsZeroForUnknownOrIneligiblePerson() public {
        assertEq(lendingPool.maxBorrowable(bytes32(uint256(999))), 0);
        IdentityTypes.IdentityRecord memory record = identityRegistry.getIdentityRecord(BORROWER_PERSON_ID);
        vm.prank(address(identityAuthority));
        identityRegistry.setIdentityRecord(
            BORROWER_PERSON_ID,
            IdentityTypes.IdentityRecordInput({
                metadataHash: record.metadataHash,
                metadataURI: record.metadataURI,
                verificationStatus: record.verificationStatus,
                citizenshipStatus: IdentityTypes.CitizenshipStatus.Suspended,
                ageClass: record.ageClass,
                correctionFlag: record.correctionFlag,
                finalSuspension: true
            })
        );
        assertEq(lendingPool.maxBorrowable(BORROWER_PERSON_ID), 0);
    }

    function testFuzz_MaxBorrowableExactlyInvertsCollateralRounding(uint64 elapsed, uint96 initialBorrow) public {
        uint256 firstBorrow = bound(uint256(initialBorrow), 1, 1_000 * USDC_UNIT);
        vm.prank(BORROWER);
        lendingPool.borrow(firstBorrow);
        skip(bound(uint256(elapsed), 1, 180 days));
        _assertExactBorrowQuote(BORROWER_PERSON_ID, BORROWER);
    }

    function testFuzz_MaxBorrowableExactlyInvertsPersonCapRounding(uint64 elapsed) public {
        LendingRiskParameterPolicy capped =
            new LendingRiskParameterPolicy(3_000, 4_000, 1_500, 1_500, 1_200 * USDC_UNIT);
        kernel.bootstrapSetModule(KernelModuleIds.LENDING_RISK_PARAMETER_POLICY, address(capped));
        vm.prank(BORROWER);
        lendingPool.borrow(1_000 * USDC_UNIT);
        skip(bound(uint256(elapsed), 1, 180 days));
        _assertExactBorrowQuote(BORROWER_PERSON_ID, BORROWER);
    }

    function testFuzz_MaxBorrowableIncludesAccruedReserves(uint64 elapsed) public {
        vm.prank(address(stakeAuthority));
        stakeRegistry.increaseStake(BORROWER_PERSON_ID, 1_000_000 * ONE_LLM);
        vm.prank(BORROWER);
        lendingPool.borrow(9_000 * USDC_UNIT);
        skip(bound(uint256(elapsed), 1, 180 days));
        assertLt(lendingPool.maxBorrowable(BORROWER_PERSON_ID), lendingPool.availableLiquidity());
        _assertExactBorrowQuote(BORROWER_PERSON_ID, BORROWER);
    }

    function testFuzz_MaxBorrowableExactlyInvertsAggregateCapRounding(uint64 elapsed) public {
        vm.startPrank(address(stakeAuthority));
        stakeRegistry.increaseStake(BORROWER_PERSON_ID, 4_000_000 * ONE_LLM);
        stakeRegistry.increaseStake(LIQUIDATOR_PERSON_ID, 4_000_000 * ONE_LLM);
        vm.stopPrank();
        _fundAndDeposit(LP, 2_000_000 * USDC_UNIT);
        vm.prank(BORROWER);
        lendingPool.borrow(BORROW_CAP - 100_000 * USDC_UNIT);
        skip(bound(uint256(elapsed), 1, 30 days));
        _assertExactBorrowQuote(LIQUIDATOR_PERSON_ID, LIQUIDATOR);
    }

    function test_InterfacesExposeSelectors() public pure {
        assertTrue(IStakeLienRegistry.increaseLien.selector != bytes4(0));
        assertTrue(IStakeLienRegistry.retainedStakeFloorOf.selector != bytes4(0));
        assertTrue(IStakeRegistry.requiredActiveStakeFloorOf.selector != bytes4(0));
        assertTrue(IStakeRegistry.transferActiveStake.selector != bytes4(0));
        assertTrue(IUSDCLendingPoolApp.borrow.selector != bytes4(0));
        assertTrue(IUSDCLendingPoolApp.liquidate.selector != bytes4(0));
        assertTrue(IUSDCLendingPoolApp.repayFor.selector != bytes4(0));
    }

    function test_BorrowUsesOnlyStakeAboveRetainedFiveThousandAndLocksSurplus() public {
        assertEq(lendingPool.maxBorrowable(BORROWER_PERSON_ID), 1_500 * USDC_UNIT);

        vm.startPrank(BORROWER);
        lendingPool.borrow(1_000 * USDC_UNIT);
        vm.stopPrank();

        assertEq(usdc.balanceOf(BORROWER), 1_000 * USDC_UNIT);
        assertEq(lendingPool.currentDebtOf(BORROWER_PERSON_ID), 1_000 * USDC_UNIT);
        assertEq(stakeLienRegistry.lienedStakeOf(BORROWER_PERSON_ID), 5_000 * ONE_LLM);
        assertEq(stakeRegistry.requiredActiveStakeFloorOf(BORROWER_PERSON_ID), 10_000 * ONE_LLM);

        // The lien lifts the required floor up to the full active stake, so nothing is releasable.
        assertFalse(unstakingPolicy.canUnstake(BORROWER_PERSON_ID));
        vm.expectRevert(abi.encodeWithSelector(IStakeRegistry.NothingToUnstake.selector, BORROWER_PERSON_ID));
        vm.prank(address(stakeAuthority));
        stakeRegistry.unstake(BORROWER_PERSON_ID);
    }

    function test_ActiveLendingLienCannotBeBypassedBySlashing() public {
        vm.prank(BORROWER);
        lendingPool.borrow(1_000 * USDC_UNIT);

        vm.prank(address(stakeAuthority));
        vm.expectRevert(
            abi.encodeWithSelector(
                IStakeRegistry.ProtectedStakeFloorBreached.selector,
                BORROWER_PERSON_ID,
                10_000 * ONE_LLM - 1,
                10_000 * ONE_LLM
            )
        );
        stakeRegistry.slashStake(BORROWER_PERSON_ID, 1);
    }

    function test_BorrowRequiresCurrentCitizenEligibility() public {
        IdentityTypes.IdentityRecordInput memory input = _defaultIdentityInput();
        input.citizenshipStatus = IdentityTypes.CitizenshipStatus.Revoked;
        vm.prank(address(identityAuthority));
        identityRegistry.setIdentityRecord(BORROWER_PERSON_ID, input);

        vm.prank(BORROWER);
        vm.expectRevert(abi.encodeWithSelector(IUSDCLendingPoolApp.BorrowerNotEligible.selector, BORROWER_PERSON_ID));
        lendingPool.borrow(100 * USDC_UNIT);
    }

    function test_RiskParameterPolicy_RejectsEconomicallyInvalidBounds() public {
        vm.expectRevert(
            abi.encodeWithSelector(
                LendingRiskParameterPolicy.InvalidLiquidationThreshold.selector, uint16(0), uint16(0)
            )
        );
        new LendingRiskParameterPolicy(0, 0, 1_500, 1_500, 0);

        // Threshold must sit strictly above max LTV so a fresh max-LTV borrow is not already liquidatable.
        vm.expectRevert(
            abi.encodeWithSelector(
                LendingRiskParameterPolicy.InvalidLiquidationThreshold.selector, uint16(4_000), uint16(4_000)
            )
        );
        new LendingRiskParameterPolicy(4_000, 4_000, 1_500, 1_500, 0);

        // Threshold above the 90% ceiling leaves no headroom for seizure plus bonus.
        vm.expectRevert(
            abi.encodeWithSelector(
                LendingRiskParameterPolicy.InvalidLiquidationThreshold.selector, uint16(3_000), uint16(9_500)
            )
        );
        new LendingRiskParameterPolicy(3_000, 9_500, 1_500, 1_500, 0);

        vm.expectRevert(
            abi.encodeWithSelector(LendingRiskParameterPolicy.InvalidLiquidationBonus.selector, uint16(2_500))
        );
        new LendingRiskParameterPolicy(3_000, 4_000, 2_500, 1_500, 0);

        vm.expectRevert(abi.encodeWithSelector(LendingRiskParameterPolicy.InvalidReserveFactor.selector, uint16(6_000)));
        new LendingRiskParameterPolicy(3_000, 4_000, 1_500, 6_000, 0);

        // At the threshold, the debt plus the liquidation bonus cannot exceed collateral.
        vm.expectRevert(
            abi.encodeWithSelector(
                LendingRiskParameterPolicy.UnsafeLiquidationParameters.selector, uint16(9_000), uint16(2_000)
            )
        );
        new LendingRiskParameterPolicy(8_000, 9_000, 2_000, 1_500, 0);
    }

    function test_ZeroMaxLtvClosesDrawsWithoutConsultingTheOracleAndCanBeReplaced() public {
        LendingRiskParameterPolicy closed = new LendingRiskParameterPolicy(0, 4_000, 1_500, 1_500, 0);
        kernel.bootstrapSetModule(KernelModuleIds.LENDING_RISK_PARAMETER_POLICY, address(closed));
        kernel.bootstrapSetModule(KernelModuleIds.LLM_USDC_PRICE_ORACLE_POLICY, address(treasury));
        assertEq(lendingPool.maxBorrowable(BORROWER_PERSON_ID), 0);
        vm.prank(BORROWER);
        vm.expectRevert(IUSDCLendingPoolApp.BorrowingDisabled.selector);
        lendingPool.borrow(1);

        kernel.bootstrapSetModule(KernelModuleIds.LLM_USDC_PRICE_ORACLE_POLICY, address(oraclePolicy));
        kernel.bootstrapSetModule(KernelModuleIds.LENDING_RISK_PARAMETER_POLICY, address(riskParameterPolicy));
        assertEq(lendingPool.maxBorrowable(BORROWER_PERSON_ID), 1_500 * USDC_UNIT);
        vm.prank(BORROWER);
        lendingPool.borrow(1_500 * USDC_UNIT);
        assertEq(lendingPool.currentDebtOf(BORROWER_PERSON_ID), 1_500 * USDC_UNIT);
    }

    function test_ZeroMaxLtvStillAllowsPledgingRepayingAndWithdrawing() public {
        vm.prank(BORROWER);
        lendingPool.borrow(1_000 * USDC_UNIT);
        LendingRiskParameterPolicy closed = new LendingRiskParameterPolicy(0, 4_000, 1_500, 1_500, 0);
        kernel.bootstrapSetModule(KernelModuleIds.LENDING_RISK_PARAMETER_POLICY, address(closed));
        vm.prank(address(stakeAuthority));
        stakeRegistry.increaseStake(BORROWER_PERSON_ID, 1_000 * ONE_LLM);

        vm.startPrank(BORROWER);
        vm.expectRevert(IUSDCLendingPoolApp.BorrowingDisabled.selector);
        lendingPool.borrow(1);
        lendingPool.pledgeStake(1_000 * ONE_LLM);
        assertEq(stakeLienRegistry.lienedStakeOf(BORROWER_PERSON_ID), 6_000 * ONE_LLM);
        assertEq(lendingPool.currentDebtOf(BORROWER_PERSON_ID), 1_000 * USDC_UNIT);
        assertEq(usdc.balanceOf(BORROWER), 1_000 * USDC_UNIT);
        usdc.approve(address(lendingPool), 1_000 * USDC_UNIT);
        lendingPool.repay(1_000 * USDC_UNIT);
        vm.expectPartialRevert(IUSDCLendingPoolApp.NoDebt.selector);
        lendingPool.pledgeStake(1);
        vm.stopPrank();
        assertEq(stakeLienRegistry.loanBookOf(BORROWER_PERSON_ID), address(0));
        assertEq(stakeLienRegistry.lienedStakeOf(BORROWER_PERSON_ID), 0);

        vm.prank(LP);
        lendingPool.withdraw(10_000 * USDC_UNIT, LP);
        assertEq(usdc.balanceOf(LP), 10_000 * USDC_UNIT);
    }

    function test_ZeroMaxLtvStillAllowsLiquidationAndWriteOffWithoutTakingUnpledgedStake() public {
        vm.prank(BORROWER);
        lendingPool.borrow(1_250 * USDC_UNIT);
        vm.prank(address(stakeAuthority));
        stakeRegistry.increaseStake(BORROWER_PERSON_ID, 1_000 * ONE_LLM);
        LendingRiskParameterPolicy closed = new LendingRiskParameterPolicy(0, 4_000, 1_500, 1_500, 0);
        kernel.bootstrapSetModule(KernelModuleIds.LENDING_RISK_PARAMETER_POLICY, address(closed));
        FixedLlmUsdcPriceOraclePolicy crash = new FixedLlmUsdcPriceOraclePolicy(address(usdc), 115_000);
        kernel.bootstrapSetModule(KernelModuleIds.LLM_USDC_PRICE_ORACLE_POLICY, address(crash));

        usdc.mint(LIQUIDATOR, 500 * USDC_UNIT);
        vm.startPrank(LIQUIDATOR);
        usdc.approve(address(lendingPool), 500 * USDC_UNIT);
        (, uint256 seized) = lendingPool.liquidate(BORROWER_PERSON_ID, 500 * USDC_UNIT);
        vm.stopPrank();
        assertEq(seized, 5_000 * ONE_LLM);
        assertEq(lendingPool.healthFactorOf(BORROWER_PERSON_ID), 0);
        (uint256 writtenOff,,) = lendingPool.absorbBadDebt(BORROWER_PERSON_ID);
        assertEq(writtenOff, 750 * USDC_UNIT);
        assertEq(stakeRegistry.activeStakeOf(BORROWER_PERSON_ID), 6_000 * ONE_LLM);
        assertEq(stakeLienRegistry.loanBookOf(BORROWER_PERSON_ID), address(0));
    }

    function test_PledgeRequiresTheActiveBorrowerAndAvailableStake() public {
        vm.prank(BORROWER);
        lendingPool.borrow(1_000 * USDC_UNIT);
        vm.prank(LP);
        vm.expectPartialRevert(IUSDCLendingPoolApp.WalletNotActive.selector);
        lendingPool.pledgeStake(1);
        vm.prank(LIQUIDATOR);
        vm.expectPartialRevert(IUSDCLendingPoolApp.NoDebt.selector);
        lendingPool.pledgeStake(1);
        vm.startPrank(BORROWER);
        vm.expectPartialRevert(IUSDCLendingPoolApp.InvalidAmount.selector);
        lendingPool.pledgeStake(0);
        vm.expectPartialRevert(IStakeLienRegistry.LienExceedsActiveStake.selector);
        lendingPool.pledgeStake(1);
        vm.stopPrank();
        assertEq(stakeLienRegistry.lienedStakeOf(BORROWER_PERSON_ID), 5_000 * ONE_LLM);
    }

    function test_GovernanceRepointOfRiskPolicyRetunesLivePool() public {
        // At 1 USDC per LLM and 30% LTV, 5,000 surplus LLM allow a loan of 1,500 USDC.
        assertEq(lendingPool.maxBorrowable(BORROWER_PERSON_ID), 1_500 * USDC_UNIT);

        // The pool uses the new 50% LTV as soon as governance replaces the policy.
        LendingRiskParameterPolicy loosenedPolicy = new LendingRiskParameterPolicy(5_000, 6_000, 1_500, 1_500, 0);
        kernel.bootstrapSetModule(KernelModuleIds.LENDING_RISK_PARAMETER_POLICY, address(loosenedPolicy));

        assertEq(lendingPool.maxBorrowable(BORROWER_PERSON_ID), 2_500 * USDC_UNIT);

        vm.prank(BORROWER);
        lendingPool.borrow(2_500 * USDC_UNIT);
        assertEq(lendingPool.currentDebtOf(BORROWER_PERSON_ID), 2_500 * USDC_UNIT);
    }

    function test_PerPersonBorrowCapLimitsASingleBorrower() public {
        // Governance repoints to a policy with an 800 USDC per-person cap (30% LTV otherwise unchanged).
        LendingRiskParameterPolicy cappedPolicy =
            new LendingRiskParameterPolicy(3_000, 4_000, 1_500, 1_500, 800 * USDC_UNIT);
        kernel.bootstrapSetModule(KernelModuleIds.LENDING_RISK_PARAMETER_POLICY, address(cappedPolicy));

        // Collateral would allow 1,500 USDC, but the per-person cap clamps borrowable to 800.
        assertEq(lendingPool.maxBorrowable(BORROWER_PERSON_ID), 800 * USDC_UNIT);

        vm.expectRevert(
            abi.encodeWithSelector(
                IUSDCLendingPoolApp.BorrowExceedsPerPersonCap.selector,
                BORROWER_PERSON_ID,
                801 * USDC_UNIT,
                800 * USDC_UNIT
            )
        );
        vm.prank(BORROWER);
        lendingPool.borrow(801 * USDC_UNIT);

        vm.prank(BORROWER);
        lendingPool.borrow(800 * USDC_UNIT);
        assertEq(lendingPool.currentDebtOf(BORROWER_PERSON_ID), 800 * USDC_UNIT);
    }

    function test_GovernanceCanSwapPriceOracleWithoutRedeployingPool() public {
        // Governance switches to an oracle that values one LLM at 2 USDC.
        FixedLlmUsdcPriceOraclePolicy repricedOracle = new FixedLlmUsdcPriceOraclePolicy(address(usdc), 2 * USDC_UNIT);
        kernel.bootstrapSetModule(KernelModuleIds.LLM_USDC_PRICE_ORACLE_POLICY, address(repricedOracle));

        assertEq(lendingPool.priceOraclePolicy(), address(repricedOracle));
        // The new oracle values 5,000 LLM at 10,000 USDC. At 30% LTV that allows a 3,000 USDC loan.
        assertEq(lendingPool.maxBorrowable(BORROWER_PERSON_ID), 3_000 * USDC_UNIT);
    }

    function test_HigherProtectedFloorReducesBorrowCollateral() public {
        vm.prank(address(stakeAuthority));
        stakeRegistry.setProtectedStakeFloor(BORROWER_PERSON_ID, 8_000 * ONE_LLM);

        assertEq(lendingPool.maxBorrowable(BORROWER_PERSON_ID), 600 * USDC_UNIT);

        vm.expectRevert(
            abi.encodeWithSelector(
                IUSDCLendingPoolApp.BorrowWouldBreachLtv.selector, BORROWER_PERSON_ID, 601 * USDC_UNIT, 600 * USDC_UNIT
            )
        );
        vm.prank(BORROWER);
        lendingPool.borrow(601 * USDC_UNIT);

        vm.prank(BORROWER);
        lendingPool.borrow(600 * USDC_UNIT);

        assertEq(stakeLienRegistry.lienedStakeOf(BORROWER_PERSON_ID), 2_000 * ONE_LLM);
        assertEq(stakeRegistry.requiredActiveStakeFloorOf(BORROWER_PERSON_ID), 10_000 * ONE_LLM);
    }

    function test_RepayReleasesLienAndRestoresNormalUnstakingFloor() public {
        vm.prank(BORROWER);
        lendingPool.borrow(1_000 * USDC_UNIT);

        usdc.mint(BORROWER, 1_000 * USDC_UNIT);
        vm.startPrank(BORROWER);
        usdc.approve(address(lendingPool), 1_000 * USDC_UNIT);
        lendingPool.repay(1_000 * USDC_UNIT);
        vm.stopPrank();

        assertEq(lendingPool.currentDebtOf(BORROWER_PERSON_ID), 0);
        assertEq(stakeLienRegistry.lienedStakeOf(BORROWER_PERSON_ID), 0);
        assertEq(stakeRegistry.requiredActiveStakeFloorOf(BORROWER_PERSON_ID), MINIMUM_RETAINED_STAKE);
        assertTrue(unstakingPolicy.canUnstake(BORROWER_PERSON_ID));

        // With the lien released, the normal discrete unstake works again and starts a welfare period.
        uint256 expectedPortion = unstakingPolicy.unstakePortion(stakeRegistry.activeStakeOf(BORROWER_PERSON_ID));
        vm.prank(address(stakeAuthority));
        (uint256 releasedAmount, uint64 welfareUntil) = stakeRegistry.unstake(BORROWER_PERSON_ID);
        assertEq(releasedAmount, expectedPortion);
        assertGt(releasedAmount, 0);
        assertTrue(stakeRegistry.isInWelfare(BORROWER_PERSON_ID));
        assertEq(stakeRegistry.welfareUntilOf(BORROWER_PERSON_ID), welfareUntil);
    }

    function test_FullRepaymentCannotBeBrickedByAccrualRounding() public {
        vm.prank(BORROWER);
        lendingPool.borrow(10 * USDC_UNIT);

        for (uint256 i; i < 6; ++i) {
            skip(12);
            lendingPool.accrueInterest();
        }

        uint256 debt = lendingPool.currentDebtOf(BORROWER_PERSON_ID);
        usdc.mint(BORROWER, debt);
        vm.startPrank(BORROWER);
        usdc.approve(address(lendingPool), debt);
        lendingPool.repay(debt);
        vm.stopPrank();

        assertEq(lendingPool.currentDebtOf(BORROWER_PERSON_ID), 0);
        assertEq(lendingPool.totalBorrows(), 0);
    }

    function test_RepayForAllowsDebtRepaymentAfterBorrowerWalletRevocation() public {
        vm.prank(BORROWER);
        lendingPool.borrow(1_000 * USDC_UNIT);

        vm.prank(address(identityAuthority));
        identityRegistry.setWalletLink(BORROWER_PERSON_ID, BORROWER, IdentityTypes.WalletLinkStatus.Revoked);

        usdc.mint(LIQUIDATOR, 1_000 * USDC_UNIT);
        vm.startPrank(LIQUIDATOR);
        usdc.approve(address(lendingPool), 1_000 * USDC_UNIT);
        lendingPool.repayFor(BORROWER_PERSON_ID, 1_000 * USDC_UNIT);
        vm.stopPrank();

        assertEq(lendingPool.currentDebtOf(BORROWER_PERSON_ID), 0);
        assertEq(stakeLienRegistry.lienedStakeOf(BORROWER_PERSON_ID), 0);
    }

    function test_NonBorrowerCanUnstakeBelowRetainedFloor() public {
        // Drop the borrower's protected floor to zero while they hold no lien.
        vm.prank(address(stakeAuthority));
        stakeRegistry.setProtectedStakeFloor(BORROWER_PERSON_ID, 0);

        assertEq(stakeLienRegistry.lienedStakeOf(BORROWER_PERSON_ID), 0);
        assertEq(stakeLienRegistry.minimumRetainedStake(), MINIMUM_RETAINED_STAKE);

        // Without a lien, the 5,000 retained minimum does not apply.
        assertEq(stakeRegistry.requiredActiveStakeFloorOf(BORROWER_PERSON_ID), 0);
        assertTrue(unstakingPolicy.canUnstake(BORROWER_PERSON_ID));

        uint256 expectedPortion = unstakingPolicy.unstakePortion(10_000 * ONE_LLM);
        vm.prank(address(stakeAuthority));
        (uint256 releasedAmount,) = stakeRegistry.unstake(BORROWER_PERSON_ID);
        assertEq(releasedAmount, expectedPortion);
        assertGt(releasedAmount, 0);
    }

    function test_HealthyPositionCannotBeLiquidated() public {
        vm.prank(BORROWER);
        lendingPool.borrow(1_000 * USDC_UNIT);

        assertGt(lendingPool.healthFactorOf(BORROWER_PERSON_ID), lendingPool.HEALTH_FACTOR_SCALE());

        usdc.mint(LIQUIDATOR, 1_000 * USDC_UNIT);
        vm.startPrank(LIQUIDATOR);
        usdc.approve(address(lendingPool), 1_000 * USDC_UNIT);
        vm.expectRevert(
            abi.encodeWithSelector(
                IUSDCLendingPoolApp.LiquidationNotAllowed.selector,
                BORROWER_PERSON_ID,
                lendingPool.healthFactorOf(BORROWER_PERSON_ID)
            )
        );
        lendingPool.liquidate(BORROWER_PERSON_ID, 1_000 * USDC_UNIT);
        vm.stopPrank();
    }

    function test_LendersCannotWithdrawBorrowedLiquidity() public {
        vm.prank(BORROWER);
        lendingPool.borrow(1_250 * USDC_UNIT);

        assertEq(lendingPool.availableLiquidity(), 8_750 * USDC_UNIT);

        vm.expectRevert(
            abi.encodeWithSelector(
                IUSDCLendingPoolApp.InsufficientLiquidity.selector, 8_750 * USDC_UNIT, 8_751 * USDC_UNIT
            )
        );
        vm.prank(LP);
        lendingPool.withdraw(8_751 * USDC_UNIT, LP);
    }

    function test_LiquidationTransfersSeizedStakeAsActiveStakeAndDoesNotBypassWelfare() public {
        vm.prank(BORROWER);
        lendingPool.borrow(1_250 * USDC_UNIT);

        FixedLlmUsdcPriceOraclePolicy lowerPriceOracle = new FixedLlmUsdcPriceOraclePolicy(address(usdc), USDC_UNIT / 2);
        kernel.bootstrapSetModule(KernelModuleIds.LLM_USDC_PRICE_ORACLE_POLICY, address(lowerPriceOracle));
        assertLt(lendingPool.healthFactorOf(BORROWER_PERSON_ID), lendingPool.HEALTH_FACTOR_SCALE());

        uint256 borrowerDebt = lendingPool.currentDebtOf(BORROWER_PERSON_ID);
        uint256 borrowerStakeBefore = stakeRegistry.activeStakeOf(BORROWER_PERSON_ID);
        uint256 liquidatorStakeBefore = stakeRegistry.activeStakeOf(LIQUIDATOR_PERSON_ID);

        usdc.mint(LIQUIDATOR, borrowerDebt);
        vm.startPrank(LIQUIDATOR);
        usdc.approve(address(lendingPool), borrowerDebt);
        (uint256 repaidAmount, uint256 seizedStake) = lendingPool.liquidate(BORROWER_PERSON_ID, borrowerDebt);
        vm.stopPrank();

        assertEq(repaidAmount, borrowerDebt);
        assertGt(seizedStake, 0);
        assertEq(lendingPool.currentDebtOf(BORROWER_PERSON_ID), 0);
        assertEq(stakeLienRegistry.lienedStakeOf(BORROWER_PERSON_ID), 0);
        assertEq(stakeRegistry.activeStakeOf(BORROWER_PERSON_ID), borrowerStakeBefore - seizedStake);
        assertEq(stakeRegistry.activeStakeOf(LIQUIDATOR_PERSON_ID), liquidatorStakeBefore + seizedStake);

        // The liquidator receives active stake. The usual unstaking limits and welfare period apply.
        assertTrue(unstakingPolicy.canUnstake(LIQUIDATOR_PERSON_ID));
        vm.prank(address(stakeAuthority));
        (uint256 released, uint64 welfareUntil) = stakeRegistry.unstake(LIQUIDATOR_PERSON_ID);

        assertGt(released, 0);
        assertLt(released, seizedStake);
        assertTrue(stakeRegistry.isInWelfare(LIQUIDATOR_PERSON_ID));
        assertEq(stakeRegistry.welfareUntilOf(LIQUIDATOR_PERSON_ID), welfareUntil);
    }

    function test_AbsorbBadDebt_RevertsWhileCollateralIsStillSeizable() public {
        vm.prank(BORROWER);
        lendingPool.borrow(1_000 * USDC_UNIT);

        // The pool cannot write off debt while 5,000 LLM remain available for liquidation.
        vm.expectRevert(
            abi.encodeWithSelector(IUSDCLendingPoolApp.PositionNotBadDebt.selector, BORROWER_PERSON_ID, 5_000 * ONE_LLM)
        );
        lendingPool.absorbBadDebt(BORROWER_PERSON_ID);
    }

    function test_AbsorbBadDebt_WritesOffResidualAfterCollateralExhausted() public {
        vm.prank(BORROWER);
        lendingPool.borrow(1_250 * USDC_UNIT);

        // Governance sets a new manual oracle price of 0.115 USDC per LLM.
        FixedLlmUsdcPriceOraclePolicy crashedOracle = new FixedLlmUsdcPriceOraclePolicy(address(usdc), 115_000);
        kernel.bootstrapSetModule(KernelModuleIds.LLM_USDC_PRICE_ORACLE_POLICY, address(crashedOracle));

        // A liquidator seizes all 5,000 LLM of surplus by repaying 500 USDC (500 * 1.15 bonus = 575 USDC).
        usdc.mint(LIQUIDATOR, 500 * USDC_UNIT);
        vm.startPrank(LIQUIDATOR);
        usdc.approve(address(lendingPool), 500 * USDC_UNIT);
        (, uint256 seizedStake) = lendingPool.liquidate(BORROWER_PERSON_ID, 500 * USDC_UNIT);
        vm.stopPrank();
        assertEq(seizedStake, 5_000 * ONE_LLM);
        assertEq(stakeRegistry.activeStakeOf(BORROWER_PERSON_ID), MINIMUM_RETAINED_STAKE);

        uint256 residualDebt = lendingPool.currentDebtOf(BORROWER_PERSON_ID);
        assertEq(residualDebt, 750 * USDC_UNIT);
        uint256 managedBefore = lendingPool.totalManagedAssets();

        // Only the protected floor remains. The pool can write off the remaining debt.
        (uint256 writtenOff, uint256 coveredByReserves, uint256 supplierShortfall) =
            lendingPool.absorbBadDebt(BORROWER_PERSON_ID);

        assertEq(writtenOff, 750 * USDC_UNIT);
        assertEq(coveredByReserves, 0); // no interest accrued in this block, so reserves are empty
        assertEq(supplierShortfall, 750 * USDC_UNIT);
        assertEq(lendingPool.currentDebtOf(BORROWER_PERSON_ID), 0);
        assertEq(lendingPool.totalBorrows(), 0);
        assertEq(stakeLienRegistry.lienedStakeOf(BORROWER_PERSON_ID), 0);
        // The loss reduces the value of supplier shares.
        assertEq(lendingPool.totalManagedAssets(), managedBefore - supplierShortfall);

        // A USDC transfer from the treasury restores the share value.
        usdc.mint(address(lendingPool), supplierShortfall);
        assertEq(lendingPool.totalManagedAssets(), managedBefore);
    }

    function test_AbsorbBadDebt_DoesNotCountUntouchableCitizenshipFloorAsRecoverable() public {
        vm.prank(BORROWER);
        lendingPool.borrow(1_250 * USDC_UNIT);

        FixedLlmUsdcPriceOraclePolicy crashedOracle = new FixedLlmUsdcPriceOraclePolicy(address(usdc), 250_000);
        kernel.bootstrapSetModule(KernelModuleIds.LLM_USDC_PRICE_ORACLE_POLICY, address(crashedOracle));

        // Rounding the 15% bonus up makes this exact repayment seize all 5,000 LLM of surplus.
        uint256 liquidationRepayment = 1_086_956_521;
        usdc.mint(LIQUIDATOR, liquidationRepayment);
        vm.startPrank(LIQUIDATOR);
        usdc.approve(address(lendingPool), liquidationRepayment);
        (, uint256 seizedStake) = lendingPool.liquidate(BORROWER_PERSON_ID, liquidationRepayment);
        vm.stopPrank();

        assertEq(seizedStake, 5_000 * ONE_LLM);
        assertEq(stakeRegistry.activeStakeOf(BORROWER_PERSON_ID), MINIMUM_RETAINED_STAKE);
        assertEq(stakeLienRegistry.lienedStakeOf(BORROWER_PERSON_ID), 0);

        uint256 residualDebt = lendingPool.currentDebtOf(BORROWER_PERSON_ID);
        assertEq(residualDebt, 163_043_479);

        // The retained citizenship floor cannot be seized, so it must not block clearing the residual debt.
        (uint256 writtenOff,,) = lendingPool.absorbBadDebt(BORROWER_PERSON_ID);
        assertEq(writtenOff, residualDebt);
        assertEq(lendingPool.currentDebtOf(BORROWER_PERSON_ID), 0);
    }

    function test_AbsorbBadDebt_UsesSmallestEffectiveScaledDebtRepayment() public {
        uint256 seizableStake = 4e12;
        vm.prank(address(stakeAuthority));
        stakeRegistry.setProtectedStakeFloor(BORROWER_PERSON_ID, 10_000 * ONE_LLM - seizableStake);

        vm.prank(BORROWER);
        lendingPool.borrow(1);

        skip(1);
        lendingPool.accrueInterest();
        assertEq(lendingPool.currentDebtOf(BORROWER_PERSON_ID), 2);

        FixedLlmUsdcPriceOraclePolicy lowerPriceOracle = new FixedLlmUsdcPriceOraclePolicy(address(usdc), USDC_UNIT / 2);
        kernel.bootstrapSetModule(KernelModuleIds.LLM_USDC_PRICE_ORACLE_POLICY, address(lowerPriceOracle));

        vm.prank(LIQUIDATOR);
        vm.expectRevert(abi.encodeWithSelector(IUSDCLendingPoolApp.InvalidAmount.selector, 0));
        lendingPool.liquidate(BORROWER_PERSON_ID, 1);

        vm.prank(LIQUIDATOR);
        vm.expectRevert(
            abi.encodeWithSelector(
                IUSDCLendingPoolApp.InsufficientLiquidationCollateral.selector, BORROWER_PERSON_ID, seizableStake, 6e12
            )
        );
        lendingPool.liquidate(BORROWER_PERSON_ID, 2);

        (uint256 writtenOff,,) = lendingPool.absorbBadDebt(BORROWER_PERSON_ID);
        assertEq(writtenOff, 2);
        assertEq(lendingPool.currentDebtOf(BORROWER_PERSON_ID), 0);
    }

    function test_ProtectedFloorCannotExceedActiveStakeNetOfLien() public {
        vm.prank(BORROWER);
        lendingPool.borrow(1_250 * USDC_UNIT);

        uint256 activeStake = stakeRegistry.activeStakeOf(BORROWER_PERSON_ID);
        uint256 newProtectedFloor = activeStake - 1;
        uint256 requiredFloor = newProtectedFloor + stakeLienRegistry.lienedStakeOf(BORROWER_PERSON_ID);
        vm.prank(address(stakeAuthority));
        vm.expectRevert(
            abi.encodeWithSelector(
                IStakeRegistry.ProtectedStakeFloorBreached.selector, BORROWER_PERSON_ID, activeStake, requiredFloor
            )
        );
        stakeRegistry.setProtectedStakeFloor(BORROWER_PERSON_ID, newProtectedFloor);

        assertEq(stakeRegistry.protectedStakeFloorOf(BORROWER_PERSON_ID), MINIMUM_RETAINED_STAKE);
    }

    function test_CitizenshipFloorIncreaseDoesNotFreezeExistingLiquidation() public {
        vm.prank(BORROWER);
        lendingPool.borrow(1_250 * USDC_UNIT);

        assertEq(stakeLienRegistry.retainedStakeFloorOf(BORROWER_PERSON_ID), MINIMUM_RETAINED_STAKE);
        CitizenEligibilityPolicy higherCitizenshipFloor =
            new CitizenEligibilityPolicy(address(identityRegistry), address(stakeRegistry), 9_000 * ONE_LLM);
        kernel.bootstrapSetModule(KernelModuleIds.CITIZEN_ELIGIBILITY_POLICY, address(higherCitizenshipFloor));
        assertEq(stakeLienRegistry.minimumRetainedStake(), 9_000 * ONE_LLM);
        assertEq(stakeLienRegistry.retainedStakeFloorOf(BORROWER_PERSON_ID), MINIMUM_RETAINED_STAKE);

        FixedLlmUsdcPriceOraclePolicy lowerPriceOracle = new FixedLlmUsdcPriceOraclePolicy(address(usdc), USDC_UNIT / 2);
        kernel.bootstrapSetModule(KernelModuleIds.LLM_USDC_PRICE_ORACLE_POLICY, address(lowerPriceOracle));

        uint256 debt = lendingPool.currentDebtOf(BORROWER_PERSON_ID);
        usdc.mint(LIQUIDATOR, debt);
        vm.startPrank(LIQUIDATOR);
        usdc.approve(address(lendingPool), debt);
        lendingPool.liquidate(BORROWER_PERSON_ID, debt);
        vm.stopPrank();

        assertEq(lendingPool.currentDebtOf(BORROWER_PERSON_ID), 0);
        assertEq(stakeLienRegistry.lienedStakeOf(BORROWER_PERSON_ID), 0);
        assertEq(stakeLienRegistry.retainedStakeFloorOf(BORROWER_PERSON_ID), 9_000 * ONE_LLM);
    }

    function test_PriceOracleMustPriceThePoolsUsdc() public {
        // Every collateral read must reject an oracle that prices a different token.
        MockUSDC otherToken = new MockUSDC();
        FixedLlmUsdcPriceOraclePolicy wrongOracle = new FixedLlmUsdcPriceOraclePolicy(address(otherToken), USDC_UNIT);
        kernel.bootstrapSetModule(KernelModuleIds.LLM_USDC_PRICE_ORACLE_POLICY, address(wrongOracle));

        vm.expectRevert(abi.encodeWithSelector(IUSDCLendingPoolApp.InvalidToken.selector, address(wrongOracle)));
        lendingPool.maxBorrowable(BORROWER_PERSON_ID);

        vm.expectRevert(abi.encodeWithSelector(IUSDCLendingPoolApp.InvalidToken.selector, address(wrongOracle)));
        vm.prank(BORROWER);
        lendingPool.borrow(100 * USDC_UNIT);
    }

    function test_SamePersonCannotHoldSecondActiveWalletForSelfLiquidation() public {
        address secondBorrowerWallet = address(0xB0AB);

        vm.expectRevert(
            abi.encodeWithSelector(IIdentityRegistry.PersonAlreadyHasActiveWallet.selector, BORROWER_PERSON_ID)
        );
        vm.prank(address(identityAuthority));
        identityRegistry.setWalletLink(BORROWER_PERSON_ID, secondBorrowerWallet, IdentityTypes.WalletLinkStatus.Active);
    }

    function test_FixedRateAccrualIsIndependentOfCheckpointFrequency() public {
        ConstantInterestRatePolicy constantRatePolicy = new ConstantInterestRatePolicy(uint256(1e27) / 365 days);
        kernel.bootstrapSetModule(KernelModuleIds.USDC_INTEREST_RATE_POLICY, address(constantRatePolicy));

        vm.prank(BORROWER);
        lendingPool.borrow(1_000 * USDC_UNIT);

        uint256 snapshotId = vm.snapshotState();
        skip(365 days);
        lendingPool.accrueInterest();
        uint256 singleCheckpointDebt = lendingPool.currentDebtOf(BORROWER_PERSON_ID);
        uint256 singleCheckpointBorrows = lendingPool.totalBorrows();
        uint256 singleCheckpointReserves = lendingPool.totalReserves();
        uint256 singleCheckpointIndex = lendingPool.borrowIndex();

        assertTrue(vm.revertToState(snapshotId));
        for (uint256 i; i < 365; ++i) {
            skip(1 days);
            lendingPool.accrueInterest();
        }

        assertEq(lendingPool.currentDebtOf(BORROWER_PERSON_ID), singleCheckpointDebt);
        assertEq(lendingPool.totalBorrows(), singleCheckpointBorrows);
        assertEq(lendingPool.totalReserves(), singleCheckpointReserves);
        assertEq(lendingPool.borrowIndex(), singleCheckpointIndex);
    }

    function test_DonatedCashCannotRepriceTheElapsedInterestInterval() public {
        vm.prank(BORROWER);
        lendingPool.borrow(1_000 * USDC_UNIT);

        skip(365 days);
        uint256 debtAtCachedRate = lendingPool.currentDebtOf(BORROWER_PERSON_ID);

        usdc.mint(address(lendingPool), 1_000_000 * USDC_UNIT);
        lendingPool.accrueInterest();

        assertEq(lendingPool.currentDebtOf(BORROWER_PERSON_ID), debtAtCachedRate);
    }

    function test_NewInterestPolicyCannotRepriceTheElapsedInterestInterval() public {
        ConstantInterestRatePolicy initialRatePolicy = new ConstantInterestRatePolicy(uint256(1e27) / (20 * 365 days));
        ConstantInterestRatePolicy replacementRatePolicy = new ConstantInterestRatePolicy(uint256(1e27) / 365 days);
        kernel.bootstrapSetModule(KernelModuleIds.USDC_INTEREST_RATE_POLICY, address(initialRatePolicy));

        vm.prank(BORROWER);
        lendingPool.borrow(1_000 * USDC_UNIT);

        skip(365 days);
        uint256 debtAtInitialRate = lendingPool.currentDebtOf(BORROWER_PERSON_ID);

        kernel.bootstrapSetModule(KernelModuleIds.USDC_INTEREST_RATE_POLICY, address(replacementRatePolicy));
        lendingPool.accrueInterest();
        assertEq(lendingPool.currentDebtOf(BORROWER_PERSON_ID), debtAtInitialRate);

        skip(1 days);
        assertGt(lendingPool.currentDebtOf(BORROWER_PERSON_ID), debtAtInitialRate);
    }

    function test_InterestAccrualPaysLendersAndProtocolReserves() public {
        vm.prank(BORROWER);
        lendingPool.borrow(1_250 * USDC_UNIT);

        uint256 managedAssetsBefore = lendingPool.totalManagedAssets();
        skip(365 days);
        lendingPool.accrueInterest();

        assertGt(lendingPool.totalManagedAssets(), managedAssetsBefore);
        assertGt(lendingPool.totalReserves(), 0);

        LendingTypes.RatePreview memory preview = lendingPool.ratePreview();
        assertGt(preview.borrowRatePerSecondRay, 0);
        assertGt(preview.supplyRatePerSecondRay, 0);
    }

    function test_ProtocolReservesRemainFirstLossCapital() public {
        vm.prank(BORROWER);
        lendingPool.borrow(1_250 * USDC_UNIT);

        skip(365 days);
        lendingPool.accrueInterest();

        uint256 reserves = lendingPool.totalReserves();
        assertGt(reserves, 0);
        assertEq(lendingPool.totalReserves(), reserves);
        assertEq(lendingPool.availableLiquidity(), usdc.balanceOf(address(lendingPool)) - reserves);
    }
}
