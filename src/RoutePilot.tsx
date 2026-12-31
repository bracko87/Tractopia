import {useEffect,useState} from 'react';
import type {World} from './Onboarding';
type Node={id:string;name:string};
type Source={title:string;url:string;limitations:string};
type Catalogue={nodes:Node[];sources:Record<string,Source>};
type Result={status:'found'|'no-route'|'invalid';distance_m?:number;path?:Node[];reason?:string};
const API='http://127.0.0.1:8095/routing/pilot';
export default function RoutePilot({world}:{world:World}){
 const worldId=world==='Europe'?'eu':'na';
 const [data,setData]=useState<Catalogue|null>(null),[from,setFrom]=useState(''),[to,setTo]=useState(''),[result,setResult]=useState<Result|null>(null),[error,setError]=useState(''),[busy,setBusy]=useState(false);
 useEffect(()=>{const c=new AbortController();fetch(API+'?world='+worldId,{signal:c.signal}).then(r=>{if(!r.ok)throw Error();return r.json()}).then((d:Catalogue)=>{setData(d);setFrom(d.nodes[0]?.id??'');setTo(d.nodes[d.nodes.length-1]?.id??'')}).catch(()=>{if(!c.signal.aborted)setError('Route preview unavailable. Restart the local backend.')});return()=>c.abort()},[worldId]);
 async function calculate(){setBusy(true);setError('');setResult(null);try{const r=await fetch(API+'/route?'+new URLSearchParams({world:worldId,from,to}));const d=await r.json();if(!r.ok)throw Error(d.reason||d.error);setResult(d)}catch(e){setError(e instanceof Error&&e.message?e.message:'Route preview unavailable.')}finally{setBusy(false)}}
 return <section className="game-panel"><h2>Regional route planner</h2><p>Preview only · Documented pilot corridors, not live truck routing or dispatch.</p>
 {data?<><div style={{display:'flex',gap:12,flexWrap:'wrap',alignItems:'end'}}><label>Origin<br/><select aria-label="Route origin" value={from} disabled={busy} onChange={e=>{setFrom(e.target.value);setResult(null);setError('')}}>{data.nodes.map(n=><option key={n.id} value={n.id}>{n.name}</option>)}</select></label><label>Destination<br/><select aria-label="Route destination" value={to} disabled={busy} onChange={e=>{setTo(e.target.value);setResult(null);setError('')}}>{data.nodes.map(n=><option key={n.id} value={n.id}>{n.name}</option>)}</select></label><button className="game-primary" disabled={busy||!from||!to||from===to} onClick={calculate}>{busy?'Calculating…':'Calculate route'}</button></div>
 {result&&<div role="status" style={{marginTop:16}}>{result.status==='found'?<><h3>{result.path?.map(n=>n.name).join(' → ')}</h3><p>Approximate corridor distance: <strong>{((result.distance_m??0)/1000).toFixed(1)} km</strong></p></>:<p>{result.reason}</p>}</div>}
 <div style={{marginTop:16}}>{Object.values(data.sources).map(s=><p key={s.url}><a href={s.url} target="_blank" rel="noreferrer">{s.title}</a><br/><small>{s.limitations}</small></p>)}</div></>:!error?<p>Loading pilot locations…</p>:null}
 {error&&<p role="alert">{error}</p>}</section>;
}
