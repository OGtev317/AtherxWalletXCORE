//
//  ContentView.swift
//  AtheraVerse
//
//  Created by Tevin smith on 6/10/26.
//

import SwiftUI
import Security
import UIKit
import CoreImage.CIFilterBuiltins
import Web3Core
import CryptoSwift

struct ContentView: View {
    private let network = AtheraNetwork.mainnet
    private let passportService = AtheraPassportService()
    private let tabBarClearance: CGFloat = 32
    @AppStorage("hasSeenWalletXAtheraWelcome") private var hasSeenWelcome = false
    @AppStorage("athera.forceWelcomeScreen") private var forceWelcomeScreen = false
    
    init(initialWalletSheet: WalletAccessMode? = nil, startThirdwebSignIn: Bool = false) {
        _walletSheet = State(initialValue: initialWalletSheet)
        _showThirdwebSignIn = State(initialValue: startThirdwebSignIn)
    }

    @StateObject private var walletViewModel = AtheraWalletViewModel()
    @StateObject private var walletStore = AtheraWalletStore()
    @StateObject private var freelanceService = AtheraFreelanceMVPService()
    @StateObject private var l3ViewModel = AtheraVerseL3ViewModel()
    @State private var walletSheet: WalletAccessMode?
    @State private var isNetworkAdded = false
    @State private var transientMessage = ""
    @State private var selectedHomeToken: HomeDisplayToken = .waax

    @State private var swapMode: SwapMode = .avaxToRARX
    @State private var swapAmount = "1"
    @State private var swapExpectedAmount = "1"
    @State private var sendAsset: SendAsset = .waax
    @State private var sendAmount = SendAsset.waax.defaultAmount
    @State private var sendRecipient = ""
    @State private var preparedTransaction: AtheraPreparedTransaction?
    @State private var preparedTransactionNetwork: SendNetwork = .athera
    @State private var sendPreview: AtheraSendPreview?
    @State private var isBroadcasting = false
    @State private var showingSendReview = false
    @State private var freelanceClientAddress = ""
    @State private var freelanceAmount = "250"
    @State private var freelanceDueDate = Date().addingTimeInterval(3 * 24 * 60 * 60)
    @State private var freelanceMetadataURI = "ipfs://brief-or-invoice-json"

    @State private var fiatOnrampTarget: AtheraThirdwebOnrampTarget = .rarx
    @State private var fiatOnrampAmount = AtheraThirdwebOnrampTarget.rarx.defaultAmount
    @State private var fiatOnrampQuote: AtheraThirdwebOnrampQuote?
    @State private var isPreparingFiatOnramp = false
    @State private var checkoutSheet: AtheraCheckoutSheet?
    @State private var showThirdwebSignIn = false
    @State private var showLogoutConfirmation = false
    @State private var pendingFreelanceAction: PendingFreelanceAction?
    @State private var pendingPassportAction: PendingPassportAction?
    @State private var showPassportCamera = false
    @State private var lastTransactionHash = ""
    @State private var lastTransactionNetwork: SendNetwork = .athera
    @State private var passportSelfieImage: UIImage?
    @State private var passportLivenessPrompt = PassportLivenessPrompt.random()
    @AppStorage("athera.passport.livenessConfirmed") private var passportLivenessConfirmed = false
    @State private var passportBackendChallenge: AtheraPassportChallenge?
    @State private var passportBackendVerification: AtheraPassportVerification?
    @State private var passportBackendAuthorization: AtheraPassportAuthorization?
    @State private var passportPaymentTransactionHash = ""
    @State private var isPassportWorking = false
    @AppStorage("athera.passport.id") private var passportID = ""
    @AppStorage("athera.passport.status") private var passportStatus = "Unverified"
    @AppStorage("athera.passport.createdAt") private var passportCreatedAt = ""
    @AppStorage("athera.passport.selfieDigest") private var passportSelfieDigest = ""
    @AppStorage("athera.passport.livenessPrompt") private var passportVerifiedPrompt = ""
    @AppStorage("athera.passport.verificationCode") private var passportVerificationCode = ""
    @AppStorage("athera.passport.authorizationJSON") private var passportAuthorizationJSON = ""
    @State private var currentPassportRecord: AtheraPassportRecord?
    @State private var isLoadingCurrentPassport = false
    @State private var currentPassportMessage = ""
    @State private var isWalletSendPanelVisible = false
    @State private var walletSendRevealCount = 0

    var body: some View {
        NavigationStack {
            walletDashboard
            .tint(AtheraTheme.electricMint)
            .background(AtheraTheme.background)
            .sheet(item: $walletSheet) { mode in
                WalletAccessSheet(mode: mode, walletStore: walletStore) { address in
                    walletViewModel.walletAddress = address
                    Task {
                        await walletViewModel.refresh()
                        await freelanceService.bootstrap(walletAddress: address)
                    }
                }
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
            }
            .sheet(item: $checkoutSheet) { checkout in
                NavigationStack {
                    AtheraSafariView(url: checkout.url)
                        .ignoresSafeArea()
                        .navigationTitle(checkout.title)
                        .navigationBarTitleDisplayMode(.inline)
                }
            }
            .sheet(isPresented: $showThirdwebSignIn) {
                ThirdwebSignInSheet(walletStore: walletStore) { address in
                    walletViewModel.walletAddress = address
                    Task {
                        await walletViewModel.refresh()
                        await freelanceService.bootstrap(walletAddress: address)
                    }
                }
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
            }
            .sheet(isPresented: $showPassportCamera) {
                AtheraSelfieCaptureView(image: $passportSelfieImage) { image in
                    passportSelfieDigest = selfieDigest(for: image)
                    passportLivenessConfirmed = false
                }
                .ignoresSafeArea()
            }
            .sheet(isPresented: $showingSendReview) {
                transactionReviewSheet
            }
            .alert("Log out to welcome screen?", isPresented: $showLogoutConfirmation) {
                Button("Cancel", role: .cancel) {}
                Button("Log Out", role: .destructive) {
                    logoutToWelcome()
                }
            } message: {
                Text("Your wallet session stays saved so you can sign in quickly next time.")
            }
            .task {
                if let savedAddress = walletStore.savedAddress {
                    walletViewModel.walletAddress = savedAddress
                    if transientMessage.isEmpty && walletStore.hasSavedSecret {
                        transientMessage = "Wallet created locally. Back up before funding."
                    }
                }
                await walletViewModel.refresh()
                await l3ViewModel.refresh(walletAddress: walletViewModel.walletAddress)
                if AtheraAddressValidator.isValidEVMAddress(walletViewModel.walletAddress) {
                    await freelanceService.bootstrap(walletAddress: walletViewModel.walletAddress)
                }
            }
            .onChange(of: sendAsset) { _, newValue in
                sendAmount = newValue.defaultAmount
            }
            .onChange(of: walletViewModel.walletAddress) { _, address in
                Task { await l3ViewModel.refresh(walletAddress: address) }
            }
        }
    }

