#!/bin/bash
set -euo pipefail
export PYTHONPATH="$PWD/geo00844/runtime:$PWD/geo00845/scripts"
python geo00845/verify_connectors.py
bash geo00845/finalize.sh
python geo00845/summarize_review.py
python geo00845/package.py
