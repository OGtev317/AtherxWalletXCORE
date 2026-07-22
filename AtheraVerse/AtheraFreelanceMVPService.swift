import Foundation
import Combine

enum AtheraFreelanceMilestoneStatus: String, Codable, CaseIterable {
    case draft
    case funded
    case delivered
    case approved
    case claimed
    case failed

    var displayTitle: String {
        switch self {
        case .draft:
            return "Draft"
        case .funded:
            return "Funded"
        case .delivered:
            return "Delivered"
        case .approved:
            return "Approved"
        case .claimed:
            return "Claimed"
        case .failed:
            return "Failed"
        }
    }
}

struct AtheraFreelanceMilestone: Identifiable, Codable {
    let id: UUID
    let clientAddress: String
    let freelancerAddress: String
    let tokenAddress: String
    let amount: String
    let dueDate: Date
    let metadataURI: String
    var status: AtheraFreelanceMilestoneStatus
    var onchainMilestoneID: String?
    var lastTransactionHash: String?
    var statusUpdatedAt: Date
    let createdAt: Date
}

struct AtheraFreelancePayoutSplit {
    let spendAmount: String
    let taxAmount: String
    let reserveAmount: String
}

enum AtheraFreelanceMVPError: Error, LocalizedError {
    case invalidAddress
    case invalidAmount
    case invalidDate
    case unsupportedSettlementToken

    var errorDescription: String? {
        switch self {
        case .invalidAddress:
            return "Enter a valid 0x address."
        case .invalidAmount:
            return "Enter a valid amount greater than zero."
        case .invalidDate:
            return "Due date must be in the future."
        case .unsupportedSettlementToken:
            return "Freelance settlement token must be ARX on Athera L1."
        }
    }
}

@MainActor
final class AtheraFreelanceMVPService: ObservableObject {
    @Published private(set) var milestones: [AtheraFreelanceMilestone] = []
    @Published private(set) var isSyncing = false
    @Published private(set) var lastSyncError: String?

    private let storageKey = "athera.freelance.milestones.v1"
    private let defaults: UserDefaults
    private let apiService: AtheraFreelanceAPIService
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    init(defaults: UserDefaults = .standard, session: URLSession = .shared) {
        self.defaults = defaults
        self.apiService = AtheraFreelanceAPIService(session: session)
        load()
    }

    func bootstrap(walletAddress: String) async {
        guard AtheraAddressValidator.isValidEVMAddress(walletAddress) else {
            return
        }
        await syncFromBackend(walletAddress: walletAddress)
    }

    func createDraftMilestone(
        clientAddress: String,
        freelancerAddress: String,
        tokenAddress: String,
        amount: String,
        dueDate: Date,
        metadataURI: String
    ) throws -> AtheraFreelanceMilestone {
        guard
            AtheraAddressValidator.isValidEVMAddress(clientAddress),
            AtheraAddressValidator.isValidEVMAddress(freelancerAddress),
            AtheraAddressValidator.isValidEVMAddress(tokenAddress)
        else {
            throw AtheraFreelanceMVPError.invalidAddress
        }
        guard tokenAddress.caseInsensitiveCompare(AtheraConstants.arxContractAddress) == .orderedSame else {
            throw AtheraFreelanceMVPError.unsupportedSettlementToken
        }
        guard (Decimal(string: amount) ?? 0) > 0 else {
            throw AtheraFreelanceMVPError.invalidAmount
        }
        guard dueDate.timeIntervalSinceNow > 60 else {
            throw AtheraFreelanceMVPError.invalidDate
        }

        let draft = AtheraFreelanceMilestone(
            id: UUID(),
            clientAddress: clientAddress,
            freelancerAddress: freelancerAddress,
            tokenAddress: tokenAddress,
            amount: amount,
            dueDate: dueDate,
            metadataURI: metadataURI,
            status: .draft,
            onchainMilestoneID: nil,
            lastTransactionHash: nil,
            statusUpdatedAt: Date(),
            createdAt: Date()
        )
        milestones.insert(draft, at: 0)
        persist()
        Task {
            await upsertRemoteMilestone(draft)
        }
        return draft
    }

