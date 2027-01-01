#!/bin/bash
set -euo pipefail
export PYTHONPATH="$PWD/geo00829/runtime:$PWD/geo00831/scripts"
python -u geo00831/prebuild.py
mkdir -p geo00831/fresh-graphs
for f in geo00831/graphs/*-candidates.json; do case "$f" in *geo31-recover-*) continue;; esac; ln -s "$(realpath "$f")" "geo00831/fresh-graphs/$(basename "$f")"; done
python geo00831/scripts/seam_plan.py --new geo00831/fresh-graphs --prior geo00831/prior-graphs --out geo00831/seams.json --audit geo00831/seam-plan.json
python geo00831/scripts/expand_catalogue.py restore/Tractopia-city-full.json --out geo00831/final --baseline geo00830/final --baseline-graphs geo00831/prior-graphs --baseline-package /mnt/data/Tractopia-GEO-008.30-Balanced-Road-Expansion.zip --graphs geo00831/graphs --prebuilt geo00831/prebuilt --seams geo00831/seams.json > geo00831/final-summary.json
python - <<'PY'
import json,pathlib,shutil
r=pathlib.Path('geo00831/final');old=pathlib.Path('geo00830/final')
# Existing published-scope identity evidence is carried forward byte-for-byte; not newly checked.
shutil.copyfile(old/'published-scope-held.json',r/'published-scope-held.json')
a=json.load(open(r/'audit.json'));a['published_scope_held']=len(json.load(open(r/'published-scope-held.json')));a['published_scope_evidence_reused']=True
(r/'audit.json').write_text(json.dumps(a,separators=(',',':'),ensure_ascii=False))
PY
python geo00831/scripts/source_plan.py restore/Tractopia-city-full.json geo00831/final/unconnected-city-gaps.json geo00827/source-index/geofabrik-index.json --packs geo00831/final --out geo00831/final/source-plan.json
