BEGIN;
ALTER TABLE tractopia.system_logistics_centres DROP COLUMN trucks_per_hour;
ALTER TABLE tractopia.system_logistics_centres ADD COLUMN trucks_per_hour numeric GENERATED ALWAYS AS (handling_bays::numeric*60/NULLIF(handling_minutes,0)) STORED;
COMMIT;
