#!/bin/bash
set -euo pipefail
export PYTHONPATH="$PWD/geo00844/runtime:$PWD/geo00848/scripts"
python geo00848/verify_fresh.py
bash geo00848/finalize.sh
python geo00848/summarize_review.py
python geo00848/package.py
