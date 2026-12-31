BEGIN;
DO $$ BEGIN
 IF current_database()<>'tractopia_dev' OR (inet_server_addr() IS NOT NULL AND inet_server_addr() NOT IN ('127.0.0.1'::inet,'::1'::inet)) THEN RAISE EXCEPTION 'Local Tractopia database required'; END IF;
 IF NOT EXISTS(SELECT 1 FROM tractopia.schema_migrations WHERE version='0057_route_network_foundation') THEN RAISE EXCEPTION 'Install GEO-008.1 first'; END IF;
END $$;
-- API can read only currently usable owner-approved links and the labels needed for routing.
-- No grants on raw cities, source tables, route links or their existing views.
CREATE FUNCTION tractopia.reviewed_route_catalogue(p_world text)
RETURNS TABLE(world_id text,from_city_id bigint,to_city_id bigint,from_name text,to_name text,from_country text,to_country text,transport_mode text,road_class text,distance_m integer,duration_minutes integer,evidence_url text,source_record_ref text,source_name text,source_license text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,tractopia AS $$
SELECT l.world_id,l.from_city_id,l.to_city_id,a.name AS from_name,b.name AS to_name,
 ca.iso2 AS from_country,cb.iso2 AS to_country,l.transport_mode,l.road_class,
 l.distance_m,l.duration_minutes,l.evidence_url,l.source_record_ref,s.name AS source_name,s.license AS source_license
FROM tractopia.usable_route_links l
JOIN tractopia.route_eligible_cities a ON a.id=l.from_city_id AND a.world_id=l.world_id
JOIN tractopia.route_eligible_cities b ON b.id=l.to_city_id AND b.world_id=l.world_id
JOIN tractopia.countries ca ON ca.id=a.country_id
JOIN tractopia.countries cb ON cb.id=b.country_id
JOIN tractopia.geo_import_batches g ON g.id=l.source_batch_id
JOIN tractopia.geo_sources s ON s.id=g.source_id
WHERE l.world_id=p_world AND p_world IN ('eu','na') AND (l.transport_mode='road' OR l.duration_minutes IS NOT NULL)
LIMIT 50001;
$$;
REVOKE ALL ON FUNCTION tractopia.reviewed_route_catalogue(text) FROM PUBLIC,tractopia_local_api;
GRANT EXECUTE ON FUNCTION tractopia.reviewed_route_catalogue(text) TO tractopia_local_api;
INSERT INTO tractopia.schema_migrations(version) VALUES ('0058_reviewed_route_network');
COMMIT;
