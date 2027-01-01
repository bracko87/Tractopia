"""Replay completed source graphs and recover remaining target cities in bounded subgroups."""
import pathlib,json,collections,time
from actual_catalogue import normalize,verify_pack
from connect_catalogue import connect
from recover_access import recover,MAX_TARGETS
r=pathlib.Path('geo00837');cat,_=normalize(json.load(open('restore/Tractopia-city-full.json')))
plans={(x['world'],x['source_id']):x for x in json.load(open('geo00836/final/source-plan.json'))['sources']}
cities={(w['world'],c['id']):c for w in cat['worlds'] for c in w['cities']}
covered=collections.defaultdict(lambda:collections.defaultdict(set))
def include(p):
 for c in p['corridors']:
  for side,point in [('from',0),('to',-1)]:covered[p['world']][c[side+'_city_id']].add((c[side+'_road_node'],tuple(c['display_points'][point])))
for f in sorted(pathlib.Path('geo00836/final').glob('*-actual-corridors.json')):include(json.load(f.open()))
def save(stem,p,gpath=None):
 (r/'prebuilt'/(stem+'-actual-corridors.json')).write_text(json.dumps(p,separators=(',',':'),ensure_ascii=False))
 if gpath:(r/'graphs'/(stem+'.json')).symlink_to(gpath.resolve())
 include(p)
def recover_targets(g,gpath,s,n,prefix):
 w=s['world'];targets=[cid for cid in s['city_ids'] if cid not in covered[w] and cities[(w,cid)]['country']==g['country']]
 dirs=linked=0
 for i in range(0,len(targets),MAX_TARGETS):
  block=[cid for cid in targets[i:i+MAX_TARGETS] if cid not in covered[w]]
  if not block:continue
  seeds={cid:[{'node':node,'coordinate':list(xy)} for node,xy in sorted(ps)] for cid,ps in covered[w].items()}
  p=recover(g,cat,block,seeds);verify_pack(g,p)
  if p['corridors']:save(prefix+n+'-'+str(i//MAX_TARGETS+1)+'-candidates',p,gpath)
  dirs+=len(p['corridors']);linked+=p['access_recovery']['newly_linked_targets']
 return len(targets),linked,dirs
# Reuse last batch's prepared graphs once, without re-downloading source data.
recent={x['source_id'] for x in json.load(open('geo00836/manifest.json'))['selected']};cached=[]
for s in plans.values():
 if not s['source_previously_prepared'] or s['source_id'] not in recent:continue
 n=s['source_id'].replace('/','-');f=r/'prior-graphs'/(n+'-candidates.json')
 if not f.exists():continue
 g=json.load(f.open());assert g['world']==s['world'] and g['source']['url']==s['source_url']
 targets,linked,dirs=recover_targets(g,f,s,n,'geo37-recover-cache-')
 cached.append({'world':s['world'],'source_id':s['source_id'],'targets':targets,'linked':linked,'directions':dirs});print('CACHE',cached[-1],flush=True)
(r/'cached-target-review.json').write_text(json.dumps(cached,indent=2))
pending=list(json.load(open(r/'manifest.json'))['selected']);results=[];deadline=time.monotonic()+2400
while pending:
 ready=[x for x in pending if (r/'logs'/(x['file_stem']+'-run.log')).exists() and 'Prepared '+x['file_stem']+' ' in (r/'logs'/(x['file_stem']+'-run.log')).read_text()]
 if not ready:
  if (r/'sources-finished').exists():
   for x in pending:results.append({'region':x['file_stem'],'status':'source-held'})
   break
  if time.monotonic()>deadline:raise RuntimeError('Source processing timeout')
  time.sleep(2);continue
 item=ready[0];pending.remove(item);n=item['file_stem'];gpath=r/'graphs'/(n+'-candidates.json')
 g=json.load(gpath.open());p=connect(g,cat);verify_pack(g,p);save(n+'-candidates',p)
 targets,linked,dirs=recover_targets(g,gpath,plans[(item['world'],item['source_id'])],n,'geo37-recover-')
 x={'region':n,'status':'prepared','world':item['world'],'standalone_corridors':len(p['corridors']),'standalone_candidate_cities':p['audit']['cities_with_any_candidate'],'targeted_attempted':targets,'targeted_recovered':linked,'targeted_corridors':dirs}
 results.append(x);print('READY',x,flush=True)
(r/'target-review.json').write_text(json.dumps(results,indent=2))
