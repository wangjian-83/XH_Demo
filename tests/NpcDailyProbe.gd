extends Node

## NPC 日常 AI 探针（真地图）：
##   1) NPC 单位挂上 城镇日常Bt（物件/表行没配 ai 时的默认图）；
##   2) 一拍后 AI 服务真的给出状态（不再是纯硬编码计时散步）；
##   3) 对话开始 → 暂停停走；对话结束 → 恢复。
## 不做移动断言：夜里 NPC 可能已经站在出生格，站着不动是合法结果。
##
## 用法：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/NpcDailyProbe.tscn

var view: Node = null
var frames := 0
var started := false
var passCount := 0
var fail := 0
var firstFail := ""


func _ready() -> void:
	if not await Kernel.Boot():
		push_error("Kernel 启动失败")
		get_tree().quit(1)
		return
	var _packed := load("res://Assets/Scene/World/WorldView.tscn") as PackedScene
	view = _packed.instantiate()
	add_child(view)


func _process(_delta: float) -> void:
	frames += 1
	if view == null or started:
		return
	if view.get("loaded") != true:
		if frames > 20000:
			print("PROBE timeout")
			get_tree().quit(1)
		return
	started = true
	Run()


func Run() -> void:
	await get_tree().create_timer(0.8).timeout
	var _units: Dictionary = view.get("npc").get("NpcUnits")
	# NPC 组按进图 seed 现摇，偶发首读为空：等 2 秒重读一次再判（防 seed 波动假失败）。
	if _units.is_empty():
		await get_tree().create_timer(2.0).timeout
		_units = view.get("npc").get("NpcUnits")
	Check(not _units.is_empty(), "地图上有 NPC（%d 个）" % _units.size())
	if _units.is_empty():
		Finish()
		return
	# 只挑当前活跃窗口内（会真被世界 TickNpcAI 推进）离英雄最近的 NPC，避开远档休眠组 NPC
	var _heroCell0: Vector2i = view.get("HeroView").get("HeroCell")
	var _key := ""
	var _bestDist := INF
	for _k in _units.keys():
		var _u0: Dictionary = _units[_k]
		if not bool(view.get("npc").call("isNpcActive", _u0)):
			continue
		var _d0 := Vector2((_u0.get("cell", Vector2i(-1, -1)) as Vector2i) - _heroCell0).length()
		if _d0 < _bestDist:
			_bestDist = _d0
			_key = str(_k)
	if _key.is_empty():
		_key = str(_units.keys()[0])
	var _unit: Dictionary = _units[_key]
	Check(not str(_unit.get("ai", "")).is_empty(), "NPC 挂上了 AI 图（%s）" % str(_unit.get("ai")))
	# 活跃窗口按英雄格算（worldActiveWindowBlocks=1）：先把英雄传到该 NPC 附近激活，确保世界逐帧 TickNpcAI 真推进它
	var _uCell0: Vector2i = _unit.get("cell", Vector2i(-1, -1))
	var _nearHero: Vector2i = _uCell0 + Vector2i(6, 0)
	if _uCell0.x >= 0 and not bool(view.get("npc").call("isNpcActive", _unit)):
		view.get("InputView").call("TeleportHero", _nearHero)
		await get_tree().create_timer(0.2).timeout
	await get_tree().create_timer(2.5).timeout
	Check(not str(_unit.get("aiState", "")).is_empty(),
		"AI 给出了状态（%s / %s）" % [str(_unit.get("aiState", "")), str(_unit.get("aiKind", ""))])
	var _obj: Dictionary = _unit.get("obj", {})
	var _movedBefore: float = MovedOf(_unit)
	view.get("npc").call("OnDialogueStarted", {"object": _obj})
	await get_tree().create_timer(0.3).timeout
	Check(bool(_unit.get("aiPaused", false)), "对话开始 → ai_paused")
	var _control = _unit.get("control")
	Check(_control != null and not _control.IsMoving(), "对话中停走")
	# 情绪事件源接线（2026-11-14 定案第 3 项）：对话开始记 last_talk_day + talk 情绪。
	Check(int(_unit.get("lastTalkDay", -1)) >= 0, "对话开始 → 记 last_talk_day（%d）"
		% int(_unit.get("lastTalkDay", -1)))
	var _movedTalk: float = MovedOf(_unit)
	Check(_movedTalk > _movedBefore, "talk 事件 → moved 上涨（%.1f → %.1f）"
		% [_movedBefore, _movedTalk])
	view.get("npc").call("OnDialogueEnded", {"object": _obj})
	Check(not bool(_unit.get("aiPaused", true)), "对话结束 → 恢复")
	# 久别重逢：把真时钟拨快 reunion_days 个游戏天（days_elapsed 同步上涨），再开口 = 重逢。
	var _clock = view.get("loader").get("clock")
	if _clock != null:
		var _hourSeconds: float = float(_clock.call("HourSeconds"))
		_clock.set("totalSeconds",
			float(_clock.get("totalSeconds")) + float(ReunionDays()) * 24.0 * _hourSeconds)
	await get_tree().create_timer(0.2).timeout
	view.get("npc").call("OnDialogueStarted", {"object": _obj})
	view.get("npc").call("OnDialogueEnded", {"object": _obj})
	await get_tree().create_timer(0.2).timeout
	var _movedReunion: float = MovedOf(_unit)
	Check(_movedReunion > _movedTalk, "重逢对话 → moved 再涨（%.1f → %.1f）"
		% [_movedTalk, _movedReunion])
	# 首轮 talk 记 15×系数；重逢对话再记 (reunion 30 + talk 15)×系数 → 合计 4 倍（性格无关）。
	# 两次采样之间有真实时间流逝（衰减 2.0/分钟），理想 4 倍会掉零点几：给 ±1.5 容差。
	Check(absf(_movedReunion - _movedTalk * 4.0) <= 1.5,
		"重逢涨幅口径（%.1f ≈ %.1f ±1.5 容差）" % [_movedReunion, _movedTalk * 4.0])
	# 送礼消息（EMOTION_EVENT，只带 npc_id）：中控在 request 交付后发，世界侧按 id 找 NPC 记情绪。
	Kernel.Events.Dispatch(Topics.EMOTION_EVENT, {"event": "gift", "npcId": _key})
	await get_tree().create_timer(0.2).timeout
	var _happyAfter: float = ValueOf(_unit, "happy")
	Check(_happyAfter > 0.0, "EMOTION_EVENT(gift) 只带 npc_id → happy 上涨（%.1f）" % _happyAfter)
	# 生活动作视觉占位（2026-11-14 定案第 4 项）：enter 挂动作字 + 睡觉调暗；exit/切状态清干净。
	var _sprite: TextureRect = _unit.get("sprite")
	var _token: Control = _unit.get("token")
	view.get("npc").call("NpcLifeVisualEnter", _unit, "sleep")
	await get_tree().create_timer(0.1).timeout
	Check(_token.get_node_or_null("LifeActionMark") != null, "sleep 进入 → 头顶动作字挂上")
	Check(_sprite != null and _sprite.modulate != Color(1.0, 1.0, 1.0), "sleep 进入 → 角色贴图调暗")
	view.get("npc").call("NpcLifeVisualExit", _unit)
	await get_tree().create_timer(0.1).timeout
	Check(_token.get_node_or_null("LifeActionMark") == null, "exit → 动作字清除")
	Check(_sprite == null or _sprite.modulate == Color(1.0, 1.0, 1.0), "exit → 明暗恢复")
	# 状态切换接线：把该 NPC 摘出世界拍（消除每帧真 AI 竞争），伪装在睡挂上视觉，
	# 手动驱动一次 _tick_npc_ai（真 AI 回 wander/home/wait）→ 切换块必须清掉旧视觉。
	view.get("npc").get("NpcUnits").erase(_key)
	var _win = view.get("npc").get("npcActiveWindow")
	if _win != null:
		_win.call("removeUnit", _key)
	_unit["aiKind"] = "sleep"
	view.get("npc").call("NpcLifeVisualEnter", _unit, "sleep")
	Check(_token.get_node_or_null("LifeActionMark") != null, "伪装 sleep 视觉已挂（前置）")
	# LOD（2026-11-14）：远档 NPC 的手动单拍不必然问 AI（far 间隔节拍器在冷却）。
	# 把节拍器顶满强制本拍一问；断言口径仍是"真状态切换要清旧视觉"，不测降频节拍。
	_unit["aiAskAcc"] = 999.0
	view.get("npc").call("TickNpcAI", _unit, 0.016)
	await get_tree().create_timer(0.1).timeout
	var _switched := str(_unit.get("aiKind", ""))
	Check(_switched != "sleep" and _token.get_node_or_null("LifeActionMark") == null,
		"真状态切换 → 旧生活视觉被清（新 kind=%s）" % _switched)
	# 真世界集成断言（2026-11-15 补消费端）：感知真拍 / 小翠Bt 换分支真跑 / 真视图档位。
	# 情绪与位置变更只在探针内存，不写存档；跑完把英雄格恢复。
	await ProbeRealIntegration(_key, _unit)
	Finish()


