"""Private regional tertiary corridor recovery. Only actual, permitted source roads;
retain route evidence, not the complete regional street/road graph."""
import pathlib,json,collections,sys,os,concurrent.futures,multiprocessing as mp,hashlib,math
from review import cat,cities,covered,read,seeds,sha,save,include
from prepare_osm import read_extract,nearest_nodes,compact,audit,directions
from recover_access import recover,Spatial
from alternate_anchors import alternate
from connect_catalogue import connectivity
from actual_catalogue import verify_pack
from exact_node_splits import choose_splits,split
import osmium
r=pathlib.Path('geo00850')
# Preserve completed candidate packs from the initial pass; all source targets are distinct.
for f in (r/'prebuilt').glob('geo50-*-candidates-actual-corridors.json'):
 if f.name.startswith('geo50-tertiary-'):continue
 p=read(f);include(p,covered[p['world']])
def reduce_graph(g,p):
 touched={e for c in p['corridors'] for e in c['source_edge_ids']};edges=[e for e in g['edges'] if e['id'] in touched];assert len(edges)==len(touched)
 js={str(e[k]) for e in edges for k in ('from','to')};ns={str(n) for e in edges for n in e['nodes']};ways={e['way'] for e in edges}
 # Keep every simple restriction of the original source involving any retained way.
 turns=[t for t in g['turn_restrictions'] if t[0] in ways or t[2] in ways]
 facilities=g['facility_candidates'];selected={q['osm_ref'] for c in p['corridors'] for q in c['selected_facilities']}
 kept=[q for q in facilities if q['osm_ref'] in selected]
 return {**g,'junctions':{n:g['junctions'][n] for n in sorted(js)},'coordinates':{n:g['coordinates'][n] for n in sorted(ns)},'edges':edges,'turn_restrictions':turns,'facility_candidates':kept,'catalogue_cities':[],'place_candidates':[],'audit':{**g['audit'],'route_evidence_only':True,'evidence_edges':len(edges),'evidence_ways':len(ways),'evidence_nodes':len(ns)}}
def _run(x):
 n=x['region'];w=x['world'];old=pathlib.Path(x['origin']);oldgp=old/'graphs'/(n+'-candidates.json');source=read(oldgp);co=source['country'];raw=old/'raw-cache'/(n+'.osm.pbf')
 ids=[cid for cid in x['target_ids'] if cid not in covered[w] and cities[(w,cid)]['country']==co]
 v={'region':n,'world':w,'source_id':x['source_id'],'origin':x['origin'],'country':co,'status':'held','target_ids':ids,'linked_ids':[],'directions':0,'packs':[]}
 if not ids:return {**v,'status':'already-covered'}
 try:
  assert sha(oldgp)==x['graph_sha256'] and sha(raw)==x['source_sha256']==source['source']['sha256']
  local=collections.defaultdict(set,{cid:set(ps) for cid,ps in covered[w].items()});before=set(local);ss=seeds(local,w,co);ways=set()
  class H(osmium.SimpleHandler):
   def way(self,q):
    t=dict(q.tags)
    if t.get('highway') in ('tertiary','tertiary_link') and directions(t)[0]:ways.add(q.id)
  H().apply_file(str(raw),locations=False,filters=[osmium.filter.EntityFilter(osmium.osm.WAY),osmium.filter.TagFilter(('highway','tertiary'),('highway','tertiary_link'))])
  print('TERTIARY START',n,len(ids),'eligible way ids',len(ways),flush=True)
  assert len(ways)<=150000,'Bounded eligible tertiary way limit'
  cells=None
  if x.get('localized_tertiary'):
   cells=set()
   for cid in ids:
    c=cities[(w,cid)];lon,lat=c['lon'],c['lat'];i,j=math.floor(lon/.05),math.floor(lat/.05)
    rx=math.ceil(15000/(111000*.05*max(.05,math.cos(math.radians(lat)))))+1;ry=math.ceil(15000/(111000*.05))+1
    cells.update((a,b) for a in range(i-rx,i+rx+1) for b in range(j-ry,j+ry+1))
   v['localized_tertiary']=True;v['local_tertiary_cells']=len(cells)
   print('LOCALIZED TERTIARY RETRY',n,len(cells),flush=True)
  h=read_extract(raw,ways,True,x['bounds'],road_ref_index=True,road_ref_feature_filter=True,connector_cells=cells)
  coords={q:h.coords[q] for _,_,refs in h.ways.values() for q in refs}
  anchors=nearest_nodes([{'city_id':cid,'coordinate':[cities[(w,cid)]['lon'],cities[(w,cid)]['lat']]} for cid in ids],coords)
  facilities=nearest_nodes(h.facilities,coords)
  for f in facilities:f['exact_road_node']=int(f['osm_ref'][1:]) if f['osm_ref'].startswith('n') and int(f['osm_ref'][1:]) in coords else None
  extra={a['candidate_road_node'] for a in anchors+facilities if a['candidate_road_node'] is not None}
  extra.update(a['node'] for v0 in ss.values() for a in v0 if a['node'] in coords and coords[a['node']]==a['coordinate'])
  nodes,edges=compact(h.ways,h.coords,extra,h.turns);g={**source,'junctions':{str(k):v for k,v in nodes.items()},'coordinates':{str(k):v for k,v in coords.items()},'edges':edges,'turn_restrictions':h.turns,'facility_candidates':facilities,'audit':{**source['audit'],**audit(nodes,edges),'regional_tertiary_review':True,'hold_counts':dict(h.holds)}}
  v['source_road_ways']=len(h.ways);v['eligible_tertiary_ways']=len(ways);del h,coords,edges,nodes
  sels=choose_splits(g,[cities[(w,cid)] for cid in ids],ss);g=split(g,sels) if sels else g
  p=recover(g,cat,ids,ss);verify_pack(g,p);include(p,local);left=[cid for cid in ids if cid not in local]
  q=alternate(g,cat,left,seeds(local,w,co));verify_pack(g,q);include(q,local)
  p['corridors']+=q['corridors'];p['cities']=list({a['city_id']:a for a in p['cities']+q['cities']}.values());p['audit']=connectivity(p['cities'],p['corridors']);p['audit'].update({'directed_corridors':len(p['corridors']),'selected_facility_records':sum(len(c['selected_facilities']) for c in p['corridors']),'confirmed_city_connections':0,'activated':0})
  assert len({(c['from_city_id'],c['to_city_id']) for c in p['corridors']})==len(p['corridors'])
  p['regional_tertiary_review']={'target_count':len(ids),'main_road_classes':['motorway','trunk','primary','secondary','tertiary'],'max_city_offset_m':2500,'max_route_m':150000,'no_residential_or_service':True,'candidate_only':True}
  if p['corridors']:
   verify_pack(g,p);ev=reduce_graph(g,p);verify_pack(ev,p);stem='geo50-tertiary-'+n+'-candidates';ag=r/'graphs'/(stem+'.json');pp=r/'prebuilt'/(stem+'-actual-corridors.json');save(ag,ev);save(pp,p)
   v['packs']=[{'kind':'tertiary','pack':pp.name,'stem':stem,'sha256':sha(pp),'graph_sha256':sha(ag),'directions':len(p['corridors'])}]
  v.update({'status':'reviewed','linked_ids':sorted(set(ids)&(set(local)-before)),'directions':len(p['corridors']),'source_sha256':x['source_sha256'],'base_graph_sha256':x['graph_sha256']})
 except Exception as e:
  for path in [r/'graphs'/('geo50-tertiary-'+n+'-candidates.json'),r/'prebuilt'/('geo50-tertiary-'+n+'-candidates-actual-corridors.json')]:
   if path.exists():path.unlink()
  v.update({'reason':repr(e),'packs':[],'linked_ids':[],'directions':0})
 return v
