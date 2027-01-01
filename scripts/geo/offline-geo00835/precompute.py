"""Replay completed regional graphs while downloads continue; prefer ready work rather than waiting on the first regions."""
import pathlib,json,time,concurrent.futures,os
from connect_catalogue import connect
from actual_catalogue import normalize,verify_pack
r=pathlib.Path('geo00835');cat,_=normalize(json.load(open('restore/Tractopia-city-full.json')))
def run(n):
 g=json.load((r/'graphs'/(n+'-candidates.json')).open());p=connect(g,cat);verify_pack(g,p)
 f=r/'prebuilt'/(n+'-candidates-actual-corridors.json');tmp=f.with_suffix('.tmp');tmp.write_text(json.dumps(p,separators=(',',':'),ensure_ascii=False));tmp.replace(f)
 print(n,len(p['corridors']),p['audit']['cities_with_any_candidate'],flush=True)
pending={x['file_stem'] for x in json.load(open(r/'manifest.json'))['selected']};jobs={};deadline=time.monotonic()+1200
with concurrent.futures.ThreadPoolExecutor(max_workers=3) as ex:
 while pending or jobs:
  for n in list(pending):
   log=r/'logs'/(n+'-run.log');t=log.read_text() if log.exists() else ''
   if 'Prepared '+n+' ' in t:
    jobs[ex.submit(run,n)]=n;pending.remove(n)
   elif 'HELD:' in t:
    print(n,'held',flush=True);pending.remove(n)
  for f in list(jobs):
   if f.done():
    n=jobs.pop(f)
    try:f.result()
    except Exception as e:print(n,'replay held',str(e),flush=True)
  if time.monotonic()>deadline and pending:print('Not ready',sorted(pending),flush=True);pending.clear()
  if pending or jobs:time.sleep(2)
