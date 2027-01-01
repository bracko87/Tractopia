"""Conservative neighboring-source junction review using immutable archived graph evidence."""
import collections,contextlib,gc,hashlib,json,pathlib,zipfile,math
from actual_catalogue import normalize,verify_pack
from alternate_anchors import alternate
from recover_access import Spatial,ANCHOR_RADIUS_M
r=pathlib.Path('geo00843');base=pathlib.Path('geo00842/final');old=pathlib.Path('geo00842')
def load(p):return json.load(p.open())
def sha(p):return hashlib.file_digest(p.open('rb'),'sha256').hexdigest()
cat,_=normalize(load(pathlib.Path('restore/Tractopia-city-full.json')));cities={(w['world'],c['id']):c for w in cat['worlds'] for c in w['cities']};covered=collections.defaultdict(lambda:collections.defaultdict(set))
def include(p):
 for c in p['corridors']:
  for side,point in [('from',0),('to',-1)]:covered[p['world']][c[side+'_city_id']].add((c[side+'_road_node'],tuple(c['display_points'][point])))
for f in sorted(base.glob('*-actual-corridors.json')):include(load(f))
gaps=load(base/'unconnected-city-gaps.json');pending=collections.defaultdict(list)
for g in gaps:pending[(g['world'],g['country'])].append(g['city_id'])
prior=load(old/'bulk-review.json');already=collections.defaultdict(set)
for v in prior:
 if v['status']=='reviewed':already[v['region']+'-candidates.json'].update(v['target_ids'])
idx=load(old/'archive-index.json');results=[];archives={};refs={}
jobs=[(k,v) for k,v in sorted(idx.items()) if (old/'prior-graphs'/k).is_file()];print('BATCH',len(jobs),len(gaps),flush=True)
with contextlib.ExitStack() as stack:
 for i,(name,(zp,member,ref)) in enumerate(jobs,1):
  gp=old/'prior-graphs'/name;n=name.removesuffix('-candidates.json');v={'region':n,'status':'held'}
  try:
   if zp not in archives:
    assert sha(pathlib.Path(zp))==ref['sha256'];archives[zp]=stack.enter_context(zipfile.ZipFile(zp));refs[ref['filename']]={**ref,'bytes':pathlib.Path(zp).stat().st_size};(r/'archive-validation.json').write_text(json.dumps(refs,indent=2))
   digest=sha(gp)
   with archives[zp].open(member) as f:assert hashlib.file_digest(f,'sha256').hexdigest()==digest
   g=load(gp);w=g['world'];co=g['country'];assert g['status']=='candidate-only'
   v.update({'world':w,'country':co,'status':'reviewed','source_sha256':g['source']['sha256'],'source_url':g['source']['url'],'graph_sha256':digest,'saved_package':ref['filename'],'archive_sha256':ref['sha256'],'library_file_id':ref['library_file_id'],'archive_member':member,'target_ids':[],'linked_ids':[],'packs':[],'directions':0})
   possible=[cid for cid in pending[(w,co)] if cid not in covered[w] and cid not in already[name]]
   nodes={int(k):p for k,p in g['junctions'].items()}
   if possible and nodes:
    xx=[p[0] for p in nodes.values()];yy=[p[1] for p in nodes.values()];x0,x1,y0,y1=min(xx),max(xx),min(yy),max(yy)
    # Spatial query is exact: broad coordinate envelope is only a prefilter.
    sp=Spatial(nodes);targets=[]
    for cid in possible:
     c=cities[(w,cid)];x,y=c['lon'],c['lat'];dx=ANCHOR_RADIUS_M/(110000*max(.05,math.cos(math.radians(y))));dy=ANCHOR_RADIUS_M/110000
     if x0-dx<=x<=x1+dx and y0-dy<=y<=y1+dy and sp.near([x,y]):targets.append(cid)
    v['target_ids']=targets
    for j in range(0,len(targets),100):
     part=[cid for cid in targets[j:j+100] if cid not in covered[w]]
     if not part:continue
     seeds={cid:[{'node':node,'coordinate':list(xy)} for node,xy in sorted(ps)] for cid,ps in covered[w].items() if cities[(w,cid)]['country']==co}
     p=alternate(g,cat,part,seeds);verify_pack(g,p)
     ends={str(c[k]) for c in p['corridors'] for k in ('from_city_id','to_city_id')};linked=sorted(ends&set(part))
     if p['corridors']:
      stem='geo43-neighbor-'+n+('' if j==0 else f'-part-{j//100+1}')+'-candidates';path=r/'prebuilt'/(stem+'-actual-corridors.json');path.write_text(json.dumps(p,separators=(',',':'),ensure_ascii=False));(r/'graphs'/(stem+'.json')).symlink_to(gp.resolve());include(p)
      v['packs'].append({'pack':path.name,'stem':stem,'sha256':sha(path),'directions':len(p['corridors'])});v['linked_ids']+=linked;v['directions']+=len(p['corridors'])
     del p
    del sp,xx,yy
   del g,nodes
  except Exception as e:v.update({'status':'held','reason':str(e)})
  results.append(v);(r/'neighbor-review.json').write_text(json.dumps(results,indent=2));print(f'{i}/{len(jobs)} {n} {v["status"]} targets={len(v.get("target_ids",[]))} linked={len(v.get("linked_ids",[]))} routes={v.get("directions",0)}',flush=True)
  if i%10==0:gc.collect()
print('COMPLETE',len(results),'graphs',sum(len(x.get('linked_ids',[])) for x in results),'linked',sum(x.get('directions',0) for x in results),'routes',flush=True)
