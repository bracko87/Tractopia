#!/bin/bash
set -euo pipefail
export PYTHONPATH="$PWD/geo00834/runtime:$PWD/geo00839/scripts"
python geo00839/combine_reviews.py
python geo00839/verify_sources.py
bash geo00839/finalize.sh
python geo00839/summarize_review.py
python geo00839/write_release.py
python geo00839/package.py
