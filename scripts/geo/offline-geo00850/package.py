import pathlib,zipfile,hashlib,json
r=pathlib.Path('geo00850');f=r/'final';out=pathlib.Path('/mnt/data/Tractopia-GEO-008.50-Compact-Road-Expansion.zip')
with zipfile.ZipFile(out,'x',zipfile.ZIP_DEFLATED,compresslevel=5) as z:
 for p in sorted(f.glob('*.json')):z.write(p,p.name)
 for p in sorted(r.glob('*.json')):
  if p.name not in {'eu-catalogue.json','na-catalogue.json','geofabrik-index.json'}:z.write(p,'workflow/'+p.name)
 for p in sorted(r.glob('*.py')):z.write(p,'workflow/'+p.name)
 for p in sorted(r.glob('*.sh')):z.write(p,'workflow/'+p.name)
 for p in sorted((r/'scripts').glob('*.py')):z.write(p,'verified-geo-scripts/'+p.name)
 z.write(r/'scripts/requirements.txt','verified-geo-scripts/requirements.txt')
 for p in sorted((r/'logs').glob('*.log')):
  if p.name!='completion.log':z.write(p,'verification/'+p.name)
 for p in sorted((r/'sources').glob('*')):
  if p.is_file():z.write(p,'source-receipts/'+p.name)
 for p in sorted((r/'access').glob('*.json')):z.write(p,'access-evidence/'+p.name)
 for p in sorted((r/'proof').glob('*.json')):z.write(p,'verification-proof/'+p.name)
 for p in sorted((r/'graphs').glob('*.json')):
  if not p.is_symlink():z.write(p,'prepared-graphs/'+p.name)
 z.write(pathlib.Path('geo00844/baseline/source-index/geofabrik-index.json'),'source-index/geofabrik-index.json');z.write(r/'README.md','README.md')
with zipfile.ZipFile(out) as z:
 assert z.testzip() is None
 print('verified',len(z.namelist()),'entries',out.stat().st_size,hashlib.file_digest(out.open('rb'),'sha256').hexdigest())
