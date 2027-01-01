"""Large offline batches of exact archived regional junction graphs; no raw downloads or runtime writes."""
import collections,contextlib,gc,hashlib,json,pathlib,zipfile
from actual_catalogue import normalize,verify_pack
from alternate_anchors import alternate
r=pathlib.Path('geo00842');base=pathlib.Path('geo00841/final');cat,_=normalize(json.load(open('restore/Tractopia-city-full.json')));sha=lambda p:hashlib.file_digest(p.open('rb'),'sha256').hexdigest();covered=collections.defaultdict(lambda:collections.defaultdict(set));cities={(w['world'],c['id']):c for w in cat['worlds'] for c in w['cities']}
def include(p):
 for c in p['corridors']:
  for side,point in [('from',0),('to',-1)]:covered[p['world']][c[side+'_city_id']].add((c[side+'_road_node'],tuple(c['display_points'][point])))
for f in sorted(base.glob('*-actual-corridors.json')):include(json.load(f.open()))
idx=json.load(open(r/'archive-index.json'));plan=json.load(open(base/'source-plan.json'))['sources'];jobs=[];held=[]
for g in plan:
 if not g['source_previously_prepared']:continue
 n=g['source_id'].replace('/','-');names=['sweden-south-candidates.json','sweden-north-candidates.json'] if g['source_id']=='sweden' else [n+'-candidates.json'];available=[name for name in names if name in idx and (r/'prior-graphs'/name).is_file()]
 if not available:held.append({'world':g['world'],'source_id':g['source_id'],'target_cities':g['pending_cities'],'reason':'exact archived regional graph unavailable'});continue
 jobs.append((g,available))
# Larger groups first; preserve existing source restrictions and consider both game worlds.
jobs.sort(key=lambda t:(-t[0]['pending_cities'],t[0]['world']!='eu',t[0]['source_id']))
manifest={'policy':'serial exact archived graph reviews, largest groups first, both worlds; max 100 city targets per graph','selected_groups':len(jobs),'selected_target_records':sum(g['pending_cities'] for g,_ in jobs),'groups':[{'world':g['world'],'source_id':g['source_id'],'target_cities':g['pending_cities'],'graphs':names} for g,names in jobs],'unavailable_prepared_groups':held};(r/'manifest.json').write_text(json.dumps(manifest,indent=2));print('BATCH',manifest['selected_groups'],manifest['selected_target_records'],flush=True)
results=[];archive_evidence={}
with contextlib.ExitStack() as stack:
 archives={}
 for i,(g,names) in enumerate(jobs,1):
  for name in names:
   w=g['world'];n=name.removesuffix('-candidates.json');gp=r/'prior-graphs'/name;zpath,member,ref=idx[name];zpath=pathlib.Path(zpath);result={'region':n,'source_id':g['source_id'],'world':w,'requested_targets':g['pending_cities'],'status':'held'}
   try:
    if str(zpath) not in archives:
     assert sha(zpath)==ref['sha256'],'Prior package checksum mismatch';archives[str(zpath)]=stack.enter_context(zipfile.ZipFile(zpath));archive_evidence[ref['filename']]={'sha256':ref['sha256'],'library_file_id':ref['library_file_id'],'bytes':zpath.stat().st_size};(r/'archive-validation.json').write_text(json.dumps(archive_evidence,indent=2))
    z=archives[str(zpath)];digest=sha(gp)
    with z.open(member) as f:assert hashlib.file_digest(f,'sha256').hexdigest()==digest,'Archived graph differs from local graph'
    graph=json.load(gp.open());assert graph['world']==w and graph['status']=='candidate-only' and graph['source']['url']==g['source_url'],'Graph source/world mismatch'
    targets=[cid for cid in g['city_ids'] if cities[(w,cid)]['country']==graph['country'] and cid not in covered[w]]
    result.update({'status':'reviewed','target_cities':len(targets),'target_ids':targets,'source_sha256':graph['source']['sha256'],'graph_sha256':digest,'saved_package':ref['filename'],'library_file_id':ref['library_file_id'],'archive_sha256':ref['sha256'],'archive_member':member,'directions':0,'linked_targets':0,'linked_ids':[]})
    if targets:
     # Existing anchors always come from accepted replay evidence in this world only.
     seeds={cid:[{'node':node,'coordinate':list(xy)} for node,xy in sorted(ps)] for cid,ps in covered[w].items() if cities[(w,cid)]['country']==graph['country']};parts=[]
     for k in range(0,len(targets),100):
      p=alternate(graph,cat,targets[k:k+100],seeds);verify_pack(graph,p);stem='geo42-alt-'+n+('' if k==0 else f'-part-{k//100+1}')+'-candidates';linked=sorted({c['city_id'] for c in p['cities']}&set(targets[k:k+100]));result['linked_ids']+=linked;result['directions']+=len(p['corridors']);result['linked_targets']+=len(linked)
      if p['corridors']:
       path=r/'prebuilt'/(stem+'-actual-corridors.json');path.write_text(json.dumps(p,separators=(',',':'),ensure_ascii=False));(r/'graphs'/(stem+'.json')).symlink_to(gp.resolve());include(p);parts.append({'pack':path.name,'stem':stem,'sha256':sha(path),'directions':len(p['corridors'])})
      del p
     result['packs']=parts
    del graph
   except Exception as e:result.update({'status':'held','reason':str(e)})
   results.append(result);(r/'bulk-review.json').write_text(json.dumps(results,indent=2));print(f"{i}/{len(jobs)} {w} {n}: {result['status']} targets={result.get('target_cities',0)} linked={result.get('linked_targets',0)} directions={result.get('directions',0)}",flush=True)
   if i%10==0:gc.collect()
print('COMPLETE',len(results),'graph reviews',sum(x.get('linked_targets',0) for x in results),'linked candidates',sum(x.get('directions',0) for x in results),'directions',flush=True)
