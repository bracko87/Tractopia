import {useEffect,useState} from 'react';
import type {World} from './Onboarding';
type Node={id:string;name:string;country:string};
type Source={title:string;url:string;limitations:string};
type Catalogue={nodes:Node[];sources:Record<string,Source>;estimates:{road_average_kmh:number}};
type Result={status:'found'|'no-route'|'invalid';distance_m?:number;path?:Node[];reason?:string;estimated_minutes?:number;road_minutes?:number;ferry_minutes?:number;road_distance_m?:number;ferry_distance_m?:number;international_legs?:number;sources?:Record<string,Source>};
const API='http://127.0.0.1:8095/routing/';
type Network='reviewed'|'pilot';
const km=(m=0)=>(m/1000).toFixed(1)+' km';
const time=(m=0)=>Math.floor(m/60)+' h '+(m%60)+' min';
export default function RoutePilot({world}:{world:World}){
 const [network,setNetwork]=useState<Network>('reviewed');
 return <><section className="game-panel"><h2>Transport network</h2><label>Network <select aria-label="Transport network" value={network} onChange={e=>setNetwork(e.target.value as Network)}><option value="reviewed">Reviewed database</option><option value="pilot">Private pilot preview</option></select></label></section><Planner key={world+':'+network} world={world} network={network}/></>;
}
function Planner({world,network}:{world:World;network:Network}){
 const base=API+network;
 const worldId=world==='Europe'?'eu':'na';
 const [data,setData]=useState<Catalogue|null>(null),[from,setFrom]=useState(''),[to,setTo]=useState(''),[result,setResult]=useState<Result|null>(null),[error,setError]=useState(''),[busy,setBusy]=useState(false);
 useEffect(()=>{const c=new AbortController();fetch(base+'?world='+worldId,{signal:c.signal}).then(r=>{if(!r.ok)throw Error();return r.json()}).then((d:Catalogue)=>{setData(d);setFrom(d.nodes[0]?.id??'');setTo(network==='pilot'?(worldId==='eu'?'perth':'rochester'):(d.nodes[1]?.id??''))}).catch(()=>{if(!c.signal.aborted)setError(network==='reviewed'?'Reviewed network unavailable. Install GEO-008.4 locally and restart the backend.':'Route preview unavailable. Restart the local backend.')});return()=>c.abort()},[worldId,base,network]);
 async function calculate(){setBusy(true);setError('');setResult(null);try{const r=await fetch(base+'/route?'+new URLSearchParams({world:worldId,from,to}));const d=await r.json();if(!r.ok)throw Error(d.reason||d.error);setResult(d)}catch(e){setError(e instanceof Error&&e.message?e.message:'Route preview unavailable.')}finally{setBusy(false)}}
 const options=data?.nodes.map(n=><option key={n.id} value={n.id}>{n.name} ({n.country})</option>);
 return <section className="game-panel"><h2>Regional route planner</h2><p>{network==='reviewed'?'Reviewed database corridors · Game estimates, not live navigation or dispatch.':'Private preview only · Not approved for live game use or dispatch.'}</p>
 {data&&data.nodes.length===0?<p>No approved route links yet. Import reviewed connections locally, or select the private pilot preview.</p>:data?<><div style={{display:'flex',gap:12,flexWrap:'wrap',alignItems:'end'}}><label>Origin<br/><select aria-label="Route origin" value={from} disabled={busy} onChange={e=>{setFrom(e.target.value);setResult(null);setError('')}}>{options}</select></label><label>Destination<br/><select aria-label="Route destination" value={to} disabled={busy} onChange={e=>{setTo(e.target.value);setResult(null);setError('')}}>{options}</select></label><button className="game-primary" disabled={busy||!from||!to||from===to} onClick={calculate}>{busy?'Calculating…':'Calculate route'}</button></div>
 {result&&<div role="status" style={{marginTop:16}}>{result.status==='found'?<><h3>{result.path?.map(n=>n.name).join(' → ')}</h3><p>Approximate corridor distance: <strong>{km(result.distance_m)}</strong></p><p>Estimated travel time: <strong>{time(result.estimated_minutes)}</strong></p><p>Road: {km(result.road_distance_m)} · {time(result.road_minutes)}{(result.ferry_minutes??0)>0&&<> | Ferry: {km(result.ferry_distance_m)} · {time(result.ferry_minutes)}</>}</p>{(result.international_legs??0)>0&&<p>International legs: {result.international_legs}</p>}</>:<p>{result.reason}</p>}</div>}
 <p><small>Game estimate: {data.estimates.road_average_kmh} km/h road average and published ferry crossing times. Excludes traffic, rest, check-in, waiting and border delays. No arrival guarantee.</small></p>
 {(network==='pilot'||result?.status==='found')&&<details style={{marginTop:16}}><summary>{result?.status==='found'?'Sources for this route':network==='pilot'?'Pilot network sources':'Reviewed network sources'}</summary>{Object.values(result?.sources??data.sources).map(s=><p key={s.url}><a href={s.url} target="_blank" rel="noreferrer">{s.title}</a><br/><small>{s.limitations}</small></p>)}{network==='pilot'&&<p><small>City anchor data: <a href="https://www.geonames.org/" target="_blank" rel="noreferrer">GeoNames</a> (CC BY). Approximate city locations, not terminal or route geometry.</small></p>}</details>}</>:!error?<p>Loading locations…</p>:null}
 {error&&<p role="alert">{error}</p>}</section>;
}
