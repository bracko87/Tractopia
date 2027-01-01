"""Bounded multi-way sourced connector per outstanding city, exact join and independently replayed route."""
import collections,hashlib,json,pathlib,gc
from actual_catalogue import normalize,verify_pack
from compact_access import overlay
from multi_access import select_multi
from recover_access import recover
r=pathlib.Path('geo00846');old=pathlib.Path('geo00844');base=pathlib.Path('geo00845/final')
def load(p):return json.load(p.open())
def sha(p):return hashlib.file_digest(p.open('rb'),'sha256').hexdigest()
cat,_=normalize(load(old/'restore/Tractopia-city-full.json'));cities={(w['world'],c['id']):c for w in cat['worlds'] for c in w['cities']};covered=collections.defaultdict(lambda:collections.defaultdict(set))
def include(p):
 for c in p['corridors']:
  for k,i in [('from',0),('to',-1)]:covered[p['world']][c[k+'_city_id']].add((c[k+'_road_node'],tuple(c['display_points'][i])))
for f in base.glob('*-actual-corridors.json'):include(load(f))
fresh=load(old/'fresh-review.json');plans={x['source_id']:x for x in load(base/'source-plan.json')['sources']}
selected=[{'source_id':x['source_id'],'region':x['region'],'world':x['world'],'target_ids':plans[x['source_id']]['city_ids'],'bounds':x['bounds'],'graph_sha256':x['graph_sha256'],'source_sha256':x['source_sha256']} for x in fresh if x['status']=='prepared' and x['source_id'] in plans]
(r/'manifest.json').write_text(json.dumps(selected,indent=2));print('BATCH',len(selected),sum(len(x['target_ids']) for x in selected),flush=True)
results=[]
for i,x in enumerate(selected,1):
 n=x['region'];w=x['world'];v={'region':n,'world':w,'source_id':x['source_id'],'status':'held'}
 try:
  gp=old/'graphs'/(n+'-candidates.json');raw=old/'raw-cache'/(n+'.osm.pbf');rec=load(old/'sources'/(n+'-receipt.json'));assert sha(gp)==x['graph_sha256'] and sha(raw)==x['source_sha256']==rec['sha256']
  g=load(gp);co=g['country'];ids=[cid for cid in x['target_ids'] if cities[(w,cid)]['country']==co and cid not in covered[w]];assert len(ids)<=50
  seeds={cid:[{'node':a,'coordinate':list(b)} for a,b in sorted(ps)] for cid,ps in covered[w].items() if cities[(w,cid)]['country']==co}
  v.update({'country':co,'target_ids':ids,'source_sha256':rec['sha256'],'base_graph_sha256':x['graph_sha256'],'selected_ways':0,'selected_city_ids':[],'linked_ids':[],'directions':0,'packs':[]})
  print(i,n,'START',len(ids),flush=True)
  sel=select_multi(raw,g,[cities[(w,cid)] for cid in ids],x['bounds'],rec['sha256'],seeds)
  ap=r/'access'/(n+'-selection.json');ap.write_text(json.dumps(sel,separators=(',',':'),ensure_ascii=False))
  v.update({'selection_sha256':sha(ap),'selected_ways':sel['selected_way_count'],'selected_city_ids':sorted(sel['selected']),'scored_options':sel['scored_options']})
  if sel['selected']:
   ng=overlay(g,sel);p=recover(ng,cat,sorted(sel['selected']),seeds,{cid:q['way'] for cid,q in sel['selected'].items()},target_anchors={cid:q['anchor'] for cid,q in sel['selected'].items()});verify_pack(ng,p)
   ends={str(c[k]) for c in p['corridors'] for k in ('from_city_id','to_city_id')};linked=sorted(ends&set(ids))
   if p['corridors']:
    stem='geo46-access-'+n+'-candidates';ag=r/'graphs'/(stem+'.json');ag.write_text(json.dumps(ng,separators=(',',':'),ensure_ascii=False));path=r/'prebuilt'/(stem+'-actual-corridors.json');path.write_text(json.dumps(p,separators=(',',':'),ensure_ascii=False));v['packs'].append({'pack':path.name,'stem':stem,'sha256':sha(path),'graph_sha256':sha(ag),'directions':len(p['corridors'])});include(p)
   v.update({'linked_ids':linked,'directions':len(p['corridors'])})
   del ng,p
  v['status']='reviewed';del g,sel
 except Exception as e:
  v.update({'status':'held','reason':str(e)})
  for d in ('graphs','prebuilt'):
   for p in (r/d).glob('*'+n+'-*'):
    if p.is_file():
     dst=r/'held-artifacts'/d;dst.mkdir(parents=True,exist_ok=True);p.rename(dst/p.name)
 results.append(v);(r/'connector-review.json').write_text(json.dumps(results,indent=2));print(i,n,v['status'],'selected',len(v.get('selected_city_ids',[])),'linked',len(v.get('linked_ids',[])),'directions',v.get('directions',0),flush=True);gc.collect()
print('COMPLETE',len(results),'regions',flush=True)
