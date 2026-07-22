import Foundation
import Combine

@MainActor
final class AtheraVerseL3ViewModel: ObservableObject {
    @Published var chainID = 0
    @Published var latestBlock = 0
    @Published var atcBalance = "—"
    @Published var wethBalance = "—"
    @Published var poolATCReserve = "—"
    @Published var poolWETHReserve = "—"
    @Published var statusMessage = "Not loaded"
    @Published var lastError: String?
    @Published var isLoading = false

    func refresh(walletAddress: String) async {
        isLoading = true
        lastError = nil
        defer { isLoading = false }

        do {
            async let chain = rpc(method: "eth_chainId", params: [])
            async let block = rpc(method: "eth_blockNumber", params: [])
            async let reserves = rpc(method: "eth_call", params: [[
                "to": AtheraConstants.atheraVerseL3PoolAddress,
                "data": "0x0902f1ac"
            ], "latest"])

            let chainHex = try await chain
            let blockHex = try await block
            let reserveHex = try await reserves
            chainID = try hexInt(chainHex)
            latestBlock = try hexInt(blockHex)
            let decodedReserves = try decodeReserves(reserveHex)
            poolATCReserve = AtheraUnitFormatter.formatHexUnits(decodedReserves.atc, decimals: 18, maxFractionDigits: 6)
            poolWETHReserve = AtheraUnitFormatter.formatHexUnits(decodedReserves.weth, decimals: 18, maxFractionDigits: 9)

            if AtheraAddressValidator.isValidEVMAddress(walletAddress) {
                async let atc = erc20Balance(contract: AtheraConstants.atheraVerseL3TestCreditAddress, wallet: walletAddress)
                async let weth = erc20Balance(contract: AtheraConstants.atheraVerseL3WETHAddress, wallet: walletAddress)
                atcBalance = try await atc
                wethBalance = try await weth
            } else {
                atcBalance = "Connect wallet"
                wethBalance = "Connect wallet"
            }

            guard chainID == AtheraConstants.atheraVerseL3ChainID else {
                throw L3Error.chainMismatch(expected: AtheraConstants.atheraVerseL3ChainID, actual: chainID)
            }
            statusMessage = "Live at L3 block \(latestBlock)"
        } catch {
            statusMessage = "L3 RPC read failed"
            lastError = error.localizedDescription
        }
    }

    private func erc20Balance(contract: String, wallet: String) async throws -> String {
        let address = wallet.lowercased().replacingOccurrences(of: "0x", with: "")
        let data = "0x70a08231" + String(repeating: "0", count: max(0, 64 - address.count)) + address
        let result = try await rpc(method: "eth_call", params: [["to": contract, "data": data], "latest"])
        return AtheraUnitFormatter.formatHexUnits(result, decimals: 18, maxFractionDigits: 6)
    }

    private func rpc(method: String, params: [Any]) async throws -> String {
        guard let url = URL(string: AtheraConstants.atheraVerseL3RPCURL) else { throw L3Error.invalidURL }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["jsonrpc": "2.0", "id": 1, "method": method, "params": params])
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { throw L3Error.invalidResponse }
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw L3Error.invalidResponse }
        if let error = object["error"] as? [String: Any] { throw L3Error.rpc(error["message"] as? String ?? "Unknown RPC error") }
        guard let result = object["result"] as? String else { throw L3Error.invalidResponse }
        return result
    }

    private func hexInt(_ hex: String) throws -> Int {
        guard let value = Int(AtheraUnitFormatter.hexToDecimalString(hex)) else { throw L3Error.invalidResponse }
        return value
    }

    private func decodeReserves(_ hex: String) throws -> (atc: String, weth: String) {
        let value = hex.replacingOccurrences(of: "0x", with: "")
        guard value.count >= 128 else { throw L3Error.invalidResponse }
        // The deployed pair orders ATC as token0 and WETH as token1.
        return ("0x" + String(value.prefix(64)), "0x" + String(value.dropFirst(64).prefix(64)))
    }

    private enum L3Error: LocalizedError {
        case invalidURL, invalidResponse, rpc(String), chainMismatch(expected: Int, actual: Int)
        var errorDescription: String? {
            switch self {
            case .invalidURL: return "Invalid AtheraVerse L3 RPC URL."
            case .invalidResponse: return "Invalid AtheraVerse L3 RPC response."
            case .rpc(let message): return "AtheraVerse L3 RPC error: \(message)"
            case .chainMismatch(let expected, let actual): return "AtheraVerse L3 chain mismatch: expected \(expected), got \(actual)."
            }
        }
    }
}
