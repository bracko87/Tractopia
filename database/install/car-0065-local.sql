-- Generated local-only atomic installer. Do not edit; use generator.
BEGIN;
DO $$ BEGIN IF current_database()<>'tractopia_dev' OR (inet_server_addr() IS NOT NULL AND inet_server_addr() NOT IN ('127.0.0.1'::inet,'::1'::inet)) THEN RAISE EXCEPTION 'Local Tractopia database required'; END IF; END $$;
-- 0046_trailer_foundation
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

-- 0047_trailer_catalogue
DO $$ BEGIN IF current_database()<>'tractopia_dev' THEN RAISE EXCEPTION 'Local only'; END IF; END $$;
INSERT INTO tractopia.trailer_models(code,world_id,category_code,subtype,manufacturer,model_name,quality,payload_t,capacity,purchase_price,durability,maintenance_factor,available_from_year,identity_kind) VALUES
('eu-curtainsider-01','eu','curtainsider','standard','Schmitz Cargobull','curtainsider / standard / compact / budget 01','budget',24,85,19800,70,1.2,2000,'gameplay-configuration'),
('eu-curtainsider-02','eu','curtainsider','standard','Krone','curtainsider / standard / compact / premium 02','premium',24,85,30900,95,0.8,2000,'gameplay-configuration'),
('eu-curtainsider-03','eu','curtainsider','standard','Kögel','curtainsider / standard / compact / standard 03','standard',24,85,24700,82,1,2000,'gameplay-configuration'),
('eu-curtainsider-04','eu','curtainsider','standard','Schmitz Cargobull','curtainsider / standard / regular / budget 04','budget',25,90,20800,70,1.2,2000,'gameplay-configuration'),
('eu-curtainsider-05','eu','curtainsider','standard','Krone','curtainsider / standard / regular / premium 05','premium',25,90,32500,95,0.8,2000,'gameplay-configuration'),
('eu-curtainsider-06','eu','curtainsider','standard','Kögel','curtainsider / standard / regular / standard 06','standard',25,90,26000,82,1,2000,'gameplay-configuration'),
('eu-curtainsider-07','eu','curtainsider','standard','Schmitz Cargobull','curtainsider / standard / large / budget 07','budget',26,95,21800,70,1.2,2000,'gameplay-configuration'),
('eu-curtainsider-08','eu','curtainsider','standard','Krone','curtainsider / standard / large / premium 08','premium',26,95,34100,95,0.8,2000,'gameplay-configuration'),
('eu-curtainsider-09','eu','curtainsider','standard','Kögel','curtainsider / standard / large / standard 09','standard',26,95,27300,82,1,2000,'gameplay-configuration'),
('eu-curtainsider-10','eu','curtainsider','standard','Schmitz Cargobull','curtainsider / standard / compact / budget 10','budget',24,85,19800,70,1.2,2000,'gameplay-configuration'),
('eu-curtainsider-11','eu','curtainsider','standard','Krone','curtainsider / standard / compact / premium 11','premium',24,85,30900,95,0.8,2000,'gameplay-configuration'),
('eu-curtainsider-12','eu','curtainsider','standard','Kögel','curtainsider / standard / compact / standard 12','standard',24,85,24700,82,1,2000,'gameplay-configuration'),
('eu-curtainsider-13','eu','curtainsider','standard','Schmitz Cargobull','curtainsider / standard / regular / budget 13','budget',25,90,20800,70,1.2,2000,'gameplay-configuration'),
('eu-curtainsider-14','eu','curtainsider','standard','Krone','curtainsider / standard / regular / premium 14','premium',25,90,32500,95,0.8,2000,'gameplay-configuration'),
('eu-curtainsider-15','eu','curtainsider','standard','Kögel','curtainsider / standard / regular / standard 15','standard',25,90,26000,82,1,2000,'gameplay-configuration'),
('na-curtainsider-01','na','curtainsider','standard','Utility','curtainsider / standard / compact / budget 01','budget',20,90,22800,70,1.2,2000,'gameplay-configuration'),
('na-curtainsider-02','na','curtainsider','standard','Great Dane','curtainsider / standard / compact / premium 02','premium',20,90,35600,95,0.8,2000,'gameplay-configuration'),
('na-curtainsider-03','na','curtainsider','standard','Wabash','curtainsider / standard / compact / standard 03','standard',20,90,28500,82,1,2000,'gameplay-configuration'),
('na-curtainsider-04','na','curtainsider','standard','Utility','curtainsider / standard / regular / budget 04','budget',21,95,24000,70,1.2,2000,'gameplay-configuration'),
('na-curtainsider-05','na','curtainsider','standard','Great Dane','curtainsider / standard / regular / premium 05','premium',21,95,37500,95,0.8,2000,'gameplay-configuration'),
('eu-dry-van-01','eu','dry-van','standard','Krone','dry van / standard / compact / budget 01','budget',23,85,21300,70,1.2,2000,'gameplay-configuration'),
('eu-dry-van-02','eu','dry-van','standard','Schmitz Cargobull','dry van / standard / compact / premium 02','premium',23,85,33300,95,0.8,2000,'gameplay-configuration'),
('eu-dry-van-03','eu','dry-van','standard','Lamberet','dry van / standard / compact / standard 03','standard',23,85,26600,82,1,2000,'gameplay-configuration'),
('eu-dry-van-04','eu','dry-van','standard','Krone','dry van / standard / regular / budget 04','budget',24,90,22400,70,1.2,2000,'gameplay-configuration'),
('eu-dry-van-05','eu','dry-van','standard','Schmitz Cargobull','dry van / standard / regular / premium 05','premium',24,90,35000,95,0.8,2000,'gameplay-configuration'),
('eu-dry-van-06','eu','dry-van','standard','Lamberet','dry van / standard / regular / standard 06','standard',24,90,28000,82,1,2000,'gameplay-configuration'),
('eu-dry-van-07','eu','dry-van','standard','Krone','dry van / standard / large / budget 07','budget',25,95,23500,70,1.2,2000,'gameplay-configuration'),
('eu-dry-van-08','eu','dry-van','standard','Schmitz Cargobull','dry van / standard / large / premium 08','premium',25,95,36800,95,0.8,2000,'gameplay-configuration'),
('eu-dry-van-09','eu','dry-van','standard','Lamberet','dry van / standard / large / standard 09','standard',25,95,29400,82,1,2000,'gameplay-configuration'),
('eu-dry-van-10','eu','dry-van','standard','Krone','dry van / standard / compact / budget 10','budget',23,85,21300,70,1.2,2000,'gameplay-configuration'),
('eu-dry-van-11','eu','dry-van','standard','Schmitz Cargobull','dry van / standard / compact / premium 11','premium',23,85,33300,95,0.8,2000,'gameplay-configuration'),
('eu-dry-van-12','eu','dry-van','standard','Lamberet','dry van / standard / compact / standard 12','standard',23,85,26600,82,1,2000,'gameplay-configuration'),
('na-dry-van-01','na','dry-van','standard','Wabash','dry van / standard / compact / budget 01','budget',20,100,22800,70,1.2,2000,'gameplay-configuration'),
('na-dry-van-02','na','dry-van','standard','Great Dane','dry van / standard / compact / premium 02','premium',20,100,35600,95,0.8,2000,'gameplay-configuration'),
('na-dry-van-03','na','dry-van','standard','Hyundai Translead','dry van / standard / compact / standard 03','standard',20,100,28500,82,1,2000,'gameplay-configuration'),
('na-dry-van-04','na','dry-van','standard','Utility','dry van / standard / compact / budget 04','budget',20,100,22800,70,1.2,2000,'gameplay-configuration'),
('na-dry-van-05','na','dry-van','standard','Wabash','dry van / standard / regular / premium 05','premium',21,105,37500,95,0.8,2000,'gameplay-configuration'),
('na-dry-van-06','na','dry-van','standard','Great Dane','dry van / standard / regular / standard 06','standard',21,105,30000,82,1,2000,'gameplay-configuration'),
('na-dry-van-07','na','dry-van','standard','Hyundai Translead','dry van / standard / regular / budget 07','budget',21,105,24000,70,1.2,2000,'gameplay-configuration'),
('na-dry-van-08','na','dry-van','standard','Utility','dry van / standard / regular / premium 08','premium',21,105,37500,95,0.8,2000,'gameplay-configuration'),
('na-dry-van-09','na','dry-van','standard','Wabash','dry van / standard / large / standard 09','standard',22,110,31500,82,1,2000,'gameplay-configuration'),
('na-dry-van-10','na','dry-van','standard','Great Dane','dry van / standard / large / budget 10','budget',22,110,25200,70,1.2,2000,'gameplay-configuration'),
('na-dry-van-11','na','dry-van','standard','Hyundai Translead','dry van / standard / large / premium 11','premium',22,110,39400,95,0.8,2000,'gameplay-configuration'),
('na-dry-van-12','na','dry-van','standard','Utility','dry van / standard / large / standard 12','standard',22,110,31500,82,1,2000,'gameplay-configuration'),
('na-dry-van-13','na','dry-van','standard','Wabash','dry van / standard / compact / budget 13','budget',20,100,22800,70,1.2,2000,'gameplay-configuration'),
('na-dry-van-14','na','dry-van','standard','Great Dane','dry van / standard / compact / premium 14','premium',20,100,35600,95,0.8,2000,'gameplay-configuration'),
('na-dry-van-15','na','dry-van','standard','Hyundai Translead','dry van / standard / compact / standard 15','standard',20,100,28500,82,1,2000,'gameplay-configuration'),
('na-dry-van-16','na','dry-van','standard','Utility','dry van / standard / compact / budget 16','budget',20,100,22800,70,1.2,2000,'gameplay-configuration'),
('na-dry-van-17','na','dry-van','standard','Wabash','dry van / standard / regular / premium 17','premium',21,105,37500,95,0.8,2000,'gameplay-configuration'),
('na-dry-van-18','na','dry-van','standard','Great Dane','dry van / standard / regular / standard 18','standard',21,105,30000,82,1,2000,'gameplay-configuration'),
('na-dry-van-19','na','dry-van','standard','Hyundai Translead','dry van / standard / regular / budget 19','budget',21,105,24000,70,1.2,2000,'gameplay-configuration'),
('na-dry-van-20','na','dry-van','standard','Utility','dry van / standard / regular / premium 20','premium',21,105,37500,95,0.8,2000,'gameplay-configuration'),
('na-dry-van-21','na','dry-van','standard','Wabash','dry van / standard / large / standard 21','standard',22,110,31500,82,1,2000,'gameplay-configuration'),
('na-dry-van-22','na','dry-van','standard','Great Dane','dry van / standard / large / budget 22','budget',22,110,25200,70,1.2,2000,'gameplay-configuration'),
('eu-refrigerated-01','eu','refrigerated','standard','Schmitz Cargobull','refrigerated / standard / compact / budget 01','budget',22,80,36500,70,1.2,2000,'gameplay-configuration'),
('eu-refrigerated-02','eu','refrigerated','standard','Krone','refrigerated / standard / compact / premium 02','premium',22,80,57000,95,0.8,2000,'gameplay-configuration'),
('eu-refrigerated-03','eu','refrigerated','standard','Lamberet','refrigerated / standard / compact / standard 03','standard',22,80,45600,82,1,2000,'gameplay-configuration'),
('eu-refrigerated-04','eu','refrigerated','standard','Chereau','refrigerated / standard / compact / budget 04','budget',22,80,36500,70,1.2,2000,'gameplay-configuration'),
('eu-refrigerated-05','eu','refrigerated','standard','Schmitz Cargobull','refrigerated / standard / regular / premium 05','premium',23,85,60000,95,0.8,2000,'gameplay-configuration'),
('eu-refrigerated-06','eu','refrigerated','standard','Krone','refrigerated / standard / regular / standard 06','standard',23,85,48000,82,1,2000,'gameplay-configuration'),
('eu-refrigerated-07','eu','refrigerated','standard','Lamberet','refrigerated / standard / regular / budget 07','budget',23,85,38400,70,1.2,2000,'gameplay-configuration'),
('eu-refrigerated-08','eu','refrigerated','standard','Chereau','refrigerated / standard / regular / premium 08','premium',23,85,60000,95,0.8,2000,'gameplay-configuration'),
('eu-refrigerated-09','eu','refrigerated','standard','Schmitz Cargobull','refrigerated / standard / large / standard 09','standard',24,90,50400,82,1,2000,'gameplay-configuration'),
('eu-refrigerated-10','eu','refrigerated','standard','Krone','refrigerated / standard / large / budget 10','budget',24,90,40300,70,1.2,2000,'gameplay-configuration'),
('eu-refrigerated-11','eu','refrigerated','standard','Lamberet','refrigerated / standard / large / premium 11','premium',24,90,63000,95,0.8,2000,'gameplay-configuration'),
('eu-refrigerated-12','eu','refrigerated','standard','Chereau','refrigerated / standard / large / standard 12','standard',24,90,50400,82,1,2000,'gameplay-configuration'),
('eu-refrigerated-13','eu','refrigerated','standard','Schmitz Cargobull','refrigerated / standard / compact / budget 13','budget',22,80,36500,70,1.2,2000,'gameplay-configuration'),
('eu-refrigerated-14','eu','refrigerated','standard','Krone','refrigerated / standard / compact / premium 14','premium',22,80,57000,95,0.8,2000,'gameplay-configuration'),
('eu-refrigerated-15','eu','refrigerated','standard','Lamberet','refrigerated / standard / compact / standard 15','standard',22,80,45600,82,1,2000,'gameplay-configuration'),
('na-refrigerated-01','na','refrigerated','standard','Utility','refrigerated / standard / compact / budget 01','budget',19,90,41800,70,1.2,2000,'gameplay-configuration'),
('na-refrigerated-02','na','refrigerated','standard','Great Dane','refrigerated / standard / compact / premium 02','premium',19,90,65300,95,0.8,2000,'gameplay-configuration'),
('na-refrigerated-03','na','refrigerated','standard','Wabash','refrigerated / standard / compact / standard 03','standard',19,90,52300,82,1,2000,'gameplay-configuration'),
('na-refrigerated-04','na','refrigerated','standard','Utility','refrigerated / standard / regular / budget 04','budget',20,95,44000,70,1.2,2000,'gameplay-configuration'),
('na-refrigerated-05','na','refrigerated','standard','Great Dane','refrigerated / standard / regular / premium 05','premium',20,95,68800,95,0.8,2000,'gameplay-configuration'),
('na-refrigerated-06','na','refrigerated','standard','Wabash','refrigerated / standard / regular / standard 06','standard',20,95,55000,82,1,2000,'gameplay-configuration'),
('na-refrigerated-07','na','refrigerated','standard','Utility','refrigerated / standard / large / budget 07','budget',21,100,46200,70,1.2,2000,'gameplay-configuration'),
('na-refrigerated-08','na','refrigerated','standard','Great Dane','refrigerated / standard / large / premium 08','premium',21,100,72200,95,0.8,2000,'gameplay-configuration'),
('na-refrigerated-09','na','refrigerated','standard','Wabash','refrigerated / standard / large / standard 09','standard',21,100,57800,82,1,2000,'gameplay-configuration'),
('na-refrigerated-10','na','refrigerated','standard','Utility','refrigerated / standard / compact / budget 10','budget',19,90,41800,70,1.2,2000,'gameplay-configuration'),
('na-refrigerated-11','na','refrigerated','standard','Great Dane','refrigerated / standard / compact / premium 11','premium',19,90,65300,95,0.8,2000,'gameplay-configuration'),
('na-refrigerated-12','na','refrigerated','standard','Wabash','refrigerated / standard / compact / standard 12','standard',19,90,52300,82,1,2000,'gameplay-configuration'),
('na-refrigerated-13','na','refrigerated','standard','Utility','refrigerated / standard / regular / budget 13','budget',20,95,44000,70,1.2,2000,'gameplay-configuration'),
('na-refrigerated-14','na','refrigerated','standard','Great Dane','refrigerated / standard / regular / premium 14','premium',20,95,68800,95,0.8,2000,'gameplay-configuration'),
('na-refrigerated-15','na','refrigerated','standard','Wabash','refrigerated / standard / regular / standard 15','standard',20,95,55000,82,1,2000,'gameplay-configuration'),
('na-refrigerated-16','na','refrigerated','standard','Utility','refrigerated / standard / large / budget 16','budget',21,100,46200,70,1.2,2000,'gameplay-configuration'),
('na-refrigerated-17','na','refrigerated','standard','Great Dane','refrigerated / standard / large / premium 17','premium',21,100,72200,95,0.8,2000,'gameplay-configuration'),
('na-refrigerated-18','na','refrigerated','standard','Wabash','refrigerated / standard / large / standard 18','standard',21,100,57800,82,1,2000,'gameplay-configuration'),
('eu-flatbed-01','eu','flatbed','standard','Kögel','flatbed / standard / compact / budget 01','budget',25,12,17500,70,1.2,2000,'gameplay-configuration'),
('eu-flatbed-02','eu','flatbed','standard','Krone','flatbed / standard / compact / premium 02','premium',25,12,27300,95,0.8,2000,'gameplay-configuration'),
('eu-flatbed-03','eu','flatbed','standard','Dennison','flatbed / standard / compact / standard 03','standard',25,12,21900,82,1,2000,'gameplay-configuration'),
('eu-flatbed-04','eu','flatbed','standard','Kögel','flatbed / standard / regular / budget 04','budget',26,13,18400,70,1.2,2000,'gameplay-configuration'),
('eu-flatbed-05','eu','flatbed','standard','Krone','flatbed / standard / regular / premium 05','premium',26,13,28800,95,0.8,2000,'gameplay-configuration'),
('eu-flatbed-06','eu','flatbed','standard','Dennison','flatbed / standard / regular / standard 06','standard',26,13,23000,82,1,2000,'gameplay-configuration'),
('eu-flatbed-07','eu','flatbed','standard','Kögel','flatbed / standard / large / budget 07','budget',27,14,19300,70,1.2,2000,'gameplay-configuration'),
('eu-flatbed-08','eu','flatbed','standard','Krone','flatbed / standard / large / premium 08','premium',27,14,30200,95,0.8,2000,'gameplay-configuration'),
('eu-flatbed-09','eu','flatbed','standard','Dennison','flatbed / standard / large / standard 09','standard',27,14,24200,82,1,2000,'gameplay-configuration'),
('eu-flatbed-10','eu','flatbed','standard','Kögel','flatbed / standard / compact / budget 10','budget',25,12,17500,70,1.2,2000,'gameplay-configuration'),
('eu-flatbed-11','eu','flatbed','standard','Krone','flatbed / standard / compact / premium 11','premium',25,12,27300,95,0.8,2000,'gameplay-configuration'),
('eu-flatbed-12','eu','flatbed','standard','Dennison','flatbed / standard / compact / standard 12','standard',25,12,21900,82,1,2000,'gameplay-configuration'),
('na-flatbed-01','na','flatbed','standard','Fontaine','flatbed / standard / compact / budget 01','budget',21,14,20500,70,1.2,2000,'gameplay-configuration'),
('na-flatbed-02','na','flatbed','standard','MAC','flatbed / standard / compact / premium 02','premium',21,14,32100,95,0.8,2000,'gameplay-configuration'),
('na-flatbed-03','na','flatbed','standard','Transcraft','flatbed / standard / compact / standard 03','standard',21,14,25700,82,1,2000,'gameplay-configuration'),
('na-flatbed-04','na','flatbed','standard','Reitnouer','flatbed / standard / compact / budget 04','budget',21,14,20500,70,1.2,2000,'gameplay-configuration'),
('na-flatbed-05','na','flatbed','standard','Fontaine','flatbed / standard / regular / premium 05','premium',22,15,33800,95,0.8,2000,'gameplay-configuration'),
('na-flatbed-06','na','flatbed','standard','MAC','flatbed / standard / regular / standard 06','standard',22,15,27000,82,1,2000,'gameplay-configuration'),
('na-flatbed-07','na','flatbed','standard','Transcraft','flatbed / standard / regular / budget 07','budget',22,15,21600,70,1.2,2000,'gameplay-configuration'),
('na-flatbed-08','na','flatbed','standard','Reitnouer','flatbed / standard / regular / premium 08','premium',22,15,33800,95,0.8,2000,'gameplay-configuration'),
('na-flatbed-09','na','flatbed','standard','Fontaine','flatbed / standard / large / standard 09','standard',23,16,28400,82,1,2000,'gameplay-configuration'),
('na-flatbed-10','na','flatbed','standard','MAC','flatbed / standard / large / budget 10','budget',23,16,22700,70,1.2,2000,'gameplay-configuration'),
('na-flatbed-11','na','flatbed','standard','Transcraft','flatbed / standard / large / premium 11','premium',23,16,35400,95,0.8,2000,'gameplay-configuration'),
('na-flatbed-12','na','flatbed','standard','Reitnouer','flatbed / standard / large / standard 12','standard',23,16,28400,82,1,2000,'gameplay-configuration'),
('na-flatbed-13','na','flatbed','standard','Fontaine','flatbed / standard / compact / budget 13','budget',21,14,20500,70,1.2,2000,'gameplay-configuration'),
('na-flatbed-14','na','flatbed','standard','MAC','flatbed / standard / compact / premium 14','premium',21,14,32100,95,0.8,2000,'gameplay-configuration'),
('na-flatbed-15','na','flatbed','standard','Transcraft','flatbed / standard / compact / standard 15','standard',21,14,25700,82,1,2000,'gameplay-configuration'),
('na-flatbed-16','na','flatbed','standard','Reitnouer','flatbed / standard / compact / budget 16','budget',21,14,20500,70,1.2,2000,'gameplay-configuration'),
('na-flatbed-17','na','flatbed','standard','Fontaine','flatbed / standard / regular / premium 17','premium',22,15,33800,95,0.8,2000,'gameplay-configuration'),
('na-flatbed-18','na','flatbed','standard','MAC','flatbed / standard / regular / standard 18','standard',22,15,27000,82,1,2000,'gameplay-configuration'),
('eu-drop-deck-01','eu','drop-deck','standard','Broshuis','E-2190/27 / standard / compact / budget 01','budget',29,11,28900,70,1.2,2000,'documented-family'),
('eu-drop-deck-02','eu','drop-deck','standard','Faymonville','STN-3A / standard / compact / premium 02','premium',29,11,45100,95,0.8,2000,'documented-family'),
('eu-drop-deck-03','eu','drop-deck','standard','Montracon','drop deck / standard / compact / standard 03','standard',29,11,36100,82,1,2000,'gameplay-configuration'),
('eu-drop-deck-04','eu','drop-deck','standard','MAX Trailer','MAX100 / standard / compact / budget 04','budget',29,11,28900,70,1.2,2012,'documented-family'),
('eu-drop-deck-05','eu','drop-deck','standard','Broshuis','drop deck / standard / regular / premium 05','premium',30,12,47500,95,0.8,2000,'gameplay-configuration'),
('eu-drop-deck-06','eu','drop-deck','standard','Faymonville','drop deck / standard / regular / standard 06','standard',30,12,38000,82,1,2000,'gameplay-configuration'),
('eu-drop-deck-07','eu','drop-deck','standard','Montracon','drop deck / standard / regular / budget 07','budget',30,12,30400,70,1.2,2000,'gameplay-configuration'),
('eu-drop-deck-08','eu','drop-deck','standard','MAX Trailer','MAX100 / standard / regular / premium 08','premium',30,12,47500,95,0.8,2012,'documented-family'),
('na-drop-deck-01','na','drop-deck','standard','Fontaine','drop deck / standard / compact / budget 01','budget',21,13,30400,70,1.2,2000,'gameplay-configuration'),
('na-drop-deck-02','na','drop-deck','standard','Trail King','drop deck / standard / compact / premium 02','premium',21,13,47500,95,0.8,2000,'gameplay-configuration'),
('na-drop-deck-03','na','drop-deck','standard','Doonan','drop deck / standard / compact / standard 03','standard',21,13,38000,82,1,2000,'gameplay-configuration'),
('na-drop-deck-04','na','drop-deck','standard','Fontaine','drop deck / standard / regular / budget 04','budget',22,14,32000,70,1.2,2000,'gameplay-configuration'),
('na-drop-deck-05','na','drop-deck','standard','Trail King','drop deck / standard / regular / premium 05','premium',22,14,50000,95,0.8,2000,'gameplay-configuration'),
('na-drop-deck-06','na','drop-deck','standard','Doonan','drop deck / standard / regular / standard 06','standard',22,14,40000,82,1,2000,'gameplay-configuration'),
('na-drop-deck-07','na','drop-deck','standard','Fontaine','drop deck / standard / large / budget 07','budget',23,15,33600,70,1.2,2000,'gameplay-configuration'),
('na-drop-deck-08','na','drop-deck','standard','Trail King','drop deck / standard / large / premium 08','premium',23,15,52500,95,0.8,2000,'gameplay-configuration'),
('na-drop-deck-09','na','drop-deck','standard','Doonan','drop deck / standard / large / standard 09','standard',23,15,42000,82,1,2000,'gameplay-configuration'),
('na-drop-deck-10','na','drop-deck','standard','Fontaine','drop deck / standard / compact / budget 10','budget',21,13,30400,70,1.2,2000,'gameplay-configuration'),
('na-drop-deck-11','na','drop-deck','standard','Trail King','drop deck / standard / compact / premium 11','premium',21,13,47500,95,0.8,2000,'gameplay-configuration'),
('na-drop-deck-12','na','drop-deck','standard','Doonan','drop deck / standard / compact / standard 12','standard',21,13,38000,82,1,2000,'gameplay-configuration'),
('eu-low-loader-01','eu','low-loader','standard','Nooteboom','EURO / standard / compact / budget 01','budget',40,9,57000,70,1.2,2000,'documented-family'),
('eu-low-loader-02','eu','low-loader','standard','Faymonville','STBZ-5V / standard / compact / premium 02','premium',40,9,89100,95,0.8,2000,'documented-family'),
('eu-low-loader-03','eu','low-loader','standard','Goldhofer','STZ-VH4 / standard / compact / standard 03','standard',40,9,71300,82,1,2000,'documented-family'),
('eu-low-loader-04','eu','low-loader','standard','Nooteboom','low loader / standard / regular / budget 04','budget',45,10,60000,70,1.2,2000,'gameplay-configuration'),
('eu-low-loader-05','eu','low-loader','standard','Faymonville','low loader / standard / regular / premium 05','premium',45,10,93800,95,0.8,2000,'gameplay-configuration'),
('eu-low-loader-06','eu','low-loader','standard','Goldhofer','low loader / standard / regular / standard 06','standard',45,10,75000,82,1,2000,'gameplay-configuration'),
('eu-low-loader-07','eu','low-loader','standard','Nooteboom','low loader / standard / large / budget 07','budget',50,11,63000,70,1.2,2000,'gameplay-configuration'),
('eu-low-loader-08','eu','low-loader','standard','Faymonville','low loader / standard / large / premium 08','premium',50,11,98400,95,0.8,2000,'gameplay-configuration'),
('na-low-loader-01','na','low-loader','standard','Talbert','low loader / standard / compact / budget 01','budget',40,9,64600,70,1.2,2000,'gameplay-configuration'),
('na-low-loader-02','na','low-loader','standard','Trail King','low loader / standard / compact / premium 02','premium',40,9,100900,95,0.8,2000,'gameplay-configuration'),
('na-low-loader-03','na','low-loader','standard','XL Specialized','low loader / standard / compact / standard 03','standard',40,9,80800,82,1,2000,'gameplay-configuration'),
('na-low-loader-04','na','low-loader','standard','Talbert','low loader / standard / regular / budget 04','budget',45,10,68000,70,1.2,2000,'gameplay-configuration'),
('na-low-loader-05','na','low-loader','standard','Trail King','low loader / standard / regular / premium 05','premium',45,10,106300,95,0.8,2000,'gameplay-configuration'),
('na-low-loader-06','na','low-loader','standard','XL Specialized','low loader / standard / regular / standard 06','standard',45,10,85000,82,1,2000,'gameplay-configuration'),
('na-low-loader-07','na','low-loader','standard','Talbert','low loader / standard / large / budget 07','budget',50,11,71400,70,1.2,2000,'gameplay-configuration'),
('na-low-loader-08','na','low-loader','standard','Trail King','low loader / standard / large / premium 08','premium',50,11,111600,95,0.8,2000,'gameplay-configuration'),
('na-low-loader-09','na','low-loader','standard','XL Specialized','low loader / standard / large / standard 09','standard',50,11,89300,82,1,2000,'gameplay-configuration'),
('na-low-loader-10','na','low-loader','standard','Talbert','low loader / standard / compact / budget 10','budget',40,9,64600,70,1.2,2000,'gameplay-configuration'),
('eu-container-chassis-01','eu','container-chassis','iso-20','Krone','SZC 18 / iso-20 / compact / budget 01','budget',25,1,15200,70,1.2,2000,'documented-family'),
('eu-container-chassis-02','eu','container-chassis','iso-40','Krone','container chassis / iso-40 / compact / standard 02','standard',25,2,19000,82,1,2000,'gameplay-configuration'),
('eu-container-chassis-03','eu','container-chassis','flex','D-TEC','Flexitrailer / flex / compact / premium 03','premium',25,2,23800,95,0.8,2000,'documented-family'),
('eu-container-chassis-04','eu','container-chassis','iso-20','Broshuis','container chassis / iso-20 / compact / standard 04','standard',25,1,19000,82,1,2000,'gameplay-configuration'),
('eu-container-chassis-05','eu','container-chassis','iso-40','D-TEC','container chassis / iso-40 / regular / premium 05','premium',26,2,25000,95,0.8,2000,'gameplay-configuration'),
('eu-container-chassis-06','eu','container-chassis','flex','Broshuis','MFCC / flex / regular / budget 06','budget',26,2,16000,70,1.2,2000,'documented-family'),
('eu-container-chassis-07','eu','container-chassis','iso-20','Kögel','container chassis / iso-20 / regular / premium 07','premium',26,1,25000,95,0.8,2000,'gameplay-configuration'),
('eu-container-chassis-08','eu','container-chassis','iso-40','Broshuis','container chassis / iso-40 / regular / budget 08','budget',26,2,16000,70,1.2,2000,'gameplay-configuration'),
('eu-container-chassis-09','eu','container-chassis','flex','D-TEC','container chassis / flex / large / standard 09','standard',27,2,21000,82,1,2000,'gameplay-configuration'),
('eu-container-chassis-10','eu','container-chassis','iso-20','Krone','container chassis / iso-20 / large / budget 10','budget',27,1,16800,70,1.2,2000,'gameplay-configuration'),
('eu-container-chassis-11','eu','container-chassis','iso-40','Kögel','container chassis / iso-40 / large / standard 11','standard',27,2,21000,82,1,2000,'gameplay-configuration'),
('eu-container-chassis-12','eu','container-chassis','flex','Broshuis','container chassis / flex / large / premium 12','premium',27,2,26300,95,0.8,2000,'gameplay-configuration'),
('na-container-chassis-01','na','container-chassis','iso-20','Cheetah','container chassis / iso-20 / compact / budget 01','budget',21,1,17500,70,1.2,2000,'gameplay-configuration'),
('na-container-chassis-02','na','container-chassis','iso-40','Dorsey','container chassis / iso-40 / compact / standard 02','standard',21,2,21900,82,1,2000,'gameplay-configuration'),
('na-container-chassis-03','na','container-chassis','flex','CIMC','container chassis / flex / compact / premium 03','premium',21,2,27300,95,0.8,2000,'gameplay-configuration'),
('na-container-chassis-04','na','container-chassis','iso-20','Cheetah','container chassis / iso-20 / regular / standard 04','standard',22,1,23000,82,1,2000,'gameplay-configuration'),
('na-container-chassis-05','na','container-chassis','iso-40','Dorsey','container chassis / iso-40 / regular / premium 05','premium',22,2,28800,95,0.8,2000,'gameplay-configuration'),
('na-container-chassis-06','na','container-chassis','flex','CIMC','container chassis / flex / regular / budget 06','budget',22,2,18400,70,1.2,2000,'gameplay-configuration'),
('na-container-chassis-07','na','container-chassis','iso-20','Cheetah','container chassis / iso-20 / large / premium 07','premium',23,1,30200,95,0.8,2000,'gameplay-configuration'),
('na-container-chassis-08','na','container-chassis','iso-40','Dorsey','container chassis / iso-40 / large / budget 08','budget',23,2,19300,70,1.2,2000,'gameplay-configuration'),
('na-container-chassis-09','na','container-chassis','flex','CIMC','container chassis / flex / large / standard 09','standard',23,2,24200,82,1,2000,'gameplay-configuration'),
('na-container-chassis-10','na','container-chassis','iso-20','Cheetah','container chassis / iso-20 / compact / budget 10','budget',21,1,17500,70,1.2,2000,'gameplay-configuration'),
('na-container-chassis-11','na','container-chassis','iso-40','Dorsey','container chassis / iso-40 / compact / standard 11','standard',21,2,21900,82,1,2000,'gameplay-configuration'),
('na-container-chassis-12','na','container-chassis','flex','CIMC','container chassis / flex / compact / premium 12','premium',21,2,27300,95,0.8,2000,'gameplay-configuration'),
('eu-tipper-01','eu','tipper','construction','MEILLER','MHKS 41/3-S / construction / compact / budget 01','budget',25,25,24300,70,1.2,2000,'documented-family'),
('eu-tipper-02','eu','tipper','agriculture','Benalu','tipper / agriculture / compact / standard 02','standard',25,45,30400,82,1,2000,'gameplay-configuration'),
('eu-tipper-03','eu','tipper','scrap','Carnehl','tipper / scrap / compact / premium 03','premium',25,40,38000,95,0.8,2000,'gameplay-configuration'),
('eu-tipper-04','eu','tipper','construction','Carnehl','CHKS/STH / construction / compact / standard 04','standard',25,25,30400,82,1,2000,'documented-family'),
('eu-tipper-05','eu','tipper','agriculture','STAS','O-38/3 FAK / agriculture / compact / premium 05','premium',25,45,38000,95,0.8,2000,'documented-family'),
('eu-tipper-06','eu','tipper','scrap','MEILLER','tipper / scrap / regular / budget 06','budget',26,45,25600,70,1.2,2000,'gameplay-configuration'),
('eu-tipper-07','eu','tipper','construction','Benalu','tipper / construction / regular / premium 07','premium',26,28,40000,95,0.8,2000,'gameplay-configuration'),
('eu-tipper-08','eu','tipper','agriculture','Carnehl','tipper / agriculture / regular / budget 08','budget',26,50,25600,70,1.2,2000,'gameplay-configuration'),
('eu-tipper-09','eu','tipper','scrap','Schwarzmüller','tipper / scrap / regular / standard 09','standard',26,45,32000,82,1,2000,'gameplay-configuration'),
('eu-tipper-10','eu','tipper','construction','STAS','tipper / construction / regular / budget 10','budget',26,28,25600,70,1.2,2000,'gameplay-configuration'),
('eu-tipper-11','eu','tipper','agriculture','MEILLER','tipper / agriculture / large / standard 11','standard',27,55,33600,82,1,2000,'gameplay-configuration'),
('eu-tipper-12','eu','tipper','scrap','Benalu','tipper / scrap / large / premium 12','premium',27,50,42000,95,0.8,2000,'gameplay-configuration'),
('eu-tipper-13','eu','tipper','construction','Carnehl','tipper / construction / large / standard 13','standard',27,31,33600,82,1,2000,'gameplay-configuration'),
('eu-tipper-14','eu','tipper','agriculture','Schwarzmüller','tipper / agriculture / large / premium 14','premium',27,55,42000,95,0.8,2000,'gameplay-configuration'),
('eu-tipper-15','eu','tipper','scrap','STAS','tipper / scrap / large / budget 15','budget',27,50,26900,70,1.2,2000,'gameplay-configuration'),
('na-tipper-01','na','tipper','construction','MAC','tipper / construction / compact / budget 01','budget',21,25,27400,70,1.2,2000,'gameplay-configuration'),
('na-tipper-02','na','tipper','agriculture','East','tipper / agriculture / compact / standard 02','standard',21,45,34200,82,1,2000,'gameplay-configuration'),
('na-tipper-03','na','tipper','scrap','Travis','tipper / scrap / compact / premium 03','premium',21,40,42800,95,0.8,2000,'gameplay-configuration'),
('na-tipper-04','na','tipper','construction','MAC','tipper / construction / regular / standard 04','standard',22,28,36000,82,1,2000,'gameplay-configuration'),
('na-tipper-05','na','tipper','agriculture','East','tipper / agriculture / regular / premium 05','premium',22,50,45000,95,0.8,2000,'gameplay-configuration'),
('na-tipper-06','na','tipper','scrap','Travis','tipper / scrap / regular / budget 06','budget',22,45,28800,70,1.2,2000,'gameplay-configuration'),
('na-tipper-07','na','tipper','construction','MAC','tipper / construction / large / premium 07','premium',23,31,47300,95,0.8,2000,'gameplay-configuration'),
('na-tipper-08','na','tipper','agriculture','East','tipper / agriculture / large / budget 08','budget',23,55,30200,70,1.2,2000,'gameplay-configuration'),
('na-tipper-09','na','tipper','scrap','Travis','tipper / scrap / large / standard 09','standard',23,50,37800,82,1,2000,'gameplay-configuration'),
('na-tipper-10','na','tipper','construction','MAC','tipper / construction / compact / budget 10','budget',21,25,27400,70,1.2,2000,'gameplay-configuration'),
('na-tipper-11','na','tipper','agriculture','East','tipper / agriculture / compact / standard 11','standard',21,45,34200,82,1,2000,'gameplay-configuration'),
('na-tipper-12','na','tipper','scrap','Travis','tipper / scrap / compact / premium 12','premium',21,40,42800,95,0.8,2000,'gameplay-configuration'),
('eu-liquid-tanker-01','eu','liquid-tanker','fuel','Feldbinder','liquid tanker / fuel / compact / budget 01','budget',24,27,41800,70,1.2,2000,'gameplay-configuration'),
('eu-liquid-tanker-02','eu','liquid-tanker','food','Magyar','liquid tanker / food / compact / standard 02','standard',24,27,52300,82,1,2000,'gameplay-configuration'),
('eu-liquid-tanker-03','eu','liquid-tanker','chemical','LAG','liquid tanker / chemical / compact / premium 03','premium',24,27,65300,95,0.8,2000,'gameplay-configuration'),
('eu-liquid-tanker-04','eu','liquid-tanker','water','Willig','liquid tanker / water / compact / budget 04','budget',24,27,41800,70,1.2,2000,'gameplay-configuration'),
('eu-liquid-tanker-05','eu','liquid-tanker','bitumen','Van Hool','liquid tanker / bitumen / compact / standard 05','standard',24,27,52300,82,1,2000,'gameplay-configuration'),
('eu-liquid-tanker-06','eu','liquid-tanker','waste','Schrader','liquid tanker / waste / compact / premium 06','premium',24,27,65300,95,0.8,2000,'gameplay-configuration'),
('eu-liquid-tanker-07','eu','liquid-tanker','fuel','Feldbinder','liquid tanker / fuel / regular / standard 07','standard',25,32,55000,82,1,2000,'gameplay-configuration'),
('eu-liquid-tanker-08','eu','liquid-tanker','food','Magyar','liquid tanker / food / regular / premium 08','premium',25,32,68800,95,0.8,2000,'gameplay-configuration'),
('eu-liquid-tanker-09','eu','liquid-tanker','chemical','LAG','liquid tanker / chemical / regular / budget 09','budget',25,32,44000,70,1.2,2000,'gameplay-configuration'),
('eu-liquid-tanker-10','eu','liquid-tanker','water','Willig','liquid tanker / water / regular / standard 10','standard',25,32,55000,82,1,2000,'gameplay-configuration'),
('eu-liquid-tanker-11','eu','liquid-tanker','bitumen','Van Hool','liquid tanker / bitumen / regular / premium 11','premium',25,32,68800,95,0.8,2000,'gameplay-configuration'),
('eu-liquid-tanker-12','eu','liquid-tanker','waste','Schrader','liquid tanker / waste / regular / budget 12','budget',25,32,44000,70,1.2,2000,'gameplay-configuration'),
('na-liquid-tanker-01','na','liquid-tanker','fuel','Heil','liquid tanker / fuel / compact / budget 01','budget',22,27,45600,70,1.2,2000,'gameplay-configuration'),
('na-liquid-tanker-02','na','liquid-tanker','food','Polar','liquid tanker / food / compact / standard 02','standard',22,27,57000,82,1,2000,'gameplay-configuration'),
('na-liquid-tanker-03','na','liquid-tanker','chemical','Brenner','liquid tanker / chemical / compact / premium 03','premium',22,27,71300,95,0.8,2000,'gameplay-configuration'),
('na-liquid-tanker-04','na','liquid-tanker','water','Heil','liquid tanker / water / regular / budget 04','budget',23,32,48000,70,1.2,2000,'gameplay-configuration'),
('na-liquid-tanker-05','na','liquid-tanker','bitumen','Polar','liquid tanker / bitumen / regular / standard 05','standard',23,32,60000,82,1,2000,'gameplay-configuration'),
('na-liquid-tanker-06','na','liquid-tanker','waste','Brenner','liquid tanker / waste / regular / premium 06','premium',23,32,75000,95,0.8,2000,'gameplay-configuration'),
('na-liquid-tanker-07','na','liquid-tanker','fuel','Heil','liquid tanker / fuel / large / standard 07','standard',24,37,63000,82,1,2000,'gameplay-configuration'),
('na-liquid-tanker-08','na','liquid-tanker','food','Polar','liquid tanker / food / large / premium 08','premium',24,37,78800,95,0.8,2000,'gameplay-configuration'),
('na-liquid-tanker-09','na','liquid-tanker','chemical','Brenner','liquid tanker / chemical / large / budget 09','budget',24,37,50400,70,1.2,2000,'gameplay-configuration'),
('na-liquid-tanker-10','na','liquid-tanker','water','Heil','liquid tanker / water / compact / standard 10','standard',22,27,57000,82,1,2000,'gameplay-configuration'),
('na-liquid-tanker-11','na','liquid-tanker','bitumen','Polar','liquid tanker / bitumen / compact / premium 11','premium',22,27,71300,95,0.8,2000,'gameplay-configuration'),
('na-liquid-tanker-12','na','liquid-tanker','waste','Brenner','liquid tanker / waste / compact / budget 12','budget',22,27,45600,70,1.2,2000,'gameplay-configuration'),
('eu-silo-01','eu','silo','food','Feldbinder','silo / food / compact / budget 01','budget',24,35,38000,70,1.2,2000,'gameplay-configuration'),
('eu-silo-02','eu','silo','industrial','Spitzer','silo / industrial / compact / standard 02','standard',24,35,47500,82,1,2000,'gameplay-configuration'),
('eu-silo-03','eu','silo','food','Feldbinder','silo / food / regular / budget 03','budget',25,40,40000,70,1.2,2000,'gameplay-configuration'),
('eu-silo-04','eu','silo','industrial','Spitzer','silo / industrial / regular / standard 04','standard',25,40,50000,82,1,2000,'gameplay-configuration'),
('eu-silo-05','eu','silo','food','Feldbinder','silo / food / large / budget 05','budget',26,45,42000,70,1.2,2000,'gameplay-configuration'),
('eu-silo-06','eu','silo','industrial','Spitzer','silo / industrial / large / standard 06','standard',26,45,52500,82,1,2000,'gameplay-configuration'),
('eu-silo-07','eu','silo','food','Feldbinder','silo / food / compact / budget 07','budget',24,35,38000,70,1.2,2000,'gameplay-configuration'),
('eu-silo-08','eu','silo','industrial','Spitzer','silo / industrial / compact / standard 08','standard',24,35,47500,82,1,2000,'gameplay-configuration'),
('na-silo-01','na','silo','food','Heil','silo / food / compact / budget 01','budget',22,35,41800,70,1.2,2000,'gameplay-configuration'),
('na-silo-02','na','silo','industrial','Polar','silo / industrial / compact / standard 02','standard',22,35,52300,82,1,2000,'gameplay-configuration'),
('na-silo-03','na','silo','food','MAC','silo / food / compact / budget 03','budget',22,35,41800,70,1.2,2000,'gameplay-configuration'),
('na-silo-04','na','silo','industrial','Heil','silo / industrial / regular / standard 04','standard',23,40,55000,82,1,2000,'gameplay-configuration'),
('na-silo-05','na','silo','food','Polar','silo / food / regular / budget 05','budget',23,40,44000,70,1.2,2000,'gameplay-configuration'),
('na-silo-06','na','silo','industrial','MAC','silo / industrial / regular / standard 06','standard',23,40,55000,82,1,2000,'gameplay-configuration'),
('na-silo-07','na','silo','food','Heil','silo / food / large / budget 07','budget',24,45,46200,70,1.2,2000,'gameplay-configuration'),
('na-silo-08','na','silo','industrial','Polar','silo / industrial / large / standard 08','standard',24,45,57800,82,1,2000,'gameplay-configuration'),
('eu-walking-floor-01','eu','walking-floor','standard','Knapen','walking floor / standard / compact / budget 01','budget',24,80,31900,70,1.2,2000,'gameplay-configuration'),
('eu-walking-floor-02','eu','walking-floor','standard','STAS','walking floor / standard / compact / premium 02','premium',24,80,49900,95,0.8,2000,'gameplay-configuration'),
('eu-walking-floor-03','eu','walking-floor','standard','Kraker','walking floor / standard / compact / standard 03','standard',24,80,39900,82,1,2000,'gameplay-configuration'),
('eu-walking-floor-04','eu','walking-floor','standard','Knapen','walking floor / standard / regular / budget 04','budget',25,85,33600,70,1.2,2000,'gameplay-configuration'),
('eu-walking-floor-05','eu','walking-floor','standard','STAS','walking floor / standard / regular / premium 05','premium',25,85,52500,95,0.8,2000,'gameplay-configuration'),
('eu-walking-floor-06','eu','walking-floor','standard','Kraker','walking floor / standard / regular / standard 06','standard',25,85,42000,82,1,2000,'gameplay-configuration'),
('na-walking-floor-01','na','walking-floor','standard','MAC','walking floor / standard / compact / budget 01','budget',21,85,36500,70,1.2,2000,'gameplay-configuration'),
('na-walking-floor-02','na','walking-floor','standard','East','walking floor / standard / compact / premium 02','premium',21,85,57000,95,0.8,2000,'gameplay-configuration'),
('na-walking-floor-03','na','walking-floor','standard','MAC','walking floor / standard / regular / standard 03','standard',22,90,48000,82,1,2000,'gameplay-configuration'),
('na-walking-floor-04','na','walking-floor','standard','East','walking floor / standard / regular / budget 04','budget',22,90,38400,70,1.2,2000,'gameplay-configuration'),
('na-walking-floor-05','na','walking-floor','standard','MAC','walking floor / standard / large / premium 05','premium',23,95,63000,95,0.8,2000,'gameplay-configuration'),
('eu-logging-01','eu','logging','standard','DOLL','logging / standard / compact / budget 01','budget',27,11,22800,70,1.2,2000,'gameplay-configuration'),
('eu-logging-02','eu','logging','standard','Schwarzmüller','logging / standard / compact / premium 02','premium',27,11,35600,95,0.8,2000,'gameplay-configuration'),
('eu-logging-03','eu','logging','standard','DOLL','logging / standard / regular / standard 03','standard',28,12,30000,82,1,2000,'gameplay-configuration'),
('eu-logging-04','eu','logging','standard','Schwarzmüller','logging / standard / regular / budget 04','budget',28,12,24000,70,1.2,2000,'gameplay-configuration'),
('eu-logging-05','eu','logging','standard','DOLL','logging / standard / large / premium 05','premium',29,13,39400,95,0.8,2000,'gameplay-configuration'),
('eu-logging-06','eu','logging','standard','Schwarzmüller','logging / standard / large / standard 06','standard',29,13,31500,82,1,2000,'gameplay-configuration'),
('na-logging-01','na','logging','standard','Pitts','logging / standard / compact / budget 01','budget',24,12,26600,70,1.2,2000,'gameplay-configuration'),
('na-logging-02','na','logging','standard','Peerless','logging / standard / compact / premium 02','premium',24,12,41600,95,0.8,2000,'gameplay-configuration'),
('na-logging-03','na','logging','standard','Pitts','logging / standard / regular / standard 03','standard',25,13,35000,82,1,2000,'gameplay-configuration'),
('na-logging-04','na','logging','standard','Peerless','logging / standard / regular / budget 04','budget',25,13,28000,70,1.2,2000,'gameplay-configuration'),
('na-logging-05','na','logging','standard','Pitts','logging / standard / large / premium 05','premium',26,14,45900,95,0.8,2000,'gameplay-configuration'),
('na-logging-06','na','logging','standard','Peerless','logging / standard / large / standard 06','standard',26,14,36800,82,1,2000,'gameplay-configuration'),
('eu-livestock-01','eu','livestock','standard','Pezzaioli','livestock / standard / compact / budget 01','budget',19,35,36500,70,1.2,2000,'gameplay-configuration'),
('eu-livestock-02','eu','livestock','standard','Finkl','livestock / standard / compact / premium 02','premium',19,35,57000,95,0.8,2000,'gameplay-configuration'),
('eu-livestock-03','eu','livestock','standard','Pezzaioli','livestock / standard / regular / standard 03','standard',20,40,48000,82,1,2000,'gameplay-configuration'),
('eu-livestock-04','eu','livestock','standard','Finkl','livestock / standard / regular / budget 04','budget',20,40,38400,70,1.2,2000,'gameplay-configuration'),
('eu-livestock-05','eu','livestock','standard','Pezzaioli','livestock / standard / large / premium 05','premium',21,45,63000,95,0.8,2000,'gameplay-configuration'),
('eu-livestock-06','eu','livestock','standard','Finkl','livestock / standard / large / standard 06','standard',21,45,50400,82,1,2000,'gameplay-configuration'),
('na-livestock-01','na','livestock','standard','Wilson','livestock / standard / compact / budget 01','budget',19,40,39500,70,1.2,2000,'gameplay-configuration'),
('na-livestock-02','na','livestock','standard','Merritt','livestock / standard / compact / premium 02','premium',19,40,61800,95,0.8,2000,'gameplay-configuration'),
('na-livestock-03','na','livestock','standard','Wilson','livestock / standard / regular / standard 03','standard',20,45,52000,82,1,2000,'gameplay-configuration'),
('na-livestock-04','na','livestock','standard','Merritt','livestock / standard / regular / budget 04','budget',20,45,41600,70,1.2,2000,'gameplay-configuration'),
('na-livestock-05','na','livestock','standard','Wilson','livestock / standard / large / premium 05','premium',21,50,68300,95,0.8,2000,'gameplay-configuration'),
('eu-car-transporter-01','eu','car-transporter','standard','Kässbohrer','car transporter / standard / compact / budget 01','budget',14,7,41800,70,1.2,2000,'gameplay-configuration'),
('eu-car-transporter-02','eu','car-transporter','standard','Lohr','car transporter / standard / compact / premium 02','premium',14,7,65300,95,0.8,2000,'gameplay-configuration'),
('eu-car-transporter-03','eu','car-transporter','standard','Kässbohrer','car transporter / standard / regular / standard 03','standard',15,8,55000,82,1,2000,'gameplay-configuration'),
('eu-car-transporter-04','eu','car-transporter','standard','Lohr','car transporter / standard / regular / budget 04','budget',15,8,44000,70,1.2,2000,'gameplay-configuration'),
('eu-car-transporter-05','eu','car-transporter','standard','Kässbohrer','car transporter / standard / large / premium 05','premium',16,9,72200,95,0.8,2000,'gameplay-configuration'),
('eu-car-transporter-06','eu','car-transporter','standard','Lohr','car transporter / standard / large / standard 06','standard',16,9,57800,82,1,2000,'gameplay-configuration'),
('eu-car-transporter-07','eu','car-transporter','standard','Kässbohrer','car transporter / standard / compact / budget 07','budget',14,7,41800,70,1.2,2000,'gameplay-configuration'),
('eu-car-transporter-08','eu','car-transporter','standard','Lohr','car transporter / standard / compact / premium 08','premium',14,7,65300,95,0.8,2000,'gameplay-configuration'),
('na-car-transporter-01','na','car-transporter','standard','Cottrell','car transporter / standard / compact / budget 01','budget',17,7,49400,70,1.2,2000,'gameplay-configuration'),
('na-car-transporter-02','na','car-transporter','standard','Miller','car transporter / standard / compact / premium 02','premium',17,7,77200,95,0.8,2000,'gameplay-configuration'),
('na-car-transporter-03','na','car-transporter','standard','Cottrell','car transporter / standard / regular / standard 03','standard',18,8,65000,82,1,2000,'gameplay-configuration'),
('na-car-transporter-04','na','car-transporter','standard','Miller','car transporter / standard / regular / budget 04','budget',18,8,52000,70,1.2,2000,'gameplay-configuration'),
('eu-drawbar-01','eu','drawbar','standard','Humbaur','drawbar / standard / compact / budget 01','budget',15,40,13700,70,1.2,2000,'gameplay-configuration'),
('eu-drawbar-02','eu','drawbar','standard','Müller-Mitteltal','drawbar / standard / compact / premium 02','premium',15,40,21400,95,0.8,2000,'gameplay-configuration'),
('eu-drawbar-03','eu','drawbar','standard','Humbaur','drawbar / standard / regular / standard 03','standard',16,45,18000,82,1,2000,'gameplay-configuration'),
('eu-drawbar-04','eu','drawbar','standard','Müller-Mitteltal','drawbar / standard / regular / budget 04','budget',16,45,14400,70,1.2,2000,'gameplay-configuration'),
('eu-drawbar-05','eu','drawbar','standard','Humbaur','drawbar / standard / large / premium 05','premium',17,50,23600,95,0.8,2000,'gameplay-configuration'),
('eu-drawbar-06','eu','drawbar','standard','Müller-Mitteltal','drawbar / standard / large / standard 06','standard',17,50,18900,82,1,2000,'gameplay-configuration'),
('eu-drawbar-07','eu','drawbar','standard','Humbaur','drawbar / standard / compact / budget 07','budget',15,40,13700,70,1.2,2000,'gameplay-configuration'),
('na-drawbar-01','na','drawbar','standard','Pitts','drawbar / standard / compact / budget 01','budget',15,40,16700,70,1.2,2000,'gameplay-configuration');
DO $$ BEGIN IF (SELECT count(*) FROM tractopia.trailer_models)<>300 OR (SELECT count(*) FROM tractopia.trailer_models WHERE world_id='eu')<>150 OR (SELECT count(*) FROM tractopia.trailer_models WHERE world_id='na')<>150 THEN RAISE EXCEPTION 'Trailer allocation mismatch'; END IF; END $$;
INSERT INTO tractopia.schema_migrations(version) VALUES ('0047_trailer_catalogue');

