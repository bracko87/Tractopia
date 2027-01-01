#!/bin/bash
set -euo pipefail
export PYTHONPATH="$PWD/geo00834/runtime:$PWD/geo00835/scripts"
if [ ! -s geo00835/target-review.json ]; then python -u geo00835/prebuild.py; fi
mkdir -p geo00835/fresh-graphs
for f in geo00835/graphs/*-candidates.json; do case "$f" in *geo35-recover-*) continue;; esac; ln -sf "$(realpath "$f")" "geo00835/fresh-graphs/$(basename "$f")"; done
if [ ! -s geo00835/seams.json ]; then python geo00835/scripts/seam_plan.py --new geo00835/fresh-graphs --prior geo00835/prior-graphs --out geo00835/seams.json --audit geo00835/seam-plan.json; fi
python geo00835/scripts/expand_catalogue.py restore/Tractopia-city-full.json --out geo00835/final --baseline geo00834/final --baseline-graphs geo00835/prior-graphs --baseline-package /mnt/data/Tractopia-GEO-008.34-Compact-Road-Expansion.zip --graphs geo00835/graphs --prebuilt geo00835/prebuilt --seams geo00835/seams.json > geo00835/final-summary.json
python - <<'PY'
import json,pathlib,shutil
r=pathlib.Path('geo00835/final');old=pathlib.Path('geo00834/final')
# Existing published-scope identity evidence is carried forward byte-for-byte; not newly checked.
shutil.copyfile(old/'published-scope-held.json',r/'published-scope-held.json')
a=json.load(open(r/'audit.json'));a['published_scope_held']=len(json.load(open(r/'published-scope-held.json')));a['published_scope_evidence_reused']=True
(r/'audit.json').write_text(json.dumps(a,separators=(',',':'),ensure_ascii=False))
PY
python geo00835/scripts/source_plan.py restore/Tractopia-city-full.json geo00835/final/unconnected-city-gaps.json geo00835/geofabrik-index.json --packs geo00835/final --out geo00835/final/source-plan.json
