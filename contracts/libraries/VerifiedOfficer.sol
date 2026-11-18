// SPDX-License-Identifier: MIT
pragma solidity 0.8.38;

import {IIdentityRegistry} from "../interfaces/IIdentityRegistry.sol";
import {IdentityTypes} from "../types/IdentityTypes.sol";

/// @title VerifiedOfficer
/// @notice Resolves the verified person currently using an officer wallet.
library VerifiedOfficer {
    function personId(IIdentityRegistry registry, address officer) internal view returns (bytes32) {
        IdentityTypes.WalletLink memory link = registry.getWalletLink(officer);
        if (link.personId == bytes32(0) || link.status != IdentityTypes.WalletLinkStatus.Active) return bytes32(0);
        (IdentityTypes.VerificationStatus status,,,) = registry.getCitizenshipSummary(link.personId);
        return status == IdentityTypes.VerificationStatus.Verified ? link.personId : bytes32(0);
    }
}
