import http from 'node:http';
import pg from 'pg';
const pool=new pg.Pool({host:'127.0.0.1',port:5432,database:'tractopia_dev',user:process.env.PGUSER,password:process.env.PGPASSWORD,connectionTimeoutMillis:3000});
const cities={eu:['Hamburg, Germany','Berlin, Germany','Rotterdam, Netherlands','Paris, France','London, United Kingdom','Stockholm, Sweden','Belgrade, Serbia','Warsaw, Poland','Milan, Italy','Madrid, Spain','Dublin, Ireland'],na:['Chicago, USA','Detroit, USA','Dallas, USA','Los Angeles, USA','New York, USA','Toronto, Canada','Montreal, Canada','Vancouver, Canada','Monterrey, Mexico']};
let tickRunning=false;
let clockStatus={lastSuccess:null,lastError:null};
async function processClockTick(){
 if(tickRunning)return;
 tickRunning=true;
 try{await pool.query('SELECT tractopia.process_clocks()');clockStatus={lastSuccess:new Date().toISOString(),lastError:null}}
 catch(err){clockStatus={...clockStatus,lastError:'Clock processing failed'};console.error('Clock processing failed:',err.code??'unknown')}
 finally{tickRunning=false}
}
const server=http.createServer(async(req,res)=>{
 const origin=req.headers.origin;
 if(origin==='http://localhost:5173'||origin==='http://127.0.0.1:5173')res.setHeader('Access-Control-Allow-Origin',origin);
 res.setHeader('Content-Type','application/json');
 res.setHeader('Cache-Control','no-store');
 const send=(status,data)=>{res.statusCode=status;res.end(JSON.stringify(data))};
 const pathname=new URL(req.url,'http://127.0.0.1:8095').pathname;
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
 if(req.method!=='GET')return send(405,{error:'Method not allowed'});
 try{
 if(pathname==='/companies'){const {rows}=await pool.query("SELECT id,world_id,name,headquarters FROM tractopia.companies WHERE owner_id=(SELECT id FROM tractopia.players WHERE username='local-admin') ORDER BY world_id");return send(200,{companies:rows})}
 if(pathname==='/clock-status')return send(200,clockStatus);
 if(pathname==='/profile'){const {rows}=await pool.query("SELECT id,username,role FROM tractopia.players WHERE username='local-admin'");return send(200,{profile:rows[0]??null})}
 if(pathname==='/health'){await pool.query('SELECT 1');return send(200,{status:'healthy',database:'connected'})}
 if(pathname==='/worlds'){const {rows}=await pool.query(`SELECT w.id,w.name,w.currency,to_char(c.game_time, 'YYYY-MM-DD HH24:MI:SS') AS game_time,c.paused,c.speed,c.last_tick_at FROM tractopia.worlds w JOIN tractopia.game_clocks c ON c.world_id=w.id ORDER BY w.id`);return send(200,{worlds:rows})}
 return send(404,{error:'Not found'});
 }catch{send(503,{status:'unavailable',error:'Database connection or query failed'})}
});
server.listen(8095,'127.0.0.1',()=>console.log('Tractopia API: http://127.0.0.1:8095'));

const clockTimer=setInterval(processClockTick,5000);
void processClockTick();
