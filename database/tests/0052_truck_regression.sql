BEGIN;
DO $$
DECLARE light text; cold text; industrial text; tipper text; recycle text; tractor text; heavy text; drawbar text; eu_trailer text; na_trailer text; low_loader text; drawbar_trailer text; future text; old text; company bigint; player bigint; foreign_truck text; cargo text; low_cargo text; draw_cargo text; c record; t record;
BEGIN
 IF (SELECT count(*) FROM tractopia.truck_families)<>96 OR (SELECT count(*) FROM tractopia.truck_models)<>439 THEN RAISE EXCEPTION 'Truck catalogue count'; END IF;
 IF (SELECT count(*) FROM tractopia.cargo_items)<>3110 OR (SELECT count(*) FROM tractopia.cargo_item_transport_forms)<>7480 OR (SELECT count(*) FROM tractopia.trailer_models)<>300 OR (SELECT count(*) FROM tractopia.trailer_cargo_compatibility)<>1891 THEN RAISE EXCEPTION 'Existing catalogue changed'; END IF;
 IF (SELECT count(*) FROM tractopia.truck_body_cargo_compatibility)<>356 OR (SELECT count(DISTINCT i.id) FROM tractopia.cargo_items i JOIN tractopia.cargo_item_transport_forms m ON m.cargo_item_id=i.id JOIN tractopia.truck_body_cargo_compatibility r ON r.subcategory_code=i.subcategory_code AND r.transport_form_code=m.transport_form_code)<>1552 THEN RAISE EXCEPTION 'Rigid coverage changed'; END IF;
 IF (SELECT count(*) FROM tractopia.truck_families WHERE production_status='current')<>78 OR (SELECT count(*) FROM tractopia.truck_families WHERE production_status='used-only')<>18 THEN RAISE EXCEPTION 'Market status count'; END IF;
 IF EXISTS(SELECT 1 FROM tractopia.truck_families f WHERE NOT EXISTS(SELECT 1 FROM tractopia.truck_models m WHERE m.family_code=f.code)) THEN RAISE EXCEPTION 'Empty family'; END IF;
 IF (SELECT count(*) FROM (SELECT DISTINCT world_id,truck_class FROM tractopia.truck_models) x)<>12 OR (SELECT count(*) FROM (SELECT DISTINCT world_id,f.production_status FROM tractopia.truck_models m JOIN tractopia.truck_families f USING(world_id) WHERE f.code=m.family_code) x)<>4 THEN RAISE EXCEPTION 'Regional class or status coverage'; END IF;
 IF EXISTS(SELECT 1 FROM tractopia.truck_body_cargo_compatibility r JOIN tractopia.cargo_subcategories s ON s.code=r.subcategory_code WHERE s.category_code IN ('passenger-vehicles','commercial-vehicles','live-animals','hazardous-waste','special-and-oversized-cargo','industrial-machinery') OR s.code='automotive-components-vehicle-batteries' OR r.transport_form_code IN ('bulk-liquid','powder-bulk','compressed-gas','liquefied-gas','wheeled-vehicles','live-animals','oversized-units','freight-containers')) THEN RAISE EXCEPTION 'Special goods enabled'; END IF;
 IF EXISTS(SELECT 1 FROM tractopia.truck_body_cargo_compatibility r JOIN tractopia.cargo_subcategories s ON s.code=r.subcategory_code WHERE s.category_code='frozen-food' AND r.body_type<>'refrigerated') THEN RAISE EXCEPTION 'Frozen cargo separation'; END IF;
 -- Every market listing gets a positive used check and a correct new/used/future/other-world check.
 FOR t IN SELECT m.*,f.production_status,f.available_from_year FROM tractopia.truck_models m JOIN tractopia.truck_families f ON f.code=m.family_code LOOP
  IF NOT tractopia.truck_market_eligible(t.code,t.world_id,2026,'used') OR tractopia.truck_market_eligible(t.code,t.world_id,2026,'new')<>(t.production_status='current')
     OR tractopia.truck_market_eligible(t.code,t.world_id,t.available_from_year-1,'used') OR tractopia.truck_market_eligible(t.code,CASE WHEN t.world_id='eu' THEN 'na' ELSE 'eu' END,2026,'new')
     OR tractopia.truck_market_eligible(t.code,t.world_id,2026,'lease') THEN RAISE EXCEPTION 'Market gate %',t.code; END IF;
 END LOOP;
 SELECT code INTO STRICT light FROM tractopia.truck_models WHERE world_id='eu' AND truck_class='light-rigid' AND body_type='dry-box' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT cold FROM tractopia.truck_models WHERE world_id='eu' AND truck_class='light-rigid' AND body_type='refrigerated' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT industrial FROM tractopia.truck_models WHERE world_id='eu' AND body_type='industrial-flatbed' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT tipper FROM tractopia.truck_models WHERE world_id='eu' AND body_type='construction-tipper' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT recycle FROM tractopia.truck_models WHERE world_id='eu' AND body_type='recycling-body' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT tractor FROM tractopia.truck_models WHERE world_id='eu' AND truck_class='standard-tractor' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT heavy FROM tractopia.truck_models WHERE world_id='eu' AND truck_class='heavy-duty-tractor' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT drawbar FROM tractopia.truck_models WHERE world_id='eu' AND coupling='drawbar' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT eu_trailer FROM tractopia.trailer_models WHERE world_id='eu' AND category_code='dry-van' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT na_trailer FROM tractopia.trailer_models WHERE world_id='na' AND category_code='dry-van' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT low_loader FROM tractopia.trailer_models WHERE world_id='eu' AND category_code='low-loader' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT drawbar_trailer FROM tractopia.trailer_models WHERE world_id='eu' AND category_code='drawbar' ORDER BY code LIMIT 1;
 SELECT code INTO STRICT foreign_truck FROM tractopia.truck_models WHERE world_id='na' ORDER BY code LIMIT 1;
 cargo:='consumer-leather-dress-shoes';
 IF NOT tractopia.truck_can_carry(light,'eu',cargo,'boxes-and-cartons',2,5,2026)
 OR tractopia.truck_can_carry(light,'eu',cargo,'boxes-and-cartons',5,5,2026)
 OR tractopia.truck_can_carry(light,'eu',cargo,'boxes-and-cartons',1,999,2026)
 OR tractopia.truck_can_carry(light,'eu',cargo,'boxes-and-cartons',0,5,2026)
 OR tractopia.truck_can_carry(light,'eu',cargo,'boxes-and-cartons',NULL,5,2026)
 OR tractopia.truck_can_carry(light,'na',cargo,'boxes-and-cartons',1,5,2026)
 OR tractopia.truck_can_carry(light,'eu',cargo,'boxes-and-cartons',1,5,2026,eu_trailer)
 THEN RAISE EXCEPTION 'Light rigid boundary'; END IF;
 IF NOT tractopia.truck_can_carry(cold,'eu','food-frozen-peas','boxes-and-cartons',1,5,2026)
 OR tractopia.truck_can_carry(light,'eu','food-frozen-peas','boxes-and-cartons',1,5,2026)
 OR tractopia.truck_can_carry(cold,'eu',cargo,'boxes-and-cartons',1,5,2026)
 OR NOT tractopia.truck_can_carry(tipper,'eu','construction-washed-construction-sand','loose-dry-bulk',5,5,2026)
 OR NOT tractopia.truck_can_carry(recycle,'eu','waste-recovered-corrugated-cardboard','bales',1,5,2026)
 OR tractopia.truck_can_carry(recycle,'eu','waste-spent-lead-acid-batteries','individual-units',1,5,2026)
 OR tractopia.truck_can_carry(industrial,'eu','transport-city-cars','wheeled-vehicles',1,5,2026)
 THEN RAISE EXCEPTION 'Body specialization'; END IF;
 IF NOT tractopia.truck_can_carry(tractor,'eu',cargo,'boxes-and-cartons',5,5,2026,eu_trailer)
 OR tractopia.truck_can_carry(tractor,'eu',cargo,'boxes-and-cartons',5,5,2026)
 OR tractopia.truck_can_carry(tractor,'eu',cargo,'boxes-and-cartons',5,5,2026,na_trailer)
 OR tractopia.truck_can_carry(tractor,'eu',cargo,'boxes-and-cartons',30,5,2026,eu_trailer)
 OR tractopia.truck_can_carry(tractor,'eu',cargo,'boxes-and-cartons',5,5,2026,drawbar_trailer)
 OR tractopia.truck_can_carry(drawbar,'eu',cargo,'boxes-and-cartons',5,5,2026,eu_trailer)
 OR NOT tractopia.truck_can_carry(drawbar,'eu',cargo,'boxes-and-cartons',5,5,2026,drawbar_trailer)
 OR tractopia.truck_can_carry(drawbar,'eu',cargo,'boxes-and-cartons',13,5,2026,drawbar_trailer)
 THEN RAISE EXCEPTION 'Coupling or payload rules'; END IF;
 SELECT i.code,m.transport_form_code INTO STRICT c FROM tractopia.cargo_items i JOIN tractopia.cargo_item_transport_forms m ON m.cargo_item_id=i.id JOIN tractopia.trailer_cargo_compatibility r ON r.subcategory_code=i.subcategory_code AND r.transport_form_code=m.transport_form_code WHERE r.category_code='low-loader' ORDER BY i.code,m.transport_form_code LIMIT 1;
 IF NOT tractopia.truck_can_carry(heavy,'eu',c.code,c.transport_form_code,30,5,2026,low_loader) OR tractopia.truck_can_carry(tractor,'eu',c.code,c.transport_form_code,1,1,2026,low_loader) THEN RAISE EXCEPTION 'Heavy transport'; END IF;
 -- Verify every rigid body rule actually applies to one existing cargo form and check all models for a valid example.
 FOR t IN SELECT m.*,f.available_from_year FROM tractopia.truck_models m JOIN tractopia.truck_families f ON f.code=m.family_code WHERE m.body_type<>'none' LOOP
  SELECT i.code,r.transport_form_code INTO STRICT c FROM tractopia.truck_body_cargo_compatibility r JOIN tractopia.cargo_items i ON i.subcategory_code=r.subcategory_code JOIN tractopia.cargo_item_transport_forms m ON m.cargo_item_id=i.id AND m.transport_form_code=r.transport_form_code WHERE r.body_type=t.body_type ORDER BY i.code,r.transport_form_code LIMIT 1;
  IF NOT tractopia.truck_can_carry(t.code,t.world_id,c.code,c.transport_form_code,t.payload_t,t.capacity,2026)
   OR tractopia.truck_can_carry(t.code,t.world_id,c.code,c.transport_form_code,t.payload_t+1,t.capacity,2026)
   OR tractopia.truck_can_carry(t.code,t.world_id,c.code,c.transport_form_code,t.payload_t,t.capacity+1,2026)
   OR tractopia.truck_can_carry(t.code,t.world_id,c.code,c.transport_form_code,1,1,t.available_from_year-1)
  THEN RAISE EXCEPTION 'Rigid capacity or era gate %',t.code; END IF;
 END LOOP;
 INSERT INTO tractopia.players(username,role) VALUES ('car0066-regression-'||txid_current(),'player') RETURNING id INTO player;
 INSERT INTO tractopia.companies(world_id,name,headquarters,owner_id) VALUES('eu','CAR0066 test','Hamburg',player) RETURNING id INTO company;
 INSERT INTO tractopia.company_trucks(company_id,world_id,model_code) VALUES(company,'eu',light);
 BEGIN INSERT INTO tractopia.company_trucks(company_id,world_id,model_code) VALUES(company,'eu',foreign_truck); RAISE EXCEPTION 'Cross-world truck'; EXCEPTION WHEN foreign_key_violation THEN NULL; END;
 BEGIN INSERT INTO tractopia.company_trucks(company_id,world_id,model_code,condition_pct) VALUES(company,'eu',light,101); RAISE EXCEPTION 'Invalid condition'; EXCEPTION WHEN check_violation THEN NULL; END;
 IF has_table_privilege('tractopia_local_api','tractopia.company_trucks','SELECT') OR has_table_privilege('tractopia_local_api','tractopia.company_trucks','INSERT') OR NOT has_table_privilege('tractopia_local_api','tractopia.truck_models','SELECT') THEN RAISE EXCEPTION 'API permissions'; END IF;
 RAISE NOTICE 'PASS CAR-006.6: complete market gates, rigid cargo and size, trailer coupling, special freight, ownership, permissions';
END $$;
ROLLBACK;
