// A small, read-only directed graph. No database or external routing calls.
const worlds=new Set(['eu','na']);
const key=(world,id)=>world+':'+id;
class MinHeap {
 constructor(){this.a=[]}
 push(x){let i=this.a.length;this.a.push(x);while(i>0){const p=(i-1)>>1;if(this.a[p].distance<=x.distance)break;this.a[i]=this.a[p];i=p}this.a[i]=x}
 pop(){const a=this.a,first=a[0],last=a.pop();if(a.length){let i=0;while(i*2+1<a.length){let c=i*2+1;if(c+1<a.length&&a[c+1].distance<a[c].distance)c++;if(a[c].distance>=last.distance)break;a[i]=a[c];i=c}a[i]=last}return first}
 get size(){return this.a.length}
}
export function createRouteGraph(nodes,edges){
 const byId=new Map(),adj=new Map(),seen=new Set();
 for(const n of nodes){if(!worlds.has(n.world)||typeof n.id!=='string'||!n.id||byId.has(key(n.world,n.id)))throw Error('Invalid or duplicate route node');const k=key(n.world,n.id);byId.set(k,Object.freeze({...n}));adj.set(k,[])}
 for(const e of edges){const a=key(e.world,e.from),b=key(e.world,e.to),k=JSON.stringify([e.world,e.from,e.to,e.mode]);
  if(!adj.has(a)||!adj.has(b)||a===b||!['road','ferry'].includes(e.mode)||!Number.isSafeInteger(e.distance_m)||e.distance_m<=0||seen.has(k))throw Error('Invalid or duplicate route edge');
  seen.add(k);adj.get(a).push(Object.freeze({...e}));
 }
 for(const list of adj.values())list.sort((a,b)=>a.to.localeCompare(b.to)||a.mode.localeCompare(b.mode));
 return {find(world,from,to){
  if(!worlds.has(world)||typeof from!=='string'||typeof to!=='string'||from===to||!byId.has(key(world,from))||!byId.has(key(world,to)))return {status:'invalid',reason:'Choose two different cities in this pilot world.'};
  const start=key(world,from),goal=key(world,to),dist=new Map([[start,0]]),previous=new Map(),heap=new MinHeap();heap.push({id:start,distance:0});
  while(heap.size){const {id,distance}=heap.pop();if(dist.get(id)!==distance)continue;if(id===goal)break;
   for(const e of adj.get(id)){const next=key(world,e.to),candidate=distance+e.distance_m;if(!Number.isSafeInteger(candidate))throw Error('Route distance overflow');
    if(candidate<(dist.get(next)??Infinity)){dist.set(next,candidate);previous.set(next,e);heap.push({id:next,distance:candidate})}
   }
  }
  if(!dist.has(goal))return {status:'no-route',reason:'No documented directed route in this pilot. Other real roads may exist.'};
  const legs=[];let current=goal;
  while(current!==start){const edge=previous.get(current);if(!edge)throw Error('Broken route predecessor');legs.push(edge);current=key(world,edge.from)}
  legs.reverse();return {status:'found',distance_m:dist.get(goal),path:[byId.get(start),...legs.map(e=>byId.get(key(world,e.to)))],legs};
 }};
}
