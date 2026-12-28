BEGIN;
DO $$ BEGIN IF NOT EXISTS (SELECT FROM pg_roles WHERE rolname='tractopia_local_api') THEN CREATE ROLE tractopia_local_api LOGIN; END IF; END $$;
GRANT CONNECT ON DATABASE tractopia_dev TO tractopia_local_api;
GRANT USAGE ON SCHEMA tractopia TO tractopia_local_api;
GRANT SELECT ON tractopia.worlds,tractopia.game_clocks TO tractopia_local_api;
INSERT INTO tractopia.schema_migrations(version) VALUES ('0002_local_reader') ON CONFLICT DO NOTHING;
COMMIT;
