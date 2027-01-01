#!/bin/bash
set -euo pipefail
export PYTHONPATH="$PWD/geo00829/runtime:$PWD/geo00833/scripts"
python -u geo00833/prebuild.py
mkdir -p geo00833/fresh-graphs
for f in geo00833/graphs/*-candidates.json; do case "$f" in *geo33-recover-*) continue;; esac; ln -s "$(realpath "$f")" "geo00833/fresh-graphs/$(basename "$f")"; done
python geo00833/scripts/seam_plan.py --new geo00833/fresh-graphs --prior geo00833/prior-graphs --out geo00833/seams.json --audit geo00833/seam-plan.json
python geo00833/scripts/expand_catalogue.py restore/Tractopia-city-full.json --out geo00833/final --baseline geo00832/final --baseline-graphs geo00833/prior-graphs --baseline-package /mnt/data/Tractopia-GEO-008.32-Compact-Road-Expansion.zip --graphs geo00833/graphs --prebuilt geo00833/prebuilt --seams geo00833/seams.json > geo00833/final-summary.json
python - <<'PY'
import json,pathlib,shutil
r=pathlib.Path('geo00833/final');old=pathlib.Path('geo00832/final')
# Existing published-scope identity evidence is carried forward byte-for-byte; not newly checked.
shutil.copyfile(old/'published-scope-held.json',r/'published-scope-held.json')
a=json.load(open(r/'audit.json'));a['published_scope_held']=len(json.load(open(r/'published-scope-held.json')));a['published_scope_evidence_reused']=True
(r/'audit.json').write_text(json.dumps(a,separators=(',',':'),ensure_ascii=False))
PY
python geo00833/scripts/source_plan.py restore/Tractopia-city-full.json geo00833/final/unconnected-city-gaps.json geo00827/source-index/geofabrik-index.json --packs geo00833/final --out geo00833/final/source-plan.json
