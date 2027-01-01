"""One extra medium-source worker with a memory reserve, no duplicate work."""
import pathlib,json,time,subprocess,sys
r=pathlib.Path('geo00850')
m=json.load(open(r/'manifest.json'))
todo=sorted([x for x in m if 160000000<x['bytes']<=240000000],key=lambda x:-len(x['target_ids']))
for x in todo:
 while True:
  avail=next(int(s.split()[1]) for s in open('/proc/meminfo') if s.startswith('MemAvailable:'))
  if avail>=4500000:break
  time.sleep(5)
 subprocess.run([sys.executable,'-u','-c','import json;from tertiary_review import run;v=run(json.loads(__import__("sys").argv[1]));print("MEDIUM RESULT",v["region"],v["status"],len(v["linked_ids"]),flush=True)',json.dumps(x)],check=False)
print('MEDIUM COMPLETE',flush=True)
