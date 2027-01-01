# GEO-008.50 — Exact road-node and cached access recovery

Private offline candidate-only continuation. No deployment, runtime database writes, or activation.

- 297 outstanding city records selected; 62 cached regional extracts reviewed and 1 held. 7 exact shape-node candidates, 3 bounded connector candidates and 152 regional tertiary-road candidates, subject to complete route verification. Short access chains retain the previous caps (6km, 8 ways, 12km full ways). Regional tertiary roads may serve as intercity corridors within 150km, with unchanged source directional/access/turn restrictions and 2.5km city junction radius. Only the exact used route evidence is retained, no residential/service networks. No raw downloads or invented links.
- Europe: 5,246/6,326 (+153); North America: 2,898/3,078 (+9). Total 8,144/9,404 (86.6%), 1,260 remaining.
- 218 new unique directed corridors; 13,595 total, 6,474 candidate rest/fuel records. 748 preceding packs byte-identical; cumulative packs included.
- 72 offline regression tests passed; all new positive packs independently replayed. Windows PostgreSQL acceptance not run. Candidate coverage does not guarantee connected whole-world network, truck access, or overnight availability.
- Positive split/overlay graphs and connector-selection evidence included; original graph archives referenced by exact Library identifier, member, and digest. OSM data © OpenStreetMap contributors, ODbL 1.0.
