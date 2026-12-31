BEGIN;
DO $$
DECLARE cid bigint; na bigint; other bigint; other_player bigint; truck record; trailer record; old record; r jsonb; replay jsonb; start_balance bigint; expected bigint; req uuid:='00000000-0000-4000-8000-000000000053'; world_na_before bigint; cnt bigint;
BEGIN
 -- Use existing local-admin companies if present; all test changes roll back.
 INSERT INTO tractopia.companies(world_id,name,headquarters,owner_id) SELECT 'eu','Acquisition Test EU','Hamburg, Germany',id FROM tractopia.players WHERE username='local-admin' ON CONFLICT(owner_id,world_id) DO NOTHING;
 INSERT INTO tractopia.companies(world_id,name,headquarters,owner_id) SELECT 'na','Acquisition Test NA','Chicago, USA',id FROM tractopia.players WHERE username='local-admin' ON CONFLICT(owner_id,world_id) DO NOTHING;
 SELECT c.id,a.balance INTO STRICT cid,start_balance FROM tractopia.companies c JOIN tractopia.players p ON p.id=c.owner_id JOIN tractopia.company_accounts a ON a.company_id=c.id WHERE c.world_id='eu' AND p.username='local-admin';
 SELECT c.id,a.balance INTO STRICT na,world_na_before FROM tractopia.companies c JOIN tractopia.players p ON p.id=c.owner_id JOIN tractopia.company_accounts a ON a.company_id=c.id WHERE c.world_id='na' AND p.username='local-admin';
 IF (SELECT count(*) FROM tractopia.company_financial_transactions WHERE company_id=cid AND kind='opening-capital')<>1 OR (SELECT count(*) FROM tractopia.company_financial_transactions WHERE company_id=na AND kind='opening-capital')<>1 THEN RAISE EXCEPTION 'Missing or duplicate initial capital'; END IF;
 IF (SELECT count(*) FROM tractopia.vehicle_market('eu','truck','new'))<>181 OR (SELECT count(*) FROM tractopia.vehicle_market('eu','truck','excellent'))<>234 OR (SELECT count(*) FROM tractopia.vehicle_market('na','truck','new'))<>172 OR (SELECT count(*) FROM tractopia.vehicle_market('na','truck','fair'))<>205 OR (SELECT count(*) FROM tractopia.vehicle_market('eu','trailer','new'))<>150 OR (SELECT count(*) FROM tractopia.vehicle_market('na','trailer','good'))<>150 THEN RAISE EXCEPTION 'Market counts'; END IF;
 -- Check every price tier and condition against the stored reference.
 IF EXISTS (WITH offers AS MATERIALIZED (SELECT w.world_id,v.grade,o.* FROM (VALUES('eu'),('na')) w(world_id) CROSS JOIN (VALUES('new'),('excellent'),('good'),('fair')) v(grade) CROSS JOIN LATERAL tractopia.vehicle_market(w.world_id,'truck',v.grade) o) SELECT 1 FROM tractopia.truck_models m JOIN tractopia.truck_families f ON f.code=m.family_code CROSS JOIN (VALUES('new',100,100,0),('excellent',75,85,150000),('good',55,70,400000),('fair',35,55,700000)) v(grade,pct,condition,km) LEFT JOIN offers o ON o.model_code=m.code AND o.world_id=m.world_id AND o.grade=v.grade WHERE (v.grade='new' AND f.production_status='used-only' AND o.model_code IS NOT NULL) OR ((v.grade<>'new' OR f.production_status='current') AND (o.model_code IS NULL OR o.price<>round(m.reference_price::numeric*v.pct/100) OR o.condition_pct<>v.condition OR o.distance_km<>v.km))) THEN RAISE EXCEPTION 'Truck quote mismatch'; END IF;
 IF EXISTS (WITH offers AS MATERIALIZED (SELECT w.world_id,v.grade,o.* FROM (VALUES('eu'),('na')) w(world_id) CROSS JOIN (VALUES('new'),('excellent'),('good'),('fair')) v(grade) CROSS JOIN LATERAL tractopia.vehicle_market(w.world_id,'trailer',v.grade) o) SELECT 1 FROM tractopia.trailer_models m CROSS JOIN (VALUES('new',100,100,0),('excellent',75,85,100000),('good',55,70,250000),('fair',35,55,450000)) v(grade,pct,condition,km) LEFT JOIN offers o ON o.model_code=m.code AND o.world_id=m.world_id AND o.grade=v.grade WHERE o.model_code IS NULL OR o.price<>round(m.purchase_price::numeric*v.pct/100) OR o.condition_pct<>v.condition OR o.distance_km<>v.km) THEN RAISE EXCEPTION 'Trailer quote mismatch'; END IF;
 -- Test in transaction with a known allowance; final rollback protects real test companies.
 UPDATE tractopia.company_accounts SET balance=250000 WHERE company_id=cid;
 SELECT * INTO STRICT truck FROM tractopia.vehicle_market('eu','truck','good') ORDER BY price LIMIT 1;
 SELECT * INTO STRICT trailer FROM tractopia.vehicle_market('eu','trailer','new') ORDER BY price LIMIT 1;
 SELECT * INTO STRICT old FROM tractopia.vehicle_market('eu','truck','excellent') WHERE production_status='used-only' ORDER BY price LIMIT 1;
 r:=tractopia.acquire_vehicle('eu','truck',truck.model_code,'good',truck.price,req);
 expected:=250000-truck.price;
 IF (r->>'balance')::bigint<>expected OR (r->>'replayed')::boolean OR NOT EXISTS(SELECT 1 FROM tractopia.company_trucks WHERE company_id=cid AND 'TR-'||id=r->>'fleet_id' AND condition_pct=70 AND distance_km=400000) THEN RAISE EXCEPTION 'Used purchase'; END IF;
 replay:=tractopia.acquire_vehicle('eu','truck',truck.model_code,'good',truck.price,req);
 IF NOT (replay->>'replayed')::boolean OR replay->>'fleet_id'<>r->>'fleet_id' OR (SELECT balance FROM tractopia.company_accounts WHERE company_id=cid)<>expected THEN RAISE EXCEPTION 'Duplicate charge'; END IF;
 BEGIN PERFORM tractopia.acquire_vehicle('eu','truck',truck.model_code,'good',truck.price+1,req); RAISE EXCEPTION 'Conflict accepted'; EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'REQUEST_CONFLICT' THEN RAISE; END IF; END;
 BEGIN PERFORM tractopia.acquire_vehicle('eu','truck',old.model_code,'new',old.price,'00000000-0000-4000-8000-000000000054'); RAISE EXCEPTION 'Discontinued new accepted'; EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'OFFER_UNAVAILABLE' THEN RAISE; END IF; END;
 BEGIN PERFORM tractopia.acquire_vehicle('eu','truck',truck.model_code,'good',truck.price+1,'00000000-0000-4000-8000-000000000055'); RAISE EXCEPTION 'Wrong price accepted'; EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'PRICE_CHANGED' THEN RAISE; END IF; END;
 BEGIN PERFORM tractopia.acquire_vehicle('na','truck',truck.model_code,'good',truck.price,'00000000-0000-4000-8000-000000000056'); RAISE EXCEPTION 'Cross-region accepted'; EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'OFFER_UNAVAILABLE' THEN RAISE; END IF; END;
 r:=tractopia.acquire_vehicle('eu','trailer',trailer.model_code,'new',trailer.price,'00000000-0000-4000-8000-000000000057');expected:=expected-trailer.price;
 IF (r->>'balance')::bigint<>expected OR NOT EXISTS(SELECT 1 FROM tractopia.company_trailers WHERE company_id=cid AND 'TL-'||id=r->>'fleet_id' AND condition_pct=100 AND distance_km=0) THEN RAISE EXCEPTION 'New trailer purchase'; END IF;
 IF (SELECT balance FROM tractopia.company_accounts WHERE company_id=na)<>world_na_before THEN RAISE EXCEPTION 'Other world changed'; END IF;
 UPDATE tractopia.company_accounts SET balance=0 WHERE company_id=cid;
 SELECT count(*) INTO cnt FROM tractopia.company_financial_transactions WHERE company_id=cid;
 BEGIN PERFORM tractopia.acquire_vehicle('eu','trailer',trailer.model_code,'new',trailer.price,'00000000-0000-4000-8000-000000000058'); RAISE EXCEPTION 'Overspend accepted'; EXCEPTION WHEN raise_exception THEN IF SQLERRM<>'INSUFFICIENT_FUNDS' THEN RAISE; END IF; END;
 IF (SELECT count(*) FROM tractopia.company_financial_transactions WHERE company_id=cid)<>cnt OR (SELECT balance FROM tractopia.company_accounts WHERE company_id=cid)<>0 THEN RAISE EXCEPTION 'Failed purchase leaked'; END IF;
 INSERT INTO tractopia.players(username,role) VALUES('acq-test-'||txid_current(),'player') RETURNING id INTO other_player;
 INSERT INTO tractopia.companies(world_id,name,headquarters,owner_id) VALUES('eu','Other test company','Paris',other_player) RETURNING id INTO other;
 IF (SELECT balance FROM tractopia.company_accounts WHERE company_id=other)<>250000 THEN RAISE EXCEPTION 'New company funds'; END IF;
 INSERT INTO tractopia.company_trucks(company_id,world_id,model_code) VALUES(other,'eu',truck.model_code) RETURNING id INTO cnt;
 IF EXISTS(SELECT 1 FROM tractopia.company_vehicle_fleet('eu') WHERE fleet_id='TR-'||cnt) THEN RAISE EXCEPTION 'Other owner fleet leaked'; END IF;
 IF has_table_privilege('tractopia_local_api','tractopia.company_accounts','SELECT') OR has_table_privilege('tractopia_local_api','tractopia.company_accounts','UPDATE') OR has_table_privilege('tractopia_local_api','tractopia.company_financial_transactions','INSERT') OR has_table_privilege('tractopia_local_api','tractopia.company_trucks','INSERT') OR NOT has_function_privilege('tractopia_local_api','tractopia.acquire_vehicle(text,text,text,text,bigint,uuid)','EXECUTE') THEN RAISE EXCEPTION 'API role permissions'; END IF;
 RAISE NOTICE 'PASS CAR-006.7: initial capital, all market tiers, atomic purchase, retry, price, funds, region, owner and grants';
END $$;
ROLLBACK;
