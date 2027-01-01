"""Large-group offline route preparation, exact source receipts, bounded two-worker cache."""
import json,pathlib,subprocess,re,hashlib,sys,shutil,collections,time,concurrent.futures,zipfile,threading
import osmium
from actual_catalogue import normalize,verify_pack
from connect_catalogue import connect
from recover_access import recover
from compact_access import select_light,overlay
r=pathlib.Path('geo00840');cat,_=normalize(json.load(open('restore/Tractopia-city-full.json')))
plans=json.load(open(r/'manifest.json'))['selected'];base=pathlib.Path('geo00839/final')
sha=lambda p:hashlib.file_digest(p.open('rb'),'sha256').hexdigest()
prior=collections.defaultdict(lambda:collections.defaultdict(set))
def include(covered,p):
 for c in p['corridors']:
  for side,point in [('from',0),('to',-1)]:covered[p['world']][c[side+'_city_id']].add((c[side+'_road_node'],tuple(c['display_points'][point])))
for f in base.glob('*-actual-corridors.json'):include(prior,json.load(f.open()))
cities={(w['world'],c['id']):c for w in cat['worlds'] for c in w['cities']}
lock=threading.Lock()
def log(n,msg):print(n,msg,flush=True)
def parse(p):
 h={};status=''
 if not p.exists():return status,h
 for line in p.read_text().splitlines():
  if line.startswith('HTTP/'):status=line;h={}
  elif ':' in line:
   k,v=line.split(':',1);h[k.lower()]=v.strip()
 return status,h
def transfer(g):
 n=g['file_stem'];assert n==sys.argv[1];head=r/'sources'/(n+'-head.txt');status,h=parse(head)
 u=next(line.split(': ',1)[1].strip() for line in head.read_text().splitlines() if line.lower().startswith('location: '))
 assert u.startswith('https://download.geofabrik.de/') and re.search(r'-\d{6}\.osm\.pbf$',u)
 official=r/'sources'/(n+'-official-md5.txt');expected=official.read_text().split()[0].lower()
 assert re.fullmatch('[0-9a-f]{32}',expected)
 raw=r/'sources'/(n+'.osm.pbf');prefix=r/'resume'/(n+'-prefix.bin');assert prefix.exists() and not raw.exists()
 prefix.rename(raw);size=raw.stat().st_size;assert size% (32*1024**2)==0 and size<=g['source_bytes']
 ranges=[(a,min(a+32*1024**2,g['source_bytes'])-1) for a in range(0,g['source_bytes'],32*1024**2)]
 def valid(a,b,hdr,p=None):
  status,hh=parse(hdr);return re.match(r'HTTP/\S+ 206(?: |$)',status) and hh.get('etag','').startswith('"') and hh.get('content-range')==f'bytes {a}-{b}/{g["source_bytes"]}' and int(hh.get('content-length','0'))==b-a+1 and (p is None or p.exists() and p.stat().st_size==b-a+1)
 for a,b in ranges:
  if b>=size:break
  assert valid(a,b,r/'sources'/f'{n}-{a}-headers.txt')
 def part(ab):
  a,b=ab;hdr=r/'sources'/f'{n}-{a}-headers.txt';backup=r/'resume'/f'{n}-{a}.part';p=r/'sources'/f'{n}-{a}.part';length=b-a+1
  if valid(a,b,hdr,backup):return backup
  for attempt in range(3):
   c=subprocess.run(['curl','-fLsS','--max-time','135','--max-filesize',str(length),'--range',f'{a}-{b}','-D',str(hdr),u+f'?range-start={a}&range-end={b}&geo40-md5={attempt}','-o',str(p)],capture_output=True,text=True)
   if c.returncode==0 and valid(a,b,hdr,p):return p
  raise RuntimeError(f'Incomplete exact range {a}-{b}')
 left=[ab for ab in ranges if ab[0]>=size];log(n,f'Resuming official checksum verification at {size} bytes')
 with raw.open('ab') as f,concurrent.futures.ThreadPoolExecutor(max_workers=6) as ex:
  for i in range(0,len(left),6):
   for p in ex.map(part,left[i:i+6]):
    with p.open('rb') as src:shutil.copyfileobj(src,f)
    p.unlink()
   log(n,f'bytes {f.tell()}/{g["source_bytes"]}')
 assert raw.stat().st_size==g['source_bytes']
 actual=hashlib.file_digest(raw.open('rb'),'md5').hexdigest()
 assert actual==expected,'Whole source differs from official published checksum; held'
 reader=osmium.io.Reader(osmium.io.File(str(raw),'pbf'))
 try:header=reader.header();stamp=header.get('osmosis_replication_timestamp');base_url=header.get('osmosis_replication_base_url')
 finally:reader.close()
 assert stamp and base_url.startswith('https://download.geofabrik.de/')
 rec={'source_url':g['url'],'fixed_source_url':u,'received_bytes':raw.stat().st_size,'planned_bytes':g['source_bytes'],'get_content_length':g['source_bytes'],'etag':h['etag'],'snapshot':stamp,'replication_base_url':base_url,'sha256':sha(raw),'status':'complete-source','verified_ranges':ranges,'identity_method':'official-md5','official_md5':expected,'verified_md5':actual,'official_md5_url':u+'.md5','range_etags':{str(a):parse(r/'sources'/f'{n}-{a}-headers.txt')[1]['etag'] for a,b in ranges}}
 (r/'sources'/(n+'-receipt.json')).write_text(json.dumps(rec,indent=2));return raw,rec
