// SPDX-License-Identifier: MIT
pragma solidity 0.9.0;

import {Test} from "forge-std/Test.sol";
import {ConstitutionKernel} from "../../contracts/core/ConstitutionKernel.sol";
import {ICountryRepresentativeElections as Poll} from "../../contracts/interfaces/ICountryRepresentativeElections.sol";
import {KernelModuleIds} from "../../contracts/libraries/KernelModuleIds.sol";
import {JusticeCitizenEligibilityPolicy} from "../../contracts/policies/JusticeCitizenEligibilityPolicy.sol";
import {UnstakingPolicy} from "../../contracts/policies/UnstakingPolicy.sol";
import {ExecutiveRegistry} from "../../contracts/registries/ExecutiveRegistry.sol";
import {StakeRegistry} from "../../contracts/registries/StakeRegistry.sol";
import {ExecutiveTypes} from "../../contracts/types/ExecutiveTypes.sol";
import {CountryRepresentativeElections} from "../../contracts/registries/CountryRepresentativeElections.sol";
import {IdentityRegistry} from "../../contracts/registries/IdentityRegistry.sol";
import {MembershipRegistry} from "../../contracts/registries/MembershipRegistry.sol";
import {IdentityTypes} from "../../contracts/types/IdentityTypes.sol";
import {MembershipTypes} from "../../contracts/types/MembershipTypes.sol";

