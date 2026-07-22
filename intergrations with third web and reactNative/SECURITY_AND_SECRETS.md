# Security and Secrets

## Public Client ID

This is safe in client code:

```text
c8d62e4ec55216d4169ad674fdfc7847
```

It is used by:

- Swift native config
- React Native thirdweb module
- `.env.example`

## Secret Key

Never put this in client code:

```text
THIRDWEB_SECRET_KEY
```

Keep the secret key only in:

- private local `.env` files
- deployment scripts
- backend services
- thirdweb admin workflows

## Existing Local Secret Location

The project notes reference:

```text
/Users/tevdev/Documents/Codex/.env.thirdweb
```

Do not copy its contents into this folder or into source code.

## Production Checklist

- Replace prototype Supabase policies before production.
- Use a sale contract or backend service for automatic ARX delivery.
- Use escrow or dispute logic for marketplace work payments.
- Avoid storing production private keys in app storage.
- Use test wallets for early transaction testing.
- Confirm Athera RPC is stable before live user transactions.
