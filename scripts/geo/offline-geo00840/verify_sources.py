"""Recheck checkpoint bytes, exact accepted range receipts and source graph identities."""
import json,pathlib,hashlib,zipfile,re,shutil
r=pathlib.Path('geo00840');sha=lambda p:hashlib.file_digest(p.open('rb'),'sha256').hexdigest()
def parse(p):
 h={};status=''
 for line in p.read_text().splitlines():
  if line.startswith('HTTP/'):status=line;h={}
  elif ':' in line:
   k,v=line.split(':',1);h[k.lower()]=v.strip()
 return status,h
results=[];reviews={x['region']:x for x in json.load(open(r/'target-review.json'))}
for g in json.load(open(r/'manifest.json'))['selected']:
 n=g['file_stem'];review=reviews[n]
 if review['status']!='prepared':
  # Do not let an incomplete source enter final candidate expansion.
  held=r/'held-artifacts';held.mkdir(exist_ok=True)
  for d in ('graphs','prebuilt'):
   for p in (r/d).glob('*candidates*'):
    if p.name.startswith(n+'-candidates') or p.name.startswith('geo40-recover-'+n+'-') or p.name.startswith('geo40-access-'+n+'-'):
     (held/d).mkdir(exist_ok=True);p.rename(held/d/p.name)
  results.append({'region':n,'bytes':0,'verified_ranges':0,'graph_prepared':False,'pass':False,'reason':review.get('reason')});continue
 a=json.load(open(r/'sources'/(n+'-checkpoint-audit.json')));assert a==review['source_audit']
 cp=pathlib.Path('/mnt/data')/f'Tractopia-GEO40-{n}-local-checkpoint.zip';assert sha(cp)==a['checkpoint_sha256']
 gp=r/'graphs'/(n+'-candidates.json');rp=r/'sources'/(n+'-receipt.json');assert sha(gp)==a['graph_sha256'] and sha(rp)==a['receipt_sha256']
 with zipfile.ZipFile(cp) as z:
  assert z.testzip() is None
  assert set(z.namelist())==set(a['checkpoint_files'])
  for name,digest in a['checkpoint_files'].items():
   assert hashlib.sha256(z.read(name)).hexdigest()==digest
   f=next((r/d/name for d in ('graphs','prebuilt','access','sources') if (r/d/name).is_file()));assert sha(f)==digest
 rec=json.load(rp.open());graph=json.load(gp.open());assert rec['source_url']==g['url'] and rec['received_bytes']==rec['get_content_length']==g['source_bytes']==a['bytes'] and rec['status']=='complete-source'
 assert (graph['source']['url'],graph['source']['bytes'],graph['source']['snapshot'],graph['source']['sha256'])==(rec['source_url'],rec['received_bytes'],rec['snapshot'],rec['sha256']) and rec['sha256']==a['source_sha256']
 if rec.get('identity_method')=='official-md5':
  official=r/'sources'/(n+'-official-md5.txt');assert rec['official_md5']==rec['verified_md5']==official.read_text().split()[0].lower() and re.fullmatch('[0-9a-f]{32}',rec['official_md5'])
 cursor=0
 for start,end in rec['verified_ranges']:
  status,h=parse(r/'sources'/f'{n}-{start}-headers.txt')
  assert start==cursor and re.match(r'HTTP/\S+ 206(?: |$)',status) and h['etag']==(rec['range_etags'][str(start)] if rec.get('identity_method')=='official-md5' else rec['etag']) and h['content-range']==f'bytes {start}-{end}/{rec["received_bytes"]}' and int(h['content-length'])==end-start+1
  cursor=end+1
 assert cursor==rec['received_bytes'] and len(rec['verified_ranges'])==a['verified_ranges']
 results.append(a)
(r/'source-validation.json').write_text(json.dumps(results,indent=2));print('PASS',sum(x['pass'] for x in results),'source identities',sum(x['bytes'] for x in results),'bytes',sum(x['verified_ranges'] for x in results),'verified ranges')
