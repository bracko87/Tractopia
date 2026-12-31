import test from 'node:test';
import assert from 'node:assert/strict';
import pg from 'pg';
import {pilot} from '../route-pilot.mjs';
import {reviewedCatalogue,reviewedRoute} from '../reviewed-routing.mjs';
import {auditPilot,importReviewedBatch,validateManifest} from '../../scripts/geo-route-import.mjs';
const execute=process.env.GEO_ROUTE_TEST==='1';
// Only empty private fixture databases. Never run this integration test in the actual game database.
test('GEO-008.4 isolated PostgreSQL reviewed import and network integration',{skip:!execute},async()=>{
 const db=new pg.Client({host:'127.0.0.1',port:Number(process.env.PGPORT||5432),database:'tractopia_dev',user:process.env.PGUSER,password:process.env.PGPASSWORD});
 await db.connect();
 const src=[],batch=[],regs=[],city=[];
 const count=async()=>Number((await db.query('SELECT count(*) n FROM tractopia.route_links')).rows[0].n);
 const clone=x=>JSON.parse(JSON.stringify(x));
 let groups=0;
 try{
  const c=(await db.query('SELECT count(*) n FROM tractopia.cities')).rows[0].n;
  assert.equal(c,'0','Private test DB must have no cities');assert.equal(await count(),0,'Private test DB must have no links');
  const audit=await auditPilot(db);assert.equal(audit.counts.missing,26);assert.equal(audit.promotable_links,0);groups++;
  const subset=pilot.nodes.filter(n=>['london','dover','calais','albany','utica'].includes(n.id)).map(n=>({...n}));
  const citySpecs=subset.map(({geonames_id,world,country,region,name,lat,lon})=>({geonames_id,world,country,region,name,lat,lon}));
  const s=(await db.query("INSERT INTO tractopia.geo_sources(name,url,license) VALUES('GEO-008.4 isolated fixture','https://example.invalid/fixture','private synthetic test only') RETURNING id")).rows[0].id;src.push(s);
  const b=(await db.query("INSERT INTO tractopia.geo_import_batches(source_id,filename,sha256,retrieved_at) VALUES($1,'synthetic-fixtures',repeat('a',64),now()-interval '1 minute') RETURNING id",[s])).rows[0].id;batch.push(b);
  const regions=new Map();
  for(const n of subset){
   let reg=regions.get(n.region);
   if(!reg){const c=(await db.query('SELECT id FROM tractopia.countries WHERE iso2=$1 AND world_id=$2',[n.country,n.world])).rows[0].id;const id=(await db.query("INSERT INTO tractopia.regions(country_id,source_code,name,coverage_status) VALUES($1,$2,'Isolated fixture region','included') RETURNING id",[c,n.region])).rows[0].id;regs.push(id);reg={c,id};regions.set(n.region,reg)}
   const id=(await db.query("INSERT INTO tractopia.cities(geonames_id,country_id,region_id,name,latitude,longitude,timezone,source_batch_id,verified_at,active) VALUES($1,$2,$3,$4,$5,$6,'UTC',$7,now(),true) RETURNING id",[n.geonames_id,reg.c,reg.id,n.name,n.lat,n.lon,b])).rows[0].id;
   city.push(id);n.fixture_id=id;
  }
  const lookup=id=>subset.find(n=>n.id===id);
  const edge=(from,to,mode,distance_m,duration_minutes)=>({world:lookup(from).world,from_geonames_id:lookup(from).geonames_id,to_geonames_id:lookup(to).geonames_id,mode,road_class:mode==='road'?'main-road':null,distance_m,duration_minutes,evidence_url:'https://example.invalid/fixture',source_record_ref:'isolated test '+from+'-'+to,truck_access_confirmed:true,city_identity_confirmed:true});
  const m={version:1,source_batch_id:Number(b),reviewed_by:'Private test fixture',reviewed_at:new Date().toISOString(),reuse_basis:'own-data',reuse_evidence:'synthetic test data only; never retained',cities:citySpecs,routes:[edge('london','dover','road',122000,null),edge('dover','calais','ferry',50004,90),edge('albany','utica','road',136311,null)]};
  const matched=await auditPilot(db);assert.equal(matched.counts.matched,5);assert.equal(matched.counts.missing,21);assert.equal(matched.promotable_links,0);groups++;
  // Rejected manifest preflight and source review.
  for(const edit of [x=>x.reuse_evidence='',x=>x.routes[0].truck_access_confirmed=false,x=>x.routes[0].city_identity_confirmed=false,x=>x.routes[0].road_class=null,x=>x.routes[1].duration_minutes=null,x=>x.routes.push(x.routes[0]),x=>x.routes[0].to_geonames_id=lookup('albany').geonames_id,x=>x.routes[0].evidence_url='https://travelmath.com/restricted']){
   const x=clone(m);edit(x);assert.throws(()=>validateManifest(x));
  }groups++;
  const bad=clone(m);bad.cities[0].region=bad.cities[0].country+'.WRONG';await assert.rejects(importReviewedBatch(db,bad,{apply:true}),/geography-mismatch/);
  const missing=clone(m),old=missing.cities[0].geonames_id;missing.cities[0].geonames_id=999999991;for(const e of missing.routes){if(e.from_geonames_id===old)e.from_geonames_id=999999991;if(e.to_geonames_id===old)e.to_geonames_id=999999991}
  await assert.rejects(importReviewedBatch(db,missing,{apply:true}),/missing/);
  const drift=clone(m);drift.cities[0].lat+=1;await assert.rejects(importReviewedBatch(db,drift,{apply:true}),/coordinate-mismatch/);
  await db.query('UPDATE tractopia.cities SET active=false WHERE id=$1',[city[0]]);await assert.rejects(importReviewedBatch(db,m,{apply:true}),/not-eligible/);await db.query('UPDATE tractopia.cities SET active=true WHERE id=$1',[city[0]]);
  groups++;
  const implausible=clone(m);implausible.routes[2].distance_m=10;await assert.rejects(importReviewedBatch(db,implausible,{apply:true}),/Implausible/);assert.equal(await count(),0);
  const wrongSource=clone(m);wrongSource.routes[0].evidence_url='https://example.org/not-this-batch';await assert.rejects(importReviewedBatch(db,wrongSource,{apply:true}),/source batch host/);
  await db.query("UPDATE tractopia.geo_sources SET license='pending' WHERE id=$1",[s]);await assert.rejects(importReviewedBatch(db,m,{apply:true}),/not cleared/);await db.query("UPDATE tractopia.geo_sources SET license='private synthetic test only' WHERE id=$1",[s]);assert.equal(await count(),0);groups++;
  const dry=await importReviewedBatch(db,m);assert.equal(dry.planned_new_links,3);assert.equal(dry.inserted_links,0);assert.equal(await count(),0);
  const applied=await importReviewedBatch(db,m,{apply:true});assert.equal(applied.inserted_links,3);assert.equal(await count(),3);
  const retry=await importReviewedBatch(db,m,{apply:true});assert.equal(retry.inserted_links,0);assert.equal(retry.unchanged_links,3);
  const conflict=clone(m);conflict.routes[0].distance_m+=1000;await assert.rejects(importReviewedBatch(db,conflict,{apply:true}),/Existing route differs/);assert.equal(await count(),3);groups++;
  // API gets only the reviewed projections, not raw tables or write access.
  await db.query('SET ROLE tractopia_local_api');try{
   for(const table of ['route_links','cities','geo_sources','geo_import_batches','usable_route_links','route_eligible_cities'])await assert.rejects(db.query('SELECT * FROM tractopia.'+table+' LIMIT 1'),e=>e.code==='42501');
   await assert.rejects(db.query('DELETE FROM tractopia.route_links'),e=>e.code==='42501');
   await assert.rejects(importReviewedBatch(db,m,{apply:true}),/owner/);
   const eu=await reviewedCatalogue(db,'eu'),na=await reviewedCatalogue(db,'na');assert.equal(eu.nodes.length,3);assert.equal(eu.link_count,2);assert.equal(na.nodes.length,2);
   const r=await reviewedRoute(db,'eu',lookup('london').fixture_id,lookup('calais').fixture_id);assert.equal(r.distance_m,172004);assert.equal(r.estimated_minutes,195);assert.equal(r.ferry_minutes,90);assert.equal(r.international_legs,1);assert.equal(r.preview_only,false);
   assert.equal((await reviewedRoute(db,'eu',lookup('calais').fixture_id,lookup('london').fixture_id)).status,'no-route');
   assert.equal((await reviewedRoute(db,'na',lookup('london').fixture_id,lookup('calais').fixture_id)).status,'invalid');
   assert.equal(await reviewedCatalogue(db,'bad'),null);
  }finally{await db.query('RESET ROLE')}groups++;
  await db.query('UPDATE tractopia.cities SET active=false WHERE id=$1',[lookup('calais').fixture_id]);
  assert.equal((await reviewedCatalogue(db,'eu')).link_count,1);
  await db.query('UPDATE tractopia.cities SET active=true WHERE id=$1',[lookup('calais').fixture_id]);
  await db.query("UPDATE tractopia.geo_sources SET license='' WHERE id=$1",[s]);assert.equal((await reviewedCatalogue(db,'eu')).link_count,0);await db.query("UPDATE tractopia.geo_sources SET license='private synthetic test only' WHERE id=$1",[s]);
  assert.equal((await reviewedCatalogue(db,'eu')).link_count,2);groups++;
  console.log('PASS '+groups+' private database integration groups; real pilot audit, explicit approval gates, atomic apply/idempotence/conflict, scoped read-only API, later city/source edits');
 }finally{
  if(src.length){await db.query('BEGIN');try{await db.query('DELETE FROM tractopia.route_links WHERE source_batch_id=ANY($1::bigint[])',[batch]);await db.query('DELETE FROM tractopia.cities WHERE id=ANY($1::bigint[])',[city]);await db.query('DELETE FROM tractopia.regions WHERE id=ANY($1::bigint[])',[regs]);await db.query('DELETE FROM tractopia.geo_import_batches WHERE id=ANY($1::bigint[])',[batch]);await db.query('DELETE FROM tractopia.geo_sources WHERE id=ANY($1::bigint[])',[src]);await db.query('COMMIT')}catch(e){await db.query('ROLLBACK');throw e}}
  await db.end();
 }
});
