import fs from 'node:fs';
import {fileURLToPath} from 'node:url';
import path from 'node:path';
const root=path.resolve(path.dirname(fileURLToPath(import.meta.url)),'..');
const data=JSON.parse(fs.readFileSync(path.join(root,'database/reference/car-0066-truck-families.json')));
const q=v=>v===null?'NULL':typeof v==='number'?String(v):"'"+v.replaceAll("'","''")+"'";
const slug=s=>s.toLowerCase().replaceAll('+','-plus').replace(/[^a-z0-9]+/g,'-').replace(/^-|-$/g,'');
const tuple=a=>'('+a.map(q).join(',')+')';
// Body capacities are cubic metres, including flatbed usable load envelope; payloads are net cargo tonnes.
// Tractor payload = cargo capacity in combination, not truck GVW. Values are intentionally gameplay ratings.
const profiles={
 l:[['light-rigid','dry-box',3,20,null,'none',45000,78,1.05],['light-rigid','industrial-flatbed',3,12,null,'none',42000,80,1.05]],
 L:[['light-rigid','dry-box',4,24,null,'none',52000,80,1.0],['light-rigid','refrigerated',3,18,null,'none',65000,79,1.15],['light-rigid','industrial-flatbed',4,15,null,'none',48000,82,1.0]],
 M:[['medium-rigid','dry-box',6,40,null,'none',76000,83,1.0],['medium-rigid','refrigerated',5,33,null,'none',93000,82,1.12],['medium-rigid','industrial-flatbed',6,25,null,'none',71000,85,1.0]],
 H:[['heavy-rigid','dry-box',10,55,null,'none',114000,87,1.0],['heavy-rigid','refrigerated',9,46,null,'none',138000,85,1.12],['heavy-rigid','industrial-flatbed',12,35,null,'none',108000,88,1.05]],
 W:[['heavy-rigid','construction-tipper',12,12,null,'none',121000,90,1.12],['heavy-rigid','recycling-body',10,24,null,'none',136000,88,1.18]],
 S:[['standard-tractor','none',24,null,24,'semi',118000,87,1.0]],
 T:[['long-distance-tractor','none',26,null,26,'semi',145000,90,0.95],['long-distance-tractor','none',24,null,24,'semi',153000,92,0.95]],
 X:[['heavy-duty-tractor','none',45,null,45,'semi',185000,93,1.3],['heavy-duty-tractor','none',60,null,60,'semi',230000,95,1.48]]
};
const drawbar=new Set(['eu-man-tgm','eu-mercedes-benz-actros','eu-daf-xd','eu-volvo-fe','eu-renault-trucks-d-wide','eu-scania-p-series','eu-iveco-eurocargo']);
const premium=new Set(['Mercedes-Benz','Scania','Volvo','Kenworth','Peterbilt']);
const familyRows=[],modelRows=[],ids=new Set();
for(const f of data){
 const code=[f.world,slug(f.manufacturer),slug(f.model)].join('-');
 if(ids.has(code))throw Error('Duplicate '+code);ids.add(code);
 familyRows.push(tuple([code,f.world,f.manufacturer,f.model,f.production_status,f.available_from_year,f.market_source,f.year_status_source]));
 for(const p of f.profiles){
  if(!profiles[p])throw Error('Invalid profile '+p);
  for(const [index,row] of profiles[p].entries()){
   const [cls,body,payload,cap,tow,coupling,price,durability,maint]=row;
   // Only selected purpose-built heavy-haul families receive the 60t specialist rating.
   if(p==='X'&&payload===60&&!['Actros','Arocs','TGX','FH16','K','49X','114SD Plus','T880','HX','Granite'].includes(f.model)) continue;
   const key=code+'-'+cls+'-'+body+(body==='none'?'-'+payload:'');
   if(ids.has(key))throw Error('Duplicate '+key);ids.add(key);
   const costs=(f.world==='na'?1.09:1)*(premium.has(f.manufacturer)?1.07:1);
   const allowDrawbar=drawbar.has(code)&&cls==='heavy-rigid'&&body==='dry-box';
   modelRows.push(tuple([key,code,f.world,cls,body,payload,cap,allowDrawbar?12:tow,allowDrawbar?'drawbar':coupling,Math.round(price*costs/100)*100,Math.min(100,durability+(premium.has(f.manufacturer)?2:0)),maint]));
  }
 }
}
const out=`-- Generated from database/reference/car-0066-truck-families.json; do not edit.
BEGIN;
INSERT INTO tractopia.truck_families(code,world_id,manufacturer,model_name,production_status,available_from_year,market_source,year_status_source) VALUES
${familyRows.join(',\n')};
INSERT INTO tractopia.truck_models(code,family_code,world_id,truck_class,body_type,payload_t,capacity,trailer_payload_t,coupling,reference_price,durability,maintenance_factor) VALUES
${modelRows.join(',\n')};
INSERT INTO tractopia.schema_migrations(version) VALUES ('0051_truck_catalogue');
COMMIT;
`;
const dest=path.join(root,'database/migrations/0051_truck_catalogue.sql');
if(process.argv.includes('--check')){if(fs.readFileSync(dest,'utf8')!==out)throw Error('Truck catalogue out of date');}else fs.writeFileSync(dest,out);
console.log(familyRows.length+' real regional model families; '+modelRows.length+' game configurations');
