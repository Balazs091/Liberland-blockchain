// SPDX-License-Identifier: MIT
pragma solidity 0.9.0;

/// @title ExecutiveTypes
/// @notice Political appointments under Constitution Art V §1-2. OfficeRegistry tracks operational roles separately.
library ExecutiveTypes {
    /// @notice The four constitutional ministries plus an Undefined sentinel used to reject the zero slot.
    enum MinistryKind {
        Undefined,
        Finance,
        ForeignAffairs,
        Interior,
        Justice
    }

    /// @notice The Prime Minister's term and winning vote count.
    /// @dev Congress needs at least `appointmentSupport` valid votes to remove the Prime Minister.
    struct PrimeMinisterRecord {
        address primeMinister;
        bytes32 personId;
        uint64 termStart;
        uint64 termEnd;
        uint32 appointmentSupport;
        bool active;
    }

    /// @notice A sitting Cabinet minister for one ministry and its fixed-length term.
    struct MinisterRecord {
        address minister;
        bytes32 personId;
        MinistryKind ministry;
        uint64 termStart;
        uint64 termEnd;
        bool active;
        // These fit in the term slot and survive a change of Prime Minister.
        uint32 appointingSupport;
        uint64 appointingMandate;
    }
}
