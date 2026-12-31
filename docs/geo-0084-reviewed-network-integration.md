# GEO-008.4 — Reviewed geographical network integration

Status: implementation and isolated local PostgreSQL/Chromium acceptance passed. Actual Windows city catalogue and source clearance pending; no real routes promoted. No deployment, main merge, new infrastructure, new tables or scheduled jobs.

## Separation

Transport now defaults to **Reviewed database**. It lists only cities connected by currently usable reviewed links. Empty databases show an explicit no-links state. **Private pilot preview** is a distinct local inspection mode, never used as a fallback for actual routing. Existing GEO-008.3 pilot contains 26 anchors and 52 directed candidate links. Neither mode creates jobs or spends money.

Migration 0058 adds one bounded read-only SQL function. It uses the GEO-008.1 usable-link view, checks world, and returns only the fields needed for route calculations. Ferry links missing a reviewed crossing duration stay out of this read projection. The local API role cannot read/write raw route, city or source tables. It can execute only the scoped read function. Route calculations remain shortest distance, 70 km/h road game estimate, approved ferry crossing minutes, not live navigation or dispatch. A single world query only on request, up to 50,000 links (fail closed above that); revisit scaling when needed. No all-pairs materialization, automatic cache refresh or background jobs.

## Source and city review

The pilot is **not an approved production dataset**. The private audit returned 26 missing anchors because the actual imported Windows catalogue is not present in the isolated rehearsal. None of the 52 pilot links is approved for import. No permission is inferred from public availability. Source review (2026-12-31):

| Pilot distance source | Directed links | Review |
|---|---:|---|
| Travelmath | 30 | [Terms](https://www.travelmath.com/disclaimer/) restrict automated extraction; data licensing/permission or independent replacement required |
| NY State Thruway Authority | 8 | [Disclaimer](https://www.thruway.ny.gov/legal/disclaimer) restricts resale/profit use; permission or independent replacement required |
| Marine Atlantic | 2 | [Legal Notice](https://www.marineatlantic.ca/legal/legal-notice) limits document reuse; obtain permission or replace |
| Dundee City Council, Dover District Council, KMEP/P&O, Bratislava Tourist Board, Tourism Nova Scotia | 12 | Permission, source chain and commercial truck access not yet verified |
| Total | 52 | 0 promoted |

This is a conservative data governance decision, not a legal determination about individual facts. GeoNames allows commercial use with attribution under its [CC BY terms](https://www.geonames.org/export/), but city coordinates do not establish road links. Prefer independently calculated routes from appropriately licensed open data (e.g. [OpenStreetMap ODbL](https://www.openstreetmap.org/copyright)) with dataset-specific attribution/share-alike review and suitable truck access evidence. No bulk download, external API, source scraping, or infrastructure at this stage.

## Local owner workflow

Install only after preceding migrations, in the local development database (not production):
```cmd
psql -h 127.0.0.1 -p 5432 -U postgres -d tractopia_dev -X -v ON_ERROR_STOP=1 -f database\migrations\0058_reviewed_route_network.sql
```
Adapt PostgreSQL owner/port to your existing installation. No route seed or city changes occur.

The importer is a local owner command, not an API endpoint. With PostgreSQL owner connection variables set in your existing CMD (PGUSER, PGPASSWORD if needed, PGPORT), run the read-only pilot audit:
```cmd
node scripts/geo-route-import.mjs
```
The audit matches stable GeoNames IDs and expected region/world/country, checks active verified eligible records and a conservative 10 km coordinate drift screen. Even matched candidates are not approved automatically.

To import future properly reviewed source data, retain the original source snapshot and its SHA-256/retrieval metadata in the existing geo_sources/geo_import_batches tables using the owner workflow. Use database/route-import/manifest.template.json as a blank starting point. Record review in a separate reviewed JSON file, retain it with the original snapshot; do not commit secrets. Source batch must point to the source actually cited by each link (same host, separate import batch for another provider); where multiple sources underpin a leg (e.g. ferry distance and duration), record verified evidence in source_record_ref and preserve the reviewed composite source snapshot and permissions. If sources differ from the batch host, first prepare a reviewed, owned compilation with appropriate source permissions.

Manifest fields:

- version: 1; source_batch_id: existing positive numeric source snapshot ID.
- reviewed_by: reviewer name; reviewed_at: ISO UTC review date/time (not earlier than source retrieval or in the future).
- reuse_basis: open-license, public-domain (added GEO-008.5), written-permission, or own-data. reuse_evidence: documented permission/terms reference. Restricted provider URLs need written permission; other sources still require owner review. The script checks structure, not the truth or legal sufficiency of this evidence.
- cities: one record per endpoint, with geonames_id, world (eu/na), country (ISO2), region (existing source code e.g. GB.ENG), name, lat, lon.
- routes: world, from_geonames_id, to_geonames_id, mode (road/ferry), road_class (motorway/main-road/local-road; null for ferry), distance_m (positive integer), duration_minutes (positive integer for ferry; null or positive integer for road), source_record_ref, evidence_url, truck_access_confirmed:true, city_identity_confirmed:true. Never infer reverse links, class, evidence or missing truck access. 1–500 reviewed edges per batch. Do not mark an unreviewed route as confirmed.

Dry run (default; no writes):
```cmd
node scripts/geo-route-import.mjs --manifest path\to\reviewed-routes.json
```
Only after inspecting the dry run and approving the actual evidence:
```cmd
node scripts/geo-route-import.mjs --manifest path\to\reviewed-routes.json --apply
```
Apply revalidates in one transaction under short lock and statement timeouts; it inserts new links only. Identical replays are skipped, existing conflicts reject the entire batch. Invalid/missing city, source, permission, class, mode, distance, duration and duplicate records are blocked. Database owner remains responsible for actual review and retaining manifest; direct owner SQL can bypass the importer and must not be used to activate unreviewed links. No changes to cities, funds, cargo, fleets or company data. No automatic import on startup.

## Local acceptance

- Migration 0058 installed in isolated local PostgreSQL. GEO-008.1 regression remained passing. No new permanent data tables.
- 11/11 Node test groups passed including the prior 10 pilot groups and isolated DB integration (8 verification groups). Tested empty audit, matched fixture anchors, missing/mismatch/inactive/coordinate drift, source evidence/permission and truck access gates, duplicate directions, implausible distance, dry-run, atomic apply, idempotent retry, conflicting existing route, least-privilege read access, cross-world separation, return-path absence and subsequent deactivation/source edits.
- Offline esbuild bundle + live localhost API + headless Chromium passed: empty reviewed network, private pilot selection, reviewed synthetic batch mixed road/ferry, missing direction, NA world switch, city deactivation and no balance/route changes from planning.
- Test data deleted. Private database has no actual city/route data. No local Windows tests or full Vite/TypeScript build independently performed. Actual game source permission is still outstanding.

## Next proposed task

GEO-008.5: Import/review first small open-licensed commercial corridor batch using actual imported city identities; then expand in controlled batches for both worlds. No paid services, all-pairs database or long-running jobs.