    private var walletDashboard: some View {
        ScrollViewReader { scrollProxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    dashboardHeader
                    balancePanel
                    quickActions
                    receivePanel
                    lastTransactionPanel

                    if isWalletSendPanelVisible {
                        sendPanel
                            .id(WalletScrollTarget.sendPanel)
                    }

                    tokenList
                    tokenDetailsPanel
                    networkPanel
                    atheraVerseL3Panel
                    diagnosticsPanel
                }
                .padding(.horizontal, 18)
                .padding(.top, 18)
                .padding(.bottom, tabBarClearance)
            }
            .onChange(of: walletSendRevealCount) { _, _ in
                DispatchQueue.main.async {
                    withAnimation(.snappy(duration: 0.35)) {
                        scrollProxy.scrollTo(WalletScrollTarget.sendPanel, anchor: .top)
                    }
                }
            }
        }
        .background(AtheraTheme.background.ignoresSafeArea())
    }

    private var swapView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SectionHeader(title: "Swap", actionTitle: "AVAX <-> rARX")
                swapPanel
                diagnosticsPanel
            }
            .padding(18)
            .padding(.bottom, tabBarClearance)
        }
        .background(AtheraTheme.background.ignoresSafeArea())
    }

    private var freelanceView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SectionHeader(title: "Freelancer MVP", actionTitle: "Escrow + Invoices")
                freelanceEscrowPanel
                freelanceMilestonesPanel
                diagnosticsPanel
            }
            .padding(18)
            .padding(.bottom, tabBarClearance)
        }
        .background(AtheraTheme.background.ignoresSafeArea())
    }

    private var applyPassportView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SectionHeader(title: "Apply for Passport", actionTitle: passportStatus)
                passportHeroPanel
                passportFeesRulesPanel
                passportSecurityPanel
                passportVerificationPanel
                passportOnchainPanel
                passportProofPanel
                passportPrivacyPanel
            }
            .padding(18)
            .padding(.bottom, tabBarClearance)
        }
        .background(AtheraTheme.background.ignoresSafeArea())
    }

    private var currentPassportView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SectionHeader(title: "Passport Card", actionTitle: currentPassportRecord == nil ? "Registry" : "Found")
                currentPassportHeroPanel
                currentPassportDetailsPanel
                passportSecurityPanel
            }
            .padding(18)
            .padding(.bottom, tabBarClearance)
        }
        .background(AtheraTheme.background.ignoresSafeArea())
        .task {
            if currentPassportRecord == nil && AtheraAddressValidator.isValidEVMAddress(walletViewModel.walletAddress) {
                await refreshCurrentPassport()
            }
        }
    }

    private var currentPassportHeroPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            passportIDTemplate

            HStack(spacing: 10) {
                Button {
                    Task {
                        await refreshCurrentPassport()
                    }
                } label: {
                    Label(isLoadingCurrentPassport ? "Checking Registry" : "Refresh Passport Card", systemImage: "arrow.clockwise.circle.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                }
                .buttonStyle(.borderedProminent)
                .tint(AtheraTheme.electricMint)
                .disabled(isLoadingCurrentPassport)
            }

            if !currentPassportMessage.isEmpty {
                Text(currentPassportMessage)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(currentPassportRecord == nil ? AtheraTheme.solarGold : AtheraTheme.electricMint)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(AtheraTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
        }
    }

    @ViewBuilder
    private var passportIDTemplate: some View {
        let record = currentPassportRecord

        if isFirstPassportRecord(record) {
            firstPassportIDCard(record: record)
        } else {
            dynamicPassportIDCard(record: record)
        }
    }

    private func firstPassportIDCard(record: AtheraPassportRecord?) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(AtheraAssets.passportIDOneName)
                .resizable()
                .scaledToFit()
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(AtheraTheme.electricMint.opacity(0.38), lineWidth: 1)
                }
                .shadow(color: AtheraTheme.deepNavy.opacity(0.18), radius: 22, y: 12)
                .accessibilityLabel("Athera Passport ID card number one")

            HStack(spacing: 10) {
                Label(record?.status == "Active" ? "Registry verified" : "Registry loaded", systemImage: "checkmark.seal.fill")
                    .font(.caption.weight(.black))
                    .foregroundStyle(record?.status == "Active" ? AtheraTheme.electricMint : AtheraTheme.solarGold)

                Spacer()

                Text("Passport \(passportDocumentNumber(record))")
                    .font(.caption.monospaced().weight(.bold))
                    .foregroundStyle(AtheraTheme.dimText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                    .textSelection(.enabled)
            }
            .padding(.horizontal, 12)
        }
    }

    private func dynamicPassportIDCard(record: AtheraPassportRecord?) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("ATHERA PASSPORT")
                        .font(.caption.weight(.black))
                        .tracking(1.8)
                    Text("Security Credential for Avalanche L1s")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.74))
                }

                Spacer()
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .background(Color.black)

            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .center, spacing: 10) {
                    Text("PASSPORT CARD")
                        .font(.caption.weight(.black))
                        .tracking(2.0)
                        .foregroundStyle(AtheraTheme.primaryText)

                    Spacer()

                    Text("ATHERA L1")
                        .font(.caption2.weight(.black))
                        .tracking(1.2)
                        .foregroundStyle(AtheraTheme.dimText)
                }

                HStack(alignment: .top, spacing: 14) {
                    passportPhotoBlock(record: record)

                    VStack(alignment: .leading, spacing: 9) {
                        HStack(alignment: .top, spacing: 10) {
                            passportCardField(title: "Passport No.", value: passportDocumentNumber(record))
                            passportARXTokenMark
                        }

                        passportCardField(title: "Wallet holder", value: record.map { shortAddress($0.wallet) } ?? "Connect wallet")

                        HStack(alignment: .top, spacing: 10) {
                            passportCardField(title: "Human", value: record == nil ? "Not verified" : "Verified")
                            passportCardField(title: "Level", value: record?.verificationLevel ?? "Not issued")
                        }

                        HStack(alignment: .top, spacing: 10) {
                            passportCardField(title: "Issue date", value: record?.createdAt ?? "Not issued")
                            passportCardField(title: "Expire date", value: record?.expirationDate ?? "Mint Passport first")
                        }
                    }
                }

                Divider()
                    .overlay(AtheraTheme.border)

                HStack(spacing: 10) {
                    passportMiniField(title: "Network", value: "Athera L1")
                    passportMiniField(title: "Chain ID", value: "\(AtheraConstants.chainID)")
                    passportMiniField(title: "Credential", value: "Avalanche security")
                }

                Text(passportMachineReadableLine(record))
                    .font(.caption2.monospaced().weight(.semibold))
                    .foregroundStyle(AtheraTheme.dimText)
                    .lineLimit(2)
                    .minimumScaleFactor(0.72)
                    .padding(.top, 2)
                    .textSelection(.enabled)
            }
            .padding(18)
            .background(passportCardBackground)
        }
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: [AtheraTheme.electricMint.opacity(0.42), AtheraTheme.solarGold.opacity(0.32), AtheraTheme.border],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        }
        .shadow(color: AtheraTheme.deepNavy.opacity(0.10), radius: 24, y: 14)
    }

    private func isFirstPassportRecord(_ record: AtheraPassportRecord?) -> Bool {
        record?.id == "1" || passportID == "1"
    }

    private var passportARXTokenMark: some View {
        ZStack {
            Circle()
                .fill(Color.white.opacity(0.18))
                .shadow(color: AtheraTheme.deepNavy.opacity(0.04), radius: 7, x: 0, y: 3)

            Image(AtheraAssets.arxLogoName)
                .resizable()
                .scaledToFit()
                .padding(5)
                .clipShape(Circle())
                .opacity(0.76)

            Circle()
                .stroke(AtheraTheme.tokenLogoBorder.opacity(0.48), lineWidth: 1)
        }
        .frame(width: 44, height: 44)
        .accessibilityLabel("ARX token")
    }

    private var passportCardBackground: some View {
        ZStack {
            Image(AtheraAssets.arxLogoName)
                .resizable()
                .scaledToFill()
                .opacity(0.28)

            LinearGradient(
                colors: [
                    Color.white.opacity(0.86),
                    Color.white.opacity(0.62),
                    Color.white.opacity(0.78)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    private func passportPhotoBlock(record: AtheraPassportRecord?) -> some View {
        VStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [
                                AtheraTheme.deepNavy.opacity(0.92),
                                AtheraTheme.electricMint.opacity(0.22)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )

                Image(systemName: record == nil ? "person.crop.rectangle.badge.plus" : "person.crop.rectangle.badge.checkmark")
                    .font(.system(size: 42, weight: .semibold))
                    .foregroundStyle(record == nil ? AtheraTheme.solarGold : AtheraTheme.electricMint)
            }
            .frame(width: 112, height: 112)
            .clipShape(Circle())
            .overlay {
                Circle()
                    .stroke(.white.opacity(0.58), lineWidth: 1)
            }

            Text(record == nil ? "NO PHOTO" : "AVATAR")
                .font(.caption2.weight(.black))
                .tracking(1.3)
                .foregroundStyle(AtheraTheme.dimText)

            Text(record?.status ?? "Pending")
                .font(.caption.weight(.black))
                .tracking(0.9)
                .foregroundStyle(record?.status == "Active" ? AtheraTheme.electricMint : AtheraTheme.solarGold)
        }
        .frame(width: 112)
    }

    private func passportCardField(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title.uppercased())
                .font(.caption2.weight(.black))
                .tracking(1.0)
                .foregroundStyle(AtheraTheme.dimText)
            Text(value)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AtheraTheme.primaryText)
                .lineLimit(1)
                .truncationMode(.middle)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func passportMiniField(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title.uppercased())
                .font(.caption2.weight(.black))
                .tracking(0.8)
                .foregroundStyle(AtheraTheme.dimText)
            Text(value)
                .font(.caption.weight(.semibold))
                .foregroundStyle(AtheraTheme.primaryText)
                .lineLimit(2)
                .minimumScaleFactor(0.75)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.72), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(AtheraTheme.border, lineWidth: 1)
        }
    }

    private func passportDocumentNumber(_ record: AtheraPassportRecord?) -> String {
        guard let id = record?.id else { return "AP-NOT-ISSUED" }
        let paddedID = String(repeating: "0", count: max(0, 6 - id.count)) + id
        return "AP-\(paddedID)"
    }

    private func passportMachineReadableLine(_ record: AtheraPassportRecord?) -> String {
        guard let record else {
            return "P<ATHERA<PASSPORT<CARD<<<<<<<<<<<<<<<<<<<<<<<<<"
        }

        let passportID = passportDocumentNumber(record).replacingOccurrences(of: "-", with: "")
        let wallet = record.wallet.replacingOccurrences(of: "0x", with: "").uppercased()
        return "P<ATHERA<\(passportID)<<\(wallet.prefix(24))<<<<<<<<"
    }

    private var currentPassportDetailsPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Registry Record", actionTitle: currentPassportRecord?.status ?? "Not loaded")

            if let record = currentPassportRecord {
                PassportRegistryField(title: "Passport ID", value: record.id, systemImage: "number.circle.fill")
                PassportRegistryField(title: "Wallet", value: record.wallet, systemImage: "wallet.pass.fill")
                PassportRegistryField(title: "Status", value: record.status, systemImage: "checkmark.seal.fill")
                PassportRegistryField(title: "Verification level", value: record.verificationLevel, systemImage: "person.crop.circle.badge.checkmark")
                PassportRegistryField(title: "Created date", value: record.createdAt, systemImage: "calendar.badge.plus")
                PassportRegistryField(title: "Expiration date", value: record.expirationDate, systemImage: "calendar.badge.clock")
                PassportRegistryField(title: "Avatar status", value: record.avatarStatus, systemImage: "person.crop.square.fill")

                DisclosureGroup {
                    VStack(alignment: .leading, spacing: 8) {
                        diagnosticRow(title: "Issuer", value: record.issuer)
                        diagnosticRow(title: "Proof Hash", value: record.proofHash)
                        diagnosticRow(title: "Registry", value: AtheraConstants.passportRegistryContractAddress)
                    }
                } label: {
                    Label("Advanced on-chain fields", systemImage: "link.circle.fill")
                        .font(.subheadline.weight(.semibold))
                }
                .tint(AtheraTheme.electricMint)
            } else {
                Text("No Passport record is loaded yet. Tap Check Passport Status to query `passportOf(wallet)` and `passports(id)` on the Athera registry.")
                    .font(.subheadline)
                    .foregroundStyle(AtheraTheme.mutedText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .background(AtheraTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(AtheraTheme.border, lineWidth: 1)
        }
    }

    private var passportHeroPanel: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 14) {
                ZStack {
                    Circle()
                        .fill(AtheraTheme.solarGold.opacity(0.16))
                    Image(systemName: "person.crop.circle.badge.checkmark")
                        .font(.system(size: 34, weight: .semibold))
                        .foregroundStyle(AtheraTheme.solarGold)
                }
                .frame(width: 68, height: 68)

                VStack(alignment: .leading, spacing: 8) {
                    Text("Human verification for Athera Wallet")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(AtheraTheme.primaryText)
                    Text("Verify wallet ownership plus a live selfie challenge. Raw selfie data is not stored in this MVP; the app keeps only a proof hash and verification code.")
                        .font(.subheadline)
                        .foregroundStyle(AtheraTheme.mutedText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            PassportNextStepCard(
                step: passportCurrentStep,
                totalSteps: 5,
                title: passportNextStepTitle,
                detail: passportNextStepDetail,
                accent: passportStatus == "Submitted On-chain" ? AtheraTheme.electricMint : AtheraTheme.solarGold
            )

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                PassportStatusPill(title: "Wallet", value: hasPassportWallet ? "Linked" : "Missing", isComplete: hasPassportWallet)
                PassportStatusPill(title: "Selfie", value: hasPassportSelfie ? "Ready" : "Needed", isComplete: hasPassportSelfie)
                PassportStatusPill(title: "Liveness", value: passportLivenessConfirmed ? "Passed" : "Open", isComplete: passportLivenessConfirmed)
                PassportStatusPill(title: "Chain", value: passportChainStatusValue, isComplete: passportChainStatusComplete)
            }

            Button {
                handlePassportPrimaryAction()
            } label: {
                Label(passportPrimaryChainActionTitle, systemImage: passportPrimaryActionIcon)
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
            }
            .buttonStyle(.borderedProminent)
            .tint(passportStatus == "Submitted On-chain" ? AtheraTheme.electricMint : AtheraTheme.solarGold)
            .disabled(isPassportWorking)

            Text(passportPrimaryActionHelp)
                .font(.caption)
                .foregroundStyle(AtheraTheme.mutedText)
                .fixedSize(horizontal: false, vertical: true)

            if let passportBlockingReason {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "info.circle.fill")
                        .foregroundStyle(AtheraTheme.solarGold)
                    Text(passportBlockingReason)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AtheraTheme.mutedText)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(12)
                .background(AtheraTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }

            if !transientMessage.isEmpty {
                Text(transientMessage)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(transientMessage.hasPrefix("Sent:") || passportStatus == "Submitted On-chain" ? AtheraTheme.electricMint : AtheraTheme.solarGold)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(AtheraTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }

            if canResetPassportForWalletSwitch {
                DisclosureGroup {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Use this only when testing with a different wallet or when the local proof belongs to the wrong wallet. It clears local Passport data, but it does not remove anything already written on-chain.")
                            .font(.caption)
                            .foregroundStyle(AtheraTheme.mutedText)
                            .fixedSize(horizontal: false, vertical: true)

                        Button(role: .destructive) {
                            resetPassportForWalletSwitch()
                        } label: {
                            Label("Reset Local Passport Data", systemImage: "arrow.counterclockwise.circle.fill")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .frame(height: 44)
                        }
                        .buttonStyle(.bordered)
                        .tint(AtheraTheme.coral)
                    }
                } label: {
                    Label("Testing / Wallet Switch Options", systemImage: "wrench.and.screwdriver.fill")
                        .font(.subheadline.weight(.semibold))
                }
                .tint(AtheraTheme.mutedText)
            }
        }
        .padding(16)
        .background(
            LinearGradient(
                colors: [AtheraTheme.surface, AtheraTheme.surfaceElevated],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 18, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(AtheraTheme.border, lineWidth: 1)
        }
    }

    private var passportFeesRulesPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "Fees & Rules", actionTitle: "\(AtheraConstants.passportRequiredFeeRARX) \(AtheraConstants.rarxSymbol)")

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    PassportFeeCard(
                        title: "Create",
                        amount: "\(AtheraConstants.passportCreationFeeRARX) \(AtheraConstants.rarxSymbol)",
                        detail: "Passport issue fee"
                    )
                    PassportFeeCard(
                        title: "Verify",
                        amount: "\(AtheraConstants.passportVerificationTierFeeRARX) \(AtheraConstants.rarxSymbol)",
                        detail: "All-level verification"
                    )
                }

                HStack(spacing: 10) {
                    PassportFeeCard(
                        title: "Total Mint",
                        amount: "\(AtheraConstants.passportRequiredFeeRARX) \(AtheraConstants.rarxSymbol)",
                        detail: "Create + verify"
                    )
                    PassportFeeCard(
                        title: "Avatar",
                        amount: "\(AtheraConstants.passportAvatarUpdateFeeRARX) \(AtheraConstants.rarxSymbol)",
                        detail: "Charged after first avatar"
                    )
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                PassportRuleRow(
                    title: "One Passport per wallet",
                    detail: "The registry blocks a second active Passport for the same wallet.",
                    systemImage: "person.crop.circle.badge.exclamationmark"
                )
                PassportRuleRow(
                    title: "WAAX pays gas",
                    detail: "rARX is the Passport fee token. WAAX is still required in the wallet to send the Athera transaction.",
                    systemImage: "fuelpump.fill"
                )
                PassportRuleRow(
                    title: "Issuer authorization required",
                    detail: "The backend must verify liveness and sign a mint authorization before the wallet can submit on-chain.",
                    systemImage: "signature"
                )
                PassportRuleRow(
                    title: "Selfie stays off-chain",
                    detail: "The MVP stores proof and nullifier hashes on-chain, not the raw selfie image.",
                    systemImage: "eye.slash.fill"
                )
                PassportRuleRow(
                    title: "Avatar locks until expiration",
                    detail: "After a Passport has an avatar, it cannot be changed again until the Passport expires.",
                    systemImage: "lock.fill"
                )
            }

            DisclosureGroup {
                VStack(alignment: .leading, spacing: 8) {
                    diagnosticRow(title: "Registry", value: AtheraConstants.passportRegistryContractAddress)
                    diagnosticRow(title: "Treasury", value: AtheraConstants.passportTreasuryWallet)
                    diagnosticRow(title: "Payment Mode", value: AtheraConstants.passportPaymentMode)
                    diagnosticRow(title: "Fee Token", value: AtheraConstants.rarxContractAddress)
                }
            } label: {
                Label("On-chain fee source", systemImage: "link.circle.fill")
                    .font(.subheadline.weight(.semibold))
            }
            .tint(AtheraTheme.electricMint)
        }
        .padding(16)
        .background(AtheraTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(AtheraTheme.border, lineWidth: 1)
        }
    }

    private var passportSecurityPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "Cross-chain Security", actionTitle: "Avalanche first")

            Text("Athera Passport is a wallet security credential. A dApp can check the Athera registry before allowing protected actions like escrow releases, DAO votes, token claims, or high-risk payments.")
                .font(.subheadline)
                .foregroundStyle(AtheraTheme.mutedText)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 10) {
                PassportRuleRow(
                    title: "Registry is the source of truth",
                    detail: "The Passport tab reads the on-chain registry. External apps should check active, unexpired, non-revoked status before granting access.",
                    systemImage: "shield.lefthalf.filled"
                )
                PassportRuleRow(
                    title: "Avalanche dApp gate",
                    detail: "Start with Avalanche apps calling the Passport verifier API, then move high-value checks into verifier contracts when needed.",
                    systemImage: "snowflake"
                )
                PassportRuleRow(
                    title: "One credential, many chains",
                    detail: "Other chains cannot be protected automatically; they become protected when their app or contract chooses to verify Athera Passport status.",
                    systemImage: "link.badge.plus"
                )
                PassportRuleRow(
                    title: "Privacy-first security",
                    detail: "Apps should receive status, level, expiration, and proof hashes. They should not receive raw selfie data or private identity documents.",
                    systemImage: "lock.shield.fill"
                )
            }

            DisclosureGroup {
                VStack(alignment: .leading, spacing: 8) {
                    diagnosticRow(title: "Verifier API", value: "/api/passport/security?walletAddress=0x...")
                    diagnosticRow(title: "Registry Method", value: "isPassportValid(address)")
                    diagnosticRow(title: "Reference Chain", value: "Athera L1, chain \(AtheraConstants.chainID)")
                    diagnosticRow(title: "First Target", value: "Avalanche C-Chain and Avalanche L1 builder apps")
                }
            } label: {
                Label("Builder integration path", systemImage: "curlybraces.square.fill")
                    .font(.subheadline.weight(.semibold))
            }
            .tint(AtheraTheme.electricMint)
        }
        .padding(16)
        .background(AtheraTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(AtheraTheme.border, lineWidth: 1)
        }
    }

    private var passportVerificationPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "Verify", actionTitle: passportCanVerify ? "Ready" : "3 Steps")

            VStack(alignment: .leading, spacing: 12) {
                PassportStepRow(
                    title: "1. Link wallet",
                    detail: hasPassportWallet ? walletViewModel.walletAddress : "Import or connect the wallet that will own this Passport.",
                    systemImage: "wallet.pass.fill",
                    isComplete: hasPassportWallet
                )

                PassportStepRow(
                    title: "2. Create selfie proof",
                    detail: hasPassportSelfie ? "Selfie proof hash: \(shortHash(passportSelfieDigest))" : "Take a selfie to prove a real person is present.",
                    systemImage: "camera.fill",
                    isComplete: hasPassportSelfie
                )

                PassportStepRow(
                    title: "3. Complete liveness",
                    detail: passportLivenessConfirmed ? activePassportChallengeTitle : "Follow the challenge, then tap I Completed It.",
                    systemImage: "faceid",
                    isComplete: passportLivenessConfirmed
                )

                PassportStepRow(
                    title: "4. Mint authorization",
                    detail: activePassportAuthorization == nil ? "Create a backend authorization before the wallet can mint on-chain." : "Authorization is ready for on-chain mint review.",
                    systemImage: "signature",
                    isComplete: activePassportAuthorization != nil
                )
            }

            if let passportSelfieImage {
                Image(uiImage: passportSelfieImage)
                    .resizable()
                    .scaledToFill()
                    .frame(height: 190)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(alignment: .bottomLeading) {
                        Text("Session selfie preview")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AtheraTheme.primaryText)
                            .padding(10)
                            .background(.black.opacity(0.45), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .padding(10)
                    }
            }

            Text("Challenge: \(activePassportChallengeInstruction)")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AtheraTheme.solarGold)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(AtheraTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

            VStack(alignment: .leading, spacing: 10) {
                Button {
                    Task {
                        await requestPassportChallenge()
                    }
                } label: {
                    Label(passportBackendChallenge == nil ? "Get Liveness Challenge" : "Refresh Challenge", systemImage: "arrow.triangle.2.circlepath")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                }
                .buttonStyle(.borderedProminent)
                .tint(AtheraTheme.solarGold)
                .disabled(!hasPassportWallet || isPassportWorking)

                Text(hasPassportWallet ? "Start here. The challenge tells the user what liveness action to perform." : "Import or connect a wallet before requesting a challenge.")
                    .font(.caption)
                    .foregroundStyle(AtheraTheme.mutedText)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 10) {
                    Button {
                        beginPassportSelfieCapture()
                    } label: {
                        Label(passportSelfieButtonTitle, systemImage: passportCameraAvailable ? "camera.circle.fill" : "sparkles")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                    }
                    .buttonStyle(.bordered)
                    .tint(AtheraTheme.electricMint)
                    .disabled(!hasPassportWallet)

                    Button {
                        passportLivenessConfirmed = true
                        transientMessage = "Liveness marked complete. Create the mint authorization next."
                    } label: {
                        Label("I Completed It", systemImage: "checkmark.circle.fill")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                    }
                    .buttonStyle(.bordered)
                    .tint(AtheraTheme.electricMint)
                    .disabled(!hasPassportSelfie)
                }

                if !passportCameraAvailable {
                    Text("Simulator camera is unavailable, so this creates a local test selfie proof for MVP testing.")
                        .font(.caption)
                        .foregroundStyle(AtheraTheme.mutedText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                Button {
                    Task {
                        await createAtheraPassport()
                    }
                } label: {
                    Label(isPassportWorking ? "Preparing Authorization" : activePassportAuthorization == nil ? "Create Mint Authorization" : "Refresh Mint Authorization", systemImage: "signature")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                }
                .buttonStyle(.borderedProminent)
                .tint(AtheraTheme.electricMint)
                .disabled(!passportCanVerify || isPassportWorking)

                if !passportCanVerify {
                    Text(passportBlockingReason ?? "Complete the required steps above before creating the mint authorization.")
                        .font(.caption)
                        .foregroundStyle(AtheraTheme.mutedText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(16)
        .background(AtheraTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(AtheraTheme.border, lineWidth: 1)
        }
    }

    private var passportOnchainPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "On-chain Mint", actionTitle: activePassportAuthorization == nil ? "Needs authorization" : "Ready")

            Text(activePassportAuthorization == nil ? "After liveness passes, create a mint authorization. Then the wallet signs one transaction to register the Passport on Athera." : "Authorization is ready. Review the transaction, confirm the signer, then send it to the Athera registry.")
                .font(.subheadline)
                .foregroundStyle(AtheraTheme.mutedText)
                .fixedSize(horizontal: false, vertical: true)

            diagnosticRow(title: "Registry", value: AtheraConstants.passportRegistryContractAddress)
            diagnosticRow(title: "Fee", value: "\(AtheraConstants.passportRequiredFeeRARX) \(AtheraConstants.rarxSymbol)")
            diagnosticRow(title: "Payment Mode", value: AtheraConstants.passportPaymentMode)

            DisclosureGroup {
                VStack(alignment: .leading, spacing: 8) {
                    Text("For the MVP, payment receipt enforcement can stay off. When enabled, paste the confirmed rARX payment transaction hash here before requesting authorization.")
                        .font(.caption)
                        .foregroundStyle(AtheraTheme.mutedText)
                        .fixedSize(horizontal: false, vertical: true)

                    TextField("Optional rARX payment tx hash", text: $passportPaymentTransactionHash)
                        .font(.caption.monospaced())
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(12)
                        .foregroundStyle(AtheraTheme.primaryText)
                        .background(AtheraTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
            } label: {
                Label("Advanced: rARX payment receipt", systemImage: "creditcard.and.123")
                    .font(.subheadline.weight(.semibold))
            }
            .tint(AtheraTheme.electricMint)

            if let passportBackendVerification {
                diagnosticRow(title: "Verification ID", value: passportBackendVerification.id)
                diagnosticRow(title: "Proof Hash", value: passportBackendVerification.proofHash)
            }

            if let authorization = activePassportAuthorization {
                diagnosticRow(title: "Issuer", value: authorization.issuer)
                diagnosticRow(title: "Authorization Digest", value: authorization.authorizationDigest)

                Button {
                    Task {
                        await reviewPassportMintTransaction()
                    }
                } label: {
                    Label(isPassportWorking ? "Preparing Review" : "Review On-chain Mint", systemImage: "doc.text.magnifyingglass")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                }
                .buttonStyle(.borderedProminent)
                .tint(AtheraTheme.solarGold)
                .disabled(isPassportWorking)
            } else if passportStatus == "Ready to Mint" {
                Text("Mint authorization is not saved. Tap Refresh Mint Authorization to generate a fresh on-chain authorization.")
                    .font(.caption)
                    .foregroundStyle(AtheraTheme.mutedText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .background(AtheraTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(AtheraTheme.border, lineWidth: 1)
        }
    }

    private var passportProofPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Passport Proof", actionTitle: passportID.isEmpty ? "Not issued" : "Issued")

            Text(passportID.isEmpty ? "No Passport proof exists yet. Complete the steps above to create a local proof and mint it on-chain." : "This is the shareable local proof summary. On-chain confirmation still comes from the registry transaction and Passport ID.")
                .font(.subheadline)
                .foregroundStyle(AtheraTheme.mutedText)
                .fixedSize(horizontal: false, vertical: true)

            diagnosticRow(title: "Passport ID", value: passportID.isEmpty ? "Create Passport to issue ID" : passportID)
            diagnosticRow(title: "Status", value: passportStatus)
            diagnosticRow(title: "Wallet", value: walletViewModel.walletAddress)
            diagnosticRow(title: "Selfie Hash", value: passportSelfieDigest.isEmpty ? "Not generated" : passportSelfieDigest)
            diagnosticRow(title: "Liveness", value: passportVerifiedPrompt.isEmpty ? passportLivenessPrompt.title : passportVerifiedPrompt)
            diagnosticRow(title: "Created", value: passportCreatedAt.isEmpty ? "Not issued" : passportCreatedAt)

            if !passportVerificationCode.isEmpty {
                Text(passportVerificationCode)
                    .font(.caption.monospaced())
                    .foregroundStyle(AtheraTheme.electricMint)
                    .textSelection(.enabled)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(AtheraTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                Button {
                    AtheraClipboard.copy(passportVerificationCode)
                    transientMessage = "Athera Passport verification copied"
                } label: {
                    Label("Copy Verification Code", systemImage: "doc.on.doc.fill")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                }
                .buttonStyle(.borderedProminent)
                .tint(AtheraTheme.electricMint)

                if activePassportAuthorization != nil {
                    Button {
                        Task {
                            await reviewPassportMintTransaction()
                        }
                    } label: {
                        Label("Mint Passport On-chain", systemImage: "link.badge.plus")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .frame(height: 46)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(AtheraTheme.solarGold)
                    .disabled(isPassportWorking)
                } else if passportStatus == "Ready to Mint" {
                    Button {
                        Task {
                            await createAtheraPassport()
                        }
                    } label: {
                        Label(passportCanVerify ? "Refresh Mint Authorization" : "Complete Liveness First", systemImage: "arrow.triangle.2.circlepath")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .frame(height: 46)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(AtheraTheme.solarGold)
                    .disabled(!passportCanVerify || isPassportWorking)

                    Text(passportCanVerify ? "This proof was created before the mint authorization was saved. Refresh once to unlock the on-chain mint button." : "Tap Get Challenge, Generate Simulator Selfie, and I Completed It to refresh the mint authorization.")
                        .font(.caption)
                        .foregroundStyle(AtheraTheme.mutedText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(16)
        .background(AtheraTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(AtheraTheme.border, lineWidth: 1)
        }
    }

    private var passportPrivacyPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Privacy Model", actionTitle: "MVP")
            Text("Athera Passport uses the wallet address as the account anchor, the selfie only for session verification, and a hash-based verification code for sharing. A production build should replace manual liveness confirmation with a real liveness service or on-device ML model.")
                .font(.subheadline)
                .foregroundStyle(AtheraTheme.mutedText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .background(AtheraTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(AtheraTheme.border, lineWidth: 1)
        }
    }

    private var hasPassportWallet: Bool {
        AtheraAddressValidator.isValidEVMAddress(walletViewModel.walletAddress)
    }

    private var hasPassportSelfie: Bool {
        !passportSelfieDigest.isEmpty
    }

    private var passportCanVerify: Bool {
        hasPassportWallet && hasPassportSelfie && passportLivenessConfirmed
    }

    private var passportChainStatusValue: String {
        if passportStatus == "Submitted On-chain" {
            return "Submitted"
        }
        if activePassportAuthorization != nil {
            return "Ready"
        }
        return "Pending"
    }

    private var passportChainStatusComplete: Bool {
        passportStatus == "Submitted On-chain" || activePassportAuthorization != nil
    }

    private var passportCurrentStep: Int {
        if passportStatus == "Submitted On-chain" {
            return 5
        }
        if activePassportAuthorization != nil {
            return 5
        }
        if passportCanVerify {
            return 4
        }
        if passportLivenessConfirmed {
            return 4
        }
        if hasPassportSelfie {
            return 3
        }
        if passportBackendChallenge != nil {
            return 2
        }
        if hasPassportWallet {
            return 1
        }
        return 1
    }

    private var passportNextStepTitle: String {
        if passportStatus == "Submitted On-chain" {
            return "Passport submitted on-chain"
        }
        if activePassportAuthorization != nil {
            return "Ready to send on-chain"
        }
        if passportCanVerify {
            return "Create mint authorization"
        }
        if !hasPassportWallet {
            return "Start by importing a wallet"
        }
        if passportBackendChallenge == nil {
            return "Get a liveness challenge"
        }
        if !hasPassportSelfie {
            return "Create the selfie proof"
        }
        if !passportLivenessConfirmed {
            return "Complete the liveness prompt"
        }
        return "Create mint authorization"
    }

    private var passportNextStepDetail: String {
        if passportStatus == "Submitted On-chain" {
            return "The registry accepted the mint transaction. The Passport proof can now be copied or inspected."
        }
        if activePassportAuthorization != nil {
            return "Review the transaction, confirm the signer, then send it to the Athera Passport registry."
        }
        if passportCanVerify {
            return "The wallet, selfie proof, and liveness step are complete. The backend can now sign the mint authorization."
        }
        if !hasPassportWallet {
            return "A Passport is owned by one wallet. Import or connect the wallet before creating proof data."
        }
        if passportBackendChallenge == nil {
            return "Request a short action prompt so the user knows what liveness movement to perform."
        }
        if !hasPassportSelfie {
            return passportCameraAvailable ? "Capture a selfie for this session." : "Use the simulator proof generator while testing on iOS Simulator."
        }
        if !passportLivenessConfirmed {
            return "Perform the challenge shown below, then mark the liveness step complete."
        }
        return "Create the backend authorization required for the on-chain mint."
    }

    private var passportPrimaryChainActionTitle: String {
        if passportStatus == "Submitted On-chain" {
            return "Passport Submitted"
        }
        if activePassportAuthorization != nil {
            return "Review & Send Passport Mint"
        }
        if passportCanVerify {
            return passportID.isEmpty ? "Create Mint Authorization" : "Refresh Mint Authorization"
        }
        if !hasPassportWallet {
            return "Import Wallet to Start"
        }
        if passportBackendChallenge == nil {
            return "Get Liveness Challenge"
        }
        if !hasPassportSelfie {
            return passportSelfieButtonTitle
        }
        if !passportLivenessConfirmed {
            return "I Completed Liveness"
        }
        return "Complete Liveness First"
    }

    private var passportPrimaryActionIcon: String {
        if passportStatus == "Submitted On-chain" {
            return "checkmark.seal.fill"
        }
        if activePassportAuthorization != nil {
            return "link.badge.plus"
        }
        if passportCanVerify {
            return "signature"
        }
        if !hasPassportWallet {
            return "wallet.pass.fill"
        }
        if passportBackendChallenge == nil {
            return "arrow.triangle.2.circlepath"
        }
        if !hasPassportSelfie {
            return passportCameraAvailable ? "camera.circle.fill" : "sparkles"
        }
        if !passportLivenessConfirmed {
            return "checkmark.circle.fill"
        }
        return "person.text.rectangle.fill"
    }

    private var passportPrimaryActionHelp: String {
        if passportStatus == "Submitted On-chain" {
            return "No more action is required for this wallet unless you are testing a different wallet."
        }
        if activePassportAuthorization != nil {
            return transactionCanSign ? "Your mint transaction is ready for review." : "You need an imported wallet key or relay session before the app can send this transaction."
        }
        return passportNextStepDetail
    }

    private var passportBlockingReason: String? {
        if passportStatus == "Submitted On-chain" {
            return nil
        }
        if activePassportAuthorization != nil && !transactionCanSign {
            return "Mint transaction is ready, but this app does not have a signer saved. Import the wallet key before sending."
        }
        if !hasPassportWallet {
            return "Blocked: no valid wallet is linked."
        }
        if passportBackendChallenge == nil {
            return "Next: request a liveness challenge."
        }
        if !hasPassportSelfie {
            return "Next: create the selfie proof for this session."
        }
        if !passportLivenessConfirmed {
            return "Next: complete the displayed liveness prompt."
        }
        if activePassportAuthorization == nil {
            return "Next: create the mint authorization."
        }
        return nil
    }

    private var transactionCanSign: Bool {
        walletStore.hasSavedSecret || walletStore.hasThirdwebSession
    }

    private var transactionSignerStatus: String {
        if walletStore.hasSavedSecret {
            return "Self-custody key saved"
        }
        if walletStore.hasThirdwebSession {
            return "Thirdweb relay session"
        }
        return "No signer saved"
    }

    private var transactionSendButtonTitle: String {
        if isBroadcasting {
            return "Sending..."
        }
        return transactionCanSign ? "Send Now" : "Import Wallet Key to Send"
    }

    private var passportCameraAvailable: Bool {
        #if targetEnvironment(simulator)
        return false
        #else
        return UIImagePickerController.isSourceTypeAvailable(.camera)
        #endif
    }

    private var passportSelfieButtonTitle: String {
        passportCameraAvailable ? "Take Selfie" : "Generate Simulator Selfie"
    }

    private var activePassportChallengeTitle: String {
        passportBackendChallenge?.promptTitle ?? passportLivenessPrompt.title
    }

    private var activePassportChallengeInstruction: String {
        passportBackendChallenge?.promptInstruction ?? passportLivenessPrompt.instruction
    }

    private var activePassportAuthorization: AtheraPassportAuthorization? {
        passportBackendAuthorization ?? storedPassportAuthorization()
    }

    private var canResetPassportForWalletSwitch: Bool {
        hasPassportSelfie
            || passportLivenessConfirmed
            || !passportID.isEmpty
            || !passportVerificationCode.isEmpty
            || activePassportAuthorization != nil
    }

    private func handlePassportPrimaryAction() {
        if passportStatus == "Submitted On-chain" {
            transientMessage = "Passport is already submitted on-chain for this wallet."
            return
        }

        if activePassportAuthorization != nil {
            Task {
                await reviewPassportMintTransaction()
            }
            return
        }

        if passportCanVerify {
            Task {
                await createAtheraPassport()
            }
            return
        }

        if !hasPassportWallet {
            walletSheet = .importWallet
            transientMessage = "Import or connect the wallet that will own this Passport."
            return
        }

        if passportBackendChallenge == nil {
            Task {
                await requestPassportChallenge()
            }
            return
        }

        if !hasPassportSelfie {
            beginPassportSelfieCapture()
            return
        }

        if !passportLivenessConfirmed {
            passportLivenessConfirmed = true
            transientMessage = "Liveness marked complete. Create the mint authorization next."
            return
        }

        transientMessage = "Complete wallet, selfie, and liveness first."
    }

    private func beginPassportSelfieCapture() {
        if passportCameraAvailable {
            showPassportCamera = true
        } else {
            simulatePassportSelfieCapture()
        }
    }

    private func simulatePassportSelfieCapture() {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 512, height: 512))
        passportSelfieImage = renderer.image { context in
            let rect = CGRect(x: 0, y: 0, width: 512, height: 512)
            UIColor(red: 0.08, green: 0.1, blue: 0.13, alpha: 1).setFill()
            context.fill(rect)

            UIColor(red: 0.96, green: 0.72, blue: 0.28, alpha: 0.9).setFill()
            context.cgContext.fillEllipse(in: CGRect(x: 156, y: 112, width: 200, height: 200))
            UIColor(red: 0.24, green: 0.91, blue: 0.73, alpha: 0.8).setStroke()
            context.cgContext.setLineWidth(12)
            context.cgContext.strokeEllipse(in: CGRect(x: 126, y: 82, width: 260, height: 260))

            let text = "Athera Passport"
            let attributes: [NSAttributedString.Key: Any] = [
                .foregroundColor: UIColor.white,
                .font: UIFont.systemFont(ofSize: 32, weight: .bold)
            ]
            text.draw(at: CGPoint(x: 120, y: 380), withAttributes: attributes)
        }

        let seed = [
            walletViewModel.walletAddress,
            passportLivenessPrompt.rawValue,
            ISO8601DateFormatter().string(from: Date())
        ].joined(separator: "|")
        passportSelfieDigest = "0x" + Array(seed.utf8).sha256().toHexString()
        passportLivenessConfirmed = false
        transientMessage = "Simulator selfie proof created"
    }

    private func newPassportPrompt() {
        passportLivenessPrompt = PassportLivenessPrompt.random(excluding: passportLivenessPrompt)
        passportLivenessConfirmed = false
        passportVerifiedPrompt = ""
        passportBackendChallenge = nil
        passportBackendVerification = nil
        passportBackendAuthorization = nil
        passportAuthorizationJSON = ""
        transientMessage = "New Passport liveness prompt loaded"
    }

    private func resetPassportForWalletSwitch() {
        passportSelfieImage = nil
        passportSelfieDigest = ""
        passportLivenessConfirmed = false
        passportVerifiedPrompt = ""
        passportBackendChallenge = nil
        passportBackendVerification = nil
        passportBackendAuthorization = nil
        passportPaymentTransactionHash = ""
        passportID = ""
        passportStatus = "Unverified"
        passportCreatedAt = ""
        passportVerificationCode = ""
        passportAuthorizationJSON = ""
        pendingPassportAction = nil
        if preparedTransaction?.title == "Create Athera Passport" {
            preparedTransaction = nil
            sendPreview = nil
            showingSendReview = false
        }
        transientMessage = "Passport reset. Import or switch wallet, then create a fresh Passport."
    }

    private func refreshCurrentPassport() async {
        guard AtheraAddressValidator.isValidEVMAddress(walletViewModel.walletAddress) else {
            currentPassportRecord = nil
            currentPassportMessage = "Import or connect a valid wallet before checking Passport status."
            return
        }

        isLoadingCurrentPassport = true
        currentPassportMessage = "Reading Passport registry..."
        defer { isLoadingCurrentPassport = false }

        do {
            let reader = try AtheraPassportRegistryReader()
            let record = try await reader.fetchPassport(wallet: walletViewModel.walletAddress)
            currentPassportRecord = record
            currentPassportMessage = "Passport #\(record.id) loaded from Athera registry."
        } catch {
            currentPassportRecord = nil
            currentPassportMessage = error.localizedDescription
        }
    }

    private func requestPassportChallenge() async {
        guard hasPassportWallet else {
            transientMessage = "Link a valid wallet before requesting a challenge"
            return
        }

        isPassportWorking = true
        transientMessage = ""
        defer { isPassportWorking = false }

        do {
            let challenge = try await passportService.requestChallenge(walletAddress: walletViewModel.walletAddress)
            passportBackendChallenge = challenge
            passportBackendVerification = nil
            passportBackendAuthorization = nil
            passportAuthorizationJSON = ""
            passportLivenessConfirmed = false
            passportVerifiedPrompt = ""
            transientMessage = "Passport challenge loaded"
        } catch {
            transientMessage = error.localizedDescription
        }
    }

    private func createAtheraPassport() async {
        guard passportCanVerify else {
            transientMessage = "Complete wallet, selfie, and liveness first"
            return
        }

        isPassportWorking = true
        transientMessage = ""
        defer { isPassportWorking = false }

        do {
            let challenge: AtheraPassportChallenge
            if let currentChallenge = passportBackendChallenge {
                challenge = currentChallenge
            } else {
                let newChallenge = try await passportService.requestChallenge(walletAddress: walletViewModel.walletAddress)
                passportBackendChallenge = newChallenge
                challenge = newChallenge
            }

            let verification = try await passportService.verify(
                walletAddress: walletViewModel.walletAddress,
                challengeId: challenge.id,
                selfieHash: passportSelfieDigest,
                livenessCompleted: passportLivenessConfirmed
            )
            passportBackendVerification = verification

            let paymentHash = passportPaymentTransactionHash.trimmingCharacters(in: .whitespacesAndNewlines)
            let authorization = try await passportService.authorize(
                walletAddress: walletViewModel.walletAddress,
                verificationId: verification.id,
                paymentTransactionHash: paymentHash.isEmpty ? nil : paymentHash
            )
            passportBackendAuthorization = authorization
            storePassportAuthorization(authorization)
            preparedTransaction = try AtheraTransactionBuilder.makeAtheraPassportCreate(authorization: authorization)
            preparedTransactionNetwork = .athera
            pendingFreelanceAction = nil
            pendingPassportAction = PendingPassportAction(
                passportID: "AP-" + String(verification.proofHash.dropFirst(2).prefix(10)).uppercased(),
                verificationID: verification.id,
                proofHash: verification.proofHash
            )

            if let preparedTransaction {
                do {
                    let sendService = try makeSendService(network: .athera)
                    sendPreview = try await sendService.preview(
                        from: walletViewModel.walletAddress,
                        preparedTransaction: preparedTransaction
                    )
                } catch {
                    sendPreview = nil
                    transientMessage = "Passport authorization ready. Gas preview unavailable: \(error.localizedDescription)"
                }
            }

            updateLocalPassportProof(
                proofHash: verification.proofHash,
                selfieHash: verification.selfieHash,
                promptTitle: verification.promptTitle,
                issuedAt: verification.createdAt,
                status: "Ready to Mint",
                transactionHash: nil
            )
            if transientMessage.isEmpty || !transientMessage.contains("Gas preview unavailable") {
                transientMessage = "Passport authorization ready. Review and send the on-chain transaction."
            }
            showingSendReview = true
        } catch {
            transientMessage = error.localizedDescription
        }
    }

    private func reviewPassportMintTransaction() async {
        guard let authorization = activePassportAuthorization else {
            transientMessage = "Create Passport authorization first."
            return
        }

        isPassportWorking = true
        defer { isPassportWorking = false }

        do {
            preparedTransaction = try AtheraTransactionBuilder.makeAtheraPassportCreate(authorization: authorization)
            preparedTransactionNetwork = .athera
            pendingFreelanceAction = nil
            pendingPassportAction = PendingPassportAction(
                passportID: passportID,
                verificationID: passportBackendVerification?.id ?? "",
                proofHash: authorization.proofHash
            )

            if let preparedTransaction {
                do {
                    let sendService = try makeSendService(network: .athera)
                    sendPreview = try await sendService.preview(
                        from: walletViewModel.walletAddress,
                        preparedTransaction: preparedTransaction
                    )
                } catch {
                    sendPreview = nil
                    transientMessage = "Passport mint transaction ready. Gas preview unavailable: \(error.localizedDescription)"
                }
            }

            if transientMessage.isEmpty || !transientMessage.contains("Gas preview unavailable") {
                transientMessage = "Passport mint transaction ready."
            }
            showingSendReview = true
        } catch {
            transientMessage = error.localizedDescription
        }
    }

    private func storePassportAuthorization(_ authorization: AtheraPassportAuthorization) {
        do {
            let data = try JSONEncoder().encode(authorization)
            passportAuthorizationJSON = String(data: data, encoding: .utf8) ?? ""
        } catch {
            passportAuthorizationJSON = ""
        }
    }

    private func storedPassportAuthorization() -> AtheraPassportAuthorization? {
        guard let data = passportAuthorizationJSON.data(using: .utf8), !data.isEmpty else {
            return nil
        }
        return try? JSONDecoder().decode(AtheraPassportAuthorization.self, from: data)
    }

    private func updateLocalPassportProof(
        proofHash: String,
        selfieHash: String,
        promptTitle: String,
        issuedAt: String,
        status: String,
        transactionHash: String?
    ) {
        passportID = "AP-" + String(proofHash.dropFirst(2).prefix(10)).uppercased()
        passportStatus = status
        passportCreatedAt = issuedAt
        passportVerifiedPrompt = promptTitle
        var codeLines = [
            "Athera Passport Verification",
            "passportId=\(passportID)",
            "status=\(passportStatus)",
            "wallet=\(walletViewModel.walletAddress)",
            "chainId=\(AtheraConstants.chainID)",
            "registry=\(AtheraConstants.passportRegistryContractAddress)",
            "selfieHash=\(selfieHash)",
            "liveness=\(promptTitle)",
            "issuedAt=\(issuedAt)",
            "proof=\(proofHash)"
        ]
        if let transactionHash {
            codeLines.append("transactionHash=\(transactionHash)")
        }
        passportVerificationCode = codeLines.joined(separator: "\n")
    }

    private var transactionReviewSheet: some View {
        NavigationStack {
            Group {
                if let preparedTransaction {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            SectionHeader(title: preparedTransaction.title, actionTitle: preparedTransactionNetwork == .athera ? "Athera" : "Avalanche")

                            VStack(alignment: .leading, spacing: 10) {
                                HStack(alignment: .top, spacing: 10) {
                                    Image(systemName: "exclamationmark.triangle.fill")
                                        .foregroundStyle(AtheraTheme.solarGold)
                                    Text("Tiny-test first: send a small amount before moving meaningful funds. Confirm the recipient, network, token, gas, and signer.")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(AtheraTheme.primaryText)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .padding(12)
                                .background(AtheraTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                                diagnosticRow(title: "To", value: preparedTransaction.to)
                                diagnosticRow(title: "Value", value: preparedTransaction.valueWeiHex)
                                diagnosticRow(title: "Signer", value: transactionSignerStatus)

                                if let sendPreview {
                                    diagnosticRow(title: "Nonce", value: sendPreview.nonce)
                                    diagnosticRow(title: "Gas Price", value: sendPreview.gasPrice)
                                    diagnosticRow(title: "Estimated Gas", value: sendPreview.estimatedGas)
                                }
                            }
                            .padding(16)
                            .background(AtheraTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .stroke(AtheraTheme.border, lineWidth: 1)
                            }

                            VStack(alignment: .leading, spacing: 10) {
                                Text("Transaction Data")
                                    .font(.headline)
                                    .foregroundStyle(AtheraTheme.primaryText)

                                Text(preparedTransaction.data)
                                    .font(.caption.monospaced())
                                    .foregroundStyle(AtheraTheme.mutedText)
                                    .textSelection(.enabled)
                                    .padding(12)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(AtheraTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                            }
                            .padding(16)
                            .background(AtheraTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .stroke(AtheraTheme.border, lineWidth: 1)
                            }

                            Text(preparedTransaction.note)
                                .font(.caption)
                                .foregroundStyle(AtheraTheme.mutedText)
                                .fixedSize(horizontal: false, vertical: true)

                            if !transientMessage.isEmpty {
                                Text(transientMessage)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(transientMessage.hasPrefix("Sent:") ? AtheraTheme.electricMint : AtheraTheme.solarGold)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .padding(12)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(AtheraTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                            }
                        }
                        .padding(18)
                        .padding(.bottom, 118)
                    }
                    .safeAreaInset(edge: .bottom) {
                        transactionReviewActions(for: preparedTransaction)
                    }
                } else {
                    VStack(spacing: 12) {
                        Text("No transaction ready")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(AtheraTheme.primaryText)
                        Text("Prepare the Passport mint again to generate a transaction.")
                            .font(.subheadline)
                            .foregroundStyle(AtheraTheme.mutedText)
                    }
                    .padding()
                }
            }
            .background(AtheraTheme.background.ignoresSafeArea())
            .navigationTitle("Review Transaction")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") {
                        showingSendReview = false
                    }
                }
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
    }

    private func transactionReviewActions(for preparedTransaction: AtheraPreparedTransaction) -> some View {
        VStack(spacing: 10) {
            if !transactionCanSign {
                Text("This transaction is prepared, but the app cannot send it until the matching wallet key is imported or a relay session is connected.")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AtheraTheme.solarGold)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Button {
                if transactionCanSign {
                    Task {
                        await signAndBroadcastPreparedTransaction()
                    }
                } else {
                    showingSendReview = false
                    walletSheet = .importWallet
                    transientMessage = "Import the wallet key that matches the active Passport wallet, then review the transaction again."
                }
            } label: {
                Label(transactionSendButtonTitle, systemImage: transactionCanSign ? "paperplane.fill" : "exclamationmark.triangle.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
            }
            .buttonStyle(.borderedProminent)
            .tint(AtheraTheme.solarGold)
            .disabled(isBroadcasting)

            HStack(spacing: 10) {
                Button {
                    AtheraClipboard.copy(preparedTransaction.data)
                    transientMessage = "Transaction data copied"
                } label: {
                    Label("Copy Data", systemImage: "doc.on.doc.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                }
                .buttonStyle(.bordered)
                .tint(AtheraTheme.electricMint)

                Button {
                    showingSendReview = false
                } label: {
                    Label("Close", systemImage: "xmark")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                }
                .buttonStyle(.bordered)
                .tint(AtheraTheme.mutedText)
            }
        }
        .padding(16)
        .background(.ultraThinMaterial)
    }

    private func selfieDigest(for image: UIImage) -> String {
        let data = image.jpegData(compressionQuality: 0.25) ?? Data()
        return "0x" + Array(data).sha256().toHexString()
    }

    private func shortHash(_ value: String) -> String {
        guard value.count > 18 else { return value }
        return "\(value.prefix(10))...\(value.suffix(6))"
    }

    private func shortAddress(_ value: String) -> String {
        guard value.count > 14 else { return value }
        return "\(value.prefix(6))...\(value.suffix(4))"
    }

    private func explorerURL(for transactionHash: String, network: SendNetwork) -> URL? {
        let hash = transactionHash.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !hash.isEmpty else { return nil }

        switch network {
        case .athera:
            return URL(string: "https://explorer.athera.network/tx/\(hash)")
        case .avalanche:
            return URL(string: "https://snowtrace.io/tx/\(hash)")
        }
    }

    private var logoutView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                SectionHeader(title: "Session", actionTitle: "Secure Logout")

                VStack(alignment: .leading, spacing: 12) {
                    Text("Log out to return to the welcome sign-in screen.")
                        .font(.headline)
                        .foregroundStyle(AtheraTheme.primaryText)

                    Text("This keeps your wallet session saved for quick login next time.")
                        .font(.subheadline)
                        .foregroundStyle(AtheraTheme.mutedText)

                    Text("Wallet: \(walletViewModel.walletAddress)")
                        .font(.caption.monospaced())
                        .foregroundStyle(AtheraTheme.dimText)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    Button(role: .destructive) {
                        showLogoutConfirmation = true
                    } label: {
                        Label("Log Out to Welcome", systemImage: "rectangle.portrait.and.arrow.right")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(AtheraTheme.coral)
                }
                .padding(16)
                .background(AtheraTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(AtheraTheme.border, lineWidth: 1)
                }
            }
            .padding(18)
            .padding(.bottom, tabBarClearance)
        }
        .background(AtheraTheme.background.ignoresSafeArea())
    }

    private var dashboardHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                AtheraLogoView(size: 44)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Athera Wallet")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(AtheraTheme.primaryText)
                    Text(walletViewModel.walletAddress)
                        .font(.subheadline.monospaced())
                        .foregroundStyle(AtheraTheme.mutedText)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                Spacer()

                Button {
                    AtheraClipboard.copy(walletViewModel.walletAddress)
                    transientMessage = "Receive address copied"
                } label: {
                    Image(systemName: "qrcode.viewfinder")
                        .font(.title3.weight(.semibold))
                        .frame(width: 42, height: 42)
                }
                .buttonStyle(.plain)
                .foregroundStyle(AtheraTheme.electricMint)
                .background(AtheraTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .accessibilityLabel("Copy receive address")
            }

            if !transientMessage.isEmpty {
                Text(transientMessage)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AtheraTheme.electricMint)
            }
        }
    }

    private var balancePanel: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Portfolio")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(AtheraTheme.mutedText)
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            TokenLogoView(
                                assetName: selectedHomeToken.assetName,
                                title: selectedHomeToken.symbol,
                                style: selectedHomeToken.logoStyle,
                                size: 28
                            )
                            Text(selectedHomeToken.symbol)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(AtheraTheme.electricMint)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(AtheraTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                        Text(selectedHomeToken.balanceText(from: walletViewModel))
                            .font(.system(size: 36, weight: .bold, design: .rounded))
                            .foregroundStyle(AtheraTheme.primaryText)
                            .lineLimit(1)
                            .minimumScaleFactor(0.55)
                    }
                    Text(walletViewModel.statusMessage)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AtheraTheme.electricMint)
                    Text(walletStore.authMode.badgeTitle)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AtheraTheme.solarGold)
                }

                Spacer()

                VStack(spacing: 10) {
                    Button {
                        Task {
                            await walletViewModel.refresh()
                        }
                    } label: {
                        Label(walletViewModel.isLoading ? "Loading" : "Refresh", systemImage: "arrow.clockwise.circle.fill")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(AtheraTheme.solarGold)
                    .disabled(walletViewModel.isLoading)

                    Button {
                        walletSheet = .importWallet
                    } label: {
                        Label("Import", systemImage: "square.and.arrow.down")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(AtheraTheme.electricMint)
                }
                .frame(width: 130)
            }

            Divider()
                .overlay(AtheraTheme.border)

            HStack(spacing: 18) {
                metric(title: "Gas", value: network.currencySymbol)
                metric(title: "Token", value: AtheraConstants.nativeSymbol)
                metric(title: "Mode", value: walletStore.authMode.badgeTitle)
                metric(title: "Block", value: walletViewModel.latestBlock == 0 ? "..." : "\(walletViewModel.latestBlock)")
            }
        }
        .padding(18)
        .background(
            LinearGradient(
                colors: [AtheraTheme.surface, AtheraTheme.surfaceElevated],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 18, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(AtheraTheme.border, lineWidth: 1)
        }
    }

    private var quickActions: some View {
        HStack(spacing: 12) {
            QuickActionButton(
                title: "Receive",
                systemImage: "qrcode.viewfinder",
                accent: AtheraTheme.coral,
                tokenAssetName: AtheraAssets.waaxLogoName,
                tokenTitle: AtheraConstants.nativeSymbol,
                tokenLogoStyle: .native
            ) {
                if AtheraAddressValidator.isValidEVMAddress(walletViewModel.walletAddress) {
                    AtheraClipboard.copy(walletViewModel.walletAddress)
                    transientMessage = "WAAX receive address copied"
                } else {
                    walletSheet = .importWallet
                }
            }

            QuickActionButton(
                title: "Send",
                systemImage: "paperplane.fill",
                accent: AtheraTheme.electricMint,
                tokenAssetName: sendAsset.assetName,
                tokenTitle: sendAsset.symbol,
                tokenLogoStyle: sendAsset.logoStyle
            ) {
                isWalletSendPanelVisible = true
                walletSendRevealCount += 1
            }
        }
    }

    private var receivePanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "Receive WAAX", actionTitle: "Address + QR")

            if AtheraAddressValidator.isValidEVMAddress(walletViewModel.walletAddress) {
                HStack(alignment: .center, spacing: 14) {
                    AtheraQRCodeView(value: walletViewModel.walletAddress, size: 118)

                    VStack(alignment: .leading, spacing: 10) {
                        Text("WAAX receive address")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AtheraTheme.dimText)

                        Text(walletViewModel.walletAddress)
                            .font(.caption.monospaced())
                            .foregroundStyle(AtheraTheme.primaryText)
                            .textSelection(.enabled)
                            .lineLimit(3)
                            .minimumScaleFactor(0.82)

                        Button {
                            AtheraClipboard.copy(walletViewModel.walletAddress)
                            transientMessage = "WAAX receive address copied"
                        } label: {
                            Label("Copy Address", systemImage: "doc.on.doc.fill")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .frame(height: 42)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(AtheraTheme.electricMint)
                    }
                }
            } else {
                HStack(alignment: .center, spacing: 14) {
                    Image(systemName: "qrcode.viewfinder")
                        .font(.system(size: 42, weight: .semibold))
                        .foregroundStyle(AtheraTheme.dimText)
                        .frame(width: 118, height: 118)
                        .background(AtheraTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                    VStack(alignment: .leading, spacing: 10) {
                        Text("No receive address yet")
                            .font(.headline)
                            .foregroundStyle(AtheraTheme.primaryText)

                        Text("Import or create a wallet to show the WAAX receive address, QR code, and copy action.")
                            .font(.caption)
                            .foregroundStyle(AtheraTheme.mutedText)
                            .fixedSize(horizontal: false, vertical: true)

                        Button {
                            walletSheet = .importWallet
                        } label: {
                            Label("Import Wallet", systemImage: "square.and.arrow.down")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .frame(height: 42)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(AtheraTheme.electricMint)
                    }
                }
            }
        }
        .padding(16)
        .background(AtheraTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(AtheraTheme.border, lineWidth: 1)
        }
    }

    @ViewBuilder
    private var lastTransactionPanel: some View {
        if !lastTransactionHash.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "Last Transaction", actionTitle: "Sent")

                HStack(spacing: 12) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.title2)
                        .foregroundStyle(AtheraTheme.electricMint)
                        .frame(width: 42, height: 42)
                        .background(AtheraTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 16, style: .continuous))

                    VStack(alignment: .leading, spacing: 4) {
                        Text(shortHash(lastTransactionHash))
                            .font(.subheadline.monospaced().weight(.semibold))
                            .foregroundStyle(AtheraTheme.primaryText)
                            .lineLimit(1)

                        if let url = explorerURL(for: lastTransactionHash, network: lastTransactionNetwork) {
                            Link("Open transaction hash", destination: url)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(AtheraTheme.electricMint)
                        }
                    }

                    Spacer()

                    Button {
                        AtheraClipboard.copy(lastTransactionHash)
                        transientMessage = "Transaction hash copied"
                    } label: {
                        Image(systemName: "doc.on.doc.fill")
                            .font(.headline)
                            .frame(width: 42, height: 42)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(AtheraTheme.electricMint)
                }
            }
            .padding(16)
            .background(AtheraTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(AtheraTheme.border, lineWidth: 1)
            }
        }
    }

    private var tokenList: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Tokens", actionTitle: "Core")

            ForEach(
                WalletToken.liveTokens(nativeBalance: walletViewModel.nativeBalance)
            ) { token in
                TokenRow(token: token)
            }
        }
    }

    private var tokenDetailsPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Token Details", actionTitle: AtheraConstants.nativeSymbol)

            ForEach(
                WalletToken.liveTokens(nativeBalance: walletViewModel.nativeBalance)
            ) { token in
                TokenMetadataCard(token: token)
            }
        }
    }

    private var networkPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "Network", actionTitle: isNetworkAdded ? "Added" : "Auto-add")

            HStack(spacing: 12) {
                Image(systemName: isNetworkAdded ? "checkmark.shield.fill" : "network")
                    .font(.title2)
                    .foregroundStyle(isNetworkAdded ? AtheraTheme.electricMint : AtheraTheme.solarGold)
                    .frame(width: 44, height: 44)
                    .background(AtheraTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                VStack(alignment: .leading, spacing: 5) {
                    Text(network.name)
                        .font(.headline)
                        .foregroundStyle(AtheraTheme.primaryText)
                    Text("Chain ID \(network.chainID) • \(network.currencySymbol)")
                        .font(.subheadline)
                        .foregroundStyle(AtheraTheme.mutedText)
                    Text(network.shortRPC)
                        .font(.caption.monospaced())
                        .foregroundStyle(AtheraTheme.dimText)
                        .lineLimit(1)
                }

                Spacer()
            }

            Button {
                isNetworkAdded.toggle()
            } label: {
                Label(isNetworkAdded ? "Network Added" : "Add Athera Network", systemImage: isNetworkAdded ? "checkmark.circle.fill" : "plus.circle")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
            }
            .buttonStyle(.borderedProminent)
            .tint(isNetworkAdded ? AtheraTheme.electricMint : AtheraTheme.solarGold)
        }
        .padding(16)
        .background(AtheraTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(AtheraTheme.border, lineWidth: 1)
        }
    }

    private var atheraVerseL3Panel: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "circle.hexagongrid.fill")
                    .font(.title2)
                    .foregroundStyle(AtheraTheme.orbitPink)
                    .frame(width: 44, height: 44)
                    .background(AtheraTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                VStack(alignment: .leading, spacing: 4) {
                    Text(AtheraConstants.atheraVerseL3Name)
                        .font(.headline)
                        .foregroundStyle(AtheraTheme.primaryText)
                    Text("Chain ID \(AtheraConstants.atheraVerseL3ChainID) • \(AtheraConstants.atheraVerseL3GasSymbol) gas")
                        .font(.subheadline)
                        .foregroundStyle(AtheraTheme.mutedText)
                    Text(l3ViewModel.statusMessage)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(l3ViewModel.lastError == nil ? AtheraTheme.orbitGreen : AtheraTheme.coral)
                }
                Spacer()
            }

            HStack(spacing: 12) {
                metric(title: "Pool ATC", value: l3ViewModel.poolATCReserve)
                metric(title: "Pool WETH", value: l3ViewModel.poolWETHReserve)
            }
            .padding(12)
            .background(AtheraTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

            HStack(spacing: 12) {
                metric(title: "Your ATC", value: l3ViewModel.atcBalance)
                metric(title: "Your WETH", value: l3ViewModel.wethBalance)
            }
            .padding(12)
            .background(AtheraTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

            Text("Testnet only. ATC is non-redeemable test credit; it is not ARX, rARX, or WAAX. L3 swaps are displayed here but not signed by the app yet.")
                .font(.caption)
                .foregroundStyle(AtheraTheme.mutedText)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                Task { await l3ViewModel.refresh(walletAddress: walletViewModel.walletAddress) }
            } label: {
                Label(l3ViewModel.isLoading ? "Refreshing L3…" : "Refresh AtheraVerse L3", systemImage: "arrow.clockwise")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
            }
            .buttonStyle(.borderedProminent)
            .tint(AtheraTheme.orbitPink)
            .disabled(l3ViewModel.isLoading)

            if let error = l3ViewModel.lastError {
                Text(error)
                    .font(.caption.monospaced())
                    .foregroundStyle(AtheraTheme.coral)
                    .textSelection(.enabled)
            }
        }
        .padding(16)
        .background(AtheraTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(AtheraTheme.border, lineWidth: 1)
        }
    }

    private var diagnosticsPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "RPC Diagnostics", actionTitle: walletViewModel.isLoading ? "Loading" : "Live")

            diagnosticRow(title: "Chain ID", value: "\(walletViewModel.chainID)")
            diagnosticRow(title: "Latest Block", value: walletViewModel.latestBlock == 0 ? "Not loaded" : "\(walletViewModel.latestBlock)")
            diagnosticRow(title: "Active RPC", value: walletViewModel.activeRPCLabel)
            diagnosticRow(title: "Active RPC URL", value: walletViewModel.activeRPCURL)
            diagnosticRow(title: "Wallet", value: walletViewModel.walletAddress)
            diagnosticRow(title: "Gas Token", value: AtheraConstants.nativeSymbol)
            diagnosticRow(title: "Public RPC", value: network.rpcURL)

            if !walletViewModel.configuredRPCEndpoints.isEmpty {
                Text(walletViewModel.configuredRPCEndpoints.joined(separator: "\n"))
                    .font(.caption.monospaced())
                    .foregroundStyle(AtheraTheme.dimText)
                    .textSelection(.enabled)
            }

            if let lastError = walletViewModel.lastError {
                Text(lastError)
                    .font(.caption.monospaced())
                    .foregroundStyle(AtheraTheme.coral)
                    .textSelection(.enabled)
            }
        }
        .padding(16)
        .background(AtheraTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(AtheraTheme.border, lineWidth: 1)
        }
    }

    private var fiatOnrampPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                TokenLogoView(
                    assetName: fiatOnrampTarget.assetName,
                    title: fiatOnrampTarget.symbol,
                    style: fiatOnrampTarget.logoStyle,
                    size: 38
                )
                SectionHeader(title: "Buy rARX", actionTitle: "thirdweb")
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("thirdweb token buy page")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AtheraTheme.dimText)
                Text(AtheraThirdwebConfig.rarxPublicBuyPageURL)
                    .font(.caption.monospaced())
                    .foregroundStyle(AtheraTheme.primaryText)
                    .textSelection(.enabled)
                    .padding(13)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(AtheraTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }

            Text(fiatOnrampTarget.helperText)
                .font(.caption)
                .foregroundStyle(AtheraTheme.mutedText)
                .fixedSize(horizontal: false, vertical: true)

            Text("This opens the thirdweb token page you provided in an in-app web sheet.")
                .font(.caption)
                .foregroundStyle(AtheraTheme.dimText)
                .fixedSize(horizontal: false, vertical: true)

            if let fiatOnrampQuote {
                HStack(spacing: 12) {
                    metric(title: "Provider", value: fiatOnrampQuote.provider)
                    metric(title: "Est. Fiat", value: "\(fiatOnrampQuote.fiatAmount) \(fiatOnrampQuote.fiatCurrency)")
                    metric(title: "Target", value: "\(fiatOnrampQuote.tokenAmount) \(fiatOnrampQuote.target.symbol)")
                }
                .padding(12)
                .background(AtheraTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }

            Button {
                openThirdwebTokenBuyPage()
            } label: {
                Label("Open thirdweb rARX Buy Page", systemImage: "creditcard.and.123")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
            }
            .buttonStyle(.borderedProminent)
            .tint(AtheraTheme.electricMint)
        }
        .padding(16)
        .background(AtheraTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(AtheraTheme.border, lineWidth: 1)
        }
    }

    private var swapPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                TokenLogoView(
                    assetName: swapMode.originAssetName,
                    title: swapMode.originSymbol,
                    style: swapMode.originLogoStyle,
                    size: 38
                )
                SectionHeader(title: "Swap", actionTitle: swapMode.title)
                Spacer()
            }

            Picker("Swap direction", selection: $swapMode) {
                ForEach(SwapMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .onChange(of: swapMode) { _, newValue in
                swapExpectedAmount = newValue.expectedOutput(for: swapAmount)
            }

            HStack(spacing: 12) {
                tokenFlowCard(
                    label: "From",
                    title: swapMode.originName,
                    symbol: swapMode.originSymbol,
                    assetName: swapMode.originAssetName,
                    logoStyle: swapMode.originLogoStyle,
                    helper: swapMode.originHelper
                )

                tokenFlowCard(
                    label: "To",
                    title: swapMode.destinationName,
                    symbol: swapMode.destinationSymbol,
                    assetName: swapMode.destinationAssetName,
                    logoStyle: swapMode.destinationLogoStyle,
                    helper: swapMode.destinationHelper
                )
            }

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Amount")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AtheraTheme.dimText)
                    TextField("1", text: $swapAmount)
                        .font(.title3.weight(.semibold))
                        .padding(13)
                        .foregroundStyle(AtheraTheme.primaryText)
                        .background(AtheraTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .onChange(of: swapAmount) { _, newValue in
                            swapExpectedAmount = swapMode.expectedOutput(for: newValue)
                        }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Estimated")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AtheraTheme.dimText)
                    Text(swapExpectedAmount)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(AtheraTheme.primaryText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(13)
                        .background(AtheraTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
            }

            Text(swapMode.note)
                .font(.caption)
                .foregroundStyle(AtheraTheme.mutedText)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                Task {
                    await prepareSwapTransaction()
                }
            } label: {
                Label(swapMode.buttonTitle, systemImage: "arrow.left.arrow.right")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
            }
            .buttonStyle(.borderedProminent)
            .tint(AtheraTheme.solarGold)
            .disabled(swapAmount.isEmpty)
        }
        .padding(16)
        .background(AtheraTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(AtheraTheme.border, lineWidth: 1)
        }
    }

    private var sendPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                TokenLogoView(
                    assetName: sendAsset.assetName,
                    title: sendAsset.symbol,
                    style: sendAsset.logoStyle,
                    size: 38
                )
                SectionHeader(title: "Send \(sendAsset.symbol)", actionTitle: sendAsset.networkName)
                Spacer()
            }

            HStack(spacing: 10) {
                Text("Asset")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AtheraTheme.dimText)

                Text(AtheraConstants.nativeSymbol)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AtheraTheme.primaryText)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(AtheraTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Recipient")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AtheraTheme.dimText)
                TextField("0x...", text: $sendRecipient)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.subheadline.monospaced())
                    .padding(13)
                    .foregroundStyle(AtheraTheme.primaryText)
                    .background(AtheraTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Amount")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AtheraTheme.dimText)
                    TextField(sendAsset.defaultAmount, text: $sendAmount)
                        .keyboardType(.decimalPad)
                        .font(.title3.weight(.semibold))
                        .padding(13)
                        .foregroundStyle(AtheraTheme.primaryText)
                        .background(AtheraTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Balance")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AtheraTheme.dimText)
                    Text("\(sendAsset.balanceValue(from: walletViewModel)) \(sendAsset.symbol)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AtheraTheme.primaryText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(13)
                        .background(AtheraTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
            }

            Text(sendAsset.helperText)
                .font(.caption)
                .foregroundStyle(AtheraTheme.mutedText)
                .fixedSize(horizontal: false, vertical: true)

            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(AtheraTheme.solarGold)
                Text("Tiny-test first. Start with the smallest useful amount before sending real funds.")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AtheraTheme.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .background(AtheraTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            Button {
                Task {
                    await prepareSendTransaction()
                }
            } label: {
                Label("Review \(sendAsset.symbol) Send", systemImage: "checkmark.shield.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
            }
            .buttonStyle(.borderedProminent)
            .tint(AtheraTheme.electricMint)
            .disabled(
                sendAmount.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                sendRecipient.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            )
        }
        .padding(16)
        .background(AtheraTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(AtheraTheme.border, lineWidth: 1)
        }
    }

    private var freelanceEscrowPanel: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Create Milestone Escrow")
                    .font(.headline)
                    .foregroundStyle(AtheraTheme.primaryText)
                Text("Athera L1 rail: ARX settles milestones while WAAX pays gas. Backend: onchain escrow + API-backed milestone tracker.")
                    .font(.caption)
                    .foregroundStyle(AtheraTheme.mutedText)
            }

            HStack(spacing: 12) {
                metric(title: "Settlement", value: AtheraConstants.arxSymbol)
                metric(title: "Gas", value: AtheraConstants.nativeSymbol)
                metric(title: "Chain", value: "Athera L1")
            }
            .padding(12)
            .background(AtheraTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

            VStack(alignment: .leading, spacing: 6) {
                Text("Client Address")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AtheraTheme.dimText)
                TextField("0x...", text: $freelanceClientAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.subheadline.monospaced())
                    .padding(13)
                    .foregroundStyle(AtheraTheme.primaryText)
                    .background(AtheraTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Amount (ARX)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AtheraTheme.dimText)
                    TextField("250", text: $freelanceAmount)
                        .keyboardType(.decimalPad)
                        .font(.title3.weight(.semibold))
                        .padding(13)
                        .foregroundStyle(AtheraTheme.primaryText)
                        .background(AtheraTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Due Date")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AtheraTheme.dimText)
                    DatePicker("", selection: $freelanceDueDate, displayedComponents: [.date, .hourAndMinute])
                        .labelsHidden()
                        .padding(7)
                        .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
                        .background(AtheraTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Metadata URI")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AtheraTheme.dimText)
                TextField("ipfs://brief", text: $freelanceMetadataURI)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.caption.monospaced())
                    .padding(13)
                    .foregroundStyle(AtheraTheme.primaryText)
                    .background(AtheraTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }

            let split = freelanceService.payoutSplit(for: freelanceAmount)
            HStack(spacing: 12) {
                metric(title: "Spend \(AtheraConstants.freelancerSpendSplitPercent)%", value: split.spendAmount)
                metric(title: "Tax \(AtheraConstants.freelancerTaxSplitPercent)%", value: split.taxAmount)
                metric(title: "Reserve \(AtheraConstants.freelancerReserveSplitPercent)%", value: split.reserveAmount)
            }
            .padding(12)
            .background(AtheraTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

            Button {
                Task {
                    await prepareFreelanceCreateMilestoneTransaction()
                }
            } label: {
                Label("Prepare Escrow Create Tx", systemImage: "doc.badge.plus")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
            }
            .buttonStyle(.borderedProminent)
            .tint(AtheraTheme.electricMint)
        }
        .padding(16)
        .background(AtheraTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(AtheraTheme.border, lineWidth: 1)
        }
    }

    private var freelanceMilestonesPanel: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Invoices & Milestones", actionTitle: "\(freelanceService.milestones.count)")

            if freelanceService.milestones.isEmpty {
                Text("No milestones yet. Create one above to start escrow + reminder flow.")
                    .font(.caption)
                    .foregroundStyle(AtheraTheme.mutedText)
            } else {
                ForEach(freelanceService.milestones.prefix(5)) { milestone in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("ID \(milestone.id.uuidString.prefix(8))")
                                .font(.caption.monospaced())
                                .foregroundStyle(AtheraTheme.electricMint)
                            Spacer()
                            Text(milestone.status.displayTitle)
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(AtheraTheme.primaryText)
                        }

                        if let onchainMilestoneID = milestone.onchainMilestoneID, !onchainMilestoneID.isEmpty {
                            Text("On-chain ID: \(onchainMilestoneID)")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(AtheraTheme.electricMint)
                        }

                        Text("\(milestone.amount) ARX • due \(milestone.dueDate.formatted(date: .abbreviated, time: .shortened))")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(AtheraTheme.primaryText)

                        Text(milestone.clientAddress)
                            .font(.caption.monospaced())
                            .foregroundStyle(AtheraTheme.dimText)
                            .lineLimit(1)
                            .truncationMode(.middle)

                        if let transactionHash = milestone.lastTransactionHash, !transactionHash.isEmpty {
                            HStack(spacing: 8) {
                                Text("Tx \(transactionHash)")
                                    .font(.caption.monospaced())
                                    .foregroundStyle(AtheraTheme.mutedText)
                                    .lineLimit(1)
                                    .truncationMode(.middle)

                                Button {
                                    AtheraClipboard.copy(transactionHash)
                                    transientMessage = "Transaction hash copied"
                                } label: {
                                    Image(systemName: "doc.on.doc")
                                        .font(.caption.weight(.semibold))
                                }
                                .buttonStyle(.plain)
                                .foregroundStyle(AtheraTheme.electricMint)
                            }
                        }

                        HStack(spacing: 8) {
                            if canPerformMilestoneAction(.funded, for: milestone) {
                                smallMilestoneAction("Fund") {
                                    Task { await prepareMilestoneAction(milestoneID: milestone.id, action: .funded) }
                                }
                            }
                            if canPerformMilestoneAction(.delivered, for: milestone) {
                                smallMilestoneAction("Deliver") {
                                    Task { await prepareMilestoneAction(milestoneID: milestone.id, action: .delivered) }
                                }
                            }
                            if canPerformMilestoneAction(.approved, for: milestone) {
                                smallMilestoneAction("Approve") {
                                    Task { await prepareMilestoneAction(milestoneID: milestone.id, action: .approved) }
                                }
                            }
                            if canPerformMilestoneAction(.claimed, for: milestone) {
                                smallMilestoneAction("Claim") {
                                    Task { await prepareMilestoneAction(milestoneID: milestone.id, action: .claimed) }
                                }
                            }
                            smallMilestoneAction("Reminder") {
                                transientMessage = freelanceService.reminderMessage(for: milestone)
                            }
                        }
                    }
                    .padding(12)
                    .background(AtheraTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
            }
        }
        .padding(16)
        .background(AtheraTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(AtheraTheme.border, lineWidth: 1)
        }
    }

    private func smallMilestoneAction(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
        }
        .buttonStyle(.bordered)
        .tint(AtheraTheme.electricMint)
    }

    private func tokenFlowCard(
        label: String,
        title: String,
        symbol: String,
        assetName: String,
        logoStyle: TokenLogoStyle,
        helper: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(AtheraTheme.dimText)

            HStack(alignment: .center, spacing: 10) {
                TokenLogoView(assetName: assetName, title: symbol, style: logoStyle, size: 36)

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AtheraTheme.primaryText)
                        .lineLimit(1)
                    Text(symbol)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AtheraTheme.electricMint)
                }
            }

            Text(helper)
                .font(.caption)
                .foregroundStyle(AtheraTheme.mutedText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AtheraTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(AtheraTheme.border, lineWidth: 1)
        }
    }

    private func metric(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(AtheraTheme.dimText)
            Text(value)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AtheraTheme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func diagnosticRow(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(AtheraTheme.dimText)
            Text(value)
                .font(.caption.monospaced())
                .foregroundStyle(AtheraTheme.primaryText)
                .lineLimit(2)
                .textSelection(.enabled)
        }
    }

    private func prepareSwapTransaction() async {
        let amount = swapAmount.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !amount.isEmpty else {
            transientMessage = "Enter a swap amount"
            return
        }

        await MainActor.run {
            transientMessage = ""
        }
        pendingFreelanceAction = nil

        do {
            switch swapMode {
            case .avaxToRARX:
                preparedTransaction = try AtheraTransactionBuilder.makeNativeTransfer(
                    to: AtheraConstants.marketplaceEscrowWallet,
                    amount: amount,
                    assetSymbol: AtheraConstants.avaxSymbol
                )
            case .rarxToAVAX:
                preparedTransaction = try AtheraTransactionBuilder.makeRARXTransfer(
                    to: AtheraConstants.marketplaceEscrowWallet,
                    amount: amount
                )
            }
            preparedTransactionNetwork = .avalanche

            if let preparedTransaction {
                let sendService = try makeSendService(network: .avalanche)
                sendPreview = try await sendService.preview(
                    from: walletViewModel.walletAddress,
                    preparedTransaction: preparedTransaction
                )
            }
        } catch {
            sendPreview = nil
            preparedTransaction = AtheraPreparedTransaction(
                title: "Swap Error",
                to: AtheraConstants.marketplaceEscrowWallet,
                valueWeiHex: "0x0",
                data: "0x",
                note: error.localizedDescription
            )
        }

        showingSendReview = true
    }

    private func prepareSendTransaction() async {
        let amount = sendAmount.trimmingCharacters(in: .whitespacesAndNewlines)
        let recipient = sendRecipient.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !amount.isEmpty else {
            transientMessage = "Enter an amount to send."
            return
        }
        guard AtheraAddressValidator.isValidEVMAddress(recipient) else {
            transientMessage = "Enter a valid 0x recipient address."
            return
        }

        await MainActor.run {
            transientMessage = ""
        }
        pendingFreelanceAction = nil

        do {
            switch sendAsset {
            case .waax:
                preparedTransaction = try AtheraTransactionBuilder.makeNativeTransfer(
                    to: recipient,
                    amount: amount,
                    assetSymbol: AtheraConstants.nativeSymbol
                )
            }
            preparedTransactionNetwork = sendAsset.sendNetwork

            if let preparedTransaction {
                let sendService = try makeSendService(network: sendAsset.sendNetwork)
                sendPreview = try await sendService.preview(
                    from: walletViewModel.walletAddress,
                    preparedTransaction: preparedTransaction
                )
            }
        } catch {
            sendPreview = nil
            preparedTransaction = AtheraPreparedTransaction(
                title: "Send Error",
                to: recipient,
                valueWeiHex: "0x0",
                data: "0x",
                note: error.localizedDescription
            )
        }

        showingSendReview = true
    }

    private func prepareFreelanceCreateMilestoneTransaction() async {
        guard AtheraConstants.freelanceEscrowContractAddress.lowercased() != "0x0000000000000000000000000000000000000000" else {
            transientMessage = "Deploy FreelanceEscrow and set AtheraConstants.freelanceEscrowContractAddress first."
            return
        }
        let client = freelanceClientAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        let amount = freelanceAmount.trimmingCharacters(in: .whitespacesAndNewlines)
        let metadata = freelanceMetadataURI.trimmingCharacters(in: .whitespacesAndNewlines)

        guard AtheraAddressValidator.isValidEVMAddress(client) else {
            transientMessage = "Enter a valid client address."
            return
        }
        guard (Decimal(string: amount) ?? 0) > 0 else {
            transientMessage = "Enter a valid milestone amount."
            return
        }
        guard hasAtheraGasBalanceForFreelance() else {
            transientMessage = "You need \(AtheraConstants.nativeSymbol) for gas before creating a milestone on Athera L1."
            return
        }

        do {
            let draftMilestone = try freelanceService.createDraftMilestone(
                clientAddress: client,
                freelancerAddress: walletViewModel.walletAddress,
                tokenAddress: AtheraConstants.arxContractAddress,
                amount: amount,
                dueDate: freelanceDueDate,
                metadataURI: metadata
            )

            let numericMilestoneID = UInt64(abs(draftMilestone.id.uuidString.hashValue))
            let dueDateUnix = UInt64(max(0, freelanceDueDate.timeIntervalSince1970))
            preparedTransaction = try AtheraTransactionBuilder.makeFreelanceEscrowCreateMilestone(
                client: client,
                token: AtheraConstants.arxContractAddress,
                amount: amount,
                dueDateUnix: dueDateUnix,
                metadataURI: metadata
            )
            preparedTransactionNetwork = .athera
            pendingFreelanceAction = PendingFreelanceAction(
                localMilestoneID: draftMilestone.id,
                statusOnSuccess: .draft,
                onchainMilestoneID: String(numericMilestoneID)
            )
            freelanceService.updateStatus(
                id: draftMilestone.id,
                status: .draft,
                onchainMilestoneID: String(numericMilestoneID),
                actorWalletAddress: walletViewModel.walletAddress
            )

            if let preparedTransaction {
                let sendService = try makeSendService(network: .athera)
                sendPreview = try await sendService.preview(
                    from: walletViewModel.walletAddress,
                    preparedTransaction: preparedTransaction
                )
            }

            showingSendReview = true
        } catch {
            transientMessage = error.localizedDescription
        }
    }

    private func prepareMilestoneAction(
        milestoneID localMilestoneID: UUID,
        action: AtheraFreelanceMilestoneStatus
    ) async {
        guard AtheraConstants.freelanceEscrowContractAddress.lowercased() != "0x0000000000000000000000000000000000000000" else {
            transientMessage = "Set escrow contract address in AtheraConstants before preparing actions."
            return
        }
        guard let milestone = freelanceService.milestones.first(where: { $0.id == localMilestoneID }) else {
            transientMessage = "Milestone not found."
            return
        }
        guard canPerformMilestoneAction(action, for: milestone) else {
            transientMessage = "This wallet cannot run \(action.displayTitle.lowercased()) for this milestone."
            return
        }
        guard milestone.tokenAddress.caseInsensitiveCompare(AtheraConstants.arxContractAddress) == .orderedSame else {
            transientMessage = "Milestone settlement token must be \(AtheraConstants.arxSymbol) on Athera L1."
            return
        }
        if action == .delivered {
            freelanceService.updateStatus(
                id: localMilestoneID,
                status: .delivered,
                actorWalletAddress: walletViewModel.walletAddress
            )
            transientMessage = "Milestone marked as delivered."
            pendingFreelanceAction = nil
            return
        }
        guard hasAtheraGasBalanceForFreelance() else {
            transientMessage = "You need \(AtheraConstants.nativeSymbol) for gas to run on-chain milestone actions."
            return
        }

        let numericMilestoneID = UInt64(
            milestone.onchainMilestoneID.flatMap(UInt64.init)
            ?? UInt64(abs(localMilestoneID.uuidString.hashValue))
        )

        do {
            switch action {
            case .funded:
                preparedTransaction = AtheraTransactionBuilder.makeFreelanceEscrowFundMilestone(milestoneID: numericMilestoneID)
            case .approved:
                preparedTransaction = AtheraTransactionBuilder.makeFreelanceEscrowApproveRelease(milestoneID: numericMilestoneID)
            case .claimed:
                preparedTransaction = AtheraTransactionBuilder.makeFreelanceEscrowClaim(milestoneID: numericMilestoneID)
            case .failed:
                transientMessage = "Cannot prepare a transaction for failed status."
                return
            case .delivered:
                transientMessage = "Delivered status is off-chain only."
                return
            case .draft:
                preparedTransaction = try AtheraTransactionBuilder.makeFreelanceEscrowCreateMilestone(
                    client: milestone.clientAddress,
                    token: milestone.tokenAddress,
                    amount: milestone.amount,
                    dueDateUnix: UInt64(milestone.dueDate.timeIntervalSince1970),
                    metadataURI: milestone.metadataURI
                )
            }
            preparedTransactionNetwork = .athera

            if let preparedTransaction {
                let sendService = try makeSendService(network: .athera)
                sendPreview = try await sendService.preview(
                    from: walletViewModel.walletAddress,
                    preparedTransaction: preparedTransaction
                )
            }
            pendingFreelanceAction = PendingFreelanceAction(
                localMilestoneID: localMilestoneID,
                statusOnSuccess: action,
                onchainMilestoneID: String(numericMilestoneID)
            )
            showingSendReview = true
        } catch {
            transientMessage = error.localizedDescription
        }
    }

    private func signAndBroadcastPreparedTransaction() async {
        guard let preparedTransaction else { return }

        await MainActor.run {
            isBroadcasting = true
            transientMessage = walletStore.hasSavedSecret ? "Signing transaction..." : "Relaying transaction..."
        }

        do {
            let result: AtheraSendResult

            if walletStore.hasSavedSecret {
                let secret = try walletStore.loadSecret()
                let sendService = try makeSendService(network: preparedTransactionNetwork)
                result = try await sendService.signAndBroadcast(
                    privateKeyOrPhrase: secret,
                    from: walletViewModel.walletAddress,
                    preparedTransaction: preparedTransaction
                )
            } else if walletStore.hasThirdwebSession {
                let authToken = try walletStore.loadThirdwebToken()
                let relayService = AtheraThirdwebRelayService()
                let chainID = preparedTransactionNetwork == .avalanche
                    ? AtheraConstants.avalancheChainID
                    : AtheraConstants.chainID
                result = try await relayService.relayPreparedTransaction(
                    from: walletViewModel.walletAddress,
                    authToken: authToken,
                    chainID: chainID,
                    preparedTransaction: preparedTransaction
                )
            } else {
                throw AtheraSendError.missingWalletSecret
            }

            await walletViewModel.refresh()
            await MainActor.run {
                if let pendingFreelanceAction {
                    freelanceService.updateStatus(
                        id: pendingFreelanceAction.localMilestoneID,
                        status: pendingFreelanceAction.statusOnSuccess,
                        transactionHash: result.transactionHash,
                        onchainMilestoneID: pendingFreelanceAction.onchainMilestoneID,
                        actorWalletAddress: walletViewModel.walletAddress
                    )
                    self.pendingFreelanceAction = nil
                }
                if let pendingPassportAction {
                    updateLocalPassportProof(
                        proofHash: pendingPassportAction.proofHash,
                        selfieHash: passportSelfieDigest,
                        promptTitle: passportVerifiedPrompt.isEmpty ? activePassportChallengeTitle : passportVerifiedPrompt,
                        issuedAt: ISO8601DateFormatter().string(from: Date()),
                        status: "Submitted On-chain",
                        transactionHash: result.transactionHash
                    )
                    self.pendingPassportAction = nil
                }
                lastTransactionHash = result.transactionHash
                lastTransactionNetwork = preparedTransactionNetwork
                transientMessage = "Sent: \(result.transactionHash)"
                sendPreview = nil
                self.preparedTransaction = nil
                preparedTransactionNetwork = .athera
                showingSendReview = false
                isBroadcasting = false
            }
        } catch {
            await MainActor.run {
                transientMessage = error.localizedDescription
                isBroadcasting = false
            }
        }
    }

    private func makeSendService(network: SendNetwork) throws -> AtheraSendService {
        switch network {
        case .athera:
            return try AtheraSendService(chainID: AtheraConstants.chainID)
        case .avalanche:
            guard let avalancheURL = URL(string: AtheraConstants.avalancheRPCURL) else {
                throw AtheraRPCService.RPCError.invalidURL
            }
            let rpcService = try AtheraRPCService(endpoints: [
                AtheraRPCEndpoint(label: "Avalanche C-Chain", url: avalancheURL)
            ])
            return try AtheraSendService(chainID: AtheraConstants.avalancheChainID, rpcService: rpcService)
        }
    }

    private func sendReviewMessage(for preparedTransaction: AtheraPreparedTransaction) -> String {
        var message = """
        To: \(preparedTransaction.to)
        Value: \(preparedTransaction.valueWeiHex)
        Data: \(preparedTransaction.data)
        """

        if let sendPreview {
            message += """


            Nonce: \(sendPreview.nonce)
            Gas Price: \(sendPreview.gasPrice)
            Estimated Gas: \(sendPreview.estimatedGas)
            """
        }

        message += "\n\n\(preparedTransaction.note)"
        return message
    }

    private func canPerformMilestoneAction(
        _ action: AtheraFreelanceMilestoneStatus,
        for milestone: AtheraFreelanceMilestone
    ) -> Bool {
        let role = milestoneActorRole(for: milestone)
        switch action {
        case .funded:
            return role == .client && milestone.status == .draft
        case .delivered:
            return role == .freelancer && milestone.status == .funded
        case .approved:
            return role == .client && milestone.status == .delivered
        case .claimed:
            return role == .freelancer && milestone.status == .approved
        case .draft, .failed:
            return false
        }
    }

    private func milestoneActorRole(for milestone: AtheraFreelanceMilestone) -> FreelanceMilestoneActorRole {
        let activeWallet = walletViewModel.walletAddress.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let clientWallet = milestone.clientAddress.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let freelancerWallet = milestone.freelancerAddress.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        if activeWallet == clientWallet {
            return .client
        }
        if activeWallet == freelancerWallet {
            return .freelancer
        }
        return .viewer
    }

    private func hasAtheraGasBalanceForFreelance() -> Bool {
        (Decimal(string: walletViewModel.nativeBalance) ?? 0) > 0
    }

    private func openThirdwebTokenBuyPage() {
        guard let url = URL(string: AtheraThirdwebConfig.rarxPublicBuyPageURL) else {
            transientMessage = "Thirdweb rARX buy page URL is invalid."
            return
        }

        fiatOnrampTarget = .rarx
        fiatOnrampQuote = nil
        checkoutSheet = AtheraCheckoutSheet(
            title: "Buy rARX",
            url: url
        )
        transientMessage = "Opening thirdweb rARX buy page."
    }

    private func prepareThirdwebOnramp(
        target: AtheraThirdwebOnrampTarget,
        amount: String,
        purpose: String
    ) async {
        await MainActor.run {
            isPreparingFiatOnramp = true
            fiatOnrampTarget = target
            fiatOnrampAmount = amount
            transientMessage = "Preparing checkout..."
        }

        do {
            let service = AtheraThirdwebPayService()
            let quote = try await service.prepareOnramp(
                receiverAddress: walletViewModel.walletAddress,
                target: target,
                amount: amount,
                purpose: purpose
            )

            await MainActor.run {
                fiatOnrampQuote = quote
                checkoutSheet = AtheraCheckoutSheet(
                    title: quote.target.title,
                    url: quote.link
                )
                transientMessage = "Checkout ready for \(quote.tokenAmount) \(quote.target.symbol)"
                isPreparingFiatOnramp = false
            }
        } catch {
            await MainActor.run {
                transientMessage = error.localizedDescription
                isPreparingFiatOnramp = false
            }
        }
    }

    private func logoutToWelcome() {
        // Keep keychain/user wallet data intact so next login can reuse saved session.
        hasSeenWelcome = false
        forceWelcomeScreen = true
        walletSheet = nil
        checkoutSheet = nil
        showThirdwebSignIn = false
        showLogoutConfirmation = false
    }

}