    func updateStatus(
        id: UUID,
        status: AtheraFreelanceMilestoneStatus,
        transactionHash: String? = nil,
        onchainMilestoneID: String? = nil,
        actorWalletAddress: String? = nil
    ) {
        guard let index = milestones.firstIndex(where: { $0.id == id }) else {
            return
        }
        milestones[index].status = status
        if let transactionHash, !transactionHash.isEmpty {
            milestones[index].lastTransactionHash = transactionHash
        }
        if let onchainMilestoneID, !onchainMilestoneID.isEmpty {
            milestones[index].onchainMilestoneID = onchainMilestoneID
        }
        milestones[index].statusUpdatedAt = Date()
        let milestone = milestones[index]
        let patchWalletAddress: String = {
            let normalizedActor = actorWalletAddress?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !normalizedActor.isEmpty {
                return normalizedActor
            }
            return milestone.freelancerAddress
        }()
        persist()
        Task {
            await patchRemoteMilestoneStatus(
                milestoneID: milestone.id,
                walletAddress: patchWalletAddress,
                status: status,
                transactionHash: transactionHash,
                onchainMilestoneID: onchainMilestoneID
            )
        }
    }

    func payoutSplit(for amount: String) -> AtheraFreelancePayoutSplit {
        let total = Decimal(string: amount) ?? 0
        let spend = total * Decimal(AtheraConstants.freelancerSpendSplitPercent) / 100
        let tax = total * Decimal(AtheraConstants.freelancerTaxSplitPercent) / 100
        let reserve = total - spend - tax

        return AtheraFreelancePayoutSplit(
            spendAmount: Self.formatDecimal(spend),
            taxAmount: Self.formatDecimal(tax),
            reserveAmount: Self.formatDecimal(reserve)
        )
    }

    func reminderMessage(for milestone: AtheraFreelanceMilestone) -> String {
        let due = DateFormatter.localizedString(from: milestone.dueDate, dateStyle: .medium, timeStyle: .short)
        return "Invoice reminder: milestone \(milestone.id.uuidString.prefix(8)) for \(milestone.amount) ARX is due \(due)."
    }

    private func load() {
        guard let raw = defaults.data(forKey: storageKey) else {
            milestones = []
            return
        }
        do {
            milestones = try decoder.decode([AtheraFreelanceMilestone].self, from: raw)
        } catch {
            milestones = []
        }
    }

    private func persist() {
        do {
            let raw = try encoder.encode(milestones)
            defaults.set(raw, forKey: storageKey)
        } catch {
            // Keep UI responsive even if local persistence fails.
        }
    }

    private static func formatDecimal(_ value: Decimal) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 6
        return formatter.string(from: value as NSDecimalNumber) ?? "0"
    }

    private func syncFromBackend(walletAddress: String) async {
        isSyncing = true
        defer { isSyncing = false }

        do {
            let remoteMilestones = try await apiService.fetchMilestones(walletAddress: walletAddress)
            let remoteMap = Dictionary(uniqueKeysWithValues: remoteMilestones.map { ($0.id, $0) })
            var mergedByID = Dictionary(uniqueKeysWithValues: milestones.map { ($0.id, $0) })

            for remote in remoteMilestones {
                if let local = mergedByID[remote.id] {
                    if remote.statusUpdatedAt >= local.statusUpdatedAt {
                        mergedByID[remote.id] = remote
                    }
                } else {
                    mergedByID[remote.id] = remote
                }
            }

            let merged = mergedByID.values.sorted { $0.createdAt > $1.createdAt }
            milestones = merged
            persist()

            for local in merged where remoteMap[local.id] == nil {
                await upsertRemoteMilestone(local)
            }

            lastSyncError = nil
        } catch {
            lastSyncError = error.localizedDescription
        }
    }

    private func upsertRemoteMilestone(_ milestone: AtheraFreelanceMilestone) async {
        do {
            _ = try await apiService.upsertMilestone(milestone)
            lastSyncError = nil
        } catch {
            lastSyncError = error.localizedDescription
        }
    }

    private func patchRemoteMilestoneStatus(
        milestoneID: UUID,
        walletAddress: String,
        status: AtheraFreelanceMilestoneStatus,
        transactionHash: String?,
        onchainMilestoneID: String?
    ) async {
        do {
            _ = try await apiService.updateMilestoneStatus(
                milestoneID: milestoneID,
                walletAddress: walletAddress,
                status: status,
                transactionHash: transactionHash,
                onchainMilestoneID: onchainMilestoneID
            )
            lastSyncError = nil
        } catch {
            lastSyncError = error.localizedDescription
        }
    }
}

