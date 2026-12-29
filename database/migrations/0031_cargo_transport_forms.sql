BEGIN;
CREATE TABLE tractopia.cargo_transport_forms (
 code text PRIMARY KEY CHECK(code ~ '^[a-z][a-z0-9-]*$'),
 name text NOT NULL UNIQUE CHECK(btrim(name)<>'')
);
CREATE TABLE tractopia.cargo_item_transport_forms (
 cargo_item_id bigint NOT NULL REFERENCES tractopia.cargo_items(id),
 transport_form_code text NOT NULL REFERENCES tractopia.cargo_transport_forms(code),
 PRIMARY KEY(cargo_item_id,transport_form_code)
);
CREATE INDEX cargo_item_transport_forms_form_idx ON tractopia.cargo_item_transport_forms(transport_form_code);
INSERT INTO tractopia.cargo_transport_forms(code,name) VALUES
('loose-dry-bulk','Loose dry bulk'),
('powder-bulk','Powder bulk'),
('bulk-liquid','Bulk liquid'),
('compressed-gas','Compressed gas'),
('liquefied-gas','Liquefied gas'),
('palletized-goods','Palletized goods'),
('boxes-and-cartons','Boxes and cartons'),
('bags-and-sacks','Bags and sacks'),
('bulk-bags','Bulk bags'),
('drums-and-barrels','Drums and barrels'),
('ibc-containers','IBC containers'),
('crates','Crates'),
('bales','Bales'),
('rolls-and-coils','Rolls and coils'),
('bundles','Bundles'),
('individual-units','Individual units'),
('wheeled-vehicles','Wheeled vehicles'),
('live-animals','Live animals'),
('freight-containers','Freight containers'),
('oversized-units','Oversized units');
DO $$ BEGIN
IF (SELECT count(*) FROM tractopia.cargo_transport_forms)<>20 OR (SELECT count(*) FROM tractopia.cargo_items)<>3110 THEN RAISE EXCEPTION 'Catalogue count mismatch'; END IF;
IF EXISTS (SELECT code FROM (VALUES ('loose-dry-bulk'),('powder-bulk'),('bulk-liquid'),('compressed-gas'),('liquefied-gas'),('palletized-goods'),('boxes-and-cartons'),('bags-and-sacks'),('bulk-bags'),('drums-and-barrels'),('ibc-containers'),('crates'),('bales'),('rolls-and-coils'),('bundles'),('individual-units'),('wheeled-vehicles'),('live-animals'),('freight-containers'),('oversized-units')) AS expected(code) EXCEPT SELECT code FROM tractopia.cargo_transport_forms) THEN RAISE EXCEPTION 'Missing approved form'; END IF;
END $$;
COMMIT;
