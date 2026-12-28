BEGIN;
DO $$
DECLARE eu_before timestamp; na_before timestamp;
BEGIN
 SELECT game_time INTO eu_before FROM tractopia.game_clocks WHERE world_id='eu';
 SELECT game_time INTO na_before FROM tractopia.game_clocks WHERE world_id='na';
 UPDATE tractopia.game_clocks SET paused=true WHERE world_id='eu';
 IF tractopia.advance_clock('eu',10)<>eu_before THEN RAISE EXCEPTION 'Paused clock advanced'; END IF;
 UPDATE tractopia.game_clocks SET paused=false,speed=60 WHERE world_id='eu';
 IF tractopia.advance_clock('eu',10)<>eu_before+interval '10 minutes' THEN RAISE EXCEPTION 'Speed calculation failed'; END IF;
 IF (SELECT game_time FROM tractopia.game_clocks WHERE world_id='na')<>na_before THEN RAISE EXCEPTION 'World isolation failed'; END IF;
 BEGIN
 PERFORM tractopia.advance_clock('eu',0);
 RAISE EXCEPTION 'Invalid interval accepted' USING ERRCODE='XX000';
 EXCEPTION WHEN raise_exception THEN NULL;
 END;
 RAISE NOTICE 'PASS: paused clock, speed multiplier, world isolation and interval validation';
END $$;
ROLLBACK;
