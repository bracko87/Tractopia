"""One prioritized large-source worker after the medium queue; strict memory reserve."""
import pathlib,json,time,subprocess,sys
r=pathlib.Path('geo00850');m=json.load(open(r/'manifest.json'))
while 'MEDIUM COMPLETE' not in (r/'logs/medium-worker.log').read_text():time.sleep(3)
for n in ['greece','us-new-york','oberbayern','rheinland-pfalz']:
 x=next(x for x in m if x['region']==n)
 if (r/'result-cache'/(n+'.json')).exists():continue
 while not (r/'result-cache'/(n+'.json')).exists():
  avail=next(int(s.split()[1]) for s in open('/proc/meminfo') if s.startswith('MemAvailable:'))
  if avail>=6500000:
   subprocess.run([sys.executable,'-u','-c','import json;from tertiary_review import run;v=run(json.loads(__import__("sys").argv[1]));print("PRIORITY RESULT",v["region"],v["status"],len(v["linked_ids"]),flush=True)',json.dumps(x)],check=False);break
  time.sleep(5)
print('PRIORITY COMPLETE',flush=True)
