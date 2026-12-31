import test from 'node:test';
import assert from 'node:assert/strict';
import {pilot,pilotCatalogue,pilotRoute,ROAD_AVERAGE_KMH} from '../route-pilot.mjs';
import {createRouteGraph} from '../routing.mjs';
test('26 locations, 52 sourced directed links in both worlds',()=>{
 assert.equal(pilot.nodes.length,26);assert.equal(pilot.edges.length,52);assert.equal(new Set(pilot.nodes.map(n=>n.geonames_id)).size,26);
 for(const w of ['eu','na']){const c=pilotCatalogue(w);assert.equal(c.nodes.length,w==='eu'?15:11);assert.equal(c.edges.length,w==='eu'?30:22);assert.equal(c.preview_only,true);assert.ok(c.edges.every(e=>c.sources[e.source]&&e.ref))}
 assert.equal(pilotCatalogue('other'),null);
});
test('published Scotland distances and milepost corridor sum',()=>{
 for(const [to,m] of [['aberdeen',66],['edinburgh',63],['perth',23]]){const r=pilotRoute('eu','dundee',to);assert.equal(r.distance_m,Math.round(m*1609.344));assert.equal(r.legs.length,1)}
 const r=pilotRoute('na','albany','rochester');assert.equal(r.distance_m,344866);assert.deepEqual(r.path.map(n=>n.id),['albany','utica','syracuse','rochester']);
});
test('only documented reverses; no unsupported or cross-world route',()=>{
 assert.equal(pilotRoute('na','rochester','albany').distance_m,344866);assert.equal(pilotRoute('eu','aberdeen','dundee').distance_m,101000);assert.equal(pilotRoute('eu','dundee','aberdeen').distance_m,106217);
 for(const args of [['na','dundee','albany'],['eu','dundee','dundee'],['eu','missing','perth'],['asia','dundee','perth']])assert.equal(pilotRoute(...args).status,'invalid');
});
const nodes=['a','b','c','d'].map(id=>({world:'eu',id}));
const edge=(from,to,distance_m,mode='road')=>({world:'eu',from,to,distance_m,mode});
test('shortest valid multi-leg route, alternative modes, cycles and isolation',()=>{
 const g=createRouteGraph(nodes,[edge('a','c',100),edge('a','b',30),edge('b','c',40),edge('b','a',5),edge('a','b',10,'ferry')]);
 const r=g.find('eu','a','c');assert.equal(r.distance_m,50);assert.equal(r.legs[0].mode,'ferry');assert.equal(g.find('eu','a','d').status,'no-route');
});
test('reject invalid graph data',()=>{
 for(const e of [edge('a','a',1),edge('a','z',1),edge('a','b',0),edge('a','b',-1),edge('a','b',1.1),edge('a','b',1,'air'),{...edge('a','b',1),world:'na'}])assert.throws(()=>createRouteGraph(nodes,[e]));
 assert.throws(()=>createRouteGraph(nodes,[edge('a','b',1),edge('a','b',2)]));assert.throws(()=>createRouteGraph([...nodes,nodes[0]],[]));
});
test('sparse graph 10,000 nodes, calculated only on demand',()=>{
 const n=Array.from({length:10000},(_,i)=>({world:'eu',id:String(i)})),e=n.slice(1).map((_,i)=>edge(String(i),String(i+1),1000));
 assert.equal(createRouteGraph(n,e).find('eu','0','9999').distance_m,9999000);
});

test('two ferry corridors, both documented directions, crossing evidence included',()=>{
 for(const [w,a,b,m,t] of [['eu','dover','calais',50004,90],['na','north-sydney','port-aux-basques',178000,420]]){
  for(const [f,d] of [[a,b],[b,a]]){const r=pilotRoute(w,f,d);assert.equal(r.distance_m,m);assert.equal(r.road_minutes,0);assert.equal(r.ferry_minutes,t);assert.equal(r.estimated_minutes,t);assert.equal(r.ferry_distance_m,m);assert.equal(r.legs[0].mode,'ferry');assert.ok(r.sources[r.legs[0].duration_source]);}
 }
});
test('mixed-mode journey uses shortest distance, 70 km/h road estimate, sourced sailing time',()=>{
 const r=pilotRoute('eu','london','paris');assert.deepEqual(r.path.map(n=>n.id),['london','dover','calais','paris']);assert.equal(r.distance_m,462004);assert.equal(r.road_distance_m,412000);assert.equal(r.road_minutes,354);assert.equal(r.ferry_minutes,90);assert.equal(r.estimated_minutes,444);assert.equal(r.international_legs,1);
 assert.equal(ROAD_AVERAGE_KMH,70);assert.equal(r.estimates.includes_waiting,false);assert.equal(r.estimates.includes_driver_rest,false);assert.equal(r.estimates.includes_border_delays,false);
 const na=pilotRoute('na','albany','port-aux-basques');assert.equal(na.distance_m,2190000);assert.equal(na.ferry_minutes,420);assert.equal(na.international_legs,1);
});
test('international road paths and both company HQ locations',()=>{
 const r=pilotRoute('na','chicago','montreal');assert.equal(r.status,'found');assert.equal(r.distance_m,1565000);assert.equal(r.international_legs,1);assert.equal(r.ferry_minutes,0);
 const eu=pilotRoute('eu','hamburg','bratislava');assert.equal(eu.status,'found');assert.equal(eu.distance_m,969000);assert.equal(eu.international_legs,2);
});
test('all 320 directed pilot pairs connect with consistent positive time and distance',()=>{
 for(const w of ['eu','na']){const c=pilotCatalogue(w);for(const a of c.nodes)for(const b of c.nodes){if(a.id===b.id)continue;const r=pilotRoute(w,a.id,b.id);assert.equal(r.status,'found');assert.equal(r.path[0].id,a.id);assert.equal(r.path.at(-1).id,b.id);assert.equal(r.distance_m,r.road_distance_m+r.ferry_distance_m);assert.equal(r.estimated_minutes,r.road_minutes+r.ferry_minutes);assert.ok(r.estimated_minutes>0);assert.equal(r.estimated_minutes,r.legs.reduce((s,e)=>s+e.estimated_minutes,0));assert.ok(r.legs.every(e=>r.sources[e.source]&&e.world===w));}}
});
