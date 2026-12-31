import fs from 'node:fs';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
const root=path.resolve(path.dirname(fileURLToPath(import.meta.url)),'..');
function body(name,end){
 const src=fs.readFileSync(path.join(root,name),'utf8').trim();
 const start=src.indexOf('BEGIN;');
 if(start<0||!src.endsWith(end+';'))throw Error('Unexpected transaction wrapper: '+name);
 return src.slice(start+6,-(end.length+1)).trim();
}
const files=['0050_truck_foundation','0051_truck_catalogue','0052_truck_compatibility'];
const out="-- Generated local-only atomic installer. Do not edit; use generator.\nBEGIN;\n"+files.map(n=>'-- '+n+'\n'+body('database/migrations/'+n+'.sql','COMMIT')).join('\n\n')+'\nSAVEPOINT truck_regression;\n'+body('database/tests/0052_truck_regression.sql','ROLLBACK')+'\nROLLBACK TO SAVEPOINT truck_regression;\nCOMMIT;\nSELECT world_id,count(*) AS configurations FROM tractopia.truck_models GROUP BY world_id ORDER BY world_id;\n';
const dest=path.join(root,'database/install/car-0066-local.sql');
if(process.argv.includes('--check')){if(fs.readFileSync(dest,'utf8')!==out)throw Error('Truck installer out of date');}else fs.writeFileSync(dest,out);
console.log('PASS truck installer matches migrations and regression');
