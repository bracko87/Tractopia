#!/bin/bash
set -euo pipefail
export PYTHONPATH="$PWD/geo00844/runtime:$PWD/geo00850/scripts"
[ -f geo00850/primary-validation.json ] || python geo00850/verify_review.py
python geo00850/verify_tertiary.py
bash geo00850/finalize.sh
python geo00850/summarize_review.py
python geo00850/package.py
