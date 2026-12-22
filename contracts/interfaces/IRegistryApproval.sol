// SPDX-License-Identifier: MIT
pragma solidity 0.9.0;

/// @notice Each company or parcel has a revision that invalidates approvals when its records change.
interface IReviewedRegistry {
    function reviewRevision(bytes32 recordId) external view returns (uint64 revision);
}

/// @notice A clerk approves one exact registry call against the records they reviewed.
interface IRegistryApproval {
    struct RegistryApprovalRecord {
        address clerk;
        uint64 expiresAt;
        bytes32 authorizationHash;
    }

    error InvalidRegistryOfficer(address officer);
    error InactiveRegistryAuthority();
    error InvalidRegistryApproval();
    error MissingRegistryApproval(bytes32 actionHash, bytes32 stateHash);
    error StaleRegistryApproval(address clerk);

    event RegistryActionApproved(
        bytes32 indexed actionHash, bytes32 indexed stateHash, address indexed clerk, uint64 expiresAt
    );
    event RegistryApprovalWithdrawn(bytes32 indexed actionHash, bytes32 indexed stateHash, address indexed clerk);
    event RegistryApprovalUsed(
        bytes32 indexed actionHash, bytes32 indexed stateHash, address indexed clerk, address administrator
    );

    /// @notice Use the company ID or parcel ID. For boundaries and merges, supply every source parcel in call order.
    function registryStateHash(bytes32[] calldata recordIds) external view returns (bytes32 stateHash);

    /// @notice Returns the stored approval. Finalization checks expiry and the clerk's current authority.
    function getRegistryApproval(bytes32 actionHash, bytes32 stateHash)
        external
        view
        returns (RegistryApprovalRecord memory approval);

    /// @notice Records or replaces the approval for this action and state. The deadline is exclusive.
    /// @param expiresAt Unix timestamp no more than 14 days after approval.
    /// @param actionHash Keccak-256 of the full finalization calldata, including its selector.
    /// @param expectedStateHash The registryStateHash at the time of review.
    function approveRegistryAction(
        bytes32 actionHash,
        bytes32[] calldata recordIds,
        bytes32 expectedStateHash,
        uint64 expiresAt
    ) external;

    function withdrawRegistryApproval(bytes32 actionHash, bytes32 stateHash) external;
}
