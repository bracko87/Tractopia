import fs from 'node:fs';
import path from 'node:path';
import {fileURLToPath} from 'node:url';
const root=path.resolve(path.dirname(fileURLToPath(import.meta.url)),'..');
function body(name,end){const src=fs.readFileSync(path.join(root,name),'utf8').trim();if(!src.startsWith('BEGIN;')||!src.endsWith(end+';'))throw Error('Unexpected transaction wrapper: '+name);return src.slice(6,-(end.length+1)).trim()}
const out='-- Generated local-only atomic installer. Do not edit; use generator.\nBEGIN;\n'+body('database/migrations/0053_vehicle_acquisition.sql','COMMIT')+'\nSAVEPOINT acquisition_regression;\n'+body('database/tests/0053_vehicle_acquisition.sql','ROLLBACK')+'\nROLLBACK TO SAVEPOINT acquisition_regression;\nCOMMIT;\n';
const dest=path.join(root,'database/install/car-0067-local.sql');
if(process.argv.includes('--check')){if(fs.readFileSync(dest,'utf8')!==out)throw Error('Installer out of date')}else fs.writeFileSync(dest,out);
console.log('PASS acquisition installer matches migration and regression');