struct AtheraWelcomeScreen: View {
    let launchAction: () -> Void

    var body: some View {
        ZStack {
            Image("AtheraWalletWelcome")
                .interpolation(.high)
                .resizable()
                .scaledToFill()
                .ignoresSafeArea()

            VStack {
                Spacer()

                Button(action: launchAction) {
                    Text("launch")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 56)
                }
                .background(AtheraTheme.electricMint, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .shadow(color: AtheraTheme.deepNavy.opacity(0.18), radius: 18, y: 10)
                .padding(.horizontal, 24)
                .padding(.bottom, 34)
            }
        }
    }
}

private struct AtheraQRCodeView: View {
    let value: String
    let size: CGFloat

    var body: some View {
        Group {
            if let image = Self.makeQRCode(from: value) {
                Image(uiImage: image)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
            } else {
                Image(systemName: "qrcode")
                    .font(.system(size: size * 0.48, weight: .semibold))
                    .foregroundStyle(AtheraTheme.mutedText)
            }
        }
        .frame(width: size, height: size)
        .padding(10)
        .background(.white, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(AtheraTheme.border, lineWidth: 1)
        }
        .accessibilityLabel("Receive address QR code")
    }

    private static func makeQRCode(from value: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(value.utf8)
        filter.correctionLevel = "M"

        guard let outputImage = filter.outputImage else { return nil }
        let scaledImage = outputImage.transformed(by: CGAffineTransform(scaleX: 12, y: 12))
        let context = CIContext()

        guard let cgImage = context.createCGImage(scaledImage, from: scaledImage.extent) else {
            return nil
        }

        return UIImage(cgImage: cgImage)
    }
}

