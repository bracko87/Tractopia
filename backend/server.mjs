import http from 'node:http';
import pg from 'pg';
const pool=new pg.Pool({host:'127.0.0.1',port:5432,database:'tractopia_dev',user:process.env.PGUSER,password:process.env.PGPASSWORD,connectionTimeoutMillis:3000});
const server=http.createServer(async(req,res)=>{
 const origin=req.headers.origin;
 if(origin==='http://localhost:5173'||origin==='http://127.0.0.1:5173')res.setHeader('Access-Control-Allow-Origin',origin);
 res.setHeader('Content-Type','application/json');
 res.setHeader('Cache-Control','no-store');
 const send=(status,data)=>{res.statusCode=status;res.end(JSON.stringify(data))};
 const pathname=new URL(req.url,'http://127.0.0.1:8095').pathname;
 if(req.method!=='GET')return send(405,{error:'Method not allowed'});
 try{
 if(pathname==='/health'){await pool.query('SELECT 1');return send(200,{status:'healthy',database:'connected'})}
 if(pathname==='/worlds'){const {rows}=await pool.query(`SELECT w.id,w.name,w.currency,to_char(c.game_time, 'YYYY-MM-DD HH24:MI:SS') AS game_time,c.paused FROM tractopia.worlds w JOIN tractopia.game_clocks c ON c.world_id=w.id ORDER BY w.id`);return send(200,{worlds:rows})}
 return send(404,{error:'Not found'});
 }catch{send(503,{status:'unavailable',error:'Database connection or query failed'})}
});
server.listen(8095,'127.0.0.1',()=>console.log('Tractopia API: http://127.0.0.1:8095'));
