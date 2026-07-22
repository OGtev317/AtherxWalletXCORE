# Athera Passport Runbook

Last updated: 2026-07-04

This file is the operating reference for the current Athera Passport MVP. Keep it free of private keys, seed phrases, passwords, and raw secrets.

## Current Network

- Network: `Athera`
- EVM chain ID: `1517`
- Native gas token: `WAAX`
- Blockchain ID: `LEJHppkiGCMMrTyH8y6CGSuWaB6g3ZN6TVqJ9WUrTwwUNiz6N`
- Subnet ID: `2uoDdh9FZi4HFDKQMYAztVXSYEwYkknvo9EZJfnQbYrVw8k75n`
- Public RPC: `https://rpc.athera.network/ext/bc/LEJHppkiGCMMrTyH8y6CGSuWaB6g3ZN6TVqJ9WUrTwwUNiz6N/rpc`
- Local RPC: `http://127.0.0.1:9650/ext/bc/LEJHppkiGCMMrTyH8y6CGSuWaB6g3ZN6TVqJ9WUrTwwUNiz6N/rpc`

## Active Passport Contract

- Registry: `0xA33c065d38c7AEb5d2f046E883888Cd441809c9D`
- Deprecated registry: `0x84B325D8612a570089821E165Bc429720e3C4781`
- rARX token: `0x9D5F0bb78d14F11eE0517F4BD3fD3C13007C952c`
- Owner/admin wallet: `0x7a595334e59f7E5D703550210cb55c1d4448C57F`
- Treasury wallet: `0x7a595334e59f7E5D703550210cb55c1d4448C57F`
- Payment mode: `AuthorizedIssuer`
- Passport creation fee: `143 rARX`
- Verification tier fee: `215 rARX`
- Avatar update fee: `143 rARX`
- Required Passport fee: `358 rARX`
- Deployment artifact: `contracts/deployments/AtheraPassportRegistry.athera.json`

Do not point the wallet, backend, website, or scripts to the deprecated registry for new work.

## Wallet Roles

Keep these roles separate:

- Contract owner/admin: controls fees, issuers, treasury, and owner-only settings.
- Passport issuer/verifier: signs mint authorizations after the backend verification flow.
- User wallet: owns one Passport and pays gas.
- Treasury wallet: receives rARX fees when payment enforcement is enabled.

The app must not hardcode or auto-link a user wallet. It should only show a wallet after import, connection, or secure storage restore.

## MVP User Flow

1. User imports or connects an Athera wallet.
2. User requests a Passport liveness challenge.
3. User captures or generates a selfie proof hash.
4. User confirms the liveness prompt.
5. Backend creates a verification record.
6. Backend signs a mint authorization with the configured Passport issuer key.
7. Wallet reviews `createPassportWithAuthorization(...)`.
8. User signs and broadcasts the transaction.
9. Registry stores one on-chain Passport for that wallet.
10. App verifies the transaction receipt and updates status to `Submitted On-chain`.

## App Status Model

Use clear user-facing states:

- `Needs Wallet`
- `Needs Liveness`
- `Ready to Mint`
- `Review Transaction`
- `Sending`
- `Submitted On-chain`
- `Failed`

If an authorization exists but no signer exists, show the button as `Import Wallet Key to Send`. Do not hide the transaction action without explaining why.

## Backend Endpoints

Backend base URL for local development:

```bash
http://127.0.0.1:8788
```

Core endpoints:

```bash
GET  /healthz
GET  /api/passport/config
GET  /api/passport/security?walletAddress=0x...
POST /api/passport/challenge
POST /api/passport/verify
POST /api/passport/authorize
```

Health check:

```bash
curl -s http://127.0.0.1:8788/healthz | jq
```

Expected Passport health fields:

```json
{
  "passport": {
    "registry": "0xA33c065d38c7AEb5d2f046E883888Cd441809c9D",
    "hasIssuerKey": true,
    "requirePaymentTx": false
  }
}
```

For the MVP, `ATHERA_PASSPORT_REQUIRE_PAYMENT_TX=0` allows authorization without a payment transaction hash. Set it to `1` only after the wallet has a complete rARX payment flow and receipt enforcement is ready.

## Cross-chain Security MVP

Athera Passport does not automatically secure every blockchain. It becomes a security feature when a wallet, dApp, contract, or backend checks Passport status before allowing a protected action.

Avalanche-first verifier flow:

