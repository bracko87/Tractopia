"""Independent completeness, SHA-256 and exact-range audit of each prepared source."""
import json,pathlib,hashlib,re,zipfile
r=pathlib.Path('geo00838');manifest=json.load(open(r/'manifest.json'));results=[]
released={}
if (r/'released-raw-audit.json').exists():
 audit=json.load(open(r/'released-raw-audit.json'))
 zpath=r/'released-raw-checkpoint.zip'
 assert hashlib.file_digest(zpath.open('rb'),'sha256').hexdigest()==audit['checkpoint_sha256']
 with zipfile.ZipFile(zpath) as z:
  assert z.testzip() is None and json.loads(z.read('independent-source-audit.json'))==audit['sources']
 released={x['region']:x for x in audit['sources']}

def parse(p):
 h={};status=''
 for line in p.read_text().splitlines():
  if line.startswith('HTTP/'):status=line;h={}
  elif ':' in line:
   k,v=line.split(':',1);h[k.lower()]=v.strip()
 return status,h
for g in manifest['selected']:
 n=g['file_stem'];
 if not (r/'sources'/(n+'-receipt.json')).exists():
  results.append({'region':n,'bytes':0,'verified_ranges':0,'graph_prepared':False,'pass':False,'reason':'source-transfer-held'});continue
 rec=json.load(open(r/'sources'/(n+'-receipt.json')));raw=r/'sources'/(n+'.osm.pbf');gp=r/'graphs'/(n+'-candidates.json');graph=json.load(gp.open()) if gp.exists() else None
 assert rec['source_url']==g['url'] and rec['received_bytes']==rec['get_content_length'] and rec['status']=='complete-source'
 if raw.exists():assert rec['received_bytes']==raw.stat().st_size and rec['sha256']==hashlib.file_digest(raw.open('rb'),'sha256').hexdigest()
 else:
  x=released[n];assert x['pass'] and x['bytes']==rec['received_bytes'] and x['source_sha256']==rec['sha256']
  assert x['graph_sha256']==hashlib.file_digest(gp.open('rb'),'sha256').hexdigest() and x['receipt_sha256']==hashlib.file_digest((r/'sources'/(n+'-receipt.json')).open('rb'),'sha256').hexdigest()

 if graph:assert (graph['source']['url'],graph['source']['bytes'],graph['source']['snapshot'],graph['source']['sha256'])==(rec['source_url'],rec['received_bytes'],rec['snapshot'],rec['sha256'])
 if 'verified_ranges' in rec:
  cursor=0
  for a,b in rec['verified_ranges']:
   status,h=parse(r/'sources'/f'{n}-{a}-headers.txt')
   assert a==cursor and re.match(r'HTTP/\S+ 206(?: |$)',status) and h['etag']==rec['etag'] and h['content-range']==f'bytes {a}-{b}/{rec["received_bytes"]}' and int(h['content-length'])==b-a+1
   cursor=b+1
  assert cursor==rec['received_bytes']
 else:
  status,h=parse(r/'sources'/(n+'-headers.txt'));assert re.match(r'HTTP/\S+ 200(?: |$)',status) and int(h['content-length'])==rec['received_bytes']
 results.append({'region':n,'bytes':rec['received_bytes'],'source_sha256':rec['sha256'],'verified_ranges':len(rec.get('verified_ranges',[])),'graph_prepared':bool(graph),'pass':True})
(r/'source-validation.json').write_text(json.dumps(results,indent=2));print('PASS',sum(x['pass'] for x in results),'complete source identities',sum(x['bytes'] for x in results),'bytes',sum(x['verified_ranges'] for x in results),'verified ranges')
