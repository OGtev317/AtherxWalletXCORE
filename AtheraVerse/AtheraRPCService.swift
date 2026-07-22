import Foundation

struct AtheraRPCEndpoint: Equatable {
    let label: String
    let url: URL
}

struct AtheraRPCDiagnosticsSnapshot {
    let activeEndpointLabel: String
    let activeEndpointURL: String
    let configuredEndpoints: [String]
    let lastFailureSummary: String?
}

private actor AtheraRPCDiagnosticsStore {
    private let configuredEndpoints: [String]
    private var activeEndpointLabel = "Not connected"
    private var activeEndpointURL = "Unavailable"
    private var lastFailureSummary: String?

    init(configuredEndpoints: [String]) {
        self.configuredEndpoints = configuredEndpoints
    }

    func recordSuccess(endpoint: AtheraRPCEndpoint) {
        activeEndpointLabel = endpoint.label
        activeEndpointURL = endpoint.url.absoluteString
        lastFailureSummary = nil
    }

    func recordFailureSummary(_ failures: [String]) {
        lastFailureSummary = failures.joined(separator: "\n")
    }

    func snapshot() -> AtheraRPCDiagnosticsSnapshot {
        AtheraRPCDiagnosticsSnapshot(
            activeEndpointLabel: activeEndpointLabel,
            activeEndpointURL: activeEndpointURL,
            configuredEndpoints: configuredEndpoints,
            lastFailureSummary: lastFailureSummary
        )
    }
}

struct AtheraRPCService {
    enum RPCError: Error, LocalizedError {
        case invalidURL
        case invalidHTTPResponse(statusCode: Int, body: String)
        case invalidJSONResponse(body: String)
        case invalidResult(method: String, result: Any?)
        case invalidHexResult(method: String, value: String)
        case rpcError(String)
        case allEndpointsFailed(method: String, failures: [String])

        var errorDescription: String? {
            switch self {
            case .invalidURL:
                return "Invalid Athera RPC URL."
            case .invalidHTTPResponse(let statusCode, let body):
                return "Athera RPC returned HTTP \(statusCode): \(body)"
            case .invalidJSONResponse(let body):
                return "Athera RPC returned non-JSON response: \(body)"
            case .invalidResult(let method, let result):
                return "Athera RPC returned an invalid result for \(method): \(String(describing: result))"
            case .invalidHexResult(let method, let value):
                return "Athera RPC returned invalid hex for \(method): \(value)"
            case .rpcError(let message):
                return message
            case .allEndpointsFailed(let method, let failures):
                return "All RPC endpoints failed for \(method):\n" + failures.joined(separator: "\n")
            }
        }
    }

    private let rpcEndpoints: [AtheraRPCEndpoint]
    private let session: URLSession
    private let diagnosticsStore: AtheraRPCDiagnosticsStore

    init(session: URLSession = .shared) throws {
        let endpoints = try Self.defaultEndpoints()
        try Self.validate(endpoints: endpoints)
        self.rpcEndpoints = endpoints
        self.session = session
        self.diagnosticsStore = AtheraRPCDiagnosticsStore(
            configuredEndpoints: endpoints.map { "\($0.label): \($0.url.absoluteString)" }
        )
    }

    init(endpoints: [AtheraRPCEndpoint], session: URLSession = .shared) throws {
        try Self.validate(endpoints: endpoints)
        self.rpcEndpoints = endpoints
        self.session = session
        self.diagnosticsStore = AtheraRPCDiagnosticsStore(
            configuredEndpoints: endpoints.map { "\($0.label): \($0.url.absoluteString)" }
        )
    }

    func diagnostics() async -> AtheraRPCDiagnosticsSnapshot {
        await diagnosticsStore.snapshot()
    }

    func chainID() async throws -> Int {
        let hex = try await call(method: "eth_chainId", params: [])
        return try parseHexInt(hex, method: "eth_chainId")
    }

    func blockNumber() async throws -> Int {
        let hex = try await call(method: "eth_blockNumber", params: [])
        return try parseHexInt(hex, method: "eth_blockNumber")
    }

    func nativeBalance(address: String) async throws -> String {
        let hex = try await call(method: "eth_getBalance", params: [address, "latest"])
        return AtheraUnitFormatter.formatHexUnits(hex, decimals: 18, maxFractionDigits: 6)
    }