private struct AtheraFreelanceAPIService {
    private let session: URLSession
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    init(session: URLSession = .shared) {
        self.session = session
        self.encoder = JSONEncoder()
        self.decoder = JSONDecoder()
        encoder.dateEncodingStrategy = .iso8601
        decoder.dateDecodingStrategy = .iso8601
    }

    func fetchMilestones(walletAddress: String) async throws -> [AtheraFreelanceMilestone] {
        guard AtheraBackendConfig.hasBackendURL else {
            return []
        }
        guard
            let escapedWallet = walletAddress.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
            let url = URL(string: "\(AtheraBackendConfig.backendBaseURL)/api/freelance/milestones?wallet=\(escapedWallet)")
        else {
            return []
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        guard (200...299).contains(httpResponse.statusCode) else {
            throw URLError(.badServerResponse)
        }

        let envelope = try decoder.decode(FreelanceMilestoneListEnvelope.self, from: data)
        return envelope.items
    }

    func upsertMilestone(_ milestone: AtheraFreelanceMilestone) async throws -> AtheraFreelanceMilestone {
        guard let url = URL(string: "\(AtheraBackendConfig.backendBaseURL)/api/freelance/milestones") else {
            throw URLError(.badURL)
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try encoder.encode(milestone)

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        guard (200...299).contains(httpResponse.statusCode) else {
            throw URLError(.badServerResponse)
        }

        return try decoder.decode(AtheraFreelanceMilestone.self, from: data)
    }

    func updateMilestoneStatus(
        milestoneID: UUID,
        walletAddress: String,
        status: AtheraFreelanceMilestoneStatus,
        transactionHash: String?,
        onchainMilestoneID: String?
    ) async throws -> AtheraFreelanceMilestone {
        guard
            let escapedWallet = walletAddress.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
            let url = URL(string: "\(AtheraBackendConfig.backendBaseURL)/api/freelance/milestones/\(milestoneID.uuidString)?wallet=\(escapedWallet)")
        else {
            throw URLError(.badURL)
        }

        let payload = FreelanceMilestoneStatusUpdateRequest(
            status: status,
            lastTransactionHash: transactionHash,
            onchainMilestoneID: onchainMilestoneID
        )

        var request = URLRequest(url: url)
        request.httpMethod = "PATCH"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try encoder.encode(payload)

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw URLError(.badServerResponse)
        }
        guard (200...299).contains(httpResponse.statusCode) else {
            throw URLError(.badServerResponse)
        }

        return try decoder.decode(AtheraFreelanceMilestone.self, from: data)
    }
}

private struct FreelanceMilestoneListEnvelope: Codable {
    let items: [AtheraFreelanceMilestone]
}

private struct FreelanceMilestoneStatusUpdateRequest: Codable {
    let status: AtheraFreelanceMilestoneStatus
    let lastTransactionHash: String?
    let onchainMilestoneID: String?
}
