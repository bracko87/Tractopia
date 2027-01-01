import json,pathlib,collections,sys,hashlib
from actual_catalogue import normalize,verify_pack
from compact_access import select_light,overlay
from recover_access import recover
r=pathlib.Path('geo00839');cat,_=normalize(json.load(open('restore/Tractopia-city-full.json')))
plans={x['source_id']:x for x in json.load(open('geo00838/final/source-plan.json'))['sources']}
covered=collections.defaultdict(lambda:collections.defaultdict(set))
def include(p):
 for c in p['corridors']:
  for side,point in [('from',0),('to',-1)]:covered[p['world']][c[side+'_city_id']].add((c[side+'_road_node'],tuple(c['display_points'][point])))
for f in pathlib.Path('geo00838/final').glob('*-actual-corridors.json'):include(json.load(f.open()))
results=[]
for n in ('ukraine','central-fed-district','ontario'):
 s=plans[n];w=s['world'];g=json.load(open('geo00838/graphs/'+n+'-candidates.json'));raw=pathlib.Path('geo00837/sources')/(n+'.osm.pbf');rec=json.load(open('geo00837/sources/'+n+'-receipt.json'))
 target=[c for a in cat['worlds'] if a['world']==w for c in a['cities'] if c['id'] in s['city_ids'] and c['id'] not in covered[w]]
 seed={cid:[{'node':node,'coordinate':list(xy)} for node,xy in sorted(ps)] for cid,ps in covered[w].items()}
 try:
  sel=select_light(raw,g,target,g['audit']['source_bounds'],rec['sha256'],seed)
  (r/'access'/(n+'-access-selection.json')).write_text(json.dumps(sel,separators=(',',':')))
  if sel['selected']:
   ng=overlay(g,sel)
   p=recover(ng,cat,sorted(sel['selected']),seed,{cid:v['way'] for cid,v in sel['selected'].items()});verify_pack(ng,p)
   if p['corridors']:
    stem='geo39-access-'+n+'-candidates'
    (r/'graphs'/(stem+'.json')).write_text(json.dumps(ng,separators=(',',':'),ensure_ascii=False));(r/'prebuilt'/(stem+'-actual-corridors.json')).write_text(json.dumps(p,separators=(',',':'),ensure_ascii=False));include(p)
   linked=p['access_recovery']['newly_linked_targets'];dirs=len(p['corridors'])
  else:linked=dirs=0
  result={'region':n,'world':w,'targets':len(target),'selected_ways':sel['selected_way_count'],'linked':linked,'directions':dirs,'status':'reviewed'}
 except Exception as e:
  result={'region':n,'world':w,'targets':len(target),'status':'held','reason':str(e)}
 results.append(result);(r/'access-review.json').write_text(json.dumps(results,indent=2));print(result,flush=True)
