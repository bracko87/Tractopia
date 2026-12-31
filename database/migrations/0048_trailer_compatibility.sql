BEGIN;
DO $$ BEGIN IF current_database()<>'tractopia_dev' THEN RAISE EXCEPTION 'Local only'; END IF; END $$;
-- Shared allowlist; a match also requires an existing cargo-item transport form.
-- No item/model cross-product. Categories inherit many small static rules.
CREATE TEMP TABLE trailer_rule_seed(category text, subtype text, cargo_scope text, forms text[]) ON COMMIT DROP;
INSERT INTO trailer_rule_seed VALUES
('curtainsider','standard','household-appliances',ARRAY['palletized-goods','boxes-and-cartons','crates']),
('curtainsider','standard','consumer-electronics',ARRAY['palletized-goods','boxes-and-cartons','crates']),
('curtainsider','standard','furniture',ARRAY['palletized-goods','boxes-and-cartons','crates','individual-units']),
('curtainsider','standard','textiles-and-clothing',ARRAY['palletized-goods','boxes-and-cartons','bales']),
('curtainsider','standard','footwear',ARRAY['palletized-goods','boxes-and-cartons']),
('curtainsider','standard','paper-and-pulp',ARRAY['palletized-goods','rolls-and-coils','bales']),
('curtainsider','standard','packaging-materials',ARRAY['palletized-goods','boxes-and-cartons','bundles']),
('curtainsider','standard','printed-products',ARRAY['palletized-goods','boxes-and-cartons']),
('curtainsider','standard','automotive-components',ARRAY['palletized-goods','boxes-and-cartons','crates']),
('curtainsider','standard','tyres-and-wheels',ARRAY['palletized-goods','individual-units']),
('curtainsider','standard','industrial-tools',ARRAY['palletized-goods','boxes-and-cartons','crates']),
('curtainsider','standard','electrical-equipment',ARRAY['palletized-goods','boxes-and-cartons','crates']),
('curtainsider','standard','electronic-components',ARRAY['palletized-goods','boxes-and-cartons','crates']),
('curtainsider','standard','mail-and-parcels',ARRAY['palletized-goods','boxes-and-cartons']),
('curtainsider','standard','mixed-retail-goods',ARRAY['palletized-goods','boxes-and-cartons']),
('curtainsider','standard','processed-food-canned-food',ARRAY['palletized-goods','boxes-and-cartons']),
('curtainsider','standard','processed-food-pasta-and-noodles',ARRAY['palletized-goods','boxes-and-cartons','bags-and-sacks']),
('curtainsider','standard','processed-food-sugar-and-sweeteners',ARRAY['palletized-goods','bags-and-sacks']),
('curtainsider','standard','processed-food-spices',ARRAY['palletized-goods','bags-and-sacks']),
('curtainsider','standard','cereals-and-grains',ARRAY['palletized-goods','bags-and-sacks','bulk-bags']),
('curtainsider','standard','oilseeds-and-pulses',ARRAY['palletized-goods','bags-and-sacks','bulk-bags']),
('curtainsider','standard','animal-feed',ARRAY['palletized-goods','bags-and-sacks','bulk-bags']),
('curtainsider','standard','non-alcoholic-beverages',ARRAY['palletized-goods','boxes-and-cartons','crates']),
('curtainsider','standard','alcoholic-beverages',ARRAY['palletized-goods','boxes-and-cartons','crates']),
('curtainsider','standard','forestry-and-timber-sawn-timber',ARRAY['bundles','palletized-goods']),
('refrigerated','standard','fruit-and-vegetables',ARRAY['palletized-goods','boxes-and-cartons','crates','bags-and-sacks']),
('refrigerated','standard','fish-and-seafood',ARRAY['palletized-goods','boxes-and-cartons','crates']),
('refrigerated','standard','meat-products',ARRAY['palletized-goods','boxes-and-cartons','crates','individual-units']),
('refrigerated','standard','dairy-products',ARRAY['palletized-goods','boxes-and-cartons','crates']),
('refrigerated','standard','frozen-food',ARRAY['palletized-goods','boxes-and-cartons','crates']),
('refrigerated','standard','processed-food-prepared-meals',ARRAY['palletized-goods','boxes-and-cartons']),
('flatbed','standard','iron-and-steel',ARRAY['bundles','rolls-and-coils','individual-units','palletized-goods']),
('flatbed','standard','fabricated-metal-products',ARRAY['bundles','individual-units','palletized-goods']),
('flatbed','standard','forestry-and-timber',ARRAY['bundles','individual-units']),
('flatbed','standard','bricks-and-ceramics',ARRAY['palletized-goods']),
('flatbed','standard','construction-materials',ARRAY['bundles','individual-units','palletized-goods']),
('flatbed','standard','cement-and-concrete-precast-concrete',ARRAY['individual-units','palletized-goods','bundles']),
('drop-deck','standard','construction-equipment',ARRAY['individual-units','wheeled-vehicles','oversized-units']),
('drop-deck','standard','industrial-machinery',ARRAY['individual-units','wheeled-vehicles','oversized-units','crates']),
('drop-deck','standard','special-and-oversized-cargo-oversized-machinery',ARRAY['oversized-units']),
('drop-deck','standard','special-and-oversized-cargo-heavy-structures',ARRAY['oversized-units']),
('container-chassis','iso-20','containers-and-transport-equipment-empty-freight-containers',ARRAY['freight-containers']),
('container-chassis','iso-20','containers-and-transport-equipment-loaded-freight-containers',ARRAY['freight-containers']),
('tipper','construction','sand-and-aggregates',ARRAY['loose-dry-bulk']),
('tipper','construction','metal-ores',ARRAY['loose-dry-bulk']),
('tipper','construction','coal-and-solid-fuels',ARRAY['loose-dry-bulk']),
('tipper','construction','cement-and-concrete-clinker',ARRAY['loose-dry-bulk']),
('tipper','construction','industrial-waste-construction-waste',ARRAY['loose-dry-bulk']),
('tipper','agriculture','cereals-and-grains',ARRAY['loose-dry-bulk']),
('tipper','agriculture','oilseeds-and-pulses',ARRAY['loose-dry-bulk']),
('tipper','agriculture','animal-feed',ARRAY['loose-dry-bulk']),
('tipper','agriculture','fruit-and-vegetables-root-vegetables',ARRAY['loose-dry-bulk']),
('tipper','scrap','recyclable-materials-scrap-metals',ARRAY['loose-dry-bulk']),
('liquid-tanker','fuel','refined-petroleum-products-motor-fuels',ARRAY['bulk-liquid']),
('liquid-tanker','fuel','refined-petroleum-products-aviation-fuels',ARRAY['bulk-liquid']),
('liquid-tanker','fuel','refined-petroleum-products-heating-fuels',ARRAY['bulk-liquid']),
('liquid-tanker','food','dairy-products-milk',ARRAY['bulk-liquid']),
('liquid-tanker','food','dairy-products-cream',ARRAY['bulk-liquid']),
('liquid-tanker','food','edible-oils-and-fats',ARRAY['bulk-liquid']),
('liquid-tanker','food','non-alcoholic-beverages-juices',ARRAY['bulk-liquid']),
('liquid-tanker','food','alcoholic-beverages',ARRAY['bulk-liquid']),
('liquid-tanker','chemical','basic-chemicals',ARRAY['bulk-liquid']),
('liquid-tanker','chemical','specialty-chemicals',ARRAY['bulk-liquid']),
('liquid-tanker','water','non-alcoholic-beverages-water',ARRAY['bulk-liquid']),
('liquid-tanker','bitumen','refined-petroleum-products-bitumen',ARRAY['bulk-liquid']),
('liquid-tanker','waste','hazardous-waste-waste-oils',ARRAY['bulk-liquid']),
('silo','food','dairy-products-milk-powders',ARRAY['powder-bulk']),
('silo','food','bakery-and-confectionery',ARRAY['powder-bulk']),
('silo','food','processed-food',ARRAY['powder-bulk']),
('silo','industrial','cement-and-concrete-cement',ARRAY['powder-bulk']),
('silo','industrial','industrial-minerals',ARRAY['powder-bulk']),
('walking-floor','standard','forestry-and-timber-wood-chips',ARRAY['loose-dry-bulk']),
('walking-floor','standard','forestry-and-timber-wood-residues',ARRAY['loose-dry-bulk']),
('walking-floor','standard','recyclable-materials-recovered-paper',ARRAY['loose-dry-bulk','bales']),
('walking-floor','standard','recyclable-materials-recovered-plastics',ARRAY['loose-dry-bulk','bales']),
('logging','standard','forestry-and-timber-logs',ARRAY['bundles','individual-units']),
('logging','standard','forestry-and-timber-sawn-timber',ARRAY['bundles','individual-units']),
('livestock','standard','live-animals',ARRAY['live-animals']),
('car-transporter','standard','passenger-vehicles',ARRAY['wheeled-vehicles']);
-- More ordinary goods, kept at category/subcategory level; special requirements are deferred.
INSERT INTO trailer_rule_seed
SELECT 'curtainsider','standard',scope,ARRAY['palletized-goods','boxes-and-cartons','crates','bags-and-sacks','bulk-bags']
FROM unnest(ARRAY[
 'industrial-supplies','plastics-and-polymers','rubber-products','insulation-and-roofing','glass-products-container-glass',
 'household-products-kitchenware','household-products-household-storage','household-products-home-accessories','household-products-garden-products',
 'personal-care-products-hygiene-products','personal-care-products-hair-care','personal-care-products-skin-care',
 'medical-equipment','laboratory-supplies-laboratory-instruments','laboratory-supplies-sample-containers','laboratory-supplies-laboratory-consumables',
 'bakery-and-confectionery','agricultural-supplies-seeds','agricultural-supplies-growing-media','agricultural-supplies-farm-consumables',
 'railway-equipment-railway-spare-parts','aviation-equipment-aviation-spare-parts','marine-equipment-marine-spare-parts','marine-equipment-marine-fittings',
 'containers-and-transport-equipment-returnable-crates','containers-and-transport-equipment-returnable-transport-equipment',
 'special-and-oversized-cargo-exhibition-equipment','edible-oils-and-fats','processed-food-sauces-and-condiments'
]) scope;
INSERT INTO trailer_rule_seed VALUES
('flatbed','standard','non-ferrous-metals',ARRAY['bundles','individual-units','palletized-goods','rolls-and-coils']),
('flatbed','standard','railway-equipment-track-components',ARRAY['bundles','individual-units','palletized-goods']),
('flatbed','standard','insulation-and-roofing',ARRAY['bundles','palletized-goods']),
('drop-deck','standard','commercial-vehicles',ARRAY['wheeled-vehicles','oversized-units']),
('drop-deck','standard','railway-equipment-locomotives',ARRAY['oversized-units']),
('drop-deck','standard','railway-equipment-rail-vehicles',ARRAY['oversized-units']),
('drop-deck','standard','aviation-equipment',ARRAY['oversized-units','wheeled-vehicles','crates']),
('drop-deck','standard','marine-equipment',ARRAY['oversized-units','individual-units','crates']),
('drop-deck','standard','special-and-oversized-cargo-project-cargo',ARRAY['oversized-units']),
('tipper','construction','industrial-minerals',ARRAY['loose-dry-bulk']),
('walking-floor','standard','recyclable-materials-recovered-textiles',ARRAY['bales','loose-dry-bulk']),
('walking-floor','standard','municipal-waste-bulky-waste',ARRAY['loose-dry-bulk']),
('silo','food','cereals-and-grains',ARRAY['powder-bulk']),
('silo','food','animal-feed',ARRAY['powder-bulk']),
('liquid-tanker','fuel','refined-petroleum-products-lubricants',ARRAY['bulk-liquid']);
-- Reuse the same rule sets for equivalent bodies rather than expanding by brand.
INSERT INTO trailer_rule_seed SELECT 'dry-van',subtype,cargo_scope,ARRAY(SELECT unnest(forms) INTERSECT SELECT unnest(ARRAY['palletized-goods','boxes-and-cartons','crates','bags-and-sacks','bulk-bags','bales','individual-units'])) FROM trailer_rule_seed WHERE category='curtainsider';
INSERT INTO trailer_rule_seed SELECT 'drawbar',subtype,cargo_scope,forms FROM trailer_rule_seed WHERE category='curtainsider';
INSERT INTO trailer_rule_seed SELECT 'low-loader',subtype,cargo_scope,forms FROM trailer_rule_seed WHERE category='drop-deck';
INSERT INTO trailer_rule_seed SELECT category,'iso-40',cargo_scope,forms FROM trailer_rule_seed WHERE category='container-chassis' AND subtype='iso-20';
INSERT INTO trailer_rule_seed SELECT category,'flex',cargo_scope,forms FROM trailer_rule_seed WHERE category='container-chassis' AND subtype='iso-20';
DO $$ BEGIN
 IF EXISTS(SELECT 1 FROM trailer_rule_seed r WHERE NOT EXISTS(SELECT 1 FROM tractopia.cargo_subcategories s WHERE s.code=r.cargo_scope OR s.category_code=r.cargo_scope)) THEN RAISE EXCEPTION 'Unknown cargo scope'; END IF;
