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
 ('na','US','US.NY','Rochester',5134086)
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
