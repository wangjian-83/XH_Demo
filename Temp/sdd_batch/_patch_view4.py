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


# ---- G) 怪物 AI 所有权段整体换成：每帧入口委托 sim + token 插值器 + 事件处理 ----
cut('''# ------------------------------------------------------------------ 怪物世界 AI（按 JSON 执行）''',
    '''## 对话开/关消息（DIALOGUE_STARTED / DIALOGUE_ENDED）：只认 payload 里的 object，''',
'''# ------------------------------------------------------------------ 怪物 AI（S5：逻辑归 sim，这里只画）

## 每帧：逻辑拍（同步活跃窗 + 调度器，全在 sim）后，按 step 事件把 token 插值推完。
## 战斗/弹窗时整段让位（与拆件前同口径；sim 侧也各自有守卫）。
func _tick_monster_ai(delta: float) -> void:
	if not _loaded or _sim == null or not _sim.ai_ready():
		return
	if UIMgr.is_live() and UIMgr.Instance.is_modal_blocking():
		return
	if _battle_active:
		return
	var tick_start := Time.get_ticks_usec()
	_sim.tick_monster_ai(delta)
	var tick_us := Time.get_ticks_usec() - tick_start
	if tick_us >= 10000:
		var scheduler = _sim.monster_scheduler()
		print("MONSTER_TICK_SLOW %.1fms processed=%d window=%d"
			% [float(tick_us) / 1000.0,
				int(scheduler.last_processed()) if scheduler != null else 0,
				int(scheduler.size()) if scheduler != null else 0])
	_advance_monster_slides(delta)


## 怪迈步插值（S5）：sim 发 monster_step 建一段，这里每帧按 dur 推 token 像素位置；
## 作废事件把 token 收回格心。逻辑格与落账在 sim，视图只画。
func _advance_monster_slides(delta: float) -> void:
	if _monster_slides.is_empty():
		return
	for raw_id in _monster_slides.keys():
		var slide: Dictionary = _monster_slides[raw_id]
		slide["t"] = float(slide.get("t", 0.0)) + delta
		var token: Variant = slide.get("token")
		if token == null or not is_instance_valid(token):
			_monster_slides.erase(raw_id)
			continue
		var dur := maxf(float(slide.get("dur", 0.0)), 0.001)
		var frac := clampf(float(slide["t"]) / dur, 0.0, 1.0)
		var size: Vector2 = (token as Control).size
		var from_cell: Vector2i = slide.get("from", Vector2i(-1, -1))
		var to_cell: Vector2i = slide.get("to", Vector2i(-1, -1))
		(token as Control).position = _monster_pos(from_cell, size).lerp(
			_monster_pos(to_cell, size), frac)
		if frac >= 1.0:
			_monster_slides.erase(raw_id)


## 怪立绘左上角（与流式件 object_pos 同口径）。
func _monster_pos(cell: Vector2i, size: Vector2) -> Vector2:
	return WorldLogic.object_pos(cell, size, "monster", _map_h, TILE)


## sim 的怪物迈步事件 → 视图插值段。token 用格上现查的流式件节点。
func _on_monster_step(event: Dictionary) -> void:
	var id := str(event.get("id", ""))
	if id.is_empty():
		return
	var to_cell: Vector2i = event.get("to", Vector2i(-1, -1))
	var token := _monster_token_at(to_cell)
	if token == null:
		token = _monster_token_at(event.get("from", Vector2i(-1, -1)))
	if token == null:
		return
	_monster_tokens[id] = token
	_monster_slides[id] = {
		"token": token, "from": event.get("from", Vector2i(-1, -1)), "to": to_cell,
		"dur": float(event.get("dur", 0.0)), "t": 0.0,
	}


## 作废：把 token 收回它脚下格的格心（这一刻 sim 的逻辑格还是 from）。
func _on_monster_step_cancel(event: Dictionary) -> void:
	var id := str(event.get("id", ""))
	var token := _monster_tokens.get(id) as Control
	if token == null or not is_instance_valid(token):
		token = _monster_token_at(event.get("cell", Vector2i(-1, -1)))
	_monster_slides.erase(id)
	if token != null and is_instance_valid(token):
		token.position = _monster_pos(event.get("cell", Vector2i(-1, -1)), token.size)


## 原地翻面：只翻左右，同方向不重复写。
func _on_monster_facing(event: Dictionary) -> void:
	var id := str(event.get("id", ""))
	var token := _monster_tokens.get(id) as Control
	if token == null or not is_instance_valid(token):
		token = _monster_token_at(event.get("cell", Vector2i(-1, -1)))
	if token == null or not is_instance_valid(token):
		return
	var sprite := token.get_node_or_null("Sprite") as TextureRect
	if sprite != null:
		sprite.flip_h = int(event.get("dir", 0)) > 0


## 这格的怪物 token：流式件按格挂出来的池节点（没进视野就是 null）。
func _monster_token_at(cell: Vector2i) -> Control:
	if not is_instance_valid(_object_stream):
		return null
	for raw in _object_stream.cell_tokens().get(cell, []):
		var token := raw as Control
		if token == null or not is_instance_valid(token):
			continue
		if str(token.get_meta("pool_key", "")).begins_with("monster:"):
			return token
	return null


''')

