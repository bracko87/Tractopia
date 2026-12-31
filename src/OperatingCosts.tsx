import {useEffect,useRef,useState} from 'react';
import type {World} from './Onboarding';
const API='http://127.0.0.1:8095/operations';
const worldId=(w:World)=>w==='Europe'?'eu':'na';
const currency=(n:number,w:World,decimals=0)=>new Intl.NumberFormat('en-US',{style:'currency',currency:w==='Europe'?'EUR':'USD',minimumFractionDigits:decimals,maximumFractionDigits:decimals}).format(n);
const classes=['light-rigid','medium-rigid','heavy-rigid','standard-tractor','long-distance-tractor','heavy-duty-tractor'] as const;
type Estimate={litres:number;cost:number;price_per_litre:number;litres_per_100km:number};
type Quote={fleet_id:string;condition_pct:number;price:number;status:string;currency:string};
type Pending={quote:Quote;request_id:string};
function stored(key:string):Pending|null{try{const raw=sessionStorage.getItem(key);return raw?JSON.parse(raw):null}catch{return null}}
export function FuelEstimator({world}:{world:World}){
 const [cls,setCls]=useState<string>('long-distance-tractor'),[km,setKm]=useState('500'),[load,setLoad]=useState('100');
 const [estimate,setEstimate]=useState<Estimate|null>(null),[error,setError]=useState(''),[busy,setBusy]=useState(false);
 const valid=km.trim()!==''&&Number.isFinite(Number(km))&&Number(km)>=0&&Number(km)<=100000&&load.trim()!==''&&Number.isFinite(Number(load))&&Number(load)>=0&&Number(load)<=100;
 function change(setter:(value:string)=>void,value:string){setter(value);setEstimate(null);setError('')}
 async function calculate(){if(!valid||busy)return;setBusy(true);setError('');setEstimate(null);try{
 const query=new URLSearchParams({world:worldId(world),class:cls,km,load_pct:load});
 const r=await fetch(API+'/fuel-estimate?'+query);const d=await r.json();if(!r.ok||!d.estimate)throw Error(d.error||'Estimate unavailable');setEstimate(d.estimate);
 }catch(e){setError(e instanceof Error?e.message:'Estimate unavailable')}finally{setBusy(false)}}
 return <div className="operating-calculator"><h3>Fuel cost estimate</h3><div className="market-filters">
 <label>Truck category<select disabled={busy} value={cls} onChange={e=>change(setCls,e.target.value)}>{classes.map(c=><option key={c} value={c}>{c.replaceAll('-',' ')}</option>)}</select></label>
 <label>Distance (km)<input type="number" min={0} max={100000} disabled={busy} value={km} onChange={e=>change(setKm,e.target.value)}/></label>
 <label>Cargo load (%)<input type="number" min={0} max={100} disabled={busy} value={load} onChange={e=>change(setLoad,e.target.value)}/></label>
 <button className="game-primary" disabled={busy||!valid} onClick={calculate}>{busy?'Calculating…':'Calculate'}</button>
 </div>{error&&<div role="alert" className="market-error">{error}</div>}{estimate&&<div role="status" className="fuel-results"><div><small>Fuel consumption</small><strong>{estimate.litres_per_100km.toFixed(2)} L/100 km</strong></div><div><small>Fuel required</small><strong>{estimate.litres.toFixed(2)} L</strong></div><div><small>Estimated cost · {currency(estimate.price_per_litre,world,2)}/L</small><strong>{currency(estimate.cost,world,2)}</strong></div></div>}
 <small>Estimate only. No fuel charge or mileage is recorded until dispatch is connected.</small></div>
}
export function MaintenancePanel({world,fleetId,balance,onClose,onService}:{world:World;fleetId:string|null;balance:number|null;onClose:()=>void;onService:()=>void}){
 const key='tractopia-pending-service-'+worldId(world);
 const [pending,setPending]=useState<Pending|null>(()=>stored(key)),[uncertain,setUncertain]=useState(()=>!!stored(key)),[quote,setQuote]=useState<Quote|null>(null),[error,setError]=useState(''),[feedback,setFeedback]=useState(''),[loading,setLoading]=useState(false),[saving,setSaving]=useState(false);
 const busy=useRef(false);
 useEffect(()=>{if(!fleetId||pending)return;const ctrl=new AbortController();setQuote(null);setError('');setFeedback('');setLoading(true);
 fetch(API+'/maintenance-quote?'+new URLSearchParams({world:worldId(world),fleet_id:fleetId}),{signal:ctrl.signal}).then(async r=>{const d=await r.json();if(!r.ok)throw Error(d.error||'Quote unavailable');if(!ctrl.signal.aborted){setQuote(d.quote);setLoading(false)}}).catch(e=>{if(!ctrl.signal.aborted){setError(e.message);setLoading(false)}});return()=>ctrl.abort()},[world,fleetId,pending]);
 function clear(){sessionStorage.removeItem(key);setPending(null);setUncertain(false);setQuote(null);onClose()}
 async function service(){
  const p=pending??(quote?{quote,request_id:crypto.randomUUID()}:null);if(!p||busy.current)return;busy.current=true;setSaving(true);setError('');
  try{
   sessionStorage.setItem(key,JSON.stringify(p));setPending(p);setUncertain(true);
   const r=await fetch(API+'/service',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({world_id:worldId(world),fleet_id:p.quote.fleet_id,expected_condition:Number(p.quote.condition_pct),expected_price:Number(p.quote.price),request_id:p.request_id})});
   const d=await r.json();if(!r.ok){if(r.status<500){setFeedback(d.error||'Service rejected');clear();onService();return}throw Error()}
   clear();setFeedback('Service completed · '+d.service.fleet_id+' · '+currency(d.service.price,world)+' · 100% condition');onService();
  }catch{setError('Service result could not be confirmed. Retry this same confirmation safely; it cannot charge twice.')}
  finally{busy.current=false;setSaving(false)}
 }
 const selected=pending?.quote??quote;
 return <>{feedback&&<div role="status" className="market-feedback">{feedback}</div>}{(fleetId||pending)&&<div className="purchase-confirm" role="dialog" aria-label="Vehicle maintenance"><h3>{uncertain?'Recover maintenance confirmation':'Vehicle maintenance'}</h3>{error&&<div role="alert" className="market-error">{error}</div>}{loading&&!selected?<div>Loading quote…</div>:selected&&<><div><strong>{selected.fleet_id}</strong> · {selected.condition_pct}% → 100% condition</div><div>Service price: {currency(selected.price,world)}{balance!==null&&!uncertain&&' · Balance after service: '+currency(balance-selected.price,world)}</div></>}<div className="market-actions">{selected&&<button className="game-primary" disabled={saving||(!uncertain&&(selected.price===0||balance===null||balance<selected.price))} onClick={service}>{saving?'Processing…':uncertain?'Retry confirmation':selected.price===0?'Already at 100%':'Confirm service'}</button>}{!uncertain&&<button disabled={saving} onClick={()=>{setError('');clear()}}>Cancel</button>}</div></div>}</>
}
