"""Independently verify source hashes, exact ranges, tile graph identity and checkpoint bytes."""
import hashlib,json,pathlib,re,zipfile
r=pathlib.Path('geo00841');sha=lambda p:hashlib.file_digest(p.open('rb'),'sha256').hexdigest();m=json.load(open(r/'manifest.json'));results=[];sources=[]
def parse(p):
 h={};status=''
 for line in p.read_text().splitlines():
  if line.startswith('HTTP/'):status=line;h={}
  elif ':' in line:
   k,v=line.split(':',1);h[k.lower()]=v.strip()
 return status,h
for g in m['selected']:
 n=g['source_id'];rp=r/'sources'/(n+'-receipt.json');raw=r/'sources'/(n+'.osm.pbf');rec=None
 if rp.exists():
  rec=json.load(rp.open());assert raw.stat().st_size==rec['received_bytes']==g['source_bytes'] and sha(raw)==rec['sha256'] and rec['source_url']==g['url'];assert rec['official_md5']==rec['verified_md5']==(r/'sources'/(n+'-official-md5.txt')).read_text().split()[0].lower()==hashlib.file_digest(raw.open('rb'),'md5').hexdigest();cursor=0
  for a,b in rec['verified_ranges']:
   status,h=parse(r/'sources'/f'{n}-{a}-headers.txt');assert a==cursor and re.match(r'HTTP/\S+ 206(?: |$)',status) and h['etag']==rec['range_etags'][str(a)] and h['content-range']==f'bytes {a}-{b}/{rec["received_bytes"]}' and int(h['content-length'])==b-a+1;cursor=b+1
  assert cursor==raw.stat().st_size;sources.append({'source':n,'pass':True,'bytes':cursor,'sha256':rec['sha256'],'verified_ranges':len(rec['verified_ranges'])})
 else:sources.append({'source':n,'pass':False,'reason':'source incomplete'})
 for tile in (('sweden-south','sweden-north') if n=='sweden' else (('austria-west','austria-east') if any((r/'logs'/(x+'-result.json')).exists() for x in ('austria-west','austria-east')) else ('austria',))):
  result=r/'logs'/(tile+'-result.json')
  if not result.exists():results.append({'region':tile,'source':n,'status':'held','reason':'not processed'});continue
  q=json.load(result.open())
  if q['status']!='prepared':results.append(q);continue
  assert rec and q['source_sha256']==rec['sha256'];cp=pathlib.Path('/mnt/data')/f'Tractopia-GEO41-{tile}-local-checkpoint.zip';assert sha(cp)==q['checkpoint_sha256']
  with zipfile.ZipFile(cp) as z:
   assert z.testzip() is None and set(z.namelist())==set(q['checkpoint_files'])
   for name,digest in q['checkpoint_files'].items():
    p=next(r/d/name for d in ('graphs','prebuilt','access','sources') if (r/d/name).is_file());assert sha(p)==digest==hashlib.sha256(z.read(name)).hexdigest()
  graph=json.load(open(r/'graphs'/(tile+'-candidates.json')));assert graph['source']['sha256']==rec['sha256'] and graph['source']['snapshot']==rec['snapshot'] and graph['source']['url']==rec['source_url'] and graph['audit']['source_bounds']==q['bounds'];q['verification']='pass';results.append(q)
(r/'source-validation.json').write_text(json.dumps(sources,indent=2));(r/'target-review.json').write_text(json.dumps(results,indent=2));print('Verified',sum(x['pass'] for x in sources),'complete sources,',sum(x['status']=='prepared' for x in results),'tile checkpoints')
