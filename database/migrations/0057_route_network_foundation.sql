BEGIN;
DO $$ BEGIN
 IF current_database()<>'tractopia_dev' OR (inet_server_addr() IS NOT NULL AND inet_server_addr() NOT IN ('127.0.0.1'::inet,'::1'::inet)) THEN RAISE EXCEPTION 'Local Tractopia database required'; END IF;
 IF NOT EXISTS(SELECT 1 FROM tractopia.schema_migrations WHERE version='0056_vehicle_resale') OR NOT EXISTS(SELECT 1 FROM tractopia.schema_migrations WHERE version='0012_region_provenance') THEN RAISE EXCEPTION 'Complete CAR-006.10 and geographical foundation 0010–0012 first'; END IF;
END $$;
-- Original geography is authoritative. Candidate/unreviewed cities must not enter the graph.
CREATE VIEW tractopia.route_eligible_cities AS
SELECT c.id,co.world_id,c.country_id,c.region_id,c.name,c.latitude,c.longitude
FROM tractopia.cities c JOIN tractopia.countries co ON co.id=c.country_id
JOIN tractopia.regions r ON r.id=c.region_id AND r.country_id=c.country_id
WHERE c.active AND c.verified_at IS NOT NULL AND r.coverage_status IN ('included','partial')
 AND co.world_id IN ('eu','na') AND btrim(c.name)<>'' AND (c.geonames_id IS NOT NULL OR nullif(btrim(c.wikidata_id),'') IS NOT NULL);
-- One edge per ordered city pair and mode. Never infer reverse edges, or build all pairs.
CREATE TABLE tractopia.route_links (
 world_id text NOT NULL REFERENCES tractopia.worlds(id) CHECK(world_id IN ('eu','na')),
 from_city_id bigint NOT NULL REFERENCES tractopia.cities(id),
 to_city_id bigint NOT NULL REFERENCES tractopia.cities(id),
 transport_mode text NOT NULL CHECK(transport_mode IN ('road','ferry')),
 road_class text,
 distance_m integer NOT NULL CHECK(distance_m>0),
 duration_minutes integer CHECK(duration_minutes IS NULL OR duration_minutes>0),
 source_batch_id bigint NOT NULL REFERENCES tractopia.geo_import_batches(id),
 source_record_ref text NOT NULL CHECK(btrim(source_record_ref)<>'' AND char_length(source_record_ref)<=500),
 evidence_url text NOT NULL CHECK(evidence_url ~ '^https?://[^[:space:]]+$'),
 verified_at timestamptz NOT NULL,
 PRIMARY KEY(world_id,from_city_id,to_city_id,transport_mode),
 CHECK(from_city_id<>to_city_id),
 CHECK((transport_mode='road' AND road_class IS NOT NULL AND road_class IN ('motorway','main-road','local-road')) OR (transport_mode='ferry' AND road_class IS NULL))
);
CREATE INDEX route_links_to_idx ON tractopia.route_links(world_id,to_city_id);
-- A coarse plausibility screen only, not a way of calculating real road distance.
-- Allow 5% plus 1 km tolerance for approximate city anchors and spherical Earth.
CREATE FUNCTION tractopia.route_min_distance_m(lat1 numeric,lon1 numeric,lat2 numeric,lon2 numeric)
RETURNS double precision LANGUAGE sql IMMUTABLE STRICT SET search_path=pg_catalog AS $$
 SELECT greatest(0::double precision,0.95*6371000*acos(least(1::double precision,greatest(-1::double precision,
 sin(radians(lat1::double precision))*sin(radians(lat2::double precision))+
 cos(radians(lat1::double precision))*cos(radians(lat2::double precision))*cos(radians((lon2-lon1)::double precision)))))-1000);
$$;
-- Owner-only writes are checked once per imported edge, not by scheduled scans.
CREATE FUNCTION tractopia.check_route_link() RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog,tractopia AS $$
DECLARE a record; b record;
BEGIN
 SELECT * INTO a FROM tractopia.route_eligible_cities WHERE id=NEW.from_city_id;
 IF NOT FOUND OR a.world_id<>NEW.world_id THEN RAISE EXCEPTION 'Invalid or unreviewed route origin' USING ERRCODE='23514'; END IF;
 SELECT * INTO b FROM tractopia.route_eligible_cities WHERE id=NEW.to_city_id;
 IF NOT FOUND OR b.world_id<>NEW.world_id THEN RAISE EXCEPTION 'Invalid or unreviewed route destination' USING ERRCODE='23514'; END IF;
 IF NEW.distance_m<tractopia.route_min_distance_m(a.latitude,a.longitude,b.latitude,b.longitude) THEN RAISE EXCEPTION 'Route distance implausibly short' USING ERRCODE='23514'; END IF;
 IF NOT EXISTS(SELECT 1 FROM tractopia.geo_import_batches gb JOIN tractopia.geo_sources s ON s.id=gb.source_id WHERE gb.id=NEW.source_batch_id AND btrim(gb.filename)<>'' AND btrim(s.name)<>'' AND btrim(s.license)<>'' AND s.url ~ '^https?://[^[:space:]]+$' AND NEW.verified_at>=gb.retrieved_at) THEN
  RAISE EXCEPTION 'Route provenance missing or verification predates source retrieval' USING ERRCODE='23514';
 END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER route_link_guard BEFORE INSERT OR UPDATE ON tractopia.route_links FOR EACH ROW EXECUTE FUNCTION tractopia.check_route_link();
-- Re-check eligibility and basic plausibility at read time: a later geography edit cannot expose a stale usable edge.
CREATE VIEW tractopia.usable_route_links AS
SELECT l.*,a.country_id<>b.country_id AS international
FROM tractopia.route_links l JOIN tractopia.route_eligible_cities a ON a.id=l.from_city_id AND a.world_id=l.world_id
JOIN tractopia.route_eligible_cities b ON b.id=l.to_city_id AND b.world_id=l.world_id
JOIN tractopia.geo_import_batches gb ON gb.id=l.source_batch_id
JOIN tractopia.geo_sources s ON s.id=gb.source_id
WHERE l.distance_m>=tractopia.route_min_distance_m(a.latitude,a.longitude,b.latitude,b.longitude)
 AND btrim(gb.filename)<>'' AND btrim(s.name)<>'' AND btrim(s.license)<>'' AND s.url ~ '^https?://[^[:space:]]+$' AND l.verified_at>=gb.retrieved_at;
REVOKE ALL ON tractopia.route_links,tractopia.route_eligible_cities,tractopia.usable_route_links FROM PUBLIC,tractopia_local_api;
REVOKE ALL ON FUNCTION tractopia.route_min_distance_m(numeric,numeric,numeric,numeric),tractopia.check_route_link() FROM PUBLIC,tractopia_local_api;
-- Intentionally no seed edges, route engine, API permissions, geography edits, or jobs.
INSERT INTO tractopia.schema_migrations(version) VALUES ('0057_route_network_foundation');
COMMIT;
