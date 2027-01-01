"""Check archived graph and positive-pack identity before independent route replay."""
import hashlib,json,pathlib
r=pathlib.Path('geo00842')
load=lambda p:json.load(p.open())
sha=lambda p:hashlib.file_digest(p.open('rb'),'sha256').hexdigest()
m=load(r/'manifest.json'); reviews=load(r/'bulk-review.json'); idx=load(r/'archive-index.json'); archives=load(r/'archive-validation.json')
expected={(g['world'],g['source_id'],n.removesuffix('-candidates.json')) for g in m['groups'] for n in g['graphs']}
assert len(reviews)==len(expected) and {(x['world'],x['source_id'],x['region']) for x in reviews}==expected
seen=set(); aliases=set(); checked=set(); targets=set(); linked=set()
for v in reviews:
 if v['status']!='reviewed':
  assert not v.get('packs'),v
  continue
 name=v['region']+'-candidates.json'; zp,member,ref=idx[name]
 assert (v['saved_package'],v['archive_sha256'],v['archive_member'],v['library_file_id'])==(ref['filename'],ref['sha256'],member,ref['library_file_id'])
 assert archives[ref['filename']]['sha256']==ref['sha256']
 if zp not in checked:
  assert sha(pathlib.Path(zp))==ref['sha256'];checked.add(zp)
 ids=set(v['target_ids']); assert len(ids)==v['target_cities']
 targets.update((v['world'],x) for x in ids)
 actual=set();count=0
 for item in v.get('packs',[]):
  p=r/'prebuilt'/item['pack']; graph=r/'graphs'/(item['stem']+'.json')
  assert sha(p)==item['sha256'] and sha(graph)==v['graph_sha256']
  pack=load(p)
  assert pack['world']==v['world'] and pack['source']['sha256']==v['source_sha256']
  assert len(pack['corridors'])==item['directions']
  ends={str(c[k]) for c in pack['corridors'] for k in ('from_city_id','to_city_id')}
  actual.update(ids&ends);count+=item['directions'];seen.add(p.name);aliases.add(graph.name)
 assert actual==set(v['linked_ids']) and len(actual)==v['linked_targets'] and count==v['directions'],v
 linked.update((v['world'],x) for x in actual)
assert seen=={p.name for p in (r/'prebuilt').glob('*.json')}
assert aliases=={p.name for p in (r/'graphs').glob('*.json')}
d={'graph_reviews':len(reviews),'reviewed_graphs':sum(x['status']=='reviewed' for x in reviews),'held_graphs':sum(x['status']!='reviewed' for x in reviews),'unique_targets_checked':len(targets),'unique_targets_with_candidate':len(linked),'verified_archives':len(checked),'positive_packs':len(seen),'passed':True}
(r/'bulk-validation.json').write_text(json.dumps(d,indent=2));print(d)
