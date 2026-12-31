-- Generated local-only atomic installer. Do not edit; use generator.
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
SAVEPOINT network_regression;
DO $$
DECLARE src bigint; batch bigint; de bigint; fr bigint; us bigint; ru bigint; region_de bigint; region_fr bigint; region_us bigint; region_ru bigint; region_ex bigint; a bigint; b bigint; na bigint; draft bigint; partial_city bigint; excluded_city bigint; no_id bigint; invalid_case record; suffix text:=txid_current()::text; before_links bigint; before_usable bigint;
BEGIN
 SELECT count(*) INTO before_links FROM tractopia.route_links;
 SELECT count(*) INTO before_usable FROM tractopia.usable_route_links;
 SELECT id INTO STRICT de FROM tractopia.countries WHERE iso2='DE' AND world_id='eu';
 SELECT id INTO STRICT fr FROM tractopia.countries WHERE iso2='FR' AND world_id='eu';
 SELECT id INTO STRICT us FROM tractopia.countries WHERE iso2='US' AND world_id='na';
 SELECT id INTO STRICT ru FROM tractopia.countries WHERE iso2='RU' AND world_id='eu';
 INSERT INTO tractopia.geo_sources(name,url,license) VALUES('Route test source '||suffix,'https://example.invalid/fixture','test-only') RETURNING id INTO src;
 INSERT INTO tractopia.geo_import_batches(source_id,filename,sha256,retrieved_at) VALUES(src,'fixture',repeat('0',64),now()-interval '1 day') RETURNING id INTO batch;
 INSERT INTO tractopia.regions(country_id,source_code,name,coverage_status) VALUES(de,'TEST.'||suffix,'Fixture region','included') RETURNING id INTO region_de;
 INSERT INTO tractopia.regions(country_id,source_code,name,coverage_status) VALUES(fr,'TEST.'||suffix,'Fixture region','included') RETURNING id INTO region_fr;
 INSERT INTO tractopia.regions(country_id,source_code,name,coverage_status) VALUES(us,'TEST.'||suffix,'Fixture region','included') RETURNING id INTO region_us;
 INSERT INTO tractopia.regions(country_id,source_code,name,coverage_status) VALUES(ru,'TEST.'||suffix,'Fixture partial region','partial') RETURNING id INTO region_ru;
 INSERT INTO tractopia.regions(country_id,source_code,name,coverage_status) VALUES(ru,'TEST-EX.'||suffix,'Fixture excluded region','excluded') RETURNING id INTO region_ex;
 -- Synthetic coordinates and identifiers, never committed.
 INSERT INTO tractopia.cities(wikidata_id,country_id,region_id,name,latitude,longitude,timezone,source_batch_id,verified_at,active)
 VALUES('test-a-'||suffix,de,region_de,'Fixture A',48.0,7.0,'Europe/Berlin',batch,now(),true) RETURNING id INTO a;
 INSERT INTO tractopia.cities(wikidata_id,country_id,region_id,name,latitude,longitude,timezone,source_batch_id,verified_at,active)
 VALUES('test-b-'||suffix,fr,region_fr,'Fixture B',48.1,7.1,'Europe/Paris',batch,now(),true) RETURNING id INTO b;
 INSERT INTO tractopia.cities(wikidata_id,country_id,region_id,name,latitude,longitude,timezone,source_batch_id,verified_at,active)
 VALUES('test-na-'||suffix,us,region_us,'Fixture NA',40,-90,'America/Chicago',batch,now(),true) RETURNING id INTO na;
 INSERT INTO tractopia.cities(wikidata_id,country_id,region_id,name,latitude,longitude,timezone,source_batch_id)
 VALUES('test-draft-'||suffix,de,region_de,'Fixture draft',48.2,7.2,'Europe/Berlin',batch) RETURNING id INTO draft;
 INSERT INTO tractopia.cities(wikidata_id,country_id,region_id,name,latitude,longitude,timezone,source_batch_id,verified_at,active)
 VALUES('test-partial-'||suffix,ru,region_ru,'Fixture partial',48.3,7.3,'Europe/Moscow',batch,now(),true) RETURNING id INTO partial_city;
 INSERT INTO tractopia.cities(wikidata_id,country_id,region_id,name,latitude,longitude,timezone,source_batch_id,verified_at,active)
 VALUES('test-excluded-'||suffix,ru,region_ex,'Fixture excluded',48.3,7.3,'Europe/Moscow',batch,now(),true) RETURNING id INTO excluded_city;
 INSERT INTO tractopia.cities(country_id,region_id,name,latitude,longitude,timezone,source_batch_id,verified_at,active)
 VALUES(de,region_de,'Fixture no source identifier',48.3,7.3,'Europe/Berlin',batch,now(),true) RETURNING id INTO no_id;
 IF (SELECT count(*) FROM tractopia.route_eligible_cities WHERE id IN (a,b,na,partial_city))<>4 OR EXISTS(SELECT 1 FROM tractopia.route_eligible_cities WHERE id IN (draft,excluded_city,no_id)) THEN RAISE EXCEPTION 'City eligibility incorrect'; END IF;
 INSERT INTO tractopia.route_links VALUES('eu',a,b,'road','main-road',20000,NULL,batch,'fixture-road-a-b','https://example.invalid/road',now());
 IF EXISTS(SELECT 1 FROM tractopia.route_links WHERE from_city_id=b AND to_city_id=a) THEN RAISE EXCEPTION 'Implicit reverse link'; END IF;
 IF NOT EXISTS(SELECT 1 FROM tractopia.usable_route_links WHERE from_city_id=a AND to_city_id=b AND international) THEN RAISE EXCEPTION 'Cross-border classification'; END IF;
 -- Reverse independently evidenced; ferry is a separate mode, not a fictional road.
 INSERT INTO tractopia.route_links VALUES('eu',b,a,'road','motorway',21000,20,batch,'fixture-road-b-a','https://example.invalid/reverse',now());
 INSERT INTO tractopia.route_links VALUES('eu',a,b,'ferry',NULL,25000,40,batch,'fixture-ferry-a-b','https://example.invalid/ferry',now());
 INSERT INTO tractopia.route_links VALUES('eu',b,partial_city,'road','local-road',40000,NULL,batch,'fixture-partial','https://example.invalid/partial',now());
 IF (SELECT count(*) FROM tractopia.usable_route_links)<>before_usable+4 THEN RAISE EXCEPTION 'Valid fixture links missing'; END IF;
 -- Reject duplicate, inter-world, draft, excluded, missing source ID, loop, bad mode/class, distance, provenance, time.
 BEGIN INSERT INTO tractopia.route_links VALUES('eu',a,b,'road','main-road',21000,NULL,batch,'fixture-duplicate','https://example.invalid/road',now()); RAISE EXCEPTION 'Duplicate accepted'; EXCEPTION WHEN unique_violation THEN NULL; END;
 FOR invalid_case IN SELECT * FROM (VALUES
 ('eu',a,na,'road','main-road',8000000,NULL::integer,batch,'ref','https://example.invalid/test',now()),
 ('eu',a,draft,'road','main-road',40000,NULL,batch,'ref','https://example.invalid/test',now()),
 ('eu',a,excluded_city,'road','main-road',40000,NULL,batch,'ref','https://example.invalid/test',now()),
 ('eu',a,no_id,'road','main-road',40000,NULL,batch,'ref','https://example.invalid/test',now()),
 ('eu',a,a,'road','main-road',20000,NULL,batch,'ref','https://example.invalid/test',now()),
 ('eu',b,a,'rail','main-road',20000,NULL,batch,'ref','https://example.invalid/test',now()),
 ('eu',b,a,'ferry','main-road',30000,NULL,batch,'ref','https://example.invalid/test',now()),
 ('eu',b,a,'road',NULL,20000,NULL,batch,'ref','https://example.invalid/test',now()),
 ('eu',b,a,'ferry',NULL,0,NULL,batch,'ref','https://example.invalid/test',now()),
 ('eu',b,a,'ferry',NULL,100,NULL,batch,'ref','https://example.invalid/test',now()),
 ('eu',b,a,'ferry',NULL,30000,0,batch,'ref','https://example.invalid/test',now()),
 ('eu',b,a,'ferry',NULL,30000,NULL,-1,'ref','https://example.invalid/test',now()),
 ('eu',b,a,'ferry',NULL,30000,NULL,batch,' ','https://example.invalid/test',now()),
 ('eu',b,a,'ferry',NULL,30000,NULL,batch,'ref','not-a-url',now()),
 ('eu',b,a,'ferry',NULL,30000,NULL,batch,'ref','https://example.invalid/test',now()-interval '2 days'),
 ('na',a,b,'ferry',NULL,30000,NULL,batch,'ref','https://example.invalid/test',now())
 ) x(world,origin,destination,mode,road_class,metres,minutes,batch_id,ref,url,reviewed) LOOP
 BEGIN
  INSERT INTO tractopia.route_links VALUES(invalid_case.world,invalid_case.origin,invalid_case.destination,invalid_case.mode,invalid_case.road_class,invalid_case.metres,invalid_case.minutes,invalid_case.batch_id,invalid_case.ref,invalid_case.url,invalid_case.reviewed);
  RAISE EXCEPTION 'Invalid route accepted: %',invalid_case;
 EXCEPTION WHEN check_violation OR foreign_key_violation THEN NULL;
 END;
 END LOOP;
 -- Read-time validity after edits: stored provenance retained, unsafe edges excluded.
 UPDATE tractopia.cities SET active=false WHERE id=b;
 IF EXISTS(SELECT 1 FROM tractopia.usable_route_links WHERE from_city_id=b OR to_city_id=b) THEN RAISE EXCEPTION 'Inactive city used'; END IF;
 UPDATE tractopia.cities SET active=true WHERE id=b;
 UPDATE tractopia.regions SET coverage_status='pending_review' WHERE id=region_fr;
 IF EXISTS(SELECT 1 FROM tractopia.usable_route_links WHERE from_city_id=b OR to_city_id=b) THEN RAISE EXCEPTION 'Pending region used'; END IF;
 UPDATE tractopia.regions SET coverage_status='included' WHERE id=region_fr;
 UPDATE tractopia.cities SET longitude=50 WHERE id=b;
 IF EXISTS(SELECT 1 FROM tractopia.usable_route_links WHERE from_city_id=b OR to_city_id=b) THEN RAISE EXCEPTION 'Implausible distance after location edit'; END IF;
 UPDATE tractopia.cities SET longitude=7.1 WHERE id=b;
 UPDATE tractopia.geo_sources SET license='' WHERE id=src;
 IF EXISTS(SELECT 1 FROM tractopia.usable_route_links WHERE source_batch_id=batch) THEN RAISE EXCEPTION 'Missing source provenance used'; END IF;
 UPDATE tractopia.geo_sources SET license='test-only' WHERE id=src;
 IF (SELECT count(*) FROM tractopia.route_links)<>before_links+4 OR (SELECT count(*) FROM tractopia.usable_route_links)<>before_usable+4 THEN RAISE EXCEPTION 'Fixture links not preserved'; END IF;
 IF has_table_privilege('tractopia_local_api','tractopia.route_links','SELECT') OR has_table_privilege('tractopia_local_api','tractopia.route_links','INSERT') OR has_table_privilege('tractopia_local_api','tractopia.usable_route_links','SELECT') OR has_function_privilege('tractopia_local_api','tractopia.check_route_link()','EXECUTE') THEN RAISE EXCEPTION 'Unexpected API permission'; END IF;
 RAISE NOTICE 'PASS GEO-008.1 route graph, provenance, city eligibility, direction, mode, world isolation, distance, later edits and permissions';
END $$;
ROLLBACK TO SAVEPOINT network_regression;
COMMIT;