contract CountryRepresentativeElectionsTest is Test {
    ConstitutionKernel private kernel;
    IdentityRegistry private identity;
    MembershipRegistry private membership;
    StakeRegistry private stake;
    ExecutiveRegistry private executive;
    uint256 private constant MINIMUM = 5_000 ether;
    CountryRepresentativeElections private poll;

    bytes32 private constant ALICE = bytes32(uint256(1));
    bytes32 private constant BOB = bytes32(uint256(2));
    bytes32 private constant CAROL = bytes32(uint256(3));
    bytes32 private constant DAVE = bytes32(uint256(4));

    function setUp() public {
        vm.warp(100 days);
        kernel = new ConstitutionKernel(address(this));
        identity = new IdentityRegistry(address(kernel));
        membership = new MembershipRegistry(address(kernel), address(identity));
        stake = new StakeRegistry(address(kernel));
        executive = new ExecutiveRegistry(address(kernel));
        kernel.bootstrapSetModule(KernelModuleIds.EXECUTIVE_REGISTRY, address(executive));
        kernel.bootstrapSetModule(KernelModuleIds.EXECUTIVE_REGISTRY_AUTHORITY, address(this));
        kernel.bootstrapSetModule(KernelModuleIds.STAKE_REGISTRY, address(stake));
        kernel.bootstrapSetModule(KernelModuleIds.LLM_STAKING_VAULT, address(this));
        kernel.bootstrapSetModule(
            KernelModuleIds.UNSTAKING_POLICY, address(new UnstakingPolicy(address(stake), 30 days, 1_000))
        );
        kernel.bootstrapSetModule(KernelModuleIds.JUSTICE_APP, address(this));
        kernel.bootstrapSetModule(
            KernelModuleIds.CITIZEN_ELIGIBILITY_POLICY,
            address(
                new JusticeCitizenEligibilityPolicy(address(identity), address(stake), MINIMUM, address(membership))
            )
        );
        poll = new CountryRepresentativeElections(address(kernel), address(identity));
        kernel.bootstrapSetModule(KernelModuleIds.IDENTITY_REGISTRY_AUTHORITY, address(this));
        kernel.bootstrapSetModule(KernelModuleIds.IDENTITY_REGISTRY, address(identity));
        kernel.bootstrapSetModule(KernelModuleIds.IDENTITY_WRITER, address(this));
        kernel.bootstrapSetModule(KernelModuleIds.MEMBERSHIP_REGISTRY, address(membership));
        kernel.bootstrapSetModule(KernelModuleIds.COUNTRY_REPRESENTATIVE_ELECTIONS, address(poll));
        kernel.bootstrapSetModule(KernelModuleIds.ACTION_TIMELOCK, address(this));
        for (uint256 i = 1; i <= 5; ++i) {
            _setStatus(bytes32(i), IdentityTypes.CitizenshipStatus.Citizen);
            stake.increaseStake(bytes32(i), MINIMUM);
            identity.setWalletLink(bytes32(i), _wallet(bytes32(i)), IdentityTypes.WalletLinkStatus.Active);
        }
        vm.expectRevert(Poll.InactiveElections.selector);
        poll.nominate("HU");
        kernel.disableBootstrapAuthority();
    }

    function testSoleNomineeWinsWithoutVotesAndAnyoneCanRecordResult() public {
        uint64 id = _nominate(ALICE, "HU");
        uint64 end = poll.election(id).nominationsEnd;
        assertEq(end, block.timestamp + 7 days);
        vm.warp(end - 1);
        vm.expectRevert(abi.encodeWithSelector(Poll.TooEarly.selector, end));
        poll.finalize(id, 1);
        vm.warp(end);
        vm.expectRevert(abi.encodeWithSelector(Poll.NominationsClosed.selector, bytes2("HU")));
        _nominate(BOB, "HU");
        vm.expectRevert(Poll.VotingClosed.selector);
        _vote(BOB, id, 1, ALICE);
        vm.prank(address(0xBEEF));
        poll.finalize(id, 1);
        assertEq(poll.representativeOf("HU"), ALICE);
        assertEq(poll.seatOf("HU").termEndsAt, end + 365 days);
        assertEq(poll.seatOf("HU").electionId, 0);
        vm.expectRevert(abi.encodeWithSelector(Poll.WrongRound.selector, id, 1));
        poll.finalize(id, 1);
        vm.warp(end + 365 days);
        assertEq(poll.representativeOf("HU"), 0);
        _nominate(ALICE, "US");
    }

    function testEligibleCitizenCanVoteInEveryCountryButCannotVoteTwiceAfterWalletChange() public {
        uint64 hu = _nominate(ALICE, "HU");
        _nominate(BOB, "HU");
        uint64 de = _nominate(CAROL, "DE");
        _nominate(DAVE, "DE");
        vm.expectRevert(Poll.VotingClosed.selector);
        _vote(ALICE, hu, 1, BOB);
        vm.warp(poll.election(hu).nominationsEnd);
        _vote(ALICE, hu, 1, BOB);
        _vote(ALICE, de, 1, CAROL);
        assertEq(poll.lastVotedRound(de, ALICE), 1);
        _moveWallet(ALICE);
        vm.expectRevert(abi.encodeWithSelector(Poll.NotEligible.selector, ALICE));
        _vote(ALICE, de, 1, DAVE);
        vm.expectRevert(abi.encodeWithSelector(Poll.AlreadyVoted.selector, ALICE));
        vm.prank(address(999));
        poll.vote(hu, 1, ALICE);
        vm.warp(poll.election(de).votingEnd);
        vm.expectRevert(Poll.VotingClosed.selector);
        _vote(DAVE, de, 1, DAVE);
        poll.finalize(hu, 1);
        poll.finalize(de, 1);
        assertEq(poll.representativeOf("HU"), BOB);
        assertEq(poll.representativeOf("DE"), CAROL);
        _nominate(DAVE, "US");
    }

    function testSingleCandidacyAndOneActiveSeatWithUnlimitedReelection() public {
        uint64 id = _nominate(ALICE, "HU");
        _expectStanding(ALICE, "HU");
        _expectStanding(ALICE, "DE");
        _finishSole(id);
        _expectStanding(ALICE, "DE");
        for (uint256 i; i < 2; ++i) {
            uint64 end = poll.seatOf("HU").termEndsAt;
            vm.warp(end - 14 days - 1);
            vm.expectRevert(abi.encodeWithSelector(Poll.NominationsClosed.selector, bytes2("HU")));
            _nominate(ALICE, "HU");
            vm.warp(end - 14 days);
            id = _nominate(ALICE, "HU");
            vm.warp(end - 7 days);
            vm.expectRevert(abi.encodeWithSelector(Poll.TooEarly.selector, end));
            poll.finalize(id, 1);
            assertEq(poll.representativeOf("HU"), ALICE);
            vm.warp(end);
            poll.finalize(id, 1);
            assertEq(poll.seatOf("HU").termEndsAt, end + 365 days);
        }
    }

    function testMostVotesWinsWithoutMajority() public {
        uint64 id = _threeCandidates();
        _vote(ALICE, id, 1, ALICE);
        _vote(BOB, id, 1, BOB);
        _vote(CAROL, id, 1, CAROL);
        _vote(DAVE, id, 1, ALICE);
        uint64 end = poll.election(id).votingEnd;
        vm.expectRevert(abi.encodeWithSelector(Poll.TooEarly.selector, end));
        poll.finalize(id, 1);
        vm.warp(end);
        poll.finalize(id, 1);
        assertEq(poll.representativeOf("HU"), ALICE);
    }

    function testFuzzFiveCitizensPluralityMatchesIndependentCount(uint8[5] memory choices) public {
        uint64 id = _threeCandidates();
        uint64[3] memory counts;
        for (uint256 i; i < choices.length; ++i) {
            uint256 choice = choices[i] % 4;
            if (choice == 0) continue;
            ++counts[choice - 1];
            _vote(bytes32(i + 1), id, 1, bytes32(choice));
        }
        uint64 highest = counts[0];
        if (counts[1] > highest) highest = counts[1];
        if (counts[2] > highest) highest = counts[2];
        uint256 leaders;
        bytes32 winner;
        for (uint256 i; i < 3; ++i) {
            if (counts[i] != highest) continue;
            ++leaders;
            winner = bytes32(i + 1);
        }
        vm.warp(poll.election(id).votingEnd);
        poll.finalize(id, 1);
        if (leaders == 1) {
            assertEq(poll.representativeOf("HU"), winner);
            return;
        }
        assertEq(poll.election(id).round, 2);
        for (uint256 i; i < 3; ++i) {
            (bool qualified, uint64 votes) = poll.candidate(id, bytes32(i + 1));
            assertEq(qualified, counts[i] == highest);
            assertEq(votes, 0);
        }
    }

    function testRepeatedTiesKeepOnlyLeadersAndGiveCitizensOneFreshVote() public {
        uint64 id = _threeCandidates();
        for (uint32 round = 1; round <= 2; ++round) {
            _vote(ALICE, id, round, ALICE);
            _vote(BOB, id, round, BOB);
            vm.warp(poll.election(id).votingEnd);
            poll.finalize(id, round);
            (bool qualified, uint64 count) = poll.candidate(id, ALICE);
            assertTrue(qualified);
            assertEq(count, 0);
            (qualified,) = poll.candidate(id, CAROL);
            assertFalse(qualified);
            vm.expectRevert(abi.encodeWithSelector(Poll.InvalidCandidate.selector, CAROL));
            _vote(ALICE, id, round + 1, CAROL);
            vm.expectRevert(abi.encodeWithSelector(Poll.WrongRound.selector, id, round));
            _vote(CAROL, id, round, ALICE);
        }
        _expectStanding(BOB, "DE");
        _nominate(CAROL, "DE");
        _vote(CAROL, id, 3, BOB);
        vm.warp(poll.election(id).votingEnd);
        poll.finalize(id, 3);
        assertEq(poll.representativeOf("HU"), BOB);
        _nominate(ALICE, "FR");
    }

    function testNoVotesIsATieAndAbandonedRacesCanBeClosedByAnyone() public {
        uint64 id = _threeCandidates();
        vm.warp(poll.election(id).votingEnd);
        poll.finalize(id, 1);
        assertEq(poll.election(id).round, 2);
        _vote(ALICE, id, 2, CAROL);
        vm.warp(poll.election(id).nominationsEnd + 365 days);
        poll.finalize(id, 2);
        assertEq(poll.representativeOf("HU"), 0);
        assertEq(poll.seatOf("HU").electionId, 0);
        _nominate(CAROL, "DE");
    }

    function testOnlyCurrentWalletCanResignAndReplacementGetsRemainingTerm() public {
        _finishSole(_nominate(ALICE, "HU"));
        uint64 end = poll.seatOf("HU").termEndsAt;
        _moveWallet(ALICE);
        assertEq(poll.representativeOf("HU"), ALICE);
        vm.expectRevert(abi.encodeWithSelector(Poll.NotRepresentative.selector, bytes2("HU")));
        vm.prank(_wallet(BOB));
        poll.resign("HU");
        vm.prank(address(999));
        poll.resign("HU");
        assertEq(poll.representativeOf("HU"), 0);
        uint64 id = _nominate(BOB, "HU");
        assertEq(poll.election(id).fillUntil, end);
        _finishSole(id);
        assertEq(poll.representativeOf("HU"), BOB);
        assertEq(poll.seatOf("HU").termEndsAt, end);
    }

    function testLapsedReplacementCannotBecomeANewFullTerm() public {
        _finishSole(_nominate(ALICE, "HU"));
        uint64 end = poll.seatOf("HU").termEndsAt;
        vm.prank(_wallet(ALICE));
        poll.resign("HU");
        uint64 id = _nominate(BOB, "HU");
        vm.warp(end);
        poll.finalize(id, 1);
        assertEq(poll.representativeOf("HU"), 0);
        _finishSole(_nominate(CAROL, "HU"));
        assertEq(poll.seatOf("HU").termEndsAt, end + 372 days);
    }

    function testRestrictionsApplyIndependentlyAndEndOnTime() public {
        uint64 id = _threeCandidates();
        _restrict(DAVE, MembershipTypes.Right.Representation);
        vm.expectRevert(abi.encodeWithSelector(Poll.NotEligible.selector, DAVE));
        _nominate(DAVE, "DE");
        _vote(DAVE, id, 1, ALICE);
        _restrict(CAROL, MembershipTypes.Right.Political);
        vm.expectRevert(abi.encodeWithSelector(Poll.NotEligible.selector, CAROL));
        _vote(CAROL, id, 1, ALICE);
        membership.setMembershipRemoved(BOB, true, 0, keccak256("decision"));
        vm.expectRevert(abi.encodeWithSelector(Poll.InvalidCandidate.selector, BOB));
        _vote(ALICE, id, 1, BOB);
        vm.expectRevert(abi.encodeWithSelector(Poll.NotEligible.selector, BOB));
        _vote(BOB, id, 1, ALICE);
        vm.warp(poll.election(id).votingEnd);
        poll.finalize(id, 1);
        _restrict(ALICE, MembershipTypes.Right.Representation);
        assertEq(poll.representativeOf("HU"), 0);
        vm.warp(block.timestamp + 30 days);
        assertEq(poll.representativeOf("HU"), ALICE);
    }

    function testNonCitizensCannotStandOrVoteAndIneligibleLeaderIsNotSeated() public {
        uint64 id = _threeCandidates();
        _setStatus(DAVE, IdentityTypes.CitizenshipStatus.EResident);
        vm.expectRevert(abi.encodeWithSelector(Poll.NotEligible.selector, DAVE));
        _vote(DAVE, id, 1, ALICE);
        vm.expectRevert(abi.encodeWithSelector(Poll.NotEligible.selector, DAVE));
        _nominate(DAVE, "FR");
        _vote(BOB, id, 1, ALICE);
        _setStatus(ALICE, IdentityTypes.CitizenshipStatus.Revoked);
        vm.warp(poll.election(id).votingEnd);
        poll.finalize(id, 1);
        assertEq(poll.representativeOf("HU"), 0);
        _finishSole(_nominate(BOB, "HU"));
    }

    function testConstructorRejectsIdentityLedgerFromAnotherKernel() public {
        ConstitutionKernel other = new ConstitutionKernel(address(this));
        vm.expectRevert(Poll.InactiveElections.selector);
        new CountryRepresentativeElections(address(other), address(identity));
    }

    function testJusticeCannotSilentlyFallBackToLegacyEligibility() public {
        ConstitutionKernel other = new ConstitutionKernel(address(this));
        identity = new IdentityRegistry(address(other));
        CountryRepresentativeElections elections = new CountryRepresentativeElections(address(other), address(identity));
        other.bootstrapSetModule(KernelModuleIds.IDENTITY_REGISTRY_AUTHORITY, address(this));
        other.bootstrapSetModule(KernelModuleIds.IDENTITY_REGISTRY, address(identity));
        other.bootstrapSetModule(KernelModuleIds.JUSTICE_APP, address(this));
        other.bootstrapSetModule(KernelModuleIds.COUNTRY_REPRESENTATIVE_ELECTIONS, address(elections));
        _setStatus(ALICE, IdentityTypes.CitizenshipStatus.Citizen);
        identity.setWalletLink(ALICE, _wallet(ALICE), IdentityTypes.WalletLinkStatus.Active);
        other.disableBootstrapAuthority();
        vm.prank(_wallet(ALICE));
        vm.expectRevert(Poll.InactiveElections.selector);
        elections.nominate("HU");
    }

    function testLateReplacementTieCannotDelayTheNextRegularTerm() public {
        _finishSole(_nominate(ALICE, "HU"));
        uint64 end = poll.seatOf("HU").termEndsAt;
        vm.warp(end - 15 days);
        vm.prank(_wallet(ALICE));
        poll.resign("HU");
        uint64 id = _nominate(BOB, "HU");
        _nominate(CAROL, "HU");
        vm.warp(end - 1 days);
        poll.finalize(id, 1);
        assertEq(poll.seatOf("HU").electionId, 0);
        uint64 next = _nominate(BOB, "HU");
        assertEq(poll.election(next).fillUntil, 0);
        _finishSole(next);
        assertEq(poll.seatOf("HU").termEndsAt, end + 371 days);
    }

    function testRetiredRegistryAndMismatchedDependenciesFailClosed() public {
        uint64 id = _nominate(ALICE, "HU");
        IdentityRegistry other = new IdentityRegistry(address(kernel));
        kernel.governanceUpdateModule(KernelModuleIds.IDENTITY_REGISTRY, address(other));
        vm.expectRevert(Poll.InactiveElections.selector);
        _nominate(BOB, "HU");
        kernel.governanceUpdateModule(KernelModuleIds.IDENTITY_REGISTRY, address(identity));
        kernel.governanceUpdateModule(
            KernelModuleIds.MEMBERSHIP_REGISTRY, address(new MembershipRegistry(address(kernel), address(other)))
        );
        vm.expectRevert(Poll.InactiveElections.selector);
        _nominate(BOB, "HU");
        kernel.governanceUpdateModule(
            KernelModuleIds.COUNTRY_REPRESENTATIVE_ELECTIONS,
            address(new CountryRepresentativeElections(address(kernel), address(identity)))
        );
        vm.expectRevert(Poll.InactiveElections.selector);
        poll.finalize(id, 1);
        vm.expectRevert(Poll.InactiveElections.selector);
        poll.representativeOf("HU");
        assertEq(poll.seatOf("HU").electionId, id);
    }

    function testMinimumActiveStakeIsRequiredButExtraStakeDoesNotBuyVotes() public {
        bytes32 voter = bytes32(uint256(6));
        _setStatus(voter, IdentityTypes.CitizenshipStatus.Citizen);
        identity.setWalletLink(voter, _wallet(voter), IdentityTypes.WalletLinkStatus.Active);
        uint64 id = _threeCandidates();
        vm.expectRevert(abi.encodeWithSelector(Poll.NotEligible.selector, voter));
        _vote(voter, id, 1, ALICE);
        stake.increaseStake(voter, MINIMUM - 1);
        vm.expectRevert(abi.encodeWithSelector(Poll.NotEligible.selector, voter));
        _vote(voter, id, 1, ALICE);
        assertEq(poll.lastVotedRound(id, voter), 0);
        stake.increaseStake(voter, 1);
        _vote(voter, id, 1, ALICE);
        stake.increaseStake(DAVE, 99 * MINIMUM);
        _vote(DAVE, id, 1, BOB);
        assertEq(poll.election(id).leader, 0);
        assertEq(poll.election(id).topVotes, 1);
        vm.warp(poll.election(id).votingEnd);
        poll.finalize(id, 1);
        assertEq(poll.election(id).round, 2);
        stake.unstake(DAVE);
        assertGt(stake.activeStakeOf(DAVE), MINIMUM);
        vm.expectRevert(abi.encodeWithSelector(Poll.NotEligible.selector, DAVE));
        _vote(DAVE, id, 2, BOB);
    }

    function testPolicyMustMatchTheActiveStakeRegistry() public {
        uint64 id = _threeCandidates();
        kernel.governanceUpdateModule(KernelModuleIds.STAKE_REGISTRY, address(new StakeRegistry(address(kernel))));
        vm.expectRevert(Poll.InactiveElections.selector);
        _vote(DAVE, id, 1, BOB);
    }

    function testDefaultRosterMatchesNamedRepresentatives() public view {
        bytes memory codes = poll.isoCountryCodes();
        assertEq(codes.length, 249 * 3 - 1);
        // Country codes with named representatives in the public directory on 11 December 2026.
        bytes memory initial = "AD AF AM AR AT AU BD BE BF BG BY CA CH CL CN CO CZ DE DO EC EG ES ET FI FR GB GG GR GT HK "
            "HU IE IL IN IS IT JP KE KR LB LR LT LU LV LY MA MC MT MU MX NE NI NL NO NP PH PK PL PT RS "
            "RU SE SG SK SO SS SV TD TG TR TW UA UG US UY";
        bytes2 previous;
        uint256 matched;
        uint256 mask = poll.enabledCountryMask();
        for (uint256 offset; offset < codes.length; offset += 3) {
            bytes2 code = bytes2(bytes.concat(codes[offset], codes[offset + 1]));
            assertTrue(code > previous);
            assertEq(poll.supportsCountry(code), (mask & 1) != 0);
            if ((mask & 1) != 0) {
                assertEq(code, bytes2(bytes.concat(initial[matched], initial[matched + 1])));
                matched += 3;
            }
            mask >>= 1;
            previous = code;
        }
        assertEq(mask, 0);
        assertEq(matched, 75 * 3);
        assertEq(matched, initial.length + 1);
        assertFalse(poll.supportsCountry("RO"));
        assertFalse(poll.supportsCountry("SI"));
        assertFalse(poll.supportsCountry("hu"));
        assertFalse(poll.supportsCountry("ZZ"));
    }

    function testOnlyCurrentForeignMinisterCanChangeRosterAcrossWalletMigrationAndExpiry() public {
        uint64 start = uint64(block.timestamp);
        executive.setMinister(ExecutiveTypes.MinistryKind.Interior, _wallet(ALICE), ALICE, start, start + 30 days);
        vm.expectRevert(Poll.NotForeignMinister.selector);
        _setCountry(ALICE, "RO", true);
        executive.setMinister(ExecutiveTypes.MinistryKind.ForeignAffairs, _wallet(BOB), BOB, start + 1, start + 30 days);
        vm.expectRevert(Poll.NotForeignMinister.selector);
        _setCountry(BOB, "RO", true);
        vm.warp(start + 1);
        vm.expectRevert(Poll.NotForeignMinister.selector);
        _setCountry(ALICE, "RO", true);
        vm.expectRevert(abi.encodeWithSelector(Poll.UnknownCountry.selector, bytes2("ZZ")));
        _setCountry(BOB, "ZZ", true);
        vm.expectRevert(abi.encodeWithSelector(Poll.UnknownCountry.selector, bytes2("RO")));
        _nominate(ALICE, "RO");
        vm.expectEmit(true, true, false, true, address(poll));
        emit Poll.CountryStatusChanged("RO", true, BOB);
        _setCountry(BOB, "RO", true);
        assertTrue(poll.supportsCountry("RO"));
        vm.expectRevert(abi.encodeWithSelector(Poll.CountryStatusUnchanged.selector, bytes2("RO")));
        _setCountry(BOB, "RO", true);
        _moveWallet(BOB);
        vm.expectRevert(abi.encodeWithSelector(Poll.NotEligible.selector, BOB));
        _setCountry(BOB, "RO", false);
        vm.prank(address(999));
        poll.setCountryEnabled("RO", false);
        assertFalse(poll.supportsCountry("RO"));
        vm.warp(start + 30 days);
        vm.expectRevert(Poll.NotForeignMinister.selector);
        vm.prank(address(999));
        poll.setCountryEnabled("RO", true);
    }

    function testRosterRemovalCannotDecideAnOpenRaceOrCutATermShort() public {
        uint64 start = uint64(block.timestamp);
        executive.setMinister(ExecutiveTypes.MinistryKind.ForeignAffairs, _wallet(DAVE), DAVE, start, start + 60 days);
        uint64 id = _nominate(ALICE, "HU");
        _setCountry(DAVE, "HU", false);
        _nominate(BOB, "HU");
        vm.warp(poll.election(id).nominationsEnd);
        _vote(CAROL, id, 1, BOB);
        vm.warp(poll.election(id).votingEnd);
        poll.finalize(id, 1);
        assertEq(poll.representativeOf("HU"), BOB);
        _setCountry(DAVE, "HU", true);
        _setCountry(DAVE, "HU", false);
        assertEq(poll.representativeOf("HU"), BOB);
        vm.warp(poll.seatOf("HU").termEndsAt);
        vm.expectRevert(abi.encodeWithSelector(Poll.UnknownCountry.selector, bytes2("HU")));
        _nominate(BOB, "HU");
    }

    function testRosterChangesFollowTheCurrentExecutiveRegistry() public {
        uint64 start = uint64(block.timestamp);
        executive.setMinister(ExecutiveTypes.MinistryKind.ForeignAffairs, _wallet(ALICE), ALICE, start, start + 30 days);
        _setCountry(ALICE, "ZW", true);
        _nominate(BOB, "ZW");
        executive.clearMinister(ExecutiveTypes.MinistryKind.ForeignAffairs);
        vm.expectRevert(Poll.NotForeignMinister.selector);
        _setCountry(ALICE, "ZW", false);
        ExecutiveRegistry unrelated = new ExecutiveRegistry(address(new ConstitutionKernel(address(this))));
        kernel.governanceUpdateModule(KernelModuleIds.EXECUTIVE_REGISTRY, address(unrelated));
        vm.expectRevert(Poll.InactiveElections.selector);
        _setCountry(ALICE, "ZW", false);
    }

    function _setCountry(bytes32 person, bytes2 country, bool enabled) private {
        vm.prank(_wallet(person));
        poll.setCountryEnabled(country, enabled);
    }

    function _setStatus(bytes32 person, IdentityTypes.CitizenshipStatus status) private {
        identity.setIdentityRecord(
            person,
            IdentityTypes.IdentityRecordInput(
                keccak256("identity"),
                "",
                IdentityTypes.VerificationStatus.Verified,
                status,
                IdentityTypes.AgeClass.Adult,
                false,
                false
            )
        );
    }

    function _moveWallet(bytes32 person) private {
        identity.setWalletLink(person, _wallet(person), IdentityTypes.WalletLinkStatus.Revoked);
        identity.setWalletLink(person, address(999), IdentityTypes.WalletLinkStatus.Active);
    }

    function _wallet(bytes32 person) private pure returns (address) {
        return address(uint160(100 + uint256(person)));
    }

    function _restrict(bytes32 person, MembershipTypes.Right right) private {
        membership.recordOrder(
            MembershipTypes.OrderInput(
                person,
                person,
                uint16(1) << uint8(right),
                uint64(block.timestamp),
                uint64(block.timestamp + 30 days),
                false
            ),
            keccak256("order")
        );
    }

    function _expectStanding(bytes32 person, bytes2 country) private {
        vm.expectRevert(abi.encodeWithSelector(Poll.AlreadyStanding.selector, bytes2("HU")));
        _nominate(person, country);
    }

    function _threeCandidates() private returns (uint64 id) {
        id = _nominate(ALICE, "HU");
        _nominate(BOB, "HU");
        _nominate(CAROL, "HU");
        vm.warp(poll.election(id).nominationsEnd);
    }

    function _nominate(bytes32 person, bytes2 country) private returns (uint64) {
        vm.prank(_wallet(person));
        return poll.nominate(country);
    }

    function _vote(bytes32 person, uint64 id, uint32 round, bytes32 choice) private {
        vm.prank(_wallet(person));
        poll.vote(id, round, choice);
    }

    function _finishSole(uint64 id) private {
        vm.warp(poll.election(id).nominationsEnd);
        poll.finalize(id, 1);
    }
}
