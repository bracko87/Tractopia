# GEO-008.11 — connect catalogue cities using sparse freight corridors

This phase implements offline city-to-corridor selection on top of GEO-008.10. No new database tables, runtime changes, paid services, deployments, driver mechanics or dense street data. Actual activation still requires real catalogue and source/access review, not merely a nearby point.

## What it does
- Inputs an actual verified city catalogue export (both worlds or one world) and one prepared regional OSM candidate graph.
- Holds cities outside regional source extent for another batch, finds proposed nearby **existing road junction** anchors, flags missing/shared anchors rather than inventing access or zero-distance roads. For closer candidates, regenerate the regional source graph with the actual catalogue; arbitrary nearest-point connections remain unverified.
- Uses source road topology to choose nearby city pairs without a dense all-pairs list. A small spanning forest selects only necessary candidate links, with one bounded extra pass to address one-way gaps. Every direction is tested independently using the source turn-aware path graph; the undirected neighbor search is only for selecting candidates, never a truck route. At most four proposed neighbor pairs per city before union of selections, 500 cities per region. Retains the sourced road distance, simplified map geometry and a few selected stop candidates. No fake reverse roads, no automatic ferry or city-centre connector.
- Reports every regional city missing inbound/outbound/round-trip access, unresolved anchors, and connected components. No implied global connectivity or approved stops. Runtime uses one reviewed directed city-to-city corridor per chosen pair; no source street network in PostgreSQL.
- Current selection uses source fragments separately; real inter-region/cross-border seams and sparse connecting corridors must be verified before an entire game world is connected. A city with an isolated fragment or no real access remains a gap, not a fictional road.

## Actual catalogue handoff (read-only)
The private rehearsal PostgreSQL city catalogue is empty. The user's Windows catalogue is not accessible. Do not equate OSM place names with game catalogue city IDs. The new SQL file database/audits/geo-00811-city-export.sql returns both worlds in one JSON object. It reads only eligible active verified city IDs/coordinates, country, region and source IDs from existing geography tables; does not read accounts or passwords and does not modify any table. It also works before route/map migrations are installed. Run locally as the PostgreSQL owner (or a role allowed to read geography) and provide the JSON file. No need to install a new branch or migration merely to export.

If psql is installed and on PATH, from the review checkout:

    psql -X -q -A -t -U postgres -d tractopia_dev -v ON_ERROR_STOP=1 -f database/audits/geo-00811-city-export.sql > "%USERPROFILE%\Desktop\Tractopia-city-catalogue.json"

Use actual local owner role instead of postgres if different. The command prompts locally for password if configured; never share credentials. Alternatively execute the SQL in pgAdmin and save the single JSON cell.

Then run, offline:

    python scripts/geo/connect_catalogue.py liechtenstein-candidates.json Tractopia-city-catalogue.json --out liechtenstein-city-corridors.json

The raw/candidate maps are attributed to © OpenStreetMap contributors (ODbL 1.0, https://www.openstreetmap.org/copyright). GeoNames and source city identity remain from existing game catalogue. This tool is a candidate selector, not a legal HGV navigation engine or direct DB importer.

## Private results
Four previously dated real OSM source snapshots; test labels are source place samples (not verified game cities or logistics centres). Europe: 31 sampled places, 16 with candidate access in both directions, 22 directed proposed corridors. North America: 51 sampled places, 50 in source extent, 37 with at least one candidate corridor, 30 with both directions and 58 directed proposed corridors. Altogether 82 samples, 53 with at least one proposed connection, 46 with both directions, 80 corridor rows and 6 potential stop entries. Hamburg major-road fragment has zero connected selected sample pairs, therefore explicitly held, not artificially connected. The complete world network, actual city mapping, route endpoint access, regional seam routes and overnight facilities remain pending. Zero actual game-city connections activated.

17/17 offline tests passed, including one-way, shared anchor, cross-world separation, combined export, existing geometry/stop limits. 21/21 existing backend tests passed with isolated PostgreSQL. Read-only export verified separately with synthetic private city fixtures, including later deactivation. Actual private DB empty after tests.
