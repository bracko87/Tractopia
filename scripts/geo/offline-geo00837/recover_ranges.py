"""Retry only missing ranges of a failed large transfer; verify the original fixed source identity."""
from download_batch import *
import urllib.parse
n=sys.argv[1];g=next(x for x in manifest['selected'] if x['file_stem']==n);p=r/'sources'/(n+'-head.txt');status,h=parse(p)
assert re.match(r'HTTP/\S+ 200(?: |$)',status) and int(h['content-length'])==g['source_bytes'] and h['etag'].startswith('"')
u=g['url']
for line in p.read_text().splitlines():
 if line.lower().startswith('location: '):u=urllib.parse.urljoin(u,line.split(': ',1)[1].strip())
assert u.startswith('https://download.geofabrik.de/') and re.search(r'-\d{6}\.osm\.pbf$',u)
# Re-pin to the original size-probe ETag when the fixed-date HEAD cache identity is inconsistent.
# Every accepted range must match the new pinned ETag. Never combine versions.
if '--probe-etag' in sys.argv:
 probe=probes[(g['world'],g['source_id'])];assert probe['bytes']==g['source_bytes'] and probe['etag'].startswith('"')
 h['etag']=probe['etag'];h['last-modified']=probe['last_modified']
 print('Repinned range recovery',n,h['etag'],flush=True)
def recover(a,b):
 f=r/'sources'/f'{n}-{a}.part';hdr=r/'sources'/f'{n}-{a}-headers.txt';size=b-a+1
 def valid():
  if not hdr.exists() or not f.exists():return False
  status,h2=parse(hdr)
  return bool(re.match(r'HTTP/\S+ 206(?: |$)',status) and h2.get('etag')==h['etag'] and h2.get('content-range')==f'bytes {a}-{b}/{g["source_bytes"]}' and int(h2.get('content-length','0'))==size and f.stat().st_size==size)
 if valid():return f,a,b
 for i in range(5):
  q=u+'?range-start='+str(a)+'&range-end='+str(b)+'&recovery=37-'+str(i+1)
  c=subprocess.run(['curl','-fLsS','--max-time','150','--max-filesize',str(size),'-H','If-Range: '+h['etag'],'--range',f'{a}-{b}','-D',str(hdr),q,'-o',str(f)],capture_output=True,text=True)
  if c.returncode==0 and valid():return f,a,b
 raise RuntimeError(f'{n}: missing verified range {a}-{b}')
# Only assemble the complete verified input. The original sequential preparation
# worker may still be active; let a later bounded worker process this raw source.
def assemble(g,u,h,parts):
 n=g['file_stem'];raw=r/'sources'/(n+'.osm.pbf');rec=r/'sources'/(n+'-receipt.json');log=r/'logs'/(n+'-run.log')
 cursor=0
 with raw.open('xb') as f:
  for p,a,b in sorted(parts,key=lambda x:x[1]):
   assert a==cursor and p.stat().st_size==b-a+1
   with p.open('rb') as src:shutil.copyfileobj(src,f)
   cursor=b+1
 assert cursor==g['source_bytes']==raw.stat().st_size
 reader=osmium.io.Reader(osmium.io.File(str(raw),'pbf'))
 try:header=reader.header();stamp=header.get('osmosis_replication_timestamp');base=header.get('osmosis_replication_base_url')
 finally:reader.close()
 assert stamp and base and base.startswith('https://download.geofabrik.de/')
 rec.write_text(json.dumps({'source_url':g['url'],'fixed_source_url':u,'received_bytes':cursor,'planned_bytes':cursor,'get_content_length':cursor,'etag':h['etag'],'last_modified':h['last-modified'],'snapshot':stamp,'replication_base_url':base,'sha256':hashlib.file_digest(raw.open('rb'),'sha256').hexdigest(),'status':'complete-source','verified_ranges':[[a,b] for p,a,b in sorted(parts,key=lambda x:x[1])]},indent=2))
 for p,a,b in parts:p.unlink()
 with log.open('a') as f:f.write(f'Source ready {n} {cursor} {stamp}\n')
 print('Recovered complete source',n,cursor,flush=True)
try:
 with concurrent.futures.ThreadPoolExecutor(max_workers=6) as e:parts=list(e.map(lambda ab:recover(*ab),[(a,min(a+CHUNK,g['source_bytes'])-1) for a in range(0,g['source_bytes'],CHUNK)]))
 assemble(g,u,h,parts)
except Exception as e:held(g,e)
