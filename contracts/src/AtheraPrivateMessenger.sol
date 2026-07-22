// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";

/// @title AtheraPrivateMessenger
/// @notice Event-based encrypted messaging transport for Athera wallets.
/// @dev This contract never receives plaintext. Wallets encrypt/decrypt locally.
contract AtheraPrivateMessenger {
    using ECDSA for bytes32;

    uint256 public constant MAX_PUBLIC_KEY_BYTES = 160;
    uint256 public constant MAX_ENVELOPE_BYTES = 4096;
    uint256 public constant MAX_CIPHERTEXT_BYTES = 32768;

    bytes32 public constant KEY_BINDING_TYPEHASH = keccak256(
        "AtheraPrivateMessengerKeyBinding(address wallet,bytes32 messagingKeyHash,bytes32 scanKeyHash,uint64 keyVersion,uint256 chainId,address contractAddress)"
    );

    struct MessagingKey {
        bytes messagingPublicKey;
        bytes scanPublicKey;
        uint64 version;
        uint64 updatedAt;
        bytes32 messagingKeyHash;
        bytes32 scanKeyHash;
    }

    address public owner;
    uint256 public minMessageFee;
    uint256 public nextMessageNonce = 1;

    mapping(address wallet => MessagingKey key) private messagingKeys;
    mapping(address wallet => uint256 minFee) public walletMinMessageFee;
    mapping(bytes32 nullifier => bool used) public usedNullifiers;

    event OwnershipTransferred(address indexed previousOwner, address indexed newOwner);
    event DefaultMinMessageFeeUpdated(uint256 minMessageFee);
    event WalletMinMessageFeeUpdated(address indexed wallet, uint256 minMessageFee);
    event MessagingKeyRegistered(
        address indexed wallet,
        uint64 indexed keyVersion,
        bytes32 indexed messagingKeyHash,
        bytes32 scanKeyHash,
        bytes messagingPublicKey,
        bytes scanPublicKey
    );
    event PrivateMessagePosted(
        bytes32 indexed inboxTag,
        bytes32 indexed threadId,
        bytes32 indexed messageId,
        bytes32 contentHash,
        bytes encryptedEnvelope,
        bytes ciphertext,
        uint256 feePaid,
        uint64 sentAt
    );
    event DirectEncryptedMessagePosted(
        address indexed from,
        address indexed to,
        bytes32 indexed threadId,
        bytes32 messageId,
        bytes32 contentHash,
        uint64 recipientKeyVersion,
        bytes encryptedEnvelope,
        bytes ciphertext,
        uint256 feePaid,
        uint64 sentAt
    );
    event EncryptedReceiptPosted(
        bytes32 indexed inboxTag,
        bytes32 indexed messageId,
        bytes32 indexed receiptId,
        bytes encryptedReceipt,
        uint64 sentAt
    );

    error EmptyCiphertext();
    error EmptyInboxTag();
    error EmptyKey();
    error FeeTooLow();
    error InvalidAddress();
    error InvalidKeyBindingSignature();
    error InvalidLength();
    error NullifierAlreadyUsed();
    error RecipientMissingKey();
    error Unauthorized();

    modifier onlyOwner() {
        if (msg.sender != owner) revert Unauthorized();
        _;
    }

    constructor(uint256 minMessageFee_) {
        owner = msg.sender;
        minMessageFee = minMessageFee_;

        emit OwnershipTransferred(address(0), msg.sender);
        emit DefaultMinMessageFeeUpdated(minMessageFee_);
    }

    function getMessagingKey(address wallet) external view returns (MessagingKey memory) {
        return messagingKeys[wallet];
    }

    function registerMessagingKey(
        bytes calldata messagingPublicKey,
        bytes calldata scanPublicKey,
        uint64 keyVersion
    ) external {
        _registerMessagingKey(msg.sender, messagingPublicKey, scanPublicKey, keyVersion);
    }

    function registerMessagingKeyWithSignature(
        address wallet,
        bytes calldata messagingPublicKey,
        bytes calldata scanPublicKey,
        uint64 keyVersion,
        bytes calldata walletSignature
    ) external {
        if (wallet == address(0)) revert InvalidAddress();

        bytes32 digest = keyBindingDigest(
            wallet,
            keccak256(messagingPublicKey),
            keccak256(scanPublicKey),
            keyVersion
        );
        address signer = digest.recover(walletSignature);
        if (signer != wallet) revert InvalidKeyBindingSignature();

        _registerMessagingKey(wallet, messagingPublicKey, scanPublicKey, keyVersion);
    }

    function setDefaultMinMessageFee(uint256 fee) external onlyOwner {
        minMessageFee = fee;
        emit DefaultMinMessageFeeUpdated(fee);
    }

    function setWalletMinMessageFee(uint256 fee) external {
        walletMinMessageFee[msg.sender] = fee;
        emit WalletMinMessageFeeUpdated(msg.sender, fee);
    }

    /// @notice Lower-privacy MVP path. Sender/recipient are public, plaintext is not.
    function sendDirectEncryptedMessage(
        address to,
        bytes32 threadId,
        bytes calldata encryptedEnvelope,
        bytes calldata ciphertext
    ) external payable returns (bytes32 messageId) {
        if (to == address(0)) revert InvalidAddress();
        MessagingKey storage recipientKey = messagingKeys[to];
        if (recipientKey.version == 0) revert RecipientMissingKey();
        _validatePayload(encryptedEnvelope, ciphertext);
        _requireFee(_requiredFee(to));

        bytes32 contentHash = keccak256(abi.encodePacked(encryptedEnvelope, ciphertext));
        messageId = _nextMessageId(
            keccak256(abi.encodePacked("DIRECT", msg.sender, to, threadId, contentHash))
        );

        emit DirectEncryptedMessagePosted(
            msg.sender,
            to,
            threadId,
            messageId,
            contentHash,
            recipientKey.version,
            encryptedEnvelope,
            ciphertext,
            msg.value,
            uint64(block.timestamp)
        );
    }

    /// @notice Privacy path. Recipient and real sender are hidden in the encrypted envelope.
    /// @dev If sender privacy matters, submit this through a relayer.
    function postPrivateMessage(
        bytes32 inboxTag,
        bytes32 threadId,
        bytes32 nullifier,
        bytes calldata encryptedEnvelope,
        bytes calldata ciphertext
    ) external payable returns (bytes32 messageId) {
        if (inboxTag == bytes32(0)) revert EmptyInboxTag();
        if (nullifier != bytes32(0)) {
            if (usedNullifiers[nullifier]) revert NullifierAlreadyUsed();
            usedNullifiers[nullifier] = true;
        }
        _validatePayload(encryptedEnvelope, ciphertext);
        _requireFee(minMessageFee);

        bytes32 contentHash = keccak256(abi.encodePacked(encryptedEnvelope, ciphertext));
        messageId = _nextMessageId(
            keccak256(abi.encodePacked("PRIVATE", inboxTag, threadId, nullifier, contentHash))
        );

        emit PrivateMessagePosted(
            inboxTag,
            threadId,
            messageId,
            contentHash,
            encryptedEnvelope,
            ciphertext,
            msg.value,
            uint64(block.timestamp)
        );
    }

    function postEncryptedReceipt(
        bytes32 inboxTag,
        bytes32 messageId,
        bytes calldata encryptedReceipt
    ) external returns (bytes32 receiptId) {
        if (inboxTag == bytes32(0)) revert EmptyInboxTag();
        if (encryptedReceipt.length == 0 || encryptedReceipt.length > MAX_ENVELOPE_BYTES) {
            revert InvalidLength();
        }

        receiptId = keccak256(
            abi.encodePacked(block.chainid, address(this), msg.sender, messageId, encryptedReceipt)
        );

        emit EncryptedReceiptPosted(
            inboxTag,
            messageId,
            receiptId,
            encryptedReceipt,
            uint64(block.timestamp)
        );
    }

    function withdraw(address payable to) external onlyOwner {
        if (to == address(0)) revert InvalidAddress();
        to.transfer(address(this).balance);
    }

    function keyBindingDigest(
        address wallet,
        bytes32 messagingKeyHash,
        bytes32 scanKeyHash,
        uint64 keyVersion
    ) public view returns (bytes32) {
        return keccak256(
            abi.encodePacked(
                "\x19Ethereum Signed Message:\n32",
                keccak256(
                    abi.encode(
                        KEY_BINDING_TYPEHASH,
                        wallet,
                        messagingKeyHash,
                        scanKeyHash,
                        keyVersion,
                        block.chainid,
                        address(this)
                    )
                )
            )
        );
    }

    function _registerMessagingKey(
        address wallet,
        bytes calldata messagingPublicKey,
        bytes calldata scanPublicKey,
        uint64 keyVersion
    ) internal {
        if (wallet == address(0)) revert InvalidAddress();
        if (messagingPublicKey.length == 0 || scanPublicKey.length == 0) revert EmptyKey();
        if (
            messagingPublicKey.length > MAX_PUBLIC_KEY_BYTES ||
            scanPublicKey.length > MAX_PUBLIC_KEY_BYTES ||
            keyVersion == 0
        ) {
            revert InvalidLength();
        }

        bytes32 messagingKeyHash = keccak256(messagingPublicKey);
        bytes32 scanKeyHash = keccak256(scanPublicKey);

        messagingKeys[wallet] = MessagingKey({
            messagingPublicKey: messagingPublicKey,
            scanPublicKey: scanPublicKey,
            version: keyVersion,
            updatedAt: uint64(block.timestamp),
            messagingKeyHash: messagingKeyHash,
            scanKeyHash: scanKeyHash
        });

        emit MessagingKeyRegistered(
            wallet,
            keyVersion,
            messagingKeyHash,
            scanKeyHash,
            messagingPublicKey,
            scanPublicKey
        );
    }

    function _validatePayload(bytes calldata encryptedEnvelope, bytes calldata ciphertext) internal pure {
        if (ciphertext.length == 0) revert EmptyCiphertext();
        if (encryptedEnvelope.length > MAX_ENVELOPE_BYTES || ciphertext.length > MAX_CIPHERTEXT_BYTES) {
            revert InvalidLength();
        }
    }

    function _requiredFee(address to) internal view returns (uint256) {
        uint256 walletFee = walletMinMessageFee[to];
        return walletFee > minMessageFee ? walletFee : minMessageFee;
    }

    function _requireFee(uint256 requiredFee) internal view {
        if (msg.value < requiredFee) revert FeeTooLow();
    }

    function _nextMessageId(bytes32 seed) internal returns (bytes32) {
        uint256 nonce = nextMessageNonce++;
        return keccak256(abi.encodePacked(block.chainid, address(this), nonce, seed));
    }
}
