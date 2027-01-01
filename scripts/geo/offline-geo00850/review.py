"""Private batch: exact shape-node alternatives and bounded access connectors."""
import collections,concurrent.futures,hashlib,json,pathlib,shutil,sys,os,gc
from actual_catalogue import normalize,verify_pack
from alternate_anchors import alternate
from recover_access import recover
from multi_access import select_multi
from compact_access import overlay
from exact_node_splits import choose_splits,split
r=pathlib.Path('geo00850');baseline=pathlib.Path('geo00849/final')
def read(p):return json.load(p.open())
def sha(p):return hashlib.file_digest(p.open('rb'),'sha256').hexdigest()
def save(p,v):p.write_text(json.dumps(v,ensure_ascii=False,separators=(',',':')))
cat,_=normalize(read(pathlib.Path('geo00844/restore/Tractopia-city-full.json')))
cities={(w['world'],c['id']):c for w in cat['worlds'] for c in w['cities']}
covered=collections.defaultdict(lambda:collections.defaultdict(set))
def include(p,into):
 for c in p['corridors']:
  for k,i in [('from',0),('to',-1)]:into[c[k+'_city_id']].add((c[k+'_road_node'],tuple(c['display_points'][i])))
for f in baseline.glob('*-actual-corridors.json'):
 p=read(f);include(p,covered[p['world']])
def seeds(points,w,co):
 return {cid:[{'node':n,'coordinate':list(xy)} for n,xy in sorted(ps)] for cid,ps in points.items() if cities[(w,cid)]['country']==co}
def run(x):
 if (r/'stop-primary').exists():return {'region':x['region'],'world':x['world'],'source_id':x['source_id'],'origin':x['origin'],'status':'deferred','packs':[],'target_ids':x['target_ids'],'linked_ids':[],'directions':0,'reason':'switched to regional tertiary review'}
 n=x['region'];w=x['world'];old=pathlib.Path(x['origin']);raw=old/'raw-cache'/(n+'.osm.pbf');gp=old/'graphs'/(n+'-candidates.json');rec=read(old/'sources'/(n+'-receipt.json'))
 v={'region':n,'world':w,'source_id':x['source_id'],'origin':x['origin'],'status':'held','packs':[],'target_ids':x['target_ids'],'linked_ids':[],'directions':0}
 local=collections.defaultdict(set,{cid:set(ps) for cid,ps in covered[w].items()});before=set(local)
 try:
  assert sha(gp)==x['graph_sha256'] and sha(raw)==x['source_sha256']==rec['sha256']
  g=read(gp);co=g['country'];ids=[cid for cid in x['target_ids'] if cities[(w,cid)]['country']==co and cid not in local]
  assert len(ids)<=100
  v.update({'country':co,'target_ids':ids,'source_sha256':rec['sha256'],'base_graph_sha256':x['graph_sha256'],'selected_city_ids':[],'selected_ways':0})
  ss=seeds(local,w,co);ss0=ss
  selected=choose_splits(g,[cities[(w,cid)] for cid in ids],ss)
  sp=r/'access'/(n+'-splits.json');save(sp,selected);v['split_sha256']=sha(sp);v['split_nodes']=sum(len(s) for s in selected.values())
  ng=split(g,selected) if selected else g
  def record(kind,p,graph):
   if not p['corridors']:return
   assert shutil.disk_usage(r).free>450*1024**2,'Disk reserve limit'
   verify_pack(graph,p);stem='geo50-'+kind+'-'+n+'-candidates';ag=r/'graphs'/(stem+'.json');pp=r/'prebuilt'/(stem+'-actual-corridors.json')
   save(ag,graph);save(pp,p);include(p,local);v['packs'].append({'kind':kind,'pack':pp.name,'stem':stem,'sha256':sha(pp),'graph_sha256':sha(ag),'directions':len(p['corridors'])});v['directions']+=len(p['corridors'])
  # Route to exact covered endpoints first. Alternate fallback also permits real
  # connected pairs of target cities, as in the previous catalogue batches.
  if ids:
   p=recover(ng,cat,ids,ss);record('split',p,ng)
   left=[cid for cid in ids if cid not in local]
   if left:
    p=alternate(ng,cat,left,seeds(local,w,co));record('alternate',p,ng)
  left=[cid for cid in ids if cid not in local]
  v['after_exact_nodes']=len(set(ids)&(set(local)-before));v['remaining_after_exact_nodes']=left
  if left:
   s=select_multi(raw,ng,[cities[(w,cid)] for cid in left],x['bounds'],rec['sha256'],seeds(local,w,co))
  else:s={'status':'selection-only','source_sha256':rec['sha256'],'target_count':0,'selected':{},'selected_way_count':0,'scored_options':0,'ways':{},'coordinates':{}}
  ap=r/'access'/(n+'-selection.json');save(ap,s)
  v.update({'selection_sha256':sha(ap),'selected_city_ids':sorted(s['selected']),'selected_ways':s['selected_way_count'],'scored_options':s['scored_options']})
  if s['selected']:
   og=overlay(ng,s);p=recover(og,cat,sorted(s['selected']),seeds(local,w,co),{cid:q['way'] for cid,q in s['selected'].items()},target_anchors={cid:q['anchor'] for cid,q in s['selected'].items()});record('access',p,og)
  v.update({'status':'reviewed','linked_ids':sorted(set(ids)&(set(local)-before))})
 except Exception as e:
  v.update({'status':'held','reason':repr(e),'linked_ids':[],'directions':0,'packs':[]})
  for d in ('graphs','prebuilt'):
   for p in (r/d).glob('*-'+n+'-candidates*'):
    if p.is_file():p.unlink() # only this region's newly generated, rejected artifacts
 return v
if __name__=='__main__':
 m=read(r/'manifest.json');out=r/'connector-review.json';results=read(out) if out.exists() else [];done={(v['world'],v['source_id']) for v in results};todo=[x for x in m if (x['world'],x['source_id']) not in done]
 print('BATCH',len(m),sum(len(x['target_ids']) for x in m),flush=True)
 def append(v):
  results.append(v);save(out,results);print(len(results),v['region'],v['status'],'exact',v.get('after_exact_nodes',0),'linked',len(v['linked_ids']),'directions',v['directions'],v.get('reason',''),flush=True)
 # Worker processes are recycled after each regional task to release libosmium memory.
 # Small sources have a two-worker bound, larger sources are isolated one at a time.
 import multiprocessing as mp
 small=[x for x in todo if x['bytes']<=160000000];large=[x for x in todo if x['bytes']>160000000]
 for group,workers in ((small,2),(large,1)):
  if not group:continue
  with concurrent.futures.ProcessPoolExecutor(max_workers=workers,mp_context=mp.get_context('spawn'),max_tasks_per_child=1) as pool:
   fs={pool.submit(run,x):x for x in group}
   for f in concurrent.futures.as_completed(fs):
    try:v=f.result()
    except Exception as e:
     x=fs[f];v={'region':x['region'],'world':x['world'],'source_id':x['source_id'],'origin':x['origin'],'status':'held','packs':[],'linked_ids':[],'directions':0,'reason':repr(e)}
    append(v)
 print('COMPLETE',len(results),'sources',flush=True)
