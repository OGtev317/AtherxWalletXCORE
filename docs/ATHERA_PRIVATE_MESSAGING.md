# Athera Private Messaging

This MVP keeps plaintext out of Athera transactions.

## Layers

- Wallet encryption layer: generates messaging keys, encrypts/decrypts text locally.
- Identity layer: binds a wallet address to public messaging keys through `registerMessagingKey`.
- Contract transport layer: emits encrypted payloads and stealth-style inbox tags.
- Indexer layer: watches `PrivateMessagePosted` and `DirectEncryptedMessagePosted` events.

## Recommended Flow

1. Wallet generates two ECDH keypairs:
   - messaging key for decrypting message bodies
   - scan key for recognizing private inbox tags
2. Wallet registers public keys on `AtheraPrivateMessenger`.
3. Sender fetches recipient public keys.
4. Sender encrypts the message locally.
5. Sender or relayer submits:
   - `inboxTag`
   - `threadId`
   - `nullifier`
   - `encryptedEnvelope`
   - `ciphertext`
6. Recipient wallet scans events, recognizes tags, and decrypts locally.

## Contract Modes

### Direct MVP

`sendDirectEncryptedMessage(to, threadId, encryptedEnvelope, ciphertext)`

This is easiest to use and still keeps text private, but sender and recipient addresses are public.

### Private / Relayed

`postPrivateMessage(inboxTag, threadId, nullifier, encryptedEnvelope, ciphertext)`

This does not expose sender or recipient in event fields. Use a relayer when sender address privacy matters.

## Deployment

```sh
cd /Users/tevdev/Desktop/AtherxWalletXCORE/contracts
DEPLOYER_PRIVATE_KEY=0x... npm run deploy:private-messenger
```

Optional fee:

```sh
ATHERA_MIN_MESSAGE_FEE_WEI=1000000000000000 DEPLOYER_PRIVATE_KEY=0x... npm run deploy:private-messenger
```

## Privacy Limits

This design hides plaintext. The private path also avoids direct `from` and `to` event fields, but it is not perfect anonymity.

Possible leaks:

- relayer logs
- IP and timing
- message size
- gas funding source
- repeated app behavior

For stronger privacy later, add Semaphore-style group proofs or a stronger stealth-address registry.
