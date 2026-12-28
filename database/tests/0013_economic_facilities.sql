BEGIN;
DO $$
DECLARE c bigint; s bigint; f bigint;
BEGIN
 SELECT id INTO STRICT c FROM tractopia.cities ORDER BY id LIMIT 1;
 SELECT id INTO STRICT s FROM tractopia.geo_sources WHERE name='GeoNames';
 INSERT INTO tractopia.economic_facilities(city_id,name,facility_type,economic_sector,latitude,longitude,source_id,source_record_id,source_url)
 VALUES(c,'TEST ONLY','factory','manufacturing',50,10,s,'test-0013','https://example.invalid/test') RETURNING id INTO f;
 IF (SELECT active FROM tractopia.economic_facilities WHERE id=f) THEN RAISE EXCEPTION 'Default active'; END IF;
 BEGIN
 UPDATE tractopia.economic_facilities SET active=true WHERE id=f;
 RAISE EXCEPTION 'Unverified activation accepted';
 EXCEPTION WHEN check_violation THEN NULL; END;
 BEGIN
 UPDATE tractopia.economic_facilities SET latitude=91 WHERE id=f;
 RAISE EXCEPTION 'Invalid latitude accepted';
 EXCEPTION WHEN check_violation THEN NULL; END;
 BEGIN
 UPDATE tractopia.economic_facilities SET facility_type='invalid' WHERE id=f;
 RAISE EXCEPTION 'Invalid type accepted';
 EXCEPTION WHEN check_violation THEN NULL; END;
 BEGIN
 INSERT INTO tractopia.economic_facilities(city_id,name,facility_type,economic_sector,latitude,longitude,source_id,source_record_id,source_url)
 VALUES(c,'TEST duplicate','mine','mining',50,10,s,'test-0013','https://example.invalid/test');
 RAISE EXCEPTION 'Duplicate accepted';
 EXCEPTION WHEN unique_violation THEN NULL; END;
 BEGIN
 UPDATE tractopia.economic_facilities SET city_id=-1 WHERE id=f;
 RAISE EXCEPTION 'Invalid city accepted';
 EXCEPTION WHEN foreign_key_violation THEN NULL; END;
 UPDATE tractopia.economic_facilities SET verified_at=now(),active=true WHERE id=f;
 IF NOT (SELECT active FROM tractopia.economic_facilities WHERE id=f) THEN RAISE EXCEPTION 'Verified activation failed'; END IF;
 RAISE NOTICE 'PASS: facility defaults, verification, coordinates, type, duplicate source and city integrity';
END $$;
ROLLBACK;
SELECT count(*) AS persistent_facilities FROM tractopia.economic_facilities;
