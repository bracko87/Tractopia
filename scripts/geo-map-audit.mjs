import pg from 'pg';
import {worldMap} from '../backend/world-map.mjs';
// Read-only audit, works with the restricted local API role.
const pool=new pg.Pool({host:'127.0.0.1',port:Number(process.env.PGPORT||5432),database:'tractopia_dev',user:process.env.PGUSER,password:process.env.PGPASSWORD,connectionTimeoutMillis:3000});
try{
 if(!process.env.PGUSER)throw Error('Set PGUSER or load .env.local');
 const {rows:[r]}=await pool.query("SELECT current_database() db,inet_server_addr() IN ('127.0.0.1'::inet,'::1'::inet) local");
 if(r.db!=='tractopia_dev'||!r.local)throw Error('Local Tractopia only');
 const report={};
 for(const w of ['eu','na']){
  const m=await worldMap(pool,w),connected=new Set(m.links.flatMap(e=>[e.from,e.to])),road=new Set(m.links.filter(e=>e.mode==='road').flatMap(e=>[e.from,e.to]));
  report[w]={...m.audit,country_codes:m.countries.map(c=>c.iso),isolated_sample:m.cities.filter(c=>!connected.has(c.id)).slice(0,20).map(c=>({id:c.id,name:c.name,country:c.country})),no_road_sample:m.cities.filter(c=>!road.has(c.id)).slice(0,20).map(c=>({id:c.id,name:c.name,country:c.country}))};
 }
 console.log(JSON.stringify({mode:'read-only local catalogue audit',worlds:report},null,2));
}catch(e){console.error(e.message);process.exitCode=1}finally{await pool.end()}
