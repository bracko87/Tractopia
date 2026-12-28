BEGIN;
DO $$
DECLARE other_clock jsonb; rejected boolean:=false;
BEGIN
 SELECT to_jsonb(c) INTO other_clock FROM tractopia.game_clocks c WHERE world_id='na';
 PERFORM tractopia.configure_clock('eu',false,60);
 IF NOT EXISTS(SELECT 1 FROM tractopia.game_clocks WHERE world_id='eu' AND NOT paused AND speed=60) THEN RAISE EXCEPTION 'Resume failed'; END IF;
 PERFORM tractopia.configure_clock('eu',true,1);
 IF NOT EXISTS(SELECT 1 FROM tractopia.game_clocks WHERE world_id='eu' AND paused AND speed=1) THEN RAISE EXCEPTION 'Pause failed'; END IF;
 IF (SELECT to_jsonb(c) FROM tractopia.game_clocks c WHERE world_id='na') IS DISTINCT FROM other_clock THEN RAISE EXCEPTION 'World isolation failed'; END IF;
 BEGIN
 PERFORM tractopia.configure_clock('eu',false,0);
 EXCEPTION WHEN raise_exception THEN rejected:=true;
 END;
 IF NOT rejected THEN RAISE EXCEPTION 'Invalid speed accepted'; END IF;
 RAISE NOTICE 'PASS: resume, pause, speed validation and independent worlds';
END $$;
ROLLBACK;
