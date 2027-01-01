"""One bounded retry of already cached regions against current exact covered anchors."""
import json,pathlib,collections
from actual_catalogue import normalize,verify_pack
from recover_access import recover
r=pathlib.Path('geo00833');base=pathlib.Path('geo00832/final');cat,_=normalize(json.load(open('restore/Tractopia-city-full.json')))
cities={(w['world'],c['id']):c for w in cat['worlds'] for c in w['cities']}
covered=collections.defaultdict(lambda:collections.defaultdict(set))
def include(p):
 for c in p['corridors']:
  for side,point in [('from',0),('to',-1)]:covered[p['world']][c[side+'_city_id']].add((c[side+'_road_node'],tuple(c['display_points'][point])))
for f in sorted(base.glob('*-actual-corridors.json')):include(json.load(f.open()))
review=[]
for s in json.load(open(base/'source-plan.json'))['sources']:
 if not s['source_previously_prepared'] or s['source_id'] not in {'hessen','berkshire','buckinghamshire','leicestershire','staffordshire','worcestershire','saskatchewan','us/wyoming','us/north-dakota'}:continue
 stem=s['source_id'].replace('/','-');f=r/'prior-graphs'/(stem+'-candidates.json')
 if not f.exists():continue
 g=json.load(f.open())
 assert g['status']=='candidate-only' and g['world']==s['world'] and g['source']['url']==s['source_url']
 targets=[cid for cid in s['city_ids'] if cid not in covered[s['world']] and cities[(s['world'],cid)]['country']==g['country']]
 seeds={cid:[{'node':n,'coordinate':list(xy)} for n,xy in sorted(ps)] for cid,ps in covered[s['world']].items()}
 p=recover(g,cat,targets,seeds);verify_pack(g,p)
 if p['corridors']:
  name='geo33-recover-cache-'+stem+'-candidates'
  (r/'prebuilt'/(name+'-actual-corridors.json')).write_text(json.dumps(p,separators=(',',':'),ensure_ascii=False))
  (r/'graphs'/(name+'.json')).symlink_to(f.resolve());include(p)
 x={'world':s['world'],'source_id':s['source_id'],'targets':len(targets),'linked':p['access_recovery']['newly_linked_targets'],'directions':len(p['corridors'])};review.append(x);print(x,flush=True)
(r/'cached-target-review.json').write_text(json.dumps(review,indent=2))
