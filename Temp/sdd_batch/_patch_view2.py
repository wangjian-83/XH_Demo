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


# ---- A) 感知/目睹开战薄转发 ----
rep('''## 感知 fear 事件源（2026-11-14 定案）：世界 1Hz 拍逐 NPC 做英雄接近的边缘检测。
## 逐件判定在 npc_brain.tick_perception（执行器层），这里只排班；AIMgr 没装时执行器内落空。
func _tick_npc_perception() -> void:
	if _npc_brain == null or _npc_units.is_empty():
		return
	for key in _npc_units.keys():
		_npc_brain.tick_perception(_npc_units[key])


## 目睹开战（2026-11-14 定案）：开战位置取英雄格（战斗必在英雄身边开打，请求里没有坐标），
## 感知半径内的 NPC 同样发一次 attacked；逐件判定在 npc_brain.perceive_battle。
func _npc_witness_battle() -> void:
	if _npc_brain == null or _npc_units.is_empty():
		return
	var at: Vector2i = _hero_cell
	if at.x < 0:
		return
	for key in _npc_units.keys():
		_npc_brain.perceive_battle(_npc_units[key], at)
''',
'''## 感知 fear 事件源（S5 归 sim）：视图只做 1Hz 排班入口，逐件判定在 sim 的 NPC 脑。
func _tick_npc_perception() -> void:
	if _sim != null:
		_sim.tick_npc_perception()


## 目睹开战（S5 归 sim）：开战位置取英雄格，感知半径内的 NPC 记一次 attacked。
func _npc_witness_battle() -> void:
	if _sim != null:
		_sim.npc_witness_battle()
''')

# ---- B) _setup_npc_brain 整体换成 _setup_ai + 端口灌入 ----
cut('''func _setup_npc_brain() -> void:''',
    '''func _setup_npc_units() -> void:''',
'''## AI 装配（S5）：tunables + 视图侧闭包全部灌给 sim（attach_ai），执行器与门面归 sim；
## 随后按仓库里的 NPC 物件逐件建 token，把 token/sprite/xray 写进 sim 的同一份 unit 字典。
## 闭包只捕获 self、成员在调用时现读，换图后自动跟上（与拆件前门面同口径）。
func _setup_ai() -> void:
	if _sim == null or not _sim.ai_ready() or _sim.has_method("attach_ai") == false:
		pass
	var settings := _ai_settings()
	_npc_walk_scale = float(settings.get("npc_walk_speed_scale", NPC_WALK_SPEED_SCALE))
	_npc_pause_on_dialogue = bool(settings.get("npc_pause_on_dialogue", true))
	_npc_resume_buffer = float(settings.get("npc_dialogue_resume_buffer", NPC_AI_RESUME_BUFFER))
	var tunables := settings.duplicate(true)
	tunables["view_id"] = get_instance_id()
	tunables["hero_size"] = HERO_SIZE
	tunables["hero_speed"] = _hero_speed_px if _hero_speed_px > 0.0 else HERO_SPEED_PX
	tunables["monster_ai_sync_seconds"] = MONSTER_AI_SYNC_SECONDS
	tunables["monster_default_ai"] = MONSTER_AI_DEFAULT
	tunables["npc_dialogue_event_ttl"] = float(settings.get("npc_dialogue_event_ttl",
		AI_DIALOGUE_EVENT_TTL_DEFAULT))
	var dialogue_ttl := maxf(float(tunables["npc_dialogue_event_ttl"]), 0.0)
	var ports := {
		"ui_modal": func() -> bool:
			return UIMgr.is_live() and UIMgr.Instance.is_modal_blocking(),
		"view_tier": func(cell: Vector2i, was_near: bool) -> int:
			return _ai_view_tier(cell, was_near),
		"in_rain": func(cell: Vector2i) -> bool:
			return _cell_in_rain(cell),
		"unit_stunned": func(cell: Vector2i) -> bool:
			return is_world_unit_stunned(cell),
		"cover_anchor": func(cell: Vector2i) -> bool:
			return is_instance_valid(_object_stream) and _object_stream.cover_anchors().has(cell),
		"battle_request": func(obj: Dictionary) -> void:
			_request_monster_battle(obj),
		"ai_service": func():
			return AIMgr.Instance if AIMgr.is_live() else null,
		"emotion_ready": func() -> bool:
			return AIMgr.is_live(),
		"emotion_apply": func(actor: Dictionary, event_id: String) -> void:
			if AIMgr.is_live() and AIMgr.Instance.has_method("apply_emotion_event"):
				AIMgr.Instance.apply_emotion_event(actor, event_id),
		"emotion_values": func(actor: Dictionary) -> Dictionary:
			if not AIMgr.is_live():
				return {}
			var raw: Variant = AIMgr.Instance.emotion_values(actor)
			return raw if raw is Dictionary else {},
		"emotion_current": func(actor: Dictionary) -> String:
			if not AIMgr.is_live() or not AIMgr.Instance.has_method("current_emotion"):
				return ""
			return str(AIMgr.Instance.current_emotion(actor)),
		"emotion_deliver": func(target_actor: Dictionary, event_id: String,
				source_actor: Dictionary, expects_response: bool) -> bool:
			if not AIMgr.is_live():
				return false
			return bool(AIMgr.Instance.deliver_event(target_actor, event_id, source_actor,
				target_actor, expects_response, dialogue_ttl)),
		"emotion_pending_source": func(actor: Dictionary) -> String:
			if not AIMgr.is_live() or not AIMgr.Instance.has_method("pending_event_source"):
				return ""
			return str(AIMgr.Instance.pending_event_source(actor)),
		"emotion_consume": func(actor: Dictionary) -> void:
			if AIMgr.is_live() and AIMgr.Instance.has_method("consume_event"):
				AIMgr.Instance.consume_event(actor),
		"emotion_reunion_days": func() -> int:
			return _reunion_days(),
		# 交谈请求/情绪事件发布：执行器只组 payload，Kernel.events 只许视图碰。
		"npc_talk_publish": func(payload: Dictionary) -> void:
			Kernel.events.dispatch(Topics.NPC_TALK_REQUESTED, payload),
		"emotion_event_publish": func(payload: Dictionary) -> void:
			Kernel.events.dispatch(Topics.EMOTION_EVENT, payload),
		# 金币/背包/任务：DataMgr 与 QuestMgr 只许视图碰；每秒缓存的快照由视图刷。
		"ai_gold": func() -> int:
			if not DataMgr.is_live():
				return 0
			var data = DataMgr.Instance
			if data == null or not data.has_method("get_currency"):
				return 0
			return int(data.get_currency("gold")),
		"ai_items": func() -> Dictionary:
			return _ai_items_cache,
		"ai_quests": func() -> Dictionary:
			return _ai_quests_cache,
		"ai_quest_ids": func() -> Array:
			return _npc_quest_ids(),
		"say_line": func(speaker_id: String, line_id: String, target_id: String) -> Dictionary:
			return _npc_speech.say_line(speaker_id, line_id, target_id) \\
				if _npc_speech != null else {},
	}
	_sim.attach_ai(tunables, ports)
	_setup_npc_units()


''')

