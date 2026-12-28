import {Pool} from 'pg';
import {mkdir,writeFile} from 'node:fs/promises';
import {join} from 'node:path';
import {homedir} from 'node:os';
import {createHash} from 'node:crypto';
const dir=join(homedir(),'Tractopia-GeoArchive');await mkdir(dir,{recursive:true});
const iso=(process.argv[2]||'DE').toUpperCase();if(!/^[A-Z]{2}$/.test(iso))throw Error('Invalid country');
const pool=new Pool({host:'127.0.0.1',port:5432,database:'tractopia_dev',user:process.env.GEO_PGUSER||'postgres',password:process.env.GEO_PGPASSWORD});
let cities;
try{await pool.query('SELECT 1');cities=(await pool.query("SELECT ci.id,ci.name,ci.latitude,ci.longitude FROM tractopia.cities ci JOIN tractopia.countries c ON c.id=ci.country_id WHERE c.world_id='eu' AND c.iso2=$1",[iso])).rows;}finally{await pool.end();}
if(!cities.length)throw Error('No existing cities for '+iso);
const query=`SELECT DISTINCT ?item ?itemLabel ?type ?typeLabel ?coord ?place WHERE {
 ?country wdt:P297 "${iso}".
 VALUES ?root { wd:Q83405 wd:Q820477 wd:Q15079663 wd:Q44782 }
 ?item wdt:P17 ?country; wdt:P31 ?type; wdt:P625 ?coord.
 ?type wdt:P279* ?root.
 OPTIONAL { ?item wdt:P131 ?place. }
 SERVICE wikibase:label { bd:serviceParam wikibase:language "en". }
} ORDER BY ?item LIMIT 500`;
const endpoint='https://query.wikidata.org/sparql';
const response=await fetch(endpoint+'?'+new URLSearchParams({query,format:'json'}),{headers:{'User-Agent':'TractopiaGeographyPilot/1.0 (https://github.com/bracko87/Tractopia)','Accept':'application/sparql-results+json'},signal:AbortSignal.timeout(90000)});
if(!response.ok)throw Error('Wikidata HTTP '+response.status+'; stop and retry later');
const raw=Buffer.from(await response.arrayBuffer());const hash=createHash('sha256').update(raw).digest('hex');
await writeFile(join(dir,hash+'-wikidata-'+iso+'.json'),raw);
const rows=JSON.parse(raw).results.bindings;
function distance(a,b,c,d){const rad=Math.PI/180;const h=Math.sin((c-a)*rad/2)**2+Math.cos(a*rad)*Math.cos(c*rad)*Math.sin((d-b)*rad/2)**2;return 6371*2*Math.asin(Math.sqrt(Math.min(1,h)));}
const candidates=new Map();let invalid=0;
for(const r of rows){const id=r.item.value.split('/').pop();const m=/^Point\(([-\d.]+) ([-\d.]+)\)$/.exec(r.coord.value);if(!m){invalid++;continue;}const lon=Number(m[1]),lat=Number(m[2]);if(!Number.isFinite(lat)||!Number.isFinite(lon)||Math.abs(lat)>90||Math.abs(lon)>180){invalid++;continue;}
 const nearest=cities.map(c=>({id:c.id,name:c.name,km:distance(lat,lon,Number(c.latitude),Number(c.longitude))})).sort((a,b)=>a.km-b.km).slice(0,3);
 const item=candidates.get(id)||{id,name:r.itemLabel.value,source:r.item.value,coordinates:[],types:[],administrativePlaces:[]};
 if(!item.coordinates.some(c=>c.lat===lat&&c.lon===lon))item.coordinates.push({lat,lon,nearest:nearest.map(c=>({...c,km:Math.round(c.km*100)/100}))});
 if(!item.types.some(t=>t.id===r.type.value))item.types.push({id:r.type.value,label:r.typeLabel.value});
 if(r.place&&!item.administrativePlaces.includes(r.place.value))item.administrativePlaces.push(r.place.value);
 candidates.set(id,item);
}
const items=[...candidates.values()];const report={country:iso,endpoint,query,license:'CC0',retrievedAt:new Date().toISOString(),sha256:hash,rawRows:rows.length,possiblyTruncated:rows.length===500,uniqueFacilities:items.length,invalid,within10km:items.filter(i=>i.coordinates.some(c=>c.nearest[0].km<=10)).length,items};
const path=join(dir,hash+'-industrial-discovery-'+iso+'.json');await writeFile(path,JSON.stringify(report,null,2));
const {items:ignored,...summary}=report;console.log(JSON.stringify({...summary,reportPath:path,sample:items.slice(0,10)},null,2));
if(!items.length)throw Error('No candidates; review query before expanding');
