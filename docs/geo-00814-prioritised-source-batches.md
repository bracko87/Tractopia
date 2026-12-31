# GEO-008.14 — prioritised sparse regional road sources

Private offline continuation of GEO-008.13. It uses the same unchanged local export of 9,404 source-identified cities (6,326 EU; 3,078 NA), all currently inactive and unverified. Only actual source road segments are used; a polygon match, city proximity, or a straight line is never a route.

## Bounded automated source plan

- `source_plan.py` groups outstanding city IDs by official Geofabrik source polygon and separates unexamined coverage from anchor/directed-road review. Previously prepared extracts still need focused review. Source matches do not establish road accessibility.
- `batch_selection.py` ranks sources using pending cities and downloaded size; it alternates EU/NA and respects a byte and source-count budget. Sources over 768 MiB or with invalid scope are held. The selected 12 extracts target 1,805 pending cities within a 4,050 MiB offline download budget. Any split uses the same downloaded source, overlapping bounded tiles and unchanged road/facility caps.
- `prepare_osm.py` uses a native way-tag prefilter to reduce offline processing. Nodes and relation checks remain intact. Parsed Malta source parity was checked against the previous parser. The larger source limit only applies with explicit bounds, and does not change runtime road limits or relax access, turn, dimensional, geometry, or facility restrictions.
- `seam_plan.py` proposes at most two same-world source overlaps per new graph based on shared OSM junction IDs. Existing seam validation requires coordinate agreement and a directed route using exclusive segments from both sources. A shared node count is not road evidence.
- `expand_catalogue.py --baseline-package` reuses the saved prior replay evidence only if the entire pack set, audit, export identity and aggregate totals match exactly. Prior candidate files are retained byte-for-byte; new paths are replayed against their source graphs. Duplicate directions are held, not added again.

## Scope

No schema or runtime API changes, additional infrastructure, deployment, city or road activation, or changes to the user's PostgreSQL database. The private output is not an import-ready playable network. Exact candidate geometry, city IDs and outstanding gap IDs are in the private review ZIP only. The repository receives reusable offline code and aggregate reports.

Source: © OpenStreetMap contributors, ODbL 1.0, https://www.openstreetmap.org/copyright. Extract catalogue: https://download.geofabrik.de/index-v1.json. Source identity, snapshot and SHA-256 are stored with candidates.

## Private local verification

33/33 offline tests passed; 21/21 existing backend and isolated PostgreSQL tests passed. The isolated test database was stopped. Prior candidate packs remain byte-identical to their saved review ZIP. The actual run totals are recorded below after source-path validation.

## Actual private run result

- 11 of 12 selected sources processed completely, with 14 regional graph packs; 7 seam checks produced 8 new retained directions. Holds and tile details are explicit in the batch manifest.
- 1,262 prior directions preserved, 2,405 new unique directions, 3,667 total. 2,472 new path replays passed; 1,294 prior replay records reused from 65 byte-identical packs. 67 duplicate alternatives held.
- 2,128 of 9,404 cities have at least one candidate (previously 758); EU 1,218, NA 910; 1,742 have both inbound and outbound candidates. 3,098 cities examined in source extents. 1,397 selected rest/fuel records, not approved for play.
- 7,276 cities lack candidate directions. 7,245 gaps map to 273 source groups; 31 need source-boundary review. Largest weak components: EU 312, NA 154; neither world is fully connected. No city/road activation.
