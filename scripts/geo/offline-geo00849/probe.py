import concurrent.futures,subprocess,re,json,pathlib
r=pathlib.Path('geo00849');plan=json.load(open('geo00848/final/source-plan.json'))['sources'];unused={'greece','andalucia','arnsberg-regbez','karlsruhe-regbez','duesseldorf-regbez','koeln-regbez','muenster-regbez','oberbayern','rheinland-pfalz','us/new-york','us/florida','norcal','socal','southcoast-admreg','dolnoslaskie','slaskie','pomorskie'}
def probe(g):
 u=g['source_url'];cmd=subprocess.run(['curl','-fsIL','--max-time','20',u],capture_output=True,text=True);h={};status='';locations=[]
 for line in cmd.stdout.splitlines():
  if line.startswith('HTTP/'):status=line;h={}
  elif ':' in line:
   k,v=line.split(':',1);h[k.lower()]=v.strip()
   if k.lower()=='location':locations.append(v.strip())
 l=h.get('content-length','');ok=cmd.returncode==0 and re.match(r'HTTP/\S+ 200(?: |$)',status) and l.isdigit() and int(l)>0 and locations and re.search(r'-\d{6}\.osm\.pbf$',locations[-1])
 n=g['source_id'].replace('/','-');(r/'sources'/(n+'-head.txt')).write_text(cmd.stdout)
 return {**g,'bytes':int(l) if ok else None,'fixed_url':locations[-1] if ok else None,'status':'ready' if ok else 'held'}
with concurrent.futures.ThreadPoolExecutor(max_workers=8) as ex:res=list(ex.map(probe,[g for g in plan if not g['source_previously_prepared'] and g['source_id'] not in {'auvergne','bourgogne','vestlandet'}]))
(r/'source-probes.json').write_text(json.dumps(res,indent=2));print([(x['source_id'],x['pending_cities'],x['bytes']) for x in res],flush=True)
