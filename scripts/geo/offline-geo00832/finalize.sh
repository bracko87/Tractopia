#!/bin/bash
set -euo pipefail
export PYTHONPATH="$PWD/geo00829/runtime:$PWD/geo00832/scripts"
python -u geo00832/prebuild.py
mkdir -p geo00832/fresh-graphs
for f in geo00832/graphs/*-candidates.json; do case "$f" in *geo32-recover-*) continue;; esac; ln -s "$(realpath "$f")" "geo00832/fresh-graphs/$(basename "$f")"; done
python geo00832/scripts/seam_plan.py --new geo00832/fresh-graphs --prior geo00832/prior-graphs --out geo00832/seams.json --audit geo00832/seam-plan.json
python geo00832/scripts/expand_catalogue.py restore/Tractopia-city-full.json --out geo00832/final --baseline geo00831/final --baseline-graphs geo00832/prior-graphs --baseline-package restore/Tractopia-GEO-008.31-Priority-Road-Expansion.zip --graphs geo00832/graphs --prebuilt geo00832/prebuilt --seams geo00832/seams.json > geo00832/final-summary.json
python - <<'PY'
import json,pathlib,shutil
r=pathlib.Path('geo00832/final');old=pathlib.Path('geo00831/final')
# Existing published-scope identity evidence is carried forward byte-for-byte; not newly checked.
shutil.copyfile(old/'published-scope-held.json',r/'published-scope-held.json')
a=json.load(open(r/'audit.json'));a['published_scope_held']=len(json.load(open(r/'published-scope-held.json')));a['published_scope_evidence_reused']=True
(r/'audit.json').write_text(json.dumps(a,separators=(',',':'),ensure_ascii=False))
PY
python geo00832/scripts/source_plan.py restore/Tractopia-city-full.json geo00832/final/unconnected-city-gaps.json geo00827/source-index/geofabrik-index.json --packs geo00832/final --out geo00832/final/source-plan.json
