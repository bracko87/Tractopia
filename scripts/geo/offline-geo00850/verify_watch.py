"""One bounded background verification worker; no concurrent writes to route evidence."""
import time,traceback,pathlib,json
from verify_tertiary import cached_verify,read,r
done=set()
while True:
 p=r/'tertiary-review.json'
 try:vs=read(p) if p.exists() else []
 except json.JSONDecodeError:time.sleep(2);continue
 for v in vs:
  n=v['region']
  if n in done:continue
  # The source scans for positives are the expensive proof; no need to delay them.
  try:
   x=cached_verify(v);print('BACKGROUND VERIFIED',n,x['status'],len(x.get('linked_ids',[])),flush=True);done.add(n)
  except Exception:
   print('BACKGROUND VERIFICATION FAILED',n,flush=True);traceback.print_exc();done.add(n)
 if 'TERTIARY COMPLETE' in (r/'logs/tertiary-review.log').read_text() and len(done)==len(vs)==63:break
 time.sleep(2)
print('BACKGROUND COMPLETE',len(done),flush=True)
