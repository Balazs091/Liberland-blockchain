// SPDX-License-Identifier: MIT
pragma solidity 0.9.0;

import {console2} from "forge-std/console2.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {IERC20Metadata} from "@openzeppelin/contracts/token/ERC20/extensions/IERC20Metadata.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

import {VerifiedOfficer} from "../contracts/libraries/VerifiedOfficer.sol";
import {CabinetApp} from "../contracts/apps/CabinetApp.sol";
import {CountryRepresentativeElections} from "../contracts/registries/CountryRepresentativeElections.sol";
import {CompanyRegistryApp} from "../contracts/apps/CompanyRegistryApp.sol";
import {CongressElectionApp} from "../contracts/apps/CongressElectionApp.sol";
import {DecisionApp} from "../contracts/apps/DecisionApp.sol";
import {HeadOfStateApp} from "../contracts/apps/HeadOfStateApp.sol";
import {IdentityApp} from "../contracts/apps/IdentityApp.sol";
import {CivicAppealReview} from "../contracts/apps/CivicAppealReview.sol";
import {InitialSetupAuthority} from "../contracts/apps/InitialSetupAuthority.sol";
import {JusticeApp} from "../contracts/apps/JusticeApp.sol";
import {JusticeIdentityWriter} from "../contracts/apps/JusticeIdentityWriter.sol";
import {LandRegistryApp} from "../contracts/apps/LandRegistryApp.sol";
import {LLMStakingVault} from "../contracts/apps/LLMStakingVault.sol";
import {MinistryTreasury} from "../contracts/apps/MinistryTreasury.sol";
import {OfficeExecutor} from "../contracts/apps/OfficeExecutor.sol";
import {PayoutQueue} from "../contracts/apps/PayoutQueue.sol";
import {PublicVetoApp} from "../contracts/apps/PublicVetoApp.sol";
import {ReferendumApp} from "../contracts/apps/ReferendumApp.sol";
import {SenateApp} from "../contracts/apps/SenateApp.sol";
import {TreasuryVault} from "../contracts/apps/TreasuryVault.sol";
import {USDCLendingPoolApp} from "../contracts/apps/USDCLendingPoolApp.sol";
import {ActionTimelock} from "../contracts/core/ActionTimelock.sol";
import {ConstitutionKernel} from "../contracts/core/ConstitutionKernel.sol";
import {GovernanceRouter} from "../contracts/core/GovernanceRouter.sol";
import {ITreasurySpendingPolicy} from "../contracts/interfaces/ITreasurySpendingPolicy.sol";
import {LiberlandMerit} from "../contracts/tokens/LiberlandMerit.sol";
import {ILLMToken} from "../contracts/interfaces/ILLMToken.sol";
import {KernelModuleIds} from "../contracts/libraries/KernelModuleIds.sol";
import {CandidateEligibilityPolicy} from "../contracts/policies/CandidateEligibilityPolicy.sol";
import {CitizenEligibilityPolicy} from "../contracts/policies/CitizenEligibilityPolicy.sol";
import {JusticeCitizenEligibilityPolicy} from "../contracts/policies/JusticeCitizenEligibilityPolicy.sol";
import {CongressElectionPolicy} from "../contracts/policies/CongressElectionPolicy.sol";
import {FixedLlmUsdcPriceOraclePolicy} from "../contracts/policies/FixedLlmUsdcPriceOraclePolicy.sol";
import {KinkedInterestRatePolicy} from "../contracts/policies/KinkedInterestRatePolicy.sol";
import {LendingRiskParameterPolicy} from "../contracts/policies/LendingRiskParameterPolicy.sol";
import {LandPartyPolicy} from "../contracts/policies/LandPartyPolicy.sol";
import {OfficePermissionPolicy} from "../contracts/policies/OfficePermissionPolicy.sol";
import {ReferendumPolicy} from "../contracts/policies/ReferendumPolicy.sol";
import {SenatePowersPolicy} from "../contracts/policies/SenatePowersPolicy.sol";
import {TreasurySpendingPolicy} from "../contracts/policies/TreasurySpendingPolicy.sol";
import {UnstakingPolicy} from "../contracts/policies/UnstakingPolicy.sol";
import {VotingPowerPolicy} from "../contracts/policies/VotingPowerPolicy.sol";
import {BudgetEnvelopeRegistry} from "../contracts/registries/BudgetEnvelopeRegistry.sol";
import {CongressCandidateRegistry} from "../contracts/registries/CongressCandidateRegistry.sol";
import {CompanyRegistry} from "../contracts/registries/CompanyRegistry.sol";
import {ExecutiveRegistry} from "../contracts/registries/ExecutiveRegistry.sol";
import {ElectorateRegistry} from "../contracts/registries/ElectorateRegistry.sol";
import {IdentityRegistry} from "../contracts/registries/IdentityRegistry.sol";
import {JusticeCompensation} from "../contracts/registries/JusticeCompensation.sol";
import {JusticeDecisions} from "../contracts/registries/JusticeDecisions.sol";
import {LandRegistry} from "../contracts/registries/LandRegistry.sol";
import {LegislationRegistry} from "../contracts/registries/LegislationRegistry.sol";
import {MembershipRegistry} from "../contracts/registries/MembershipRegistry.sol";
import {ModuleUpgradePlanRegistry} from "../contracts/registries/ModuleUpgradePlanRegistry.sol";
import {OfficeRegistry} from "../contracts/registries/OfficeRegistry.sol";
import {PresidentRegistry} from "../contracts/registries/PresidentRegistry.sol";
import {ReferendumRegistry} from "../contracts/registries/ReferendumRegistry.sol";
import {SenateSeatRegistry} from "../contracts/registries/SenateSeatRegistry.sol";
import {StakeRegistry} from "../contracts/registries/StakeRegistry.sol";
import {StakeLienRegistry} from "../contracts/registries/StakeLienRegistry.sol";
import {GovernanceTypes} from "../contracts/types/GovernanceTypes.sol";
import {IdentityTypes} from "../contracts/types/IdentityTypes.sol";
import {JusticeTypes} from "../contracts/types/JusticeTypes.sol";
import {MembershipTypes} from "../contracts/types/MembershipTypes.sol";
import {OfficeTypes} from "../contracts/types/OfficeTypes.sol";
import {EthereumMainnetParameters} from "./parameters/EthereumMainnetParameters.sol";
import {DeploymentScriptBase} from "./DeploymentScriptBase.sol";

