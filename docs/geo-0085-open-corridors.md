# GEO-008.5 — First reusable-source corridor batch (local only)

## Scope and status

Seven published road corridor lengths in two source groups; 13 GeoNames city anchors. These are **candidates**, not actual approved route links. No new migration, database tables, infrastructure, background jobs, or automatic seeds. The existing GEO-008.4 importer and planner are reused. The prior 52 pilot links remain separate and unapproved.

| World | Candidate corridor | Source distance |
|---|---|---:|
| EU | Perth → Inverness, A9 | 177 km |
| EU | Inverness → Aberdeen, A96 | 159 km |
| NA | Macon → Savannah, I-16 | 165.71 mi |
| NA | Phoenix → Flagstaff, I-17 | 145.95 mi |
| NA | Tucson → Nogales, I-19 | 63.37 mi |
| NA | San Antonio → Corpus Christi, I-37 | 143.15 mi |
| NA | Dallas → Galveston, I-45 | 285.03 mi |

The mileage is published road corridor extent, not live routing or a delivery address measurement. US figures are the complete Interstate route length; Scottish figures are approximate scheme/study extents (including historic A96 alignment). City anchors approximate termini. The specified direction is a draft orientation; no reverse edge is inferred or approved. Neither the road category nor the general nature of these routes guarantees access by every truck or from each city anchor. Ferries and international links require separate licensed evidence and access/crossing review; none added by this phase.

## Source and reuse

- [Transport Scotland terms](https://www.transport.gov.scot/terms-conditions/) allow reuse of agency material under the Open Government Licence, excluding identified third-party material. The [A9 published distance](https://www.transport.gov.scot/publication/a9-dualling-programme-strategic-environmental-assessment-non-technical-summary/j280543-03/) and [A96 study text](https://www.transport.gov.scot/publication/aberdeen-to-inverness-transport-corridor-study-stag-pre-appraisal-final-report/j8773a-03/) provide the figures. Check report-specific rights/route changes before approval; attribution: Transport Scotland / Crown copyright, under OGL where applicable.
- [FHWA Interstate Route Log](https://www.fhwa.dot.gov/planning/national_highway_system/interstate_highway_system/routefinder/table01.cfm), Table 1, contains the US figures. FHWA [copyright guidance](https://www.fhwa.dot.gov/publications/research/general/15058/024.cfm) distinguishes government work from third-party content. Attribution: U.S. DOT Federal Highway Administration. The selected government-produced factual mileage is a public-domain candidate; owner must confirm source provenance.
- City anchors: [GeoNames CC BY](https://www.geonames.org/export/), individual stable record IDs in the pack. Attribution: GeoNames. Actual imported city identity is not yet verified.

The versioned pack is a small **normalized factual transcription**, not an original downloaded source snapshot. It retains original measurements, URLs, terms, attribution, scope, city identifiers and review date. Its SHA-256 is available from the audit. Retain the original source material alongside the normalized pack when registering the real batch. No third-party report tables, imagery, or restricted pilot data are copied.

## Simple local workflow

```cmd
node scripts/geo-open-corridors.mjs --audit
node scripts/geo-open-corridors.mjs --draft scotland > scotland-review.json
node scripts/geo-open-corridors.mjs --draft us-interstates > us-interstates-review.json
```

Audit requires local owner credentials (PGUSER, optional PGPASSWORD/PGPORT), dry drafts do not. Audit only reads existing city records; it reports city mismatches and candidates whose endpoints match, never approved links. Drafts deliberately have no batch ID or reviewer and false truck/city confirmations. To activate, follow the GEO-008.4 workflow: retain and register source snapshot, confirm reuse/attribution, approximate city-to-city corridor scope, direction, road class and general freight-truck access for every link; match real city records, fill in manifest fields with actual reviewer, then dry-run and explicitly apply. The existing validator also accepts explicit public-domain as a reuse basis. It is not a legal determination or an automated permission checker.

## Private acceptance

- Automated tests: 13/13 passed (10 pilot tests, previous reviewed-network integration, source data and approval gates, isolated candidate batch rehearsal).
- In the empty isolated PostgreSQL rehearsal, real audit showed 0/13 matching city anchors and 0 approved links. The actual Windows catalogue is not accessible here.
- Temporarily installed 13 fixture anchors and seven sourced distances with **synthetic review attestations for testing only**. All seven passed dry run, apply and idempotent retry; test role could read the scoped graph, not bypass owner approval.
- Verified EU two-leg path Perth → Inverness → Aberdeen (336 km), NA Macon → Savannah, absent reverse path, disconnected US corridors, and world isolation. Fixtures cleaned up; no permanent city/source/route data installed.
- Existing localhost API + headless Chromium regression passed using the unchanged offline frontend bundle: empty reviewed network, separate pilot, temporary mixed road/ferry, missing direction, NA switch, later city deactivation and no financial writes. No full Vite rebuild was necessary for this script/data-only change; the actual Windows installation remains untested.

## Proposed next task

GEO-008.6: Actual local catalogue acceptance and expansion of regional connecting corridors. First match these 13 anchors and review the source/endpoint/access gates; then add the small approved batch through the existing importer. Extend to continental Europe, Canada and additional US corridors in controlled source batches; connect existing clusters before seeking broad coverage. No new infrastructure or automatic routes.
