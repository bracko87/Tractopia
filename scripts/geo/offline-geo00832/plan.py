import json,pathlib,subprocess,re,concurrent.futures
from actual_catalogue import normalize
from batch_selection import select_batches
r=pathlib.Path('geo00832');p=json.load(open('geo00831/final/source-plan.json'));cat,_=normalize(json.load(open('restore/Tractopia-city-full.json')))
choices={'eu':{'zachodniopomorskie','latvia','bosnia-herzegovina','schleswig-holstein','somerset','staffordshire','berkshire','lincolnshire','nottinghamshire','cheshire','buckinghamshire','gloucestershire','leicestershire','south-yorkshire','worcestershire','islas-baleares','haute-normandie','mecklenburg-vorpommern','jihomoravsky'},'na':{'manitoba','saskatchewan','us/north-dakota','us/wyoming','us/west-virginia','north-admreg','interior-admreg','kootenay-admreg','newfoundland-and-labrador'}}
groups=[s for s in p['sources'] if not s['source_previously_prepared'] and s['source_id'] in choices[s['world']]]
def probe(g):
 url=g['source_url'];assert url.startswith('https://download.geofabrik.de/') and url.endswith('-latest.osm.pbf')
 c=subprocess.run(['curl','-fsIL','--max-time','25',url],capture_output=True,text=True);h={};status=''
 for line in c.stdout.splitlines():
  if line.startswith('HTTP/'):status=line;h={}
  elif ':' in line:
   k,v=line.split(':',1);h[k.lower()]=v.strip()
 l=h.get('content-length','');ok=c.returncode==0 and re.match(r'HTTP/\S+ 200(?: |$)',status) and l.isdigit() and int(l)>0
 return {'world':g['world'],'source_id':g['source_id'],'target_cities':g['pending_cities'],'url':url,'bytes':int(l) if ok else None,'http_status':status,'etag':h.get('etag'),'last_modified':h.get('last-modified'),'probe_status':'complete' if ok else 'held'}
with concurrent.futures.ThreadPoolExecutor(max_workers=10) as ex:probes=list(ex.map(probe,groups))
(r/'sources/size-probes.json').write_text(json.dumps(probes,indent=2))
for x in probes:print(x['world'],x['source_id'],x['target_cities'],x['bytes'],flush=True)
rows=[[x['world'],x['source_id'],str(x['target_cities']),str(x['bytes'] or ''),x['url']] for x in probes]
m=select_batches(cat,{'sources':groups},rows,460*1024**2,8,135*1024**2)
(r/'manifest.json').write_text(json.dumps(m,indent=2));print('Selected',[(x['world'],x['source_id'],x['target_cities'],x['source_bytes']) for x in m['selected']],flush=True)
