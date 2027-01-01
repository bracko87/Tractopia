"""Bound source scans, preserving exact source digest, route replay and candidate-only status."""
import collections,hashlib,json,os,pathlib,subprocess,sys,zipfile
from actual_catalogue import normalize,verify_pack
from connect_catalogue import connect
from recover_access import recover
from compact_access import select_light,overlay
r=pathlib.Path('geo00841');base=pathlib.Path('geo00840/final');cat,_=normalize(json.load(open('restore/Tractopia-city-full.json')));plans=json.load(open(r/'manifest.json'))['selected']
sha=lambda p:hashlib.file_digest(p.open('rb'),'sha256').hexdigest()
covered=collections.defaultdict(lambda:collections.defaultdict(set)); cities={(w['world'],c['id']):c for w in cat['worlds'] for c in w['cities']}
def include(p):
 for c in p['corridors']:
  for side,point in [('from',0),('to',-1)]:covered[p['world']][c[side+'_city_id']].add((c[side+'_road_node'],tuple(c['display_points'][point])))
for f in base.glob('*-actual-corridors.json'):include(json.load(f.open()))
for f in (r/'prebuilt').glob('*-actual-corridors.json'):include(json.load(f.open()))
source=sys.argv[1];g=next(x for x in plans if x['source_id']==source);w=g['world'];raw=r/'sources'/(source+'.osm.pbf');rp=r/'sources'/(source+'-receipt.json');rec=json.load(rp.open());assert raw.stat().st_size==rec['received_bytes'] and sha(raw)==rec['sha256'];b=g['bounds'];targets=g['target_city_ids']
# Most Swedish cities are in the south. Modest overlap keeps true shared junctions available.
if source=='sweden':
 tiles=[('sweden-south',[b[0],b[1],b[2],60.4],[cid for cid in targets if cities[(w,cid)]['lat']<=60.0]),('sweden-north',[b[0],59.6,b[2],b[3]],[cid for cid in targets if cities[(w,cid)]['lat']>60.0])]
else:
 # Austria first uses one larger serial group; optional smaller slices on retry.
 tiles=[('austria',b,targets)]
 if len(sys.argv)>2 and sys.argv[2] in ('austria-west','austria-east'):
  mid=(b[0]+b[2])/2;tiles=[('austria-west',[b[0],b[1],mid+.5,b[3]],[cid for cid in targets if cities[(w,cid)]['lon']<=mid]),('austria-east',[mid-.5,b[1],b[2],b[3]],[cid for cid in targets if cities[(w,cid)]['lon']>mid])]
