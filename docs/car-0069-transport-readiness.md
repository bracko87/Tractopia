# CAR-006.9 — Vehicle compatibility and transport readiness

Approved: 2026-12-31. Requires CAR-006.8. Local review only; no deployment.

## Scope and rules

Fleet → Transport readiness checks one proposed load with four configurations:
- Rigid truck body only (no trailer).
- Tractor + owned semi-trailer.
- Tractor + customer-provided semi-trailer model (provisional only).
- Drawbar-equipped rigid truck + owned drawbar trailer.

Search cargo by name or code (2–80 characters, at most 30 results), choose an actual transport form, select owned equipment or a regional customer trailer model, and enter mass in tonnes and size in the equipment's existing unit (m³, metres, TEU slots, vehicle count or animal count). Container chassis also require a 20/40 ft size. Slots, vehicles and animals use whole numbers. The server checks actual company ownership, world, coupling, model availability using the same UTC calendar year as the existing market, both equipment payload limits, size, cargo/form rules, low-loader tractor class and condition. Below 40% blocks; 40–<60% is permitted with a recommendation. One load uses either the truck body or trailer, not both. Existing cargo rules and model data remain unchanged.

Ready means a compatible snapshot, not an assignment/reservation. Customer trailer provision and physical condition are unknown and must be checked at dispatch; provisional is never a final dispatch approval. All vehicles are currently idle (dispatch is not yet implemented); actual assignment will require fresh checks and atomic asset reservation later.

Existing North American drawbar model na-drawbar-01 has no regional drawbar-equipped truck in the current catalogue. It is correctly blocked; no fictional towing capability or catalogue changes added.

## Technical design

Two read-only, scoped SECURITY DEFINER SQL functions; no new tables, grants to underlying sensitive tables, persisted pairings, jobs, charges or additional infrastructure. Existing shared compatibility functions and 006.6/7/8 catalogue/ownership/condition rules reused. API GET /readiness/cargo and /readiness/check return bounded search and status/reason. User-supplied values do not set model, ownership or conditions for owned equipment. Existing trailer catalogue market supplies model choices only (no assumed condition). The API role accesses only the new scoped functions. 91 deferred cargo items remain deferred for trailer compatibility.

## Local installation

On the review branch, after CAR-006.8 and on the existing local tractopia_dev only (use database owner, adjust psql path/owner):
```cmd
psql -h 127.0.0.1 -p 5432 -U postgres -d tractopia_dev -X -v ON_ERROR_STOP=1 -f database\install\car-0069-local.sql
psql -h 127.0.0.1 -p 5432 -U postgres -d tractopia_dev -X -v ON_ERROR_STOP=1 -f database\tests\0055_transport_readiness.sql
```
Installer runs regression in a savepoint and rolls back fixtures, then commits the two functions and migration marker. Duplicate installation rejected. Restart existing local frontend/backend. Tests create temporary transactional fixtures; no persisted companies, assets or finance rows. PostgreSQL identity sequences can advance during rolled-back tests.

## Private evidence

All 3,110 cargo items discoverable, 439 truck model branches checked, all 300 trailer models checked (299 compatible with appropriate regional equipment, one existing NA drawbar correctly blocked). Original 7,480 mappings, 20 forms and prior catalogue, acquisition and maintenance regressions passed. Restricted local HTTP API verified all four configurations, invalid details, wrong world, payload/unit/coupling and trailer condition. Actual Chromium using bundled frontend against isolated PostgreSQL/backend verified four configuration outcomes, overweight feedback, provisional customer message, world switch and no financial changes or unhandled browser exceptions. Private test fixtures removed. Full Vite/TypeScript build and personal Windows localhost installation remain unverified: the private environment uses existing offline esbuild and React runtime. No deployment/main merge or next task implementation.
