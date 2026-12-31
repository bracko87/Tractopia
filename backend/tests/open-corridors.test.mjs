import test from 'node:test';
import assert from 'node:assert/strict';
import pg from 'pg';
import {pack,expansion,draft,auditOpenCorridors,auditRegionalCorridors,snapshotSha256,sourceSnapshot} from '../../scripts/geo-open-corridors.mjs';
import {importReviewedBatch,validateManifest} from '../../scripts/geo-route-import.mjs';
import {reviewedCatalogue,reviewedRoute} from '../reviewed-routing.mjs';
const approved=(m,b)=>({...m,source_batch_id:Number(b),reviewed_by:'PRIVATE FIXTURE ONLY',reviewed_at:new Date().toISOString(),routes:m.routes.map(e=>({...e,truck_access_confirmed:true,city_identity_confirmed:true}))});
test('GEO-008.5 source facts, normalized distances, draft approval gates',()=>{
 assert.equal(pack.status,'candidate-only');assert.match(snapshotSha256,/^[a-f0-9]{64}$/);
 const all=pack.groups.flatMap(g=>g.cities);assert.equal(all.length,13);assert.equal(new Set(all.map(c=>c.geonames_id)).size,13);
 const sc=draft('scotland'),us=draft('us-interstates');
 assert.deepEqual(sc.routes.map(r=>r.distance_m),[177000,159000]);
 assert.deepEqual(us.routes.map(r=>r.distance_m),[266684,234884,101984,230378,458711]);
 for(const g of pack.groups){
  const m=draft(g.id);assert.equal(m.source_batch_id,null);assert.equal(m.reviewed_by,'');
  assert.throws(()=>validateManifest(m),/existing source batch/);
  const a=approved(m,1);
  assert.throws(()=>validateManifest({...a,routes:m.routes}),/review required/);
  assert.equal(validateManifest(a),a);
  for(const r of m.routes){
   assert.equal(r.truck_access_confirmed,false);assert.equal(r.city_identity_confirmed,false);
   assert.equal(r.duration_minutes,null);assert.equal(r.mode,'road');
   assert.equal(new URL(r.evidence_url).hostname,new URL(g.source.url).hostname);
   assert.ok(!m.routes.some(e=>e.from_geonames_id===r.to_geonames_id&&e.to_geonames_id===r.from_geonames_id),'No inferred reverse');
  }
 }
 assert.throws(()=>draft('not-a-source'),/Unknown/);
});
test('GEO-008.6 extension facts, source snapshots and held-evidence gates',()=>{
 assert.equal(expansion.status,'candidate-only');
 const all=[...pack.groups,...expansion.groups];
 const anchors=all.flatMap(g=>g.cities);
 assert.equal(anchors.length,21);assert.equal(new Set(anchors.map(c=>c.geonames_id)).size,21);
 assert.deepEqual(draft('poland-motorways').routes.map(r=>r.distance_m),[152000,144000,99000]);
 assert.deepEqual(draft('us-regional-interstates').routes.map(r=>r.distance_m),[206704,301028]);
 assert.equal(expansion.held.length,8);assert.equal(expansion.held.filter(r=>r.mode==='ferry').length,2);
 for(const h of [...expansion.held,...expansion.discovered_sources])assert.throws(()=>draft(h.id),/Held evidence/);
 for(const g of expansion.groups){
  const m=draft(g.id);assert.equal(m.source_batch_id,null);
  assert.throws(()=>validateManifest(m),/existing source batch/);
  const a=approved(m,1);
  assert.throws(()=>validateManifest({...a,routes:m.routes}),/review required/);
  assert.equal(validateManifest(a),a);
  assert.ok(m.routes.every(r=>!r.truck_access_confirmed&&!r.city_identity_confirmed&&r.duration_minutes===null&&new URL(r.evidence_url).hostname===new URL(g.source.url).hostname));
  assert.equal(sourceSnapshot(g.id).filename,'geo-0086-regional-corridors.json');
  assert.match(sourceSnapshot(g.id).sha256,/^[a-f0-9]{64}$/);
 }
 assert.equal(sourceSnapshot('scotland').sha256,snapshotSha256);
});
test('GEO-008.5–6 isolated PostgreSQL combined source batch rehearsal',{skip:process.env.GEO_ROUTE_TEST!=='1'},async()=>{
 const db=new pg.Client({host:'127.0.0.1',port:Number(process.env.PGPORT||5432),database:'tractopia_dev',user:process.env.PGUSER,password:process.env.PGPASSWORD});
 await db.connect();
 const src=[],batches=[],regions=[],cities=[],ids=new Map();
 const count=async table=>Number((await db.query('SELECT count(*) n FROM tractopia.'+table)).rows[0].n);
 try{
  assert.equal(await count('cities'),0,'Only run on empty private fixture database');
  assert.equal(await count('route_links'),0);
  const empty=await auditOpenCorridors(db);assert.equal(empty.counts.missing,13);assert.equal(empty.approved_links,0);
  assert.equal(empty.groups.reduce((n,g)=>n+g.matched_endpoint_links,0),0);
  const regionalEmpty=await auditRegionalCorridors(db);assert.equal(regionalEmpty.counts.missing,21);assert.equal(regionalEmpty.approved_links,0);assert.equal(regionalEmpty.held.length,8);
  const manifests=[],regs=new Map();
  for(const g of [...pack.groups,...expansion.groups]){
   const s=(await db.query('INSERT INTO tractopia.geo_sources(name,url,license) VALUES($1,$2,$3) RETURNING id',[g.source.name+' (private fixture '+g.id+')',g.source.url,g.source.license])).rows[0].id;src.push(s);
   const b=(await db.query("INSERT INTO tractopia.geo_import_batches(source_id,filename,sha256,retrieved_at) VALUES($1,$2,$3,now()-interval '1 minute') RETURNING id",[s,sourceSnapshot(g.id).filename,sourceSnapshot(g.id).sha256])).rows[0].id;batches.push(b);
   const m=draft(g.id);await assert.rejects(importReviewedBatch(db,m,{apply:true}),/existing source batch/);
   await assert.rejects(importReviewedBatch(db,approved(m,b)),/missing/);
   for(const a of g.cities){
    let reg=regs.get(a.region);
    if(!reg){
     const c=(await db.query('SELECT id FROM tractopia.countries WHERE iso2=$1 AND world_id=$2',[a.country,a.world])).rows[0].id;
     const id=(await db.query("INSERT INTO tractopia.regions(country_id,source_code,name,coverage_status) VALUES($1,$2,'Isolated fixture region','included') RETURNING id",[c,a.region])).rows[0].id;
     regions.push(id);reg={c,id};regs.set(a.region,reg);
    }
    const id=(await db.query("INSERT INTO tractopia.cities(geonames_id,country_id,region_id,name,latitude,longitude,timezone,source_batch_id,verified_at,active) VALUES($1,$2,$3,$4,$5,$6,'UTC',$7,now(),true) RETURNING id",[a.geonames_id,reg.c,reg.id,a.name,a.lat,a.lon,b])).rows[0].id;cities.push(id);ids.set(a.geonames_id,String(id));
   }
   manifests.push(approved(m,b));
  }
  const matched=await auditOpenCorridors(db);assert.equal(matched.counts.matched,13);assert.equal(matched.approved_links,0);assert.equal(matched.groups.reduce((n,g)=>n+g.matched_endpoint_links,0),7);
  const regionalMatched=await auditRegionalCorridors(db);assert.equal(regionalMatched.counts.matched,21);assert.equal(regionalMatched.approved_links,0);assert.equal(regionalMatched.groups.reduce((n,g)=>n+g.matched_endpoint_links,0),12);
  for(const m of manifests){
   const before=await count('route_links');
   const dry=await importReviewedBatch(db,m);assert.equal(dry.planned_new_links,m.routes.length);assert.equal(await count('route_links'),before);
   const applied=await importReviewedBatch(db,m,{apply:true});assert.equal(applied.inserted_links,m.routes.length);
   const retry=await importReviewedBatch(db,m,{apply:true});assert.equal(retry.unchanged_links,m.routes.length);
  }
  assert.equal(await count('route_links'),12);
  await db.query('SET ROLE tractopia_local_api');
  try{
   assert.equal((await reviewedCatalogue(db,'eu')).link_count,5);assert.equal((await reviewedCatalogue(db,'na')).link_count,7);
   const route=(w,a,b)=>reviewedRoute(db,w,ids.get(a),ids.get(b));
   const eu=await route('eu',2640358,2657832);assert.equal(eu.status,'found');assert.equal(eu.distance_m,336000);assert.equal(eu.legs.length,2);
   assert.equal((await route('eu',2657832,2640358)).status,'no-route');
   const poland=await route('eu',3099434,3095321);assert.equal(poland.status,'found');assert.equal(poland.distance_m,395000);assert.equal(poland.legs.length,3);
   assert.equal((await route('eu',3095321,3099434)).status,'no-route');
   assert.equal((await route('eu',3099434,2657832)).status,'no-route');
   assert.equal((await route('na',5525577,5516233)).distance_m,206704);
   assert.equal((await route('na',5003132,4990729)).distance_m,301028);
   const na=await route('na',4207400,4221552);assert.equal(na.status,'found');assert.equal(na.distance_m,266684);
   assert.equal((await route('na',4207400,4692883)).status,'no-route');
   assert.equal((await route('na',2640358,2657832)).status,'invalid');
  }finally{await db.query('RESET ROLE')}
 }finally{
  if(src.length){
   await db.query('BEGIN');try{
    await db.query('DELETE FROM tractopia.route_links WHERE source_batch_id=ANY($1::bigint[])',[batches]);
    await db.query('DELETE FROM tractopia.cities WHERE id=ANY($1::bigint[])',[cities]);
    await db.query('DELETE FROM tractopia.regions WHERE id=ANY($1::bigint[])',[regions]);
    await db.query('DELETE FROM tractopia.geo_import_batches WHERE id=ANY($1::bigint[])',[batches]);
    await db.query('DELETE FROM tractopia.geo_sources WHERE id=ANY($1::bigint[])',[src]);
    await db.query('COMMIT');
   }catch(e){await db.query('ROLLBACK');throw e}
  }
  await db.end();
 }
});
