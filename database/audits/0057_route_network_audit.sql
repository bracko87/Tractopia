-- Run after GEO-008.1 installation. Read-only owner audit.
BEGIN READ ONLY;
-- Sparse network audit: no paths or city-pair cross joins.
WITH usable AS MATERIALIZED (SELECT * FROM tractopia.usable_route_links), connected AS (SELECT world_id,from_city_id AS id FROM usable UNION SELECT world_id,to_city_id AS id FROM usable)
SELECT w.id AS world_id,
 (SELECT count(*) FROM tractopia.route_links l WHERE l.world_id=w.id) AS stored_directed_links,
 (SELECT count(*) FROM usable l WHERE l.world_id=w.id) AS usable_directed_links,
 (SELECT count(*) FROM usable l WHERE l.world_id=w.id AND l.transport_mode='road') AS road_links,
 (SELECT count(*) FROM usable l WHERE l.world_id=w.id AND l.transport_mode='ferry') AS ferry_links,
 (SELECT count(*) FROM usable l WHERE l.world_id=w.id AND l.international) AS international_links,
 (SELECT count(*) FROM tractopia.route_eligible_cities c WHERE c.world_id=w.id AND NOT EXISTS(SELECT 1 FROM connected l WHERE l.world_id=c.world_id AND l.id=c.id)) AS unconnected_eligible_cities
FROM tractopia.worlds w ORDER BY w.id;
ROLLBACK;
