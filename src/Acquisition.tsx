import {useEffect,useRef,useState} from 'react';
import type {World} from './Onboarding';
import './acquisition.css';
import {FuelEstimator,MaintenancePanel} from './OperatingCosts';
import Readiness from './Readiness';
import VehicleResale from './VehicleResale';

const API='http://127.0.0.1:8095/acquisition';
type Kind='truck'|'trailer';
type Grade='new'|'excellent'|'good'|'fair';
type Summary={balance:number;currency:string;trucks:number;trailers:number};
type Offer={model_code:string;manufacturer:string;model_name:string;category:string;body_type:string;payload_t:number;capacity:number|null;capacity_unit:string|null;condition_pct:number;distance_km:number;price:string|number;production_status:string;coupling:string};
type Fleet=Omit<Offer,'model_code'|'price'|'production_status'|'coupling'> & {fleet_id:string;kind:Kind;purchase_price:string|null;status:string};
type Transaction={id:string;kind:string;amount:string;balance_after:string;model_code:string|null;occurred_at:string};
type Pending={offer:Offer;kind:Kind;grade:Grade;request_id:string};
const grades:Record<Grade,string>={new:'Brand new',excellent:'Excellent · 85%',good:'Good · 70%',fair:'Fair · 55%'};
const worldId=(w:World)=>w==='Europe'?'eu':'na';
export const formatMoney=(n:string|number,w:World)=>new Intl.NumberFormat('en-US',{style:'currency',currency:w==='Europe'?'EUR':'USD',maximumFractionDigits:0}).format(Number(n));
const label=(s:string)=>s.replaceAll('-',' ');
const number=(n:string|number)=>Number(n).toLocaleString('en-US');
const capacity=(o:{payload_t:number;capacity:number|null;capacity_unit:string|null})=>o.payload_t+' t'+(o.capacity!==null?' · '+o.capacity+' '+(o.capacity_unit==='m3'?'m³':o.capacity_unit??''):'');
async function load(path:string,signal:AbortSignal){const r=await fetch(API+path,{signal});if(!r.ok)throw Error('Acquisition API unavailable. Install CAR-006.7 and restart the local backend.');return r.json()}
export function useAcquisitionSummary(world:World,reload:number){
 const [state,setState]=useState<{world:World;data:Summary|null;status:'loading'|'ready'|'error'}>({world,data:null,status:'loading'});
 useEffect(()=>{const c=new AbortController();setState(s=>s.world===world&&s.status==='ready'?s:{world,data:null,status:'loading'});load('/summary?world='+worldId(world),c.signal).then(d=>{if(!c.signal.aborted)setState({world,data:d.summary,status:'ready'})}).catch(()=>{if(!c.signal.aborted)setState({world,data:null,status:'error'})});return()=>c.abort()},[world,reload]);
 return state.world===world?state:{world,data:null,status:'loading' as const};
}
function readPending(key:string):Pending|null{try{const raw=sessionStorage.getItem(key);return raw?JSON.parse(raw):null}catch{return null}}
export function Market({world,balance,onPurchase}:{world:World;balance:number|null;onPurchase:()=>void}){
 const key='tractopia-pending-purchase-'+worldId(world);
 const [pending,setPending]=useState<Pending|null>(()=>readPending(key));
 const [uncertain,setUncertain]=useState(()=>!!readPending(key));
 const [kind,setKind]=useState<Kind>('truck'),[used,setUsed]=useState(false),[grade,setGrade]=useState<Grade>('excellent');
 const activeGrade:Grade=used?grade:'new';
 const [offers,setOffers]=useState<Offer[]>([]),[loading,setLoading]=useState(true),[error,setError]=useState(''),[feedback,setFeedback]=useState(''),[search,setSearch]=useState(''),[category,setCategory]=useState(''),[page,setPage]=useState(0),[saving,setSaving]=useState(false);
 const busy=useRef(false);
 useEffect(()=>{const c=new AbortController();setOffers([]);setLoading(true);setError('');setPage(0);setCategory('');load('/market?world='+worldId(world)+'&kind='+kind+'&grade='+activeGrade,c.signal).then(d=>{if(!c.signal.aborted){setOffers(d.offers);setLoading(false)}}).catch(e=>{if(!c.signal.aborted){setError(e.message);setLoading(false)}});return()=>c.abort()},[world,kind,activeGrade]);
 const filtered=offers.filter(o=>(!category||o.category===category)&&[o.manufacturer,o.model_name,o.category,o.body_type].join(' ').toLowerCase().includes(search.toLowerCase()));
 function choose(o:Offer){setFeedback('');setError('');setUncertain(false);setPending({offer:o,kind,grade:activeGrade,request_id:crypto.randomUUID()})}
 function clear(){sessionStorage.removeItem(key);setPending(null);setUncertain(false)}
 async function purchase(){
  if(!pending||busy.current)return;busy.current=true;setSaving(true);setError('');
  try{
   sessionStorage.setItem(key,JSON.stringify(pending));setUncertain(true);
   const r=await fetch(API+'/purchase',{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({world_id:worldId(world),kind:pending.kind,model_code:pending.offer.model_code,grade:pending.grade,expected_price:Number(pending.offer.price),request_id:pending.request_id})});
   const d=await r.json();if(!r.ok){if(r.status<500){setFeedback(d.error||'Purchase rejected');clear();onPurchase();return;}throw Error(d.error||'Purchase outcome unknown')}
   clear();setFeedback('Purchase confirmed · '+d.purchase.fleet_id+' · '+formatMoney(d.purchase.price,world));onPurchase();
  }catch{setError('Purchase result could not be confirmed. Retry this same confirmation safely; it cannot charge twice.')}
  finally{busy.current=false;setSaving(false)}
 }
 return <section className="game-panel acquisition">
  <div className="game-panel-head"><h2>Vehicle dealerships</h2><strong>{balance===null?'Funds unavailable':formatMoney(balance,world)}</strong></div>
  <div className="market-tabs">{([['truck',false,'New trucks'],['truck',true,'Used trucks'],['trailer',false,'New trailers'],['trailer',true,'Used trailers']] as const).map(([k,u,n])=><button key={n} disabled={!!pending} className={kind===k&&used===u?'selected':''} onClick={()=>{setKind(k);setUsed(u);setSearch('');setCategory('');setFeedback('');setPage(0)}}>{n}</button>)}</div>
  {feedback&&<div role="status" className="market-feedback">{feedback}</div>}{error&&<div role="alert" className="market-error">{error}</div>}
  {pending&&<div className="purchase-confirm" role="dialog" aria-label="Confirm vehicle purchase"><h3>{uncertain?'Confirm or recover purchase':'Confirm purchase'}</h3><div><strong>{pending.offer.manufacturer} {pending.offer.model_name}</strong> · {label(pending.offer.category)}</div><div>{grades[pending.grade]} · {formatMoney(pending.offer.price,world)} · {capacity(pending.offer)}</div>{balance!==null&&!uncertain&&<div>Balance after purchase: {formatMoney(balance-Number(pending.offer.price),world)}</div>}<div className="market-actions"><button className="game-primary" disabled={saving||(!uncertain&&(balance===null||balance<Number(pending.offer.price)))} onClick={purchase}>{saving?'Processing…':uncertain?'Retry confirmation':'Confirm cash purchase'}</button>{!uncertain&&<button disabled={saving} onClick={clear}>Cancel</button>}</div></div>}
  <div className="market-filters"><label>Search<input value={search} onChange={e=>{setSearch(e.target.value);setPage(0)}} placeholder="Manufacturer or model"/></label><label>Category<select value={category} onChange={e=>{setCategory(e.target.value);setPage(0)}}><option value="">All categories</option>{[...new Set(offers.map(o=>o.category))].sort().map(v=><option key={v} value={v}>{label(v)}</option>)}</select></label>{used&&<label>Condition<select value={grade} disabled={!!pending} onChange={e=>setGrade(e.target.value as Grade)}>{(['excellent','good','fair'] as Grade[]).map(g=><option key={g} value={g}>{grades[g]}</option>)}</select></label>}</div>
  {loading?<p>Loading market…</p>:<><div className="market-count">{filtered.length} configurations</div><div className="game-table"><table><thead><tr><th>Vehicle</th><th>Category / body</th><th>Capacity</th><th>Condition / mileage</th><th>Price</th><th>Purchase</th></tr></thead><tbody>{filtered.slice(page*20,page*20+20).map(o=><tr key={o.model_code}><td><b>{o.manufacturer} {o.model_name}</b><small>{o.production_status==='used-only'?'Used only':o.production_status==='current'?'Current range':'Gameplay configuration'}</small></td><td>{label(o.category)}<small>{label(o.body_type)} · {o.coupling}</small></td><td>{capacity(o)}</td><td>{o.condition_pct}%<small>{number(o.distance_km)} km</small></td><td>{formatMoney(o.price,world)}</td><td><button className="game-primary" disabled={!!pending||balance===null||balance<Number(o.price)} onClick={()=>choose(o)}>{balance!==null&&balance<Number(o.price)?'Insufficient funds':'Buy'}</button></td></tr>)}</tbody></table></div>{!filtered.length&&<p>No matching vehicles.</p>}<div className="market-actions"><button disabled={page===0} onClick={()=>setPage(p=>p-1)}>← Previous</button><small>Page {page+1} of {Math.max(1,Math.ceil(filtered.length/20))}</small><button disabled={(page+1)*20>=filtered.length} onClick={()=>setPage(p=>p+1)}>Next →</button></div></>}
 </section>
}
export function FleetPanel({world,reload,balance,onService}:{world:World;reload:number;balance:number|null;onService:()=>void}){
 const [rows,setRows]=useState<Fleet[]|null>(null),[error,setError]=useState(''),[kind,setKind]=useState<'all'|Kind>('all'),[serviceFleet,setServiceFleet]=useState<string|null>(()=>{try{return JSON.parse(sessionStorage.getItem('tractopia-pending-service-'+worldId(world))??'null')?.quote?.fleet_id??null}catch{return null}});
 const [saleFleet,setSaleFleet]=useState<string|null>(()=>{try{return JSON.parse(sessionStorage.getItem('tractopia-pending-sale-'+worldId(world))??'null')?.quote?.fleet_id??null}catch{return null}});
 useEffect(()=>{const c=new AbortController();setRows(null);setError('');load('/fleet?world='+worldId(world),c.signal).then(d=>{if(!c.signal.aborted)setRows(d.fleet)}).catch(e=>{if(!c.signal.aborted)setError(e.message)});return()=>c.abort()},[world,reload]);
 const visible=rows?.filter(r=>kind==='all'||r.kind===kind);
 return <section className="game-panel acquisition"><h2>Owned fleet</h2><FuelEstimator world={world}/>{rows&&<Readiness key={world+reload} world={world} fleet={rows}/>}<MaintenancePanel world={world} fleetId={serviceFleet} balance={balance} onClose={()=>setServiceFleet(null)} onService={onService}/><VehicleResale world={world} fleetId={saleFleet} balance={balance} onClose={()=>setSaleFleet(null)} onSale={onService}/><div className="market-tabs">{(['all','truck','trailer'] as const).map(k=><button key={k} className={kind===k?'selected':''} onClick={()=>setKind(k)}>{k==='all'?'All vehicles':k==='truck'?'Trucks':'Trailers'}</button>)}</div>{error?<p role="alert">{error}</p>:!rows?<p>Loading fleet…</p>:!visible?.length?<p>No vehicles purchased in this selection. Visit Market to acquire equipment.</p>:<div className="game-table"><table><thead><tr><th>Fleet ID</th><th>Vehicle</th><th>Capacity</th><th>Condition</th><th>Mileage</th><th>Purchase price</th><th>Status</th><th>Maintenance</th><th>Resale</th></tr></thead><tbody>{visible.map(r=><tr key={r.fleet_id}><td>{r.fleet_id}</td><td><b>{r.manufacturer} {r.model_name}</b><small>{label(r.category)} · {label(r.body_type)}</small></td><td>{capacity(r)}</td><td>{r.condition_pct}%</td><td>{number(r.distance_km)} km</td><td>{r.purchase_price===null?'—':formatMoney(r.purchase_price,world)}</td><td>{label(r.status)}</td><td><button className="game-primary" disabled={Number(r.condition_pct)>=100||!!serviceFleet||!!saleFleet} onClick={()=>setServiceFleet(r.fleet_id)}>{Number(r.condition_pct)>=100?'Serviced':'Service'}</button></td><td><button disabled={r.purchase_price===null||!!saleFleet||!!serviceFleet} onClick={()=>setSaleFleet(r.fleet_id)}>Sell</button></td></tr>)}</tbody></table></div>}</section>
}
export function Finances({world,reload,balance}:{world:World;reload:number;balance:number|null}){
 const [rows,setRows]=useState<Transaction[]|null>(null),[error,setError]=useState('');
 useEffect(()=>{const c=new AbortController();setRows(null);setError('');load('/transactions?world='+worldId(world),c.signal).then(d=>{if(!c.signal.aborted)setRows(d.transactions)}).catch(e=>{if(!c.signal.aborted)setError(e.message)});return()=>c.abort()},[world,reload]);
 return <section className="game-panel acquisition"><div className="game-panel-head"><h2>Company finances</h2><strong>{balance===null?'—':formatMoney(balance,world)}</strong></div><h3>Latest transactions</h3>{error?<p role="alert">{error}</p>:!rows?<p>Loading transactions…</p>:!rows.length?<p>No transactions yet.</p>:<div className="game-table"><table><thead><tr><th>Date</th><th>Transaction</th><th>Vehicle</th><th>Amount</th><th>Balance after</th></tr></thead><tbody>{rows.map(r=><tr key={r.id}><td>{new Date(r.occurred_at).toLocaleString()}</td><td>{label(r.kind)}</td><td>{r.model_code??'—'}</td><td className={Number(r.amount)>0?'money-in':'money-out'}>{Number(r.amount)>0?'+':''}{formatMoney(r.amount,world)}</td><td>{formatMoney(r.balance_after,world)}</td></tr>)}</tbody></table></div>}</section>
}
