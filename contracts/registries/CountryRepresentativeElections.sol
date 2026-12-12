// SPDX-License-Identifier: MIT
pragma solidity 0.9.0;

import {KernelModule} from "../base/KernelModule.sol";
import {ICitizenEligibilityPolicy} from "../interfaces/ICitizenEligibilityPolicy.sol";
import {IConstitutionKernel} from "../interfaces/IConstitutionKernel.sol";
import {ICountryRepresentativeElections} from "../interfaces/ICountryRepresentativeElections.sol";
import {IExecutiveRegistry} from "../interfaces/IExecutiveRegistry.sol";
import {IIdentityRegistry} from "../interfaces/IIdentityRegistry.sol";
import {IMembershipRegistry} from "../interfaces/IMembershipRegistry.sol";
import {KernelModuleIds} from "../libraries/KernelModuleIds.sol";
import {ExecutiveTypes} from "../types/ExecutiveTypes.sol";
import {IdentityTypes} from "../types/IdentityTypes.sol";
import {MembershipTypes} from "../types/MembershipTypes.sol";

/// @notice Citizens in good standing can cast one public vote per round in any country's election.
/// @dev Representatives have no execution authority. No operation scans candidates or voters.
contract CountryRepresentativeElections is ICountryRepresentativeElections, KernelModule {
    // TODO-CONSTITUTIONAL-REVIEW: confirm the calendar for launch.
    /// @notice Time to stand after the first self-nomination.
    uint64 public constant NOMINATION_PERIOD = 7 days;
    /// @notice Duration of each contested round, including runoffs.
    uint64 public constant VOTING_PERIOD = 7 days;
    /// @notice Length of a regular mandate.
    uint64 public constant TERM = 365 days;

    struct Tally {
        bool registered;
        uint64 votes;
    }

    IIdentityRegistry private immutable _identity;
    /// @inheritdoc ICountryRepresentativeElections
    /// @dev Bit i selects ISO code i. See docs/Country-Representatives.md for the initial roster.
    uint256 public enabledCountryMask = 0x3690142a230608700f2130003f442063168450114395181a428003c1a45;

    uint64 private _lastElectionId;
    mapping(bytes2 country => Seat) private _seats;
    mapping(uint64 electionId => Election) private _elections;
    mapping(bytes32 personId => uint64 electionId) private _lastNomination;
    mapping(uint64 electionId => mapping(bytes32 personId => Tally)) private _tallies;

    /// @inheritdoc ICountryRepresentativeElections
    mapping(uint64 electionId => mapping(bytes32 personId => uint32 round)) public lastVotedRound;

    /// @param kernelAddress The canonical governance kernel.
    /// @param identityRegistryAddress The ledger binding active wallets to permanent person IDs.
    constructor(address kernelAddress, address identityRegistryAddress) KernelModule(kernelAddress) {
        _identity = IIdentityRegistry(identityRegistryAddress);
        if (identityRegistryAddress.code.length == 0 || _identity.kernel() != kernelAddress) {
            revert InactiveElections();
        }
    }

    /// @inheritdoc ICountryRepresentativeElections
    function isoCountryCodes() public pure returns (bytes memory) {
        return "AD AE AF AG AI AL AM AO AQ AR AS AT AU AW AX AZ BA BB BD BE BF BG BH BI BJ BL BM BN BO BQ "
            "BR BS BT BV BW BY BZ CA CC CD CF CG CH CI CK CL CM CN CO CR CU CV CW CX CY CZ DE DJ DK DM "
            "DO DZ EC EE EG EH ER ES ET FI FJ FK FM FO FR GA GB GD GE GF GG GH GI GL GM GN GP GQ GR GS "
            "GT GU GW GY HK HM HN HR HT HU ID IE IL IM IN IO IQ IR IS IT JE JM JO JP KE KG KH KI KM KN "
            "KP KR KW KY KZ LA LB LC LI LK LR LS LT LU LV LY MA MC MD ME MF MG MH MK ML MM MN MO MP MQ "
            "MR MS MT MU MV MW MX MY MZ NA NC NE NF NG NI NL NO NP NR NU NZ OM PA PE PF PG PH PK PL PM "
            "PN PR PS PT PW PY QA RE RO RS RU RW SA SB SC SD SE SG SH SI SJ SK SL SM SN SO SR SS ST SV "
            "SX SY SZ TC TD TF TG TH TJ TK TL TM TN TO TR TT TV TW TZ UA UG UM US UY UZ VA VC VE VG VI "
            "VN VU WF WS YE YT ZA ZM ZW";
    }

    /// @inheritdoc ICountryRepresentativeElections
    function identityRegistry() external view returns (address) {
        return address(_identity);
    }

    /// @inheritdoc ICountryRepresentativeElections
    function supportsCountry(bytes2 country) public view returns (bool) {
        return enabledCountryMask & _countryBit(country) != 0;
    }

    /// @inheritdoc ICountryRepresentativeElections
    function setCountryEnabled(bytes2 country, bool enabled) external {
        _requireCurrent();
        IExecutiveRegistry executive = IExecutiveRegistry(_kernel.getModule(KernelModuleIds.EXECUTIVE_REGISTRY));
        if (executive.kernel() != address(_kernel)) revert InactiveElections();
        ExecutiveTypes.MinisterRecord memory minister =
            executive.getMinister(ExecutiveTypes.MinistryKind.ForeignAffairs);
        if (
            !minister.active || block.timestamp < minister.termStart || block.timestamp >= minister.termEnd
                || minister.personId != _activePerson()
        ) revert NotForeignMinister();

        uint256 bit = _countryBit(country);
        if (bit == 0) revert UnknownCountry(country);
        uint256 mask = enabledCountryMask;
        if ((mask & bit != 0) == enabled) revert CountryStatusUnchanged(country);
        enabledCountryMask = enabled ? mask | bit : mask & ~bit;
        emit CountryStatusChanged(country, enabled, minister.personId);
    }

    function _countryBit(bytes2 country) private pure returns (uint256) {
        bytes memory codes = isoCountryCodes();
        uint256 low = 0;
        uint256 high = (codes.length + 1) / 3;
        while (low < high) {
            uint256 mid = (low + high) / 2;
            uint256 offset = mid * 3;
            bytes2 code = bytes2(bytes.concat(codes[offset], codes[offset + 1]));
            if (code == country) return uint256(1) << mid;
            if (code < country) low = mid + 1;
            else high = mid;
        }
        return 0;
    }

    /// @inheritdoc ICountryRepresentativeElections
    function seatOf(bytes2 country) external view returns (Seat memory) {
        return _seats[country];
    }

    /// @inheritdoc ICountryRepresentativeElections
    function representativeOf(bytes2 country) external view returns (bytes32) {
        _requireCurrent();
        Seat storage seat = _seats[country];
        if (seat.holder == 0 || block.timestamp >= seat.termEndsAt || !_canRepresent(seat.holder)) return 0;
        return seat.holder;
    }

    /// @inheritdoc ICountryRepresentativeElections
    function election(uint64 electionId) external view returns (Election memory) {
        return _elections[electionId];
    }

    /// @inheritdoc ICountryRepresentativeElections
    function candidate(uint64 electionId, bytes32 personId) public view returns (bool qualified, uint64 votes) {
        Tally storage tally = _tallies[electionId][personId];
        uint64 floor = _elections[electionId].qualifyingVotes;
        if (!tally.registered || tally.votes < floor) return (false, 0);
        return (true, tally.votes - floor);
    }

    /// @inheritdoc ICountryRepresentativeElections
    function nominate(bytes2 country) external returns (uint64 electionId) {
        _requireCurrent();
        bytes32 person = _activePerson();
        if (!_canRepresent(person)) revert NotEligible(person);
        _requireAvailable(person, country);

        Seat storage seat = _seats[country];
        electionId = seat.electionId;
        if (electionId == 0) {
            if (!supportsCountry(country)) revert UnknownCountry(country);
            electionId = ++_lastElectionId;
            seat.electionId = electionId;
            Election storage opening = _elections[electionId];
            opening.country = country;
            opening.round = 1;
            opening.nominationsEnd = uint64(block.timestamp) + NOMINATION_PERIOD;
            opening.votingEnd = opening.nominationsEnd + VOTING_PERIOD;
            // The final fortnight is for the next regular term, even if the incumbent resigns.
            if (seat.termEndsAt > opening.votingEnd) {
                if (seat.holder != 0) revert NominationsClosed(country);
                opening.fillUntil = seat.termEndsAt;
            }
            emit ElectionOpened(electionId, country, opening.nominationsEnd, opening.votingEnd, opening.fillUntil);
        }
        Election storage race = _elections[electionId];
        if (block.timestamp >= race.nominationsEnd) revert NominationsClosed(country);
        _lastNomination[person] = electionId;
        _tallies[electionId][person].registered = true;
        race.leader = ++race.candidateCount == 1 ? person : bytes32(0);
        emit Nominated(electionId, person);
    }

    /// @inheritdoc ICountryRepresentativeElections
    function vote(uint64 electionId, uint32 round, bytes32 candidateId) external {
        Election storage race = _currentRound(electionId, round);
        if (race.candidateCount == 1 || block.timestamp < race.nominationsEnd || block.timestamp >= race.votingEnd) {
            revert VotingClosed();
        }
        bytes32 voter = _activePerson();
        if (lastVotedRound[electionId][voter] == round) revert AlreadyVoted(voter);
        if (!_canVote(voter)) revert NotEligible(voter);
        (bool qualified,) = candidate(electionId, candidateId);
        if (!qualified || !_canRepresent(candidateId)) revert InvalidCandidate(candidateId);

        lastVotedRound[electionId][voter] = round;
        uint64 total = ++_tallies[electionId][candidateId].votes;
        if (total > race.topVotes) {
            race.topVotes = total;
            race.leader = candidateId;
        } else if (total == race.topVotes) {
            race.leader = 0;
        }
        emit VoteCast(electionId, round, voter, candidateId);
    }

    /// @inheritdoc ICountryRepresentativeElections
    function finalize(uint64 electionId, uint32 round) external {
        Election storage race = _currentRound(electionId, round);
        Seat storage seat = _seats[race.country];
        uint64 readyAt = race.candidateCount == 1 ? race.nominationsEnd : race.votingEnd;
        if (race.fillUntil == 0 && seat.termEndsAt > readyAt) readyAt = seat.termEndsAt;
        if (block.timestamp < readyAt) revert TooEarly(readyAt);

        // A replacement cannot outlast its original term. Abandoned elections cannot bind candidates forever.
        uint64 deadline = race.fillUntil == 0 ? race.nominationsEnd + TERM : race.fillUntil;
        bytes32 winner = race.leader;
        if (winner == 0 && block.timestamp + VOTING_PERIOD < deadline) {
            // All tied leaders start level. Subtract their common total instead of resetting every tally.
            race.qualifyingVotes = race.topVotes;
            race.votingEnd = uint64(block.timestamp) + VOTING_PERIOD;
            emit RunoffOpened(electionId, ++race.round, race.qualifyingVotes, race.votingEnd);
            return;
        }

        seat.electionId = 0;
        if (winner == 0 || block.timestamp >= deadline || !_canRepresent(winner)) {
            emit ElectionLapsed(electionId);
            return;
        }
        seat.holder = winner;
        seat.termEndsAt = race.fillUntil == 0 ? uint64(block.timestamp) + TERM : race.fillUntil;
        emit RepresentativeElected(electionId, race.country, winner, seat.termEndsAt);
    }

    /// @inheritdoc ICountryRepresentativeElections
    function resign(bytes2 country) external {
        _requireCurrent();
        bytes32 person = _activePerson();
        Seat storage seat = _seats[country];
        if (seat.holder != person || block.timestamp >= seat.termEndsAt) revert NotRepresentative(country);
        seat.holder = 0;
        emit RepresentativeResigned(country, person, seat.termEndsAt);
    }

    function _requireAvailable(bytes32 person, bytes2 country) private view {
        uint64 previous = _lastNomination[person];
        if (previous == 0) return;
        bytes2 other = _elections[previous].country;
        Seat storage seat = _seats[other];
        if (other != country && seat.holder == person && block.timestamp < seat.termEndsAt) {
            revert AlreadyStanding(other);
        }
        if (seat.electionId == previous) {
            (bool qualified,) = candidate(previous, person);
            if (qualified) revert AlreadyStanding(other);
        }
    }

    function _currentRound(uint64 electionId, uint32 round) private view returns (Election storage race) {
        _requireCurrent();
        race = _elections[electionId];
        if (electionId == 0 || _seats[race.country].electionId != electionId || race.round != round) {
            revert WrongRound(electionId, round);
        }
    }

    function _requireCurrent() private view {
        if (
            _kernel.bootstrapAuthority() != address(0)
                || _kernel.getModule(KernelModuleIds.COUNTRY_REPRESENTATIVE_ELECTIONS) != address(this)
                || _kernel.getModule(KernelModuleIds.IDENTITY_REGISTRY) != address(_identity)
        ) revert InactiveElections();
    }

    function _activePerson() private view returns (bytes32) {
        IdentityTypes.WalletLink memory link = _identity.getWalletLink(msg.sender);
        if (link.status != IdentityTypes.WalletLinkStatus.Active || link.personId == 0) {
            revert NotEligible(link.personId);
        }
        return link.personId;
    }

    function _canVote(bytes32 person) private view returns (bool) {
        ICitizenEligibilityPolicy policy =
            ICitizenEligibilityPolicy(_kernel.getModule(KernelModuleIds.CITIZEN_ELIGIBILITY_POLICY));
        if (
            policy.identityRegistry() != address(_identity)
                || policy.stakeRegistry() != _kernel.getModule(KernelModuleIds.STAKE_REGISTRY)
        ) revert InactiveElections();
        // Justice checks membership itself. Governed Sepolia pairs a legacy policy with a separate ledger.
        if (!policy.isCitizenInGoodStanding(msg.sender)) return false;
        return policy.membershipRegistry() != address(0) || _membershipAllows(person, false);
    }

    function _canRepresent(bytes32 person) private view returns (bool) {
        (IdentityTypes.VerificationStatus verified, IdentityTypes.CitizenshipStatus status,, bool suspended) =
            _identity.getCitizenshipSummary(person);
        if (
            verified != IdentityTypes.VerificationStatus.Verified || status != IdentityTypes.CitizenshipStatus.Citizen
                || suspended
        ) return false;

        return _membershipAllows(person, true);
    }

    function _membershipAllows(bytes32 person, bool standing) private view returns (bool) {
        // Legacy deployments may lack a membership registry. Never ignore a failing registered ledger.
        try _kernel.getModule(KernelModuleIds.MEMBERSHIP_REGISTRY) returns (address source) {
            IMembershipRegistry membership = IMembershipRegistry(source);
            if (membership.kernel() != address(_kernel) || membership.identityRegistry() != address(_identity)) {
                revert InactiveElections();
            }
            return !membership.membershipRemoved(person)
                && !membership.isRestrictedNow(person, MembershipTypes.Right.Political)
                && (!standing || !membership.isRestrictedNow(person, MembershipTypes.Right.Representation));
        } catch (bytes memory reason) {
            if (bytes4(reason) != IConstitutionKernel.ModuleNotRegistered.selector || _kernel.justiceActivation() != 0)
            {
                revert InactiveElections();
            }
            return true;
        }
    }
}
