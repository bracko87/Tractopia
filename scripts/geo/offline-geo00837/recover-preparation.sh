#!/bin/bash
set -u
export PYTHONPATH="$PWD/geo00834/runtime:$PWD/geo00837/scripts"
while [ ! -s geo00837/logs/aquitaine-prepare-retry-status.log ]; do sleep 5; done
for n in ireland-and-northern-ireland central-fed-district; do
 while [ "$(awk '/MemAvailable:/{print $2}' /proc/meminfo)" -lt 6500000 ]; do sleep 5; done
 python -u geo00837/prepare_existing.py "$n" >"geo00837/logs/$n-prepare-retry-status.log" 2>&1 || true
done