-- 0048_trailer_compatibility
DO $$ BEGIN IF current_database()<>'tractopia_dev' THEN RAISE EXCEPTION 'Local only'; END IF; END $$;
-- Shared allowlist; a match also requires an existing cargo-item transport form.
-- No item/model cross-product. Categories inherit many small static rules.
CREATE TEMP TABLE trailer_rule_seed(category text, subtype text, cargo_scope text, forms text[]) ON COMMIT DROP;
INSERT INTO trailer_rule_seed VALUES
('curtainsider','standard','household-appliances',ARRAY['palletized-goods','boxes-and-cartons','crates']),
('curtainsider','standard','consumer-electronics',ARRAY['palletized-goods','boxes-and-cartons','crates']),
('curtainsider','standard','furniture',ARRAY['palletized-goods','boxes-and-cartons','crates','individual-units']),
('curtainsider','standard','textiles-and-clothing',ARRAY['palletized-goods','boxes-and-cartons','bales']),
('curtainsider','standard','footwear',ARRAY['palletized-goods','boxes-and-cartons']),
('curtainsider','standard','paper-and-pulp',ARRAY['palletized-goods','rolls-and-coils','bales']),
('curtainsider','standard','packaging-materials',ARRAY['palletized-goods','boxes-and-cartons','bundles']),
('curtainsider','standard','printed-products',ARRAY['palletized-goods','boxes-and-cartons']),
('curtainsider','standard','automotive-components',ARRAY['palletized-goods','boxes-and-cartons','crates']),
('curtainsider','standard','tyres-and-wheels',ARRAY['palletized-goods','individual-units']),
('curtainsider','standard','industrial-tools',ARRAY['palletized-goods','boxes-and-cartons','crates']),
('curtainsider','standard','electrical-equipment',ARRAY['palletized-goods','boxes-and-cartons','crates']),
('curtainsider','standard','electronic-components',ARRAY['palletized-goods','boxes-and-cartons','crates']),
('curtainsider','standard','mail-and-parcels',ARRAY['palletized-goods','boxes-and-cartons']),
('curtainsider','standard','mixed-retail-goods',ARRAY['palletized-goods','boxes-and-cartons']),
('curtainsider','standard','processed-food-canned-food',ARRAY['palletized-goods','boxes-and-cartons']),
('curtainsider','standard','processed-food-pasta-and-noodles',ARRAY['palletized-goods','boxes-and-cartons','bags-and-sacks']),
('curtainsider','standard','processed-food-sugar-and-sweeteners',ARRAY['palletized-goods','bags-and-sacks']),
('curtainsider','standard','processed-food-spices',ARRAY['palletized-goods','bags-and-sacks']),
('curtainsider','standard','cereals-and-grains',ARRAY['palletized-goods','bags-and-sacks','bulk-bags']),
('curtainsider','standard','oilseeds-and-pulses',ARRAY['palletized-goods','bags-and-sacks','bulk-bags']),
('curtainsider','standard','animal-feed',ARRAY['palletized-goods','bags-and-sacks','bulk-bags']),
('curtainsider','standard','non-alcoholic-beverages',ARRAY['palletized-goods','boxes-and-cartons','crates']),
('curtainsider','standard','alcoholic-beverages',ARRAY['palletized-goods','boxes-and-cartons','crates']),
('curtainsider','standard','forestry-and-timber-sawn-timber',ARRAY['bundles','palletized-goods']),
('refrigerated','standard','fruit-and-vegetables',ARRAY['palletized-goods','boxes-and-cartons','crates','bags-and-sacks']),
('refrigerated','standard','fish-and-seafood',ARRAY['palletized-goods','boxes-and-cartons','crates']),
('refrigerated','standard','meat-products',ARRAY['palletized-goods','boxes-and-cartons','crates','individual-units']),
('refrigerated','standard','dairy-products',ARRAY['palletized-goods','boxes-and-cartons','crates']),
('refrigerated','standard','frozen-food',ARRAY['palletized-goods','boxes-and-cartons','crates']),
('refrigerated','standard','processed-food-prepared-meals',ARRAY['palletized-goods','boxes-and-cartons']),
('flatbed','standard','iron-and-steel',ARRAY['bundles','rolls-and-coils','individual-units','palletized-goods']),
('flatbed','standard','fabricated-metal-products',ARRAY['bundles','individual-units','palletized-goods']),
('flatbed','standard','forestry-and-timber',ARRAY['bundles','individual-units']),
('flatbed','standard','bricks-and-ceramics',ARRAY['palletized-goods']),
('flatbed','standard','construction-materials',ARRAY['bundles','individual-units','palletized-goods']),
('flatbed','standard','cement-and-concrete-precast-concrete',ARRAY['individual-units','palletized-goods','bundles']),
('drop-deck','standard','construction-equipment',ARRAY['individual-units','wheeled-vehicles','oversized-units']),
('drop-deck','standard','industrial-machinery',ARRAY['individual-units','wheeled-vehicles','oversized-units','crates']),
('drop-deck','standard','special-and-oversized-cargo-oversized-machinery',ARRAY['oversized-units']),
('drop-deck','standard','special-and-oversized-cargo-heavy-structures',ARRAY['oversized-units']),
('container-chassis','iso-20','containers-and-transport-equipment-empty-freight-containers',ARRAY['freight-containers']),
('container-chassis','iso-20','containers-and-transport-equipment-loaded-freight-containers',ARRAY['freight-containers']),
('tipper','construction','sand-and-aggregates',ARRAY['loose-dry-bulk']),
('tipper','construction','metal-ores',ARRAY['loose-dry-bulk']),
('tipper','construction','coal-and-solid-fuels',ARRAY['loose-dry-bulk']),
('tipper','construction','cement-and-concrete-clinker',ARRAY['loose-dry-bulk']),
('tipper','construction','industrial-waste-construction-waste',ARRAY['loose-dry-bulk']),
('tipper','agriculture','cereals-and-grains',ARRAY['loose-dry-bulk']),
('tipper','agriculture','oilseeds-and-pulses',ARRAY['loose-dry-bulk']),
('tipper','agriculture','animal-feed',ARRAY['loose-dry-bulk']),
('tipper','agriculture','fruit-and-vegetables-root-vegetables',ARRAY['loose-dry-bulk']),
('tipper','scrap','recyclable-materials-scrap-metals',ARRAY['loose-dry-bulk']),
('liquid-tanker','fuel','refined-petroleum-products-motor-fuels',ARRAY['bulk-liquid']),
('liquid-tanker','fuel','refined-petroleum-products-aviation-fuels',ARRAY['bulk-liquid']),
('liquid-tanker','fuel','refined-petroleum-products-heating-fuels',ARRAY['bulk-liquid']),
('liquid-tanker','food','dairy-products-milk',ARRAY['bulk-liquid']),
('liquid-tanker','food','dairy-products-cream',ARRAY['bulk-liquid']),
('liquid-tanker','food','edible-oils-and-fats',ARRAY['bulk-liquid']),
('liquid-tanker','food','non-alcoholic-beverages-juices',ARRAY['bulk-liquid']),
('liquid-tanker','food','alcoholic-beverages',ARRAY['bulk-liquid']),
('liquid-tanker','chemical','basic-chemicals',ARRAY['bulk-liquid']),
('liquid-tanker','chemical','specialty-chemicals',ARRAY['bulk-liquid']),
('liquid-tanker','water','non-alcoholic-beverages-water',ARRAY['bulk-liquid']),
('liquid-tanker','bitumen','refined-petroleum-products-bitumen',ARRAY['bulk-liquid']),
('liquid-tanker','waste','hazardous-waste-waste-oils',ARRAY['bulk-liquid']),
('silo','food','dairy-products-milk-powders',ARRAY['powder-bulk']),
('silo','food','bakery-and-confectionery',ARRAY['powder-bulk']),
('silo','food','processed-food',ARRAY['powder-bulk']),
('silo','industrial','cement-and-concrete-cement',ARRAY['powder-bulk']),
('silo','industrial','industrial-minerals',ARRAY['powder-bulk']),
('walking-floor','standard','forestry-and-timber-wood-chips',ARRAY['loose-dry-bulk']),
('walking-floor','standard','forestry-and-timber-wood-residues',ARRAY['loose-dry-bulk']),
('walking-floor','standard','recyclable-materials-recovered-paper',ARRAY['loose-dry-bulk','bales']),
('walking-floor','standard','recyclable-materials-recovered-plastics',ARRAY['loose-dry-bulk','bales']),
('logging','standard','forestry-and-timber-logs',ARRAY['bundles','individual-units']),
('logging','standard','forestry-and-timber-sawn-timber',ARRAY['bundles','individual-units']),
('livestock','standard','live-animals',ARRAY['live-animals']),
('car-transporter','standard','passenger-vehicles',ARRAY['wheeled-vehicles']);
-- More ordinary goods, kept at category/subcategory level; special requirements are deferred.
INSERT INTO trailer_rule_seed
SELECT 'curtainsider','standard',scope,ARRAY['palletized-goods','boxes-and-cartons','crates','bags-and-sacks','bulk-bags']
FROM unnest(ARRAY[
 'industrial-supplies','plastics-and-polymers','rubber-products','insulation-and-roofing','glass-products-container-glass',
 'household-products-kitchenware','household-products-household-storage','household-products-home-accessories','household-products-garden-products',
 'personal-care-products-hygiene-products','personal-care-products-hair-care','personal-care-products-skin-care',
 'medical-equipment','laboratory-supplies-laboratory-instruments','laboratory-supplies-sample-containers','laboratory-supplies-laboratory-consumables',
 'bakery-and-confectionery','agricultural-supplies-seeds','agricultural-supplies-growing-media','agricultural-supplies-farm-consumables',
 'railway-equipment-railway-spare-parts','aviation-equipment-aviation-spare-parts','marine-equipment-marine-spare-parts','marine-equipment-marine-fittings',
 'containers-and-transport-equipment-returnable-crates','containers-and-transport-equipment-returnable-transport-equipment',
 'special-and-oversized-cargo-exhibition-equipment','edible-oils-and-fats','processed-food-sauces-and-condiments'
]) scope;
INSERT INTO trailer_rule_seed VALUES
('flatbed','standard','non-ferrous-metals',ARRAY['bundles','individual-units','palletized-goods','rolls-and-coils']),
('flatbed','standard','railway-equipment-track-components',ARRAY['bundles','individual-units','palletized-goods']),
('flatbed','standard','insulation-and-roofing',ARRAY['bundles','palletized-goods']),
('drop-deck','standard','commercial-vehicles',ARRAY['wheeled-vehicles','oversized-units']),
('drop-deck','standard','railway-equipment-locomotives',ARRAY['oversized-units']),
('drop-deck','standard','railway-equipment-rail-vehicles',ARRAY['oversized-units']),
('drop-deck','standard','aviation-equipment',ARRAY['oversized-units','wheeled-vehicles','crates']),
('drop-deck','standard','marine-equipment',ARRAY['oversized-units','individual-units','crates']),
('drop-deck','standard','special-and-oversized-cargo-project-cargo',ARRAY['oversized-units']),
('tipper','construction','industrial-minerals',ARRAY['loose-dry-bulk']),
('walking-floor','standard','recyclable-materials-recovered-textiles',ARRAY['bales','loose-dry-bulk']),
('walking-floor','standard','municipal-waste-bulky-waste',ARRAY['loose-dry-bulk']),
('silo','food','cereals-and-grains',ARRAY['powder-bulk']),
('silo','food','animal-feed',ARRAY['powder-bulk']),
('liquid-tanker','fuel','refined-petroleum-products-lubricants',ARRAY['bulk-liquid']);
-- Reuse the same rule sets for equivalent bodies rather than expanding by brand.
INSERT INTO trailer_rule_seed SELECT 'dry-van',subtype,cargo_scope,ARRAY(SELECT unnest(forms) INTERSECT SELECT unnest(ARRAY['palletized-goods','boxes-and-cartons','crates','bags-and-sacks','bulk-bags','bales','individual-units'])) FROM trailer_rule_seed WHERE category='curtainsider';
INSERT INTO trailer_rule_seed SELECT 'drawbar',subtype,cargo_scope,forms FROM trailer_rule_seed WHERE category='curtainsider';
INSERT INTO trailer_rule_seed SELECT 'low-loader',subtype,cargo_scope,forms FROM trailer_rule_seed WHERE category='drop-deck';
INSERT INTO trailer_rule_seed SELECT category,'iso-40',cargo_scope,forms FROM trailer_rule_seed WHERE category='container-chassis' AND subtype='iso-20';
INSERT INTO trailer_rule_seed SELECT category,'flex',cargo_scope,forms FROM trailer_rule_seed WHERE category='container-chassis' AND subtype='iso-20';
DO $$ BEGIN
 IF EXISTS(SELECT 1 FROM trailer_rule_seed r WHERE NOT EXISTS(SELECT 1 FROM tractopia.cargo_subcategories s WHERE s.code=r.cargo_scope OR s.category_code=r.cargo_scope)) THEN RAISE EXCEPTION 'Unknown cargo scope'; END IF;
