import json,pathlib
r=pathlib.Path('geo00839');p=r/'target-review.json';initial=json.load(p.open());(r/'initial-target-review.json').write_text(json.dumps(initial,indent=2))
results={x['region']:x for x in initial}
for f in sorted(r.glob('*target-review.json')):
 if f.name in ['target-review.json','initial-target-review.json','cached-target-review.json']:continue
 for x in json.load(f.open()):results[x['region']]=x
manifest=json.load(open(r/'manifest.json'))
for x in manifest['selected']:
 n=x['file_stem']
 if n not in results:results[n]={'region':n,'world':x['world'],'status':'held','reason':'not completed during this bounded batch'}
p.write_text(json.dumps([results[x['file_stem']] for x in manifest['selected']],indent=2))
print('Combined source results',[(n,x['status']) for n,x in results.items()])
