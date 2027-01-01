"""One bounded source at a time; fixed-date exact range transfer, lightweight graph and replay."""
import json,pathlib,subprocess,re,hashlib,sys,shutil,collections,time,concurrent.futures,os
import osmium
from actual_catalogue import normalize,verify_pack
from connect_catalogue import connect
from recover_access import recover
r=pathlib.Path('geo00839');cat,_=normalize(json.load(open('restore/Tractopia-city-full.json')))
plans={(x['world'],x['source_id']):x for x in json.load(open('geo00838/final/source-plan.json'))['sources']}
covered=collections.defaultdict(lambda:collections.defaultdict(set))
def include(p):
 for c in p['corridors']:
  for side,point in [('from',0),('to',-1)]:covered[p['world']][c[side+'_city_id']].add((c[side+'_road_node'],tuple(c['display_points'][point])))
for f in pathlib.Path('geo00838/final').glob('*-actual-corridors.json'):include(json.load(f.open()))
def parse(p):
 h={};status=''
 for line in p.read_text().splitlines():
  if line.startswith('HTTP/'):status=line;h={}
  elif ':' in line:
   k,v=line.split(':',1);h[k.lower()]=v.strip()
 return status,h
def transfer(g):
 n=g['file_stem'];head=r/'sources'/(n+'-head.txt');c=subprocess.run(['curl','-fsIL','--max-time','35','-D',str(head),'-o','/dev/null','-w','%{url_effective}',g['url']],capture_output=True,text=True);status,h=parse(head);u=c.stdout.strip()
 assert c.returncode==0 and re.match(r'HTTP/\S+ 200(?: |$)',status) and int(h['content-length'])==g['source_bytes'] and h['etag'].startswith('"') and u.startswith('https://download.geofabrik.de/') and re.search(r'-\d{6}\.osm\.pbf$',u),'Pinned source identity mismatch'
 raw=r/'sources'/(n+'.osm.pbf');ranges=[(a,min(a+32*1024**2,g['source_bytes'])-1) for a in range(0,g['source_bytes'],32*1024**2)]
 def part(ab):
  a,b=ab;hdr=r/'sources'/f'{n}-{a}-headers.txt';p=r/'sources'/f'{n}-{a}.part';size=b-a+1
  for attempt in range(3):
   c=subprocess.run(['curl','-fLsS','--max-time','120','--max-filesize',str(size),'-H','If-Range: '+h['etag'],'--range',f'{a}-{b}','-D',str(hdr),u+f'?range-start={a}&range-end={b}&recovery=39-{attempt}','-o',str(p)],capture_output=True,text=True);status,h2=parse(hdr)
   if c.returncode==0 and re.match(r'HTTP/\S+ 206(?: |$)',status) and h2.get('etag')==h['etag'] and h2.get('content-range')==f'bytes {a}-{b}/{g["source_bytes"]}' and int(h2.get('content-length','0'))==size and p.stat().st_size==size:return p
  raise RuntimeError(f'Incomplete exact range {a}-{b}')
 with raw.open('xb') as f,concurrent.futures.ThreadPoolExecutor(max_workers=3) as ex:
  for i in range(0,len(ranges),3):
   for p in ex.map(part,ranges[i:i+3]):
    with p.open('rb') as src:shutil.copyfileobj(src,f)
    p.unlink()
 assert raw.stat().st_size==g['source_bytes']
 reader=osmium.io.Reader(osmium.io.File(str(raw),'pbf'))
 try:header=reader.header();stamp=header.get('osmosis_replication_timestamp');base=header.get('osmosis_replication_base_url')
 finally:reader.close()
 assert stamp and base.startswith('https://download.geofabrik.de/')
 rec={'source_url':g['url'],'fixed_source_url':u,'received_bytes':raw.stat().st_size,'planned_bytes':g['source_bytes'],'get_content_length':g['source_bytes'],'etag':h['etag'],'last_modified':h.get('last-modified'),'snapshot':stamp,'replication_base_url':base,'sha256':hashlib.file_digest(raw.open('rb'),'sha256').hexdigest(),'status':'complete-source','verified_ranges':ranges}
 (r/'sources'/(n+'-receipt.json')).write_text(json.dumps(rec,indent=2))
 return raw,rec
def save(stem,p,gpath=None):
 (r/'prebuilt'/(stem+'-actual-corridors.json')).write_text(json.dumps(p,separators=(',',':'),ensure_ascii=False))
 if gpath:(r/'graphs'/(stem+'.json')).symlink_to(gpath.resolve())
 include(p)
results=[]
for item in [x for x in json.load(open(r/'manifest.json'))['selected'] if x['file_stem']=='zachodniopomorskie']:
 n=item['file_stem'];w=item['world'];print('START',n,flush=True)
 try:
  # Permit only one source, leave space for output and current access recovery.
  for i in range(120):
   if shutil.disk_usage(r).free>item['source_bytes']+360*1024**2:break
   time.sleep(3)
  else:raise RuntimeError('Free disk guard; source held')
  raw,rec=transfer(item);print('TRANSFER',n,rec['received_bytes'],flush=True)
  gp=r/'graphs'/(n+'-candidates.json')
  cmd=[sys.executable,str(r/'scripts/prepare_osm.py'),'--source',str(raw),'--source-url',item['url'],'--world',w,'--country',item['country'],'--region',item['region'],'--catalogue',str(r/(w+'-catalogue.json')),'--major-secondary','--source-plan-batch','--road-ref-index','--road-ref-feature-filter','--bounds',*map(str,item['bounds']),'--out',str(gp)]
  with (r/'logs'/(n+'-prepare.log')).open('w') as f:c=subprocess.run(cmd,stdout=f,stderr=subprocess.STDOUT)
  assert c.returncode==0,'Graph preparation held'
  g=json.load(gp.open());assert g['source']['sha256']==rec['sha256']==hashlib.file_digest(raw.open('rb'),'sha256').hexdigest()
  p=connect(g,cat);verify_pack(g,p);save(n+'-candidates',p)
  s=plans[(w,item['source_id'])];targets=[cid for cid in s['city_ids'] if cid not in covered[w] and any(c['id']==cid and c['country']==g['country'] for z in cat['worlds'] if z['world']==w for c in z['cities'])]
  linked=dirs=0
  for i in range(0,len(targets),50):
   seed={cid:[{'node':node,'coordinate':list(xy)} for node,xy in sorted(ps)] for cid,ps in covered[w].items()}
   p2=recover(g,cat,targets[i:i+50],seed);verify_pack(g,p2)
   if p2['corridors']:save(f'geo39-recover-{n}-{i//50+1}-candidates',p2,gp)
   linked+=p2['access_recovery']['newly_linked_targets'];dirs+=len(p2['corridors'])
  # Keep the new raw data for the final independent verification; completed sources may be released only after a persistent package.
  result={'region':n,'world':w,'status':'prepared','standalone_candidate_cities':p['audit']['cities_with_any_candidate'],'standalone_corridors':len(p['corridors']),'targeted_attempted':len(targets),'targeted_recovered':linked,'targeted_corridors':dirs}
 except Exception as e:result={'region':n,'world':w,'status':'held','reason':str(e)}
 results.append(result);(r/'retry-poland-target-review.json').write_text(json.dumps(results,indent=2));print('RESULT',result,flush=True)
