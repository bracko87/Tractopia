-- Run before or after GEO-008.1 as the existing local database owner. All queries read-only; no repairs or activation.
BEGIN READ ONLY;
WITH eligible AS (SELECT c.id,co.world_id,c.country_id,c.region_id
 FROM tractopia.cities c JOIN tractopia.countries co ON co.id=c.country_id
 JOIN tractopia.regions r ON r.id=c.region_id AND r.country_id=c.country_id
 WHERE c.active AND c.verified_at IS NOT NULL AND r.coverage_status IN ('included','partial')
 AND co.world_id IN ('eu','na') AND btrim(c.name)<>'' AND (c.geonames_id IS NOT NULL OR nullif(btrim(c.wikidata_id),'') IS NOT NULL))
SELECT current_database() AS database, CURRENT_TIMESTAMP AS audit_time,
 (SELECT count(*) FROM tractopia.cities) AS imported_cities,
 (SELECT count(*) FROM eligible) AS route_eligible_cities,
 (SELECT count(*) FROM tractopia.geo_sources) AS sources,
 (SELECT count(*) FROM tractopia.geo_import_batches) AS source_batches,
 (SELECT count(*) FROM tractopia.geo_validation_issues WHERE resolved_at IS NULL) AS unresolved_import_issues,
 to_regclass('tractopia.economic_facilities') IS NOT NULL AS facility_schema_present,
 to_regclass('tractopia.system_logistics_centres') IS NOT NULL AS logistics_schema_present;
-- Zero cities or regions is a meaningful gap, not evidence of a finished import.
WITH eligible AS (SELECT c.id,co.world_id,c.country_id,c.region_id
 FROM tractopia.cities c JOIN tractopia.countries co ON co.id=c.country_id
 JOIN tractopia.regions r ON r.id=c.region_id AND r.country_id=c.country_id
 WHERE c.active AND c.verified_at IS NOT NULL AND r.coverage_status IN ('included','partial')
 AND co.world_id IN ('eu','na') AND btrim(c.name)<>'' AND (c.geonames_id IS NOT NULL OR nullif(btrim(c.wikidata_id),'') IS NOT NULL))
SELECT w.id AS world_id,w.name,
 (SELECT count(*) FROM tractopia.countries co WHERE co.world_id=w.id) AS countries,
 (SELECT count(*) FROM tractopia.regions r JOIN tractopia.countries co ON co.id=r.country_id WHERE co.world_id=w.id) AS regions,
 (SELECT count(*) FROM tractopia.cities c JOIN tractopia.countries co ON co.id=c.country_id WHERE co.world_id=w.id) AS cities,
 (SELECT count(*) FROM tractopia.cities c JOIN tractopia.countries co ON co.id=c.country_id WHERE co.world_id=w.id AND c.active) AS active_cities,
 (SELECT count(*) FROM eligible c WHERE c.world_id=w.id) AS route_eligible
FROM tractopia.worlds w ORDER BY w.id;
WITH region_counts AS (
 SELECT country_id,count(*) AS regions,count(*) FILTER (WHERE coverage_status IN ('included','partial')) AS admitted_regions,
 count(*) FILTER (WHERE coverage_status='pending_review') AS pending_regions,
 count(*) FILTER (WHERE coverage_status='excluded') AS excluded_regions FROM tractopia.regions GROUP BY country_id
), city_counts AS (
 SELECT country_id,count(*) AS cities,count(*) FILTER (WHERE active) AS active_cities,count(*) FILTER (WHERE verified_at IS NOT NULL) AS verified_cities FROM tractopia.cities GROUP BY country_id
), eligible_cities AS (SELECT c.id,co.world_id,c.country_id,c.region_id
 FROM tractopia.cities c JOIN tractopia.countries co ON co.id=c.country_id
 JOIN tractopia.regions r ON r.id=c.region_id AND r.country_id=c.country_id
 WHERE c.active AND c.verified_at IS NOT NULL AND r.coverage_status IN ('included','partial')
 AND co.world_id IN ('eu','na') AND btrim(c.name)<>'' AND (c.geonames_id IS NOT NULL OR nullif(btrim(c.wikidata_id),'') IS NOT NULL)), eligible AS (SELECT country_id,count(*) AS n FROM eligible_cities GROUP BY country_id)
