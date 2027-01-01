#!/bin/bash
set -euo pipefail
export PYTHONPATH="$PWD/geo00844/runtime:$PWD/geo00844/scripts"
echo '[]' >geo00844/seams.json
python geo00844/scripts/expand_catalogue.py geo00844/restore/Tractopia-city-full.json --out geo00844/final --baseline geo00844/baseline --baseline-graphs geo00844/baseline/prepared-graphs --baseline-package geo00844/restore/Tractopia-GEO-008.43-Compact-Road-Expansion.zip --graphs geo00844/graphs --prebuilt geo00844/prebuilt --seams geo00844/seams.json > geo00844/final-summary.json
python - <<'PY'
import json,pathlib,shutil
r=pathlib.Path('geo00844/final');old=pathlib.Path('geo00844/baseline')
shutil.copyfile(old/'published-scope-held.json',r/'published-scope-held.json')
a=json.load(open(r/'audit.json'));a['published_scope_held']=len(json.load(open(r/'published-scope-held.json')));a['published_scope_evidence_reused']=True
(r/'audit.json').write_text(json.dumps(a,separators=(',',':'),ensure_ascii=False))
PY
python geo00844/scripts/source_plan.py geo00844/restore/Tractopia-city-full.json geo00844/final/unconnected-city-gaps.json geo00844/baseline/source-index/geofabrik-index.json --packs geo00844/final --out geo00844/final/source-plan.json
