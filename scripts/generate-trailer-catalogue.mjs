import fs from 'node:fs';
import {fileURLToPath} from 'node:url';
import path from 'node:path';
const root=path.resolve(path.dirname(fileURLToPath(import.meta.url)),'..');
// Regional counts, base payload tonnes, capacity, price. All values are game balancing.
const groups=[
 ['curtainsider',15,5,25,21,90,95,26000,30000,['Schmitz Cargobull','Krone','Kögel'],['Utility','Great Dane','Wabash']],
 ['dry-van',12,22,24,21,90,105,28000,30000,['Krone','Schmitz Cargobull','Lamberet'],['Wabash','Great Dane','Hyundai Translead','Utility']],
 ['refrigerated',15,18,23,20,85,95,48000,55000,['Schmitz Cargobull','Krone','Lamberet','Chereau'],['Utility','Great Dane','Wabash']],
 ['flatbed',12,18,26,22,13,15,23000,27000,['Kögel','Krone','Dennison'],['Fontaine','MAC','Transcraft','Reitnouer']],
 ['drop-deck',8,12,30,22,12,14,38000,40000,['Broshuis','Faymonville','Montracon','MAX Trailer'],['Fontaine','Trail King','Doonan']],
 ['low-loader',8,10,45,45,10,10,75000,85000,['Nooteboom','Faymonville','Goldhofer'],['Talbert','Trail King','XL Specialized']],
 ['container-chassis',12,12,26,22,2,2,20000,23000,['D-TEC','Krone','Kögel','Broshuis'],['Cheetah','Dorsey','CIMC']],
 ['tipper',15,12,26,22,28,30,32000,36000,['MEILLER','Benalu','Carnehl','Schwarzmüller','STAS'],['MAC','East','Travis']],
 ['liquid-tanker',12,12,25,23,32,32,55000,60000,['Feldbinder','Magyar','LAG','Willig','Van Hool','Schrader'],['Heil','Polar','Brenner']],
 ['silo',8,8,25,23,40,40,50000,55000,['Feldbinder','Spitzer'],['Heil','Polar','MAC']],
 ['walking-floor',6,5,25,22,85,90,42000,48000,['Knapen','STAS','Kraker'],['MAC','East']],
 ['logging',6,6,28,25,12,13,30000,35000,['DOLL','Schwarzmüller'],['Pitts','Peerless']],
 ['livestock',6,5,20,20,40,45,48000,52000,['Pezzaioli','Finkl'],['Wilson','Merritt']],
 ['car-transporter',8,4,15,18,8,8,55000,65000,['Kässbohrer','Lohr'],['Cottrell','Miller']],
 ['drawbar',7,1,16,16,45,45,18000,22000,['Humbaur','Müller-Mitteltal'],['Pitts']]
];
const variants={'liquid-tanker':['fuel','food','chemical','water','bitumen','waste'],tipper:['construction','agriculture','scrap'],silo:['food','industrial'],'container-chassis':['iso-20','iso-40','flex']};
const quality=[['budget',.8,70,1.2],['standard',1,82,1],['premium',1.25,95,.8]];
const slug=s=>s.normalize('NFKD').replace(/\p{Diacritic}/gu,'').toLowerCase().replace(/[^a-z0-9]+/g,'-').replace(/^-|-$/g,'');
const q=s=>typeof s==='number'?String(s):"'"+s.replaceAll("'","''")+"'";
const models=[];
for(const [cat,ne,nn,pe,pn,ce,cn,ve,vn,be,bn] of groups){
 for(const [world,n,p,c,v,brands] of [['eu',ne,pe,ce,ve,be],['na',nn,pn,cn,vn,bn]]){
  for(let i=0;i<n;i++){
   const sub=(variants[cat]||['standard'])[i%(variants[cat]?.length||1)];
   const [tier,mult,dur,mnt]=quality[(Math.floor(i/(variants[cat]?.length||1))+i)%3];
   let brand=brands[i%brands.length]; const size=['compact','regular','large'][Math.floor(i/brands.length)%3];
   const offset=size==='compact'?-1:size==='large'?1:0;
   let payload=p+offset*(cat==='low-loader'?5:1);
   let capacity=c;
   if(cat==='container-chassis')capacity=sub==='iso-20'?1:2; // nominal TEU slots, contract fit checked separately
   else if(cat==='livestock')capacity=c+offset*5; // cattle-equivalent game units
   else if(['flatbed','drop-deck','low-loader','logging','car-transporter'].includes(cat))capacity=c+offset;
   else capacity=c+offset*5;
   if(cat==='tipper')capacity=sub==='agriculture'?50+offset*5:sub==='scrap'?45+offset*5:28+offset*3;
   const code=world+'-'+cat+'-'+String(i+1).padStart(2,'0');
   // Carry forward selected previously researched family/type names as catalogue references.
   const references={
    'eu-drop-deck-01':['Broshuis','E-2190/27',2000],
    'eu-drop-deck-02':['Faymonville','STN-3A',2000],
    'eu-drop-deck-04':['MAX Trailer','MAX100',2012],
    'eu-drop-deck-08':['MAX Trailer','MAX100',2012],
    'eu-low-loader-01':['Nooteboom','EURO',2000],
    'eu-low-loader-02':['Faymonville','STBZ-5V',2000],
    'eu-low-loader-03':['Goldhofer','STZ-VH4',2000],
    'eu-container-chassis-01':['Krone','SZC 18',2000],
    'eu-container-chassis-03':['D-TEC','Flexitrailer',2000],
    'eu-container-chassis-06':['Broshuis','MFCC',2000],
    'eu-tipper-01':['MEILLER','MHKS 41/3-S',2000],
    'eu-tipper-04':['Carnehl','CHKS/STH',2000],
    'eu-tipper-05':['STAS','O-38/3 FAK',2000],
   };
   const ref=references[code];
   if(ref)brand=ref[0];
   const name=(ref?ref[1]:cat.replaceAll('-',' '))+' / '+sub+' / '+size+' / '+tier+' '+String(i+1).padStart(2,'0');
   // Synthetic launch-year balancing, not verified historical factory dates. Known later brand held back.
   const year=ref?ref[2]:brand==='MAX Trailer'?2012:2000;
   models.push([code,world,cat,sub,brand,name,tier,payload,capacity,Math.round(v*mult*(1+offset*.05)/100)*100,dur,mnt,year,ref?'documented-family':'gameplay-configuration']);
  }
 }
}
for(const world of ['eu','na'])if(models.filter(r=>r[1]===world).length!==150)throw Error('Regional count');
if(new Set(models.map(r=>r[0])).size!==300)throw Error('Duplicate code');
if(new Set(models.map(r=>[r[1],r[4],r[5]].join('|'))).size!==300)throw Error('Duplicate model');
const sql='-- Generated by scripts/generate-trailer-catalogue.mjs; gameplay configurations, not factory specs.\nBEGIN;\nDO $$ BEGIN IF current_database()<>\'tractopia_dev\' THEN RAISE EXCEPTION \'Local only\'; END IF; END $$;\nINSERT INTO tractopia.trailer_models(code,world_id,category_code,subtype,manufacturer,model_name,quality,payload_t,capacity,purchase_price,durability,maintenance_factor,available_from_year,identity_kind) VALUES\n'+models.map(r=>'('+r.map(q).join(',')+')').join(',\n')+';\nDO $$ BEGIN IF (SELECT count(*) FROM tractopia.trailer_models)<>300 OR (SELECT count(*) FROM tractopia.trailer_models WHERE world_id=\'eu\')<>150 OR (SELECT count(*) FROM tractopia.trailer_models WHERE world_id=\'na\')<>150 THEN RAISE EXCEPTION \'Trailer allocation mismatch\'; END IF; END $$;\nINSERT INTO tractopia.schema_migrations(version) VALUES (\'0047_trailer_catalogue\');\nCOMMIT;\n';
const target=path.join(root,'database/migrations/0047_trailer_catalogue.sql');
if(process.argv.includes('--check')){if(fs.readFileSync(target,'utf8')!==sql)throw Error('Generated SQL mismatch');}else fs.writeFileSync(target,sql);
console.log('PASS: 300 unique gameplay configurations; 150 EU + 150 NA');
