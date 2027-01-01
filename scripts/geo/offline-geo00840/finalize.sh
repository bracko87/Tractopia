#!/bin/bash
set -euo pipefail
while [ -f geo00840/finalize-hold ]; do sleep 5; done
export PYTHONPATH="$PWD/geo00834/runtime:$PWD/geo00840/scripts"
test -s geo00840/target-review.json
mkdir -p geo00840/fresh-graphs geo00840/seam-input
for f in geo00840/graphs/*-candidates.json; do case "$f" in *geo40-recover-*|*geo40-cache-*) continue;; esac; ln -sf "$(realpath "$f")" "geo00840/fresh-graphs/$(basename "$f")"; case "$f" in *geo40-access-*) continue;; esac; ln -sf "$(realpath "$f")" "geo00840/seam-input/$(basename "$f")"; done
if [ ! -s geo00840/seams.json ]; then python geo00840/scripts/seam_plan.py --new geo00840/seam-input --prior geo00840/prior-graphs --out geo00840/seams.json --audit geo00840/seam-plan.json; fi
python geo00840/scripts/expand_catalogue.py restore/Tractopia-city-full.json --out geo00840/final --baseline geo00839/final --baseline-graphs geo00840/prior-graphs --baseline-package /mnt/data/Tractopia-GEO-008.39-Compact-Road-Expansion.zip --graphs geo00840/graphs --prebuilt geo00840/prebuilt --seams geo00840/seams.json > geo00840/final-summary.json
python - <<'PY'
import json,pathlib,shutil
r=pathlib.Path('geo00840/final');old=pathlib.Path('geo00839/final')
# Existing published-scope identity evidence is carried forward byte-for-byte; not newly checked.
shutil.copyfile(old/'published-scope-held.json',r/'published-scope-held.json')
a=json.load(open(r/'audit.json'));a['published_scope_held']=len(json.load(open(r/'published-scope-held.json')));a['published_scope_evidence_reused']=True
(r/'audit.json').write_text(json.dumps(a,separators=(',',':'),ensure_ascii=False))
PY
python geo00840/scripts/source_plan.py restore/Tractopia-city-full.json geo00840/final/unconnected-city-gaps.json geo00840/geofabrik-index.json --packs geo00840/final --out geo00840/final/source-plan.json
