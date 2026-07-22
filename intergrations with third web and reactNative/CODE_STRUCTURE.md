# Code Structure

## Native SwiftUI App

```text
AtheraVerse/
  AtheraThirdwebConfig.swift
  AtheraConstants.swift
  AtheraTransactionBuilder.swift
  AtheraSendService.swift
  AtheraRPCService.swift
  AtheraWalletStore.swift
  AtheraWalletViewModel.swift
  AtheraProfileStore.swift
  AtheraSupabaseProfileService.swift
  ContentView.swift
```

## React Native thirdweb Module

```text
thirdweb-react-native/
  package.json
  package-lock.json
  tsconfig.json
  .env.example
  README.md
  src/
    thirdweb/
      atheraThirdweb.ts
    components/
      AtheraThirdwebPanel.tsx
```

## Backend / Database

```text
ATHERAVERSE_SUPABASE_SCHEMA.sql
```

## Important Native Files

`AtheraThirdwebConfig.swift`

- Stores public thirdweb client ID.
- Mirrors chain, token, marketplace, and fee constants for thirdweb-related app code.

`AtheraTransactionBuilder.swift`

- Builds WAAX native transfer transactions.
- Builds ARX ERC-20 transfer calldata.
- Builds ARX marketplace payment transactions.
- Builds WAAX payment transactions for buying ARX.
- Builds WAAX marketplace post upload fee transactions.

`ContentView.swift`

- Contains Marketplace tab.
- Contains Buy ARX panel.
- Contains ARX service payment buttons.
- Contains marketplace post composer.
- Publishes posts only after WAAX upload fee transaction succeeds.

`AtheraProfileStore.swift`

- Stores developer profile locally.
- Adds payout wallet for marketplace service payments.
- Supports Supabase sync status.

## Important React Native Files

`src/thirdweb/atheraThirdweb.ts`

- Creates thirdweb client.
- Defines Athera chain.
- Defines ARX contract.
- Exports helpers for ARX marketplace payment, ARX purchase, and WAAX post upload fee.

`src/components/AtheraThirdwebPanel.tsx`

- Wraps thirdweb provider.
- Shows wallet connect button.
- Sends ARX marketplace payments.
- Sends WAAX payments for ARX purchase.
- Sends WAAX marketplace post upload fee.
