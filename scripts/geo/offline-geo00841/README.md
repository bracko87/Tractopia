# GEO-008.41 — Sweden and Austria bounded regional preparation

Private offline candidate-only continuation. No deployment, database writes, or activation.

- 128 outstanding cities across Sweden and Austria selected; 3/3 overlapping tile graphs passed. 2 complete raw source identities and 59 verified byte ranges; original Swedish source reused with its published checksum. Held tiles are not included in the road expansion.
- 15 alternate-junction reviews, including prior verified regional graphs, replayed 42 directions without changing source restrictions. New graph processing is serial with two native parser threads and bounded queue settings; exact OSM node references, real direction/access rules and 50-city targeted subgroups. No synthetic road links. Raw source bytes retained until all tile evidence and the cumulative saved checkpoint have passed.
- Europe: 4,645/6,326 (+78); North America: 2,834/3,078 (+0).
- Total: 7,479/9,404 (79.5%), +78 distinct candidate-covered cities, 1,925 remaining. 88 new unique directional corridors; 12,702 total, 5,819 candidate rest/fuel records.
- 572 previous packs byte-identical; 587 cumulative packs included. Candidate coverage does not guarantee full-world connectivity, truck access, or overnight availability. Windows PostgreSQL acceptance not run.
- 65 offline regression tests passed. Restore earlier generic graph packages specified in baseline-reference.json. This ZIP includes newly prepared graphs/overlays and all cumulative route packs. All source data © OpenStreetMap contributors, ODbL 1.0.
