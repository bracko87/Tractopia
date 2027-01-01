#!/bin/bash
set -euo pipefail
export PYTHONPATH="$PWD/geo00844/runtime:$PWD/geo00849/scripts"
python geo00849/verify_fresh.py
bash geo00849/finalize.sh
python geo00849/summarize_review.py
python geo00849/package.py
