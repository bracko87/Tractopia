BEGIN;
DO $$
DECLARE e timestamp; n timestamp; advanced timestamp;
BEGIN
 SELECT game_time INTO e FROM tractopia.game_clocks WHERE world_id='eu';
 SELECT game_time INTO n FROM tractopia.game_clocks WHERE world_id='na';
 UPDATE tractopia.game_clocks SET paused=true,last_tick_at=clock_timestamp()-interval '30 seconds';
 PERFORM tractopia.process_clocks();
 IF EXISTS(SELECT 1 FROM tractopia.game_clocks WHERE (world_id='eu' AND game_time<>e) OR (world_id='na' AND game_time<>n)) THEN RAISE EXCEPTION 'Paused clock changed'; END IF;
 UPDATE tractopia.game_clocks SET paused=false,speed=60,last_tick_at=clock_timestamp()-interval '30 seconds' WHERE world_id='eu';
 PERFORM tractopia.process_clocks();
 SELECT game_time INTO advanced FROM tractopia.game_clocks WHERE world_id='eu';
 IF advanced<>e+interval '10 minutes' THEN RAISE EXCEPTION 'Recovery bound failed'; END IF;
 IF tractopia.process_clocks()<>0 THEN RAISE EXCEPTION 'Duplicate tick accepted'; END IF;
 IF (SELECT game_time FROM tractopia.game_clocks WHERE world_id='na')<>n THEN RAISE EXCEPTION 'World isolation failed'; END IF;
 RAISE NOTICE 'PASS: processor pause, duplicate protection, bounded recovery and isolation';
END $$;
ROLLBACK;
