#!/bin/bash
set -euo pipefail
while [ -f geo00839/finalize-hold ]; do sleep 5; done
export PYTHONPATH="$PWD/geo00834/runtime:$PWD/geo00839/scripts"
test -s geo00839/target-review.json
mkdir -p geo00839/fresh-graphs geo00839/seam-input
for f in geo00839/graphs/*-candidates.json; do case "$f" in *geo39-recover-*|*geo39-cache-*) continue;; esac; ln -sf "$(realpath "$f")" "geo00839/fresh-graphs/$(basename "$f")"; case "$f" in *geo39-access-*) continue;; esac; ln -sf "$(realpath "$f")" "geo00839/seam-input/$(basename "$f")"; done
if [ ! -s geo00839/seams.json ]; then python geo00839/scripts/seam_plan.py --new geo00839/seam-input --prior geo00839/prior-graphs --out geo00839/seams.json --audit geo00839/seam-plan.json; fi
python geo00839/scripts/expand_catalogue.py restore/Tractopia-city-full.json --out geo00839/final --baseline geo00838/final --baseline-graphs geo00839/prior-graphs --baseline-package /mnt/data/Tractopia-GEO-008.38-Compact-Road-Expansion.zip --graphs geo00839/graphs --prebuilt geo00839/prebuilt --seams geo00839/seams.json > geo00839/final-summary.json
python - <<'PY'
import json,pathlib,shutil
r=pathlib.Path('geo00839/final');old=pathlib.Path('geo00838/final')
# Existing published-scope identity evidence is carried forward byte-for-byte; not newly checked.
shutil.copyfile(old/'published-scope-held.json',r/'published-scope-held.json')
a=json.load(open(r/'audit.json'));a['published_scope_held']=len(json.load(open(r/'published-scope-held.json')));a['published_scope_evidence_reused']=True
(r/'audit.json').write_text(json.dumps(a,separators=(',',':'),ensure_ascii=False))
PY
python geo00839/scripts/source_plan.py restore/Tractopia-city-full.json geo00839/final/unconnected-city-gaps.json geo00839/geofabrik-index.json --packs geo00839/final --out geo00839/final/source-plan.json
