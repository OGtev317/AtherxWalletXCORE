# AtherX Wallet Build Notes

Last updated: 2026-06-11

## Project

- App name: AtheraVerse / AtherX Wallet
- Xcode project source: `/Users/tevdev/Desktop/AtheraVerse/AtheraVerse.xcodeproj`
- Backup/copy target: `/Users/tevdev/Desktop/AtherX Wallet`
- Language/UI: Swift + SwiftUI
- Wallet type: EVM wallet for Athera Network
- Signing library: `web3swift` 3.3.2 with `Web3Core`, `BigInt`, `CryptoSwift`, and `secp256k1`

## Athera Network

- Network name: Athera Network
- Chain ID: `1517`
- Chain ID hex: `0x5ed`
- Blockchain ID: `LEJHppkiGCMMrTyH8y6CGSuWaB6g3ZN6TVqJ9WUrTwwUNiz6N`
- Subnet ID: `2uoDdh9FZi4HFDKQMYAztVXSYEwYkknvo9EZJfnQbYrVw8k75n`
- Public RPC: `https://rpc.athera.network/ext/bc/LEJHppkiGCMMrTyH8y6CGSuWaB6g3ZN6TVqJ9WUrTwwUNiz6N/rpc`
- Local RPC: `http://127.0.0.1:9650/ext/bc/LEJHppkiGCMMrTyH8y6CGSuWaB6g3ZN6TVqJ9WUrTwwUNiz6N/rpc`
- Native gas token shown in app: `WAAX`

## ARX Token

- Token name: AtheraX
- Symbol: `ARX`
- Contract address: `0xb1435740f3dF05E09E696013CD7e4510e2462b92`
- Decimals: `18`
- Total supply: `500,000,000`
- Owner/admin wallet: `0x141a593945004640Fe19857C455d3E7A393a1835`
- Deployer wallet: `0x453CaC3F1bF04C15DfF51E2Befe04f755B8DFfb3`

## Athera Passport Registry

- Active registry: `0xA33c065d38c7AEb5d2f046E883888Cd441809c9D`
- Deprecated registry: `0x84B325D8612a570089821E165Bc429720e3C4781`
- Chain ID: `1517`
- rARX token used for Passport fees: `0x9D5F0bb78d14F11eE0517F4BD3fD3C13007C952c`
- Passport owner/admin wallet: `0x7a595334e59f7E5D703550210cb55c1d4448C57F`
- Passport treasury wallet: `0x7a595334e59f7E5D703550210cb55c1d4448C57F`
- Payment mode: `AuthorizedIssuer`
- Passport creation fee: `143 rARX`
- Verification tier fee: `215 rARX`
- Avatar update fee: `143 rARX`
- Required Passport fee: `358 rARX`
- Deployment artifact: `contracts/deployments/AtheraPassportRegistry.athera.json`
- Do not use the deprecated registry for new wallet, backend, or website integrations. It remains on-chain, but new integrations should use only the active registry above.

## Athera Passport MVP Flow

- Backend challenge endpoint: `POST /api/passport/challenge`
- Backend verification endpoint: `POST /api/passport/verify`
- Backend authorization endpoint: `POST /api/passport/authorize`
- Wallet flow: get challenge, capture selfie hash, confirm liveness, request issuer authorization, prepare `createPassportWithAuthorization(...)`, then sign/broadcast through the existing wallet send flow.
- Backend signing env: `ATHERA_PASSPORT_ISSUER_PRIVATE_KEY`
- Current active contract issuer: `0x141a593945004640Fe19857C455d3E7A393a1835`
- Current active contract owner: `0x7a595334e59f7E5D703550210cb55c1d4448C57F`
- If the backend should sign with the owner wallet instead, the owner must first activate that wallet as an issuer with `contracts/scripts/set-athera-passport-issuer.mjs`.
- `ATHERA_PASSPORT_REQUIRE_PAYMENT_TX=0` keeps the MVP usable without a payment receipt. Set it to `1` when the wallet payment step is ready and users can paste a confirmed rARX transfer transaction hash.

