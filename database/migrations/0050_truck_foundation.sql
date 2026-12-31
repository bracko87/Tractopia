BEGIN;
DO $$ BEGIN
 IF current_database()<>'tractopia_dev' OR (inet_server_addr() IS NOT NULL AND inet_server_addr() NOT IN ('127.0.0.1'::inet,'::1'::inet)) THEN RAISE EXCEPTION 'Local Tractopia database required'; END IF;
 IF NOT EXISTS(SELECT 1 FROM tractopia.schema_migrations WHERE version='0049_trailer_cargo_review') OR (SELECT count(*) FROM tractopia.trailer_models)<>300 OR (SELECT count(*) FROM tractopia.cargo_items)<>3110 OR (SELECT count(*) FROM tractopia.cargo_item_transport_forms)<>7480 THEN RAISE EXCEPTION 'Complete CAR-006.5 first'; END IF;
END $$;
CREATE TABLE tractopia.truck_families (
 code text PRIMARY KEY CHECK(code ~ '^[a-z][a-z0-9-]*$'),
 world_id text NOT NULL REFERENCES tractopia.worlds(id),
 manufacturer text NOT NULL CHECK(btrim(manufacturer)<>''),
 model_name text NOT NULL CHECK(btrim(model_name)<>''),
 production_status text NOT NULL CHECK(production_status IN ('current','used-only')),
 available_from_year integer NOT NULL CHECK(available_from_year BETWEEN 2000 AND 2026),
 verified_on date NOT NULL DEFAULT DATE '2026-12-31',
 market_source text NOT NULL CHECK(market_source LIKE 'https://%'),
 year_status_source text NOT NULL CHECK(year_status_source LIKE 'https://%'),
 UNIQUE(world_id,manufacturer,model_name), UNIQUE(code,world_id)
);
CREATE TABLE tractopia.truck_models (
 code text PRIMARY KEY CHECK(code ~ '^[a-z][a-z0-9-]*$'),
 family_code text NOT NULL,
 world_id text NOT NULL,
 truck_class text NOT NULL CHECK(truck_class IN ('light-rigid','medium-rigid','heavy-rigid','standard-tractor','long-distance-tractor','heavy-duty-tractor')),
 body_type text NOT NULL CHECK(body_type IN ('dry-box','refrigerated','industrial-flatbed','construction-tipper','recycling-body','none')),
 payload_t integer NOT NULL CHECK(payload_t BETWEEN 3 AND 80),
 capacity integer CHECK(capacity>0),
 trailer_payload_t integer CHECK(trailer_payload_t BETWEEN 3 AND 80),
 coupling text NOT NULL CHECK(coupling IN ('none','semi','drawbar')),
 reference_price integer NOT NULL CHECK(reference_price>0),
 durability integer NOT NULL CHECK(durability BETWEEN 1 AND 100),
 maintenance_factor numeric(4,2) NOT NULL CHECK(maintenance_factor>0),
 FOREIGN KEY(family_code,world_id) REFERENCES tractopia.truck_families(code,world_id),
 UNIQUE(code,world_id),
 CHECK(CASE truck_class WHEN 'light-rigid' THEN payload_t BETWEEN 3 AND 4
 WHEN 'medium-rigid' THEN payload_t BETWEEN 5 AND 8
 WHEN 'heavy-rigid' THEN payload_t BETWEEN 9 AND 15
 WHEN 'standard-tractor' THEN payload_t BETWEEN 20 AND 28
 WHEN 'long-distance-tractor' THEN payload_t BETWEEN 20 AND 30
 ELSE payload_t BETWEEN 30 AND 80 END),
 CHECK((truck_class LIKE '%-tractor' AND body_type='none' AND capacity IS NULL AND coupling='semi' AND trailer_payload_t=payload_t)
 OR (truck_class LIKE '%-rigid' AND body_type<>'none' AND capacity IS NOT NULL AND
 ((coupling='none' AND trailer_payload_t IS NULL) OR (truck_class='heavy-rigid' AND coupling='drawbar' AND trailer_payload_t IS NOT NULL))))
);
CREATE INDEX truck_models_market_idx ON tractopia.truck_models(world_id,truck_class,family_code);
CREATE TABLE tractopia.company_trucks (
 id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 company_id bigint NOT NULL, world_id text NOT NULL, model_code text NOT NULL,
 condition_pct numeric(5,2) NOT NULL DEFAULT 100 CHECK(condition_pct BETWEEN 0 AND 100),
 distance_km bigint NOT NULL DEFAULT 0 CHECK(distance_km>=0),
 purchased_at timestamptz NOT NULL DEFAULT now(),
 FOREIGN KEY(company_id,world_id) REFERENCES tractopia.companies(id,world_id),
 FOREIGN KEY(model_code,world_id) REFERENCES tractopia.truck_models(code,world_id)
);
CREATE INDEX company_trucks_company_idx ON tractopia.company_trucks(company_id);
CREATE TABLE tractopia.truck_body_cargo_compatibility (
 body_type text NOT NULL CHECK(body_type IN ('dry-box','refrigerated','industrial-flatbed','construction-tipper','recycling-body')),
 subcategory_code text NOT NULL REFERENCES tractopia.cargo_subcategories(code),
 transport_form_code text NOT NULL REFERENCES tractopia.cargo_transport_forms(code),
 PRIMARY KEY(body_type,subcategory_code,transport_form_code)
);
GRANT SELECT ON tractopia.truck_families,tractopia.truck_models TO tractopia_local_api;
INSERT INTO tractopia.schema_migrations(version) VALUES ('0050_truck_foundation');
COMMIT;
