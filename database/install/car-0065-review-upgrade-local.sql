-- Generated local-only atomic installer. Do not edit; use generator.
BEGIN;
DO $$ BEGIN IF current_database()<>'tractopia_dev' OR (inet_server_addr() IS NOT NULL AND inet_server_addr() NOT IN ('127.0.0.1'::inet,'::1'::inet)) THEN RAISE EXCEPTION 'Local Tractopia database required'; END IF; END $$;
-- 0049_trailer_cargo_review
DO $$ BEGIN
 IF current_database()<>'tractopia_dev' OR (inet_server_addr() IS NOT NULL AND inet_server_addr() NOT IN ('127.0.0.1'::inet,'::1'::inet)) THEN RAISE EXCEPTION 'Local Tractopia database required'; END IF;
 IF (SELECT count(*) FROM tractopia.trailer_models)<>300 OR (SELECT count(*) FROM tractopia.trailer_cargo_compatibility)<>1504 OR (SELECT count(*) FROM tractopia.cargo_items)<>3110 OR (SELECT count(*) FROM tractopia.cargo_item_transport_forms)<>7480 THEN RAISE EXCEPTION 'Unexpected CAR-006.5 baseline'; END IF;
END $$;
-- Shared, narrowly scoped physical gameplay compatibility; no road-safety certification.
-- Packaged goods are assumed to be properly packaged for the simulated contract.
CREATE TEMP TABLE trailer_review_seed(category text, subtype text, cargo_scope text, forms text[]) ON COMMIT DROP;
INSERT INTO trailer_review_seed
SELECT 'curtainsider','standard',scope,ARRAY['palletized-goods','boxes-and-cartons','crates','bags-and-sacks','bulk-bags','drums-and-barrels','ibc-containers']
FROM unnest(ARRAY[
 'agricultural-supplies-crop-protection','basic-chemicals-acids','basic-chemicals-alkalis',
 'basic-chemicals-chemical-intermediates','basic-chemicals-industrial-salts',
 'cement-and-concrete-mortar','coal-and-solid-fuels-biomass-fuels',
 'fertilizers','glass-products-glass-fibre','glass-products-technical-glass',
 'household-products-cleaning-products','personal-care-products-cosmetics',
 'specialty-chemicals','plastics-and-polymers-pvc','rubber-products-natural-rubber',
 'forestry-and-timber-wood-residues','refined-petroleum-products-lubricants',
 'metal-ores-precious-metal-ores','non-ferrous-metals-nickel','non-ferrous-metals-zinc',
 'recyclable-materials-electronic-waste'
]) scope;
INSERT INTO trailer_review_seed VALUES
('curtainsider','standard','animal-feed-forage',ARRAY['bales']),
('curtainsider','standard','glass-products-flat-glass',ARRAY['crates']),
('curtainsider','standard','containers-and-transport-equipment-returnable-transport-equipment',ARRAY['bundles']),
('curtainsider','standard','electrical-equipment-cables',ARRAY['rolls-and-coils']),
('curtainsider','standard','aviation-equipment-ground-support-equipment',ARRAY['palletized-goods']),
('flatbed','standard','aviation-equipment-ground-support-equipment',ARRAY['bundles','individual-units','palletized-goods']),
('flatbed','standard','electrical-equipment-cables',ARRAY['rolls-and-coils']),
('flatbed','standard','fabricated-metal-products-wire-products',ARRAY['rolls-and-coils']),
('flatbed','standard','containers-and-transport-equipment-returnable-transport-equipment',ARRAY['bundles','individual-units']),
('drop-deck','standard','electrical-equipment-transformers',ARRAY['individual-units','oversized-units']),
('drop-deck','standard','railway-equipment-locomotives',ARRAY['crates','individual-units']),
('silo','industrial','cement-and-concrete-mortar',ARRAY['powder-bulk']),
('tipper','construction','iron-and-steel-pig-iron',ARRAY['loose-dry-bulk']),
('tipper','construction','industrial-waste-mining-waste',ARRAY['loose-dry-bulk']),
('tipper','construction','industrial-waste-manufacturing-residues',ARRAY['loose-dry-bulk']),
('tipper','construction','recyclable-materials-recovered-glass',ARRAY['loose-dry-bulk']),
('walking-floor','standard','industrial-waste-manufacturing-residues',ARRAY['loose-dry-bulk','bales','bags-and-sacks']),
('walking-floor','standard','municipal-waste-bulky-waste',ARRAY['bundles','individual-units']),
('walking-floor','standard','municipal-waste-mixed-household-waste',ARRAY['bags-and-sacks','loose-dry-bulk']),
('walking-floor','standard','municipal-waste-organic-waste',ARRAY['bundles','loose-dry-bulk']),
('walking-floor','standard','municipal-waste-street-cleaning-waste',ARRAY['bags-and-sacks','loose-dry-bulk']),
('liquid-tanker','chemical','industrial-minerals-salt',ARRAY['bulk-liquid']),
('liquid-tanker','chemical','fertilizers',ARRAY['bulk-liquid']),
('refrigerated','standard','pharmaceuticals',ARRAY['boxes-and-cartons','palletized-goods']),
('refrigerated','standard','laboratory-supplies-reagents',ARRAY['boxes-and-cartons','palletized-goods']);
-- Dry enclosed bodies can carry the same packaged goods; no oversize or open deck forms are inherited.
INSERT INTO trailer_review_seed SELECT 'dry-van',subtype,cargo_scope,ARRAY(SELECT unnest(forms) INTERSECT SELECT unnest(ARRAY['palletized-goods','boxes-and-cartons','crates','bags-and-sacks','bulk-bags','drums-and-barrels','ibc-containers','bales','individual-units'])) FROM trailer_review_seed WHERE category='curtainsider';
INSERT INTO trailer_review_seed SELECT 'drawbar',subtype,cargo_scope,forms FROM trailer_review_seed WHERE category='curtainsider';
INSERT INTO trailer_review_seed SELECT 'low-loader',subtype,cargo_scope,forms FROM trailer_review_seed WHERE category='drop-deck';
DO $$ BEGIN
 IF EXISTS(SELECT 1 FROM trailer_review_seed r WHERE NOT EXISTS(SELECT 1 FROM tractopia.cargo_subcategories s WHERE s.code=r.cargo_scope OR s.category_code=r.cargo_scope)) THEN RAISE EXCEPTION 'Unknown review cargo scope'; END IF;
 IF EXISTS(SELECT 1 FROM trailer_review_seed r CROSS JOIN LATERAL unnest(r.forms) f(code) WHERE NOT EXISTS(SELECT 1 FROM tractopia.cargo_transport_forms t WHERE t.code=f.code)) THEN RAISE EXCEPTION 'Unknown review transport form'; END IF;