private struct SectionHeader: View {
    let title: String
    let actionTitle: String

    var body: some View {
        HStack {
            Text(title)
                .font(.system(.title3, design: .rounded).weight(.bold))
                .foregroundStyle(AtheraTheme.primaryText)
            Spacer()
            Text(actionTitle)
                .font(.system(.subheadline, design: .rounded).weight(.semibold))
                .foregroundStyle(AtheraTheme.electricMint)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(AtheraTheme.electricMint.opacity(0.12), in: Capsule())
        }
    }
}

private struct QuickActionButton: View {
    let title: String
    let systemImage: String
    let accent: Color
    var tokenAssetName: String?
    var tokenTitle: String?
    var tokenLogoStyle: TokenLogoStyle?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                if let tokenAssetName, let tokenTitle, let tokenLogoStyle {
                    TokenLogoView(
                        assetName: tokenAssetName,
                        title: tokenTitle,
                        style: tokenLogoStyle,
                        size: 54
                    )
                } else {
                    ZStack {
                        Circle()
                            .fill(AtheraTheme.tokenLogoSurface)
                            .shadow(color: AtheraTheme.deepNavy.opacity(0.08), radius: 8, x: 0, y: 4)

                        Image(systemName: systemImage)
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(accent)
                    }
                    .frame(width: 54, height: 54)
                    .clipShape(Circle())
                    .overlay {
                        Circle()
                            .stroke(AtheraTheme.tokenLogoBorder, lineWidth: 1)
                    }
                }

