# GEO-008.16 — continued sparse road network

Private offline continuation of GEO-008.15. The same 9,404 city export remains unchanged; every city is inactive and unverified. Only actual OpenStreetMap road-anchor paths qualify as candidates, not artificial links or inferred reverse routes.

## Safe cache reclamation

The previous saved review ZIP was verified against all 104 prior candidate packs and the catalogue hash before removing any raw downloads. Fourteen generated `.osm.pbf` cache files from completed GEO-008.14 and GEO-008.15 sources were removed only after verifying their raw SHA-256 against the retained source graph and candidate evidence, matching the expected byte size and checking that no source-coverage-pending cities remained in those source groups. Sources with more than 44 remaining candidate gaps were retained for focused review. All parsed source graphs, prior candidate packs, user uploads, and repository files were retained. Raw source snapshots may not be recoverable from a later `latest` download. The separate cache audit records each removed cache file's hash, bytes and preserved evidence.

## Source batch

The existing selector ranks outstanding sources by pending-city count and download size, alternating worlds. This batch selects ten new extracts targeting 776 pending cities, with a 3,000 MiB total download budget and 600 MiB per-source cap. Northwest Italy uses two overlapping bounded source sections to protect the existing graph-size limits. Highway and major secondary-road source filtering and the existing road-access, turn, dimensional and facility constraints remain unchanged.

Cumulative review reuses the saved prior replay evidence only when every file, audit and export identity matches the retained review ZIP. All new directed paths are replayed against source graphs; alternative directions and unsupported seam proposals remain held. Inter-region paths require exact matching OSM road junctions and actual source-exclusive road segments.

No runtime database schema or API change, activation, infrastructure or deployment. Raw PBF files and detailed city-ID candidate packs are not committed; aggregate audit data only are stored on the review branch. Source: © OpenStreetMap contributors, ODbL 1.0, https://www.openstreetmap.org/copyright. Extract catalogue: https://download.geofabrik.de/index-v1.json. Exact source URLs, snapshots and SHA-256 are retained in review records.

## Private local verification

33/33 offline tests passed and 21/21 backend/isolated PostgreSQL tests passed against an empty private fixture database; the database was stopped afterward. Actual source-path results and cumulative coverage follow below after validation.

## Actual private run result

- Removed 14 verified raw download cache files, reclaiming 3,839,591,671 bytes while retaining source graphs and candidate packs.
- 10 of 10 selected new sources processed completely, with 11 regional graph packs; 11 seam checks produced 25 new retained directions. Source tile results and holds are explicit in the batch manifest.
- 4,577 prior directions preserved, 1,123 new unique directions, 5,700 total. 1,209 new path replays passed; 4,829 prior replay records reused from 104 byte-identical packs. 86 duplicate alternatives held.
- 3,253 of 9,404 cities have at least one candidate (previously 2,620); EU 1,844, NA 1,409; 2,686 have both inbound and outbound candidates. 4,551 cities examined in source extents. 2,128 selected rest/fuel records, not approved for play.
- 6,151 cities lack candidate directions. 6,120 gaps map to 273 source groups; 31 need source-boundary review. Largest weak components: EU 312, NA 353; neither world is fully connected. No city/road activation.