contract Deploy is DeploymentScriptBase {
    // Constructed only in the local script VM, before broadcasting. The cap is the sole token immutable.
    bytes32 private immutable _meritRuntimeHash = address(new LiberlandMerit(address(this), 1)).codehash;

    using SafeERC20 for IERC20;
    // Production and demo schedules use separate manifests so faster demo cycles cannot change production.
    uint256 internal constant ONE_LLM = EthereumMainnetParameters.ONE_LLM;
    uint256 internal constant MINIMUM_CITIZEN_STAKE = EthereumMainnetParameters.MINIMUM_CITIZEN_STAKE;
    uint256 internal constant MINIMUM_CANDIDATE_STAKE = EthereumMainnetParameters.MINIMUM_CANDIDATE_STAKE;
    uint256 internal constant CANDIDATE_BOND_REQUIREMENT = EthereumMainnetParameters.CANDIDATE_BOND_REQUIREMENT;
    uint64 internal constant WELFARE_PERIOD = EthereumMainnetParameters.WELFARE_PERIOD;
    // At 1,064 bps per year, each 30-day withdrawal releases about 0.875% of the remaining stake.
    // Twelve withdrawals release about 10% of the original stake before floors and rounding.
    uint16 internal constant ANNUAL_UNSTAKE_RATE_BPS = EthereumMainnetParameters.ANNUAL_UNSTAKE_RATE_BPS;
    uint256 internal constant CITIZEN_QUORUM = EthereumMainnetParameters.CITIZEN_QUORUM;
    uint256 internal constant CONGRESS_QUORUM = EthereumMainnetParameters.CONGRESS_QUORUM;
    uint256 internal constant CITIZEN_PROPOSAL_BOND = EthereumMainnetParameters.CITIZEN_PROPOSAL_BOND;
    uint256 internal constant CONSTITUTIONAL_FOR_VOTER_QUORUM =
        EthereumMainnetParameters.CONSTITUTIONAL_FOR_VOTER_QUORUM;
    uint16 internal constant CONSTITUTIONAL_FOR_STAKE_BPS = EthereumMainnetParameters.CONSTITUTIONAL_FOR_STAKE_BPS;
    uint32 internal constant CONGRESS_SEAT_COUNT = EthereumMainnetParameters.CONGRESS_SEAT_COUNT;
    uint32 internal constant CONGRESS_RUNNER_UP_COUNT = EthereumMainnetParameters.CONGRESS_RUNNER_UP_COUNT;
    uint32 internal constant CONGRESS_MAX_CANDIDATE_COUNT = EthereumMainnetParameters.CONGRESS_MAX_CANDIDATE_COUNT;
    uint64 internal constant MINIMUM_NOMINATION_DURATION = EthereumMainnetParameters.MINIMUM_NOMINATION_DURATION;
    uint64 internal constant MINIMUM_ELECTION_VOTING_DURATION =
        EthereumMainnetParameters.MINIMUM_ELECTION_VOTING_DURATION;
    uint64 internal constant MAX_SCHEDULE_LEAD_TIME = EthereumMainnetParameters.MAX_SCHEDULE_LEAD_TIME;
    uint64 internal constant ELECTION_CYCLE_DURATION = EthereumMainnetParameters.ELECTION_CYCLE_DURATION;
    uint32 internal constant SENATE_CANCELLATION_THRESHOLD = EthereumMainnetParameters.SENATE_CANCELLATION_THRESHOLD;
    uint64 internal constant DISBURSEMENT_SUSPENSION_PERIOD = EthereumMainnetParameters.DISBURSEMENT_SUSPENSION_PERIOD;
    uint256 internal constant PUBLIC_VETO_THRESHOLD = EthereumMainnetParameters.PUBLIC_VETO_THRESHOLD;
    uint64 internal constant IDENTITY_MIGRATION_DELAY = EthereumMainnetParameters.IDENTITY_MIGRATION_DELAY;
    uint64 internal constant PRESIDENT_TERM = EthereumMainnetParameters.PRESIDENT_TERM;
    uint256 internal constant LAUNCH_LLM_USDC_PRICE = EthereumMainnetParameters.LAUNCH_LLM_USDC_PRICE;
    uint256 internal constant LENDING_BORROW_CAP = EthereumMainnetParameters.LENDING_BORROW_CAP;

    bytes32 internal constant FINANCE_OFFICE_ID = keccak256("office.ministry-finance");
    bytes32 internal constant IDENTITY_OFFICE_ID = keccak256("office.identity");
    bytes32 internal constant LAND_OFFICE_ID = keccak256("office.land");
    bytes32 internal constant COMPANY_REGISTRY_OFFICE_ID = keccak256("office.company-registry");

    ConstitutionKernel internal _kernel;
    ActionTimelock internal _timelock;
    GovernanceRouter internal _router;
    IdentityRegistry internal _identityRegistry;
    StakeRegistry internal _stakeRegistry;
    ElectorateRegistry internal _electorateRegistry;
    LLMStakingVault internal _stakingVault;
    StakeLienRegistry internal _stakeLienRegistry;
    LegislationRegistry internal _legislationRegistry;
    ModuleUpgradePlanRegistry internal _moduleUpgradePlanRegistry;
    ReferendumRegistry internal _referendumRegistry;
    CongressCandidateRegistry internal _congressCandidateRegistry;
    SenateSeatRegistry internal _senateSeatRegistry;
    LandRegistry internal _landRegistry;
    CompanyRegistry internal _companyRegistry;
    TreasuryVault internal _treasuryVault;
    BudgetEnvelopeRegistry internal _budgetEnvelopeRegistry;
    OfficeRegistry internal _officeRegistry;
    PresidentRegistry internal _presidentRegistry;
    ExecutiveRegistry internal _executiveRegistry;
    InitialSetupAuthority internal _initialSetupAuthority;
    CitizenEligibilityPolicy internal _citizenEligibilityPolicy;
    UnstakingPolicy internal _unstakingPolicy;
    VotingPowerPolicy internal _votingPowerPolicy;
    CandidateEligibilityPolicy internal _candidateEligibilityPolicy;
    CongressElectionPolicy internal _congressElectionPolicy;
    ReferendumPolicy internal _referendumPolicy;
    SenatePowersPolicy internal _senatePowersPolicy;
    LandPartyPolicy internal _landPartyPolicy;
    OfficePermissionPolicy internal _officePermissionPolicy;
    TreasurySpendingPolicy internal _treasurySpendingPolicy;
    FixedLlmUsdcPriceOraclePolicy internal _llmUsdcOracle;
    KinkedInterestRatePolicy internal _lendingInterestRatePolicy;
    LendingRiskParameterPolicy internal _lendingRiskPolicy;
    CongressElectionApp internal _congressElectionApp;
    ReferendumApp internal _referendumApp;
    SenateApp internal _senateApp;
    PublicVetoApp internal _publicVetoApp;
    DecisionApp internal _decisionApp;
    HeadOfStateApp internal _headOfStateApp;
    CabinetApp internal _cabinetApp;
    IdentityApp internal _identityApp;
    CivicAppealReview internal _civicAppealReview;
    JusticeApp internal _justiceApp;
    JusticeIdentityWriter internal _justiceIdentityWriter;
    MembershipRegistry internal _membershipRegistry;
    JusticeDecisions internal _justiceDecisions;
    JusticeCompensation internal _justiceCompensation;
    LandRegistryApp internal _landRegistryApp;
    CountryRepresentativeElections internal _countryRepresentativeElections;
    CompanyRegistryApp internal _companyRegistryApp;
    PayoutQueue internal _payoutQueue;
    OfficeExecutor internal _officeExecutor;
    USDCLendingPoolApp internal _lendingPool;
    MinistryTreasury internal _ministryTreasury;

    address internal _financeOfficeAdmin;
    address internal _identityOfficeAdmin;
    address internal _landOfficeAdmin;
    address internal _companyRegistryOfficeAdmin;
    address internal _llmTokenAddress;
    address internal _usdcTokenAddress;
    ITreasurySpendingPolicy.AssetSpendingLimit[] internal _treasuryAssetLimits;
    uint256 internal _genesisCitizenCount;
    uint32 internal _genesisSenateSeatCount;
    uint32 internal _genesisCongressSeatCount;
    uint256 internal _genesisCongressContinuityCycleId;
    uint64 internal _genesisCongressContinuityEnd;
    bool internal _justiceEnabled;
    JusticeTypes.Charter internal _justiceCharter;
    bytes32[][5] internal _justiceRosters;

    struct GenesisCitizen {
        bytes32 personId;
        address wallet;
        uint256 activeStake;
    }

    struct JusticeDeployment {
        bool enabled;
        address app;
        address identityWriter;
        address membershipRegistry;
        address decisions;
        address compensation;
        JusticeTypes.Charter charter;
        bytes32 rostersHash;
    }

    struct Deployment {
        address deployer;
        address llmToken;
        address usdcToken;
        address kernel;
        address timelock;
        address router;
        address initialSetupAuthority;
        address identityRegistry;
        address stakeRegistry;
        address stakingVault;
        address stakeLienRegistry;
        address electorateRegistry;
        address legislationRegistry;
        address moduleUpgradePlanRegistry;
        address referendumRegistry;
        address congressCandidateRegistry;
        address senateSeatRegistry;
        address landRegistry;
        address companyRegistry;
        address treasuryVault;
        address budgetEnvelopeRegistry;
        address officeRegistry;
        address presidentRegistry;
        address executiveRegistry;
        address citizenEligibilityPolicy;
        address unstakingPolicy;
        address votingPowerPolicy;
        address candidateEligibilityPolicy;
        address congressElectionPolicy;
        address referendumPolicy;
        address senatePowersPolicy;
        address landPartyPolicy;
        address officePermissionPolicy;
        address treasurySpendingPolicy;
        address llmUsdcOracle;
        address lendingInterestRatePolicy;
        address lendingRiskPolicy;
        address congressElectionApp;
        address referendumApp;
        address referendumProposalValidator;
        address senateApp;
        address publicVetoApp;
        address decisionApp;
        address headOfStateApp;
        address cabinetApp;
        address identityApp;
        address civicAppealReview;
        address landRegistryApp;
        address countryRepresentativeElections;
        address companyRegistryApp;
        address payoutQueue;
        address officeExecutor;
        address lendingPool;
        address ministryTreasury;
        bytes32 financeOfficeId;
        bytes32 identityOfficeId;
        bytes32 landOfficeId;
        bytes32 companyRegistryOfficeId;
        uint256 genesisCitizenCount;
        uint32 genesisSenateSeatCount;
        uint32 genesisCongressSeatCount;
        uint256 genesisCongressContinuityCycleId;
        uint64 genesisCongressContinuityEnd;
        address genesisPresident;
        bytes32 genesisPresidentPersonId;
        address financeOfficeAdmin;
        address identityOfficeAdmin;
        address landOfficeAdmin;
        address companyRegistryOfficeAdmin;
        JusticeDeployment justice;
    }

    function run() external returns (Deployment memory deployment) {
        require(block.chainid == EthereumMainnetParameters.CHAIN_ID, "production deployment requires Ethereum mainnet");
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerPrivateKey);

        // Require separate admin addresses for all four offices and exclude the deployer.
        _financeOfficeAdmin = vm.envAddress("FINANCE_ADMIN");
        _identityOfficeAdmin = vm.envAddress("IDENTITY_ADMIN");
        _landOfficeAdmin = vm.envAddress("LAND_ADMIN");
        _companyRegistryOfficeAdmin = vm.envAddress("COMPANY_REGISTRY_ADMIN");
        _loadJusticeSettings();
        if (!_justiceEnabled) _readCivicReviewers();
        require(
            _financeOfficeAdmin != deployer && _identityOfficeAdmin != deployer && _landOfficeAdmin != deployer
                && _companyRegistryOfficeAdmin != deployer,
            "office admins must differ from deployer"
        );
        _requireSeparateOfficeAdmins();

        // Treasury spending uses ERC20 assets. ETH pays for gas.
        _loadProductionTokens();
        _loadTreasuryAssetLimits();

        vm.startBroadcast(deployerPrivateKey);
        _deployCore(deployer);
        _deployRegistries();
        _deployPoliciesAndApps(deployer);
        _registerModules();
        _configureOriginAuthorities();
        _seedGenesisState();
        if (_justiceEnabled) _assertJusticeGenesis();
        vm.stopBroadcast();

        deployment = _snapshot(deployer);

        _writeDeploymentJson(deployment);
        _logDeployment(deployment);
        console2.log("GENESIS PREPARED ONLY: wait for confirmed blocks, then call completeGenesis(address).");
    }

    /// @notice Completes a prepared production genesis in a separate invocation after citizen checkpoints mature.
    /// @param kernelAddress Kernel address from the preparation manifest. Verify it before activation.
    function completeGenesis(address kernelAddress) external {
        require(block.chainid == EthereumMainnetParameters.CHAIN_ID, "production deployment requires Ethereum mainnet");
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerPrivateKey);
        _loadJusticeSettings();
        _loadGenesisCompletionState(kernelAddress);
        require(_llmTokenAddress == vm.envAddress("LLM_TOKEN"), "genesis Merit address changed");
        require(
            _kernel.bootstrapAuthority() == deployer && _initialSetupAuthority.owner() == deployer,
            "wrong genesis operator"
        );
        if (_justiceEnabled) _assertJusticeGenesis();
        GenesisCitizen[] memory citizens = _readSeededCitizens();
        vm.startBroadcast(deployerPrivateKey);
        _finishGenesis(citizens);
        vm.stopBroadcast();
        // Record activation separately so a preparation manifest cannot be mistaken for a completed deployment.
        string memory key = "production-genesis-activation";
        vm.serializeAddress(key, "kernel", kernelAddress);
        vm.serializeUint(key, "genesisCongressSeatCount", _genesisCongressSeatCount);
        vm.serializeUint(key, "genesisCongressContinuityCycleId", _genesisCongressContinuityCycleId);
        vm.serializeUint(key, "genesisCongressContinuityEnd", _genesisCongressContinuityEnd);
        _writeJusticeManifest(key, _snapshotJustice());
        string memory json = vm.serializeBool(key, "genesisComplete", true);
        vm.createDir(string.concat(vm.projectRoot(), "/deployments"), true);
        vm.writeJson(json, string.concat(vm.projectRoot(), "/deployments/ethereum-mainnet-activation.json"));
        string memory manifestPath = string.concat(vm.projectRoot(), "/deployments/ethereum-mainnet.json");
        if (vm.exists(manifestPath)) {
            require(
                vm.parseJsonAddress(vm.readFile(manifestPath), ".constitutionKernel") == kernelAddress,
                "preparation manifest kernel mismatch"
            );
            vm.writeJson(vm.toString(_genesisCongressSeatCount), manifestPath, ".genesisCongressSeatCount");
            vm.writeJson(
                vm.toString(_genesisCongressContinuityCycleId), manifestPath, ".genesisCongressContinuityCycleId"
            );
            vm.writeJson(vm.toString(_genesisCongressContinuityEnd), manifestPath, ".genesisCongressContinuityEnd");
            vm.writeJson("true", manifestPath, ".genesisComplete");
        }
    }

    function _loadGenesisCompletionState(address kernelAddress) internal {
        _kernel = ConstitutionKernel(kernelAddress);
        _router = GovernanceRouter(_kernel.getModule(KernelModuleIds.GOVERNANCE_ROUTER));
        _congressCandidateRegistry =
            CongressCandidateRegistry(_kernel.getModule(KernelModuleIds.CONGRESS_CANDIDATE_REGISTRY));
        _initialSetupAuthority = InitialSetupAuthority(_kernel.getModule(KernelModuleIds.INITIAL_SETUP_AUTHORITY));
        _countryRepresentativeElections =
            CountryRepresentativeElections(_kernel.getModule(KernelModuleIds.COUNTRY_REPRESENTATIVE_ELECTIONS));
        _identityRegistry = IdentityRegistry(_kernel.getModule(KernelModuleIds.IDENTITY_REGISTRY));
        _stakeRegistry = StakeRegistry(_kernel.getModule(KernelModuleIds.STAKE_REGISTRY));
        _senateSeatRegistry = SenateSeatRegistry(_kernel.getModule(KernelModuleIds.SENATE_SEAT_REGISTRY));
        _presidentRegistry = PresidentRegistry(_kernel.getModule(KernelModuleIds.PRESIDENT_REGISTRY));
        _congressElectionApp = CongressElectionApp(_kernel.getModule(KernelModuleIds.CONGRESS_ELECTION_APP));
        _referendumApp = ReferendumApp(_kernel.getModule(KernelModuleIds.REFERENDUM_APP));
        _moduleUpgradePlanRegistry =
            ModuleUpgradePlanRegistry(_kernel.getModule(KernelModuleIds.MODULE_UPGRADE_PLAN_REGISTRY));
        _officeExecutor = OfficeExecutor(_kernel.getModule(KernelModuleIds.OFFICE_EXECUTOR));
        _officeRegistry = OfficeRegistry(_kernel.getModule(KernelModuleIds.OFFICE_REGISTRY));
        _lendingPool = USDCLendingPoolApp(_kernel.getModule(KernelModuleIds.USDC_LENDING_POOL_APP));
        _decisionApp = DecisionApp(_kernel.getModule(KernelModuleIds.DECISION_APP));
        _stakingVault = LLMStakingVault(_kernel.getModule(KernelModuleIds.LLM_STAKING_VAULT));
        _llmTokenAddress = _stakingVault.token();
        _validateLlmToken();
        _genesisCitizenCount = _identityRegistry.totalIdentityCount();
        _genesisSenateSeatCount = _senateSeatRegistry.occupiedSeatCount();
        require(_genesisCitizenCount == vm.envUint("GENESIS_CITIZEN_COUNT"), "genesis roll count changed");
        require(_genesisSenateSeatCount == vm.envUint("GENESIS_SENATE_SEAT_COUNT"), "genesis Senate count changed");

        address preparedJustice = _moduleAddressOrZero(KernelModuleIds.JUSTICE_APP);
        require((preparedJustice != address(0)) == _justiceEnabled, "prepared justice profile mismatch");
        if (_justiceEnabled) {
            _justiceApp = JusticeApp(preparedJustice);
            _justiceIdentityWriter = JusticeIdentityWriter(_justiceApp.identityWriter());
            _membershipRegistry = MembershipRegistry(_kernel.getModule(KernelModuleIds.MEMBERSHIP_REGISTRY));
            _justiceDecisions = JusticeDecisions(_kernel.getModule(KernelModuleIds.JUSTICE_DECISIONS));
            _justiceCompensation = JusticeCompensation(_kernel.getModule(KernelModuleIds.JUSTICE_COMPENSATION));
            _citizenEligibilityPolicy =
                CitizenEligibilityPolicy(_kernel.getModule(KernelModuleIds.CITIZEN_ELIGIBILITY_POLICY));
        }
    }

    function _loadJusticeSettings() internal {
        _justiceEnabled = vm.envBool("JUSTICE_ENABLED");
        if (!_justiceEnabled) return;

        uint256 termEndsAt = vm.envUint("JUSTICE_TERM_END_TIMESTAMP");
        uint256 maxRestrictionDuration = vm.envUint("JUSTICE_MAX_RESTRICTION_SECONDS");
        uint256 allowedRights = vm.envUint("JUSTICE_ALLOWED_RIGHTS_MASK");
        require(termEndsAt <= type(uint64).max, "justice term overflow");
        require(maxRestrictionDuration <= type(uint32).max, "justice restriction duration overflow");
        require(allowedRights <= type(uint16).max, "justice rights mask overflow");
        _justiceCharter = JusticeTypes.Charter({
            rulesHash: vm.envBytes32("JUSTICE_RULES_HASH"),
            termEndsAt: uint64(termEndsAt),
            maxRestrictionDuration: uint32(maxRestrictionDuration),
            allowedRights: uint16(allowedRights)
        });

        _justiceRosters[uint8(JusticeTypes.Body.Admission)] = vm.envBytes32("JUSTICE_ADMISSION_ROSTER", ",");
        _justiceRosters[uint8(JusticeTypes.Body.Annulment)] = vm.envBytes32("JUSTICE_ANNULMENT_ROSTER", ",");
        _justiceRosters[uint8(JusticeTypes.Body.AnnulmentReview)] =
            vm.envBytes32("JUSTICE_ANNULMENT_REVIEW_ROSTER", ",");
        _justiceRosters[uint8(JusticeTypes.Body.Council)] = vm.envBytes32("JUSTICE_COUNCIL_ROSTER", ",");
        _justiceRosters[uint8(JusticeTypes.Body.Panel)] = vm.envBytes32("JUSTICE_PANEL_ROSTER", ",");
        for (uint8 i; i < _justiceRosters.length; ++i) {
            require(
                _justiceRosters[i].length >= 3 && _justiceRosters[i].length <= 15, "justice roster size out of range"
            );
        }
    }

    function _moduleAddressOrZero(bytes32 moduleId) private view returns (address) {
        try _kernel.getModule(moduleId) returns (address moduleAddress) {
            return moduleAddress;
        } catch {
            return address(0);
        }
    }

    function _readSeededCitizens() internal view returns (GenesisCitizen[] memory citizens) {
        citizens = new GenesisCitizen[](_genesisCitizenCount);
        for (uint256 index; index < citizens.length; ++index) {
            bytes32 personId = _identityRegistry.identityIdAt(index);
            citizens[index] = GenesisCitizen({
                personId: personId,
                wallet: _identityRegistry.activeWalletOf(personId),
                activeStake: _stakeRegistry.activeStakeOf(personId)
            });
            require(
                personId == vm.envBytes32(_indexedGenesisKey("GENESIS_CITIZEN_", index, "_PERSON_ID"))
                    && citizens[index].wallet == vm.envAddress(_indexedGenesisKey("GENESIS_CITIZEN_", index, "_WALLET"))
                    && citizens[index].activeStake
                        >= vm.envUint(_indexedGenesisKey("GENESIS_CITIZEN_", index, "_ACTIVE_STAKE")),
                "genesis roll mismatch"
            );
        }
        for (uint32 seat; seat < _genesisSenateSeatCount; ++seat) {
            uint256 index = _readGenesisCitizenIndex(
                _indexedGenesisKey("GENESIS_SENATE_SEAT_", seat, "_CITIZEN_INDEX"), citizens.length
            );
            require(
                _senateSeatRegistry.getSeatRecord(seat).holderPersonId == citizens[index].personId,
                "genesis Senate mismatch"
            );
        }
        uint256 president = _readGenesisCitizenIndex("GENESIS_PRESIDENT_CITIZEN_INDEX", citizens.length);
        require(
            _presidentRegistry.currentPresidentPersonId() == citizens[president].personId, "genesis President mismatch"
        );
    }

    /// @dev Reads the governed treasury spending asset set (TREASURY_ASSET_COUNT plus indexed ADDRESS and clerk
    ///      limit entries). Every configured asset must be a deployed ERC20 with nonzero clerk limits; the policy
    ///      constructor re-validates and rejects duplicates.
    function _loadTreasuryAssetLimits() internal {
        uint256 assetCount = vm.envUint("TREASURY_ASSET_COUNT");
        require(assetCount != 0, "TREASURY_ASSET_COUNT must be at least 1");

        for (uint256 index = 0; index < assetCount; ++index) {
            address asset = vm.envAddress(_indexedGenesisKey("TREASURY_ASSET_", index, "_ADDRESS"));
            require(asset != address(0) && asset.code.length != 0, "treasury asset must be a contract");

            _treasuryAssetLimits.push(
                ITreasurySpendingPolicy.AssetSpendingLimit({
                    asset: asset,
                    clerkOperationsLimit: vm.envUint(
                        _indexedGenesisKey("TREASURY_ASSET_", index, "_CLERK_OPERATIONS_LIMIT")
                    ),
                    clerkSalaryLimit: vm.envUint(_indexedGenesisKey("TREASURY_ASSET_", index, "_CLERK_SALARY_LIMIT"))
                })
            );
        }
    }

    function _deployCore(address deployer) internal {
        _kernel = new ConstitutionKernel(deployer);
        _timelock = new ActionTimelock(address(_kernel), _timelockDelayConfig());
        _router = new GovernanceRouter(address(_kernel), deployer);

        (bytes32[] memory moduleIds, address[] memory moduleAddresses) = _allocateModuleBatch(2);
        _setModuleBatchEntry(moduleIds, moduleAddresses, 0, KernelModuleIds.GOVERNANCE_ROUTER, address(_router));
        _setModuleBatchEntry(moduleIds, moduleAddresses, 1, KernelModuleIds.ACTION_TIMELOCK, address(_timelock));
        _validateModuleBatch(moduleIds, moduleAddresses);
        _kernel.bootstrapSetModules(moduleIds, moduleAddresses);
    }

    function _deployRegistries() internal {
        _identityRegistry = new IdentityRegistry(address(_kernel));
        _stakeRegistry = new StakeRegistry(address(_kernel));
        _electorateRegistry =
            new ElectorateRegistry(address(_kernel), address(_identityRegistry), address(_stakeRegistry));
        _legislationRegistry = new LegislationRegistry(address(_kernel));
        _moduleUpgradePlanRegistry = new ModuleUpgradePlanRegistry(address(_kernel));
        _referendumRegistry = new ReferendumRegistry(address(_kernel));
        _congressCandidateRegistry = new CongressCandidateRegistry(address(_kernel));
        _senateSeatRegistry = new SenateSeatRegistry(address(_kernel));
        _landRegistry = new LandRegistry(address(_kernel));
        _companyRegistry = new CompanyRegistry(address(_kernel));
        _treasuryVault = new TreasuryVault(address(_kernel));
        _budgetEnvelopeRegistry = new BudgetEnvelopeRegistry(address(_kernel));
        _officeRegistry = new OfficeRegistry(address(_kernel));
        _presidentRegistry = new PresidentRegistry(address(_kernel));
        _executiveRegistry = new ExecutiveRegistry(address(_kernel));
    }

    function _validateLlmToken() internal view {
        ILLMToken llmToken = ILLMToken(_llmTokenAddress);
        require(llmToken.decimals() == EthereumMainnetParameters.LLM_DECIMALS, "LLM token must use 18 decimals");
        require(llmToken.cap() == EthereumMainnetParameters.LLM_MAX_SUPPLY, "LLM token cap must be 70000000");
        require(llmToken.totalSupply() <= EthereumMainnetParameters.LLM_MAX_SUPPLY, "LLM total supply exceeds cap");
        require(_llmTokenAddress.codehash == _meritRuntimeHash, "unexpected Merit runtime");
    }

    /// @dev Pins lending to native Ethereum USDC. An optional legacy environment value must match the pin.
    function _loadProductionTokens() internal {
        _llmTokenAddress = vm.envAddress("LLM_TOKEN");
        require(_llmTokenAddress != address(0) && _llmTokenAddress.code.length != 0, "LLM_TOKEN must be a contract");
        _usdcTokenAddress = EthereumMainnetParameters.USDC_TOKEN;
        require(
            vm.envOr("USDC_TOKEN", _usdcTokenAddress) == _usdcTokenAddress, "USDC_TOKEN must be canonical Ethereum USDC"
        );
        require(_usdcTokenAddress != _llmTokenAddress, "USDC_TOKEN must differ from LLM_TOKEN");
        // Validate inputs before broadcasting any deployment transactions.
        _validateLlmToken();
        _validateUsdcToken();
    }

    function _validateUsdcToken() internal view {
        require(_usdcTokenAddress == EthereumMainnetParameters.USDC_TOKEN, "USDC_TOKEN must be canonical Ethereum USDC");
        require(_usdcTokenAddress.code.length != 0, "USDC_TOKEN must be a contract");
        require(IERC20Metadata(_usdcTokenAddress).decimals() == 6, "USDC token must use 6 decimals");
    }

    function _deployPoliciesAndApps(address deployer) internal {
        if (!_justiceEnabled) {
            _validateCivicReviewers(
                deployer, [_financeOfficeAdmin, _identityOfficeAdmin, _landOfficeAdmin, _companyRegistryOfficeAdmin]
            );
        }
        _validateLlmToken();
        _validateUsdcToken();
        _stakingVault = new LLMStakingVault(
            address(_kernel), address(_identityRegistry), address(_stakeRegistry), _llmTokenAddress
        );
        if (_justiceEnabled) {
            _deployJustice();
        } else {
            _citizenEligibilityPolicy = new CitizenEligibilityPolicy(
                address(_identityRegistry), address(_stakeRegistry), MINIMUM_CITIZEN_STAKE
            );
        }
        _unstakingPolicy = new UnstakingPolicy(address(_stakeRegistry), WELFARE_PERIOD, ANNUAL_UNSTAKE_RATE_BPS);
        _votingPowerPolicy = new VotingPowerPolicy(
            address(_identityRegistry),
            address(_stakeRegistry),
            address(_citizenEligibilityPolicy),
            address(_electorateRegistry)
        );
        _candidateEligibilityPolicy = new CandidateEligibilityPolicy(
            address(_identityRegistry),
            address(_stakeRegistry),
            address(_citizenEligibilityPolicy),
            MINIMUM_CANDIDATE_STAKE
        );
        _congressElectionPolicy = new CongressElectionPolicy(
            address(_candidateEligibilityPolicy),
            address(_votingPowerPolicy),
            CONGRESS_SEAT_COUNT,
            CONGRESS_RUNNER_UP_COUNT,
            CONGRESS_MAX_CANDIDATE_COUNT,
            CANDIDATE_BOND_REQUIREMENT,
            MINIMUM_NOMINATION_DURATION,
            MINIMUM_ELECTION_VOTING_DURATION,
            MAX_SCHEDULE_LEAD_TIME,
            ELECTION_CYCLE_DURATION
        );
        _congressElectionApp = new CongressElectionApp(
            address(_identityRegistry),
            address(_congressCandidateRegistry),
            address(_candidateEligibilityPolicy),
            address(_congressElectionPolicy)
        );
        _initialSetupAuthority = new InitialSetupAuthority(
            deployer,
            address(_identityRegistry),
            address(_stakeRegistry),
            address(_stakingVault),
            address(_congressCandidateRegistry),
            address(_congressElectionPolicy),
            address(_senateSeatRegistry),
            address(_officeRegistry)
        );
        _referendumPolicy = new ReferendumPolicy(
            address(_citizenEligibilityPolicy),
            address(_votingPowerPolicy),
            address(_congressElectionApp),
            _llmTokenAddress,
            0,
            0,
            CITIZEN_QUORUM,
            CONGRESS_QUORUM,
            CITIZEN_PROPOSAL_BOND,
            CONSTITUTIONAL_FOR_VOTER_QUORUM,
            CONSTITUTIONAL_FOR_STAKE_BPS
        );
        _referendumApp = new ReferendumApp(
            address(_identityRegistry),
            address(_legislationRegistry),
            address(_referendumRegistry),
            address(_referendumPolicy),
            address(_router),
            address(_votingPowerPolicy)
        );
        _senatePowersPolicy = new SenatePowersPolicy(SENATE_CANCELLATION_THRESHOLD, DISBURSEMENT_SUSPENSION_PERIOD);
        _senateApp = new SenateApp(
            address(_identityRegistry),
            address(_senateSeatRegistry),
            address(_senatePowersPolicy),
            address(_router),
            address(_timelock),
            address(_referendumApp)
        );
        _publicVetoApp =
            new PublicVetoApp(address(_legislationRegistry), address(_citizenEligibilityPolicy), PUBLIC_VETO_THRESHOLD);
        _headOfStateApp = new HeadOfStateApp(address(_presidentRegistry), address(_senateSeatRegistry));
        _cabinetApp = new CabinetApp(
            address(_executiveRegistry),
            address(_congressCandidateRegistry),
            address(_citizenEligibilityPolicy),
            FINANCE_OFFICE_ID,
            address(_officeRegistry)
        );
        _officePermissionPolicy = new OfficePermissionPolicy();
        _landPartyPolicy =
            new LandPartyPolicy(address(_identityRegistry), address(_companyRegistry), address(_officeRegistry));
        _treasurySpendingPolicy = new TreasurySpendingPolicy(FINANCE_OFFICE_ID, _llmTokenAddress, _treasuryAssetLimits);
        if (!_justiceEnabled) {
            _identityApp = new IdentityApp(
                address(_identityRegistry), address(_officeRegistry), IDENTITY_OFFICE_ID, IDENTITY_MIGRATION_DELAY
            );
            _civicAppealReview = new CivicAppealReview(address(_identityApp), _civicReviewers);
        }
        _landRegistryApp = new LandRegistryApp(
            address(_landRegistry),
            address(_officeRegistry),
            address(_officePermissionPolicy),
            address(_landPartyPolicy),
            LAND_OFFICE_ID
        );
        _countryRepresentativeElections =
            new CountryRepresentativeElections(address(_kernel), address(_identityRegistry));
        _companyRegistryApp = new CompanyRegistryApp(
            address(_companyRegistry),
            address(_officeRegistry),
            address(_officePermissionPolicy),
            COMPANY_REGISTRY_OFFICE_ID
        );
        _payoutQueue = new PayoutQueue(address(_kernel), address(_budgetEnvelopeRegistry));
        _officeExecutor = new OfficeExecutor(
            address(_officeRegistry),
            address(_officePermissionPolicy),
            address(_treasurySpendingPolicy),
            address(_payoutQueue),
            address(_router),
            deployer
        );

        _decisionApp = new DecisionApp(
            address(_congressCandidateRegistry),
            address(_identityRegistry),
            address(_officeRegistry),
            address(_stakingVault)
        );
        _stakeLienRegistry = new StakeLienRegistry(address(_kernel));
        _llmUsdcOracle = new FixedLlmUsdcPriceOraclePolicy(_usdcTokenAddress, LAUNCH_LLM_USDC_PRICE);
        _lendingInterestRatePolicy = new KinkedInterestRatePolicy(
            EthereumMainnetParameters.LENDING_BASE_RATE_BPS,
            EthereumMainnetParameters.LENDING_SLOPE_TO_KINK_BPS,
            EthereumMainnetParameters.LENDING_SLOPE_AFTER_KINK_BPS,
            EthereumMainnetParameters.LENDING_KINK_UTILIZATION_RAY
        );
        _lendingRiskPolicy = new LendingRiskParameterPolicy(
            EthereumMainnetParameters.LENDING_MAX_LTV_BPS,
            EthereumMainnetParameters.LENDING_LIQUIDATION_THRESHOLD_BPS,
            EthereumMainnetParameters.LENDING_LIQUIDATION_BONUS_BPS,
            EthereumMainnetParameters.LENDING_RESERVE_FACTOR_BPS,
            EthereumMainnetParameters.LENDING_PER_PERSON_DEBT_CAP
        );
        _lendingPool = new USDCLendingPoolApp(
            address(_kernel),
            _usdcTokenAddress,
            address(_identityRegistry),
            address(_stakeRegistry),
            address(_stakeLienRegistry),
            LENDING_BORROW_CAP
        );
        _ministryTreasury = new MinistryTreasury(address(_kernel));
    }

    function _deployJustice() internal {
        _membershipRegistry = new MembershipRegistry(address(_kernel), address(_identityRegistry));
        _justiceIdentityWriter = new JusticeIdentityWriter(address(_identityRegistry));
        _justiceDecisions = new JusticeDecisions(address(_kernel));
        _justiceCompensation = new JusticeCompensation(address(_kernel), _llmTokenAddress, address(_identityRegistry));
        _justiceApp = new JusticeApp(
            address(_kernel),
            address(_identityRegistry),
            address(_membershipRegistry),
            address(_justiceDecisions),
            address(_justiceIdentityWriter),
            address(_justiceCompensation),
            _justiceCharter,
            _justiceRosters
        );
        _citizenEligibilityPolicy = new JusticeCitizenEligibilityPolicy(
            address(_identityRegistry), address(_stakeRegistry), MINIMUM_CITIZEN_STAKE, address(_membershipRegistry)
        );
    }

    function _registerModules() internal {
        (bytes32[] memory moduleIds, address[] memory moduleAddresses) = _allocateModuleBatch(_justiceEnabled ? 67 : 63);
        uint256 index;

        // Justice genesis parks the writer during preparation, then installs the exact writer pinned by the app.
        // Legacy genesis keeps IdentityApp as primary writer and seeds through the active setup fallback.
        _setModuleBatchEntry(
            moduleIds,
            moduleAddresses,
            index++,
            KernelModuleIds.IDENTITY_REGISTRY_AUTHORITY,
            _justiceEnabled ? address(_initialSetupAuthority) : address(_identityApp)
        );
        _setModuleBatchEntry(
            moduleIds,
            moduleAddresses,
            index++,
            KernelModuleIds.STAKE_REGISTRY_AUTHORITY,
            address(_initialSetupAuthority)
        );
        _setModuleBatchEntry(
            moduleIds, moduleAddresses, index++, KernelModuleIds.IDENTITY_REGISTRY, address(_identityRegistry)
        );
        _setModuleBatchEntry(
            moduleIds,
            moduleAddresses,
            index++,
            KernelModuleIds.INITIAL_SETUP_AUTHORITY,
            address(_initialSetupAuthority)
        );
        _setModuleBatchEntry(
            moduleIds, moduleAddresses, index++, KernelModuleIds.STAKE_REGISTRY, address(_stakeRegistry)
        );
        _setModuleBatchEntry(
            moduleIds, moduleAddresses, index++, KernelModuleIds.LLM_STAKING_VAULT, address(_stakingVault)
        );
        _setModuleBatchEntry(
            moduleIds, moduleAddresses, index++, KernelModuleIds.ELECTORATE_REGISTRY, address(_electorateRegistry)
        );
        _setModuleBatchEntry(
            moduleIds, moduleAddresses, index++, KernelModuleIds.LEGISLATION_REGISTRY, address(_legislationRegistry)
        );
        _setModuleBatchEntry(
            moduleIds,
            moduleAddresses,
            index++,
            KernelModuleIds.MODULE_UPGRADE_PLAN_REGISTRY,
            address(_moduleUpgradePlanRegistry)
        );
        _setModuleBatchEntry(
            moduleIds, moduleAddresses, index++, KernelModuleIds.REFERENDUM_REGISTRY, address(_referendumRegistry)
        );
        _setModuleBatchEntry(
            moduleIds,
            moduleAddresses,
            index++,
            KernelModuleIds.CONGRESS_CANDIDATE_REGISTRY,
            address(_congressCandidateRegistry)
        );
        _setModuleBatchEntry(
            moduleIds, moduleAddresses, index++, KernelModuleIds.SENATE_SEAT_REGISTRY, address(_senateSeatRegistry)
        );
        _setModuleBatchEntry(moduleIds, moduleAddresses, index++, KernelModuleIds.LAND_REGISTRY, address(_landRegistry));
        _setModuleBatchEntry(
            moduleIds, moduleAddresses, index++, KernelModuleIds.COMPANY_REGISTRY, address(_companyRegistry)
        );
        _setModuleBatchEntry(
            moduleIds, moduleAddresses, index++, KernelModuleIds.TREASURY_VAULT, address(_treasuryVault)
        );
        _setModuleBatchEntry(
            moduleIds,
            moduleAddresses,
            index++,
            KernelModuleIds.BUDGET_ENVELOPE_REGISTRY,
            address(_budgetEnvelopeRegistry)
        );
        _setModuleBatchEntry(
            moduleIds, moduleAddresses, index++, KernelModuleIds.OFFICE_REGISTRY, address(_officeRegistry)
        );
        _setModuleBatchEntry(
            moduleIds, moduleAddresses, index++, KernelModuleIds.PRESIDENT_REGISTRY, address(_presidentRegistry)
        );
        _setModuleBatchEntry(
            moduleIds, moduleAddresses, index++, KernelModuleIds.EXECUTIVE_REGISTRY, address(_executiveRegistry)
        );

        _setModuleBatchEntry(
            moduleIds,
            moduleAddresses,
            index++,
            KernelModuleIds.CITIZEN_ELIGIBILITY_POLICY,
            address(_citizenEligibilityPolicy)
        );
        _setModuleBatchEntry(
            moduleIds, moduleAddresses, index++, KernelModuleIds.UNSTAKING_POLICY, address(_unstakingPolicy)
        );
        _setModuleBatchEntry(
            moduleIds, moduleAddresses, index++, KernelModuleIds.VOTING_POWER_POLICY, address(_votingPowerPolicy)
        );
        _setModuleBatchEntry(
            moduleIds,
            moduleAddresses,
            index++,
            KernelModuleIds.CANDIDATE_ELIGIBILITY_POLICY,
            address(_candidateEligibilityPolicy)
        );
        _setModuleBatchEntry(
            moduleIds,
            moduleAddresses,
            index++,
            KernelModuleIds.CONGRESS_ELECTION_POLICY,
            address(_congressElectionPolicy)
        );
        _setModuleBatchEntry(
            moduleIds, moduleAddresses, index++, KernelModuleIds.REFERENDUM_POLICY, address(_referendumPolicy)
        );
        _setModuleBatchEntry(
            moduleIds, moduleAddresses, index++, KernelModuleIds.SENATE_POWERS_POLICY, address(_senatePowersPolicy)
        );
        _setModuleBatchEntry(
            moduleIds,
            moduleAddresses,
            index++,
            KernelModuleIds.OFFICE_PERMISSION_POLICY,
            address(_officePermissionPolicy)
        );
        _setModuleBatchEntry(
            moduleIds, moduleAddresses, index++, KernelModuleIds.LAND_PARTY_POLICY, address(_landPartyPolicy)
        );
        _setModuleBatchEntry(
            moduleIds,
            moduleAddresses,
            index++,
            KernelModuleIds.TREASURY_SPENDING_POLICY,
            address(_treasurySpendingPolicy)
        );

        _setModuleBatchEntry(
            moduleIds, moduleAddresses, index++, KernelModuleIds.CONGRESS_ELECTION_APP, address(_congressElectionApp)
        );
        _setModuleBatchEntry(
            moduleIds, moduleAddresses, index++, KernelModuleIds.REFERENDUM_APP, address(_referendumApp)
        );
        _setModuleBatchEntry(moduleIds, moduleAddresses, index++, KernelModuleIds.SENATE_APP, address(_senateApp));
        _setModuleBatchEntry(
            moduleIds, moduleAddresses, index++, KernelModuleIds.PUBLIC_VETO_APP, address(_publicVetoApp)
        );
        _setModuleBatchEntry(moduleIds, moduleAddresses, index++, KernelModuleIds.DECISION_APP, address(_decisionApp));
        _setModuleBatchEntry(
            moduleIds, moduleAddresses, index++, KernelModuleIds.HEAD_OF_STATE_APP, address(_headOfStateApp)
        );
        _setModuleBatchEntry(moduleIds, moduleAddresses, index++, KernelModuleIds.CABINET_APP, address(_cabinetApp));
        _setModuleBatchEntry(
            moduleIds, moduleAddresses, index++, KernelModuleIds.LAND_REGISTRY_APP, address(_landRegistryApp)
        );
        _setModuleBatchEntry(
            moduleIds,
            moduleAddresses,
            index++,
            KernelModuleIds.COUNTRY_REPRESENTATIVE_ELECTIONS,
            address(_countryRepresentativeElections)
        );
        _setModuleBatchEntry(
            moduleIds, moduleAddresses, index++, KernelModuleIds.COMPANY_REGISTRY_APP, address(_companyRegistryApp)
        );
        _setModuleBatchEntry(moduleIds, moduleAddresses, index++, KernelModuleIds.PAYOUT_QUEUE, address(_payoutQueue));
        _setModuleBatchEntry(
            moduleIds, moduleAddresses, index++, KernelModuleIds.OFFICE_EXECUTOR, address(_officeExecutor)
        );

        _setModuleBatchEntry(
            moduleIds,
            moduleAddresses,
            index++,
            KernelModuleIds.CONGRESS_CANDIDATE_REGISTRY_AUTHORITY,
            address(_initialSetupAuthority)
        );
        _setModuleBatchEntry(
            moduleIds, moduleAddresses, index++, KernelModuleIds.LEGISLATION_REGISTRY_AUTHORITY, address(_timelock)
        );
        _setModuleBatchEntry(
            moduleIds,
            moduleAddresses,
            index++,
            KernelModuleIds.REFERENDUM_REGISTRY_AUTHORITY,
            address(_initialSetupAuthority)
        );
        _setModuleBatchEntry(
            moduleIds, moduleAddresses, index++, KernelModuleIds.SENATE_SEAT_REGISTRY_AUTHORITY, address(_senateApp)
        );
        _setModuleBatchEntry(
            moduleIds, moduleAddresses, index++, KernelModuleIds.LEGISLATION_REPEAL_AUTHORITY, address(_timelock)
        );
        _setModuleBatchEntry(
            moduleIds, moduleAddresses, index++, KernelModuleIds.BUDGET_ENVELOPE_REGISTRY_AUTHORITY, address(_timelock)
        );
        _setModuleBatchEntry(
            moduleIds,
            moduleAddresses,
            index++,
            KernelModuleIds.BUDGET_ENVELOPE_ACCOUNTING_AUTHORITY,
            address(_payoutQueue)
        );
        _setModuleBatchEntry(
            moduleIds, moduleAddresses, index++, KernelModuleIds.OFFICE_REGISTRY_AUTHORITY, address(_officeExecutor)
        );
        _setModuleBatchEntry(
            moduleIds, moduleAddresses, index++, KernelModuleIds.LAND_REGISTRY_AUTHORITY, address(_landRegistryApp)
        );
        _setModuleBatchEntry(
            moduleIds,
            moduleAddresses,
            index++,
            KernelModuleIds.COMPANY_REGISTRY_AUTHORITY,
            address(_companyRegistryApp)
        );
        // After bootstrap, only HeadOfStateApp can update the President registry.
        _setModuleBatchEntry(
            moduleIds, moduleAddresses, index++, KernelModuleIds.PRESIDENT_REGISTRY_AUTHORITY, address(_headOfStateApp)
        );
        // The Cabinet starts empty. CabinetApp records appointments after genesis.
        _setModuleBatchEntry(
            moduleIds, moduleAddresses, index++, KernelModuleIds.EXECUTIVE_REGISTRY_AUTHORITY, address(_cabinetApp)
        );

        // The pool starts with a fixed price. Replacing the oracle, interest rate or risk policy requires
        // constitutional approval.
        _setModuleBatchEntry(
            moduleIds, moduleAddresses, index++, KernelModuleIds.STAKE_LIEN_REGISTRY, address(_stakeLienRegistry)
        );
        _setModuleBatchEntry(
            moduleIds, moduleAddresses, index++, KernelModuleIds.STAKE_LIEN_REGISTRY_AUTHORITY, address(_lendingPool)
        );
        _setModuleBatchEntry(
            moduleIds, moduleAddresses, index++, KernelModuleIds.STAKE_LIQUIDATION_AUTHORITY, address(_lendingPool)
        );
        _setModuleBatchEntry(
            moduleIds, moduleAddresses, index++, KernelModuleIds.LLM_USDC_PRICE_ORACLE_POLICY, address(_llmUsdcOracle)
        );
        _setModuleBatchEntry(
            moduleIds,
            moduleAddresses,
            index++,
            KernelModuleIds.USDC_INTEREST_RATE_POLICY,
            address(_lendingInterestRatePolicy)
        );
        _setModuleBatchEntry(
            moduleIds,
            moduleAddresses,
            index++,
            KernelModuleIds.LENDING_RISK_PARAMETER_POLICY,
            address(_lendingRiskPolicy)
        );
        _setModuleBatchEntry(
            moduleIds, moduleAddresses, index++, KernelModuleIds.USDC_LENDING_POOL_APP, address(_lendingPool)
        );
        _setModuleBatchEntry(
            moduleIds, moduleAddresses, index++, KernelModuleIds.MINISTRY_TREASURY, address(_ministryTreasury)
        );
        _setModuleBatchEntry(
            moduleIds,
            moduleAddresses,
            index++,
            KernelModuleIds.MINISTRY_TREASURY_FUNDING_AUTHORITY,
            address(_decisionApp)
        );

        if (_justiceEnabled) {
            _setModuleBatchEntry(moduleIds, moduleAddresses, index++, KernelModuleIds.JUSTICE_APP, address(_justiceApp));
            _setModuleBatchEntry(
                moduleIds, moduleAddresses, index++, KernelModuleIds.IDENTITY_WRITER, address(_justiceApp)
            );
            _setModuleBatchEntry(
                moduleIds, moduleAddresses, index++, KernelModuleIds.MEMBERSHIP_REGISTRY, address(_membershipRegistry)
            );
            _setModuleBatchEntry(
                moduleIds, moduleAddresses, index++, KernelModuleIds.JUSTICE_DECISIONS, address(_justiceDecisions)
            );
            _setModuleBatchEntry(
                moduleIds, moduleAddresses, index++, KernelModuleIds.JUSTICE_COMPENSATION, address(_justiceCompensation)
            );
        } else {
            _setModuleBatchEntry(
                moduleIds, moduleAddresses, index++, KernelModuleIds.CIVIC_APPEAL_AUTHORITY, address(_civicAppealReview)
            );
        }

        _validateModuleBatch(moduleIds, moduleAddresses);
        _kernel.bootstrapSetModules(moduleIds, moduleAddresses);
    }

    function _configureOriginAuthorities() internal {
        _router.configureOriginAuthority(GovernanceTypes.ActionOrigin.Referendum, address(_referendumApp));
        _router.configureOriginAuthority(GovernanceTypes.ActionOrigin.Senate, address(_senateApp));
        _router.configureOriginAuthority(GovernanceTypes.ActionOrigin.Office, address(_officeExecutor));
    }

    /// Keep election creation closed until the setup authority imports the continuing Congress term.
    function _finishGenesis(GenesisCitizen[] memory citizens) internal {
        _seedGenesisCongressTerm(citizens);
        _activateStandingAuthority(KernelModuleIds.CONGRESS_CANDIDATE_REGISTRY_AUTHORITY, address(_congressElectionApp));
        _activateStandingAuthority(KernelModuleIds.REFERENDUM_REGISTRY_AUTHORITY, address(_referendumApp));
        if (_justiceEnabled) {
            _activateStandingAuthority(KernelModuleIds.IDENTITY_REGISTRY_AUTHORITY, address(_justiceIdentityWriter));
        }
        _assertReadyForBootstrapDisable();
        _sealAndDisableBootstrap();
    }

    /// @dev A resumed run may only advance a parked authority or confirm its expected replacement.
    function _activateStandingAuthority(bytes32 key, address next) private {
        address current = _kernel.getModule(key);
        if (current == next) return;
        require(current == address(_initialSetupAuthority), "unexpected genesis authority");
        _kernel.bootstrapSetModule(key, next);
    }

    function _assertJusticeGenesis() internal view {
        require(
            _moduleAddressOrZero(KernelModuleIds.CIVIC_APPEAL_AUTHORITY) == address(0),
            "legacy civic authority installed"
        );
        require(
            _justiceCharter.termEndsAt > block.timestamp
                && keccak256(abi.encode(_justiceApp.charter())) == keccak256(abi.encode(_justiceCharter)),
            "justice charter mismatch or expired"
        );
        require(
            _citizenEligibilityPolicy.membershipRegistry() == address(_membershipRegistry),
            "justice citizenship policy mismatch"
        );
        require(_justiceCompensation.token() == _stakingVault.token(), "justice compensation token mismatch");

        (, bool presidentInAdmission) =
            _justiceApp.bodyMembership(JusticeTypes.Body.Admission, _presidentRegistry.currentPresidentPersonId());
        require(!presidentInAdmission, "genesis president in admission roster");
        for (uint8 i; i < _justiceRosters.length; ++i) {
            bytes32[] storage expected = _justiceRosters[i];
            for (uint256 j; j < expected.length; ++j) {
                bytes32 personId = expected[j];
                (uint256 size, bool isMember) = _justiceApp.bodyMembership(JusticeTypes.Body(i), personId);
                require(size == expected.length && isMember, "justice roster mismatch");
                for (uint256 previous; previous < j; ++previous) {
                    require(personId != expected[previous], "duplicate expected justice member");
                }
                _assertJusticeMemberEligible(personId);
            }
        }
    }

    function _assertJusticeMemberEligible(bytes32 personId) private view {
        (
            IdentityTypes.VerificationStatus verification,
            IdentityTypes.CitizenshipStatus citizenship,
            IdentityTypes.AgeClass age,
            bool finalSuspension
        ) = _identityRegistry.getCitizenshipSummary(personId);
        require(
            verification == IdentityTypes.VerificationStatus.Verified
                && citizenship == IdentityTypes.CitizenshipStatus.Citizen && age == IdentityTypes.AgeClass.Adult
                && !finalSuspension && _identityRegistry.activeWalletOf(personId) != address(0)
                && !_membershipRegistry.membershipRemoved(personId)
                && !_membershipRegistry.isRestrictedNow(personId, MembershipTypes.Right.Appointive),
            "justice member not an eligible genesis citizen"
        );
    }

    function _seedGenesisState() internal {
        IERC20(_llmTokenAddress).forceApprove(address(_stakingVault), type(uint256).max);
        GenesisCitizen[] memory citizens = _seedGenesisCitizens();
        IERC20(_llmTokenAddress).forceApprove(address(_stakingVault), 0);
        _seedGenesisSenateSeats(citizens);
        _seedGenesisPresident(citizens);
        _seedGenesisOffices();
    }

    function _seedGenesisCitizens() internal returns (GenesisCitizen[] memory citizens) {
        uint256 citizenCount = vm.envUint("GENESIS_CITIZEN_COUNT");
        require(citizenCount != 0, "missing genesis citizens");
        require(citizenCount <= type(uint32).max, "too many genesis citizens");
        _genesisCitizenCount = citizenCount;

        citizens = new GenesisCitizen[](citizenCount);
        for (uint256 index = 0; index < citizenCount; ++index) {
            GenesisCitizen memory citizen = GenesisCitizen({
                personId: vm.envBytes32(_indexedGenesisKey("GENESIS_CITIZEN_", index, "_PERSON_ID")),
                wallet: vm.envAddress(_indexedGenesisKey("GENESIS_CITIZEN_", index, "_WALLET")),
                activeStake: vm.envUint(_indexedGenesisKey("GENESIS_CITIZEN_", index, "_ACTIVE_STAKE"))
            });
            require(citizen.personId != bytes32(0), "invalid genesis person");
            require(citizen.wallet != address(0), "invalid genesis wallet");
            require(citizen.activeStake >= MINIMUM_CITIZEN_STAKE, "genesis citizen below stake");
            _requireUniqueGenesisCitizen(citizens, index, citizen);

            _stakingVault.fundBacking(citizen.activeStake);

            _initialSetupAuthority.configureCitizen(
                citizen.personId,
                citizen.wallet,
                IdentityTypes.IdentityRecordInput({
                    metadataHash: vm.envBytes32(_indexedGenesisKey("GENESIS_CITIZEN_", index, "_METADATA_HASH")),
                    metadataURI: vm.envString(_indexedGenesisKey("GENESIS_CITIZEN_", index, "_METADATA_URI")),
                    verificationStatus: IdentityTypes.VerificationStatus.Verified,
                    citizenshipStatus: IdentityTypes.CitizenshipStatus.Citizen,
                    ageClass: IdentityTypes.AgeClass.Adult,
                    correctionFlag: false,
                    finalSuspension: false
                }),
                citizen.activeStake
            );

            citizens[index] = citizen;
        }
    }

    function _seedGenesisSenateSeats(GenesisCitizen[] memory citizens) internal {
        uint256 senateSeatCount = vm.envUint("GENESIS_SENATE_SEAT_COUNT");
        require(senateSeatCount >= SENATE_CANCELLATION_THRESHOLD, "genesis senate below threshold");
        require(senateSeatCount <= 100, "too many genesis senate seats");
        _genesisSenateSeatCount = _requireUint32(senateSeatCount, "senate count overflow");

        uint256[] memory selectedCitizenIndexes = new uint256[](senateSeatCount);
        for (uint256 seatIndex = 0; seatIndex < senateSeatCount; ++seatIndex) {
            uint256 citizenIndex = _readGenesisCitizenIndex(
                _indexedGenesisKey("GENESIS_SENATE_SEAT_", seatIndex, "_CITIZEN_INDEX"), citizens.length
            );
            _requireUniqueGenesisCitizenIndex(selectedCitizenIndexes, seatIndex, citizenIndex);
            selectedCitizenIndexes[seatIndex] = citizenIndex;

            _initialSetupAuthority.assignSenateSeat(
                _requireUint32(seatIndex, "senate seat index overflow"), citizens[citizenIndex].wallet
            );
        }
    }

    function _seedGenesisCongressTerm(GenesisCitizen[] memory citizens) internal {
        uint256 congressMemberCount = vm.envUint("GENESIS_CONGRESS_MEMBER_COUNT");
        require(congressMemberCount >= CONGRESS_SEAT_COUNT, "genesis congress below seats");
        require(
            congressMemberCount <= uint256(CONGRESS_SEAT_COUNT) + CONGRESS_RUNNER_UP_COUNT,
            "too many genesis congress candidates"
        );
        _genesisCongressSeatCount = CONGRESS_SEAT_COUNT;

        address[] memory members = new address[](congressMemberCount);
        uint256[] memory selectedCitizenIndexes = new uint256[](congressMemberCount);
        for (uint256 rankIndex = 0; rankIndex < congressMemberCount; ++rankIndex) {
            uint256 citizenIndex = _readGenesisCitizenIndex(
                _indexedGenesisKey("GENESIS_CONGRESS_MEMBER_", rankIndex, "_CITIZEN_INDEX"), citizens.length
            );
            _requireUniqueGenesisCitizenIndex(selectedCitizenIndexes, rankIndex, citizenIndex);
            require(citizens[citizenIndex].activeStake >= MINIMUM_CANDIDATE_STAKE, "genesis candidate below stake");

            selectedCitizenIndexes[rankIndex] = citizenIndex;
            members[rankIndex] = citizens[citizenIndex].wallet;
        }

        uint64 continuityEnd = _requireProductionCongressCycleEnd(vm.envUint("GENESIS_CONGRESS_CYCLE_END_TIMESTAMP"));
        _genesisCongressContinuityEnd = continuityEnd;
        uint256 latest = _congressCandidateRegistry.latestCycleId();
        if (latest == 0) {
            (, _genesisCongressContinuityCycleId) =
                _initialSetupAuthority.seedCongressContinuityTerm(members, continuityEnd);
            return;
        }

        // Both cycles are created in a single transaction. Never reseed or accept a different slate on retry.
        require(
            latest == 2 && _congressCandidateRegistry.getCurrentOfficeTerm().cycleId == 1
                && _congressCandidateRegistry.getCycle(latest).votingEnd == continuityEnd
                && _congressCandidateRegistry.getCycleCandidateCount(1) == members.length,
            "genesis congress mismatch"
        );
        for (uint256 i; i < members.length; ++i) {
            require(_congressCandidateRegistry.getCycleCandidateAt(1, i) == members[i], "genesis slate changed");
        }
        _genesisCongressContinuityCycleId = latest;
    }

    /// @dev Imports the remaining pre-migration term as an absolute timestamp at 18:00 CET (17:00 UTC).
    ///      CET is fixed UTC+1 here and deliberately does not shift with daylight-saving CEST.
    function _requireProductionCongressCycleEnd(uint256 rawTimestamp) internal view returns (uint64 cycleEnd) {
        require(rawTimestamp <= type(uint64).max, "congress cycle end overflow");
        // The explicit bound above makes this cast safe.
        // forge-lint: disable-next-line(unsafe-typecast)
        cycleEnd = uint64(rawTimestamp);
        require(cycleEnd > block.timestamp, "congress cycle end must be future");
        require(
            cycleEnd % 1 days == EthereumMainnetParameters.CONGRESS_CYCLE_END_UTC_SECONDS,
            "congress cycle end must be 18:00 CET"
        );
    }

    function _seedGenesisPresident(GenesisCitizen[] memory citizens) internal {
        uint256 citizenIndex = _readGenesisCitizenIndex("GENESIS_PRESIDENT_CITIZEN_INDEX", citizens.length);
        require(
            _senateSeatRegistry.isActiveSeatHolderPerson(citizens[citizenIndex].personId),
            "president must hold a Senate seat"
        );
        bytes32 mandateHash = vm.envBytes32("GENESIS_PRESIDENT_MANDATE_HASH");
        require(mandateHash != bytes32(0), "invalid president mandate");

        uint64 termStart = uint64(block.timestamp);
        _presidentRegistry.setPresident(
            citizens[citizenIndex].wallet,
            citizens[citizenIndex].personId,
            mandateHash,
            termStart,
            termStart + PRESIDENT_TERM
        );
    }

    function _seedGenesisOffices() internal {
        _requireSeparateOfficeAdmins();
        _initialSetupAuthority.createOffice(
            FINANCE_OFFICE_ID, OfficeTypes.OfficeKind.MinistryOfFinance, "Ministry of Finance", _financeOfficeAdmin
        );
        _initialSetupAuthority.createOffice(
            IDENTITY_OFFICE_ID, OfficeTypes.OfficeKind.IdentityOffice, "Identity Office", _identityOfficeAdmin
        );
        _initialSetupAuthority.createOffice(
            LAND_OFFICE_ID, OfficeTypes.OfficeKind.LandRegistryOffice, "Land Registry Office", _landOfficeAdmin
        );
        _initialSetupAuthority.createOffice(
            COMPANY_REGISTRY_OFFICE_ID,
            OfficeTypes.OfficeKind.CompanyRegistryOffice,
            "Company Registry Office",
            _companyRegistryOfficeAdmin
        );
    }

    function _requireSeparateOfficeAdmins() internal view {
        address[4] memory admins =
            [_financeOfficeAdmin, _identityOfficeAdmin, _landOfficeAdmin, _companyRegistryOfficeAdmin];
        for (uint256 i; i < admins.length; ++i) {
            require(admins[i] != address(0), "office admin must be nonzero");
            for (uint256 j; j < i; ++j) {
                require(admins[i] != admins[j], "office admins must be pairwise distinct");
            }
        }
    }

    /// @dev Seals the one-time setup authority and only then disables the bootstrap authorities.
    function _sealAndDisableBootstrap() internal {
        if (!_initialSetupAuthority.isSealed()) _initialSetupAuthority.seal();
        // Confirm the seal while bootstrap is still available. No setup writes should survive activation.
        require(_initialSetupAuthority.isSealed(), "setup authority not sealed");
        if (_officeExecutor.bootstrapAuthority() != address(0)) _officeExecutor.disableBootstrapAuthority();
        if (_router.bootstrapAuthority() != address(0)) _router.disableBootstrapAuthority();
        require(
            _officeExecutor.bootstrapAuthority() == address(0) && _router.bootstrapAuthority() == address(0),
            "bootstrap authorities still active"
        );
        _kernel.disableBootstrapAuthority();
        require(_kernel.bootstrapAuthority() == address(0), "kernel bootstrap still active");
    }

    function _assertReadyForBootstrapDisable() internal view {
        require(
            _senateSeatRegistry.isActiveSeatHolderPerson(_presidentRegistry.currentPresidentPersonId()),
            "president must hold a Senate seat"
        );
        require(
            _kernel.getModule(KernelModuleIds.COUNTRY_REPRESENTATIVE_ELECTIONS)
                    == address(_countryRepresentativeElections)
                && _countryRepresentativeElections.kernel() == address(_kernel)
                && _countryRepresentativeElections.identityRegistry() == address(_identityRegistry),
            "country election registry mismatch"
        );
        require(
            _kernel.getModule(KernelModuleIds.MODULE_UPGRADE_PLAN_REGISTRY) == address(_moduleUpgradePlanRegistry)
                && _moduleUpgradePlanRegistry.kernel() == address(_kernel),
            "upgrade plan registry not registered"
        );
        require(_referendumApp.proposalValidator().code.length != 0, "referendum proposal validator missing");
        require(
            _kernel.getModule(KernelModuleIds.REFERENDUM_REGISTRY_AUTHORITY) == address(_referendumApp),
            "standing referendum authority not registered"
        );
        require(
            _kernel.getModule(KernelModuleIds.INITIAL_SETUP_AUTHORITY) == address(_initialSetupAuthority),
            "initial setup authority not registered"
        );
        require(
            _kernel.getModule(KernelModuleIds.STAKE_LIEN_REGISTRY_AUTHORITY) == address(_lendingPool)
                && _kernel.getModule(KernelModuleIds.STAKE_LIQUIDATION_AUTHORITY) == address(_lendingPool),
            "lending authorities not registered"
        );
        require(
            _kernel.getModule(KernelModuleIds.MINISTRY_TREASURY_FUNDING_AUTHORITY) == address(_decisionApp),
            "ministry funding authority not registered"
        );
        require(
            _kernel.getModule(KernelModuleIds.CONGRESS_CANDIDATE_REGISTRY_AUTHORITY) == address(_congressElectionApp),
            "standing congress authority not registered"
        );

        bytes32[] memory requiredOfficeIds = new bytes32[](4);
        requiredOfficeIds[0] = FINANCE_OFFICE_ID;
        requiredOfficeIds[1] = IDENTITY_OFFICE_ID;
        requiredOfficeIds[2] = LAND_OFFICE_ID;
        requiredOfficeIds[3] = COMPANY_REGISTRY_OFFICE_ID;
        _initialSetupAuthority.assertReadyForBootstrapDisable(
            _genesisCitizenCount, _genesisSenateSeatCount, _genesisCongressSeatCount, requiredOfficeIds
        );
        require(_presidentRegistry.currentPresident() != address(0), "genesis president not set");
        require(
            VerifiedOfficer.personId(_identityRegistry, _officeRegistry.getOfficeRecord(LAND_OFFICE_ID).admin)
                    != bytes32(0)
                && VerifiedOfficer.personId(
                    _identityRegistry, _officeRegistry.getOfficeRecord(COMPANY_REGISTRY_OFFICE_ID).admin
                ) != bytes32(0),
            "registry admins must be verified"
        );
        if (_justiceEnabled) {
            _assertJusticeGenesis();
            require(_justiceApp.isCurrent(), "justice module topology mismatch");
        }
    }

    function _timelockDelayConfig() internal pure returns (GovernanceTypes.TimelockDelayConfig memory config) {
        config = GovernanceTypes.TimelockDelayConfig({
            moduleGovernanceDelay: EthereumMainnetParameters.MODULE_GOVERNANCE_DELAY,
            treasuryBudgetApprovalDelay: EthereumMainnetParameters.TREASURY_BUDGET_APPROVAL_DELAY,
            legislationEnactmentDelay: EthereumMainnetParameters.LEGISLATION_ENACTMENT_DELAY,
            treasuryDisbursementDelay: EthereumMainnetParameters.TREASURY_DISBURSEMENT_DELAY,
            defaultExecutionWindow: EthereumMainnetParameters.DEFAULT_EXECUTION_WINDOW
        });
    }

    function _readGenesisCitizenIndex(string memory key, uint256 citizenCount) internal view returns (uint256 index) {
        index = vm.envUint(key);
        require(index < citizenCount, "genesis citizen index out of bounds");
    }

    function _requireUniqueGenesisCitizen(
        GenesisCitizen[] memory citizens,
        uint256 configuredCount,
        GenesisCitizen memory citizen
    ) internal pure {
        for (uint256 index = 0; index < configuredCount; ++index) {
            require(citizens[index].personId != citizen.personId, "duplicate genesis person");
            require(citizens[index].wallet != citizen.wallet, "duplicate genesis wallet");
        }
    }

    function _requireUniqueGenesisCitizenIndex(
        uint256[] memory selectedCitizenIndexes,
        uint256 configuredCount,
        uint256 citizenIndex
    ) internal pure {
        for (uint256 index = 0; index < configuredCount; ++index) {
            require(selectedCitizenIndexes[index] != citizenIndex, "duplicate genesis citizen index");
        }
    }

    function _requireUint32(uint256 value, string memory reason) internal pure returns (uint32 castValue) {
        require(value <= type(uint32).max, reason);

        // forge-lint: disable-next-line(unsafe-typecast)
        castValue = uint32(value);
    }

    function _indexedGenesisKey(string memory prefix, uint256 index, string memory suffix)
        internal
        pure
        returns (string memory key)
    {
        key = string.concat(prefix, _uintToString(index), suffix);
    }

    function _uintToString(uint256 value) internal pure returns (string memory text) {
        if (value == 0) {
            return "0";
        }

        uint256 temp = value;
        uint256 digits;
        while (temp != 0) {
            digits += 1;
            temp /= 10;
        }

        bytes memory buffer = new bytes(digits);
        while (value != 0) {
            digits -= 1;

            // forge-lint: disable-next-line(unsafe-typecast)
            buffer[digits] = bytes1(uint8(48 + value % 10));
            value /= 10;
        }

        text = string(buffer);
    }

    function _snapshot(address deployer) internal view returns (Deployment memory deployment) {
        deployment.deployer = deployer;
        deployment.llmToken = _llmTokenAddress;
        deployment.usdcToken = _usdcTokenAddress;
        deployment.kernel = address(_kernel);
        deployment.timelock = address(_timelock);
        deployment.router = address(_router);
        deployment.initialSetupAuthority = address(_initialSetupAuthority);
        deployment.identityRegistry = address(_identityRegistry);
        deployment.stakeRegistry = address(_stakeRegistry);
        deployment.stakingVault = address(_stakingVault);
        deployment.stakeLienRegistry = address(_stakeLienRegistry);
        deployment.electorateRegistry = address(_electorateRegistry);
        deployment.legislationRegistry = address(_legislationRegistry);
        deployment.moduleUpgradePlanRegistry = address(_moduleUpgradePlanRegistry);
        deployment.referendumRegistry = address(_referendumRegistry);
        deployment.congressCandidateRegistry = address(_congressCandidateRegistry);
        deployment.senateSeatRegistry = address(_senateSeatRegistry);
        deployment.landRegistry = address(_landRegistry);
        deployment.companyRegistry = address(_companyRegistry);
        deployment.treasuryVault = address(_treasuryVault);
        deployment.budgetEnvelopeRegistry = address(_budgetEnvelopeRegistry);
        deployment.officeRegistry = address(_officeRegistry);
        deployment.presidentRegistry = address(_presidentRegistry);
        deployment.executiveRegistry = address(_executiveRegistry);
        deployment.citizenEligibilityPolicy = address(_citizenEligibilityPolicy);
        deployment.unstakingPolicy = address(_unstakingPolicy);
        deployment.votingPowerPolicy = address(_votingPowerPolicy);
        deployment.candidateEligibilityPolicy = address(_candidateEligibilityPolicy);
        deployment.congressElectionPolicy = address(_congressElectionPolicy);
        deployment.referendumPolicy = address(_referendumPolicy);
        deployment.senatePowersPolicy = address(_senatePowersPolicy);
        deployment.landPartyPolicy = address(_landPartyPolicy);
        deployment.officePermissionPolicy = address(_officePermissionPolicy);
        deployment.treasurySpendingPolicy = address(_treasurySpendingPolicy);
        deployment.llmUsdcOracle = address(_llmUsdcOracle);
        deployment.lendingInterestRatePolicy = address(_lendingInterestRatePolicy);
        deployment.lendingRiskPolicy = address(_lendingRiskPolicy);
        deployment.congressElectionApp = address(_congressElectionApp);
        deployment.referendumApp = address(_referendumApp);
        deployment.referendumProposalValidator = _referendumApp.proposalValidator();
        deployment.senateApp = address(_senateApp);
        deployment.publicVetoApp = address(_publicVetoApp);
        deployment.decisionApp = address(_decisionApp);
        deployment.headOfStateApp = address(_headOfStateApp);
        deployment.cabinetApp = address(_cabinetApp);
        deployment.identityApp = address(_identityApp);
        deployment.civicAppealReview = address(_civicAppealReview);
        deployment.landRegistryApp = address(_landRegistryApp);
        deployment.countryRepresentativeElections = address(_countryRepresentativeElections);
        deployment.companyRegistryApp = address(_companyRegistryApp);
        deployment.payoutQueue = address(_payoutQueue);
        deployment.officeExecutor = address(_officeExecutor);
        deployment.lendingPool = address(_lendingPool);
        deployment.ministryTreasury = address(_ministryTreasury);
        deployment.financeOfficeId = FINANCE_OFFICE_ID;
        deployment.identityOfficeId = IDENTITY_OFFICE_ID;
        deployment.landOfficeId = LAND_OFFICE_ID;
        deployment.companyRegistryOfficeId = COMPANY_REGISTRY_OFFICE_ID;
        deployment.genesisCitizenCount = _genesisCitizenCount;
        deployment.genesisSenateSeatCount = _genesisSenateSeatCount;
        deployment.genesisCongressSeatCount = _genesisCongressSeatCount;
        deployment.genesisCongressContinuityCycleId = _genesisCongressContinuityCycleId;
        deployment.genesisCongressContinuityEnd = _genesisCongressContinuityEnd;
        deployment.genesisPresident = _presidentRegistry.currentPresident();
        deployment.genesisPresidentPersonId = _presidentRegistry.currentPresidentPersonId();
        deployment.financeOfficeAdmin = _financeOfficeAdmin;
        deployment.identityOfficeAdmin = _identityOfficeAdmin;
        deployment.landOfficeAdmin = _landOfficeAdmin;
        deployment.companyRegistryOfficeAdmin = _companyRegistryOfficeAdmin;
        deployment.justice = _snapshotJustice();
    }

    function _snapshotJustice() private view returns (JusticeDeployment memory deployment) {
        if (!_justiceEnabled) return deployment;
        deployment.enabled = true;
        deployment.app = address(_justiceApp);
        deployment.identityWriter = address(_justiceIdentityWriter);
        deployment.membershipRegistry = address(_membershipRegistry);
        deployment.decisions = address(_justiceDecisions);
        deployment.compensation = address(_justiceCompensation);
        deployment.charter = _justiceCharter;
        deployment.rostersHash = keccak256(abi.encode(_justiceRosters));
    }

    function _writeJusticeManifest(string memory key, JusticeDeployment memory deployment) private {
        vm.serializeBool(key, "justiceEnabled", deployment.enabled);
        if (!deployment.enabled) return;
        vm.serializeAddress(key, "justiceApp", deployment.app);
        vm.serializeAddress(key, "justiceIdentityWriter", deployment.identityWriter);
        vm.serializeAddress(key, "membershipRegistry", deployment.membershipRegistry);
        vm.serializeAddress(key, "justiceDecisions", deployment.decisions);
        vm.serializeAddress(key, "justiceCompensation", deployment.compensation);
        vm.serializeBytes32(key, "justiceRulesHash", deployment.charter.rulesHash);
        vm.serializeUint(key, "justiceTermEndTimestamp", deployment.charter.termEndsAt);
        vm.serializeUint(key, "justiceMaxRestrictionSeconds", deployment.charter.maxRestrictionDuration);
        vm.serializeUint(key, "justiceAllowedRightsMask", deployment.charter.allowedRights);
        vm.serializeBytes32(key, "justiceRostersHash", deployment.rostersHash);
    }

    function _writeDeploymentJson(Deployment memory deployment) internal {
        string memory deploymentKey = "deployment";
        vm.serializeBool(deploymentKey, "genesisComplete", false);

        vm.serializeUint(deploymentKey, "chainId", block.chainid);
        vm.serializeAddress(deploymentKey, "deployer", deployment.deployer);
        vm.serializeAddress(deploymentKey, "llmToken", deployment.llmToken);
        vm.serializeAddress(deploymentKey, "usdcToken", deployment.usdcToken);
        vm.serializeAddress(deploymentKey, "constitutionKernel", deployment.kernel);
        vm.serializeAddress(deploymentKey, "actionTimelock", deployment.timelock);
        vm.serializeAddress(deploymentKey, "governanceRouter", deployment.router);
        vm.serializeAddress(deploymentKey, "initialSetupAuthority", deployment.initialSetupAuthority);
        vm.serializeAddress(deploymentKey, "identityRegistry", deployment.identityRegistry);
        vm.serializeAddress(deploymentKey, "stakeRegistry", deployment.stakeRegistry);
        vm.serializeAddress(deploymentKey, "stakingVault", deployment.stakingVault);
        vm.serializeAddress(deploymentKey, "stakeLienRegistry", deployment.stakeLienRegistry);
        vm.serializeAddress(deploymentKey, "electorateRegistry", deployment.electorateRegistry);
        vm.serializeAddress(deploymentKey, "legislationRegistry", deployment.legislationRegistry);
        vm.serializeAddress(deploymentKey, "moduleUpgradePlanRegistry", deployment.moduleUpgradePlanRegistry);
        vm.serializeBytes32(
            deploymentKey, "moduleUpgradePlanRegistryRuntimeHash", deployment.moduleUpgradePlanRegistry.codehash
        );
        vm.serializeAddress(deploymentKey, "referendumRegistry", deployment.referendumRegistry);
        vm.serializeAddress(deploymentKey, "congressCandidateRegistry", deployment.congressCandidateRegistry);
        vm.serializeAddress(deploymentKey, "senateSeatRegistry", deployment.senateSeatRegistry);
        vm.serializeAddress(deploymentKey, "landRegistry", deployment.landRegistry);
        vm.serializeAddress(deploymentKey, "companyRegistry", deployment.companyRegistry);
        vm.serializeAddress(deploymentKey, "treasuryVault", deployment.treasuryVault);
        vm.serializeAddress(deploymentKey, "budgetEnvelopeRegistry", deployment.budgetEnvelopeRegistry);
        vm.serializeAddress(deploymentKey, "officeRegistry", deployment.officeRegistry);
        vm.serializeAddress(deploymentKey, "presidentRegistry", deployment.presidentRegistry);
        vm.serializeAddress(deploymentKey, "executiveRegistry", deployment.executiveRegistry);
        vm.serializeAddress(deploymentKey, "citizenEligibilityPolicy", deployment.citizenEligibilityPolicy);
        vm.serializeAddress(deploymentKey, "unstakingPolicy", deployment.unstakingPolicy);
        vm.serializeAddress(deploymentKey, "votingPowerPolicy", deployment.votingPowerPolicy);
        vm.serializeAddress(deploymentKey, "candidateEligibilityPolicy", deployment.candidateEligibilityPolicy);
        vm.serializeAddress(deploymentKey, "congressElectionPolicy", deployment.congressElectionPolicy);
        vm.serializeAddress(deploymentKey, "referendumPolicy", deployment.referendumPolicy);
        vm.serializeAddress(deploymentKey, "senatePowersPolicy", deployment.senatePowersPolicy);
        vm.serializeAddress(deploymentKey, "landPartyPolicy", deployment.landPartyPolicy);
        vm.serializeAddress(deploymentKey, "officePermissionPolicy", deployment.officePermissionPolicy);
        vm.serializeAddress(deploymentKey, "treasurySpendingPolicy", deployment.treasurySpendingPolicy);
        vm.serializeAddress(deploymentKey, "llmUsdcOracle", deployment.llmUsdcOracle);
        vm.serializeAddress(deploymentKey, "lendingInterestRatePolicy", deployment.lendingInterestRatePolicy);
        vm.serializeAddress(deploymentKey, "lendingRiskPolicy", deployment.lendingRiskPolicy);
        vm.serializeAddress(deploymentKey, "congressElectionApp", deployment.congressElectionApp);
        vm.serializeAddress(deploymentKey, "referendumApp", deployment.referendumApp);
        vm.serializeAddress(deploymentKey, "referendumProposalValidator", deployment.referendumProposalValidator);
        vm.serializeBytes32(
            deploymentKey, "referendumProposalValidatorRuntimeHash", deployment.referendumProposalValidator.codehash
        );
        vm.serializeAddress(deploymentKey, "senateApp", deployment.senateApp);
        vm.serializeAddress(deploymentKey, "publicVetoApp", deployment.publicVetoApp);
        vm.serializeAddress(deploymentKey, "decisionApp", deployment.decisionApp);
        vm.serializeAddress(deploymentKey, "headOfStateApp", deployment.headOfStateApp);
        vm.serializeAddress(deploymentKey, "cabinetApp", deployment.cabinetApp);
        vm.serializeAddress(deploymentKey, "identityApp", deployment.identityApp);
        vm.serializeAddress(deploymentKey, "civicAppealReview", deployment.civicAppealReview);
        if (!deployment.justice.enabled) {
            for (uint256 i; i < 5; ++i) {
                vm.serializeAddress(
                    deploymentKey, string.concat("civicReviewer", vm.toString(i)), _civicAppealReview.reviewerAt(i)
                );
            }
        }
        vm.serializeAddress(deploymentKey, "landRegistryApp", deployment.landRegistryApp);
        vm.serializeAddress(deploymentKey, "countryRepresentativeElections", deployment.countryRepresentativeElections);
        vm.serializeAddress(deploymentKey, "companyRegistryApp", deployment.companyRegistryApp);
        vm.serializeAddress(deploymentKey, "payoutQueue", deployment.payoutQueue);
        vm.serializeAddress(deploymentKey, "officeExecutor", deployment.officeExecutor);
        vm.serializeAddress(deploymentKey, "lendingPool", deployment.lendingPool);
        vm.serializeAddress(deploymentKey, "ministryTreasury", deployment.ministryTreasury);
        vm.serializeBytes32(deploymentKey, "financeOfficeId", deployment.financeOfficeId);
        vm.serializeBytes32(deploymentKey, "identityOfficeId", deployment.identityOfficeId);
        vm.serializeBytes32(deploymentKey, "landOfficeId", deployment.landOfficeId);
        vm.serializeBytes32(deploymentKey, "companyRegistryOfficeId", deployment.companyRegistryOfficeId);
        vm.serializeUint(deploymentKey, "genesisCitizenCount", deployment.genesisCitizenCount);
        vm.serializeUint(deploymentKey, "genesisSenateSeatCount", deployment.genesisSenateSeatCount);
        vm.serializeUint(deploymentKey, "genesisCongressSeatCount", deployment.genesisCongressSeatCount);
        vm.serializeUint(deploymentKey, "genesisCongressContinuityCycleId", deployment.genesisCongressContinuityCycleId);
        vm.serializeUint(deploymentKey, "genesisCongressContinuityEnd", deployment.genesisCongressContinuityEnd);
        vm.serializeAddress(deploymentKey, "genesisPresident", deployment.genesisPresident);
        vm.serializeBytes32(deploymentKey, "genesisPresidentPersonId", deployment.genesisPresidentPersonId);
        vm.serializeAddress(deploymentKey, "financeOfficeAdmin", deployment.financeOfficeAdmin);
        vm.serializeAddress(deploymentKey, "identityOfficeAdmin", deployment.identityOfficeAdmin);
        vm.serializeAddress(deploymentKey, "landOfficeAdmin", deployment.landOfficeAdmin);
        _writeJusticeManifest(deploymentKey, deployment.justice);
        string memory json =
            vm.serializeAddress(deploymentKey, "companyRegistryOfficeAdmin", deployment.companyRegistryOfficeAdmin);

        string memory path = string.concat(vm.projectRoot(), "/deployments/ethereum-mainnet.json");
        vm.createDir(string.concat(vm.projectRoot(), "/deployments"), true);
        vm.writeJson(json, path);
    }

    function _logDeployment(Deployment memory deployment) internal view {
        console2.log("Deployer:", deployment.deployer);
        console2.log("LLMToken:", deployment.llmToken);
        console2.log("USDCToken:", deployment.usdcToken);
        console2.log("Chain ID:", block.chainid);
        console2.log("ConstitutionKernel:", deployment.kernel);
        console2.log("ActionTimelock:", deployment.timelock);
        console2.log("GovernanceRouter:", deployment.router);
        console2.log("InitialSetupAuthority:", deployment.initialSetupAuthority);
        console2.log("IdentityRegistry:", deployment.identityRegistry);
        console2.log("StakeRegistry:", deployment.stakeRegistry);
        console2.log("LLMStakingVault:", deployment.stakingVault);
        console2.log("StakeLienRegistry:", deployment.stakeLienRegistry);
        console2.log("ElectorateRegistry:", deployment.electorateRegistry);
        console2.log("LegislationRegistry:", deployment.legislationRegistry);
        console2.log("ModuleUpgradePlanRegistry:", deployment.moduleUpgradePlanRegistry);
        console2.log("ReferendumProposalValidator:", deployment.referendumProposalValidator);
        console2.log("ReferendumRegistry:", deployment.referendumRegistry);
        console2.log("CongressCandidateRegistry:", deployment.congressCandidateRegistry);
        console2.log("SenateSeatRegistry:", deployment.senateSeatRegistry);
        console2.log("LandRegistry:", deployment.landRegistry);
        console2.log("CompanyRegistry:", deployment.companyRegistry);
        console2.log("TreasuryVault:", deployment.treasuryVault);
        console2.log("BudgetEnvelopeRegistry:", deployment.budgetEnvelopeRegistry);
        console2.log("OfficeRegistry:", deployment.officeRegistry);
        console2.log("PresidentRegistry:", deployment.presidentRegistry);
        console2.log("ExecutiveRegistry:", deployment.executiveRegistry);
        console2.log("LandPartyPolicy:", deployment.landPartyPolicy);
        console2.log("OfficePermissionPolicy:", deployment.officePermissionPolicy);
        console2.log("TreasurySpendingPolicy:", deployment.treasurySpendingPolicy);
        console2.log("LLMUSDCOracle:", deployment.llmUsdcOracle);
        console2.log("LendingInterestRatePolicy:", deployment.lendingInterestRatePolicy);
        console2.log("LendingRiskPolicy:", deployment.lendingRiskPolicy);
        console2.log("PayoutQueue:", deployment.payoutQueue);
        console2.log("DecisionApp:", deployment.decisionApp);
        console2.log("USDCLendingPool:", deployment.lendingPool);
        console2.log("MinistryTreasury:", deployment.ministryTreasury);
        console2.log("HeadOfStateApp:", deployment.headOfStateApp);
        console2.log("CabinetApp:", deployment.cabinetApp);
        console2.log("IdentityApp:", deployment.identityApp);
        console2.log("CivicAppealReview:", deployment.civicAppealReview);
        if (deployment.justice.enabled) {
            console2.log("JusticeApp:", deployment.justice.app);
            console2.log("JusticeIdentityWriter:", deployment.justice.identityWriter);
            console2.log("MembershipRegistry:", deployment.justice.membershipRegistry);
            console2.log("JusticeDecisions:", deployment.justice.decisions);
            console2.log("JusticeCompensation:", deployment.justice.compensation);
        }
        console2.log("LandRegistryApp:", deployment.landRegistryApp);
        console2.log("CountryRepresentativeElections:", deployment.countryRepresentativeElections);
        console2.log("CompanyRegistryApp:", deployment.companyRegistryApp);
        console2.log("OfficeExecutor:", deployment.officeExecutor);
        console2.logBytes32(deployment.financeOfficeId);
        console2.log("Finance Office Admin:", deployment.financeOfficeAdmin);
        console2.logBytes32(deployment.identityOfficeId);
        console2.log("Identity Office Admin:", deployment.identityOfficeAdmin);
        console2.logBytes32(deployment.landOfficeId);
        console2.log("Land Office Admin:", deployment.landOfficeAdmin);
        console2.logBytes32(deployment.companyRegistryOfficeId);
        console2.log("Company Registry Office Admin:", deployment.companyRegistryOfficeAdmin);
        console2.log("Genesis Citizen Count:", deployment.genesisCitizenCount);
        console2.log("Genesis Senate Seat Count:", deployment.genesisSenateSeatCount);
        console2.log("Genesis Congress Seat Count:", deployment.genesisCongressSeatCount);
        console2.log("Genesis Congress Continuity Cycle ID:", deployment.genesisCongressContinuityCycleId);
        console2.log("Genesis Congress Continuity End:", deployment.genesisCongressContinuityEnd);
        console2.log("Genesis President:", deployment.genesisPresident);
        console2.logBytes32(deployment.genesisPresidentPersonId);
    }
}
