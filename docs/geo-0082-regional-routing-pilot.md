# GEO-008.2 — Regional routing pilot

Approved scope: simple read-only preview in Transport, in Europe and North America. Calculate shortest documented directed path only when requested. No dispatch, financial changes, new database schema, background jobs, external routing service, ETA or vehicle restrictions.

## Evidence and coverage

Eight pilot city anchors (GeoNames IDs are stored beside the coordinates) and six directed road connections:

| World | Connection | Approximate km |
|---|---|---:|
| EU | Dundee → Aberdeen | 106.2 |
| EU | Dundee → Edinburgh | 101.4 |
| EU | Dundee → Perth | 37.0 |
| NA | Albany → Utica | 136.3 |
| NA | Utica → Syracuse | 74.2 |
| NA | Syracuse → Rochester | 134.4 |

* [Dundee City Council, About Dundee 2021, p. 5](https://www.dundeecity.gov.uk/sites/default/files/publications/about_dundee_2021pdf.pdf#page=6): reported road miles (66, 63, 23), historical rounded distances attributed to RAC Route Planner.
* [New York State Thruway Authority, Interchange/Exit Listing](https://www.thruway.ny.gov/travelers/interchange-exit-listing): difference between exits 24, 31, 35, 46, at 148.15, 232.85, 278.93, 362.44 miles. Albany–Rochester via Utica and Syracuse totals approximately 344.9 km.
* Conversion: 1 mile = 1609.344 m; round each leg to whole metres. The displayed precision does not establish exact distance. No reverse edge inferred, no straight-line fallback, no document or route geometry copied. Distances are not a current truck-specific routing service; the NA mileages refer to interchanges, not doors or city centres. City coordinates are pilot anchors, not interchange coordinates.
* Preview stays separate from the authoritative geography tables. Run database/audits/geo-0082-pilot-city-match.sql as the local database owner to find matching candidates. Check coordinate and regional identity, current route evidence, data reuse terms and truck suitability before any live network import. No real city or route rows written by this feature.

## Local verification

* Node: `node --test backend/tests/route-pilot.test.mjs`: 6/6 test groups passed; positive weights, alternative paths, invalid input, no implied reverse/cross-world links, sparse 10,000-node graph.
* Private PostgreSQL: eight unmatched candidate IDs (the local rehearsal has no imported cities); audit is read-only.
* Local HTTP + headless Chromium, offline esbuild bundle: EU route, NA multi-leg route, reverse no-route, identical endpoints disabled, world isolation, no browser exceptions, unchanged EU account and route-link count. Temporary private company fixtures removed.
* Full Windows installation and actual imported-city matching remain unverified. No deployment, no production database, no changes to main.
