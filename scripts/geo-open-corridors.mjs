import fs from 'node:fs';
import {pathToFileURL} from 'node:url';
import {createHash} from 'node:crypto';
import pg from 'pg';
import {auditCandidateCities} from './geo-route-import.mjs';

export const file=new URL('../database/route-import/geo-0085-open-corridors.json',import.meta.url);
const bytes=fs.readFileSync(file);
export const pack=JSON.parse(bytes);
export const snapshotSha256=createHash('sha256').update(bytes).digest('hex');
export const expansionFile=new URL('../database/route-import/geo-0086-regional-corridors.json',import.meta.url);
const expansionBytes=fs.readFileSync(expansionFile);
export const expansion=JSON.parse(expansionBytes);
export const expansionSha256=createHash('sha256').update(expansionBytes).digest('hex');
const allGroups=[...pack.groups,...expansion.groups];
export function sourceSnapshot(groupId){
 if(pack.groups.some(g=>g.id===groupId))return {filename:'geo-0085-open-corridors.json',sha256:snapshotSha256};
 if(expansion.groups.some(g=>g.id===groupId))return {filename:'geo-0086-regional-corridors.json',sha256:expansionSha256};
 throw Error('Unknown source group');
}
export function draft(groupId){
 if(expansion.held.some(r=>r.id===groupId)||expansion.discovered_sources.some(r=>r.id===groupId))throw Error('Held evidence is not an import candidate');
 const group=allGroups.find(g=>g.id===groupId);
 if(!group)throw Error('Unknown source group');
 const source=group.source;
 return {version:1,source_batch_id:null,reviewed_by:'',reviewed_at:'',reuse_basis:source.reuse_basis,
  reuse_evidence:source.terms_url+' | '+source.attribution,cities:group.cities,
  routes:group.corridors.map(c=>({world:c.world,from_geonames_id:c.from_geonames_id,to_geonames_id:c.to_geonames_id,
   mode:'road',road_class:c.road_class,distance_m:Math.round(c.published_distance*(c.published_unit==='mi'?1609.344:1000)),
   duration_minutes:null,source_record_ref:c.source_record_ref+' | '+c.scope,evidence_url:c.evidence_url,
   truck_access_confirmed:false,city_identity_confirmed:false}))};
}
async function auditGroups(client,sourceGroups){
 const anchors=new Map();
 for(const a of sourceGroups.flatMap(g=>g.cities)){
  const previous=anchors.get(a.geonames_id);
  if(previous&&JSON.stringify(previous)!==JSON.stringify(a))throw Error('Conflicting candidate city anchor: '+a.geonames_id);
  anchors.set(a.geonames_id,a);
 }
 const result=await auditCandidateCities(client,[...anchors.values()]);
 const matched=new Set(result.cities.filter(c=>c.status==='matched').map(c=>c.geonames_id));
 const groups=sourceGroups.map(g=>({id:g.id,candidate_links:g.corridors.length,matched_endpoint_links:g.corridors.filter(c=>matched.has(c.from_geonames_id)&&matched.has(c.to_geonames_id)).length,approved_links:0}));
 return {mode:'read-only-corridor-audit',...result,groups,approved_links:0,reason:'Draft corridors only. Actual source terms, truck access, endpoint scope and direction require review; matching does not approve any link.'};
}
export async function auditOpenCorridors(client){
 return {...await auditGroups(client,pack.groups),snapshot_sha256:snapshotSha256};
}
export async function auditRegionalCorridors(client){
 const result=await auditGroups(client,allGroups);
 return {...result,snapshots:[sourceSnapshot(pack.groups[0].id),sourceSnapshot(expansion.groups[0].id)],
  held:expansion.held.map(({id,world,mode,from_name,to_name,reason})=>({id,world,mode,from_name,to_name,reason})),
  discovered_sources:expansion.discovered_sources};
}
async function main(){
 const args=process.argv.slice(2);
 if(args[0]==='--draft'&&args.length===2){console.log(JSON.stringify(draft(args[1]),null,2));return;}
 if(args.length!==1||!['--audit','--audit-all'].includes(args[0]))throw Error('Usage: node scripts/geo-open-corridors.mjs --audit | --audit-all | --draft <source-group>');
 if(!process.env.PGUSER)throw Error('Set PGUSER to your local PostgreSQL owner');
 const client=new pg.Client({host:'127.0.0.1',port:Number(process.env.PGPORT||5432),database:'tractopia_dev',user:process.env.PGUSER,password:process.env.PGPASSWORD,connectionTimeoutMillis:3000});
 await client.connect();try{console.log(JSON.stringify(await (args[0]==='--audit-all'?auditRegionalCorridors(client):auditOpenCorridors(client)),null,2))}finally{await client.end()}
}
if(process.argv[1]&&pathToFileURL(process.argv[1]).href===import.meta.url)main().catch(e=>{console.error(e.message);process.exitCode=1});
