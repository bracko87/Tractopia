#!/bin/bash
set -euo pipefail
while [ -f geo00836/finalize-hold ]; do sleep 5; done
export PYTHONPATH="$PWD/geo00834/runtime:$PWD/geo00836/scripts"
if [ ! -s geo00836/target-review.json ]; then python -u geo00836/prebuild.py; fi
mkdir -p geo00836/fresh-graphs
for f in geo00836/graphs/*-candidates.json; do case "$f" in *geo36-recover-*) continue;; esac; ln -sf "$(realpath "$f")" "geo00836/fresh-graphs/$(basename "$f")"; done
if [ ! -s geo00836/seams.json ]; then python geo00836/scripts/seam_plan.py --new geo00836/fresh-graphs --prior geo00836/prior-graphs --out geo00836/seams.json --audit geo00836/seam-plan.json; fi
python geo00836/scripts/expand_catalogue.py restore/Tractopia-city-full.json --out geo00836/final --baseline geo00835/final --baseline-graphs geo00836/prior-graphs --baseline-package /mnt/data/Tractopia-GEO-008.35-Compact-Road-Expansion.zip --graphs geo00836/graphs --prebuilt geo00836/prebuilt --seams geo00836/seams.json > geo00836/final-summary.json
python - <<'PY'
import json,pathlib,shutil
r=pathlib.Path('geo00836/final');old=pathlib.Path('geo00835/final')
# Existing published-scope identity evidence is carried forward byte-for-byte; not newly checked.
shutil.copyfile(old/'published-scope-held.json',r/'published-scope-held.json')
a=json.load(open(r/'audit.json'));a['published_scope_held']=len(json.load(open(r/'published-scope-held.json')));a['published_scope_evidence_reused']=True
(r/'audit.json').write_text(json.dumps(a,separators=(',',':'),ensure_ascii=False))
PY
python geo00836/scripts/source_plan.py restore/Tractopia-city-full.json geo00836/final/unconnected-city-gaps.json geo00836/geofabrik-index.json --packs geo00836/final --out geo00836/final/source-plan.json
