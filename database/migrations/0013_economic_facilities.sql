BEGIN;
CREATE TABLE tractopia.economic_facilities (
 id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 city_id bigint NOT NULL REFERENCES tractopia.cities(id),
 name text NOT NULL CHECK (btrim(name)<>''),
 facility_type text NOT NULL CHECK (facility_type IN ('factory','mine','quarry','refinery','oil_gas','farm','food_processing','forestry','port','freight_terminal','border_crossing','remote_supply','warehouse','other')),
 economic_sector text NOT NULL CHECK (btrim(economic_sector)<>''),
 latitude numeric NOT NULL CHECK (latitude BETWEEN -90 AND 90),
 longitude numeric NOT NULL CHECK (longitude BETWEEN -180 AND 180),
 source_id bigint NOT NULL REFERENCES tractopia.geo_sources(id),
 source_record_id text NOT NULL CHECK (btrim(source_record_id)<>''),
 source_url text NOT NULL CHECK (source_url ~ '^https?://'),
 source_batch_id bigint REFERENCES tractopia.geo_import_batches(id),
 verified_at timestamptz,
 active boolean NOT NULL DEFAULT false,
 UNIQUE(source_id,source_record_id),
 CHECK (NOT active OR verified_at IS NOT NULL)
);
CREATE INDEX economic_facilities_city_idx ON tractopia.economic_facilities(city_id);
CREATE INDEX economic_facilities_type_idx ON tractopia.economic_facilities(facility_type);
COMMIT;
