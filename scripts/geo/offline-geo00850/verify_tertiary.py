"""Independently verify retained tertiary routes against exact original PBF ways,
node coordinates, directional access, barriers, and restrictions."""
import collections,concurrent.futures,hashlib,json,pathlib,multiprocessing as mp
import osmium
from prepare_osm import MAIN,directions,access,ALLOW,distance,segment_distance
from recover_access import ANCHOR_RADIUS_M,MAX_ROUTE_M
from actual_catalogue import verify_pack,normalize
r=pathlib.Path('geo00850')
def read(p):return json.load(p.open())
def sha(p):return hashlib.file_digest(p.open('rb'),'sha256').hexdigest()
def both(p):
 a=hashlib.sha256();b=hashlib.md5()
 with p.open('rb') as f:
  while chunk:=f.read(4*1024*1024):a.update(chunk);b.update(chunk)
 return a.hexdigest(),b.hexdigest()
cat,_=normalize(read(pathlib.Path('geo00844/restore/Tractopia-city-full.json')))
cities={(w['world'],c['id']):c for w in cat['worlds'] for c in w['cities']}
covered=collections.defaultdict(set)
for d in [pathlib.Path('geo00849/final'),r/'prebuilt']:
 for f in d.glob('*-actual-corridors.json'):
  if f.name.startswith('geo50-tertiary-'):continue
  p=read(f)
  for c in p['corridors']:covered[p['world']].update((c['from_city_id'],c['to_city_id']))
