"""Reclaim only fully replayed, independently verified temporary extracts."""
import pathlib,json,hashlib,zipfile,re
r=pathlib.Path('geo00837');m=json.load(open(r/'manifest.json'))
def sha(p):return hashlib.file_digest(p.open('rb'),'sha256').hexdigest()
def headers(p):
 h={};status=''
 for line in p.read_text().splitlines():
  if line.startswith('HTTP/'):status=line;h={}
  elif ':' in line:
   k,v=line.split(':',1);h[k.lower()]=v.strip()
 return status,h
records=[];files=[]
for g in m['selected']:
 n=g['file_stem'];raw=r/'sources'/(n+'.osm.pbf');rec=r/'sources'/(n+'-receipt.json');gp=r/'graphs'/(n+'-candidates.json');pack=r/'prebuilt'/(n+'-candidates-actual-corridors.json')
 if not (raw.exists() and rec.exists() and gp.exists() and pack.exists()):continue
 d=json.load(rec.open());graph=json.load(gp.open());p=json.load(pack.open())
 assert d['status']=='complete-source' and d['source_url']==g['url']==graph['source']['url'] and d['received_bytes']==raw.stat().st_size==graph['source']['bytes']==d['get_content_length'] and d['sha256']==sha(raw)==graph['source']['sha256']==p['source']['sha256'] and d['snapshot']==graph['source']['snapshot']
 cursor=0;hs=[]
 for a,b in d['verified_ranges']:
  hpath=r/'sources'/f'{n}-{a}-headers.txt';status,h=headers(hpath)
  assert a==cursor and re.match(r'HTTP/\S+ 206(?: |$)',status) and h['etag']==d['etag'] and h['content-range']==f'bytes {a}-{b}/{d["received_bytes"]}' and int(h['content-length'])==b-a+1
  cursor=b+1;hs.append(hpath)
 assert cursor==d['received_bytes']
 records.append({'region':n,'bytes':cursor,'source_sha256':d['sha256'],'verified_ranges':len(hs),'graph_sha256':sha(gp),'receipt_sha256':sha(rec),'pass':True})
 files.extend([gp,rec,pack,*hs])
zpath=r/'released-raw-checkpoint.zip'
with zipfile.ZipFile(zpath,'x',zipfile.ZIP_DEFLATED,compresslevel=3) as z:
 for p in files:z.write(p,str(p.relative_to(r)))
 z.writestr('independent-source-audit.json',json.dumps(records,indent=2))
with zipfile.ZipFile(zpath) as z:
 assert z.testzip() is None
 for p in files:assert hashlib.sha256(z.read(str(p.relative_to(r)))).hexdigest()==sha(p)
audit={'checkpoint_sha256':sha(zpath),'sources':records,'bytes_reclaimed':sum(x['bytes'] for x in records)}
(r/'released-raw-audit.json').write_text(json.dumps(audit,indent=2))
for x in records:(r/'sources'/(x['region']+'.osm.pbf')).unlink()
print('Released verified raw cache',len(records),audit['bytes_reclaimed'],flush=True)
