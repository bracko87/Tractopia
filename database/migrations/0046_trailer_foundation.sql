BEGIN;
DO $$ BEGIN
 IF current_database() <> 'tractopia_dev' THEN RAISE EXCEPTION 'Local Tractopia database required'; END IF;
 IF (SELECT count(*) FROM tractopia.cargo_items)<>3110 OR (SELECT count(*) FROM tractopia.cargo_item_transport_forms)<>7480 OR (SELECT count(*) FROM tractopia.cargo_transport_forms)<>20 THEN RAISE EXCEPTION 'Complete CAR-005 first'; END IF;
END $$;
CREATE TABLE tractopia.trailer_categories (
 code text PRIMARY KEY CHECK(code ~ '^[a-z][a-z0-9-]*$'),
 name text NOT NULL UNIQUE,
 coupling text NOT NULL CHECK(coupling IN ('semi','drawbar')),
 capacity_unit text NOT NULL CHECK(capacity_unit IN ('m3','m','slots','vehicles','animals'))
);
INSERT INTO tractopia.trailer_categories VALUES
('curtainsider','Curtainsider','semi','m3'),('dry-van','Dry van','semi','m3'),
('refrigerated','Refrigerated','semi','m3'),('flatbed','Flatbed','semi','m'),
('drop-deck','Drop-deck','semi','m'),('low-loader','Low-loader','semi','m'),
('container-chassis','Container chassis','semi','slots'),('tipper','Tipper','semi','m3'),
('liquid-tanker','Liquid tanker','semi','m3'),('silo','Silo trailer','semi','m3'),
('walking-floor','Walking floor','semi','m3'),('logging','Logging trailer','semi','m'),
('livestock','Livestock trailer','semi','animals'),('car-transporter','Car transporter','semi','vehicles'),
('drawbar','Drawbar trailer','drawbar','m3');
CREATE TABLE tractopia.trailer_models (
 code text PRIMARY KEY CHECK(code ~ '^[a-z][a-z0-9-]*$'),
 world_id text NOT NULL REFERENCES tractopia.worlds(id),
 category_code text NOT NULL REFERENCES tractopia.trailer_categories(code),
 subtype text NOT NULL CHECK(subtype ~ '^[a-z][a-z0-9-]*$'),
 manufacturer text NOT NULL CHECK(btrim(manufacturer)<>''),
 model_name text NOT NULL CHECK(btrim(model_name)<>''),
 quality text NOT NULL CHECK(quality IN ('budget','standard','premium')),
 payload_t integer NOT NULL CHECK(payload_t BETWEEN 1 AND 100),
 capacity integer NOT NULL CHECK(capacity>0),
 purchase_price integer NOT NULL CHECK(purchase_price>0),
 durability integer NOT NULL CHECK(durability BETWEEN 1 AND 100),
 maintenance_factor numeric(4,2) NOT NULL CHECK(maintenance_factor>0),
 available_from_year integer NOT NULL CHECK(available_from_year>=2000),
 identity_kind text NOT NULL CHECK(identity_kind IN ('gameplay-configuration','documented-family')),
 UNIQUE(world_id,manufacturer,model_name),
 UNIQUE(code,world_id),
 CHECK(CASE category_code
   WHEN 'liquid-tanker' THEN subtype IN ('fuel','food','chemical','water','bitumen','waste')
   WHEN 'tipper' THEN subtype IN ('construction','agriculture','scrap')
   WHEN 'silo' THEN subtype IN ('food','industrial')
   WHEN 'container-chassis' THEN subtype IN ('iso-20','iso-40','flex')
   ELSE subtype='standard' END)
);
CREATE INDEX trailer_models_market_idx ON tractopia.trailer_models(world_id,category_code,available_from_year);
CREATE TABLE tractopia.trailer_cargo_compatibility (
 category_code text NOT NULL REFERENCES tractopia.trailer_categories(code),
 subtype text NOT NULL,
 subcategory_code text NOT NULL REFERENCES tractopia.cargo_subcategories(code),
 transport_form_code text NOT NULL REFERENCES tractopia.cargo_transport_forms(code),
 PRIMARY KEY(category_code,subtype,subcategory_code,transport_form_code)
);
ALTER TABLE tractopia.companies ADD CONSTRAINT companies_id_world_key UNIQUE(id,world_id);
CREATE TABLE tractopia.company_trailers (
 id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 company_id bigint NOT NULL,
 world_id text NOT NULL,
 model_code text NOT NULL,
 condition_pct numeric(5,2) NOT NULL DEFAULT 100 CHECK(condition_pct BETWEEN 0 AND 100),
 distance_km bigint NOT NULL DEFAULT 0 CHECK(distance_km>=0),
 purchased_at timestamptz NOT NULL DEFAULT now(),
 FOREIGN KEY(company_id,world_id) REFERENCES tractopia.companies(id,world_id),
 FOREIGN KEY(model_code,world_id) REFERENCES tractopia.trailer_models(code,world_id)
);
CREATE INDEX company_trailers_company_idx ON tractopia.company_trailers(company_id);
-- Catalogue read access only; no direct company asset writes or new background work.
GRANT SELECT ON tractopia.trailer_categories,tractopia.trailer_models TO tractopia_local_api;
INSERT INTO tractopia.schema_migrations(version) VALUES ('0046_trailer_foundation');
COMMIT;
