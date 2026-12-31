-- Generated local-only atomic installer. Do not edit; use generator.
BEGIN;
DO $$ BEGIN
 IF current_database()<>'tractopia_dev' OR (inet_server_addr() IS NOT NULL AND inet_server_addr() NOT IN ('127.0.0.1'::inet,'::1'::inet)) THEN RAISE EXCEPTION 'Local Tractopia database required'; END IF;
 IF NOT EXISTS(SELECT 1 FROM tractopia.schema_migrations WHERE version='0055_transport_readiness') THEN RAISE EXCEPTION 'Complete CAR-006.9 first'; END IF;
END $$;
-- Keep disposed assets and their purchase/service foreign keys. Only active assets can be used again.
ALTER TABLE tractopia.company_trucks ADD COLUMN sold_at timestamptz;
ALTER TABLE tractopia.company_trailers ADD COLUMN sold_at timestamptz;
ALTER TABLE tractopia.company_financial_transactions
 ADD COLUMN sale_condition_pct numeric(5,2),
 DROP CONSTRAINT company_financial_transactions_kind_check,
 DROP CONSTRAINT company_financial_transactions_shape,
 ADD CONSTRAINT company_financial_transactions_kind_check CHECK(kind IN ('opening-capital','truck-purchase','trailer-purchase','truck-maintenance','trailer-maintenance','truck-sale','trailer-sale')),
 ADD CONSTRAINT company_financial_transactions_shape CHECK(
 (kind='opening-capital' AND amount=250000 AND balance_after=250000 AND request_id IS NULL AND model_code IS NULL AND grade IS NULL AND truck_id IS NULL AND trailer_id IS NULL AND service_condition_before IS NULL AND sale_condition_pct IS NULL)
 OR (kind IN ('truck-purchase','trailer-purchase') AND amount<0 AND request_id IS NOT NULL AND model_code IS NOT NULL AND grade IS NOT NULL AND grade IN ('new','excellent','good','fair') AND service_condition_before IS NULL AND sale_condition_pct IS NULL AND ((kind='truck-purchase' AND truck_id IS NOT NULL AND trailer_id IS NULL) OR (kind='trailer-purchase' AND truck_id IS NULL AND trailer_id IS NOT NULL)))
 OR (kind IN ('truck-maintenance','trailer-maintenance') AND amount<0 AND request_id IS NOT NULL AND model_code IS NOT NULL AND grade IS NULL AND service_condition_before IS NOT NULL AND service_condition_before>=0 AND service_condition_before<100 AND sale_condition_pct IS NULL AND ((kind='truck-maintenance' AND truck_id IS NOT NULL AND trailer_id IS NULL) OR (kind='trailer-maintenance' AND truck_id IS NULL AND trailer_id IS NOT NULL)))
 OR (kind IN ('truck-sale','trailer-sale') AND amount>=0 AND request_id IS NOT NULL AND model_code IS NOT NULL AND grade IS NULL AND service_condition_before IS NULL AND sale_condition_pct IS NOT NULL AND sale_condition_pct BETWEEN 0 AND 100 AND ((kind='truck-sale' AND truck_id IS NOT NULL AND trailer_id IS NULL) OR (kind='trailer-sale' AND truck_id IS NULL AND trailer_id IS NOT NULL))));
CREATE UNIQUE INDEX company_one_truck_sale ON tractopia.company_financial_transactions(truck_id) WHERE kind='truck-sale';
CREATE UNIQUE INDEX company_one_trailer_sale ON tractopia.company_financial_transactions(trailer_id) WHERE kind='trailer-sale';
-- Whole currency units. Floor to guarantee the approved maximum is never exceeded.
CREATE FUNCTION tractopia.vehicle_resale_price(p_paid bigint,p_purchase_condition numeric,p_condition numeric)
RETURNS bigint LANGUAGE sql IMMUTABLE SET search_path=pg_catalog,tractopia AS $$
 SELECT floor(p_paid::numeric*0.8*least(1,p_condition/p_purchase_condition))::bigint
 WHERE p_paid>0 AND p_purchase_condition>0 AND p_purchase_condition<=100 AND p_condition BETWEEN 0 AND 100;
