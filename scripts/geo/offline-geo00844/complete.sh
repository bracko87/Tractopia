#!/bin/bash
set -euo pipefail
export PYTHONPATH="$PWD/geo00844/runtime:$PWD/geo00844/scripts"
python geo00844/verify_fresh.py
bash geo00844/finalize.sh
python geo00844/summarize_review.py
python geo00844/package.py
