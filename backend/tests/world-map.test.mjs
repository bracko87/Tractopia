import test from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import pg from 'pg';
import {auditConnectivity,worldMap} from '../world-map.mjs';
import {reviewedRoute} from '../reviewed-routing.mjs';
const worldNodes=['1','2','3','4','5'].map(id=>({id}));
const link=(from,to,mode='road',points=null)=>({from,to,mode,points});
test('GEO-008.8 connectivity includes isolated cities, directed gaps, ferries and overnight stops',()=>{
 const links=[link('1','2','road',[[0,0],[1,1]]),link('2','1'),link('2','3','ferry'),link('4','5')];
 const audit=auditConnectivity([...worldNodes,{id:'6'}],links,[{from:'1',to:'2',overnight_allowed:true},{from:'2',to:'1',overnight_allowed:false}]);
 assert.deepEqual(audit,{cities:6,links:4,isolated:1,no_road:2,no_outgoing:3,no_incoming:2,components:3,largest_component:3,roundtrip_from_largest_component_anchor:2,shaped_links:1,road_links:3,overnight_covered_road_links:1,stops:2,overnight_stops:1});
 assert.throws(()=>auditConnectivity(worldNodes,[link('1','6')],[]),/unknown city/);
 assert.equal(auditConnectivity([],[],[]).components,0);
});
test('GEO-008.8 sparse 20,000 city coverage audit',()=>{
 const cities=Array.from({length:20000},(_,i)=>({id:String(i)}));
 const links=cities.slice(1).map((c,i)=>link(String(i),c.id));
 const a=auditConnectivity(cities,links,[]);
 assert.equal(a.largest_component,20000);assert.equal(a.links,19999);assert.equal(a.roundtrip_from_largest_component_anchor,1);
});
test('GEO-008.8 local PostgreSQL map isolation, geographic shapes, truck stops and route distance',{skip:process.env.GEO_ROUTE_TEST!=='1'},async()=>{
 const options={host:'127.0.0.1',port:Number(process.env.PGPORT||5432),database:'tractopia_dev',user:process.env.PGUSER,password:process.env.PGPASSWORD};
 const pool=new pg.Pool(options), api=new pg.Pool({...options,user:'tractopia_local_api',password:''});
 const db=await pool.connect();const batchIds=[],sources=[],regions=[],cities=[];
 try{
  assert.equal((await db.query('SELECT count(*) n FROM tractopia.cities')).rows[0].n,'0','Empty fixture DB only');
  const empty=await worldMap(api,'eu');assert.equal(empty.audit.cities,0);assert.ok(empty.countries.some(c=>c.iso==='DE'));assert.equal(await worldMap(api,'xx'),null);
  const source=(await db.query("INSERT INTO tractopia.geo_sources(name,url,license) VALUES('World map test only','https://example.invalid/map','private fixture') RETURNING id")).rows[0].id;sources.push(source);
  const batch=(await db.query("INSERT INTO tractopia.geo_import_batches(source_id,filename,sha256,retrieved_at) VALUES($1,'synthetic',repeat('c',64),now()-interval '1 minute') RETURNING id",[source])).rows[0].id;batchIds.push(batch);
  async function addCity(world,country,region,name,lat,lon,geo){
   const co=(await db.query('SELECT id FROM tractopia.countries WHERE world_id=$1 AND iso2=$2',[world,country])).rows[0].id;
   let r=(await db.query('SELECT id FROM tractopia.regions WHERE country_id=$1 AND source_code=$2',[co,region])).rows[0]?.id;
   if(!r){r=(await db.query("INSERT INTO tractopia.regions(country_id,source_code,name,coverage_status) VALUES($1,$2,'test region','included') RETURNING id",[co,region])).rows[0].id;regions.push(r)}
   const id=(await db.query("INSERT INTO tractopia.cities(country_id,region_id,name,latitude,longitude,geonames_id,timezone,source_batch_id,verified_at,active) VALUES($1,$2,$3,$4,$5,$6,'UTC',$7,now(),true) RETURNING id",[co,r,name,lat,lon,geo,batch])).rows[0].id;cities.push(id);return id;
  }
  const a=await addCity('eu','DE','DE.fixture','Fixture A',52,10,99000001),b=await addCity('eu','DE','DE.fixture','Fixture B',52,11,99000002),c=await addCity('eu','DE','DE.fixture','Fixture isolated',53,11,99000003);
  const na=await addCity('na','CA','CA.fixture','Fixture Canada',50,-110,99000004);
  const exportSql=fs.readFileSync(new URL('../../database/audits/geo-00811-city-export.sql',import.meta.url),'utf8');
  const {rows:[exported]}=await db.query(exportSql);const {worlds}=exported.catalogue;
  assert.deepEqual(worlds.find(w=>w.world==='eu').cities.map(x=>x.id),[a,b,c]);
  assert.deepEqual(worlds.find(w=>w.world==='na').cities.map(x=>x.id),[na]);
  assert.equal(worlds.find(w=>w.world==='eu').cities[0].geonames_id,'99000001');
  const add=async(from,to)=>db.query("INSERT INTO tractopia.route_links(world_id,from_city_id,to_city_id,transport_mode,road_class,distance_m,source_batch_id,source_record_ref,evidence_url,verified_at) VALUES('eu',$1,$2,'road','motorway',90000,$3,'test road','https://example.invalid/map',now())",[from,to,batch]);
  await add(a,b);await add(b,a);
  const addShape=points=>db.query("INSERT INTO tractopia.route_link_shapes VALUES('eu',$1,$2,'road',$3,$4,'fixture trace',now())",[a,b,JSON.stringify(points),batch]);
  await assert.rejects(addShape([[11,52],[10,52]]),/endpoints/);
  await assert.rejects(addShape([[10,52],[200,52],[11,52]]),/Invalid geometry/);
  await addShape([[10,52],[10.5,52.1],[11,52]]);
  const stop=(name,kind,offset,overnight,ref)=>db.query("INSERT INTO tractopia.route_rest_stops(world_id,from_city_id,to_city_id,name,kind,latitude,longitude,offset_m,overnight_allowed,source_batch_id,source_record_ref,verified_at) VALUES('eu',$1,$2,$3,$4,52.1,10.5,$5,$6,$7,$8,now())",[a,b,name,kind,offset,overnight,batch,ref]);
  await assert.rejects(stop('too far','truck-stop',90001,true,'bad'),/valid distance offset/);
  await stop('Fixture rest','truck-parking',45000,true,'rest');await stop('Fixture fuel','fuel-station',40000,false,'fuel');
  const eu=await worldMap(api,'eu');assert.equal(eu.cities.length,3);assert.equal(eu.audit.isolated,1);assert.equal(eu.audit.shaped_links,1);assert.equal(eu.audit.overnight_covered_road_links,1);assert.equal(eu.stops.length,2);assert.equal(eu.sources.length,1);
  assert.ok(eu.cities.some(x=>x.id===c));assert.equal(eu.links.find(x=>x.from===a).points.length,3);
  assert.equal((await reviewedRoute(api,'eu',a,b)).distance_m,90000);
  assert.deepEqual((await worldMap(api,'na')).cities.map(x=>x.id),[na]);
  assert.equal((await worldMap(api,'na')).links.length,0);
  await assert.rejects(api.query('SELECT * FROM tractopia.route_rest_stops'),/permission denied/);
  await assert.rejects(api.query('SELECT * FROM tractopia.route_link_shapes'),/permission denied/);
  await db.query('UPDATE tractopia.cities SET active=false WHERE id=$1',[b]);const changed=await worldMap(api,'eu');assert.equal(changed.links.length,0);assert.equal(changed.stops.length,0);assert.equal(changed.cities.length,2);
  const later=(await db.query(exportSql)).rows[0].catalogue;assert.deepEqual(later.worlds.find(w=>w.world==='eu').cities.map(x=>x.id),[a,c]);
 }finally{
  await db.query('BEGIN');try{
   await db.query('DELETE FROM tractopia.route_links WHERE source_batch_id=ANY($1::bigint[])',[batchIds]);
   await db.query('DELETE FROM tractopia.cities WHERE id=ANY($1::bigint[])',[cities]);
   await db.query('DELETE FROM tractopia.regions WHERE id=ANY($1::bigint[])',[regions]);
   await db.query('DELETE FROM tractopia.geo_import_batches WHERE id=ANY($1::bigint[])',[batchIds]);
   await db.query('DELETE FROM tractopia.geo_sources WHERE id=ANY($1::bigint[])',[sources]);await db.query('COMMIT');
  }catch(e){await db.query('ROLLBACK');throw e}
  db.release();await pool.end();await api.end();
 }
});
