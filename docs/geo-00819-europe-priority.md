# GEO-008.19 — European-priority sparse network expansion

Private continuation from GEO-008.18. Verified all 165 prior route packs, the catalogue SHA-256, and the audit against the saved review ZIP. No city/road activation, schema, API or runtime changes.

## Offline storage and source selection

Reclaim generated raw PBFs only from fully processed sources in the two preceding batches, with zero unexamined cities in the current source plan, at most 44 pending cities and exact retained SHA-256, source identity, graph and route-pack evidence. Keep every prepared graph and candidate pack. Texas, large high-gap extracts and partially covered sources are retained for further work. The exact original deleted raw snapshots may no longer be reproducible from the provider's `latest` URLs. The cache audit records every deletion, size, hash, and corresponding retained graph.

Use the existing automated source-ranking procedure with separate Europe and North America budgets. Select six European regions and two North American regions, targeting 266 pending cities. Maximum 1,600 MiB new downloads, at most 220 MiB per source, with a limited per-file allowance for snapshot size changes. Every newly retrieved file must have a successful complete GET, matching payload length, expected Geofabrik replication metadata and a recorded SHA-256. No partial data concatenation. Any failed source or over-cap graph is held.

The existing sparse major/secondary-road, source anchoring, access, turn, dimensional and facility limits are unchanged. Cross-region routes require exact shared OSM road junctions and directed source paths. Candidate city access and overnight stops remain unconfirmed. No runtime database writes.

Source: © OpenStreetMap contributors, ODbL 1.0, https://www.openstreetmap.org/copyright. Extract catalogue: https://download.geofabrik.de/index-v1.json. Exact source URLs, snapshots and SHA-256 in route packs and source batch audit. No raw PBFs or detailed candidate city IDs committed to GitHub.

## Private local tests

34/34 Python offline tests and 21/21 backend/isolated PostgreSQL tests passed. The private fixture had zero cities and links before testing, ran on loopback only, and was stopped afterward. User Windows installation was not accessed.

## Actual private run result

- Reclaimed 2,055,187,202 bytes from 9 generated raw PBFs; retained every prepared graph and candidate pack, including Texas raw data. Downloaded 1,388,140,795 new bytes.
- 8 of 8 selected sources processed completely, with 8 regional graph packs; 6 seam checks produced 16 new retained directions. Tile results and held reasons are in the batch manifest.
- 6,960 prior directions preserved, 230 new unique directions, 7,190 total. 234 new path replays passed; 7,473 prior replay records reused from 165 byte-identical packs. 4 duplicate alternatives held.
- 4,062 of 9,404 cities have at least one candidate (previously 3,928); EU 2,288, NA 1,774; 3,346 have both inbound and outbound candidates. 5,747 cities examined in source extents. 2,847 selected rest/fuel records, not approved for play.
- 5,342 cities lack candidate directions. 5,311 gaps map to 272 source groups; 31 need source-boundary review. Largest weak components: EU 312, NA 659; neither world is fully connected. No city/road activation.