1. User connects a wallet to an Avalanche or Avalanche L1 dApp.
2. The dApp calls `GET /api/passport/security?walletAddress=<wallet>`.
3. The backend reads the Athera Passport registry with `passportOf(address)`, `passports(uint256)`, and `isPassportValid(address)`.
4. The dApp allows the protected action only when `access.allowProtectedAction` is `true`.
5. The dApp re-checks Passport status before high-risk actions such as DAO votes, escrow releases, token claims, or high-value payments.

Security response fields:

```json
{
  "ok": true,
  "chainId": 1517,
  "registry": "0xA33c065d38c7AEb5d2f046E883888Cd441809c9D",
  "securityUse": "Avalanche-first wallet access credential",
  "passport": {
    "found": true,
    "passportId": "1",
    "valid": true,
    "status": "Active",
    "verificationLevel": 1,
    "expiresAt": "2027-07-04T00:00:00.000Z"
  },
  "access": {
    "allowProtectedAction": true,
    "reason": "Active Athera Passport found for this wallet."
  }
}
```

Do not expose raw selfie data or private identity documents to external apps. External integrations should receive only Passport status, verification level, expiration, proof hash, nullifier hash, and registry metadata.

Future cross-chain path:

1. Keep Athera L1 as the source registry.
2. Add signed Passport status attestations for apps that cannot read Athera directly.
3. Add verifier contracts for high-value Avalanche integrations.
4. Add Avalanche-native ICM status sharing after the Athera-native Passport flow is stable.

## Required Backend Environment

- `ATHERA_PASSPORT_ISSUER_PRIVATE_KEY`: issuer private key used by the backend to sign authorizations.
- `ATHERA_PASSPORT_REGISTRY`: active registry address.
- `ATHERA_PASSPORT_TREASURY`: treasury wallet address.
- `ATHERA_PASSPORT_REQUIRED_FEE_RARX`: currently `358`.
- `ATHERA_PASSPORT_REQUIRE_PAYMENT_TX`: `0` for MVP bypass, `1` for enforced rARX payment receipt.

Never commit environment files containing private keys.

## Contract Scripts

Run these from:

```bash
cd /Users/tevdev/Desktop/AtherxWalletXCORE/contracts
```

Set Passport fees:

```bash
export OWNER_PRIVATE_KEY="$(tr -d '\n\r[:space:]' < /path/to/owner-key.hex)"
node scripts/set-athera-passport-fees.mjs
unset OWNER_PRIVATE_KEY
```

Set issuer:

```bash
export OWNER_PRIVATE_KEY="$(tr -d '\n\r[:space:]' < /path/to/owner-key.hex)"
export PASSPORT_ISSUER_ADDRESS="0xIssuerAddressHere"
node scripts/set-athera-passport-issuer.mjs
unset OWNER_PRIVATE_KEY
unset PASSPORT_ISSUER_ADDRESS
```

Safe key export pattern:

```bash
platform keys export --name <key-name> --format hex --output-file /tmp/athera-ownerkey.hex
export OWNER_PRIVATE_KEY="$(tr -d '\n\r[:space:]' < /tmp/athera-ownerkey.hex)"
# run the required script
unset OWNER_PRIVATE_KEY
rm -f /tmp/athera-ownerkey.hex
```

Never use `--unsafe-stdout` unless intentionally auditing a throwaway key in a private terminal.

## Pre-Broadcast Checks

Before any owner-only or issuer-changing transaction:

1. Confirm the target contract address.
2. Confirm the chain ID is `1517`.
3. Confirm the signer address.
4. Confirm the contract owner address.
5. Confirm the action and fee amounts.
6. Broadcast only after the signer matches the required role.

The scripts intentionally fail if the signer is not the contract owner.

## Verify Athera RPC

```bash
curl -s -X POST \
  -H 'content-type: application/json' \
  --data '{"jsonrpc":"2.0","id":1,"method":"eth_chainId","params":[]}' \
  https://rpc.athera.network/ext/bc/LEJHppkiGCMMrTyH8y6CGSuWaB6g3ZN6TVqJ9WUrTwwUNiz6N/rpc
```

Expected result:

```json
{"jsonrpc":"2.0","id":1,"result":"0x5ed"}
```

Check latest block:

```bash
curl -s -X POST \
  -H 'content-type: application/json' \
  --data '{"jsonrpc":"2.0","id":1,"method":"eth_blockNumber","params":[]}' \
  https://rpc.athera.network/ext/bc/LEJHppkiGCMMrTyH8y6CGSuWaB6g3ZN6TVqJ9WUrTwwUNiz6N/rpc
```

