BEGIN;
DO $$
BEGIN
 IF (SELECT count(*) FROM tractopia.cargo_sectors)<>12 OR (SELECT count(*) FROM tractopia.cargo_categories)<>70 THEN RAISE EXCEPTION 'Taxonomy counts incorrect'; END IF;
 IF EXISTS(SELECT 1 FROM tractopia.cargo_sectors s LEFT JOIN tractopia.cargo_categories c ON c.sector_code=s.code GROUP BY s.code HAVING count(c.code)=0) THEN RAISE EXCEPTION 'Empty sector'; END IF;
 BEGIN
 INSERT INTO tractopia.cargo_categories VALUES('test-invalid','missing-sector','Invalid sector');
 RAISE EXCEPTION 'Missing sector accepted';
 EXCEPTION WHEN foreign_key_violation THEN NULL; END;
 INSERT INTO tractopia.cargo_subcategories VALUES('test-cereal','cereals-and-grains','Test cereal');
 INSERT INTO tractopia.cargo_items(code,subcategory_code,name) VALUES('test-wheat','test-cereal','Test wheat');
 BEGIN
 INSERT INTO tractopia.cargo_items(code,subcategory_code,name) VALUES('test-wheat','test-cereal','Duplicate');
 RAISE EXCEPTION 'Duplicate item code accepted';
 EXCEPTION WHEN unique_violation THEN NULL; END;
 BEGIN
 INSERT INTO tractopia.cargo_items(code,subcategory_code,name) VALUES('test-invalid','missing-subcategory','Invalid item');
 RAISE EXCEPTION 'Missing subcategory accepted';
 EXCEPTION WHEN foreign_key_violation THEN NULL; END;
 RAISE NOTICE 'PASS: 12 sectors, 70 categories, complete hierarchy and unique cargo codes';
END $$;
ROLLBACK;
SELECT s.name,count(c.code) AS categories FROM tractopia.cargo_sectors s JOIN tractopia.cargo_categories c ON c.sector_code=s.code GROUP BY s.name ORDER BY s.name;
