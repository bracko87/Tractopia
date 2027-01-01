import json,pathlib,collections
from actual_catalogue import normalize,verify_pack
from recover_access import recover
r=pathlib.Path('geo00839');cat,_=normalize(json.load(open('restore/Tractopia-city-full.json')))
plans=json.load(open('geo00838/final/source-plan.json'))['sources']
covered=collections.defaultdict(lambda:collections.defaultdict(set))
def include(p):
 for c in p['corridors']:
  for side,point in [('from',0),('to',-1)]:covered[p['world']][c[side+'_city_id']].add((c[side+'_road_node'],tuple(c['display_points'][point])))
for f in pathlib.Path('geo00838/final').glob('*-actual-corridors.json'):include(json.load(f.open()))
# Existing graph-only retries, prioritizing regions with the most still-unconnected city records.
picked={'eu':0,'na':0};results=[]
for s in sorted(plans,key=lambda a:-a['pending_cities']):
 w=s['world'];n=s['source_id'].replace('/','-');gp=r/'prior-graphs'/(n+'-candidates.json')
 if not gp.exists() or n in ('ukraine','central-fed-district','ontario') or picked[w]>=5:continue
 g=json.load(gp.open());assert g['source']['url']==s['source_url'] and g['world']==w
 target=[cid for cid in s['city_ids'] if cid not in covered[w] and any(c['id']==cid and c['country']==g['country'] for z in cat['worlds'] if z['world']==w for c in z['cities'])]
 if not target:continue
 picked[w]+=1;linked=dirs=0
 for i in range(0,len(target),50):
  seed={cid:[{'node':node,'coordinate':list(xy)} for node,xy in sorted(ps)] for cid,ps in covered[w].items()}
  p=recover(g,cat,target[i:i+50],seed);verify_pack(g,p)
  if p['corridors']:
   stem=f'geo39-cache-{n}-{i//50+1}-candidates';(r/'graphs'/(stem+'.json')).symlink_to(gp.resolve());(r/'prebuilt'/(stem+'-actual-corridors.json')).write_text(json.dumps(p,separators=(',',':'),ensure_ascii=False));include(p)
  linked+=p['access_recovery']['newly_linked_targets'];dirs+=len(p['corridors'])
 x={'region':n,'world':w,'targeted':len(target),'linked':linked,'directions':dirs};results.append(x);(r/'cached-target-review.json').write_text(json.dumps(results,indent=2));print(x,flush=True)
