BEGIN;
DO $$ BEGIN
 IF (SELECT count(*) FROM tractopia.cargo_items i JOIN tractopia.cargo_subcategories s ON s.code=i.subcategory_code JOIN tractopia.cargo_categories c ON c.code=s.category_code WHERE c.sector_code='agriculture')<>352 THEN RAISE EXCEPTION 'Incorrect agriculture item count'; END IF;
 IF (SELECT count(DISTINCT i.subcategory_code) FROM tractopia.cargo_items i JOIN tractopia.cargo_subcategories s ON s.code=i.subcategory_code JOIN tractopia.cargo_categories c ON c.code=s.category_code WHERE c.sector_code='agriculture')<>43 THEN RAISE EXCEPTION 'Incomplete agriculture coverage'; END IF;
 IF EXISTS(SELECT lower(name) FROM tractopia.cargo_items GROUP BY lower(name) HAVING count(*)>1) THEN RAISE EXCEPTION 'Duplicate cargo name'; END IF;
 RAISE NOTICE 'PASS: 352 agriculture cargo items across 43 subcategories';
END $$;
ROLLBACK;
SELECT c.name,count(i.id) AS items FROM tractopia.cargo_categories c JOIN tractopia.cargo_subcategories s ON s.category_code=c.code JOIN tractopia.cargo_items i ON i.subcategory_code=s.code WHERE c.sector_code='agriculture' GROUP BY c.name ORDER BY c.name;
