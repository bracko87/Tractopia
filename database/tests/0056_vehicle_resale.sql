BEGIN;
DO $$
DECLARE cid bigint; na bigint; p_id bigint; other_player bigint; other_company bigint; other_id text; t record; tr record; c record; purchase jsonb; tp jsonb; quote jsonb; result jsonb; replay jsonb; tid text; tlid text; old_balance bigint; balance_before bigint; before_count bigint; trailer_count bigint; original_mileage bigint; maintenance jsonb; service_request uuid:=gen_random_uuid(); sale_request uuid:=gen_random_uuid(); req uuid:=gen_random_uuid(); other_req uuid:=gen_random_uuid(); sale_price bigint; current_count bigint; t_model text;
BEGIN
 -- Formula: all purchase grades, both asset types, whole 0–100 condition and cap after service.
 FOR t IN SELECT * FROM (VALUES ('truck'),('trailer')) v(kind) CROSS JOIN LATERAL tractopia.vehicle_purchase_tiers(v.kind) tier LOOP
  FOR i IN 0..100 LOOP
   IF tractopia.vehicle_resale_price(100003,t.condition_pct,i) IS DISTINCT FROM floor(100003::numeric*0.8*least(1,i::numeric/t.condition_pct))::bigint THEN RAISE EXCEPTION 'Formula % %',t.grade,i; END IF;
  END LOOP;
 END LOOP;
 IF tractopia.vehicle_resale_price(100000,100,80)<>64000 OR tractopia.vehicle_resale_price(100000,70,100)<>80000 OR tractopia.vehicle_resale_price(100000,70,35)<>40000 OR tractopia.vehicle_resale_price(100000,100,0)<>0 OR tractopia.vehicle_resale_price(100000,0,100) IS NOT NULL OR tractopia.vehicle_resale_price(100000,100,'NaN') IS NOT NULL THEN RAISE EXCEPTION 'Resale formula examples'; END IF;
 SELECT id INTO STRICT p_id FROM tractopia.players WHERE username='local-admin';
 INSERT INTO tractopia.companies(world_id,name,headquarters,owner_id) VALUES('eu','Resale fixture EU','Hamburg, Germany',p_id),('na','Resale fixture NA','Chicago, USA',p_id) ON CONFLICT(owner_id,world_id) DO NOTHING;
 SELECT id INTO STRICT cid FROM tractopia.companies WHERE owner_id=p_id AND world_id='eu';
 SELECT id INTO STRICT na FROM tractopia.companies WHERE owner_id=p_id AND world_id='na';
 SELECT balance INTO old_balance FROM tractopia.company_accounts WHERE company_id=na;
 UPDATE tractopia.company_accounts SET balance=250000 WHERE company_id=cid;
 SELECT (tractopia.company_acquisition_summary('eu')->>'trucks')::bigint,(tractopia.company_acquisition_summary('eu')->>'trailers')::bigint INTO before_count,trailer_count;
 SELECT * INTO STRICT t FROM tractopia.vehicle_market('eu','truck','good') WHERE category='standard-tractor' ORDER BY price LIMIT 1;
 SELECT * INTO STRICT tr FROM tractopia.vehicle_market('eu','trailer','fair') WHERE category='curtainsider' ORDER BY price LIMIT 1;
 purchase:=tractopia.acquire_vehicle('eu','truck',t.model_code,'good',t.price,req);tid:=purchase->>'fleet_id';
 tp:=tractopia.acquire_vehicle('eu','trailer',tr.model_code,'fair',tr.price,gen_random_uuid());tlid:=tp->>'fleet_id';
 SELECT distance_km INTO STRICT original_mileage FROM tractopia.company_trucks WHERE 'TR-'||id=tid;
 SELECT i.code,m.transport_form_code INTO STRICT c FROM tractopia.trailer_cargo_compatibility b JOIN tractopia.cargo_items i ON i.subcategory_code=b.subcategory_code JOIN tractopia.cargo_item_transport_forms m ON m.cargo_item_id=i.id AND m.transport_form_code=b.transport_form_code WHERE b.category_code='curtainsider' LIMIT 1;
 IF tractopia.transport_readiness('eu','own-semi',tid,tlid,c.code,c.transport_form_code,1,1,'m3',NULL)->>'status'<>'ready' THEN RAISE EXCEPTION 'Pre-sale readiness'; END IF;
 -- Used truck service cannot push the resale above original paid-price cap.
 maintenance:=tractopia.vehicle_maintenance_quote('eu',tid);
 PERFORM tractopia.service_vehicle('eu',tid,70,(maintenance->>'price')::bigint,service_request);
 quote:=tractopia.vehicle_sale_quote('eu',tid);
 sale_price:=floor(t.price*0.8);
 IF (quote->>'price')::bigint<>sale_price OR (quote->>'purchase_condition_pct')::numeric<>70 OR (quote->>'condition_pct')::numeric<>100 OR (quote->>'purchase_price')::bigint<>t.price THEN RAISE EXCEPTION 'Serviced used quote'; END IF;
 SELECT balance INTO balance_before FROM tractopia.company_accounts WHERE company_id=cid;
 IF tractopia.vehicle_sale_quote('na',tid) IS NOT NULL THEN RAISE EXCEPTION 'Cross world quote'; END IF;
 BEGIN PERFORM tractopia.sell_vehicle('na',tid,100,sale_price,gen_random_uuid());RAISE EXCEPTION 'Cross world sale passed';EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'VEHICLE_NOT_FOUND' THEN RAISE;END IF;END;
 BEGIN PERFORM tractopia.sell_vehicle('eu',tid,99,sale_price,gen_random_uuid());RAISE EXCEPTION 'Stale condition passed';EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'PRICE_CHANGED' THEN RAISE;END IF;END;
 BEGIN PERFORM tractopia.sell_vehicle('eu',tid,100,sale_price+1,gen_random_uuid());RAISE EXCEPTION 'Wrong price passed';EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'PRICE_CHANGED' THEN RAISE;END IF;END;
 BEGIN PERFORM tractopia.sell_vehicle('eu',tid,100,sale_price,req);RAISE EXCEPTION 'Purchase request reused';EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'REQUEST_CONFLICT' THEN RAISE;END IF;END;
 IF (SELECT balance FROM tractopia.company_accounts WHERE company_id=cid)<>balance_before THEN RAISE EXCEPTION 'Failed sale changed funds'; END IF;
 -- Sell trailer first so the readiness guard demonstrates that the tractor alone isn't enough.
 UPDATE tractopia.company_trailers SET condition_pct=27.50 WHERE 'TL-'||id=tlid;
 quote:=tractopia.vehicle_sale_quote('eu',tlid);
 IF (quote->>'price')::bigint<>floor(tr.price*0.4) THEN RAISE EXCEPTION 'Used trailer depreciation'; END IF;
 result:=tractopia.sell_vehicle('eu',tlid,27.50,(quote->>'price')::bigint,gen_random_uuid());balance_before:=balance_before+(quote->>'price')::bigint;
 IF (result->>'balance')::bigint<>balance_before OR tractopia.vehicle_sale_quote('eu',tlid) IS NOT NULL OR tractopia.vehicle_maintenance_quote('eu',tlid) IS NOT NULL THEN RAISE EXCEPTION 'Trailer disposal guard'; END IF;
 IF tractopia.transport_readiness('eu','own-semi',tid,tlid,c.code,c.transport_form_code,1,1,'m3',NULL)->>'reason' NOT LIKE 'Trailer not found%' THEN RAISE EXCEPTION 'Sold trailer readiness'; END IF;
 IF (tractopia.company_acquisition_summary('eu')->>'trailers')::bigint<>trailer_count THEN RAISE EXCEPTION 'Trailer count'; END IF;
 result:=tractopia.sell_vehicle('eu',tid,100,sale_price,sale_request);
 IF (result->>'balance')::bigint<>balance_before+sale_price OR (result->>'replayed')::boolean THEN RAISE EXCEPTION 'Sale result'; END IF;
 replay:=tractopia.sell_vehicle('eu',tid,100,sale_price,sale_request);
 IF NOT (replay->>'replayed')::boolean OR replay->>'transaction_id'<>result->>'transaction_id' OR (SELECT balance FROM tractopia.company_accounts WHERE company_id=cid)<>balance_before+sale_price THEN RAISE EXCEPTION 'Sale retry double credit'; END IF;
 BEGIN PERFORM tractopia.sell_vehicle('eu',tid,100,sale_price,gen_random_uuid());RAISE EXCEPTION 'Double sale passed';EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'ALREADY_SOLD' THEN RAISE;END IF;END;
 BEGIN PERFORM tractopia.sell_vehicle('eu',tid,99,sale_price,sale_request);RAISE EXCEPTION 'Conflicting retry passed';EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'REQUEST_CONFLICT' THEN RAISE;END IF;END;
 BEGIN PERFORM tractopia.service_vehicle('eu',tid,100,1,gen_random_uuid());RAISE EXCEPTION 'Sold truck serviced';EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'VEHICLE_NOT_FOUND' THEN RAISE;END IF;END;
 IF tractopia.vehicle_maintenance_quote('eu',tid) IS NOT NULL OR tractopia.vehicle_sale_quote('eu',tid) IS NOT NULL OR EXISTS(SELECT 1 FROM tractopia.company_vehicle_fleet('eu') WHERE fleet_id IN (tid,tlid)) OR (tractopia.company_acquisition_summary('eu')->>'trucks')::bigint<>before_count THEN RAISE EXCEPTION 'Sold truck still active'; END IF;
 IF tractopia.transport_readiness('eu','customer-semi',tid,tr.model_code,c.code,c.transport_form_code,1,1,'m3',NULL)->>'reason' NOT LIKE 'Truck not found%' THEN RAISE EXCEPTION 'Sold truck readiness'; END IF;
 IF NOT EXISTS(SELECT 1 FROM tractopia.company_trucks WHERE 'TR-'||id=tid AND sold_at IS NOT NULL AND distance_km=original_mileage AND condition_pct=100) OR (SELECT count(*) FROM tractopia.company_financial_transactions WHERE company_id=cid AND truck_id=substring(tid,4)::bigint AND kind IN ('truck-purchase','truck-maintenance','truck-sale'))<>3 OR NOT EXISTS(SELECT 1 FROM tractopia.company_financial_transactions WHERE company_id=cid AND truck_id=substring(tid,4)::bigint AND kind='truck-sale' AND amount=sale_price AND sale_condition_pct=100) THEN RAISE EXCEPTION 'Original purchase, mileage or service history lost'; END IF;
 -- Completed purchase retry after resale remains historical, not a second acquisition.
 replay:=tractopia.acquire_vehicle('eu','truck',t.model_code,'good',t.price,req);
 IF NOT (replay->>'replayed')::boolean OR replay->>'fleet_id'<>tid OR EXISTS(SELECT 1 FROM tractopia.company_vehicle_fleet('eu') WHERE fleet_id=tid) THEN RAISE EXCEPTION 'Purchase retry restored sold asset'; END IF;
 -- Broken asset zero-price disposal; no funds created.
 purchase:=tractopia.acquire_vehicle('eu','trailer',tr.model_code,'fair',tr.price,gen_random_uuid());tlid:=purchase->>'fleet_id';
 UPDATE tractopia.company_trailers SET condition_pct=0 WHERE 'TL-'||id=tlid;
 quote:=tractopia.vehicle_sale_quote('eu',tlid);
 SELECT balance INTO balance_before FROM tractopia.company_accounts WHERE company_id=cid;
 IF (quote->>'price')::bigint<>0 THEN RAISE EXCEPTION 'Zero condition quote'; END IF;
 result:=tractopia.sell_vehicle('eu',tlid,0,0,gen_random_uuid());
 IF (result->>'balance')::bigint<>balance_before OR NOT EXISTS(SELECT 1 FROM tractopia.company_financial_transactions WHERE trailer_id=substring(tlid,4)::bigint AND kind='trailer-sale' AND amount=0) THEN RAISE EXCEPTION 'Zero-price disposal'; END IF;
 -- Other owner, and an asset without purchase provenance.
 INSERT INTO tractopia.players(username,role) VALUES('sale-test-'||txid_current(),'player') RETURNING id INTO other_player;
 INSERT INTO tractopia.companies(world_id,name,headquarters,owner_id) VALUES('eu','Other sale company','Paris',other_player) RETURNING id INTO other_company;
 INSERT INTO tractopia.company_trucks(company_id,world_id,model_code) VALUES(other_company,'eu',t.model_code) RETURNING 'TR-'||id INTO other_id;
 IF tractopia.vehicle_sale_quote('eu',other_id) IS NOT NULL THEN RAISE EXCEPTION 'Other owner quote'; END IF;
 BEGIN PERFORM tractopia.sell_vehicle('eu',other_id,100,0,other_req);RAISE EXCEPTION 'Other owner sale';EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'VEHICLE_NOT_FOUND' THEN RAISE;END IF;END;
 INSERT INTO tractopia.company_trucks(company_id,world_id,model_code) VALUES(cid,'eu',t.model_code) RETURNING 'TR-'||id INTO other_id;
 IF tractopia.vehicle_sale_quote('eu',other_id) IS NOT NULL THEN RAISE EXCEPTION 'Unprovenanced quote'; END IF;
 BEGIN PERFORM tractopia.sell_vehicle('eu',other_id,100,0,other_req);RAISE EXCEPTION 'Unprovenanced sale';EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'PURCHASE_NOT_FOUND' THEN RAISE;END IF;END;
 IF (SELECT balance FROM tractopia.company_accounts WHERE company_id=na)<>old_balance OR (SELECT balance FROM tractopia.company_accounts WHERE company_id=cid)<>balance_before THEN RAISE EXCEPTION 'World balance/failed sale'; END IF;
 IF has_table_privilege('tractopia_local_api','tractopia.company_trucks','UPDATE') OR has_table_privilege('tractopia_local_api','tractopia.company_financial_transactions','INSERT') OR EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(p.proacl) a WHERE p.oid='tractopia.sell_vehicle(text,text,numeric,bigint,uuid)'::regprocedure AND a.grantee=0 AND a.privilege_type='EXECUTE') THEN RAISE EXCEPTION 'Excessive privileges'; END IF;
 RAISE NOTICE 'PASS CAR-006.10: 808 grade/condition cases, depreciation cap, quote, disposal, history, guards, retry and isolation';
END $$;
ROLLBACK;
