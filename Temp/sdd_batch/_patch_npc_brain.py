import io

p = 'Assets/Scripts/Adventure/npc_brain.gd'
s = io.open(p, encoding='utf-8').read()

def rep(old, new, count=1):
    global s
    if old not in s:
        raise SystemExit('MISSING: ' + old[:80])
    s = s.replace(old, new, count)

rep('''## 世界能力全部走 npc_world.gd 门面的 Callable（视图在 _setup_npc_brain 里灌），
## 执行器不认 world_view / 节点 / 地图；全体 NPC 共用一个实例，函数都带 unit 参数。
## world_view.gd 保留同名薄转发，旧调用方与探针零改动。''',
'''## 世界能力全部走 npc_world.gd 门面的 Callable（WorldSim 在 _setup_npc_brain 里灌），
## 执行器不认 world_view / 节点 / 地图；全体 NPC 共用一个实例，函数都带 unit 参数。
## 头顶动作字/睡觉暗化/黄环/遮挡判定/贴图翻面都是视图按 unit 字段画的（S5 拆出）。
## world_view.gd 保留同名薄转发，旧调用方与探针零改动。''')

rep('''	var reply: Dictionary = {}
	if asked and AIMgr.is_live():
		var service = AIMgr.Instance
		if service != null and service.has_method("choose_intent"):
			var got = service.choose_intent(_npc_actor(unit), _npc_ctx(unit))
			if got is Dictionary:
				reply = got''',
'''	var reply: Dictionary = {}
	if asked:
		var service = _ai_service()
		if service != null and service.has_method("choose_intent"):
			var got = service.choose_intent(_npc_actor(unit), _npc_ctx(unit))
			if got is Dictionary:
				reply = got''')

rep('''		if state.is_empty() or next_kind.is_empty():
			# AI 没给出状态（回落随机散步）：生活动作视觉一并撤掉，NPC 恢复普通样子。
			_npc_life_visual_exit(unit)
			_npc_ai_fallback(unit, delta)
			return''',
'''		if state.is_empty() or next_kind.is_empty():
			# AI 没给出状态（回落随机散步）：ai_kind 保持上一拍，视图按它画视觉。
			_npc_ai_fallback(unit, delta)
			return''')

rep('''			unit["ai_roll"] = _world.rng.randf()
			# 生活动作视觉占位：换状态先撤旧标记/暗化，新状态是生活动作再挂新的。
			_npc_life_visual_exit(unit)
			if LIFE_ACTION_MARKS.has(next_kind):
				_npc_life_visual_enter(unit, next_kind)
			match next_kind:''',
'''			unit["ai_roll"] = _world.rng.randf()
			match next_kind:''')

rep('''## 情绪值归一（0–100 → 0–1）：AIMgr 没装/无情绪层/没这个情绪返回 0（乘数恒 1，行为不变）。
func _emotion_norm(actor: Dictionary, name: String) -> float:
	if not AIMgr.is_live():
		return 0.0
	var values: Dictionary = AIMgr.Instance.emotion_values(actor)
	return clampf(float(values.get(name, 0.0)) / 100.0, 0.0, 1.0)''',
'''## 情绪值归一（0–100 → 0–1）：情绪端口没接/无情绪层/没这个情绪返回 0（乘数恒 1，行为不变）。
func _emotion_norm(actor: Dictionary, name: String) -> float:
	if not _emotion_ready():
		return 0.0
	var values: Dictionary = _emotion_values(actor)
	return clampf(float(values.get(name, 0.0)) / 100.0, 0.0, 1.0)''')

rep('''# （world_view._on_battle_started 排班）。AIMgr 没装时空转，无事发生。

## 世界 1Hz 拍调用（world_view._tick_npc_perception 排班）：英雄接近的边缘检测。
func tick_perception(unit: Dictionary) -> void:
	if not AIMgr.is_live():
		return''',
'''# （WorldSim.npc_witness_battle 排班）。情绪端口没接时空转，无事发生。

## 世界 1Hz 拍调用（WorldSim.tick_npc_perception 排班）：英雄接近的边缘检测。
func tick_perception(unit: Dictionary) -> void:
	if not _emotion_ready():
		return''')

