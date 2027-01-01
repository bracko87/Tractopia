"""Reconstruct every accepted derived graph and replay all routes against exact source evidence."""
import collections,hashlib,json,pathlib
from actual_catalogue import normalize,verify_pack
from exact_node_splits import choose_splits,split
from compact_access import overlay
from prepare_osm import distance,segment_distance
from select_access_ways import connected_road_vertices
from recover_access import ANCHOR_RADIUS_M,MAX_ROUTE_M
r=pathlib.Path('geo00850');baseline=pathlib.Path('geo00849/final')
def read(p):return json.load(p.open())
def sha(p):return hashlib.file_digest(p.open('rb'),'sha256').hexdigest()
def both(p):
 a=hashlib.sha256();b=hashlib.md5()
 with p.open('rb') as f:
  while chunk:=f.read(4*1024*1024):a.update(chunk);b.update(chunk)
 return a.hexdigest(),b.hexdigest()
def equiv(a,b):return json.loads(json.dumps(a))==b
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
manifest=read(r/'manifest.json');reports=read(r/'connector-review.json');index={(v['world'],v['source_id']):v for v in manifest};assert len(index)==len(reports) and set(index)=={(v['world'],v['source_id']) for v in reports}
seen=set();graphs=set();targets=set();linked=set();exact=0;connectors=0;source_bytes=0
for v in reports:
 if v['status']!='reviewed':
  assert not v.get('packs');continue
 w=v['world'];n=v['region'];x=index[(w,v['source_id'])];origin=pathlib.Path(x['origin']);raw=origin/'raw-cache'/(n+'.osm.pbf');gp=origin/'graphs'/(n+'-candidates.json');rp=origin/'sources'/(n+'-receipt.json');receipt=read(rp)
 source_hash,source_md5=both(raw);assert source_hash==x['source_sha256']==v['source_sha256']==receipt['sha256'] and source_md5==receipt['official_md5']==receipt['verified_md5'] and raw.stat().st_size==receipt['received_bytes']==x['bytes'];source_bytes+=x['bytes']
 assert sha(gp)==x['graph_sha256']==v['base_graph_sha256'];g=read(gp);co=g['country'];ids=v['target_ids'];assert ids==[cid for cid in x['target_ids'] if cities[(w,cid)]['country']==co and cid not in covered[w]]
 local=collections.defaultdict(set,{cid:set(ps) for cid,ps in covered[w].items()});before=set(local)
 sp=r/'access'/(n+'-splits.json');assert sha(sp)==v['split_sha256'];ss=read(sp);assert ss==choose_splits(g,[cities[(w,cid)] for cid in ids],seeds(local,w,co))
 # Check every introduced split is an existing shape node and within the approved city radius.
 for cid,ns in ss.items():
  assert cid in ids and len(ns)<=4 and all(str(q) in g['coordinates'] and str(q) not in g['junctions'] and distance(g['coordinates'][str(q)],[cities[(w,cid)]['lon'],cities[(w,cid)]['lat']])<=ANCHOR_RADIUS_M for q in ns)
 ng=split(g,ss) if ss else g
 assert ng['coordinates']==g['coordinates'] and ng['turn_restrictions']==g['turn_restrictions']
 original={e['id']:e for e in g['edges']};parts=collections.defaultdict(list)
 for e in ng['edges']:
  if e['id'] in original:assert e==original[e['id']];parts[e['id']].append((0,len(e['nodes'])-1,e))
  else:
   k,i,j=e['id'].rsplit(':',2);assert k.endswith(':node');k=k[:-5];a0=original[k];i,j=int(i),int(j)
   assert e['way']==a0['way'] and e['class']==a0['class'] and e['nodes']==a0['nodes'][i:j+1] and e['from']==e['nodes'][0] and e['to']==e['nodes'][-1]
   assert e['distance_m']==round(segment_distance(e['nodes'],{q:ng['coordinates'][str(q)] for q in e['nodes']}));parts[k].append((i,j,e))
 assert set(parts)==set(original)
 for k,ps in parts.items():
  ps.sort(key=lambda t:t[0]);assert ps[0][0]==0 and ps[-1][1]==len(original[k]['nodes'])-1 and all(a[1]==b[0] for a,b in zip(ps,ps[1:]))
 ap=r/'access'/(n+'-selection.json');assert sha(ap)==v['selection_sha256'];sel=read(ap);assert sel['source_sha256']==source_hash
 def checkpack(item,graph,selected_ways=None):
  path=r/'prebuilt'/item['pack'];ngp=r/'graphs'/(item['stem']+'.json');p=read(path);stored=read(ngp)
  assert sha(path)==item['sha256'] and sha(ngp)==item['graph_sha256'] and equiv(graph,stored)
  assert p['world']==w and p['source']['sha256']==v['source_sha256'] and len(p['corridors'])==item['directions']
  eidx={e['id']:e for e in stored['edges']}
  for c in p['corridors']:
   assert 0<c['road_anchor_distance_m']<=MAX_ROUTE_M and all(0<=d<=ANCHOR_RADIUS_M for d in c['anchor_offsets_m'])
   assert any(cid in ids for cid in (c['from_city_id'],c['to_city_id']))
   for k,i in [('from',0),('to',1)]:
    city=cities[(w,c[k+'_city_id'])];assert city['country']==co
    xy=stored['coordinates'][str(c[k+'_road_node'])];assert round(distance(xy,[city['lon'],city['lat']]))==c['anchor_offsets_m'][i]
   if selected_ways is not None:
    match=[cid for cid in (c['from_city_id'],c['to_city_id']) if cid in selected_ways]
    assert match and any(selected_ways[cid]['way'] in {eidx[e]['way'] for e in c['source_edge_ids']} and c['from_road_node' if c['from_city_id']==cid else 'to_road_node']==selected_ways[cid]['anchor'] for cid in match)
  assert verify_pack(stored,p)==item['directions']
  seen.add(path.name);graphs.add(ngp.name);include(p,local)
 for item in v['packs']:
  if item['kind']!='access':checkpack(item,ng)
 exact_here=len(set(ids)&(set(local)-before));assert exact_here==v['after_exact_nodes'];exact+=exact_here
 left=[cid for cid in ids if cid not in local];assert left==v['remaining_after_exact_nodes'] and sel['target_count']==len(left)
 assert set(sel['selected'])==set(v['selected_city_ids']) and set(sel['selected'])<=set(left)
 coords={int(n):xy for n,xy in sel['coordinates'].items()};base={int(n):xy for n,xy in ng['coordinates'].items()};ways={int(wid):z for wid,z in sel['ways'].items()}
 assert all(n not in base or base[n]==xy for n,xy in coords.items())
 assert all(z['class'] in ('tertiary','tertiary_link','unclassified') for z in ways.values()) and not set(ways)&{e['way'] for e in ng['edges']}
 assert set(ways)=={wid for q in sel['selected'].values() for wid in q['ways']} and len(ways)==sel['selected_way_count']==v['selected_ways']
 core=connected_road_vertices(ng,seeds(local,w,co)) if ways else set()
 for cid,q in sel['selected'].items():
  assert 0<q['path_length_m']<=6000 and 0<q['full_way_length_m']<=12000 and 0<=q['anchor_distance_m']<=2500 and 1<=len(q['ways'])<=8
  assert q['join'] in core and q['join'] in base and q['anchor'] not in base and q['path'][0][0]==q['join'] and q['path'][-1][1]==q['anchor'] and q['path'][-1][2]==q['way']
  assert all(a[1]==b[0] for a,b in zip(q['path'],q['path'][1:])) and set(q['ways'])=={wid for a,b,wid in q['path']}
  for a,b,wid in q['path']:assert any((a,b)==(c,d) or (b,a)==(c,d) for c,d in zip(ways[wid]['nodes'],ways[wid]['nodes'][1:]))
  assert round(sum(distance(coords[a],coords[b]) for a,b,wid in q['path']))==q['path_length_m']
  assert round(sum(distance(coords[a],coords[b]) for wid in q['ways'] for a,b in zip(ways[wid]['nodes'],ways[wid]['nodes'][1:])))==q['full_way_length_m']
  assert round(distance(coords[q['anchor']],[cities[(w,cid)]['lon'],cities[(w,cid)]['lat']]))==q['anchor_distance_m']
 for item in v['packs']:
  if item['kind']=='access':checkpack(item,overlay(ng,sel),sel['selected'])
 assert set(v['linked_ids'])==set(ids)&(set(local)-before)
 targets.update((w,cid) for cid in ids);linked.update((w,cid) for cid in v['linked_ids']);connectors+=len(v['linked_ids'])-exact_here
 (r/'sources'/(n+'-receipt.json')).write_bytes(rp.read_bytes())
 print('VERIFIED',n,len(v['linked_ids']),flush=True)
assert seen=={p.name for p in (r/'prebuilt').glob('*.json') if not p.name.startswith('geo50-tertiary-')}
assert graphs=={p.name for p in (r/'graphs').glob('*.json') if not p.name.startswith('geo50-tertiary-')}
d={'regions_reviewed':sum(v['status']=='reviewed' for v in reports),'regions_held':sum(v['status']=='held' for v in reports),'regions_deferred':sum(v['status']=='deferred' for v in reports),'unique_targets_checked':len(targets),'new_city_candidates':len(linked),'exact_node_candidates':exact,'short_connector_candidates':connectors,'verified_source_bytes':source_bytes,'positive_packs':len(seen),'passed':True}
(r/'primary-validation.json').write_text(json.dumps(d,indent=2));print(d)
