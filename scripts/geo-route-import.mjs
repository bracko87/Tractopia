import fs from 'node:fs';
import {pathToFileURL} from 'node:url';
import pg from 'pg';
import {pilot} from '../backend/route-pilot.mjs';

const WORLD=new Set(['eu','na']), CLASSES=new Set(['motorway','main-road','local-road']);
const present=(s,max=500)=>typeof s==='string'&&s.trim().length>0&&s.length<=max;
const safeId=x=>typeof x==='number'&&Number.isSafeInteger(x)&&x>0;
const url=x=>{try{const u=new URL(x);return typeof x==='string'&&/^https?:\/\/[^\s]+$/.test(x)&&!!u.hostname&&!u.username&&!u.password}catch{return false}};
const restricted=/travelmath\.com|thruway\.ny\.gov|marineatlantic\.ca/i;
const edgeKey=(w,a,b,m)=>JSON.stringify([w,String(a),String(b),m]);
const REVIEW_CAP=500;
export const MAX_COORDINATE_DRIFT_KM=10;
function distanceKm(a,b){
 const r=x=>x*Math.PI/180,h=Math.sin(r(b.lat-a.lat)/2)**2+Math.cos(r(a.lat))*Math.cos(r(b.lat))*Math.sin(r(b.lon-a.lon)/2)**2;
 return 12742*Math.asin(Math.sqrt(Math.min(1,Math.max(0,h))));
}
function assert(ok,msg){if(!ok)throw Error(msg)}
export function validateManifest(m){
 assert(m&&m.version===1&&safeId(m.source_batch_id),'Review manifest version and existing source batch required');
 assert(m.source_batch_sha256===undefined||typeof m.source_batch_sha256==='string'&&/^[a-f0-9]{64}$/.test(m.source_batch_sha256),'Invalid optional source snapshot checksum');
 assert(present(m.reviewed_by,120)&&typeof m.reviewed_at==='string'&&/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d{1,3})?Z$/.test(m.reviewed_at)&&Number.isFinite(Date.parse(m.reviewed_at))&&Date.parse(m.reviewed_at)<=Date.now(),'Reviewer and valid UTC review timestamp required');
 assert(['open-license','public-domain','written-permission','own-data'].includes(m.reuse_basis)&&present(m.reuse_evidence,1000),'Document source reuse basis and evidence first');
 assert(Array.isArray(m.cities)&&m.cities.length>=2&&m.cities.length<=REVIEW_CAP*2&&Array.isArray(m.routes)&&m.routes.length>=1&&m.routes.length<=REVIEW_CAP,'Batch requires 1–500 reviewed routes and their city anchors');
 const cities=new Map(),routeKeys=new Set();
 for(const n of m.cities){
  assert(n&&safeId(n.geonames_id)&&!cities.has(n.geonames_id)&&WORLD.has(n.world)&&typeof n.country==='string'&&/^[A-Z]{2}$/.test(n.country)&&present(n.region,80)&&n.region.startsWith(n.country+'.')&&present(n.name,150)&&Number.isFinite(n.lat)&&Math.abs(n.lat)<=90&&Number.isFinite(n.lon)&&Math.abs(n.lon)<=180,'Invalid or duplicate city anchor');
  cities.set(n.geonames_id,n);
 }
 for(const e of m.routes){
  assert(e&&cities.has(e.from_geonames_id)&&cities.has(e.to_geonames_id)&&e.from_geonames_id!==e.to_geonames_id&&WORLD.has(e.world)&&cities.get(e.from_geonames_id).world===e.world&&cities.get(e.to_geonames_id).world===e.world,'Invalid or cross-world route endpoints');
  const k=edgeKey(e.world,e.from_geonames_id,e.to_geonames_id,e.mode);
  assert(!routeKeys.has(k),'Duplicate directed route in batch');routeKeys.add(k);
  assert(['road','ferry'].includes(e.mode)&&Number.isSafeInteger(e.distance_m)&&e.distance_m>0&&e.distance_m<=2147483647,'Invalid route mode or distance');
  assert(e.mode==='road'?CLASSES.has(e.road_class):e.road_class===null,'Road class must be explicitly reviewed; ferry class must be null');
  assert(e.duration_minutes===null?e.mode==='road':Number.isSafeInteger(e.duration_minutes)&&e.duration_minutes>0&&e.duration_minutes<=2147483647,'Ferry requires a reviewed crossing duration; invalid duration');
  assert(url(e.evidence_url)&&present(e.source_record_ref)&&e.truck_access_confirmed===true&&e.city_identity_confirmed===true,'Evidence, transport access and city identity review required');
  assert(!restricted.test(e.evidence_url)||m.reuse_basis==='written-permission','Restricted source requires documented written permission');
 }
 return m;
}
async function matchCities(client,anchors){
 const {rows}=await client.query(`SELECT c.id::text AS city_id,c.geonames_id::text,c.name,co.world_id,co.iso2,r.source_code,c.latitude::float8 AS lat,c.longitude::float8 AS lon,e.id IS NOT NULL AS eligible
 FROM tractopia.cities c JOIN tractopia.countries co ON co.id=c.country_id JOIN tractopia.regions r ON r.id=c.region_id AND r.country_id=c.country_id
 LEFT JOIN tractopia.route_eligible_cities e ON e.id=c.id WHERE c.geonames_id=ANY($1::bigint[])`,[anchors.map(n=>n.geonames_id)]);
 const byId=new Map(rows.map(r=>[Number(r.geonames_id),r]));
 return anchors.map(a=>{
  const r=byId.get(a.geonames_id),drift=r?distanceKm(a,r):null;
  const status=!r?'missing':r.world_id!==a.world||r.iso2!==a.country||r.source_code!==a.region?'geography-mismatch':!r.eligible?'not-eligible':drift>MAX_COORDINATE_DRIFT_KM?'coordinate-mismatch':'matched';
  return {geonames_id:a.geonames_id,world:a.world,name:a.name,city_id:r?.city_id??null,imported_name:r?.name??null,coordinate_drift_km:drift===null?null:Number(drift.toFixed(2)),status};
 });
}
async function guard(client){
 const {rows:[r]}=await client.query(`SELECT current_database() AS db,(inet_server_addr() IS NULL OR inet_server_addr() IN ('127.0.0.1'::inet,'::1'::inet)) AS local,
 pg_has_role(current_user,(SELECT relowner FROM pg_class WHERE oid='tractopia.route_links'::regclass),'USAGE') AS owner_role`);
 assert(r.db==='tractopia_dev'&&r.local&&r.owner_role,'Run only as the local tractopia_dev route-table owner');
}
export async function auditCandidateCities(client,anchors){
 await client.query('BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY');
 try{
  await guard(client);const cities=await matchCities(client,anchors);
  const counts=Object.fromEntries(['matched','missing','geography-mismatch','not-eligible','coordinate-mismatch'].map(s=>[s,cities.filter(c=>c.status===s).length]));
  await client.query('COMMIT');
  return {cities,counts};
 }catch(e){await client.query('ROLLBACK');throw e}
}
export async function auditPilot(client){
 const result=await auditCandidateCities(client,pilot.nodes);
 return {mode:'read-only-pilot-audit',...result,candidate_links:pilot.edges.length,promotable_links:0,reason:'Pilot evidence is not an approved import manifest. Source permission and truck access require review.'};
}
export async function importReviewedBatch(client,manifest,{apply=false}={}){
 const m=validateManifest(manifest);
 await client.query(apply?'BEGIN':'BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY');
 try{
  await guard(client);await client.query("SET LOCAL lock_timeout='3s'; SET LOCAL statement_timeout='30s'");
  // Keep owner edits from changing matches or provenance between validation and insert.
  if(apply)await client.query('LOCK TABLE tractopia.countries,tractopia.regions,tractopia.cities,tractopia.geo_sources,tractopia.geo_import_batches IN SHARE MODE; LOCK TABLE tractopia.route_links IN SHARE ROW EXCLUSIVE MODE');
  const {rows:[source]}=await client.query(`SELECT b.retrieved_at,b.filename,b.sha256,s.name,s.url,s.license
   FROM tractopia.geo_import_batches b JOIN tractopia.geo_sources s ON s.id=b.source_id WHERE b.id=$1`,[m.source_batch_id]);
  assert(source&&present(source.filename)&&present(source.name)&&url(source.url)&&present(source.license)&&Date.parse(m.reviewed_at)>=new Date(source.retrieved_at).getTime(),'Valid existing source snapshot, license and review date required');
  if(m.source_batch_sha256!==undefined)assert(m.source_batch_sha256===source.sha256,'Registered source snapshot checksum differs from manifest');
  assert(!/\b(pending|unknown|unreviewed|personal.use.only|non.commercial|all rights reserved)\b/i.test(source.license)||m.reuse_basis==='written-permission','Source license not cleared for game use');
  assert(!restricted.test(source.url+' '+source.name)||m.reuse_basis==='written-permission','Restricted source requires documented written permission');
  const host=u=>new URL(u).hostname.replace(/^www\./,'');
  assert(m.routes.every(e=>host(e.evidence_url)===host(source.url)),'Each link must cite the source batch host; use a separate reviewed batch for another provider');
  const cities=await matchCities(client,m.cities),byId=new Map(cities.map(c=>[c.geonames_id,c]));
  assert(cities.every(c=>c.status==='matched'),'All reviewed cities must match eligible imported records within 10 km: '+cities.filter(c=>c.status!=='matched').map(c=>c.name+'='+c.status).join(', '));
  const existing=(await client.query(`SELECT world_id,from_city_id::text,to_city_id::text,transport_mode,road_class,distance_m,duration_minutes,source_batch_id::text,source_record_ref,evidence_url,verified_at
   FROM tractopia.route_links WHERE from_city_id=ANY($1::bigint[]) AND to_city_id=ANY($1::bigint[])`,[cities.map(c=>c.city_id)])).rows;
  const index=new Map(existing.map(e=>[edgeKey(e.world_id,e.from_city_id,e.to_city_id,e.transport_mode),e]));
  const todo=[];
  let unchanged=0;
  for(const e of m.routes){
   const a=byId.get(e.from_geonames_id),b=byId.get(e.to_geonames_id);
   const {rows:[plausible]}=await client.query(`SELECT $3::integer >= tractopia.route_min_distance_m(a.latitude,a.longitude,b.latitude,b.longitude) AS ok FROM tractopia.cities a,tractopia.cities b WHERE a.id=$1 AND b.id=$2`,[a.city_id,b.city_id,e.distance_m]);
   assert(plausible?.ok,'Implausible route distance: '+a.name+' → '+b.name);
   const prior=index.get(edgeKey(e.world,a.city_id,b.city_id,e.mode));
   if(prior){
    const same=prior.road_class===e.road_class&&prior.distance_m===e.distance_m&&prior.duration_minutes===e.duration_minutes&&prior.source_batch_id===String(m.source_batch_id)&&prior.source_record_ref===e.source_record_ref&&prior.evidence_url===e.evidence_url&&new Date(prior.verified_at).getTime()===Date.parse(m.reviewed_at);
    assert(same,'Existing route differs; manual review required: '+a.name+' → '+b.name);unchanged++;
   }else todo.push([e.world,a.city_id,b.city_id,e.mode,e.road_class,e.distance_m,e.duration_minutes,m.source_batch_id,e.source_record_ref,e.evidence_url,m.reviewed_at]);
  }
  if(apply)for(const values of todo)await client.query('INSERT INTO tractopia.route_links(world_id,from_city_id,to_city_id,transport_mode,road_class,distance_m,duration_minutes,source_batch_id,source_record_ref,evidence_url,verified_at) VALUES($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11)',values);
  await client.query('COMMIT');
  return {mode:apply?'applied':'dry-run',matched_cities:cities.length,planned_new_links:todo.length,inserted_links:apply?todo.length:0,unchanged_links:unchanged,reviewed_by:m.reviewed_by,source_batch_id:m.source_batch_id};
 }catch(e){await client.query('ROLLBACK');throw e}
}
async function main(){
 const args=process.argv.slice(2);
 if(args.length&&!(args[0]==='--manifest'&&args[1]&&(args.length===2||args.length===3&&args[2]==='--apply')))throw Error('Usage: node scripts/geo-route-import.mjs [--manifest path [--apply]]');
 if(!process.env.PGUSER)throw Error('Set PGUSER to your local PostgreSQL owner; do not use the API account');
 const client=new pg.Client({host:'127.0.0.1',port:Number(process.env.PGPORT||5432),database:'tractopia_dev',user:process.env.PGUSER,password:process.env.PGPASSWORD,connectionTimeoutMillis:3000});
 await client.connect();try{
  const result=args.length?await importReviewedBatch(client,JSON.parse(fs.readFileSync(args[1],'utf8')),{apply:args[2]==='--apply'}):await auditPilot(client);
  console.log(JSON.stringify(result,null,2));
 }finally{await client.end()}
}
if(process.argv[1]&&pathToFileURL(process.argv[1]).href===import.meta.url)main().catch(e=>{console.error(e.message);process.exitCode=1});
