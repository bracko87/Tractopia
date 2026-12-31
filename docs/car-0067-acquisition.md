# CAR-006.7 — Truck and trailer acquisition (local review)

Approved 2026-12-31. Prerequisite: CAR-006.5 and CAR-006.6 (0046–0052). No deployment, online authentication, external services, paid resources or scheduled operations.

## Approved mechanics

- One company per player/world, with 250,000 units of its own world currency (EUR or USD). Existing companies receive funding exactly once when this new financial system is installed. Future companies receive funding and a capital ledger entry automatically in their creation transaction.
- Four dealership sections: new trucks, used trucks, new trailers, used trailers. All known available-from years are evaluated against real UTC time. Regional truck models classified used-only never appear in new offers. Trailer rows are gameplay configurations; they are not independently validated new factory stock.
- Fixed catalogue offers, unlimited at reference availability. No live dealer inventory, dynamic prices or restocking jobs. Price is rounded to a whole currency unit.
- New = 100% condition, 100% reference price, 0 km. Excellent = 85% condition, 75% price. Good = 70%, 55%. Fair = 55%, 35%.
- Proposed implementation detail: used truck mileages 150,000 / 400,000 / 700,000 km; trailer mileages 100,000 / 250,000 / 450,000 km, respectively. These are fixed gameplay starting values, not verified market averages.
- Cash only. One vehicle at a time, delivered instantly, with a unique fleet ID (TR- or TL- plus the existing identity). No loans, leasing, auctions, resale, components, wear engine or operating-cost calculation in this phase.
- Fleet status is initially available: dispatch is not connected. Existing manually created assets have no acquisition ledger price, so the UI shows an em dash rather than inventing a price. Finances shows the latest 100 ledger entries; the full history stays in the database.

## Implementation and safeguards

Two new tables (company accounts and immutable-by-API financial transactions), one company funding trigger, and scoped SQL functions. Existing truck and trailer asset tables reused. Transaction locks the company account row, checks region, availability, tier, server-calculated price and sufficient balance, inserts the owned vehicle, debits the account and records the ledger together. A company-scoped unique request UUID allows a safe retry without another charge; conflicting payloads for the same UUID are rejected. No direct account/ledger/asset table grants to the API role. Read and write functions resolve the local admin's company server-side, never accept a client company ID. This is intentionally local-admin only; online authentication/RLS is not implemented. Both game worlds maintain separate funds and fleets.

The Market, Fleet and Finances navigation sections use the local API. The header and home balance use the real account. Transport, profit, notifications and schematic network remain demo data. The purchase confirmation retains the request UUID in session storage while a result is uncertain, and lets the user retry safely (including page refresh in the same tab).

## Local installation

1. Check that CAR-006.5 and CAR-006.6 are installed and accepted locally. Use only a local development database and the existing owner. The 0053 installer is atomic and intended to run once; rerunning is rejected, with no second opening credit.
2. On the review branch, run the following in Windows CMD from the repository root (adjust psql path or PostgreSQL owner if necessary):

```cmd
psql -h 127.0.0.1 -p 5432 -U postgres -d tractopia_dev -X -v ON_ERROR_STOP=1 -f database\install\car-0067-local.sql
psql -h 127.0.0.1 -p 5432 -U postgres -d tractopia_dev -X -v ON_ERROR_STOP=1 -f database\tests\0053_vehicle_acquisition.sql
```

3. Restart the existing local backend/frontend with the established local credentials. Open /game, Market → buy one item → Fleet → Finances; verify the header balance. Repeat for the other world as desired. Those actual local UI purchases are persistent test-game purchases; the SQL regression itself rolls back its tests.

## Private acceptance

Isolated local PostgreSQL: atomic installer, existing company backfill, new company trigger, every available market tier/price/condition/mileage, new/used restrictions, cross-world blocking, correct balance and ledger, rollback, scoped ownership and privileges; prior exact cargo, trailer and truck tests re-ran unchanged. Running local HTTP backend as the restricted API role: company creation, market catalogue, invalid origin/price/world/used-only rejection, two simultaneous identical requests (one charge), two simultaneous distinct requests with funds for only one (one success), fleet and transaction visibility, other world unchanged. Test companies and vehicles removed. Source bundle transpiled using existing offline esbuild and existing React runtime; existing optional local images treated as external. Full project Vite/TypeScript build and real Windows browser acceptance remain pending because target dependencies and the user's Windows installation are unavailable in this isolated environment.

## Out of scope

No production release or main merge. No extra task implementation without approval.
