# GEO-008.12 — actual city catalogue and sparse road candidates

The full, read-only local export has 9,404 unique city records: 6,326 Europe and 3,078 North America. All are inactive and have no verification timestamp. Their source identities are present. This explains the empty previous active-city export. Do not mark cities verified or activate them as a side effect of routing.

## Offline preparation

`scripts/geo/actual_catalogue.py` normalizes the actual city IDs, checks world/country/region/source identity and coordinates, and preserves the imported activation state. It accepts prepared regional OSM graphs and binds candidate road junctions to real local city IDs. It uses the GEO-008.11 sparse selection and a separate replay of every retained route's directed segment IDs, lengths, turn restrictions, display endpoint/budget and rest-stop limits. Earlier published corridor extents matched by GeoNames ID remain held for scope review, not treated as measured city-to-city routes.

Example (offline, no database writes):

    python scripts/geo/actual_catalogue.py Tractopia-city-full.json --out actual-review --graph region-candidates.json --published database/route-import/geo-0085-open-corridors.json database/route-import/geo-0086-regional-corridors.json

The output includes per-region candidate packs, a world-level/region-level coverage audit, the gaps by game city ID, and held published source matches. Overlapping directional candidates are held for reconciliation rather than silently chosen. Only a coarse sparse display network is intended for future runtime use; the raw OSM street data and source preparation stay offline. Candidate distances are between sourced road anchors, not confirmed centre-to-centre distances. Road access, cross-region seams, ferry links, city activation and overnight permissions need separate review.

## Tests and limitations

23/23 offline tests plus 21/21 isolated PostgreSQL/backend tests passed. No database migration, runtime change, main merge, deployment, infrastructure or city activation. Source snapshots are attributed to © OpenStreetMap contributors (ODbL 1.0, https://www.openstreetmap.org/copyright). The actual export and detailed city-ID candidate packs stay in the private review artifact; the repository contains reusable tooling and aggregate audit only.

The regional sources are fragments, not a worldwide road graph. A city not connected within a processed fragment is not necessarily disconnected globally. Additional regional source batches and cross-region connector review are required. No fabricated road link or estimated city-pair mileage is inserted.

## Actual private run: 16 regional extracts

16 real Geofabrik extracts (4 earlier, 12 additional) were rebuilt using the actual city coordinates and IDs. 467 unique cities fall within retained major-road source extents; 307 have a proposed nearby junction. 185 directed source corridor candidates were independently replayed successfully; 147 catalogue cities have at least one candidate (40 EU, 107 NA), 95 have both inbound and outbound candidates, and 53 selected rest/fuel facility records remain unapproved. Ten earlier published extents match actual catalogue identities but remain held for scope. 9,257 cities lack any candidate corridor in these processed fragments. 0 confirmed/activated city links. A complete world graph is not established by this run.

See `database/route-import/geo-00812-actual-catalogue-audit.json` for aggregate coverage and regional sourcing priorities. The next batch should prioritize regional seam connections and regions with the most unexamined cities; do not make a dense city-pair table. The user need not repeat the export for the current snapshot.
