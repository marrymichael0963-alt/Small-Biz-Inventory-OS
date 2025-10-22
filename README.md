# Small-Biz-Inventory-OS

End-to-end POS with stock management and reorder automation for small businesses.

This repository contains a Clarinet workspace with two Clarity smart contracts that together form a minimal on-chain inventory operating system:

- stock-ledger: Tracks SKUs, batches, and per-location inventory quantities.
- replenishment-engine: Maintains simple reorder policies and generates purchase-order (PO) recommendations based on thresholds.

The design favors clarity and correctness over features, implementing only the core primitives required to:
- Register SKUs and locations
- Receive, move, and consume stock
- Query balances and history snapshots
- Define low-stock thresholds and default reorder quantities
- Generate PO recommendations when inventory dips below threshold

No cross-contract calls or traits are used; the contracts are independent and can be deployed separately.

## Project structure

- contracts/: Clarity contracts (.clar files)
- settings/: Clarinet chain configuration
- tests/: Test harness (empty by default)
- Clarinet.toml: Workspace configuration
- package.json: Dev tooling and scripts

## Workflows

1) Inventory lifecycle (stock-ledger)
- register-sku: Create a new SKU with metadata
- register-location: Create a new location (e.g., store or warehouse)
- receive-stock: Increase on-hand quantity (optionally referencing a batch-id)
- move-stock: Transfer quantity between locations
- consume-stock: Decrease on-hand quantity (sales, wastage, adjustment)
- get-balance: Read per-SKU per-location on-hand quantity

2) Replenishment (replenishment-engine)
- set-policy: Set threshold and default reorder quantity for an SKU
- should-reorder?: Read-only check if current on-hand is below threshold
- generate-po: Produce a purchase-order record with recommended quantity

## Security and integrity

- Each state transition uses guarded arithmetic to prevent negative balances
- Simple ownership checks are implemented via a single contract-level admin principal
- Event-like data is recorded in maps to enable auditability

## Development

Prerequisites:
- Clarinet (https://docs.hiro.so/clarinet)
- GitHub CLI (https://cli.github.com)

Common commands:
- clarinet check: Type-check contracts
- clarinet console: Local REPL

## License

MIT