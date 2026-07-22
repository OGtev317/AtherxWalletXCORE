import Foundation
import BigInt
import CryptoSwift
import Web3Core

struct AtheraSendPreview {
    let nonce: String
    let gasPrice: String
    let estimatedGas: String
}

struct AtheraSendResult {
    let transactionHash: String
}

enum AtheraSendError: Error, LocalizedError {
    case missingWalletSecret
    case unsupportedSecret
    case invalidPrivateKey
    case privateKeyWalletMismatch(expected: String, actual: String)
    case invalidSignedTransaction
    case invalidTransactionField

    var errorDescription: String? {
        switch self {
        case .missingWalletSecret:
            return "Import a wallet before sending."
        case .unsupportedSecret:
            return "Sending currently requires a 64-character EVM private key. Recovery phrase signing should be added with an HD wallet derivation flow."
        case .invalidPrivateKey:
            return "Enter a valid 32-byte EVM private key."
        case .privateKeyWalletMismatch(let expected, let actual):
            return "Imported private key belongs to \(actual), but the active wallet is \(expected)."
        case .invalidSignedTransaction:
            return "Signed transaction is invalid."
        case .invalidTransactionField:
            return "Could not build a valid Athera transaction."
        }
    }
}

struct AtheraSendService {
    private let rpcService: AtheraRPCService
    private let chainID: Int

    init(chainID: Int = AtheraConstants.chainID, rpcService: AtheraRPCService? = nil) throws {
        self.chainID = chainID
        if let rpcService {
            self.rpcService = rpcService
        } else {
            self.rpcService = try AtheraRPCService()
        }
    }

    func preview(from address: String, preparedTransaction: AtheraPreparedTransaction) async throws -> AtheraSendPreview {
        async let nonce = rpcService.transactionCount(address: address)
        async let gasPrice = rpcService.gasPrice()
        async let estimatedGas = rpcService.estimateGas(from: address, preparedTransaction: preparedTransaction)
        return try await AtheraSendPreview(nonce: nonce, gasPrice: gasPrice, estimatedGas: estimatedGas)
    }

    func broadcastSignedRawTransaction(_ rawTransaction: String) async throws -> AtheraSendResult {
        guard rawTransaction.hasPrefix("0x"), rawTransaction.count > 10 else {
            throw AtheraSendError.invalidSignedTransaction
        }
        let transactionHash = try await rpcService.sendRawTransaction(rawTransaction)
        return AtheraSendResult(transactionHash: transactionHash)
    }

    func signAndBroadcast(
        privateKeyOrPhrase: String,
        from address: String,
        preparedTransaction: AtheraPreparedTransaction
    ) async throws -> AtheraSendResult {
        let privateKey = try privateKeyData(from: privateKeyOrPhrase)
        try validatePrivateKey(privateKey, matches: address)

        async let nonceHex = rpcService.transactionCount(address: address)
        async let gasPriceHex = rpcService.gasPrice()
        async let gasLimitHex = rpcService.estimateGas(from: address, preparedTransaction: preparedTransaction)

        guard
            let toAddress = EthereumAddress(preparedTransaction.to),
            let nonce = BigUInt(try await nonceHex.stripHexPrefix(), radix: 16),
            let gasPrice = BigUInt(try await gasPriceHex.stripHexPrefix(), radix: 16),
            let gasLimit = BigUInt(try await gasLimitHex.stripHexPrefix(), radix: 16),
            let value = BigUInt(preparedTransaction.valueWeiHex.stripHexPrefix(), radix: 16),
            let data = Data.fromHex(preparedTransaction.data)
        else {
            throw AtheraSendError.invalidTransactionField
        }

        var transaction = CodableTransaction(
            type: .legacy,
            to: toAddress,
            nonce: nonce,
            chainID: BigUInt(chainID),
            value: value,
            data: data,
            gasLimit: gasLimit,
            gasPrice: gasPrice
        )
        transaction.from = EthereumAddress(address)
        try transaction.sign(privateKey: privateKey)

        guard let encodedTransaction = transaction.encode(for: .transaction) else {
            throw AtheraSendError.invalidSignedTransaction
        }

        let rawTransaction = encodedTransaction.toHexString().addHexPrefix()
        return try await broadcastSignedRawTransaction(rawTransaction)
    }

    private func privateKeyData(from input: String) throws -> Data {
        let normalized = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalized.isEmpty else {
            throw AtheraSendError.missingWalletSecret
        }

        let compact = normalized.replacingOccurrences(of: " ", with: "")
        guard compact.hasPrefix("0x") || compact.count == 64 else {
            throw AtheraSendError.unsupportedSecret
        }
        guard let data = Data.fromHex(compact), data.count == 32 else {
            throw AtheraSendError.invalidPrivateKey
        }
        return data
    }

    private func validatePrivateKey(_ privateKey: Data, matches address: String) throws {
        guard
            let publicKey = Utilities.privateToPublic(privateKey),
            let derivedAddress = Utilities.publicToAddressString(publicKey)
        else {
            throw AtheraSendError.invalidPrivateKey
        }

        let expected = address.lowercased()
        let actual = derivedAddress.lowercased()
        guard expected == actual else {
            throw AtheraSendError.privateKeyWalletMismatch(expected: address, actual: derivedAddress)
        }
    }
}
