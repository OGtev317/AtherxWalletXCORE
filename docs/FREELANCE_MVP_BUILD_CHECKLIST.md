# Freelance MVP Build Checklist

Last updated: 2026-06-18

## Goal
Deliver a working one-milestone freelance flow in wallet:
`create -> fund -> delivered -> approved -> claim`, with transaction hash history and backend persistence.

## Contract Calls (Athera Escrow)

Contract address source:
- `AtheraConstants.freelanceEscrowContractAddress`

Required methods and current builder mappings:
1. `createMilestone(address client, address token, uint256 amount, uint64 dueDate, string metadataURI)`
   - Builder: `AtheraTransactionBuilder.makeFreelanceEscrowCreateMilestone(...)`
   - UI trigger: `ContentView.prepareFreelanceCreateMilestoneTransaction()`
2. `fundMilestone(uint256 milestoneID)`
   - Builder: `AtheraTransactionBuilder.makeFreelanceEscrowFundMilestone(...)`
   - UI trigger: Milestone action `Fund`
3. `approveRelease(uint256 milestoneID)`
   - Builder: `AtheraTransactionBuilder.makeFreelanceEscrowApproveRelease(...)`
   - UI trigger: Milestone action `Approve`
4. `claim(uint256 milestoneID)`
   - Builder: `AtheraTransactionBuilder.makeFreelanceEscrowClaim(...)`
   - UI trigger: Milestone action `Claim`

## API Surface (Backend)

Base URL:
- `AtheraBackendConfig.backendBaseURL`

Freelance endpoints:
1. `GET /api/freelance/milestones?wallet=0x...`
   - Returns all milestones for wallet as client or freelancer.
2. `POST /api/freelance/milestones`
   - Upserts a milestone record from app.
3. `PATCH /api/freelance/milestones/:id?wallet=0x...`
   - Updates lifecycle status and tx metadata.

## File Ownership

### iOS App
1. `AtheraFreelanceMVPService.swift`
   - Local cache, lifecycle status updates, backend sync.
2. `ContentView.swift`
   - Freelance UI, milestone action buttons, tx preparation and broadcast integration.
3. `AtheraTransactionBuilder.swift`
   - Escrow calldata generation and prepared transaction objects.
4. `AtheraBackendConfig.swift`
   - Backend URL wiring.

### Backend
1. `backend/server.js`
   - Freelance REST endpoints and file-backed persistence (`backend/data/freelance-milestones.json`).

## Build Checklist

### Completed in this pass
- [x] Add lifecycle statuses for MVP (`delivered`, `failed`) and friendly status labels.
- [x] Add milestone metadata needed for operations/history (`freelancerAddress`, `onchainMilestoneID`, `lastTransactionHash`, `statusUpdatedAt`).
- [x] Prevent premature status changes before tx broadcast; status now updates on successful broadcast.
- [x] Add tx-hash history rendering and copy action in Freelance tab milestone cards.
- [x] Add Delivered action as off-chain lifecycle step.
- [x] Add backend sync service in app (`fetch`, `upsert`, `patch status`).
- [x] Add backend freelance API endpoints and file persistence.
- [x] Bootstrap freelance milestones from backend on wallet load/sign-in.
- [x] Add role-gated UI actions (client-only fund/approve, freelancer-only deliver/claim).
- [x] Add explicit status-transition guards in backend PATCH route.
- [x] Enforce Athera L1 rail: ARX settlement token only + WAAX gas requirement checks in freelance flow.

### Remaining for MVP hardening
- [ ] Replace temporary local-hash milestone ID mapping with true on-chain milestone ID parsing from logs/events.
- [ ] Add milestone timeline UI (status history with timestamps).
- [ ] Add retry queue for offline sync failures.
- [ ] Add server-side auth/signature verification for wallet-scoped milestone updates.
- [ ] Add integration tests for create/fund/approve/claim against deployed escrow.

## Suggested Next Implement Steps
1. Parse and persist real on-chain `milestoneID` after create transaction confirmation.
2. Enforce actor role checks in UI and backend update routes.
3. Add explicit `released` state (if contract semantics differ from `approved`).
