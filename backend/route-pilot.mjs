import fs from 'node:fs';
import {createRouteGraph} from './routing.mjs';
export const pilot=JSON.parse(fs.readFileSync(new URL('./data/regional-route-pilot.json',import.meta.url),'utf8'));
// Haversine used only to flag implausible evidence, never as route mileage.
function lowerBound(a,b){const r=x=>x*Math.PI/180;const h=Math.sin(r(b.lat-a.lat)/2)**2+Math.cos(r(a.lat))*Math.cos(r(b.lat))*Math.sin(r(b.lon-a.lon)/2)**2;return Math.max(0,0.95*12742000*Math.asin(Math.sqrt(Math.min(1,Math.max(0,h))))-1000)}
for(const n of pilot.nodes)if(!Number.isSafeInteger(n.geonames_id)||n.geonames_id<=0||!Number.isFinite(n.lat)||Math.abs(n.lat)>90||!Number.isFinite(n.lon)||Math.abs(n.lon)>180)throw Error('Invalid pilot location');
for(const e of pilot.edges){
 const a=pilot.nodes.find(n=>n.id===e.from&&n.world===e.world),b=pilot.nodes.find(n=>n.id===e.to&&n.world===e.world);
 if(!a||!b||!pilot.sources[e.source]||!e.ref||e.distance_m<lowerBound(a,b))throw Error('Pilot evidence missing or implausible');
}
const graph=createRouteGraph(pilot.nodes,pilot.edges);
export function pilotCatalogue(world){if(!['eu','na'].includes(world))return null;const nodes=pilot.nodes.filter(n=>n.world===world),edges=pilot.edges.filter(e=>e.world===world);return {version:pilot.version,world,nodes,edges,sources:Object.fromEntries([...new Set(edges.map(e=>e.source))].map(k=>[k,pilot.sources[k]])),preview_only:true}}
export function pilotRoute(world,from,to){return {...graph.find(world,from,to),preview_only:true,version:pilot.version}}
