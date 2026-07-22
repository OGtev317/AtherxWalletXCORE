import Foundation

enum AtheraThirdwebAuthMethod: String, CaseIterable, Identifiable {
    case email
    case sms

    var id: String { rawValue }

    var title: String {
        switch self {
        case .email:
            return "Email"
        case .sms:
            return "SMS"
        }
    }
}

struct AtheraThirdwebAuthResult {
    let walletAddress: String
    let authToken: String
}

enum AtheraThirdwebAuthError: LocalizedError {
    case notConfigured
    case invalidEmail
    case invalidPhone
    case invalidCode
    case invalidResponse
    case missingWalletAddress
    case missingAuthToken
    case apiError(String)

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            return "Thirdweb auth is not configured."
        case .invalidEmail:
            return "Enter a valid email address."
        case .invalidPhone:
            return "Enter a valid phone number in E.164 format, for example +15551234567."
        case .invalidCode:
            return "Enter the 6-digit verification code."
        case .invalidResponse:
            return "Thirdweb authentication response was invalid."
        case .missingWalletAddress:
            return "No wallet address was returned from thirdweb."
        case .missingAuthToken:
            return "No session token was returned from thirdweb."
        case .apiError(let message):
            return message
        }
    }
}

struct AtheraThirdwebAuthService {
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    func initiateOTP(method: AtheraThirdwebAuthMethod, email: String, phone: String) async throws {
        guard AtheraThirdwebConfig.isConfigured else {
            throw AtheraThirdwebAuthError.notConfigured
        }

        let payload: [String: Any]
        switch method {
        case .email:
            let normalizedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard Self.isValidEmail(normalizedEmail) else {
                throw AtheraThirdwebAuthError.invalidEmail
            }
            payload = [
                "method": method.rawValue,
                "email": normalizedEmail
            ]
        case .sms:
            let normalizedPhone = Self.normalizePhone(phone)
            guard Self.isValidE164Phone(normalizedPhone) else {
                throw AtheraThirdwebAuthError.invalidPhone
            }
            payload = [
                "method": method.rawValue,
                "phone": normalizedPhone
            ]
        }
        _ = try await request(path: "/v1/auth/initiate", payload: payload)
    }

    func completeOTP(method: AtheraThirdwebAuthMethod, email: String, phone: String, code: String) async throws -> AtheraThirdwebAuthResult {
        guard AtheraThirdwebConfig.isConfigured else {
            throw AtheraThirdwebAuthError.notConfigured
        }

        let normalizedCode = code.trimmingCharacters(in: .whitespacesAndNewlines)

        guard normalizedCode.count >= 4 else {
            throw AtheraThirdwebAuthError.invalidCode
        }

        let payload: [String: Any]
        switch method {
        case .email:
            let normalizedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard Self.isValidEmail(normalizedEmail) else {
                throw AtheraThirdwebAuthError.invalidEmail
            }
            payload = [
                "method": method.rawValue,
                "email": normalizedEmail,
                "code": normalizedCode
            ]
        case .sms:
            let normalizedPhone = Self.normalizePhone(phone)
            guard Self.isValidE164Phone(normalizedPhone) else {
                throw AtheraThirdwebAuthError.invalidPhone
            }
            payload = [
                "method": method.rawValue,
                "phone": normalizedPhone,
                "code": normalizedCode
            ]
        }

        let json = try await request(path: "/v1/auth/complete", payload: payload)

        guard let walletAddress = findEVMAddress(in: json) else {
            throw AtheraThirdwebAuthError.missingWalletAddress
        }
        guard let authToken = findAuthToken(in: json) else {
            throw AtheraThirdwebAuthError.missingAuthToken
        }

        return AtheraThirdwebAuthResult(walletAddress: walletAddress, authToken: authToken)
    }

