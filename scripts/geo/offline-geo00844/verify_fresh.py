"""Reconcile accepted source receipts, local source bytes and new pack identities."""
import pathlib,json,hashlib
r=pathlib.Path('geo00844')
def load(p):return json.load(p.open())
def sha(p,alg='sha256'):return hashlib.file_digest(p.open('rb'),alg).hexdigest()
selected=load(r/'fresh-manifest.json');fresh=load(r/'fresh-review.json')
assert len(fresh)==len(selected) and {x['source_id'] for x in fresh}=={x['source_id'] for x in selected}
seen=set();aliases=set();targets=set();linked=set();source_bytes=0
for v in fresh:
 if v['status']!='prepared':
  continue
 n=v['region'];rec=load(r/'sources'/(n+'-receipt.json'));raw=r/'raw-cache'/(n+'.osm.pbf')
 assert raw.stat().st_size==rec['received_bytes'] and sha(raw)==rec['sha256']==v['source_sha256'] and sha(raw,'md5')==rec['official_md5']==rec['verified_md5']
 assert sha(r/'graphs'/(n+'-candidates.json'))==v['graph_sha256']
 source_bytes+=rec['received_bytes']
 targets.update((v['world'],x) for x in v['target_ids']);linked.update((v['world'],x) for x in v['linked_ids'])
 for p in v['packs']:
  path=r/'prebuilt'/p['pack'];g=r/'graphs'/(p['stem']+'.json');pack=load(path)
  assert sha(path)==p['sha256'] and sha(g)==v['graph_sha256'] and pack['source']['sha256']==rec['sha256'] and pack['world']==v['world'] and len(pack['corridors'])==p['directions']
  assert all(0<=d<=2500 for c in pack['corridors'] for d in c['anchor_offsets_m'])
  if p['stem'].startswith('geo44-rebuild-'):assert all(c['road_anchor_distance_m']<=150000 for c in pack['corridors'])
  seen.add(path.name);aliases.add(g.name)
assert seen=={p.name for p in (r/'prebuilt').glob('*.json')}
assert aliases=={p.name for p in (r/'graphs').glob('*.json')}
d={'fresh_sources_prepared':sum(v['status']=='prepared' for v in fresh),'fresh_sources_held':sum(v['status']!='prepared' for v in fresh),'target_cities_checked':len(targets),'new_city_candidates_before_dedup':len(linked),'verified_source_bytes':source_bytes,'packs_verified':len(seen),'passed':True}
(r/'review-validation.json').write_text(json.dumps(d,indent=2));print(d)