END $$;
INSERT INTO tractopia.trailer_cargo_compatibility
SELECT DISTINCT r.category,r.subtype,s.code,f.code
FROM trailer_rule_seed r JOIN tractopia.cargo_subcategories s ON s.code=r.cargo_scope OR s.category_code=r.cargo_scope
JOIN tractopia.cargo_transport_forms f ON f.code=ANY(r.forms)
WHERE EXISTS(SELECT 1 FROM tractopia.cargo_items i JOIN tractopia.cargo_item_transport_forms m ON m.cargo_item_id=i.id WHERE i.subcategory_code=s.code AND m.transport_form_code=f.code);
-- Internal gameplay helper, not a road-safety or hazardous-material certification.
-- size is in the category's capacity unit. Container contracts must also specify feet.
CREATE FUNCTION tractopia.trailer_can_carry(p_model text,p_cargo_code text,p_form text,p_mass_t numeric,p_size numeric,p_game_year integer,p_container_ft integer DEFAULT NULL)
RETURNS boolean LANGUAGE sql STABLE SET search_path=pg_catalog,tractopia AS $$
 SELECT EXISTS(
 SELECT 1 FROM tractopia.trailer_models t
 JOIN tractopia.cargo_items i ON i.code=p_cargo_code
 JOIN tractopia.cargo_item_transport_forms m ON m.cargo_item_id=i.id AND m.transport_form_code=p_form
 JOIN tractopia.trailer_cargo_compatibility r ON r.category_code=t.category_code AND r.subtype=t.subtype AND r.subcategory_code=i.subcategory_code AND r.transport_form_code=m.transport_form_code
 WHERE t.code=p_model AND t.available_from_year<=p_game_year
 AND p_mass_t>0 AND p_mass_t<=t.payload_t AND p_size>0 AND p_size<=t.capacity
 AND (t.category_code<>'container-chassis' OR
      ((t.subtype='iso-20' AND p_container_ft=20 AND p_size=1)
       OR (t.subtype='iso-40' AND p_container_ft=40 AND p_size=2)
       OR (t.subtype='flex' AND ((p_container_ft=20 AND p_size IN (1,2)) OR (p_container_ft=40 AND p_size=2)))))
 );
