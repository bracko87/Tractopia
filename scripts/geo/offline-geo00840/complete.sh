#!/bin/bash
set -euo pipefail
export PYTHONPATH="$PWD/geo00834/runtime:$PWD/geo00840/scripts"
test -f geo00840/sources-finished
# Final Sweden retry overwrites earlier held evidence; never read it before new checkpoint.
while [ geo00840/logs/retry-sweden-compact.log -nt geo00840/sweden-retry-review.json ]; do sleep 2; done
python - <<'PYMERGE'
import json,pathlib
r=pathlib.Path('geo00840');p=r/'target-review.json';d=json.load(p.open());qs=sorted(r.glob('*-retry-review.json'))
if qs:
 (r/'initial-target-review.json').write_text(json.dumps(d,indent=2));new={x['region']:x for q in qs for x in json.load(q.open())};d=[new.get(x['region'],x) for x in d];p.write_text(json.dumps(d,indent=2))
PYMERGE
python geo00840/verify_sources.py
bash geo00840/finalize.sh
python geo00840/summarize_review.py
python geo00840/write_release.py
python geo00840/package.py