    func erc20Balance(contract: String, wallet: String, decimals: Int = 18) async throws -> String {
        let callObject = [
            "to": contract,
            "data": erc20BalanceOfCalldata(wallet: wallet)
        ]
        let hex = try await call(method: "eth_call", params: [callObject, "latest"])
        return AtheraUnitFormatter.formatHexUnits(hex, decimals: decimals, maxFractionDigits: 6)
    }

    func erc20Decimals(contract: String) async throws -> Int {
        let callObject = [
            "to": contract,
            "data": "0x313ce567"
        ]
        let hex = try await call(method: "eth_call", params: [callObject, "latest"])
        return Int(AtheraUnitFormatter.hexToDecimalString(hex)) ?? 18
    }

    func ethCall(to contract: String, data: String) async throws -> String {
        let callObject = [
            "to": contract,
            "data": data
        ]
        return try await call(method: "eth_call", params: [callObject, "latest"])
    }

    func transactionCount(address: String) async throws -> String {
        try await call(method: "eth_getTransactionCount", params: [address, "pending"])
    }

    func gasPrice() async throws -> String {
        try await call(method: "eth_gasPrice", params: [])
    }

    func estimateGas(from: String, preparedTransaction: AtheraPreparedTransaction) async throws -> String {
        let callObject: [String: String] = [
            "from": from,
            "to": preparedTransaction.to,
            "value": preparedTransaction.valueWeiHex,
            "data": preparedTransaction.data
        ]
        return try await call(method: "eth_estimateGas", params: [callObject])
    }

    func sendRawTransaction(_ rawTransaction: String) async throws -> String {
        try await call(method: "eth_sendRawTransaction", params: [rawTransaction])
    }

    private func call(method: String, params: [Any]) async throws -> String {
        let requestBody: [String: Any] = [
            "jsonrpc": "2.0",
            "method": method,
            "params": params,
            "id": 1
        ]
        let body = try JSONSerialization.data(withJSONObject: requestBody)

        var failures = [String]()

        for endpoint in rpcEndpoints {
            do {
                let result = try await performCall(
                    method: method,
                    body: body,
                    endpoint: endpoint
                )
                await diagnosticsStore.recordSuccess(endpoint: endpoint)
                return result
            } catch {
                failures.append("\(endpoint.label): \(error.localizedDescription)")
            }
        }

        await diagnosticsStore.recordFailureSummary(failures)
        throw RPCError.allEndpointsFailed(method: method, failures: failures)
    }

    private func performCall(method: String, body: Data, endpoint: AtheraRPCEndpoint) async throws -> String {
        var request = URLRequest(url: endpoint.url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = body

        let (data, response) = try await session.data(for: request)
        let responseBody = String(data: data, encoding: .utf8) ?? "<\(data.count) bytes>"
        guard let httpResponse = response as? HTTPURLResponse else {
            throw RPCError.invalidHTTPResponse(statusCode: -1, body: responseBody)
        }
        guard (200..<300).contains(httpResponse.statusCode) else {
            throw RPCError.invalidHTTPResponse(statusCode: httpResponse.statusCode, body: responseBody)
        }

        let decodedResponse = try? JSONSerialization.jsonObject(with: data)
        guard let object = decodedResponse as? [String: Any] else {
            throw RPCError.invalidJSONResponse(body: responseBody)
        }

        if let error = object["error"] as? [String: Any] {
            let message = error["message"] as? String ?? "Athera RPC error."
            throw RPCError.rpcError(message)
        }

        guard let result = object["result"] as? String else {
            throw RPCError.invalidResult(method: method, result: object["result"])
        }
        return result
    }

    private func parseHexInt(_ hex: String, method: String) throws -> Int {
        let cleanHex = hex.lowercased().replacingOccurrences(of: "0x", with: "")
        guard !cleanHex.isEmpty, cleanHex.allSatisfy({ $0.hexDigitValue != nil }) else {
            throw RPCError.invalidHexResult(method: method, value: hex)
        }

        guard let value = Int(AtheraUnitFormatter.hexToDecimalString(hex)) else {
            throw RPCError.invalidHexResult(method: method, value: hex)
        }
        return value
    }

    private func erc20BalanceOfCalldata(wallet: String) -> String {
        let cleanAddress = wallet.lowercased().replacingOccurrences(of: "0x", with: "")
        let paddedAddress = String(repeating: "0", count: max(0, 64 - cleanAddress.count)) + cleanAddress
        return "0x70a08231" + paddedAddress
    }

    private static func defaultEndpoints() throws -> [AtheraRPCEndpoint] {
        var candidates = [AtheraRPCEndpoint]()

        guard let publicURL = URL(string: AtheraConstants.rpcURL) else {
            throw RPCError.invalidURL
        }
        candidates.append(
            AtheraRPCEndpoint(label: "Athera Public RPC", url: publicURL)
        )

        #if targetEnvironment(simulator)
        // Keep the local node as an explicit fallback for simulator debugging,
        // but prefer the public RPC so the iPhone path works even while the
        // local node is bootstrapping or missing the chain route.
        if ProcessInfo.processInfo.environment["ATHERA_USE_LOCAL_RPC"] == "1",
           let localURL = URL(string: AtheraConstants.localRPCURL) {
            candidates.append(
                AtheraRPCEndpoint(label: "Local Node", url: localURL)
            )
        }
        #endif

        var unique = [AtheraRPCEndpoint]()
        var seen = Set<String>()
        for candidate in candidates where seen.insert(candidate.url.absoluteString).inserted {
            unique.append(candidate)
        }
        return unique
    }

    private static func validate(endpoints: [AtheraRPCEndpoint]) throws {
        guard !endpoints.isEmpty else {
            throw RPCError.invalidURL
        }
    }
}

enum AtheraUnitFormatter {
    static func formatHexUnits(_ hex: String, decimals: Int, maxFractionDigits: Int) -> String {
        let decimal = hexToDecimalString(hex)
        return formatDecimalUnits(decimal, decimals: decimals, maxFractionDigits: maxFractionDigits)
    }

