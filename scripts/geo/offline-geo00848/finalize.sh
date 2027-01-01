#!/bin/bash
set -euo pipefail
export PYTHONPATH="$PWD/geo00844/runtime:$PWD/geo00848/scripts"
echo '[]' >geo00848/seams.json
python geo00848/scripts/expand_catalogue.py geo00844/restore/Tractopia-city-full.json --out geo00848/final --baseline geo00847/final --baseline-graphs geo00847/graphs --baseline-package /mnt/data/Tractopia-GEO-008.47-Compact-Road-Expansion.zip --graphs geo00848/graphs --prebuilt geo00848/prebuilt --seams geo00848/seams.json > geo00848/final-summary.json
python - <<'PY'
import json,pathlib,shutil
r=pathlib.Path('geo00848/final');old=pathlib.Path('geo00847/final')
shutil.copyfile(old/'published-scope-held.json',r/'published-scope-held.json')
a=json.load(open(r/'audit.json'));a['published_scope_held']=len(json.load(open(r/'published-scope-held.json')));a['published_scope_evidence_reused']=True
(r/'audit.json').write_text(json.dumps(a,separators=(',',':'),ensure_ascii=False))
PY
python geo00848/scripts/source_plan.py geo00844/restore/Tractopia-city-full.json geo00848/final/unconnected-city-gaps.json geo00844/baseline/source-index/geofabrik-index.json --packs geo00848/final --out geo00848/final/source-plan.json
