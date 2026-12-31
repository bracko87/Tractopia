BEGIN;
DO $$ BEGIN
 IF current_database()<>'tractopia_dev' OR (inet_server_addr() IS NOT NULL AND inet_server_addr() NOT IN ('127.0.0.1'::inet,'::1'::inet)) THEN RAISE EXCEPTION 'Local Tractopia database required'; END IF;
 IF NOT EXISTS(SELECT 1 FROM tractopia.schema_migrations WHERE version='0058_reviewed_route_network') THEN RAISE EXCEPTION 'Install GEO-008.4 first'; END IF;
END $$;
-- Optional owner-reviewed road geometry. Existing links remain valid distances, but are not road traces.
CREATE TABLE tractopia.route_link_shapes (
 world_id text NOT NULL, from_city_id bigint NOT NULL, to_city_id bigint NOT NULL,
 transport_mode text NOT NULL CHECK(transport_mode IN ('road','ferry')),
 points jsonb NOT NULL CHECK(jsonb_typeof(points)='array' AND jsonb_array_length(points) BETWEEN 2 AND 4000),
 source_batch_id bigint NOT NULL REFERENCES tractopia.geo_import_batches(id),
 source_record_ref text NOT NULL CHECK(btrim(source_record_ref)<>'' AND length(source_record_ref)<=500),
 verified_at timestamptz NOT NULL,
 PRIMARY KEY(world_id,from_city_id,to_city_id,transport_mode),
 FOREIGN KEY(world_id,from_city_id,to_city_id,transport_mode) REFERENCES tractopia.route_links ON DELETE CASCADE
);
CREATE FUNCTION tractopia.check_route_shape() RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog,tractopia AS $$
DECLARE p jsonb; a record; b record; source_date timestamptz;
BEGIN
 FOR p IN SELECT value FROM jsonb_array_elements(NEW.points) LOOP
  IF jsonb_typeof(p)<>'array' OR jsonb_array_length(p)<>2 OR jsonb_typeof(p->0)<>'number' OR jsonb_typeof(p->1)<>'number' THEN
   RAISE EXCEPTION 'Geometry requires [longitude, latitude] coordinates';
  END IF;
  IF (p->>0)::numeric NOT BETWEEN -180 AND 180 OR (p->>1)::numeric NOT BETWEEN -90 AND 90 THEN RAISE EXCEPTION 'Invalid geometry coordinate'; END IF;
 END LOOP;
 SELECT * INTO a FROM tractopia.route_eligible_cities WHERE id=NEW.from_city_id AND world_id=NEW.world_id;
 SELECT * INTO b FROM tractopia.route_eligible_cities WHERE id=NEW.to_city_id AND world_id=NEW.world_id;
 IF a.id IS NULL OR b.id IS NULL OR tractopia.route_min_distance_m(a.latitude,a.longitude,(NEW.points->0->>1)::numeric,(NEW.points->0->>0)::numeric)>10000
 OR tractopia.route_min_distance_m(b.latitude,b.longitude,(NEW.points->-1->>1)::numeric,(NEW.points->-1->>0)::numeric)>10000 THEN RAISE EXCEPTION 'Geometry endpoints must match direction and city anchors'; END IF;
 SELECT retrieved_at INTO source_date FROM tractopia.geo_import_batches WHERE id=NEW.source_batch_id;
 IF source_date IS NULL OR NEW.verified_at<source_date OR NEW.verified_at>now() THEN RAISE EXCEPTION 'Geometry source verification required'; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER route_shape_guard BEFORE INSERT OR UPDATE ON tractopia.route_link_shapes FOR EACH ROW EXECUTE FUNCTION tractopia.check_route_shape();
-- A stop is a verified access point on a directed road; fuel-only does not imply overnight parking.
CREATE TABLE tractopia.route_rest_stops (
 id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 world_id text NOT NULL, from_city_id bigint NOT NULL, to_city_id bigint NOT NULL,
 transport_mode text NOT NULL DEFAULT 'road' CHECK(transport_mode='road'),
 name text NOT NULL CHECK(btrim(name)<>'' AND length(name)<=150),
 kind text NOT NULL CHECK(kind IN ('truck-stop','rest-area','service-area','fuel-station','truck-parking')),
 latitude numeric NOT NULL CHECK(latitude BETWEEN -90 AND 90), longitude numeric NOT NULL CHECK(longitude BETWEEN -180 AND 180),
 offset_m integer NOT NULL CHECK(offset_m>=0),
 overnight_allowed boolean NOT NULL DEFAULT false,
 source_batch_id bigint NOT NULL REFERENCES tractopia.geo_import_batches(id),
 source_record_ref text NOT NULL CHECK(btrim(source_record_ref)<>'' AND length(source_record_ref)<=500),
 verified_at timestamptz NOT NULL,
 UNIQUE(world_id,from_city_id,to_city_id,transport_mode,source_batch_id,source_record_ref),
 FOREIGN KEY(world_id,from_city_id,to_city_id,transport_mode) REFERENCES tractopia.route_links ON DELETE CASCADE
);
CREATE FUNCTION tractopia.check_route_rest_stop() RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog,tractopia AS $$
DECLARE road_distance integer; source_date timestamptz;
BEGIN
 SELECT distance_m INTO road_distance FROM tractopia.usable_route_links WHERE world_id=NEW.world_id AND from_city_id=NEW.from_city_id AND to_city_id=NEW.to_city_id AND transport_mode='road';
 SELECT retrieved_at INTO source_date FROM tractopia.geo_import_batches WHERE id=NEW.source_batch_id;
 IF road_distance IS NULL OR NEW.offset_m>road_distance OR source_date IS NULL OR NEW.verified_at<source_date OR NEW.verified_at>now() THEN RAISE EXCEPTION 'Stop requires usable road, valid distance offset and source verification'; END IF;
 RETURN NEW;
