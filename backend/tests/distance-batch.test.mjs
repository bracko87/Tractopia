import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import pg from 'pg';
import {parseMatrix,inspectMatrix,buildMatrixDraft,auditMatrixDraft} from '../../scripts/geo-distance-batch.mjs';
import {importReviewedBatch,validateManifest} from '../../scripts/geo-route-import.mjs';
import {reviewedRoute} from '../reviewed-routing.mjs';
const read=n=>fs.readFileSync(new URL('../../database/route-import/'+n,import.meta.url));
const us=JSON.parse(read('geo-0087-us-selection.json')),ca=JSON.parse(read('geo-0087-alberta-selection.template.json'));
const matrix=parseMatrix(read('geo-0087-us-matrix.csv'));
const draft=buildMatrixDraft(matrix,us);
test('GEO-008.7 actual normalized FHWA distances, exact directions and draft gates',()=>{
 assert.deepEqual(draft.routes.map(r=>r.distance_m),[139450, 302235, 212256, 527929]);
 assert.equal(draft.cities.length,8);assert.equal(draft.source_batch_sha256,us.source.expected_sha256);
 assert.ok(draft.routes.every(r=>!r.truck_access_confirmed&&!r.city_identity_confirmed&&r.duration_minutes===null&&r.source_record_ref.includes('published route length')));
 assert.throws(()=>validateManifest(draft),/existing source batch/);
 const reverse=structuredClone(us);reverse.links=[{from:'Slidell',to:'Baton Rouge',road_class:'motorway'}];
 assert.throws(()=>buildMatrixDraft(matrix,reverse),/Missing\/invalid selected distance/);
 const bad=structuredClone(us);bad.source.expected_sha256='0'.repeat(64);
 assert.throws(()=>buildMatrixDraft(matrix,bad),/checksum/);
 const dup=structuredClone(us);dup.links.push(dup.links[0]);
 assert.throws(()=>buildMatrixDraft(matrix,dup),/Duplicate selected/);
 const cross=structuredClone(us);cross.cities[0].world='eu';
 assert.throws(()=>buildMatrixDraft(matrix,cross),/cross-world/);
 const many=structuredClone(us);many.links=Array(501).fill(many.links[0]);
 assert.throws(()=>buildMatrixDraft(matrix,many),/1–500/);
});
test('GEO-008.7 CSV size, BOM, quote, labels and invalid values',()=>{
 const m=parseMatrix(Buffer.from('\uFEFForigin,"B, East",A\r\nA,12,0\r\n"B, East",0,15\r\n'));
 assert.deepEqual(inspectMatrix(m).destination_labels,['B, East','A']);
 assert.equal(m.origins.get('A')[0],'12');
 for(const [input,msg] of [['origin,A,A\nA,1,2',/duplicate destination/],['origin,A\nA,1\nA,2',/duplicate origin/],['origin,A,B\nA,1',/Non-rectangular/],['origin,A\n"A,1',/Unterminated/],['origin,A\n"A"x,1',/Unexpected/]])assert.throws(()=>parseMatrix(input),msg);
 assert.throws(()=>parseMatrix(Buffer.alloc(10*1024*1024+1)),/10 MiB/);
 const s={...us,source:{...us.source,expected_sha256:null},links:[us.links[0]]};
 for(const value of ['','0','-1','abc','Infinity','1e3'])assert.throws(()=>buildMatrixDraft(parseMatrix('origin,Slidell\nBaton Rouge,'+value),s),/Missing\/invalid/);
});
test('GEO-008.7 393-by-393 synthetic scale rehearsal selects only twelve links',()=>{
 const labels=[...ca.cities.map(c=>c.label),...Array.from({length:386},(_,i)=>'Synthetic '+i)];
 const selected=new Set(ca.links.map(l=>l.from+'|'+l.to));
 const csv=['origin,'+labels.join(','),...labels.map(a=>[a,...labels.map(b=>selected.has(a+'|'+b)?'1000':'0')].join(','))].join('\n');
 const m=parseMatrix(csv), d=buildMatrixDraft(m,ca);
 assert.equal(inspectMatrix(m).matrix_cells,154449);
 assert.equal(d.routes.length,12);assert.equal(d.cities.length,7);
 assert.ok(d.routes.every(x=>x.distance_m===1000000&&!x.truck_access_confirmed));
});
test('GEO-008.7 private PostgreSQL rehearsal: source checksum, audit, dry run and directed apply',{skip:process.env.GEO_ROUTE_TEST!=='1'},async()=>{
 const db=new pg.Client({host:'127.0.0.1',port:Number(process.env.PGPORT||5432),database:'tractopia_dev',user:process.env.PGUSER,password:process.env.PGPASSWORD});
 await db.connect();
 const count=async t=>Number((await db.query('SELECT count(*) n FROM tractopia.'+t)).rows[0].n);
 let source,batch;const regions=[],cities=[],regs=new Map(),ids=new Map();
 try{
  assert.equal(await count('cities'),0,'Only run on empty private fixture database');
  assert.equal(await count('route_links'),0);
  const empty=await auditMatrixDraft(db,draft,matrix);assert.equal(empty.counts.missing,8);assert.equal(empty.approved_links,0);
  await assert.rejects(importReviewedBatch(db,draft,{apply:true}),/existing source batch/);
  source=(await db.query('INSERT INTO tractopia.geo_sources(name,url,license) VALUES($1,$2,$3) RETURNING id',['FHWA matrix private fixture',us.source.evidence_url,'US federal public domain candidate'])).rows[0].id;
  batch=(await db.query("INSERT INTO tractopia.geo_import_batches(source_id,filename,sha256,retrieved_at) VALUES($1,$2,$3,now()-interval '1 minute') RETURNING id",[source,'geo-0087-us-matrix.csv',matrix.sha256])).rows[0].id;
  const approved={...draft,source_batch_id:Number(batch),reviewed_by:'PRIVATE FIXTURE ONLY',reviewed_at:new Date().toISOString(),routes:draft.routes.map(r=>({...r,truck_access_confirmed:true,city_identity_confirmed:true}))};
  await assert.rejects(importReviewedBatch(db,{...approved,source_batch_sha256:'0'.repeat(64)}),/checksum differs/);
  await assert.rejects(importReviewedBatch(db,approved),/missing/);
  for(const a of draft.cities){
   let reg=regs.get(a.region);
   if(!reg){
    const c=(await db.query('SELECT id FROM tractopia.countries WHERE iso2=$1 AND world_id=$2',[a.country,a.world])).rows[0].id;
    const id=(await db.query("INSERT INTO tractopia.regions(country_id,source_code,name,coverage_status) VALUES($1,$2,'Isolated matrix fixture','included') RETURNING id",[c,a.region])).rows[0].id;
    regions.push(id);reg={c,id};regs.set(a.region,reg);
   }
   const id=(await db.query("INSERT INTO tractopia.cities(geonames_id,country_id,region_id,name,latitude,longitude,timezone,source_batch_id,verified_at,active) VALUES($1,$2,$3,$4,$5,$6,'UTC',$7,now(),true) RETURNING id",[a.geonames_id,reg.c,reg.id,a.name,a.lat,a.lon,batch])).rows[0].id;
   cities.push(id);ids.set(a.geonames_id,String(id));
  }
  const audit=await auditMatrixDraft(db,draft,matrix);assert.equal(audit.counts.matched,8);assert.equal(audit.matched_endpoint_links,4);assert.equal(audit.approved_links,0);
  assert.equal((await importReviewedBatch(db,approved)).planned_new_links,4);assert.equal(await count('route_links'),0);
  assert.equal((await importReviewedBatch(db,approved,{apply:true})).inserted_links,4);
  assert.equal((await importReviewedBatch(db,approved,{apply:true})).unchanged_links,4);
  await db.query('SET ROLE tractopia_local_api');
  try{
   assert.equal((await reviewedRoute(db,'na',ids.get(4315588),ids.get(4341727))).distance_m,draft.routes[0].distance_m);
   assert.equal((await reviewedRoute(db,'na',ids.get(4341727),ids.get(4315588))).status,'no-route');
  }finally{await db.query('RESET ROLE')}
 }finally{
  if(source){
   await db.query('BEGIN');try{
    if(batch)await db.query('DELETE FROM tractopia.route_links WHERE source_batch_id=$1',[batch]);
    await db.query('DELETE FROM tractopia.cities WHERE id=ANY($1::bigint[])',[cities]);
    await db.query('DELETE FROM tractopia.regions WHERE id=ANY($1::bigint[])',[regions]);
    if(batch)await db.query('DELETE FROM tractopia.geo_import_batches WHERE id=$1',[batch]);
    await db.query('DELETE FROM tractopia.geo_sources WHERE id=$1',[source]);
    await db.query('COMMIT');
   }catch(e){await db.query('ROLLBACK');throw e}
  }
  await db.end();
 }
});
