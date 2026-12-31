import {createRouteGraph} from './routing.mjs';
import {ROAD_AVERAGE_KMH} from './route-pilot.mjs';
const estimates={road_average_kmh:ROAD_AVERAGE_KMH,includes_waiting:false,includes_driver_rest:false,includes_border_delays:false,route_selection:'shortest documented distance'};
const validWorld=w=>['eu','na'].includes(w);
const validCity=id=>typeof id==='string'&&/^[1-9][0-9]{0,18}$/.test(id);
const LIMIT=50000;
async function loadNetwork(pool,world){
 // A single statement reads a consistent snapshot; no polling or all-pairs materialization.
 const {rows}=await pool.query('SELECT * FROM tractopia.reviewed_route_catalogue($1)',[world]);
 if(rows.length>LIMIT)throw Error('Local network preview limit exceeded');
 const nodes=new Map(),edges=[];
 for(const r of rows){
  const from=String(r.from_city_id),to=String(r.to_city_id);
  nodes.set(from,{id:from,world,name:r.from_name,country:r.from_country});
  nodes.set(to,{id:to,world,name:r.to_name,country:r.to_country});
  edges.push({world,from,to,mode:r.transport_mode,distance_m:r.distance_m,road_class:r.road_class,duration_minutes:r.duration_minutes,evidence_url:r.evidence_url,source_record_ref:r.source_record_ref,source_name:r.source_name,source_license:r.source_license});
 }
 return {nodes:[...nodes.values()].sort((a,b)=>a.name.localeCompare(b.name)||a.id.localeCompare(b.id)),edges};
}
const meta={preview_only:false,network:'reviewed-database',estimates};
export async function reviewedCatalogue(pool,world){
 if(!validWorld(world))return null;
 const {nodes,edges}=await loadNetwork(pool,world);
 return {...meta,world,nodes,link_count:edges.length,sources:{}};
}
export async function reviewedRoute(pool,world,from,to){
 if(!validWorld(world)||!validCity(from)||!validCity(to)||from===to)return {...meta,status:'invalid',reason:'Choose two different approved cities in this world.'};
 const {nodes,edges}=await loadNetwork(pool,world);
 const r=createRouteGraph(nodes,edges).find(world,from,to);
 if(r.status!=='found')return {...meta,status:r.status,reason:r.status==='invalid'?'One or both cities are not in the approved network. Refresh locations.':'No approved directed route connects these cities.'};
 const legs=r.legs.map(e=>({...e,estimated_minutes:e.mode==='ferry'?e.duration_minutes:Math.ceil(e.distance_m*60/(ROAD_AVERAGE_KMH*1000))}));
 const total=(mode,field)=>legs.filter(e=>e.mode===mode).reduce((s,e)=>s+e[field],0);
 const road_minutes=total('road','estimated_minutes'),ferry_minutes=total('ferry','estimated_minutes');
 const sources=Object.fromEntries(legs.map(e=>[e.evidence_url+'|'+e.source_name,{title:e.source_name,url:e.evidence_url,limitations:'Source terms: '+e.source_license+' · Owner-reviewed game corridor, not live navigation.'}]));
 return {...r,legs,...meta,estimated_minutes:road_minutes+ferry_minutes,road_minutes,ferry_minutes,road_distance_m:total('road','distance_m'),ferry_distance_m:total('ferry','distance_m'),international_legs:r.path.slice(1).filter((n,i)=>n.country!==r.path[i].country).length,sources};
}
