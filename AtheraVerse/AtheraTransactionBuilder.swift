import Foundation
import CryptoSwift
import Web3Core

struct AtheraPreparedTransaction: Identifiable {
    let id = UUID()
    let title: String
    let to: String
    let valueWeiHex: String
    let data: String
    let note: String
}

enum AtheraTransactionBuilder {
    static func makeNativeTransfer(
        to recipient: String,
        amount: String,
        assetSymbol: String = AtheraConstants.nativeSymbol
    ) throws -> AtheraPreparedTransaction {
        guard AtheraAddressValidator.isValidEVMAddress(recipient) else {
            throw TransactionBuilderError.invalidRecipient
        }
        let valueWei = try decimalToBaseUnits(amount, decimals: 18)
        return AtheraPreparedTransaction(
            title: "\(assetSymbol) Transfer Prepared",
            to: recipient,
            valueWeiHex: decimalStringToHex(valueWei),
            data: "0x",
            note: "Unsigned native transfer. Signing/broadcasting requires secp256k1 wallet signing."
        )
    }

    static func makeARXTransfer(to recipient: String, amount: String) throws -> AtheraPreparedTransaction {
        try makeERC20Transfer(
            tokenName: AtheraConstants.arxName,
            tokenSymbol: AtheraConstants.arxSymbol,
            contractAddress: AtheraConstants.arxContractAddress,
            decimals: AtheraConstants.arxDecimals,
            to: recipient,
            amount: amount
        )
    }

    static func makeRARXTransfer(to recipient: String, amount: String) throws -> AtheraPreparedTransaction {
        try makeERC20Transfer(
            tokenName: AtheraConstants.rarxName,
            tokenSymbol: AtheraConstants.rarxSymbol,
            contractAddress: AtheraConstants.rarxContractAddress,
            decimals: AtheraConstants.arxDecimals,
            to: recipient,
            amount: amount
        )
    }

    static func makeERC20Transfer(
        tokenName: String,
        tokenSymbol: String,
        contractAddress: String,
        decimals: Int,
        to recipient: String,
        amount: String
    ) throws -> AtheraPreparedTransaction {
        guard AtheraAddressValidator.isValidEVMAddress(recipient) else {
            throw TransactionBuilderError.invalidRecipient
        }
        let baseUnits = try decimalToBaseUnits(amount, decimals: decimals)
        let calldata = erc20TransferCalldata(to: recipient, baseUnitsDecimal: baseUnits)
        return AtheraPreparedTransaction(
            title: "\(tokenSymbol) Transfer Prepared",
            to: contractAddress,
            valueWeiHex: "0x0",
            data: calldata,
            note: "Unsigned ERC-20 transfer calldata prepared for \(tokenName). Signing/broadcasting requires secp256k1 wallet signing."
        )
    }

    static func makeARXMarketplacePayment(to recipient: String, amount: String, serviceTitle: String) throws -> AtheraPreparedTransaction {
        guard AtheraAddressValidator.isValidEVMAddress(recipient) else {
            throw TransactionBuilderError.invalidRecipient
        }
        let baseUnits = try decimalToBaseUnits(amount, decimals: AtheraConstants.arxDecimals)
        let calldata = erc20TransferCalldata(to: recipient, baseUnitsDecimal: baseUnits)
        return AtheraPreparedTransaction(
            title: "ARX Marketplace Payment",
            to: AtheraConstants.arxContractAddress,
            valueWeiHex: "0x0",
            data: calldata,
            note: "Pays \(amount) ARX for \(serviceTitle). WAAX is only used for the gas fee."
        )
    }

    static func makeARXPurchasePayment(waaxAmount: String, expectedARX: String) throws -> AtheraPreparedTransaction {
        let valueWei = try decimalToBaseUnits(waaxAmount, decimals: 18)
        return AtheraPreparedTransaction(
            title: "Buy ARX",
            to: AtheraConstants.arxSaleWallet,
            valueWeiHex: decimalStringToHex(valueWei),
            data: "0x",
            note: "Pays \(waaxAmount) WAAX to the ARX sale wallet for an expected \(expectedARX) ARX. Delivery requires the configured sale wallet or sale backend to fulfill ARX."
        )
    }

