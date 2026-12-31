# GEO-008.13 — cumulative sparse regional network expansion

Offline-only continuation of GEO-008.12. The local export contains 9,404 source-identified cities (6,326 EU, 3,078 NA), all inactive and unverified. It remains unchanged.

- The original 185 replayed directed road-anchor candidates are preserved. Additional major secondary through-roads may be considered during offline source preparation; residential/service streets remain excluded unless individually selected. Existing truck access, barrier, turn, dimensional/conditional and geometry checks remain conservative. The candidate output remains sparse, with limited display geometry and rest/fuel entries.
- Cross-region checks use common OSM road junction IDs with matching coordinates. Composite routes are only proposed if their directed path actually uses source-exclusive segments from both extracts. A shared geometric position without a common node is insufficient. Coordinate conflicts, unavailable sources, no cross-fragment path and unsupported access stay held. No artificial city connector, reverse route or ferry is inferred.
- Existing candidate direction takes precedence over an alternative in another fragment. Alternatives are held for later review rather than counted as added or silently replacing earlier geometry. Route replay verifies sourced segment sequence, length, restrictive turns, display budget and rest-area caps. The same catalogue IDs are preserved and gaps remain explicit.
- A bounded, candidate-only source preparation of northern Mexico can use a larger source file offline (maximum 768 MiB), with a limited geographic envelope around the six approved border-state city regions. This envelope is not an authoritative administrative boundary; all exact route scope and city-access verification remains pending. Outside-envelope ways are not retained, and no new cities are added to the catalogue.
- Raw local source files, exact city IDs and detailed candidate packs stay in private workspace/artifacts. The repository receives reusable scripts and aggregate audit only. No schema migration, API change, additional infrastructure, deployment, city activation or production data write.

## Offline command

    python scripts/geo/expand_catalogue.py Tractopia-city-full.json --out expansion-review --baseline previous-candidate-packs --baseline-graphs previous-regional-graphs --graphs expanded-regional-graphs --seams seam-pairs.json

Optional `--prebuilt` uses previously prepared regional packs, matching source identity and rechecking stored route paths. Prior source packs remain immutable. The report gives coverage of all catalogue cities, counts of retained candidates and remaining gaps.

Source data: © OpenStreetMap contributors, ODbL 1.0, https://www.openstreetmap.org/copyright. Geofabrik extracts carry per-file source URL, snapshot and SHA-256 metadata. Source fragments do not make up a complete continental graph.

## Verification

29/29 offline tests passed, including secondary roads, bounded source selection, preserved restrictions, exact shared-node seams, coordinate conflict hold, world isolation and cumulative deduplication. The 21/21 existing backend/PostgreSQL tests passed privately. All actual retained candidate paths are replayed separately against the source graph. The isolated test database is stopped afterward.

## Plan for outstanding sources

`scripts/geo/source_plan.py` assigns remaining city IDs to the smallest matching extract polygon in the official Geofabrik index (https://download.geofabrik.de/index-v1.json), using the existing approved world/city catalogue. It excludes continent-level fallback sources and holds ambiguous or unmatched geometry, including dateline-wrapping polygon parts. This is a sourcing plan only, not evidence that a city has a traversable road. The aggregate plan lists pending-city counts and whether an extract was already processed; detailed IDs remain in private output. Previously prepared extracts with gaps need a focused connector/access review rather than indiscriminate re-download.

## Private run result

32 expanded source graphs processed successfully (19 additional extracts, 13 existing extracts reprocessed with major secondary roads); 19 seam checks, 6 producing 23 new directed candidates. The original 185 directions were preserved; 1,077 unique directions were added, yielding 1,262 total. 1,294 source-path replays passed including 32 alternative directions held; 517 rest/fuel facility records remain unapproved. 758 cities have at least one candidate (450 EU, 308 NA), 625 have both inbound and outbound candidates, and 1,344 unique cities were examined in road-source extents. Mexico: 81 of 85 cities have at least one candidate and 151 directed candidates, with source geometry within the explicit northern envelope. There are 8,646 cities still without a candidate. The 23 cross-source seam routes are regional/state seams; international seam checks remain held. No city or route was activated.

The source-index plan maps 8,615 of the remaining 8,646 cities to 274 extract batches, and 31 cities require source-boundary review. It is not a network of estimated or fabricated roads. The complete worldwide playable network is not done. See the two aggregate JSON audits; the full candidate packs and city-ID gap/source plan are in the private review ZIP.
