BEGIN;
DROP FUNCTION IF EXISTS tractopia.configure_clock(text,boolean,integer);
DROP FUNCTION IF EXISTS tractopia.advance_clock(text,integer);
DROP FUNCTION IF EXISTS tractopia.process_clocks();
CREATE VIEW tractopia.realtime_worlds AS SELECT id,name,currency,statement_timestamp() AS game_time FROM tractopia.worlds;
GRANT SELECT ON tractopia.realtime_worlds TO tractopia_local_api;
INSERT INTO tractopia.schema_migrations(version) VALUES ('0009_realtime_clock');
COMMIT;
