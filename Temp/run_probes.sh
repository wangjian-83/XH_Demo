#!/bin/bash
GODOT="C:/Godot_v4.5.2-stable_win64/Godot_v4.5.2-stable_win64_console.exe"
OUT="$1"
: > "$OUT"
while read -r t; do
  [ -z "$t" ] && continue
  [ -f "tests/$t.tscn" ] || continue
  res=$(timeout 60 "$GODOT" --headless --path . "res://tests/$t.tscn" 2>&1 | grep -E "RESULT:|PASS \(|FAIL \(|\[.*\] (PASS|FAIL)|checks=.*failed=|BAG_MIGRATION\] (PASS|FAIL)" | tail -1)
  if [ -z "$res" ]; then res="(no-result/timeout)"; fi
  echo "$t | $res" >> "$OUT"
done < Temp/probes2.txt
