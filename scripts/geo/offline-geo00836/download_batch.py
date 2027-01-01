"""Bounded parallel transfer of complete, identity-checked Geofabrik extracts."""
import pathlib,json,subprocess,re,hashlib,concurrent.futures,shutil,sys,os
import osmium
r=pathlib.Path('geo00836');manifest=json.load(open(r/'manifest.json'));probes={(x['world'],x['source_id']):x for x in json.load(open(r/'sources/size-probes.json'))}
CHUNK=32*1024**2

def parse(p):
 h={};status=''
 for line in p.read_text().splitlines():
  if line.startswith('HTTP/'):status=line;h={}
  elif ':' in line:
   k,v=line.split(':',1);h[k.lower()]=v.strip()
 return status,h

def identity(g):
 n=g['file_stem'];p=r/'sources'/(n+'-head.txt');c=subprocess.run(['curl','-fsIL','--max-time','35','-D',str(p),'-o','/dev/null','-w','%{url_effective}',g['url']],capture_output=True,text=True)
 status,h=parse(p);x=probes[(g['world'],g['source_id'])];u=c.stdout.strip()
 assert c.returncode==0 and re.match(r'HTTP/\S+ 200(?: |$)',status) and int(h.get('content-length','0'))==g['source_bytes'] and h['etag'].startswith('"') and u.startswith('https://download.geofabrik.de/') and re.search(r'-\d{6}\.osm\.pbf$',u),(n,'source identity mismatch')
 if h.get('etag')!=x.get('etag'):print('Repinned complete HEAD identity',n,x.get('etag'),h.get('etag'),flush=True)
 return g,u,h

def part(g,u,h,a,b):
 n=g['file_stem'];p=r/'sources'/f'{n}-{a}.part';hdr=r/'sources'/f'{n}-{a}-headers.txt';size=b-a+1
 for attempt in range(2):
  q=u+'?range-start='+str(a)+'&range-end='+str(b)+(('&retry='+str(attempt)) if attempt else '')
  c=subprocess.run(['curl','-fLsS','--max-time','150','--max-filesize',str(size),'-H','If-Range: '+h['etag'],'--range',f'{a}-{b}','-D',str(hdr),q,'-o',str(p)],capture_output=True,text=True)
  status,h2=parse(hdr)
  if c.returncode==0 and re.match(r'HTTP/\S+ 206(?: |$)',status) and h2.get('etag')==h['etag'] and h2.get('content-range')==f'bytes {a}-{b}/{g["source_bytes"]}' and int(h2.get('content-length','0'))==size and p.stat().st_size==size:
   return p,a,b
  print('range retry/held',n,a,b,attempt,c.returncode,status,flush=True)
 raise RuntimeError(f'{n}: incomplete range {a}-{b}')

def prepare(g,u,h,parts):
 n=g['file_stem'];raw=r/'sources'/(n+'.osm.pbf');rec=r/'sources'/(n+'-receipt.json');graph=r/'graphs'/(n+'-candidates.json');log=r/'logs'/(n+'-run.log')
 try:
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
  rec.write_text(json.dumps({'source_url':g['url'],'fixed_source_url':u,'received_bytes':cursor,'planned_bytes':cursor,'get_content_length':cursor,'etag':h['etag'],'last_modified':h.get('last-modified'),'snapshot':stamp,'replication_base_url':base,'sha256':hashlib.file_digest(raw.open('rb'),'sha256').hexdigest(),'status':'complete-source','verified_ranges':[[a,b] for p,a,b in sorted(parts,key=lambda x:x[1])]},indent=2))
  for p,a,b in parts:p.unlink()
  log.write_text(f'Source ready {n} {cursor} {stamp}\n');print('Source ready',n,cursor,flush=True)
  cmd=[sys.executable,str(r/'scripts/prepare_osm.py'),'--source',str(raw),'--source-url',g['url'],'--world',g['world'],'--country',g['country'],'--region',g['region'],'--catalogue',str(r/(g['world']+'-catalogue.json')),'--major-secondary','--source-plan-batch','--bounds',*map(str,g['bounds']),'--out',str(graph)]
  with (r/'logs'/(n+'-prepare.log')).open('w') as f:c=subprocess.run(cmd,stdout=f,stderr=subprocess.STDOUT)
  assert c.returncode==0
  with log.open('a') as f:f.write(f'Prepared {n} {graph.stat().st_size}\n')
  print('Prepared',n,graph.stat().st_size,flush=True)
 except Exception as e:
  with log.open('a') as f:f.write('HELD: '+str(e)+'\n')
  print('HELD',n,str(e),flush=True)

def held(g,e):
 n=g['file_stem'];(r/'logs'/(n+'-run.log')).write_text('HELD: '+str(e)+'\n');print('HELD',n,str(e),flush=True)

def full_small(g):
 n=g['file_stem'];log=r/'logs'/(n+'-run.log')
 with log.open('w') as f:c=subprocess.run([sys.executable,str(r/'run_one.py'),n],stdout=f,stderr=subprocess.STDOUT)
 print('Full small',n,c.returncode,flush=True)

if __name__=='__main__':
 with concurrent.futures.ThreadPoolExecutor(max_workers=12) as heads, concurrent.futures.ThreadPoolExecutor(max_workers=20) as downloads, concurrent.futures.ThreadPoolExecutor(max_workers=3) as preparation:
  identities={heads.submit(identity,g):g for g in manifest['selected']};jobs={};state={};prep=[]
  for f in concurrent.futures.as_completed(identities):
   g=identities[f];n=g['file_stem']
   try:g,u,h=f.result()
   except Exception as e:held(g,e);continue
   ranges=[(a,min(a+CHUNK,g['source_bytes'])-1) for a in range(0,g['source_bytes'],CHUNK)]
   state[n]={'g':g,'u':u,'h':h,'remaining':len(ranges),'parts':[],'error':None}
   for a,b in ranges:jobs[downloads.submit(part,g,u,h,a,b)]=n
  for f in concurrent.futures.as_completed(jobs):
   n=jobs[f];s=state[n];s['remaining']-=1
   try:s['parts'].append(f.result())
   except Exception as e:s['error']=str(e)
   if not s['remaining']:
    if s['error']:held(s['g'],s['error'])
    else:prep.append(preparation.submit(prepare,s['g'],s['u'],s['h'],s['parts']))
  for f in concurrent.futures.as_completed(prep):f.result()
