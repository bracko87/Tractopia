# GEO-008.17 — further sparse road network

Private offline continuation of GEO-008.16. Same unchanged 9,404-city export; cities and roads remain inactive and unverified. Only actual OpenStreetMap road-anchor paths qualify as candidates, not artificial links or presumed reverse paths.

## Offline cache and source batch

All 126 prior candidate packs and the catalogue hash were verified against the retained Library ZIP. Temporary raw PBF downloads from completed prior sources were only removed after their exact SHA-256, byte size and source identity matched retained graphs and candidate-pack evidence. Older extract URLs were matched by a unique official extract filename, with unexamined city or high-gap sources held; Mexico's partial extract was retained. Graphs, prior candidate packs, user uploads and repository files were not removed. Original raw snapshots may not be recoverable later from `latest` URLs. The cache audit records the reclaimed bytes and preserved graph identities.

The existing selector alternates worlds within a 3,300 MiB offline budget and 768 MiB per-source cap. It selected nine new extracts targeting 747 pending cities. Dense Northern California, Texas, and Belgium extracts were divided into two bounded sections each using target-city median coordinates with overlapping envelopes. Existing road/access, turn, dimensional and facility constraints remain unchanged. Incomplete downloads are held; any resumed download must preserve the stable source validators and exact expected total byte size.

## Offline indexing improvement

`seam_plan.py` now reads only the top-level status, world and junctions prefix from locally produced graph JSON for seam selection. It uses JSON decoding, not text matching of nested keys. The actual seam construction and source-path replay still loads full graphs and requires exact coordinates, directed paths and source-exclusive segments. A real Southern Italy source produced exactly the same 96,427 junction IDs in the prefix and full parse (0.18 s versus 4.09 s in the local check). This is an offline indexing speed improvement, not a game runtime change.

No new runtime infrastructure, database schema or API changes, activation or deployment. Raw PBF files and detailed candidate city IDs are not committed; reusable offline code and aggregate audits only. Source: © OpenStreetMap contributors, ODbL 1.0, https://www.openstreetmap.org/copyright. Extract catalogue: https://download.geofabrik.de/index-v1.json. Exact source URLs, snapshots and SHA-256 remain with candidates.

## Private local verification

34/34 offline tests passed and 21/21 backend/isolated PostgreSQL tests passed against an empty private fixture database; the database was stopped afterward. The cumulative source-path results and exact prior pack comparison are recorded below.

## Actual private run result

- Removed 35 verified raw download cache files, reclaiming 5,365,343,296 bytes while retaining source graphs and candidate packs.
- 8 of 9 selected new sources processed completely, with 10 regional graph packs; 11 seam checks produced 30 new retained directions. Source tile results and holds are explicit in the batch manifest.
- 5,700 prior directions preserved, 904 new unique directions, 6,604 total. 1,035 new path replays passed; 6,038 prior replay records reused from 126 byte-identical packs. 131 duplicate alternatives held.
- 3,744 of 9,404 cities have at least one candidate (previously 3,253); EU 2,169, NA 1,575; 3,087 have both inbound and outbound candidates. 5,155 cities examined in source extents. 2,560 selected rest/fuel records, not approved for play.
- 5,660 cities lack candidate directions. 5,629 gaps map to 273 source groups; 31 need source-boundary review. Largest weak components: EU 312, NA 353; neither world is fully connected. No city/road activation.
