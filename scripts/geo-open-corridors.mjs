import fs from 'node:fs';
import {pathToFileURL} from 'node:url';
import {createHash} from 'node:crypto';
import pg from 'pg';
import {auditCandidateCities} from './geo-route-import.mjs';

export const file=new URL('../database/route-import/geo-0085-open-corridors.json',import.meta.url);
const bytes=fs.readFileSync(file);
export const pack=JSON.parse(bytes);
export const snapshotSha256=createHash('sha256').update(bytes).digest('hex');
export function draft(groupId){
 const group=pack.groups.find(g=>g.id===groupId);
 if(!group)throw Error('Unknown source group');
 const source=group.source;
 return {version:1,source_batch_id:null,reviewed_by:'',reviewed_at:'',reuse_basis:source.reuse_basis,
  reuse_evidence:source.terms_url+' | '+source.attribution,cities:group.cities,
  routes:group.corridors.map(c=>({world:c.world,from_geonames_id:c.from_geonames_id,to_geonames_id:c.to_geonames_id,
   mode:'road',road_class:c.road_class,distance_m:Math.round(c.published_distance*(c.published_unit==='mi'?1609.344:1000)),
   duration_minutes:null,source_record_ref:c.source_record_ref+' | '+c.scope,evidence_url:c.evidence_url,
   truck_access_confirmed:false,city_identity_confirmed:false}))};
}
export async function auditOpenCorridors(client){
 const result=await auditCandidateCities(client,pack.groups.flatMap(g=>g.cities));
 const matched=new Set(result.cities.filter(c=>c.status==='matched').map(c=>c.geonames_id));
 const groups=pack.groups.map(g=>({id:g.id,candidate_links:g.corridors.length,matched_endpoint_links:g.corridors.filter(c=>matched.has(c.from_geonames_id)&&matched.has(c.to_geonames_id)).length,approved_links:0}));
 return {mode:'read-only-corridor-audit',snapshot_sha256:snapshotSha256,...result,groups,approved_links:0,reason:'Draft corridors only. Actual source terms, truck access, endpoint scope and direction require review; matching does not approve any link.'};
}
async function main(){
 const args=process.argv.slice(2);
 if(args[0]==='--draft'&&args.length===2){console.log(JSON.stringify(draft(args[1]),null,2));return;}
 if(args.length!==1||args[0]!=='--audit')throw Error('Usage: node scripts/geo-open-corridors.mjs --audit | --draft <scotland|us-interstates>');
 if(!process.env.PGUSER)throw Error('Set PGUSER to your local PostgreSQL owner');
 const client=new pg.Client({host:'127.0.0.1',port:Number(process.env.PGPORT||5432),database:'tractopia_dev',user:process.env.PGUSER,password:process.env.PGPASSWORD,connectionTimeoutMillis:3000});
 await client.connect();try{console.log(JSON.stringify(await auditOpenCorridors(client),null,2))}finally{await client.end()}
}
if(process.argv[1]&&pathToFileURL(process.argv[1]).href===import.meta.url)main().catch(e=>{console.error(e.message);process.exitCode=1});
