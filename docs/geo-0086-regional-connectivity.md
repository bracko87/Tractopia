# GEO-008.6 — Regional network expansion and connectivity (private)

## Scope

Retain the GEO-008.5 seven open-source candidates. Add five further road candidates with eight GeoNames anchors, sourced from Polish GDDKiA and US FHWA. Total: 12 draft directed links, 21 city anchors, four source groups. Eight additional route prospects remain explicitly held and cannot produce an import draft; one open Canadian distance matrix has been identified but its raw CSV could not be retrieved here.

| World | Draft corridor | Published distance |
|---|---|---:|
| EU | Gdańsk → Toruń (A1) | 152 km |
| EU | Toruń → Stryków (A1) | 144 km |
| EU | Stryków → Konin (A2) | 99 km |
| NA | Lubbock → Amarillo (I-27) | 128.44 mi |
| NA | Muskegon → Detroit (I-96) | 187.05 mi |

Poland source: [GDDKiA A1 concession length](https://www.gov.pl/web/gddkia/stanowisko-gddkia-w-sprawie-oplat-na-koncesyjnym-odcinku-autostrady-a2-1), [Toruń–Stryków project length](https://www.gov.pl/web/gddkia-bydgoszcz/20-lat-inwestycji-drogowych-z-dofinansowaniem-ue), [A2 toll section](https://www.gov.pl/web/gddkia/wakacyjne-podroze-po-bezplatnych-autostradach). [Gov.pl terms](https://www.gov.pl/web/gov/prawa-autorskie) distinguish official materials, CC BY-SA 4.0 text and third-party rights; preserve applicable attribution/share-alike and verify report-specific conditions. US source: [FHWA Interstate Route Log](https://www.fhwa.dot.gov/planning/national_highway_system/interstate_highway_system/routefinder/table01.cfm), table 1; reuse review as GEO-008.5. City identities: GeoNames CC BY. No original text or maps reproduced; source URLs, factual values and attribution retained. Values are approximate highway extents, not a city-centre routing measurement. The Polish chain is a candidate 395 km corridor approximation, not a verified city-to-city freight route; verify termini and gaps/overlaps. No reverse links inferred.

## Held evidence (not importable)

- Phoenix–Tucson, I-10, 110 mi from milepost difference: potentially joins existing Arizona clusters; commercial reuse and anchor review unresolved.
- Whitehorse–Haines Junction, 160 km; Haines–Haines Junction, 249 km; Skagway–Whitehorse, 179 km: Parks Canada published driving lengths; commercial redistribution permission and access review outstanding. Two cross the US–Canada border.
- St. Barbe–Blanc-Sablon ferry, 36 km / 105 min: government schedule includes tractor-trailer capacity, but commercial reuse and eligible port identity unresolved.
- Detroit–Windsor, 1.6 mi: historical Ambassador Bridge toll-to-inspection extent only, not a full city-to-city road distance.
- Copenhagen–Malmö, 16 km: bridge/tunnel extent only, not city-centre distance.
- Brodick–Troon ferry, 15 nautical miles / 70 min estimated: historic feasibility appraisal at 14.5 knots, not confirmed current sailing time; rights and freight requirements unresolved.

The held items have source URL, original units, limitations and a blocked status in the candidate pack; they are excluded from manifests, the live graph and the approved-link count. Do not equate bridge lengths to city-to-city distances. Do not use any existing private-pilot route as a fallback.

[Alberta Municipalities Driving Distance Table](https://open.canada.ca/data/en/dataset/6bac5dab-8c85-4c24-9216-9ae6b98956cc) covers 393 municipalities under the Open Government Licence – Alberta. The linked CSV and datastore endpoint were not retrievable via the available source tools. No matrix values have been invented. When available, select only a sparse set of hub-to-hub links instead of importing all 154,449 matrix cells. Review endpoint and commercial truck access as before.

## Local workflow

Existing owner workflow remains unchanged. New read-only cumulative audit:

```cmd
node scripts/geo-open-corridors.mjs --audit-all
node scripts/geo-open-corridors.mjs --draft poland-motorways > poland-review.json
node scripts/geo-open-corridors.mjs --draft us-regional-interstates > us-regional-review.json
```

The previous --audit and group names still work. Each source group identifies its own normalized pack hash. This is not a hash of the original source file; archive the original source when actually registering a reviewed batch. The cumulative audit reports candidate city matches, held evidence and discovered sources without approving any links. The actual Windows catalogue remains inaccessible. Do not add or activate routes until the source, catalogue, directional access, approximate corridor scope and freight compatibility have been reviewed.

## Private local acceptance

- Automated tests: 14/14 passed, including original pilot, previous importer integration, both packs' source facts and held-source gates, and a sequential combined PostgreSQL rehearsal.
- On the isolated empty catalogue, 21/21 anchors missing, zero matched endpoint links, zero approved.
- With temporary matching fixtures, 21/21 anchors and 12/12 candidate links passed source-batch dry run, apply and idempotent retry. Fixture-only attestations do not establish real source clearance.
- EU: Gdańsk → Toruń → Stryków → Konin, three legs, 395 km; reverse path absent; no invented Scotland-to-Poland connection. NA: I-27 and I-96 route distances verified by existing planner; existing US corridors still work. Held ferry and international lengths never imported.
- Fixtures removed. No migration, permanent rows, new tables, services, paid resources, jobs, or application UI changes.
- Existing localhost API + headless Chromium regression passed using unchanged frontend bundle: separate private pilot, empty game catalogue, synthetic mixed transport fixtures, world isolation, later city deactivation and no financial writes. No new frontend build because no frontend files changed.

## Next proposed task

GEO-008.7: Obtain the actual local city-catalogue audit and a reusable regional distance dataset (initial target the Alberta CSV). Match city anchors, select a sparse set of meaningful links from the source, then review and import one real approved local batch. Resolve the held connecting-corridor and ferry evidence only where full endpoint scope and permission can be established. This is preferred to continuing small manually transcribed packs indefinitely.
