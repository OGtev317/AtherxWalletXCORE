// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

interface IAtheraPassportRegistry {
    function passportOf(address account) external view returns (uint256 passportId);
    function isPassportValid(address account) external view returns (bool);
}

/// @title AtheraPhysicalCardRegistry
/// @notice Companion registry that binds physical Athera ID cards to Athera Passports.
/// @dev Store only card hashes on-chain. Do not store printed card IDs, NFC secrets,
///      private keys, legal identity data, or reusable auth tokens.
contract AtheraPhysicalCardRegistry {
    enum CardStatus {
        None,
        Active,
        Suspended,
        Revoked,
        Lost
    }

    struct PhysicalCard {
        bytes32 cardHash;
        uint256 passportId;
        address account;
        CardStatus status;
        address issuer;
        uint64 issuedAt;
        uint64 updatedAt;
    }

    address public owner;
    IAtheraPassportRegistry public immutable passportRegistry;

    mapping(address operator => bool active) public operators;
    mapping(bytes32 cardHash => PhysicalCard card) public cards;
    mapping(uint256 passportId => bytes32 cardHash) public cardOfPassport;
    mapping(address account => bytes32 cardHash) public cardOfAccount;

    event OwnershipTransferred(address indexed previousOwner, address indexed newOwner);
    event OperatorUpdated(address indexed operator, bool active);
    event PhysicalCardBound(
        bytes32 indexed cardHash,
        uint256 indexed passportId,
        address indexed account,
        address issuer
    );
    event PhysicalCardReplaced(
        bytes32 indexed previousCardHash,
        bytes32 indexed newCardHash,
        uint256 indexed passportId,
        address account,
        address issuer
    );
    event PhysicalCardStatusUpdated(
        bytes32 indexed cardHash,
        uint256 indexed passportId,
        address indexed account,
        CardStatus status
    );

    error AlreadyBound();
    error CardNotFound();
    error InvalidAddress();
    error InvalidCardHash();
    error InvalidPassport();
    error InvalidStatus();
    error Unauthorized();

    modifier onlyOwner() {
        if (msg.sender != owner) revert Unauthorized();
        _;
    }

    modifier onlyOperator() {
        if (msg.sender != owner && !operators[msg.sender]) revert Unauthorized();
        _;
    }

    constructor(address passportRegistry_) {
        if (passportRegistry_ == address(0)) revert InvalidAddress();

        owner = msg.sender;
        passportRegistry = IAtheraPassportRegistry(passportRegistry_);

        emit OwnershipTransferred(address(0), msg.sender);
    }

    function bindPhysicalCard(address account, bytes32 cardHash) external onlyOperator {
        if (account == address(0)) revert InvalidAddress();
        if (cardHash == bytes32(0)) revert InvalidCardHash();
        if (cards[cardHash].account != address(0)) revert AlreadyBound();

        uint256 passportId = passportRegistry.passportOf(account);
        if (passportId == 0) revert InvalidPassport();
        if (cardOfPassport[passportId] != bytes32(0)) revert AlreadyBound();

        _bindCard(account, passportId, cardHash);

        emit PhysicalCardBound(cardHash, passportId, account, msg.sender);
    }

    function replacePhysicalCard(address account, bytes32 newCardHash) external onlyOperator {
        if (account == address(0)) revert InvalidAddress();
        if (newCardHash == bytes32(0)) revert InvalidCardHash();
        if (cards[newCardHash].account != address(0)) revert AlreadyBound();

        uint256 passportId = passportRegistry.passportOf(account);
        if (passportId == 0) revert InvalidPassport();

        bytes32 previousCardHash = cardOfPassport[passportId];
        if (previousCardHash == bytes32(0)) revert CardNotFound();

        PhysicalCard storage previousCard = cards[previousCardHash];
        previousCard.status = CardStatus.Revoked;
        previousCard.updatedAt = uint64(block.timestamp);

        _bindCard(account, passportId, newCardHash);

        emit PhysicalCardStatusUpdated(previousCardHash, passportId, account, CardStatus.Revoked);
        emit PhysicalCardReplaced(previousCardHash, newCardHash, passportId, account, msg.sender);
    }

    function setPhysicalCardStatus(bytes32 cardHash, CardStatus status) external onlyOperator {
        if (status == CardStatus.None) revert InvalidStatus();

        PhysicalCard storage card = cards[cardHash];
        if (card.account == address(0)) revert CardNotFound();

        card.status = status;
        card.updatedAt = uint64(block.timestamp);

        emit PhysicalCardStatusUpdated(cardHash, card.passportId, card.account, status);
    }

    function setOperator(address operator, bool active) external onlyOwner {
        if (operator == address(0)) revert InvalidAddress();
        operators[operator] = active;
        emit OperatorUpdated(operator, active);
    }

    function transferOwnership(address newOwner) external onlyOwner {
        if (newOwner == address(0)) revert InvalidAddress();

        address previousOwner = owner;
        owner = newOwner;

        emit OwnershipTransferred(previousOwner, newOwner);
    }

    function isPhysicalCardValid(bytes32 cardHash) external view returns (bool) {
        PhysicalCard storage card = cards[cardHash];

        return
            card.account != address(0) &&
            card.status == CardStatus.Active &&
            passportRegistry.isPassportValid(card.account);
    }

    function physicalCardStatus(bytes32 cardHash) external view returns (CardStatus) {
        return cards[cardHash].status;
    }

    function _bindCard(address account, uint256 passportId, bytes32 cardHash) private {
        cards[cardHash] = PhysicalCard({
            cardHash: cardHash,
            passportId: passportId,
            account: account,
            status: CardStatus.Active,
            issuer: msg.sender,
            issuedAt: uint64(block.timestamp),
            updatedAt: uint64(block.timestamp)
        });

        cardOfPassport[passportId] = cardHash;
        cardOfAccount[account] = cardHash;
    }
}
