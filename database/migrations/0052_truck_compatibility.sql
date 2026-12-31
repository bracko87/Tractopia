BEGIN;
-- Explicit shared body rules only. No cargo-by-model expansion. Capacities are net tonnes and m3.
CREATE TEMP TABLE rigid_scope(body text,scope text,forms text[]) ON COMMIT DROP;
INSERT INTO rigid_scope
SELECT 'dry-box',scope,ARRAY['palletized-goods','boxes-and-cartons','crates','bags-and-sacks']
FROM unnest(ARRAY[
 'household-appliances','consumer-electronics','furniture','textiles-and-clothing','footwear','paper-and-pulp','packaging-materials','printed-products',
 'automotive-components','tyres-and-wheels','industrial-tools','industrial-supplies','electrical-equipment','electronic-components',
 'mail-and-parcels','mixed-retail-goods','processed-food-canned-food','processed-food-pasta-and-noodles','processed-food-sugar-and-sweeteners',
 'processed-food-spices','processed-food-sauces-and-condiments','bakery-and-confectionery','non-alcoholic-beverages','alcoholic-beverages',
 'household-products-kitchenware','household-products-household-storage','household-products-home-accessories','household-products-garden-products',
 'personal-care-products-hygiene-products','personal-care-products-hair-care','personal-care-products-skin-care'
]) scope;
INSERT INTO rigid_scope
SELECT 'refrigerated',scope,ARRAY['palletized-goods','boxes-and-cartons','crates']
FROM unnest(ARRAY['fruit-and-vegetables','fish-and-seafood','meat-products','dairy-products-milk','dairy-products-cream','dairy-products-cheese','dairy-products-butter','dairy-products-yogurt','frozen-food','processed-food-prepared-meals']) scope;
INSERT INTO rigid_scope
SELECT 'industrial-flatbed',scope,ARRAY['palletized-goods','crates','bundles','rolls-and-coils']
FROM unnest(ARRAY['fabricated-metal-products-fasteners','fabricated-metal-products-wire-products','fabricated-metal-products-metal-fittings','industrial-tools','industrial-supplies','construction-materials','bricks-and-ceramics','forestry-and-timber-sawn-timber']) scope;
INSERT INTO rigid_scope
SELECT 'construction-tipper',scope,ARRAY['loose-dry-bulk']
FROM unnest(ARRAY['sand-and-aggregates']) scope;
-- Select dry, nonhazardous recyclable streams, not municipal, chemical, battery or medical waste.
INSERT INTO rigid_scope VALUES
 ('recycling-body','recyclable-materials-recovered-paper',ARRAY['loose-dry-bulk','bales','bundles']),
 ('recycling-body','recyclable-materials-recovered-plastics',ARRAY['loose-dry-bulk','bales']),
 ('recycling-body','recyclable-materials-recovered-glass',ARRAY['loose-dry-bulk']),
 ('recycling-body','recyclable-materials-scrap-metals',ARRAY['loose-dry-bulk']),
 ('recycling-body','recyclable-materials-recovered-textiles',ARRAY['bales','bags-and-sacks']);
DO $$ BEGIN
 IF EXISTS(SELECT 1 FROM rigid_scope r WHERE NOT EXISTS(SELECT 1 FROM tractopia.cargo_subcategories s WHERE s.code=r.scope OR s.category_code=r.scope)) THEN RAISE EXCEPTION 'Unknown rigid cargo scope'; END IF;
END $$;
INSERT INTO tractopia.truck_body_cargo_compatibility
SELECT DISTINCT r.body,s.code,m.transport_form_code
FROM rigid_scope r
JOIN tractopia.cargo_subcategories s ON s.code=r.scope OR s.category_code=r.scope
JOIN tractopia.cargo_items i ON i.subcategory_code=s.code
JOIN tractopia.cargo_item_transport_forms m ON m.cargo_item_id=i.id AND m.transport_form_code=ANY(r.forms)
WHERE s.code<>'automotive-components-vehicle-batteries';
-- Status is the present regional market snapshot, not an historical production timeline.
CREATE FUNCTION tractopia.truck_market_eligible(p_model text,p_world text,p_game_year integer,p_market text)
RETURNS boolean LANGUAGE sql STABLE SET search_path=pg_catalog,tractopia AS $$
 SELECT EXISTS(SELECT 1 FROM tractopia.truck_models t JOIN tractopia.truck_families f ON f.code=t.family_code
 WHERE t.code=p_model AND t.world_id=p_world AND p_game_year>=f.available_from_year
 AND (p_market='used' OR (p_market='new' AND f.production_status='current')));
$$;
-- p_size uses m3 for rigid bodies, or the existing trailer category's capacity unit.
-- A vehicle can carry one body load OR one trailer load per check, never both.
CREATE FUNCTION tractopia.truck_can_carry(p_model text,p_world text,p_cargo_code text,p_form text,p_mass_t numeric,p_size numeric,p_game_year integer,p_trailer text DEFAULT NULL,p_container_ft integer DEFAULT NULL)
RETURNS boolean LANGUAGE sql STABLE SET search_path=pg_catalog,tractopia AS $$
 SELECT EXISTS(
 SELECT 1 FROM tractopia.truck_models t JOIN tractopia.truck_families f ON f.code=t.family_code
 WHERE t.code=p_model AND t.world_id=p_world AND f.available_from_year<=p_game_year
 AND p_mass_t>0 AND p_size>0
 AND (
  (p_trailer IS NULL AND p_container_ft IS NULL AND t.body_type<>'none' AND p_mass_t<=t.payload_t AND p_size<=t.capacity AND EXISTS(
   SELECT 1 FROM tractopia.cargo_items i
   JOIN tractopia.cargo_item_transport_forms m ON m.cargo_item_id=i.id AND m.transport_form_code=p_form
   JOIN tractopia.truck_body_cargo_compatibility r ON r.body_type=t.body_type AND r.subcategory_code=i.subcategory_code AND r.transport_form_code=m.transport_form_code
   WHERE i.code=p_cargo_code
  ))
  OR (p_trailer IS NOT NULL AND t.coupling<>'none' AND p_mass_t<=t.trailer_payload_t AND EXISTS(
   SELECT 1 FROM tractopia.trailer_models tr JOIN tractopia.trailer_categories tc ON tc.code=tr.category_code
   WHERE tr.code=p_trailer AND tr.world_id=t.world_id AND tc.coupling=t.coupling
   AND (tc.code<>'low-loader' OR t.truck_class='heavy-duty-tractor')
   AND tractopia.trailer_can_carry(tr.code,p_cargo_code,p_form,p_mass_t,p_size,p_game_year,p_container_ft)
  ))
 ));
$$;
REVOKE ALL ON FUNCTION tractopia.truck_market_eligible(text,text,integer,text) FROM PUBLIC;
REVOKE ALL ON FUNCTION tractopia.truck_can_carry(text,text,text,text,numeric,numeric,integer,text,integer) FROM PUBLIC;
INSERT INTO tractopia.schema_migrations(version) VALUES ('0052_truck_compatibility');
COMMIT;