def checkpoint(n,raw,rec,graph,files):
 gp=r/'graphs'/(n+'-candidates.json');rp=r/'sources'/(n+'-receipt.json')
 assert rec['sha256']==sha(raw)==graph['source']['sha256'] and rec['received_bytes']==raw.stat().st_size==graph['source']['bytes'] and rec['snapshot']==graph['source']['snapshot']
 cursor=0
 for a,b in rec['verified_ranges']:
  status,h=parse(r/'sources'/f'{n}-{a}-headers.txt')
  assert a==cursor and re.match(r'HTTP/\S+ 206(?: |$)',status) and h['etag']==rec['range_etags'][str(a)] and h['content-range']==f'bytes {a}-{b}/{rec["received_bytes"]}' and int(h['content-length'])==b-a+1
  cursor=b+1
 assert cursor==raw.stat().st_size
 cp=pathlib.Path('/mnt/data')/f'Tractopia-GEO40-{n}-local-checkpoint.zip';paths=[gp,rp,r/'sources'/(n+'-official-md5.txt'),*files]
 with zipfile.ZipFile(cp,'x',zipfile.ZIP_DEFLATED,compresslevel=3) as z:
  for p in paths:z.write(p,p.name)
 with zipfile.ZipFile(cp) as z:
  assert z.testzip() is None
  for p in paths:assert hashlib.sha256(z.read(p.name)).hexdigest()==sha(p)
 audit={'region':n,'pass':True,'graph_prepared':True,'bytes':raw.stat().st_size,'source_sha256':rec['sha256'],'verified_ranges':len(rec['verified_ranges']),'graph_sha256':sha(gp),'receipt_sha256':sha(rp),'checkpoint_sha256':sha(cp),'checkpoint_files':{p.name:sha(p) for p in paths}}
 (r/'sources'/(n+'-checkpoint-audit.json')).write_text(json.dumps(audit,indent=2))
 raw.unlink();log(n,'verified checkpoint; raw cache released');return audit
