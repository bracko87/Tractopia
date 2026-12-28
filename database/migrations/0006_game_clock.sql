BEGIN;
ALTER TABLE tractopia.game_clocks ADD COLUMN speed integer NOT NULL DEFAULT 1 CHECK(speed BETWEEN 1 AND 1440);
ALTER TABLE tractopia.game_clocks ADD COLUMN updated_at timestamptz NOT NULL DEFAULT now();
CREATE FUNCTION tractopia.advance_clock(p_world text,p_real_seconds integer) RETURNS timestamp LANGUAGE plpgsql SET search_path=pg_catalog,tractopia AS $$
DECLARE result timestamp;
BEGIN
 IF p_real_seconds IS NULL OR p_real_seconds NOT BETWEEN 1 AND 60 THEN RAISE EXCEPTION 'Invalid tick interval'; END IF;
 UPDATE tractopia.game_clocks SET game_time=game_time+make_interval(secs=>CASE WHEN paused THEN 0 ELSE p_real_seconds*speed END),updated_at=CASE WHEN paused THEN updated_at ELSE now() END WHERE world_id=p_world RETURNING game_time INTO result;
 IF NOT FOUND THEN RAISE EXCEPTION 'Unknown world'; END IF;
 RETURN result;
END $$;
REVOKE ALL ON FUNCTION tractopia.advance_clock(text,integer) FROM PUBLIC;
INSERT INTO tractopia.schema_migrations(version) VALUES ('0006_game_clock');
COMMIT;
