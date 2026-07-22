//
//  AtheraVerseApp.swift
//  AtheraVerse
//
//  Created by Tevin smith on 6/10/26.
//

import SwiftUI
#if os(iOS)
import UIKit
#endif

@main
struct AtheraVerseApp: App {
    init() {
        configureAppearance()
    }

    var body: some Scene {
        WindowGroup {
            AtheraRootView()
                .preferredColorScheme(.light)
        }
    }

    private func configureAppearance() {
        #if os(iOS)
        let backgroundColor = UIColor(red: 0.965, green: 0.973, blue: 0.988, alpha: 1)
        let surfaceColor = UIColor.white
        let accentColor = UIColor(red: 0.059, green: 0.529, blue: 0.776, alpha: 1)
        let primaryTextColor = UIColor(red: 0.059, green: 0.090, blue: 0.165, alpha: 1)
        let mutedTextColor = UIColor(red: 0.380, green: 0.455, blue: 0.557, alpha: 1)

        let tabBarAppearance = UITabBarAppearance()
        tabBarAppearance.configureWithOpaqueBackground()
        tabBarAppearance.backgroundColor = surfaceColor
        tabBarAppearance.stackedLayoutAppearance.selected.iconColor = accentColor
        tabBarAppearance.stackedLayoutAppearance.selected.titleTextAttributes = [.foregroundColor: accentColor]
        tabBarAppearance.stackedLayoutAppearance.normal.iconColor = mutedTextColor
        tabBarAppearance.stackedLayoutAppearance.normal.titleTextAttributes = [.foregroundColor: mutedTextColor]

        UITabBar.appearance().standardAppearance = tabBarAppearance
        if #available(iOS 15.0, *) {
            UITabBar.appearance().scrollEdgeAppearance = tabBarAppearance
        }

        let navigationAppearance = UINavigationBarAppearance()
        navigationAppearance.configureWithOpaqueBackground()
        navigationAppearance.backgroundColor = backgroundColor
        navigationAppearance.titleTextAttributes = [.foregroundColor: primaryTextColor]
        navigationAppearance.largeTitleTextAttributes = [.foregroundColor: primaryTextColor]

        UINavigationBar.appearance().standardAppearance = navigationAppearance
        UINavigationBar.appearance().compactAppearance = navigationAppearance
        UINavigationBar.appearance().scrollEdgeAppearance = navigationAppearance
        #endif
    }
}

private struct AtheraRootView: View {
    private let launchShowsWelcome = ProcessInfo.processInfo.arguments.contains("-athera.showWelcome")
    @AppStorage("hasSeenWalletXAtheraWelcome") private var hasSeenWelcome = false
    @AppStorage("athera.forceWelcomeScreen") private var forceWelcomeScreen = false
    @StateObject private var walletStore = AtheraWalletStore()
    @State private var initialWalletSheet: WalletAccessMode?
    @State private var startThirdwebSignIn = false
    @State private var didDismissLaunchWelcome = false

    var body: some View {
        Group {
            if shouldShowWelcome {
                AtheraWelcomeScreen(
                    launchAction: {
                        do {
                            _ = try walletStore.createAndSaveWalletIfNeeded()
                            initialWalletSheet = nil
                            startThirdwebSignIn = false
                            forceWelcomeScreen = false
                            withAnimation(.easeInOut(duration: 0.25)) {
                                hasSeenWelcome = true
                                didDismissLaunchWelcome = true
                            }
                        } catch {
                            initialWalletSheet = .createWallet
                            startThirdwebSignIn = false
                            forceWelcomeScreen = false
                            withAnimation(.easeInOut(duration: 0.25)) {
                                hasSeenWelcome = true
                                didDismissLaunchWelcome = true
                            }
                        }
                    }
                )
                .transition(.opacity)
            } else {
                ContentView(initialWalletSheet: initialWalletSheet, startThirdwebSignIn: startThirdwebSignIn)
                    .onAppear {
                        initialWalletSheet = nil
                        startThirdwebSignIn = false
                    }
            }
        }
        .onAppear {
            if walletStore.hasPersistentWalletSession && !hasSeenWelcome && !forceWelcomeScreen && !launchShowsWelcome {
                hasSeenWelcome = true
            }
        }
    }

    private var shouldShowWelcome: Bool {
        (launchShowsWelcome && !didDismissLaunchWelcome)
            || forceWelcomeScreen
            || (!walletStore.hasPersistentWalletSession && initialWalletSheet == nil && !startThirdwebSignIn)
    }
}
