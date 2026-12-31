-- Generated local-only atomic installer. Do not edit; use generator.
BEGIN;
DO $$ BEGIN
 IF current_database()<>'tractopia_dev' OR (inet_server_addr() IS NOT NULL AND inet_server_addr() NOT IN ('127.0.0.1'::inet,'::1'::inet)) THEN RAISE EXCEPTION 'Local Tractopia database required'; END IF;
 IF NOT EXISTS(SELECT 1 FROM tractopia.schema_migrations WHERE version='0052_truck_compatibility') OR (SELECT count(*) FROM tractopia.truck_models)<>439 OR (SELECT count(*) FROM tractopia.trailer_models)<>300 THEN RAISE EXCEPTION 'Complete CAR-006.6 first'; END IF;
END $$;
CREATE TABLE tractopia.company_accounts(
 company_id bigint PRIMARY KEY, world_id text NOT NULL,
 balance bigint NOT NULL CHECK(balance>=0),
 FOREIGN KEY(company_id,world_id) REFERENCES tractopia.companies(id,world_id)
);
CREATE TABLE tractopia.company_financial_transactions(
 id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
 company_id bigint NOT NULL, world_id text NOT NULL,
 amount bigint NOT NULL, balance_after bigint NOT NULL CHECK(balance_after>=0),
 kind text NOT NULL CHECK(kind IN ('opening-capital','truck-purchase','trailer-purchase')),
 request_id uuid, model_code text, grade text,
 truck_id bigint REFERENCES tractopia.company_trucks(id),
 trailer_id bigint REFERENCES tractopia.company_trailers(id),
 occurred_at timestamptz NOT NULL DEFAULT statement_timestamp(),
 FOREIGN KEY(company_id,world_id) REFERENCES tractopia.companies(id,world_id),
 UNIQUE(company_id,request_id), UNIQUE(truck_id), UNIQUE(trailer_id),
 CHECK((kind='opening-capital' AND amount=250000 AND balance_after=250000 AND request_id IS NULL AND model_code IS NULL AND grade IS NULL AND truck_id IS NULL AND trailer_id IS NULL)
 OR (kind IN ('truck-purchase','trailer-purchase') AND amount<0 AND request_id IS NOT NULL AND model_code IS NOT NULL AND grade IS NOT NULL AND grade IN ('new','excellent','good','fair') AND ((kind='truck-purchase' AND truck_id IS NOT NULL AND trailer_id IS NULL) OR (kind='trailer-purchase' AND trailer_id IS NOT NULL AND truck_id IS NULL))))
);
CREATE UNIQUE INDEX company_one_opening_capital ON tractopia.company_financial_transactions(company_id) WHERE kind='opening-capital';
CREATE INDEX company_financial_history_idx ON tractopia.company_financial_transactions(company_id,id DESC);
-- Existing companies are funded exactly once; future companies are initialized atomically.
CREATE FUNCTION tractopia.initialize_company_account() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,tractopia AS $$
BEGIN
 INSERT INTO tractopia.company_accounts(company_id,world_id,balance) VALUES(NEW.id,NEW.world_id,250000);
 INSERT INTO tractopia.company_financial_transactions(company_id,world_id,amount,balance_after,kind) VALUES(NEW.id,NEW.world_id,250000,250000,'opening-capital');
 RETURN NEW;
END $$;
REVOKE ALL ON FUNCTION tractopia.initialize_company_account() FROM PUBLIC;
CREATE TRIGGER company_initial_capital AFTER INSERT ON tractopia.companies FOR EACH ROW EXECUTE FUNCTION tractopia.initialize_company_account();
INSERT INTO tractopia.company_accounts(company_id,world_id,balance) SELECT id,world_id,250000 FROM tractopia.companies;
INSERT INTO tractopia.company_financial_transactions(company_id,world_id,amount,balance_after,kind) SELECT id,world_id,250000,250000,'opening-capital' FROM tractopia.companies;
-- Fixed, repeatable game-market tiers. No simulated inventory or jobs.
CREATE FUNCTION tractopia.vehicle_purchase_tiers(p_kind text)
RETURNS TABLE(grade text,condition_pct integer,price_pct integer,distance_km integer)
LANGUAGE sql IMMUTABLE SET search_path=pg_catalog,tractopia AS $$
 SELECT * FROM (VALUES ('new',100,100,0),('excellent',85,75,CASE WHEN p_kind='truck' THEN 150000 ELSE 100000 END),('good',70,55,CASE WHEN p_kind='truck' THEN 400000 ELSE 250000 END),('fair',55,35,CASE WHEN p_kind='truck' THEN 700000 ELSE 450000 END)) AS x(grade,condition_pct,price_pct,distance_km)
 WHERE p_kind IN ('truck','trailer');
