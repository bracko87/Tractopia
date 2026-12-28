BEGIN;
CREATE TABLE tractopia.players (
 id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 username text NOT NULL UNIQUE,
 role text NOT NULL CHECK(role IN ('admin','player')),
 created_at timestamptz NOT NULL DEFAULT now()
);
INSERT INTO tractopia.players(username,role) VALUES ('local-admin','admin');
ALTER TABLE tractopia.companies ADD COLUMN owner_id bigint REFERENCES tractopia.players(id);
UPDATE tractopia.companies SET owner_id=(SELECT id FROM tractopia.players WHERE username='local-admin');
ALTER TABLE tractopia.companies ALTER COLUMN owner_id SET NOT NULL;
ALTER TABLE tractopia.companies DROP CONSTRAINT companies_world_id_key;
ALTER TABLE tractopia.companies ADD CONSTRAINT companies_owner_world_key UNIQUE(owner_id,world_id);
GRANT SELECT(id,username,role) ON tractopia.players TO tractopia_local_api;
GRANT INSERT(owner_id) ON tractopia.companies TO tractopia_local_api;
INSERT INTO tractopia.schema_migrations(version) VALUES ('0005_local_owner');
COMMIT;