## Verify a Passport Mint

Replace `TX_HASH` and `WALLET_ADDRESS` before running.

```bash
cd /Users/tevdev/Desktop/AtherxWalletXCORE/contracts

node --input-type=module <<'NODE'
import { ethers } from './node_modules/ethers/lib.esm/index.js';

const rpc = 'https://rpc.athera.network/ext/bc/LEJHppkiGCMMrTyH8y6CGSuWaB6g3ZN6TVqJ9WUrTwwUNiz6N/rpc';
const registry = '0xA33c065d38c7AEb5d2f046E883888Cd441809c9D';
const txHash = 'TX_HASH';
const walletAddress = 'WALLET_ADDRESS';

const provider = new ethers.JsonRpcProvider(rpc, { chainId: 1517, name: 'athera' });
const receipt = await provider.getTransactionReceipt(txHash);
const tx = await provider.getTransaction(txHash);
const contract = new ethers.Contract(
  registry,
  ['function passportOf(address account) view returns (uint256)'],
  provider
);

console.log(JSON.stringify({
  latestBlock: await provider.getBlockNumber(),
  transaction: tx ? {
    hash: tx.hash,
    from: tx.from,
    to: tx.to,
    nonce: tx.nonce,
    blockNumber: tx.blockNumber
  } : null,
  receipt: receipt ? {
    status: receipt.status,
    blockNumber: receipt.blockNumber,
    gasUsed: receipt.gasUsed.toString(),
    logs: receipt.logs.length
  } : null,
  passportId: (await contract.passportOf(walletAddress)).toString()
}, null, 2));
NODE
```

Known first successful Passport mint:

- Wallet: `0x7a595334e59f7E5D703550210cb55c1d4448C57F`
- Transaction: `0x93b9ed556a991c989d5b0ca19fc514ab96e8c70ff9012dbf065a4c48d0981fce`
- Block: `153`
- Receipt status: `1`
- On-chain Passport ID: `1`

## Decode Passport Struct

The registry `passports(uint256)` getter returns:

```solidity
function passports(uint256 passportId) view returns (
  uint256 id,
  address account,
  bytes32 proofHash,
  uint8 status,
  address issuer,
  uint8 verificationLevel,
  bytes32 nullifierHash,
  uint64 createdAt,
  uint64 updatedAt,
  uint64 expiresAt,
  uint8 avatarKind,
  string avatarURI,
  address avatarNFTContract,
  uint256 avatarNFTTokenId,
  uint64 avatarUpdatedAt
)
```

Use this full shape when decoding Passport records. A shorter ABI will fail.

## Mistakes to Avoid

- Do not hardcode a wallet into app state and treat it like a connected user wallet.
- Do not guess private keys or use passwords as private keys.
- Do not print private keys to stdout.
- Do not run scripts from the wrong directory.
- Do not send owner-only transactions before checking the signer against `owner()`.
- Do not rely only on app status. Verify the transaction receipt and registry state.
- Do not hide a disabled send action. Tell the user what signer, wallet, or authorization is missing.
- Do not point new integrations to the deprecated registry.

## Recovery Notes

If the app says `Ready to Mint` but does not show a send button:

1. Confirm wallet is imported or connected.
2. Confirm `athera.passport.authorizationJSON` exists.
3. Refresh mint authorization if the proof was created before authorization persistence was added.
4. Confirm the transaction review sheet shows the signer row.
5. If the signer row says no signer is saved, import a wallet key or connect a relay session.

If a script fails with `Signer is not contract owner`:

1. Stop before broadcasting anything else.
2. Compare the printed signer address with the printed owner address.
3. Export the correct owner key to a file, not stdout.
4. Re-run the script only after the signer matches the owner.

If a script fails with `invalid BytesLike value`:

1. The key is not a real private key.
2. Use a 64-character hex private key, with or without `0x`.
3. Do not use a wallet password, passphrase, or key name as `OWNER_PRIVATE_KEY`.

## Recommended Next Build Order

1. Keep the current Passport mint flow stable.
2. Add a read-only Passport lookup screen by wallet address.
3. Add avatar setting after Passport creation.
4. Add rARX payment receipt enforcement.
5. Add a production-grade verifier service with audit logs.
6. Add Passport renewal and expiration UI.
7. Add cross-chain Passport read adapters after the Athera-native flow is stable.