                HStack(spacing: 5) {
                    Text(title)
                    if let tokenTitle {
                        Text(tokenTitle)
                            .foregroundStyle(AtheraTheme.electricMint)
                    }
                }
                .font(.system(.subheadline, design: .rounded).weight(.bold))
                .foregroundStyle(AtheraTheme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.76)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 104)
            .background(AtheraTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(AtheraTheme.border, lineWidth: 1)
            }
            .shadow(color: Color.black.opacity(0.05), radius: 20, y: 12)
        }
        .buttonStyle(.plain)
    }
}

private struct PassportNextStepCard: View {
    let step: Int
    let totalSteps: Int
    let title: String
    let detail: String
    let accent: Color

    private var progress: Double {
        guard totalSteps > 0 else { return 0 }
        return min(max(Double(step) / Double(totalSteps), 0), 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                ZStack {
                    Circle()
                        .fill(accent.opacity(0.18))
                    Text("\(step)")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(accent)
                }
                .frame(width: 42, height: 42)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Next step")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AtheraTheme.dimText)
                    Text(title)
                        .font(.headline.weight(.semibold))
                        .foregroundStyle(AtheraTheme.primaryText)
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(AtheraTheme.mutedText)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)
            }

            ProgressView(value: progress)
                .tint(accent)
                .background(AtheraTheme.surfaceElevated, in: Capsule())

