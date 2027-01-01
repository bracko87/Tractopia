#!/bin/bash
set -euo pipefail
export PYTHONPATH="$PWD/geo00844/runtime:$PWD/geo00849/scripts"
echo '[]' >geo00849/seams.json
python geo00849/scripts/expand_catalogue.py geo00844/restore/Tractopia-city-full.json --out geo00849/final --baseline geo00848/final --baseline-graphs geo00848/graphs --baseline-package /mnt/data/Tractopia-GEO-008.48-Compact-Road-Expansion.zip --graphs geo00849/graphs --prebuilt geo00849/prebuilt --seams geo00849/seams.json > geo00849/final-summary.json
python - <<'PY'
import json,pathlib,shutil
r=pathlib.Path('geo00849/final');old=pathlib.Path('geo00848/final')
shutil.copyfile(old/'published-scope-held.json',r/'published-scope-held.json')
a=json.load(open(r/'audit.json'));a['published_scope_held']=len(json.load(open(r/'published-scope-held.json')));a['published_scope_evidence_reused']=True
(r/'audit.json').write_text(json.dumps(a,separators=(',',':'),ensure_ascii=False))
PY
python geo00849/scripts/source_plan.py geo00844/restore/Tractopia-city-full.json geo00849/final/unconnected-city-gaps.json geo00844/baseline/source-index/geofabrik-index.json --packs geo00849/final --out geo00849/final/source-plan.json
