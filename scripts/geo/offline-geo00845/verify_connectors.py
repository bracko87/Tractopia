"""Independent connector identity and overlay reconstruction, then route replay."""
import pathlib,json,hashlib
from compact_access import overlay
from actual_catalogue import verify_pack
r=pathlib.Path('geo00845');old=pathlib.Path('geo00844')
def load(p):return json.load(p.open())
def sha(p):return hashlib.file_digest(p.open('rb'),'sha256').hexdigest()
m=load(r/'manifest.json');reports=load(r/'connector-review.json');assert len(m)==len(reports) and {x['region'] for x in m}=={x['region'] for x in reports}
seen=set();graphs=set();targets=set();selected=set();linked=set()
for v in reports:
 if v['status']!='reviewed':
  assert not v.get('packs');continue
 n=v['region'];gpath=old/'graphs'/(n+'-candidates.json');raw=old/'raw-cache'/(n+'.osm.pbf');rec=load(old/'sources'/(n+'-receipt.json'));ap=r/'access'/(n+'-selection.json')
 assert sha(gpath)==v['base_graph_sha256'] and sha(raw)==v['source_sha256']==rec['sha256'] and sha(ap)==v['selection_sha256']
 g=load(gpath);sel=load(ap);assert sel['source_sha256']==g['source']['sha256']
 assert set(sel['selected'])==set(v['selected_city_ids']) and set(sel['selected'])<=set(v['target_ids'])
 assert all(0<q['way_length_m']<=6000 and 0<=q['anchor_distance_m']<=2500 and q['class'] in ('tertiary','tertiary_link','unclassified') for q in sel['selected'].values())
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
   assert match and any(sel['selected'][cid]['way'] in {index[e]['way'] for e in c['source_edge_ids']} for cid in match)
  assert verify_pack(ng,p)==item['directions'];seen.add(path.name);graphs.add(ngp.name)
assert seen=={p.name for p in (r/'prebuilt').glob('*.json')}
assert graphs=={p.name for p in (r/'graphs').glob('*.json')}
d={'regions_reviewed':sum(v['status']=='reviewed' for v in reports),'regions_held':sum(v['status']!='reviewed' for v in reports),'unique_targets_checked':len(targets),'cities_with_selected_connector':len(selected),'new_city_candidates':len(linked),'selected_connector_ways':sum(v.get('selected_ways',0) for v in reports if v['status']=='reviewed'),'positive_packs':len(seen),'passed':True}
(r/'review-validation.json').write_text(json.dumps(d,indent=2));print(d)
