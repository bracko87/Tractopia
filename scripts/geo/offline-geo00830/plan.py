import json,pathlib,subprocess,re,concurrent.futures,sys
from actual_catalogue import normalize
from batch_selection import select_batches
r=pathlib.Path('geo00830');p=json.load(open('geo00827/source-plan.json'));cat,_=normalize(json.load(open('restore/Tractopia-city-full.json')))
choices={'eu':{'opolskie','lubuskie','kujawsko-pomorskie','mazowieckie','zachodniopomorskie','schleswig-holstein','latvia','slovenia'},'na':{'us/kentucky','us/idaho','us/north-dakota','us/wyoming','us/west-virginia','us/wisconsin','saskatchewan','manitoba','island-admreg'}}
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
with concurrent.futures.ThreadPoolExecutor(max_workers=8) as ex:probes=list(ex.map(probe,groups))
(r/'sources/size-probes.json').write_text(json.dumps(probes,indent=2))
for x in probes:print(x['world'],x['source_id'],x['target_cities'],x['bytes'],flush=True)
# Prioritize Polish neighbouring extracts and choose compact NA extracts by coverage per byte.
selected=[];MiB=1024**2
by={(x['world'],x['source_id']):x for x in groups}
for x in probes:
 if x['world']=='eu' and x['source_id'] in {'opolskie','lubuskie','kujawsko-pomorskie'} and x['bytes'] and x['bytes']<=220*MiB:
  g=by[(x['world'],x['source_id'])];m=select_batches(cat,{'sources':[g]},[[x['world'],x['source_id'],str(x['target_cities']),str(x['bytes']),x['url']]],220*MiB,1,220*MiB)
  selected.extend(m['selected'])
rows=[[x['world'],x['source_id'],str(x['target_cities']),str(x['bytes'] or ''),x['url']] for x in probes if x['world']=='na']
m=select_batches(cat,{'sources':[g for g in groups if g['world']=='na']},rows,650*MiB,3,300*MiB);selected+=m['selected']
(r/'manifest.json').write_text(json.dumps({'status':'private-offline-batch','selected':selected,'na_held':m['held'],'total_source_bytes':sum(x['source_bytes'] for x in selected)},indent=2))
print('Selected',[(x['world'],x['source_id'],x['target_cities'],x['source_bytes']) for x in selected],flush=True)
