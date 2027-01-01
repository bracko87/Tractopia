# GEO-008.18 — cached road expansion

Private continuation from GEO-008.17. The unchanged 9,404-city catalogue and all 147 prior packs are byte-for-byte verified against the retained review ZIP. No city or road activation, schema, API or runtime changes.

## Cache-first batch

Reuse the full 733,417,901-byte Texas PBF retained from GEO-008.17. Record SHA-256 and exact source size before processing. The two oversized sections from GEO-008.17 are replaced with four overlapping bounded envelopes covering the previous extent, using the existing road, reference, vehicle/access, turn, facility and route limits. Any section still over cap is held; no relaxation or invented road connections.

Add Bulgaria, Münster administrative district (Germany), and Arkansas using the existing automated source selector, limited to 500 MiB new downloads and at most 220 MiB per new source. Keep all existing raw map downloads and graph files. Bulgaria's HEAD returned a newer snapshot after selection, but the complete GET returned the earlier planned byte size; its PBF header identified the Geofabrik replication source and the 2026-12-30T21:21:26Z snapshot. Keep that earlier file separate; only use it if the full source scan and route replays pass. No partial data concatenation.

Same sparse source-anchored route rules, with at most four candidate neighbors, exact source geometry, and selected rest/fuel stops. Cross-region checks use only identical source OSM junction IDs and actual directed routes. Candidate city access and overnight stops remain unconfirmed. No runtime database writes.

Source: © OpenStreetMap contributors, ODbL 1.0, https://www.openstreetmap.org/copyright. Extract catalogue: https://download.geofabrik.de/index-v1.json. Exact source URLs, snapshots and SHA-256 in route packs and source batch audit. No raw PBFs or detailed candidate city IDs committed to GitHub.

## Private local tests

34/34 Python offline tests and 21/21 backend/isolated PostgreSQL tests passed. The private fixture had zero cities and links before testing, ran on loopback only, and was stopped afterward. User Windows installation was not accessed.

## Actual private run result

- Reused 733,417,901 cached Texas bytes and downloaded 424,369,934 new bytes. No raw cache files removed.
- 4 of 4 selected sources processed completely, with 7 regional graph packs; 11 seam checks produced 25 new retained directions. Tile results and held reasons are in the batch manifest.
- 6,604 prior directions preserved, 356 new unique directions, 6,960 total. 400 new path replays passed; 7,073 prior replay records reused from 147 byte-identical packs. 44 duplicate alternatives held.
- 3,928 of 9,404 cities have at least one candidate (previously 3,744); EU 2,207, NA 1,721; 3,243 have both inbound and outbound candidates. 5,404 cities examined in source extents. 2,762 selected rest/fuel records, not approved for play.
- 5,476 cities lack candidate directions. 5,445 gaps map to 273 source groups; 31 need source-boundary review. Largest weak components: EU 312, NA 353; neither world is fully connected. No city/road activation.
