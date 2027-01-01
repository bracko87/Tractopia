"""Resume exact bounded byte ranges, accept only publisher checksum matching full source."""
import collections,concurrent.futures,hashlib,json,pathlib,re,shutil,subprocess,sys
import osmium
r=pathlib.Path('geo00841');n=sys.argv[1];g=next(x for x in json.load(open(r/'manifest.json'))['selected'] if x['source_id']==n);head=r/'sources'/(n+'-head.txt');raw=r/'sources'/(n+'.osm.pbf');official=r/'sources'/(n+'-official-md5.txt');expected=official.read_text().split()[0].lower();assert re.fullmatch('[0-9a-f]{32}',expected)
def parse(p):
 h={};status=''
 if not p.exists():return status,h
 for line in p.read_text().splitlines():
  if line.startswith('HTTP/'):status=line;h={}
  elif ':' in line:
   k,v=line.split(':',1);h[k.lower()]=v.strip()
 return status,h
status,h=parse(head);u=[line.split(': ',1)[1].strip() for line in head.read_text().splitlines() if line.lower().startswith('location: ')][-1];assert u.startswith('https://download.geofabrik.de/') and re.search(r'-\d{6}\.osm\.pbf$',u);assert int(h['content-length'])==g['source_bytes'];length=g['source_bytes'];size=raw.stat().st_size if raw.exists() else 0;assert size%(32*1024**2)==0 and size<=length
assert shutil.disk_usage(r).free>=length-size+240*1024**2,'free disk guard'
ranges=[(a,min(a+32*1024**2,length)-1) for a in range(0,length,32*1024**2)]
def valid(a,b,hdr,p=None):
 status,hh=parse(hdr);return re.match(r'HTTP/\S+ 206(?: |$)',status) and hh.get('etag','').startswith('"') and hh.get('content-range')==f'bytes {a}-{b}/{length}' and int(hh.get('content-length','0'))==b-a+1 and (p is None or p.exists() and p.stat().st_size==b-a+1)
for a,b in ranges:
 if b>=size:break
 assert valid(a,b,r/'sources'/f'{n}-{a}-headers.txt')
def part(ab):
 a,b=ab;hdr=r/'sources'/f'{n}-{a}-headers.txt';p=r/'sources'/f'{n}-{a}.part';num=b-a+1
 if valid(a,b,hdr,p):return p
 for attempt in range(3):
  c=subprocess.run(['curl','-fLsS','--max-time','110','--max-filesize',str(num),'--range',f'{a}-{b}','-D',str(hdr),u+f'?range-start={a}&range-end={b}&geo41-md5={attempt}','-o',str(p)],capture_output=True,text=True)
  if c.returncode==0 and valid(a,b,hdr,p):return p
 raise RuntimeError(f'Incomplete exact range {a}-{b}')
left=[ab for ab in ranges if ab[0]>=size];print(n,'start',size,length,flush=True)
with raw.open('ab') as f,concurrent.futures.ThreadPoolExecutor(max_workers=6) as ex:
 for i in range(0,len(left),6):
  for p in ex.map(part,left[i:i+6]):
   with p.open('rb') as src:shutil.copyfileobj(src,f)
   p.unlink()
  f.flush();print(n,'bytes',f.tell(),length,flush=True)
assert raw.stat().st_size==length;actual=hashlib.file_digest(raw.open('rb'),'md5').hexdigest();assert actual==expected,'Whole source differs from official checksum'
with osmium.io.Reader(osmium.io.File(str(raw),'pbf')) as reader:
 header=reader.header();stamp=header.get('osmosis_replication_timestamp');base_url=header.get('osmosis_replication_base_url')
assert stamp and base_url.startswith('https://download.geofabrik.de/')
rec={'source_url':g['url'],'fixed_source_url':u,'received_bytes':length,'planned_bytes':length,'get_content_length':length,'etag':h['etag'],'snapshot':stamp,'replication_base_url':base_url,'sha256':hashlib.file_digest(raw.open('rb'),'sha256').hexdigest(),'status':'complete-source','verified_ranges':ranges,'identity_method':'official-md5','official_md5':expected,'verified_md5':actual,'official_md5_url':u+'.md5','range_etags':{str(a):parse(r/'sources'/f'{n}-{a}-headers.txt')[1]['etag'] for a,b in ranges}}
(r/'sources'/(n+'-receipt.json')).write_text(json.dumps(rec,indent=2));print(n,'TRANSFER PASS',rec['sha256'],flush=True)