END $$;
CREATE TRIGGER route_rest_stop_guard BEFORE INSERT OR UPDATE ON tractopia.route_rest_stops FOR EACH ROW EXECUTE FUNCTION tractopia.check_route_rest_stop();
-- Scoped, bounded reads; no grants on base tables.
CREATE FUNCTION tractopia.world_map_cities(p_world text)
RETURNS TABLE(id text,name text,country text,lat float8,lon float8)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,tractopia AS $$
 SELECT c.id::text,c.name,co.iso2,c.latitude::float8,c.longitude::float8 FROM tractopia.route_eligible_cities c JOIN tractopia.countries co ON co.id=c.country_id
 WHERE c.world_id=p_world AND p_world IN ('eu','na') ORDER BY c.name,c.id LIMIT 50001
$$;
CREATE FUNCTION tractopia.world_map_countries(p_world text)
RETURNS TABLE(iso text,name text,coverage text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,tractopia AS $$
 SELECT iso2,name,coverage FROM tractopia.countries WHERE world_id=p_world AND p_world IN ('eu','na') ORDER BY name
$$;
CREATE FUNCTION tractopia.world_map_links(p_world text)
RETURNS TABLE("from" text,"to" text,mode text,road_class text,distance_m integer,points jsonb)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,tractopia AS $$
 SELECT l.from_city_id::text,l.to_city_id::text,l.transport_mode,l.road_class,l.distance_m,CASE WHEN s.points IS NOT NULL AND tractopia.route_min_distance_m(a.latitude,a.longitude,(s.points->0->>1)::numeric,(s.points->0->>0)::numeric)<=10000 AND tractopia.route_min_distance_m(b.latitude,b.longitude,(s.points->-1->>1)::numeric,(s.points->-1->>0)::numeric)<=10000 THEN s.points ELSE NULL END
 FROM tractopia.usable_route_links l LEFT JOIN tractopia.route_link_shapes s USING(world_id,from_city_id,to_city_id,transport_mode)
 JOIN tractopia.route_eligible_cities a ON a.id=l.from_city_id JOIN tractopia.route_eligible_cities b ON b.id=l.to_city_id
 WHERE l.world_id=p_world AND p_world IN ('eu','na') AND (l.transport_mode='road' OR l.duration_minutes IS NOT NULL)
 LIMIT 50001
$$;
CREATE FUNCTION tractopia.world_map_stops(p_world text)
RETURNS TABLE(id text,name text,kind text,lat float8,lon float8,"from" text,"to" text,offset_m integer,overnight_allowed boolean)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,tractopia AS $$
 SELECT s.id::text,s.name,s.kind,s.latitude::float8,s.longitude::float8,s.from_city_id::text,s.to_city_id::text,s.offset_m,s.overnight_allowed
 FROM tractopia.route_rest_stops s JOIN tractopia.usable_route_links l USING(world_id,from_city_id,to_city_id,transport_mode)
 WHERE s.world_id=p_world AND p_world IN ('eu','na') AND s.offset_m<=l.distance_m LIMIT 50001
$$;
CREATE FUNCTION tractopia.world_map_geometry_count(p_world text)
RETURNS bigint LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,tractopia AS $$
 SELECT coalesce(sum(jsonb_array_length(s.points)),0) FROM tractopia.route_link_shapes s JOIN tractopia.usable_route_links l USING(world_id,from_city_id,to_city_id,transport_mode) WHERE s.world_id=p_world AND p_world IN ('eu','na')
$$;
CREATE FUNCTION tractopia.world_map_sources(p_world text)
RETURNS TABLE(name text,url text,license text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,tractopia AS $$
 WITH used AS (
  SELECT source_batch_id FROM tractopia.usable_route_links WHERE world_id=p_world
  UNION SELECT s.source_batch_id FROM tractopia.route_link_shapes s JOIN tractopia.usable_route_links l USING(world_id,from_city_id,to_city_id,transport_mode) WHERE s.world_id=p_world
  UNION SELECT s.source_batch_id FROM tractopia.route_rest_stops s JOIN tractopia.usable_route_links l USING(world_id,from_city_id,to_city_id,transport_mode) WHERE s.world_id=p_world AND s.offset_m<=l.distance_m
 )
 SELECT DISTINCT s.name,s.url,s.license FROM used JOIN tractopia.geo_import_batches g ON g.id=used.source_batch_id JOIN tractopia.geo_sources s ON s.id=g.source_id WHERE p_world IN ('eu','na')
$$;
REVOKE ALL ON tractopia.route_link_shapes,tractopia.route_rest_stops FROM PUBLIC,tractopia_local_api;
REVOKE ALL ON FUNCTION tractopia.check_route_shape(),tractopia.check_route_rest_stop(),tractopia.world_map_cities(text),tractopia.world_map_countries(text),tractopia.world_map_links(text),tractopia.world_map_stops(text),tractopia.world_map_geometry_count(text),tractopia.world_map_sources(text) FROM PUBLIC,tractopia_local_api;
GRANT EXECUTE ON FUNCTION tractopia.world_map_cities(text),tractopia.world_map_countries(text),tractopia.world_map_links(text),tractopia.world_map_stops(text),tractopia.world_map_geometry_count(text),tractopia.world_map_sources(text) TO tractopia_local_api;
INSERT INTO tractopia.schema_migrations(version) VALUES ('0059_world_map');
COMMIT;