$$;
REVOKE ALL ON FUNCTION tractopia.trailer_can_carry(text,text,text,numeric,numeric,integer,integer) FROM PUBLIC;
DO $$ BEGIN
 IF EXISTS(SELECT 1 FROM tractopia.trailer_models t WHERE NOT EXISTS(SELECT 1 FROM tractopia.trailer_cargo_compatibility r WHERE r.category_code=t.category_code AND r.subtype=t.subtype)) THEN RAISE EXCEPTION 'Missing compatibility profile'; END IF;
END $$;
INSERT INTO tractopia.schema_migrations(version) VALUES ('0048_trailer_compatibility');

-- 0049_trailer_cargo_review
DO $$ BEGIN
 IF current_database()<>'tractopia_dev' OR (inet_server_addr() IS NOT NULL AND inet_server_addr() NOT IN ('127.0.0.1'::inet,'::1'::inet)) THEN RAISE EXCEPTION 'Local Tractopia database required'; END IF;
 IF (SELECT count(*) FROM tractopia.trailer_models)<>300 OR (SELECT count(*) FROM tractopia.trailer_cargo_compatibility)<>1504 OR (SELECT count(*) FROM tractopia.cargo_items)<>3110 OR (SELECT count(*) FROM tractopia.cargo_item_transport_forms)<>7480 THEN RAISE EXCEPTION 'Unexpected CAR-006.5 baseline'; END IF;
