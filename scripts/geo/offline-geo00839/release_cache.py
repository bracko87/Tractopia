"""Release only owned, reproducible raw downloads after exact prior and new review check."""
import pathlib,json,hashlib,zipfile,sys
r=pathlib.Path('geo00839');prior=pathlib.Path('/mnt/data/Tractopia-GEO-008.38-Compact-Road-Expansion.zip')
sha=lambda p:hashlib.file_digest(p.open('rb'),'sha256').hexdigest()
assert sha(prior)=='7bdbd59cde973a6b424b65855a1117a3b56aaade5f96286d52eb5fbc7e1dbe99'
reviews={x['region']:x for x in json.load(open(r/'access-review.json'))}
auditpath=r/'released-cache-audit.json';audit=json.load(auditpath.open()) if auditpath.exists() else []
for n in sys.argv[1:]:
 a=reviews[n];assert a['status']=='reviewed'
 raw=pathlib.Path('geo00837/sources')/(n+'.osm.pbf');rec=raw.with_name(n+'-receipt.json');receipt=json.load(rec.open())
 if not raw.exists():continue
 assert sha(raw)==receipt['sha256'] and raw.stat().st_size==receipt['received_bytes']
 base=pathlib.Path('geo00838/graphs')/(n+'-candidates.json')
 with zipfile.ZipFile(prior) as z:
  assert hashlib.sha256(z.read('prepared-graphs/'+base.name)).hexdigest()==sha(base)
 paths=[r/'access'/(n+'-access-selection.json'),rec]
 if a['linked']:
  paths.extend([r/'graphs'/('geo39-access-'+n+'-candidates.json'),r/'prebuilt'/('geo39-access-'+n+'-candidates-actual-corridors.json')])
 checkpoint=pathlib.Path('/mnt/data')/('Tractopia-GEO39-'+n+'-local-cache.zip')
 with zipfile.ZipFile(checkpoint,'x',zipfile.ZIP_DEFLATED,compresslevel=5) as z:
  for p in paths:z.write(p,p.name)
 with zipfile.ZipFile(checkpoint) as z:
  assert z.testzip() is None
  for p in paths:assert hashlib.sha256(z.read(p.name)).hexdigest()==sha(p)
 audit.append({'region':n,'raw_bytes':raw.stat().st_size,'raw_sha256':receipt['sha256'],'fixed_source_url':receipt['fixed_source_url'],'prior_graph_sha256':sha(base),'checkpoint_sha256':sha(checkpoint),'checkpoint_files':{p.name:sha(p) for p in paths},'release_reason':'reproducible public raw download; verified prior saved graph and new access evidence checkpoint'})
 auditpath.write_text(json.dumps(audit,indent=2));raw.unlink();print('Released verified raw cache',n,flush=True)
