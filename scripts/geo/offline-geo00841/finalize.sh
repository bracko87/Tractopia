#!/bin/bash
set -euo pipefail
while [ -f geo00841/finalize-hold ]; do sleep 5; done
export PYTHONPATH="$PWD/geo00834/runtime:$PWD/geo00841/scripts"
test -s geo00841/target-review.json
mkdir -p geo00841/fresh-graphs geo00841/seam-input
for f in geo00841/graphs/*-candidates.json; do case "$f" in *geo41-recover-*|*geo41-cache-*|*geo41-alt-*) continue;; esac; ln -sf "$(realpath "$f")" "geo00841/fresh-graphs/$(basename "$f")"; case "$f" in *geo41-access-*) continue;; esac; ln -sf "$(realpath "$f")" "geo00841/seam-input/$(basename "$f")"; done
if [ ! -s geo00841/seams.json ]; then python geo00841/scripts/seam_plan.py --new geo00841/seam-input --prior geo00841/prior-graphs --out geo00841/seams.json --audit geo00841/seam-plan.json; fi
python geo00841/scripts/expand_catalogue.py restore/Tractopia-city-full.json --out geo00841/final --baseline geo00840/final --baseline-graphs geo00841/prior-graphs --baseline-package /mnt/data/Tractopia-GEO-008.40-Partial-Road-Checkpoint.zip --graphs geo00841/graphs --prebuilt geo00841/prebuilt --seams geo00841/seams.json > geo00841/final-summary.json
python - <<'PY'
import json,pathlib,shutil
r=pathlib.Path('geo00841/final');old=pathlib.Path('geo00840/final')
# Existing published-scope identity evidence is carried forward byte-for-byte; not newly checked.
shutil.copyfile(old/'published-scope-held.json',r/'published-scope-held.json')
a=json.load(open(r/'audit.json'));a['published_scope_held']=len(json.load(open(r/'published-scope-held.json')));a['published_scope_evidence_reused']=True
(r/'audit.json').write_text(json.dumps(a,separators=(',',':'),ensure_ascii=False))
PY
python geo00841/scripts/source_plan.py restore/Tractopia-city-full.json geo00841/final/unconnected-city-gaps.json geo00841/geofabrik-index.json --packs geo00841/final --out geo00841/final/source-plan.json