            Text("Step \(step) of \(totalSteps)")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(AtheraTheme.dimText)
        }
        .padding(14)
        .background(AtheraTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(accent.opacity(0.22), lineWidth: 1)
        }
    }
}

private struct PassportStatusPill: View {
    let title: String
    let value: String
    let isComplete: Bool

    var body: some View {
        VStack(spacing: 4) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(AtheraTheme.dimText)
            Text(value)
                .font(.caption.weight(.bold))
                .foregroundStyle(isComplete ? AtheraTheme.electricMint : AtheraTheme.solarGold)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(AtheraTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(isComplete ? AtheraTheme.electricMint.opacity(0.24) : AtheraTheme.border, lineWidth: 1)
        }
    }
}

private struct PassportFeeCard: View {
    let title: String
    let amount: String
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(AtheraTheme.dimText)
            Text(amount)
                .font(.headline.weight(.bold))
                .foregroundStyle(AtheraTheme.electricMint)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(detail)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(AtheraTheme.mutedText)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(AtheraTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(AtheraTheme.electricMint.opacity(0.16), lineWidth: 1)
        }
    }
}

private struct PassportRuleRow: View {
    let title: String
    let detail: String
    let systemImage: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AtheraTheme.solarGold)
                .frame(width: 30, height: 30)
                .background(AtheraTheme.solarGold.opacity(0.12), in: RoundedRectangle(cornerRadius: 18, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AtheraTheme.primaryText)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(AtheraTheme.mutedText)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(10)
        .background(AtheraTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

private struct PassportRegistryField: View {
    let title: String
    let value: String
    let systemImage: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: systemImage)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(AtheraTheme.electricMint)
                .frame(width: 34, height: 34)
                .background(AtheraTheme.electricMint.opacity(0.12), in: RoundedRectangle(cornerRadius: 18, style: .continuous))

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(AtheraTheme.dimText)
                Text(value)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AtheraTheme.primaryText)
                    .lineLimit(3)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
            }

            Spacer(minLength: 0)
        }
        .padding(12)
        .background(AtheraTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

private struct PassportStepRow: View {
    let title: String
    let detail: String
    let systemImage: String
    let isComplete: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: isComplete ? "checkmark.circle.fill" : systemImage)
                .font(.title3.weight(.semibold))
                .foregroundStyle(isComplete ? AtheraTheme.electricMint : AtheraTheme.solarGold)
                .frame(width: 38, height: 38)
                .background(AtheraTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AtheraTheme.primaryText)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(AtheraTheme.mutedText)
                    .lineLimit(2)
                    .truncationMode(.middle)
            }

            Spacer()
        }
        .padding(12)
        .background(AtheraTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

private struct AtheraSelfieCaptureView: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss
    @Binding var image: UIImage?
    let onImageCaptured: (UIImage) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.cameraDevice = .front
        picker.cameraCaptureMode = .photo
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: AtheraSelfieCaptureView

        init(parent: AtheraSelfieCaptureView) {
            self.parent = parent
        }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage {
                parent.image = image
                parent.onImageCaptured(image)
            }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}

