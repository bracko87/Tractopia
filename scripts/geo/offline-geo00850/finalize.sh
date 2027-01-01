#!/bin/bash
set -euo pipefail
export PYTHONPATH="$PWD/geo00844/runtime:$PWD/geo00850/scripts"
echo '[]' >geo00850/seams.json
python geo00850/scripts/expand_catalogue.py geo00844/restore/Tractopia-city-full.json --out geo00850/final --baseline geo00849/final --baseline-graphs geo00849/graphs --baseline-package /mnt/data/Tractopia-GEO-008.49-Compact-Road-Expansion.zip --graphs geo00850/graphs --prebuilt geo00850/prebuilt --seams geo00850/seams.json > geo00850/final-summary.json
python - <<'PY'
import json,pathlib,shutil
r=pathlib.Path('geo00850/final');old=pathlib.Path('geo00849/final')
shutil.copyfile(old/'published-scope-held.json',r/'published-scope-held.json')
a=json.load(open(r/'audit.json'));a['published_scope_held']=len(json.load(open(r/'published-scope-held.json')));a['published_scope_evidence_reused']=True
(r/'audit.json').write_text(json.dumps(a,separators=(',',':'),ensure_ascii=False))
PY
python geo00850/scripts/source_plan.py geo00844/restore/Tractopia-city-full.json geo00850/final/unconnected-city-gaps.json geo00844/baseline/source-index/geofabrik-index.json --packs geo00850/final --out geo00850/final/source-plan.json
