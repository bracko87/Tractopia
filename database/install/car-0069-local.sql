-- Generated local-only atomic installer. Do not edit; use generator.
BEGIN;
DO $$ BEGIN
 IF current_database()<>'tractopia_dev' OR (inet_server_addr() IS NOT NULL AND inet_server_addr() NOT IN ('127.0.0.1'::inet,'::1'::inet)) THEN RAISE EXCEPTION 'Local Tractopia database required'; END IF;
 IF NOT EXISTS(SELECT 1 FROM tractopia.schema_migrations WHERE version='0054_vehicle_operating_costs') THEN RAISE EXCEPTION 'Complete CAR-006.8 first'; END IF;
END $$;
-- Bounded, read-only catalogue lookup. No item/model expansion or new tables.
CREATE FUNCTION tractopia.readiness_cargo_search(p_world text,p_query text)
RETURNS TABLE(code text,name text,forms jsonb)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog,tractopia AS $$
 SELECT i.code,i.name,(SELECT jsonb_agg(jsonb_build_object('code',f.code,'name',f.name) ORDER BY f.name) FROM tractopia.cargo_item_transport_forms m JOIN tractopia.cargo_transport_forms f ON f.code=m.transport_form_code WHERE m.cargo_item_id=i.id)
 FROM tractopia.cargo_items i
 WHERE char_length(btrim(p_query)) BETWEEN 2 AND 80
 AND EXISTS(SELECT 1 FROM tractopia.companies c JOIN tractopia.players p ON p.id=c.owner_id WHERE c.world_id=p_world AND p.username='local-admin')
 AND (strpos(lower(i.name),lower(btrim(p_query)))>0 OR strpos(i.code,lower(btrim(p_query)))>0)
 ORDER BY CASE WHEN i.code=lower(btrim(p_query)) THEN 0 WHEN lower(i.name)=lower(btrim(p_query)) THEN 1 ELSE 2 END,i.name,i.code LIMIT 30;
