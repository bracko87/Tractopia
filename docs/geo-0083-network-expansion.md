# GEO-008.3 — Geographical network expansion

Approved scope: small, locally tested Europe/North America routing preview. No deployment, main merge, new infrastructure, database migration, or background task.

## What changed

| World | Pilot anchors | Directed links | Road | Ferry |
|---|---:|---:|---:|---:|
| Europe | 15 | 30 | 28 | 2 |
| North America | 11 | 22 | 20 | 2 |
| Total | 26 | 52 | 48 | 4 |

Compared with GEO-008.2: 18 additional anchors and 46 additional directed links. Two documented ferry corridors, each with a link in both directions. All 320 distinct ordered city pairs within their respective worlds have a path. No imaginary direct all-pairs links; paths are computed only when requested. A disconnected graph still returns explicit no-route.

Europe: Scotland, England, France, Belgium, Germany, Czechia, Slovakia, Austria, Hungary. North America: northeastern/central USA and eastern Canada. Mexico and other regions remain for later sourcing. Hamburg and Chicago included. There is no cross-world edge.

## Sources and estimates

Every link has its own source reference in backend/data/regional-route-pilot.json. Earlier Scotland distance estimates retain their original source. Selected new road corridors use published general driving distance estimates (only factual values; no route geometry or document copied); they are not current validated truck-specific routes. Reverse links are explicitly sourced: NY mainline mileposts apply to both directions; both ferry services document the paired directions; other return distances have separate source records. Distances can differ by direction and source. City anchors are approximate GeoNames data (CC BY, https://www.geonames.org/export/); North Sydney and Channel-Port aux Basques also use rounded official Canadian place-name coordinates (https://geonames.nrcan.gc.ca/search-place-names/unique?id=CBRFH and https://geonames.nrcan.gc.ca/search-place-names/unique?id=AADVG).

* Dover–Calais: [KMEP 2022 report](https://www.kmep.org.uk/app/uploads/2024/08/KMEP-Survey-of-Business-Views-Operation-Brock-2022.pdf#page=15) approx. 27 nautical miles (50.004 km); [P&O Freight](https://www.pofreight.com/route/dover-calais-freight) published 90-minute crossing, both directions.
* North Sydney–Channel-Port aux Basques: [Marine Atlantic](https://www.marineatlantic.ca/sailing-information/sailing-routes) 178 km and approx. 7 hours, both directions.
* Road estimate: one game-average speed of 70 km/h for both worlds, ceil to whole minutes per road leg. Ferry estimate: published typical sailing time. The shortest-distance route is selected, not necessarily the quickest route. No rest, traffic, borders, booking, terminal arrival, queueing, loading, driver rules or costs. Total time is an estimate of travel movement, not an arrival promise.
* International legs count only pairs whose endpoint countries differ; not the number of real customs checks or transit countries passed. No border/toll simulation.

Examples:

| Route | Approx. distance | Estimated movement |
|---|---:|---:|
| London → Dover → Calais → Paris | 462.0 km | 7 h 24 min |
| Hamburg → Prague → Bratislava | 969.0 km | 13 h 51 min |
| Chicago → Buffalo → Toronto → Montréal | 1565.0 km | 22 h 23 min |
| North Sydney → Channel-Port aux Basques | 178.0 km | 7 h |

Source licensing, truck access, specific commercial crossing restrictions and city coordinate matching require review before using these as live game network records. This preview adds no authoritative city or route rows.

## Local verification

* Node: `node --test backend/tests/route-pilot.test.mjs`: 10/10 test groups passed including all 320 ordered city pairs, both ferry modes/directions, international links, shortest distance selection, unsupported graph/no-route, distance and time totals, bad input, sparse 10,000-node graph.
* Bundled React with offline esbuild and exercised real local API and headless Chromium: EU mixed road/ferry, return and multi-leg routes, same-node blocked, NA international road and ferry, source display, world switch, no runtime exceptions.
* Local read-only owner audit: `database/audits/geo-0083-pilot-city-match.sql` returned 26 missing IDs in private rehearsal (no actual imported cities); no modification. No changes to either test company balance or route-link count through route planning. Temporary private company fixtures removed.
* Actual Windows catalogue, complete Vite/TypeScript build and installed Windows environment have not been independently checked here.

GEO-008.4 recommended: validate real imported city catalogue and source reuse, then design reviewed batch promotion into the existing GEO-008.1 route_links and usable_route_links. Keep routing sparse, local and on demand; no all-pairs tables or automatic jobs.
