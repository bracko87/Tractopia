# CAR-006.10 — Vehicle resale and fleet disposal

Approved 2026-12-31. Requires CAR-006.9. Local-only review, no deployment.

## Approved pricing

Fleet → Sell → review resale quote → confirm (or cancel). Both trucks and trailers can be sold to the game market, not to another player. Existing generic used market does not gain a separate stock item.

Resale price = floor(original paid price × 0.80 × min(1, current condition / original purchase condition)). Original paid price and purchase condition are derived from the existing purchase ledger and its grade (100/85/70/55%). Whole currency units rounded down to keep the 80% maximum exact. A new 100,000 vehicle is worth 80,000 at 100%, 64,000 at 80%, 48,000 at 60%, 32,000 at 40%, 16,000 at 20%. A used vehicle bought at 70% retains at most 80% of its paid price, including after servicing; at 35% it returns 40%. Zero condition (or rounded-to-zero value) permits disposal for zero credit, with explicit confirmation. No original purchase record means no resale quote, so no unprovenanced money can be created.

## Transaction and history

No new tables. One nullable sold_at field per asset table and one sale condition audit field in the existing financial ledger, with unique partial sale indexes. Sold assets are retained for FK/purchase/mileage/service history but removed from active fleet counts/list, maintenance quote/service and readiness. Ledger sale entries are nonnegative, the existing Finances view shows latest transactions. Nothing is physically deleted. Sale locks company account then asset, validates current condition and exact server price, writes sold marker and credit/ledger in one transaction. A company-scoped request UUID is idempotent and mismatched payloads rejected. Previous completed purchase/service retries remain historical and cannot restore a sold asset. Sale and service use the same lock order. Scoped API role receives function execution only. There are no scheduled jobs, marketplace inventory, or infrastructure. Dispatch is not implemented; all active assets currently idle. Future dispatch must enforce idle/assignment locks before sale or service. Fleet recovery uses per-world session storage for an uncertain response.

## Local installation

Follow preceding CAR-006.5–9 installation sequence and use only local tractopia_dev with the existing owner. From repository root on review branch:
```cmd
psql -h 127.0.0.1 -p 5432 -U postgres -d tractopia_dev -X -v ON_ERROR_STOP=1 -f database\install\car-00610-local.sql
psql -h 127.0.0.1 -p 5432 -U postgres -d tractopia_dev -X -v ON_ERROR_STOP=1 -f database\tests\0056_vehicle_resale.sql
```
Installer runs regression in a savepoint, rolls back fixture data, then commits the migration. Duplicate installer rejected. PostgreSQL identity sequences may advance during rolled-back tests. Restart the existing local frontend/backend. Fleet → Sell → quote/cancel/confirm; verify cash, vehicle disappearance and Finances. Actual UI sale is persistent in your own test game.

## Verification

808 grade/condition formula cases, price cap, stale quote, other owner/world, sold asset guards, zero-price disposal, prior purchase/service history and retries, no new tables. All previous cargo/vehicle/readiness regressions passed unchanged. Private HTTP checked invalid price/origin/world, concurrent identical and different request IDs, sale/service competition. Real Chromium against local DB/API verified sale quote, cancellation, confirmation, active fleet removal, financial credit, retained ledger, world switch and no unhandled browser exceptions. A lost sale response was simulated in Chromium after the server committed; page reload and same-UUID retry did not double-credit. Separate preceding-version upgrade rehearsal verified existing purchases, services, balances, asset data and original request retries remained unchanged, then sold both pre-existing assets successfully. Private test fixtures removed. Full Vite/TypeScript build and personal Windows acceptance remain pending (offline esbuild with existing React runtime in private environment).
