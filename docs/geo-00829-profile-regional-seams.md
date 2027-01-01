# GEO-008.29 — private profile regional seams

The saved GEO-008.27 and GEO-008.28 packages and the original city export were restored at their recorded SHA-256 digests. All 359 generic candidate packs remain byte-identical. No general coverage changes: EU 3,086/6,326; NA 2,165/3,078; total 5,251/9,404 and 8,984 directed general candidates.

Two Polish regional pilot graphs were joined only at identical OSM junction IDs and coordinates, with identical source snapshots and matching axle evidence on overlapping ways. Candidate paths must traverse ways unique to each fragment, retain one-way and turn rules, and use exact already retained regional city anchors. Each route is separately replayed. Candidate profile packs cannot enter generic ingestion.

8 t maximum loaded axle profile: 165 shared junctions, four additional directed routes (Sieradz–Kalisz 49.661/49.990 km; Sieradz–Turek 54.967/54.682 km). All four have an 8 t minimum tagged axle limit. Existing 31 regional candidate cities now form one weak city component (previously 19 + 12); 28 can reach and return to the selected largest-component anchor at city-graph level. These are road-anchor candidates, not verified door-to-door access.

11.5 t profile: 102 shared junctions, zero new routes; none of the 16 cross-region pairs of retained city anchors are in the same weak road component. Ten regional candidate cities remain split into four groups.

No exact existing generic city anchor in either merged pilot graph. The 25 cached generic graphs were reviewed (22 Europe, 3 North America excluded from European joining); no eligible existing-network attachment. Missing neighbouring Polish sources are the next priority. No invented connectors. Candidate coverage remains separate.

56/56 offline geography tests passed, including six new seam tests. All four new directions independently replayed. No raw PBF re-read this phase (the saved GEO-008.28 evidence was reused). No Windows local PostgreSQL/backend test, runtime DB writes, activation, merge to main or deployment.

Next: GEO-008.30 — recover additional neighbouring Polish source extracts (e.g. towards existing Dolnośląskie/Śląskie or other already-covered cities, subject to source plan), search exact profile-compatible junctions and continue general network expansion separately.

Sources: © OpenStreetMap contributors, ODbL 1.0; Geofabrik 2026-12-31T21:24:20Z.
