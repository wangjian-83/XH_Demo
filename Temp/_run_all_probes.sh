#!/bin/bash
GODOT="C:/Godot_v4.5.2-stable_win64/Godot_v4.5.2-stable_win64_console.exe"
OUT="Temp/_probe_results.txt"
: > "$OUT"
for tscn in tests/*.tscn; do
  t=$(basename "$tscn" .tscn)
  res=$(timeout -s KILL 90 "$GODOT" --headless --path . "res://$tscn" 2>&1)
  rc=$?
  line=$(echo "$res" | grep -oE "RESULT: [0-9]+ passed, [0-9]+ failed" | tail -1)
  if echo "$res" | grep -q "Parse Error\|Nonexistent function\|Nonexistent 'bool'\|Cannot find member\|Nonexistent member\|hides a global"; then
    err=$(echo "$res" | grep -E "Parse Error|Nonexistent|Cannot find member|hides a global" | head -1 | sed 's/^.*SCRIPT ERROR: //;s/^.*ERROR: //')
    echo "BRK|$t|$err" >> "$OUT"
  elif echo "$res" | grep -qE "[1-9][0-9]* failed"; then
    echo "FAIL|$t|$line" >> "$OUT"
  elif [ -n "$line" ]; then
    echo "PASS|$t|$line" >> "$OUT"
  else
    echo "NORESULT|$t|rc=$rc" >> "$OUT"
  fi
done
echo "DONE" >> "$OUT"
