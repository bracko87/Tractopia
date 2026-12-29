import fs from 'node:fs';
import path from 'node:path';
const dir='database/migrations';
const sectors=['agriculture','food','mining','energy','construction','automotive','industrial','consumer','paper','medical','waste','logistics'];
const read=n=>fs.readFileSync(path.join(dir,n),'utf8');
const items=new Map(), forms=new Set();
for(const [i,s] of sectors.entries()){
 for(const m of read(String(19+i).padStart(4,'0')+'_cargo_'+s+'.sql').matchAll(/^\('([^']+)','([^']+)','((?:[^']|'')+)'\)/gm)){if(items.has(m[1]))throw Error('Duplicate item '+m[1]);items.set(m[1],[m[2],m[3].replaceAll("''","'")]);}
 for(const m of read(String(32+i).padStart(4,'0')+'_cargo_forms_'+s+'.sql').matchAll(/^\('([^']+)','([^']+)'\)[,]?$/gm)){const k=m[1]+'|'+m[2];if(forms.has(k))throw Error('Duplicate mapping '+k);forms.add(k);}
}
if(items.size!==3110||forms.size!==7424)throw Error('Baseline mismatch');
for(const f of ['0044_cargo_forms_semantic_corrections.sql','0045_cargo_forms_semantic_corrections_part2.sql']){
 const src=read(f);
 for(const [table,add] of [['removals',false],['additions',true]]){
 const part=src.split('INSERT INTO '+table+' VALUES')[1].split(';')[0];
 for(const m of part.matchAll(/\('([^']+)','([^']+)'\)/g)){const k=m[1]+'|'+m[2];if(add===forms.has(k))throw Error('Invalid correction '+k);if(add)forms.add(k);else forms.delete(k);}
 }
}
if(forms.size!==7480||new Set([...forms].map(k=>k.split('|')[0])).size!==3110)throw Error('Final source mismatch');
const q=s=>"'"+s.replaceAll("'","''")+"'";
const rows=a=>a.map(r=>'('+r.map(q).join(',')+')').join(',\n');
const out=`BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY;
DO $$ BEGIN
IF (SELECT count(*) FROM tractopia.cargo_sectors)<>12 OR (SELECT count(*) FROM tractopia.cargo_categories)<>70 OR (SELECT count(*) FROM tractopia.cargo_subcategories)<>338 OR (SELECT count(*) FROM tractopia.cargo_items)<>3110 OR (SELECT count(*) FROM tractopia.cargo_transport_forms)<>20 OR (SELECT count(*) FROM tractopia.cargo_item_transport_forms)<>7480 THEN RAISE EXCEPTION 'Catalogue counts mismatch'; END IF;
IF EXISTS(WITH expected(code,subcategory,name) AS (VALUES
${rows([...items].map(([k,v])=>[k,...v]))}
), actual AS (SELECT code,subcategory_code,name FROM tractopia.cargo_items)
SELECT * FROM ((SELECT * FROM expected EXCEPT SELECT * FROM actual) UNION ALL (SELECT * FROM actual EXCEPT SELECT * FROM expected)) d) THEN RAISE EXCEPTION 'Cargo definitions differ'; END IF;
IF EXISTS(WITH expected(code,form) AS (VALUES
${rows([...forms].map(k=>k.split('|')))}
), actual AS (SELECT i.code,m.transport_form_code FROM tractopia.cargo_item_transport_forms m JOIN tractopia.cargo_items i ON i.id=m.cargo_item_id)
SELECT * FROM ((SELECT * FROM expected EXCEPT SELECT * FROM actual) UNION ALL (SELECT * FROM actual EXCEPT SELECT * FROM expected)) d) THEN RAISE EXCEPTION 'Exact mapping mismatch'; END IF;
IF EXISTS(SELECT 1 FROM tractopia.cargo_items i LEFT JOIN tractopia.cargo_item_transport_forms m ON m.cargo_item_id=i.id WHERE m.cargo_item_id IS NULL) OR EXISTS(SELECT 1 FROM tractopia.cargo_item_transport_forms GROUP BY cargo_item_id,transport_form_code HAVING count(*)>1) THEN RAISE EXCEPTION 'Coverage or duplicate failure'; END IF;
IF EXISTS(SELECT 1 FROM tractopia.cargo_items i LEFT JOIN tractopia.cargo_subcategories s ON s.code=i.subcategory_code LEFT JOIN tractopia.cargo_categories c ON c.code=s.category_code LEFT JOIN tractopia.cargo_sectors t ON t.code=c.sector_code WHERE t.code IS NULL) OR EXISTS(SELECT 1 FROM tractopia.cargo_item_transport_forms m LEFT JOIN tractopia.cargo_items i ON i.id=m.cargo_item_id LEFT JOIN tractopia.cargo_transport_forms f ON f.code=m.transport_form_code WHERE i.id IS NULL OR f.code IS NULL) THEN RAISE EXCEPTION 'Orphan record'; END IF;
IF EXISTS(SELECT 1 FROM tractopia.cargo_items i JOIN tractopia.cargo_item_transport_forms m ON m.cargo_item_id=i.id WHERE i.subcategory_code='special-and-oversized-cargo-oversized-machinery' AND m.transport_form_code<>'oversized-units') THEN RAISE EXCEPTION 'Oversized machinery bypass'; END IF;
RAISE NOTICE 'PASS: CAR-005 final regression: 3110 exact cargo definitions, 20 forms, 7480 exact assignments, hierarchy and coverage verified';
END $$;
ROLLBACK;
`;
fs.mkdirSync('database/tests',{recursive:true});
fs.writeFileSync('database/tests/0046_cargo_forms_final_regression.generated.sql',out);
console.log('PASS: source reconstruction: 3110 products, 7480 assignments; generated read-only SQL');
