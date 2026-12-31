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
COMMIT;