    static func makeMarketplacePostUploadFee(postTitle: String) throws -> AtheraPreparedTransaction {
        let valueWei = try decimalToBaseUnits(AtheraConstants.marketplacePostUploadFeeWAAX, decimals: 18)
        return AtheraPreparedTransaction(
            title: "Marketplace Post Upload Fee",
            to: AtheraConstants.marketplaceEscrowWallet,
            valueWeiHex: decimalStringToHex(valueWei),
            data: "0x",
            note: "Pays \(AtheraConstants.marketplacePostUploadFeeWAAX) WAAX to upload \"\(postTitle)\" to the marketplace. WAAX is used as the gas/upload fee token."
        )
    }

    static func makeFreelanceEscrowCreateMilestone(
        client: String,
        token: String,
        amount: String,
        dueDateUnix: UInt64,
        metadataURI: String
    ) throws -> AtheraPreparedTransaction {
        guard AtheraAddressValidator.isValidEVMAddress(client) else {
            throw TransactionBuilderError.invalidRecipient
        }
        guard AtheraAddressValidator.isValidEVMAddress(token) else {
            throw TransactionBuilderError.invalidToken
        }
        let baseUnits = try decimalToBaseUnits(amount, decimals: AtheraConstants.arxDecimals)
        let data = createMilestoneCalldata(
            client: client,
            token: token,
            amountBaseUnitsDecimal: baseUnits,
            dueDateUnix: dueDateUnix,
            metadataURI: metadataURI
        )
        return AtheraPreparedTransaction(
            title: "Freelance Milestone",
            to: AtheraConstants.freelanceEscrowContractAddress,
            valueWeiHex: "0x0",
            data: data,
            note: "Creates a new milestone escrow for freelancer work. Settlement token is ARX; WAAX is required for network gas."
        )
    }

    static func makeFreelanceEscrowFundMilestone(milestoneID: UInt64) -> AtheraPreparedTransaction {
        AtheraPreparedTransaction(
            title: "Fund Milestone",
            to: AtheraConstants.freelanceEscrowContractAddress,
            valueWeiHex: "0x0",
            data: singleUintCalldata(
                methodID: functionSelector("fundMilestone(uint256)"),
                value: milestoneID
            ),
            note: "Client funds the selected ARX milestone. WAAX is required for network gas."
        )
    }

    static func makeFreelanceEscrowApproveRelease(milestoneID: UInt64) -> AtheraPreparedTransaction {
        AtheraPreparedTransaction(
            title: "Approve Release",
            to: AtheraConstants.freelanceEscrowContractAddress,
            valueWeiHex: "0x0",
            data: singleUintCalldata(
                methodID: functionSelector("approveRelease(uint256)"),
                value: milestoneID
            ),
            note: "Client approves release so freelancer can claim ARX immediately. WAAX is required for network gas."
        )
    }

    static func makeFreelanceEscrowAutoRelease(milestoneID: UInt64) -> AtheraPreparedTransaction {
        AtheraPreparedTransaction(
            title: "Auto Release",
            to: AtheraConstants.freelanceEscrowContractAddress,
            valueWeiHex: "0x0",
            data: singleUintCalldata(
                methodID: functionSelector("autoRelease(uint256)"),
                value: milestoneID
            ),
            note: "Anyone can execute release after due date + grace period."
        )
    }

    static func makeFreelanceEscrowClaim(milestoneID: UInt64) -> AtheraPreparedTransaction {
        AtheraPreparedTransaction(
            title: "Claim Milestone",
            to: AtheraConstants.freelanceEscrowContractAddress,
            valueWeiHex: "0x0",
            data: singleUintCalldata(
                methodID: functionSelector("claim(uint256)"),
                value: milestoneID
            ),
            note: "Freelancer claims ARX milestone payout. WAAX is required for network gas."
        )
    }