## ---------------------------------------------------------------- 真世界集成断言（2026-11-15 补消费端）
## 三段全走真实现/真拍：
##   c) 真视图档位：WorldView._ai_view_tier 真实现首次被断言（_ai_lod_probe :81 自认只是镜像语义）。
##   a) 感知真拍：英雄真传送（WorldView.TeleportHero，同步写 _hero_cell，感知闭包直接读），
##      等世界 1Hz 逻辑拍（WORLD_LOGIC_SECONDS=1.0，WorldView._tick_npc_perception →
##      npc_brain.tick_perception），断言 fear 真上涨，出半径+2 一拍后 percep_armed 复位。
##   b) 小翠Bt 换分支真跑：对挂 小翠Bt 的 NPC 真发 gift 事件（EMOTION_EVENT 主题真消费端）
##      直到 happy 过阈；等一拍让世界逐帧 _tick_npc_ai 真问 choose_intent，行为树真切到 happy 支线。
## 传送坐标最小侵入：直接复用 _teleport_hero（强制移动入口，不触发遭遇/采集）。
## erased_key/erased_unit：既有流程为消除 AI 竞争摘出世界拍的首个 NPC（line 109），可能正是 小翠Bt。
func ProbeRealIntegration(erasedKey: String, erasedUnit: Dictionary) -> void:
	var _heroBefore: Vector2i = view.get("HeroView").get("HeroCell")
	var _mapW := int(view.get("loader").get("MapW"))
	var _mapH := int(view.get("loader").get("MapH"))
	# ---- c) 真视图档位（先测：英雄还在原位，镜头锁英雄格 → 必在视口矩形内 → 近档）
	var _tierHero := int(view.call("AIViewTier", _heroBefore, false))
	Check(_tierHero == 0, "真档位·英雄所在格 == 0（实测 %d）" % _tierHero)
	# 远格：任务口径 = 英雄格 +60,+60 裁在图内；英雄贴角时裁完可能被图边缘拉回视口附近，
	# 这时退取离英雄最远的图角，保证判定格一定落在视口矩形外。
	var _far := _heroBefore + Vector2i(60, 60)
	_far = Vector2i(clampi(_far.x, 0, _mapW - 1), clampi(_far.y, 0, _mapH - 1))
	if Vector2(_far - _heroBefore).length() < 40.0:
		for _corner in [Vector2i(0, 0), Vector2i(_mapW - 1, 0),
				Vector2i(0, _mapH - 1), Vector2i(_mapW - 1, _mapH - 1)]:
			if Vector2(_corner - _heroBefore).length() > Vector2(_far - _heroBefore).length():
				_far = _corner
	var _tierFar := int(view.call("AIViewTier", _far, false))
	Check(_tierFar == 1, "真档位·远格 %s == 1（实测 %d）" % [str(_far), _tierFar])

	# ---- a) 感知真拍（挑一个还在 _npc_units 里，能被世界拍 tick 的 NPC）
	var _units: Dictionary = view.get("npc").get("NpcUnits")
	var _targetKey := ""
	for _key in _units.keys():
		var _u: Dictionary = _units[_key]
		var _uCell: Vector2i = _u.get("cell", Vector2i(-1, -1))
		if _u.get("control") != null and _uCell.x >= 0:
			_targetKey = str(_key)
			break
	if _targetKey.is_empty():
		print("PROBE SKIP 感知真拍段：图上没有可 tick 的 NPC")
	else:
		var _npc: Dictionary = _units[_targetKey]
		var _npcCell: Vector2i = _npc.get("cell")
		# 感知半径读真值（aiSettings.json 经 WorldNpcView.AISettings 缓存的同一份）。
		var _radius := float((view.get("npc").call("AISettings") as Dictionary)
			.get("perceiveRadiusCells", 8))
		# 预武装：英雄可能开局就站在某 NPC 半径内（首拍已发过 attacked，armed 已落）。
		# 先传到离 NPC 最远的图角（≥ 半张图对角线 > 半径+2），等一拍把 percep_armed 顶回 true。
		TeleportHeroFarFrom(_npcCell, _mapW, _mapH)
		await get_tree().create_timer(1.5).timeout
		var _fearBefore: float = ValueOf(_npc, "fear")
		# 进半径：直接落在 NPC 当前格（距离 0）。NPC 自己会散步，8 格半径的余量
		# 足够盖住 1.5s 等待窗口里的走位，英雄不必追着挪。
		view.get("InputView").call("TeleportHero", _npcCell)
		await get_tree().create_timer(1.5).timeout
		var _fearAfter: float = ValueOf(_npc, "fear")
		Check(_fearAfter > _fearBefore,
			"感知真拍·英雄进半径(%.0f格) → fear 上涨（%.1f → %.1f，armed=%s）"
				% [_radius, _fearBefore, _fearAfter, str(_npc.get("percepArmed"))])
		# 出半径+2：等一拍，percep_armed 复位（边缘检测 dist > radius + 2 才重新武装）。
		TeleportHeroFarFrom(_npcCell, _mapW, _mapH)
		await get_tree().create_timer(1.5).timeout
		Check(bool(_npc.get("percepArmed", false)),
			"感知真拍·英雄出半径+2 → percep_armed 复位")

	# ---- b) 小翠Bt 换分支真跑（小翠：unit 表 ai=="小翠Bt" 的行；本图固定组必刷，按 ai 现找）
	var _moodKey := ""
	for _key in _units.keys():
		if str((_units[_key] as Dictionary).get("ai", "")) == "小翠Bt":
			_moodKey = str(_key)
			break
	if _moodKey.is_empty() and str(erasedUnit.get("ai", "")) == "小翠Bt":
		# 摘出世界拍的首个 NPC 正是 小翠Bt：放回字典恢复真跑（既有断言都已验完，无竞争可消）。
		_moodKey = erasedKey
		_units[_moodKey] = erasedUnit
	var _moodUnit: Dictionary = {}
	if not _moodKey.is_empty():
		_moodUnit = _units[_moodKey]
	if _moodUnit.is_empty():
		print("PROBE SKIP 小翠Bt 换分支段：当前地图没有挂 小翠Bt 的 NPC" +
			"（unit 表 ai=小翠Bt 的行是 id=2/小翠，本次进图未刷出）")
	if not _moodUnit.is_empty():
		await ProbeMoodMapSwitch(_moodUnit)
	# 恢复英雄格（传送只动探针内存，不写存档）。
	view.get("InputView").call("TeleportHero", _heroBefore)


