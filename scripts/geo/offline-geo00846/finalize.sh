#!/bin/bash
set -euo pipefail
export PYTHONPATH="$PWD/geo00844/runtime:$PWD/geo00846/scripts"
echo '[]' >geo00846/seams.json
python geo00846/scripts/expand_catalogue.py geo00844/restore/Tractopia-city-full.json --out geo00846/final --baseline geo00845/final --baseline-graphs geo00844/graphs --baseline-package /mnt/data/Tractopia-GEO-008.45-Compact-Road-Expansion.zip --graphs geo00846/graphs --prebuilt geo00846/prebuilt --seams geo00846/seams.json > geo00846/final-summary.json
python - <<'PY'
import json,pathlib,shutil
r=pathlib.Path('geo00846/final');old=pathlib.Path('geo00845/final')
shutil.copyfile(old/'published-scope-held.json',r/'published-scope-held.json')
a=json.load(open(r/'audit.json'));a['published_scope_held']=len(json.load(open(r/'published-scope-held.json')));a['published_scope_evidence_reused']=True
(r/'audit.json').write_text(json.dumps(a,separators=(',',':'),ensure_ascii=False))
PY
python geo00846/scripts/source_plan.py geo00844/restore/Tractopia-city-full.json geo00846/final/unconnected-city-gaps.json geo00844/baseline/source-index/geofabrik-index.json --packs geo00846/final --out geo00846/final/source-plan.json
