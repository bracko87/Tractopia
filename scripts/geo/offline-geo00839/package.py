import pathlib,zipfile,hashlib,json,sys
r=pathlib.Path('geo00839');f=r/'final';old=pathlib.Path('geo00837')
out=pathlib.Path('/mnt/data/Tractopia-GEO-008.39-'+('Compact-Road-Expansion' if all(x['status']=='prepared' for x in json.load(open(r/'target-review.json'))) else 'Partial-Road-Checkpoint')+'.zip')
with zipfile.ZipFile(out,'x',zipfile.ZIP_DEFLATED,compresslevel=5) as z:
 for p in sorted(f.glob('*.json')):z.write(p,p.name)
 for p in sorted(r.glob('*.json')):
  if p.name not in {'eu-catalogue.json','na-catalogue.json'}:z.write(p,'workflow/'+p.name)
 for p in sorted(r.glob('*.py')):z.write(p,'workflow/'+p.name)
 for p in sorted(r.glob('*.sh')):z.write(p,'workflow/'+p.name)
 for p in sorted((r/'scripts').glob('*.py')):z.write(p,'verified-geo-scripts/'+p.name)
 z.write(r/'scripts/requirements.txt','verified-geo-scripts/requirements.txt')
 for p in sorted((r/'logs').glob('*.log')):z.write(p,'verification/'+p.name)
 for p in sorted((r/'sources').glob('*.json')):z.write(p,'source-receipts/'+p.name)
 for p in sorted((r/'sources').glob('*headers.txt')):z.write(p,'source-receipts/'+p.name)
 for p in sorted((r/'sources').glob('*-head.txt')):z.write(p,'source-receipts/'+p.name)
 for p in sorted((r/'sources').glob('held-*/*.txt')):z.write(p,'held-source-receipts/'+str(p.relative_to(r/'sources')))
 # Prior generic graphs stay in the exact referenced GEO-008.36 Library package.
 for p in sorted((r/'fresh-graphs').glob('*.json')):z.write(p,'prepared-graphs/'+p.name)
 for p in sorted((r/'access').glob('*.json')):z.write(p,'access-evidence/'+p.name)
 for p in sorted((pathlib.Path('geo00837')/'sources').glob('*-receipt.json')):
  if p.stem.removesuffix('-receipt') in {'ukraine','central-fed-district','ontario'}:z.write(p,'access-source-receipts/'+p.name)
 for p in sorted((r/'profile').rglob('*.json')):
  if p.is_file():z.write(p,'profile/'+str(p.relative_to(r/'profile')))
 z.write(old/'geofabrik-index.json','source-index/geofabrik-index.json')
 z.write(r/'README.md','README.md')
with zipfile.ZipFile(out) as z:
 assert z.testzip() is None
 print('verified',len(z.namelist()),'entries',out.stat().st_size,hashlib.file_digest(out.open('rb'),'sha256').hexdigest())
