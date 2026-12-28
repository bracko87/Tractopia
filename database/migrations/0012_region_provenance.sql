BEGIN;
ALTER TABLE tractopia.regions ADD COLUMN geonames_id bigint UNIQUE, ADD COLUMN source_batch_id bigint REFERENCES tractopia.geo_import_batches(id), ADD COLUMN coverage_status text NOT NULL DEFAULT 'pending_review' CHECK(coverage_status IN ('pending_review','included','excluded','partial')), ADD COLUMN source_kind text NOT NULL DEFAULT 'geonames' CHECK(source_kind IN ('geonames','game_hierarchy'));
INSERT INTO tractopia.regions(country_id,source_code,name,coverage_status,source_kind)
SELECT id,'VA.city-state','Vatican City','included','game_hierarchy' FROM tractopia.countries WHERE iso2='VA'
ON CONFLICT(country_id,source_code) DO NOTHING;
INSERT INTO tractopia.schema_migrations(version) VALUES ('0012_region_provenance');
COMMIT;
