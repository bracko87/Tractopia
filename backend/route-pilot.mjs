import fs from 'node:fs';
import {createRouteGraph} from './routing.mjs';
export const pilot=JSON.parse(fs.readFileSync(new URL('./data/regional-route-pilot.json',import.meta.url),'utf8'));
// Game-average motion only. This is not a speed limit or legal driving schedule.
export const ROAD_AVERAGE_KMH=70;
const estimates={road_average_kmh:ROAD_AVERAGE_KMH,includes_waiting:false,includes_driver_rest:false,includes_border_delays:false,route_selection:'shortest documented distance'};
// Haversine used only to flag implausible evidence, never as route mileage.
function lowerBound(a,b){const r=x=>x*Math.PI/180;const h=Math.sin(r(b.lat-a.lat)/2)**2+Math.cos(r(a.lat))*Math.cos(r(b.lat))*Math.sin(r(b.lon-a.lon)/2)**2;return Math.max(0,0.95*12742000*Math.asin(Math.sqrt(Math.min(1,Math.max(0,h))))-1000)}
const ids=new Set();
for(const n of pilot.nodes){
 if(!Number.isSafeInteger(n.geonames_id)||n.geonames_id<=0||ids.has(n.geonames_id)||!Number.isFinite(n.lat)||Math.abs(n.lat)>90||!Number.isFinite(n.lon)||Math.abs(n.lon)>180)throw Error('Invalid pilot location');
 ids.add(n.geonames_id);
}
const byId=new Map(pilot.nodes.map(n=>[n.world+':'+n.id,n]));
for(const e of pilot.edges){
 const a=byId.get(e.world+':'+e.from),b=byId.get(e.world+':'+e.to);
 if(!a||!b||!pilot.sources[e.source]||!e.ref||e.distance_m<lowerBound(a,b))throw Error('Pilot evidence missing or implausible');
 if(e.mode==='ferry'&&(!Number.isSafeInteger(e.crossing_minutes)||e.crossing_minutes<=0||!pilot.sources[e.duration_source]))throw Error('Ferry crossing evidence or duration missing');
 if(e.mode==='road'&&(e.crossing_minutes!==undefined||e.duration_source!==undefined))throw Error('Road leg must use the game time estimate');
}
const graph=createRouteGraph(pilot.nodes,pilot.edges);
function sourcesFor(edges){return Object.fromEntries([...new Set(edges.flatMap(e=>[e.source,e.duration_source].filter(Boolean)))].map(k=>[k,pilot.sources[k]]))}
export function pilotCatalogue(world){if(!['eu','na'].includes(world))return null;const nodes=pilot.nodes.filter(n=>n.world===world),edges=pilot.edges.filter(e=>e.world===world);return {version:pilot.version,world,nodes,edges,sources:sourcesFor(edges),estimates,preview_only:true}}
export function pilotRoute(world,from,to){
 const r=graph.find(world,from,to),meta={preview_only:true,version:pilot.version};
 if(r.status!=='found')return {...r,...meta};
 const legs=r.legs.map(e=>({...e,estimated_minutes:e.mode==='ferry'?e.crossing_minutes:Math.ceil(e.distance_m*60/(ROAD_AVERAGE_KMH*1000))}));
 const total=(mode,field)=>legs.filter(e=>e.mode===mode).reduce((s,e)=>s+e[field],0);
 const road_minutes=total('road','estimated_minutes'),ferry_minutes=total('ferry','estimated_minutes');
 return {...r,legs,...meta,estimates,estimated_minutes:road_minutes+ferry_minutes,road_minutes,ferry_minutes,road_distance_m:total('road','distance_m'),ferry_distance_m:total('ferry','distance_m'),international_legs:r.path.slice(1).filter((n,i)=>n.country!==r.path[i].country).length,sources:sourcesFor(legs)};
}
