import {Pool} from 'pg';
import {readdir,readFile,mkdtemp,rm} from 'node:fs/promises';
import {join} from 'node:path';
import {homedir,tmpdir} from 'node:os';
import {execFileSync} from 'node:child_process';
import {createHash} from 'node:crypto';
const pool=new Pool({host:'127.0.0.1',port:5432,database:'tractopia_dev',user:process.env.GEO_PGUSER||'postgres',password:process.env.GEO_PGPASSWORD});
const db=await pool.connect();
let temp;
try{
 await db.query('BEGIN READ ONLY');
 const batches=(await db.query("SELECT DISTINCT b.id,b.sha256 FROM tractopia.geo_import_batches b JOIN tractopia.geo_validation_issues i ON i.batch_id=b.id WHERE b.filename='cities500.zip' AND i.resolved_at IS NULL")).rows;
 if(batches.length!==1)throw Error('Expected exactly one unresolved city source batch');
 const b=batches[0],zip=join(homedir(),'Tractopia-GeoArchive',b.sha256+'-cities500.zip');
 if(createHash('sha256').update(await readFile(zip)).digest('hex')!==b.sha256)throw Error('Archive checksum mismatch');
 temp=await mkdtemp(join(tmpdir(),'tractopia-review-'));
 execFileSync('tar.exe',['-xf',zip,'-C',temp,'cities500.txt']);
 const rows=new Map((await readFile(join(temp,'cities500.txt'),'utf8')).split(/\r?\n/).filter(Boolean).map(x=>{const r=x.split('\t');return [r[0],r]}));
 const issues=(await db.query('SELECT source_record_id,issue FROM tractopia.geo_validation_issues WHERE batch_id=$1 AND resolved_at IS NULL ORDER BY source_record_id',[b.id])).rows;
 const unmatched=[],russian={};
 for(const i of issues){const r=rows.get(i.source_record_id);if(!r)throw Error('Missing archived record '+i.source_record_id);
 const city={id:r[0],name:r[1],latitude:r[4],longitude:r[5],country:r[8],region:r[10],population:r[14]};
 if(r[8]==='RU'){const a=russian[r[10]]??={count:0,minLongitude:180,maxLongitude:-180};a.count++;a.minLongitude=Math.min(a.minLongitude,Number(r[5]));a.maxLongitude=Math.max(a.maxLongitude,Number(r[5]));}else unmatched.push({...city,issue:i.issue});}
 const regions=(await db.query("SELECT r.source_code,r.name FROM tractopia.regions r JOIN tractopia.countries c ON c.id=r.country_id WHERE c.iso2='RU' ORDER BY r.source_code")).rows;
 await db.query('ROLLBACK');
 console.log(JSON.stringify({unmatched,russianRegions:regions.map(r=>({...r,...(russian[r.source_code.split('.')[1]]||{count:0})})),russianTotal:Object.values(russian).reduce((n,r)=>n+r.count,0)},null,2));
}finally{if(temp)await rm(temp,{recursive:true,force:true});db.release();await pool.end();}