# ---- C) _setup_npc_units 整体换成视觉挂件版 ----
cut('''func _setup_npc_units() -> void:''',
    '''## NPC 黄色透视环：和玩家白环共用同一份轮廓补齐算法''',
'''## NPC token 装配（S5）：逻辑单位由 sim 建（含控制器/走格/AI 字段），视图只挂 token、
## 精灵、黄环与遮挡采样点，并把视觉字段写回同一份 unit 字典。
func _setup_npc_units() -> void:
	if _sim == null:
		return
	_sim.reset_npc_units()
	if _object_store == null or objects_layer == null:
		return
	_npc_units = _sim.npc_units()
	var npcs := Gen.load_npcs()
	for raw in _object_store.all():
		if not (raw is Dictionary):
			continue
		var obj: Dictionary = raw
		if str(obj.get("type", "")) != "npc":
			continue
		var row := Gen.npc_of(npcs, str(obj.get("variant", "")))
		if row.is_empty():
			continue
		var cell: Vector2i = _object_store.cell_of(obj)
		if cell.x < 0:
			continue
		var unit: Dictionary = _sim.add_npc_unit(obj, row)
		if unit.is_empty():
			continue
		var token := _build_npc_token(row)
		token.position = _hero_pos(cell)
		objects_layer.add_child(token)
		unit["token"] = token
		unit["sprite"] = token.get_meta("sprite", null)
		_build_npc_xray(unit)


''')

# ---- D) 遮挡转发 -> 改由视图真实现（逻辑搬回视图） ----
rep('''## 逻辑在 npc_brain.gd（拆件定案）：这里薄转发保住旧调用面（探针/黄环同步按名调）。
func _npc_occluded(unit: Dictionary) -> bool:
	return _npc_brain._npc_occluded(unit)''',
'''## 遮挡判定（S5 搬回视图）：只对 NPC 自己身上的采样点做判定；敌人 token 没有这层挂件。
func _npc_occluded(unit: Dictionary) -> bool:
	var token := unit.get("token") as Control
	var sprite := unit.get("sprite") as TextureRect
	if token == null or sprite == null or not is_instance_valid(token) or not is_instance_valid(sprite):
		return false
	var texture := sprite.texture
	var points: PackedVector2Array = unit.get("occ_points", PackedVector2Array())
	if texture == null or points.is_empty():
		return false
	var flip := sprite.flip_h
	var center_x := sprite.position.x + sprite.size.x * 0.5
	var min_x := INF
	var min_y := INF
	var max_x := -INF
	var max_y := -INF
	var local_points := PackedVector2Array()
	for point in points:
		var local := point
		if flip:
			local.x = 2.0 * center_x - local.x
		local_points.append(local)
		min_x = minf(min_x, local.x)
		min_y = minf(min_y, local.y)
		max_x = maxf(max_x, local.x)
		max_y = maxf(max_y, local.y)
	var npc_rect := Rect2(token.position + Vector2(min_x, min_y),
		Vector2(max_x - min_x, max_y - min_y))
	for child in _object_children_flat():
		if child == token or not (child is Control):
			continue
		var occ := child as Control
		if not occ.visible or not _draws_in_front(occ, token):
			continue
		if occ.has_meta("tornado") or not occ.has_meta("tex") or not occ.has_meta("drawn_rect"):
			continue
		var occ_tex: Texture2D = occ.get_meta("tex")
		if occ_tex == null:
			continue
		var drawn: Rect2 = occ.get_meta("drawn_rect")
		var occ_rect := Rect2(occ.position + drawn.position, drawn.size)
		if not occ_rect.intersects(npc_rect):
			continue
		var covered := 0
		for local in local_points:
			if _alpha_at(occ_tex, drawn, token.position + local - occ.position) > 0.35:
				covered += 1
				if covered >= 3:
					return true
	return false''')

io.open(p, 'w', encoding='utf-8').write(s)
print('OK')
