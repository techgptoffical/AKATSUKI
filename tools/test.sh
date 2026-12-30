#!/usr/bin/env bash
# Every check that needs no window, account, key or outside service, side by side. Exit 1 when one fails.
cd "$(dirname "$0")/.."; . tools/env.sh; mkdir -p .tmp/results; rm -f .tmp/results/*
[ -f build/helper/AkatsukiHelper.exe ] || bash tools/helper/build.sh || exit 1
bash tools/check.sh > .tmp/results/scripts 2>&1; cat .tmp/results/scripts
grep -q "CHECK ok" .tmp/results/scripts || { cat .tmp/check.log | tail -20; exit 1; }
one() { local n=$1 good=$2; shift 2; timeout "${LIMIT:-240}" "$@" > ".tmp/results/$n" 2>&1; if grep -qE "$good" ".tmp/results/$n" && ! grep -qE '^FAIL|SCRIPT ERROR|result=FAIL' ".tmp/results/$n"; then echo "ok    $n"; else echo "FAIL  $n"; grep -E 'FAIL|ERROR' -A3 ".tmp/results/$n" | head -20; tail -5 ".tmp/results/$n"; touch .tmp/results/bad; fi; }
one orders 'result=PASS' "$GD" --headless --path game -s res://tools/orders_test.gd &
one fence 'FENCE PASS' "$GD" --headless --path game -s res://tools/fence_test.gd &
one languages ' PASS' "$GD" --headless --path game -s res://tools/lang_test.gd &
one duties 'result=PASS' "$GD" --headless --path game res://tools/duty_test.tscn &
one providers 'result=PASS' bash tools/ai_test.sh 18930 &
[ -d cloud/node_modules ] && one cloud-engine 'ENGINE ([0-9]+)/\1' node --no-warnings cloud/test/unit.mjs &
wait; [ ! -f .tmp/results/bad ]
