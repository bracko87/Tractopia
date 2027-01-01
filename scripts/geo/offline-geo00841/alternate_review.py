import collections,hashlib,json,pathlib,sys,zipfile
from actual_catalogue import normalize,verify_pack
from alternate_anchors import alternate
r=pathlib.Path('geo00841');base=pathlib.Path('geo00840/final');cat,_=normalize(json.load(open('restore/Tractopia-city-full.json')));sha=lambda p:hashlib.file_digest(p.open('rb'),'sha256').hexdigest();covered=collections.defaultdict(lambda:collections.defaultdict(set))
for f in list(base.glob('*-actual-corridors.json'))+list((r/'prebuilt').glob('*-actual-corridors.json')):
 p=json.load(f.open())
 for c in p['corridors']:
  for side,point in [('from',0),('to',-1)]:covered[p['world']][c[side+'_city_id']].add((c[side+'_road_node'],tuple(c['display_points'][point])))
n=sys.argv[1];t=json.load(open(r/'logs'/(n+'-result.json')));assert t['status']=='prepared';gp=r/'graphs'/(n+'-candidates.json');assert sha(gp)==t['checkpoint_files'][gp.name];g=json.load(gp.open());w=g['world'];seeds={cid:[{'node':node,'coordinate':list(xy)} for node,xy in sorted(ps)] for cid,ps in covered[w].items()};targets=[cid for cid in t['target_ids'] if cid not in covered[w]];p=alternate(g,cat,targets,seeds);verify_pack(g,p);stem='geo41-alt-'+n+'-candidates';result={'region':n,'status':'reviewed','source_sha256':g['source']['sha256'],'graph_sha256':sha(gp),**p['alternate_anchor_review'],'directions':len(p['corridors'])}
if p['corridors']:
 path=r/'prebuilt'/(stem+'-actual-corridors.json');path.write_text(json.dumps(p,separators=(',',':'),ensure_ascii=False));(r/'graphs'/(stem+'.json')).symlink_to(gp.resolve());cp=pathlib.Path('/mnt/data')/f'Tractopia-GEO41-alt-{n}-local-checkpoint.zip'
 with zipfile.ZipFile(cp,'x',zipfile.ZIP_DEFLATED) as z:z.write(path,path.name)
 with zipfile.ZipFile(cp) as z:assert z.testzip() is None and hashlib.sha256(z.read(path.name)).hexdigest()==sha(path)
 result.update({'pack_sha256':sha(path),'checkpoint_sha256':sha(cp)})
(r/'logs'/(n+'-alternate-review.json')).write_text(json.dumps(result,indent=2));print(json.dumps(result),flush=True)
