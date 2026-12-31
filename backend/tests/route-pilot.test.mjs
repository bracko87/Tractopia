import test from 'node:test';
import assert from 'node:assert/strict';
import {pilot,pilotCatalogue,pilotRoute} from '../route-pilot.mjs';
import {createRouteGraph} from '../routing.mjs';
test('eight locations, six sourced directed links, three per world',()=>{
 assert.equal(pilot.nodes.length,8);assert.equal(pilot.edges.length,6);
 for(const w of ['eu','na']){const c=pilotCatalogue(w);assert.equal(c.nodes.length,4);assert.equal(c.edges.length,3);assert.equal(c.preview_only,true);assert.ok(c.edges.every(e=>c.sources[e.source]&&e.ref))}
 assert.equal(pilotCatalogue('other'),null);
});
test('published Scotland distances and milepost corridor sum',()=>{
 for(const [to,m] of [['aberdeen',66],['edinburgh',63],['perth',23]]){const r=pilotRoute('eu','dundee',to);assert.equal(r.distance_m,Math.round(m*1609.344));assert.equal(r.legs.length,1)}
 const r=pilotRoute('na','albany','rochester');assert.equal(r.distance_m,344866);assert.deepEqual(r.path.map(n=>n.id),['albany','utica','syracuse','rochester']);
});
test('no fabricated reverse or cross-world route',()=>{
 assert.equal(pilotRoute('na','rochester','albany').status,'no-route');assert.equal(pilotRoute('eu','aberdeen','edinburgh').status,'no-route');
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
