BEGIN;
DO $$
DECLARE cid bigint;
BEGIN
 IF (SELECT count(*) FROM tractopia.system_logistics_centres l JOIN tractopia.cities c ON c.id=l.city_id JOIN tractopia.countries co ON co.id=c.country_id WHERE co.iso2='RS')<>3 THEN RAISE EXCEPTION 'Serbian centre count'; END IF;
 IF (SELECT count(*) FROM tractopia.system_logistics_centres l JOIN tractopia.cities c ON c.id=l.city_id JOIN tractopia.countries co ON co.id=c.country_id WHERE co.iso2='RS' AND l.handling_minutes=30 AND l.international_receiving AND l.regional_distribution AND ((c.name='Belgrade' AND l.trucks_per_hour=20 AND l.centre_type='national') OR (c.name IN ('Novi Sad',U&'Ni\0161') AND l.trucks_per_hour=12 AND l.centre_type='regional')))<>3 THEN RAISE EXCEPTION 'Centre configuration mismatch'; END IF;
 SELECT id INTO STRICT cid FROM tractopia.system_logistics_centres WHERE name='Belgrade National Logistics Centre';
 BEGIN
 UPDATE tractopia.system_logistics_centres SET handling_bays=0 WHERE id=cid;
 RAISE EXCEPTION 'Zero bays accepted';
 EXCEPTION WHEN check_violation THEN NULL; END;
 BEGIN
 UPDATE tractopia.system_logistics_centres SET handling_minutes=0 WHERE id=cid;
 RAISE EXCEPTION 'Zero handling duration accepted';
 EXCEPTION WHEN check_violation THEN NULL; END;
 RAISE NOTICE 'PASS: three Serbian centres, throughput, positive handling constraints';
END $$;
ROLLBACK;
SELECT l.name,l.handling_bays,l.handling_minutes,l.trucks_per_hour FROM tractopia.system_logistics_centres l ORDER BY l.id;
