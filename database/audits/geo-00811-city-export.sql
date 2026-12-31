-- Read-only. Run on the local city database with an owner/read-authorized role.
-- Works with geography migrations 0010–0012, without installing route migrations.
SELECT json_build_object('version',1,'worlds',json_agg(
  json_build_object('world',w.world_id,'kind','local-export','cities',w.cities) ORDER BY w.world_id
)) AS catalogue
FROM (
  SELECT x.world_id, COALESCE((
    SELECT json_agg(json_build_object(
      'id',c.id::text,'name',c.name,'country',co.iso2,'lat',c.latitude::float8,'lon',c.longitude::float8,
      'geonames_id',c.geonames_id::text,'wikidata_id',c.wikidata_id,'region',r.source_code
    ) ORDER BY c.id)
    FROM tractopia.cities c
    JOIN tractopia.countries co ON co.id=c.country_id
    JOIN tractopia.regions r ON r.id=c.region_id AND r.country_id=c.country_id
    WHERE co.world_id=x.world_id AND c.active AND c.verified_at IS NOT NULL
      AND r.coverage_status IN ('included','partial') AND btrim(c.name)<>''
      AND (c.geonames_id IS NOT NULL OR nullif(btrim(c.wikidata_id),'') IS NOT NULL)
  ),'[]'::json) AS cities
  FROM (VALUES ('eu'),('na')) AS x(world_id)
) AS w;
