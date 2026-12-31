# GEO-008.7 — Sparse distance batch workflow

Private review only. No schema changes, deployment, scheduled jobs, or infrastructure. The existing directed-route planner and reviewed importer remain the only activation path.

## Source status

- FHWA Interstate Route Log [Table 1](https://www.fhwa.dot.gov/planning/national_highway_system/interstate_highway_system/routefinder/table01.cfm): four **published corridor lengths**, manually normalized into a sparse CSV. I-12 (86.65 mi), I-43 (187.80 mi), I-4 (131.89 mi), I-26 (328.04 mi). These are not verified city-centre distances or truck restrictions; candidate directions and GeoNames city anchors still require checking against the actual catalogue and corridor terminus scope. The SHA-256 is of our normalized CSV, not of the original web page. FHWA federal material reuse candidate and GeoNames attribution are recorded in the selection file; retain original evidence in source review.
- Alberta [Driving Distance Matrix](https://open.alberta.ca/dataset/6bac5dab-8c85-4c24-9216-9ae6b98956cc) ([licence](https://open.alberta.ca/licence)): catalogue metadata indicates 392/393 communities depending on listing. Original download blocked by verification; raw format, labels, size and unit were not independently verified. Seven city anchors and 12 directional selections are a **template only**, no sourced Canadian distances. Check the original file and adapt labels and units before using.
- Newfoundland and Labrador Community to Community Distances: open government dataset discovered, but download unavailable; reported 34.72 MB and road/ferry coverage. Not supported by this bounded importer without inspecting the actual format and distinguishing modes. Held.

## Local workflow

From the repository, use the local source file only:

```
node scripts/geo-distance-batch.mjs --inspect path/to/matrix.csv
node scripts/geo-distance-batch.mjs --draft database/route-import/geo-0087-us-matrix.csv database/route-import/geo-0087-us-selection.json
node scripts/geo-distance-batch.mjs --audit database/route-import/geo-0087-us-matrix.csv database/route-import/geo-0087-us-selection.json
```

Audit requires PGUSER/PGPASSWORD for the local route-table owner, not the API account. It is read-only and matches GeoNames IDs/coordinates, world, region and eligibility. Use the Alberta template only after obtaining the original CSV and confirming exact labels and unit. CSV is labelled, rectangular, comma-separated UTF-8. Limits: 10 MiB, 1000 origins/destinations and 500 explicit selected directions per batch. Blank, zero, duplicate, malformed and cross-world selections fail; no reverse directions or distances are inferred. Ferry routes remain out of scope. The tool does not write any table or create cities, and does not generate an all-pairs route graph. Drafts are deliberately unapproved.

Once evidence, truck access, anchor scope, road class and actual local city eligibility have been verified, an owner can register the source snapshot and its checksum using the existing source tables, enter its batch ID and explicit review fields, and use the existing reviewed import dry run. The optional checksum now has to match the registered source exactly. Do not apply a real batch until approved.

## Private acceptance

18/18 backend tests passed with local isolated PostgreSQL. Included a synthetic 393 × 393 matrix (154,449 cells, 12 selected links only), strict parsing, normalized source data, source checksum mismatch, eligibility audit, transaction dry run, isolated fixture apply/retry, and directed routing without inferred reverse. All inserted fixtures removed after testing. No real catalogue present in this test database, so actual catalogue acceptance remains pending; 8/8 new and 21/21 prior anchors missing from the empty rehearsal database. No real route activated.

Next: GEO-008.8 — actual local catalogue validation and one real source batch review, including the original Alberta CSV if obtainable. Avoid another sequence of manual route-by-route research.
