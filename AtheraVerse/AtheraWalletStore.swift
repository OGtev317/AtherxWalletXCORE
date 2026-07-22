import Foundation
import Combine
import Security
import CryptoSwift
import Web3Core

struct AtheraGeneratedWallet {
    let address: String
    let secret: String
}

enum AtheraWalletFactory {
    static func makeWallet() throws -> AtheraGeneratedWallet {
        var privateKeyBytes = [UInt8](repeating: 0, count: 32)
        let status = SecRandomCopyBytes(kSecRandomDefault, privateKeyBytes.count, &privateKeyBytes)
        guard status == errSecSuccess else {
            throw WalletStoreError.keychainSaveFailed
        }

        let privateKey = Data(privateKeyBytes)
        guard
            let publicKey = Utilities.privateToPublic(privateKey),
            let address = Utilities.publicToAddressString(publicKey)
        else {
            throw WalletStoreError.keychainSaveFailed
        }

        return AtheraGeneratedWallet(address: address, secret: "0x" + privateKey.toHexString())
    }
}

@MainActor
final class AtheraWalletStore: ObservableObject {
    @Published private(set) var savedAddress: String?
    @Published private(set) var hasSavedSecret = false
    @Published private(set) var hasThirdwebSession = false
    @Published private(set) var authMode: WalletAuthMode = .selfCustody

    private let addressKey = "athera.wallet.address"
    private let secretKey = "athera.wallet.secret"
    private let thirdwebTokenKey = "athera.wallet.thirdweb.token"
    private let authModeKey = "athera.wallet.auth.mode"

    init() {
        savedAddress = UserDefaults.standard.string(forKey: addressKey)
        hasSavedSecret = KeychainStore.exists(service: secretKey)
        hasThirdwebSession = KeychainStore.exists(service: thirdwebTokenKey)
        if let raw = UserDefaults.standard.string(forKey: authModeKey), let mode = WalletAuthMode(rawValue: raw) {
            authMode = mode
        } else if hasThirdwebSession, !hasSavedSecret {
            authMode = .thirdwebEmbedded
        } else {
            authMode = .selfCustody
        }
    }

    var hasPersistentWalletSession: Bool {
        guard
            let savedAddress,
            AtheraAddressValidator.isValidEVMAddress(savedAddress.trimmingCharacters(in: .whitespacesAndNewlines))
        else {
            return false
        }
        return hasSavedSecret || hasThirdwebSession
    }

    func saveImportedWallet(address: String, secret: String) throws {
        let normalizedAddress = address.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedSecret = secret.trimmingCharacters(in: .whitespacesAndNewlines)

        guard AtheraAddressValidator.isValidEVMAddress(normalizedAddress) else {
            throw WalletStoreError.invalidAddress
        }
        guard !normalizedSecret.isEmpty else {
            throw WalletStoreError.emptySecret
        }

        try KeychainStore.save(normalizedSecret, service: secretKey)
        KeychainStore.delete(service: thirdwebTokenKey)
        UserDefaults.standard.set(normalizedAddress, forKey: addressKey)
        UserDefaults.standard.set(WalletAuthMode.selfCustody.rawValue, forKey: authModeKey)
        savedAddress = normalizedAddress
        hasSavedSecret = true
        hasThirdwebSession = false
        authMode = .selfCustody
    }

    func saveThirdwebWallet(address: String, authToken: String) throws {
        let normalizedAddress = address.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedToken = authToken.trimmingCharacters(in: .whitespacesAndNewlines)

        guard AtheraAddressValidator.isValidEVMAddress(normalizedAddress) else {
            throw WalletStoreError.invalidAddress
        }
        guard !normalizedToken.isEmpty else {
            throw WalletStoreError.emptyAuthToken
        }

        try KeychainStore.save(normalizedToken, service: thirdwebTokenKey)
        KeychainStore.delete(service: secretKey)
        UserDefaults.standard.set(normalizedAddress, forKey: addressKey)
        UserDefaults.standard.set(WalletAuthMode.thirdwebEmbedded.rawValue, forKey: authModeKey)
        savedAddress = normalizedAddress
        hasSavedSecret = false
        hasThirdwebSession = true
        authMode = .thirdwebEmbedded
    }