manifest={(v['world'],v['source_id']):v for v in read(r/'manifest.json')}
def verify(v):
 n=v['region'];w=v['world'];x=manifest[(w,v['source_id'])];origin=pathlib.Path(x['origin']);raw=origin/'raw-cache'/(n+'.osm.pbf');gp=origin/'graphs'/(n+'-candidates.json');rp=origin/'sources'/(n+'-receipt.json');receipt=read(rp)
 if v['status']=='held':
  assert not v.get('packs');return {'region':n,'status':'held'}
 if v['status']=='already-covered':
  assert set(x['target_ids'])<=covered[w];return {'region':n,'status':'already-covered'}
 assert v['status']=='reviewed';co=v['country'];ids=v['target_ids'];assert ids==[cid for cid in x['target_ids'] if cid not in covered[w] and cities[(w,cid)]['country']==co]
 a,b=both(raw);assert a==x['source_sha256']==v['source_sha256']==receipt['sha256'] and b==receipt['official_md5']==receipt['verified_md5'] and raw.stat().st_size==receipt['received_bytes']==x['bytes']
 assert sha(gp)==x['graph_sha256']==v['base_graph_sha256']
 (r/'sources'/(n+'-receipt.json')).write_bytes(rp.read_bytes())
 if not v['packs']:
  assert not v['linked_ids'] and not v['directions'];return {'region':n,'status':'verified','targets':len(ids),'linked_ids':[],'world':w,'packs':[],'directions':0,'bytes':x['bytes']}
 assert len(v['packs'])==1;item=v['packs'][0];pp=r/'prebuilt'/item['pack'];ng=r/'graphs'/(item['stem']+'.json');p=read(pp);g=read(ng)
 assert sha(pp)==item['sha256'] and sha(ng)==item['graph_sha256'] and g['source']['sha256']==a and p['source']==g['source'] and g['audit']['route_evidence_only']
 assert p['world']==g['world']==w and p['country']==g['country']==co
 edges=g['edges'];wids={e['way'] for e in edges};ways={};refids=set();rules=set();blocked_rel=set()
 class Ways(osmium.SimpleHandler):
  def way(self,q):
   t=dict(q.tags);ds,_=directions(t);refs=[n.ref for n in q.nodes];cls=t.get('highway')
   assert q.id in wids and cls in MAIN|{'secondary','secondary_link','tertiary','tertiary_link'} and ds
   assert len(refs)>=2 and all(a!=b for a,b in zip(refs,refs[1:]))
   ways[q.id]=(cls,ds,refs);refids.update(refs)
  def relation(self,q):
   t=dict(q.tags)
   if not t.get('type','').startswith('restriction'):return
   fw=[m.ref for m in q.members if m.type=='w' and m.role=='from'];tw=[m.ref for m in q.members if m.type=='w' and m.role=='to'];vn=[m.ref for m in q.members if m.type=='n' and m.role=='via'];allw=[m.ref for m in q.members if m.type=='w']
   if not wids.intersection(allw):return
   rule=t.get('restriction:hgv',t.get('restriction'))
   if len(fw)==len(tw)==len(vn)==1 and len(allw)==2 and len(q.members)==3 and rule and rule.startswith(('no_','only_')) and not any(k.endswith(':conditional') for k in t):rules.add((fw[0],vn[0],tw[0],rule))
   else:blocked_rel.update(wids.intersection(allw))
 Ways().apply_file(str(raw),locations=False,filters=[osmium.filter.EntityFilter(osmium.osm.WAY|osmium.osm.RELATION),osmium.filter.IdFilter(wids).enable_for(osmium.osm.WAY)])
 assert set(ways)==wids and not blocked_rel and rules=={tuple(t) for t in g['turn_restrictions']}
 coords={};blocked=set();bounds=x['bounds']
 class Nodes(osmium.SimpleHandler):
  def node(self,q):
   assert q.id in refids and q.location.valid();xy=[q.location.lon,q.location.lat];assert bounds[0]<=xy[0]<=bounds[2] and bounds[1]<=xy[1]<=bounds[3];coords[q.id]=xy
   t=dict(q.tags)
   if (t.get('barrier') and t.get('hgv') not in ALLOW) or not access(t) or any(k.endswith(':conditional') or k.split(':')[0] in ('maxweight','maxweightrating','maxheight','maxwidth','maxlength','maxaxleload','hazmat') for k in t):blocked.add(q.id)
 Nodes().apply_file(str(raw),locations=False,filters=[osmium.filter.EntityFilter(osmium.osm.NODE),osmium.filter.IdFilter(refids)])
 assert set(coords)==refids and not blocked
 assert all(coords[int(k)]==xy for k,xy in g['coordinates'].items())
 assert all(g['coordinates'][n]==xy for n,xy in g['junctions'].items())
 for e in edges:
  cls,ds,refs=ways[e['way']];assert cls==e['class'];ns=e['nodes'];assert ns[0]==e['from'] and ns[-1]==e['to'] and str(ns[0]) in g['junctions'] and str(ns[-1]) in g['junctions']
  assert any(any(path[i:i+len(ns)]==ns for i,n0 in enumerate(path) if n0==ns[0]) for path in ([refs] if 1 in ds else [])+([refs[::-1]] if -1 in ds else []))
  assert e['distance_m']==round(segment_distance(ns,coords))>0
 assert verify_pack(g,p)==item['directions']==v['directions']
 endpoints=set()
 for c in p['corridors']:
  assert 0<c['road_anchor_distance_m']<=MAX_ROUTE_M and all(0<=d<=ANCHOR_RADIUS_M for d in c['anchor_offsets_m'])
  a,b=c['from_city_id'],c['to_city_id'];assert a in ids or b in ids;endpoints.update((a,b))
  for k,i in [('from',0),('to',1)]:
   city=cities[(w,c[k+'_city_id'])];assert city['country']==co;xy=g['coordinates'][str(c[k+'_road_node'])];assert round(distance(xy,[city['lon'],city['lat']]))==c['anchor_offsets_m'][i]
 assert set(v['linked_ids'])==endpoints&set(ids)
 return {'region':n,'status':'verified','targets':len(ids),'linked_ids':v['linked_ids'],'world':w,'packs':[item['pack']],'directions':v['directions'],'bytes':x['bytes'],'verified_way_count':len(wids),'verified_exact_nodes':len(refids)}
