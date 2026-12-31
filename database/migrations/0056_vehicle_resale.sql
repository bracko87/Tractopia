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
COMMIT;
