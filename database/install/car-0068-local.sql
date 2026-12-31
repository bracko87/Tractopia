-- Generated local-only atomic installer. Do not edit; use generator.
BEGIN;
DO $$ BEGIN
 IF current_database()<>'tractopia_dev' OR (inet_server_addr() IS NOT NULL AND inet_server_addr() NOT IN ('127.0.0.1'::inet,'::1'::inet)) THEN RAISE EXCEPTION 'Local Tractopia database required'; END IF;
 IF NOT EXISTS(SELECT 1 FROM tractopia.schema_migrations WHERE version='0053_vehicle_acquisition') THEN RAISE EXCEPTION 'Complete CAR-006.7 first'; END IF;
END $$;
-- Preserve the existing ledger and unique purchase links; multiple services per vehicle are allowed.
ALTER TABLE tractopia.company_financial_transactions
 DROP CONSTRAINT company_financial_transactions_kind_check,
 DROP CONSTRAINT company_financial_transactions_check,
 DROP CONSTRAINT company_financial_transactions_truck_id_key,
 DROP CONSTRAINT company_financial_transactions_trailer_id_key,
 ADD COLUMN service_condition_before numeric(5,2),
 ADD CONSTRAINT company_financial_transactions_kind_check CHECK(kind IN ('opening-capital','truck-purchase','trailer-purchase','truck-maintenance','trailer-maintenance')),
 ADD CONSTRAINT company_financial_transactions_shape CHECK(
 (kind='opening-capital' AND amount=250000 AND balance_after=250000 AND request_id IS NULL AND model_code IS NULL AND grade IS NULL AND truck_id IS NULL AND trailer_id IS NULL AND service_condition_before IS NULL)
 OR (kind IN ('truck-purchase','trailer-purchase') AND amount<0 AND request_id IS NOT NULL AND model_code IS NOT NULL AND grade IS NOT NULL AND grade IN ('new','excellent','good','fair') AND service_condition_before IS NULL AND ((kind='truck-purchase' AND truck_id IS NOT NULL AND trailer_id IS NULL) OR (kind='trailer-purchase' AND trailer_id IS NOT NULL AND truck_id IS NULL)))
 OR (kind IN ('truck-maintenance','trailer-maintenance') AND amount<0 AND request_id IS NOT NULL AND model_code IS NOT NULL AND grade IS NULL AND service_condition_before IS NOT NULL AND service_condition_before>=0 AND service_condition_before<100 AND ((kind='truck-maintenance' AND truck_id IS NOT NULL AND trailer_id IS NULL) OR (kind='trailer-maintenance' AND trailer_id IS NOT NULL AND truck_id IS NULL))));
CREATE UNIQUE INDEX company_one_truck_purchase ON tractopia.company_financial_transactions(truck_id) WHERE kind='truck-purchase';
CREATE UNIQUE INDEX company_one_trailer_purchase ON tractopia.company_financial_transactions(trailer_id) WHERE kind='trailer-purchase';
-- Six static class rates; fixed prices in the world's currency per litre.
CREATE FUNCTION tractopia.fuel_cost_estimate(p_world text,p_class text,p_km numeric,p_load_pct numeric)
RETURNS jsonb LANGUAGE sql IMMUTABLE SET search_path=pg_catalog,tractopia AS $$
 SELECT jsonb_build_object('litres',round(litres,2),'cost',round(litres*unit_price,2),'price_per_litre',unit_price,'litres_per_100km',round(rate,2),'distance_km',p_km,'load_pct',p_load_pct,'currency',CASE WHEN p_world='eu' THEN 'EUR' ELSE 'USD' END)
 FROM (VALUES ('light-rigid',12,18),('medium-rigid',18,24),('heavy-rigid',25,32),('standard-tractor',29,35),('long-distance-tractor',26,32),('heavy-duty-tractor',38,50)) s(class,empty_rate,full_rate)
 CROSS JOIN LATERAL (SELECT s.empty_rate+(s.full_rate-s.empty_rate)*p_load_pct/100 AS rate,CASE WHEN p_world='eu' THEN 1.60::numeric ELSE 1.05::numeric END unit_price) r
 CROSS JOIN LATERAL (SELECT p_km*rate/100 AS litres) f
 WHERE p_world IN ('eu','na') AND class=p_class AND p_km BETWEEN 0 AND 100000 AND p_load_pct BETWEEN 0 AND 100;