def fingerprint(v):
 return hashlib.sha256(json.dumps(v,sort_keys=True,separators=(',',':')).encode()).hexdigest()
def raw_stat(v):
 x=manifest[(v['world'],v['source_id'])];p=pathlib.Path(x['origin'])/'raw-cache'/(v['region']+'.osm.pbf');a=p.stat()
 return [a.st_ino,a.st_size,a.st_mtime_ns]
def cached_verify(v):
 proof=r/'proof'/(v['region']+'.json')
 if proof.exists():
  z=read(proof)
  if z['input_sha256']==fingerprint(v) and z['raw_stat']==raw_stat(v):
   for item in v.get('packs',[]):
    assert sha(r/'prebuilt'/item['pack'])==item['sha256'] and sha(r/'graphs'/(item['stem']+'.json'))==item['graph_sha256']
   return z['result']
 result=verify(v);z={'input_sha256':fingerprint(v),'raw_stat':raw_stat(v),'result':result};tmp=proof.with_suffix('.tmp');tmp.write_text(json.dumps(z,indent=2));tmp.replace(proof);return result
if __name__=='__main__':
 reports=read(r/'tertiary-review.json');assert len(reports)==len(manifest) and {(v['world'],v['source_id']) for v in reports}==set(manifest)
 results=[]
 for group,workers in [([v for v in reports if manifest[(v['world'],v['source_id'])]['bytes']<=160000000],2),([v for v in reports if manifest[(v['world'],v['source_id'])]['bytes']>160000000],1)]:
  if not group:continue
  with concurrent.futures.ProcessPoolExecutor(max_workers=workers,mp_context=mp.get_context('spawn'),max_tasks_per_child=1) as pool:
   for f in concurrent.futures.as_completed([pool.submit(cached_verify,v) for v in group]):
    x=f.result();results.append(x);print('TERTIARY VERIFIED',x['region'],x['status'],len(x.get('linked_ids',[])),flush=True)
 assert {p for v in results for p in v.get('packs',[])}=={p.name for p in (r/'prebuilt').glob('geo50-tertiary-*.json')}
 (r/'tertiary-validation.json').write_text(json.dumps(results,indent=2))
 primary=read(r/'primary-validation.json');pr=read(r/'connector-review.json');checked={(v['world'],c) for v in pr if v['status']=='reviewed' for c in v['target_ids']}
 checked.update((v['world'],c) for v in reports if v['status'] in ('reviewed','already-covered') for c in v['target_ids'])
 linked={(v['world'],c) for v in pr if v['status']=='reviewed' for c in v['linked_ids']};tertiary={(v['world'],c) for v in reports if v['status']=='reviewed' for c in v['linked_ids']};assert not (linked&tertiary)
 verified_regions={(v['world'],v['source_id']) for v in pr if v['status']=='reviewed'}|{(v['world'],v['source_id']) for v in reports if v['status'] in ('reviewed','already-covered')}
 d={'regions_reviewed':len(verified_regions),'regions_held':len(manifest)-len(verified_regions),'primary_regions_reviewed':primary['regions_reviewed'],'primary_regions_deferred':primary['regions_deferred'],'tertiary_regions_reviewed':sum(v['status']=='reviewed' for v in reports),'tertiary_regions_held':sum(v['status']=='held' for v in reports),'unique_targets_checked':len(checked),'new_city_candidates':len(linked|tertiary),'exact_node_candidates':primary['exact_node_candidates'],'short_connector_candidates':primary['short_connector_candidates'],'tertiary_corridor_candidates':len(tertiary),'positive_packs':primary['positive_packs']+sum(len(v.get('packs',[])) for v in results),'passed':True}
 (r/'review-validation.json').write_text(json.dumps(d,indent=2));print(d)