    static func makeAtheraPassportCreate(
        authorization: AtheraPassportAuthorization
    ) throws -> AtheraPreparedTransaction {
        guard authorization.registryAddress.caseInsensitiveCompare(AtheraConstants.passportRegistryContractAddress) == .orderedSame else {
            throw TransactionBuilderError.invalidToken
        }
        guard
            isBytes32(authorization.proofHash),
            isBytes32(authorization.nullifierHash),
            isBytes32(authorization.paymentReference),
            authorization.issuerSignature.hasPrefix("0x")
        else {
            throw TransactionBuilderError.invalidPassportAuthorization
        }

        let data = createPassportWithAuthorizationCalldata(authorization: authorization)
        return AtheraPreparedTransaction(
            title: "Create Athera Passport",
            to: AtheraConstants.passportRegistryContractAddress,
            valueWeiHex: "0x0",
            data: data,
            note: "Creates your Athera Passport on-chain using the verifier authorization. rARX is the Passport fee token; WAAX is only used for network gas."
        )
    }

    private static func erc20TransferCalldata(to recipient: String, baseUnitsDecimal: String) -> String {
        let methodID = "0xa9059cbb"
        let cleanAddress = recipient.lowercased().replacingOccurrences(of: "0x", with: "")
        let paddedAddress = String(repeating: "0", count: max(0, 64 - cleanAddress.count)) + cleanAddress
        let amountHex = decimalStringToHex(baseUnitsDecimal).replacingOccurrences(of: "0x", with: "")
        let paddedAmount = String(repeating: "0", count: max(0, 64 - amountHex.count)) + amountHex
        return methodID + paddedAddress + paddedAmount
    }

    private static func createMilestoneCalldata(
        client: String,
        token: String,
        amountBaseUnitsDecimal: String,
        dueDateUnix: UInt64,
        metadataURI: String
    ) -> String {
        let methodID = functionSelector("createMilestone(address,address,uint256,uint64,string)")
        let cleanClient = client.lowercased().replacingOccurrences(of: "0x", with: "")
        let cleanToken = token.lowercased().replacingOccurrences(of: "0x", with: "")
        let clientWord = String(repeating: "0", count: 64 - cleanClient.count) + cleanClient
        let tokenWord = String(repeating: "0", count: 64 - cleanToken.count) + cleanToken

        let amountHex = decimalStringToHex(amountBaseUnitsDecimal).replacingOccurrences(of: "0x", with: "")
        let amountWord = String(repeating: "0", count: 64 - amountHex.count) + amountHex

        let dueHex = String(dueDateUnix, radix: 16)
        let dueWord = String(repeating: "0", count: 64 - dueHex.count) + dueHex

        // 5 args -> dynamic string starts after 5 words = 0xa0
        let metadataOffsetWord = String(repeating: "0", count: 62) + "a0"
        let metadataHex = metadataURI.toHex()
        let lengthHex = String(metadataHex.count / 2, radix: 16)
        let lengthWord = String(repeating: "0", count: 64 - lengthHex.count) + lengthHex
        let paddedMetadata = metadataHex + String(repeating: "0", count: (64 - (metadataHex.count % 64)) % 64)

        return methodID + clientWord + tokenWord + amountWord + dueWord + metadataOffsetWord + lengthWord + paddedMetadata
    }

    private static func singleUintCalldata(methodID: String, value: UInt64) -> String {
        let hex = String(value, radix: 16)
        return methodID + String(repeating: "0", count: 64 - hex.count) + hex
    }