$$;
REVOKE ALL ON FUNCTION tractopia.vehicle_resale_price(bigint,numeric,numeric) FROM PUBLIC;
CREATE FUNCTION tractopia.vehicle_sale_quote(p_world text,p_fleet text)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,tractopia AS $$
 SELECT jsonb_build_object('fleet_id',p_fleet,'condition_pct',v.condition_pct,'purchase_condition_pct',tier.condition_pct,'purchase_price',-x.amount,'price',tractopia.vehicle_resale_price(-x.amount,tier.condition_pct,v.condition_pct),'currency',w.currency)
 FROM (SELECT t.company_id,t.world_id,t.condition_pct,t.id,'truck' kind FROM tractopia.company_trucks t WHERE t.sold_at IS NULL AND t.id=CASE WHEN p_fleet ~ '^TR-[1-9][0-9]{0,17}$' THEN substring(p_fleet,4)::bigint END
 UNION ALL SELECT t.company_id,t.world_id,t.condition_pct,t.id,'trailer' FROM tractopia.company_trailers t WHERE t.sold_at IS NULL AND t.id=CASE WHEN p_fleet ~ '^TL-[1-9][0-9]{0,17}$' THEN substring(p_fleet,4)::bigint END) v
 JOIN tractopia.companies c ON c.id=v.company_id AND c.world_id=v.world_id JOIN tractopia.players p ON p.id=c.owner_id JOIN tractopia.worlds w ON w.id=v.world_id
 JOIN tractopia.company_financial_transactions x ON x.company_id=v.company_id AND x.world_id=v.world_id AND x.kind=v.kind||'-purchase' AND ((v.kind='truck' AND x.truck_id=v.id) OR (v.kind='trailer' AND x.trailer_id=v.id))
 JOIN LATERAL tractopia.vehicle_purchase_tiers(v.kind) tier ON tier.grade=x.grade
 WHERE v.world_id=p_world AND p.username='local-admin';
