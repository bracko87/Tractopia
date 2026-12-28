BEGIN;
CREATE SCHEMA IF NOT EXISTS tractopia;
CREATE TABLE IF NOT EXISTS tractopia.worlds (
 id text PRIMARY KEY,
 name text NOT NULL,
 currency char(3) NOT NULL,
 CONSTRAINT world_identity CHECK ((id='eu' AND currency='EUR') OR (id='na' AND currency='USD'))
);
INSERT INTO tractopia.worlds(id,name,currency) VALUES ('eu','Europe','EUR'),('na','North America','USD') ON CONFLICT(id) DO NOTHING;
CREATE TABLE IF NOT EXISTS tractopia.game_clocks (
 world_id text PRIMARY KEY REFERENCES tractopia.worlds(id),
 game_time timestamp without time zone NOT NULL DEFAULT '2000-01-01 08:00:00',
 paused boolean NOT NULL DEFAULT true
);
INSERT INTO tractopia.game_clocks(world_id) SELECT id FROM tractopia.worlds ON CONFLICT DO NOTHING;
CREATE TABLE IF NOT EXISTS tractopia.schema_migrations(version text PRIMARY KEY, applied_at timestamptz NOT NULL DEFAULT now());
INSERT INTO tractopia.schema_migrations(version) VALUES ('0001_foundation') ON CONFLICT DO NOTHING;
COMMIT;