    func clearWallet() {
        KeychainStore.delete(service: secretKey)
        KeychainStore.delete(service: thirdwebTokenKey)
        UserDefaults.standard.removeObject(forKey: addressKey)
        UserDefaults.standard.removeObject(forKey: authModeKey)
        savedAddress = nil
        hasSavedSecret = false
        hasThirdwebSession = false
        authMode = .selfCustody
    }

    func loadSecret() throws -> String {
        try KeychainStore.load(service: secretKey)
    }

    func loadThirdwebToken() throws -> String {
        try KeychainStore.load(service: thirdwebTokenKey)
    }

    func createAndSaveWalletIfNeeded() throws -> String {
        if hasPersistentWalletSession, let savedAddress {
            return savedAddress
        }

        let generated = try AtheraWalletFactory.makeWallet()
        try saveImportedWallet(address: generated.address, secret: generated.secret)
        return generated.address
    }
}

enum WalletStoreError: Error, LocalizedError {
    case invalidAddress
    case emptySecret
    case emptyAuthToken
    case keychainSaveFailed

    var errorDescription: String? {
        switch self {
        case .invalidAddress:
            return "Enter a valid 0x EVM wallet address."
        case .emptySecret:
            return "Enter a private key or recovery phrase."
        case .emptyAuthToken:
            return "Thirdweb session token is missing."
        case .keychainSaveFailed:
            return "Could not save wallet in iOS Keychain."
        }
    }
}

enum WalletAuthMode: String {
    case selfCustody
    case thirdwebEmbedded

    var badgeTitle: String {
        switch self {
        case .selfCustody:
            return "Self-Custody"
        case .thirdwebEmbedded:
            return "Easy Sign In"
        }
    }
}

enum AtheraAddressValidator {
    static func isValidEVMAddress(_ address: String) -> Bool {
        let pattern = "^0x[a-fA-F0-9]{40}$"
        return address.range(of: pattern, options: .regularExpression) != nil
    }
}

enum KeychainStore {
    private static let account = "default"

    static func save(_ value: String, service: String) throws {
        guard let data = value.data(using: .utf8) else {
            throw WalletStoreError.keychainSaveFailed
        }

        let primaryStatus = add(valueData: data, service: service, accessible: kSecAttrAccessibleWhenUnlockedThisDeviceOnly)
        if primaryStatus == errSecSuccess {
            return
        }

        // Some runtimes reject ThisDeviceOnly for simulator/testing profiles; retry with standard accessibility.
        let fallbackStatus = add(valueData: data, service: service, accessible: kSecAttrAccessibleWhenUnlocked)
        guard fallbackStatus == errSecSuccess else {
            throw WalletStoreError.keychainSaveFailed
        }
    }

    static func exists(service: String) -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: false,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        return SecItemCopyMatching(query as CFDictionary, nil) == errSecSuccess
    }

    static func load(service: String) throws -> String {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data, let value = String(data: data, encoding: .utf8) else {
            throw WalletStoreError.emptySecret
        }
        return value
    }

    static func delete(service: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }

    @discardableResult
    private static func add(valueData: Data, service: String, accessible: CFString) -> OSStatus {
        let addQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrAccessible as String: accessible,
            kSecValueData as String: valueData
        ]

        let status = SecItemAdd(addQuery as CFDictionary, nil)
        if status == errSecDuplicateItem {
            let matchQuery: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: service,
                kSecAttrAccount as String: account
            ]
            let attributesToUpdate: [String: Any] = [
                kSecValueData as String: valueData,
                kSecAttrAccessible as String: accessible
            ]
            return SecItemUpdate(matchQuery as CFDictionary, attributesToUpdate as CFDictionary)
        }

        return status
    }
}
