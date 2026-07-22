import Foundation

enum AtheraThirdwebRelayError: LocalizedError {
    case notConfigured
    case missingAuthToken
    case invalidResponse
    case relayFailed(String)
    case timedOut

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            return "Thirdweb relay is not configured."
        case .missingAuthToken:
            return "Easy Sign In session token is missing. Please sign in again."
        case .invalidResponse:
            return "Thirdweb relay response was invalid."
        case .relayFailed(let message):
            return message
        case .timedOut:
            return "Timed out waiting for transaction confirmation."
        }
    }
}

struct AtheraThirdwebRelayService {
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    func relayPreparedTransaction(
        from walletAddress: String,
        authToken: String,
        chainID: Int,
        preparedTransaction: AtheraPreparedTransaction
    ) async throws -> AtheraSendResult {
        guard AtheraThirdwebConfig.isConfigured || AtheraBackendConfig.hasBackendURL else {
            throw AtheraThirdwebRelayError.notConfigured
        }

        let normalizedToken = authToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !normalizedToken.isEmpty else {
            throw AtheraThirdwebRelayError.missingAuthToken
        }

        let transactionID = try await createRelayTransaction(
            from: walletAddress,
            authToken: normalizedToken,
            chainID: chainID,
            preparedTransaction: preparedTransaction
        )

        let transactionHash = try await waitForTransactionHash(
            transactionID: transactionID,
            authToken: normalizedToken
        )

        return AtheraSendResult(transactionHash: transactionHash)
    }

    private func createRelayTransaction(
        from walletAddress: String,
        authToken: String,
        chainID: Int,
        preparedTransaction: AtheraPreparedTransaction
    ) async throws -> String {
        let endpoint = AtheraBackendConfig.hasBackendURL
            ? "\(AtheraBackendConfig.backendBaseURL)/api/thirdweb/transactions"
            : "https://api.thirdweb.com/v1/transactions"

        guard let url = URL(string: endpoint) else {
            throw AtheraThirdwebRelayError.invalidResponse
        }

        let body: [String: Any] = [
            "chainId": chainID,
            "from": walletAddress,
            "transactions": [[
                "to": preparedTransaction.to,
                "value": preparedTransaction.valueWeiHex,
                "data": preparedTransaction.data
            ]]
        ]

        let responseObject = try await request(
            url: url,
            method: "POST",
            body: body,
            authToken: authToken
        )

        if
            let result = responseObject["result"] as? [String: Any],
            let queueIds = result["queueIds"] as? [String],
            let id = queueIds.first,
            !id.isEmpty
        {
            return id
        }

        if
            let queueIds = responseObject["queueIds"] as? [String],
            let id = queueIds.first,
            !id.isEmpty
        {
            return id
        }

        throw AtheraThirdwebRelayError.invalidResponse
    }

    private func waitForTransactionHash(transactionID: String, authToken: String) async throws -> String {
        let endpoint = AtheraBackendConfig.hasBackendURL
            ? "\(AtheraBackendConfig.backendBaseURL)/api/thirdweb/transactions/\(transactionID)"
            : "https://api.thirdweb.com/v1/transactions/\(transactionID)"

        guard let url = URL(string: endpoint) else {
            throw AtheraThirdwebRelayError.invalidResponse
        }

        let start = Date()
        let timeout: TimeInterval = 75

        while Date().timeIntervalSince(start) < timeout {
            let response = try await request(url: url, method: "GET", body: nil, authToken: authToken)
            if let transactionHash = findStringValue(forKeys: ["transactionHash", "txHash", "transaction_hash"], in: response), !transactionHash.isEmpty {
                return transactionHash
            }

            if let status = findStringValue(forKeys: ["status", "executionStatus", "state"], in: response)?.lowercased(),
               ["failed", "cancelled", "reverted", "error"].contains(status) {
                let message = findStringValue(forKeys: ["message", "error", "reason"], in: response) ?? "Thirdweb relay failed."
                throw AtheraThirdwebRelayError.relayFailed(message)
            }

            try await Task.sleep(nanoseconds: 2_000_000_000)
        }

        throw AtheraThirdwebRelayError.timedOut
    }

    private func request(
        url: URL,
        method: String,
        body: [String: Any]?,
        authToken: String
    ) async throws -> [String: Any] {
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(authToken)", forHTTPHeaderField: "Authorization")
        if !AtheraBackendConfig.hasBackendURL {
            request.setValue(AtheraThirdwebConfig.clientID, forHTTPHeaderField: "x-client-id")
        }
        if let body {
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw AtheraThirdwebRelayError.invalidResponse
        }

        let payload = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        let rawBody = String(data: data, encoding: .utf8) ?? ""
        guard (200...299).contains(httpResponse.statusCode) else {
            let message = findStringValue(forKeys: ["message", "error", "detail", "description"], in: payload ?? [:])
                ?? "Thirdweb relay failed (\(httpResponse.statusCode)): \(rawBody)"
            throw AtheraThirdwebRelayError.relayFailed(message)
        }

        guard let payload else {
            throw AtheraThirdwebRelayError.invalidResponse
        }
        return payload
    }

    private func findStringValue(forKeys keys: [String], in object: Any) -> String? {
        if let dictionary = object as? [String: Any] {
            for key in keys {
                if let value = dictionary[key] as? String, !value.isEmpty {
                    return value
                }
            }
            for value in dictionary.values {
                if let found = findStringValue(forKeys: keys, in: value) {
                    return found
                }
            }
        } else if let array = object as? [Any] {
            for value in array {
                if let found = findStringValue(forKeys: keys, in: value) {
                    return found
                }
            }
        }
        return nil
    }
}
