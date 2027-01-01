"""Independent connector identity and overlay reconstruction, then route replay."""
import pathlib,json,hashlib,collections
from compact_access import overlay
from actual_catalogue import verify_pack,normalize
from prepare_osm import distance
from select_access_ways import connected_road_vertices
r=pathlib.Path('geo00846');old=pathlib.Path('geo00844')
def load(p):return json.load(p.open())
def sha(p):return hashlib.file_digest(p.open('rb'),'sha256').hexdigest()
m=load(r/'manifest.json');reports=load(r/'connector-review.json');assert len(m)==len(reports) and {x['region'] for x in m}=={x['region'] for x in reports}
seen=set();graphs=set();targets=set();selected=set();linked=set()
covered=collections.defaultdict(lambda:collections.defaultdict(set))
def include(p):
 for c in p['corridors']:
  for k,i in [('from',0),('to',-1)]:covered[p['world']][c[k+'_city_id']].add((c[k+'_road_node'],tuple(c['display_points'][i])))
for f in pathlib.Path('geo00845/final').glob('*-actual-corridors.json'):include(load(f))
for v in reports:
 if v['status']!='reviewed':
  assert not v.get('packs');continue
 n=v['region'];gpath=old/'graphs'/(n+'-candidates.json');raw=old/'raw-cache'/(n+'.osm.pbf');rec=load(old/'sources'/(n+'-receipt.json'));ap=r/'access'/(n+'-selection.json')
 assert sha(gpath)==v['base_graph_sha256'] and sha(raw)==v['source_sha256']==rec['sha256'] and sha(ap)==v['selection_sha256']
 g=load(gpath);sel=load(ap);assert sel['source_sha256']==g['source']['sha256']
 assert set(sel['selected'])==set(v['selected_city_ids']) and set(sel['selected'])<=set(v['target_ids'])
 coords={int(n):xy for n,xy in sel['coordinates'].items()};base={int(n):xy for n,xy in g['coordinates'].items()};ways={int(w):z for w,z in sel['ways'].items()}
 assert all(n not in base or base[n]==xy for n,xy in coords.items())
 assert all(z['class'] in ('tertiary','tertiary_link','unclassified') for z in ways.values())
 assert not set(ways)&{e['way'] for e in g['edges']}
 assert set(ways)=={w for q in sel['selected'].values() for w in q['ways']}
 cat,_=normalize(load(old/'restore/Tractopia-city-full.json'));cities={c['id']:c for x in cat['worlds'] if x['world']==v['world'] for c in x['cities']}
 seeds={cid:[{'node':n,'coordinate':list(xy)} for n,xy in points] for cid,points in covered[v['world']].items() if cities[cid]['country']==v['country']}
 core=connected_road_vertices(g,seeds)
 for cid,q in sel['selected'].items():
  assert 0<q['path_length_m']<=6000 and 0<q['full_way_length_m']<=12000 and 0<=q['anchor_distance_m']<=2500 and 1<=len(q['ways'])<=8
  assert q['join'] in core and q['join'] in base and q['anchor'] not in base and q['path'][0][0]==q['join'] and q['path'][-1][1]==q['anchor'] and q['path'][-1][2]==q['way']
  assert all(a[1]==b[0] for a,b in zip(q['path'],q['path'][1:]))
  assert set(q['ways'])=={w for a,b,w in q['path']}
  for a,b,w in q['path']:
   assert any((a,b)==(x,y) or (a,b)==(y,x) for x,y in zip(ways[w]['nodes'],ways[w]['nodes'][1:]))
  assert round(sum(distance(coords[a],coords[b]) for a,b,w in q['path']))==q['path_length_m']
  assert round(sum(distance(coords[a],coords[b]) for w in q['ways'] for a,b in zip(ways[w]['nodes'],ways[w]['nodes'][1:])))==q['full_way_length_m']
  assert round(distance(coords[q['anchor']],[cities[cid]['lon'],cities[cid]['lat']]))==q['anchor_distance_m']
 targets.update((v['world'],x) for x in v['target_ids']);selected.update((v['world'],x) for x in sel['selected']);linked.update((v['world'],x) for x in v['linked_ids'])
 assert set(v['linked_ids'])<=set(sel['selected'])
 for item in v['packs']:
  path=r/'prebuilt'/item['pack'];ngp=r/'graphs'/(item['stem']+'.json');p=load(path);ng=load(ngp)
  assert sha(path)==item['sha256'] and sha(ngp)==item['graph_sha256']
  # JSON normalization matches the stored version (selection may have integer dictionary keys).
  assert json.loads(json.dumps(overlay(g,sel)))==ng
  assert p['world']==v['world'] and p['source']['sha256']==v['source_sha256'] and len(p['corridors'])==item['directions']
  index={x['id']:x for x in ng['edges']}
  for c in p['corridors']:
   assert 0<c['road_anchor_distance_m']<=150000 and all(0<=d<=2500 for d in c['anchor_offsets_m'])
   match=[x for x in (c['from_city_id'],c['to_city_id']) if x in sel['selected']]
   assert match and any(sel['selected'][cid]['way'] in {index[e]['way'] for e in c['source_edge_ids']} and c['from_road_node' if c['from_city_id']==cid else 'to_road_node']==sel['selected'][cid]['anchor'] for cid in match)
  assert verify_pack(ng,p)==item['directions'];seen.add(path.name);graphs.add(ngp.name);include(p)
assert seen=={p.name for p in (r/'prebuilt').glob('*.json')}
assert graphs=={p.name for p in (r/'graphs').glob('*.json')}
d={'regions_reviewed':sum(v['status']=='reviewed' for v in reports),'regions_held':sum(v['status']!='reviewed' for v in reports),'unique_targets_checked':len(targets),'cities_with_selected_connector':len(selected),'new_city_candidates':len(linked),'selected_connector_ways':sum(v.get('selected_ways',0) for v in reports if v['status']=='reviewed'),'positive_packs':len(seen),'passed':True}
(r/'review-validation.json').write_text(json.dumps(d,indent=2));print(d)
