BEGIN;
DO $$
DECLARE s bigint;b bigint;c bigint;r bigint;x bigint; rejected boolean:=false;
BEGIN
 INSERT INTO tractopia.geo_sources(name,url,license) VALUES ('Test fixture','https://example.invalid','test') RETURNING id INTO s;
 INSERT INTO tractopia.geo_import_batches(source_id,filename,sha256,retrieved_at) VALUES(s,'fixture',repeat('0',64),now()) RETURNING id INTO b;
 INSERT INTO tractopia.countries(world_id,iso2,name,coverage) VALUES('eu','ZZ','Fixture','test') RETURNING id INTO c;
 INSERT INTO tractopia.regions(country_id,source_code,name) VALUES(c,'fixture','Fixture') RETURNING id INTO r;
 INSERT INTO tractopia.cities(country_id,region_id,name,latitude,longitude,timezone,source_batch_id) VALUES(c,r,'Fixture',53.55,9.99,'Europe/Berlin',b) RETURNING id INTO x;
 IF EXISTS(SELECT 1 FROM tractopia.city_images WHERE city_id=x) THEN RAISE EXCEPTION 'Unexpected image'; END IF;
 BEGIN
 UPDATE tractopia.cities SET latitude=91 WHERE id=x;
 EXCEPTION WHEN check_violation THEN rejected:=true;
 END;
 IF NOT rejected THEN RAISE EXCEPTION 'Invalid latitude accepted'; END IF;
 INSERT INTO tractopia.city_images(city_id,image_url,source_url,license,attribution) VALUES(x,'https://example.invalid/image','https://example.invalid/source','test','fixture');
 RAISE NOTICE 'PASS: geographical relationships, coordinate validation and optional image metadata';
END $$;
ROLLBACK;
