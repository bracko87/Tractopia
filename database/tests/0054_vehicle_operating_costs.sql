BEGIN;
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
ROLLBACK;
