#!/bin/bash
set -euo pipefail
while [ ! -s geo00836/logs/finland-prepare-retry-status.log ]; do sleep 5; done
touch geo00836/sources-finished
mkdir -p geo00836/fresh-graphs
for f in geo00836/graphs/*-candidates.json; do case "$f" in *geo36-recover-*) continue;; esac; ln -sf "$(realpath "$f")" "geo00836/fresh-graphs/$(basename "$f")"; done
export PYTHONPATH="$PWD/geo00834/runtime:$PWD/geo00836/scripts"
python geo00836/verify_sources.py >geo00836/logs/source-validation.log 2>&1 & p=$!
python geo00836/scripts/seam_plan.py --new geo00836/fresh-graphs --prior geo00836/prior-graphs --out geo00836/seams.json --audit geo00836/seam-plan.json >geo00836/logs/seam-plan.log 2>&1 & q=$!
wait "$p"; wait "$q"
while [ ! -s geo00836/target-review.json ]; do sleep 5; done
bash geo00836/finalize.sh >geo00836/logs/finalize.log 2>&1
python geo00836/summarize_review.py >geo00836/logs/review-summary.log
