# CAR-006.8 — Vehicle operating costs and maintenance (local review)

Approved 2026-12-31. Prerequisite CAR-006.7 (0053). Scope: static fuel estimates, deterministic wear calculation and instant cash-funded servicing. No deployment, no additional infrastructure or scheduled operations.

## Approved fuel and condition mechanics

| Truck class | Empty L/100 km | Fully loaded L/100 km |
|---|---:|---:|
| Light rigid | 12 | 18 |
| Medium rigid | 18 | 24 |
| Heavy rigid | 25 | 32 |
| Standard tractor | 29 | 35 |
| Long-distance tractor | 26 | 32 |
| Heavy-duty tractor | 38 | 50 |

Linear interpolation: empty + (full - empty) × load percentage / 100. Fuel litres = distance × rate / 100. Fixed prices: 1.60 EUR/L in Europe, 1.05 USD/L in North America. Fuel inputs accept 0–100,000 km and 0–100% cargo load; displayed litres and currency estimate rounded to two decimal places. Estimates are gameplay values, not real quotations. Tractor rates represent a simplified class/combination, not exact engine or unladen trailer model.

Base wear: 0.40 truck or 0.20 trailer percentage points per 1,000 km, adjusted by 100 / existing model durability. The helper calculates the condition after a supplied distance, rounded to the existing two-decimal precision and floored at zero. This is a calculation only, not a trip posting endpoint. Actual mileage, fuel debits and condition deterioration will be integrated transactionally with trusted dispatch completion in a later task. No player-submitted trip settlement, offline/time-based wear, or background jobs.

Condition thresholds: >=60% available; 40–<60% maintenance recommended; <40% maintenance required (not eligible for future assignment). Fleet shows the status and numerical condition. Dispatch is not connected, so there is no real assignment engine to enforce the threshold yet. The future dispatch implementation must enforce the eligibility threshold and lock/check that a vehicle is idle before allowing service; in this local phase all owned vehicles are idle.

## Maintenance implementation decisions

- Service restores an owned vehicle to 100% immediately, leaves mileage unchanged, and charges the company's currency.
- Truck price = current catalogue reference price × model maintenance factor × missing percentage points × 0.0015. Trailer uses its catalogue purchase reference price × factor × missing points × 0.001. Round to the nearest whole currency unit, minimum one for nonzero wear; no service at 100%.
- These exact coefficients were selected for simple gameplay in the approved framework; example 120,000 reference price, factor 1, 85% condition: truck service costs 2,700 units. Existing purchase price is never replaced with the service price.
- The server quotes from actual asset condition and exact model. Confirmation carries the quoted condition/price and a unique request UUID; company-account row lock, owned-asset row lock, stale quote rejection, positive funds, condition restoration and ledger write are atomic. Retry of the same request is idempotent and a conflicting request is rejected. New ledger kinds truck-maintenance/trailer-maintenance use the existing financial transaction table, with a service-condition-before audit field. Existing purchase links remain unique using partial indexes; multiple service entries are permitted per asset.
- API role receives only scoped estimate/quote/service function execution, no direct new account, fleet or ledger table access. No new tables.
- Fleet provides fuel calculator and a quoted maintenance action, with explicit confirmation and safe same-tab recovery after an uncertain response. Finances and balance refresh after service.

## Local installation and acceptance

Use only local tractopia_dev with the existing PostgreSQL owner. First complete and accept CAR-006.5/6/7. Switch to the review branch, run once (from repository root, adjust psql path/owner if needed):

```cmd
psql -h 127.0.0.1 -p 5432 -U postgres -d tractopia_dev -X -v ON_ERROR_STOP=1 -f database\install\car-0068-local.sql
psql -h 127.0.0.1 -p 5432 -U postgres -d tractopia_dev -X -v ON_ERROR_STOP=1 -f database\tests\0054_vehicle_operating_costs.sql
```

Restart the existing local frontend/backend. Fleet → fuel estimator → calculate 500 km, long-distance tractor, 100% load in Europe (160 L, €256). Buy a used vehicle if no fleet yet exists, Fleet → Service → verify quote → confirm → check condition, unchanged mileage, company balance and Finances. Switching world does not share balance/vehicles. Actual UI purchases/services persist in your local game; SQL tests roll back.

Private isolated PostgreSQL: exact final atomic installer and repeat-install rejection; prior cargo, trailer, truck and acquisition regressions passed unchanged. All 739 model wear profiles, all six classes and both currencies, condition thresholds, quotes, successful/failed services, duplicate requests, multiple services per owned vehicle, purchase price/mileage preservation, owner/world separation and restricted grants passed. HTTP private backend: estimates without mutations; wrong origin/region/price/condition rejected; concurrent identical requests charge once; concurrent distinct requests on one vehicle charge once; two vehicles competing for insufficient funds cannot overspend; ledger and world isolation. Upgrade with pre-existing purchased truck and trailer preserved all account, asset and ledger row content; previous purchase retries still work and the old truck can be serviced without changing its purchase price or mileage. Test assets cleaned up. Offline esbuild source bundle passed with existing local images external; full Vite/TypeScript build and real Windows browser acceptance remain outstanding (target dependencies/browser unavailable here).

## Exclusions

No automatic trip postings, fuel stock, random breakdowns, parts, workshop buildings, tolls, drivers' salaries or scheduled work. No main merge or deployment. No next-task implementation without approval.
