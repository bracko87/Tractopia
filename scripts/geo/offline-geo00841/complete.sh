#!/bin/bash
set -euo pipefail
export PYTHONPATH="$PWD/geo00834/runtime:$PWD/geo00841/scripts"
python geo00841/verify_tiles.py
python geo00841/verify_alternate.py
bash geo00841/finalize.sh
python geo00841/summarize_review.py
python geo00841/write_release.py
python geo00841/package.py
