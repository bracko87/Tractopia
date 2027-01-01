"""Independent exact-source and route replay for alternate-junction packs."""
import hashlib,json,pathlib,zipfile
from actual_catalogue import verify_pack
from prepare_osm import distance
r=pathlib.Path('geo00841');sha=lambda p:hashlib.file_digest(p.open('rb'),'sha256').hexdigest();results=[]
for src in sorted((r/'logs').glob('*-alternate-review.json')):
 q=json.load(src.open());n=q['region'];gp=r/'graphs'/(n+'-candidates.json');assert sha(gp)==q['graph_sha256'];graph=json.load(gp.open());assert graph['source']['sha256']==q['source_sha256']
 if q['directions']:
  pp=r/'prebuilt'/f'geo41-alt-{n}-candidates-actual-corridors.json';cp=pathlib.Path('/mnt/data')/f'Tractopia-GEO41-alt-{n}-local-checkpoint.zip';assert sha(pp)==q['pack_sha256'] and sha(cp)==q['checkpoint_sha256']
  with zipfile.ZipFile(cp) as z:assert z.testzip() is None and hashlib.sha256(z.read(pp.name)).hexdigest()==sha(pp)
  p=json.load(pp.open());assert verify_pack(graph,p)==q['directions'];assert all(distance(c['coordinate'],graph['junctions'][str(c['candidate_road_node'])])<=2500 for c in p['cities'])
 results.append(q)
for q in json.load(open(r/'cached-alternate-review.json')) if (r/'cached-alternate-review.json').exists() else []:
 if q['status']!='reviewed':continue
 n=q['region'];gp=r/'prior-graphs'/(n+'-candidates.json');assert sha(gp)==q['graph_sha256'];graph=json.load(gp.open());assert graph['source']['sha256']==q['source_sha256'];z=pathlib.Path('/mnt/data')/q['saved_package'];assert sha(z)==q['archive_sha256']
 with zipfile.ZipFile(z) as archive:assert hashlib.sha256(archive.read(q['archive_member'])).hexdigest()==q['graph_sha256']
 if q.get('directions'):
  pp=r/'prebuilt'/f'geo41-alt-cache-{n}-candidates-actual-corridors.json';assert sha(pp)==q['pack_sha256'];p=json.load(pp.open());assert verify_pack(graph,p)==q['directions'];assert all(distance(c['coordinate'],graph['junctions'][str(c['candidate_road_node'])])<=2500 for c in p['cities'])
 results.append(q)
(r/'alternate-validation.json').write_text(json.dumps(results,indent=2));print('Verified',len(results),'alternate-junction reviews;',sum(x.get('directions',0) for x in results),'directions')
