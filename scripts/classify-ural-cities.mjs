import {Pool} from 'pg';
import {readFile,writeFile,mkdtemp,rm} from 'node:fs/promises';
import {join} from 'node:path';
import {homedir,tmpdir} from 'node:os';
import {execFileSync} from 'node:child_process';
import {createHash} from 'node:crypto';
const archive=join(homedir(),'Tractopia-GeoArchive');
const url='https://raw.githubusercontent.com/sashatrubetskoy/asia_europe_border/master/asia_europe_border.geojson';
const res=await fetch(url,{signal:AbortSignal.timeout(60000)});if(!res.ok)throw Error('Boundary HTTP '+res.status);
const bytes=Buffer.from(await res.arrayBuffer()),hash=createHash('sha256').update(bytes).digest('hex');
await writeFile(join(archive,hash+'-asia_europe_border.geojson'),bytes);
const geo=JSON.parse(bytes.toString('utf8'));
const lines=geo.features.flatMap(f=>f.geometry.type==='LineString'?[f.geometry.coordinates]:f.geometry.type==='MultiLineString'?f.geometry.coordinates:[]);
if(!lines.length)throw Error('No boundary lines');
function classify(lon,lat){
 const crossings=[];
 for(const line of lines)for(let i=1;i<line.length;i++){
 const [x,y]=line[i-1],[u,v]=line[i];
 if((y<=lat&&lat<v)||(v<=lat&&lat<y)){
 const cross=x+(u-x)*(lat-y)/(v-y);
 if(cross>45&&cross<75)crossings.push(cross);
 }}
 if(!crossings.length)throw Error('No Ural crossing at '+lat);
 const unique=[...new Set(crossings.map(x=>x.toFixed(7)))].map(Number);
 const nearest=Math.min(...unique.map(x=>Math.abs(x-lon)));
 return {side:nearest<0.03?'review':unique.filter(x=>x>lon).length%2?'west':'east',crossings:unique};
}
for(const [name,x,y,expected] of [['Perm',56.25017,58.01046,'west'],['Ufa',55.96779,54.74306,'west'],['Zlatoust',59.65471,55.17182,'west'],['Miass',60.10756,55.04552,'east'],['Yekaterinburg',60.61529,56.85733,'east'],['Pervouralsk',59.94361,56.90528,'west']]){
 const actual=classify(x,y).side;if(actual!==expected)throw Error('Control failed: '+name+' '+actual+' expected '+expected);
}
const pool=new Pool({host:'127.0.0.1',port:5432,database:'tractopia_dev',user:process.env.GEO_PGUSER||'postgres',password:process.env.GEO_PGPASSWORD});
const db=await pool.connect();let temp;
try{
 await db.query('BEGIN READ ONLY');
 const b=(await db.query("SELECT id,sha256 FROM tractopia.geo_import_batches WHERE filename='cities500.zip' AND sha256='9c3148d706e2d65b255df552b3a7e8124ffa5bd98b779a4f6c0f9ad96178a7fa'")).rows[0];if(!b)throw Error('Missing original batch');
 const zip=join(archive,b.sha256+'-cities500.zip');if(createHash('sha256').update(await readFile(zip)).digest('hex')!==b.sha256)throw Error('City archive checksum mismatch');
 temp=await mkdtemp(join(tmpdir(),'tractopia-ural-'));execFileSync('tar.exe',['-xf',zip,'-C',temp,'cities500.txt']);
 const rows=(await readFile(join(temp,'cities500.txt'),'utf8')).split(/\r?\n/).filter(Boolean).map(x=>x.split('\t'));
 const regions=new Set(['08','13','34','55','71','90']);
 const result={source:url,attribution:'Alexandr Trubetskoy, https://sashamaps.net/resources/europe-asia-boundary/',sha256:hash,west:[],east:[],review:[]};
 for(const r of rows){if(r[8]!=='RU'||r[6]!=='P'||!regions.has(r[10])||(Number(r[14])<20000&&r[7]!=='PPLC'))continue;
 const c=classify(Number(r[5]),Number(r[4]));result[c.side].push({id:r[0],name:r[1],lat:r[4],lon:r[5],crossings:c.crossings});}
 if(result.west.length+result.east.length+result.review.length!==112)throw Error('Unexpected candidate count');
 await db.query('ROLLBACK');
 await writeFile(join(archive,'ural-classification-'+hash+'.json'),JSON.stringify(result,null,2));
 console.log(JSON.stringify({...result,counts:{west:result.west.length,east:result.east.length,review:result.review.length}},null,2));
}finally{if(temp)await rm(temp,{recursive:true,force:true});db.release();await pool.end();}
