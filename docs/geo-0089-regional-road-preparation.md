# GEO-008.9 — regional OSM road and facility preparation

No migrations, runtime API changes, live external navigation calls, infrastructure or deployment. The existing Map and city-link route engine are unchanged. This branch adds an **offline candidate-only** data preparation and rehearsal tool, with regional real-source results. Do not treat generated road geometry, candidate city attachments or facilities as approved truck routes.

## Regional sources and scope
Four real regional Geofabrik OSM PBF snapshots were retrieved and processed in the private environment: Liechtenstein, Hamburg (Germany), Rhode Island (USA), Prince Edward Island (Canada). All PBF headers report 2026-12-30 21:21:26 UTC. SHA-256, source URLs, sizes, metrics and route rehearsals are recorded in `database/route-import/geo-0089-regional-source-report.json`. Raw extracts and derivative graphs remain separate from application Git data and PostgreSQL. Attribution: © OpenStreetMap contributors, ODbL 1.0, https://www.openstreetmap.org/copyright. When distributing the derived graph keep it separately attributed and under ODbL. Geofabrik latest files change; compare checksum and record a new dated snapshot before using another revision.

Regional coverage source plan:
- Europe: https://download.geofabrik.de/europe.html — countries and subregions as needed; western Russia requires precise approved Ural boundary and Turkey includes Asian territory.
- USA: https://download.geofabrik.de/north-america/us.html — contiguous states and Alaska, excluding Hawaii.
- Canada: https://download.geofabrik.de/north-america/canada.html — provinces and territories; island/remote ferries require separate verified links.
- Mexico: https://download.geofabrik.de/north-america/mexico/ — national extract must be clipped to the approved six border states before use (Baja California, Sonora, Chihuahua, Coahuila, Nuevo León, Tamaulipas). No Mexican extract was processed in this rehearsal.

Extracts may extend beyond administrative borders; regional labels and country allowlists are not exact boundary proofs. Do not activate road graph without authoritative coverage clipping, reviewed cross-region seams, and documented city access. The tool rejects out-of-scope North American regional labels. For large extracts, pre-partition by approved regions with a local OSM extraction utility (preserving nodes, ways and restriction relations); avoid loading continental or global files into the game database.

## Run locally (owner/offline tooling only)
From repository root, install the pinned local parsing dependency into an isolated Python environment if needed. No package is added to the application/runtime. Example:
```
python -m pip install -r scripts/geo/requirements.txt
node --env-file=.env.local scripts/geo-export-cities.mjs eu > eu-cities.json
python scripts/geo/prepare_osm.py --source liechtenstein.osm.pbf --source-url https://download.geofabrik.de/europe/liechtenstein-latest.osm.pbf --world eu --country LI --region Liechtenstein --catalogue eu-cities.json --out liechtenstein-candidates.json
python scripts/geo/rehearse_route.py liechtenstein-candidates.json Schaanwald Bendern --summary-only
```
Export reads verified game cities using existing restricted API role. The private catalogue exports were empty; the real Windows catalogue is not accessible here. Source OSM settlement names are review candidates, not game cities. Nearest actual retained road node within 2.5 km is an explicit proposal only; never generates a line or claims actual freight access. An optional JSON list of actual source connector way IDs can include secondary/local access roads after owner review. No auto-approval.

The major-road candidate graph retains motorway, trunk, primary roads and link ramps. Internal junctions use shared real OSM node IDs, not crossing coordinates; degree-two way segments collapse into directed edges with original source polyline and summed geometry distances. Parallel edges retained. Explicit direction and simple via-node turn restrictions are honored; conditional, ambiguous, dimensional restrictions and unsupported restriction relations are conservatively held. This is not a full HGV legal routing validator. Retained network component gaps reflect these holds and missing connector roads; no fabricated detours or reverse links. Longest source-based test route 93.829 km along road anchors; city access and legal vehicle suitability remain unverified. Facility candidates include fuel stations, rest/service areas and truck parking; fuel is not equivalent to truck parking. Facility proximity/proposed node and route offset do not certify access, parking, permitted direction, or overnight availability. No overnight stop approved.

## Results and next step
17,029 directed candidate edges, 12,420 regional junction records, 86,640 raw retained road vertex records and 599 candidate facility records across four regions (sums, not deduplicated across borders). 552 are fuel stations, 47 other potential truck/rest/service facilities, zero overnight confirmed. Candidate graph and route tests include successful forward journeys and explicit no-route results; those gaps remain unresolved. 8/8 offline tests and 21/21 existing backend including isolated PostgreSQL passed. Local read-only catalogue export passed for both worlds (empty private catalogue). Full worldwide data, actual city mapping, cross-border seam assembly, verified truck stop access and map integration of these candidate graphs are not complete.

Next proposed GEO-008.10: review sparse connectors and regional graph assembly, add a Mexico border-state pilot and real road-anchor catalogue mapping, verify directional facility access, then integrate only approved corridors with the existing Map. Keep the driver engine and fines deferred.
