import Foundation
import Combine

@MainActor
final class AtheraWalletViewModel: ObservableObject {
    @Published var walletAddress = ""
    @Published var nativeBalance = "Loading"
    @Published var arxBalance = "Loading"
    @Published var rarxBalance = "Loading"
    @Published var avaxBalance = "Loading"
    @Published var chainID = AtheraConstants.chainID
    @Published var latestBlock = 0
    @Published var statusMessage = "Ready"
    @Published var lastError: String?
    @Published var isLoading = false
    @Published var activeRPCLabel = "Not connected"
    @Published var activeRPCURL = "Unavailable"
    @Published var configuredRPCEndpoints = [String]()

    private let service: AtheraRPCService

    init() {
        do {
            service = try AtheraRPCService()
        } catch {
            fatalError("Unable to initialize Athera RPC service: \(error.localizedDescription)")
        }
    }

    func refresh() async {
        guard AtheraAddressValidator.isValidEVMAddress(walletAddress) else {
            nativeBalance = "Link wallet"
            arxBalance = "Link wallet"
            rarxBalance = "Link wallet"
            avaxBalance = "Link wallet"
            statusMessage = "Import or connect a wallet"
            lastError = nil
            activeRPCLabel = "Not connected"
            activeRPCURL = "Unavailable"
            configuredRPCEndpoints = []
            return
        }

        isLoading = true
        statusMessage = "Refreshing Athera balances"
        lastError = nil
        defer { isLoading = false }

        do {
            chainID = try await service.chainID()
            latestBlock = try await service.blockNumber()
            nativeBalance = try await service.nativeBalance(address: walletAddress)
            let diagnostics = await service.diagnostics()
            activeRPCLabel = diagnostics.activeEndpointLabel
            activeRPCURL = diagnostics.activeEndpointURL
            configuredRPCEndpoints = diagnostics.configuredEndpoints
            statusMessage = "Live on Athera block \(latestBlock) via \(diagnostics.activeEndpointLabel)"
        } catch {
            let diagnostics = await service.diagnostics()
            activeRPCLabel = diagnostics.activeEndpointLabel
            activeRPCURL = diagnostics.activeEndpointURL
            configuredRPCEndpoints = diagnostics.configuredEndpoints
            nativeBalance = "Error"
            lastError = error.localizedDescription
            statusMessage = "RPC read failed"
        }

        do {
            arxBalance = try await service.erc20Balance(
                contract: AtheraConstants.arxContractAddress,
                wallet: walletAddress
            )
        } catch {
            let diagnostics = await service.diagnostics()
            activeRPCLabel = diagnostics.activeEndpointLabel
            activeRPCURL = diagnostics.activeEndpointURL
            configuredRPCEndpoints = diagnostics.configuredEndpoints
            arxBalance = "Unavailable"
            lastError = [lastError, "ARX: \(error.localizedDescription)"]
                .compactMap { $0 }
                .joined(separator: "\n")
        }

        do {
            rarxBalance = try await fetchRARXBalance(wallet: walletAddress)
        } catch {
            rarxBalance = "Unavailable"
            lastError = [lastError, "rARX: \(error.localizedDescription)"]
                .compactMap { $0 }
                .joined(separator: "\n")
        }

        do {
            avaxBalance = try await fetchAvalancheNativeBalance(wallet: walletAddress)
        } catch {
            avaxBalance = "Unavailable"
            lastError = [lastError, "AVAX: \(error.localizedDescription)"]
                .compactMap { $0 }
                .joined(separator: "\n")
        }
    }

    private func fetchRARXBalance(wallet: String) async throws -> String {
        let result = try await avalancheRPC(method: "eth_call", params: [[
            "to": AtheraConstants.rarxContractAddress,
            "data": erc20BalanceCalldata(wallet: wallet)
        ], "latest"])
        return AtheraUnitFormatter.formatHexUnits(result, decimals: AtheraConstants.arxDecimals, maxFractionDigits: 6)
    }

    private func fetchAvalancheNativeBalance(wallet: String) async throws -> String {
        let result = try await avalancheRPC(method: "eth_getBalance", params: [wallet, "latest"])
        return AtheraUnitFormatter.formatHexUnits(result, decimals: 18, maxFractionDigits: 6)
    }

    private func erc20BalanceCalldata(wallet: String) -> String {
        let cleanAddress = wallet.lowercased().replacingOccurrences(of: "0x", with: "")
        let paddedAddress = String(repeating: "0", count: max(0, 64 - cleanAddress.count)) + cleanAddress
        return "0x70a08231" + paddedAddress
    }

    private func avalancheRPC(method: String, params: [Any]) async throws -> String {
        guard let rpcURL = URL(string: AtheraConstants.avalancheRPCURL) else {
            throw URLError(.badURL)
        }

        let payload: [String: Any] = [
            "jsonrpc": "2.0",
            "method": method,
            "params": params,
            "id": 1
        ]

        var request = URLRequest(url: rpcURL)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, (200..<300).contains(httpResponse.statusCode) else {
            let body = String(data: data, encoding: .utf8) ?? "<no body>"
            throw NSError(domain: "AtheraWalletViewModel", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "Avalanche RPC error: \(body)"
            ])
        }

        guard
            let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
            let result = object["result"] as? String
        else {
            throw NSError(domain: "AtheraWalletViewModel", code: 2, userInfo: [
                NSLocalizedDescriptionKey: "Invalid Avalanche RPC response."
            ])
        }
        return result
    }
}
