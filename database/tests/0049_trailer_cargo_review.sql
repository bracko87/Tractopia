BEGIN;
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
ROLLBACK;