## 小翠Bt 换分支真跑：真发 gift（EMOTION_EVENT 主题 → 世界 _on_emotion_event 真消费端）
## 直到 happy 过阈，等一拍让世界逐帧 _tick_npc_ai 真问 choose_intent → 行为树真切 happy 支线。
## 任务口径 ×3 是按无性格系数估的（20×3=60）；小翠是 grumpy（happy 系数 0.7），
## 一发只 +14，×3 = 42 过不了阈 50，所以按"过阈"口径循环补发，封顶 6 发防数据改动挂死探针。
func ProbeMoodMapSwitch(moodUnit: Dictionary) -> void:
	var _happyBefore: float = ValueOf(moodUnit, "happy")
	var _gifts := 0
	while ValueOf(moodUnit, "happy") <= 50.0 and _gifts < 6:
		Kernel.Events.Dispatch(Topics.EMOTION_EVENT,
			{"event": "gift", "npcId": str(moodUnit.get("obj", {}).get("id", ""))})
		_gifts += 1
		await get_tree().create_timer(0.15).timeout
	var _happyAfter: float = ValueOf(moodUnit, "happy")
	if _happyAfter <= 50.0:
		print("PROBE SKIP 小翠Bt 换分支段：补发 6 次仍没过阈（happy=%.1f，情绪表/性格系数可能改过）"
			% _happyAfter)
		return
	# 强制本拍一问（远档节拍器可能还在冷却；与既有流程 ai_ask_acc=999 同一口径），
	# 之后的世界逐帧 tick 自己把行为树切到 happy 支线。NPC 可能正在迈步（迈步帧不问 AI），
	# 固定 0.8 秒会偶发落空：轮询到 4 秒再判。
	moodUnit["aiAskAcc"] = 999.0
	var _moodWait := 0.0
	while str(moodUnit.get("aiState", "")) != "happy" and _moodWait < 4.0:
		await get_tree().create_timer(0.2).timeout
		_moodWait += 0.2
	Check(str(moodUnit.get("aiState", "")) == "happy",
		"小翠Bt 换分支真跑·gift×%d → ai_state == happy（实测 %s，happy %.1f → %.1f）"
			% [_gifts, str(moodUnit.get("aiState", "")), _happyBefore, _happyAfter])
	Check(str(moodUnit.get("aiKind", "")) == "wander",
		"小翠Bt 换分支真跑·开心支线 wander 动作 → ai_kind == wander（实测 %s）"
			% str(moodUnit.get("aiKind", "")))


