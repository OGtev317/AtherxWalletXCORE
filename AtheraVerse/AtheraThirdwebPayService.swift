import Foundation

enum AtheraThirdwebOnrampTarget: String, CaseIterable, Identifiable {
    case avax
    case waax
    case arx
    case rarx

    var id: String { rawValue }

    var title: String {
        switch self {
        case .avax:
            return "Buy AVAX"
        case .waax:
            return "Buy WAAX"
        case .arx:
            return "Buy ARX"
        case .rarx:
            return "Buy rARX"
        }
    }

    var symbol: String {
        switch self {
        case .avax:
            return "AVAX"
        case .waax:
            return AtheraConstants.nativeSymbol
        case .arx:
            return AtheraConstants.arxSymbol
        case .rarx:
            return "rARX"
        }
    }

    var assetName: String {
        switch self {
        case .avax:
            return "AVAXLogo"
        case .waax:
            return "WAXXLogo"
        case .arx:
            return "ARXLogo"
        case .rarx:
            return "rARXLogo"
        }
    }

    var logoStyle: TokenLogoStyle {
        switch self {
        case .avax:
            return .native
        case .waax:
            return .native
        case .arx:
            return .erc20
        case .rarx:
            return .erc20
        }
    }

    var chainId: Int {
        switch self {
        case .waax, .arx:
            return AtheraConstants.chainID
        case .avax, .rarx:
            return 43114
        }
    }

    var tokenAddress: String {
        switch self {
        case .avax:
            return "0xEeeeeEeeeEeEeeEeEeEeeEEEeeeeEeeeeeeeEEeE"
        case .waax:
            return AtheraThirdwebConfig.nativeTokenAddress
        case .arx:
            return AtheraConstants.arxContractAddress
        case .rarx:
            return AtheraThirdwebConfig.rarxAvalancheContractAddress
        }
    }

    var decimals: Int {
        switch self {
        case .avax:
            return 18
        case .waax:
            return 18
        case .arx, .rarx:
            return AtheraConstants.arxDecimals
        }
    }

    var defaultAmount: String {
        switch self {
        case .avax:
            return "0.10"
        case .waax:
            return "0.50"
        case .arx:
            return "250"
        case .rarx:
            return "250"
        }
    }

    var helperText: String {
        switch self {
        case .avax:
            return "Use thirdweb fiat onramp to buy AVAX on Avalanche C-Chain. This is the currently supported checkout route while ARX, WAAX, and rARX are being indexed for direct purchase."
        case .waax:
            return "Direct WAAX checkout is not available in thirdweb yet. Buy AVAX first, then bridge or swap when the Athera route is ready."
        case .arx:
            return "Direct ARX checkout is not available in thirdweb yet. Buy AVAX first, then use the Athera token route when it is ready."
        case .rarx:
            return "Open the thirdweb rARX token page on Avalanche to review or purchase Athera Rewards tokens."
        }
    }
}

struct AtheraThirdwebOnrampQuote: Identifiable, Equatable {
    let id: String
    let link: URL
    let provider: String
    let fiatCurrency: String
    let fiatAmount: String
    let tokenAmount: String
    let target: AtheraThirdwebOnrampTarget
    let purpose: String
}

enum AtheraThirdwebPayError: LocalizedError {
    case notConfigured
    case invalidReceiver
    case invalidAmount
    case invalidResponse
    case invalidCheckoutLink
    case apiError(String)

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            return "Thirdweb onramp is not configured."
        case .invalidReceiver:
            return "Import or select a valid wallet before opening thirdweb checkout."
        case .invalidAmount:
            return "Enter a valid onramp amount."
        case .invalidResponse:
            return "Thirdweb onramp quote response was invalid."
        case .invalidCheckoutLink:
            return "Thirdweb returned an invalid checkout link."
        case .apiError(let message):
            return message
        }
    }
}

