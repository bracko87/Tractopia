DO $$
BEGIN
 IF (SELECT count(*) FROM tractopia.realtime_worlds)<>2 OR (SELECT count(DISTINCT game_time) FROM tractopia.realtime_worlds)<>1 THEN RAISE EXCEPTION 'World clock mismatch'; END IF;
 IF EXISTS(SELECT 1 FROM tractopia.realtime_worlds WHERE abs(extract(epoch FROM game_time-clock_timestamp()))>5) THEN RAISE EXCEPTION 'Clock not real time'; END IF;
 IF to_regprocedure('tractopia.configure_clock(text,boolean,integer)') IS NOT NULL OR to_regprocedure('tractopia.advance_clock(text,integer)') IS NOT NULL OR to_regprocedure('tractopia.process_clocks()') IS NOT NULL THEN RAISE EXCEPTION 'Mutable clock function remains'; END IF;
 RAISE NOTICE 'PASS: shared UTC real time and no adjustable clock functions';
END $$;
