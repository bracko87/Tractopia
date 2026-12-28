BEGIN;
DO $$
BEGIN
 IF (SELECT count(*) FROM tractopia.countries WHERE world_id='eu') <> 47 OR (SELECT count(*) FROM tractopia.countries WHERE world_id='na') <> 3 THEN RAISE EXCEPTION 'Country counts mismatch'; END IF;
 IF NOT EXISTS(SELECT 1 FROM tractopia.countries WHERE iso2='TR' AND coverage='full') OR NOT EXISTS(SELECT 1 FROM tractopia.countries WHERE iso2='RU' AND coverage='western Russia up to Urals') OR NOT EXISTS(SELECT 1 FROM tractopia.countries WHERE iso2='US' AND coverage='contiguous 48 states and Alaska') OR NOT EXISTS(SELECT 1 FROM tractopia.countries WHERE iso2='MX' AND coverage='six northern border states') THEN RAISE EXCEPTION 'Coverage mismatch'; END IF;
 IF EXISTS(SELECT 1 FROM tractopia.countries WHERE iso2 IN ('GL','AQ')) THEN RAISE EXCEPTION 'Excluded country'; END IF;
 RAISE NOTICE 'PASS: 50 country records and approved coverage';
END $$;
ROLLBACK;
