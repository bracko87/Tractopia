#!/bin/bash
set -euo pipefail
export PYTHONPATH="$PWD/geo00834/runtime:$PWD/geo00842/scripts"
python geo00842/verify_bulk.py
bash geo00842/finalize.sh
python geo00842/summarize_review.py
python geo00842/package.py
