#!/usr/bin/env bash
# Fast syntax gate: loads every script in one process. The import step runs only when an asset, a file name or a class name changed. Exit 1 on any error.
cd "$(dirname "$0")/.."; . tools/env.sh
now=$( { find game -path game/.godot -prune -o -type f ! -name '*.import' ! -name '*.uid' ! -name '*.gd' -printf '%p %s %T@\n'; find game -name '*.gd' -printf '%p\n'; grep -rhE '^class_name|^extends' game --include=*.gd; } | sort | md5sum)
[ "$now" = "$(cat .tmp/import.key 2>/dev/null)" ] || { timeout 80 "$GD" --headless --path game --import >.tmp/import.log 2>&1; echo "$now" >.tmp/import.key; }
timeout 40 "$GD" --headless --path game -s res://tools/check.gd >.tmp/check.log 2>&1; c=$?
grep -A1 -E 'Parse Error|Compile Error|^BAD|^CHECKED' .tmp/check.log | grep -vE '^--|Failed to compile depended|Could not resolve class' | awk '/Parse Error/{p=$0;next} /at: GDScript/{if(p!="")print p" "$NF;p="";next} {print}' | sort -u | head -40; [ $c = 0 ] && echo "CHECK ok"; exit $c