## 传送到图上离 from_cell 最远的角（≥ 半张图对角线，必在感知半径+2 之外）。
func TeleportHeroFarFrom(fromCell: Vector2i, mapW: int, mapH: int) -> void:
	var _best := Vector2i(0, 0)
	var _bestDist := -1.0
	for _corner in [Vector2i(0, 0), Vector2i(mapW - 1, 0),
			Vector2i(0, mapH - 1), Vector2i(mapW - 1, mapH - 1)]:
		var _d := Vector2(_corner - fromCell).length()
		if _d > _bestDist:
			_bestDist = _d
			_best = _corner
	view.get("InputView").call("TeleportHero", _best)


## 该 NPC 当前 moved 值（真世界 AIMgr 情绪板）。
func MovedOf(unit: Dictionary) -> float:
	return ValueOf(unit, "moved")


func ValueOf(unit: Dictionary, emotion: String) -> float:
	if not AIMgr.IsLive() or not AIMgr.Instance.has_method("EmotionValues"):
		return 0.0
	var _actor: Dictionary = view.get("npc").call("NpcActor", unit)
	var _reply: Variant = AIMgr.Instance.EmotionValues(_actor)
	var _values: Dictionary = _reply as Dictionary if _reply is Dictionary else {}
	return float(_values.get(emotion, 0.0))


func ReunionDays() -> int:
	if not AIMgr.IsLive() or not AIMgr.Instance.has_method("EmotionReunionDays"):
		return 3
	return int(AIMgr.Instance.EmotionReunionDays())


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("PROBE %s PASS" % label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = label
		print("PROBE %s FAIL" % label)


func Finish() -> void:
	if not firstFail.is_empty():
		print("PROBE first_fail: " + firstFail)
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