$$;
REVOKE ALL ON FUNCTION tractopia.vehicle_purchase_tiers(text) FROM PUBLIC;
-- Region, current year, market status and price are calculated server-side.
CREATE FUNCTION tractopia.vehicle_market(p_world text,p_kind text,p_grade text)
RETURNS TABLE(model_code text,manufacturer text,model_name text,category text,body_type text,payload_t integer,capacity integer,capacity_unit text,coupling text,production_status text,condition_pct integer,distance_km integer,price bigint)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,tractopia AS $$
 SELECT m.code,f.manufacturer,f.model_name,m.truck_class,m.body_type,m.payload_t,m.capacity,CASE WHEN m.capacity IS NOT NULL THEN 'm3' ELSE NULL END,m.coupling,f.production_status,t.condition_pct,t.distance_km,round(m.reference_price::numeric*t.price_pct/100)::bigint
 FROM tractopia.truck_models m JOIN tractopia.truck_families f ON f.code=m.family_code CROSS JOIN tractopia.vehicle_purchase_tiers(p_kind) t
 WHERE p_kind='truck' AND m.world_id=p_world AND t.grade=p_grade AND tractopia.truck_market_eligible(m.code,p_world,extract(year FROM statement_timestamp() AT TIME ZONE 'UTC')::integer,CASE WHEN p_grade='new' THEN 'new' ELSE 'used' END)
 UNION ALL
 SELECT m.code,m.manufacturer,m.model_name,m.category_code,m.subtype,m.payload_t,m.capacity,c.capacity_unit,c.coupling,'gameplay-listing',t.condition_pct,t.distance_km,round(m.purchase_price::numeric*t.price_pct/100)::bigint
 FROM tractopia.trailer_models m JOIN tractopia.trailer_categories c ON c.code=m.category_code CROSS JOIN tractopia.vehicle_purchase_tiers(p_kind) t
 WHERE p_kind='trailer' AND m.world_id=p_world AND t.grade=p_grade AND m.available_from_year<=extract(year FROM statement_timestamp() AT TIME ZONE 'UTC')::integer;
