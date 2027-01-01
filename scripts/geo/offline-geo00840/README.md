# GEO-008.40 — Larger European regional road expansion

Private offline candidate-only continuation. No deployment, database writes, or activation.

- 7 selected regional source groups, 229 target cities, with Europe prioritized. 4/7 sources prepared; 129 targets held for incomplete source or preparation. 4 verified source identities; 36 verified byte ranges.
- Road-reference-only exact OSM node index; two primary regional workers plus a bounded checksum-recovery retry; 50-city recovery subgroups. Local connector review where possible: 25 residual targets, 1 linked and 1 directed access candidates. No fictional links or loosened truck restrictions.
- Europe: 4,567/6,326 (+80); North America: 2,834/3,078 (+0).
- Total: 7,401/9,404 (78.7%), +80 distinct candidate-covered cities, 2,003 pending. 106 new unique directional corridors; 12,614 total, 5,775 candidate rest/fuel records.
- 561 previous packs byte-identical; 572 cumulative packs included. Prior profile scope unchanged. Candidate coverage is not a guarantee of full-world connectedness, truck access, or overnight availability. Windows PostgreSQL acceptance not run.
- 59 offline regression tests passed. Prior completed raw files and redundant restored ZIP released only after matching saved package graph and receipt. New source raw downloads released only after exact source, graph, candidate pack, and local checkpoint verification.

Restore earlier generic graphs from packages specified in baseline-reference.json. This ZIP contains all cumulative route packs and newly prepared graphs/overlays only. All source data © OpenStreetMap contributors, ODbL 1.0.