$$;
-- Result is a snapshot, not an assignment or reservation. Customer trailer is a model only.
CREATE FUNCTION tractopia.transport_readiness(p_world text,p_mode text,p_truck text,p_trailer text,p_cargo text,p_form text,p_mass numeric,p_size numeric,p_unit text,p_container integer)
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
 SELECT m.*,a.condition_pct,f.available_from_year INTO t FROM tractopia.company_trucks a JOIN tractopia.truck_models m ON m.code=a.model_code JOIN tractopia.truck_families f ON f.code=m.family_code WHERE a.company_id=cid AND a.world_id=p_world AND 'TR-'||a.id=p_truck;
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
   SELECT m.*,tc.coupling,tc.capacity_unit,a.condition_pct INTO tr FROM tractopia.company_trailers a JOIN tractopia.trailer_models m ON m.code=a.model_code JOIN tractopia.trailer_categories tc ON tc.code=m.category_code WHERE a.company_id=cid AND a.world_id=p_world AND 'TL-'||a.id=p_trailer;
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
REVOKE ALL ON FUNCTION tractopia.readiness_cargo_search(text,text),tractopia.transport_readiness(text,text,text,text,text,text,numeric,numeric,text,integer) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION tractopia.readiness_cargo_search(text,text),tractopia.transport_readiness(text,text,text,text,text,text,numeric,numeric,text,integer) TO tractopia_local_api;
INSERT INTO tractopia.schema_migrations(version) VALUES ('0055_transport_readiness');
SAVEPOINT readiness_regression;
DO $$
DECLARE cid bigint; na bigint; p_id bigint; other_player bigint; other_company bigint; r record; cargo record; truck_id text; trailer_id text; truck_model text; trailer_model text; mode text; result jsonb; own_id text; customer_code text; unit text; original_count bigint; balance_before bigint; model record; n int:=0; u bigint;
BEGIN
 SELECT id INTO STRICT p_id FROM tractopia.players WHERE username='local-admin';
 INSERT INTO tractopia.companies(world_id,name,headquarters,owner_id) VALUES('eu','Readiness fixture EU','Hamburg, Germany',p_id),('na','Readiness fixture NA','Chicago, USA',p_id) ON CONFLICT(owner_id,world_id) DO NOTHING;
 SELECT id INTO STRICT cid FROM tractopia.companies WHERE owner_id=p_id AND world_id='eu';
 SELECT id INTO STRICT na FROM tractopia.companies WHERE owner_id=p_id AND world_id='na';
 SELECT balance INTO balance_before FROM tractopia.company_accounts WHERE company_id=cid;
 SELECT count(*) INTO original_count FROM tractopia.company_financial_transactions;
 -- Cargo search covers every exact catalogue code and its mapped forms without granting table access.
 IF (SELECT count(*) FROM tractopia.cargo_items)<>3110 OR (SELECT count(*) FROM tractopia.cargo_item_transport_forms)<>7480 THEN RAISE EXCEPTION 'Cargo counts changed'; END IF;
 FOR cargo IN SELECT i.code FROM tractopia.cargo_items i ORDER BY i.code LOOP
  IF NOT EXISTS(SELECT 1 FROM tractopia.readiness_cargo_search('eu',cargo.code) x WHERE x.code=cargo.code AND jsonb_array_length(x.forms)>0) THEN RAISE EXCEPTION 'Missing cargo search %',cargo.code; END IF;
 END LOOP;
 IF (SELECT count(*) FROM tractopia.readiness_cargo_search('eu','food'))>30 OR EXISTS(SELECT 1 FROM tractopia.readiness_cargo_search('xx','food')) THEN RAISE EXCEPTION 'Search bounds or world'; END IF;
 -- One compatible load for every truck body or coupling, using actual catalogue rules.
 SELECT NULL::text code,NULL::text cargo,NULL::text transport_form_code INTO model;
 SELECT NULL::text code,NULL::text transport_form_code INTO cargo;
 FOR r IN SELECT m.* FROM tractopia.truck_models m ORDER BY code LOOP
  SELECT c.id INTO u FROM tractopia.companies c WHERE c.owner_id=p_id AND c.world_id=r.world_id;
  INSERT INTO tractopia.company_trucks(company_id,world_id,model_code,condition_pct) VALUES(u,r.world_id,r.code,40) RETURNING 'TR-'||id INTO truck_id;
  IF r.body_type<>'none' THEN
   SELECT i.code,m.transport_form_code INTO STRICT cargo FROM tractopia.truck_body_cargo_compatibility b JOIN tractopia.cargo_items i ON i.subcategory_code=b.subcategory_code JOIN tractopia.cargo_item_transport_forms m ON m.cargo_item_id=i.id AND m.transport_form_code=b.transport_form_code WHERE b.body_type=r.body_type LIMIT 1;
   result:=tractopia.transport_readiness(r.world_id,'rigid',truck_id,NULL,cargo.code,cargo.transport_form_code,r.payload_t,r.capacity,'m3',NULL);
   IF result->>'status'<>'ready' OR NOT (result->>'maintenance_recommended')::boolean THEN RAISE EXCEPTION 'Rigid % %',r.code,result; END IF;
   IF tractopia.transport_readiness(r.world_id,'rigid',truck_id,NULL,cargo.code,cargo.transport_form_code,r.payload_t+0.01,r.capacity,'m3',NULL)->>'status'<>'incompatible' THEN RAISE EXCEPTION 'Overweight rigid'; END IF;
   IF tractopia.transport_readiness(r.world_id,'rigid',truck_id,NULL,cargo.code,cargo.transport_form_code,1,r.capacity+0.01,'m3',NULL)->>'status'<>'incompatible' THEN RAISE EXCEPTION 'Oversize rigid'; END IF;
  ELSE
   SELECT tr.code,i.code cargo,m.transport_form_code INTO STRICT model FROM tractopia.trailer_models tr JOIN tractopia.trailer_cargo_compatibility b ON b.category_code=tr.category_code AND b.subtype=tr.subtype JOIN tractopia.cargo_items i ON i.subcategory_code=b.subcategory_code JOIN tractopia.cargo_item_transport_forms m ON m.cargo_item_id=i.id AND m.transport_form_code=b.transport_form_code WHERE tr.world_id=r.world_id AND tr.category_code='curtainsider' LIMIT 1;
   result:=tractopia.transport_readiness(r.world_id,'customer-semi',truck_id,model.code,model.cargo,model.transport_form_code,1,1,'m3',NULL);
   IF result->>'status'<>'provisional' THEN RAISE EXCEPTION 'Tractor % %',r.code,result; END IF;
   IF tractopia.transport_readiness(r.world_id,'rigid',truck_id,NULL,model.cargo,model.transport_form_code,1,1,'m3',NULL)->>'status'<>'incompatible' THEN RAISE EXCEPTION 'Tractor alone'; END IF;
  END IF;
  UPDATE tractopia.company_trucks SET condition_pct=39.99 WHERE 'TR-'||id=truck_id;
  IF tractopia.transport_readiness(r.world_id,CASE WHEN r.body_type='none' THEN 'customer-semi' ELSE 'rigid' END,truck_id,CASE WHEN r.body_type='none' THEN model.code ELSE NULL END,CASE WHEN r.body_type='none' THEN model.cargo ELSE cargo.code END,CASE WHEN r.body_type='none' THEN model.transport_form_code ELSE cargo.transport_form_code END,1,1,'m3',NULL)->>'reason' NOT LIKE 'Truck requires maintenance%' THEN RAISE EXCEPTION 'Condition boundary %',r.code; END IF;
  UPDATE tractopia.company_trucks SET condition_pct=100 WHERE 'TR-'||id=truck_id;
  n:=n+1;
 END LOOP;
 RAISE NOTICE 'PASS % truck configurations, cargo search for all 3110 items',n;
 -- One compatible owned trailer load for each of the 300 catalogue models, including chassis and drawbar.
 n:=0;
 FOR r IN SELECT m.*,tc.coupling,tc.capacity_unit FROM tractopia.trailer_models m JOIN tractopia.trailer_categories tc ON tc.code=m.category_code ORDER BY m.code LOOP
  SELECT id INTO u FROM tractopia.companies WHERE owner_id=p_id AND world_id=r.world_id;
  SELECT 'TR-'||a.id,m.code INTO truck_id,truck_model FROM tractopia.company_trucks a JOIN tractopia.truck_models m ON m.code=a.model_code WHERE a.company_id=u AND a.world_id=r.world_id AND m.coupling=r.coupling AND a.condition_pct=100 AND (r.category_code<>'low-loader' OR m.truck_class='heavy-duty-tractor') ORDER BY m.trailer_payload_t DESC LIMIT 1;
  IF truck_id IS NULL THEN
   IF r.code<>'na-drawbar-01' THEN RAISE EXCEPTION 'Unexpected missing towing vehicle %',r.code; END IF;
   SELECT 'TR-'||a.id INTO STRICT truck_id FROM tractopia.company_trucks a JOIN tractopia.truck_models m ON m.code=a.model_code WHERE a.company_id=u AND m.coupling='semi' LIMIT 1;
   INSERT INTO tractopia.company_trailers(company_id,world_id,model_code,condition_pct) VALUES(u,r.world_id,r.code,100) RETURNING 'TL-'||id INTO trailer_id;
   SELECT i.code,m.transport_form_code INTO STRICT cargo FROM tractopia.trailer_cargo_compatibility b JOIN tractopia.cargo_items i ON i.subcategory_code=b.subcategory_code JOIN tractopia.cargo_item_transport_forms m ON m.cargo_item_id=i.id AND m.transport_form_code=b.transport_form_code WHERE b.category_code=r.category_code AND b.subtype=r.subtype LIMIT 1;
   IF tractopia.transport_readiness(r.world_id,'own-drawbar',truck_id,trailer_id,cargo.code,cargo.transport_form_code,1,1,'m3',NULL)->>'status'<>'incompatible' THEN RAISE EXCEPTION 'Unsupported NA drawbar permitted'; END IF;
   RAISE NOTICE 'PASS NA drawbar correctly blocked (no regional towing model)';
   n:=n+1;CONTINUE;
  END IF;
  INSERT INTO tractopia.company_trailers(company_id,world_id,model_code,condition_pct) VALUES(u,r.world_id,r.code,40) RETURNING 'TL-'||id INTO trailer_id;
  SELECT i.code,m.transport_form_code INTO STRICT cargo FROM tractopia.trailer_cargo_compatibility b JOIN tractopia.cargo_items i ON i.subcategory_code=b.subcategory_code JOIN tractopia.cargo_item_transport_forms m ON m.cargo_item_id=i.id AND m.transport_form_code=b.transport_form_code WHERE b.category_code=r.category_code AND b.subtype=r.subtype LIMIT 1;
  mode:=CASE WHEN r.coupling='drawbar' THEN 'own-drawbar' ELSE 'own-semi' END;
  result:=tractopia.transport_readiness(r.world_id,mode,truck_id,trailer_id,cargo.code,cargo.transport_form_code,1,CASE WHEN r.subtype='iso-40' THEN 2 ELSE 1 END,r.capacity_unit,CASE WHEN r.capacity_unit='slots' THEN CASE WHEN r.subtype='iso-40' THEN 40 ELSE 20 END ELSE NULL END);
  IF result->>'status'<>'ready' OR NOT (result->>'maintenance_recommended')::boolean THEN RAISE EXCEPTION 'Trailer % %',r.code,result; END IF;
  IF r.capacity_unit IN ('slots','animals','vehicles') AND tractopia.transport_readiness(r.world_id,mode,truck_id,trailer_id,cargo.code,cargo.transport_form_code,1,1.5,r.capacity_unit,20)->>'status'<>'incompatible' THEN RAISE EXCEPTION 'Fractional unit'; END IF;
  IF r.capacity_unit='slots' AND tractopia.transport_readiness(r.world_id,mode,truck_id,trailer_id,cargo.code,cargo.transport_form_code,1,1,r.capacity_unit,NULL)->>'status'<>'incompatible' THEN RAISE EXCEPTION 'Missing container length'; END IF;
  IF r.category_code='low-loader' THEN
   SELECT 'TR-'||a.id INTO STRICT own_id FROM tractopia.company_trucks a JOIN tractopia.truck_models m ON m.code=a.model_code WHERE a.company_id=u AND a.condition_pct=100 AND m.truck_class='standard-tractor' LIMIT 1;
   IF tractopia.transport_readiness(r.world_id,mode,own_id,trailer_id,cargo.code,cargo.transport_form_code,1,1,r.capacity_unit,NULL)->>'reason' NOT LIKE 'A low-loader requires%' THEN RAISE EXCEPTION 'Low-loader on ordinary tractor'; END IF;
  END IF;
  IF tractopia.transport_readiness(r.world_id,mode,truck_id,trailer_id,cargo.code,cargo.transport_form_code,1,r.capacity+1,r.capacity_unit,NULL)->>'status'<>'incompatible' THEN RAISE EXCEPTION 'Oversize trailer'; END IF;
  IF tractopia.transport_readiness(r.world_id,mode,truck_id,trailer_id,cargo.code,cargo.transport_form_code,101,1,r.capacity_unit,NULL)->>'status'<>'incompatible' THEN RAISE EXCEPTION 'Overweight trailer'; END IF;
  IF tractopia.transport_readiness(CASE WHEN r.world_id='eu' THEN 'na' ELSE 'eu' END,mode,truck_id,trailer_id,cargo.code,cargo.transport_form_code,1,1,r.capacity_unit,NULL)->>'status'<>'incompatible' THEN RAISE EXCEPTION 'Cross world'; END IF;
  UPDATE tractopia.company_trailers SET condition_pct=39.99 WHERE 'TL-'||id=trailer_id;
  IF tractopia.transport_readiness(r.world_id,mode,truck_id,trailer_id,cargo.code,cargo.transport_form_code,1,1,r.capacity_unit,NULL)->>'reason' NOT LIKE 'Trailer requires maintenance%' THEN RAISE EXCEPTION 'Trailer condition'; END IF;
  n:=n+1;
 END LOOP;
 RAISE NOTICE 'PASS % owned trailer configurations',n;
 -- Reuse one EU rigid and assert wrong form/unit and invalid numeric/missing input.
 SELECT 'TR-'||a.id,m.code INTO STRICT truck_id,truck_model FROM tractopia.company_trucks a JOIN tractopia.truck_models m ON m.code=a.model_code WHERE a.company_id=cid AND a.condition_pct=100 AND m.body_type='dry-box' LIMIT 1;
 SELECT i.code,f.transport_form_code INTO STRICT cargo FROM tractopia.truck_body_cargo_compatibility b JOIN tractopia.cargo_items i ON i.subcategory_code=b.subcategory_code JOIN tractopia.cargo_item_transport_forms f ON f.cargo_item_id=i.id AND f.transport_form_code=b.transport_form_code WHERE b.body_type='dry-box' LIMIT 1;
 IF tractopia.transport_readiness('eu','rigid',truck_id,NULL,cargo.code,cargo.transport_form_code,1,1,'m',NULL)->>'status'<>'incompatible' OR tractopia.transport_readiness('eu','rigid',truck_id,NULL,cargo.code,'invalid',1,1,'m3',NULL)->>'status'<>'incompatible' OR tractopia.transport_readiness('eu','rigid',truck_id,NULL,cargo.code,cargo.transport_form_code,0,1,'m3',NULL)->>'status'<>'incompatible' OR tractopia.transport_readiness('eu','rigid',truck_id,NULL,cargo.code,cargo.transport_form_code,'NaN',1,'m3',NULL)->>'status'<>'incompatible' OR tractopia.transport_readiness('eu','rigid',truck_id,NULL,cargo.code,cargo.transport_form_code,1,NULL,'m3',NULL)->>'status'<>'incompatible' THEN RAISE EXCEPTION 'Invalid load accepted'; END IF;
 IF tractopia.transport_readiness('eu','own-semi',truck_id,'TL-1',cargo.code,cargo.transport_form_code,1,1,'m3',NULL)->>'status'<>'incompatible' THEN RAISE EXCEPTION 'Rigid semi coupling'; END IF;
 INSERT INTO tractopia.players(username,role) VALUES('readiness-test-'||txid_current(),'player') RETURNING id INTO other_player;
 INSERT INTO tractopia.companies(world_id,name,headquarters,owner_id) VALUES('eu','Other readiness company','Paris',other_player) RETURNING id INTO other_company;
 INSERT INTO tractopia.company_trucks(company_id,world_id,model_code) VALUES(other_company,'eu',truck_model) RETURNING 'TR-'||id INTO own_id;
 IF tractopia.transport_readiness('eu','rigid',own_id,NULL,cargo.code,cargo.transport_form_code,1,1,'m3',NULL)->>'reason' NOT LIKE 'Truck not found%' THEN RAISE EXCEPTION 'Other owner truck accepted'; END IF;
 SELECT 'TR-'||a.id INTO STRICT truck_id FROM tractopia.company_trucks a JOIN tractopia.truck_models m ON m.code=a.model_code WHERE a.company_id=cid AND a.condition_pct=100 AND m.coupling='semi' LIMIT 1;
 SELECT code INTO STRICT trailer_model FROM tractopia.trailer_models WHERE world_id='eu' AND category_code='curtainsider' LIMIT 1;
 INSERT INTO tractopia.company_trailers(company_id,world_id,model_code) VALUES(other_company,'eu',trailer_model) RETURNING 'TL-'||id INTO own_id;
 IF tractopia.transport_readiness('eu','own-semi',truck_id,own_id,cargo.code,cargo.transport_form_code,1,1,'m3',NULL)->>'reason' NOT LIKE 'Trailer not found%' THEN RAISE EXCEPTION 'Other owner trailer accepted'; END IF;
 -- The other company's opening credit belongs to the test fixture, not the checker.
 original_count:=original_count+1;
 IF (SELECT balance FROM tractopia.company_accounts WHERE company_id=cid)<>balance_before OR (SELECT count(*) FROM tractopia.company_financial_transactions)<>original_count THEN RAISE EXCEPTION 'Readiness changed funds'; END IF;
 IF has_table_privilege('tractopia_local_api','tractopia.cargo_items','SELECT') OR has_table_privilege('tractopia_local_api','tractopia.company_trucks','SELECT') OR EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(p.proacl) a WHERE p.oid='tractopia.transport_readiness(text,text,text,text,text,text,numeric,numeric,text,integer)'::regprocedure AND a.grantee=0 AND a.privilege_type='EXECUTE') THEN RAISE EXCEPTION 'Excessive privilege'; END IF;
END $$;
ROLLBACK TO SAVEPOINT readiness_regression;
COMMIT;
