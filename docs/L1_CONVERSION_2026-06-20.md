# Athera L1 Conversion Record

Date: 2026-06-20

## Conversion Inputs
- Subnet ID: `27JgMhPR1EMqVuoHPpbpiFg5JpsesJ8n3fyCJVchyXn7eorEUp`
- Chain ID (convert-l1 arg): `2q9e4r6Mu3U68nU1fYjgbR6JvwrRx36CohpAX5UQxse55x1Q5`
- Manager: `0xfacade0000000000000000000000000000000000`
- Validator Node ID: `NodeID-AUdX8BqU7tUE64wJKXWQdFYnj31dajwp7`
- Validator BLS Public Key: `0x8674151510059ffe90756d077e3cbf29f9620b0d66a742816fff604fb2ff661a53d061eb139dc60712e8a3839ffbce09`
- Validator BLS POP: `0x91ebbb1f6efcab3151498441a8c866a16971a3f4e15fb343d41001aec80c66c861d54e584fcc6d1ac575e7ba4f28cb5e0ba6cd09f9351029e21debd9561eb942f3fb988c40babb02565f8e325f69363fdf273770e69bd6c619951c5c71a935b8`
- Validator Balance: `0.199993` AVAX

## Conversion Result
- Status: `success`
- TX ID: `2QZsybmGM353URXYdHAvmuz1TDcuCWoHBvXR6E1yYsGR8fMwM4`

## Node Config Follow-up
Updated local node config:
- File: `~/.avalanchego/configs/node.json`
- `track-subnets` now includes both:
  - `2uoDdh9FZi4HFDKQMYAztVXSYEwYkknvo9EZJfnQbYrVw8k75n`
  - `27JgMhPR1EMqVuoHPpbpiFg5JpsesJ8n3fyCJVchyXn7eorEUp`

## Verification Snapshot
- `info.getNodeID`: OK
- `info.isBootstrapped` (P): currently re-syncing after restart (check again before production ops)

