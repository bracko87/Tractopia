BEGIN;
LOCK TABLE tractopia.cargo_items,tractopia.cargo_item_transport_forms IN SHARE ROW EXCLUSIVE MODE;
DO $$ BEGIN IF (SELECT count(*) FROM tractopia.cargo_items)<>3110 OR (SELECT count(*) FROM tractopia.cargo_transport_forms)<>20 OR (SELECT count(*) FROM tractopia.cargo_sectors)<>12 OR (SELECT count(*) FROM tractopia.cargo_categories)<>70 OR (SELECT count(*) FROM tractopia.cargo_subcategories)<>338 OR (SELECT count(*) FROM tractopia.cargo_item_transport_forms)<>7465 OR (SELECT count(DISTINCT cargo_item_id) FROM tractopia.cargo_item_transport_forms)<>3110 THEN RAISE EXCEPTION 'Catalogue guard failed'; END IF; END $$;
CREATE TEMP TABLE additions(code text,form text,PRIMARY KEY(code,form)) ON COMMIT DROP;
INSERT INTO additions VALUES
('agri-livestock-bedding','loose-dry-bulk'),
('food-mead','bulk-liquid'),
('food-mead','drums-and-barrels'),
('food-fruit-wine','bulk-liquid'),
('food-fruit-wine','drums-and-barrels'),
('food-vermouth','bulk-liquid'),
('food-vermouth','drums-and-barrels'),
('mining-industrial-brine','drums-and-barrels'),
('mining-hot-rolled-steel-plates','palletized-goods'),
('mining-cold-rolled-steel-sheets','palletized-goods'),
('mining-galvanized-steel-sheets','palletized-goods'),
('mining-stainless-steel-sheets','palletized-goods'),
('mining-wear-resistant-steel-plates','palletized-goods'),
('energy-industrial-grease','boxes-and-cartons'),
('energy-hot-melt-adhesive','bags-and-sacks'),
('energy-commercial-laundry-detergent','palletized-goods'),
('energy-rubber-lining-panels','individual-units'),
('energy-rubber-profiles','bundles');
CREATE TEMP TABLE removals(LIKE additions INCLUDING ALL) ON COMMIT DROP;
INSERT INTO removals VALUES
('agri-canned-tuna','crates'),
('agri-canned-sardines','crates'),
('mining-wood-briquettes','loose-dry-bulk');
CREATE TEMP TABLE before_map ON COMMIT DROP AS SELECT * FROM tractopia.cargo_item_transport_forms;
CREATE TEMP TABLE before_ids ON COMMIT DROP AS SELECT id,code FROM tractopia.cargo_items;
DO $$ BEGIN IF (SELECT count(*) FROM removals a JOIN tractopia.cargo_items i ON i.code=a.code JOIN before_map m ON m.cargo_item_id=i.id AND m.transport_form_code=a.form)<>3 OR (SELECT count(*) FROM additions a JOIN tractopia.cargo_items i ON i.code=a.code)<>18 OR EXISTS (SELECT 1 FROM additions a JOIN tractopia.cargo_items i ON i.code=a.code JOIN before_map m ON m.cargo_item_id=i.id AND m.transport_form_code=a.form) THEN RAISE EXCEPTION 'Source mismatch or existing addition'; END IF; END $$;
DELETE FROM tractopia.cargo_item_transport_forms m USING removals a,tractopia.cargo_items i WHERE i.code=a.code AND m.cargo_item_id=i.id AND m.transport_form_code=a.form;
INSERT INTO tractopia.cargo_item_transport_forms(cargo_item_id,transport_form_code) SELECT i.id,a.form FROM additions a JOIN tractopia.cargo_items i ON i.code=a.code;
DO $$ BEGIN IF (SELECT count(*) FROM tractopia.cargo_items)<>3110 OR (SELECT count(*) FROM tractopia.cargo_transport_forms)<>20 OR (SELECT count(*) FROM tractopia.cargo_sectors)<>12 OR (SELECT count(*) FROM tractopia.cargo_categories)<>70 OR (SELECT count(*) FROM tractopia.cargo_subcategories)<>338 OR (SELECT count(*) FROM tractopia.cargo_item_transport_forms)<>7480 OR (SELECT count(DISTINCT cargo_item_id) FROM tractopia.cargo_item_transport_forms)<>3110 THEN RAISE EXCEPTION 'Catalogue guard failed'; END IF; END $$;
DO $$ BEGIN IF EXISTS(SELECT 1 FROM additions a LEFT JOIN tractopia.cargo_items i ON i.code=a.code LEFT JOIN tractopia.cargo_item_transport_forms m ON m.cargo_item_id=i.id AND m.transport_form_code=a.form WHERE m.cargo_item_id IS NULL) OR EXISTS(SELECT 1 FROM removals a JOIN tractopia.cargo_items i ON i.code=a.code JOIN tractopia.cargo_item_transport_forms m ON m.cargo_item_id=i.id AND m.transport_form_code=a.form) THEN RAISE EXCEPTION 'Correction mismatch'; END IF; END $$;
DO $$ BEGIN IF EXISTS(SELECT * FROM before_map EXCEPT SELECT * FROM tractopia.cargo_item_transport_forms EXCEPT SELECT i.id,a.form FROM removals a JOIN tractopia.cargo_items i ON i.code=a.code) OR EXISTS(SELECT * FROM tractopia.cargo_item_transport_forms EXCEPT SELECT * FROM before_map EXCEPT SELECT i.id,a.form FROM additions a JOIN tractopia.cargo_items i ON i.code=a.code) OR EXISTS(SELECT * FROM before_ids EXCEPT SELECT id,code FROM tractopia.cargo_items) THEN RAISE EXCEPTION 'Unintended changes'; END IF; END $$;
COMMIT;
