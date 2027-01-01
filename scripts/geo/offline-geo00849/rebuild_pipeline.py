"""Rebuild selected exact publisher extracts; serial bounded graph construction."""
import collections,concurrent.futures,hashlib,json,pathlib,re,shutil,subprocess,sys,os,time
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
(r/'fresh-manifest.json').write_text(json.dumps(selected,indent=2))
def download(g):
 n=g['source_id'].replace('/','-');u=g['fixed_url'];length=g['bytes'];raw=rawdir/(n+'.osm.pbf');md5file=r/'sources'/(n+'-official-md5.txt')
 # The prefetch process owns these files until it publishes a verified receipt.
 while not g.get('cached') and not (r/'sources'/(n+'-receipt.json')).exists() and (r/'logs/prefetch.log').exists():
  report=(r/'logs/prefetch.log').read_text()
  if 'PREFETCH COMPLETE' in report or ('PREFETCH HELD '+g['source_id']+' ') in report:break
  time.sleep(2)
 if raw.exists() and not (r/'sources'/(n+'-receipt.json')).exists():
  dst=r/'held-artifacts'/'raw-cache';dst.mkdir(parents=True,exist_ok=True);raw.rename(dst/raw.name)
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
covered=collections.defaultdict(lambda:collections.defaultdict(set))
def include(p):
 for c in p['corridors']:
  for k,i in [('from',0),('to',-1)]:covered[p['world']][c[k+'_city_id']].add((c[k+'_road_node'],tuple(c['display_points'][i])))
for f in base.glob('*-actual-corridors.json'):include(load(f))
results=load(r/'fresh-review.json') if (r/'fresh-review.json').exists() else []
done={v['source_id'] for v in results}
for v in results:
 if v['status']=='prepared':
  for item in v['packs']:include(load(r/'prebuilt'/item['pack']))
ordered=[s for s in selected if s['source_id'] not in done]
def prepare(s):
 n=s['source_id'].replace('/','-');w=s['world'];raw,rec=downloads[s['source_id']].result()
 group=collections.Counter(cities[(w,cid)]['country'] for cid in s['city_ids']);co=group.most_common(1)[0][0];ids=[cid for cid in s['city_ids'] if cities[(w,cid)]['country']==co];cs=[cities[(w,cid)] for cid in ids];xs=[c['lon'] for c in cs];ys=[c['lat'] for c in cs];b=[max(-180,min(xs)-.65),max(-90,min(ys)-.65),min(180,max(xs)+.65),min(90,max(ys)+.65)];region=label_for(co,s['source_id'],s['source_url']);gp=r/'graphs'/(n+'-candidates.json')
 if gp.exists():
  try:
   g=load(gp);assert g['source']['sha256']==rec['sha256'] and g['source']['bytes']==rec['received_bytes'] and g['audit']['source_bounds']==b
  except Exception:
   dst=r/'held-artifacts'/'interrupted';dst.mkdir(parents=True,exist_ok=True);gp.rename(dst/gp.name)
  else:return rec,co,ids,b,gp
 cmd=[sys.executable,str(r/'scripts/prepare_osm.py'),'--source',str(raw),'--source-url',s['source_url'],'--world',w,'--country',co,'--region',region,'--catalogue',str(r/(w+'-catalogue.json')),'--major-secondary','--source-plan-batch','--road-ref-index','--road-ref-feature-filter','--bounds',*map(str,b),'--out',str(gp)]
 print(n,'PARALLEL PREPARE START',flush=True)
 with (r/'logs'/(n+'-prepare.log')).open('a') as f:c=subprocess.run(cmd,stdout=f,stderr=subprocess.STDOUT,env={**os.environ,'TMPDIR':str(rawdir)})
 assert c.returncode==0,'Graph preparation failed';g=load(gp);assert g['source']['sha256']==rec['sha256'] and g['source']['bytes']==rec['received_bytes'] and g['audit']['source_bounds']==b
 return rec,co,ids,b,gp
downloader=concurrent.futures.ThreadPoolExecutor(max_workers=3)
downloads={s['source_id']:downloader.submit(download,s) for s in ordered}
executor=concurrent.futures.ThreadPoolExecutor(max_workers=2)
futures={s['source_id']:executor.submit(prepare,s) for s in ordered}
for s in ordered:
 n=s['source_id'].replace('/','-');w=s['world'];v={'source_id':s['source_id'],'world':w,'region':n,'status':'held'}
 snapshot={cid:set(ps) for cid,ps in covered[w].items()}
 try:
  rec,co,ids,b,gp=futures[s['source_id']].result();g=load(gp)
  v.update({'country':co,'target_ids':ids,'source_sha256':rec['sha256'],'graph_sha256':sha(gp),'bounds':b,'packs':[],'linked_ids':[],'directions':0})
  had=set(covered[w]);pack=connect(g,cat);verify_pack(g,pack)
  def save(stem,p,alias=False):
   path=r/'prebuilt'/(stem+'-actual-corridors.json');path.write_text(json.dumps(p,separators=(',',':'),ensure_ascii=False));include(p);v['packs'].append({'pack':path.name,'stem':stem,'sha256':sha(path),'directions':len(p['corridors'])});v['directions']+=len(p['corridors'])
   if alias:(r/'graphs'/(stem+'.json')).symlink_to(gp.resolve())
  save(n+'-candidates',pack)
  left=[cid for cid in ids if cid not in covered[w]]
  for i in range(0,len(left),100):
   seeds={cid:[{'node':node,'coordinate':list(xy)} for node,xy in sorted(ps)] for cid,ps in covered[w].items() if cities[(w,cid)]['country']==co};p=alternate(g,cat,left[i:i+100],seeds);verify_pack(g,p)
   if p['corridors']:save('geo49-rebuild-'+n+'-'+str(i//100+1)+'-candidates',p,True)
  v.update({'status':'prepared','linked_ids':sorted(set(covered[w])-had),'target_cities_new':len(set(ids)&(set(covered[w])-had))})
  print(n,'PREPARED',v['target_cities_new'],'target cities',v['directions'],'directions',flush=True)
 except Exception as e:
  covered[w].clear();covered[w].update(snapshot)
  v.update({'status':'held','reason':str(e)});print(n,'HELD',str(e),flush=True)
  # Exclude incomplete graph and any associated packs from finalization.
  for d in ('graphs','prebuilt'):
   for p in (r/d).glob('*'+n+'-*'):
    if p.is_file():
     dst=r/'held-artifacts'/d;dst.mkdir(parents=True,exist_ok=True);p.rename(dst/p.name)
 results.append(v);(r/'fresh-review.json').write_text(json.dumps(results,indent=2))
executor.shutdown(wait=True);downloader.shutdown(wait=True)
print('COMPLETE',len(results),'sources',flush=True)
