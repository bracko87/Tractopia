#!/bin/bash
set -euo pipefail
export PYTHONPATH="$PWD/geo00834/runtime:$PWD/geo00836/scripts"
while [ ! -s geo00836/logs/finland-prepare-retry-status.log ]; do sleep 5; done
if grep -q '^Prepared finland ' geo00836/logs/finland-prepare-retry-status.log; then
 python geo00836/finish_finland.py >geo00836/logs/finland-final-replay.log 2>&1
 ln -sf "$(realpath geo00836/graphs/finland-candidates.json)" geo00836/fresh-graphs/finland-candidates.json
 mv geo00836/seams.json geo00836/seams-before-finland.json
 mv geo00836/seam-plan.json geo00836/seam-plan-before-finland.json
 python geo00836/scripts/seam_plan.py --new geo00836/fresh-graphs --prior geo00836/prior-graphs --out geo00836/seams.json --audit geo00836/seam-plan.json >geo00836/logs/seam-plan.log 2>&1
 python geo00836/verify_sources.py >geo00836/logs/source-validation.log 2>&1
fi
touch geo00836/sources-finished
rm geo00836/finalize-hold
