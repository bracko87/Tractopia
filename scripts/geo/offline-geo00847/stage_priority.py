"""Prepare a single verified high-priority source beside the serial queue."""
import json,pathlib,subprocess,sys,os,collections,hashlib
from actual_catalogue import normalize
from batch_selection import label_for
r=pathlib.Path('geo00847');s=next(x for x in json.load(open(r/'fresh-manifest.json')) if x['source_id']=='oberbayern')
raw=r/'raw-cache'/'oberbayern.osm.pbf';rec=json.load(open(r/'sources'/'oberbayern-receipt.json'));assert raw.stat().st_size==rec['received_bytes'] and hashlib.file_digest(raw.open('rb'),'sha256').hexdigest()==rec['sha256']
cat,_=normalize(json.load(open('geo00844/restore/Tractopia-city-full.json')));cities={c['id']:c for x in cat['worlds'] if x['world']==s['world'] for c in x['cities']};co=collections.Counter(cities[cid]['country'] for cid in s['city_ids']).most_common(1)[0][0];cs=[cities[cid] for cid in s['city_ids'] if cities[cid]['country']==co];xs=[c['lon'] for c in cs];ys=[c['lat'] for c in cs];b=[max(-180,min(xs)-.65),max(-90,min(ys)-.65),min(180,max(xs)+.65),min(90,max(ys)+.65)]
gp=r/'graphs'/'oberbayern-candidates.json';assert not gp.exists()
cmd=[sys.executable,str(r/'scripts/prepare_osm.py'),'--source',str(raw),'--source-url',s['source_url'],'--world',s['world'],'--country',co,'--region',label_for(co,s['source_id'],s['source_url']),'--catalogue',str(r/(s['world']+'-catalogue.json')),'--major-secondary','--source-plan-batch','--road-ref-index','--road-ref-feature-filter','--bounds',*map(str,b),'--out',str(gp)]
subprocess.run(cmd,check=True,env={**os.environ,'TMPDIR':str(r/'raw-cache')})