$$;
REVOKE ALL ON FUNCTION tractopia.vehicle_market(text,text,text) FROM PUBLIC;
CREATE FUNCTION tractopia.acquire_vehicle(p_world text,p_kind text,p_model text,p_grade text,p_expected_price bigint,p_request uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,tractopia AS $$
DECLARE cid bigint; funds bigint; offer record; previous tractopia.company_financial_transactions%ROWTYPE; tid bigint; rid bigint; tx bigint;
BEGIN
 IF p_world IS NULL OR p_world NOT IN ('eu','na') OR p_kind IS NULL OR p_kind NOT IN ('truck','trailer') OR p_grade IS NULL OR p_grade NOT IN ('new','excellent','good','fair') OR p_model IS NULL OR p_expected_price IS NULL OR p_expected_price<=0 OR p_request IS NULL THEN RAISE EXCEPTION 'INVALID_REQUEST' USING ERRCODE='P0001'; END IF;
 -- Current local single-admin identity, never an externally supplied company id.
 SELECT c.id,a.balance INTO cid,funds FROM tractopia.companies c JOIN tractopia.players p ON p.id=c.owner_id JOIN tractopia.company_accounts a ON a.company_id=c.id AND a.world_id=c.world_id
 WHERE c.world_id=p_world AND p.username='local-admin' FOR UPDATE OF a;
 IF NOT FOUND THEN RAISE EXCEPTION 'COMPANY_NOT_FOUND' USING ERRCODE='P0001'; END IF;
 SELECT * INTO previous FROM tractopia.company_financial_transactions WHERE company_id=cid AND request_id=p_request;
 IF FOUND THEN
  IF previous.kind<>(p_kind||'-purchase') OR previous.model_code<>p_model OR previous.grade<>p_grade OR previous.amount<>-p_expected_price THEN RAISE EXCEPTION 'REQUEST_CONFLICT' USING ERRCODE='P0001'; END IF;
  RETURN jsonb_build_object('transaction_id',previous.id,'fleet_id',CASE WHEN p_kind='truck' THEN 'TR-'||previous.truck_id ELSE 'TL-'||previous.trailer_id END,'price',-previous.amount,'balance',funds,'replayed',true);
 END IF;
 SELECT * INTO offer FROM tractopia.vehicle_market(p_world,p_kind,p_grade) m WHERE m.model_code=p_model;
 IF NOT FOUND THEN RAISE EXCEPTION 'OFFER_UNAVAILABLE' USING ERRCODE='P0001'; END IF;
 IF offer.price<>p_expected_price THEN RAISE EXCEPTION 'PRICE_CHANGED' USING ERRCODE='P0001'; END IF;
 IF funds<offer.price THEN RAISE EXCEPTION 'INSUFFICIENT_FUNDS' USING ERRCODE='P0001'; END IF;
 IF p_kind='truck' THEN
  INSERT INTO tractopia.company_trucks(company_id,world_id,model_code,condition_pct,distance_km) VALUES(cid,p_world,p_model,offer.condition_pct,offer.distance_km) RETURNING id INTO tid;
 ELSE
  INSERT INTO tractopia.company_trailers(company_id,world_id,model_code,condition_pct,distance_km) VALUES(cid,p_world,p_model,offer.condition_pct,offer.distance_km) RETURNING id INTO rid;
 END IF;
 UPDATE tractopia.company_accounts SET balance=balance-offer.price WHERE company_id=cid RETURNING balance INTO funds;
 INSERT INTO tractopia.company_financial_transactions(company_id,world_id,amount,balance_after,kind,request_id,model_code,grade,truck_id,trailer_id)
 VALUES(cid,p_world,-offer.price,funds,p_kind||'-purchase',p_request,p_model,p_grade,tid,rid) RETURNING id INTO tx;
 RETURN jsonb_build_object('transaction_id',tx,'fleet_id',CASE WHEN p_kind='truck' THEN 'TR-'||tid ELSE 'TL-'||rid END,'price',offer.price,'balance',funds,'replayed',false);
END $$;
REVOKE ALL ON FUNCTION tractopia.acquire_vehicle(text,text,text,text,bigint,uuid) FROM PUBLIC;
CREATE FUNCTION tractopia.company_acquisition_summary(p_world text)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,tractopia AS $$
 SELECT jsonb_build_object('balance',a.balance,'currency',w.currency,
 'trucks',(SELECT count(*) FROM tractopia.company_trucks t WHERE t.company_id=c.id),
 'trailers',(SELECT count(*) FROM tractopia.company_trailers t WHERE t.company_id=c.id))
 FROM tractopia.companies c JOIN tractopia.players p ON p.id=c.owner_id JOIN tractopia.worlds w ON w.id=c.world_id JOIN tractopia.company_accounts a ON a.company_id=c.id WHERE c.world_id=p_world AND p.username='local-admin';
$$;
CREATE FUNCTION tractopia.company_vehicle_fleet(p_world text)
RETURNS TABLE(fleet_id text,kind text,manufacturer text,model_name text,category text,body_type text,payload_t integer,capacity integer,capacity_unit text,condition_pct numeric,distance_km bigint,purchase_price bigint,status text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,tractopia AS $$
 SELECT 'TR-'||t.id,'truck',f.manufacturer,f.model_name,m.truck_class,m.body_type,m.payload_t,m.capacity,CASE WHEN m.capacity IS NOT NULL THEN 'm3' ELSE NULL END,t.condition_pct,t.distance_km,-x.amount,'available'
 FROM tractopia.company_trucks t JOIN tractopia.companies c ON c.id=t.company_id JOIN tractopia.players p ON p.id=c.owner_id JOIN tractopia.truck_models m ON m.code=t.model_code JOIN tractopia.truck_families f ON f.code=m.family_code LEFT JOIN tractopia.company_financial_transactions x ON x.truck_id=t.id WHERE t.world_id=p_world AND p.username='local-admin'
 UNION ALL
 SELECT 'TL-'||t.id,'trailer',m.manufacturer,m.model_name,m.category_code,m.subtype,m.payload_t,m.capacity,tc.capacity_unit,t.condition_pct,t.distance_km,-x.amount,'available'
 FROM tractopia.company_trailers t JOIN tractopia.companies c ON c.id=t.company_id JOIN tractopia.players p ON p.id=c.owner_id JOIN tractopia.trailer_models m ON m.code=t.model_code JOIN tractopia.trailer_categories tc ON tc.code=m.category_code LEFT JOIN tractopia.company_financial_transactions x ON x.trailer_id=t.id WHERE t.world_id=p_world AND p.username='local-admin';
$$;
CREATE FUNCTION tractopia.company_vehicle_transactions(p_world text)
RETURNS TABLE(id bigint,kind text,amount bigint,balance_after bigint,model_code text,occurred_at timestamptz)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,tractopia AS $$
 SELECT x.id,x.kind,x.amount,x.balance_after,x.model_code,x.occurred_at FROM tractopia.company_financial_transactions x JOIN tractopia.companies c ON c.id=x.company_id JOIN tractopia.players p ON p.id=c.owner_id WHERE x.world_id=p_world AND p.username='local-admin' ORDER BY x.id DESC LIMIT 100;
$$;
REVOKE ALL ON FUNCTION tractopia.company_acquisition_summary(text),tractopia.company_vehicle_fleet(text),tractopia.company_vehicle_transactions(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION tractopia.vehicle_market(text,text,text),tractopia.acquire_vehicle(text,text,text,text,bigint,uuid),tractopia.company_acquisition_summary(text),tractopia.company_vehicle_fleet(text),tractopia.company_vehicle_transactions(text) TO tractopia_local_api;
INSERT INTO tractopia.schema_migrations(version) VALUES ('0053_vehicle_acquisition');
SAVEPOINT acquisition_regression;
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
ROLLBACK TO SAVEPOINT acquisition_regression;
COMMIT;
