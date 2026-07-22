import Foundation

struct AtheraPassportChallenge: Codable, Identifiable {
    let id: String
    let walletAddress: String
    let promptTitle: String
    let promptInstruction: String
    let nonce: String
    let createdAt: String
    let expiresAt: String
    let status: String
}

struct AtheraPassportVerification: Codable, Identifiable {
    let id: String
    let walletAddress: String
    let challengeId: String
    let promptTitle: String
    let selfieHash: String
    let proofHash: String
    let nullifierHash: String
    let paymentReference: String
    let paidAmount: String
    let requiredFeeRARX: String
    let verificationLevel: Int
    let expiresAt: Int
    let createdAt: String
    let status: String
}

struct AtheraPassportAuthorization: Codable {
    let registryAddress: String
    let account: String
    let proofHash: String
    let nullifierHash: String
    let paidAmount: String
    let paymentReference: String
    let verificationLevel: Int
    let expiresAt: Int
    let deadline: Int
    let authorizationDigest: String
    let issuer: String
    let issuerSignature: String
    let paymentStatus: AtheraPassportPaymentStatus
}

struct AtheraPassportPaymentStatus: Codable {
    let ok: Bool
    let status: String
    let amount: String?
    let message: String?
    let transactionHash: String?
}

enum AtheraPassportServiceError: Error, LocalizedError {
    case invalidBackendURL
    case invalidResponse
    case serverMessage(String)

    var errorDescription: String? {
        switch self {
        case .invalidBackendURL:
            return "Athera Passport backend URL is invalid."
        case .invalidResponse:
            return "Athera Passport backend returned an invalid response."
        case .serverMessage(let message):
            return message
        }
    }
}

struct AtheraPassportService {
    private let session: URLSession
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(session: URLSession = .shared) {
        self.session = session
    }

    func requestChallenge(walletAddress: String) async throws -> AtheraPassportChallenge {
        try await post(
            path: "/api/passport/challenge",
            body: PassportChallengeRequest(walletAddress: walletAddress)
        )
    }

    func verify(
        walletAddress: String,
        challengeId: String,
        selfieHash: String,
        livenessCompleted: Bool
    ) async throws -> AtheraPassportVerification {
        try await post(
            path: "/api/passport/verify",
            body: PassportVerifyRequest(
                walletAddress: walletAddress,
                challengeId: challengeId,
                selfieHash: selfieHash,
                livenessCompleted: livenessCompleted
            )
        )
    }

    func authorize(
        walletAddress: String,
        verificationId: String,
        paymentTransactionHash: String? = nil
    ) async throws -> AtheraPassportAuthorization {
        try await post(
            path: "/api/passport/authorize",
            body: PassportAuthorizeRequest(
                walletAddress: walletAddress,
                verificationId: verificationId,
                paymentTransactionHash: paymentTransactionHash
            )
        )
    }

    private func post<Response: Decodable, Body: Encodable>(
        path: String,
        body: Body
    ) async throws -> Response {
        guard let url = URL(string: "\(AtheraBackendConfig.backendBaseURL)\(path)") else {
            throw AtheraPassportServiceError.invalidBackendURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try encoder.encode(body)

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw AtheraPassportServiceError.invalidResponse
        }
        guard (200...299).contains(httpResponse.statusCode) else {
            if let errorEnvelope = try? decoder.decode(PassportErrorEnvelope.self, from: data) {
                throw AtheraPassportServiceError.serverMessage(errorEnvelope.message)
            }
            throw AtheraPassportServiceError.invalidResponse
        }

        return try decoder.decode(Response.self, from: data)
    }
}

private struct PassportChallengeRequest: Encodable {
    let walletAddress: String
}

private struct PassportVerifyRequest: Encodable {
    let walletAddress: String
    let challengeId: String
    let selfieHash: String
    let livenessCompleted: Bool
}

private struct PassportAuthorizeRequest: Encodable {
    let walletAddress: String
    let verificationId: String
    let paymentTransactionHash: String?
}

private struct PassportErrorEnvelope: Decodable {
    let message: String
}
