#!/bin/bash
set -u
export PYTHONPATH="$PWD/geo00834/runtime:$PWD/geo00837/scripts"
while ! grep -Eq '^Prepared ukraine |^HELD ukraine ' geo00837/logs/download-batch.log; do sleep 5; done
python -u geo00837/prepare_existing.py ontario --disk-index >geo00837/logs/ontario-prepare-retry-status.log 2>&1
