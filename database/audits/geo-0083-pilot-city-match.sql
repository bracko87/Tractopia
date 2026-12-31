BEGIN READ ONLY;
-- Read-only owner audit; no cities or links are created.
WITH pilot(world_id,iso2,region_code,city_name,geonames_id) AS (VALUES
 ('eu','GB','GB.SCT','Dundee',2650752),
 ('eu','GB','GB.SCT','Aberdeen',2657832),
 ('eu','GB','GB.SCT','Edinburgh',2650225),
 ('eu','GB','GB.SCT','Perth',2640358),
 ('na','US','US.NY','Albany',5106834),
 ('na','US','US.NY','Utica',5142056),
 ('na','US','US.NY','Syracuse',5140405),
 ('na','US','US.NY','Rochester',5134086),
 ('eu','GB','GB.SCT','Glasgow',2648579),
 ('eu','GB','GB.ENG','London',2643743),
 ('eu','GB','GB.ENG','Dover',2651048),
 ('eu','FR','FR.32','Calais',3029162),
 ('eu','FR','FR.11','Paris',2988507),
 ('eu','BE','BE.BRU','Brussels',2800866),
 ('eu','DE','DE.04','Hamburg',2911298),
 ('eu','CZ','CZ.52','Prague',3067696),
 ('eu','SK','SK.02','Bratislava',3060972),
 ('eu','AT','AT.09','Vienna',2761369),
 ('eu','HU','HU.05','Budapest',3054643),
 ('na','US','US.NY','Buffalo',5110629),
 ('na','US','US.IL','Chicago',4887398),
 ('na','CA','CA.08','Toronto',6167865),
 ('na','CA','CA.10','Montréal',6077243),
 ('na','CA','CA.07','Halifax',6324729),
 ('na','CA','CA.07','North Sydney',6090698),
 ('na','CA','CA.05','Channel-Port aux Basques',5919815)
)
SELECT p.*,c.id AS matched_city_id,c.name AS imported_name,r.source_code AS imported_region,
 CASE WHEN c.id IS NULL THEN 'missing'
 WHEN co.world_id IS DISTINCT FROM p.world_id OR co.iso2 IS DISTINCT FROM p.iso2
   OR r.source_code IS DISTINCT FROM p.region_code THEN 'geography mismatch'
 WHEN ec.id IS NULL THEN 'not route eligible'
 ELSE 'eligible candidate — review coordinates and evidence' END AS match_status
FROM pilot p LEFT JOIN tractopia.cities c ON c.geonames_id=p.geonames_id
LEFT JOIN tractopia.countries co ON co.id=c.country_id
LEFT JOIN tractopia.regions r ON r.id=c.region_id
LEFT JOIN tractopia.route_eligible_cities ec ON ec.id=c.id
ORDER BY p.world_id,p.city_name;
COMMIT;
