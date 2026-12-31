import {useEffect,useState} from 'react';
import type {World} from './Onboarding';
const API='http://127.0.0.1:8095';
type Vehicle={fleet_id:string;kind:string;manufacturer:string;model_name:string;category:string;body_type:string;capacity_unit:string|null;condition_pct:number|string};
type CustomerTrailer={model_code:string;manufacturer:string;model_name:string;category:string;capacity_unit:string;coupling:string};
type Cargo={code:string;name:string;forms:{code:string;name:string}[]};
type Result={status:'ready'|'provisional'|'incompatible';reason:string;max_payload_t?:number;max_size?:number;capacity_unit?:string;maintenance_recommended?:boolean};
const modes=[['rigid','Rigid truck only'],['own-semi','Tractor + own semi-trailer'],['customer-semi','Tractor + customer trailer'],['own-drawbar','Rigid truck + own drawbar trailer']];
const units:Record<string,string>={m3:'m³',m:'m (load length)',slots:'TEU slots',vehicles:'vehicles',animals:'animals'};
const name=(v:{manufacturer:string;model_name:string})=>v.manufacturer+' '+v.model_name;
async function load(url:string,signal?:AbortSignal){const r=await fetch(API+url,{signal});const data=await r.json();if(!r.ok)throw Error(data.error||'Readiness check unavailable');return data}
export default function Readiness({world,fleet}:{world:World;fleet:Vehicle[]}){
 const w=world==='Europe'?'eu':'na';
 const [mode,setMode]=useState('rigid'),[truck,setTruck]=useState(''),[trailer,setTrailer]=useState(''),[customer,setCustomer]=useState<CustomerTrailer[]>([]);
 const [search,setSearch]=useState(''),[cargoList,setCargoList]=useState<Cargo[]>([]),[cargo,setCargo]=useState(''),[form,setForm]=useState('');
 const [mass,setMass]=useState(''),[size,setSize]=useState(''),[container,setContainer]=useState('20'),[result,setResult]=useState<Result|null>(null),[busy,setBusy]=useState(false),[error,setError]=useState(''),[searched,setSearched]=useState(false),[customerError,setCustomerError]=useState('');
 const trucks=fleet.filter(v=>v.kind==='truck');
 const trailers=fleet.filter(v=>v.kind==='trailer'&&(mode==='own-drawbar'?v.category==='drawbar':v.category!=='drawbar'));
 const selectedCargo=cargoList.find(c=>c.code===cargo);
 const unit=mode==='rigid'?'m3':mode==='customer-semi'?customer.find(t=>t.model_code===trailer)?.capacity_unit:trailers.find(t=>t.fleet_id===trailer)?.capacity_unit;
 const valid=!!truck&&(mode==='rigid'||!!trailer)&&!!unit&&!!cargo&&!!form&&Number(mass)>0&&Number(mass)<=10000&&Number(size)>0&&Number(size)<=10000;
 const reset=()=>{setResult(null);setError('')};
 useEffect(()=>{if(mode!=='customer-semi')return;const c=new AbortController();setCustomerError('');load('/acquisition/market?world='+w+'&kind=trailer&grade=good',c.signal).then(d=>{if(!c.signal.aborted)setCustomer(d.offers.filter((t:CustomerTrailer)=>t.coupling==='semi'))}).catch(()=>{if(!c.signal.aborted)setCustomerError('Customer trailer models unavailable')});return()=>c.abort()},[mode,w]);
 async function findCargo(){if(busy||search.trim().length<2)return;reset();setBusy(true);setCargo('');setForm('');setCargoList([]);setSearched(false);try{const d=await load('/readiness/cargo?'+new URLSearchParams({world:w,q:search.trim()}));setCargoList(d.cargo);setSearched(true)}catch(e){setError(e instanceof Error?e.message:'Search unavailable')}finally{setBusy(false)}}
 async function check(){if(!valid||busy||!unit)return;reset();setBusy(true);try{const q=new URLSearchParams({world:w,mode,truck,cargo,form,mass,size,unit});if(mode!=='rigid')q.set('trailer',trailer);if(unit==='slots')q.set('container',container);const d=await load('/readiness/check?'+q);setResult(d.result)}catch(e){setError(e instanceof Error?e.message:'Check unavailable')}finally{setBusy(false)}}
 return <div className="operating-calculator"><h3>Transport readiness</h3><p>Check one load using your fleet. This does not reserve vehicles or create a contract.</p>{!trucks.length?<small>Purchase a truck to check readiness.</small>:<fieldset disabled={busy} className="readiness-fields">
 <div className="market-filters"><label>Configuration<select value={mode} onChange={e=>{setMode(e.target.value);setTrailer('');setSize('');reset()}}>{modes.map(([k,n])=><option key={k} value={k}>{n}</option>)}</select></label>
 <label>Owned truck<select value={truck} onChange={e=>{setTruck(e.target.value);reset()}}><option value="">Select truck</option>{trucks.map(t=><option key={t.fleet_id} value={t.fleet_id}>{t.fleet_id} · {name(t)} · {t.category.replaceAll('-',' ')} · {t.condition_pct}%</option>)}</select></label>
 {mode!=='rigid'&&<label>{mode==='customer-semi'?'Customer trailer model':'Owned trailer'}<select value={trailer} onChange={e=>{setTrailer(e.target.value);setSize('');reset()}}><option value="">Select trailer</option>{mode==='customer-semi'?customer.map(t=><option key={t.model_code} value={t.model_code}>{name(t)} · {t.category.replaceAll('-',' ')}</option>):trailers.map(t=><option key={t.fleet_id} value={t.fleet_id}>{t.fleet_id} · {name(t)} · {t.condition_pct}%</option>)}</select></label>}</div>
 {mode==='customer-semi'&&<small>Customer provision and actual condition are not yet confirmed. {customerError}</small>}
 <div className="market-filters"><label>Cargo search<input maxLength={80} value={search} placeholder="e.g. coffee" onChange={e=>{setSearch(e.target.value);setCargoList([]);setCargo('');setForm('');setSearched(false);reset()}}/></label><button className="game-primary" disabled={search.trim().length<2} onClick={findCargo}>Search cargo</button>
 <label>Cargo<select value={cargo} onChange={e=>{setCargo(e.target.value);setForm('');reset()}}><option value="">Select cargo</option>{cargoList.map(c=><option key={c.code} value={c.code}>{c.name} · {c.code}</option>)}</select></label>
 <label>Transport form<select value={form} onChange={e=>{setForm(e.target.value);reset()}}><option value="">Select form</option>{selectedCargo?.forms.map(f=><option key={f.code} value={f.code}>{f.name}</option>)}</select></label></div>
 {searched&&<small>{cargoList.length?cargoList.length+' results (up to 30; refine your search if needed).':'No cargo found.'}</small>}
 <div className="market-filters"><label>Cargo mass (t)<input type="number" min="0.01" max="10000" step="any" value={mass} onChange={e=>{setMass(e.target.value);reset()}}/></label><label>Load size {unit?'('+units[unit]+')':''}<input type="number" min="0.01" max="10000" step="any" disabled={!unit} value={size} onChange={e=>{setSize(e.target.value);reset()}}/></label>
 {unit==='slots'&&<label>Container length<select value={container} onChange={e=>{setContainer(e.target.value);reset()}}><option value="20">20 ft</option><option value="40">40 ft</option></select></label>}
 <button className="game-primary" disabled={!valid} onClick={check}>{busy?'Checking…':'Check readiness'}</button></div>
 </fieldset>}
 {error&&<p role="alert" className="market-error">{error}</p>}{result&&<div role="status" className={result.status==='incompatible'?'market-error':'market-feedback'}><strong>{result.status==='ready'?'Ready':result.status==='provisional'?'Provisionally compatible':'Not compatible'}</strong> · {result.reason}{result.max_payload_t!==undefined&&<p>Capacity: {result.max_payload_t} t · {result.max_size} {units[result.capacity_unit??'']}</p>}{result.maintenance_recommended&&<small>Maintenance recommended.</small>}</div>}</div>
}
