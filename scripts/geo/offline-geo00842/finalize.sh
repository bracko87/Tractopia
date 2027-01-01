#!/bin/bash
set -euo pipefail
export PYTHONPATH="$PWD/geo00834/runtime:$PWD/geo00842/scripts"
echo '[]' >geo00842/seams.json
python geo00842/scripts/expand_catalogue.py restore/Tractopia-city-full.json --out geo00842/final --baseline geo00841/final --baseline-graphs geo00842/prior-graphs --baseline-package /mnt/data/Tractopia-GEO-008.41-Compact-Road-Expansion.zip --graphs geo00842/graphs --prebuilt geo00842/prebuilt --seams geo00842/seams.json > geo00842/final-summary.json
python - <<'PY'
import json,pathlib,shutil
r=pathlib.Path('geo00842/final');old=pathlib.Path('geo00841/final')
shutil.copyfile(old/'published-scope-held.json',r/'published-scope-held.json')
a=json.load(open(r/'audit.json'));a['published_scope_held']=len(json.load(open(r/'published-scope-held.json')));a['published_scope_evidence_reused']=True
(r/'audit.json').write_text(json.dumps(a,separators=(',',':'),ensure_ascii=False))
PY
python geo00842/scripts/source_plan.py restore/Tractopia-city-full.json geo00842/final/unconnected-city-gaps.json geo00842/geofabrik-index.json --packs geo00842/final --out geo00842/final/source-plan.json
