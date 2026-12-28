BEGIN;
CREATE FUNCTION tractopia.configure_clock(p_world text,p_paused boolean,p_speed integer) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,tractopia AS $$
BEGIN
 IF p_world IS NULL OR p_world NOT IN ('eu','na') OR p_paused IS NULL OR p_speed IS NULL OR p_speed NOT BETWEEN 1 AND 1440 THEN RAISE EXCEPTION 'Invalid clock configuration'; END IF;
 PERFORM pg_advisory_xact_lock(71234001);
 UPDATE tractopia.game_clocks SET paused=p_paused,speed=p_speed,last_tick_at=clock_timestamp(),updated_at=clock_timestamp() WHERE world_id=p_world;
 IF NOT FOUND THEN RAISE EXCEPTION 'Unknown world'; END IF;
END $$;
REVOKE ALL ON FUNCTION tractopia.configure_clock(text,boolean,integer) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION tractopia.configure_clock(text,boolean,integer) TO tractopia_local_api;
INSERT INTO tractopia.schema_migrations(version) VALUES ('0008_clock_controls');
COMMIT;