def run(g):
 n=g['file_stem'];w=g['world'];log(n,'START')
 result={'region':n,'world':w,'target_cities':g['target_cities'],'status':'held'}
 try:
  raw=r/'sources'/(n+'.osm.pbf'); rp=r/'sources'/(n+'-receipt.json')
  if raw.exists() and rp.exists():
   rec=json.load(rp.open()); assert raw.stat().st_size==rec['received_bytes'] and sha(raw)==rec['sha256'];log(n,'Verified cached source')
  else:raw,rec=transfer(g);log(n,'TRANSFER')
  gp=r/'graphs'/(n+'-candidates.json')
  cmd=[sys.executable,str(r/'scripts/prepare_osm.py'),'--source',str(raw),'--source-url',g['url'],'--world',w,'--country',g['country'],'--region',g['region'],'--catalogue',str(r/(w+'-catalogue.json')),'--major-secondary','--source-plan-batch','--road-ref-index','--road-ref-feature-filter','--bounds',*map(str,g['bounds']),'--out',str(gp)]
  if n=='sweden':cmd.remove('--major-secondary')
  with (r/'logs'/(n+'-prepare.log')).open('w') as f:c=subprocess.run(cmd,stdout=f,stderr=subprocess.STDOUT)
  assert c.returncode==0,f'Graph preparation held (exit {c.returncode})'
  graph=json.load(gp.open());assert graph['source']['sha256']==rec['sha256']
  # Each worker uses previous committed evidence plus its own new routes; final union deduplicates.
  covered=collections.defaultdict(lambda:collections.defaultdict(set))
  for world,v in prior.items():
   for cid,ps in v.items():covered[world][cid]=set(ps)
  files=[]
  def seeds():return {cid:[{'node':node,'coordinate':list(xy)} for node,xy in sorted(ps)] for cid,ps in covered[w].items()}
  def save(stem,p,gpath=None):
   path=r/'prebuilt'/(stem+'-actual-corridors.json');path.write_text(json.dumps(p,separators=(',',':'),ensure_ascii=False));files.append(path)
   if gpath:(r/'graphs'/(stem+'.json')).symlink_to(gpath.resolve())
   include(covered,p)
  p=connect(graph,cat);verify_pack(graph,p);save(n+'-candidates',p)
  targets=[cid for cid in g['target_city_ids'] if cid not in covered[w]];linked=dirs=0
  for i in range(0,len(targets),50):
   p2=recover(graph,cat,targets[i:i+50],seeds());verify_pack(graph,p2)
   if p2['corridors']:save(f'geo40-recover-{n}-{i//50+1}-candidates',p2,gp)
   linked+=p2['access_recovery']['newly_linked_targets'];dirs+=len(p2['corridors'])
  result.update({'status':'prepared','standalone_candidate_cities':p['audit']['cities_with_any_candidate'],'standalone_corridors':len(p['corridors']),'targeted_attempted':len(targets),'targeted_recovered':linked,'targeted_corridors':dirs})
  # One bounded access review on residual city targets, same source and unchanged truck restrictions.
  left=[cid for cid in g['target_city_ids'] if cid not in covered[w]]
  access_result={'targets':len(left),'linked':0,'directions':0,'status':'not-needed'}
  if left and len(left)<=50 and p['corridors']:
   try:
    sel=select_light(raw,graph,[cities[(w,cid)] for cid in left],graph['audit']['source_bounds'],rec['sha256'],seeds())
    ap=r/'access'/(n+'-access-selection.json');ap.write_text(json.dumps(sel,separators=(',',':')));files.append(ap)
    access_result.update({'status':'reviewed','selected_ways':sel['selected_way_count']})
    if sel['selected']:
     ng=overlay(graph,sel);q=recover(ng,cat,sorted(sel['selected']),seeds(),{cid:v['way'] for cid,v in sel['selected'].items()});verify_pack(ng,q)
     if q['corridors']:
      stem='geo40-access-'+n+'-candidates';ag=r/'graphs'/(stem+'.json');ag.write_text(json.dumps(ng,separators=(',',':'),ensure_ascii=False));files.append(ag);save(stem,q)
     access_result.update({'linked':q['access_recovery']['newly_linked_targets'],'directions':len(q['corridors'])})
   except Exception as e:access_result.update({'status':'held','reason':str(e)})
  elif left:access_result['status']='held-no-covered-local-seed-or-over-limit'
  result['access_review']=access_result;result['remaining_target_cities']=sum(cid not in covered[w] for cid in g['target_city_ids'])
  result['source_audit']=checkpoint(n,raw,rec,graph,files)
 except Exception as e:
  result['reason']=str(e)
  # Never count a previously incomplete source as complete; preserve all response headers.
  if 'source_audit' not in result:result['status']='held'
  # Remove only failed reproducible downloads, not verified complete-source raw.
  if not (r/'sources'/(n+'-receipt.json')).exists():
   for p in list((r/'sources').glob(n+'-*.part'))+[r/'sources'/(n+'.osm.pbf')]:
    if p.exists():p.unlink()
 (r/'logs'/(n+'-result.json')).write_text(json.dumps(result,indent=2));log(n,'RESULT '+str({k:v for k,v in result.items() if k!='source_audit'}));return result
# Schedule up to two bounded workers; next source begins only when disk reservations allow.
pending=[g for g in plans if g['file_stem']==sys.argv[1]];results=[];running={}
with concurrent.futures.ThreadPoolExecutor(max_workers=2) as ex:
 while pending or running:
  while pending and len(running)<2:
   reserve=sum(x['source_bytes'] for x in running.values())
   # Conservative reservation counts all active-source raw bytes even if partly downloaded.
   idx=next((i for i,x in enumerate(pending) if shutil.disk_usage(r).free>=(0 if (r/'sources'/(sys.argv[1]+'.osm.pbf')).exists() and (r/'sources'/(sys.argv[1]+'-receipt.json')).exists() else x['source_bytes']-(r/'resume'/(sys.argv[1]+'-prefix.bin')).stat().st_size)+reserve+330*1024**2),None)
   if idx is None:break
   g=pending.pop(idx);running[ex.submit(run,g)]=g
  if not running:
   for g in pending:results.append({'region':g['file_stem'],'world':g['world'],'target_cities':g['target_cities'],'status':'held','reason':'free disk guard'})
   pending.clear();break
  done,_=concurrent.futures.wait(running,return_when=concurrent.futures.FIRST_COMPLETED)
  for f in done:
   results.append(f.result());del running[f]
   (r/(sys.argv[1]+'-retry-review.json')).write_text(json.dumps(results,indent=2))
(r/(sys.argv[1]+'-retry-review.json')).write_text(json.dumps(results,indent=2))
