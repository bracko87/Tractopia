BEGIN;
CREATE TABLE IF NOT EXISTS tractopia.companies (
 id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 world_id text NOT NULL UNIQUE REFERENCES tractopia.worlds(id),
 name text NOT NULL CHECK (char_length(btrim(name)) BETWEEN 3 AND 50),
 headquarters text NOT NULL CHECK (char_length(btrim(headquarters)) BETWEEN 3 AND 120),
 created_at timestamptz NOT NULL DEFAULT now()
);
GRANT SELECT ON tractopia.companies TO tractopia_local_api;
INSERT INTO tractopia.schema_migrations(version) VALUES ('0003_companies') ON CONFLICT DO NOTHING;
COMMIT;
