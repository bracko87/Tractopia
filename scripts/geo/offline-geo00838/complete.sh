#!/bin/bash
set -euo pipefail
while [ ! -s geo00838/target-review.json ]; do sleep 5; done
export PYTHONPATH="$PWD/geo00834/runtime:$PWD/geo00838/scripts"
python geo00838/verify_sources.py
bash geo00838/finalize.sh
python geo00838/summarize_review.py
python geo00838/write_release.py
python geo00838/package.py
