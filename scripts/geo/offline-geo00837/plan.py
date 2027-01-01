"""Probe the largest pending source groups, keeping a fixed offline byte budget."""
import json,pathlib,subprocess,re,concurrent.futures,collections
from actual_catalogue import normalize
from batch_selection import label_for
from prepare_osm import region_allowed
r=pathlib.Path('geo00837');p=json.load(open('geo00836/final/source-plan.json'));cat,_=normalize(json.load(open('restore/Tractopia-city-full.json')))
cities={(w['world'],c['id']):c for w in cat['worlds'] for c in w['cities']}
priority={'ukraine','central-fed-district','ontario','quebec','austria','ireland-and-northern-ireland','rhone-alpes','croatia','aquitaine','brandenburg'}
groups=[s for s in p['sources'] if not s['source_previously_prepared'] and s['source_id'] in priority]
def probe(g):
 url=g['source_url'];assert url.startswith('https://download.geofabrik.de/') and url.endswith('-latest.osm.pbf')
 c=subprocess.run(['curl','-fsIL','--max-time','35',url],capture_output=True,text=True);h={};status=''
 for line in c.stdout.splitlines():
  if line.startswith('HTTP/'):status=line;h={}
  elif ':' in line:
   k,v=line.split(':',1);h[k.lower()]=v.strip()
 l=h.get('content-length','');ok=c.returncode==0 and re.match(r'HTTP/\S+ 200(?: |$)',status) and l.isdigit() and int(l)>0
 return {'world':g['world'],'source_id':g['source_id'],'target_cities':g['pending_cities'],'url':url,'bytes':int(l) if ok else None,'http_status':status,'etag':h.get('etag'),'last_modified':h.get('last-modified'),'probe_status':'complete' if ok else 'held'}
with concurrent.futures.ThreadPoolExecutor(max_workers=10) as ex:probes=list(ex.map(probe,groups))
(r/'sources/size-probes.json').write_text(json.dumps(probes,indent=2))
budget=4500*1024**2;left=budget;selected=[];held=[]
for g,x in zip(groups,probes):
 w=g['world'];sid=g['source_id'];size=x['bytes'];url=g['source_url'];by=collections.defaultdict(list)
 for cid in g['city_ids']:by[cities[(w,cid)]['country']].append(cities[(w,cid)])
 country,cs=max(by.items(),key=lambda z:len(z[1]));region=label_for(country,sid,url)
 xs=[c['lon'] for c in cs];ys=[c['lat'] for c in cs];bounds=[max(-180,min(xs)-.65),max(-90,min(ys)-.65),min(180,max(xs)+.65),min(90,max(ys)+.65)]
 if not size or size>1200*1024**2 or size>left or bounds[2]-bounds[0]>30 or bounds[3]-bounds[1]>20 or not region_allowed(w,country,region):
  held.append({'source_id':sid,'reason':'source-size-envelope-or-budget','pending_cities':len(cs),'bytes':size});continue
 selected.append({'world':w,'source_id':sid,'country':country,'region':region,'url':url,'source_bytes':size,'target_cities':len(cs),'other_country_targets_held':len(g['city_ids'])-len(cs),'bounds':bounds,'file_stem':sid.replace('/','-')});left-=size
m={'status':'offline-source-batch-only','budget_bytes':budget,'max_source_bytes':1200*1024**2,'selected_bytes':budget-left,'target_cities':sum(x['target_cities'] for x in selected),'selected':selected,'held':held}
(r/'manifest.json').write_text(json.dumps(m,indent=2));print(json.dumps(m,indent=2))
