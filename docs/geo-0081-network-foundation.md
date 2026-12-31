# GEO-008.1 — Geographic audit and lightweight route-network foundation

Approved 2026-12-31. Local-only; no deployment. Prerequisites: existing geography migrations 0010–0012, and CAR-006.10 (0056). Existing city import, regional coverage, logistics centres and industrial facilities are not rewritten.

## Geography audit

Existing repository has 50 country definitions (47 Europe, 3 North America), regional and city tables, source/archive metadata, import scripts for Europe, North America, western Russia and reviewed exceptions, and facility/logistics schema. The scripts use the existing Windows `%USERPROFILE%\Tractopia-GeoArchive` snapshot. Neither that archive nor the user's actual Windows PostgreSQL is available to this private executor. The isolated test database has 50 country definitions, one Vatican City region seeded by 0012 and zero actual city imports, so its counts are **not** the user's current catalogue counts. No city list is fabricated or reimported.

Run the owner-only read-only audit against local `tractopia_dev` even before installing this migration. It reports country/world/region counts, candidate vs active/verified/route-eligible cities, excluded/pending regional counts, missing metadata, unknown timezones, colocated-record flags, open import issues, batch checksum and attribution metadata. It reports existence of facility and logistics schemas without assuming empty missing schemas are complete. No automated fixes or activation; country/region accuracy, source archive checksum revalidation and any Russian boundary review remain data-acceptance tasks on the actual local snapshot. Unreviewed and excluded locations cannot become route endpoints. Missing optional population/elevation/description data is reported separately, not silently synthesized.

## Minimal route model

One new table `tractopia.route_links`: world, from city, to city, transport mode (road/ferry), road class (motorway/main-road/local-road; no road class for ferry), positive distance in whole metres, optional sourced duration in whole minutes, source batch, source record reference, evidence URL and review timestamp. Directed road/ferry alternatives are supported by the composite primary key. Reverse direction is never assumed; international status is derived from existing country IDs, not copied. No city-pair table, generated distances, auto-connected islands, or persisted routes. We use city-level endpoints, not individual road geometry or terminals yet.

Eligibility: active, verified city in an included or partial reviewed region with nonblank name and external source identifier. A partial region requires individual city review; the existing verified/active flags are the gate, not a geographical boundary computation. A one-row validation trigger rejects invalid cross-world/self/missing evidence or invalid endpoints and distances. A coarse spherical lower-bound screen allows 5% plus 1 km tolerance for approximate city points; it never creates distances and does not prove a road or ferry exists. The owner must verify real connectivity, transport access, source license and route evidence before inserting production-quality links. The read-only usable-link view filters links after endpoint/source changes. Two indexes (primary outgoing key and incoming lookup). No API exposure yet, no scheduler or routing engine. No real links seeded.

## Local review

After fetching the review branch, run the pre-install audit with the existing PostgreSQL owner (adapt psql path or owner if necessary):

```cmd
psql -h 127.0.0.1 -p 5432 -U postgres -d tractopia_dev -X -v ON_ERROR_STOP=1 -f database\audits\0057_geography_audit.sql
```

Only after preceding required migrations are accepted, install and audit the new network foundation:
```cmd
psql -h 127.0.0.1 -p 5432 -U postgres -d tractopia_dev -X -v ON_ERROR_STOP=1 -f database\install\geo-0081-local.sql
psql -h 127.0.0.1 -p 5432 -U postgres -d tractopia_dev -X -v ON_ERROR_STOP=1 -f database\audits\0057_route_network_audit.sql
```
Installer runs transactional fixtures in a savepoint, rolls them back, then commits the schema. Enforced duplicate-install rejection. It does not update/activate any actual cities. PostgreSQL identity sequences may advance during rolled-back tests.

## Private verification

- Existing geography FK/coordinate tests and 50 country definitions passed. Source snapshot itself remains unavailable here.
- Valid direction, separate road/ferry, international distinction, reviewed partial region, unreviewed/excluded/missing-source-ID endpoints, other-world and self links, duplicate, malformed mode/class/distance/provenance/evidence, subsequent city deactivation or region/coordinate/source changes, and API restrictions passed.
- Original cargo catalogue (3,110 items, 7,480 mappings), truck/trailer, acquisition, maintenance, readiness and resale regressions passed unchanged.
- Both read-only audits tested on empty and nonempty fixtures: counts distinguish draft and eligible cities, missing metadata, unknown timezone, unconnected cities and valid links.
- Synthetic rollback-only sparse scale test: 10,000 cities and 19,998 directed links validated; approximately 3.8 seconds to insert and 0.5 seconds to validate on the private runner, not a production benchmark. No all-pairs materialization. All fixtures removed; no city, route or finance row retained.
- Browser testing is not applicable: no frontend or backend behavior changed.

Follow-up GEO-008.2 proposal (requires separate approval): audit actual Windows counts and source/licensing, choose small real route pilot in each world, use verified documented road/ferry evidence, then implement on-demand routing. No estimation from straight-line distance as actual road mileage, external service subscriptions, infrastructure, production release or main merge.
