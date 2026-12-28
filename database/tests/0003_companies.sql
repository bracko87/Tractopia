BEGIN;
DO $$
BEGIN
 IF EXISTS (SELECT 1 FROM tractopia.companies) THEN RAISE EXCEPTION 'Run initial fixture test before creating companies'; END IF;
 INSERT INTO tractopia.companies(world_id,name,headquarters) VALUES ('eu','Test Freight','Hamburg, Germany'),('na','Test Freight','Chicago, USA');
 IF (SELECT count(*) FROM tractopia.companies) <> 2 THEN RAISE EXCEPTION 'Company count mismatch'; END IF;
 BEGIN
 INSERT INTO tractopia.companies(world_id,name,headquarters) VALUES ('eu','Duplicate','Paris, France');
 RAISE EXCEPTION 'Duplicate world company accepted';
 EXCEPTION WHEN unique_violation THEN NULL;
 END;
 BEGIN
 INSERT INTO tractopia.companies(world_id,name,headquarters) VALUES ('invalid','Invalid world','Test city');
 RAISE EXCEPTION 'Invalid world accepted';
 EXCEPTION WHEN foreign_key_violation THEN NULL;
 END;
 RAISE NOTICE 'PASS: company persistence, independent worlds and duplicate prevention';
END $$;
ROLLBACK;
