import http from 'node:http';
import pg from 'pg';
import {pilotCatalogue,pilotRoute} from './route-pilot.mjs';
import {reviewedCatalogue,reviewedRoute} from './reviewed-routing.mjs';
import {worldMap} from './world-map.mjs';
const pool=new pg.Pool({host:'127.0.0.1',port:Number(process.env.PGPORT||5432),database:'tractopia_dev',user:process.env.PGUSER,password:process.env.PGPASSWORD,connectionTimeoutMillis:3000});
const cities={eu:['Hamburg, Germany','Berlin, Germany','Rotterdam, Netherlands','Paris, France','London, United Kingdom','Stockholm, Sweden','Belgrade, Serbia','Warsaw, Poland','Milan, Italy','Madrid, Spain','Dublin, Ireland'],na:['Chicago, USA','Detroit, USA','Dallas, USA','Los Angeles, USA','New York, USA','Toronto, Canada','Montreal, Canada','Vancouver, Canada','Monterrey, Mexico']};
const server=http.createServer(async(req,res)=>{
 const origin=req.headers.origin;
 if(origin==='http://localhost:5173'||origin==='http://127.0.0.1:5173')res.setHeader('Access-Control-Allow-Origin',origin);
 res.setHeader('Content-Type','application/json');
 res.setHeader('Cache-Control','no-store');
 const send=(status,data)=>{res.statusCode=status;res.end(JSON.stringify(data))};
 const url=new URL(req.url,'http://127.0.0.1:8095');
 const pathname=url.pathname;
 const allowed=origin==='http://localhost:5173'||origin==='http://127.0.0.1:5173';
 if(req.method==='OPTIONS'&&allowed){res.setHeader('Access-Control-Allow-Methods','GET, POST');res.setHeader('Access-Control-Allow-Headers','Content-Type');return send(204,null)}
 if(req.method==='POST'&&pathname==='/companies'){
 if(!allowed||req.headers['content-type']!=='application/json')return send(403,{error:'Local frontend only'});
 try{let body='';for await(const chunk of req){body+=chunk;if(body.length>4096)return send(413,{error:'Request too large'})}
 let data;try{data=JSON.parse(body)}catch{return send(400,{error:'Invalid JSON'})}
 const {world_id,name,headquarters}=data??{};
 if(!['eu','na'].includes(world_id)||typeof name!=='string'||name.trim().length<3||name.trim().length>50||!cities[world_id].includes(headquarters))return send(400,{error:'Invalid company details'});
 const {rows}=await pool.query(`INSERT INTO tractopia.companies(world_id,name,headquarters,owner_id) VALUES ($1,$2,$3,(SELECT id FROM tractopia.players WHERE username='local-admin')) ON CONFLICT(owner_id,world_id) DO NOTHING RETURNING id,world_id,name,headquarters`,[world_id,name.trim(),headquarters]);
 return rows.length?send(201,{company:rows[0]}):send(409,{error:'Company already exists'});
 }catch{return send(503,{error:'Company creation unavailable'})}}
 if(req.method==='POST'&&pathname==='/acquisition/purchase'){
 if(!allowed||req.headers['content-type']!=='application/json')return send(403,{error:'Local frontend only'});
 try{
 let body='';for await(const chunk of req){body+=chunk;if(body.length>4096)return send(413,{error:'Request too large'})}
 let data;try{data=JSON.parse(body)}catch{return send(400,{error:'Invalid JSON'})}
 const {world_id,kind,model_code,grade,expected_price,request_id}=data??{};
 if(!['eu','na'].includes(world_id)||!['truck','trailer'].includes(kind)||!['new','excellent','good','fair'].includes(grade)||typeof model_code!=='string'||model_code.length>160||!Number.isSafeInteger(expected_price)||expected_price<=0||typeof request_id!=='string'||!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(request_id))return send(400,{error:'Invalid purchase details'});
 const {rows}=await pool.query('SELECT tractopia.acquire_vehicle($1,$2,$3,$4,$5,$6) AS purchase',[world_id,kind,model_code,grade,expected_price,request_id]);
 return send(rows[0].purchase.replayed?200:201,{purchase:rows[0].purchase});
 }catch(e){const errors={INVALID_REQUEST:[400,'Invalid purchase details'],COMPANY_NOT_FOUND:[404,'Create a company in this world first'],OFFER_UNAVAILABLE:[409,'This vehicle is not available in the selected market'],PRICE_CHANGED:[409,'Price changed; refresh the market'],INSUFFICIENT_FUNDS:[409,'Insufficient company funds'],REQUEST_CONFLICT:[409,'Purchase request conflicts with an existing transaction']};const known=e.code==='P0001'?errors[e.message]:null;return known?send(known[0],{error:known[1]}):send(503,{error:'Purchase unavailable. Retry the same confirmation to check whether it completed.'})}
 }
 if(req.method==='POST'&&pathname==='/operations/service'){
 if(!allowed||req.headers['content-type']!=='application/json')return send(403,{error:'Local frontend only'});
 try{
 let body='';for await(const chunk of req){body+=chunk;if(body.length>4096)return send(413,{error:'Request too large'})}
 let data;try{data=JSON.parse(body)}catch{return send(400,{error:'Invalid JSON'})}
 const {world_id,fleet_id,expected_condition,expected_price,request_id}=data??{};
 if(!['eu','na'].includes(world_id)||typeof fleet_id!=='string'||!/^(TR|TL)-[1-9][0-9]{0,17}$/.test(fleet_id)||typeof expected_condition!=='number'||!Number.isFinite(expected_condition)||expected_condition<0||expected_condition>100||!Number.isSafeInteger(expected_price)||expected_price<=0||typeof request_id!=='string'||!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(request_id))return send(400,{error:'Invalid service details'});
 const {rows}=await pool.query('SELECT tractopia.service_vehicle($1,$2,$3,$4,$5) AS service',[world_id,fleet_id,expected_condition,expected_price,request_id]);
 return send(rows[0].service.replayed?200:201,{service:rows[0].service});
 }catch(e){const errors={INVALID_REQUEST:[400,'Invalid service details'],COMPANY_NOT_FOUND:[404,'Create a company in this world first'],VEHICLE_NOT_FOUND:[404,'Vehicle not found in this company'],ALREADY_SERVICED:[409,'This vehicle is already at 100% condition'],PRICE_CHANGED:[409,'Condition or price changed; request a fresh quote'],INSUFFICIENT_FUNDS:[409,'Insufficient company funds'],REQUEST_CONFLICT:[409,'Service request conflicts with an existing transaction']};const known=e.code==='P0001'?errors[e.message]:null;return known?send(known[0],{error:known[1]}):send(503,{error:'Service result unavailable. Retry the same confirmation safely.'})}
 }
 if(req.method==='POST'&&pathname==='/operations/sale'){
 if(!allowed||req.headers['content-type']!=='application/json')return send(403,{error:'Local frontend only'});
 try{
 let body='';for await(const chunk of req){body+=chunk;if(body.length>4096)return send(413,{error:'Request too large'})}
 let data;try{data=JSON.parse(body)}catch{return send(400,{error:'Invalid JSON'})}
 const {world_id,fleet_id,expected_condition,expected_price,request_id}=data??{};
 if(!['eu','na'].includes(world_id)||typeof fleet_id!=='string'||!/^(TR|TL)-[1-9][0-9]{0,17}$/.test(fleet_id)||typeof expected_condition!=='number'||!Number.isFinite(expected_condition)||expected_condition<0||expected_condition>100||!Number.isSafeInteger(expected_price)||expected_price<0||typeof request_id!=='string'||!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(request_id))return send(400,{error:'Invalid sale details'});
 const {rows}=await pool.query('SELECT tractopia.sell_vehicle($1,$2,$3,$4,$5) AS sale',[world_id,fleet_id,expected_condition,expected_price,request_id]);
 return send(rows[0].sale.replayed?200:201,{sale:rows[0].sale});
 }catch(e){const errors={INVALID_REQUEST:[400,'Invalid sale details'],COMPANY_NOT_FOUND:[404,'Create a company in this world first'],VEHICLE_NOT_FOUND:[404,'Vehicle not found in this company'],ALREADY_SOLD:[409,'This vehicle has already been sold'],PURCHASE_NOT_FOUND:[409,'Original purchase record is unavailable'],PRICE_CHANGED:[409,'Condition or price changed; request a fresh quote'],REQUEST_CONFLICT:[409,'Sale request conflicts with an existing transaction']};const known=e.code==='P0001'?errors[e.message]:null;return known?send(known[0],{error:known[1]}):send(503,{error:'Sale result unavailable. Retry the same confirmation safely.'})}
 }
 if(req.method!=='GET')return send(405,{error:'Method not allowed'});
 try{
 if(pathname==='/map'){const result=await worldMap(pool,url.searchParams.get('world'));return result?send(200,result):send(400,{error:'Invalid world'});}
 if(pathname==='/routing/reviewed'){
 const result=await reviewedCatalogue(pool,url.searchParams.get('world'));return result?send(200,result):send(400,{error:'Invalid world'});
 }
 if(pathname==='/routing/reviewed/route'){
 const q=url.searchParams,result=await reviewedRoute(pool,q.get('world'),q.get('from'),q.get('to'));return send(result.status==='invalid'?400:200,result);
 }
 if(pathname==='/routing/pilot'){
 const result=pilotCatalogue(url.searchParams.get('world'));return result?send(200,result):send(400,{error:'Invalid world'});
 }
 if(pathname==='/routing/pilot/route'){
 const world=url.searchParams.get('world'),from=url.searchParams.get('from'),to=url.searchParams.get('to');
 if(!from||!to||from.length>80||to.length>80)return send(400,{error:'Choose two different cities in this pilot world.'});
 const result=pilotRoute(world,from,to);return send(result.status==='invalid'?400:200,result);
 }
 if(pathname.startsWith('/readiness/')){
 const q=url.searchParams,world=q.get('world');if(!['eu','na'].includes(world))return send(400,{error:'Invalid world'});
 if(pathname==='/readiness/cargo'){
 const term=q.get('q')?.trim();if(!term||term.length<2||term.length>80)return send(400,{error:'Enter 2–80 search characters'});
 const {rows}=await pool.query('SELECT * FROM tractopia.readiness_cargo_search($1,$2)',[world,term]);return send(200,{cargo:rows});
 }
 if(pathname==='/readiness/check'){
 const mode=q.get('mode'),truck=q.get('truck'),trailer=q.get('trailer'),cargo=q.get('cargo'),form=q.get('form'),mass=q.get('mass'),size=q.get('size'),unit=q.get('unit'),container=q.get('container');
 const code=x=>typeof x==='string'&&/^[a-z][a-z0-9-]{0,159}$/.test(x);
 const quantity=x=>x!==null&&x.trim()!==''&&Number.isFinite(Number(x))&&Number(x)>0&&Number(x)<=10000;
 if(!['rigid','own-semi','customer-semi','own-drawbar'].includes(mode)||!/^TR-[1-9][0-9]{0,17}$/.test(truck??'')||!code(cargo)||!code(form)||!quantity(mass)||!quantity(size)||!['m3','m','slots','vehicles','animals'].includes(unit)||(container!==null&&!['20','40'].includes(container))||(mode==='rigid'?trailer!==null:mode==='customer-semi'?!code(trailer):!/^TL-[1-9][0-9]{0,17}$/.test(trailer??'')))return send(400,{error:'Invalid readiness details'});
 const {rows}=await pool.query('SELECT tractopia.transport_readiness($1,$2,$3,$4,$5,$6,$7,$8,$9,$10) AS result',[world,mode,truck,trailer,cargo,form,Number(mass),Number(size),unit,container===null?null:Number(container)]);return send(200,{result:rows[0].result});
 }
 return send(404,{error:'Not found'});
 }
 if(pathname.startsWith('/operations/')){
 const world=url.searchParams.get('world');if(!['eu','na'].includes(world))return send(400,{error:'Invalid world'});
 if(pathname==='/operations/fuel-estimate'){
 const cls=url.searchParams.get('class'),kmRaw=url.searchParams.get('km'),loadRaw=url.searchParams.get('load_pct'),km=Number(kmRaw),load=Number(loadRaw);
 if(!['light-rigid','medium-rigid','heavy-rigid','standard-tractor','long-distance-tractor','heavy-duty-tractor'].includes(cls)||kmRaw===null||!kmRaw.trim()||loadRaw===null||!loadRaw.trim()||!Number.isFinite(km)||km<0||km>100000||!Number.isFinite(load)||load<0||load>100)return send(400,{error:'Invalid fuel estimate details'});
 const {rows}=await pool.query('SELECT tractopia.fuel_cost_estimate($1,$2,$3,$4) AS estimate',[world,cls,km,load]);return send(200,{estimate:rows[0].estimate});
 }
 if(pathname==='/operations/maintenance-quote'){
 const fleet=url.searchParams.get('fleet_id');if(!fleet||!/^(TR|TL)-[1-9][0-9]{0,17}$/.test(fleet))return send(400,{error:'Invalid fleet ID'});
 const {rows}=await pool.query('SELECT tractopia.vehicle_maintenance_quote($1,$2) AS quote',[world,fleet]);return rows[0].quote?send(200,{quote:rows[0].quote}):send(404,{error:'Vehicle not found in this company'});
 }
 if(pathname==='/operations/sale-quote'){
 const fleet=url.searchParams.get('fleet_id');if(!fleet||!/^(TR|TL)-[1-9][0-9]{0,17}$/.test(fleet))return send(400,{error:'Invalid fleet ID'});
 const {rows}=await pool.query('SELECT tractopia.vehicle_sale_quote($1,$2) AS quote',[world,fleet]);return rows[0].quote?send(200,{quote:rows[0].quote}):send(404,{error:'Sale quote unavailable for this vehicle'});
 }
 return send(404,{error:'Not found'});
 }
 if(pathname.startsWith('/acquisition/')){
 const world=url.searchParams.get('world');if(!['eu','na'].includes(world))return send(400,{error:'Invalid world'});
 if(pathname==='/acquisition/market'){
 const kind=url.searchParams.get('kind'),grade=url.searchParams.get('grade');if(!['truck','trailer'].includes(kind)||!['new','excellent','good','fair'].includes(grade))return send(400,{error:'Invalid market'});
 const {rows}=await pool.query('SELECT * FROM tractopia.vehicle_market($1,$2,$3) ORDER BY manufacturer,model_name,category,body_type,model_code',[world,kind,grade]);return send(200,{offers:rows});
 }
 if(pathname==='/acquisition/summary'){
 const {rows}=await pool.query('SELECT tractopia.company_acquisition_summary($1) AS summary',[world]);return send(200,{summary:rows[0].summary});
 }
 if(pathname==='/acquisition/fleet'){const {rows}=await pool.query('SELECT * FROM tractopia.company_vehicle_fleet($1) ORDER BY fleet_id',[world]);return send(200,{fleet:rows})}
 if(pathname==='/acquisition/transactions'){const {rows}=await pool.query('SELECT * FROM tractopia.company_vehicle_transactions($1)',[world]);return send(200,{transactions:rows})}
 return send(404,{error:'Not found'});
 }
 if(pathname==='/companies'){const {rows}=await pool.query("SELECT id,world_id,name,headquarters FROM tractopia.companies WHERE owner_id=(SELECT id FROM tractopia.players WHERE username='local-admin') ORDER BY world_id");return send(200,{companies:rows})}
 if(pathname==='/clock-status'){await pool.query('SELECT 1 FROM tractopia.realtime_worlds LIMIT 1');return send(200,{lastSuccess:new Date().toISOString(),lastError:null,mode:'realtime'})}
 if(pathname==='/profile'){const {rows}=await pool.query("SELECT id,username,role FROM tractopia.players WHERE username='local-admin'");return send(200,{profile:rows[0]??null})}
 if(pathname==='/health'){await pool.query('SELECT 1');return send(200,{status:'healthy',database:'connected'})}
 if(pathname==='/worlds'){const {rows}=await pool.query(`SELECT id,name,currency,to_char(game_time AT TIME ZONE 'UTC','YYYY-MM-DD HH24:MI:SS') AS game_time,false AS paused,1 AS speed FROM tractopia.realtime_worlds ORDER BY id`);return send(200,{worlds:rows})}
 return send(404,{error:'Not found'});
 }catch{send(503,{status:'unavailable',error:'Database connection or query failed'})}
});
server.listen(8095,'127.0.0.1',()=>console.log('Tractopia API: http://127.0.0.1:8095'));


