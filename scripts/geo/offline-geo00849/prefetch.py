"""Rebuild selected exact publisher extracts; serial bounded graph construction."""
import collections,concurrent.futures,hashlib,json,pathlib,re,shutil,subprocess,sys,os
import osmium
from actual_catalogue import normalize,verify_pack
from alternate_anchors import alternate
from connect_catalogue import connect
from batch_selection import label_for
r=pathlib.Path('geo00849');rawdir=r/'raw-cache';base=pathlib.Path('geo00848/final')
def sha(p,alg='sha256'):return hashlib.file_digest(p.open('rb'),alg).hexdigest()
def load(p):return json.load(p.open())
def head(p):
 status='';h={}
 for line in p.read_text().splitlines():
  if line.startswith('HTTP/'):status=line;h={}
  elif ':' in line:
   k,v=line.split(':',1);h[k.lower()]=v.strip()
 return status,h
cat,_=normalize(load(pathlib.Path('geo00844/restore/Tractopia-city-full.json')));
for wcat in cat['worlds']:(r/(wcat['world']+'-catalogue.json')).write_text(json.dumps(wcat,separators=(',',':'),ensure_ascii=False))
cities={(w['world'],c['id']):c for w in cat['worlds'] for c in w['cities']}
selected=load(r/'selection.json')
assert sum(g['bytes'] for g in selected)<3500*1024**2
pass
def download(g):
 n=g['source_id'].replace('/','-');u=g['fixed_url'];length=g['bytes'];raw=rawdir/(n+'.osm.pbf');md5file=r/'sources'/(n+'-official-md5.txt')
 if raw.exists():
  rec=load(r/'sources'/(n+'-receipt.json'));assert raw.stat().st_size==length and sha(raw,'md5')==rec['official_md5'] and sha(raw)==rec['sha256']
  print(n,'REUSED VERIFIED SOURCE',length,flush=True);return raw,rec
 subprocess.run(['curl','-fsSL','--max-time','30',u+'.md5','-o',str(md5file)],check=True);expected=md5file.read_text().split()[0].lower();assert re.fullmatch('[0-9a-f]{32}',expected)
 ranges=[(a,min(a+32*1024**2,length)-1) for a in range(0,length,32*1024**2)]
 def part(ab):
  a,b=ab;p=rawdir/f'{n}-{a}.part';hdr=r/'sources'/f'{n}-{a}-headers.txt';num=b-a+1
  for i in range(3):
   c=subprocess.run(['curl','-fLsS','--max-time','95','--max-filesize',str(num),'--range',f'{a}-{b}','-D',str(hdr),u+f'?range-start={a}&range-end={b}&geo49={i}','-o',str(p)],capture_output=True,text=True);status,h=head(hdr)
   if c.returncode==0 and re.match(r'HTTP/\S+ 206(?: |$)',status) and h.get('content-range')==f'bytes {a}-{b}/{length}' and h.get('etag','').startswith('"') and p.stat().st_size==num:return p
  raise ValueError(f'Incomplete range {a}-{b}')
 assert shutil.disk_usage(rawdir).free>=length*2+200*1024**2
 with raw.open('xb') as f,concurrent.futures.ThreadPoolExecutor(max_workers=6) as ex:
  for i in range(0,len(ranges),6):
   for p in ex.map(part,ranges[i:i+6]):
    with p.open('rb') as src:shutil.copyfileobj(src,f)
   f.flush()
 h1=hashlib.sha256();h2=hashlib.md5()
 with raw.open('rb') as f:
  while chunk:=f.read(4*1024*1024):h1.update(chunk);h2.update(chunk)
 assert raw.stat().st_size==length and h2.hexdigest()==expected,'Source checksum mismatch'
 for a,b in ranges:(rawdir/f'{n}-{a}.part').unlink()
 with osmium.io.Reader(osmium.io.File(str(raw),'pbf')) as rd:
  h=rd.header();stamp=h.get('osmosis_replication_timestamp');url=h.get('osmosis_replication_base_url')
 assert stamp and url.startswith('https://download.geofabrik.de/')
 rec={'source_url':g['source_url'],'fixed_source_url':u,'received_bytes':length,'sha256':h1.hexdigest(),'official_md5':expected,'verified_md5':h2.hexdigest(),'snapshot':stamp,'replication_base_url':url,'verified_ranges':ranges,'status':'complete-source'}
 (r/'sources'/(n+'-receipt.json')).write_text(json.dumps(rec,indent=2));print(n,'DOWNLOAD PASS',length,flush=True)
 return raw,rec

with concurrent.futures.ThreadPoolExecutor(max_workers=3) as ex:
 futures={ex.submit(download,s):s for s in selected if not s.get('cached')}
 for f in concurrent.futures.as_completed(futures):
  try:f.result()
  except Exception as e:print('PREFETCH HELD',futures[f]['source_id'],repr(e),flush=True)
print('PREFETCH COMPLETE',flush=True)
