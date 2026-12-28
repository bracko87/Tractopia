BEGIN;
GRANT INSERT(world_id,name,headquarters) ON tractopia.companies TO tractopia_local_api;
GRANT USAGE ON SEQUENCE tractopia.companies_id_seq TO tractopia_local_api;
INSERT INTO tractopia.schema_migrations(version) VALUES ('0004_company_create') ON CONFLICT DO NOTHING;
COMMIT;
