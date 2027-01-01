import json,pathlib,collections,sys,time
from actual_catalogue import normalize,verify_pack
from connect_catalogue import connect
from recover_access import recover
r=pathlib.Path('geo00836');cat,_=normalize(json.load(open('restore/Tractopia-city-full.json')))
plans={(x['world'],x['source_id']):x for x in json.load(open('geo00835/final/source-plan.json'))['sources']}
covered=collections.defaultdict(lambda:collections.defaultdict(set))
def include(p):
 for c in p['corridors']:
  for side,point in [('from',0),('to',-1)]:
   covered[p['world']][c[side+'_city_id']].add((c[side+'_road_node'],tuple(c['display_points'][point])))
for f in pathlib.Path('geo00835/final').glob('*-actual-corridors.json'):include(json.load(f.open()))
for f in (r/'prebuilt').glob('geo36-recover-cache-*-actual-corridors.json'):include(json.load(f.open()))
manifest=json.load(open(r/'manifest.json'))
results=[]
pending=list(manifest['selected']);deadline=time.monotonic()+1200
while pending:
 ready=[i for i in pending if (r/'prebuilt'/(i['file_stem']+'-candidates-actual-corridors.json')).exists()]
 if not ready:
  if (r/'sources-finished').exists():
   # All initial transfers and retry attempts have finished; wait only for pending replays.
   for i in list(pending):
    n=i['file_stem'];log=r/'logs'/(n+'-run.log')
    if not (r/'graphs'/(n+'-candidates.json')).exists() and log.exists() and 'HELD:' in log.read_text():
     results.append({'region':n,'status':'source-held'});pending.remove(i)
   if not pending:break
  if time.monotonic()>deadline:raise RuntimeError('Timed out waiting for regional route replay')
  time.sleep(2);continue
 item=ready[0];pending.remove(item);n=item['file_stem'];gpath=r/'graphs'/(n+'-candidates.json');g=json.load(gpath.open())
 pf=r/'prebuilt'/(n+'-candidates-actual-corridors.json');p=json.load(pf.open())
 assert p['source']['sha256']==g['source']['sha256']
 verify_pack(g,p);include(p)
 if not pf.exists():pf.write_text(json.dumps(p,separators=(',',':'),ensure_ascii=False))
 targets=[cid for cid in plans[(item['world'],item['source_id'])]['city_ids'] if cid not in covered[item['world']] and any(c['id']==cid and c['country']==item['country'] for w in cat['worlds'] if w['world']==item['world'] for c in w['cities'])]
 seeds={cid:[{'node':n,'coordinate':list(xy)} for n,xy in sorted(ps)] for cid,ps in covered[item['world']].items()}
 p2=recover(g,cat,targets,seeds);verify_pack(g,p2);include(p2)
 if p2['corridors']:
  stem='geo36-recover-'+n+'-candidates'
  (r/'prebuilt'/(stem+'-actual-corridors.json')).write_text(json.dumps(p2,separators=(',',':'),ensure_ascii=False))
  (r/'graphs'/(stem+'.json')).symlink_to(gpath.resolve())
 results.append({'region':n,'status':'prepared','world':item['world'],'standalone_corridors':len(p['corridors']),'targeted_attempted':len(targets),'targeted_recovered':p2['access_recovery']['newly_linked_targets'],'targeted_corridors':len(p2['corridors'])})
 print(results[-1],flush=True)
(r/'target-review.json').write_text(json.dumps(results,indent=2))
