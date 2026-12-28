BEGIN;
CREATE TABLE tractopia.system_logistics_centres (
 id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 city_id bigint NOT NULL UNIQUE REFERENCES tractopia.cities(id),
 name text NOT NULL CHECK(btrim(name)<>''),
 centre_type text NOT NULL CHECK(centre_type IN ('national','regional')),
 handling_bays integer NOT NULL CHECK(handling_bays>0),
 handling_minutes integer NOT NULL CHECK(handling_minutes>0),
 trucks_per_hour numeric GENERATED ALWAYS AS (handling_bays::numeric*60/handling_minutes) STORED,
 international_receiving boolean NOT NULL DEFAULT true,
 regional_distribution boolean NOT NULL DEFAULT true
);
DO $$
DECLARE r record; cid bigint; n integer;
BEGIN
 FOR r IN SELECT * FROM (VALUES ('Belgrade','Belgrade National Logistics Centre','national',10),('Novi Sad','Novi Sad Regional Logistics Centre','regional',6),(U&'Ni\0161',U&'Ni\0161 Regional Logistics Centre','regional',6)) AS v(city,name,kind,bays)
 LOOP
 SELECT count(*),min(ci.id) INTO n,cid FROM tractopia.cities ci JOIN tractopia.countries co ON co.id=ci.country_id WHERE co.iso2='RS' AND ci.name=r.city;
 IF n<>1 THEN RAISE EXCEPTION 'Expected one Serbian city %, found %',r.city,n; END IF;
 INSERT INTO tractopia.system_logistics_centres(city_id,name,centre_type,handling_bays,handling_minutes) VALUES(cid,r.name,r.kind,r.bays,30);
 END LOOP;
END $$;
COMMIT;