    static func hexToDecimalString(_ hex: String) -> String {
        let cleanHex = hex.lowercased().replacingOccurrences(of: "0x", with: "")
        guard !cleanHex.isEmpty else { return "0" }

        var decimalDigits = [0]
        for character in cleanHex {
            guard let value = Int(String(character), radix: 16) else { continue }
            decimalDigits = multiply(decimalDigits, by: 16)
            decimalDigits = add(decimalDigits, value)
        }

        return decimalDigits.reversed().map(String.init).joined()
    }

    private static func formatDecimalUnits(_ decimal: String, decimals: Int, maxFractionDigits: Int) -> String {
        let normalized = decimal.trimmingCharacters(in: CharacterSet(charactersIn: "0"))
        let value = normalized.isEmpty ? "0" : normalized

        if decimals == 0 {
            return value
        }

        let padded = value.count <= decimals
            ? String(repeating: "0", count: decimals - value.count + 1) + value
            : value

        let splitIndex = padded.index(padded.endIndex, offsetBy: -decimals)
        let whole = String(padded[..<splitIndex]).trimmingLeadingZeros()
        var fraction = String(padded[splitIndex...])

        if maxFractionDigits >= 0, fraction.count > maxFractionDigits {
            fraction = String(fraction.prefix(maxFractionDigits))
        }
        fraction = fraction.trimmingTrailingZeros()

        if fraction.isEmpty {
            return whole.isEmpty ? "0" : whole
        }
        return "\(whole.isEmpty ? "0" : whole).\(fraction)"
    }

    private static func multiply(_ digits: [Int], by multiplier: Int) -> [Int] {
        var result = [Int]()
        var carry = 0

        for digit in digits {
            let value = digit * multiplier + carry
            result.append(value % 10)
            carry = value / 10
        }

        while carry > 0 {
            result.append(carry % 10)
            carry /= 10
        }

        return result
    }

    private static func add(_ digits: [Int], _ addend: Int) -> [Int] {
        var result = digits
        var carry = addend
        var index = 0

        while carry > 0 {
            if index == result.count {
                result.append(0)
            }
            let value = result[index] + carry
            result[index] = value % 10
            carry = value / 10
            index += 1
        }

        return result
    }
}

extension String {
    func trimmingLeadingZeros() -> String {
        let trimmed = drop { $0 == "0" }
        return trimmed.isEmpty ? "0" : String(trimmed)
    }

    func trimmingTrailingZeros() -> String {
        var value = self
        while value.last == "0" {
            value.removeLast()
        }
        return value
    }
}