private struct TokenRow: View {
    let token: WalletToken

    var body: some View {
        HStack(spacing: 12) {
            TokenLogoView(
                assetName: token.localAssetName,
                title: token.symbol,
                style: token.logoStyle,
                size: 46
            )

            VStack(alignment: .leading, spacing: 4) {
                Text(token.symbol)
                    .font(.headline)
                    .foregroundStyle(AtheraTheme.primaryText)
                Text(token.name)
                    .font(.subheadline)
                    .foregroundStyle(AtheraTheme.mutedText)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .trailing, spacing: 4) {
                Text(token.balanceText)
                    .font(.headline)
                    .foregroundStyle(AtheraTheme.primaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(token.valueText)
                    .font(.caption.monospaced())
                    .foregroundStyle(AtheraTheme.mutedText)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(14)
        .background(AtheraTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(AtheraTheme.border, lineWidth: 1)
        }
    }
}

private struct TokenMetadataCard: View {
    let token: WalletToken

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                TokenLogoView(
                    assetName: token.localAssetName,
                    title: token.symbol,
                    style: token.logoStyle,
                    size: 54
                )

                VStack(alignment: .leading, spacing: 4) {
                    Text(token.name)
                        .font(.headline)
                        .foregroundStyle(AtheraTheme.primaryText)
                        .lineLimit(1)

                    Text(token.symbol)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AtheraTheme.electricMint)
                        .lineLimit(1)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 4) {
                    Text(token.balanceText)
                        .font(.headline)
                        .foregroundStyle(AtheraTheme.primaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                    Text(token.isNative ? "Gas token" : "ERC-20")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AtheraTheme.dimText)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                tokenInfoRow(title: "Address", value: token.tokenAddress)
                tokenInfoRow(title: "Network", value: token.networkLabel)
                tokenInfoRow(title: "Use", value: token.useLabel)
            }
        }
        .padding(14)
        .background(AtheraTheme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(AtheraTheme.border, lineWidth: 1)
        }
    }

    private func tokenInfoRow(title: String, value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(AtheraTheme.dimText)
                .frame(width: 56, alignment: .leading)
            Text(value)
                .font(.caption.monospaced())
                .foregroundStyle(AtheraTheme.primaryText)
                .lineLimit(2)
                .textSelection(.enabled)
            Spacer(minLength: 0)
        }
    }
}

private struct TokenLogoView: View {
    let assetName: String?
    let title: String
    let style: TokenLogoStyle
    let size: CGFloat

    var body: some View {
        ZStack {
            Circle()
                .fill(AtheraTheme.tokenLogoSurface)
                .shadow(color: AtheraTheme.deepNavy.opacity(0.08), radius: 8, x: 0, y: 4)

            if let assetName {
                Image(assetName)
                    .resizable()
                    .scaledToFit()
                    .frame(width: size * 0.84, height: size * 0.84)
                    .clipShape(Circle())
            } else {
                Text(String(title.prefix(1)))
                    .font(.system(size: size * 0.38, weight: .bold, design: .rounded))
                    .foregroundStyle(style.fallbackTextColor)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay {
            Circle()
                .stroke(style.ringColor, lineWidth: 1)
        }
    }
}

private struct ThirdwebSignInSheet: View {
    @ObservedObject var walletStore: AtheraWalletStore
    let onWalletSaved: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var authMethod: AtheraThirdwebAuthMethod = .email
    @State private var email = ""
    @State private var phone = ""
    @State private var code = ""
    @State private var hasSentCode = false
    @State private var isLoading = false
    @State private var message = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                Image(systemName: "person.crop.circle.badge.checkmark")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(AtheraTheme.electricMint)
                    .frame(width: 46, height: 46)
                    .background(AtheraTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                VStack(alignment: .leading, spacing: 4) {
                    Text("Easy Sign In")
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(AtheraTheme.primaryText)
                    Text("thirdweb wallet")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AtheraTheme.electricMint)
                }

                Spacer()

                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.headline.weight(.semibold))
                        .frame(width: 38, height: 38)
                }
                .buttonStyle(.plain)
                .foregroundStyle(AtheraTheme.primaryText)
                .background(AtheraTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .accessibilityLabel("Exit")
            }

            Picker("Method", selection: $authMethod) {
                ForEach(AtheraThirdwebAuthMethod.allCases) { method in
                    Text(method.title).tag(method)
                }
            }
            .pickerStyle(.segmented)
            .onChange(of: authMethod) { _, _ in
                hasSentCode = false
                code = ""
                message = ""
            }

            if authMethod == .email {
                TextField("Email", text: $email)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.emailAddress)
                    .padding(14)
                    .foregroundStyle(AtheraTheme.primaryText)
                    .background(AtheraTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            } else {
                TextField("Phone (+15551234567)", text: $phone)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.phonePad)
                    .padding(14)
                    .foregroundStyle(AtheraTheme.primaryText)
                    .background(AtheraTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }

