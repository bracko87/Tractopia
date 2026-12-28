import {Pool} from 'pg';
import {readFile,mkdtemp,rm} from 'node:fs/promises';
import {createHash} from 'node:crypto';
import {join} from 'node:path';
import {homedir,tmpdir} from 'node:os';
import {execFileSync} from 'node:child_process';
const hash='9c3148d706e2d65b255df552b3a7e8124ffa5bd98b779a4f6c0f9ad96178a7fa';
const zip=join(homedir(),'Tractopia-GeoArchive',hash+'-cities500.zip');
if(createHash('sha256').update(await readFile(zip)).digest('hex')!==hash)throw Error('Archive checksum mismatch');
const temp=await mkdtemp(join(tmpdir(),'tractopia-na-'));
let rows;
try{execFileSync('tar.exe',['-xf',zip,'-C',temp,'cities500.txt']);rows=(await readFile(join(temp,'cities500.txt'),'utf8')).split(/\r?\n/).filter(Boolean).map(x=>x.split('\t'));}finally{await rm(temp,{recursive:true,force:true});}
const pool=new Pool({host:'127.0.0.1',port:5432,database:'tractopia_dev',user:process.env.GEO_PGUSER||'postgres',password:process.env.GEO_PGPASSWORD});
const db=await pool.connect();
try{
 await db.query('BEGIN');
 const batch=(await db.query("SELECT id FROM tractopia.geo_import_batches WHERE filename='cities500.zip' AND sha256=$1",[hash])).rows[0];if(!batch)throw Error('Missing source batch');
 const countries=new Map((await db.query("SELECT id,iso2 FROM tractopia.countries WHERE world_id='na'")).rows.map(x=>[x.iso2,x.id]));
 const regions=new Map((await db.query("SELECT r.id,r.country_id,r.source_code FROM tractopia.regions r JOIN tractopia.countries c ON c.id=r.country_id WHERE c.world_id='na' AND r.coverage_status='included'")).rows.map(x=>[x.source_code,x]));
 const mx=new Set(['02','26','06','07','19','28']);
 const us=new Set('AL AK AZ AR CA CO CT DE DC FL GA ID IL IN IA KS KY LA ME MD MA MI MN MS MO MT NE NV NH NJ NM NY NC ND OH OK OR PA RI SC SD TN TX UT VT VA WA WV WI WY'.split(' '));
 const ca=new Set('01 02 03 04 05 07 08 09 10 11 12 13 14'.split(' '));
 if(countries.size!==3||regions.size!==69)throw Error('Unexpected North American region foundation '+regions.size);
 for(const [country,codes] of [['US',us],['CA',ca],['MX',mx]])for(const code of codes)if(!regions.has(country+'.'+code))throw Error('Missing approved region '+country+'.'+code);
 const report={selected:0,excluded:0,inserted:0,existing:0,invalid:0,unmatched:0,byCountry:{},byRegion:{},issues:[]};
 const issue=async(id,message)=>{report.issues.push({id,message});await db.query('INSERT INTO tractopia.geo_validation_issues(batch_id,source_record_id,issue) SELECT $1,$2,$3 WHERE NOT EXISTS(SELECT 1 FROM tractopia.geo_validation_issues WHERE batch_id=$1 AND source_record_id=$2 AND issue=$3)',[batch.id,id,message]);};
 for(const r of rows){
 if(!countries.has(r[8])||r[6]!=='P'||(Number(r[14])<20000&&r[7]!=='PPLC'))continue;
 const codes=r[8]==='US'?us:r[8]==='CA'?ca:mx;
 if(!codes.has(r[10])){report.excluded++;continue;}
 report.selected++;
 const key=r[8]+'.'+r[10],region=regions.get(key);
 if(!region||region.country_id!==countries.get(r[8])){report.unmatched++;await issue(r[0],'Administrative region unmatched: '+key);continue;}
 if(r.length!==19||!/^\d+$/.test(r[0])||!r[1]||!r[4]||!r[5]||!Number.isFinite(Number(r[4]))||Math.abs(Number(r[4]))>90||!Number.isFinite(Number(r[5]))||Math.abs(Number(r[5]))>180||!/^\d+$/.test(r[14])||!r[17]){report.invalid++;await issue(r[0],'Invalid required city source fields');continue;}
 try{new Intl.DateTimeFormat('en',{timeZone:r[17]});}catch{report.invalid++;await issue(r[0],'Invalid timezone');continue;}
 const q=await db.query('INSERT INTO tractopia.cities(geonames_id,country_id,region_id,name,latitude,longitude,population,elevation_m,timezone,source_modified_at,source_batch_id) VALUES($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11) ON CONFLICT(geonames_id) DO NOTHING',[r[0],region.country_id,region.id,r[1],r[4],r[5],r[14],r[15]||null,r[17],r[18],batch.id]);
 report.inserted+=q.rowCount;report.existing+=1-q.rowCount;report.byCountry[r[8]]=(report.byCountry[r[8]]||0)+1;report.byRegion[key]=(report.byRegion[key]||0)+1;
 }
 if(report.inserted+report.existing<100||Object.keys(report.byCountry).length!==3||report.selected!==report.inserted+report.existing+report.invalid+report.unmatched)throw Error('Unexpected import totals');
 const totals=(await db.query('SELECT c.world_id,count(*)::int AS cities FROM tractopia.cities ci JOIN tractopia.countries c ON c.id=ci.country_id GROUP BY c.world_id ORDER BY c.world_id')).rows;
 if(totals.find(x=>x.world_id==='eu')?.cities!==6325)throw Error('European baseline changed');
 await db.query('COMMIT');console.log(JSON.stringify({...report,totals,sourceSha256:hash},null,2));
}catch(e){await db.query('ROLLBACK');throw e;}finally{db.release();await pool.end();}
