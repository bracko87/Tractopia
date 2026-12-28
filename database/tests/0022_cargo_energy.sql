BEGIN;
DO $$ BEGIN
 IF (SELECT count(*) FROM tractopia.cargo_items i JOIN tractopia.cargo_subcategories s ON s.code=i.subcategory_code JOIN tractopia.cargo_categories c ON c.code=s.category_code WHERE c.sector_code='energy')<>335 THEN RAISE EXCEPTION 'Energy count mismatch'; END IF;
 IF (SELECT count(*) FROM tractopia.cargo_items i JOIN tractopia.cargo_subcategories s ON s.code=i.subcategory_code JOIN tractopia.cargo_categories c ON c.code=s.category_code WHERE c.sector_code='agriculture')<>352 OR (SELECT count(*) FROM tractopia.cargo_items i JOIN tractopia.cargo_subcategories s ON s.code=i.subcategory_code JOIN tractopia.cargo_categories c ON c.code=s.category_code WHERE c.sector_code='food')<>399 OR (SELECT count(*) FROM tractopia.cargo_items i JOIN tractopia.cargo_subcategories s ON s.code=i.subcategory_code JOIN tractopia.cargo_categories c ON c.code=s.category_code WHERE c.sector_code='mining')<>204 THEN RAISE EXCEPTION 'Prior sector count changed'; END IF;
 IF (SELECT count(DISTINCT i.subcategory_code) FROM tractopia.cargo_items i JOIN tractopia.cargo_subcategories s ON s.code=i.subcategory_code JOIN tractopia.cargo_categories c ON c.code=s.category_code WHERE c.sector_code='energy')<>38 THEN RAISE EXCEPTION 'Incomplete energy coverage'; END IF;
 IF EXISTS(SELECT lower(name) FROM tractopia.cargo_items GROUP BY lower(name) HAVING count(*)>1) THEN RAISE EXCEPTION 'Duplicate cargo name'; END IF;
 RAISE NOTICE 'PASS: 335 energy cargo items across 38 subcategories; 955 prior items preserved';
END $$;
ROLLBACK;
SELECT c.name,count(i.id) AS items FROM tractopia.cargo_categories c JOIN tractopia.cargo_subcategories s ON s.category_code=c.code JOIN tractopia.cargo_items i ON i.subcategory_code=s.code WHERE c.sector_code='energy' GROUP BY c.name ORDER BY c.name;
