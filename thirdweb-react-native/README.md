# Athera thirdweb React Native Module

This module connects Athera marketplace flows to the thirdweb React Native SDK.

It mirrors the SwiftUI wallet flows already in the Xcode app:

- Connect wallet with thirdweb.
- Buy ARX by sending WAAX to the ARX sale wallet.
- Pay developers in ARX for marketplace services.
- Pay the WAAX marketplace post upload fee.

## Setup

1. Copy `.env.example` to `.env`.
2. Keep `EXPO_PUBLIC_THIRDWEB_CLIENT_ID` set to the public thirdweb client ID.
3. Do not place `THIRDWEB_SECRET_KEY` in this client app. Use the secret key only in local scripts, backend services, or deploy/admin workflows.
4. Install dependencies:

```bash
npm install
```

5. Run TypeScript validation:

```bash
npm run typecheck
```

## Main Files

- `src/thirdweb/atheraThirdweb.ts`: thirdweb client, Athera chain, ARX contract, and transaction helpers.
- `src/thirdweb/atheraEncryptedRegistry.ts`: Athera-only viem helpers for registrar/encrypted contracts with bytecode preflight checks.
- `src/components/AtheraThirdwebPanel.tsx`: wallet connect and transaction buttons.

## Encrypted Registrar Reads (viem)

Use the helper module to avoid `readContract` returning `0x` on the wrong chain or undeployed addresses.

```ts
import {
  assertAtheraChainId,
  assertEncryptedContractsReady,
  getRegisteredUserPublicKey,
} from "./src/thirdweb/atheraEncryptedRegistry";

await assertAtheraChainId(activeChainId);
await assertEncryptedContractsReady();
const pubKey = await getRegisteredUserPublicKey(
  "0x141a593945004640Fe19857C455d3E7A393a1835",
);
```

## SwiftUI App Relationship

The current iOS app remains native SwiftUI. This module is bridge-ready for a future React Native screen or a companion React Native app. The Swift app also has matching constants in `AtheraThirdwebConfig.swift`.
