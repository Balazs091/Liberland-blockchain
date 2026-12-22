// SPDX-License-Identifier: MIT
pragma solidity 0.9.0;

import {Test} from "forge-std/Test.sol";
import {IRegistryApproval} from "../../contracts/interfaces/IRegistryApproval.sol";
import {IdentityRegistry} from "../../contracts/registries/IdentityRegistry.sol";
import {IdentityTypes} from "../../contracts/types/IdentityTypes.sol";

abstract contract RegistryApprovalFixture is Test {
    function _recordIds(bytes32 recordId) internal pure returns (bytes32[] memory ids) {
        ids = new bytes32[](1);
        ids[0] = recordId;
    }

    function _executeRecord(IRegistryApproval app, address clerk, address admin, bytes32 recordId, bytes memory action)
        internal
    {
        _approveRecord(app, clerk, recordId, action);
        vm.prank(admin);
        (bool success, bytes memory reason) = address(app).call(action);
        if (!success) {
            emit log_bytes(reason);
            fail("approved registry action reverted");
        }
    }

    function _approveRecord(IRegistryApproval app, address clerk, bytes32 recordId, bytes memory action) internal {
        _approveRecords(app, clerk, _recordIds(recordId), action);
    }

    function _approveRecords(IRegistryApproval app, address clerk, bytes32[] memory ids, bytes memory action) internal {
        bytes32 state = app.registryStateHash(ids);
        vm.prank(clerk);
        app.approveRegistryAction(keccak256(action), ids, state, uint64(block.timestamp + 1 days));
    }

    function _registerOfficer(IdentityRegistry identity, address wallet) internal {
        bytes32 personId = keccak256(abi.encode(wallet));
        identity.setIdentityRecord(
            personId,
            IdentityTypes.IdentityRecordInput({
                metadataHash: personId,
                metadataURI: "ipfs://officer",
                verificationStatus: IdentityTypes.VerificationStatus.Verified,
                citizenshipStatus: IdentityTypes.CitizenshipStatus.None,
                ageClass: IdentityTypes.AgeClass.Adult,
                correctionFlag: false,
                finalSuspension: false
            })
        );
        identity.setWalletLink(personId, wallet, IdentityTypes.WalletLinkStatus.Active);
    }
}
