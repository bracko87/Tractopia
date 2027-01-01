#!/bin/bash
set -euo pipefail
while [ -f geo00838/finalize-hold ]; do sleep 5; done
export PYTHONPATH="$PWD/geo00834/runtime:$PWD/geo00838/scripts"
test -s geo00838/target-review.json
mkdir -p geo00838/fresh-graphs
for f in geo00838/graphs/*-candidates.json; do case "$f" in *geo38-recover-*) continue;; esac; ln -sf "$(realpath "$f")" "geo00838/fresh-graphs/$(basename "$f")"; done
if [ ! -s geo00838/seams.json ]; then python geo00838/scripts/seam_plan.py --new geo00838/fresh-graphs --prior geo00838/prior-graphs --out geo00838/seams.json --audit geo00838/seam-plan.json; fi
python geo00838/scripts/expand_catalogue.py restore/Tractopia-city-full.json --out geo00838/final --baseline geo00837/final --baseline-graphs geo00838/prior-graphs --baseline-package /mnt/data/Tractopia-GEO-008.37-Partial-Road-Checkpoint.zip --graphs geo00838/graphs --prebuilt geo00838/prebuilt --seams geo00838/seams.json > geo00838/final-summary.json
python - <<'PY'
import json,pathlib,shutil
r=pathlib.Path('geo00838/final');old=pathlib.Path('geo00837/final')
# Existing published-scope identity evidence is carried forward byte-for-byte; not newly checked.
shutil.copyfile(old/'published-scope-held.json',r/'published-scope-held.json')
a=json.load(open(r/'audit.json'));a['published_scope_held']=len(json.load(open(r/'published-scope-held.json')));a['published_scope_evidence_reused']=True
(r/'audit.json').write_text(json.dumps(a,separators=(',',':'),ensure_ascii=False))
PY
python geo00838/scripts/source_plan.py restore/Tractopia-city-full.json geo00838/final/unconnected-city-gaps.json geo00838/geofabrik-index.json --packs geo00838/final --out geo00838/final/source-plan.json
