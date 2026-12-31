# CAR-006.5 — Simplified trailer foundation (review candidate)

Local-only, no deployment, no additional hosted resources. This phase implements catalogue and ownership foundations, not a marketplace, purchase, maintenance or dispatch UI. The permanent development model remains Instant except for this approved task.

## Scope and assumptions

- 15 trailer categories, 150 EU + 150 NA configurations; regional currency follows the existing worlds table.
- 13 previously researched family/type references; 287 clearly labelled generic gameplay configurations. The original 758-candidate manifest was not found in the repository. This is a new balanced launch proposal, not 300 independently verified factory models.
- Capacity (m³, deck metres, nominal TEU slots, car count, cattle-equivalent animal count), payload in rounded tonnes, purchase price, durability, relative maintenance factor, quality and simple availability gate. Prices and values are game balancing, not historical or legal vehicle ratings. Availability year 2000 is a gameplay assumption, not a verified production year. Two MAX Trailer configurations are gated until 2012.
- Container fit: 20/40 feet and flexible chassis; 45-foot and special arrangements deferred. Cargo mass includes the container. Mixed 20/40 loads are not simulated.
- 25 shared category/subtype profiles with a static subcategory + transport-form allowlist. No per-model cargo matrix. 3,019 of 3,110 cargo items have at least one approved form/profile (97.1%). All 431 previously unmatched items were reviewed: 340 now match, 91 are explicitly deferred and fail closed. Properly packaged chemical and pharmaceutical goods use simplified enclosed/refrigerated gameplay profiles; no real-world classification, medical cold-chain assurance, chemical certification or permit logic is provided. Unmatched cargo must not generate ordinary-trailer jobs.
- Food, water, fuel, chemical, bitumen and waste tanker profiles are separate; frozen goods are excluded from dry bodies; capacity and positive values enforced by the helper. Cargo-specific cleaning, temperature, dimensions, hazardous compatibility, legal limits and real-world permits are not simulated.
- Owned trailers have condition and distance, with same-world foreign keys. No periodic updates, triggers, queues or component simulation. The future delivery settlement should update distance and wear once per completed job; future maintenance restores condition. The API role can read model/category data only; ownership writes must later use an authorized action. No grants to the existing cargo tables.
- No changes to cargo definitions or mappings. Company table gains just a composite unique constraint for world integrity.

## Files
- 0046 foundation, 0047 generated catalogue, 0048 shared compatibility helper, 0049 additive final cargo review.
- scripts/generate-trailer-catalogue.mjs and scripts/generate-trailer-install.mjs reproduce the static files. Run both with `--check` to validate.
- database/tests/0048_trailers_regression.sql and 0049_trailer_cargo_review.sql: rollback-only tests, including exact deferred cargo identity checks.
- database/install/car-0065-local.sql: single transaction installing all migrations and running regression before commit. Test fixture rows roll back; sequence gaps are possible. Preflight restricts to local `tractopia_dev`, checks existing cargo counts; not idempotent and intended for first install only. If 0046–0048 are already installed, use database/install/car-0065-review-upgrade-local.sql instead (atomic additive upgrade).

## Actual private rehearsal (PostgreSQL 17.12)
Replayed original 0001–0009, 0017–0045 database migrations (unrelated geography imports not required). Real PostgreSQL local-only process stopped after testing.
- Original exact CAR-005 generated regression before and after: PASS (3,110 products, 20 forms, 7,480 exact assignments).
- All four trailer migrations: PASS (fresh atomic installer and previous-version upgrade paths).
- Atomic installer and rollback tests: PASS (counts, tanker/silo separation, dry/frozen restrictions, missing/zero/oversize/overweight check, container length fit, future year gate, cross-world references, ownership condition, least privilege).
- 15 categories; 300 models; 1,891 shared rule rows (all 1,504 original rows preserved plus 387 additions); 3,019 covered cargo items, 91 reviewed-deferred. 0 persisted test trailer assets. No artificial timers.
- Actual Windows database has not been installed or queried as administrator. User approval remains required for merge/deploy. No production changes.

## Local first installation (Windows CMD)
Fetch the review branch without overwriting untracked files. Run the installer against local PostgreSQL only as administrator. Enter the local password when asked; never paste credentials into chat.

```cmd
cd /d "%USERPROFILE%\Desktop\Tractopia"
git fetch origin review/car-0065-simple-trailers
git switch -c review/car-0065-simple-trailers --track origin/review/car-0065-simple-trailers
psql -h 127.0.0.1 -p 5432 -U postgres -d tractopia_dev -W -X -v ON_ERROR_STOP=1 -f database/install/car-0065-local.sql
```

If psql is not on PATH, use the installed PostgreSQL bin path or existing administrator migration workflow. If a local review branch already exists, stop and inspect before switching. Expected output: PASS notice and EU 150 / NA 150. A failed install must roll back; do not retry an uncertain result without checking database state. No production use.

## Final cargo-review decisions
The audit file [car-0065-cargo-review.csv](car-0065-cargo-review.csv) enumerates all 431 previously unmatched items with their existing transport forms, matched gameplay profiles or explicit deferred reason.

| Outcome | Items |
|---|---:|
| Newly matched | 340 |
| Specialized gas/sublimating cargo | 36 |
| Crude oil/condensate tankers | 14 |
| Concrete mixers | 7 |
| Temperature-controlled asphalt | 1 |
| Hazardous waste | 16 |
| Wet/contained or controlled waste | 14 |
| Combustible powder containment | 2 |
| Live aquatic transport | 1 |
| Total reviewed | 431 |

No new persistent table, job, timer, service or trailer category was added. Future support should be explicit, not a generic fallback. CAR-006.5 research and implementation are complete for the proposed lightweight scope; acceptance in the actual Windows database remains pending.

## Remaining
Local user installation verification; eventual UI, ownership purchase/maintenance/dispatch integration and specialist trailer features for the 91 reviewed-deferred cargo items. Not a complete historically verified factory catalogue. No approval assumed for these later features.