END $$;
-- Shared, narrowly scoped physical gameplay compatibility; no road-safety certification.
-- Packaged goods are assumed to be properly packaged for the simulated contract.
CREATE TEMP TABLE trailer_review_seed(category text, subtype text, cargo_scope text, forms text[]) ON COMMIT DROP;
INSERT INTO trailer_review_seed
SELECT 'curtainsider','standard',scope,ARRAY['palletized-goods','boxes-and-cartons','crates','bags-and-sacks','bulk-bags','drums-and-barrels','ibc-containers']
FROM unnest(ARRAY[
 'agricultural-supplies-crop-protection','basic-chemicals-acids','basic-chemicals-alkalis',
 'basic-chemicals-chemical-intermediates','basic-chemicals-industrial-salts',
 'cement-and-concrete-mortar','coal-and-solid-fuels-biomass-fuels',
 'fertilizers','glass-products-glass-fibre','glass-products-technical-glass',
 'household-products-cleaning-products','personal-care-products-cosmetics',
 'specialty-chemicals','plastics-and-polymers-pvc','rubber-products-natural-rubber',
 'forestry-and-timber-wood-residues','refined-petroleum-products-lubricants',
 'metal-ores-precious-metal-ores','non-ferrous-metals-nickel','non-ferrous-metals-zinc',
 'recyclable-materials-electronic-waste'
]) scope;
INSERT INTO trailer_review_seed VALUES
('curtainsider','standard','animal-feed-forage',ARRAY['bales']),
('curtainsider','standard','glass-products-flat-glass',ARRAY['crates']),
('curtainsider','standard','containers-and-transport-equipment-returnable-transport-equipment',ARRAY['bundles']),
('curtainsider','standard','electrical-equipment-cables',ARRAY['rolls-and-coils']),
('curtainsider','standard','aviation-equipment-ground-support-equipment',ARRAY['palletized-goods']),
('flatbed','standard','aviation-equipment-ground-support-equipment',ARRAY['bundles','individual-units','palletized-goods']),
('flatbed','standard','electrical-equipment-cables',ARRAY['rolls-and-coils']),
('flatbed','standard','fabricated-metal-products-wire-products',ARRAY['rolls-and-coils']),
('flatbed','standard','containers-and-transport-equipment-returnable-transport-equipment',ARRAY['bundles','individual-units']),
('drop-deck','standard','electrical-equipment-transformers',ARRAY['individual-units','oversized-units']),
('drop-deck','standard','railway-equipment-locomotives',ARRAY['crates','individual-units']),
('silo','industrial','cement-and-concrete-mortar',ARRAY['powder-bulk']),
('tipper','construction','iron-and-steel-pig-iron',ARRAY['loose-dry-bulk']),
('tipper','construction','industrial-waste-mining-waste',ARRAY['loose-dry-bulk']),
('tipper','construction','industrial-waste-manufacturing-residues',ARRAY['loose-dry-bulk']),
('tipper','construction','recyclable-materials-recovered-glass',ARRAY['loose-dry-bulk']),
('walking-floor','standard','industrial-waste-manufacturing-residues',ARRAY['loose-dry-bulk','bales','bags-and-sacks']),
('walking-floor','standard','municipal-waste-bulky-waste',ARRAY['bundles','individual-units']),
('walking-floor','standard','municipal-waste-mixed-household-waste',ARRAY['bags-and-sacks','loose-dry-bulk']),
('walking-floor','standard','municipal-waste-organic-waste',ARRAY['bundles','loose-dry-bulk']),
('walking-floor','standard','municipal-waste-street-cleaning-waste',ARRAY['bags-and-sacks','loose-dry-bulk']),
('liquid-tanker','chemical','industrial-minerals-salt',ARRAY['bulk-liquid']),
('liquid-tanker','chemical','fertilizers',ARRAY['bulk-liquid']),
('refrigerated','standard','pharmaceuticals',ARRAY['boxes-and-cartons','palletized-goods']),
('refrigerated','standard','laboratory-supplies-reagents',ARRAY['boxes-and-cartons','palletized-goods']);
-- Dry enclosed bodies can carry the same packaged goods; no oversize or open deck forms are inherited.
INSERT INTO trailer_review_seed SELECT 'dry-van',subtype,cargo_scope,ARRAY(SELECT unnest(forms) INTERSECT SELECT unnest(ARRAY['palletized-goods','boxes-and-cartons','crates','bags-and-sacks','bulk-bags','drums-and-barrels','ibc-containers','bales','individual-units'])) FROM trailer_review_seed WHERE category='curtainsider';
INSERT INTO trailer_review_seed SELECT 'drawbar',subtype,cargo_scope,forms FROM trailer_review_seed WHERE category='curtainsider';
INSERT INTO trailer_review_seed SELECT 'low-loader',subtype,cargo_scope,forms FROM trailer_review_seed WHERE category='drop-deck';
DO $$ BEGIN
 IF EXISTS(SELECT 1 FROM trailer_review_seed r WHERE NOT EXISTS(SELECT 1 FROM tractopia.cargo_subcategories s WHERE s.code=r.cargo_scope OR s.category_code=r.cargo_scope)) THEN RAISE EXCEPTION 'Unknown review cargo scope'; END IF;
 IF EXISTS(SELECT 1 FROM trailer_review_seed r CROSS JOIN LATERAL unnest(r.forms) f(code) WHERE NOT EXISTS(SELECT 1 FROM tractopia.cargo_transport_forms t WHERE t.code=f.code)) THEN RAISE EXCEPTION 'Unknown review transport form'; END IF;
