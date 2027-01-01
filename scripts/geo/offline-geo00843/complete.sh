#!/bin/bash
set -euo pipefail
export PYTHONPATH="$PWD/geo00834/runtime:$PWD/geo00843/scripts"
python geo00843/verify_review.py
bash geo00843/finalize.sh
python geo00843/summarize_review.py
python geo00843/package.py
