import re, sys, time

def edit(path, subs, must=True):
    with open(path, 'r', encoding='utf-8') as f:
        text = f.read()
    orig = text
    for a, b in subs:
        if a not in text:
            if must:
                raise SystemExit('MISSING in %s: %r' % (path, a))
            continue
        text = text.replace(a, b)
    if text != orig:
        for _ in range(6):
            try:
                with open(path, 'w', encoding='utf-8', newline='') as f:
                    f.write(text)
                break
            except OSError:
                time.sleep(0.4)
        print('updated', path)
    else:
        print('unchanged', path)

edit('Addons/AiGraph/ai_graph_panel.gd', [
    ('## 嵌入的情绪调参页实例（emotion_tuning_panel）。', '## 嵌入的情绪调参页实例（EmotionTuningPanel）。'),
])

edit('Addons/AiGraph/Plugin.gd', [
    ('（emotion_tuning_panel.gd / ai_settings_panel.gd 保持独立可 new，供探针测试）',
     '（EmotionTuningPanel.gd / AiSettingsPanel.gd 保持独立可 new，供探针测试）'),
])

probe = 'tests/_path_editor_probe.gd'
edit(probe, [
    ('preload("res://Addons/AiGraph/path_preset_window.gd")', 'preload("res://Addons/AiGraph/PathPresetWindow.gd")'),
    ('get("_canvas")', 'get("canvas")'),
    ('call("load_route"', 'call("LoadRoute"'),
    ('get("selected_point")', 'get("SelectedPoint")'),
    ('set("_routes"', 'set("Routes"'),
    ('call("_add_point_at"', 'call("AddPointAt"'),
    ('call("delete_selected_point")', 'call("DeleteSelectedPoint")'),
    ('call("_on_smooth_pressed")', 'call("OnSmoothPressed")'),
    ('connect("applied"', 'connect("Applied"'),
    ('set("_records"', 'set("Records"'),
    ('call("_on_apply")', 'call("OnApply")'),
    ('call("open_for"', 'call("OpenFor"'),
    ('get("_records")', 'get("Records")'),
    ('get("_routes")', 'get("Routes")'),
    ('call("_on_add_record")', 'call("OnAddRecord")'),
    ('get("_record")', 'get("Record")'),
    ('call("_on_record_selected"', 'call("OnRecordSelected"'),
    ('get("_view_w")', 'get("ViewW")'),
    ('call("_on_remove_record")', 'call("OnRemoveRecord")'),
])

edit('tests/_path_window_shot.gd', [
    ('preload("res://Addons/AiGraph/path_preset_window.gd")', 'preload("res://Addons/AiGraph/PathPresetWindow.gd")'),
    ('call("open_for", {})', 'call("OpenFor", {})'),
    ('get("_canvas")', 'get("canvas")'),
    ('call("load_route"', 'call("LoadRoute"'),
])

edit('tests/test_emotion_panel.gd', [
    ('preload("res://Addons/AiGraph/emotion_tuning_panel.gd")', 'preload("res://Addons/AiGraph/EmotionTuningPanel.gd")'),
    ('debug_load_dict', 'DebugLoadDict'),
    ('debug_set_event_impulse', 'DebugSetEventImpulse'),
    ('debug_set_personality', 'DebugSetPersonality'),
    ('debug_set_threshold', 'DebugSetThreshold'),
    ('debug_set_decay', 'DebugSetDecay'),
    ('debug_state', 'DebugState'),
    ('debug_values', 'DebugValues'),
    ('debug_inject', 'DebugInject'),
    ('debug_tick', 'DebugTick'),
    ('debug_reset', 'DebugReset'),
    ('debug_load', 'DebugLoad'),
    ('debug_save', 'DebugSave'),
    ('set("data_path"', 'set("DataPath"'),
    ('"scalar_count"', '"scalarCount"'),
    ('"threshold_count"', '"thresholdCount"'),
    ('"event_count"', '"eventCount"'),
    ('"event_field_count"', '"eventFieldCount"'),
    ('"personality_count"', '"personalityCount"'),
    ('"personality_field_count"', '"personalityFieldCount"'),
    ('"current_emotion"', '"currentEmotion"'),
])
