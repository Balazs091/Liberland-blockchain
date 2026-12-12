// SPDX-License-Identifier: MIT
pragma solidity 0.9.0;

import {VetoTypes} from "../types/VetoTypes.sol";

/// @title IPublicVetoApp
/// @notice Two eligible citizens can petition for a referendum to repeal a Law-tier measure.
interface IPublicVetoApp {
    error InvalidPolicy(address policyAddress);
    error InvalidRegistry(address registryAddress);
    error InvalidRepealThreshold(uint256 threshold);
    error MeasureNotVetoEligible(bytes32 measureId);
    error NotEligiblePublicVetoer(address voter);
    error PublicVetoAlreadyCast(bytes32 measureId, bytes32 personId);
    error PublicVetoNotFound(bytes32 measureId, bytes32 personId);
    error UnknownPersonReference(address wallet);
    error PetitionAlreadySubmitted(bytes32 measureId, bytes32 referendumId);
    error PetitionStillLive(bytes32 referendumId);
    event PublicRepealReferendumCreated(
        bytes32 indexed measureId, bytes32 indexed petitionId, bytes32 indexed referendumId
    );
    event PublicPetitionReset(bytes32 indexed measureId, bytes32 indexed oldReferendumId, uint256 nextNonce);

    /// @notice Restarts petition collection after a defeated/canceled vote or canceled/expired unexecuted repeal.
    function resetPublicPetition(bytes32 measureId) external;

    event PublicVetoCast(
        bytes32 indexed measureId,
        bytes32 indexed vetoId,
        bytes32 indexed personId,
        address voter,
        uint256 supportCount,
        uint64 castAt
    );

    event PublicVetoRemoved(
        bytes32 indexed measureId,
        bytes32 indexed vetoId,
        bytes32 indexed personId,
        address voter,
        uint256 supportCount,
        uint64 removedAt
    );

    event PublicVetoEligibilityExpired(
        bytes32 indexed measureId,
        bytes32 indexed vetoId,
        bytes32 indexed personId,
        uint256 supportCount,
        uint64 expiredAt
    );

    event PublicVetoThresholdReached(
        bytes32 indexed measureId,
        bytes32 indexed vetoId,
        uint256 supportCount,
        address indexed triggeredBy,
        uint64 repealedAt
    );

    /// @notice Returns the configured identity registry used for person-level headcount tracking.
    /// @return registryAddress The identity registry address.
    function identityRegistry() external view returns (address registryAddress);

    /// @notice Returns the configured legislation registry address.
    /// @return registryAddress The legislation registry address.
    function legislationRegistry() external view returns (address registryAddress);

    /// @notice Returns the configured citizen eligibility policy address.
    /// @return policyAddress The citizen eligibility policy address.
    function citizenEligibilityPolicy() external view returns (address policyAddress);

    /// @notice Returns the number of petitioners needed to open a repeal referendum.
    /// @return threshold The petition threshold.
    function repealThreshold() external view returns (uint256 threshold);

    /// @notice Returns the current civic roll headcount. Petitioners must separately meet live eligibility rules.
    /// @return count Number of people on the roll.
    function eligibleCitizenCount() external view returns (uint256 count);

    /// @notice Returns the deterministic public veto identifier for a measure.
    /// @param measureId The legislation measure identifier.
    /// @return vetoId The deterministic public veto identifier.
    function previewVetoId(bytes32 measureId) external view returns (bytes32 vetoId);

    /// @notice Returns the stored public veto process record for a measure.
    /// @param measureId The legislation measure identifier.
    /// @return record The stored public veto process record.
    function getPublicVetoRecord(bytes32 measureId) external view returns (VetoTypes.PublicVetoRecord memory record);

    /// @notice Returns true when a person currently has an active public veto recorded for a measure.
    /// @param measureId The legislation measure identifier.
    /// @param personId The person identifier to inspect.
    /// @return active Whether the person currently has an active veto recorded.
    function hasActivePublicVeto(bytes32 measureId, bytes32 personId) external view returns (bool active);

    /// @notice Returns the support still needed to open a repeal referendum.
    /// @param measureId The legislation measure identifier.
    /// @return remaining The number of additional petitioners required.
    function remainingRepealSupport(bytes32 measureId) external view returns (uint256 remaining);

    /// @notice Returns eligible support while collecting signatures, then the recorded count at submission.
    /// @param measureId The legislation measure identifier.
    /// @return count Petition support.
    function currentPublicVetoSupportCount(bytes32 measureId) external view returns (uint256 count);

    /// @notice Signs a repeal petition. The second eligible signature opens the referendum.
    /// @param measureId The legislation measure identifier.
    function castPublicVeto(bytes32 measureId) external;

    /// @notice Withdraws the caller's signature before the referendum opens.
    /// @param measureId The legislation measure identifier.
    function removePublicVeto(bytes32 measureId) external;
}