rep('''		unit["percep_armed"] = false
		AIMgr.Instance.apply_emotion_event(_npc_actor(unit), "attacked")
		return''',
'''		unit["percep_armed"] = false
		_emotion_apply(_npc_actor(unit), "attacked")
		return''')

rep('''func perceive_battle(unit: Dictionary, at_cell: Vector2i) -> void:
	if not AIMgr.is_live():
		return''',
'''func perceive_battle(unit: Dictionary, at_cell: Vector2i) -> void:
	if not _emotion_ready():
		return''')

rep('''	AIMgr.Instance.apply_emotion_event(_npc_actor(unit), "attacked")


## 没有 AI 结果时的旧行为''',
'''	_emotion_apply(_npc_actor(unit), "attacked")


## 没有 AI 结果时的旧行为''')

rep('''	var control = unit["control"]
	var token := unit["token"] as Control
	if control == null or token == null or control.is_moving():
		return false
	if _world == null or not _world.path.is_valid() or not _world.occupied.is_valid():
		return false
	var path: Array = _world.path.call(unit["cell"], target)
	if path.size() < 2:
		return false
	for raw_cell in path:
		var step: Vector2i = raw_cell
		if step != unit["cell"] and _occupied_at(step):
			return false
	control.request_move(path, token.position)
	unit["timer"] = 0.0
	return true''',
'''	if _world == null or not _world.walk_busy.is_valid() or not _world.walk_start.is_valid():
		return false
	if bool(_world.walk_busy.call(unit)):
		return false
	if not _world.path.is_valid() or not _world.occupied.is_valid():
		return false
	var path: Array = _world.path.call(unit["cell"], target)
	if path.size() < 2:
		return false
	for raw_cell in path:
		var step: Vector2i = raw_cell
		if step != unit["cell"] and _occupied_at(step):
			return false
	if not bool(_world.walk_start.call(unit, path)):
		return false
	unit["timer"] = 0.0
	return true''')

rep('''	var control = unit.get("control")
	if control == null or control.is_moving():
		return
	if float(unit.get("ai_repath", 0.0)) > 0.0:
		return
	_npc_approach(unit, hero, maxf(stop, 0.5), 3)
	if not control.is_moving():
		unit["ai_repath"] = maxf(_npc_num(action.get("repath"), 0.5), 0.05)''',
'''	if _walk_busy(unit):
		return
	if float(unit.get("ai_repath", 0.0)) > 0.0:
		return
	_npc_approach(unit, hero, maxf(stop, 0.5), 3)
	if not _walk_busy(unit):
		unit["ai_repath"] = maxf(_npc_num(action.get("repath"), 0.5), 0.05)''')

rep('''	var control = unit.get("control")
	if control == null or control.is_moving():
		return false
	var size := _map_size()''',
'''	if _walk_busy(unit):
		return false
	var size := _map_size()''')

start = s.find('# ------------------------------------------------------------------ 生活动作视觉占位')
end = s.find('## 交谈：主角在 dist 内发一次 NPC_TALK_REQUESTED')
if start < 0 or end < 0 or end <= start:
    raise SystemExit('life visual block missing')
s = s[:start] + '''# ------------------------------------------------------------------ 生活动作视觉（视图负责）
# 2026-11-14 定案第 4 项的动作字/睡觉暗化，与 11-15 的躲藏显隐一起在 S5 搬回视图：
# 执行器只写 ai_kind / hidden 两个逻辑字段，视图每帧按这两个字段画标记与显隐。
# LIFE_ACTION_MARKS / LIFE_SLEEP_DIM 仍留在这里当唯一数据源（视图与探针按名引用）。


''' + s[end:]

