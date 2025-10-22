# PR Details

Summary
- Introduces two contracts for a minimal inventory OS: stock-ledger and replenishment-engine.
- Adds initialization docs and workspace configuration.

What changed
- New contract: stock-ledger (SKU/location registry, receive/move/consume, balances, optional batches)
- New contract: replenishment-engine (threshold policies, onhand snapshots, PO generation)
- Updated Clarinet.toml and scaffolding

Contracts
- stock-ledger
  - register-sku, register-location, deactivate-*, receive-stock, move-stock, consume-stock
  - get-balance, get-batch-balance, get-product, get-location
- replenishment-engine
  - set-policy, update-onhand, generate-po
  - get-policy, get-onhand-total, should-reorder?, get-po

Notes
- No traits or cross-contract calls
- Admin is set on first write-call to each contract and enforced thereafter

Checks
- clarinet check: pass (2 contracts)
- static warnings: benign unchecked-data warnings from user inputs

Testing suggestions
- Register SKUs/locations, receive and move inventory, validate balances
- Set policy, update onhand snapshots, assert should-reorder? flips below threshold
- Generate a PO and fetch it via get-po

Risks
- Admin bootstrap relies on first writer; deployers should immediately execute an admin action to lock ownership
