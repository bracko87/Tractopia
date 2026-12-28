import {Pool} from 'pg';
import {readFile,mkdtemp,rm} from 'node:fs/promises';
import {join} from 'node:path';
import {homedir,tmpdir} from 'node:os';
import {execFileSync} from 'node:child_process';
import {createHash} from 'node:crypto';
const dir=join(homedir(),'Tractopia-GeoArchive');
const hash='c9d56b1291522573fbb8b0baa1a39cecfd192eda8f5e51650b24f562d13688e6';
const cityHash='9c3148d706e2d65b255df552b3a7e8124ffa5bd98b779a4f6c0f9ad96178a7fa';
const sha=b=>createHash('sha256').update(b).digest('hex');
const geo=await readFile(join(dir,hash+'-asia_europe_border.geojson'));
if(sha(geo)!==hash)throw Error('Boundary checksum mismatch');
const report=JSON.parse(await readFile(join(dir,'ural-classification-'+hash+'.json'),'utf8'));
const lines=JSON.parse(geo).features.flatMap(f=>f.geometry.type==='LineString'?[f.geometry.coordinates]:f.geometry.type==='MultiLineString'?f.geometry.coordinates:[]);
function side(lon,lat){const a=[];for(const l of lines)for(let i=1;i<l.length;i++){const [x,y]=l[i-1],[u,v]=l[i];if((y<=lat&&lat<v)||(v<=lat&&lat<y)){const c=x+(u-x)*(lat-y)/(v-y);if(c>45&&c<75)a.push(c.toFixed(7));}}const b=[...new Set(a)].map(Number);if(!b.length)throw Error('Missing crossing');return Math.min(...b.map(x=>Math.abs(x-lon)))<0.03?'review':b.filter(x=>x>lon).length%2?'west':'east';}
const decisions=new Map();
for(const k of ['west','east','review'])for(const r of report[k]){if(decisions.has(r.id)||side(Number(r.lon),Number(r.lat))!==k)throw Error('Classification mismatch '+r.id);decisions.set(r.id,{...r,side:k});}
if(decisions.size!==112||report.west.length!==66||report.east.length!==45||report.review.length!==1||report.review[0].id!=='532288')throw Error('Unexpected classification');
const maltese=new Map([['2562305','Port'],['2562501','Eastern'],['2562541','Northern'],['2562704','Northern'],['2563191','Eastern']]);
const east=new Set('03 04 05 11 15 20 29 30 31 32 40 44 53 54 59 63 64 75 78 79 87 89 91 92 93'.split(' '));
const boundary=new Set('08 13 34 55 71 90'.split(' '));
const zip=join(dir,cityHash+'-cities500.zip');if(sha(await readFile(zip))!==cityHash)throw Error('City checksum mismatch');
const pool=new Pool({host:'127.0.0.1',port:5432,database:'tractopia_dev',user:process.env.GEO_PGUSER||'postgres',password:process.env.GEO_PGPASSWORD});
const db=await pool.connect();let temp;
try{
 await db.query('BEGIN');
 const b=(await db.query('SELECT id FROM tractopia.geo_import_batches WHERE sha256=$1 AND filename=$2',[cityHash,'cities500.zip'])).rows[0];if(!b)throw Error('Missing city batch');
 temp=await mkdtemp(join(tmpdir(),'tractopia-exceptions-'));execFileSync('tar.exe',['-xf',zip,'-C',temp,'cities500.txt']);
 const rows=(await readFile(join(temp,'cities500.txt'),'utf8')).split(/\r?\n/).filter(Boolean).map(x=>x.split('\t'));
 const regions=(await db.query("SELECT r.id,r.country_id,r.source_code,r.name,c.iso2 FROM tractopia.regions r JOIN tractopia.countries c ON c.id=r.country_id WHERE c.iso2 IN ('RU','MT')")).rows;
 const mt=regions.filter(r=>r.iso2==='MT');console.log('Malta regions:',mt);
 const counts={russian:0,malta:0,excluded:0,inserted:0,existing:0};
 for(const r of rows){
 let region,reason;
 if(r[8]==='RU'&&r[6]==='P'&&(Number(r[14])>=20000||r[7]==='PPLC')){
 const d=decisions.get(r[0]);if(d){if(d.lat!==r[4]||d.lon!==r[5]||!boundary.has(r[10]))throw Error('Source mismatch '+r[0]);}
 if(east.has(r[10])||d?.side==='east'){counts.excluded++;await db.query("UPDATE tractopia.geo_validation_issues SET resolved_at=now() WHERE batch_id=$1 AND source_record_id=$2 AND issue='Russian geographical boundary review required' AND resolved_at IS NULL",[b.id,r[0]]);continue;}
 if(!d)continue;
 region=regions.find(x=>x.source_code==='RU.'+r[10]);counts.russian++;reason='Russian geographical boundary review required';
 }else if(r[8]==='MT'&&maltese.has(r[0])){
 const target=maltese.get(r[0]).toLowerCase();const matches=mt.filter(x=>x.name.toLowerCase().includes(target));if(matches.length!==1)throw Error('Cannot uniquely map '+r[1]+' to '+target);region=matches[0];counts.malta++;
 }else continue;
 if(!region||r.length!==19||!r[1]||!r[4]||!r[5]||Math.abs(Number(r[4]))>90||Math.abs(Number(r[5]))>180||!/^\d+$/.test(r[14]))throw Error('Invalid '+r[0]);
 new Intl.DateTimeFormat('en',{timeZone:r[17]});
 const q=await db.query('INSERT INTO tractopia.cities(geonames_id,country_id,region_id,name,latitude,longitude,population,elevation_m,timezone,source_modified_at,source_batch_id) VALUES($1,$2,$3,$4,$5,$6,$7,$8,$9,$10,$11) ON CONFLICT(geonames_id) DO NOTHING',[r[0],region.country_id,region.id,r[1],r[4],r[5],r[14],r[15]||null,r[17],r[18],b.id]);
 counts.inserted+=q.rowCount;counts.existing+=1-q.rowCount;
 await db.query('UPDATE tractopia.geo_validation_issues SET resolved_at=now() WHERE batch_id=$1 AND source_record_id=$2 AND resolved_at IS NULL',[b.id,r[0]]);
 }
 if(counts.russian!==67||counts.malta!==5||counts.excluded!==209)throw Error('Unexpected totals '+JSON.stringify(counts));
 for(const r of regions.filter(x=>x.iso2==='RU'))await db.query('UPDATE tractopia.regions SET coverage_status=$1 WHERE id=$2',[east.has(r.source_code.slice(3))?'excluded':boundary.has(r.source_code.slice(3))?'partial':'included',r.id]);
 const total=(await db.query("SELECT count(*)::int AS n FROM tractopia.cities ci JOIN tractopia.countries c ON c.id=ci.country_id WHERE c.world_id='eu'")).rows[0].n;
 if(total!==6325)throw Error('Unexpected European total '+total);
 await db.query('COMMIT');console.log(JSON.stringify({...counts,total,boundarySha256:hash,attribution:report.attribution},null,2));
}catch(e){await db.query('ROLLBACK');throw e;}finally{if(temp)await rm(temp,{recursive:true,force:true});db.release();await pool.end();}
