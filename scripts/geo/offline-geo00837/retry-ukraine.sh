#!/bin/bash
set -u
export PYTHONPATH="$PWD/geo00834/runtime:$PWD/geo00837/scripts"
while [ ! -s geo00837/logs/ontario-prepare-retry-status.log ]; do sleep 5; done
python -u geo00837/prepare_existing.py ukraine --disk-index >geo00837/logs/ukraine-prepare-retry-status.log 2>&1
