#!/bin/bash
set -euo pipefail
export PYTHONPATH="$PWD/geo00844/runtime:$PWD/geo00846/scripts"
python geo00846/verify_connectors.py
bash geo00846/finalize.sh
python geo00846/summarize_review.py
python geo00846/package.py
