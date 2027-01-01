"""Finish the held source without replaying or rewriting prior regional results."""
import pathlib,json,collections
from actual_catalogue import normalize,verify_pack
from connect_catalogue import connect
from recover_access import recover
r=pathlib.Path('geo00836');n='finland'
cat,_=normalize(json.load(open('restore/Tractopia-city-full.json')))
g=json.load(open(r/'graphs'/(n+'-candidates.json')))
p=connect(g,cat);verify_pack(g,p)
(r/'prebuilt'/(n+'-candidates-actual-corridors.json')).write_text(json.dumps(p,separators=(',',':'),ensure_ascii=False))
covered=collections.defaultdict(set)
for directory in (pathlib.Path('geo00835/final'),r/'prebuilt'):
 for f in directory.glob('*-actual-corridors.json'):
  q=json.load(f.open())
  if q['world']!='eu':continue
  for c in q['corridors']:
   for side,point in [('from',0),('to',-1)]:covered[c[side+'_city_id']].add((c[side+'_road_node'],tuple(c['display_points'][point])))
plan=next(x for x in json.load(open('geo00835/final/source-plan.json'))['sources'] if x['world']=='eu' and x['source_id']==n)
targets=[cid for cid in plan['city_ids'] if cid not in covered and any(c['id']==cid and c['country']=='FI' for w in cat['worlds'] if w['world']=='eu' for c in w['cities'])]
seeds={cid:[{'node':node,'coordinate':list(xy)} for node,xy in sorted(ps)] for cid,ps in covered.items()}
p2=recover(g,cat,targets,seeds);verify_pack(g,p2)
if p2['corridors']:
 stem='geo36-recover-'+n+'-candidates'
 (r/'prebuilt'/(stem+'-actual-corridors.json')).write_text(json.dumps(p2,separators=(',',':'),ensure_ascii=False))
 (r/'graphs'/(stem+'.json')).symlink_to((r/'graphs'/(n+'-candidates.json')).resolve())
results=json.load(open(r/'target-review.json'));results=[x for x in results if x['region']!=n]
result={'region':n,'status':'prepared','world':'eu','standalone_corridors':len(p['corridors']),'targeted_attempted':len(targets),'targeted_recovered':p2['access_recovery']['newly_linked_targets'],'targeted_corridors':len(p2['corridors'])}
results.append(result);(r/'target-review.json').write_text(json.dumps(results,indent=2));print(result,flush=True)
