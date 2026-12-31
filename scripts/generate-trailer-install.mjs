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
const files=['0046_trailer_foundation','0047_trailer_catalogue','0048_trailer_compatibility','0049_trailer_cargo_review'];
const tests=['0048_trailers_regression','0049_trailer_cargo_review'];
const testBody=tests.map(n=>body('database/tests/'+n+'.sql','ROLLBACK')).join('\n');
const out="-- Generated local-only atomic installer. Do not edit; use generator.\nBEGIN;\nDO $$ BEGIN IF current_database()<>'tractopia_dev' OR (inet_server_addr() IS NOT NULL AND inet_server_addr() NOT IN ('127.0.0.1'::inet,'::1'::inet)) THEN RAISE EXCEPTION 'Local Tractopia database required'; END IF; END $$;\n"+files.map(n=>'-- '+n+'\n'+body('database/migrations/'+n+'.sql','COMMIT')).join('\n\n')+'\nSAVEPOINT trailer_regression;\n'+testBody+'\nROLLBACK TO SAVEPOINT trailer_regression;\nCOMMIT;\nSELECT world_id,count(*) AS models FROM tractopia.trailer_models GROUP BY world_id ORDER BY world_id;\n';
const filename=path.join(root,'database/install/car-0065-local.sql');
if(process.argv.includes('--check')){if(fs.readFileSync(filename,'utf8')!==out)throw Error('Installer out of date');}else fs.writeFileSync(filename,out);
const upgrade=out.slice(0,out.indexOf('-- 0046_trailer_foundation'))+'-- 0049_trailer_cargo_review\n'+body('database/migrations/0049_trailer_cargo_review.sql','COMMIT')+'\nSAVEPOINT trailer_regression;\n'+testBody+'\nROLLBACK TO SAVEPOINT trailer_regression;\nCOMMIT;\n';
const upgradeFile=path.join(root,'database/install/car-0065-review-upgrade-local.sql');
if(process.argv.includes('--check')){if(fs.readFileSync(upgradeFile,'utf8')!==upgrade)throw Error('Upgrade out of date');}else fs.writeFileSync(upgradeFile,upgrade);
console.log('PASS: atomic local installer and upgrade match migrations and regression');
