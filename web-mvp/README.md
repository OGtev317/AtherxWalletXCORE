# Athera Wallet Web MVP

Interactive browser MVP copied from the AtheraVerse simulator flow.

## What it does

- Shows the wallet, apply, and Passport Card tabs.
- Uses the existing Passport backend at `http://127.0.0.1:8787`.
- Reads live Passport config and registry status.
- Reuses `atherapassport#1.png` as the first Passport ID card.
- Runs liveness challenge, proof hash, verification, and issuer authorization calls.

Browser transaction signing is intentionally left as the next build step.

## Run locally

```bash
cd /Users/tevdev/Desktop/AtherxWalletXCORE/web-mvp
npm install
npm run dev -- --port 5177
```

Open:

```text
http://127.0.0.1:5177/
```

The backend LaunchAgent should already be running. If not:

```bash
cd /Users/tevdev/Desktop/AtherxWalletXCORE/backend
npm start
```
