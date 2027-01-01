# GEO-008.35 — Larger regional road expansion (private review)

Ten verified Geofabrik extracts targeted 411 pending city records: Lower Saxony, Provence-Alpes-Côte d'Azur, Slovakia, Scotland, Cornwall, Warmia-Masuria, Virginia, North Carolina, Colorado and Alberta. All ten source identities and 103 exact byte ranges passed independent completeness and SHA-256 checks; 3,323,985,209 raw bytes were processed. Source: © OpenStreetMap contributors, ODbL 1.0; snapshots, receipts, hashes and transfer evidence included. Regional route replays and targeted recovery overlapped source preparation with bounded concurrency.

- Europe: 3,464 / 6,326 (+150; 54.8%).
- North America: 2,620 / 3,078 (+154; 85.1%).
- Total: 6,084 / 9,404 (64.7%); 3,320 pending. 304 additional candidate-covered cities, up from 285 in GEO-008.34.
- 494 new general directional candidates (495 replays; one duplicate alternative held); 10,443 total.
- 14 new exact-junction seam directions across nine regional-pair reviews. Regional candidates do not prove continent-wide connectivity.
- 4,136 selected rest/fuel records. Truck access and overnight availability remain unconfirmed.
- 13 recently prepared regions retried; 70 targets, one additional candidate city in Mazowieckie. Targeted recovery across new graphs added 53 cities. Cornwall produced no safe regional or seam route and remains pending.
- All 469 previous general packs byte-identical; 497 cumulative packs. Prior published-scope evidence and separate truck-profile candidates unchanged.

56/56 offline tests passed; all new candidates independently replayed. No runtime database writes, activation, infrastructure, deployment, merge to main, or Windows PostgreSQL acceptance test. Raw extracts are temporary; compact graphs, source receipts and verification evidence are retained. The larger batch increases offline preparation only, not the runtime database schema or road density rules.

Next: prioritize remaining high-yield European sources and remaining North American gaps; use larger bounded regional batches, verified ranges and already cached graphs. Keep unresolved access and junction gaps pending instead of inventing connections.
