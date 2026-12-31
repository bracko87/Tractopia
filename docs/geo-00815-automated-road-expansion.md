# GEO-008.15 — automated sparse road expansion

Private offline continuation of GEO-008.14. The same 9,404-city catalogue is unchanged; all cities remain inactive and unverified. Only actual OpenStreetMap source paths qualify as road-anchor candidates. No artificial links or reverse paths are inferred.

## Bounded source selection

The existing source-plan ranking alternates Europe and North America. This run selects six previously unprepared extracts (Hungary, Massachusetts, Romania, Ohio, Greece and Kansas), targeting 528 outstanding cities. The new optional `batch_selection.py --max-source-mib` parameter is capped at 768 MiB; this batch uses 400 MiB per new file, 1,720 MiB total and at most six new extracts. Sources not selected remain held for future batches. The previous Southern California extract is reused without downloading it again and its held eastern section is divided into two bounded overlapping tiles. Existing road, access, turn and facility restrictions remain unchanged.

Earlier candidate files and evidence are retained byte-for-byte from the saved private GEO-008.14 ZIP. New candidate paths are replayed against their source graphs; alternative directions and unsupported seam proposals remain held. Source gaps and road-access review gaps are counted separately. Seam checks require identical shared road-node coordinates and actual directed paths spanning source-exclusive segments.

No runtime database schema or API changes, city/road activation, additional infrastructure or deployment. Raw PBF files and detailed city-ID candidate packs are not committed. Source audit and plan aggregates alone accompany the reusable script changes on the private review branch.

Source: © OpenStreetMap contributors, ODbL 1.0, https://www.openstreetmap.org/copyright. Extract catalogue: https://download.geofabrik.de/index-v1.json. Exact per-source URL, snapshot and SHA-256 are retained in review packs.

## Verification

33/33 offline tests passed, including the configurable per-source byte cap (same selected source set under the 400 MiB rule). 21/21 backend and isolated PostgreSQL tests passed against an empty private fixture database; the database was stopped afterward. The cumulative source-path audit and exact candidate-pack comparison are reported below.

## Actual private run result

- 6 of 6 selected new sources processed completely, with 8 regional graph packs; 10 seam checks produced 19 new retained directions. The reused Southern California tile results and holds are explicit in the batch manifest.
- 3,667 prior directions preserved, 910 new unique directions, 4,577 total. 1,063 new path replays passed; 3,766 prior replay records reused from 86 byte-identical packs. 153 duplicate alternatives held.
- 2,620 of 9,404 cities have at least one candidate (previously 2,128); EU 1,439, NA 1,181; 2,162 have both inbound and outbound candidates. 3,684 cities examined in source extents. 1,763 selected rest/fuel records, not approved for play.
- 6,784 cities lack candidate directions. 6,753 gaps map to 273 source groups; 31 need source-boundary review. Largest weak components: EU 312, NA 219; neither world is fully connected. No city/road activation.
