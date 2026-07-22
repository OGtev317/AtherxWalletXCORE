# Payment Flows

## Asset Roles

```text
WAAX = gas token and post upload fee token
ARX = marketplace service payment token
```

## Buy ARX Flow

```text
User enters WAAX amount
-> app calculates expected ARX
-> app prepares native WAAX payment to ARX sale wallet
-> user signs transaction
-> transaction broadcasts
-> ARX fulfillment should be handled by sale contract or backend
```

Current quote:

```text
1 WAAX = 100 ARX
```

Important production note:

The current code prepares the WAAX payment. For production, ARX delivery should be automated through a sale smart contract or backend fulfillment service.

## Marketplace Service Payment Flow

```text
User selects service
-> app prepares ARX ERC-20 transfer to developer payout wallet
-> WAAX pays network gas
-> user signs transaction
-> ARX transfers to developer payout wallet
```

## Marketplace Post Upload Fee Flow

```text
User writes marketplace post
-> app prepares 0.01 WAAX payment to marketplace escrow wallet
-> user signs transaction
-> transaction broadcasts
-> post is added to marketplace feed
```

Current upload fee:

```text
0.01 WAAX
```

## Wallet Requirements

The native Swift app currently signs using imported raw EVM private keys stored in iOS Keychain.

Recovery phrase signing is not enabled yet.

## Gas Behavior

Every on-chain transaction uses WAAX for gas because Athera's native token pays network fees.

That includes:

- ARX ERC-20 payments
- ARX purchases
- marketplace post upload fees
- direct WAAX transfers
