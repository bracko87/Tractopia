const LIMIT=50000;
export function auditConnectivity(cities,links,stops){
 const ids=new Set(cities.map(c=>c.id)),adj=new Map(cities.map(c=>[c.id,new Set()])),out=new Map(cities.map(c=>[c.id,new Set()])),incoming=new Map(cities.map(c=>[c.id,new Set()])),road=new Set();
 const key=e=>JSON.stringify([e.from,e.to]);
 const overnight=new Set(stops.filter(s=>s.overnight_allowed).map(key));
 let roadLinks=0,withOvernight=0,shaped=0;
 for(const e of links){if(!ids.has(e.from)||!ids.has(e.to))throw Error('Map link references unknown city');
  adj.get(e.from).add(e.to);adj.get(e.to).add(e.from);out.get(e.from).add(e.to);incoming.get(e.to).add(e.from);
  if(e.mode==='road'){road.add(e.from);road.add(e.to);roadLinks++;if(overnight.has(key(e)))withOvernight++}
  if(e.points)shaped++;
 }
 function visit(start,graph,seen=new Set()){if(!start||seen.has(start))return seen;const stack=[start];seen.add(start);while(stack.length){for(const id of graph.get(stack.pop()))if(!seen.has(id)){seen.add(id);stack.push(id)}}return seen}
 const seen=new Set();let components=0,largest=0,hub=null;
 for(const id of ids)if(!seen.has(id)){const before=seen.size;visit(id,adj,seen);components++;if(seen.size-before>largest){largest=seen.size-before;hub=id}}
 const forward=visit(hub,out),reverse=visit(hub,incoming);
 return {cities:cities.length,links:links.length,isolated:cities.filter(c=>!adj.get(c.id).size).length,no_road:cities.filter(c=>!road.has(c.id)).length,
  no_outgoing:cities.filter(c=>!out.get(c.id).size).length,no_incoming:cities.filter(c=>!incoming.get(c.id).size).length,
  components,largest_component:largest,roundtrip_from_largest_component_anchor:[...forward].filter(id=>reverse.has(id)).length,
  shaped_links:shaped,road_links:roadLinks,overnight_covered_road_links:withOvernight,stops:stops.length,overnight_stops:stops.filter(s=>s.overnight_allowed).length};
}
export async function worldMap(pool,world){
 if(!['eu','na'].includes(world))return null;
 const client=await pool.connect();
 try{
  await client.query('BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY');
  const {rows:[budget]}=await client.query('SELECT tractopia.world_map_geometry_count($1) AS points',[world]);
  if(Number(budget.points)>500000)throw Error('Local map geometry budget exceeded; regional loading required');
  const results=[];
  for(const name of ['countries','cities','links','stops','sources']){const {rows}=await client.query('SELECT * FROM tractopia.world_map_'+name+'($1)',[world]);if(rows.length>LIMIT)throw Error('Local map limit exceeded; partition network before expanding');results.push(rows)}
  const [countries,cities,links,stops,sources]=results;
  const audit=auditConnectivity(cities,links,stops);
  await client.query('COMMIT');
  return {world,countries,cities,links,stops,sources,audit};
 }catch(e){await client.query('ROLLBACK');throw e}finally{client.release()}
}
