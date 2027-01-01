"""Rehearse each finished regional graph while other sources are still downloading."""
import pathlib,json,time,concurrent.futures
from connect_catalogue import connect
from actual_catalogue import normalize,verify_pack
r=pathlib.Path('geo00833');cat,_=normalize(json.load(open('restore/Tractopia-city-full.json')))
def run(x):
 n=x['file_stem'];log=r/'logs'/(n+'-run.log');gpath=r/'graphs'/(n+'-candidates.json')
 for _ in range(240):
  t=log.read_text() if log.exists() else ''
  if 'HELD:' in t:return print(n,'held',flush=True)
  if 'Prepared '+n+' ' in t:break
  time.sleep(2)
 else:return print(n,'not ready',flush=True)
 g=json.load(gpath.open());p=connect(g,cat);verify_pack(g,p)
 (r/'prebuilt'/(n+'-candidates-actual-corridors.json')).write_text(json.dumps(p,separators=(',',':'),ensure_ascii=False))
 print(n,len(p['corridors']),p['audit']['cities_with_any_candidate'],flush=True)
with concurrent.futures.ThreadPoolExecutor(max_workers=4) as ex:list(ex.map(run,json.load(open(r/'manifest.json'))['selected']))
