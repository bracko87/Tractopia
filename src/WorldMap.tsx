import {useEffect,useRef,useState} from 'react';
import type {World} from './Onboarding';
import boundaries from './data/world-boundaries.json';
import './world-map.css';
type Point=[number,number];
type City={id:string;name:string;country:string;lat:number;lon:number};
type Link={from:string;to:string;mode:'road'|'ferry';road_class:string|null;distance_m:number;points:Point[]|null};
type Stop={id:string;name:string;kind:string;lat:number;lon:number;from:string;to:string;offset_m:number;overnight_allowed:boolean};
type Audit={cities:number;links:number;isolated:number;no_road:number;no_outgoing:number;no_incoming:number;components:number;largest_component:number;roundtrip_from_largest_component_anchor:number;shaped_links:number;road_links:number;overnight_covered_road_links:number;stops:number;overnight_stops:number};
type Data={world:string;countries:{iso:string;name:string;coverage:string}[];cities:City[];links:Link[];stops:Stop[];sources:{name:string;url:string;license:string}[];audit:Audit};
type Route={status:string;reason?:string;distance_m?:number;estimated_minutes?:number;path?:{id:string;name:string}[];legs?:Link[]};
const API='http://127.0.0.1:8095';
const initial={zoom:1,x:0,y:0};
const edgeKey=(e:Link)=>JSON.stringify([e.from,e.to,e.mode]);
const dist=(m:number)=>new Intl.NumberFormat(undefined,{maximumFractionDigits:1}).format(m/1000)+' km';
export default function WorldMap({world}:{world:World}){
 const worldId=world==='Europe'?'eu':'na';
 const [data,setData]=useState<Data|null>(null),[error,setError]=useState(''),[revision,setRevision]=useState(0);
 const [view,setView]=useState(initial),[search,setSearch]=useState(''),[selected,setSelected]=useState<City|null>(null),[stop,setStop]=useState<Stop|null>(null);
 const [from,setFrom]=useState<City|null>(null),[to,setTo]=useState<City|null>(null),[route,setRoute]=useState<Route|null>(null),[routeError,setRouteError]=useState(''),[busy,setBusy]=useState(false);
 const [showStops,setShowStops]=useState(true),[showUnshaped,setShowUnshaped]=useState(true);
 const canvas=useRef<HTMLCanvasElement>(null),viewport=useRef<HTMLDivElement>(null),drag=useRef<{x:number;y:number;vx:number;vy:number;moved:boolean}|null>(null);
 const [size,setSize]=useState({w:1000,h:620});
 const [hover,setHover]=useState('');
 const routeRequest=useRef<AbortController|null>(null);
 useEffect(()=>()=>{routeRequest.current?.abort()},[]);
 useEffect(()=>{const c=new AbortController();setData(null);setError('');fetch(API+'/map?world='+worldId,{signal:c.signal}).then(r=>{if(!r.ok)throw Error('Map unavailable. Install local migration 0059 and restart the API.');return r.json()}).then(setData).catch(e=>{if(!c.signal.aborted)setError(e.message)});return()=>c.abort()},[worldId,revision]);
 useEffect(()=>{const el=viewport.current;if(!el)return;const observer=new ResizeObserver(([e])=>setSize({w:Math.max(300,e.contentRect.width),h:Math.max(350,e.contentRect.height)}));observer.observe(el);return()=>observer.disconnect()},[]);
 // Equirectangular overview with longitude scaled by mid-latitude. It is not a navigation map.
 const b=worldId==='eu'?{west:-32,east:70,south:31,north:82,scale:.66}:{west:-191,east:-50,south:14,north:84,scale:.77};
 const unit=Math.min(size.w/((b.east-b.west)*b.scale),size.h/(b.north-b.south));
 const width=(b.east-b.west)*b.scale*unit,height=(b.north-b.south)*unit;
 const ox=(size.w-width)/2,oy=(size.h-height)/2;
 const normalize=(lon:number)=>worldId==='na'&&lon>0?lon-360:lon;
 function project(lon:number,lat:number):Point{return [ox+view.x+(normalize(lon)-b.west)*unit*b.scale*view.zoom,oy+view.y+(b.north-lat)*unit*view.zoom]}
 function moveView(zoom:number,x=size.w/2,y=size.h/2){
  setView(v=>{const z=Math.max(1,Math.min(30,zoom)),r=z/v.zoom;return constrain({zoom:z,x:x-ox-(x-ox-v.x)*r,y:y-oy-(y-oy-v.y)*r})});
 }
 function constrain(v:typeof initial){return {zoom:v.zoom,x:Math.min(0,Math.max(width*(1-v.zoom),v.x)),y:Math.min(0,Math.max(height*(1-v.zoom),v.y))}}
 function focus(city:City){
  setSelected(city);setStop(null);const z=Math.max(5,view.zoom);
  setView(constrain({zoom:z,x:size.w/2-ox-(normalize(city.lon)-b.west)*unit*b.scale*z,y:size.h/2-oy-(b.north-city.lat)*unit*z}));
 }
 function choose(which:'from'|'to',city:City){routeRequest.current?.abort();setBusy(false);if(which==='from')setFrom(city);else setTo(city);setRoute(null);setRouteError('')}
 function resetRoute(){routeRequest.current?.abort();setBusy(false);setFrom(null);setTo(null);setRoute(null);setRouteError('')}
 useEffect(()=>{
  const el=canvas.current;if(!el)return;const dpr=Math.min(window.devicePixelRatio||1,2);el.width=Math.round(size.w*dpr);el.height=Math.round(size.h*dpr);
  const c=el.getContext('2d');if(!c)return;c.scale(dpr,dpr);c.fillStyle='#132a3c';c.fillRect(0,0,size.w,size.h);
  c.save();c.beginPath();c.rect(ox,oy,width,height);c.clip();
  const allowed=new Set(data?.countries.map(x=>x.iso)??[]);
  c.fillStyle='#293e45';c.strokeStyle='#5e7379';c.lineWidth=.75;
  for(const country of boundaries){
   if(!allowed.has(country.iso))continue;
   for(const polygon of country.polygons){c.beginPath();for(const ring of polygon){ring.forEach(([lon,lat],i)=>{const [x,y]=project(lon,lat);if(i)c.lineTo(x,y);else c.moveTo(x,y)});c.closePath()}c.fill('evenodd');c.stroke()}
  }
  if(data){
   const cities=new Map(data.cities.map(x=>[x.id,x]));
   const highlighted=new Set(route?.legs?.map(edgeKey)??[]);
   const draw=(e:Link,active:boolean)=>{
    const a=cities.get(e.from),b=cities.get(e.to);if(!a||!b)return;
    if(!e.points&&!showUnshaped&&!active)return;
    const points=e.points??[[a.lon,a.lat],[b.lon,b.lat]];
    c.beginPath();points.forEach(([lon,lat],i)=>{const [x,y]=project(lon,lat);if(i)c.lineTo(x,y);else c.moveTo(x,y)});
    c.strokeStyle=active?'#ffe098':e.mode==='ferry'?'#65c9f4':!e.points?'#a0a9af':e.road_class==='motorway'?'#f59e0b':e.road_class==='main-road'?'#e7d3a6':'#a0a9af';
    c.lineWidth=active?4:e.road_class==='motorway'?1.7:1.1;c.setLineDash(!e.points?[4,4]:e.mode==='ferry'?[7,4]:[]);c.stroke();c.setLineDash([]);
   };
   for(const e of data.links)draw(e,false);for(const e of data.links)if(highlighted.has(edgeKey(e)))draw(e,true);
   const linked=new Set(data.links.flatMap(e=>[e.from,e.to]));
   for(const n of data.cities){const [x,y]=project(n.lon,n.lat);if(x<ox||x>ox+width||y<oy||y>oy+height)continue;
    const active=n.id===selected?.id||n.id===from?.id||n.id===to?.id;c.fillStyle=active?'#ffe098':linked.has(n.id)?'#e0e9ed':'#e88670';
    c.beginPath();c.arc(x,y,active?5:view.zoom>4?3:2,0,Math.PI*2);c.fill();if(active||view.zoom>=9){c.font='11px system-ui';c.fillStyle='#f0f5f8';c.fillText(n.name,x+6,y-5)}
   }
   if(showStops)for(const s of data.stops){const [x,y]=project(s.lon,s.lat);c.fillStyle=s.id===stop?.id?'#fff':s.overnight_allowed?'#6de0a7':'#9db9ca';c.fillRect(x-3,y-3,6,6)}
  }
  c.restore();
 },[data,view,size,route,selected,from,to,stop,showStops,showUnshaped]);
 const locate=(x:number,y:number)=>{
  let best:{distance:number;city?:City;stop?:Stop}|null=null;
  for(const n of data?.cities??[]){const [px,py]=project(n.lon,n.lat);const distance=Math.hypot(px-x,py-y);if(distance<=10&&(!best||distance<best.distance))best={distance,city:n}}
  if(showStops)for(const s of data?.stops??[]){const [px,py]=project(s.lon,s.lat);const distance=Math.hypot(px-x,py-y);if(distance<=10&&(!best||distance<best.distance))best={distance,stop:s}}
  return best;
 };
 async function plan(){
  if(!from||!to||from.id===to.id)return;setBusy(true);setRouteError('');setRoute(null);const controller=new AbortController();routeRequest.current?.abort();routeRequest.current=controller;
  try{const response=await fetch(API+'/routing/reviewed/route?'+new URLSearchParams({world:worldId,from:from.id,to:to.id}),{signal:controller.signal});const r=await response.json();if(!controller.signal.aborted)setRoute(r)}
  catch(e){if(!controller.signal.aborted)setRouteError('Route calculation unavailable.')}
  finally{if(!controller.signal.aborted)setBusy(false)}
 }
 const searchResults=data?.cities.filter(c=>search.trim()&&c.name.toLowerCase().includes(search.trim().toLowerCase())).slice(0,30)??[];
 return <div className="game-map-layout"><section className="game-panel map-panel">
  <div className="game-panel-head"><h2>{world} transport map</h2><button onClick={()=>{setRevision(r=>r+1);setSelected(null);setStop(null);resetRoute()}}>Refresh map</button></div>
  {error&&<p role="alert">{error}</p>}{!data&&!error&&<p>Loading game geography…</p>}
  {data&&<div className="map-stats"><div><strong>{data.audit.cities.toLocaleString()}</strong><small>Game cities</small></div><div><strong>{data.audit.links.toLocaleString()}</strong><small>Reviewed links</small></div><div><strong>{data.audit.overnight_stops.toLocaleString()}</strong><small>Overnight stop entries</small></div><div><strong>{data.audit.isolated.toLocaleString()}</strong><small>Unconnected cities</small></div></div>}
  <div className="map-viewport" ref={viewport}>
   <canvas ref={canvas} aria-label={world+' geographic transport map'} onWheel={e=>{moveView(view.zoom*(e.deltaY<0?1.25:.8),e.nativeEvent.offsetX,e.nativeEvent.offsetY)}} onPointerDown={e=>{e.currentTarget.setPointerCapture(e.pointerId);drag.current={x:e.clientX,y:e.clientY,vx:view.x,vy:view.y,moved:false}}} onPointerMove={e=>{const d=drag.current;if(d){const dx=e.clientX-d.x,dy=e.clientY-d.y;if(Math.abs(dx)+Math.abs(dy)>4)d.moved=true;if(d.moved)setView(v=>constrain({...v,x:d.vx+dx,y:d.vy+dy}))}else{const h=locate(e.nativeEvent.offsetX,e.nativeEvent.offsetY);setHover(h?.city?.name??h?.stop?.name??'')}}} onPointerUp={e=>{if(!drag.current?.moved){const h=locate(e.nativeEvent.offsetX,e.nativeEvent.offsetY);setSelected(h?.city??null);setStop(h?.stop??null)}drag.current=null}} onPointerCancel={()=>{drag.current=null}}/>
   <div className="map-controls"><button aria-label="Zoom in" onClick={()=>moveView(view.zoom*1.5)}>+</button><button aria-label="Zoom out" onClick={()=>moveView(view.zoom/1.5)}>−</button><button onClick={()=>setView(initial)}>Reset</button></div>
   {hover&&<div className="map-hover">{hover}</div>}
   {data&&data.cities.length===0&&<div className="map-empty">No verified game cities imported in this world.</div>}
  </div>
  <div className="map-legend"><span><i style={{background:'#e0e9ed'}}/>Connected city</span><span><i style={{background:'#e88670'}}/>Unconnected city</span><span><i style={{background:'#f59e0b'}}/>Motorway</span><span><i style={{background:'#e7d3a6'}}/>Main road</span><span><i style={{background:'#65c9f4'}}/>Ferry</span><label><input type="checkbox" checked={showUnshaped} onChange={e=>setShowUnshaped(e.target.checked)}/> Dashed corridor estimates</label><label><input type="checkbox" checked={showStops} onChange={e=>setShowStops(e.target.checked)}/> Truck stops</label><span><i style={{background:'#6de0a7'}}/>Overnight</span></div>
  <small>Country outlines: Natural Earth (public domain). Overview only; partial-country coverage is determined by the game city catalogue. Dashed links are not actual road traces. No outside-city labels.</small>{data&&data.sources.length>0&&<details><summary>Road and stop sources</summary>{data.sources.map(s=><p key={s.url+s.name}><a href={/^https?:\/\//.test(s.url)?s.url:undefined} target="_blank" rel="noreferrer">{s.name}</a> · {s.license}</p>)}</details>}
 </section><aside className="map-sidebar"><section className="game-panel"><h2>Find a game city</h2><input aria-label="Search game cities" placeholder="City name" value={search} onChange={e=>setSearch(e.target.value)}/>
  {search.trim()&&<div className="map-search-results">{searchResults.length?searchResults.map(c=><button key={c.id} onClick={()=>focus(c)}>{c.name} <small>{c.country}</small></button>):<small>No matching game city.</small>}</div>}
  {selected&&<div className="map-selection"><h3>{selected.name} · {selected.country}</h3><div className="map-actions"><button onClick={()=>choose('from',selected)}>Set origin</button><button onClick={()=>choose('to',selected)}>Set destination</button></div></div>}
  {stop&&<div className="map-selection"><h3>{stop.name}</h3><p>{stop.kind.replaceAll('-',' ')} · {stop.overnight_allowed?'Overnight truck parking confirmed':'Overnight parking not confirmed'}</p><small>{dist(stop.offset_m)} along reviewed directed road</small></div>}
 </section><section className="game-panel"><h2>Route calculator</h2><dl><dt>Origin</dt><dd>{from?.name??'Select a city'}</dd><dt>Destination</dt><dd>{to?.name??'Select a city'}</dd></dl><div className="map-actions"><button className="game-primary" disabled={busy||!from||!to||from.id===to.id} onClick={plan}>{busy?'Calculating…':'Calculate'}</button><button onClick={resetRoute}>Clear</button></div>
  {routeError&&<p role="alert">{routeError}</p>}{route&&<div role="status">{route.status==='found'?<><p><strong>{dist(route.distance_m??0)}</strong> · {Math.floor((route.estimated_minutes??0)/60)} h {(route.estimated_minutes??0)%60} min</p><p>{route.path?.map(c=>c.name).join(' → ')}</p><small>Shortest reviewed route. Time excludes breaks and waiting.</small></>:<p>{route.reason??'No approved connection'}</p>}</div>}
 </section>{data&&<section className="game-panel"><h2>Network coverage</h2><dl><dt>Without road connection</dt><dd>{data.audit.no_road}</dd><dt>Largest connected group</dt><dd>{data.audit.largest_component} / {data.audit.cities}</dd><dt>With no outgoing link</dt><dd>{data.audit.no_outgoing}</dd><dt>With no incoming link</dt><dd>{data.audit.no_incoming}</dd><dt>Actual road / ferry traces</dt><dd>{data.audit.shaped_links} / {data.audit.links}</dd><dt>Road links with overnight parking</dt><dd>{data.audit.overnight_covered_road_links} / {data.audit.road_links}</dd></dl><p><small>Missing roads and stops are coverage gaps, not automatically generated connections.</small></p></section>}</aside></div>;
}
