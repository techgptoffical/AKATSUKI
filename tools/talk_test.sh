#!/usr/bin/env bash
# Live voice in the real app against stand-in services on this computer: talk_test.sh <port> <picture folder>. No microphone, key or outside service is used.
cd "$(dirname "$0")/.."; . tools/env.sh
P=${1:-18990}; O=${2:-.tmp/talk}; mkdir -p "$O"
python tools/fake_ai.py $P & A=$!; python tools/fake_live.py $((P+1)) "$O/record.json" & B=$!; trap "kill $A $B 2>/dev/null" EXIT; sleep 1
timeout 110 "$GD" --path game --position 0,1050 -- --tour "$(cygpath -w "$PWD/$O")" quiet talk $P $((P+1)) > "$O/log.txt" 2>&1; grep -E "^TOUR|^FAIL|^TALK|^LIVE|SCRIPT ERROR" -A2 "$O/log.txt" | grep -v "^--" | head -40 | cut -c1-600
python - "$O/record.json" <<'P'
import json, sys
r = json.load(open(sys.argv[1], encoding="utf8")); s = r["sessions"]
print("SERVICE faults=%s cuts=%d pauses=%d sound=%.1fs loud=%.1fs" % (r["faults"], r["cuts"], r["pauses"], r["ms"] / 1000, r["loud_ms"] / 1000)); print("answers", [(a["name"], a["response"]["worked"], a["response"]["result"][:80]) for a in r["answers"]])
for x in s: print(x["voice"], x["language"], x["model"], "handle" if x["handle"] else "-", len(x["tools"]), "tools", len(x["system"]), "letters of instructions")
P
