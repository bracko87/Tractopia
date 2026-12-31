import fs from 'node:fs';
import path from 'node:path';
import {createHash} from 'node:crypto';
import {pathToFileURL} from 'node:url';
import pg from 'pg';
import {auditCandidateCities,validateManifest} from './geo-route-import.mjs';

const MAX_BYTES=10*1024*1024, MAX_LABELS=1000, MAX_ROUTES=500;
function check(ok,msg){if(!ok)throw Error(msg)}
// Strict comma-separated, quoted CSV, BOM and CRLF supported. No dependency or network access.
export function parseMatrix(bytes){
 const buffer=Buffer.isBuffer(bytes)?bytes:Buffer.from(bytes);
 check(buffer.length>0&&buffer.length<=MAX_BYTES,'CSV must be 1 byte–10 MiB');
 const input=new TextDecoder('utf-8',{fatal:true}).decode(buffer).replace(/^\uFEFF/,'');
 let rows=[],row=[],field='',quoted=false,closed=false;
 const pushField=()=>{row.push(field);field='';closed=false;check(row.length<=MAX_LABELS+1,'Too many matrix columns')};
 const pushRow=()=>{pushField();if(row.some(s=>s.trim()!=='')){rows.push(row);check(rows.length<=MAX_LABELS+1,'Too many matrix rows')}row=[]};
 for(let i=0;i<input.length;i++){
  const c=input[i];
  if(quoted){
   if(c==='"'&&input[i+1]==='"'){field+='"';i++}
   else if(c==='"'){quoted=false;closed=true}
   else field+=c;
  }else if(c===','){pushField()}
  else if(c==='\n'||c==='\r'){if(c==='\r'&&input[i+1]==='\n')i++;pushRow()}
  else if(c==='"'){check(!field&&!closed,'Malformed CSV quote');quoted=true}
  else {check(!closed,'Unexpected character after quoted value');field+=c}
 }
 check(!quoted,'Unterminated CSV quoted value');if(row.length||field||closed)pushRow();
 check(rows.length>=2&&rows[0].length>=2,'Labelled matrix required');
 const columns=rows[0].slice(1).map(s=>s.trim()),origins=new Map();
 check(columns.every(Boolean)&&new Set(columns).size===columns.length,'Missing or duplicate destination labels');
 for(const r of rows.slice(1)){
  check(r.length===columns.length+1,'Non-rectangular CSV matrix');
  const label=r[0].trim();
  check(label&&!origins.has(label),'Missing or duplicate origin label');
  origins.set(label,r.slice(1).map(s=>s.trim()));
 }
 return {columns,origins,sha256:createHash('sha256').update(buffer).digest('hex')};
}
export function inspectMatrix(matrix){
 return {sha256:matrix.sha256,origin_count:matrix.origins.size,destination_count:matrix.columns.length,
  matrix_cells:matrix.origins.size*matrix.columns.length,origin_labels:[...matrix.origins.keys()],destination_labels:matrix.columns};
}
export function buildMatrixDraft(matrix,selection){
 check(selection?.version===1&&['km','mi'].includes(selection.unit),'Selection version and km/mi unit required');
 const source=selection.source;
 check(source&&['open-license','public-domain','written-permission','own-data'].includes(source.reuse_basis)
  &&typeof source.terms_url==='string'&&typeof source.attribution==='string'&&source.attribution.trim()
  &&typeof source.evidence_url==='string','Explicit source terms, attribution and evidence URL required');
 for(const u of [source.terms_url,source.evidence_url]){
  const parsed=new URL(u);check(['https:','http:'].includes(parsed.protocol)&&!parsed.username&&!parsed.password,'Invalid source URL');
 }
 if(source.expected_sha256!=null)check(source.expected_sha256===matrix.sha256,'Source checksum differs from selection');
 check(Array.isArray(selection.cities)&&selection.cities.length>=2&&selection.cities.length<=MAX_LABELS,'Select 2–1000 city anchors');
 check(Array.isArray(selection.links)&&selection.links.length>=1&&selection.links.length<=MAX_ROUTES,'Select 1–500 explicit directed links');
 const anchors=new Map(),ids=new Set();
 for(const a of selection.cities){
  check(typeof a.label==='string'&&a.label.trim()===a.label&&a.label.length>0&&!anchors.has(a.label)&&!ids.has(a.geonames_id),'Duplicate or invalid city label/identity');
  const {label,...city}=a;anchors.set(label,city);ids.add(a.geonames_id);
 }
 const colIndex=new Map(matrix.columns.map((c,i)=>[c,i])),seen=new Set(),used=new Set();
 const routes=selection.links.map(e=>{
  const a=anchors.get(e.from),b=anchors.get(e.to);
  check(a&&b&&a!==b&&a.world===b.world,'Unknown, self or cross-world selected endpoints');
  const key=JSON.stringify([e.from,e.to]);check(!seen.has(key),'Duplicate selected direction');seen.add(key);
  const row=matrix.origins.get(e.from),column=colIndex.get(e.to);
  check(row&&column!==undefined,'Exact matrix labels missing: '+e.from+' → '+e.to);
  const cell=row[column];
  check(/^\d+(?:\.\d+)?$/.test(cell)&&Number(cell)>0,'Missing/invalid selected distance: '+e.from+' → '+e.to);
  check(e.source_record_ref===undefined||typeof e.source_record_ref==='string'&&e.source_record_ref.trim().length>0,'Invalid source record reference');
  const distance=Math.round(Number(cell)*(selection.unit==='mi'?1609.344:1000));
  check(Number.isSafeInteger(distance)&&distance>0&&distance<=2147483647,'Selected distance out of range');
  used.add(e.from);used.add(e.to);
  return {world:a.world,from_geonames_id:a.geonames_id,to_geonames_id:b.geonames_id,mode:'road',road_class:e.road_class,
   distance_m:distance,duration_minutes:null,source_record_ref:'Matrix row '+JSON.stringify(e.from)+' / column '+JSON.stringify(e.to)+' ('+cell+' '+selection.unit+')'+(e.source_record_ref?' | '+e.source_record_ref:''),
   evidence_url:source.evidence_url,truck_access_confirmed:false,city_identity_confirmed:false};
 });
 const manifest={version:1,source_batch_id:null,source_batch_sha256:matrix.sha256,reviewed_by:'',reviewed_at:'',
  reuse_basis:source.reuse_basis,reuse_evidence:source.terms_url+' | '+source.attribution,cities:[...used].map(l=>anchors.get(l)),routes};
 // Validate the structural shape with placeholders only; never output or persist them.
 validateManifest({...manifest,source_batch_id:1,reviewed_by:'STRUCTURE CHECK ONLY',reviewed_at:new Date().toISOString(),
  routes:routes.map(r=>({...r,truck_access_confirmed:true,city_identity_confirmed:true}))});
 return manifest;
}
export async function auditMatrixDraft(client,manifest,matrix){
 const result=await auditCandidateCities(client,manifest.cities);
 const matched=new Set(result.cities.filter(c=>c.status==='matched').map(c=>c.geonames_id));
 return {mode:'read-only-matrix-audit',sha256:matrix.sha256,matrix_cells:matrix.origins.size*matrix.columns.length,
  ...result,selected_links:manifest.routes.length,matched_endpoint_links:manifest.routes.filter(r=>matched.has(r.from_geonames_id)&&matched.has(r.to_geonames_id)).length,
  approved_links:0,reason:'Matrix distance only; source terms, truck access, route class and actual endpoint scope still require review.'};
}
async function main(){
 const [mode,file,config,...rest]=process.argv.slice(2);
 check(file&&!rest.length&&((mode==='--inspect'&&!config)||(['--draft','--audit'].includes(mode)&&config)),
  'Usage: node scripts/geo-distance-batch.mjs --inspect matrix.csv | --draft matrix.csv selection.json | --audit matrix.csv selection.json');
 const stat=fs.statSync(file);check(stat.isFile()&&stat.size<=MAX_BYTES,'Matrix must be a local file up to 10 MiB');
 const matrix=parseMatrix(fs.readFileSync(file));
 if(mode==='--inspect'){console.log(JSON.stringify({filename:path.basename(file),...inspectMatrix(matrix)},null,2));return;}
 const manifest=buildMatrixDraft(matrix,JSON.parse(fs.readFileSync(config,'utf8')));
 if(mode==='--draft'){console.log(JSON.stringify(manifest,null,2));return;}
 check(process.env.PGUSER,'Set PGUSER to your local PostgreSQL owner');
 const client=new pg.Client({host:'127.0.0.1',port:Number(process.env.PGPORT||5432),database:'tractopia_dev',user:process.env.PGUSER,password:process.env.PGPASSWORD,connectionTimeoutMillis:3000});
 await client.connect();try{console.log(JSON.stringify(await auditMatrixDraft(client,manifest,matrix),null,2))}finally{await client.end()}
}
if(process.argv[1]&&pathToFileURL(process.argv[1]).href===import.meta.url) main().catch(e=>{console.error(e.message);process.exitCode=1});