END $$;
INSERT INTO tractopia.trailer_cargo_compatibility
SELECT DISTINCT r.category,r.subtype,s.code,f.code
FROM trailer_review_seed r JOIN tractopia.cargo_subcategories s ON s.code=r.cargo_scope OR s.category_code=r.cargo_scope
JOIN tractopia.cargo_transport_forms f ON f.code=ANY(r.forms)
WHERE EXISTS(SELECT 1 FROM tractopia.cargo_items i JOIN tractopia.cargo_item_transport_forms m ON m.cargo_item_id=i.id WHERE i.subcategory_code=s.code AND m.transport_form_code=f.code)
ON CONFLICT DO NOTHING;
INSERT INTO tractopia.schema_migrations(version) VALUES ('0049_trailer_cargo_review');
SAVEPOINT trailer_regression;
DO $$
DECLARE fuel text; food text; reefer text; dry text; tipper text; chassis text; future_model text; own_model text; foreign_model text; test_company bigint; test_player bigint; asset bigint; fit_cargo text; silo_food text; silo_ind text; dry_cargo text;
BEGIN
 IF (SELECT count(*) FROM tractopia.trailer_categories)<>15 OR (SELECT count(*) FROM tractopia.trailer_models)<>300 OR (SELECT count(*) FROM tractopia.trailer_models WHERE world_id='eu')<>150 OR (SELECT count(*) FROM tractopia.trailer_models WHERE world_id='na')<>150 THEN RAISE EXCEPTION 'Catalogue count'; END IF;
 IF (SELECT count(*) FROM tractopia.cargo_items)<>3110 OR (SELECT count(*) FROM tractopia.cargo_item_transport_forms)<>7480 OR (SELECT count(*) FROM tractopia.cargo_transport_forms)<>20 THEN RAISE EXCEPTION 'Cargo baseline changed'; END IF;
 IF EXISTS(SELECT 1 FROM tractopia.trailer_models m WHERE NOT EXISTS(SELECT 1 FROM tractopia.trailer_cargo_compatibility r WHERE r.category_code=m.category_code AND r.subtype=m.subtype)) THEN RAISE EXCEPTION 'Profile missing'; END IF;
 SELECT code INTO STRICT fuel FROM tractopia.trailer_models WHERE world_id='eu' AND category_code='liquid-tanker' AND subtype='fuel' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT food FROM tractopia.trailer_models WHERE world_id='eu' AND category_code='liquid-tanker' AND subtype='food' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT reefer FROM tractopia.trailer_models WHERE world_id='eu' AND category_code='refrigerated' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT dry FROM tractopia.trailer_models WHERE world_id='eu' AND category_code='dry-van' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT tipper FROM tractopia.trailer_models WHERE world_id='eu' AND category_code='tipper' AND subtype='construction' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT chassis FROM tractopia.trailer_models WHERE world_id='eu' AND category_code='container-chassis' AND subtype='iso-20' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT future_model FROM tractopia.trailer_models WHERE available_from_year>2000 ORDER BY code LIMIT 1;
 SELECT code INTO STRICT silo_food FROM tractopia.trailer_models WHERE world_id='eu' AND category_code='silo' AND subtype='food' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT silo_ind FROM tractopia.trailer_models WHERE world_id='eu' AND category_code='silo' AND subtype='industrial' ORDER BY code LIMIT 1;
 SELECT i.code INTO STRICT fit_cargo FROM tractopia.trailer_models t JOIN tractopia.trailer_cargo_compatibility r ON r.category_code=t.category_code AND r.subtype=t.subtype JOIN tractopia.cargo_items i ON i.subcategory_code=r.subcategory_code JOIN tractopia.cargo_item_transport_forms m ON m.cargo_item_id=i.id AND m.transport_form_code=r.transport_form_code WHERE t.code=future_model AND m.transport_form_code='oversized-units' ORDER BY i.code LIMIT 1;
 SELECT i.code INTO STRICT dry_cargo FROM tractopia.cargo_items i JOIN tractopia.cargo_item_transport_forms m ON i.id=m.cargo_item_id JOIN tractopia.trailer_cargo_compatibility r ON r.subcategory_code=i.subcategory_code AND r.transport_form_code=m.transport_form_code WHERE r.category_code='dry-van' AND m.transport_form_code='palletized-goods' ORDER BY i.code LIMIT 1;
 IF NOT tractopia.trailer_can_carry(fuel,'energy-automotive-diesel','bulk-liquid',10,12,2000) OR tractopia.trailer_can_carry(food,'energy-automotive-diesel','bulk-liquid',10,12,2000) THEN RAISE EXCEPTION 'Fuel and food separation'; END IF;
 IF NOT tractopia.trailer_can_carry(food,'food-still-mineral-water','bulk-liquid',10,10,2000) AND NOT tractopia.trailer_can_carry(food,'food-fruit-wine','bulk-liquid',10,10,2000) THEN RAISE EXCEPTION 'Food tanker positive'; END IF;
 IF NOT tractopia.trailer_can_carry(dry,dry_cargo,'palletized-goods',5,10,2000) THEN RAISE EXCEPTION 'Dry cargo'; END IF;
 IF tractopia.trailer_can_carry(dry,dry_cargo,'palletized-goods',100,10,2000) OR tractopia.trailer_can_carry(dry,dry_cargo,'palletized-goods',5,999,2000) OR tractopia.trailer_can_carry(dry,dry_cargo,'palletized-goods',0,10,2000) OR tractopia.trailer_can_carry(dry,dry_cargo,'palletized-goods',NULL,10,2000) THEN RAISE EXCEPTION 'Invalid capacity accepted'; END IF;
 IF NOT tractopia.trailer_can_carry(silo_ind,'construction-portland-cement','powder-bulk',10,10,2000) OR tractopia.trailer_can_carry(silo_food,'construction-portland-cement','powder-bulk',10,10,2000) THEN RAISE EXCEPTION 'Silo separation'; END IF;
 IF NOT tractopia.trailer_can_carry(chassis,'logistics-empty-standard-dry-freight-containers','freight-containers',3,1,2000,20) OR tractopia.trailer_can_carry(chassis,'logistics-empty-standard-dry-freight-containers','freight-containers',3,1,2000,40) OR tractopia.trailer_can_carry(chassis,'logistics-empty-standard-dry-freight-containers','freight-containers',3,1,2000) THEN RAISE EXCEPTION 'Container fit'; END IF;
 IF tractopia.trailer_can_carry(future_model,fit_cargo,'oversized-units',1,1,2000) OR NOT tractopia.trailer_can_carry(future_model,fit_cargo,'oversized-units',1,1,2050) THEN RAISE EXCEPTION 'Future availability'; END IF;
 IF EXISTS(SELECT 1 FROM tractopia.trailer_cargo_compatibility r JOIN tractopia.cargo_subcategories s ON s.code=r.subcategory_code WHERE r.category_code IN ('dry-van','curtainsider','drawbar') AND s.category_code='frozen-food') OR NOT EXISTS(SELECT 1 FROM tractopia.trailer_cargo_compatibility r JOIN tractopia.cargo_subcategories s ON s.code=r.subcategory_code WHERE r.category_code='refrigerated' AND s.category_code='frozen-food') THEN RAISE EXCEPTION 'Frozen cargo separation'; END IF;
 IF EXISTS(SELECT 1 FROM tractopia.trailer_cargo_compatibility WHERE transport_form_code IN ('compressed-gas','liquefied-gas')) OR EXISTS(SELECT 1 FROM tractopia.trailer_cargo_compatibility WHERE subcategory_code='cement-and-concrete-ready-mix-concrete') THEN RAISE EXCEPTION 'Unsupported special cargo'; END IF;
 SELECT code INTO STRICT own_model FROM tractopia.trailer_models WHERE world_id='eu' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT foreign_model FROM tractopia.trailer_models WHERE world_id='na' ORDER BY code LIMIT 1;
 INSERT INTO tractopia.players(username,role) VALUES ('car0065-regression-'||txid_current(),'player') RETURNING id INTO test_player;
 INSERT INTO tractopia.companies(world_id,name,headquarters,owner_id) VALUES('eu','CAR0065 test','Hamburg',test_player) RETURNING id INTO test_company;
 INSERT INTO tractopia.company_trailers(company_id,world_id,model_code) VALUES(test_company,'eu',own_model) RETURNING id INTO asset;
 IF NOT EXISTS(SELECT 1 FROM tractopia.company_trailers WHERE id=asset AND condition_pct=100 AND distance_km=0) THEN RAISE EXCEPTION 'Default condition'; END IF;
 BEGIN INSERT INTO tractopia.company_trailers(company_id,world_id,model_code) VALUES(test_company,'eu',foreign_model); RAISE EXCEPTION 'Foreign model accepted'; EXCEPTION WHEN foreign_key_violation THEN NULL; END;
 BEGIN INSERT INTO tractopia.company_trailers(company_id,world_id,model_code) VALUES(test_company,'na',foreign_model); RAISE EXCEPTION 'Foreign company accepted'; EXCEPTION WHEN foreign_key_violation THEN NULL; END;
 BEGIN UPDATE tractopia.company_trailers SET condition_pct=101 WHERE id=asset; RAISE EXCEPTION 'Invalid condition accepted'; EXCEPTION WHEN check_violation THEN NULL; END;
 IF has_table_privilege('tractopia_local_api','tractopia.company_trailers','INSERT') OR has_table_privilege('tractopia_local_api','tractopia.company_trailers','SELECT') OR has_table_privilege('tractopia_local_api','tractopia.cargo_items','SELECT') THEN RAISE EXCEPTION 'Unapproved access'; END IF;
 IF NOT has_table_privilege('tractopia_local_api','tractopia.trailer_models','SELECT') THEN RAISE EXCEPTION 'Catalogue read missing'; END IF;
 RAISE NOTICE 'PASS CAR-006.5: counts, shared rules, tanker/silo separation, capacities, container fit, historical gates, ownership and permissions';