END $$;
INSERT INTO tractopia.trailer_cargo_compatibility
SELECT DISTINCT r.category,r.subtype,s.code,f.code
FROM trailer_review_seed r JOIN tractopia.cargo_subcategories s ON s.code=r.cargo_scope OR s.category_code=r.cargo_scope
JOIN tractopia.cargo_transport_forms f ON f.code=ANY(r.forms)
WHERE EXISTS(SELECT 1 FROM tractopia.cargo_items i JOIN tractopia.cargo_item_transport_forms m ON m.cargo_item_id=i.id WHERE i.subcategory_code=s.code AND m.transport_form_code=f.code)
ON CONFLICT DO NOTHING;
INSERT INTO tractopia.schema_migrations(version) VALUES ('0049_trailer_cargo_review');
SAVEPOINT trailer_regression;
DO $$
DECLARE fuel text; food text; reefer text; dry text; tipper text; chassis text; future_model text; own_model text; foreign_model text; test_company bigint; test_player bigint; asset bigint; fit_cargo text; silo_food text; silo_ind text; dry_cargo text;
BEGIN
 IF (SELECT count(*) FROM tractopia.trailer_categories)<>15 OR (SELECT count(*) FROM tractopia.trailer_models)<>300 OR (SELECT count(*) FROM tractopia.trailer_models WHERE world_id='eu')<>150 OR (SELECT count(*) FROM tractopia.trailer_models WHERE world_id='na')<>150 THEN RAISE EXCEPTION 'Catalogue count'; END IF;
 IF (SELECT count(*) FROM tractopia.cargo_items)<>3110 OR (SELECT count(*) FROM tractopia.cargo_item_transport_forms)<>7480 OR (SELECT count(*) FROM tractopia.cargo_transport_forms)<>20 THEN RAISE EXCEPTION 'Cargo baseline changed'; END IF;
 IF EXISTS(SELECT 1 FROM tractopia.trailer_models m WHERE NOT EXISTS(SELECT 1 FROM tractopia.trailer_cargo_compatibility r WHERE r.category_code=m.category_code AND r.subtype=m.subtype)) THEN RAISE EXCEPTION 'Profile missing'; END IF;
 SELECT code INTO STRICT fuel FROM tractopia.trailer_models WHERE world_id='eu' AND category_code='liquid-tanker' AND subtype='fuel' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT food FROM tractopia.trailer_models WHERE world_id='eu' AND category_code='liquid-tanker' AND subtype='food' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT reefer FROM tractopia.trailer_models WHERE world_id='eu' AND category_code='refrigerated' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT dry FROM tractopia.trailer_models WHERE world_id='eu' AND category_code='dry-van' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT tipper FROM tractopia.trailer_models WHERE world_id='eu' AND category_code='tipper' AND subtype='construction' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT chassis FROM tractopia.trailer_models WHERE world_id='eu' AND category_code='container-chassis' AND subtype='iso-20' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT future_model FROM tractopia.trailer_models WHERE available_from_year>2000 ORDER BY code LIMIT 1;
 SELECT code INTO STRICT silo_food FROM tractopia.trailer_models WHERE world_id='eu' AND category_code='silo' AND subtype='food' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT silo_ind FROM tractopia.trailer_models WHERE world_id='eu' AND category_code='silo' AND subtype='industrial' ORDER BY code LIMIT 1;
 SELECT i.code INTO STRICT fit_cargo FROM tractopia.trailer_models t JOIN tractopia.trailer_cargo_compatibility r ON r.category_code=t.category_code AND r.subtype=t.subtype JOIN tractopia.cargo_items i ON i.subcategory_code=r.subcategory_code JOIN tractopia.cargo_item_transport_forms m ON m.cargo_item_id=i.id AND m.transport_form_code=r.transport_form_code WHERE t.code=future_model AND m.transport_form_code='oversized-units' ORDER BY i.code LIMIT 1;
 SELECT i.code INTO STRICT dry_cargo FROM tractopia.cargo_items i JOIN tractopia.cargo_item_transport_forms m ON i.id=m.cargo_item_id JOIN tractopia.trailer_cargo_compatibility r ON r.subcategory_code=i.subcategory_code AND r.transport_form_code=m.transport_form_code WHERE r.category_code='dry-van' AND m.transport_form_code='palletized-goods' ORDER BY i.code LIMIT 1;
 IF NOT tractopia.trailer_can_carry(fuel,'energy-automotive-diesel','bulk-liquid',10,12,2000) OR tractopia.trailer_can_carry(food,'energy-automotive-diesel','bulk-liquid',10,12,2000) THEN RAISE EXCEPTION 'Fuel and food separation'; END IF;
 IF NOT tractopia.trailer_can_carry(food,'food-still-mineral-water','bulk-liquid',10,10,2000) AND NOT tractopia.trailer_can_carry(food,'food-fruit-wine','bulk-liquid',10,10,2000) THEN RAISE EXCEPTION 'Food tanker positive'; END IF;
 IF NOT tractopia.trailer_can_carry(dry,dry_cargo,'palletized-goods',5,10,2000) THEN RAISE EXCEPTION 'Dry cargo'; END IF;
 IF tractopia.trailer_can_carry(dry,dry_cargo,'palletized-goods',100,10,2000) OR tractopia.trailer_can_carry(dry,dry_cargo,'palletized-goods',5,999,2000) OR tractopia.trailer_can_carry(dry,dry_cargo,'palletized-goods',0,10,2000) OR tractopia.trailer_can_carry(dry,dry_cargo,'palletized-goods',NULL,10,2000) THEN RAISE EXCEPTION 'Invalid capacity accepted'; END IF;
 IF NOT tractopia.trailer_can_carry(silo_ind,'construction-portland-cement','powder-bulk',10,10,2000) OR tractopia.trailer_can_carry(silo_food,'construction-portland-cement','powder-bulk',10,10,2000) THEN RAISE EXCEPTION 'Silo separation'; END IF;
 IF NOT tractopia.trailer_can_carry(chassis,'logistics-empty-standard-dry-freight-containers','freight-containers',3,1,2000,20) OR tractopia.trailer_can_carry(chassis,'logistics-empty-standard-dry-freight-containers','freight-containers',3,1,2000,40) OR tractopia.trailer_can_carry(chassis,'logistics-empty-standard-dry-freight-containers','freight-containers',3,1,2000) THEN RAISE EXCEPTION 'Container fit'; END IF;
 IF tractopia.trailer_can_carry(future_model,fit_cargo,'oversized-units',1,1,2000) OR NOT tractopia.trailer_can_carry(future_model,fit_cargo,'oversized-units',1,1,2050) THEN RAISE EXCEPTION 'Future availability'; END IF;
 IF EXISTS(SELECT 1 FROM tractopia.trailer_cargo_compatibility r JOIN tractopia.cargo_subcategories s ON s.code=r.subcategory_code WHERE r.category_code IN ('dry-van','curtainsider','drawbar') AND s.category_code='frozen-food') OR NOT EXISTS(SELECT 1 FROM tractopia.trailer_cargo_compatibility r JOIN tractopia.cargo_subcategories s ON s.code=r.subcategory_code WHERE r.category_code='refrigerated' AND s.category_code='frozen-food') THEN RAISE EXCEPTION 'Frozen cargo separation'; END IF;
 IF EXISTS(SELECT 1 FROM tractopia.trailer_cargo_compatibility WHERE transport_form_code IN ('compressed-gas','liquefied-gas')) OR EXISTS(SELECT 1 FROM tractopia.trailer_cargo_compatibility WHERE subcategory_code='cement-and-concrete-ready-mix-concrete') THEN RAISE EXCEPTION 'Unsupported special cargo'; END IF;
 SELECT code INTO STRICT own_model FROM tractopia.trailer_models WHERE world_id='eu' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT foreign_model FROM tractopia.trailer_models WHERE world_id='na' ORDER BY code LIMIT 1;
 INSERT INTO tractopia.players(username,role) VALUES ('car0065-regression-'||txid_current(),'player') RETURNING id INTO test_player;
 INSERT INTO tractopia.companies(world_id,name,headquarters,owner_id) VALUES('eu','CAR0065 test','Hamburg',test_player) RETURNING id INTO test_company;
 INSERT INTO tractopia.company_trailers(company_id,world_id,model_code) VALUES(test_company,'eu',own_model) RETURNING id INTO asset;
 IF NOT EXISTS(SELECT 1 FROM tractopia.company_trailers WHERE id=asset AND condition_pct=100 AND distance_km=0) THEN RAISE EXCEPTION 'Default condition'; END IF;
 BEGIN INSERT INTO tractopia.company_trailers(company_id,world_id,model_code) VALUES(test_company,'eu',foreign_model); RAISE EXCEPTION 'Foreign model accepted'; EXCEPTION WHEN foreign_key_violation THEN NULL; END;
 BEGIN INSERT INTO tractopia.company_trailers(company_id,world_id,model_code) VALUES(test_company,'na',foreign_model); RAISE EXCEPTION 'Foreign company accepted'; EXCEPTION WHEN foreign_key_violation THEN NULL; END;
 BEGIN UPDATE tractopia.company_trailers SET condition_pct=101 WHERE id=asset; RAISE EXCEPTION 'Invalid condition accepted'; EXCEPTION WHEN check_violation THEN NULL; END;
 IF has_table_privilege('tractopia_local_api','tractopia.company_trailers','INSERT') OR has_table_privilege('tractopia_local_api','tractopia.company_trailers','SELECT') OR has_table_privilege('tractopia_local_api','tractopia.cargo_items','SELECT') THEN RAISE EXCEPTION 'Unapproved access'; END IF;
 IF NOT has_table_privilege('tractopia_local_api','tractopia.trailer_models','SELECT') THEN RAISE EXCEPTION 'Catalogue read missing'; END IF;
 RAISE NOTICE 'PASS CAR-006.5: counts, shared rules, tanker/silo separation, capacities, container fit, historical gates, ownership and permissions';
