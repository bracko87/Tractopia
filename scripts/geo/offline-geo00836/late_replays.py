"""Replay recovered regions skipped by the initial source watcher; wait for explicit completion."""
import pathlib,json,time,concurrent.futures
from connect_catalogue import connect
from actual_catalogue import normalize,verify_pack
r=pathlib.Path('geo00836');cat,_=normalize(json.load(open('restore/Tractopia-city-full.json')));pending=set();done=set();jobs={}
def run(n):
 f=r/'prebuilt'/(n+'-candidates-actual-corridors.json')
 if f.exists():return
 g=json.load((r/'graphs'/(n+'-candidates.json')).open());p=connect(g,cat);verify_pack(g,p);tmp=f.with_suffix('.late-tmp');tmp.write_text(json.dumps(p,separators=(',',':'),ensure_ascii=False));tmp.replace(f);print(n,len(p['corridors']),p['audit']['cities_with_any_candidate'],flush=True)
deadline=time.monotonic()+1800
with concurrent.futures.ThreadPoolExecutor(max_workers=2) as ex:
 while time.monotonic()<deadline:
  t=(r/'logs/precompute.log').read_text() if (r/'logs/precompute.log').exists() else ''
  pending.update(l.split()[0] for l in t.splitlines() if l.endswith(' held') and len(l.split())==2 and l.split()[0] not in done)
  for n in list(pending):
   log=r/'logs'/(n+'-run.log');f=r/'prebuilt'/(n+'-candidates-actual-corridors.json')
   if f.exists():pending.remove(n);done.add(n)
   elif log.exists() and 'Prepared '+n+' ' in log.read_text():pending.remove(n);done.add(n);jobs[ex.submit(run,n)]=n
   elif (r/'sources-finished').exists():pending.remove(n);done.add(n);print(n,'held after retry',flush=True)
  for f in list(jobs):
   if f.done():
    n=jobs.pop(f)
    try:f.result()
    except Exception as e:print(n,'replay held',str(e),flush=True)
  if (r/'sources-finished').exists() and not pending and not jobs:break
  time.sleep(2)
