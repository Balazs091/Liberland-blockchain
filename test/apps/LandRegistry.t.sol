// SPDX-License-Identifier: MIT
pragma solidity 0.9.0;

import {RegistryApprovalFixture} from "../helpers/RegistryApprovalFixture.sol";
import {IRegistryApproval} from "../../contracts/interfaces/IRegistryApproval.sol";
import {IERC1271} from "@openzeppelin/contracts/interfaces/IERC1271.sol";
import {ERC1271WalletMock} from "@openzeppelin/contracts/mocks/ERC1271WalletMock.sol";

import {LandRegistryApp} from "../../contracts/apps/LandRegistryApp.sol";
import {ConstitutionKernel} from "../../contracts/core/ConstitutionKernel.sol";
import {ILandPartyPolicy} from "../../contracts/interfaces/ILandPartyPolicy.sol";
import {ILandRegistry} from "../../contracts/interfaces/ILandRegistry.sol";
import {ILandRegistryApp} from "../../contracts/interfaces/ILandRegistryApp.sol";
import {KernelModuleIds} from "../../contracts/libraries/KernelModuleIds.sol";
import {LandPartyPolicy} from "../../contracts/policies/LandPartyPolicy.sol";
import {OfficePermissionPolicy} from "../../contracts/policies/OfficePermissionPolicy.sol";
import {CompanyRegistry} from "../../contracts/registries/CompanyRegistry.sol";
import {IdentityRegistry} from "../../contracts/registries/IdentityRegistry.sol";
import {LandRegistry} from "../../contracts/registries/LandRegistry.sol";
import {OfficeRegistry} from "../../contracts/registries/OfficeRegistry.sol";
import {CompanyTypes} from "../../contracts/types/CompanyTypes.sol";
import {IdentityTypes} from "../../contracts/types/IdentityTypes.sol";
import {LandTypes} from "../../contracts/types/LandTypes.sol";
import {OfficeTypes} from "../../contracts/types/OfficeTypes.sol";

/// @notice A director wallet that requires canonical ABI padding and approval of the exact digest/signature pair.
contract StrictERC1271DirectorWalletMock is IERC1271 {
    address private immutable _approver = msg.sender;
    bytes32 private _approvedDigest;
    bytes32 private _approvedSignatureHash;
    bool private _approved;

    function approve(bytes32 digest, bytes calldata signature) external {
        require(msg.sender == _approver);
        _approvedDigest = digest;
        _approvedSignatureHash = keccak256(signature);
        _approved = true;
    }

    function isValidSignature(bytes32 digest, bytes calldata signature) external view returns (bytes4) {
        if (msg.data.length != 100 + ((signature.length + 31) / 32) * 32) return 0xffffffff;
        for (uint256 index = 100 + signature.length; index < msg.data.length; ++index) {
            if (msg.data[index] != 0) return 0xffffffff;
        }
        return _approved && digest == _approvedDigest && keccak256(signature) == _approvedSignatureHash
            ? IERC1271.isValidSignature.selector
            : bytes4(0xffffffff);
    }
}