struct AtheraThirdwebPayService {
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    func prepareOnramp(
        receiverAddress: String,
        target: AtheraThirdwebOnrampTarget,
        amount: String,
        purpose: String,
        currency: String = "USD",
        country: String = "US"
    ) async throws -> AtheraThirdwebOnrampQuote {
        guard AtheraThirdwebConfig.isConfigured || AtheraBackendConfig.hasBackendURL else {
            throw AtheraThirdwebPayError.notConfigured
        }
        guard AtheraAddressValidator.isValidEVMAddress(receiverAddress) else {
            throw AtheraThirdwebPayError.invalidReceiver
        }

        let trimmedAmount = amount.trimmingCharacters(in: .whitespacesAndNewlines)
        let amountWei = try decimalToBaseUnits(trimmedAmount, decimals: target.decimals)

        let endpoint = AtheraBackendConfig.hasBackendURL
            ? "\(AtheraBackendConfig.backendBaseURL)/api/thirdweb/onramp/prepare"
            : "https://bridge.thirdweb.com/v1/onramp/prepare"

        guard let url = URL(string: endpoint) else {
            throw AtheraThirdwebPayError.invalidResponse
        }

        let requestBody = OnrampPrepareRequest(
            onramp: AtheraThirdwebConfig.preferredOnrampProvider,
            chainId: target.chainId,
            tokenAddress: target.tokenAddress,
            receiver: receiverAddress,
            amount: amountWei,
            sender: AtheraThirdwebConfig.defaultServerSenderWallet,
            currency: currency,
            country: country,
            purchaseData: [
                "app": AtheraThirdwebConfig.appName,
                "network": AtheraThirdwebConfig.networkName,
                "purpose": purpose,
                "receiver": receiverAddress,
                "sender": AtheraThirdwebConfig.defaultServerSenderWallet,
                "targetToken": target.symbol
            ]
        )

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !AtheraBackendConfig.hasBackendURL {
            request.setValue(AtheraThirdwebConfig.clientID, forHTTPHeaderField: "x-client-id")
            request.setValue("athera-ios", forHTTPHeaderField: "x-sdk-name")
            request.setValue("ios", forHTTPHeaderField: "x-sdk-os")
            request.setValue("swiftui", forHTTPHeaderField: "x-sdk-platform")
        }
        request.httpBody = try JSONEncoder().encode(requestBody)

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw AtheraThirdwebPayError.invalidResponse
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            let apiError = try? JSONDecoder().decode(OnrampPrepareErrorEnvelope.self, from: data)
            throw AtheraThirdwebPayError.apiError(apiError?.message ?? "Thirdweb checkout request failed.")
        }

        let envelope = try JSONDecoder().decode(OnrampPrepareEnvelope.self, from: data)
        guard let checkoutURL = URL(string: envelope.data.link) else {
            throw AtheraThirdwebPayError.invalidCheckoutLink
        }

        return AtheraThirdwebOnrampQuote(
            id: envelope.data.id,
            link: checkoutURL,
            provider: requestBody.onramp.capitalized,
            fiatCurrency: envelope.data.currency,
            fiatAmount: String(format: "%.2f", envelope.data.currencyAmount),
            tokenAmount: trimmedAmount,
            target: target,
            purpose: purpose
        )
    }

    private func decimalToBaseUnits(_ amount: String, decimals: Int) throws -> String {
        guard !amount.isEmpty else {
            throw AtheraThirdwebPayError.invalidAmount
        }

        let parts = amount.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count <= 2, parts.allSatisfy({ $0.allSatisfy(\.isNumber) }) else {
            throw AtheraThirdwebPayError.invalidAmount
        }

        let whole = parts.first.map(String.init) ?? "0"
        var fraction = parts.count == 2 ? String(parts[1]) : ""
        guard fraction.count <= decimals else {
            throw AtheraThirdwebPayError.invalidAmount
        }

        fraction += String(repeating: "0", count: decimals - fraction.count)
        let normalized = (whole + fraction).trimmingLeadingZeros()
        return normalized.isEmpty ? "0" : normalized
    }
}

private struct OnrampPrepareRequest: Encodable {
    let onramp: String
    let chainId: Int
    let tokenAddress: String
    let receiver: String
    let amount: String
    let sender: String
    let currency: String
    let country: String
    let purchaseData: [String: String]
}

private struct OnrampPrepareEnvelope: Decodable {
    let data: OnrampPrepareData
}

private struct OnrampPrepareData: Decodable {
    let id: String
    let link: String
    let currency: String
    let currencyAmount: Double
}

private struct OnrampPrepareErrorEnvelope: Decodable {
    let message: String?
}
