#!/bin/bash
set -euo pipefail
export PYTHONPATH="$PWD/geo00844/runtime:$PWD/geo00847/scripts"
python geo00847/verify_fresh.py
bash geo00847/finalize.sh
python geo00847/summarize_review.py
python geo00847/package.py