SELECT co.world_id,co.iso2,co.name,co.coverage,coalesce(r.regions,0) AS regions,coalesce(r.admitted_regions,0) AS admitted_regions,
 coalesce(r.pending_regions,0) AS pending_regions,coalesce(r.excluded_regions,0) AS excluded_regions,
 coalesce(ci.cities,0) AS imported_cities,coalesce(ci.active_cities,0) AS active_cities,coalesce(ci.verified_cities,0) AS verified_cities,coalesce(e.n,0) AS route_eligible
FROM tractopia.countries co LEFT JOIN region_counts r ON r.country_id=co.id LEFT JOIN city_counts ci ON ci.country_id=co.id LEFT JOIN eligible e ON e.country_id=co.id ORDER BY co.world_id,co.iso2;
-- Quality indicators (overlap permitted); absence of optional metadata does not invalidate a city.
WITH tz AS (SELECT name FROM pg_timezone_names)
SELECT co.world_id,count(*) AS city_count,
 count(*) FILTER (WHERE btrim(c.name)='') AS blank_names,
 count(*) FILTER (WHERE c.geonames_id IS NULL AND nullif(btrim(c.wikidata_id),'') IS NULL) AS missing_external_id,
 count(*) FILTER (WHERE tz.name IS NULL) AS unknown_timezone,
 count(*) FILTER (WHERE c.population IS NULL) AS missing_population,
 count(*) FILTER (WHERE c.population IS NOT NULL AND c.population_year IS NULL) AS missing_population_year,
 count(*) FILTER (WHERE c.elevation_m IS NULL) AS missing_elevation,
 count(*) FILTER (WHERE d.city_id IS NULL) AS missing_description,
 count(*) FILTER (WHERE d.city_id IS NOT NULL AND d.verified_at IS NULL) AS unverified_description,
 count(*) FILTER (WHERE c.active AND r.coverage_status NOT IN ('included','partial')) AS active_outside_admitted_region,
 count(*) FILTER (WHERE NOT c.active OR c.verified_at IS NULL) AS not_activated_and_verified,
 count(*) FILTER (WHERE btrim(b.filename)='' OR btrim(s.name)='' OR btrim(s.license)='' OR s.url !~ '^https?://[^[:space:]]+$') AS incomplete_source_metadata
FROM tractopia.cities c JOIN tractopia.countries co ON co.id=c.country_id JOIN tractopia.regions r ON r.id=c.region_id AND r.country_id=c.country_id
JOIN tractopia.geo_import_batches b ON b.id=c.source_batch_id JOIN tractopia.geo_sources s ON s.id=b.source_id
LEFT JOIN tractopia.city_descriptions d ON d.city_id=c.id LEFT JOIN tz ON tz.name=c.timezone GROUP BY co.world_id ORDER BY co.world_id;
-- Identical coordinates can be valid (e.g. distinct localities); flag, do not delete.
SELECT co.world_id,co.iso2,c.latitude,c.longitude,count(*) AS colocated_records
FROM tractopia.cities c JOIN tractopia.countries co ON co.id=c.country_id GROUP BY co.world_id,co.iso2,c.latitude,c.longitude HAVING count(*)>1
ORDER BY colocated_records DESC,co.world_id,co.iso2,c.latitude,c.longitude LIMIT 50;
SELECT s.name,s.license,b.filename,b.sha256,b.retrieved_at,
 (SELECT count(*) FROM tractopia.cities c WHERE c.source_batch_id=b.id) AS city_count,
 (SELECT count(*) FROM tractopia.geo_validation_issues i WHERE i.batch_id=b.id AND i.resolved_at IS NULL) AS open_issues
FROM tractopia.geo_import_batches b JOIN tractopia.geo_sources s ON s.id=b.source_id ORDER BY s.name,b.retrieved_at,b.id;
ROLLBACK;
