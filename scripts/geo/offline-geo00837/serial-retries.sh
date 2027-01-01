#!/bin/bash
set -u
export PYTHONPATH="$PWD/geo00834/runtime:$PWD/geo00837/scripts"
# Process only one large extract at a time; priority on the two largest city pools.
for n in ukraine central-fed-district ontario; do
 python -u geo00837/prepare_existing.py "$n" --disk-index >"geo00837/logs/$n-prepare-retry-status.log" 2>&1 || true
 if [ -f geo00837/graphs/"$n"-candidates.json ] && ! grep -q "^Prepared $n " "geo00837/logs/$n-prepare-retry-status.log"; then
  mv geo00837/graphs/"$n"-candidates.json geo00837/graphs/"$n"-incomplete.json
 fi
done
touch geo00837/sources-finished
