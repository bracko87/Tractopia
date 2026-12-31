BEGIN;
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
ROLLBACK;
