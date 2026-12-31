import pg from 'pg';
const world=process.argv[2];
if(!['eu','na'].includes(world)||!process.env.PGUSER){console.error('Usage: node --env-file=.env.local scripts/geo-export-cities.mjs eu|na (local API role)');process.exit(1)}
const pool=new pg.Pool({host:'127.0.0.1',port:Number(process.env.PGPORT||5432),database:'tractopia_dev',user:process.env.PGUSER,password:process.env.PGPASSWORD,connectionTimeoutMillis:3000});
try{
 const {rows:[r]}=await pool.query("SELECT current_database() db,inet_server_addr() IN ('127.0.0.1'::inet,'::1'::inet) local");
 if(r.db!=='tractopia_dev'||!r.local)throw Error('Local Tractopia only');
 const {rows}=await pool.query('SELECT * FROM tractopia.world_map_cities($1)',[world]);
 if(rows.length>50000)throw Error('City export exceeds local preview limit; partition the catalogue');
 console.log(JSON.stringify({version:1,world,cities:rows},null,2));
}catch(e){console.error(e.message);process.exitCode=1}finally{await pool.end()}
