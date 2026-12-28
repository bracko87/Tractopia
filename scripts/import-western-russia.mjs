import {Pool} from 'pg';
import {readFile,mkdtemp,rm} from 'node:fs/promises';
import {join} from 'node:path';
import {homedir,tmpdir} from 'node:os';
import {execFileSync} from 'node:child_process';
import {createHash} from 'node:crypto';
const west=new Set('01 06 07 09 10 12 16 17 19 21 22 23 24 25 27 28 33 37 38 41 42 43 45 46 47 48 49 50 51 52 56 57 60 61 62 65 66 67 68 69 70 72 73 76 77 80 81 83 84 85 86 88'.split(' '));
const boundary=new Set('08 13 34 55 71 90'.split(' '));
const east=new Set('03 04 05 11 15 20 29 30 31 32 40 44 53 54 59 63 64 75 78 79 87 89 91 92 93'.split(' '));
const pool=new Pool({host:'127.0.0.1',port:5432,database:'tractopia_dev',user:process.env.GEO_PGUSER||'postgres',password:process.env.GEO_PGPASSWORD});
const db=await pool.connect();let temp;
try{
 await db.query('BEGIN');
 const b=(await db.query("SELECT id,sha256 FROM tractopia.geo_import_batches WHERE filename='cities500.zip' AND sha256='9c3148d706e2d65b255df552b3a7e8124ffa5bd98b779a4f6c0f9ad96178a7fa'")).rows[0];
 if(!b)throw Error('Original batch missing');
 const zip=join(homedir(),'Tractopia-GeoArchive',b.sha256+'-cities500.zip');
 if(createHash('sha256').update(await readFile(zip)).digest('hex')!==b.sha256)throw Error('Archive checksum mismatch');
 temp=await mkdtemp(join(tmpdir(),'tractopia-west-'));
 execFileSync('tar.exe',['-xf',zip,'-C',temp,'cities500.txt']);
 const rows=(await readFile(join(temp,'cities500.txt'),'utf8')).split(/\r?\n/).filter(Boolean).map(x=>x.split('\t'));
 const regions=new Map((await db.query("SELECT r.id,r.country_id,r.source_code FROM tractopia.regions r JOIN tractopia.countries c ON c.id=r.country_id WHERE c.iso2='RU'")).rows.map(r=>[r.source_code,r]));
 const report={selected:0,inserted:0,existing:0,boundary:[],excluded:0,unknown:[]};
 for(const r of rows){
 if(r[8]!=='RU'||r[6]!=='P'||(Number(r[14])<20000&&r[7]!=='PPLC'))continue;
 report.selected++;
 const code=r[10],region=regions.get('RU.'+code);
 if(!region||(!west.has(code)&&!east.has(code)&&!boundary.has(code))){report.unknown.push(r[0]);continue;}
 if(boundary.has(code)){report.boundary.push({id:r[0],name:r[1],lat:r[4],lon:r[5],region:code});continue;}
 if(east.has(code)){report.excluded++;continue;}
 if(r.length!==19||!/^\d+$/.test(r[0])||!r[1]||!r[4]||!r[5]||!Number.isFinite(Number(r[4]))||Math.abs(Number(r[4]))>90||!Number.isFinite(Number(r[5]))||Math.abs(Number(r[5]))>180||!/^\d+$/.test(r[14])||!r[17])throw Error('Invalid source record '+r[0]);
 new Intl.DateTimeFormat('en',{timeZone:r[17]});
 const result=await db.query('INSERT INTO tractopia.cities(geonames_id,country_id,region_id,name,latitude,longitude,population,elevation_m,timezone,source_modified_at,source_batch_id) VALUES($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11) ON CONFLICT(geonames_id) DO NOTHING',[r[0],region.country_id,region.id,r[1],r[4],r[5],r[14],r[15]||null,r[17],r[18],b.id]);
 report.inserted+=result.rowCount;report.existing+=1-result.rowCount;
 await db.query("UPDATE tractopia.geo_validation_issues SET resolved_at=now() WHERE batch_id=$1 AND source_record_id=$2 AND issue='Russian geographical boundary review required' AND resolved_at IS NULL",[b.id,r[0]]);
 }
 if(report.selected!==887||report.unknown.length)throw Error('Unexpected candidate coverage '+JSON.stringify(report.unknown));
 await db.query('COMMIT');console.log(JSON.stringify(report,null,2));
}catch(e){await db.query('ROLLBACK');throw e;}finally{if(temp)await rm(temp,{recursive:true,force:true});db.release();await pool.end();}