$$;
REVOKE ALL ON FUNCTION tractopia.fuel_cost_estimate(text,text,numeric,numeric) FROM PUBLIC;
-- Preview only; these functions do not mutate mileage, condition, or balances.
CREATE FUNCTION tractopia.vehicle_condition_after_distance(p_kind text,p_model text,p_condition numeric,p_km numeric)
RETURNS numeric LANGUAGE sql STABLE SET search_path=pg_catalog,tractopia AS $$
 SELECT round(greatest(0,p_condition-(base_rate*p_km/1000*100/durability)),2)
 FROM (SELECT durability,0.40::numeric base_rate FROM tractopia.truck_models WHERE p_kind='truck' AND code=p_model
 UNION ALL SELECT durability,0.20::numeric FROM tractopia.trailer_models WHERE p_kind='trailer' AND code=p_model) m
 WHERE p_condition BETWEEN 0 AND 100 AND p_km BETWEEN 0 AND 100000;
$$;
CREATE FUNCTION tractopia.vehicle_condition_status(p_condition numeric)
RETURNS text LANGUAGE sql IMMUTABLE SET search_path=pg_catalog,tractopia AS $$
 SELECT CASE WHEN p_condition BETWEEN 0 AND 100 THEN CASE WHEN p_condition<40 THEN 'maintenance-required' WHEN p_condition<60 THEN 'maintenance-recommended' ELSE 'available' END ELSE NULL END;
$$;
CREATE FUNCTION tractopia.vehicle_maintenance_price(p_kind text,p_reference_price integer,p_factor numeric,p_condition numeric)
RETURNS bigint LANGUAGE sql IMMUTABLE SET search_path=pg_catalog,tractopia AS $$
 SELECT CASE WHEN p_condition=100 THEN 0 ELSE greatest(1,round(p_reference_price*p_factor*(100-p_condition)*CASE WHEN p_kind='truck' THEN 0.0015 ELSE 0.001 END)::bigint) END
 WHERE p_kind IN ('truck','trailer') AND p_reference_price>0 AND p_factor>0 AND p_condition BETWEEN 0 AND 100;
$$;
REVOKE ALL ON FUNCTION tractopia.vehicle_condition_after_distance(text,text,numeric,numeric),tractopia.vehicle_condition_status(numeric),tractopia.vehicle_maintenance_price(text,integer,numeric,numeric) FROM PUBLIC;
-- Quote is scoped to the local-admin company, not a caller-provided company id.
CREATE FUNCTION tractopia.vehicle_maintenance_quote(p_world text,p_fleet text)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,tractopia AS $$
 SELECT jsonb_build_object('fleet_id',p_fleet,'condition_pct',v.condition_pct,'price',tractopia.vehicle_maintenance_price(v.kind,v.price,v.maintenance_factor,v.condition_pct),'status',tractopia.vehicle_condition_status(v.condition_pct),'currency',w.currency)
 FROM (SELECT t.company_id,t.world_id,t.condition_pct,m.reference_price price,m.maintenance_factor,'truck' kind FROM tractopia.company_trucks t JOIN tractopia.truck_models m ON m.code=t.model_code WHERE t.id=CASE WHEN p_fleet ~ '^TR-[1-9][0-9]{0,17}$' THEN substring(p_fleet,4)::bigint END
 UNION ALL SELECT t.company_id,t.world_id,t.condition_pct,m.purchase_price,m.maintenance_factor,'trailer' FROM tractopia.company_trailers t JOIN tractopia.trailer_models m ON m.code=t.model_code WHERE t.id=CASE WHEN p_fleet ~ '^TL-[1-9][0-9]{0,17}$' THEN substring(p_fleet,4)::bigint END) v
 JOIN tractopia.companies c ON c.id=v.company_id AND c.world_id=v.world_id JOIN tractopia.players p ON p.id=c.owner_id JOIN tractopia.worlds w ON w.id=v.world_id
 WHERE v.world_id=p_world AND p.username='local-admin';
