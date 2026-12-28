BEGIN;
DO $$ BEGIN
 IF (SELECT count(*) FROM tractopia.cargo_subcategories)<>338 THEN RAISE EXCEPTION 'Incorrect count'; END IF;
 IF (SELECT count(DISTINCT category_code) FROM tractopia.cargo_subcategories)<>70 THEN RAISE EXCEPTION 'Incomplete coverage'; END IF;
 BEGIN
 INSERT INTO tractopia.cargo_subcategories VALUES('test-invalid','missing-category','Invalid');
 RAISE EXCEPTION 'Invalid category accepted';
 EXCEPTION WHEN foreign_key_violation THEN NULL; END;
 BEGIN
 INSERT INTO tractopia.cargo_subcategories SELECT 'test-duplicate',category_code,name FROM tractopia.cargo_subcategories LIMIT 1;
 RAISE EXCEPTION 'Duplicate name accepted';
 EXCEPTION WHEN unique_violation THEN NULL; END;
 RAISE NOTICE 'PASS: 338 subcategories across all 70 categories, foreign keys and uniqueness';
END $$;
ROLLBACK;
SELECT s.name,count(sc.code) AS subcategories FROM tractopia.cargo_sectors s JOIN tractopia.cargo_categories c ON c.sector_code=s.code JOIN tractopia.cargo_subcategories sc ON sc.category_code=c.code GROUP BY s.name ORDER BY s.name;
