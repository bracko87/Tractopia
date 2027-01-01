#!/bin/bash
set -euo pipefail
while [ -f geo00837/finalize-hold ]; do sleep 5; done
export PYTHONPATH="$PWD/geo00834/runtime:$PWD/geo00837/scripts"
if [ ! -s geo00837/target-review.json ]; then python -u geo00837/prebuild.py; fi
mkdir -p geo00837/fresh-graphs
for f in geo00837/graphs/*-candidates.json; do case "$f" in *geo37-recover-*) continue;; esac; ln -sf "$(realpath "$f")" "geo00837/fresh-graphs/$(basename "$f")"; done
if [ ! -s geo00837/seams.json ]; then python geo00837/scripts/seam_plan.py --new geo00837/fresh-graphs --prior geo00837/prior-graphs --out geo00837/seams.json --audit geo00837/seam-plan.json; fi
python geo00837/scripts/expand_catalogue.py restore/Tractopia-city-full.json --out geo00837/final --baseline geo00836/final --baseline-graphs geo00837/prior-graphs --baseline-package restore/Tractopia-GEO-008.36-Compact-Road-Expansion.zip --graphs geo00837/graphs --prebuilt geo00837/prebuilt --seams geo00837/seams.json > geo00837/final-summary.json
python - <<'PY'
import json,pathlib,shutil
r=pathlib.Path('geo00837/final');old=pathlib.Path('geo00836/final')
# Existing published-scope identity evidence is carried forward byte-for-byte; not newly checked.
shutil.copyfile(old/'published-scope-held.json',r/'published-scope-held.json')
a=json.load(open(r/'audit.json'));a['published_scope_held']=len(json.load(open(r/'published-scope-held.json')));a['published_scope_evidence_reused']=True
(r/'audit.json').write_text(json.dumps(a,separators=(',',':'),ensure_ascii=False))
PY
python geo00837/scripts/source_plan.py restore/Tractopia-city-full.json geo00837/final/unconnected-city-gaps.json geo00837/geofabrik-index.json --packs geo00837/final --out geo00837/final/source-plan.json
