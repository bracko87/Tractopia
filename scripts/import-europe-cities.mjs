import {Pool} from 'pg';
import {mkdir,readFile,writeFile,mkdtemp,rm} from 'node:fs/promises';
import {createHash} from 'node:crypto';
import {join} from 'node:path';
import {homedir,tmpdir} from 'node:os';
import {execFileSync} from 'node:child_process';
const archive=join(homedir(),'Tractopia-GeoArchive');
await mkdir(archive,{recursive:true});
const url='https://download.geonames.org/export/dump/cities500.zip';
const response=await fetch(url,{signal:AbortSignal.timeout(180000)});
if(!response.ok)throw Error('GeoNames HTTP '+response.status);
const bytes=Buffer.from(await response.arrayBuffer());
const hash=createHash('sha256').update(bytes).digest('hex');
const zip=join(archive,hash+'-cities500.zip');
await writeFile(zip,bytes);
const temp=await mkdtemp(join(tmpdir(),'tractopia-geo-'));
let rows;
try{
 execFileSync('tar.exe',['-xf',zip,'-C',temp,'cities500.txt'],{stdio:'inherit'});
 rows=(await readFile(join(temp,'cities500.txt'),'utf8')).split(/\r?\n/).filter(Boolean).map(x=>x.split('\t'));
}finally{await rm(temp,{recursive:true,force:true});}
const pool=new Pool({host:'127.0.0.1',port:5432,database:'tractopia_dev',user:process.env.GEO_PGUSER||'postgres',password:process.env.GEO_PGPASSWORD});
const db=await pool.connect();
try{
 await db.query('BEGIN');
 const source=(await db.query("SELECT id FROM tractopia.geo_sources WHERE name='GeoNames'")).rows[0].id;
 const batch=(await db.query('INSERT INTO tractopia.geo_import_batches(source_id,filename,sha256,retrieved_at) VALUES($1,$2,$3,now()) ON CONFLICT(source_id,sha256) DO UPDATE SET filename=excluded.filename RETURNING id',[source,'cities500.zip',hash])).rows[0].id;
 const countries=new Map((await db.query("SELECT id,iso2 FROM tractopia.countries WHERE world_id='eu'")).rows.map(x=>[x.iso2,x.id]));
 const regions=new Map((await db.query('SELECT id,country_id,source_code FROM tractopia.regions')).rows.map(x=>[x.source_code,x]));
 const report={selected:0,inserted:0,existing:0,russianDeferred:0,unmatched:0,invalid:0,byCountry:{}};
 const issue=async(id,message)=>{await db.query('INSERT INTO tractopia.geo_validation_issues(batch_id,source_record_id,issue) SELECT $1,$2,$3 WHERE NOT EXISTS(SELECT 1 FROM tractopia.geo_validation_issues WHERE batch_id=$1 AND source_record_id=$2 AND issue=$3)',[batch,id,message]);};
 for(const r of rows){
  if(!countries.has(r[8])||r[6]!=='P')continue;
  const pop=Number(r[14]);
  if(pop<20000&&r[7]!=='PPLC')continue;
  report.selected++;
  if(r[8]==='RU'){report.russianDeferred++;await issue(r[0],'Russian geographical boundary review required');continue;}
  const region=regions.get(r[8]+'.'+r[10])||(r[8]==='VA'?regions.get('VA.city-state'):undefined);
  if(!region||region.country_id!==countries.get(r[8])){report.unmatched++;await issue(r[0],'Administrative region unmatched: '+r[8]+'.'+r[10]);continue;}
  if(r.length!==19||!/^\d+$/.test(r[0])||!r[1]||!r[4]||!r[5]||!Number.isFinite(Number(r[4]))||Math.abs(Number(r[4]))>90||!Number.isFinite(Number(r[5]))||Math.abs(Number(r[5]))>180||!/^\d+$/.test(r[14])||!r[17]){report.invalid++;await issue(r[0],'Invalid required city source fields');continue;}
  try{new Intl.DateTimeFormat('en',{timeZone:r[17]});}catch{report.invalid++;await issue(r[0],'Invalid timezone');continue;}
  const result=await db.query('INSERT INTO tractopia.cities(geonames_id,country_id,region_id,name,latitude,longitude,population,elevation_m,timezone,source_modified_at,source_batch_id) VALUES($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11) ON CONFLICT(geonames_id) DO NOTHING',[r[0],countries.get(r[8]),region.id,r[1],r[4],r[5],r[14],r[15]||null,r[17],r[18],batch]);
  report.inserted+=result.rowCount;report.existing+=1-result.rowCount;
  report.byCountry[r[8]]=(report.byCountry[r[8]]||0)+1;
 }
 if(!report.selected||report.inserted+report.existing<100)throw Error('Unexpectedly small import');
 await db.query('COMMIT');
 console.log(JSON.stringify({...report,archive:zip},null,2));
}catch(e){await db.query('ROLLBACK');throw e;}finally{db.release();await pool.end();}
