import {Pool} from 'pg';
import {mkdir,readFile,writeFile} from 'node:fs/promises';
import {createHash} from 'node:crypto';
import {join} from 'node:path';
import {homedir} from 'node:os';
const dir=join(homedir(),'Tractopia-GeoArchive');
await mkdir(dir,{recursive:true});
const files=['countryInfo.txt','admin1CodesASCII.txt'];
const inputs={};
for(const name of files){
 const url='https://download.geonames.org/export/dump/'+name;
 const res=await fetch(url,{signal:AbortSignal.timeout(120000)});
 if(!res.ok) throw Error(name+' HTTP '+res.status);
 const bytes=Buffer.from(await res.arrayBuffer());
 const hash=createHash('sha256').update(bytes).digest('hex');
 const path=join(dir,hash+'-'+name);
 await writeFile(path,bytes);
 inputs[name]={hash,rows:bytes.toString('utf8').split(/\r?\n/).filter(x=>x&&!x.startsWith('#')).map(x=>x.split('\t'))};
}
const pool=new Pool({host:'127.0.0.1',port:5432,database:'tractopia_dev',user:process.env.GEO_PGUSER||'postgres',password:process.env.GEO_PGPASSWORD});
const db=await pool.connect();
try{
 await db.query('BEGIN');
 const source=(await db.query("INSERT INTO tractopia.geo_sources(name,url,license) VALUES('GeoNames','https://www.geonames.org/','CC BY 4.0') ON CONFLICT(name) DO UPDATE SET name=excluded.name RETURNING id")).rows[0].id;
 for(const name of files){const f=inputs[name];f.batch=(await db.query('INSERT INTO tractopia.geo_import_batches(source_id,filename,sha256,retrieved_at) VALUES($1,$2,$3,now()) ON CONFLICT(source_id,sha256) DO UPDATE SET filename=excluded.filename RETURNING id',[source,name,f.hash])).rows[0].id;}
 const countries=(await db.query('SELECT id,iso2 FROM tractopia.countries')).rows;
 const lookup=new Map(countries.map(c=>[c.iso2,c.id]));
 let enriched=0,regions=0,review=0;
 for(const r of inputs['countryInfo.txt'].rows){
  if(!lookup.has(r[0]))continue;
  if(r.length<17)throw Error('Malformed country row '+r[0]);
  await db.query('UPDATE tractopia.countries SET iso3=COALESCE(iso3,$2),capital_name=COALESCE(capital_name,$3),area_km2=COALESCE(area_km2,$4),population=COALESCE(population,$5),national_currency=COALESCE(national_currency,$6),source_batch_id=COALESCE(source_batch_id,$7) WHERE id=$1',[lookup.get(r[0]),/^[A-Z]{3}$/.test(r[1])?r[1]:null,r[5]||null,Number(r[6])>0?r[6]:null,/^[0-9]+$/.test(r[7])?r[7]:null,/^[A-Z]{3}$/.test(r[10])?r[10]:null,inputs['countryInfo.txt'].batch]);enriched++;
 }
 const mexico=new Set(['Baja California','Sonora','Chihuahua','Coahuila','Nuevo León','Tamaulipas']);
 for(const r of inputs['admin1CodesASCII.txt'].rows){
  const [code,name,ascii,gid]=r;const iso=code.split('.')[0];
  if(!lookup.has(iso))continue;
  if(!name||!/^\d+$/.test(gid||''))throw Error('Malformed region '+code);
  if(iso==='US'&&!new Set('AK AL AR AZ CA CO CT DC DE FL GA IA ID IL IN KS KY LA MA MD ME MI MN MO MS MT NC ND NE NH NJ NM NV NY OH OK OR PA RI SC SD TN TX UT VA VT WA WI WV WY'.split(' ')).has(code.split('.')[1]))continue;
  if(iso==='MX'&&!mexico.has(name)&&!['Baja California','Sonora','Chihuahua','Coahuila','Nuevo Leon','Tamaulipas'].includes(ascii))continue;
  if(iso==='RU')review++;
  await db.query('INSERT INTO tractopia.regions(country_id,source_code,name,geonames_id,source_batch_id,coverage_status) VALUES($1,$2,$3,$4,$5,$6) ON CONFLICT(country_id,source_code) DO UPDATE SET geonames_id=COALESCE(tractopia.regions.geonames_id,excluded.geonames_id),source_batch_id=COALESCE(tractopia.regions.source_batch_id,excluded.source_batch_id),coverage_status=CASE WHEN tractopia.regions.coverage_status=\'pending_review\' AND excluded.coverage_status=\'included\' THEN excluded.coverage_status ELSE tractopia.regions.coverage_status END',[lookup.get(iso),code,name,gid,inputs['admin1CodesASCII.txt'].batch,iso==='RU'?'pending_review':'included']);regions++;
 }
 const counts=(await db.query("SELECT c.iso2,count(r.id)::int AS count FROM tractopia.countries c LEFT JOIN tractopia.regions r ON r.country_id=c.id GROUP BY c.iso2 ORDER BY c.iso2")).rows;
 for(const [iso,n] of Object.entries({DE:16,US:50,CA:13,MX:6,TR:81})){if(counts.find(c=>c.iso2===iso)?.count!==n)throw Error('Unexpected region count '+iso+': '+JSON.stringify(counts.find(c=>c.iso2===iso)));}
 await db.query('COMMIT');
 console.log(JSON.stringify({enriched,regionCandidates:regions,russianRegionsDeferred:review,counts,archive:dir},null,2));
}catch(e){await db.query('ROLLBACK');throw e;}finally{db.release();await pool.end();}