END $$;
DO $$
DECLARE n integer; dry text; cold text; flat text; chem text; fuel text; construction text;
BEGIN
 IF (SELECT count(*) FROM tractopia.trailer_models)<>300 OR (SELECT count(*) FROM tractopia.trailer_categories)<>15 THEN RAISE EXCEPTION 'Trailer catalogue changed'; END IF;
 IF (SELECT count(*) FROM tractopia.cargo_items)<>3110 OR (SELECT count(*) FROM tractopia.cargo_item_transport_forms)<>7480 OR (SELECT count(*) FROM tractopia.cargo_transport_forms)<>20 THEN RAISE EXCEPTION 'Cargo baseline changed'; END IF;
 CREATE TEMP TABLE expected_trailer_review_deferred(code text PRIMARY KEY) ON COMMIT DROP;
 INSERT INTO expected_trailer_review_deferred VALUES
('agri-fish-fingerlings'),
('construction-asphalt-concrete-mix'),
('construction-fibre-reinforced-concrete-mix'),
('construction-heavyweight-concrete-mix'),
('construction-lightweight-concrete-mix'),
('construction-pervious-concrete-mix'),
('construction-ready-mix-structural-concrete'),
('construction-self-compacting-concrete'),
('construction-shotcrete-mix'),
('energy-argon'),
('energy-automotive-lpg'),
('energy-biomethane'),
('energy-butane'),
('energy-compressed-carbon-dioxide'),
('energy-compressed-hydrogen'),
('energy-compressed-natural-gas'),
('energy-compressed-nitrogen'),
('energy-compressed-oxygen'),
('energy-diluted-bitumen'),
('energy-dry-ice'),
('energy-ethylene'),
('energy-ethylene-oxide'),
('energy-extra-heavy-crude-oil'),
('energy-field-condensate'),
('energy-food-grade-carbon-dioxide'),
('energy-food-grade-nitrogen'),
('energy-heavy-sour-crude-oil'),
('energy-heavy-sweet-crude-oil'),
('energy-heavy-synthetic-crude-oil'),
('energy-helium'),
('energy-high-purity-hydrogen'),
('energy-high-purity-nitrogen'),
('energy-high-purity-oxygen'),
('energy-industrial-lpg'),
('energy-isobutane'),
('energy-krypton'),
('energy-light-sour-crude-oil'),
('energy-light-sweet-crude-oil'),
('energy-liquefied-natural-gas'),
('energy-liquid-argon'),
('energy-liquid-carbon-dioxide'),
('energy-liquid-helium'),
('energy-liquid-hydrogen'),
('energy-liquid-nitrogen'),
('energy-liquid-oxygen'),
('energy-medical-oxygen'),
('energy-medium-sour-crude-oil'),
('energy-medium-sweet-crude-oil'),
('energy-natural-gas-condensate'),
('energy-neon'),
('energy-nitrous-oxide'),
('energy-plant-condensate'),
('energy-propane'),
('energy-propylene'),
('energy-refrigerant-gas-blends'),
('energy-stabilized-condensate'),
('energy-sulfur-hexafluoride'),
('energy-synthetic-light-crude-oil'),
('energy-xenon'),
('mining-lignite-dust'),
('mining-pulverized-coal'),
('waste-asbestos-containing-demolition-waste'),
('waste-ceramic-production-sludge'),
('waste-contaminated-chemical-packaging'),
('waste-contaminated-industrial-filter-media'),
('waste-contaminated-medical-dressings'),
('waste-expired-pharmaceutical-waste'),
('waste-food-factory-wastewater-sludge'),
('waste-food-processing-residues'),
('waste-household-food-waste'),
('waste-infectious-clinical-waste'),
('waste-municipal-composting-feedstock'),
('waste-municipal-drain-cleaning-residues'),
('waste-nonhazardous-industrial-treatment-sludge'),
('waste-nonhazardous-mineral-tailings'),
('waste-oil-contaminated-absorbents'),
('waste-paper-mill-sludge'),
('waste-restaurant-food-waste'),
('waste-spent-alkaline-batteries'),
('waste-spent-industrial-solvents'),
('waste-spent-lead-acid-batteries'),
('waste-spent-lithium-ion-batteries'),
('waste-spent-nickel-cadmium-batteries'),
('waste-stone-cutting-sludge'),
('waste-supermarket-spoiled-produce'),
('waste-textile-factory-wastewater-sludge'),
('waste-used-medical-sharps'),
('waste-waste-industrial-acids'),
('waste-waste-industrial-alkalis'),
('waste-waste-laboratory-chemicals'),
('waste-waste-mineral-insulation');
 CREATE TEMP TABLE actual_trailer_review_deferred ON COMMIT DROP AS
 SELECT i.code FROM tractopia.cargo_items i WHERE NOT EXISTS(
  SELECT 1 FROM tractopia.cargo_item_transport_forms m JOIN tractopia.trailer_cargo_compatibility r
  ON r.subcategory_code=i.subcategory_code AND r.transport_form_code=m.transport_form_code WHERE m.cargo_item_id=i.id
 );
 IF (SELECT count(*) FROM actual_trailer_review_deferred)<>91 OR EXISTS(SELECT code FROM actual_trailer_review_deferred EXCEPT SELECT code FROM expected_trailer_review_deferred) OR EXISTS(SELECT code FROM expected_trailer_review_deferred EXCEPT SELECT code FROM actual_trailer_review_deferred) THEN RAISE EXCEPTION 'Reviewed cargo coverage mismatch'; END IF;
 IF EXISTS(SELECT 1 FROM tractopia.trailer_cargo_compatibility r LEFT JOIN tractopia.trailer_models t ON t.category_code=r.category_code AND t.subtype=r.subtype WHERE t.code IS NULL) THEN RAISE EXCEPTION 'Unknown trailer profile'; END IF;
 IF EXISTS(SELECT 1 FROM tractopia.trailer_cargo_compatibility WHERE transport_form_code IN ('compressed-gas','liquefied-gas')) THEN RAISE EXCEPTION 'Gas unexpectedly enabled'; END IF;
 SELECT code INTO STRICT dry FROM tractopia.trailer_models WHERE world_id='eu' AND category_code='dry-van' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT cold FROM tractopia.trailer_models WHERE world_id='eu' AND category_code='refrigerated' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT flat FROM tractopia.trailer_models WHERE world_id='eu' AND category_code='flatbed' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT chem FROM tractopia.trailer_models WHERE world_id='eu' AND category_code='liquid-tanker' AND subtype='chemical' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT fuel FROM tractopia.trailer_models WHERE world_id='eu' AND category_code='liquid-tanker' AND subtype='fuel' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT construction FROM tractopia.trailer_models WHERE world_id='eu' AND category_code='tipper' AND subtype='construction' ORDER BY code LIMIT 1;
 -- Representative checks beyond the exact all-items coverage comparison.
 IF NOT tractopia.trailer_can_carry(dry,'energy-npk-granular-fertilizer','bags-and-sacks',5,5,2000) THEN RAISE EXCEPTION 'Packaged fertilizer'; END IF;
 IF NOT tractopia.trailer_can_carry(cold,'medical-influenza-vaccines','boxes-and-cartons',1,1,2000) OR tractopia.trailer_can_carry(dry,'medical-influenza-vaccines','boxes-and-cartons',1,1,2000) THEN RAISE EXCEPTION 'Temperature controlled game profile'; END IF;
 IF NOT tractopia.trailer_can_carry(flat,'industrial-low-voltage-power-cables','rolls-and-coils',1,1,2000) THEN RAISE EXCEPTION 'Cable coils'; END IF;
 IF NOT tractopia.trailer_can_carry(chem,'energy-npk-liquid-fertilizer','bulk-liquid',5,5,2000) OR tractopia.trailer_can_carry(fuel,'energy-npk-liquid-fertilizer','bulk-liquid',5,5,2000) THEN RAISE EXCEPTION 'Liquid fertilizer tanker profile'; END IF;
 IF NOT tractopia.trailer_can_carry(construction,'waste-recovered-flat-glass','loose-dry-bulk',5,5,2000) THEN RAISE EXCEPTION 'Dry recycling'; END IF;
 IF tractopia.trailer_can_carry(chem,'construction-ready-mix-structural-concrete','bulk-liquid',5,5,2000) OR tractopia.trailer_can_carry(fuel,'energy-automotive-lpg','liquefied-gas',5,5,2000) THEN RAISE EXCEPTION 'Special trailers must remain unavailable'; END IF;
 RAISE NOTICE 'PASS CAR-006.5 cargo review: 3019 approved items, 91 explicitly deferred, exact set verified';
END $$;
ROLLBACK TO SAVEPOINT trailer_regression;
COMMIT;
SELECT world_id,count(*) AS models FROM tractopia.trailer_models GROUP BY world_id ORDER BY world_id;
