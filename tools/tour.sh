#!/usr/bin/env bash
# Whole-app tour with screenshots. tools/tour.sh <out_dir> [exe] [port]. The AI part talks to a stand-in service on this computer.
cd "$(dirname "$0")/.."; . tools/env.sh
mkdir -p "$1"; OUT=$(cygpath -am "$1"); PORT=${3:-18931}; rm -rf "$OUT/export"
python tools/fake_ai.py $PORT & S=$!; trap "kill $S 2>/dev/null" EXIT; sleep 1
if [ -n "$2" ]; then set -- "$2"; else set -- "$GD" --path game; fi
timeout 170 "$@" --resolution 1920x1080 -- --tour "$OUT" --ai $PORT 2>&1 | grep -E 'TOUR|ERROR|error|at:' | sort | uniq -c | tail -25
