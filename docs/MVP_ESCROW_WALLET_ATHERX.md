# AtherX MVP Escrow Wallet Documentation

## 1) Project Scope
AtherX MVP adds freelancer-focused escrow flows to the existing Athera wallet:
- Milestone escrow lifecycle (create, fund, approve, auto-release, claim)
- Invoice/reminder workflow
- Payout split planning (Spend/Tax/Reserve)
- In-wallet transaction preparation and broadcast

## 2) Networks and Core IDs
- Athera Chain ID: `1517`
- Athera Blockchain ID: `LEJHppkiGCMMrTyH8y6CGSuWaB6g3ZN6TVqJ9WUrTwwUNiz6N`
- Athera Subnet ID: `2uoDdh9FZi4HFDKQMYAztVXSYEwYkknvo9EZJfnQbYrVw8k75n`
- Athera RPC: `http://127.0.0.1:9650/ext/bc/LEJHppkiGCMMrTyH8y6CGSuWaB6g3ZN6TVqJ9WUrTwwUNiz6N/rpc`

## 3) Contract Deployment (Completed)
### FreelanceEscrow
- Contract source: `contracts/src/FreelanceEscrow.sol`
- Deployed address: `0xC080A08963f7A515989303C6b7537aC83A4CaEB0`
- Deployment tx hash: `0xe05b2b22950417e7d181bae37d4e4f6e8b63dcb0f0a5313bf11dd7d6f0b31765`
- Chain: Athera (1517)
- Deployment artifact: `contracts/deployments/FreelanceEscrow.athera.json`

### Contract Functions
- `createMilestone(address client, address token, uint256 amount, uint64 dueDate, string metadataURI)`
- `fundMilestone(uint256 milestoneID)`
- `approveRelease(uint256 milestoneID)`
- `autoRelease(uint256 milestoneID)`
- `claim(uint256 milestoneID)`

## 4) Wallet Integration (Completed)
### Updated Files
- `AtheraVerse/AtheraConstants.swift`
- `AtheraVerse/AtheraTransactionBuilder.swift`
- `AtheraVerse/AtheraFreelanceMVPService.swift` (new)
- `AtheraVerse/ContentView.swift`

### Wallet Features Added
- New `Freelance` tab in app navigation
- Milestone create form (client, token, amount, due date, metadata URI)
- In-app local milestone tracking and statuses
- One-click action prep for fund/approve/claim
- Reminder message generation
- Payout split preview:
  - Spend: 70%
  - Tax: 20%
  - Reserve: 10%

### Safety/Config
- `freelanceEscrowContractAddress` is set to deployed contract
- Transaction prep blocks if escrow address is zero

## 5) Build Verification (Completed)
- Xcode simulator build was executed after integration
- Result: `BUILD SUCCEEDED`
- App installed and launched in iOS simulator (`iPhone 17 Pro`)

## 6) Backend Proxy for thirdweb (Completed)
To keep `THIRDWEB_SECRET_KEY` out of iOS code, a local backend proxy was added:
- Path: `backend/`
- Service: `backend/server.js`
- Health endpoint: `GET http://127.0.0.1:8788/healthz`
- Env template: `backend/.env.example`

### Backend Commands
```bash
cd /Users/tevdev/Desktop/AtherxWalletXCORE/backend
cp .env.example .env
# set THIRDWEB_CLIENT_ID and THIRDWEB_SECRET_KEY in .env
npm install
npm start
```

### iOS Integration Changes
- `AtheraBackendConfig.backendBaseURL` points to `http://127.0.0.1:8788` by default
- Override it with `ATHERA_BACKEND_BASE_URL` for a different local host or iPhone path
- thirdweb auth/relay/onramp calls route through backend endpoints:
  - `/api/thirdweb/auth/initiate`
  - `/api/thirdweb/auth/complete`
  - `/api/thirdweb/transactions`
  - `/api/thirdweb/transactions/:id`
  - `/api/thirdweb/onramp/prepare`

## 7) thirdweb CLI Validation
Executed with:
```bash
npx thirdweb --version
cd contracts
npx thirdweb detect
npx thirdweb build
```

Results:
- CLI version: `0.14.12`
- `detect`: recognized project as Hardhat contract app
- `build`: currently fails in CLI with `SyntaxError: "undefined" is not valid JSON`
- `npx hardhat compile` still succeeds (`No contracts to compile`)

## 8) Explorer Setup (In Progress)
A local Blockscout stack was created:
- Path: `explorer/docker-compose.yml`
- Services:
  - `athera-explorer-db` (Postgres)
  - `athera-explorer-redis` (Redis)
  - `athera-explorer` (Blockscout)

Current status:
- Containers start, but explorer indexing currently shows RPC connection-refused errors from inside container.
- This indicates additional RPC connectivity/config tuning is still needed for full explorer readiness.

## 9) Operational Commands
### Wallet Build
```bash
cd /Users/tevdev/Desktop/AtherxWalletXCORE
xcodebuild -project AtheraVerse.xcodeproj -scheme AtheraVerse -sdk iphonesimulator -configuration Debug CODE_SIGNING_ALLOWED=NO build
```

### Simulator Launch (Validated)
```bash
xcrun simctl boot D29587FD-F2DE-4C89-8ACF-280C531ECEDB
APP_PATH="/Users/tevdev/Library/Developer/Xcode/DerivedData/AtheraVerse-duzpiwltpnhqsadbpcioyyboyodw/Build/Products/Debug-iphonesimulator/AtheraVerse.app"
xcrun simctl install D29587FD-F2DE-4C89-8ACF-280C531ECEDB "$APP_PATH"
xcrun simctl launch D29587FD-F2DE-4C89-8ACF-280C531ECEDB Tev-Dev.AtheraVerse
```

### Explorer Stack
```bash
cd /Users/tevdev/Desktop/AtherxWalletXCORE/explorer
docker compose up -d
docker compose logs -f blockscout
```

### Check Deployed Contract Code
```bash
curl -s -X POST \
  http://127.0.0.1:9650/ext/bc/LEJHppkiGCMMrTyH8y6CGSuWaB6g3ZN6TVqJ9WUrTwwUNiz6N/rpc \
  -H 'content-type: application/json' \
  --data '{"jsonrpc":"2.0","id":1,"method":"eth_getCode","params":["0xC080A08963f7A515989303C6b7537aC83A4CaEB0","latest"]}'
```

## 10) MVP Workflow (Designer/Dev Freelancer)
1. Freelancer creates milestone in wallet.
2. Client funds milestone escrow.
3. Freelancer sends reminders as needed.
4. Client approves release OR timeout path via auto-release.
5. Freelancer claims funds.
6. Wallet uses split guidance for spend/tax/reserve planning.

## 11) Next Steps
- Finalize and stabilize local explorer RPC connectivity.
- Add contract verification flow in explorer once stable.
- Replace local milestone UUID mapping with on-chain returned milestone IDs in UI state.
- Add invoice JSON schema + IPFS upload helper for metadataURI.
- Add multi-wallet payout auto-routing for real spend/tax/reserve transfers.