if len(sys.argv)>2:tiles=[t for t in tiles if t[0]==sys.argv[2]]
for n,b,t in tiles:
 snapshot={cid:set(ps) for cid,ps in covered[w].items()}
 result={'region':n,'source':source,'world':w,'target_cities':len(t),'target_ids':t,'bounds':b,'status':'held'};print(n,'START',len(t),flush=True)
 try:
  gp=r/'graphs'/(n+'-candidates.json');outlog=r/'logs'/(n+'-prepare.log')
  cmd=[sys.executable,str(r/'scripts/prepare_osm.py'),'--source',str(raw),'--source-url',g['url'],'--world',w,'--country',g['country'],'--region',g['region'],'--catalogue',str(r/(w+'-catalogue.json')),'--major-secondary','--source-plan-batch','--road-ref-index','--road-ref-feature-filter','--bounds',*map(str,b),'--out',str(gp)]
  with outlog.open('w') as f:c=subprocess.run(cmd,stdout=f,stderr=subprocess.STDOUT)
  assert c.returncode==0,f'Graph preparation exit {c.returncode}'
  graph=json.load(gp.open());assert graph['source']['sha256']==rec['sha256'] and graph['source']['bytes']==rec['received_bytes'] and graph['audit']['source_bounds']==b
  files=[gp];had={cid for cid in t if cid in covered[w]}
  def seeds():return {cid:[{'node':node,'coordinate':list(xy)} for node,xy in sorted(ps)] for cid,ps in covered[w].items()}
  def save(stem,p,gpath=None):
   path=r/'prebuilt'/(stem+'-actual-corridors.json');path.write_text(json.dumps(p,separators=(',',':'),ensure_ascii=False));files.append(path);include(p)
   if gpath:(r/'graphs'/(stem+'.json')).symlink_to(gpath.resolve())
  p=connect(graph,cat);verify_pack(graph,p);save(n+'-candidates',p);left=[cid for cid in t if cid not in covered[w]];attempted=len(left);recovered=0;directions=0
  for i in range(0,len(left),50):
   q=recover(graph,cat,left[i:i+50],seeds());verify_pack(graph,q)
   if q['corridors']:save(f'geo41-recover-{n}-{i//50+1}-candidates',q,gp)
   recovered+=q['access_recovery']['newly_linked_targets'];directions+=len(q['corridors'])
  left=[cid for cid in t if cid not in covered[w]];ar={'targets':len(left),'linked':0,'directions':0,'status':'not-needed'}
  # Large raw sources are scanned just for selected local connector ways, once per tile.
  if left and len(left)<=50 and p['corridors'] and g['source_bytes']<=450*1024**2:
   try:
    sel=select_light(raw,graph,[cities[(w,cid)] for cid in left],b,rec['sha256'],seeds());ap=r/'access'/(n+'-access-selection.json');ap.write_text(json.dumps(sel,separators=(',',':')));files.append(ap);ar.update({'status':'reviewed','selected_ways':sel['selected_way_count']})
    if sel['selected']:
     ng=overlay(graph,sel);q=recover(ng,cat,sorted(sel['selected']),seeds(),{cid:v['way'] for cid,v in sel['selected'].items()});verify_pack(ng,q)
     if q['corridors']:
      stem='geo41-access-'+n+'-candidates';ag=r/'graphs'/(stem+'.json');ag.write_text(json.dumps(ng,separators=(',',':'),ensure_ascii=False));files.append(ag);save(stem,q)
     ar.update({'linked':q['access_recovery']['newly_linked_targets'],'directions':len(q['corridors'])})
   except Exception as e:ar.update({'status':'held','reason':str(e)})
  elif left:ar['status']='held-large-source-connector-review' if g['source_bytes']>450*1024**2 else 'held-no-covered-local-seed-or-over-limit'
  # Durable local checksum checkpoint before releasing any raw source.
  cp=pathlib.Path('/mnt/data')/f'Tractopia-GEO41-{n}-local-checkpoint.zip';files+=[rp,r/'sources'/(source+'-official-md5.txt')]
  with zipfile.ZipFile(cp,'x',zipfile.ZIP_DEFLATED,compresslevel=3) as z:
   for f in files:z.write(f,f.name)
  evidence={f.name:sha(f) for f in files}
  with zipfile.ZipFile(cp) as z:
   assert z.testzip() is None and set(z.namelist())==set(evidence)
   for name,digest in evidence.items():assert hashlib.sha256(z.read(name)).hexdigest()==digest
  result.update({'status':'prepared','standalone_corridors':len(p['corridors']),'standalone_candidate_cities':p['audit']['cities_with_any_candidate'],'targeted_attempted':attempted,'targeted_recovered':recovered,'targeted_corridors':directions,'access_review':ar,'new_target_cities':sum(cid in covered[w] and cid not in had for cid in t),'remaining_target_cities':sum(cid not in covered[w] for cid in t),'source_sha256':rec['sha256'],'checkpoint_sha256':sha(cp),'checkpoint_files':evidence})
 except Exception as e:result['reason']=str(e)
 (r/'logs'/(n+'-result.json')).write_text(json.dumps(result,indent=2));print(n,'RESULT',json.dumps({k:v for k,v in result.items() if k not in ('target_ids','checkpoint_files')}),flush=True)
 # Never let held artifacts participate in later tiles or final route replay.
 if result['status']!='prepared':
  covered[w].clear();covered[w].update(snapshot)
  for d in ('graphs','prebuilt','access'):
   for f in (r/d).glob('*'+n+'-*'):
    if f.is_file():(r/'held-artifacts'/d).mkdir(parents=True,exist_ok=True);f.rename(r/'held-artifacts'/d/f.name)
