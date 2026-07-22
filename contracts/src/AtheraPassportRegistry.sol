// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC721/IERC721.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";

/// @title AtheraPassportRegistry
/// @notice MVP registry for issuing one Athera Passport per wallet.
/// @dev WAAX is used automatically as native gas on Athera L1. This contract only
///      handles the passport record and rARX payment/authorization logic.
///
/// Payment modes:
/// - DirectERC20: rARX must be deployed or bridged onto the same chain as this registry.
/// - AuthorizedIssuer: an approved issuer signs after verifying rARX payment/holding elsewhere,
///   such as Avalanche C-Chain, then the passport is issued on Athera.
contract AtheraPassportRegistry {
    using SafeERC20 for IERC20;

    enum PassportStatus {
        None,
        Active,
        Suspended,
        Revoked
    }

    enum PaymentMode {
        DirectERC20,
        AuthorizedIssuer
    }

    enum AvatarKind {
        None,
        URI,
        NFT
    }

    struct Passport {
        uint256 id;
        address account;
        bytes32 proofHash;
        PassportStatus status;
        address issuer;
        uint8 verificationLevel;
        bytes32 nullifierHash;
        uint64 createdAt;
        uint64 updatedAt;
        uint64 expiresAt;
        AvatarKind avatarKind;
        string avatarURI;
        address avatarNFTContract;
        uint256 avatarNFTTokenId;
        uint64 avatarUpdatedAt;
    }

    address public constant DEFAULT_VERIFIER = 0x141a593945004640Fe19857C455d3E7A393a1835;
    uint256 public constant MAX_AVATAR_URI_LENGTH = 256;
    bytes32 public constant AUTHORIZATION_TYPEHASH = keccak256(
        "ATHERA_PASSPORT_RARX_AUTHORIZATION"
    );
    bytes32 public constant AVATAR_UPDATE_AUTHORIZATION_TYPEHASH = keccak256(
        "ATHERA_PASSPORT_AVATAR_UPDATE_AUTHORIZATION"
    );

    address public owner;
    address public immutable rARXToken;
    address public treasury;
    uint256 public passportCreationFee;
    uint256 public verificationTierFee;
    uint256 public avatarUpdateFee;
    uint256 public nextPassportId = 1;
    PaymentMode public paymentMode;

    mapping(address account => uint256 passportId) public passportOf;
    mapping(uint256 passportId => Passport passport) public passports;
    mapping(address issuer => bool active) public issuers;
    mapping(bytes32 authorizationDigest => bool used) public usedAuthorizations;
    mapping(bytes32 nullifierHash => bool used) public usedNullifierHashes;

    event OwnershipTransferred(address indexed previousOwner, address indexed newOwner);
    event TreasuryUpdated(address indexed treasury);
    event PassportCreationFeeUpdated(uint256 passportCreationFee);
    event VerificationTierFeeUpdated(uint256 verificationTierFee);
    event AvatarUpdateFeeUpdated(uint256 avatarUpdateFee);
    event PaymentModeUpdated(PaymentMode paymentMode);
    event IssuerUpdated(address indexed issuer, bool active);
    event PassportCreated(
        uint256 indexed passportId,
        address indexed account,
        bytes32 indexed proofHash,
        address issuer,
        uint8 verificationLevel,
        bytes32 nullifierHash,
        uint64 expiresAt,
        uint256 feePaid,
        PaymentMode paymentMode,
        bytes32 paymentReference
    );
    event ProofHashUpdated(uint256 indexed passportId, bytes32 indexed proofHash);
    event PassportStatusUpdated(uint256 indexed passportId, PassportStatus status);
    event PassportAvatarUpdated(
        uint256 indexed passportId,
        address indexed account,
        AvatarKind avatarKind,
        string avatarURI,
        address avatarNFTContract,
        uint256 avatarNFTTokenId,
        uint256 feePaid,
        bytes32 paymentReference
    );

    error AlreadyHasPassport();
    error AuthorizationAlreadyUsed();
    error AuthorizationExpired();
    error AvatarLockedUntilExpiration();
    error InsufficientAuthorizedAmount();
    error InvalidAddress();
    error InvalidAvatarURI();
    error InvalidPaymentMode();
    error InvalidExpiration();
    error InvalidNullifierHash();
    error InvalidProofHash();
    error InvalidSignature();
    error InvalidStatus();
    error InvalidVerificationLevel();
    error NullifierHashAlreadyUsed();
    error PassportNotFound();
    error Unauthorized();

    modifier onlyOwner() {
        if (msg.sender != owner) revert Unauthorized();
        _;
    }

    constructor(
        address rARXToken_,
        address treasury_,
        uint256 passportCreationFee_,
        uint256 verificationTierFee_,
        uint256 avatarUpdateFee_,
        PaymentMode paymentMode_
    ) {
        if (treasury_ == address(0)) revert InvalidAddress();
        if (paymentMode_ == PaymentMode.DirectERC20 && rARXToken_ == address(0)) {
            revert InvalidAddress();
        }

        owner = msg.sender;
        rARXToken = rARXToken_;
        treasury = treasury_;
        passportCreationFee = passportCreationFee_;
        verificationTierFee = verificationTierFee_;
        avatarUpdateFee = avatarUpdateFee_;
        paymentMode = paymentMode_;
        issuers[DEFAULT_VERIFIER] = true;

        emit OwnershipTransferred(address(0), msg.sender);
        emit TreasuryUpdated(treasury_);
        emit PassportCreationFeeUpdated(passportCreationFee_);
        emit VerificationTierFeeUpdated(verificationTierFee_);
        emit AvatarUpdateFeeUpdated(avatarUpdateFee_);
        emit PaymentModeUpdated(paymentMode_);
        emit IssuerUpdated(DEFAULT_VERIFIER, true);
    }

    function createPassport(
        bytes32 proofHash,
        bytes32 nullifierHash,
        uint8 verificationLevel,
        uint64 expiresAt,
        uint256 deadline,
        bytes calldata verifierSignature
    ) external returns (uint256 passportId) {
        if (paymentMode != PaymentMode.DirectERC20) revert InvalidPaymentMode();
        if (proofHash == bytes32(0)) revert InvalidProofHash();
        if (nullifierHash == bytes32(0)) revert InvalidNullifierHash();
        if (passportOf[msg.sender] != 0) revert AlreadyHasPassport();
        if (usedNullifierHashes[nullifierHash]) revert NullifierHashAlreadyUsed();
        if (verificationLevel == 0) revert InvalidVerificationLevel();
        if (expiresAt <= block.timestamp) revert InvalidExpiration();
        if (block.timestamp > deadline) revert AuthorizationExpired();

        uint256 feePaid = requiredPassportFee();
        address verifier = _consumeVerifierAuthorization(
            msg.sender,
            proofHash,
            nullifierHash,
            feePaid,
            bytes32(0),
            verificationLevel,
            expiresAt,
            deadline,
            verifierSignature
        );

        if (feePaid > 0) {
            IERC20(rARXToken).safeTransferFrom(msg.sender, treasury, feePaid);
        }

        passportId = _issuePassport(
            msg.sender,
            proofHash,
            nullifierHash,
            verifier,
            verificationLevel,
            expiresAt,
            feePaid,
            bytes32(0)
        );
    }

    function createPassportWithAuthorization(
        bytes32 proofHash,
        bytes32 nullifierHash,
        uint256 paidAmount,
        bytes32 paymentReference,
        uint8 verificationLevel,
        uint64 expiresAt,
        uint256 deadline,
        bytes calldata issuerSignature
    ) external returns (uint256 passportId) {
        if (paymentMode != PaymentMode.AuthorizedIssuer) revert InvalidPaymentMode();
        if (proofHash == bytes32(0)) revert InvalidProofHash();
        if (nullifierHash == bytes32(0)) revert InvalidNullifierHash();
        if (passportOf[msg.sender] != 0) revert AlreadyHasPassport();
        if (usedNullifierHashes[nullifierHash]) revert NullifierHashAlreadyUsed();
        if (block.timestamp > deadline) revert AuthorizationExpired();
        if (paidAmount < requiredPassportFee()) revert InsufficientAuthorizedAmount();
        if (verificationLevel == 0) revert InvalidVerificationLevel();
        if (expiresAt <= block.timestamp) revert InvalidExpiration();

        address verifier = _consumeVerifierAuthorization(
            msg.sender,
            proofHash,
            nullifierHash,
            paidAmount,
            paymentReference,
            verificationLevel,
            expiresAt,
            deadline,
            issuerSignature
        );

        passportId = _issuePassport(
            msg.sender,
            proofHash,
            nullifierHash,
            verifier,
            verificationLevel,
            expiresAt,
            paidAmount,
            paymentReference
        );
    }

    function updateProofHash(bytes32 proofHash) external {
        if (proofHash == bytes32(0)) revert InvalidProofHash();

        uint256 passportId = passportOf[msg.sender];
        if (passportId == 0) revert PassportNotFound();

        Passport storage passport = passports[passportId];
        if (passport.status != PassportStatus.Active) revert Unauthorized();

        passport.proofHash = proofHash;
        passport.updatedAt = uint64(block.timestamp);

        emit ProofHashUpdated(passportId, proofHash);
    }

    function setAvatarURI(string calldata avatarURI) external {
        uint256 avatarURILength = bytes(avatarURI).length;
        if (avatarURILength == 0 || avatarURILength > MAX_AVATAR_URI_LENGTH) {
            revert InvalidAvatarURI();
        }

        uint256 passportId = passportOf[msg.sender];
        Passport storage passport = passports[passportId];
        uint256 feePaid = _collectAvatarUpdateFee(passport);

        passport.avatarKind = AvatarKind.URI;
        passport.avatarURI = avatarURI;
        passport.avatarNFTContract = address(0);
        passport.avatarNFTTokenId = 0;
        passport.avatarUpdatedAt = uint64(block.timestamp);
        passport.updatedAt = uint64(block.timestamp);

        emit PassportAvatarUpdated(
            passportId,
            msg.sender,
            AvatarKind.URI,
            avatarURI,
            address(0),
            0,
            feePaid,
            bytes32(0)
        );
    }

    function setAvatarNFT(address nftContract, uint256 tokenId) external {
        if (nftContract == address(0)) revert InvalidAddress();
        if (IERC721(nftContract).ownerOf(tokenId) != msg.sender) revert Unauthorized();

        uint256 passportId = passportOf[msg.sender];
        Passport storage passport = passports[passportId];
        uint256 feePaid = _collectAvatarUpdateFee(passport);

        passport.avatarKind = AvatarKind.NFT;
        passport.avatarURI = "";
        passport.avatarNFTContract = nftContract;
        passport.avatarNFTTokenId = tokenId;
        passport.avatarUpdatedAt = uint64(block.timestamp);
        passport.updatedAt = uint64(block.timestamp);

        emit PassportAvatarUpdated(
            passportId,
            msg.sender,
            AvatarKind.NFT,
            "",
            nftContract,
            tokenId,
            feePaid,
            bytes32(0)
        );
    }

    function setAvatarURIWithAuthorization(
        string calldata avatarURI,
        uint256 paidAmount,
        bytes32 paymentReference,
        uint256 deadline,
        bytes calldata issuerSignature
    ) external {
        uint256 avatarURILength = bytes(avatarURI).length;
        if (avatarURILength == 0 || avatarURILength > MAX_AVATAR_URI_LENGTH) {
            revert InvalidAvatarURI();
        }

        uint256 passportId = passportOf[msg.sender];
        Passport storage passport = passports[passportId];
        uint256 feePaid = _consumeAvatarUpdateAuthorization(
            passport,
            passportId,
            paidAmount,
            paymentReference,
            _avatarURIHash(avatarURI),
            deadline,
            issuerSignature
        );

        passport.avatarKind = AvatarKind.URI;
        passport.avatarURI = avatarURI;
        passport.avatarNFTContract = address(0);
        passport.avatarNFTTokenId = 0;
        passport.avatarUpdatedAt = uint64(block.timestamp);
        passport.updatedAt = uint64(block.timestamp);

        emit PassportAvatarUpdated(
            passportId,
            msg.sender,
            AvatarKind.URI,
            avatarURI,
            address(0),
            0,
            feePaid,
            paymentReference
        );
    }

    function setAvatarNFTWithAuthorization(
        address nftContract,
        uint256 tokenId,
        uint256 paidAmount,
        bytes32 paymentReference,
        uint256 deadline,
        bytes calldata issuerSignature
    ) external {
        if (nftContract == address(0)) revert InvalidAddress();
        if (IERC721(nftContract).ownerOf(tokenId) != msg.sender) revert Unauthorized();

        uint256 passportId = passportOf[msg.sender];
        Passport storage passport = passports[passportId];
        uint256 feePaid = _consumeAvatarUpdateAuthorization(
            passport,
            passportId,
            paidAmount,
            paymentReference,
            _avatarNFTHash(nftContract, tokenId),
            deadline,
            issuerSignature
        );

        passport.avatarKind = AvatarKind.NFT;
        passport.avatarURI = "";
        passport.avatarNFTContract = nftContract;
        passport.avatarNFTTokenId = tokenId;
        passport.avatarUpdatedAt = uint64(block.timestamp);
        passport.updatedAt = uint64(block.timestamp);

        emit PassportAvatarUpdated(
            passportId,
            msg.sender,
            AvatarKind.NFT,
            "",
            nftContract,
            tokenId,
            feePaid,
            paymentReference
        );
    }

    function setPassportStatus(uint256 passportId, PassportStatus status) external onlyOwner {
        Passport storage passport = passports[passportId];
        if (passport.account == address(0)) revert PassportNotFound();
        if (status == PassportStatus.None) revert InvalidStatus();

        passport.status = status;
        passport.updatedAt = uint64(block.timestamp);

        emit PassportStatusUpdated(passportId, status);
    }

    function setIssuer(address issuer, bool active) external onlyOwner {
        if (issuer == address(0)) revert InvalidAddress();
        issuers[issuer] = active;
        emit IssuerUpdated(issuer, active);
    }

    function setTreasury(address treasury_) external onlyOwner {
        if (treasury_ == address(0)) revert InvalidAddress();
        treasury = treasury_;
        emit TreasuryUpdated(treasury_);
    }

    function setPassportCreationFee(uint256 passportCreationFee_) external onlyOwner {
        passportCreationFee = passportCreationFee_;
        emit PassportCreationFeeUpdated(passportCreationFee_);
    }

    function setVerificationTierFee(uint256 verificationTierFee_) external onlyOwner {
        verificationTierFee = verificationTierFee_;
        emit VerificationTierFeeUpdated(verificationTierFee_);
    }

    function setAvatarUpdateFee(uint256 avatarUpdateFee_) external onlyOwner {
        avatarUpdateFee = avatarUpdateFee_;
        emit AvatarUpdateFeeUpdated(avatarUpdateFee_);
    }

    function setPaymentMode(PaymentMode paymentMode_) external onlyOwner {
        if (paymentMode_ == PaymentMode.DirectERC20 && rARXToken == address(0)) {
            revert InvalidAddress();
        }

        paymentMode = paymentMode_;
        emit PaymentModeUpdated(paymentMode_);
    }

    function transferOwnership(address newOwner) external onlyOwner {
        if (newOwner == address(0)) revert InvalidAddress();

        address previousOwner = owner;
        owner = newOwner;

        emit OwnershipTransferred(previousOwner, newOwner);
    }

    function recoverERC20(address token, address to, uint256 amount) external onlyOwner {
        if (token == address(0) || to == address(0)) revert InvalidAddress();
        IERC20(token).safeTransfer(to, amount);
    }

    function isPassportValid(address account) external view returns (bool) {
        uint256 passportId = passportOf[account];
        Passport storage passport = passports[passportId];

        return
            passportId != 0 &&
            passport.status == PassportStatus.Active &&
            passport.expiresAt > block.timestamp;
    }

    function requiredPassportFee() public view returns (uint256) {
        return passportCreationFee + verificationTierFee;
    }

    function avatarFeeDue(address account) external view returns (uint256) {
        uint256 passportId = passportOf[account];
        Passport storage passport = passports[passportId];

        if (passport.account == address(0)) revert PassportNotFound();
        if (passport.avatarKind == AvatarKind.None) return 0;
        return avatarUpdateFee;
    }

    function authorizationDigest(
        address account,
        bytes32 proofHash,
        bytes32 nullifierHash,
        uint256 paidAmount,
        bytes32 paymentReference,
        uint8 verificationLevel,
        uint64 expiresAt,
        uint256 deadline
    ) public view returns (bytes32) {
        return keccak256(
            abi.encode(
                AUTHORIZATION_TYPEHASH,
                block.chainid,
                address(this),
                account,
                proofHash,
                nullifierHash,
                paidAmount,
                paymentReference,
                verificationLevel,
                expiresAt,
                deadline
            )
        );
    }

    function avatarUpdateAuthorizationDigest(
        address account,
        uint256 passportId,
        uint256 paidAmount,
        bytes32 paymentReference,
        bytes32 avatarHash,
        uint256 deadline
    ) public view returns (bytes32) {
        return keccak256(
            abi.encode(
                AVATAR_UPDATE_AUTHORIZATION_TYPEHASH,
                block.chainid,
                address(this),
                account,
                passportId,
                paidAmount,
                paymentReference,
                avatarHash,
                deadline
            )
        );
    }

    function _collectAvatarUpdateFee(
        Passport storage passport
    ) private returns (uint256 feePaid) {
        _validateAvatarUpdate(passport);

        feePaid = _avatarUpdateFeeDue(passport);
        if (feePaid == 0) return 0;
        if (paymentMode != PaymentMode.DirectERC20) revert InvalidPaymentMode();

        IERC20(rARXToken).safeTransferFrom(msg.sender, treasury, feePaid);
    }

    function _consumeAvatarUpdateAuthorization(
        Passport storage passport,
        uint256 passportId,
        uint256 paidAmount,
        bytes32 paymentReference,
        bytes32 avatarHash,
        uint256 deadline,
        bytes calldata issuerSignature
    ) private returns (uint256 feePaid) {
        _validateAvatarUpdate(passport);

        feePaid = _avatarUpdateFeeDue(passport);
        if (feePaid == 0) return 0;
        if (paymentMode != PaymentMode.AuthorizedIssuer) revert InvalidPaymentMode();
        if (block.timestamp > deadline) revert AuthorizationExpired();
        if (paidAmount < feePaid) revert InsufficientAuthorizedAmount();

        bytes32 digest = avatarUpdateAuthorizationDigest(
            msg.sender,
            passportId,
            paidAmount,
            paymentReference,
            avatarHash,
            deadline
        );
        if (usedAuthorizations[digest]) revert AuthorizationAlreadyUsed();

        address signer = ECDSA.recoverCalldata(
            _toEthSignedMessageHash(digest),
            issuerSignature
        );
        if (!issuers[signer]) revert InvalidSignature();

        usedAuthorizations[digest] = true;
        return paidAmount;
    }

    function _consumeVerifierAuthorization(
        address account,
        bytes32 proofHash,
        bytes32 nullifierHash,
        uint256 paidAmount,
        bytes32 paymentReference,
        uint8 verificationLevel,
        uint64 expiresAt,
        uint256 deadline,
        bytes calldata issuerSignature
    ) private returns (address verifier) {
        bytes32 digest = authorizationDigest(
            account,
            proofHash,
            nullifierHash,
            paidAmount,
            paymentReference,
            verificationLevel,
            expiresAt,
            deadline
        );
        if (usedAuthorizations[digest]) revert AuthorizationAlreadyUsed();

        verifier = ECDSA.recoverCalldata(
            _toEthSignedMessageHash(digest),
            issuerSignature
        );
        if (!issuers[verifier]) revert InvalidSignature();

        usedAuthorizations[digest] = true;
    }

    function _avatarUpdateFeeDue(Passport storage passport) private view returns (uint256) {
        if (passport.avatarKind == AvatarKind.None) return 0;
        return avatarUpdateFee;
    }

    function _avatarURIHash(string calldata avatarURI) private pure returns (bytes32) {
        return keccak256(abi.encode(AvatarKind.URI, keccak256(bytes(avatarURI))));
    }

    function _avatarNFTHash(address nftContract, uint256 tokenId) private pure returns (bytes32) {
        return keccak256(abi.encode(AvatarKind.NFT, nftContract, tokenId));
    }

    function _issuePassport(
        address account,
        bytes32 proofHash,
        bytes32 nullifierHash,
        address verifier,
        uint8 verificationLevel,
        uint64 expiresAt,
        uint256 feePaid,
        bytes32 paymentReference
    ) private returns (uint256 passportId) {
        usedNullifierHashes[nullifierHash] = true;

        passportId = nextPassportId++;
        passportOf[account] = passportId;
        passports[passportId] = Passport({
            id: passportId,
            account: account,
            proofHash: proofHash,
            status: PassportStatus.Active,
            issuer: verifier,
            verificationLevel: verificationLevel,
            nullifierHash: nullifierHash,
            createdAt: uint64(block.timestamp),
            updatedAt: uint64(block.timestamp),
            expiresAt: expiresAt,
            avatarKind: AvatarKind.None,
            avatarURI: "",
            avatarNFTContract: address(0),
            avatarNFTTokenId: 0,
            avatarUpdatedAt: 0
        });

        emit PassportCreated(
            passportId,
            account,
            proofHash,
            verifier,
            verificationLevel,
            nullifierHash,
            expiresAt,
            feePaid,
            paymentMode,
            paymentReference
        );
    }

    function _validateAvatarUpdate(Passport storage passport) private view {
        if (passport.account == address(0)) revert PassportNotFound();
        if (passport.status != PassportStatus.Active) revert Unauthorized();
        if (
            passport.avatarKind != AvatarKind.None &&
            passport.expiresAt > block.timestamp
        ) {
            revert AvatarLockedUntilExpiration();
        }
    }

    function _toEthSignedMessageHash(bytes32 messageHash) private pure returns (bytes32) {
        return keccak256(abi.encodePacked("\x19Ethereum Signed Message:\n32", messageHash));
    }
}
