BEGIN;
ALTER TABLE tractopia.game_clocks ADD COLUMN last_tick_at timestamptz;
CREATE FUNCTION tractopia.process_clocks() RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,tractopia AS $$
DECLARE n integer; tick_at timestamptz;
BEGIN
 IF NOT pg_try_advisory_xact_lock(71234001) THEN RETURN 0; END IF;
 tick_at:=clock_timestamp();
 UPDATE tractopia.game_clocks SET
 game_time=game_time+make_interval(secs=>CASE WHEN paused OR last_tick_at IS NULL THEN 0 ELSE LEAST(10,GREATEST(0,floor(extract(epoch FROM tick_at-last_tick_at))))::integer*speed END),
 last_tick_at=tick_at,
 updated_at=CASE WHEN paused THEN updated_at ELSE tick_at END
 WHERE last_tick_at IS NULL OR last_tick_at<=tick_at-interval '5 seconds';
 GET DIAGNOSTICS n=ROW_COUNT;
 RETURN n;
END $$;
REVOKE ALL ON FUNCTION tractopia.process_clocks() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION tractopia.process_clocks() TO tractopia_local_api;
INSERT INTO tractopia.schema_migrations(version) VALUES ('0007_clock_processor');
COMMIT;
