# GEO-008.28 — simplified axle-load access pilot (private)
 
The previous 359 generic candidate packs are byte-identical to GEO-008.27. General coverage is 5,251 / 9,404 (Europe 3,086 / 6,326; North America 2,165 / 3,078), with 8,984 directed candidate corridors. Nothing is activated.

The offline pilot uses only plain numeric OSM maxaxleload tags, in metric tonnes, on motorway/trunk/primary/secondary ways. It admits a way only when the synthetic maximum loaded axle is at or below its value and all existing other access, direction, construction, node and turn gates pass. Other weight/dimension/hazmat/conditional/ambiguous limits remain held. No inferred axle weight from payload or gross weight. The test profiles are not approved vehicle classes or real-world legal clearance.

| Region | Targets | 8 t profile | 11.5 t profile |
|---|---:|---:|---:|
| Łódzkie | 16 | 12 | 8 |
| Wielkopolskie | 20 | 19 | 2 |
| Total | 36 | 31 | 10 |

The 8 t profile generated 56 standalone directed corridors; the 11.5 t profile generated 11. All 67 use at least one newly admitted numeric axle tag. Each corridor records its source way limits and minimum. The direct attachment retry found zero routes to existing covered city anchors. These results remain separate regional candidates, not general coverage. Unknown vehicle eligibility is false. Profile graph and pack status deliberately rejects generic connect and summarize ingestion.

All 50 local geography unit tests passed (40 existing and 10 new). Both raw source receipts and route replay evidence are in the private package. No Windows PostgreSQL/backend test, deployment, migration, infrastructure, production change or main merge. Source: Geofabrik extracts, © OpenStreetMap contributors, ODbL 1.0; snapshot 2026-12-31T21:24:20Z. 

Next: private profile-aware regional seam test, using exact shared OSM geometry to join these regional fragments and look for existing network attachments, without making generic routes vehicle-dependent or growing the database.
