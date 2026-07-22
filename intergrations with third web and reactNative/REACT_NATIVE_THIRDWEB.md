# React Native thirdweb Integration Details

## Package Location

```text
thirdweb-react-native/
```

## Installed Dependencies

Main dependency:

```json
"thirdweb": "^5.0.0"
```

Installed package version in lockfile:

```text
thirdweb 5.120.1
```

Other important dependencies:

```json
"react": "^19.0.0",
"react-native": "^0.79.0",
"@react-native-async-storage/async-storage": "^2.1.0"
```

## Environment

`.env.example` contains:

```bash
EXPO_PUBLIC_THIRDWEB_CLIENT_ID=c8d62e4ec55216d4169ad674fdfc7847
```

Only use the public client ID in React Native.

## thirdweb Client and Chain

File:

```text
thirdweb-react-native/src/thirdweb/atheraThirdweb.ts
```

Main exports:

```ts
thirdwebClient
atheraChain
arxContract
prepareARXMarketplacePayment()
prepareARXPurchase()
prepareMarketplacePostUploadFee()
```

## React Native Panel

File:

```text
thirdweb-react-native/src/components/AtheraThirdwebPanel.tsx
```

Main component:

```tsx
AtheraThirdwebRoot
```

Capabilities:

- Connect wallet with thirdweb `ConnectButton`.
- Buy ARX by sending WAAX to ARX sale wallet.
- Pay marketplace service in ARX.
- Pay marketplace post upload fee in WAAX.

## Commands

Install:

```bash
cd "thirdweb-react-native"
npm install
```

Typecheck:

```bash
npm run typecheck
```

Current result:

```text
PASSED
```

## TypeScript Note

`skipLibCheck` is enabled in `tsconfig.json` because React Native, DOM, Node, and thirdweb dependency declaration files conflict during typechecking. This avoids checking dependency `.d.ts` files while still validating the local integration source.