    private func request(path: String, payload: [String: Any]) async throws -> [String: Any] {
        let endpoint: String
        if AtheraBackendConfig.hasBackendURL {
            switch path {
            case "/v1/auth/initiate":
                endpoint = "\(AtheraBackendConfig.backendBaseURL)/api/thirdweb/auth/initiate"
            case "/v1/auth/complete":
                endpoint = "\(AtheraBackendConfig.backendBaseURL)/api/thirdweb/auth/complete"
            default:
                endpoint = "https://api.thirdweb.com\(path)"
            }
        } else {
            endpoint = "https://api.thirdweb.com\(path)"
        }

        guard let url = URL(string: endpoint) else {
            throw AtheraThirdwebAuthError.invalidResponse
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !AtheraBackendConfig.hasBackendURL {
            request.setValue(AtheraThirdwebConfig.clientID, forHTTPHeaderField: "x-client-id")
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: payload, options: [])

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw AtheraThirdwebAuthError.invalidResponse
        }

        let jsonObject = (try? JSONSerialization.jsonObject(with: data, options: [])) as? [String: Any]
        let rawBody = String(data: data, encoding: .utf8) ?? ""
        guard (200...299).contains(httpResponse.statusCode) else {
            let message = findAPIErrorMessage(in: jsonObject)
                ?? "Thirdweb auth request failed (\(httpResponse.statusCode)): \(rawBody)"
            throw AtheraThirdwebAuthError.apiError(message)
        }

        guard let jsonObject else {
            throw AtheraThirdwebAuthError.invalidResponse
        }
        return jsonObject
    }

    private func findEVMAddress(in object: Any) -> String? {
        if let string = object as? String, AtheraAddressValidator.isValidEVMAddress(string) {
            return string
        }
        if let dictionary = object as? [String: Any] {
            for value in dictionary.values {
                if let address = findEVMAddress(in: value) {
                    return address
                }
            }
        }
        if let array = object as? [Any] {
            for value in array {
                if let address = findEVMAddress(in: value) {
                    return address
                }
            }
        }
        return nil
    }

    private func findAuthToken(in object: Any) -> String? {
        let tokenKeys = ["jwt", "token", "authToken", "auth_token", "accessToken", "access_token"]

        if let dictionary = object as? [String: Any] {
            for key in tokenKeys {
                if let value = dictionary[key] as? String, !value.isEmpty {
                    return value
                }
            }
            for value in dictionary.values {
                if let token = findAuthToken(in: value) {
                    return token
                }
            }
        }
        if let array = object as? [Any] {
            for value in array {
                if let token = findAuthToken(in: value) {
                    return token
                }
            }
        }
        return nil
    }

    private func findAPIErrorMessage(in object: [String: Any]?) -> String? {
        guard let object else { return nil }
        let keys = ["message", "error", "errorMessage", "description", "detail"]
        for key in keys {
            if let value = object[key] as? String, !value.isEmpty {
                return value
            }
        }
        if let nested = object["error"] as? [String: Any] {
            return findAPIErrorMessage(in: nested)
        }
        if let nested = object["data"] as? [String: Any] {
            return findAPIErrorMessage(in: nested)
        }
        if let issues = object["issues"] as? [[String: Any]] {
            let messages = issues.compactMap { $0["message"] as? String }
            if !messages.isEmpty {
                return messages.joined(separator: "\n")
            }
        }
        return nil
    }

    private static func isValidEmail(_ email: String) -> Bool {
        let pattern = #"^[A-Z0-9._%+\-]+@[A-Z0-9.\-]+\.[A-Z]{2,}$"#
        return email.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }

    private static func isValidE164Phone(_ phone: String) -> Bool {
        let pattern = #"^\+[1-9]\d{7,14}$"#
        return phone.range(of: pattern, options: .regularExpression) != nil
    }

    private static func normalizePhone(_ phone: String) -> String {
        let cleaned = phone
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: "(", with: "")
            .replacingOccurrences(of: ")", with: "")
        if cleaned.hasPrefix("+") {
            return cleaned
        }

        let digits = cleaned.filter(\.isNumber)
        // US-friendly fallback so users can enter 10-digit numbers in simulator.
        if digits.count == 10 {
            return "+1\(digits)"
        }
        if digits.count == 11, digits.hasPrefix("1") {
            return "+\(digits)"
        }
        return cleaned
    }
}
