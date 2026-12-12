// SPDX-License-Identifier: MIT
pragma solidity 0.9.0;

import {IKernelModule} from "./IKernelModule.sol";

/// @notice Each country elects one representative. Citizens in good standing may vote in any country's election.
interface ICountryRepresentativeElections is IKernelModule {
    struct Seat {
        bytes32 holder;
        uint64 termEndsAt;
        uint64 electionId;
    }

    /// @dev candidateCount is the number originally nominated. In a runoff, qualified candidates
    ///      share a cumulative baseline of qualifyingVotes. Subtract it from topVotes for the round lead.
    ///      A nonzero fillUntil fixes the expiry for a replacement mandate.
    struct Election {
        bytes2 country;
        uint32 round;
        uint64 nominationsEnd;
        uint64 votingEnd;
        uint64 fillUntil;
        uint64 candidateCount;
        uint64 qualifyingVotes;
        uint64 topVotes;
        bytes32 leader;
    }

    error InactiveElections();
    error NotForeignMinister();
    error CountryStatusUnchanged(bytes2 country);
    error UnknownCountry(bytes2 country);
    error NotEligible(bytes32 personId);
    error AlreadyStanding(bytes2 country);
    error NominationsClosed(bytes2 country);
    error WrongRound(uint64 electionId, uint32 round);
    error VotingClosed();
    error AlreadyVoted(bytes32 personId);
    error InvalidCandidate(bytes32 personId);
    error TooEarly(uint64 readyAt);
    error NotRepresentative(bytes2 country);

    event CountryStatusChanged(bytes2 indexed country, bool enabled, bytes32 indexed ministerId);
    event ElectionOpened(
        uint64 indexed electionId, bytes2 indexed country, uint64 nominationsEnd, uint64 votingEnd, uint64 fillUntil
    );
    event Nominated(uint64 indexed electionId, bytes32 indexed candidate);
    event VoteCast(uint64 indexed electionId, uint32 indexed round, bytes32 indexed voter, bytes32 candidate);
    event RunoffOpened(uint64 indexed electionId, uint32 indexed round, uint64 qualifyingVotes, uint64 votingEnd);
    event ElectionLapsed(uint64 indexed electionId);
    event RepresentativeElected(
        uint64 indexed electionId, bytes2 indexed country, bytes32 indexed personId, uint64 termEndsAt
    );
    event RepresentativeResigned(bytes2 indexed country, bytes32 indexed personId, uint64 termEndsAt);

    /// @notice Returns the identity ledger used for all voting and candidacy checks.
    function identityRegistry() external view returns (address);

    /// @notice Sorted, space-separated ISO codes. Entry zero corresponds to the least significant bit.
    function isoCountryCodes() external pure returns (bytes memory);

    /// @notice A set bit allows new elections for the corresponding entry in isoCountryCodes.
    function enabledCountryMask() external view returns (uint256);

    /// @notice Returns whether the country allows new elections.
    function supportsCountry(bytes2 country) external view returns (bool);

    /// @notice Only the serving Foreign Minister may change the roster. Open races and mandates continue.
    function setCountryEnabled(bytes2 country, bool enabled) external;

    /// @notice Returns the recorded holder, exclusive expiry and any pending election. Check representativeOf for live status.
    function seatOf(bytes2 country) external view returns (Seat memory);

    /// @notice Returns the current representative's person ID, or zero during a vacancy or restriction.
    function representativeOf(bytes2 country) external view returns (bytes32);

    /// @notice Returns the last recorded round. A zero leader represents a tie.
    function election(uint64 electionId) external view returns (Election memory);

    /// @notice Returns whether the candidate qualified for the recorded round and their votes in that round.
    function candidate(uint64 electionId, bytes32 personId) external view returns (bool qualified, uint64 votes);

    /// @notice Returns the most recent round in which this person voted, or zero.
    function lastVotedRound(uint64 electionId, bytes32 personId) external view returns (uint32);

    /// @notice Self-nominate. The first candidate opens nominations for an available post.
    function nominate(bytes2 country) external returns (uint64 electionId);

    /// @notice Citizens in good standing can cast one equally weighted public vote per round.
    function vote(uint64 electionId, uint32 round, bytes32 candidateId) external;

    /// @notice Anyone can record the result or start a runoff. A sole nominee needs no vote.
    function finalize(uint64 electionId, uint32 round) external;

    /// @notice Vacate the post. A replacement serves only the remainder of this term.
    function resign(bytes2 country) external;
}
