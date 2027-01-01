#!/bin/bash
set -euo pipefail
export PYTHONPATH="$PWD/geo00834/runtime:$PWD/geo00834/scripts"
python -u geo00834/prebuild.py
mkdir -p geo00834/fresh-graphs
for f in geo00834/graphs/*-candidates.json; do case "$f" in *geo34-recover-*) continue;; esac; ln -sf "$(realpath "$f")" "geo00834/fresh-graphs/$(basename "$f")"; done
if [ ! -s geo00834/seams.json ]; then python geo00834/scripts/seam_plan.py --new geo00834/fresh-graphs --prior geo00834/prior-graphs --out geo00834/seams.json --audit geo00834/seam-plan.json; fi
python geo00834/scripts/expand_catalogue.py restore/Tractopia-city-full.json --out geo00834/final --baseline geo00833/final --baseline-graphs geo00834/prior-graphs --baseline-package restore/Tractopia-GEO-008.33-Compact-Road-Expansion.zip --graphs geo00834/graphs --prebuilt geo00834/prebuilt --seams geo00834/seams.json > geo00834/final-summary.json
python - <<'PY'
import json,pathlib,shutil
r=pathlib.Path('geo00834/final');old=pathlib.Path('geo00833/final')
# Existing published-scope identity evidence is carried forward byte-for-byte; not newly checked.
shutil.copyfile(old/'published-scope-held.json',r/'published-scope-held.json')
a=json.load(open(r/'audit.json'));a['published_scope_held']=len(json.load(open(r/'published-scope-held.json')));a['published_scope_evidence_reused']=True
(r/'audit.json').write_text(json.dumps(a,separators=(',',':'),ensure_ascii=False))
PY
python geo00834/scripts/source_plan.py restore/Tractopia-city-full.json geo00834/final/unconnected-city-gaps.json geo00834/geofabrik-index.json --packs geo00834/final --out geo00834/final/source-plan.json
