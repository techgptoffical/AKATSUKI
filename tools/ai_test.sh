#!/usr/bin/env bash
# Provider system test against stand-in services on this computer. No real service or key is used. Its three parts run at the same time.
cd "$(dirname "$0")/.."; . tools/env.sh
PORT=${1:-18917}
python tools/fake_ai.py $PORT & A=$!; python tools/fake_ai.py $((PORT+1)) & B=$!; python tools/fake_ai.py $((PORT+2)) & C=$!; trap "kill $A $B $C 2>/dev/null" EXIT; sleep 1
half() { timeout 100 "$GD" --headless --path game res://tools/ai_test.tscn -- $1 $2 2>&1 | grep -E '^FAIL|^AI TEST|SCRIPT ERROR' -A3 | head -40; }
half $PORT a & H=$!; half $((PORT+2)) c & I=$!; half $((PORT+1)) b; wait $H $I
