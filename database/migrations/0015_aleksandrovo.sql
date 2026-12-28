BEGIN;
DO $$
DECLARE co bigint; reg bigint; batch bigint; src bigint; cid bigint;
BEGIN
 SELECT id INTO STRICT co FROM tractopia.countries WHERE iso2='RS';
 SELECT id INTO STRICT reg FROM tractopia.regions WHERE country_id=co AND source_code='RS.VO';
 SELECT id INTO STRICT src FROM tractopia.geo_sources WHERE name='GeoNames';
 SELECT id INTO STRICT batch FROM tractopia.geo_import_batches WHERE source_id=src AND sha256='9c3148d706e2d65b255df552b3a7e8124ffa5bd98b779a4f6c0f9ad96178a7fa';
 INSERT INTO tractopia.cities(geonames_id,country_id,region_id,name,local_name,latitude,longitude,population,timezone,source_modified_at,source_batch_id,active)
 VALUES(784604,co,reg,'Aleksandrovo',U&'\0410\043B\0435\043A\0441\0430\043D\0434\0440\043E\0432\043E',45.63755,20.59288,3061,'Europe/Belgrade','2026-09-02',batch,false)
 ON CONFLICT(geonames_id) DO NOTHING;
 SELECT id INTO STRICT cid FROM tractopia.cities WHERE geonames_id=784604 AND country_id=co AND region_id=reg AND latitude=45.63755 AND longitude=20.59288;
 INSERT INTO tractopia.city_names(city_id,language,name,source_id) VALUES(cid,'sr','Banatsko Aleksandrovo',src),(cid,'sr',U&'\0410\043B\0435\043A\0441\0430\043D\0434\0440\043E\0432\043E',src) ON CONFLICT DO NOTHING;
 RAISE NOTICE 'PASS: Aleksandrovo source and coordinates preserved';
END $$;
COMMIT;
SELECT name,geonames_id,latitude,longitude,population,active FROM tractopia.cities WHERE geonames_id=784604;