## Logo

- Bundled app asset: `ARXLogo`
- Source image: `/Users/tevdev/Crypto Logo with Planet Theme.png`
- Local token logo: `/Users/tevdev/Documents/Codex/athera-arx-token/assets/arx-logo-512.png`
- IPFS URI: `ipfs://QmVYKu2byTqANdTUjB6UhC7TE4sme1zQVtjdJCWHpcppDf`
- Thirdweb CDN: `https://e4f24fa78d6232899b23d259c733a74d.ipfscdn.io/ipfs/bafybeidk76a7xcql7ybt7umisvul5iisoxnytvchrdqlgqs4holcfhje4i/`

## Thirdweb

- Client ID: `e4f24fa78d6232899b23d259c733a74d`
- Secret key storage file: `/Users/tevdev/Documents/Codex/.env.thirdweb`
- Do not commit or publish the secret key.
- Thirdweb domain: `athera.network`
- Thirdweb verification TXT name: `_tw-cmq8gc4ya11emam0labargp17`
- Thirdweb verification TXT content: `tw-verify=5d0a6ab1178f1c25616d68a12934830a`

## Important App Files

- Network/token constants: `AtheraVerse/AtheraConstants.swift`
- RPC balance and transaction calls: `AtheraVerse/AtheraRPCService.swift`
- Wallet state and live balances: `AtheraVerse/AtheraWalletViewModel.swift`
- Keychain wallet import: `AtheraVerse/AtheraWalletStore.swift`
- Send transaction builder: `AtheraVerse/AtheraTransactionBuilder.swift`
- Signing and broadcasting: `AtheraVerse/AtheraSendService.swift`
- SwiftUI app screen: `AtheraVerse/ContentView.swift`
- App entry: `AtheraVerse/AtheraVerseApp.swift`
- Network entitlement: `AtheraVerse/AtheraVerse.entitlements`
- Token logo asset: `AtheraVerse/Assets.xcassets/ARXLogo.imageset`

## Current Wallet Features

- Connect/import wallet by EVM address and private key.
- Stores wallet secret in iOS Keychain.
- Shows live WAAX native gas balance.
- Shows live ARX ERC-20 balance.
- Prepares WAAX native transfers.
- Prepares ARX ERC-20 `transfer(address,uint256)` transactions.
- Estimates nonce, gas price, and gas limit through Athera RPC.
- Signs local legacy EVM transactions for chain `1517`.
- Broadcasts signed raw transactions with `eth_sendRawTransaction`.

## Current Signing Limitation

- Sending currently requires a raw 64-character EVM private key.
- Recovery phrase signing is not enabled yet.
- The app verifies that the imported private key matches the active wallet address before broadcasting.

## Build Commands

Resolve Swift packages:

```bash
xcodebuild -resolvePackageDependencies \
  -project /Users/tevdev/Desktop/AtheraVerse/AtheraVerse.xcodeproj \
  -scheme AtheraVerse
```

Build simulator app:

```bash
xcodebuild \
  -project /Users/tevdev/Desktop/AtheraVerse/AtheraVerse.xcodeproj \
  -scheme AtheraVerse \
  -sdk iphonesimulator \
  -destination 'generic/platform=iOS Simulator' \
  build
```

## Last Verified Build

- Build result: `BUILD SUCCEEDED`
- Date: 2026-06-10
- Target: iOS Simulator
- Scheme: `AtheraVerse`

## Safe Test Flow

1. Confirm node and Cloudflare tunnel are running.
2. Confirm public RPC returns chain ID `0x5ed`.
3. Import a small test wallet using a raw EVM private key.
4. Send a tiny WAAX amount first.
5. Confirm transaction hash and refreshed balance.
6. Send a tiny ARX amount.
7. Only test larger transfers after small transfers confirm on-chain.

## Security Notes

- Do not paste private keys into public chats or commit them to Git.
- Do not store production keys in markdown files.
- Rotate any key that was exposed outside local private storage.
- Use a test wallet for early app testing.
