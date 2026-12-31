import {useEffect,useRef,useState} from 'react';
import type {World} from './Onboarding';
const API='http://127.0.0.1:8095/operations';
const worldId=(w:World)=>w==='Europe'?'eu':'na';
const money=(n:number,w:World)=>new Intl.NumberFormat('en-US',{style:'currency',currency:w==='Europe'?'EUR':'USD',maximumFractionDigits:0}).format(n);
type Quote={fleet_id:string;condition_pct:number;purchase_condition_pct:number;purchase_price:number;price:number;currency:string};
type Pending={quote:Quote;request_id:string};
function stored(key:string):Pending|null{try{const raw=sessionStorage.getItem(key);return raw?JSON.parse(raw):null}catch{return null}}
export default function VehicleResale({world,fleetId,balance,onClose,onSale}:{world:World;fleetId:string|null;balance:number|null;onClose:()=>void;onSale:()=>void}){
 const key='tractopia-pending-sale-'+worldId(world);
 const [pending,setPending]=useState<Pending|null>(()=>stored(key)),[quote,setQuote]=useState<Quote|null>(null),[error,setError]=useState(''),[feedback,setFeedback]=useState(''),[feedbackError,setFeedbackError]=useState(false),[loading,setLoading]=useState(false),[saving,setSaving]=useState(false);
 const busy=useRef(false);
 useEffect(()=>{if(!fleetId||pending)return;const ctrl=new AbortController();setQuote(null);setError('');setFeedback('');setLoading(true);
 fetch(API+'/sale-quote?'+new URLSearchParams({world:worldId(world),fleet_id:fleetId}),{signal:ctrl.signal}).then(async r=>{const d=await r.json();if(!r.ok||!d.quote)throw Error(d.error||'Sale quote unavailable');if(!ctrl.signal.aborted){setQuote(d.quote);setLoading(false)}}).catch(e=>{if(!ctrl.signal.aborted){setError(e.message);setLoading(false)}});return()=>ctrl.abort()},[world,fleetId,pending]);
 const selected=pending?.quote??(quote?.fleet_id===fleetId?quote:null);
 function clear(){sessionStorage.removeItem(key);setPending(null);setQuote(null);onClose()}
 async function sell(){
  const p=pending??(selected?{quote:selected,request_id:crypto.randomUUID()}:null);if(!p||busy.current)return;busy.current=true;setSaving(true);setError('');
  try{
   sessionStorage.setItem(key,JSON.stringify(p));setPending(p);
   const r=await fetch(API+'/sale',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({world_id:worldId(world),fleet_id:p.quote.fleet_id,expected_condition:Number(p.quote.condition_pct),expected_price:Number(p.quote.price),request_id:p.request_id})});
   const d=await r.json();if(!r.ok){if(r.status<500){setFeedback(d.error||'Sale rejected');setFeedbackError(true);clear();onSale();return}throw Error()}
   clear();setFeedback('Sale completed · '+d.sale.fleet_id+' · '+money(d.sale.price,world));setFeedbackError(false);onSale();
  }catch{setError('Sale result could not be confirmed. Retry this same confirmation safely; it cannot credit your account twice.')}
  finally{busy.current=false;setSaving(false)}
 }
 return <>{feedback&&<div role={feedbackError?'alert':'status'} className={feedbackError?'market-error':'market-feedback'}>{feedback}</div>}{(fleetId||pending)&&<div className="purchase-confirm" role="dialog" aria-label="Vehicle resale"><h3>{pending?'Recover sale confirmation':'Sell vehicle'}</h3>{error&&<div role="alert" className="market-error">{error}</div>}{loading&&!selected?<div>Loading quote…</div>:selected&&<><div><strong>{selected.fleet_id}</strong> · {selected.condition_pct}% condition</div><div>Original purchase: {money(selected.purchase_price,world)} · Purchase condition: {selected.purchase_condition_pct}%</div><div>Resale offer: <strong>{money(selected.price,world)}</strong>{balance!==null&&!pending&&' · Balance after sale: '+money(balance+selected.price,world)}</div><p>This permanently removes the vehicle from your active fleet. Purchase and maintenance history is retained.</p></>}<div className="market-actions">{selected&&<button className="game-primary" disabled={saving} onClick={sell}>{saving?'Processing…':pending?'Retry sale confirmation':selected.price===0?'Confirm disposal':'Confirm sale'}</button>}{!pending&&<button disabled={saving} onClick={()=>{setError('');clear()}}>Cancel</button>}</div></div>}</>
}
