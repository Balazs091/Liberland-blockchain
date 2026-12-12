// SPDX-License-Identifier: MIT
pragma solidity 0.9.0;

/// @title MembershipTypes
/// @notice Tracks individual restrictions separately from full membership removal.
library MembershipTypes {
    /// @dev Each enum value is a bit position in the rights mask. Policies decide which actions it restricts.
    ///      No restriction grants authority over funds or property.
    enum Right {
        Political,
        Community,
        Appointive,
        Representation,
        AppointmentEligibility
    }

    /// @dev An unstayed order may already have expired.
    enum OrderStatus {
        Unset,
        Unstayed,
        Stayed,
        Revoked
    }

    uint16 internal constant SUPPORTED_RIGHTS_MASK = (1 << 5) - 1;

    struct OrderInput {
        bytes32 personId;
        bytes32 orderId;
        uint16 restrictedMask;
        uint64 effectiveAt;
        uint64 expiresAt;
        bool indefinite;
    }

    struct RestrictionOrder {
        bytes32 sourceReceiptId;
        uint256 revision;
        uint16 restrictedMask;
        uint64 effectiveAt;
        uint64 expiresAt;
        bool indefinite;
        OrderStatus status;
    }

    /// @dev A zero restrictedUntil means no current finite restriction for that right. Check indefiniteMask
    ///      separately. Absence of restrictions alone does not establish eligibility.
    struct RightsSummary {
        uint16 restrictedMask;
        uint16 indefiniteMask;
        uint64[5] restrictedUntil;
        uint256 personRevision;
    }
}