def run(x):
 # A per-region lock prevents the extra bounded worker and the normal queue
 # from processing the same source twice.
 import fcntl
 n=x['region'];d=r/'result-cache';d.mkdir(exist_ok=True)
 with (d/(n+'.lock')).open('a') as lock:
  fcntl.flock(lock,fcntl.LOCK_EX)
  p=d/(n+'.json')
  bounded={**x,'localized_tertiary':True} if x['bytes']>300000000 and len(x['target_ids'])<=3 else x
  v=read(p) if p.exists() else _run(bounded)
  if v['status']=='held' and 'Road limit' in v.get('reason','') and not v.get('localized_tertiary'):
   v=_run({**x,'localized_tertiary':True})
  tmp=p.with_suffix('.tmp');save(tmp,v);tmp.replace(p);return v
if __name__=='__main__':
 m=read(r/'manifest.json');out=r/'tertiary-review.json';results=read(out) if out.exists() else [];done={(v['world'],v['source_id']) for v in results};todo=[x for x in m if (x['world'],x['source_id']) not in done]
 print('TERTIARY BATCH',len(todo),sum(sum(cid not in covered[x['world']] for cid in x['target_ids']) for x in todo),flush=True)
 def append(v):
  results.append(v);save(out,results);print('TERTIARY RESULT',len(results),v['region'],v['status'],'targets',len(v['target_ids']),'linked',len(v['linked_ids']),'directions',v['directions'],v.get('reason',''),flush=True)
 small=[x for x in todo if x['bytes']<=160000000];large=[x for x in todo if x['bytes']>160000000]
 for group,workers in ((small,2),(large,1)):
  if not group:continue
  with concurrent.futures.ProcessPoolExecutor(max_workers=workers,mp_context=mp.get_context('spawn'),max_tasks_per_child=1) as pool:
   fs={pool.submit(run,x):x for x in group}
   for f in concurrent.futures.as_completed(fs):
    try:v=f.result()
    except Exception as e:
     x=fs[f];v={'region':x['region'],'world':x['world'],'source_id':x['source_id'],'origin':x['origin'],'status':'held','packs':[],'target_ids':x['target_ids'],'linked_ids':[],'directions':0,'reason':repr(e)}
    append(v)
 print('TERTIARY COMPLETE',len(results),flush=True)