/// @title LandRegistryTest
/// @notice Covers stable parties, signed transfers, version lineage, split powers, and atomic parcel operations.
contract LandRegistryTest is RegistryApprovalFixture {
    event EncumbranceRegistered(
        bytes32 indexed encumbranceId,
        bytes32 indexed parcelId,
        bytes32 indexed titleId,
        bytes32 typeCode,
        bytes32 beneficiaryPartyKey,
        bytes32 transactionId,
        uint64 registeredAt
    );

    bytes32 internal constant LAND_OFFICE_ID = keccak256("office.land");
    bytes32 internal constant PARCEL_ID = keccak256("parcel.one");
    bytes32 internal constant PARCEL_TWO_ID = keccak256("parcel.two");
    bytes32 internal constant TITLE_ID = keccak256("title.one");
    bytes32 internal constant TITLE_TWO_ID = keccak256("title.two");
    bytes32 internal constant SELLER_PERSON_ID = keccak256("person.seller");
    bytes32 internal constant BUYER_PERSON_ID = keccak256("person.buyer");
    bytes32 internal constant LAND_ADMIN_PERSON_ID = keccak256("person.land.admin");
    bytes32 internal constant LAND_CLERK_PERSON_ID = keccak256("person.land.clerk");
    bytes32 internal constant COMPANY_ID = keccak256("company.owner");
    bytes32 internal constant DISPUTE_ID = keccak256("dispute.one");
    bytes32 internal constant ENCUMBRANCE_ID = keccak256("encumbrance.one");

    uint256 internal constant SELLER_KEY = 0xA11CE;
    uint256 internal constant BUYER_KEY = 0xB0B;
    uint256 internal constant BUYER_REPLACEMENT_KEY = 0xB0B02;
    uint256 internal constant COMPANY_DIRECTOR_KEY = 0xD1EC70;

    address internal constant LAND_ADMIN = address(0x1A01);
    address internal constant LAND_CLERK = address(0x1A02);
    address internal constant OTHER_CLERK = address(0x1A03);
    address internal constant OUTSIDER = address(0xBAD);

    ConstitutionKernel internal kernel;
    IdentityRegistry internal identityRegistry;
    CompanyRegistry internal companyRegistry;
    OfficeRegistry internal officeRegistry;
    LandRegistry internal landRegistry;
    OfficePermissionPolicy internal officePermissionPolicy;
    LandPartyPolicy internal landPartyPolicy;
    LandRegistryApp internal landRegistryApp;

    address internal seller;
    address internal buyer;
    address internal buyerReplacement;

    function setUp() public {
        seller = vm.addr(SELLER_KEY);
        buyer = vm.addr(BUYER_KEY);
        buyerReplacement = vm.addr(BUYER_REPLACEMENT_KEY);

        kernel = new ConstitutionKernel(address(this));
        identityRegistry = new IdentityRegistry(address(kernel));
        companyRegistry = new CompanyRegistry(address(kernel));
        officeRegistry = new OfficeRegistry(address(kernel));
        landRegistry = new LandRegistry(address(kernel));
        officePermissionPolicy = new OfficePermissionPolicy();
        landPartyPolicy =
            new LandPartyPolicy(address(identityRegistry), address(companyRegistry), address(officeRegistry));
        landRegistryApp = new LandRegistryApp(
            address(landRegistry),
            address(officeRegistry),
            address(officePermissionPolicy),
            address(landPartyPolicy),
            LAND_OFFICE_ID
        );

        kernel.bootstrapSetModule(KernelModuleIds.IDENTITY_REGISTRY, address(identityRegistry));
        kernel.bootstrapSetModule(KernelModuleIds.IDENTITY_REGISTRY_AUTHORITY, address(this));
        kernel.bootstrapSetModule(KernelModuleIds.COMPANY_REGISTRY, address(companyRegistry));
        kernel.bootstrapSetModule(KernelModuleIds.COMPANY_REGISTRY_AUTHORITY, address(this));
        kernel.bootstrapSetModule(KernelModuleIds.OFFICE_REGISTRY, address(officeRegistry));
        kernel.bootstrapSetModule(KernelModuleIds.OFFICE_REGISTRY_AUTHORITY, address(this));
        kernel.bootstrapSetModule(KernelModuleIds.LAND_REGISTRY, address(landRegistry));
        kernel.bootstrapSetModule(KernelModuleIds.LAND_REGISTRY_APP, address(landRegistryApp));
        kernel.bootstrapSetModule(KernelModuleIds.LAND_REGISTRY_AUTHORITY, address(landRegistryApp));
        kernel.bootstrapSetModule(KernelModuleIds.OFFICE_PERMISSION_POLICY, address(officePermissionPolicy));
        kernel.bootstrapSetModule(KernelModuleIds.LAND_PARTY_POLICY, address(landPartyPolicy));
        kernel.bootstrapSetModule(KernelModuleIds.ACTION_TIMELOCK, address(this));

        officeRegistry.registerOffice(
            LAND_OFFICE_ID, OfficeTypes.OfficeKind.LandRegistryOffice, "Land Registry Office", LAND_ADMIN
        );
        officeRegistry.setClerkStatus(LAND_OFFICE_ID, LAND_CLERK, true);
        _registerPerson(SELLER_PERSON_ID, seller);
        _registerPerson(BUYER_PERSON_ID, buyer);
        _registerPerson(LAND_ADMIN_PERSON_ID, LAND_ADMIN);
        _registerPerson(LAND_CLERK_PERSON_ID, LAND_CLERK);

        kernel.disableBootstrapAuthority();
        skip(1);
    }

    function test_InactiveOfficeCannotSignOrAcquire() public {
        LandTypes.PartyRef memory office = LandTypes.PartyRef(landPartyPolicy.officeNamespace(), LAND_OFFICE_ID);
        assertTrue(landPartyPolicy.isAuthorizedSigner(office, LAND_ADMIN));
        officeRegistry.setOfficeActive(LAND_OFFICE_ID, false);
        assertTrue(officeRegistry.isOfficeAdminAppointment(LAND_OFFICE_ID, LAND_ADMIN));
        assertFalse(landPartyPolicy.isAuthorizedSigner(office, LAND_ADMIN));
        assertFalse(landPartyPolicy.canAcquireLand(office));
        officeRegistry.setOfficeActive(LAND_OFFICE_ID, true);
        assertTrue(landPartyPolicy.isAuthorizedSigner(office, LAND_ADMIN));
    }

    function test_ParcelFinalizationRequiresVerifiedIndependentPeople() public {
        LandTypes.ParcelInput memory draft = _parcelInput("parcel", "draft", keccak256("survey"));
        vm.prank(LAND_CLERK);
        landRegistryApp.submitParcelDraft(PARCEL_ID, draft, keccak256("draft"));
        LandTypes.RecordAnchor memory anchor = _anchor("activation", landRegistry.getParcel(PARCEL_ID).versionHash);
        bytes32 transaction = keccak256("activate");
        bytes memory action = abi.encodeCall(landRegistryApp.activateParcel, (PARCEL_ID, 1, anchor, transaction));
        vm.prank(LAND_ADMIN);
        vm.expectPartialRevert(IRegistryApproval.MissingRegistryApproval.selector);
        landRegistryApp.activateParcel(PARCEL_ID, 1, anchor, transaction);

        officeRegistry.setClerkStatus(LAND_OFFICE_ID, OTHER_CLERK, true);
        bytes32[] memory ids = _recordIds(PARCEL_ID);
        bytes32 state = landRegistryApp.registryStateHash(ids);
        vm.prank(OTHER_CLERK);
        vm.expectPartialRevert(IRegistryApproval.InvalidRegistryOfficer.selector);
        landRegistryApp.approveRegistryAction(keccak256(action), ids, state, uint64(block.timestamp + 1 days));
        _approveLandAction(PARCEL_ID, action);
        IdentityTypes.WalletLink memory admin = identityRegistry.getWalletLink(LAND_ADMIN);
        admin.personId = LAND_CLERK_PERSON_ID;
        vm.mockCall(
            address(identityRegistry), abi.encodeCall(identityRegistry.getWalletLink, (LAND_ADMIN)), abi.encode(admin)
        );
        vm.prank(LAND_ADMIN);
        vm.expectPartialRevert(IRegistryApproval.InvalidRegistryOfficer.selector);
        landRegistryApp.activateParcel(PARCEL_ID, 1, anchor, transaction);
        vm.clearMockedCalls();
        vm.prank(LAND_ADMIN);
        landRegistryApp.activateParcel(PARCEL_ID, 1, anchor, transaction);
        assertEq(landRegistry.getParcel(PARCEL_ID).revision, 2);
    }

    function test_EncumbranceChangeInvalidatesApprovalEvenWithUnchangedParcelAndTitleHashes() public {
        _activateParcelWithTitle(PARCEL_ID, TITLE_ID, "parcel.one", _personParty(SELLER_PERSON_ID));
        LandTypes.EncumbranceInput memory lien = LandTypes.EncumbranceInput({
            titleId: TITLE_ID,
            typeCode: keccak256("mortgage"),
            beneficiary: _personParty(BUYER_PERSON_ID),
            anchor: _anchor("mortgage", landRegistry.getTitle(TITLE_ID).versionHash),
            validUntil: 0
        });
        bytes32 transaction = keccak256("register");
        bytes memory first = abi.encodeCall(landRegistryApp.registerEncumbrance, (ENCUMBRANCE_ID, lien, transaction));
        _approveLandAction(PARCEL_ID, first);
        _executeLandAction(
            PARCEL_ID,
            abi.encodeCall(landRegistryApp.registerEncumbrance, (keccak256("other"), lien, keccak256("other.tx")))
        );
        vm.prank(LAND_ADMIN);
        vm.expectPartialRevert(IRegistryApproval.MissingRegistryApproval.selector);
        landRegistryApp.registerEncumbrance(ENCUMBRANCE_ID, lien, transaction);
        _executeLandAction(PARCEL_ID, first);
        vm.prank(LAND_ADMIN);
        vm.expectPartialRevert(IRegistryApproval.MissingRegistryApproval.selector);
        landRegistryApp.releaseEncumbrance(
            ENCUMBRANCE_ID, _anchor("release", lien.anchor.contentHash), keccak256("release")
        );
        assertEq(landRegistry.activeEncumbranceCountOf(PARCEL_ID), 2);
    }

    function test_InterfacesExposeCleanDesignSelectors() public pure {
        assertTrue(ILandRegistry.createParcelDraft.selector != bytes4(0));
        assertTrue(ILandRegistry.subdivideParcel.selector != bytes4(0));
        assertTrue(ILandRegistry.mergeParcels.selector != bytes4(0));
        assertTrue(ILandRegistryApp.hashTitleTransferAuthorization.selector != bytes4(0));
        assertTrue(ILandRegistryApp.adjustBoundary.selector != bytes4(0));
    }

    function test_LandEligibilityDoesNotReadDynamicIdentityMetadata() public {
        identityRegistry.setIdentityRecord(
            BUYER_PERSON_ID,
            IdentityTypes.IdentityRecordInput({
                metadataHash: keccak256("large.metadata"),
                metadataURI: string(new bytes(16_384)),
                verificationStatus: IdentityTypes.VerificationStatus.Verified,
                citizenshipStatus: IdentityTypes.CitizenshipStatus.Citizen,
                ageClass: IdentityTypes.AgeClass.Adult,
                correctionFlag: false,
                finalSuspension: false
            })
        );
        // A full dynamic record copy would make an authorization check depend on an unrelated metadata payload.
        (bool success, bytes memory result) = address(landPartyPolicy).staticcall{gas: 30_000}(
            abi.encodeCall(landPartyPolicy.canAcquireLand, (_personParty(BUYER_PERSON_ID)))
        );
        assertTrue(success);
        assertTrue(abi.decode(result, (bool)));
        assertFalse(landPartyPolicy.canAcquireLand(_personParty(bytes32(uint256(999)))));
    }

    function test_ClerkPreparesButOnlyRegistrarFinalizesAndVersionsAreChained() public {
        vm.prank(LAND_CLERK);
        landRegistryApp.submitParcelDraft(
            PARCEL_ID, _parcelInput("parcel.one", "draft.one", keccak256("survey.genesis")), keccak256("tx.draft")
        );

        LandTypes.ParcelRecord memory draft = landRegistry.getParcel(PARCEL_ID);
        assertEq(draft.revision, 1);
        assertNotEq(draft.versionHash, bytes32(0));
        assertEq(uint256(draft.status), uint256(LandTypes.ParcelStatus.Draft));

        vm.expectRevert(
            abi.encodeWithSelector(
                ILandRegistryApp.UnauthorizedLandRegistryOfficeAction.selector,
                LAND_CLERK,
                LAND_OFFICE_ID,
                OfficeTypes.OfficeActionClass.FinalizeLandRecords
            )
        );
        vm.prank(LAND_CLERK);
        landRegistryApp.activateParcel(
            PARCEL_ID, draft.revision, _anchor("parcel.activation", draft.versionHash), keccak256("tx.activate")
        );

        _executeLandAction(
            PARCEL_ID,
            abi.encodeCall(
                landRegistryApp.activateParcel,
                (PARCEL_ID, draft.revision, _anchor("parcel.activation", draft.versionHash), keccak256("tx.activate"))
            )
        );

        LandTypes.ParcelRecord memory active = landRegistry.getParcel(PARCEL_ID);
        assertEq(active.revision, 2);
        assertNotEq(active.versionHash, draft.versionHash);
        assertEq(active.anchor.lineageHash, draft.versionHash);
        assertEq(uint256(active.status), uint256(LandTypes.ParcelStatus.Active));

        LandTypes.PartyRef memory sellerParty = _personParty(SELLER_PERSON_ID);
        _executeLandAction(
            PARCEL_ID,
            abi.encodeCall(
                landRegistryApp.registerTitle,
                (
                    TITLE_ID,
                    _titleInput(PARCEL_ID, sellerParty, active.versionHash, "title.register"),
                    keccak256("tx.title.register")
                )
            )
        );

        LandTypes.TitleRecord memory title = landRegistry.getTitle(TITLE_ID);
        assertEq(title.holder.namespace, landPartyPolicy.personNamespace());
        assertEq(title.holder.id, SELLER_PERSON_ID);
        assertEq(title.revision, 1);
        assertEq(title.anchor.lineageHash, active.versionHash);
    }

    function test_ParcelRevisionInvalidatesPreviouslySignedTitleTransfer() public {
        _activateParcelWithTitle(PARCEL_ID, TITLE_ID, "parcel.one", _personParty(SELLER_PERSON_ID));
        LandTypes.TitleTransferRequest memory request = _transferRequest(TITLE_ID, _personParty(BUYER_PERSON_ID));
        (bytes memory sellerSignature, bytes memory buyerSignature) = _signTransfer(request, SELLER_KEY, BUYER_KEY);
        LandTypes.ParcelRecord memory parcel = landRegistry.getParcel(PARCEL_ID);
        LandTypes.ParcelInput memory revised = _parcelInput("parcel.one", "title.revised", parcel.versionHash);
        revised.areaSquareMeters = parcel.areaSquareMeters + 100;
        _executeLandAction(
            PARCEL_ID,
            abi.encodeCall(
                landRegistryApp.reviseParcel, (PARCEL_ID, parcel.revision, revised, keccak256("title.revise"))
            )
        );
        assertEq(landRegistry.getTitle(TITLE_ID).versionHash, request.expectedVersionHash);
        bytes32 revisedVersionHash = landRegistry.getParcel(PARCEL_ID).versionHash;
        vm.prank(LAND_ADMIN);
        vm.expectRevert(
            abi.encodeWithSelector(
                ILandRegistryApp.StaleTransferParcelVersion.selector,
                PARCEL_ID,
                request.expectedParcelVersionHash,
                revisedVersionHash
            )
        );
        landRegistryApp.transferTitle(request, seller, sellerSignature, buyer, buyerSignature);
        assertEq(landRegistryApp.titleTransferNonce(TITLE_ID), 0);
        request.expectedParcelVersionHash = revisedVersionHash;
        vm.prank(LAND_ADMIN);
        vm.expectRevert(
            abi.encodeWithSelector(
                ILandRegistryApp.InvalidSignature.selector,
                keccak256(abi.encode(request.newHolder.namespace, SELLER_PERSON_ID)),
                seller
            )
        );
        landRegistryApp.transferTitle(request, seller, sellerSignature, buyer, buyerSignature);
        request = _transferRequest(TITLE_ID, _personParty(BUYER_PERSON_ID));
        (sellerSignature, buyerSignature) = _signTransfer(request, SELLER_KEY, BUYER_KEY);
        vm.prank(LAND_ADMIN);
        landRegistryApp.transferTitle(request, seller, sellerSignature, buyer, buyerSignature);
        assertEq(landRegistry.getTitle(TITLE_ID).holder.id, BUYER_PERSON_ID);
    }

    function test_TitleTransferRequiresCurrentSellerAndBuyerSignaturesAndCannotReplay() public {
        _activateParcelWithTitle(PARCEL_ID, TITLE_ID, "parcel.one", _personParty(SELLER_PERSON_ID));
        LandTypes.TitleTransferRequest memory request = _transferRequest(TITLE_ID, _personParty(BUYER_PERSON_ID));
        (bytes memory sellerSignature, bytes memory buyerSignature) = _signTransfer(request, SELLER_KEY, BUYER_KEY);

        vm.expectRevert(
            abi.encodeWithSelector(
                ILandRegistryApp.UnauthorizedLandRegistryOfficeAction.selector,
                LAND_CLERK,
                LAND_OFFICE_ID,
                OfficeTypes.OfficeActionClass.FinalizeLandRecords
            )
        );
        vm.prank(LAND_CLERK);
        landRegistryApp.transferTitle(request, seller, sellerSignature, buyer, buyerSignature);

        vm.prank(LAND_ADMIN);
        landRegistryApp.transferTitle(request, seller, sellerSignature, buyer, buyerSignature);

        LandTypes.TitleRecord memory transferred = landRegistry.getTitle(TITLE_ID);
        assertEq(transferred.holder.id, BUYER_PERSON_ID);
        assertEq(transferred.revision, 2);
        assertEq(landRegistryApp.titleTransferNonce(TITLE_ID), 1);

        (bytes32 parcelId, LandTypes.PartyRef memory holder, bytes32 parcelVersionHash) =
            landRegistry.getTransferContext(TITLE_ID);
        assertEq(parcelId, transferred.parcelId);
        assertEq(holder.namespace, transferred.holder.namespace);
        assertEq(holder.id, transferred.holder.id);
        assertEq(parcelVersionHash, landRegistry.getParcel(PARCEL_ID).versionHash);

        vm.expectRevert(
            abi.encodeWithSelector(ILandRegistryApp.InvalidTransferNonce.selector, TITLE_ID, uint256(0), uint256(1))
        );
        vm.prank(LAND_ADMIN);
        landRegistryApp.transferTitle(request, seller, sellerSignature, buyer, buyerSignature);
    }

    function test_TitleAuthorityFollowsPersonWalletMigration() public {
        _activateParcelWithTitle(PARCEL_ID, TITLE_ID, "parcel.one", _personParty(BUYER_PERSON_ID));

        identityRegistry.setWalletLink(BUYER_PERSON_ID, buyer, IdentityTypes.WalletLinkStatus.Revoked);
        identityRegistry.setWalletLink(BUYER_PERSON_ID, buyerReplacement, IdentityTypes.WalletLinkStatus.Active);

        LandTypes.TitleTransferRequest memory request = _transferRequest(TITLE_ID, _personParty(SELLER_PERSON_ID));
        (bytes memory oldWalletSignature, bytes memory sellerSignature) = _signTransfer(request, BUYER_KEY, SELLER_KEY);

        bytes32 buyerPartyKey = landPartyPolicy.partyKey(_personParty(BUYER_PERSON_ID));
        vm.expectRevert(abi.encodeWithSelector(ILandRegistryApp.InvalidPartySigner.selector, buyerPartyKey, buyer));
        vm.prank(LAND_ADMIN);
        landRegistryApp.transferTitle(request, buyer, oldWalletSignature, seller, sellerSignature);

        bytes32 digest = landRegistryApp.hashTitleTransferAuthorization(request);
        bytes memory replacementSignature = _signature(BUYER_REPLACEMENT_KEY, digest);
        vm.prank(LAND_ADMIN);
        landRegistryApp.transferTitle(request, buyerReplacement, replacementSignature, seller, sellerSignature);

        assertEq(landRegistry.getTitle(TITLE_ID).holder.id, SELLER_PERSON_ID);
    }

    function test_CompanyPartyUsesAnActiveDirectorAndFutureNamespacesRemainPolicyReplaceable() public {
        _approveCompany();

        LandTypes.PartyRef memory companyParty =
            LandTypes.PartyRef({namespace: landPartyPolicy.companyNamespace(), id: COMPANY_ID});
        assertFalse(landPartyPolicy.canAcquireLand(companyParty));

        companyRegistry.setDirector(COMPANY_ID, seller, keccak256("director"), true);
        assertTrue(landPartyPolicy.canAcquireLand(companyParty));
        assertTrue(landPartyPolicy.isAuthorizedSigner(companyParty, seller));

        LandTypes.PartyRef memory futureOwnershipGroup =
            LandTypes.PartyRef({namespace: keccak256("party.ownership-group"), id: keccak256("group.one")});
        assertFalse(landPartyPolicy.partyExists(futureOwnershipGroup));
        assertNotEq(landPartyPolicy.partyKey(futureOwnershipGroup), bytes32(0));
    }

    function test_CompanyTitleSupportsEip1271DirectorConsent() public {
        address directorOwner = vm.addr(COMPANY_DIRECTOR_KEY);
        ERC1271WalletMock directorSafe = new ERC1271WalletMock(directorOwner);
        CompanyTypes.CompanyInput memory companyInput = CompanyTypes.CompanyInput({
            registrationNumberHash: bytes32(0),
            nameHash: keccak256("safe.company.name"),
            jurisdictionHash: keccak256("safe.company.jurisdiction"),
            registeredOfficeHash: keccak256("safe.company.office"),
            metadataHash: keccak256("safe.company.metadata"),
            articlesHash: keccak256("safe.company.articles"),
            uboHash: keccak256("safe.company.ubo"),
            registeredCapital: 1_000_000
        });
        companyRegistry.submitCompany(COMPANY_ID, directorOwner, companyInput);
        companyRegistry.approveCompany(COMPANY_ID, keccak256("LLC-SAFE"));
        companyRegistry.setDirector(COMPANY_ID, address(directorSafe), keccak256("director.safe"), true);

        LandTypes.PartyRef memory companyParty =
            LandTypes.PartyRef({namespace: landPartyPolicy.companyNamespace(), id: COMPANY_ID});
        _activateParcelWithTitle(PARCEL_ID, TITLE_ID, "parcel.safe", companyParty);
        assertEq(landRegistry.activeCompanyTitleCount(COMPANY_ID), 1);
        LandTypes.TitleTransferRequest memory request = _transferRequest(TITLE_ID, _personParty(BUYER_PERSON_ID));
        bytes32 digest = landRegistryApp.hashTitleTransferAuthorization(request);

        vm.prank(LAND_ADMIN);
        landRegistryApp.transferTitle(
            request,
            address(directorSafe),
            _signature(COMPANY_DIRECTOR_KEY, digest),
            buyer,
            _signature(BUYER_KEY, digest)
        );

        assertEq(landRegistry.getTitle(TITLE_ID).holder.id, BUYER_PERSON_ID);
        assertEq(landRegistry.activeCompanyTitleCount(COMPANY_ID), 0);
    }

    function test_CompanyTitleSupportsStrictEip1271PaddingFor65ByteSignature() public {
        StrictERC1271DirectorWalletMock directorSafe = _strictDirectorCompanyTitle();
        LandTypes.TitleTransferRequest memory request = _transferRequest(TITLE_ID, _personParty(BUYER_PERSON_ID));
        bytes32 digest = landRegistryApp.hashTitleTransferAuthorization(request);
        bytes memory signature = _signature(COMPANY_DIRECTOR_KEY, digest);
        assertEq(signature.length, 65);
        directorSafe.approve(digest, signature);

        vm.prank(LAND_ADMIN);
        landRegistryApp.transferTitle(request, address(directorSafe), signature, buyer, _signature(BUYER_KEY, digest));

        LandTypes.TitleRecord memory title = landRegistry.getTitle(TITLE_ID);
        assertEq(title.holder.namespace, landPartyPolicy.personNamespace());
        assertEq(title.holder.id, BUYER_PERSON_ID);
        assertEq(title.revision, 2);
        assertEq(landRegistryApp.titleTransferNonce(TITLE_ID), 1);
    }

    function test_StrictEip1271RejectsChangedSignatureOrDigestWithoutConsumingTitleNonce() public {
        StrictERC1271DirectorWalletMock directorSafe = _strictDirectorCompanyTitle();
        LandTypes.TitleTransferRequest memory request = _transferRequest(TITLE_ID, _personParty(BUYER_PERSON_ID));
        bytes32 digest = landRegistryApp.hashTitleTransferAuthorization(request);
        bytes memory signature = _signature(COMPANY_DIRECTOR_KEY, digest);
        directorSafe.approve(digest, signature);
        bytes32 titleBefore = keccak256(abi.encode(landRegistry.getTitle(TITLE_ID)));
        bytes memory invalidSignature = _signature(COMPANY_DIRECTOR_KEY, digest);
        invalidSignature[0] = bytes1(uint8(invalidSignature[0]) ^ 1);
        bytes memory expectedError = abi.encodeWithSelector(
            ILandRegistryApp.InvalidSignature.selector,
            landPartyPolicy.partyKey(landRegistry.getTitle(TITLE_ID).holder),
            address(directorSafe)
        );

        vm.expectRevert(expectedError);
        vm.prank(LAND_ADMIN);
        landRegistryApp.transferTitle(
            request, address(directorSafe), invalidSignature, buyer, _signature(BUYER_KEY, digest)
        );
        assertEq(keccak256(abi.encode(landRegistry.getTitle(TITLE_ID))), titleBefore);
        assertEq(landRegistryApp.titleTransferNonce(TITLE_ID), 0);

        bytes32 originalTransactionId = request.transactionId;
        request.transactionId = keccak256("unapproved.transfer.transaction");
        bytes32 unapprovedDigest = landRegistryApp.hashTitleTransferAuthorization(request);
        vm.expectRevert(expectedError);
        vm.prank(LAND_ADMIN);
        landRegistryApp.transferTitle(
            request, address(directorSafe), signature, buyer, _signature(BUYER_KEY, unapprovedDigest)
        );
        assertEq(keccak256(abi.encode(landRegistry.getTitle(TITLE_ID))), titleBefore);
        assertEq(landRegistryApp.titleTransferNonce(TITLE_ID), 0);

        request.transactionId = originalTransactionId;
        vm.prank(LAND_ADMIN);
        landRegistryApp.transferTitle(request, address(directorSafe), signature, buyer, _signature(BUYER_KEY, digest));
        assertEq(landRegistry.getTitle(TITLE_ID).holder.id, BUYER_PERSON_ID);
        assertEq(landRegistryApp.titleTransferNonce(TITLE_ID), 1);
    }

    function test_StrictEip1271DirectorRejectsTruncatedOrNonzeroPadding() public {
        StrictERC1271DirectorWalletMock directorSafe = new StrictERC1271DirectorWalletMock();
        bytes32 digest = keccak256("strict.director.approved.digest");
        bytes memory signature = _signature(COMPANY_DIRECTOR_KEY, digest);
        directorSafe.approve(digest, signature);
        bytes memory callData = abi.encodeCall(IERC1271.isValidSignature, (digest, signature));
        (bool success, bytes memory result) = address(directorSafe).staticcall(callData);
        assertTrue(success);
        assertEq(abi.decode(result, (bytes4)), IERC1271.isValidSignature.selector);

        bytes memory truncated = new bytes(100 + signature.length);
        for (uint256 index = 0; index < truncated.length; ++index) {
            truncated[index] = callData[index];
        }
        (success, result) = address(directorSafe).staticcall(truncated);
        assertTrue(success);
        assertEq(abi.decode(result, (bytes4)), bytes4(0xffffffff));

        callData[callData.length - 1] = 0x01;
        (success, result) = address(directorSafe).staticcall(callData);
        assertTrue(success);
        assertEq(abi.decode(result, (bytes4)), bytes4(0xffffffff));
    }

    function test_CurrentAppOnlyClosesExpiredLease() public {
        vm.prank(LAND_CLERK);
        landRegistryApp.submitParcelDraft(
            PARCEL_ID, _parcelInput("lease", "lease.draft", keccak256("lease.genesis")), keccak256("tx.lease.draft")
        );
        LandTypes.ParcelRecord memory draft = landRegistry.getParcel(PARCEL_ID);
        _executeLandAction(
            PARCEL_ID,
            abi.encodeCall(
                landRegistryApp.activateParcel,
                (
                    PARCEL_ID,
                    draft.revision,
                    _anchor("lease.activation", draft.versionHash),
                    keccak256("tx.lease.activation")
                )
            )
        );
        LandTypes.ParcelRecord memory active = landRegistry.getParcel(PARCEL_ID);
        uint64 leaseExpiresAt = uint64(block.timestamp + 1 days);
        LandTypes.TitleInput memory input = LandTypes.TitleInput({
            parcelId: PARCEL_ID,
            holder: _personParty(SELLER_PERSON_ID),
            anchor: _anchor("lease.title", active.versionHash),
            tenureType: LandTypes.TenureType.Leasehold,
            leaseExpiresAt: leaseExpiresAt
        });
        _executeLandAction(
            PARCEL_ID, abi.encodeCall(landRegistryApp.registerTitle, (TITLE_ID, input, keccak256("tx.lease.title")))
        );
        LandTypes.TitleRecord memory title = landRegistry.getTitle(TITLE_ID);

        _approveLandAction(
            PARCEL_ID,
            abi.encodeCall(
                landRegistryApp.closeExpiredLease,
                (
                    PARCEL_ID,
                    TITLE_ID,
                    title.versionHash,
                    _anchor("lease.close", title.versionHash),
                    keccak256("tx.lease.close")
                )
            )
        );
        vm.expectRevert(abi.encodeWithSelector(ILandRegistryApp.TitleNotExpiredLease.selector, TITLE_ID));
        vm.prank(LAND_ADMIN);
        landRegistryApp.closeExpiredLease(
            PARCEL_ID,
            TITLE_ID,
            title.versionHash,
            _anchor("lease.close", title.versionHash),
            keccak256("tx.lease.close")
        );

        vm.warp(leaseExpiresAt);
        _executeLandAction(
            PARCEL_ID,
            abi.encodeCall(
                landRegistryApp.closeExpiredLease,
                (
                    PARCEL_ID,
                    TITLE_ID,
                    title.versionHash,
                    _anchor("lease.close", title.versionHash),
                    keccak256("tx.lease.close")
                )
            )
        );
        assertFalse(landRegistry.getTitle(TITLE_ID).active);
    }

    function test_SubdivisionRejectsExpiredLeaseWithoutChangingParent() public {
        vm.prank(LAND_CLERK);
        landRegistryApp.submitParcelDraft(
            PARCEL_ID,
            _parcelInput("expired.split", "expired.split.draft", keccak256("expired.split.genesis")),
            keccak256("tx.expired.split.draft")
        );
        LandTypes.ParcelRecord memory draft = landRegistry.getParcel(PARCEL_ID);
        _executeLandAction(
            PARCEL_ID,
            abi.encodeCall(
                landRegistryApp.activateParcel,
                (
                    PARCEL_ID,
                    draft.revision,
                    _anchor("expired.split.activation", draft.versionHash),
                    keccak256("tx.expired.split.activation")
                )
            )
        );
        LandTypes.ParcelRecord memory active = landRegistry.getParcel(PARCEL_ID);
        uint64 leaseExpiresAt = uint64(block.timestamp + 1 days);
        LandTypes.TitleInput memory leaseTitleInput = LandTypes.TitleInput({
            parcelId: PARCEL_ID,
            holder: _personParty(SELLER_PERSON_ID),
            anchor: _anchor("expired.split.title", active.versionHash),
            tenureType: LandTypes.TenureType.Leasehold,
            leaseExpiresAt: leaseExpiresAt
        });
        _executeLandAction(
            PARCEL_ID,
            abi.encodeCall(
                landRegistryApp.registerTitle, (TITLE_ID, leaseTitleInput, keccak256("tx.expired.split.title"))
            )
        );

        LandTypes.TitleRecord memory parentTitle = landRegistry.getTitle(TITLE_ID);
        LandTypes.SubdivisionChild[] memory children = new LandTypes.SubdivisionChild[](2);
        children[0] = LandTypes.SubdivisionChild({
            parcelId: keccak256("expired.child.one"),
            titleId: keccak256("expired.child.title.one"),
            parcel: _parcelInput("expired.child.one", "expired.child.one", active.versionHash),
            titleAnchor: _anchor("expired.child.title.one", parentTitle.versionHash)
        });
        children[1] = LandTypes.SubdivisionChild({
            parcelId: keccak256("expired.child.two"),
            titleId: keccak256("expired.child.title.two"),
            parcel: _parcelInput("expired.child.two", "expired.child.two", active.versionHash),
            titleAnchor: _anchor("expired.child.title.two", parentTitle.versionHash)
        });

        vm.warp(leaseExpiresAt);
        _approveLandAction(
            PARCEL_ID,
            abi.encodeCall(
                landRegistryApp.subdivideParcel,
                (PARCEL_ID, active.revision, children, keccak256("tx.expired.split.subdivide"))
            )
        );
        vm.expectRevert(abi.encodeWithSelector(ILandRegistry.InvalidTitlePayload.selector, TITLE_ID));
        vm.prank(LAND_ADMIN);
        landRegistryApp.subdivideParcel(PARCEL_ID, active.revision, children, keccak256("tx.expired.split.subdivide"));

        assertEq(uint256(landRegistry.getParcel(PARCEL_ID).status), uint256(LandTypes.ParcelStatus.Active));
        assertTrue(landRegistry.getTitle(TITLE_ID).active);
        assertFalse(landRegistry.parcelExists(children[0].parcelId));
        assertFalse(landRegistry.titleExists(children[0].titleId));
        assertFalse(landRegistry.parcelExists(children[1].parcelId));
        assertFalse(landRegistry.titleExists(children[1].titleId));
    }

    function test_RejectsPartiallySpecifiedEncumbranceBeneficiary() public {
        _activateParcelWithTitle(PARCEL_ID, TITLE_ID, "parcel.one", _personParty(SELLER_PERSON_ID));
        LandTypes.TitleRecord memory title = landRegistry.getTitle(TITLE_ID);
        LandTypes.PartyRef memory incompleteBeneficiary =
            LandTypes.PartyRef({namespace: landPartyPolicy.personNamespace(), id: bytes32(0)});
        LandTypes.EncumbranceInput memory input = LandTypes.EncumbranceInput({
            titleId: TITLE_ID,
            typeCode: keccak256("encumbrance.notice"),
            beneficiary: incompleteBeneficiary,
            anchor: _anchor("encumbrance.notice", title.versionHash),
            validUntil: 0
        });

        _approveLandAction(
            PARCEL_ID,
            abi.encodeCall(
                landRegistryApp.registerEncumbrance, (ENCUMBRANCE_ID, input, keccak256("tx.encumbrance.notice"))
            )
        );
        vm.expectRevert(abi.encodeWithSelector(ILandRegistryApp.InvalidParty.selector, incompleteBeneficiary));
        vm.prank(LAND_ADMIN);
        landRegistryApp.registerEncumbrance(ENCUMBRANCE_ID, input, keccak256("tx.encumbrance.notice"));
    }

    function test_AcceptedDisputeAndEncumbranceLockTransferUntilResolved() public {
        _activateParcelWithTitle(PARCEL_ID, TITLE_ID, "parcel.one", _personParty(SELLER_PERSON_ID));

        _fileDispute();
        assertEq(landRegistry.activeDisputeCountOf(PARCEL_ID), 0);

        bytes32 acceptTx = keccak256("tx.dispute.accept");
        _approveDispute(LAND_CLERK, ILandRegistryApp.DisputeAction.Accept, bytes32(0), acceptTx);
        vm.prank(LAND_ADMIN);
        landRegistryApp.acceptDispute(DISPUTE_ID, bytes32(0), acceptTx, LAND_CLERK);
        assertEq(landRegistry.activeDisputeCountOf(PARCEL_ID), 1);
        assertEq(uint256(landRegistry.getParcel(PARCEL_ID).status), uint256(LandTypes.ParcelStatus.Disputed));

        bytes32 rulingHash = keccak256("dispute.resolution");
        bytes32 resolveTx = keccak256("tx.dispute.resolve");
        _approveDispute(LAND_CLERK, ILandRegistryApp.DisputeAction.Dismiss, rulingHash, resolveTx);
        vm.prank(LAND_ADMIN);
        landRegistryApp.resolveDispute(DISPUTE_ID, rulingHash, false, resolveTx, LAND_CLERK);
        assertEq(landRegistry.activeDisputeCountOf(PARCEL_ID), 0);

        LandTypes.TitleRecord memory title = landRegistry.getTitle(TITLE_ID);
        LandTypes.EncumbranceInput memory encumbrance = LandTypes.EncumbranceInput({
            titleId: TITLE_ID,
            typeCode: keccak256("encumbrance.mortgage"),
            beneficiary: _personParty(BUYER_PERSON_ID),
            anchor: _anchor("encumbrance", title.versionHash),
            validUntil: 0
        });
        bytes32 encumbranceTransactionId = keccak256("tx.encumbrance.register");
        _approveLandAction(
            PARCEL_ID,
            abi.encodeCall(landRegistryApp.registerEncumbrance, (ENCUMBRANCE_ID, encumbrance, encumbranceTransactionId))
        );
        vm.expectEmit(true, true, true, true, address(landRegistry));
        emit EncumbranceRegistered(
            ENCUMBRANCE_ID,
            PARCEL_ID,
            TITLE_ID,
            encumbrance.typeCode,
            landPartyPolicy.partyKey(encumbrance.beneficiary),
            encumbranceTransactionId,
            uint64(block.timestamp)
        );
        vm.prank(LAND_ADMIN);
        landRegistryApp.registerEncumbrance(ENCUMBRANCE_ID, encumbrance, encumbranceTransactionId);

        LandTypes.TitleTransferRequest memory request = _transferRequest(TITLE_ID, _personParty(BUYER_PERSON_ID));
        (bytes memory sellerSignature, bytes memory buyerSignature) = _signTransfer(request, SELLER_KEY, BUYER_KEY);
        vm.expectRevert(abi.encodeWithSelector(ILandRegistry.ParcelTransferLocked.selector, PARCEL_ID));
        vm.prank(LAND_ADMIN);
        landRegistryApp.transferTitle(request, seller, sellerSignature, buyer, buyerSignature);
        assertEq(landRegistryApp.titleTransferNonce(TITLE_ID), 0);

        LandTypes.EncumbranceRecord memory stored = landRegistry.getEncumbrance(ENCUMBRANCE_ID);
        _executeLandAction(
            PARCEL_ID,
            abi.encodeCall(
                landRegistryApp.releaseEncumbrance,
                (
                    ENCUMBRANCE_ID,
                    _anchor("encumbrance.release", stored.anchor.contentHash),
                    keccak256("tx.encumbrance.release")
                )
            )
        );

        vm.prank(LAND_ADMIN);
        landRegistryApp.transferTitle(request, seller, sellerSignature, buyer, buyerSignature);
        assertEq(landRegistry.getTitle(TITLE_ID).holder.id, BUYER_PERSON_ID);
    }

    function test_SubdivisionAndMergeAreAtomicBoundedAndPreserveStableHolder() public {
        _approveCompany();
        companyRegistry.setDirector(COMPANY_ID, seller, keccak256("director"), true);
        LandTypes.PartyRef memory companyParty =
            LandTypes.PartyRef({namespace: landPartyPolicy.companyNamespace(), id: COMPANY_ID});
        _activateParcelWithTitle(PARCEL_ID, TITLE_ID, "parent", companyParty);
        assertEq(landRegistry.activeCompanyTitleCount(COMPANY_ID), 1);
        LandTypes.ParcelRecord memory parent = landRegistry.getParcel(PARCEL_ID);
        LandTypes.TitleRecord memory parentTitle = landRegistry.getTitle(TITLE_ID);

        LandTypes.SubdivisionChild[] memory children = new LandTypes.SubdivisionChild[](2);
        children[0] = LandTypes.SubdivisionChild({
            parcelId: keccak256("child.one"),
            titleId: keccak256("child.title.one"),
            parcel: _parcelInput("child.one", "child.one", parent.versionHash),
            titleAnchor: _anchor("child.title.one", parentTitle.versionHash)
        });
        children[1] = LandTypes.SubdivisionChild({
            parcelId: keccak256("child.two"),
            titleId: keccak256("child.title.two"),
            parcel: _parcelInput("child.two", "child.two", parent.versionHash),
            titleAnchor: _anchor("child.title.two", parentTitle.versionHash)
        });

        _executeLandAction(
            PARCEL_ID,
            abi.encodeCall(
                landRegistryApp.subdivideParcel, (PARCEL_ID, parent.revision, children, keccak256("tx.subdivide"))
            )
        );

        assertEq(uint256(landRegistry.getParcel(PARCEL_ID).status), uint256(LandTypes.ParcelStatus.Retired));
        assertFalse(landRegistry.getTitle(TITLE_ID).active);
        assertEq(landRegistry.getTitle(children[0].titleId).holder.id, COMPANY_ID);
        assertEq(landRegistry.getTitle(children[1].titleId).holder.id, COMPANY_ID);
        assertEq(landRegistry.activeCompanyTitleCount(COMPANY_ID), 2);

        bytes32[] memory sourceIds = new bytes32[](2);
        sourceIds[0] = children[0].parcelId;
        sourceIds[1] = children[1].parcelId;
        uint64[] memory revisions = new uint64[](2);
        bytes32[] memory parcelVersions = new bytes32[](2);
        bytes32[] memory titleVersions = new bytes32[](2);
        for (uint256 index = 0; index < 2; ++index) {
            LandTypes.ParcelRecord memory childParcel = landRegistry.getParcel(sourceIds[index]);
            LandTypes.TitleRecord memory childTitle =
                landRegistry.getTitle(landRegistry.activeTitleOfParcel(sourceIds[index]));
            revisions[index] = childParcel.revision;
            parcelVersions[index] = childParcel.versionHash;
            titleVersions[index] = childTitle.versionHash;
        }

        bytes32 mergedParcelId = keccak256("parcel.merged");
        bytes32 mergedTitleId = keccak256("title.merged");
        LandTypes.MergeResult memory result = LandTypes.MergeResult({
            parcelId: mergedParcelId,
            titleId: mergedTitleId,
            parcel: _parcelInput("parcel.merged", "parcel.merged", keccak256(abi.encode(parcelVersions))),
            titleAnchor: _anchor("title.merged", keccak256(abi.encode(titleVersions)))
        });

        _approveRecords(
            landRegistryApp,
            LAND_CLERK,
            sourceIds,
            abi.encodeCall(landRegistryApp.mergeParcels, (sourceIds, revisions, result, keccak256("tx.merge")))
        );
        vm.prank(LAND_ADMIN);
        landRegistryApp.mergeParcels(sourceIds, revisions, result, keccak256("tx.merge"));

        assertEq(uint256(landRegistry.getParcel(mergedParcelId).status), uint256(LandTypes.ParcelStatus.Active));
        assertEq(landRegistry.getTitle(mergedTitleId).holder.id, COMPANY_ID);
        assertEq(uint256(landRegistry.getParcel(sourceIds[0]).status), uint256(LandTypes.ParcelStatus.Retired));
        assertEq(uint256(landRegistry.getParcel(sourceIds[1]).status), uint256(LandTypes.ParcelStatus.Retired));
        assertEq(landRegistry.activeCompanyTitleCount(COMPANY_ID), 1);
    }

    function test_BoundaryAdjustmentUpdatesBothParcelsOrNeither() public {
        _activateParcelWithTitle(PARCEL_ID, TITLE_ID, "parcel.one", _personParty(SELLER_PERSON_ID));
        _activateParcelWithTitle(PARCEL_TWO_ID, TITLE_TWO_ID, "parcel.two", _personParty(BUYER_PERSON_ID));

        LandTypes.ParcelRecord memory firstBefore = landRegistry.getParcel(PARCEL_ID);
        LandTypes.ParcelRecord memory secondBefore = landRegistry.getParcel(PARCEL_TWO_ID);
        LandTypes.ParcelRevisionInput memory first = LandTypes.ParcelRevisionInput({
            parcelId: PARCEL_ID,
            expectedRevision: firstBefore.revision,
            parcel: _parcelInput("parcel.one", "boundary.one", firstBefore.versionHash)
        });
        LandTypes.ParcelRevisionInput memory second = LandTypes.ParcelRevisionInput({
            parcelId: PARCEL_TWO_ID,
            expectedRevision: secondBefore.revision,
            parcel: _parcelInput("parcel.two", "boundary.two", secondBefore.versionHash)
        });

        bytes32[] memory boundaryIds = new bytes32[](2);
        boundaryIds[0] = first.parcelId;
        boundaryIds[1] = second.parcelId;
        second.expectedRevision += 1;
        _approveRecords(
            landRegistryApp,
            LAND_CLERK,
            boundaryIds,
            abi.encodeCall(landRegistryApp.adjustBoundary, (first, second, keccak256("tx.boundary.invalid")))
        );
        vm.expectRevert(
            abi.encodeWithSelector(
                ILandRegistry.StaleParcelRevision.selector,
                PARCEL_TWO_ID,
                second.expectedRevision,
                secondBefore.revision
            )
        );
        vm.prank(LAND_ADMIN);
        landRegistryApp.adjustBoundary(first, second, keccak256("tx.boundary.invalid"));
        assertEq(landRegistry.getParcel(PARCEL_ID).revision, firstBefore.revision);

        second.expectedRevision = secondBefore.revision;
        _approveRecords(
            landRegistryApp,
            LAND_CLERK,
            boundaryIds,
            abi.encodeCall(landRegistryApp.adjustBoundary, (first, second, keccak256("tx.boundary")))
        );
        vm.prank(LAND_ADMIN);
        landRegistryApp.adjustBoundary(first, second, keccak256("tx.boundary"));
        assertEq(landRegistry.getParcel(PARCEL_ID).revision, firstBefore.revision + 1);
        assertEq(landRegistry.getParcel(PARCEL_TWO_ID).revision, secondBefore.revision + 1);
    }

    function _executeLandAction(bytes32 parcelId, bytes memory action) private {
        _executeRecord(landRegistryApp, LAND_CLERK, LAND_ADMIN, parcelId, action);
    }

    function _approveLandAction(bytes32 parcelId, bytes memory action) private {
        _approveRecord(landRegistryApp, LAND_CLERK, parcelId, action);
    }

    function _approveCompany() private {
        companyRegistry.submitCompany(
            COMPANY_ID,
            seller,
            CompanyTypes.CompanyInput({
                registrationNumberHash: bytes32(0),
                nameHash: keccak256("company.name"),
                jurisdictionHash: keccak256("company.jurisdiction"),
                registeredOfficeHash: keccak256("company.office"),
                metadataHash: keccak256("company.metadata"),
                articlesHash: keccak256("company.articles"),
                uboHash: keccak256("company.ubo"),
                registeredCapital: 1_000_000
            })
        );
        companyRegistry.approveCompany(COMPANY_ID, keccak256("LLC-LAND"));
    }

    function _strictDirectorCompanyTitle() private returns (StrictERC1271DirectorWalletMock directorSafe) {
        directorSafe = new StrictERC1271DirectorWalletMock();
        CompanyTypes.CompanyInput memory input = CompanyTypes.CompanyInput({
            registrationNumberHash: bytes32(0),
            nameHash: keccak256("strict.company.name"),
            jurisdictionHash: keccak256("strict.company.jurisdiction"),
            registeredOfficeHash: keccak256("strict.company.office"),
            metadataHash: keccak256("strict.company.metadata"),
            articlesHash: keccak256("strict.company.articles"),
            uboHash: keccak256("strict.company.ubo"),
            registeredCapital: 1_000_000
        });
        companyRegistry.submitCompany(COMPANY_ID, vm.addr(COMPANY_DIRECTOR_KEY), input);
        companyRegistry.approveCompany(COMPANY_ID, keccak256("LLC-STRICT"));
        companyRegistry.setDirector(COMPANY_ID, address(directorSafe), keccak256("strict.director"), true);
        _activateParcelWithTitle(
            PARCEL_ID,
            TITLE_ID,
            "parcel.strict",
            LandTypes.PartyRef({namespace: landPartyPolicy.companyNamespace(), id: COMPANY_ID})
        );
    }

    function _activateParcelWithTitle(
        bytes32 parcelId,
        bytes32 titleId,
        string memory salt,
        LandTypes.PartyRef memory holder
    ) private {
        vm.prank(LAND_CLERK);
        landRegistryApp.submitParcelDraft(
            parcelId,
            _parcelInput(salt, salt, keccak256(abi.encodePacked(salt, ".genesis"))),
            keccak256(abi.encodePacked(salt, ".draft.tx"))
        );
        LandTypes.ParcelRecord memory draft = landRegistry.getParcel(parcelId);

        _executeLandAction(
            parcelId,
            abi.encodeCall(
                landRegistryApp.activateParcel,
                (
                    parcelId,
                    draft.revision,
                    _anchor(string.concat(salt, ".activation"), draft.versionHash),
                    keccak256(abi.encodePacked(salt, ".activation.tx"))
                )
            )
        );
        LandTypes.ParcelRecord memory active = landRegistry.getParcel(parcelId);

        _executeLandAction(
            parcelId,
            abi.encodeCall(
                landRegistryApp.registerTitle,
                (
                    titleId,
                    _titleInput(parcelId, holder, active.versionHash, string.concat(salt, ".title")),
                    keccak256(abi.encodePacked(salt, ".title.tx"))
                )
            )
        );
    }

    function _transferRequest(bytes32 titleId, LandTypes.PartyRef memory newHolder)
        private
        view
        returns (LandTypes.TitleTransferRequest memory request)
    {
        LandTypes.TitleRecord memory title = landRegistry.getTitle(titleId);
        request = LandTypes.TitleTransferRequest({
            titleId: titleId,
            expectedVersionHash: title.versionHash,
            expectedParcelVersionHash: landRegistry.getParcel(title.parcelId).versionHash,
            newHolder: newHolder,
            anchor: _anchor("title.transfer", title.versionHash),
            transactionId: keccak256(abi.encodePacked("tx.transfer", titleId, newHolder.namespace, newHolder.id)),
            nonce: landRegistryApp.titleTransferNonce(titleId),
            deadline: uint64(block.timestamp + 1 days)
        });
    }

    function _signTransfer(LandTypes.TitleTransferRequest memory request, uint256 sellerKey, uint256 buyerKey)
        private
        view
        returns (bytes memory sellerSignature, bytes memory buyerSignature)
    {
        bytes32 digest = landRegistryApp.hashTitleTransferAuthorization(request);
        return (_signature(sellerKey, digest), _signature(buyerKey, digest));
    }

    function _signature(uint256 privateKey, bytes32 digest) private pure returns (bytes memory signature) {
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(privateKey, digest);
        return abi.encodePacked(r, s, v);
    }

    function test_DisputeAcceptanceAndResolutionRequireIndependentExactApprovals() public {
        _openTitledDispute();
        bytes32 acceptTx = keccak256("accept");
        bytes32 actionHash =
            landRegistryApp.hashDisputeAction(ILandRegistryApp.DisputeAction.Accept, DISPUTE_ID, bytes32(0), acceptTx);
        bytes32 stateHash = landRegistryApp.disputeStateHash(DISPUTE_ID);

        vm.startPrank(LAND_ADMIN);
        vm.expectRevert(abi.encodeWithSelector(ILandRegistryApp.InvalidLandDisputeOfficer.selector, LAND_ADMIN));
        landRegistryApp.approveDisputeAction(DISPUTE_ID, actionHash, stateHash, uint64(block.timestamp + 1 days));
        vm.expectPartialRevert(ILandRegistryApp.MissingDisputeApproval.selector);
        landRegistryApp.acceptDispute(DISPUTE_ID, 0, acceptTx, LAND_CLERK);
        vm.stopPrank();
        assertEq(landRegistry.activeDisputeCountOf(PARCEL_ID), 0);

        _approveDispute(LAND_CLERK, ILandRegistryApp.DisputeAction.Accept, 0, acceptTx);
        vm.prank(LAND_CLERK);
        vm.expectPartialRevert(ILandRegistryApp.UnauthorizedLandRegistryOfficeAction.selector);
        landRegistryApp.acceptDispute(DISPUTE_ID, 0, acceptTx, LAND_CLERK);
        vm.startPrank(LAND_ADMIN);
        vm.expectPartialRevert(ILandRegistryApp.MissingDisputeApproval.selector);
        landRegistryApp.acceptDispute(DISPUTE_ID, keccak256("different evidence"), acceptTx, LAND_CLERK);
        vm.expectPartialRevert(ILandRegistryApp.MissingDisputeApproval.selector);
        landRegistryApp.acceptDispute(DISPUTE_ID, 0, keccak256("different transaction"), LAND_CLERK);
        landRegistryApp.acceptDispute(DISPUTE_ID, 0, acceptTx, LAND_CLERK);
        vm.expectPartialRevert(ILandRegistryApp.MissingDisputeApproval.selector);
        landRegistryApp.acceptDispute(DISPUTE_ID, 0, acceptTx, LAND_CLERK);
        vm.stopPrank();
        assertEq(landRegistryApp.getDisputeApproval(DISPUTE_ID, LAND_CLERK).expiresAt, 0);

        bytes32 ruling = keccak256("reason");
        bytes32 resolveTx = keccak256("resolution");
        vm.prank(LAND_ADMIN);
        vm.expectPartialRevert(ILandRegistryApp.MissingDisputeApproval.selector);
        landRegistryApp.resolveDispute(DISPUTE_ID, ruling, false, resolveTx, LAND_CLERK);
        _approveDispute(LAND_CLERK, ILandRegistryApp.DisputeAction.Uphold, ruling, resolveTx);
        vm.startPrank(LAND_ADMIN);
        vm.expectPartialRevert(ILandRegistryApp.MissingDisputeApproval.selector);
        landRegistryApp.resolveDispute(DISPUTE_ID, ruling, false, resolveTx, LAND_CLERK);
        landRegistryApp.resolveDispute(DISPUTE_ID, ruling, true, resolveTx, LAND_CLERK);
        vm.stopPrank();
        assertEq(uint8(landRegistry.getDispute(DISPUTE_ID).status), uint8(LandTypes.DisputeStatus.Resolved));
        assertEq(landRegistry.getTitle(TITLE_ID).holder.id, SELLER_PERSON_ID);
    }

    function test_DisputeApprovalExpiresAndEachClerkCanOnlyWithdrawTheirOwn() public {
        _openTitledDispute();
        _registerPerson(keccak256("person.other.clerk"), OTHER_CLERK);
        officeRegistry.setClerkStatus(LAND_OFFICE_ID, OTHER_CLERK, true);
        bytes32 transactionId = keccak256("accept");
        bytes32 actionHash = _approveDispute(LAND_CLERK, ILandRegistryApp.DisputeAction.Accept, 0, transactionId);
        _approveDispute(OTHER_CLERK, ILandRegistryApp.DisputeAction.Accept, 0, transactionId);
        vm.prank(OTHER_CLERK);
        landRegistryApp.withdrawDisputeApproval(DISPUTE_ID, actionHash);
        assertEq(landRegistryApp.getDisputeApproval(DISPUTE_ID, OTHER_CLERK).expiresAt, 0);
        assertEq(landRegistryApp.getDisputeApproval(DISPUTE_ID, LAND_CLERK).actionHash, actionHash);

        vm.warp(landRegistryApp.getDisputeApproval(DISPUTE_ID, LAND_CLERK).expiresAt);
        vm.prank(LAND_ADMIN);
        vm.expectPartialRevert(ILandRegistryApp.ExpiredDisputeApproval.selector);
        landRegistryApp.acceptDispute(DISPUTE_ID, 0, transactionId, LAND_CLERK);
        bytes32 stateHash = landRegistryApp.disputeStateHash(DISPUTE_ID);
        vm.prank(OTHER_CLERK);
        vm.expectPartialRevert(ILandRegistryApp.InvalidDisputeApprovalExpiry.selector);
        landRegistryApp.approveDisputeAction(DISPUTE_ID, actionHash, stateHash, uint64(block.timestamp + 14 days + 1));
        _approveDispute(OTHER_CLERK, ILandRegistryApp.DisputeAction.Accept, 0, transactionId);
        vm.prank(LAND_ADMIN);
        landRegistryApp.acceptDispute(DISPUTE_ID, 0, transactionId, OTHER_CLERK);
        assertEq(landRegistry.activeDisputeCountOf(PARCEL_ID), 1);
    }

    function test_DisputeApprovalCannotReviveAfterClerkRevocationOrWalletRotation() public {
        _openTitledDispute();
        bytes32 transactionId = keccak256("accept");
        bytes32 actionHash = _approveDispute(LAND_CLERK, ILandRegistryApp.DisputeAction.Accept, 0, transactionId);
        officeRegistry.setClerkStatus(LAND_OFFICE_ID, LAND_CLERK, false);
        vm.prank(LAND_ADMIN);
        vm.expectPartialRevert(ILandRegistryApp.StaleDisputeClerkAuthorization.selector);
        landRegistryApp.acceptDispute(DISPUTE_ID, 0, transactionId, LAND_CLERK);
        officeRegistry.setClerkStatus(LAND_OFFICE_ID, LAND_CLERK, true);
        vm.prank(LAND_ADMIN);
        vm.expectPartialRevert(ILandRegistryApp.StaleDisputeClerkAuthorization.selector);
        landRegistryApp.acceptDispute(DISPUTE_ID, 0, transactionId, LAND_CLERK);

        _approveDispute(LAND_CLERK, ILandRegistryApp.DisputeAction.Accept, 0, transactionId);
        identityRegistry.setWalletLink(LAND_CLERK_PERSON_ID, LAND_CLERK, IdentityTypes.WalletLinkStatus.Revoked);
        identityRegistry.setWalletLink(LAND_CLERK_PERSON_ID, LAND_CLERK, IdentityTypes.WalletLinkStatus.Active);
        vm.prank(LAND_ADMIN);
        vm.expectPartialRevert(ILandRegistryApp.StaleDisputeClerkAuthorization.selector);
        landRegistryApp.acceptDispute(DISPUTE_ID, 0, transactionId, LAND_CLERK);
        officeRegistry.setClerkStatus(LAND_OFFICE_ID, OTHER_CLERK, true);
        bytes32 stateHash = landRegistryApp.disputeStateHash(DISPUTE_ID);
        vm.prank(OTHER_CLERK);
        vm.expectRevert(abi.encodeWithSelector(ILandRegistryApp.InvalidLandDisputeOfficer.selector, OTHER_CLERK));
        landRegistryApp.approveDisputeAction(DISPUTE_ID, actionHash, stateHash, uint64(block.timestamp + 1 days));
        _registerPerson(keccak256("person.other.clerk"), OTHER_CLERK);
        _approveDispute(OTHER_CLERK, ILandRegistryApp.DisputeAction.Accept, 0, transactionId);
        vm.prank(LAND_ADMIN);
        landRegistryApp.acceptDispute(DISPUTE_ID, 0, transactionId, OTHER_CLERK);
        assertEq(landRegistry.activeDisputeCountOf(PARCEL_ID), 1);
    }

    function test_DisputeApprovalMustMatchTheCurrentTitleAndDisputeState() public {
        _openTitledDispute();
        bytes32 transactionId = keccak256("accept");
        bytes32 oldStateHash = landRegistryApp.disputeStateHash(DISPUTE_ID);
        bytes32 actionHash = _approveDispute(LAND_CLERK, ILandRegistryApp.DisputeAction.Accept, 0, transactionId);
        LandTypes.TitleTransferRequest memory request = _transferRequest(TITLE_ID, _personParty(BUYER_PERSON_ID));
        (bytes memory sellerSignature, bytes memory buyerSignature) = _signTransfer(request, SELLER_KEY, BUYER_KEY);
        vm.prank(LAND_ADMIN);
        landRegistryApp.transferTitle(request, seller, sellerSignature, buyer, buyerSignature);
        vm.prank(LAND_ADMIN);
        vm.expectPartialRevert(ILandRegistryApp.StaleDisputeApprovalState.selector);
        landRegistryApp.acceptDispute(DISPUTE_ID, 0, transactionId, LAND_CLERK);
        vm.prank(LAND_CLERK);
        vm.expectPartialRevert(ILandRegistryApp.StaleDisputeApprovalState.selector);
        landRegistryApp.approveDisputeAction(DISPUTE_ID, actionHash, oldStateHash, uint64(block.timestamp + 1 days));

        _registerPerson(keccak256("person.other.clerk"), OTHER_CLERK);
        officeRegistry.setClerkStatus(LAND_OFFICE_ID, OTHER_CLERK, true);
        bytes32 reason = keccak256("ruling");
        bytes32 resolveTx = keccak256("resolution");
        _approveDispute(OTHER_CLERK, ILandRegistryApp.DisputeAction.Dismiss, reason, resolveTx);
        _approveDispute(LAND_CLERK, ILandRegistryApp.DisputeAction.Accept, 0, transactionId);
        vm.startPrank(LAND_ADMIN);
        landRegistryApp.acceptDispute(DISPUTE_ID, 0, transactionId, LAND_CLERK);
        vm.expectPartialRevert(ILandRegistryApp.StaleDisputeApprovalState.selector);
        landRegistryApp.resolveDispute(DISPUTE_ID, reason, false, resolveTx, OTHER_CLERK);
        vm.stopPrank();
        _approveDispute(OTHER_CLERK, ILandRegistryApp.DisputeAction.Dismiss, reason, resolveTx);
        vm.prank(LAND_ADMIN);
        landRegistryApp.resolveDispute(DISPUTE_ID, reason, false, resolveTx, OTHER_CLERK);
        assertEq(landRegistry.activeDisputeCountOf(PARCEL_ID), 0);
    }

    function test_AuthorityCutoversPauseOrdinaryLandWritesAndStaleSigners() public {
        LandTypes.PartyRef memory person = _personParty(SELLER_PERSON_ID);
        LandTypes.PartyRef memory office = LandTypes.PartyRef(landPartyPolicy.officeNamespace(), LAND_OFFICE_ID);
        assertTrue(landPartyPolicy.isAuthorizedSigner(office, LAND_ADMIN));
        assertTrue(landPartyPolicy.isAuthorizedSigner(person, seller));

        kernel.governanceUpdateModule(KernelModuleIds.IDENTITY_REGISTRY, address(new IdentityRegistry(address(kernel))));
        vm.expectPartialRevert(ILandPartyPolicy.InvalidIdentityRegistry.selector);
        landPartyPolicy.canAcquireLand(person);
        vm.expectPartialRevert(ILandPartyPolicy.InvalidIdentityRegistry.selector);
        landPartyPolicy.isAuthorizedSigner(person, seller);

        kernel.governanceUpdateModule(KernelModuleIds.OFFICE_REGISTRY, address(new OfficeRegistry(address(kernel))));
        vm.expectPartialRevert(ILandPartyPolicy.InvalidOfficeRegistry.selector);
        landPartyPolicy.isAuthorizedSigner(office, LAND_ADMIN);
        LandTypes.ParcelInput memory draft = _parcelInput("parcel", "draft", keccak256("survey"));
        vm.prank(LAND_ADMIN);
        vm.expectPartialRevert(ILandRegistryApp.InvalidOfficeRegistry.selector);
        landRegistryApp.submitParcelDraft(PARCEL_ID, draft, keccak256("draft"));

        kernel.governanceUpdateModule(KernelModuleIds.OFFICE_REGISTRY, address(officeRegistry));
        kernel.governanceUpdateModule(KernelModuleIds.IDENTITY_REGISTRY, address(identityRegistry));
        assertTrue(landPartyPolicy.isAuthorizedSigner(person, seller));
        assertTrue(landPartyPolicy.isAuthorizedSigner(office, LAND_ADMIN));
        vm.prank(LAND_ADMIN);
        landRegistryApp.submitParcelDraft(PARCEL_ID, draft, keccak256("draft"));
    }

    function test_EncumberedParcelAllowsRecordCorrectionsAndLocksTheFootprint() public {
        _activateParcelWithTitle(PARCEL_ID, TITLE_ID, "parcel.one", _personParty(SELLER_PERSON_ID));
        LandTypes.EncumbranceInput memory lien = LandTypes.EncumbranceInput({
            titleId: TITLE_ID,
            typeCode: keccak256("mortgage"),
            beneficiary: _personParty(BUYER_PERSON_ID),
            anchor: _anchor("mortgage", landRegistry.getTitle(TITLE_ID).versionHash),
            validUntil: 0
        });
        _executeLandAction(
            PARCEL_ID,
            abi.encodeCall(landRegistryApp.registerEncumbrance, (ENCUMBRANCE_ID, lien, keccak256("register")))
        );
        LandTypes.ParcelRecord memory record = landRegistry.getParcel(PARCEL_ID);
        LandTypes.ParcelInput memory revised = _parcelInput("parcel.one", "correction", record.versionHash);
        revised.spatialDataHash = record.spatialDataHash;
        _executeLandAction(
            PARCEL_ID,
            abi.encodeCall(landRegistryApp.reviseParcel, (PARCEL_ID, record.revision, revised, keccak256("metadata")))
        );
        record = landRegistry.getParcel(PARCEL_ID);
        revised.anchor.lineageHash = record.versionHash;
        revised.areaSquareMeters++;
        _approveLandAction(
            PARCEL_ID,
            abi.encodeCall(landRegistryApp.reviseParcel, (PARCEL_ID, record.revision, revised, keccak256("area")))
        );
        vm.expectPartialRevert(ILandRegistry.ParcelTransferLocked.selector);
        vm.prank(LAND_ADMIN);
        landRegistryApp.reviseParcel(PARCEL_ID, record.revision, revised, keccak256("area"));
        revised.areaSquareMeters = record.areaSquareMeters;
        revised.coordinateReferenceSystemHash = keccak256("other CRS");
        _approveLandAction(
            PARCEL_ID,
            abi.encodeCall(landRegistryApp.reviseParcel, (PARCEL_ID, record.revision, revised, keccak256("CRS")))
        );
        vm.expectPartialRevert(ILandRegistry.ParcelTransferLocked.selector);
        vm.prank(LAND_ADMIN);
        landRegistryApp.reviseParcel(PARCEL_ID, record.revision, revised, keccak256("CRS"));
        revised.coordinateReferenceSystemHash = record.coordinateReferenceSystemHash;
        revised.spatialType = LandTypes.SpatialType.PointRadius;
        _approveLandAction(
            PARCEL_ID,
            abi.encodeCall(landRegistryApp.reviseParcel, (PARCEL_ID, record.revision, revised, keccak256("type")))
        );
        vm.expectPartialRevert(ILandRegistry.ParcelTransferLocked.selector);
        vm.prank(LAND_ADMIN);
        landRegistryApp.reviseParcel(PARCEL_ID, record.revision, revised, keccak256("type"));
        revised.spatialType = record.spatialType;
        revised.spatialDataHash = keccak256("new footprint");
        _approveLandAction(
            PARCEL_ID,
            abi.encodeCall(landRegistryApp.reviseParcel, (PARCEL_ID, record.revision, revised, keccak256("geometry")))
        );
        vm.expectPartialRevert(ILandRegistry.ParcelTransferLocked.selector);
        vm.prank(LAND_ADMIN);
        landRegistryApp.reviseParcel(PARCEL_ID, record.revision, revised, keccak256("geometry"));
        _executeLandAction(
            PARCEL_ID,
            abi.encodeCall(
                landRegistryApp.releaseEncumbrance,
                (ENCUMBRANCE_ID, _anchor("release", lien.anchor.contentHash), keccak256("release"))
            )
        );
        _executeLandAction(
            PARCEL_ID,
            abi.encodeCall(landRegistryApp.reviseParcel, (PARCEL_ID, record.revision, revised, keccak256("geometry")))
        );
        assertEq(landRegistry.getParcel(PARCEL_ID).spatialDataHash, revised.spatialDataHash);
    }

    function test_OfficePointerCutoverAndSameTimestampRollbackInvalidateDisputeApproval() public {
        _openTitledDispute();
        bytes32 transactionId = keccak256("accept");
        bytes32 actionHash = _approveDispute(LAND_CLERK, ILandRegistryApp.DisputeAction.Accept, 0, transactionId);
        OfficeRegistry successor = new OfficeRegistry(address(kernel));
        kernel.governanceUpdateModule(KernelModuleIds.OFFICE_REGISTRY, address(successor));
        vm.prank(LAND_ADMIN);
        vm.expectPartialRevert(ILandRegistryApp.InvalidOfficeRegistry.selector);
        landRegistryApp.acceptDispute(DISPUTE_ID, 0, transactionId, LAND_CLERK);

        kernel.governanceUpdateModule(KernelModuleIds.OFFICE_REGISTRY, address(officeRegistry));
        vm.prank(LAND_ADMIN);
        vm.expectPartialRevert(ILandRegistryApp.StaleDisputeClerkAuthorization.selector);
        landRegistryApp.acceptDispute(DISPUTE_ID, 0, transactionId, LAND_CLERK);
        bytes32 stateHash = landRegistryApp.disputeStateHash(DISPUTE_ID);
        vm.prank(LAND_CLERK);
        vm.expectPartialRevert(ILandRegistryApp.InactiveLandDisputeAuthority.selector);
        landRegistryApp.approveDisputeAction(DISPUTE_ID, actionHash, stateHash, uint64(block.timestamp + 1 days));

        skip(1);
        _approveDispute(LAND_CLERK, ILandRegistryApp.DisputeAction.Accept, 0, transactionId);
        vm.prank(LAND_ADMIN);
        landRegistryApp.acceptDispute(DISPUTE_ID, 0, transactionId, LAND_CLERK);
        assertEq(landRegistry.activeDisputeCountOf(PARCEL_ID), 1);
    }

    function test_DisputeStateHashMatchesThePublicRecordVersions() public {
        _openTitledDispute();
        _assertDisputeHash();
        bytes32 transactionId = keccak256("accept");
        _approveDispute(LAND_CLERK, ILandRegistryApp.DisputeAction.Accept, 0, transactionId);
        vm.prank(LAND_ADMIN);
        landRegistryApp.acceptDispute(DISPUTE_ID, 0, transactionId, LAND_CLERK);
        _assertDisputeHash();
    }

    function _assertDisputeHash() private view {
        bytes32 titleId = landRegistry.activeTitleOfParcel(PARCEL_ID);
        bytes32 expected = keccak256(
            abi.encode(
                landRegistry.getDispute(DISPUTE_ID),
                landRegistry.getParcel(PARCEL_ID).versionHash,
                landRegistry.getTitle(titleId).versionHash,
                landRegistry.activeDisputeCountOf(PARCEL_ID)
            )
        );
        assertEq(landRegistryApp.disputeStateHash(DISPUTE_ID), expected);
        assertEq(landRegistry.disputeStateHash(DISPUTE_ID), expected);
    }

    function _openTitledDispute() private {
        _activateParcelWithTitle(PARCEL_ID, TITLE_ID, "parcel.one", _personParty(SELLER_PERSON_ID));
        _fileDispute();
    }

    function _fileDispute() private {
        LandTypes.PartyRef memory claimant = _personParty(BUYER_PERSON_ID);
        vm.prank(buyer);
        landRegistryApp.fileDispute(
            DISPUTE_ID, PARCEL_ID, claimant, keccak256("dispute.evidence"), keccak256("tx.dispute.file")
        );
    }

    function _approveDispute(
        address clerk,
        ILandRegistryApp.DisputeAction action,
        bytes32 recordHash,
        bytes32 transactionId
    ) private returns (bytes32 actionHash) {
        actionHash = landRegistryApp.hashDisputeAction(action, DISPUTE_ID, recordHash, transactionId);
        bytes32 stateHash = landRegistryApp.disputeStateHash(DISPUTE_ID);
        vm.prank(clerk);
        landRegistryApp.approveDisputeAction(DISPUTE_ID, actionHash, stateHash, uint64(block.timestamp + 1 days));
    }

    function _registerPerson(bytes32 personId, address wallet) private {
        identityRegistry.setIdentityRecord(
            personId,
            IdentityTypes.IdentityRecordInput({
                metadataHash: keccak256(abi.encodePacked("identity", personId)),
                metadataURI: "ipfs://identity",
                verificationStatus: IdentityTypes.VerificationStatus.Verified,
                citizenshipStatus: IdentityTypes.CitizenshipStatus.None,
                ageClass: IdentityTypes.AgeClass.Adult,
                correctionFlag: false,
                finalSuspension: false
            })
        );
        identityRegistry.setWalletLink(personId, wallet, IdentityTypes.WalletLinkStatus.Active);
    }

    function _personParty(bytes32 personId) private view returns (LandTypes.PartyRef memory party) {
        return LandTypes.PartyRef({namespace: landPartyPolicy.personNamespace(), id: personId});
    }

    function _parcelInput(string memory parcelSalt, string memory versionSalt, bytes32 lineageHash)
        private
        pure
        returns (LandTypes.ParcelInput memory input)
    {
        input = LandTypes.ParcelInput({
            parcelNumberHash: keccak256(abi.encodePacked(parcelSalt, ".number")),
            districtHash: keccak256(abi.encodePacked(parcelSalt, ".district")),
            anchor: _anchor(versionSalt, lineageHash),
            spatialDataHash: keccak256(abi.encodePacked(versionSalt, ".spatial")),
            coordinateReferenceSystemHash: keccak256("EPSG:4258"),
            spatialType: LandTypes.SpatialType.Polygon,
            areaSquareMeters: 10_000
        });
    }

    function _titleInput(bytes32 parcelId, LandTypes.PartyRef memory holder, bytes32 lineageHash, string memory salt)
        private
        pure
        returns (LandTypes.TitleInput memory input)
    {
        input = LandTypes.TitleInput({
            parcelId: parcelId,
            holder: holder,
            anchor: _anchor(salt, lineageHash),
            tenureType: LandTypes.TenureType.Freehold,
            leaseExpiresAt: 0
        });
    }

    function _anchor(string memory salt, bytes32 lineageHash)
        private
        pure
        returns (LandTypes.RecordAnchor memory anchor)
    {
        anchor = LandTypes.RecordAnchor({
            schemaId: keccak256("liberland.cadastre.v1"),
            contentHash: keccak256(abi.encodePacked(salt, ".content")),
            sourceDocumentHash: keccak256(abi.encodePacked(salt, ".document")),
            lineageHash: lineageHash,
            schemaVersion: 1
        });
    }
}
