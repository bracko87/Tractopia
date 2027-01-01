#!/bin/bash
export PYTHONPATH="$PWD/geo00834/runtime:$PWD/geo00838/scripts"
for n in ukraine central-fed-district ontario; do
  python -u geo00838/prepare_existing.py "$n" || true
done
touch geo00838/sources-finished
