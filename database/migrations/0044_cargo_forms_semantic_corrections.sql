BEGIN;
LOCK TABLE tractopia.cargo_items,tractopia.cargo_item_transport_forms IN SHARE ROW EXCLUSIVE MODE;
DO $$ BEGIN IF (SELECT count(*) FROM tractopia.cargo_items)<>3110 OR (SELECT count(*) FROM tractopia.cargo_transport_forms)<>20 OR (SELECT count(*) FROM tractopia.cargo_sectors)<>12 OR (SELECT count(*) FROM tractopia.cargo_categories)<>70 OR (SELECT count(*) FROM tractopia.cargo_subcategories)<>338 OR (SELECT count(*) FROM tractopia.cargo_item_transport_forms)<>7424 OR (SELECT count(DISTINCT cargo_item_id) FROM tractopia.cargo_item_transport_forms)<>3110 THEN RAISE EXCEPTION 'Catalogue guard failed'; END IF; END $$;
CREATE TEMP TABLE additions(code text,form text,PRIMARY KEY(code,form)) ON COMMIT DROP;
INSERT INTO additions VALUES
('construction-portland-cement','palletized-goods'),
('construction-portland-limestone-cement','palletized-goods'),
('construction-blast-furnace-cement','palletized-goods'),
('construction-pozzolanic-cement','palletized-goods'),
('construction-white-cement','palletized-goods'),
('construction-masonry-cement','palletized-goods'),
('construction-calcium-aluminate-cement','palletized-goods'),
('construction-rapid-hardening-cement','palletized-goods'),
('construction-masonry-mortar','palletized-goods'),
('construction-rendering-mortar','palletized-goods'),
('construction-repair-mortar','palletized-goods'),
('construction-grouting-mortar','palletized-goods'),
('construction-refractory-mortar','palletized-goods'),
('construction-dry-screed-mix','palletized-goods'),
('construction-self-levelling-screed','palletized-goods'),
('construction-waterproof-mortar','palletized-goods'),
('construction-gypsum-plaster','palletized-goods'),
('construction-concrete-vibrators','palletized-goods'),
('construction-concrete-power-trowels','palletized-goods'),
('construction-concrete-vibrators','boxes-and-cartons'),
('construction-concrete-power-trowels','crates'),
('transport-vehicle-floor-carpets','rolls-and-coils'),
('industrial-industrial-conveyor-systems','bundles'),
('industrial-industrial-robotic-arms','palletized-goods'),
('industrial-ethernet-cables','palletized-goods'),
('industrial-fibre-optic-cables','palletized-goods'),
('industrial-ethernet-cables','boxes-and-cartons'),
('industrial-fibre-optic-cables','boxes-and-cartons'),
('consumer-domestic-dishwashers','individual-units'),
('consumer-gas-cookers','individual-units'),
('consumer-electric-cookers','individual-units'),
('consumer-wine-coolers','individual-units'),
('consumer-foam-mattresses','boxes-and-cartons'),
('consumer-latex-mattresses','boxes-and-cartons'),
('consumer-floor-rugs','bundles'),
('paper-continuous-feed-printing-paper','rolls-and-coils'),
('paper-carbonless-copy-paper','rolls-and-coils'),
('paper-security-printing-paper','rolls-and-coils'),
('paper-printed-paper-bottle-labels','rolls-and-coils'),
('paper-printed-security-labels','rolls-and-coils'),
('paper-printed-shelf-price-labels','rolls-and-coils'),
('paper-paperboard-cores','boxes-and-cartons'),
('medical-hospital-bedside-tables','palletized-goods'),
('medical-surgical-operating-microscopes','palletized-goods'),
('medical-medical-ultrasound-scanners','individual-units'),
('waste-aluminium-beverage-can-scrap','bales'),
('waste-mixed-sorted-plastic-scrap','bales'),
('logistics-ordinary-letter-mail','bags-and-sacks'),
('logistics-outbound-postal-sorting-consignments','bags-and-sacks'),
('logistics-inbound-international-postal-dispatches','bags-and-sacks'),
('logistics-express-document-consignments','bundles');
CREATE TEMP TABLE removals(LIKE additions INCLUDING ALL) ON COMMIT DROP;
INSERT INTO removals VALUES
('logistics-oversized-industrial-turbine-assemblies','individual-units'),
('logistics-oversized-generator-assemblies','individual-units'),
('logistics-oversized-power-transformer-units','individual-units'),
('logistics-oversized-hydraulic-press-assemblies','individual-units'),
('logistics-oversized-mining-crusher-assemblies','individual-units'),
('logistics-oversized-tunnel-boring-machine-sections','individual-units'),
('logistics-oversized-industrial-compressor-assemblies','individual-units'),
('logistics-oversized-paper-mill-machine-sections','individual-units'),
('logistics-oversized-rolling-mill-assemblies','individual-units'),
('logistics-oversized-ship-propulsion-assemblies','individual-units');
CREATE TEMP TABLE before_map ON COMMIT DROP AS SELECT * FROM tractopia.cargo_item_transport_forms;
CREATE TEMP TABLE before_ids ON COMMIT DROP AS SELECT id,code FROM tractopia.cargo_items;
DO $$ BEGIN IF (SELECT count(*) FROM removals a JOIN tractopia.cargo_items i ON i.code=a.code JOIN before_map m ON m.cargo_item_id=i.id AND m.transport_form_code=a.form)<>10 OR (SELECT count(*) FROM additions a JOIN tractopia.cargo_items i ON i.code=a.code)<>51 THEN RAISE EXCEPTION 'Source mismatch'; END IF; END $$;
DELETE FROM tractopia.cargo_item_transport_forms m USING removals a,tractopia.cargo_items i WHERE i.code=a.code AND m.cargo_item_id=i.id AND m.transport_form_code=a.form;
INSERT INTO tractopia.cargo_item_transport_forms SELECT i.id,a.form FROM additions a JOIN tractopia.cargo_items i ON i.code=a.code;
DO $$ BEGIN IF (SELECT count(*) FROM tractopia.cargo_items)<>3110 OR (SELECT count(*) FROM tractopia.cargo_transport_forms)<>20 OR (SELECT count(*) FROM tractopia.cargo_sectors)<>12 OR (SELECT count(*) FROM tractopia.cargo_categories)<>70 OR (SELECT count(*) FROM tractopia.cargo_subcategories)<>338 OR (SELECT count(*) FROM tractopia.cargo_item_transport_forms)<>7465 OR (SELECT count(DISTINCT cargo_item_id) FROM tractopia.cargo_item_transport_forms)<>3110 THEN RAISE EXCEPTION 'Catalogue guard failed'; END IF; END $$;
DO $$ BEGIN IF EXISTS(SELECT 1 FROM additions a LEFT JOIN tractopia.cargo_items i ON i.code=a.code LEFT JOIN tractopia.cargo_item_transport_forms m ON m.cargo_item_id=i.id AND m.transport_form_code=a.form WHERE m.cargo_item_id IS NULL) OR EXISTS(SELECT 1 FROM removals a JOIN tractopia.cargo_items i ON i.code=a.code JOIN tractopia.cargo_item_transport_forms m ON m.cargo_item_id=i.id AND m.transport_form_code=a.form) THEN RAISE EXCEPTION 'Correction mismatch'; END IF; END $$;
DO $$ BEGIN IF EXISTS(SELECT * FROM before_map EXCEPT SELECT * FROM tractopia.cargo_item_transport_forms EXCEPT SELECT i.id,a.form FROM removals a JOIN tractopia.cargo_items i ON i.code=a.code) OR EXISTS(SELECT * FROM tractopia.cargo_item_transport_forms EXCEPT SELECT * FROM before_map EXCEPT SELECT i.id,a.form FROM additions a JOIN tractopia.cargo_items i ON i.code=a.code) OR EXISTS(SELECT * FROM before_ids EXCEPT SELECT id,code FROM tractopia.cargo_items) THEN RAISE EXCEPTION 'Unintended changes'; END IF; END $$;
COMMIT;