            if hasSentCode {
                TextField("Verification code", text: $code)
                    .keyboardType(.numberPad)
                    .padding(14)
                    .foregroundStyle(AtheraTheme.primaryText)
                    .background(AtheraTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }

            Button {
                Task {
                    if hasSentCode {
                        await verifyCode()
                    } else {
                        await sendCode()
                    }
                }
            } label: {
                Label(hasSentCode ? "Verify and Continue" : "Send Verification Code", systemImage: hasSentCode ? "checkmark.circle.fill" : "paperplane.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
            }
            .buttonStyle(.borderedProminent)
            .tint(AtheraTheme.electricMint)
            .disabled(isLoading)

            if hasSentCode {
                Button {
                    Task { await sendCode() }
                } label: {
                    Text("Resend code")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                }
                .buttonStyle(.bordered)
                .tint(AtheraTheme.solarGold)
                .disabled(isLoading)
            }

            Text("Easy Sign In is optimized for fiat ARX purchases. Local private-key signing remains available through self-custody import.")
                .font(.caption)
                .foregroundStyle(AtheraTheme.mutedText)

            if !message.isEmpty {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(AtheraTheme.electricMint)
            }

            Spacer()
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(AtheraTheme.background)
    }

    private func sendCode() async {
        await MainActor.run {
            isLoading = true
            message = "Sending code..."
        }

        do {
            let service = AtheraThirdwebAuthService()
            try await service.initiateOTP(method: authMethod, email: email, phone: phone)
            await MainActor.run {
                hasSentCode = true
                message = "Verification code sent."
                isLoading = false
            }
        } catch {
            await MainActor.run {
                message = error.localizedDescription
                isLoading = false
            }
        }
    }

    private func verifyCode() async {
        await MainActor.run {
            isLoading = true
            message = "Verifying..."
        }

        do {
            let service = AtheraThirdwebAuthService()
            let result = try await service.completeOTP(method: authMethod, email: email, phone: phone, code: code)
            try walletStore.saveThirdwebWallet(address: result.walletAddress, authToken: result.authToken)
            await MainActor.run {
                message = "Signed in: \(result.walletAddress)"
                onWalletSaved(result.walletAddress)
                isLoading = false
                dismiss()
            }
        } catch {
            await MainActor.run {
                message = error.localizedDescription
                isLoading = false
            }
        }
    }
}

private struct WalletAccessSheet: View {
    let mode: WalletAccessMode
    @ObservedObject var walletStore: AtheraWalletStore
    let onWalletSaved: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var secretInput = ""
    @State private var addressInput = AtheraConstants.ownerWallet
    @State private var message = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                Image(systemName: mode.systemImage)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(AtheraTheme.electricMint)
                    .frame(width: 46, height: 46)
                    .background(AtheraTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                VStack(alignment: .leading, spacing: 4) {
                    Text(mode.title)
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(AtheraTheme.primaryText)
                    Text("Non-custodial")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(AtheraTheme.electricMint)
                }

                Spacer()

                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.headline.weight(.semibold))
                        .frame(width: 38, height: 38)
                }
                .buttonStyle(.plain)
                .foregroundStyle(AtheraTheme.primaryText)
                .background(AtheraTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .accessibilityLabel("Exit")
            }

            if mode == .importWallet {
                TextField("0x wallet address", text: $addressInput)
                    .font(.body.monospaced())
                    .padding(14)
                    .foregroundStyle(AtheraTheme.primaryText)
                    .background(AtheraTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                TextField("Private key or recovery phrase", text: $secretInput, axis: .vertical)
                    .lineLimit(4, reservesSpace: true)
                    .padding(14)
                    .foregroundStyle(AtheraTheme.primaryText)
                    .background(AtheraTheme.surfaceElevated, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            } else {
                Text("Create generates a new private key and stores it in iOS Keychain.")
                    .font(.caption)
                    .foregroundStyle(AtheraTheme.mutedText)
            }

            Button {
                handlePrimaryAction()
            } label: {
                Label(mode.primaryActionTitle, systemImage: mode.systemImage)
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
            }
            .buttonStyle(.borderedProminent)
            .tint(AtheraTheme.electricMint)

            if !message.isEmpty {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(AtheraTheme.electricMint)
            }

            Spacer()
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(AtheraTheme.background)
    }

    private func handlePrimaryAction() {
        switch mode {
        case .createWallet:
            do {
                let generated = try AtheraWalletFactory.makeWallet()
                try walletStore.saveImportedWallet(address: generated.address, secret: generated.secret)
                addressInput = generated.address
                message = "Wallet created and saved locally"
                onWalletSaved(generated.address)
            } catch {
                message = error.localizedDescription
            }
        case .importWallet:
            do {
                try walletStore.saveImportedWallet(address: addressInput, secret: secretInput)
                secretInput = ""
                message = "Wallet saved locally"
                onWalletSaved(addressInput)
            } catch {
                message = error.localizedDescription
            }
        }
    }
}

private struct AtheraLogoView: View {
    let size: CGFloat

    var body: some View {
        ZStack {
            Circle()
                .fill(AtheraTheme.surface)
                .shadow(color: AtheraTheme.electricMint.opacity(0.16), radius: 18, y: 8)

            Image(AtheraAssets.orbitAtheraNetName)
                .resizable()
                .scaledToFit()
                .frame(width: size * 1.28, height: size * 1.28)
        }
        .frame(width: size, height: size)
        .accessibilityLabel("AtheraVerse logo")
    }
}

private struct PendingFreelanceAction {
    let localMilestoneID: UUID
    let statusOnSuccess: AtheraFreelanceMilestoneStatus
    let onchainMilestoneID: String?
}

private struct PendingPassportAction {
    let passportID: String
    let verificationID: String
    let proofHash: String
}

private enum FreelanceMilestoneActorRole {
    case client
    case freelancer
    case viewer
}

private enum PassportLivenessPrompt: String, CaseIterable {
    case blinkTwice
    case smile
    case turnLeft
    case lookUp
    case sayPhrase

    var title: String {
        switch self {
        case .blinkTwice:
            return "Blink twice"
        case .smile:
            return "Smile clearly"
        case .turnLeft:
            return "Turn head left"
        case .lookUp:
            return "Look up"
        case .sayPhrase:
            return "Say Athera verified"
        }
    }

    var instruction: String {
        switch self {
        case .blinkTwice:
            return "Face the camera and blink twice before confirming."
        case .smile:
            return "Take the selfie while smiling clearly."
        case .turnLeft:
            return "Turn your head left, then confirm the prompt."
        case .lookUp:
            return "Look upward for the liveness check, then confirm."
        case .sayPhrase:
            return "Say the phrase: Athera verified."
        }
    }

    static func random(excluding current: PassportLivenessPrompt? = nil) -> PassportLivenessPrompt {
        let options = allCases.filter { $0 != current }
        return options.randomElement() ?? .blinkTwice
    }
}

private enum WalletScrollTarget {
    case sendPanel
}

enum WalletAccessMode: Identifiable {
    case createWallet
    case importWallet

    var id: String { title }

    var title: String {
        switch self {
        case .createWallet:
            return "Create Wallet"
        case .importWallet:
            return "Import Wallet"
        }
    }

    var primaryActionTitle: String {
        switch self {
        case .createWallet:
            return "Create Wallet"
        case .importWallet:
            return "Import Wallet"
        }
    }

    var systemImage: String {
        switch self {
        case .createWallet:
            return "plus.circle.fill"
        case .importWallet:
            return "square.and.arrow.down"
        }
    }
}

private enum SwapMode: String, CaseIterable, Identifiable {
    case avaxToRARX
    case rarxToAVAX

    var id: String { rawValue }

    var title: String {
        switch self {
        case .avaxToRARX:
            return "AVAX -> rARX"
        case .rarxToAVAX:
            return "rARX -> AVAX"
        }
    }

    var originName: String {
        switch self {
        case .avaxToRARX:
            return AtheraConstants.avaxName
        case .rarxToAVAX:
            return AtheraConstants.rarxName
        }
    }

    var destinationName: String {
        switch self {
        case .avaxToRARX:
            return AtheraConstants.rarxName
        case .rarxToAVAX:
            return AtheraConstants.avaxName
        }
    }

    var originSymbol: String {
        switch self {
        case .avaxToRARX:
            return AtheraConstants.avaxSymbol
        case .rarxToAVAX:
            return AtheraConstants.rarxSymbol
        }
    }

    var destinationSymbol: String {
        switch self {
        case .avaxToRARX:
            return AtheraConstants.rarxSymbol
        case .rarxToAVAX:
            return AtheraConstants.avaxSymbol
        }
    }

    var originAssetName: String {
        switch self {
        case .avaxToRARX:
            return AtheraAssets.avaxLogoName
        case .rarxToAVAX:
            return AtheraAssets.rarxLogoName
        }
    }

    var destinationAssetName: String {
        switch self {
        case .avaxToRARX:
            return AtheraAssets.rarxLogoName
        case .rarxToAVAX:
            return AtheraAssets.avaxLogoName
        }
    }

    var originHelper: String {
        switch self {
        case .avaxToRARX:
            return "Native source asset"
        case .rarxToAVAX:
            return "ERC-20 source asset"
        }
    }

    var originLogoStyle: TokenLogoStyle {
        switch self {
        case .avaxToRARX:
            return .native
        case .rarxToAVAX:
            return .erc20
        }
    }

    var destinationLogoStyle: TokenLogoStyle {
        switch self {
        case .avaxToRARX:
            return .erc20
        case .rarxToAVAX:
            return .native
        }
    }

    var destinationHelper: String {
        switch self {
        case .avaxToRARX:
            return "ERC-20 target asset"
        case .rarxToAVAX:
            return "Native target asset"
        }
    }

    var buttonTitle: String {
        switch self {
        case .avaxToRARX:
            return "Swap AVAX to rARX"
        case .rarxToAVAX:
            return "Swap rARX to AVAX"
        }
    }

    var note: String {
        switch self {
        case .avaxToRARX:
            return "AVAX to rARX uses the configured treasury/escrow fulfillment path."
        case .rarxToAVAX:
            return "rARX to AVAX uses the configured treasury/escrow fulfillment path."
        }
    }

    func expectedOutput(for amount: String) -> String {
        let normalized = Double(amount.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
        switch self {
        case .avaxToRARX:
            let expected = normalized
            if expected.rounded() == expected {
                return String(Int(expected))
            }
            return String(format: "%.4f", expected)
        case .rarxToAVAX:
            let expected = normalized
            if expected.rounded() == expected {
                return String(Int(expected))
            }
            return String(format: "%.4f", expected)
        }
    }
}

private struct AtheraNetwork {
    let name: String
    let chainID: Int
    let currencySymbol: String
    let rpcURL: String

    var shortRPC: String {
        "rpc.athera.network/ext/bc/.../rpc"
    }

    static let mainnet = AtheraNetwork(
        name: AtheraConstants.networkName,
        chainID: AtheraConstants.chainID,
        currencySymbol: AtheraConstants.nativeSymbol,
        rpcURL: AtheraConstants.rpcURL
    )
}

private enum SendNetwork {
    case athera
    case avalanche
}

private enum SendAsset: String, CaseIterable, Identifiable {
    case waax

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .waax:
            return AtheraConstants.nativeSymbol
        }
    }

    var assetName: String {
        switch self {
        case .waax:
            return AtheraAssets.waaxLogoName
        }
    }

    var logoStyle: TokenLogoStyle {
        switch self {
        case .waax:
            return .native
        }
    }

    var defaultAmount: String {
        switch self {
        case .waax:
            return "0.1"
        }
    }

    var sendNetwork: SendNetwork {
        switch self {
        case .waax:
            return .athera
        }
    }

    var networkName: String {
        switch sendNetwork {
        case .athera:
            return "Athera"
        case .avalanche:
            return "Avalanche C-Chain"
        }
    }

    var helperText: String {
        switch self {
        case .waax:
            return "WAAX is the send, receive, and gas token for Athera."
        }
    }

    func balanceValue(from viewModel: AtheraWalletViewModel) -> String {
        switch self {
        case .waax:
            return viewModel.nativeBalance
        }
    }
}

private enum HomeDisplayToken: String, CaseIterable, Identifiable {
    case waax

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .waax:
            return AtheraConstants.nativeSymbol
        }
    }

    var assetName: String {
        switch self {
        case .waax:
            return AtheraAssets.waaxLogoName
        }
    }

    var logoStyle: TokenLogoStyle {
        switch self {
        case .waax:
            return .native
        }
    }

    func balanceText(from viewModel: AtheraWalletViewModel) -> String {
        switch self {
        case .waax:
            return "\(viewModel.nativeBalance) \(AtheraConstants.nativeSymbol)"
        }
    }
}

private struct WalletToken: Identifiable {
    let id = UUID()
    let symbol: String
    let name: String
    let balanceText: String
    let valueText: String
    let localAssetName: String?
    let tokenAddress: String
    let networkLabel: String
    let useLabel: String
    let isNative: Bool
    let logoStyle: TokenLogoStyle

    static func liveTokens(nativeBalance: String) -> [WalletToken] {
        [
            WalletToken(
                symbol: AtheraConstants.nativeSymbol,
                name: AtheraConstants.nativeName,
                balanceText: "\(nativeBalance) \(AtheraConstants.nativeSymbol)",
                valueText: "Chain \(AtheraConstants.chainID)",
                localAssetName: AtheraAssets.waaxLogoName,
                tokenAddress: "Native coin",
                networkLabel: "\(AtheraConstants.networkName) chain \(AtheraConstants.chainID)",
                useLabel: "WAAX is used to send, receive, and pay gas on Athera.",
                isNative: true,
                logoStyle: .native
            )
        ]
    }
}

enum TokenLogoStyle {
    case native
    case erc20

    var ringColor: Color {
        switch self {
        case .native:
            return AtheraTheme.tokenLogoBorder
        case .erc20:
            return AtheraTheme.tokenLogoBorder
        }
    }

    var fallbackTextColor: Color {
        switch self {
        case .native:
            return AtheraTheme.deepNavy
        case .erc20:
            return AtheraTheme.deepNavy
        }
    }
}

private enum AtheraTheme {
    static let background = Color(red: 0.965, green: 0.973, blue: 0.988)
    static let surface = Color.white.opacity(0.90)
    static let surfaceElevated = Color(red: 0.985, green: 0.992, blue: 1.0).opacity(0.96)
    static let border = Color(red: 0.059, green: 0.090, blue: 0.165).opacity(0.08)
    static let tokenLogoSurface = Color.white
    static let tokenLogoBorder = Color(red: 0.878, green: 0.902, blue: 0.937)
    static let primaryText = Color(red: 0.059, green: 0.090, blue: 0.165)
    static let mutedText = Color(red: 0.380, green: 0.455, blue: 0.557)
    static let dimText = Color(red: 0.500, green: 0.560, blue: 0.640)
    static let electricMint = Color(red: 0.098, green: 0.749, blue: 0.961)
    static let solarGold = Color(red: 0.961, green: 0.722, blue: 0.310)
    static let coral = Color(red: 1.0, green: 0.353, blue: 0.580)
    static let orbitPink = Color(red: 1.0, green: 0.369, blue: 0.784)
    static let orbitViolet = Color(red: 0.655, green: 0.545, blue: 1.0)
    static let orbitGreen = Color(red: 0.490, green: 0.859, blue: 0.325)
    static let deepNavy = Color(red: 0.020, green: 0.027, blue: 0.043)
}

private enum AtheraAssets {
    static let appLogoName = "AtheraLogo"
    static let orbitAtheraNetName = "OrbitAtheraNet"
    static let orbitAtheraXName = "OrbitAtheraX"
    static let orbitAtheraPayName = "OrbitAtheraPay"
    static let orbitAtheraDAOName = "OrbitAtheraDAO"
    static let orbitAtheraGigName = "OrbitAtheraGig"
    static let passportCardBackgroundName = "PassportCardBackground"
    static let passportIDOneName = "AtheraPassportIDOne"
    static let waaxLogoName = "WAXXLogo"
    static let arxLogoName = "ARXLogo"
    static let rarxLogoName = "rARXLogo"
    static let avaxLogoName = "AVAXLogo"
}

#Preview {
    ContentView()
}
#Preview("Welcome") {
    AtheraWelcomeScreen(launchAction: { })
}
