#!/usr/bin/env bash
# The app's cloud part from connecting to the morning report, against stand-ins on this PC. Between its parts the app is really closed.
cd "$(dirname "$0")/.."; . tools/env.sh
P=${1:-18990}; mkdir -p .tmp
D="$APPDATA/Godot/app_userdata"; for d in "$D"/*/cloudtest$P; do [ -d "$d" ] && rm -rf "$d"; done
(cd cloud && exec node --no-warnings test/cf.mjs $P ${SLOW:-400}) > .tmp/cf$P.txt 2>&1 & S=$!; trap "curl -s -m 12 http://127.0.0.1:$P/_end >/dev/null; kill $S 2>/dev/null" EXIT
for i in $(seq 40); do grep -q ready .tmp/cf$P.txt && break; sleep 0.25; done
part() { timeout 70 "$GD" --headless --path game res://tools/cloud_test.tscn -- $P $1 2>&1 | grep -E '^FAIL|^CLOUD APP|^notice|finished in the cloud|SCRIPT ERROR|Parse Error' -A2 | cut -c1-900; }
OUT=$(part first); echo "$OUT"; echo "$OUT" | grep -q "first.*PASS" || { echo "The first part failed, so the rest is not run."; exit 1; }; echo "--- the app is closed, the cloud works alone ---"; T=$SECONDS
until curl -s http://127.0.0.1:$P/_facts | grep -q '"pulls":\[{'; do sleep 1; [ $((SECONDS - T)) -gt 75 ] && { echo "FAIL the cloud did not finish alone"; break; }; done; echo "alone for $((SECONDS - T)) s"
part second; part last; grep -i "stand-in error" -A3 .tmp/cf$P.txt | head
