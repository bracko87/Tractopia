BEGIN;
DO $$
DECLARE item_id bigint;
BEGIN
IF (SELECT count(*) FROM tractopia.cargo_transport_forms)<>20 OR (SELECT count(*) FROM tractopia.cargo_items)<>3110 THEN RAISE EXCEPTION 'Catalogue count mismatch'; END IF;
IF EXISTS (SELECT code FROM (VALUES ('loose-dry-bulk'),('powder-bulk'),('bulk-liquid'),('compressed-gas'),('liquefied-gas'),('palletized-goods'),('boxes-and-cartons'),('bags-and-sacks'),('bulk-bags'),('drums-and-barrels'),('ibc-containers'),('crates'),('bales'),('rolls-and-coils'),('bundles'),('individual-units'),('wheeled-vehicles'),('live-animals'),('freight-containers'),('oversized-units')) AS expected(code) EXCEPT SELECT code FROM tractopia.cargo_transport_forms) THEN RAISE EXCEPTION 'Missing approved form'; END IF;
IF EXISTS(SELECT 1 FROM tractopia.cargo_item_transport_forms) THEN RAISE EXCEPTION 'Foundation must start without assignments'; END IF;
SELECT id INTO STRICT item_id FROM tractopia.cargo_items WHERE id=(SELECT min(id) FROM tractopia.cargo_items);
INSERT INTO tractopia.cargo_item_transport_forms VALUES(item_id,'loose-dry-bulk'),(item_id,'bags-and-sacks');
IF (SELECT count(*) FROM tractopia.cargo_item_transport_forms WHERE cargo_item_id=item_id)<>2 THEN RAISE EXCEPTION 'Multiple forms failed'; END IF;
BEGIN
 INSERT INTO tractopia.cargo_item_transport_forms VALUES(item_id,'loose-dry-bulk');
 RAISE EXCEPTION 'Duplicate mapping accepted';
EXCEPTION WHEN unique_violation THEN NULL;
END;
BEGIN
 INSERT INTO tractopia.cargo_item_transport_forms VALUES(item_id,'nonexistent-form');
 RAISE EXCEPTION 'Invalid form accepted';
EXCEPTION WHEN foreign_key_violation THEN NULL;
END;
BEGIN
 INSERT INTO tractopia.cargo_item_transport_forms VALUES(-1,'loose-dry-bulk');
 RAISE EXCEPTION 'Invalid cargo accepted';
EXCEPTION WHEN foreign_key_violation THEN NULL;
END;
RAISE NOTICE 'PASS: 20 transport forms, 3110 cargo items preserved, multiple forms and relationship constraints';
END $$;
ROLLBACK;
SELECT count(*) AS persistent_assignments FROM tractopia.cargo_item_transport_forms;
