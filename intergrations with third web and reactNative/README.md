# Athera thirdweb and React Native Integrations

This folder documents the thirdweb and React Native integration work added to the AtheraVerse / AtherX Wallet project.

## Purpose

The native iOS app remains SwiftUI-first. The React Native thirdweb module is a companion integration layer for wallet connection and thirdweb-powered transactions that match the existing native marketplace flows.

## Main Integration Points

- Native Swift config: `AtheraVerse/AtheraThirdwebConfig.swift`
- React Native module: `thirdweb-react-native/`
- thirdweb client and chain setup: `thirdweb-react-native/src/thirdweb/atheraThirdweb.ts`
- React Native wallet/payment UI: `thirdweb-react-native/src/components/AtheraThirdwebPanel.tsx`
- Marketplace WAAX/ARX native transaction builders: `AtheraVerse/AtheraTransactionBuilder.swift`
- Marketplace UI and post fee flow: `AtheraVerse/ContentView.swift`

## Active thirdweb Client ID

```text
c8d62e4ec55216d4169ad674fdfc7847
```

This is a public client ID and is safe to use in client code.

## Secret Key Rule

Do not put `THIRDWEB_SECRET_KEY` in iOS, React Native, or any client-side code. Keep it only in private local scripts, backend services, deploy workflows, or secure server environments.

## Verified Commands

Native Xcode build:

```bash
xcodebuild -quiet -project AtheraVerse.xcodeproj -scheme AtheraVerse -configuration Debug -destination 'platform=iOS Simulator,name=iPhone 17' build
```

React Native thirdweb module:

```bash
cd "thirdweb-react-native"
npm install
npm run typecheck
```

Both were verified after the thirdweb client ID update.