rep('''	if target_id.is_empty() and AIMgr.is_live() and AIMgr.Instance.has_method("pending_event_source"):
		# 回应：目标 = 当前待处理事件的来源（uid → NPC id）；没有来源就是独白。
		var source_uid := str(AIMgr.Instance.pending_event_source(_npc_actor(unit))).strip_edges()''',
'''	if target_id.is_empty() and _world != null and _world.pending_source.is_valid():
		# 回应：目标 = 当前待处理事件的来源（uid → NPC id）；没有来源就是独白。
		var source_uid := str(_world.pending_source.call(_npc_actor(unit))).strip_edges()''')

rep('''	# 说出话即消费掉自己那件待处理事件（回应完成后不再重复触发）。
	if AIMgr.is_live() and AIMgr.Instance.has_method("consume_event"):
		AIMgr.Instance.consume_event(_npc_actor(unit))''',
'''	# 说出话即消费掉自己那件待处理事件（回应完成后不再重复触发）。
	if _world != null and _world.consume_event.is_valid():
		_world.consume_event.call(_npc_actor(unit))''')

rep('''func _npc_hidden_enter(unit: Dictionary) -> void:
	if bool(unit.get("hidden", false)):
		return
	unit["hidden"] = true
	var token := unit.get("token") as Control
	if token != null:
		token.visible = false
	var layer := unit.get("xray_layer") as Control
	if layer != null and is_instance_valid(layer):
		layer.visible = false


func _npc_hidden_exit(unit: Dictionary) -> void:
	if not bool(unit.get("hidden", false)):
		return
	unit.erase("hidden")
	var token := unit.get("token") as Control
	if token != null and is_instance_valid(token):
		token.visible = true
	var layer := unit.get("xray_layer") as Control
	if layer != null and is_instance_valid(layer):
		layer.visible = true''',
'''## 躲藏只置逻辑标记；贴图与黄环的显隐由视图每帧按 hidden 字段同步。
func _npc_hidden_enter(unit: Dictionary) -> void:
	if bool(unit.get("hidden", false)):
		return
	unit["hidden"] = true''')

start = s.find('## 只对 NPC 自己身上的采样点做遮挡判定；敌人 token 没有这层挂件，不会跟着亮。')
end = s.find('# ------------------------------------------------------------------ 世界门面取数（缺一个按"拿不到"处理）')
if start < 0 or end < 0 or end <= start:
    raise SystemExit('occlusion block missing')
s = s[:start] + s[end:]

rep('''## 英雄当前格；门面没接给 (-1,-1)（与怪执行器同口径）。''',
'''## 这只 NPC 的控制器是不是正在走；门面没接按"没在走"处理。
func _walk_busy(unit: Dictionary) -> bool:
	if _world == null or not _world.walk_busy.is_valid():
		return false
	return bool(_world.walk_busy.call(unit))


## AI 服务：门面 ai_service 端口（视图灌 AIMgr.Instance）；没接返回 null。
func _ai_service():
	if _world == null or not _world.ai_service.is_valid():
		return null
	return _world.ai_service.call()


## 情绪层是否可用；端口没接按不可用（所有情绪行为自然落空）。
func _emotion_ready() -> bool:
	if _world == null or not _world.emotion_ready.is_valid():
		return false
	return bool(_world.emotion_ready.call())


## 给某 actor 记一条情绪事件；端口没接静默丢弃。
func _emotion_apply(actor: Dictionary, event_id: String) -> void:
	if _world != null and _world.emotion_apply.is_valid():
		_world.emotion_apply.call(actor, event_id)


## 某 actor 的情绪值（0–100）；端口没接给空表。
func _emotion_values(actor: Dictionary) -> Dictionary:
	if _world == null or not _world.emotion_values.is_valid():
		return {}
	var raw: Variant = _world.emotion_values.call(actor)
	return raw if raw is Dictionary else {}


## 英雄当前格；门面没接给 (-1,-1)（与怪执行器同口径）。''')

io.open(p, 'w', encoding='utf-8').write(s)
print('OK')