$$;
CREATE FUNCTION tractopia.sell_vehicle(p_world text,p_fleet text,p_expected_condition numeric,p_expected_price bigint,p_request uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,tractopia AS $$
DECLARE cid bigint; funds bigint; k text; aid bigint; v record; purchase record; price bigint; previous tractopia.company_financial_transactions%ROWTYPE; tid bigint; rid bigint; tx bigint;
BEGIN
 IF p_world IS NULL OR p_world NOT IN ('eu','na') OR p_fleet IS NULL OR p_fleet !~ '^(TR|TL)-[1-9][0-9]{0,17}$' OR p_expected_condition IS NULL OR p_expected_condition NOT BETWEEN 0 AND 100 OR p_expected_price IS NULL OR p_expected_price<0 OR p_request IS NULL THEN RAISE EXCEPTION 'INVALID_REQUEST' USING ERRCODE='P0001'; END IF;
 k:=CASE WHEN left(p_fleet,3)='TR-' THEN 'truck' ELSE 'trailer' END; aid:=substring(p_fleet,4)::bigint;
 -- Identical lock order to purchase/service. Future dispatch must also lock and require an idle asset.
 SELECT c.id,a.balance INTO cid,funds FROM tractopia.companies c JOIN tractopia.players p ON p.id=c.owner_id JOIN tractopia.company_accounts a ON a.company_id=c.id AND a.world_id=c.world_id WHERE c.world_id=p_world AND p.username='local-admin' FOR UPDATE OF a;
 IF NOT FOUND THEN RAISE EXCEPTION 'COMPANY_NOT_FOUND' USING ERRCODE='P0001'; END IF;
 SELECT * INTO previous FROM tractopia.company_financial_transactions WHERE company_id=cid AND request_id=p_request;
 IF FOUND THEN
  IF previous.kind<>(k||'-sale') OR coalesce(previous.truck_id,previous.trailer_id) IS DISTINCT FROM aid OR previous.sale_condition_pct IS DISTINCT FROM p_expected_condition OR previous.amount<>p_expected_price THEN RAISE EXCEPTION 'REQUEST_CONFLICT' USING ERRCODE='P0001'; END IF;
  RETURN jsonb_build_object('transaction_id',previous.id,'fleet_id',p_fleet,'price',previous.amount,'balance',funds,'condition_pct',previous.sale_condition_pct,'replayed',true);
 END IF;
 IF k='truck' THEN
  SELECT t.condition_pct,t.model_code,t.sold_at INTO v FROM tractopia.company_trucks t WHERE t.id=aid AND t.company_id=cid AND t.world_id=p_world FOR UPDATE OF t;tid:=aid;
 ELSE
  SELECT t.condition_pct,t.model_code,t.sold_at INTO v FROM tractopia.company_trailers t WHERE t.id=aid AND t.company_id=cid AND t.world_id=p_world FOR UPDATE OF t;rid:=aid;
 END IF;
 IF NOT FOUND THEN RAISE EXCEPTION 'VEHICLE_NOT_FOUND' USING ERRCODE='P0001'; END IF;
 IF v.sold_at IS NOT NULL THEN RAISE EXCEPTION 'ALREADY_SOLD' USING ERRCODE='P0001'; END IF;
 SELECT -x.amount paid,tier.condition_pct INTO purchase FROM tractopia.company_financial_transactions x JOIN LATERAL tractopia.vehicle_purchase_tiers(k) tier ON tier.grade=x.grade WHERE x.company_id=cid AND x.world_id=p_world AND x.kind=k||'-purchase' AND ((k='truck' AND x.truck_id=aid) OR (k='trailer' AND x.trailer_id=aid));
 IF NOT FOUND THEN RAISE EXCEPTION 'PURCHASE_NOT_FOUND' USING ERRCODE='P0001'; END IF;
 price:=tractopia.vehicle_resale_price(purchase.paid,purchase.condition_pct,v.condition_pct);
 IF v.condition_pct<>p_expected_condition OR price<>p_expected_price THEN RAISE EXCEPTION 'PRICE_CHANGED' USING ERRCODE='P0001'; END IF;
 IF k='truck' THEN UPDATE tractopia.company_trucks SET sold_at=statement_timestamp() WHERE id=tid;
 ELSE UPDATE tractopia.company_trailers SET sold_at=statement_timestamp() WHERE id=rid; END IF;
 UPDATE tractopia.company_accounts SET balance=balance+price WHERE company_id=cid RETURNING balance INTO funds;
 INSERT INTO tractopia.company_financial_transactions(company_id,world_id,amount,balance_after,kind,request_id,model_code,truck_id,trailer_id,sale_condition_pct) VALUES(cid,p_world,price,funds,k||'-sale',p_request,v.model_code,tid,rid,v.condition_pct) RETURNING id INTO tx;
 RETURN jsonb_build_object('transaction_id',tx,'fleet_id',p_fleet,'price',price,'balance',funds,'condition_pct',v.condition_pct,'replayed',false);
END $$;
REVOKE ALL ON FUNCTION tractopia.vehicle_sale_quote(text,text),tractopia.sell_vehicle(text,text,numeric,bigint,uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION tractopia.vehicle_sale_quote(text,text),tractopia.sell_vehicle(text,text,numeric,bigint,uuid) TO tractopia_local_api;

-- Existing scoped readers and maintenance/compatibility guards exclude disposed assets.
CREATE OR REPLACE FUNCTION tractopia.company_acquisition_summary(p_world text)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,tractopia AS $$
 SELECT jsonb_build_object('balance',a.balance,'currency',w.currency,
 'trucks',(SELECT count(*) FROM tractopia.company_trucks t WHERE t.company_id=c.id AND t.sold_at IS NULL),
 'trailers',(SELECT count(*) FROM tractopia.company_trailers t WHERE t.company_id=c.id AND t.sold_at IS NULL))
 FROM tractopia.companies c JOIN tractopia.players p ON p.id=c.owner_id JOIN tractopia.worlds w ON w.id=c.world_id JOIN tractopia.company_accounts a ON a.company_id=c.id WHERE c.world_id=p_world AND p.username='local-admin';
$$;
CREATE OR REPLACE FUNCTION tractopia.company_vehicle_fleet(p_world text)
RETURNS TABLE(fleet_id text,kind text,manufacturer text,model_name text,category text,body_type text,payload_t integer,capacity integer,capacity_unit text,condition_pct numeric,distance_km bigint,purchase_price bigint,status text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,tractopia AS $$
 SELECT 'TR-'||t.id,'truck',f.manufacturer,f.model_name,m.truck_class,m.body_type,m.payload_t,m.capacity,CASE WHEN m.capacity IS NOT NULL THEN 'm3' ELSE NULL END,t.condition_pct,t.distance_km,-x.amount,tractopia.vehicle_condition_status(t.condition_pct)
 FROM tractopia.company_trucks t JOIN tractopia.companies c ON c.id=t.company_id JOIN tractopia.players p ON p.id=c.owner_id JOIN tractopia.truck_models m ON m.code=t.model_code JOIN tractopia.truck_families f ON f.code=m.family_code LEFT JOIN tractopia.company_financial_transactions x ON x.truck_id=t.id AND x.kind='truck-purchase' WHERE t.sold_at IS NULL AND t.world_id=p_world AND p.username='local-admin'
 UNION ALL
 SELECT 'TL-'||t.id,'trailer',m.manufacturer,m.model_name,m.category_code,m.subtype,m.payload_t,m.capacity,tc.capacity_unit,t.condition_pct,t.distance_km,-x.amount,tractopia.vehicle_condition_status(t.condition_pct)
 FROM tractopia.company_trailers t JOIN tractopia.companies c ON c.id=t.company_id JOIN tractopia.players p ON p.id=c.owner_id JOIN tractopia.trailer_models m ON m.code=t.model_code JOIN tractopia.trailer_categories tc ON tc.code=m.category_code LEFT JOIN tractopia.company_financial_transactions x ON x.trailer_id=t.id AND x.kind='trailer-purchase' WHERE t.sold_at IS NULL AND t.world_id=p_world AND p.username='local-admin';
$$;
CREATE OR REPLACE FUNCTION tractopia.vehicle_maintenance_quote(p_world text,p_fleet text)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,tractopia AS $$
 SELECT jsonb_build_object('fleet_id',p_fleet,'condition_pct',v.condition_pct,'price',tractopia.vehicle_maintenance_price(v.kind,v.price,v.maintenance_factor,v.condition_pct),'status',tractopia.vehicle_condition_status(v.condition_pct),'currency',w.currency)
 FROM (SELECT t.company_id,t.world_id,t.condition_pct,m.reference_price price,m.maintenance_factor,'truck' kind FROM tractopia.company_trucks t JOIN tractopia.truck_models m ON m.code=t.model_code WHERE t.sold_at IS NULL AND t.id=CASE WHEN p_fleet ~ '^TR-[1-9][0-9]{0,17}$' THEN substring(p_fleet,4)::bigint END
 UNION ALL SELECT t.company_id,t.world_id,t.condition_pct,m.purchase_price,m.maintenance_factor,'trailer' FROM tractopia.company_trailers t JOIN tractopia.trailer_models m ON m.code=t.model_code WHERE t.sold_at IS NULL AND t.id=CASE WHEN p_fleet ~ '^TL-[1-9][0-9]{0,17}$' THEN substring(p_fleet,4)::bigint END) v
 JOIN tractopia.companies c ON c.id=v.company_id AND c.world_id=v.world_id JOIN tractopia.players p ON p.id=c.owner_id JOIN tractopia.worlds w ON w.id=v.world_id
 WHERE v.world_id=p_world AND p.username='local-admin';
$$;
CREATE OR REPLACE FUNCTION tractopia.service_vehicle(p_world text,p_fleet text,p_expected_condition numeric,p_expected_price bigint,p_request uuid)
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
  SELECT t.condition_pct,t.model_code,m.reference_price price,m.maintenance_factor INTO v FROM tractopia.company_trucks t JOIN tractopia.truck_models m ON m.code=t.model_code WHERE t.sold_at IS NULL AND t.id=aid AND t.company_id=cid AND t.world_id=p_world FOR UPDATE OF t;tid:=aid;
 ELSE
  SELECT t.condition_pct,t.model_code,m.purchase_price price,m.maintenance_factor INTO v FROM tractopia.company_trailers t JOIN tractopia.trailer_models m ON m.code=t.model_code WHERE t.sold_at IS NULL AND t.id=aid AND t.company_id=cid AND t.world_id=p_world FOR UPDATE OF t;rid:=aid;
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
CREATE OR REPLACE FUNCTION tractopia.transport_readiness(p_world text,p_mode text,p_truck text,p_trailer text,p_cargo text,p_form text,p_mass numeric,p_size numeric,p_unit text,p_container integer)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog,tractopia AS $$
DECLARE cid bigint; t record; tr record; yr integer:=extract(year FROM statement_timestamp() AT TIME ZONE 'UTC')::integer; reason text; unit text; limit_t numeric; limit_size numeric; trailer_model text; trailer_condition numeric;
BEGIN
 IF p_world IS NULL OR p_world NOT IN ('eu','na') OR p_mode IS NULL OR p_mode NOT IN ('rigid','own-semi','customer-semi','own-drawbar')
 OR p_truck IS NULL OR p_truck !~ '^TR-[1-9][0-9]{0,17}$' OR p_cargo IS NULL OR p_form IS NULL
 OR p_mass IS NULL OR NOT (p_mass>0 AND p_mass<=10000) OR p_size IS NULL OR NOT (p_size>0 AND p_size<=10000)
 OR p_unit IS NULL OR p_unit NOT IN ('m3','m','slots','vehicles','animals')
 OR (p_mode='rigid' AND p_trailer IS NOT NULL) OR (p_mode<>'rigid' AND p_trailer IS NULL)
 OR (p_mode IN ('own-semi','own-drawbar') AND p_trailer !~ '^TL-[1-9][0-9]{0,17}$')
 OR (p_mode='customer-semi' AND p_trailer !~ '^[a-z][a-z0-9-]{0,159}$')
 THEN RETURN jsonb_build_object('status','incompatible','reason','Invalid configuration or load details.'); END IF;
 SELECT c.id INTO cid FROM tractopia.companies c JOIN tractopia.players p ON p.id=c.owner_id WHERE c.world_id=p_world AND p.username='local-admin';
 IF cid IS NULL THEN RETURN jsonb_build_object('status','incompatible','reason','Create a company in this world first.'); END IF;
 SELECT m.*,a.condition_pct,f.available_from_year INTO t FROM tractopia.company_trucks a JOIN tractopia.truck_models m ON m.code=a.model_code JOIN tractopia.truck_families f ON f.code=m.family_code WHERE a.sold_at IS NULL AND a.company_id=cid AND a.world_id=p_world AND 'TR-'||a.id=p_truck;
 IF NOT FOUND THEN RETURN jsonb_build_object('status','incompatible','reason','Truck not found in your company in this world.'); END IF;
 IF t.condition_pct<40 THEN reason:='Truck requires maintenance (below 40%).';
 ELSIF t.available_from_year>yr THEN reason:='Truck model is not yet available.';
 ELSIF p_mode='rigid' AND t.body_type='none' THEN reason:='A tractor requires a semi-trailer.';
 ELSIF p_mode IN ('own-semi','customer-semi') AND t.coupling<>'semi' THEN reason:='This truck cannot pull a semi-trailer.';
 ELSIF p_mode='own-drawbar' AND t.coupling<>'drawbar' THEN reason:='This truck has no compatible drawbar coupling.';
 END IF;
 IF reason IS NOT NULL THEN RETURN jsonb_build_object('status','incompatible','reason',reason); END IF;
 IF p_mode='rigid' THEN unit:='m3';limit_t:=t.payload_t;limit_size:=t.capacity;
 ELSE
  IF p_mode='customer-semi' THEN
   SELECT m.*,tc.coupling,tc.capacity_unit,NULL::numeric condition_pct INTO tr FROM tractopia.trailer_models m JOIN tractopia.trailer_categories tc ON tc.code=m.category_code WHERE m.code=p_trailer AND m.world_id=p_world;
  ELSE
   SELECT m.*,tc.coupling,tc.capacity_unit,a.condition_pct INTO tr FROM tractopia.company_trailers a JOIN tractopia.trailer_models m ON m.code=a.model_code JOIN tractopia.trailer_categories tc ON tc.code=m.category_code WHERE a.sold_at IS NULL AND a.company_id=cid AND a.world_id=p_world AND 'TL-'||a.id=p_trailer;
  END IF;
  IF NOT FOUND THEN RETURN jsonb_build_object('status','incompatible','reason','Trailer not found or unavailable in this world.'); END IF;
  IF tr.coupling<>t.coupling THEN reason:='Truck and trailer coupling types do not match.';
  ELSIF tr.condition_pct<40 THEN reason:='Trailer requires maintenance (below 40%).';
  ELSIF tr.available_from_year>yr THEN reason:='Trailer model is not yet available.';
  ELSIF tr.category_code='low-loader' AND t.truck_class<>'heavy-duty-tractor' THEN reason:='A low-loader requires a heavy-duty tractor.';
  END IF;
  IF reason IS NOT NULL THEN RETURN jsonb_build_object('status','incompatible','reason',reason); END IF;
  unit:=tr.capacity_unit;limit_t:=least(t.trailer_payload_t,tr.payload_t);limit_size:=tr.capacity;trailer_model:=tr.code;trailer_condition:=tr.condition_pct;
 END IF;
 IF NOT EXISTS(SELECT 1 FROM tractopia.cargo_items i JOIN tractopia.cargo_item_transport_forms f ON f.cargo_item_id=i.id WHERE i.code=p_cargo AND f.transport_form_code=p_form) THEN reason:='Cargo or transport form is not valid.';
 ELSIF p_unit<>unit THEN reason:='Load size must use the selected equipment capacity unit ('||unit||').';
 ELSIF unit IN ('slots','vehicles','animals') AND p_size<>trunc(p_size) THEN reason:='Use a whole number for slots, vehicles or animals.';
 ELSIF p_mass>limit_t THEN reason:='Cargo exceeds the maximum payload ('||limit_t||' t).';
 ELSIF p_size>limit_size THEN reason:='Cargo exceeds the equipment size capacity ('||limit_size||' '||unit||').';
 ELSIF unit='slots' AND (p_container IS NULL OR p_container NOT IN (20,40)) THEN reason:='Select a 20 or 40 ft container.';
 ELSIF unit<>'slots' AND p_container IS NOT NULL THEN reason:='Container length applies only to a container chassis.';
 ELSIF NOT tractopia.truck_can_carry(t.code,p_world,p_cargo,p_form,p_mass,p_size,yr,trailer_model,p_container) THEN reason:='Cargo, transport form or container configuration is incompatible with the selected equipment.';
 END IF;
 RETURN jsonb_build_object('status',CASE WHEN reason IS NOT NULL THEN 'incompatible' WHEN p_mode='customer-semi' THEN 'provisional' ELSE 'ready' END,
 'reason',coalesce(reason,CASE WHEN p_mode='customer-semi' THEN 'Model is compatible. Customer trailer condition and provision must be confirmed at dispatch.' ELSE 'Equipment and cargo are compatible. No transport has been assigned.' END),
 'max_payload_t',limit_t,'max_size',limit_size,'capacity_unit',unit,
 'maintenance_recommended',t.condition_pct<60 OR coalesce(trailer_condition<60,false))
 ;
END $$;
INSERT INTO tractopia.schema_migrations(version) VALUES ('0056_vehicle_resale');
SAVEPOINT resale_regression;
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
ROLLBACK TO SAVEPOINT resale_regression;
COMMIT;
