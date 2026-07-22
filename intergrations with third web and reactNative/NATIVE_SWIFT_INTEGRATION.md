# Native Swift Integration Details

## AtheraThirdwebConfig.swift

Current public thirdweb client ID:

```swift
static let clientID = "c8d62e4ec55216d4169ad674fdfc7847"
```

The config mirrors the native app constants:

```swift
static let chainID = AtheraConstants.chainID
static let rpcURL = AtheraConstants.rpcURL
static let nativeSymbol = AtheraConstants.nativeSymbol
static let arxContractAddress = AtheraConstants.arxContractAddress
static let marketplacePostUploadFeeWAAX = AtheraConstants.marketplacePostUploadFeeWAAX
```

## AtheraConstants.swift

Important payment constants:

```swift
static let nativeSymbol = "WAAX"
static let arxSymbol = "ARX"
static let arxContractAddress = "0xb1435740f3dF05E09E696013CD7e4510e2462b92"
static let arxSaleWallet = ownerWallet
static let marketplaceEscrowWallet = ownerWallet
static let arxPerWAAX = 100
static let marketplacePostUploadFeeWAAX = "0.01"
```

## Transaction Builder Flows

WAAX native transfer:

```swift
makeNativeTransfer(to:amount:)
```

ARX ERC-20 transfer:

```swift
makeARXTransfer(to:amount:)
```

ARX marketplace service payment:

```swift
makeARXMarketplacePayment(to:amount:serviceTitle:)
```

Buy ARX with WAAX:

```swift
makeARXPurchasePayment(waaxAmount:expectedARX:)
```

Marketplace post upload fee:

```swift
makeMarketplacePostUploadFee(postTitle:)
```

## Marketplace Post Upload Fee Behavior

The post upload fee is paid in WAAX.

Flow:

```text
User writes marketplace post
-> app prepares WAAX fee transaction
-> user reviews and signs
-> transaction broadcasts
-> post is inserted into marketplace feed only after success
```

## Marketplace Payment Behavior

Marketplace service purchases use ARX.

Flow:

```text
User selects service
-> app prepares ARX ERC-20 transfer
-> WAAX pays network gas
-> ARX is sent to developer payout wallet
```
