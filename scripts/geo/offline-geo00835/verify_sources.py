"""Independent completeness, SHA-256 and exact-range audit of each prepared source."""
import json,pathlib,hashlib,re
r=pathlib.Path('geo00835');manifest=json.load(open(r/'manifest.json'));results=[]
def parse(p):
 h={};status=''
 for line in p.read_text().splitlines():
  if line.startswith('HTTP/'):status=line;h={}
  elif ':' in line:
   k,v=line.split(':',1);h[k.lower()]=v.strip()
 return status,h
for g in manifest['selected']:
 n=g['file_stem'];rec=json.load(open(r/'sources'/(n+'-receipt.json')));raw=r/'sources'/(n+'.osm.pbf');graph=json.load(open(r/'graphs'/(n+'-candidates.json')))
 assert rec['source_url']==g['url']==graph['source']['url'] and rec['received_bytes']==raw.stat().st_size==graph['source']['bytes']==rec['get_content_length'] and rec['snapshot']==graph['source']['snapshot'] and rec['sha256']==graph['source']['sha256']==hashlib.file_digest(raw.open('rb'),'sha256').hexdigest() and rec['status']=='complete-source'
 if 'verified_ranges' in rec:
  cursor=0
  for a,b in rec['verified_ranges']:
   status,h=parse(r/'sources'/f'{n}-{a}-headers.txt')
   assert a==cursor and re.match(r'HTTP/\S+ 206(?: |$)',status) and h['etag']==rec['etag'] and h['content-range']==f'bytes {a}-{b}/{rec["received_bytes"]}' and int(h['content-length'])==b-a+1
   cursor=b+1
  assert cursor==rec['received_bytes']
 else:
  status,h=parse(r/'sources'/(n+'-headers.txt'));assert re.match(r'HTTP/\S+ 200(?: |$)',status) and int(h['content-length'])==rec['received_bytes']
 results.append({'region':n,'bytes':rec['received_bytes'],'source_sha256':rec['sha256'],'verified_ranges':len(rec.get('verified_ranges',[])),'pass':True})
(r/'source-validation.json').write_text(json.dumps(results,indent=2));print('PASS',len(results),'complete source identities',sum(x['bytes'] for x in results),'bytes',sum(x['verified_ranges'] for x in results),'verified ranges')
