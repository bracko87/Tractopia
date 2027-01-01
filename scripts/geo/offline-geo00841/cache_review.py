"""Review previously prepared European graphs, only exact archived graph bytes."""
import collections,hashlib,json,pathlib,zipfile
from actual_catalogue import normalize,verify_pack
from alternate_anchors import alternate
r=pathlib.Path('geo00841');base=pathlib.Path('geo00840/final');cat,_=normalize(json.load(open('restore/Tractopia-city-full.json')));sha=lambda p:hashlib.file_digest(p.open('rb'),'sha256').hexdigest();covered=collections.defaultdict(lambda:collections.defaultdict(set));cities={(w['world'],c['id']):c for w in cat['worlds'] for c in w['cities']}
def include(p):
 for c in p['corridors']:
  for side,point in [('from',0),('to',-1)]:covered[p['world']][c[side+'_city_id']].add((c[side+'_road_node'],tuple(c['display_points'][point])))
for f in list(base.glob('*-actual-corridors.json'))+list((r/'prebuilt').glob('*-actual-corridors.json')):include(json.load(f.open()))
refs=json.load(open(r/'baseline-reference.json'))['required_prior_graph_packages'];idx={}
for a in refs:
 z=pathlib.Path('/mnt/data')/a['filename']
 if not z.exists():continue
 assert sha(z)==a['sha256']
 with zipfile.ZipFile(z) as x:
  for n in x.namelist():
   if n.startswith('prepared-graphs/') and n.endswith('-candidates.json'):idx[pathlib.Path(n).name]=(z,n,a)
plan=json.load(open(base/'source-plan.json'))['sources'];results=[]
for g in plan:
 n=g['source_id'].replace('/','-');name=n+'-candidates.json';gp=r/'prior-graphs'/name
 if g['world']!='eu' or not g['source_previously_prepared'] or name not in idx or not gp.exists():continue
 z,member,ref=idx[name];digest=sha(gp)
 with zipfile.ZipFile(z) as archive:assert hashlib.sha256(archive.read(member)).hexdigest()==digest
 graph=json.load(gp.open());w=graph['world'];targets=[cid for cid in g['city_ids'] if cities[(w,cid)]['country']==graph['country'] and cid not in covered[w]]
 if not targets:continue
 seeds={cid:[{'node':node,'coordinate':list(xy)} for node,xy in sorted(ps)] for cid,ps in covered[w].items()};result={'region':n,'status':'reviewed','target_cities':len(targets),'source_sha256':graph['source']['sha256'],'graph_sha256':digest,'saved_package':ref['filename'],'library_file_id':ref['library_file_id'],'archive_sha256':ref['sha256'],'archive_member':member}
 try:
  p=alternate(graph,cat,targets,seeds);verify_pack(graph,p);result.update(p['alternate_anchor_review']);result['directions']=len(p['corridors']);stem='geo41-alt-cache-'+n+'-candidates'
  if p['corridors']:
   path=r/'prebuilt'/(stem+'-actual-corridors.json');path.write_text(json.dumps(p,separators=(',',':'),ensure_ascii=False));(r/'graphs'/(stem+'.json')).symlink_to(gp.resolve());include(p);result['pack_sha256']=sha(path)
 except Exception as e:result.update({'status':'held','reason':str(e)})
 results.append(result);print(n,result['status'],result.get('target_cities'),result.get('linked_targets'),result.get('directions'),flush=True);(r/'cached-alternate-review.json').write_text(json.dumps(results,indent=2))
