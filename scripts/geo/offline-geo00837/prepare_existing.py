"""Retry graph preparation only from a previously verified complete raw extract."""
import json,pathlib,subprocess,sys,hashlib,time,fcntl,shutil,resource
r=pathlib.Path('geo00837');n=sys.argv[1];g=next(x for x in json.load(open(r/'manifest.json'))['selected'] if x['file_stem']==n);raw=r/'sources'/(n+'.osm.pbf');rec=json.load(open(r/'sources'/(n+'-receipt.json')));graph=r/'graphs'/(n+'-candidates.json');log=r/'logs'/(n+'-run.log');assert not graph.exists() and rec['status']=='complete-source' and rec['received_bytes']==raw.stat().st_size==g['source_bytes'] and rec['sha256']==hashlib.file_digest(raw.open('rb'),'sha256').hexdigest()
# Serialize disk-backed large source work. Lock released automatically on process exit.
lock=None
if n in ('central-fed-district','ukraine','ontario'):
 lock=(r/'large-preparation.lock').open('a');fcntl.flock(lock,fcntl.LOCK_EX)
# Wait for bounded memory availability before replaying a large extract.
disk='--disk-index' in sys.argv or n in ('central-fed-district','ukraine','ontario')
for attempt in range(120):
 m={x.split(':')[0]:int(x.split()[1]) for x in open('/proc/meminfo') if x.startswith('MemAvailable:')};
 if m['MemAvailable']>=(2300 if disk else 5120)*1024:break
 time.sleep(5)
else:raise SystemExit('HELD: insufficient free memory for verified source preparation')
cmd=[sys.executable,str(r/'scripts/prepare_osm.py'),'--source',str(raw),'--source-url',g['url'],'--world',g['world'],'--country',g['country'],'--region',g['region'],'--catalogue',str(r/(g['world']+'-catalogue.json')),'--major-secondary','--source-plan-batch','--bounds',*map(str,g['bounds']),'--out',str(graph)]
if disk:cmd += ['--disk-index-dir',str(r/'index-tmp')]
def cap_file():
 if disk:
  free=shutil.disk_usage(r).free;cap=max(0,min(2500*1024**2,free-750*1024**2))
  if cap<512*1024**2:raise RuntimeError('Insufficient disk space for temporary index')
  resource.setrlimit(resource.RLIMIT_FSIZE,(cap,cap))
with (r/'logs'/(n+'-prepare-retry.log')).open('w') as f:c=subprocess.run(cmd,stdout=f,stderr=subprocess.STDOUT,preexec_fn=cap_file)
# Clean only our own exact temporary index directories if the subprocess could not.
if disk:
 for d in (r/'index-tmp').glob('osm-index-*'):
  if d.is_dir():shutil.rmtree(d)

if c.returncode:
 with log.open('a') as f:f.write(f'HELD: preparation retry exit {c.returncode}\n')
 raise SystemExit(f'HELD: preparation retry exit {c.returncode}')
with log.open('a') as f:f.write(f'Prepared {n} {graph.stat().st_size}\n')
print('Prepared',n,graph.stat().st_size,flush=True)
