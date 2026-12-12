#!/bin/bash
cd "E:/GodotProject/WebGameGD/XunHuanGD" || exit 1
G="/c/Godot_v4.5.2-stable_win64/Godot_v4.5.2-stable_win64_console.exe"
run_tscn() {
  n="$1"; t="${2:-360}"
  timeout -s KILL "$t" "$G" --headless --path . "res://tests/$n.tscn" > "Temp/_bat_$n.log" 2>&1
  echo "DONE $n exit=$?"
}
run_script() {
  n="$1"; t="${2:-360}"
  timeout -s KILL "$t" "$G" --headless --path . --script "res://tests/$n.gd" > "Temp/_bat_$n.log" 2>&1
  echo "DONE $n exit=$?"
}
run_tscn world 420
run_tscn _monster_ai_probe 300
run_tscn _battle_item_probe 300
run_tscn _battle_rounds_probe 300
run_tscn _window_search_probe 300
run_tscn _path_editor_probe 300
run_tscn _editor_panel_probe 300
run_tscn test_event_editor 300
run_tscn test_event_branch5 300
run_tscn _npc_request_probe 300
run_tscn _npc_group_probe 300
run_script test_ai_editor 480
run_script _ai_vocab_probe 300
run_script _ai_param_probe 300
run_script test_ai_settings_panel 300
run_script test_emotion_panel 300
run_script _bt_layout_probe 300
run_script _dialogue_compile_probe 300
timeout -s KILL 240 "$G" --path . --script res://tests/_bt_wiring_probe.gd > Temp/_bat__bt_wiring_probe.log 2>&1
echo "DONE _bt_wiring_probe exit=$?"
echo "ALL DONE"
