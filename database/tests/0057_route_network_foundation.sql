BEGIN;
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
ROLLBACK;