END $$;
DO $$
DECLARE n integer; dry text; cold text; flat text; chem text; fuel text; construction text;
BEGIN
 IF (SELECT count(*) FROM tractopia.trailer_models)<>300 OR (SELECT count(*) FROM tractopia.trailer_categories)<>15 THEN RAISE EXCEPTION 'Trailer catalogue changed'; END IF;
 IF (SELECT count(*) FROM tractopia.cargo_items)<>3110 OR (SELECT count(*) FROM tractopia.cargo_item_transport_forms)<>7480 OR (SELECT count(*) FROM tractopia.cargo_transport_forms)<>20 THEN RAISE EXCEPTION 'Cargo baseline changed'; END IF;
 CREATE TEMP TABLE expected_trailer_review_deferred(code text PRIMARY KEY) ON COMMIT DROP;
 INSERT INTO expected_trailer_review_deferred VALUES
('agri-fish-fingerlings'),
('construction-asphalt-concrete-mix'),
('construction-fibre-reinforced-concrete-mix'),
('construction-heavyweight-concrete-mix'),
('construction-lightweight-concrete-mix'),
('construction-pervious-concrete-mix'),
('construction-ready-mix-structural-concrete'),
('construction-self-compacting-concrete'),
('construction-shotcrete-mix'),
('energy-argon'),
('energy-automotive-lpg'),
('energy-biomethane'),
('energy-butane'),
('energy-compressed-carbon-dioxide'),
('energy-compressed-hydrogen'),
('energy-compressed-natural-gas'),
('energy-compressed-nitrogen'),
('energy-compressed-oxygen'),
('energy-diluted-bitumen'),
('energy-dry-ice'),
('energy-ethylene'),
('energy-ethylene-oxide'),
('energy-extra-heavy-crude-oil'),
('energy-field-condensate'),
('energy-food-grade-carbon-dioxide'),
('energy-food-grade-nitrogen'),
('energy-heavy-sour-crude-oil'),
('energy-heavy-sweet-crude-oil'),
('energy-heavy-synthetic-crude-oil'),
('energy-helium'),
('energy-high-purity-hydrogen'),
('energy-high-purity-nitrogen'),
('energy-high-purity-oxygen'),
('energy-industrial-lpg'),
('energy-isobutane'),
('energy-krypton'),
('energy-light-sour-crude-oil'),
('energy-light-sweet-crude-oil'),
('energy-liquefied-natural-gas'),
('energy-liquid-argon'),
('energy-liquid-carbon-dioxide'),
('energy-liquid-helium'),
('energy-liquid-hydrogen'),
('energy-liquid-nitrogen'),
('energy-liquid-oxygen'),
('energy-medical-oxygen'),
('energy-medium-sour-crude-oil'),
('energy-medium-sweet-crude-oil'),
('energy-natural-gas-condensate'),
('energy-neon'),
('energy-nitrous-oxide'),
('energy-plant-condensate'),
('energy-propane'),
('energy-propylene'),
('energy-refrigerant-gas-blends'),
('energy-stabilized-condensate'),
('energy-sulfur-hexafluoride'),
('energy-synthetic-light-crude-oil'),
('energy-xenon'),
('mining-lignite-dust'),
('mining-pulverized-coal'),
('waste-asbestos-containing-demolition-waste'),
('waste-ceramic-production-sludge'),
('waste-contaminated-chemical-packaging'),
('waste-contaminated-industrial-filter-media'),
('waste-contaminated-medical-dressings'),
('waste-expired-pharmaceutical-waste'),
('waste-food-factory-wastewater-sludge'),
('waste-food-processing-residues'),
('waste-household-food-waste'),
('waste-infectious-clinical-waste'),
('waste-municipal-composting-feedstock'),
('waste-municipal-drain-cleaning-residues'),
('waste-nonhazardous-industrial-treatment-sludge'),
('waste-nonhazardous-mineral-tailings'),
('waste-oil-contaminated-absorbents'),
('waste-paper-mill-sludge'),
('waste-restaurant-food-waste'),
('waste-spent-alkaline-batteries'),
('waste-spent-industrial-solvents'),
('waste-spent-lead-acid-batteries'),
('waste-spent-lithium-ion-batteries'),
('waste-spent-nickel-cadmium-batteries'),
('waste-stone-cutting-sludge'),
('waste-supermarket-spoiled-produce'),
('waste-textile-factory-wastewater-sludge'),
('waste-used-medical-sharps'),
('waste-waste-industrial-acids'),
('waste-waste-industrial-alkalis'),
('waste-waste-laboratory-chemicals'),
('waste-waste-mineral-insulation');
 CREATE TEMP TABLE actual_trailer_review_deferred ON COMMIT DROP AS
 SELECT i.code FROM tractopia.cargo_items i WHERE NOT EXISTS(
  SELECT 1 FROM tractopia.cargo_item_transport_forms m JOIN tractopia.trailer_cargo_compatibility r
  ON r.subcategory_code=i.subcategory_code AND r.transport_form_code=m.transport_form_code WHERE m.cargo_item_id=i.id
 );
 IF (SELECT count(*) FROM actual_trailer_review_deferred)<>91 OR EXISTS(SELECT code FROM actual_trailer_review_deferred EXCEPT SELECT code FROM expected_trailer_review_deferred) OR EXISTS(SELECT code FROM expected_trailer_review_deferred EXCEPT SELECT code FROM actual_trailer_review_deferred) THEN RAISE EXCEPTION 'Reviewed cargo coverage mismatch'; END IF;
 IF EXISTS(SELECT 1 FROM tractopia.trailer_cargo_compatibility r LEFT JOIN tractopia.trailer_models t ON t.category_code=r.category_code AND t.subtype=r.subtype WHERE t.code IS NULL) THEN RAISE EXCEPTION 'Unknown trailer profile'; END IF;
 IF EXISTS(SELECT 1 FROM tractopia.trailer_cargo_compatibility WHERE transport_form_code IN ('compressed-gas','liquefied-gas')) THEN RAISE EXCEPTION 'Gas unexpectedly enabled'; END IF;
 SELECT code INTO STRICT dry FROM tractopia.trailer_models WHERE world_id='eu' AND category_code='dry-van' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT cold FROM tractopia.trailer_models WHERE world_id='eu' AND category_code='refrigerated' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT flat FROM tractopia.trailer_models WHERE world_id='eu' AND category_code='flatbed' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT chem FROM tractopia.trailer_models WHERE world_id='eu' AND category_code='liquid-tanker' AND subtype='chemical' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT fuel FROM tractopia.trailer_models WHERE world_id='eu' AND category_code='liquid-tanker' AND subtype='fuel' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT construction FROM tractopia.trailer_models WHERE world_id='eu' AND category_code='tipper' AND subtype='construction' ORDER BY code LIMIT 1;
 -- Representative checks beyond the exact all-items coverage comparison.
 IF NOT tractopia.trailer_can_carry(dry,'energy-npk-granular-fertilizer','bags-and-sacks',5,5,2000) THEN RAISE EXCEPTION 'Packaged fertilizer'; END IF;
 IF NOT tractopia.trailer_can_carry(cold,'medical-influenza-vaccines','boxes-and-cartons',1,1,2000) OR tractopia.trailer_can_carry(dry,'medical-influenza-vaccines','boxes-and-cartons',1,1,2000) THEN RAISE EXCEPTION 'Temperature controlled game profile'; END IF;
 IF NOT tractopia.trailer_can_carry(flat,'industrial-low-voltage-power-cables','rolls-and-coils',1,1,2000) THEN RAISE EXCEPTION 'Cable coils'; END IF;
 IF NOT tractopia.trailer_can_carry(chem,'energy-npk-liquid-fertilizer','bulk-liquid',5,5,2000) OR tractopia.trailer_can_carry(fuel,'energy-npk-liquid-fertilizer','bulk-liquid',5,5,2000) THEN RAISE EXCEPTION 'Liquid fertilizer tanker profile'; END IF;
 IF NOT tractopia.trailer_can_carry(construction,'waste-recovered-flat-glass','loose-dry-bulk',5,5,2000) THEN RAISE EXCEPTION 'Dry recycling'; END IF;
 IF tractopia.trailer_can_carry(chem,'construction-ready-mix-structural-concrete','bulk-liquid',5,5,2000) OR tractopia.trailer_can_carry(fuel,'energy-automotive-lpg','liquefied-gas',5,5,2000) THEN RAISE EXCEPTION 'Special trailers must remain unavailable'; END IF;
 RAISE NOTICE 'PASS CAR-006.5 cargo review: 3019 approved items, 91 explicitly deferred, exact set verified';
END $$;
ROLLBACK TO SAVEPOINT trailer_regression;
COMMIT;
