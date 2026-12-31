# CAR-006.6 — Regional truck catalogue (local review)

Approved 2026-12-31. Builds on CAR-006.5; no deployment, scheduled work, cloud infrastructure, purchases, fleet UI or component system. Local-only installation and acceptance.

## Scope and market policy

96 named manufacturer/model family entries: Europe 45 (35 current, 10 used-only); North America 51 (43 current, 8 used-only). The 439 purchasable catalogue **configurations** are game body/payload ratings, not 439 independently verified factory models, trim codes or actual dealership offers. The model family data, current product links and historical evidence are in [car-0066-truck-families.json](../database/reference/car-0066-truck-families.json). Only normal commercial trucks are included; no vans or pickups. Chassis cabs in the light range are fitted commercial rigid trucks with a net cargo payload of at least 3 tonnes. The exact upfit, axle arrangement, engine and homologation are intentionally not simulated.

- Current: manufacturer lists family in its current regional range; eligible for new or used in the corresponding game world. This is public model-range evidence, not live factory production or dealer inventory verification.
- Used-only: previous/replaced regional model family or generation (e.g. LF, CF, Axor, 4-series, Midlum, Premium, Magnum, Kerax, Stralis, Trakker; T660, 379, 389, pre-Plus M2 106/112, DuraStar, ProStar, WorkStar). Not a claim that the name is discontinued everywhere globally. These can never be offered new under the current market snapshot. Examples of direct predecessor evidence: [DAF XB/LF](https://www.verkehrsrundschau.de/nachrichten/nfz-fuhrpark/neuer-daf-xb-beerbt-lf-3436621), [Iveco S-Way/Stralis](https://www.iveco.com/spain/Descubre-IVECO/Sala-prensa/Nota-de-prensa/2022/Las-siete-novedades-que-marcan-la-diferencia-del-nuevo-vehiculo-IVECO-S-WAY-), [Peterbilt 389](https://www.peterbilt.com/trucks/commemorative/389), [Kenworth T660](https://www.kenworth.com/media/p2hnrueq/t660-farewell-1.pdf), [Freightliner Plus](https://northamerica.daimlertruck.com/news-stories/2022/freightliner-upgrades-industry-favorite-models-in-new-plus-series), [Renault range transition](https://transport-online.de/galerien/renault-trucks-praesentation-der-neuen-baureihen-1890.html).
- No factory end years guessed. available_from_year is a conservative family-level evidence gate, capped at 2000 for older families; for current ranges with no earlier dated evidence it is 2026. A dated replacement, current brochure or historical evidence may be later than the actual launch. The active worlds use real time; no retrospective new/used production calendar is implemented. No announced-only unconfirmed generation added.
- Regional availability is whole-world, not country-specific stock or regulations. For actual future new-model releases or discontinuations, update the static source manifest and migration through a subsequent review; no periodic scraping or background jobs.

## Game catalogue

| Class | Nominal cargo payload | EU | NA |
|---|---:|---:|---:|
| Light rigid | 3–4 t | 28 | 25 |
| Medium rigid | 5–8 t | 33 | 39 |
| Heavy rigid | 9–15 t | 98 | 83 |
| Standard tractor | 20–28 t | 19 | 15 |
| Long-distance tractor | 20–30 t | 38 | 30 |
| Heavy-duty tractor | 30–80 t | 18 | 13 |
| Total | | 234 | 205 |

Actual seeded capacities are rounded in those bands, up to 60 t specialist combination cargo. Tractor cargo ratings describe the trailer load, not truck-alone payload. Reference price is a gameplay price in world currency (EUR/USD), not market quote or used vehicle price. Used pricing/condition derivation belongs to acquisition later. Durability, maintenance factor and initial condition are simple values; no part wear engine. Rigids have built-in cargo bodies with net payload and simplified load-envelope volume in m³. Selected European heavy rigid dry bodies may pull a drawbar trailer instead of using their own body for a job; never combine both loads in the same check. Standard tractors cannot use specialized low-loaders. Connection and eligibility are model-level only, not a dispatch or asset availability system. Actual permits, road ratings and combined weight are intentionally deferred.

## Cargo compatibility

356 shared body/subcategory/form rules, 1,552 distinct cargo items eligible in at least one rigid body at suitable mass/volume. Dry 1,098, refrigerated 282, industrial flatbed 216, construction tipper 24, dry recycling 30 (overlap). No rigid vehicle transport, livestock, oversized, loose liquid/gas, hazardous waste or bulk powder. Small trucks carry ordinary distribution cargo only; construction and recycling profiles limited to heavy rigids. Heavy industrial machinery remains on specialized trailers. Not every refrigerated or dry commodity is enabled: medical transport, special loads and unsupported requirements remain deferred. Compatibility is category and form based, not per-item dimensions: actual individual package dimensions, stacking, hazardous classification and temperature ranges are not simulated.

Four new tables (families, configurations, shared rules, assets), two read-only internal helpers, two additional lookup indexes. No item-by-truck materialized mappings. API role catalogue read only; no new API routes, privileges to cargo or company assets, or new jobs. The owner may run the regression; no actual purchases performed.

## Local installation

Run only on an existing local tractopia_dev that has passed CAR-006.5 (0046–0049). This installer must be run exactly once; it is transactional and fails/rolls back on duplicate or unexpected baseline. Use the existing PostgreSQL owner (not tractopia_local_api).

```cmd
psql -h 127.0.0.1 -p 5432 -U postgres -d tractopia_dev -X -v ON_ERROR_STOP=1 -f database\install\car-0066-local.sql
psql -h 127.0.0.1 -p 5432 -U postgres -d tractopia_dev -X -v ON_ERROR_STOP=1 -f database\tests\0052_truck_regression.sql
```

If psql is not on PATH use the installed PostgreSQL executable path. No access/grants change required.

## Private verification

Isolated local PostgreSQL rehearsal: CAR-005 exact 3,110 cargo definitions, 20 forms, 7,480 mappings before and after; 300 existing trailers and 1,891 trailer compatibility rules untouched; both trailer regression scripts re-run; all 439 truck market gates exercised; every rigid configuration tested at capacity, overweight, oversize and pre-era; positive/negative cargo/body and trailer-coupling tests; test ownership rolled back; no owned vehicles created. Local Windows acceptance remains pending. No changes to main, deployment or infrastructure.

## Next step

Review locally and approve before proceeding to fleet purchase/used market, pricing and interface work. No implementation of the next task automatically.
