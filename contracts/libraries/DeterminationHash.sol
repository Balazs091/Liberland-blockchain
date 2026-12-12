// SPDX-License-Identifier: MIT
pragma solidity 0.9.0;

/// @title DeterminationHash
/// @notice Computes an EIP-712 struct hash for a decision and its intended effect.
/// @dev Issuers must supply the EIP-712 domain (chain ID, verifying contract, name and version),
///      authenticate the decision and validate its effect. Hashing alone grants no permission.
library DeterminationHash {
    /// @dev No legal kind values or thresholds are assigned here. decisionType must identify a closed typed effect.
    struct Context {
        bytes32 matterId;
        bytes32 subjectCommitment;
        bytes32 rulesVersion;
        bytes32 decisionType;
        bytes32 effectHash;
        bytes32 expectedStateHash;
        address issuer;
        address writer;
        uint256 nonce;
        uint64 bodyEpoch;
        uint64 rosterRevision;
        uint32 revision;
        uint8 stage;
    }

    bytes32 internal constant CONTEXT_TYPEHASH = keccak256(
        "Determination(bytes32 matterId,bytes32 subjectCommitment,bytes32 rulesVersion,bytes32 decisionType,bytes32 effectHash,bytes32 expectedStateHash,address issuer,address writer,uint256 nonce,uint64 bodyEpoch,uint64 rosterRevision,uint32 revision,uint8 stage)"
    );

    /// @notice Hashes the complete context before domain separation.
    /// @dev All fields have static types, so ABI encoding the tuple matches encoding its fields in order.
    ///      Bind expectedStateHash only to relevant state so unrelated writes cannot invalidate an approval.
    /// @param context The exact issuer/writer, case revision, effect and relevant-state commitment.
    /// @return structHash The commitment to the complete typed context.
    function hashStruct(Context memory context) internal pure returns (bytes32 structHash) {
        return keccak256(abi.encode(CONTEXT_TYPEHASH, context));
    }
}