# ---- H) 对话开/关改发命令给 sim ----
rep('''func _on_dialogue_started(payload: Variant = null) -> void:
	var unit := _npc_unit_from_payload(payload)
	if unit.is_empty() or bool(unit.get("ai_paused", false)):
		return
	unit["ai_paused"] = true
	var control = unit.get("control")
	if control != null and control.is_moving():
		control.abort()
	unit["walking"] = false
	unit["timer"] = 0.0
	# 情绪层事件源（2026-11-14 定案）：
	# 久别重逢——上次对话隔了 reunion_days 个游戏天再开口，先记一次“重逢”再记“交谈”；
	# 首次见面（没记过天）不算重逢。天数记在 NPC 单位上，跟世界实例走。
	var today := _world_day()
	var last_day := int(unit.get("last_talk_day", -1))
	if AIMgr.is_live() and AIMgr.Instance.has_method("apply_emotion_event"):
		var actor := _npc_actor(unit)
		if today >= 0 and last_day >= 0 and today - last_day >= _reunion_days():
			AIMgr.Instance.apply_emotion_event(actor, "reunion")
		AIMgr.Instance.apply_emotion_event(actor, "talk")
	if today >= 0:
		unit["last_talk_day"] = today


func _on_dialogue_ended(payload: Variant = null) -> void:
	var unit := _npc_unit_from_payload(payload)
	if unit.is_empty() or not bool(unit.get("ai_paused", false)):
		return
	unit["ai_paused"] = false
	unit["walking"] = false
	unit["timer"] = _npc_resume_buffer''',
'''func _on_dialogue_started(payload: Variant = null) -> void:
	if _sim == null:
		return
	var npc_id := _npc_id_from_payload(payload)
	if npc_id.is_empty():
		return
	_sim.npc_pause(npc_id)


func _on_dialogue_ended(payload: Variant = null) -> void:
	if _sim == null:
		return
	var npc_id := _npc_id_from_payload(payload)
	if npc_id.is_empty():
		return
	_sim.npc_resume(npc_id)''')

# ---- I) 情绪事件：sim 落账（视图只转）----
rep('''func _on_emotion_event(payload: Variant = null) -> void:
	if not (payload is Dictionary):
		return
	var event_id := str((payload as Dictionary).get("event", "")).strip_edges()
	if event_id.is_empty():
		return
	var unit := _npc_unit_from_payload(payload)
	if unit.is_empty():
		# object 没带 / 不是同一份引用时按 npc_id 兜底（_npc_units 以 object id 为键）。
		var npc_id := str((payload as Dictionary).get("npc_id", "")).strip_edges()
		if not npc_id.is_empty() and _npc_units.has(npc_id):
			unit = _npc_units[npc_id] as Dictionary
	if unit.is_empty() or not AIMgr.is_live() or not AIMgr.Instance.has_method("apply_emotion_event"):
		return
	AIMgr.Instance.apply_emotion_event(_npc_actor(unit), event_id)
	# 被搭话/被安抚：记下说话方，执行器停住并面向对方（对话不是各说各话）。
	if payload is Dictionary:
		var source_id := str((payload as Dictionary).get("source_id", "")).strip_edges()
		var focus := float((payload as Dictionary).get("focus_seconds", 0.0))
		if not source_id.is_empty() and focus > 0.0:
			unit["social_partner"] = source_id
			unit["social_until"] = focus
			unit["social_role"] = "listener"''',
'''func _on_emotion_event(payload: Variant = null) -> void:
	if _sim != null:
		_sim.apply_npc_emotion(payload)


## 消息 payload → NPC 单位 id（object.id 或 npc_id；找不到给空串）。
func _npc_id_from_payload(payload: Variant) -> String:
	var unit := _npc_unit_from_payload(payload)
	if not unit.is_empty():
		return str(unit.get("id", ""))
	if payload is Dictionary:
		return str((payload as Dictionary).get("npc_id", "")).strip_edges()
	return ""''')

io.open(p, 'w', encoding='utf-8').write(s)
print('OK')
