import io

p = 'Assets/Scripts/Adventure/world_view.gd'
s = io.open(p, encoding='utf-8').read()


def rep(old, new, count=1):
    global s
    if old not in s:
        raise SystemExit('MISSING: ' + old[:140])
    s = s.replace(old, new, count)


def cut(start_marker, end_marker, new_text):
    global s
    a = s.find(start_marker)
    b = s.find(end_marker)
    if a < 0 or b < 0 or b <= a:
        raise SystemExit('CUT MISSING: ' + start_marker[:80])
    s = s[:a] + new_text + s[b:]


# ---- E) _tick_npc_units -> _tick_npc_visuals（只画 token，逻辑全交 sim） ----
cut('''## 每帧：控制器先走，token 跟像素位置；跨格才改仓库格（交互靠它）。''',
    '''## NPC token 之间按位置校正 z：下沿 Y 大的在前；同高时 X 小的在前（与 _resort_sprites 同口径）。''',
'''## 每帧视觉拍（S5）：逻辑（控制器/走格/落账/决策）全在 sim.tick_npc_ai；
## 这里只读同一份 unit 把 token 摆到控制器像素位置，并画遮挡黄环/生活字/躲藏显隐。
func _tick_npc_visuals(delta: float) -> void:
	if not _loaded or _npc_units.is_empty():
		return
	if UIMgr.is_live() and UIMgr.Instance.is_modal_blocking():
		return
	_npc_occlusion_timer -= delta
	var check_occlusion := _npc_occlusion_timer <= 0.0
	if check_occlusion:
		_npc_occlusion_timer = NPC_OCCLUSION_INTERVAL
	for key in _npc_units.keys():
		var unit: Dictionary = _npc_units[key]
		var control = unit.get("control")
		var token := unit.get("token") as Control
		if control == null or token == null or not is_instance_valid(token):
			continue
		token.position = control.position()
		_sync_npc_visual_state(unit)
		_sync_npc_xray(unit)
		if check_occlusion:
			_update_npc_occlusion(unit)
	# NPC 之间的层序：每帧按脚下位置做局部交换（不是整层重排），避免两个人交错时
	# 互相当对方是空气；与 NPC 每步不整层重排的定案兼容。
	_sort_npc_z()


## 按 unit 的逻辑字段同步视觉：躲藏显隐、走路翻面、生活动作字 + 睡觉暗化。
## 字段由 sim 的执行器写（ai_kind/hidden/facing/control 的段信息）。
func _sync_npc_visual_state(unit: Dictionary) -> void:
	var token := unit.get("token") as Control
	if token == null or not is_instance_valid(token):
		return
	var hidden := bool(unit.get("hidden", false))
	if token.visible == hidden:
		token.visible = not hidden
	var layer := unit.get("xray_layer") as Control
	if layer != null and is_instance_valid(layer):
		layer.visible = not hidden
	# 走路翻面：读控制器当前段的起止格（朝向口径与拆件前一致）。
	var control = unit.get("control")
	if control != null and control.is_moving():
		var seg: Dictionary = control.segment_cells()
		if not seg.is_empty():
			_set_npc_facing(unit, WorldLogic.facing_dir(seg["from"], seg["to"]))
	_sync_npc_life_visual(unit)


## 生活动作视觉占位（S5 搬回视图）：按 ai_kind 挂/撤头顶动作字与睡觉暗化。
## 数据源仍是 NpcBrain.LIFE_ACTION_MARKS / LIFE_SLEEP_DIM（执行器与探针按名引用）。
func _sync_npc_life_visual(unit: Dictionary) -> void:
	var kind := str(unit.get("ai_kind", ""))
	var want_mark := NpcBrain.LIFE_ACTION_MARKS.get(kind, "")
	var mark: Variant = unit.get("life_mark")
	var token := unit.get("token") as Control
	if not want_mark.is_empty() and mark == null and token != null and is_instance_valid(token):
		var label := Label.new()
		label.name = "LifeActionMark"
		label.text = str(want_mark)
		label.add_theme_font_size_override("font_size", 12)
		label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.6))
		label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
		label.add_theme_constant_override("outline_size", 3)
		label.position = Vector2(HERO_SIZE.x * 0.5 - 12.0, -26.0)
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		token.add_child(label)
		unit["life_mark"] = label
	elif want_mark.is_empty() and mark != null:
		if is_instance_valid(mark):
			(mark as Node).queue_free()
		unit.erase("life_mark")
	var dim := kind == "sleep"
	var sprite := unit.get("sprite") as TextureRect
	if sprite != null and bool(unit.get("life_dimmed", false)) != dim:
		sprite.modulate = NpcBrain.LIFE_SLEEP_DIM if dim else Color(1.0, 1.0, 1.0)
		unit["life_dimmed"] = dim


''')

# ---- F) 执行器薄转发段整体删掉（逻辑都在 sim/npc_brain；探针按名调的入口保留最小集） ----
cut('''## NPC 的 AI 图 id：物件 ai > NPC 表行 ai > 默认日常图（逻辑在 npc_brain.gd，薄转发）。''',
    '''# ------------------------------------------------------------------ 怪物世界 AI（按 JSON 执行）''',
'''## NPC 的 AI 图 id：物件 ai > NPC 表行 ai > 默认日常图（判定在执行器，薄转发）。
func _npc_ai_id_of(obj: Dictionary, row: Dictionary) -> String:
	if _sim != null and _sim.npc_brain() != null:
		return _sim.npc_brain()._npc_ai_id_of(obj, row)
	return NPC_AI_DEFAULT


## 每拍意图+执行（逻辑在 sim 的 npc_brain）：视图只在探针/手动驱动时按名调用。
func _tick_npc_ai(unit: Dictionary, delta: float) -> void:
	if _sim != null and _sim.npc_brain() != null:
		_sim.npc_brain()._tick_npc_ai(unit, delta)


## 没有 AI 结果时的旧行为（薄转发）。
func _npc_ai_fallback(unit: Dictionary, delta: float) -> void:
	if _sim != null and _sim.npc_brain() != null:
		_sim.npc_brain()._npc_ai_fallback(unit, delta)


## 让控制器走一条到目标格的路（薄转发）。
func _npc_walk_to(unit: Dictionary, target: Vector2i) -> bool:
	if _sim != null and _sim.npc_brain() != null:
		return bool(_sim.npc_brain()._npc_walk_to(unit, target))
	return false


## 日常 AI 的 actor（薄转发）。
func _npc_actor(unit: Dictionary) -> Dictionary:
	if _sim != null and _sim.npc_brain() != null:
		return _sim.npc_brain()._npc_actor(unit)
	return {}


## 日常 AI 的 ctx（薄转发）。
func _npc_ctx(unit: Dictionary) -> Dictionary:
	if _sim != null and _sim.npc_brain() != null:
		return _sim.npc_brain()._npc_ctx(unit)
	return {}


func _npc_action_point(action: Dictionary) -> Vector2i:
	if _sim != null and _sim.npc_brain() != null:
		return _sim.npc_brain()._npc_action_point(action)
	return Vector2i(-1, -1)


## NPC ctx.gold（薄转发）。
func _npc_gold() -> int:
	if _sim != null and _sim.npc_brain() != null:
		return _sim.npc_brain()._npc_gold()
	return 0


''')

io.open(p, 'w', encoding='utf-8').write(s)
print('OK')