    private static func createPassportWithAuthorizationCalldata(
        authorization: AtheraPassportAuthorization
    ) -> String {
        let methodID = functionSelector("createPassportWithAuthorization(bytes32,bytes32,uint256,bytes32,uint8,uint64,uint256,bytes)")
        let signatureHex = authorization.issuerSignature.stripHexPrefix()
        let signatureLengthHex = String(signatureHex.count / 2, radix: 16)
        let paddedSignature = signatureHex + String(repeating: "0", count: (64 - (signatureHex.count % 64)) % 64)

        return methodID
            + bytes32Word(authorization.proofHash)
            + bytes32Word(authorization.nullifierHash)
            + uintWord(decimalString: authorization.paidAmount)
            + bytes32Word(authorization.paymentReference)
            + uintWord(value: UInt64(authorization.verificationLevel))
            + uintWord(value: UInt64(authorization.expiresAt))
            + uintWord(value: UInt64(authorization.deadline))
            + uintWord(value: 256)
            + uintWord(hex: signatureLengthHex)
            + paddedSignature
    }

    private static func isBytes32(_ value: String) -> Bool {
        let clean = value.stripHexPrefix()
        return clean.count == 64 && clean.allSatisfy { $0.hexDigitValue != nil }
    }

    private static func bytes32Word(_ value: String) -> String {
        value.stripHexPrefix().lowercased()
    }

    private static func uintWord(value: UInt64) -> String {
        uintWord(hex: String(value, radix: 16))
    }

    private static func uintWord(decimalString: String) -> String {
        let hex = decimalStringToHex(decimalString).stripHexPrefix()
        return uintWord(hex: hex)
    }

    private static func uintWord(hex: String) -> String {
        let clean = hex.lowercased().stripHexPrefix()
        return String(repeating: "0", count: max(0, 64 - clean.count)) + clean
    }

    private static func functionSelector(_ signature: String) -> String {
        let bytes = Array(signature.utf8)
        let hash = bytes.sha3(.keccak256)
        let first4 = hash.prefix(4).map { String(format: "%02x", $0) }.joined()
        return "0x" + first4
    }

    private static func decimalToBaseUnits(_ amount: String, decimals: Int) throws -> String {
        let cleaned = amount.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { throw TransactionBuilderError.invalidAmount }
        let parts = cleaned.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count <= 2, parts.allSatisfy({ $0.allSatisfy(\.isNumber) }) else {
            throw TransactionBuilderError.invalidAmount
        }

        let whole = parts.first.map(String.init) ?? "0"
        var fraction = parts.count == 2 ? String(parts[1]) : ""
        guard fraction.count <= decimals else {
            throw TransactionBuilderError.tooManyDecimals
        }
        fraction += String(repeating: "0", count: decimals - fraction.count)

        let combined = (whole + fraction).trimmingLeadingZeros()
        return combined.isEmpty ? "0" : combined
    }

    private static func decimalStringToHex(_ decimal: String) -> String {
        var digits = decimal.compactMap { Int(String($0)) }
        if digits.isEmpty || digits.allSatisfy({ $0 == 0 }) { return "0x0" }

        var hex = ""
        while !digits.isEmpty && !digits.allSatisfy({ $0 == 0 }) {
            var quotient = [Int]()
            var remainder = 0
            for digit in digits {
                let value = remainder * 10 + digit
                let q = value / 16
                remainder = value % 16
                if !quotient.isEmpty || q != 0 {
                    quotient.append(q)
                }
            }
            hex.append(String(remainder, radix: 16))
            digits = quotient
        }
        return "0x" + String(hex.reversed())
    }
}

enum TransactionBuilderError: Error, LocalizedError {
    case invalidRecipient
    case invalidToken
    case invalidAmount
    case tooManyDecimals
    case invalidPassportAuthorization

    var errorDescription: String? {
        switch self {
        case .invalidRecipient:
            return "Enter a valid 0x recipient address."
        case .invalidToken:
            return "Enter a valid 0x token address."
        case .invalidAmount:
            return "Enter a valid token amount."
        case .tooManyDecimals:
            return "Amount has too many decimal places."
        case .invalidPassportAuthorization:
            return "Passport authorization payload is invalid or expired."
        }
    }
}

private extension String {
    func toHex() -> String {
        utf8.map { String(format: "%02x", $0) }.joined()
    }
}
