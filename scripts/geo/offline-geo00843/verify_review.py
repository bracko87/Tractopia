"""Verify held/accepted separation, archive references and new source checksums before full replay."""
import pathlib,json,hashlib,zipfile
r=pathlib.Path('geo00843');old=pathlib.Path('geo00842')
def load(p):return json.load(p.open())
def sha(p,alg='sha256'):return hashlib.file_digest(p.open('rb'),alg).hexdigest()
idx=load(old/'archive-index.json');rv=load(r/'neighbor-review.json');fresh=load(r/'fresh-review.json');refs=load(r/'archive-validation.json')
expected={k.removesuffix('-candidates.json') for k in idx if (old/'prior-graphs'/k).is_file()};assert len(rv)==len(expected) and {x['region'] for x in rv}==expected
seen=set();aliases=set();checked=set();targets=set();linked=set()
def check(v,source,digest):
 for p in v.get('packs',[]):
  path=r/'prebuilt'/p['pack'];g=r/'graphs'/(p['stem']+'.json');pack=load(path)
  assert sha(path)==p['sha256'] and sha(g)==digest and pack['source']['sha256']==source and pack['world']==v['world'] and len(pack['corridors'])==p['directions']
  assert all(0<=d<=2500 for c in pack['corridors'] for d in c['anchor_offsets_m'])
  if p['stem'].startswith(('geo43-neighbor-','geo43-rebuild-')):assert all(c['road_anchor_distance_m']<=150000 for c in pack['corridors'])
  seen.add(path.name);aliases.add(g.name)
for v in rv:
 if v['status']!='reviewed':
  assert not v.get('packs');continue
 name=v['region']+'-candidates.json';zp,mem,ref=idx[name]
 assert (v['saved_package'],v['archive_sha256'],v['archive_member'],v['library_file_id'])==(ref['filename'],ref['sha256'],mem,ref['library_file_id']) and refs[ref['filename']]['sha256']==ref['sha256']
 if zp not in checked:assert sha(pathlib.Path(zp))==ref['sha256'];checked.add(zp)
 targets.update((v['world'],x) for x in v['target_ids']);linked.update((v['world'],x) for x in v['linked_ids']);check(v,v['source_sha256'],v['graph_sha256'])
for v in fresh:
 if v['status']!='prepared':
  continue
 n=v['region'];rec=load(r/'sources'/(n+'-receipt.json'));raw=pathlib.Path('/mnt/data/geo43-source-cache')/(n+'.osm.pbf')
 assert raw.stat().st_size==rec['received_bytes'] and sha(raw)==rec['sha256']==v['source_sha256'] and sha(raw,'md5')==rec['official_md5']==rec['verified_md5']
 assert sha(r/'graphs'/(n+'-candidates.json'))==v['graph_sha256'];check(v,v['source_sha256'],v['graph_sha256'])
assert seen=={p.name for p in (r/'prebuilt').glob('*.json')}
assert aliases=={p.name for p in (r/'graphs').glob('*.json')}
d={'neighbor_graphs_reviewed':sum(x['status']=='reviewed' for x in rv),'neighbor_graphs_held':sum(x['status']!='reviewed' for x in rv),'neighbor_targets_checked':len(targets),'neighbor_targets_linked':len(linked),'archives_verified':len(checked),'fresh_sources_prepared':sum(v['status']=='prepared' for v in fresh),'fresh_sources_held':sum(v['status']!='prepared' for v in fresh),'packs_verified':len(seen),'passed':True}
(r/'review-validation.json').write_text(json.dumps(d,indent=2));print(d)