END $$;
INSERT INTO tractopia.trailer_cargo_compatibility
SELECT DISTINCT r.category,r.subtype,s.code,f.code
FROM trailer_rule_seed r JOIN tractopia.cargo_subcategories s ON s.code=r.cargo_scope OR s.category_code=r.cargo_scope
JOIN tractopia.cargo_transport_forms f ON f.code=ANY(r.forms)
WHERE EXISTS(SELECT 1 FROM tractopia.cargo_items i JOIN tractopia.cargo_item_transport_forms m ON m.cargo_item_id=i.id WHERE i.subcategory_code=s.code AND m.transport_form_code=f.code);
-- Internal gameplay helper, not a road-safety or hazardous-material certification.
-- size is in the category's capacity unit. Container contracts must also specify feet.
CREATE FUNCTION tractopia.trailer_can_carry(p_model text,p_cargo_code text,p_form text,p_mass_t numeric,p_size numeric,p_game_year integer,p_container_ft integer DEFAULT NULL)
RETURNS boolean LANGUAGE sql STABLE SET search_path=pg_catalog,tractopia AS $$
 SELECT EXISTS(
 SELECT 1 FROM tractopia.trailer_models t
 JOIN tractopia.cargo_items i ON i.code=p_cargo_code
 JOIN tractopia.cargo_item_transport_forms m ON m.cargo_item_id=i.id AND m.transport_form_code=p_form
 JOIN tractopia.trailer_cargo_compatibility r ON r.category_code=t.category_code AND r.subtype=t.subtype AND r.subcategory_code=i.subcategory_code AND r.transport_form_code=m.transport_form_code
 WHERE t.code=p_model AND t.available_from_year<=p_game_year
 AND p_mass_t>0 AND p_mass_t<=t.payload_t AND p_size>0 AND p_size<=t.capacity
 AND (t.category_code<>'container-chassis' OR
      ((t.subtype='iso-20' AND p_container_ft=20 AND p_size=1)
       OR (t.subtype='iso-40' AND p_container_ft=40 AND p_size=2)
       OR (t.subtype='flex' AND ((p_container_ft=20 AND p_size IN (1,2)) OR (p_container_ft=40 AND p_size=2)))))
 );
$$;
REVOKE ALL ON FUNCTION tractopia.trailer_can_carry(text,text,text,numeric,numeric,integer,integer) FROM PUBLIC;
DO $$ BEGIN
 IF EXISTS(SELECT 1 FROM tractopia.trailer_models t WHERE NOT EXISTS(SELECT 1 FROM tractopia.trailer_cargo_compatibility r WHERE r.category_code=t.category_code AND r.subtype=t.subtype)) THEN RAISE EXCEPTION 'Missing compatibility profile'; END IF;
END $$;
INSERT INTO tractopia.schema_migrations(version) VALUES ('0048_trailer_compatibility');
COMMIT;