$$;
REVOKE ALL ON FUNCTION tractopia.vehicle_maintenance_quote(text,text) FROM PUBLIC;
CREATE FUNCTION tractopia.service_vehicle(p_world text,p_fleet text,p_expected_condition numeric,p_expected_price bigint,p_request uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,tractopia AS $$
DECLARE cid bigint; funds bigint; k text; aid bigint; v record; cost bigint; previous tractopia.company_financial_transactions%ROWTYPE; tid bigint; rid bigint; tx bigint;
BEGIN
 IF p_world IS NULL OR p_world NOT IN ('eu','na') OR p_fleet IS NULL OR p_fleet !~ '^(TR|TL)-[1-9][0-9]{0,17}$' OR p_expected_condition IS NULL OR p_expected_condition NOT BETWEEN 0 AND 100 OR p_expected_price IS NULL OR p_expected_price<=0 OR p_request IS NULL THEN RAISE EXCEPTION 'INVALID_REQUEST' USING ERRCODE='P0001'; END IF;
 k:=CASE WHEN left(p_fleet,3)='TR-' THEN 'truck' ELSE 'trailer' END; aid:=substring(p_fleet,4)::bigint;
 SELECT c.id,a.balance INTO cid,funds FROM tractopia.companies c JOIN tractopia.players p ON p.id=c.owner_id JOIN tractopia.company_accounts a ON a.company_id=c.id AND a.world_id=c.world_id WHERE c.world_id=p_world AND p.username='local-admin' FOR UPDATE OF a;
 IF NOT FOUND THEN RAISE EXCEPTION 'COMPANY_NOT_FOUND' USING ERRCODE='P0001'; END IF;
 SELECT * INTO previous FROM tractopia.company_financial_transactions WHERE company_id=cid AND request_id=p_request;
 IF FOUND THEN
  IF previous.kind<>(k||'-maintenance') OR coalesce(previous.truck_id,previous.trailer_id) IS DISTINCT FROM aid OR previous.service_condition_before IS DISTINCT FROM p_expected_condition OR previous.amount<>-p_expected_price THEN RAISE EXCEPTION 'REQUEST_CONFLICT' USING ERRCODE='P0001'; END IF;
  RETURN jsonb_build_object('transaction_id',previous.id,'fleet_id',p_fleet,'price',-previous.amount,'balance',funds,'condition_pct',100,'replayed',true);
 END IF;
 -- Dispatch is not connected yet, so all owned vehicles are idle. A future dispatch integration must check/lock assignment here.
 IF k='truck' THEN
  SELECT t.condition_pct,t.model_code,m.reference_price price,m.maintenance_factor INTO v FROM tractopia.company_trucks t JOIN tractopia.truck_models m ON m.code=t.model_code WHERE t.id=aid AND t.company_id=cid AND t.world_id=p_world FOR UPDATE OF t;tid:=aid;
 ELSE
  SELECT t.condition_pct,t.model_code,m.purchase_price price,m.maintenance_factor INTO v FROM tractopia.company_trailers t JOIN tractopia.trailer_models m ON m.code=t.model_code WHERE t.id=aid AND t.company_id=cid AND t.world_id=p_world FOR UPDATE OF t;rid:=aid;
 END IF;
 IF NOT FOUND THEN RAISE EXCEPTION 'VEHICLE_NOT_FOUND' USING ERRCODE='P0001'; END IF;
 IF v.condition_pct=100 THEN RAISE EXCEPTION 'ALREADY_SERVICED' USING ERRCODE='P0001'; END IF;
 cost:=tractopia.vehicle_maintenance_price(k,v.price,v.maintenance_factor,v.condition_pct);
 IF v.condition_pct<>p_expected_condition OR cost<>p_expected_price THEN RAISE EXCEPTION 'PRICE_CHANGED' USING ERRCODE='P0001'; END IF;
 IF funds<cost THEN RAISE EXCEPTION 'INSUFFICIENT_FUNDS' USING ERRCODE='P0001'; END IF;
 IF k='truck' THEN UPDATE tractopia.company_trucks SET condition_pct=100 WHERE id=tid;
 ELSE UPDATE tractopia.company_trailers SET condition_pct=100 WHERE id=rid; END IF;
 UPDATE tractopia.company_accounts SET balance=balance-cost WHERE company_id=cid RETURNING balance INTO funds;
 INSERT INTO tractopia.company_financial_transactions(company_id,world_id,amount,balance_after,kind,request_id,model_code,truck_id,trailer_id,service_condition_before)
 VALUES(cid,p_world,-cost,funds,k||'-maintenance',p_request,v.model_code,tid,rid,v.condition_pct) RETURNING id INTO tx;
 RETURN jsonb_build_object('transaction_id',tx,'fleet_id',p_fleet,'price',cost,'balance',funds,'condition_pct',100,'replayed',false);
END $$;
REVOKE ALL ON FUNCTION tractopia.service_vehicle(text,text,numeric,bigint,uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION tractopia.fuel_cost_estimate(text,text,numeric,numeric),tractopia.vehicle_maintenance_quote(text,text),tractopia.service_vehicle(text,text,numeric,bigint,uuid) TO tractopia_local_api;
-- Only original purchases determine displayed purchase price, never a service transaction.
CREATE OR REPLACE FUNCTION tractopia.company_vehicle_fleet(p_world text)
RETURNS TABLE(fleet_id text,kind text,manufacturer text,model_name text,category text,body_type text,payload_t integer,capacity integer,capacity_unit text,condition_pct numeric,distance_km bigint,purchase_price bigint,status text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,tractopia AS $$
 SELECT 'TR-'||t.id,'truck',f.manufacturer,f.model_name,m.truck_class,m.body_type,m.payload_t,m.capacity,CASE WHEN m.capacity IS NOT NULL THEN 'm3' ELSE NULL END,t.condition_pct,t.distance_km,-x.amount,tractopia.vehicle_condition_status(t.condition_pct)
 FROM tractopia.company_trucks t JOIN tractopia.companies c ON c.id=t.company_id JOIN tractopia.players p ON p.id=c.owner_id JOIN tractopia.truck_models m ON m.code=t.model_code JOIN tractopia.truck_families f ON f.code=m.family_code LEFT JOIN tractopia.company_financial_transactions x ON x.truck_id=t.id AND x.kind='truck-purchase' WHERE t.world_id=p_world AND p.username='local-admin'
 UNION ALL
 SELECT 'TL-'||t.id,'trailer',m.manufacturer,m.model_name,m.category_code,m.subtype,m.payload_t,m.capacity,tc.capacity_unit,t.condition_pct,t.distance_km,-x.amount,tractopia.vehicle_condition_status(t.condition_pct)
 FROM tractopia.company_trailers t JOIN tractopia.companies c ON c.id=t.company_id JOIN tractopia.players p ON p.id=c.owner_id JOIN tractopia.trailer_models m ON m.code=t.model_code JOIN tractopia.trailer_categories tc ON tc.code=m.category_code LEFT JOIN tractopia.company_financial_transactions x ON x.trailer_id=t.id AND x.kind='trailer-purchase' WHERE t.world_id=p_world AND p.username='local-admin';
$$;
INSERT INTO tractopia.schema_migrations(version) VALUES ('0054_vehicle_operating_costs');
SAVEPOINT operating_regression;
DO $$
DECLARE cid bigint; na bigint; other bigint; other_player bigint; truck record; trailer record; t record; e jsonb; q jsonb; result jsonb; replay jsonb; truck_fleet text; trailer_fleet text; other_id bigint; previous_balance bigint; expected bigint; req uuid:='00000000-0000-4000-8000-000000000068'; original_price bigint; original_mileage bigint; second_price bigint; cnt bigint;
BEGIN
 -- Independent calculator checks at empty, half and full load for every class and world.
 FOR t IN SELECT * FROM (VALUES ('light-rigid',12,18),('medium-rigid',18,24),('heavy-rigid',25,32),('standard-tractor',29,35),('long-distance-tractor',26,32),('heavy-duty-tractor',38,50)) s(cls,empty_rate,full_rate) LOOP
  e:=tractopia.fuel_cost_estimate('eu',t.cls,100,0);
  IF (e->>'litres')::numeric<>t.empty_rate OR (e->>'cost')::numeric<>t.empty_rate*1.60 OR e->>'currency'<>'EUR' THEN RAISE EXCEPTION 'Empty EU fuel'; END IF;
  e:=tractopia.fuel_cost_estimate('na',t.cls,200,50);
  IF (e->>'litres')::numeric<>t.empty_rate+t.full_rate OR (e->>'cost')::numeric<>(t.empty_rate+t.full_rate)*1.05 OR e->>'currency'<>'USD' THEN RAISE EXCEPTION 'Half NA fuel'; END IF;
  e:=tractopia.fuel_cost_estimate('eu',t.cls,500,100);
  IF (e->>'litres')::numeric<>t.full_rate*5 OR (e->>'cost')::numeric<>t.full_rate*8 THEN RAISE EXCEPTION 'Loaded EU fuel'; END IF;
 END LOOP;
 IF tractopia.fuel_cost_estimate('xx','light-rigid',100,0) IS NOT NULL OR tractopia.fuel_cost_estimate('eu','invalid',100,0) IS NOT NULL OR tractopia.fuel_cost_estimate('eu','light-rigid',-1,0) IS NOT NULL OR tractopia.fuel_cost_estimate('eu','light-rigid',100,101) IS NOT NULL OR tractopia.fuel_cost_estimate('eu','light-rigid',100,NULL) IS NOT NULL THEN RAISE EXCEPTION 'Invalid estimate accepted'; END IF;
 IF (tractopia.fuel_cost_estimate('eu','light-rigid',0,50)->>'cost')::numeric<>0 THEN RAISE EXCEPTION 'Zero distance'; END IF;
 -- Every actual model has deterministic wear adjusted by durability; no mutation.
 FOR t IN SELECT code,durability,'truck' kind,0.40::numeric base_rate FROM tractopia.truck_models UNION ALL SELECT code,durability,'trailer',0.20::numeric FROM tractopia.trailer_models LOOP
  IF tractopia.vehicle_condition_after_distance(t.kind,t.code,85,1000)<>round(85-t.base_rate*100/t.durability,2) OR tractopia.vehicle_condition_after_distance(t.kind,t.code,85,0)<>85 OR tractopia.vehicle_condition_after_distance(t.kind,t.code,0,1000)<>0 OR tractopia.vehicle_condition_after_distance(t.kind,t.code,85,-1) IS NOT NULL THEN RAISE EXCEPTION 'Wear mismatch: %',t.code; END IF;
 END LOOP;
 IF tractopia.vehicle_condition_status(100)<>'available' OR tractopia.vehicle_condition_status(60)<>'available' OR tractopia.vehicle_condition_status(59.99)<>'maintenance-recommended' OR tractopia.vehicle_condition_status(40)<>'maintenance-recommended' OR tractopia.vehicle_condition_status(39.99)<>'maintenance-required' OR tractopia.vehicle_condition_status(0)<>'maintenance-required' THEN RAISE EXCEPTION 'Condition status boundary'; END IF;
 IF tractopia.vehicle_maintenance_price('truck',120000,1,85)<>2700 OR tractopia.vehicle_maintenance_price('trailer',50000,1,70)<>1500 OR tractopia.vehicle_maintenance_price('truck',120000,1,100)<>0 OR tractopia.vehicle_maintenance_price('truck',120000,1.2,85)<>3240 THEN RAISE EXCEPTION 'Service formula'; END IF;
 -- All mutations in this regression roll back, including fixture wear and funding.
 INSERT INTO tractopia.companies(world_id,name,headquarters,owner_id) SELECT 'eu','Maintenance Test EU','Hamburg, Germany',id FROM tractopia.players WHERE username='local-admin' ON CONFLICT(owner_id,world_id) DO NOTHING;
 INSERT INTO tractopia.companies(world_id,name,headquarters,owner_id) SELECT 'na','Maintenance Test NA','Chicago, USA',id FROM tractopia.players WHERE username='local-admin' ON CONFLICT(owner_id,world_id) DO NOTHING;
 SELECT c.id INTO STRICT cid FROM tractopia.companies c JOIN tractopia.players p ON p.id=c.owner_id WHERE c.world_id='eu' AND p.username='local-admin';
 SELECT c.id INTO STRICT na FROM tractopia.companies c JOIN tractopia.players p ON p.id=c.owner_id WHERE c.world_id='na' AND p.username='local-admin';
 SELECT balance INTO previous_balance FROM tractopia.company_accounts WHERE company_id=na;
 UPDATE tractopia.company_accounts SET balance=250000 WHERE company_id=cid;
 SELECT * INTO STRICT truck FROM tractopia.vehicle_market('eu','truck','good') ORDER BY price LIMIT 1;
 SELECT * INTO STRICT trailer FROM tractopia.vehicle_market('eu','trailer','fair') ORDER BY price LIMIT 1;
 result:=tractopia.acquire_vehicle('eu','truck',truck.model_code,'good',truck.price,'00000000-0000-4000-8000-000000000069');truck_fleet:=result->>'fleet_id';
 result:=tractopia.acquire_vehicle('eu','trailer',trailer.model_code,'fair',trailer.price,'00000000-0000-4000-8000-000000000070');trailer_fleet:=result->>'fleet_id';
 expected:=250000-truck.price-trailer.price;
 SELECT purchase_price,distance_km INTO STRICT original_price,original_mileage FROM tractopia.company_vehicle_fleet('eu') WHERE fleet_id=truck_fleet;
 q:=tractopia.vehicle_maintenance_quote('eu',truck_fleet);
 IF (q->>'condition_pct')::numeric<>70 OR (q->>'price')::bigint<>(SELECT round(reference_price*maintenance_factor*30*0.0015)::bigint FROM tractopia.truck_models WHERE code=truck.model_code) THEN RAISE EXCEPTION 'Truck quote'; END IF;
 IF tractopia.vehicle_maintenance_quote('na',truck_fleet) IS NOT NULL THEN RAISE EXCEPTION 'Cross-region quote'; END IF;
 BEGIN PERFORM tractopia.service_vehicle('na',truck_fleet,70,(q->>'price')::bigint,req);RAISE EXCEPTION 'Cross-region service accepted';EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'VEHICLE_NOT_FOUND' THEN RAISE;END IF;END;
 BEGIN PERFORM tractopia.service_vehicle('eu',truck_fleet,70,1,req);RAISE EXCEPTION 'Wrong service price accepted';EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'PRICE_CHANGED' THEN RAISE;END IF;END;
 BEGIN PERFORM tractopia.service_vehicle('eu',truck_fleet,69,(q->>'price')::bigint,req);RAISE EXCEPTION 'Stale condition accepted';EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'PRICE_CHANGED' THEN RAISE;END IF;END;
 IF (SELECT balance FROM tractopia.company_accounts WHERE company_id=cid)<>expected THEN RAISE EXCEPTION 'Quote/failed charge mutated funds'; END IF;
 result:=tractopia.service_vehicle('eu',truck_fleet,70,(q->>'price')::bigint,req);expected:=expected-(q->>'price')::bigint;
 IF (result->>'balance')::bigint<>expected OR (result->>'condition_pct')::numeric<>100 OR (result->>'replayed')::boolean THEN RAISE EXCEPTION 'Truck service result'; END IF;
 replay:=tractopia.service_vehicle('eu',truck_fleet,70,(q->>'price')::bigint,req);
 IF NOT (replay->>'replayed')::boolean OR replay->>'transaction_id'<>result->>'transaction_id' OR (SELECT balance FROM tractopia.company_accounts WHERE company_id=cid)<>expected THEN RAISE EXCEPTION 'Service retry charged twice'; END IF;
 BEGIN PERFORM tractopia.service_vehicle('eu',truck_fleet,69,(q->>'price')::bigint,req);RAISE EXCEPTION 'Request conflict accepted';EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'REQUEST_CONFLICT' THEN RAISE;END IF;END;
 BEGIN PERFORM tractopia.service_vehicle('eu',truck_fleet,100,1,'00000000-0000-4000-8000-000000000071');RAISE EXCEPTION 'Already serviced accepted';EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'ALREADY_SERVICED' THEN RAISE;END IF;END;
 IF (SELECT count(*) FROM tractopia.company_vehicle_fleet('eu') WHERE fleet_id=truck_fleet)<>1 OR NOT EXISTS(SELECT 1 FROM tractopia.company_vehicle_fleet('eu') WHERE fleet_id=truck_fleet AND purchase_price=original_price AND distance_km=original_mileage AND condition_pct=100) THEN RAISE EXCEPTION 'Original purchase price, mileage or unique fleet row lost'; END IF;
 -- A second distinct service after fixture wear must retain the original purchase ledger link.
 UPDATE tractopia.company_trucks SET condition_pct=39.99 WHERE 'TR-'||id=truck_fleet;
 IF NOT EXISTS(SELECT 1 FROM tractopia.company_vehicle_fleet('eu') WHERE fleet_id=truck_fleet AND status='maintenance-required') THEN RAISE EXCEPTION 'Unavailable vehicle status'; END IF;
 q:=tractopia.vehicle_maintenance_quote('eu',truck_fleet);second_price:=(q->>'price')::bigint;
 result:=tractopia.service_vehicle('eu',truck_fleet,39.99,second_price,'00000000-0000-4000-8000-000000000072');expected:=expected-second_price;
 IF (result->>'balance')::bigint<>expected OR (SELECT count(*) FROM tractopia.company_financial_transactions WHERE company_id=cid AND truck_id=substring(truck_fleet,4)::bigint AND kind='truck-maintenance')<>2 OR (SELECT count(*) FROM tractopia.company_vehicle_fleet('eu') WHERE fleet_id=truck_fleet AND purchase_price=original_price AND distance_km=original_mileage)<>1 THEN RAISE EXCEPTION 'Repeated service corrupted ledger'; END IF;
 q:=tractopia.vehicle_maintenance_quote('eu',trailer_fleet);
 IF (q->>'condition_pct')::numeric<>55 OR (q->>'price')::bigint<>(SELECT round(purchase_price*maintenance_factor*45*0.001)::bigint FROM tractopia.trailer_models WHERE code=trailer.model_code) THEN RAISE EXCEPTION 'Trailer quote'; END IF;
 UPDATE tractopia.company_accounts SET balance=0 WHERE company_id=cid;
 SELECT count(*) INTO cnt FROM tractopia.company_financial_transactions WHERE company_id=cid;
 BEGIN PERFORM tractopia.service_vehicle('eu',trailer_fleet,55,(q->>'price')::bigint,'00000000-0000-4000-8000-000000000073');RAISE EXCEPTION 'Overspend accepted';EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'INSUFFICIENT_FUNDS' THEN RAISE;END IF;END;
 IF (SELECT count(*) FROM tractopia.company_financial_transactions WHERE company_id=cid)<>cnt OR (SELECT balance FROM tractopia.company_accounts WHERE company_id=cid)<>0 OR NOT EXISTS(SELECT 1 FROM tractopia.company_vehicle_fleet('eu') WHERE fleet_id=trailer_fleet AND condition_pct=55 AND distance_km=450000) THEN RAISE EXCEPTION 'Failed service leaked changes'; END IF;
 UPDATE tractopia.company_accounts SET balance=expected WHERE company_id=cid;
 result:=tractopia.service_vehicle('eu',trailer_fleet,55,(q->>'price')::bigint,'00000000-0000-4000-8000-000000000073');expected:=expected-(q->>'price')::bigint;
 IF (result->>'balance')::bigint<>expected OR NOT EXISTS(SELECT 1 FROM tractopia.company_vehicle_fleet('eu') WHERE fleet_id=trailer_fleet AND condition_pct=100 AND distance_km=450000 AND purchase_price=trailer.price) OR (SELECT balance FROM tractopia.company_accounts WHERE company_id=na)<>previous_balance THEN RAISE EXCEPTION 'Trailer service or world isolation'; END IF;
 INSERT INTO tractopia.players(username,role) VALUES('maintenance-test-'||txid_current(),'player') RETURNING id INTO other_player;
 INSERT INTO tractopia.companies(world_id,name,headquarters,owner_id) VALUES('eu','Other maintenance company','Paris',other_player) RETURNING id INTO other;
 INSERT INTO tractopia.company_trucks(company_id,world_id,model_code,condition_pct) VALUES(other,'eu',truck.model_code,50) RETURNING id INTO other_id;
 IF tractopia.vehicle_maintenance_quote('eu','TR-'||other_id) IS NOT NULL THEN RAISE EXCEPTION 'Other owner quote leaked'; END IF;
 BEGIN PERFORM tractopia.service_vehicle('eu','TR-'||other_id,50,100,'00000000-0000-4000-8000-000000000074');RAISE EXCEPTION 'Other owner serviced';EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'VEHICLE_NOT_FOUND' THEN RAISE;END IF;END;
 IF has_table_privilege('tractopia_local_api','tractopia.company_accounts','UPDATE') OR has_table_privilege('tractopia_local_api','tractopia.company_trucks','UPDATE') OR has_table_privilege('tractopia_local_api','tractopia.company_financial_transactions','INSERT') OR has_function_privilege('tractopia_local_api','tractopia.vehicle_condition_after_distance(text,text,numeric,numeric)','EXECUTE') OR NOT has_function_privilege('tractopia_local_api','tractopia.service_vehicle(text,text,numeric,bigint,uuid)','EXECUTE') THEN RAISE EXCEPTION 'Permissions expanded'; END IF;
 RAISE NOTICE 'PASS CAR-006.8: fuel estimates, all 739 wear profiles, thresholds, atomic service, multiple services, retry, price, funds, region, owner and grants';
END $$;
ROLLBACK TO SAVEPOINT operating_regression;
COMMIT;
