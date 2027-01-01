#!/bin/bash
set -euo pipefail
export PYTHONPATH="$PWD/geo00829/runtime:$PWD/geo00830/scripts"
python -u geo00830/prebuild.py
mkdir -p geo00830/fresh-graphs
for f in geo00830/graphs/*-candidates.json; do case "$f" in *geo30-recover-*) continue;; esac; ln -s "$(realpath "$f")" "geo00830/fresh-graphs/$(basename "$f")"; done
python geo00830/scripts/seam_plan.py --new geo00830/fresh-graphs --prior geo00830/prior-graphs --out geo00830/seams.json --audit geo00830/seam-plan.json
python geo00830/scripts/expand_catalogue.py restore/Tractopia-city-full.json --out geo00830/final --baseline geo00827 --baseline-graphs geo00830/prior-graphs --baseline-package restore/Tractopia-GEO-008.27-Continental-Restriction-Audit.zip --graphs geo00830/graphs --prebuilt geo00830/prebuilt --seams geo00830/seams.json > geo00830/final-summary.json
python - <<'PY'
import json,pathlib,shutil
r=pathlib.Path('geo00830/final');old=pathlib.Path('geo00827')
# Existing published-scope identity evidence is carried forward byte-for-byte; not newly checked.
shutil.copyfile(old/'published-scope-held.json',r/'published-scope-held.json')
a=json.load(open(r/'audit.json'));a['published_scope_held']=len(json.load(open(r/'published-scope-held.json')));a['published_scope_evidence_reused']=True
(r/'audit.json').write_text(json.dumps(a,separators=(',',':'),ensure_ascii=False))
PY
python geo00830/scripts/source_plan.py restore/Tractopia-city-full.json geo00830/final/unconnected-city-gaps.json geo00827/source-index/geofabrik-index.json --packs geo00830/final --out geo00830/final/source-plan.json
