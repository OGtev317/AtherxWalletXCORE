import Foundation

struct AtheraPassportRecord: Equatable {
    let id: String
    let wallet: String
    let status: String
    let verificationLevel: String
    let createdAt: String
    let expirationDate: String
    let avatarStatus: String
    let issuer: String
    let proofHash: String
}

enum AtheraPassportRegistryReaderError: Error, LocalizedError {
    case invalidWallet
    case noPassport
    case invalidRegistryResponse

    var errorDescription: String? {
        switch self {
        case .invalidWallet:
            return "Import or connect a valid wallet before checking Passport status."
        case .noPassport:
            return "No Athera Passport was found for this wallet."
        case .invalidRegistryResponse:
            return "Athera Passport registry returned an invalid response."
        }
    }
}

struct AtheraPassportRegistryReader {
    private let rpcService: AtheraRPCService

    init(rpcService: AtheraRPCService? = nil) throws {
        self.rpcService = try rpcService ?? AtheraRPCService()
    }

    func fetchPassport(wallet: String) async throws -> AtheraPassportRecord {
        guard AtheraAddressValidator.isValidEVMAddress(wallet) else {
            throw AtheraPassportRegistryReaderError.invalidWallet
        }

        let passportIDHex = try await rpcService.ethCall(
            to: AtheraConstants.passportRegistryContractAddress,
            data: Self.passportOfCalldata(wallet: wallet)
        )
        let passportID = Self.uint256(passportIDHex)
        guard passportID > 0 else {
            throw AtheraPassportRegistryReaderError.noPassport
        }

        let passportHex = try await rpcService.ethCall(
            to: AtheraConstants.passportRegistryContractAddress,
            data: Self.passportsCalldata(passportID: passportID)
        )
        return try Self.decodePassport(hex: passportHex, fallbackID: passportID)
    }

    private static func passportOfCalldata(wallet: String) -> String {
        "0x5d1c2634" + paddedAddress(wallet)
    }

    private static func passportsCalldata(passportID: UInt64) -> String {
        "0xcb22f5fd" + paddedUInt256(passportID)
    }

    private static func decodePassport(hex: String, fallbackID: UInt64) throws -> AtheraPassportRecord {
        let words = splitWords(hex)
        guard words.count >= 15 else {
            throw AtheraPassportRegistryReaderError.invalidRegistryResponse
        }

        let id = uint256Word(words[0])
        let account = addressWord(words[1])
        let proofHash = "0x" + words[2]
        let statusValue = uint8Word(words[3])
        let issuer = addressWord(words[4])
        let verificationLevel = uint8Word(words[5])
        let createdAt = uint64Word(words[7])
        let expiresAt = uint64Word(words[9])
        let avatarKind = uint8Word(words[10])
        let nftContract = addressWord(words[12])
        let nftTokenID = uint256Word(words[13])

        return AtheraPassportRecord(
            id: String(id == 0 ? fallbackID : id),
            wallet: account,
            status: passportStatus(statusValue),
            verificationLevel: "Level \(verificationLevel)",
            createdAt: dateString(createdAt),
            expirationDate: dateString(expiresAt),
            avatarStatus: avatarStatus(kind: avatarKind, nftContract: nftContract, nftTokenID: nftTokenID),
            issuer: issuer,
            proofHash: proofHash
        )
    }

    private static func splitWords(_ hex: String) -> [String] {
        let clean = hex.lowercased().replacingOccurrences(of: "0x", with: "")
        guard clean.count >= 64 else { return [] }
        var words = [String]()
        var index = clean.startIndex
        while index < clean.endIndex {
            let next = clean.index(index, offsetBy: 64, limitedBy: clean.endIndex) ?? clean.endIndex
            let word = String(clean[index..<next])
            if word.count == 64 {
                words.append(word)
            }
            index = next
        }
        return words
    }

    private static func paddedAddress(_ address: String) -> String {
        let clean = address.lowercased().replacingOccurrences(of: "0x", with: "")
        return String(repeating: "0", count: max(0, 64 - clean.count)) + clean
    }

    private static func paddedUInt256(_ value: UInt64) -> String {
        let hex = String(value, radix: 16)
        return String(repeating: "0", count: max(0, 64 - hex.count)) + hex
    }

    private static func uint256(_ hex: String) -> UInt64 {
        let clean = hex.lowercased().replacingOccurrences(of: "0x", with: "")
        return UInt64(clean.suffix(16), radix: 16) ?? 0
    }

    private static func uint256Word(_ word: String) -> UInt64 {
        UInt64(word.suffix(16), radix: 16) ?? 0
    }

    private static func uint64Word(_ word: String) -> UInt64 {
        UInt64(word.suffix(16), radix: 16) ?? 0
    }

    private static func uint8Word(_ word: String) -> UInt8 {
        UInt8(word.suffix(2), radix: 16) ?? 0
    }

    private static func addressWord(_ word: String) -> String {
        "0x" + String(word.suffix(40))
    }

    private static func passportStatus(_ value: UInt8) -> String {
        switch value {
        case 1:
            return "Active"
        case 2:
            return "Suspended"
        case 3:
            return "Revoked"
        default:
            return "None"
        }
    }

    private static func avatarStatus(kind: UInt8, nftContract: String, nftTokenID: UInt64) -> String {
        switch kind {
        case 1:
            return "URI avatar set"
        case 2:
            return "NFT \(nftContract)#\(nftTokenID)"
        default:
            return "No avatar set"
        }
    }

    private static func dateString(_ unixSeconds: UInt64) -> String {
        guard unixSeconds > 0 else { return "Not set" }
        let date = Date(timeIntervalSince1970: TimeInterval(unixSeconds))
        return DateFormatter.atheraPassportDate.string(from: date)
    }
}

private extension DateFormatter {
    static let atheraPassportDate: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()
}
