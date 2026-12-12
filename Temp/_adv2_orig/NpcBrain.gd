extends RefCounted

## NPC 日常执行器（2026-11-14 拆件定案）：从 world_view.gd 整体搬出，行为零变化。
## 决策（什么时候闲逛/巡逻/回家/交谈）全在 Assets/Config/ai/*.json 的行为树里，
## 这里只负责"怎么执行"：挑格、寻路、计时、转向、生活动作视觉占位与对话请求。
## 世界能力全部走 npc_world.gd 门面的 Callable（视图在 _setup_npc_brain 里灌），
## 执行器不认 world_view / 节点 / 地图；全体 NPC 共用一个实例，函数都带 unit 参数。
## world_view.gd 保留同名薄转发，旧调用方与探针零改动。

@warning_ignore("shadowed_global_identifier")
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")

## NPC 默认日常图：物件/行没配 ai 时用这张（BT：对话中站着、夜里回家、白天闲逛）。
const NPC_AI_DEFAULT := "城镇日常_bt"

## 生活动作缺省时长：单源取 AIModelDefine.LIFE_DURATIONS，这里只起别名，数值不许重复写。
const SIT_DURATION := AIModelDefine.LIFE_DURATIONS["sit"]
const SLEEP_DURATION := AIModelDefine.LIFE_DURATIONS["sleep"]
const WORK_DURATION := AIModelDefine.LIFE_DURATIONS["work"]
const EAT_DURATION := AIModelDefine.LIFE_DURATIONS["eat"]
const OBJECT_DURATION := AIModelDefine.LIFE_DURATIONS["useObject"]

## 生活动作 → 头顶动作字（没有动作的字面缩写用词名首位）。
const LIFE_ACTION_MARKS := {
	"sit": "坐", "sleep": "Zzz", "work": "工", "eat": "食", "useObject": "用",
	# 社交动作的状态反馈（2026-11-15）：挑逗/安抚/破坏/躲藏，真结果走情绪事件。
	"provoke": "挑", "soothe": "劝", "vandalize": "砸", "hide": "躲",
}
## 社交近邻扫描半径（格）：npc_near / npc_angry_near / prop_near 的 ctx 快照都按这个上限扫。
## 条件再按各自 value 过滤；超过这个半径的图条件会落空（图里别写更大的半径）。
const SOCIAL_SCAN_RADIUS := 12.0
## 社交动作到位半径（格）：approach 到这里就发事件、双方站住面对面。
## 3.5 格是“隔着两三步说话”的极限；再远会像各说各话，必须继续走近。
const SOCIAL_REACH := 3.5
## 社交对话停顿缺省（秒）：动作没写 focus 时，说/听完一句后双方站住面对彼此。
const SOCIAL_FOCUS_DEFAULT := 4.5
## 破坏动作的目击半径（格）：范围内 NPC 收 attacked（目睹威胁）事件。
const VANDALIZE_WITNESS_RADIUS := 6.0
## 睡觉时角色贴图的暗色（只调 sprite，不碰影子/黄环/头顶挂件）。
const LIFE_SLEEP_DIM := Color(0.55, 0.55, 0.62)

## 预载共用走格纯计算件（挑格/歇息时长/重试间隔）：不依赖编辑器的 global class 缓存。
const WALK_LOGIC := preload("res://Assets/Scripts/Adventure/WalkLogic.gd")

## AI LOD 缺省（aiSettings.json 缺文件/缺字段时的同值代码默认；2026-11-14 分级定案）。
const LOD_ENABLED_DEFAULT := true
const LOD_NEAR_INTERVAL_DEFAULT := 0.0
const LOD_FAR_INTERVAL_DEFAULT := 1.0
## 感知半径缺省（perceive_radius_cells）：英雄格走进这个半径（格，欧氏）算"目睹威胁"。
const PERCEIVE_RADIUS_DEFAULT := 8
## 感知复位外扩格数：离开感知半径这么多格才重新武装（防边缘反复进出连环发）。
const PERCEIVE_EDGE_CELLS := 2
## 情绪调制缺省（aiSettings.json modulation 段同值默认；情绪值 0–100 归一到 0–1 再乘）。
const MOD_ANGER_SPEED_DEFAULT := 0.5
const MOD_FEAR_SPEED_DEFAULT := -0.2
const MOD_ANGER_RADIUS_DEFAULT := 1.0
## 调制后走速乘数下限：惧怕减成叠满也不许倒着走/卡死。
const EMOTION_SPEED_FLOOR := 0.3

## 世界门面（npc_world.gd）。
var world = null

## LOD/情绪调制/感知参数（aiSettings.json）：世界侧加载后经 ApplySettings 灌入；
## 没灌（单元探针直接 new）用同值代码默认——近档每拍、远档 1 秒、感知 8 格、调制加成同表。
var lod: Dictionary = {
	"enabled": LOD_ENABLED_DEFAULT,
	"nearDecisionInterval": LOD_NEAR_INTERVAL_DEFAULT,
	"farDecisionInterval": LOD_FAR_INTERVAL_DEFAULT,
	"perceiveRadiusCells": PERCEIVE_RADIUS_DEFAULT,
	"npcSocialScanRadius": SOCIAL_SCAN_RADIUS,
	"npcDefaultAi": NPC_AI_DEFAULT,
	"modulation": {
		"angerSpeedBonus": MOD_ANGER_SPEED_DEFAULT,
		"fearSpeedBonus": MOD_FEAR_SPEED_DEFAULT,
		"angerWanderRadiusBonus": MOD_ANGER_RADIUS_DEFAULT,
	},
}


## world = npc_world.gd 门面；全体 NPC 共用一个执行器，函数都带 unit 参数。
func Setup(world) -> void:
	world = world


## 灌 LOD/情绪调制/感知参数（世界侧唯一加载点在 world_view.AiSettings）。
## 只收白名单键；类型不对/缺失的字段保持代码默认（缺文件/缺字段同值默认）。
func ApplySettings(settings: Dictionary) -> void:
	if settings.has("enabled") and (settings["enabled"] is bool):
		lod["enabled"] = settings["enabled"]
	for _key in ["nearDecisionInterval", "farDecisionInterval", "perceiveRadiusCells",
			"npcSocialScanRadius"]:
		if settings.has(_key) and (settings[_key] is int or settings[_key] is float):
			lod[_key] = float(settings[_key])
	if settings.has("npcDefaultAi"):
		var _defaultAi := str(settings["npcDefaultAi"]).strip_edges()
		if not _defaultAi.is_empty():
			lod["npcDefaultAi"] = _defaultAi
	var _mod: Variant = settings.get("modulation", null)
	if _mod is Dictionary:
		var _target: Dictionary = lod["modulation"]
		for _key in ["angerSpeedBonus", "fearSpeedBonus", "angerWanderRadiusBonus"]:
			if (_mod as Dictionary).has(_key) \
					and ((_mod as Dictionary)[_key] is int or (_mod as Dictionary)[_key] is float):
				_target[_key] = float((_mod as Dictionary)[_key])


## NPC 的 AI 图 id：物件 ai > NPC 表行 ai > 默认日常图。
func NpcAiIdOf(obj: Dictionary, row: Dictionary) -> String:
	var _aiId := str(obj.get("ai", "")).strip_edges()
	if _aiId.is_empty():
		_aiId = str(row.get("ai", "")).strip_edges()
	if _aiId.is_empty():
		_aiId = str(lod.get("npcDefaultAi", NPC_AI_DEFAULT)).strip_edges()
	if _aiId.is_empty():
		_aiId = NPC_AI_DEFAULT
	return _aiId


## 每拍向 AI 服务要一次意图，把动作翻成“挑目标格 -> 现有 ClickControl 寻路”。
## 没有 AI 结果时回退旧的随机散步，保证 NPC 不会站死。
## LOD（2026-11-14 定案）：choose_intent 按档位间隔调用（视野内 near 间隔=0 每拍、
## 视野外 far 间隔）；移动插值/走格/计时照每帧跑（平滑不能降频）——远档未问的帧
## 按上一拍状态推进当前动作，不走回落散步。
func TickNpcAi(unit: Dictionary, delta: float) -> void:
	unit["aiIdle"] = maxf(float(unit.get("aiIdle", 0.0)) - delta, 0.0)
	unit["aiRepath"] = maxf(float(unit.get("aiRepath", 0.0)) - delta, 0.0)
	unit["aiActLeft"] = maxf(float(unit.get("aiActLeft", 0.0)) - delta, 0.0)
	# 情绪调制走速（连续量）：每拍把 walk.speed 校正成 基准×乘数；无情绪层乘数恒 1（写回原值）。
	NpcApplyEmotionModulation(unit)
	# 社交对话停顿：被搭话/安抚的一方站住、面向对方；双方都停了才像在交流。
	if NpcSocialFocusTick(unit, delta):
		return
	# 动作最小持续时间：图里写了 hold 就至少占这么久，期间不换状态（避免动作一闪而过）。
	unit["aiHold"] = maxf(float(unit.get("aiHold", 0.0)) - delta, 0.0)
	unit["actRepeatLeft"] = maxf(float(unit.get("actRepeatLeft", 0.0)) - delta, 0.0)
	var _holdLeft := float(unit.get("aiHold", 0.0))
	var _ask := NpcShouldAsk(unit, delta)
	var _asked := _ask and _holdLeft <= 0.0
	var _reply: Dictionary = {}
	if _asked and AIMgr.IsLive():
		var _service = AIMgr.Instance
		if _service != null and _service.has_method("ChooseIntent"):
			var _got = _service.ChooseIntent(NpcActor(unit), NpcCtx(unit))
			if _got is Dictionary:
				_reply = _got
	if _asked:
		var _state := str(_reply.get("state", "")).strip_edges()
		var _action: Dictionary = {}
		if _reply.get("action") is Dictionary:
			_action = _reply.get("action")
		var _nextKind := str(_action.get("action", "")).to_lower().strip_edges()
		if _state.is_empty() or _nextKind.is_empty():
			# AI 没给出状态（回落随机散步）：生活动作视觉一并撤掉，NPC 恢复普通样子。
			NpcLifeVisualExit(unit)
			NpcAiFallback(unit, delta)
			return
		if _state != str(unit.get("aiState", "")) or _nextKind != str(unit.get("aiKind", "")):
			unit["aiState"] = _state
			unit["aiKind"] = _nextKind
			unit["aiStateTime"] = 0.0
			unit["aiIdle"] = 0.0
			unit["aiRepath"] = 0.0
			unit["aiAction"] = _action.duplicate(true)
			unit["gotoTarget"] = NpcActionPoint(_action) if _nextKind == "goto" else Vector2i(-1, -1)
			unit["aiPoints"] = NpcPoints(_action)
			unit["aiPatrolI"] = 0
			unit["aiPoint"] = NpcPoint(_action)
			unit["aiActLeft"] = 0.0
			unit["talkFired"] = false
			# say 同状态只说一次；换状态时复位，由图的过渡控制节奏。
			unit["sayFired"] = false
			# 社交动作同状态只触发一次（挑衅/安抚/破坏）；换状态时复位，由图的过渡控制节奏。
			unit["actFired"] = false
			unit["actRepeatLeft"] = 0.0
			# 动作最短持续时间（秒）：0/缺省 = 不额外锁定，交给图的过渡。
			unit["aiHold"] = maxf(NpcNum(_action.get("hold"), 0.0), 0.0)
			var _actionSpeed := NpcNum(_action.get("speed"), 0.0)
			if _actionSpeed <= 0.0:
				_actionSpeed = float(unit.get("walkSpeedBase", 0.0))
			if _actionSpeed > 0.0:
				unit["aiSpeedBase"] = _actionSpeed
			unit["aiRoll"] = world.rng.randf()
			# 生活动作视觉占位：换状态先撤旧标记/暗化，新状态是生活动作再挂新的。
			NpcLifeVisualExit(unit)
			if LIFE_ACTION_MARKS.has(_nextKind):
				NpcLifeVisualEnter(unit, _nextKind)
			match _nextKind:
				"sit":
					unit["aiActLeft"] = NpcDuration(_action, SIT_DURATION)
				"sleep":
					unit["aiActLeft"] = NpcDuration(_action, SLEEP_DURATION)
				"work":
					unit["aiActLeft"] = NpcDuration(_action, WORK_DURATION)
				"eat":
					unit["aiActLeft"] = NpcDuration(_action, EAT_DURATION)
				"useObject":
					unit["aiActLeft"] = NpcDuration(_action, OBJECT_DURATION)
	unit["aiStateTime"] = float(unit.get("aiStateTime", 0.0)) + delta
	if float(unit.get("aiRepath", 0.0)) > 0.0:
		return
	var _current: Dictionary = unit.get("aiAction", {})
	# 执行段每拍都跑（含远档未问的帧）：kind 取 unit 里存的上一拍动作种类，
	# asked 帧状态换新时上面已同步写回，两条路径在这一点上等值。
	var _kind := str(unit.get("aiKind", ""))
	match _kind:
		"wander":
			if float(unit.get("aiIdle", 0.0)) > 0.0:
				return
			var _radius := NpcWanderRadius(unit, _current)
			var _target := NpcPickTarget(unit, _radius, str(_current.get("anchor", "home")))
			if not NpcWalkTo(unit, _target):
				unit["aiRepath"] = WALK_LOGIC.RETRY_SECONDS
		"goto":
			var _point: Vector2i = unit.get("gotoTarget", Vector2i(-1, -1))
			if _point.x < 0:
				return
			var _arrive := maxf(NpcNum(_current.get("arrive"), 1.0), 0.0)
			if Vector2(_point - unit["cell"]).length() <= _arrive:
				return
			if not NpcWalkTo(unit, _point):
				unit["aiRepath"] = 0.6
		"home":
			var _home: Vector2i = unit["home"]
			if unit["cell"] == _home:
				return
			if not NpcWalkTo(unit, _home):
				unit["aiRepath"] = 0.6
		"follow":
			TickNpcFollow(unit)
		"patrolRoute":
			TickNpcPatrol(unit)
		"guardPoint":
			TickNpcGuard(unit)
		"face":
			TickNpcFace(unit)
		"sit":
			TickNpcTimed(unit, SIT_DURATION)
		"sleep":
			TickNpcTimed(unit, SLEEP_DURATION)
		"work":
			TickNpcTimed(unit, WORK_DURATION)
		"eat":
			TickNpcTimed(unit, EAT_DURATION)
		"useObject":
			TickNpcTimed(unit, OBJECT_DURATION)
		"talk":
			TickNpcTalk(unit)
		"say":
			TickNpcSay(unit)
		"provoke":
			TickNpcProvoke(unit)
		"soothe":
			TickNpcSoothe(unit)
		"vandalize":
			TickNpcVandalize(unit)
		"hide":
			TickNpcHide(unit)
		_:
			# wait / 未登记动作：站住；正在迈的那一步由控制器走完。
			pass


# ------------------------------------------------------------------ LOD 决策节拍（2026-11-14 定案）

## 近档每拍问（间隔 0），远档按 far 间隔问；只闸 choose_intent，执行段照每帧。
## 没接档位判定（旧假世界/单元探针）按近档：节拍与分级上线前一致。
func NpcShouldAsk(unit: Dictionary, delta: float) -> bool:
	var _interval := NpcDecisionInterval(unit)
	if _interval <= 0.0:
		return true
	unit["aiAskAcc"] = float(unit.get("aiAskAcc", 0.0)) + delta
	if float(unit["aiAskAcc"]) < _interval:
		return false
	unit["aiAskAcc"] = 0.0
	return true


## 当前档位的决策间隔；顺带刷新档位状态（滞回在视图侧判，unit 带上一拍档位进来）。
func NpcDecisionInterval(unit: Dictionary) -> float:
	var _near := NpcViewNear(unit)
	if not bool(lod.get("enabled", LOD_ENABLED_DEFAULT)):
		return 0.0
	if _near:
		return maxf(float(lod.get("nearDecisionInterval", LOD_NEAR_INTERVAL_DEFAULT)), 0.0)
	return maxf(float(lod.get("farDecisionInterval", LOD_FAR_INTERVAL_DEFAULT)), 0.0)


## 视野档位：0=近（视野内/滞回内），1=远。记下本拍档位（unit["ai_view_near"]）供下一拍滞回。
func NpcViewNear(unit: Dictionary) -> bool:
	var _raw: Variant = world.get("ViewTier") if world != null else null
	if not (_raw is Callable) or not (_raw as Callable).is_valid():
		return true
	var _tier := int((_raw as Callable).call(unit.get("cell", Vector2i(-1, -1)),
		bool(unit.get("aiViewNear", false))))
	unit["aiViewNear"] = _tier == 0
	return _tier == 0


# ------------------------------------------------------------------ 情绪调制（连续量，2026-11-14 定案）

## 情绪值归一（0–100 → 0–1）：AIMgr 没装/无情绪层/没这个情绪返回 0（乘数恒 1，行为不变）。
func EmotionNorm(actor: Dictionary, name: String) -> float:
	if not AIMgr.IsLive():
		return 0.0
	var _values: Dictionary = AIMgr.Instance.EmotionValues(actor)
	return clampf(float(_values.get(name, 0.0)) / 100.0, 0.0, 1.0)


## 情绪调制走速乘数：1 + 怒×加成 + 惧×减成，下限 EMOTION_SPEED_FLOOR 防负。
func EmotionSpeedMult(actor: Dictionary) -> float:
	var _mod: Dictionary = lod.get("modulation", {})
	var _mult := 1.0 \
		+ EmotionNorm(actor, "angry") * float(_mod.get("angerSpeedBonus", MOD_ANGER_SPEED_DEFAULT)) \
		+ EmotionNorm(actor, "fear") * float(_mod.get("fearSpeedBonus", MOD_FEAR_SPEED_DEFAULT))
	return maxf(_mult, EMOTION_SPEED_FLOOR)


## 情绪调制走速：unit 的 walk 档速度 = 基准 × 乘数（model 是引用，写回下一脚起步就吃到）。
## unit 没带 model/walk_speed_base（旧假 unit/探针）不动；无情绪层乘数恒 1 = 写回原值。
func NpcApplyEmotionModulation(unit: Dictionary) -> void:
	var _model: Dictionary = unit.get("model", {})
	# 动作 speed 优先（进入状态时记到 ai_speed_base），没写动作 speed 才用单位基准。
	var _base := float(unit.get("aiSpeedBase", unit.get("walkSpeedBase", 0.0)))
	if _model.is_empty() or _base <= 0.0:
		return
	var _byMode: Dictionary = _model.get("byMode", {})
	var _ground: Dictionary = _byMode.get("ground", {})
	var _tiers: Dictionary = _ground.get("tiers", {})
	var _walk: Dictionary = _tiers.get("walk", {})
	if _walk.is_empty():
		return
	_walk["speed"] = _base * EmotionSpeedMult(NpcActor(unit))


## 闲逛半径：动作 radius（缺省 3）+ 怒气加成（连续量）；下限 1。
func NpcWanderRadius(unit: Dictionary, action: Dictionary) -> int:
	var _mod: Dictionary = lod.get("modulation", {})
	var _radius := maxi(int(round(NpcNum(action.get("radius"), 3.0))), 1)
	_radius += int(roundf(EmotionNorm(NpcActor(unit), "angry")
		* float(_mod.get("angerWanderRadiusBonus", MOD_ANGER_RADIUS_DEFAULT))))
	return maxi(_radius, 1)


# ------------------------------------------------------------------ 感知 fear 事件源（2026-11-14 定案）
# attacked 事件 = 目睹威胁：英雄格走进 perceive_radius_cells（且未冷却）发一次；
# 离开半径 + PERCEIVE_EDGE_CELLS 格才复位可再发。目睹开战走 perceive_battle
# （world_view._on_battle_started 排班）。AIMgr 没装时空转，无事发生。

## 世界 1Hz 拍调用（world_view._tick_npc_perception 排班）：英雄接近的边缘检测。
func TickPerception(unit: Dictionary) -> void:
	if not AIMgr.IsLive():
		return
	var _hero := HeroCell()
	var _cell: Vector2i = unit.get("cell", Vector2i(-1, -1))
	if _hero.x < 0 or _cell.x < 0:
		return
	var _radius := float(lod.get("perceiveRadiusCells", PERCEIVE_RADIUS_DEFAULT))
	var _dist := Vector2(_hero - _cell).length()
	if bool(unit.get("percepArmed", true)) and _dist <= _radius:
		# 进入半径：发一次 attacked，冷却到英雄退出半径 + 2 格为止。
		unit["percepArmed"] = false
		AIMgr.Instance.ApplyEmotionEvent(NpcActor(unit), "attacked")
		return
	if _dist > _radius + float(PERCEIVE_EDGE_CELLS):
		unit["percepArmed"] = true


## 目睹开战：开战位置（英雄格，战斗必在英雄身边开打）在感知半径内同样发一次 attacked；
## 每次开战独立计，不占接近分支的冷却。
func PerceiveBattle(unit: Dictionary, atCell: Vector2i) -> void:
	if not AIMgr.IsLive():
		return
	var _cell: Vector2i = unit.get("cell", Vector2i(-1, -1))
	if atCell.x < 0 or _cell.x < 0:
		return
	if Vector2(atCell - _cell).length() > float(lod.get("perceiveRadiusCells", PERCEIVE_RADIUS_DEFAULT)):
		return
	AIMgr.Instance.ApplyEmotionEvent(NpcActor(unit), "attacked")


## 没有 AI 结果时的旧行为：计时到就在出生格 3 格内挑一格（保证 NPC 照样活着）。
func NpcAiFallback(unit: Dictionary, delta: float) -> void:
	unit["timer"] = float(unit.get("timer", 0.0)) - delta
	if float(unit["timer"]) > 0.0:
		return
	var _target := NpcPickTarget(unit)
	if not NpcWalkTo(unit, _target):
		unit["timer"] = world.rng.randf_range(1.2, 2.6)


## 让控制器走一条到目标格的路；路径占用/不可达返回 false（调用方设冷却）。
## 例外：不走 WalkLogic——这是寻路门面（ClickControl 移动 + 逐格占用复验），不是走格节奏。
func NpcWalkTo(unit: Dictionary, target: Vector2i) -> bool:
	if target.x < 0:
		return false
	var _control = unit["control"]
	var _token := unit["token"] as Control
	if _control == null or _token == null or _control.IsMoving():
		return false
	if world == null or not world._path.is_valid() or not world.occupied.is_valid():
		return false
	var _path: Array = world._path.call(unit["cell"], target)
	if _path.size() < 2:
		return false
	for _rawCell in _path:
		var _step: Vector2i = _rawCell
		if _step != unit["cell"] and OccupiedAt(_step):
			return false
	_control.RequestMove(_path, _token.position)
	unit["timer"] = 0.0
	return true


## 日常 AI 的 actor：uid 带世界实例前缀（门面的 view_id = 拆件前视图 get_instance_id()），
## 行为树进度按 uid 记账，拆件前后必须是同一个 uid。
func NpcActor(unit: Dictionary) -> Dictionary:
	var _obj: Dictionary = unit.get("obj", {})
	return {
		"uid": "npc:%d:%s" % [world.ViewId, str(_obj.get("id", ""))],
		"name": str(_obj.get("name", "npc")),
		"side": "neutral",
		"ai": str(unit.get("ai", "")),
		"personality": str((unit.get("row", {}) as Dictionary).get("personality", "default")),
		"hp": 1.0,
		"MaxHp": 1.0,
	}


## 日常 AI 的 ctx：距离按格（欧氏），时钟走顶部时钟，dialogue 记“正在对话”。
func NpcCtx(unit: Dictionary) -> Dictionary:
	var _cell: Vector2i = unit.get("cell", HeroCell())
	var _hero := HeroCell()
	var _size := MapSize()
	var _actorDist := 9999.0
	if WORLD_LOGIC.InBounds(_hero, _size.x, _size.y) and _cell.x >= 0:
		_actorDist = Vector2(_hero - _cell).length()
	var _home: Vector2i = unit.get("home", _cell)
	var _homeDist := 9999.0
	if _home.x >= 0 and _cell.x >= 0:
		_homeDist = Vector2(_home - _cell).length()
	var _point: Vector2i = unit.get("gotoTarget", Vector2i(-1, -1))
	var _pointDist := 9999.0
	if _point.x >= 0 and _cell.x >= 0:
		_pointDist = Vector2(_point - _cell).length()
	# 社交距离：最近的其他 NPC / 最近一个正在发怒的 NPC / 最近的可破坏物。
	# 全部来自视图门面的近邻快照（隐藏中的 NPC 不返回），缺失按“无限远”落空。
	var _npcDist := 9999.0
	var _npcAngryDist := 9999.0
	# 指定 NPC 表的距离表：行为树用 npc_near(key=...) 选“找谁”，不再只能取最近。
	var _npcDists := {}
	var _npcAngryDists := {}
	var _selfId := str((unit.get("obj", {}) as Dictionary).get("id", ""))
	if _cell.x >= 0:
		for _entry in ScanNpcs(unit):
			if str(_entry.get("id", "")) == _selfId:
				continue
			var _entryDist := float(_entry.get("dist", 9999.0))
			_npcDist = minf(_npcDist, _entryDist)
			var _variant := str(_entry.get("variant", "")).strip_edges()
			if not _variant.is_empty():
				_npcDists[_variant] = minf(float(_npcDists.get(_variant, 9999.0)), _entryDist)
			if bool(_entry.get("angry", false)):
				_npcAngryDist = minf(_npcAngryDist, _entryDist)
				if not _variant.is_empty():
					_npcAngryDists[_variant] = minf(
						float(_npcAngryDists.get(_variant, 9999.0)), _entryDist)
	var _propDist := 9999.0
	if _cell.x >= 0:
		for _entry in ScanProps(unit):
			_propDist = minf(_propDist, float(_entry.get("dist", 9999.0)))
	var _hour := 12.0
	var _isDay := true
	# 门面没接（表没活）时闭包按正午/白天兜底，和拆件前 _npc_ctx 的缺省一致。
	if world.NowHour.is_valid():
		_hour = float(world.NowHour.call())
	if world.IsDay.is_valid():
		_isDay = bool(world.IsDay.call())
	return {
		"round": 0,
		"actorDist": _actorDist,
		"homeDist": _homeDist,
		"pointDist": _pointDist,
		"npcDist": _npcDist,
		"npcAngryDist": _npcAngryDist,
		"npcDists": _npcDists,
		"npcAngryDists": _npcAngryDists,
		"propDist": _propDist,
		"stateTime": float(unit.get("aiStateTime", 0.0)),
		# 当前对外状态名（只读镜像）：纯守卫树用它区分"我在哪个阶段 + 这个阶段持续多久"。
		"selfState": str(unit.get("aiState", "")),
		"hour": _hour,
		"IsDay": _isDay,
		"roll": float(unit.get("aiRoll", 0.0)),
		"gold": NpcGold(),
		"items": CtxItems(),
		"quests": CtxQuests(),
		"dialogue": bool(unit.get("aiPaused", false)),
		"InRain": bool(world.InRain.call(_cell)) if world != null and world.InRain.is_valid() else false,
		"enemies": [],
		"allies": [],
		"data": null,
	}


func NpcActionPoint(action: Dictionary) -> Vector2i:
	var _rawX: Variant = action.get("x", null)
	var _rawY: Variant = action.get("y", null)
	if (_rawX is int or _rawX is float) and (_rawY is int or _rawY is float):
		return Vector2i(roundi(float(_rawX)), roundi(float(_rawY)))
	return Vector2i(-1, -1)


## NPC ctx.gold：走门面 gold（视图灌 DataMgr 金币）；没接（假世界/探针）给 0。
func NpcGold() -> int:
	if world == null or not world.gold.is_valid():
		return 0
	return int(world.gold.call())


func NpcNum(raw: Variant, fallback: float) -> float:
	if raw is int or raw is float:
		return float(raw)
	if raw is Array and (raw as Array).size() >= 2:
		return world.rng.randf_range(float((raw as Array)[0]), float((raw as Array)[1]))
	return fallback


## 闲逛的停留时长：动作 pause 参数（[min,max] 或数字），缺省 1.2–3.2 秒。
func NpcPauseOf(unit: Dictionary) -> float:
	var _action: Dictionary = unit.get("aiAction", {})
	return WALK_LOGIC.PauseSeconds(world.rng, _action, WALK_LOGIC.WANDER_PAUSE_DEFAULT, 0.1)


## 多点巡逻：按点列循环走，每到一个点歇 wait 秒。
func TickNpcPatrol(unit: Dictionary) -> void:
	var _points: Array = unit.get("aiPoints", [])
	if _points.is_empty():
		return
	if float(unit.get("aiIdle", 0.0)) > 0.0:
		return
	var _index := clampi(int(unit.get("aiPatrolI", 0)), 0, _points.size() - 1)
	var _target: Vector2i = _points[_index]
	if Vector2(_target - unit["cell"]).length() <= 1.0:
		var _action: Dictionary = unit.get("aiAction", {})
		unit["aiIdle"] = NpcRange(_action.get("wait", null), Vector2(1.0, 3.0))
		unit["aiPatrolI"] = (_index + 1) % _points.size()
		return
	if not NpcWalkTo(unit, _target):
		unit["aiRepath"] = 0.6


## 驻点：走到点位站住；主角进警戒半径就转向（只转向）。
func TickNpcGuard(unit: Dictionary) -> void:
	var _point: Vector2i = unit.get("aiPoint", Vector2i(-1, -1))
	if _point.x < 0:
		return
	if Vector2(_point - unit["cell"]).length() > 1.0:
		if not NpcWalkTo(unit, _point):
			unit["aiRepath"] = 0.6
		return
	var _hero := HeroCell()
	var _action: Dictionary = unit.get("aiAction", {})
	var _alert := NpcNum(_action.get("alert"), 6.0)
	if _hero.x >= 0 and Vector2(_hero - _point).length() <= _alert:
		NpcFaceTo(unit, _hero)


## 转向：指定点/主角；站住只翻朝向。
func TickNpcFace(unit: Dictionary) -> void:
	var _action: Dictionary = unit.get("aiAction", {})
	var _target: Vector2i = unit.get("aiPoint", Vector2i(-1, -1))
	if str(_action.get("target", "actor")) == "actor" or _target.x < 0:
		_target = HeroCell()
	if _target.x >= 0:
		NpcFaceTo(unit, _target)


## 跟随：朝主角走到 stop 距离内；到点站住，走不通按 repath 节拍重试。
## 参数来自动作（stop/repath），速度由 ai_speed_base × 情绪倍率统一写回模型。
func TickNpcFollow(unit: Dictionary) -> void:
	var _hero := HeroCell()
	if _hero.x < 0:
		return
	var _action: Dictionary = unit.get("aiAction", {})
	var _stop := maxf(NpcNum(_action.get("stop"), 2.0), 0.0)
	var _cell: Vector2i = unit.get("cell", _hero)
	if Vector2(_hero - _cell).length() <= _stop:
		return
	var _control = unit.get("control")
	if _control == null or _control.IsMoving():
		return
	if float(unit.get("aiRepath", 0.0)) > 0.0:
		return
	NpcApproach(unit, _hero, maxf(_stop, 0.5), 3)
	if not _control.IsMoving():
		unit["aiRepath"] = maxf(NpcNum(_action.get("repath"), 0.5), 0.05)


## 定时生活动作（坐/睡/工作/吃/用物件）：可选点位先走，站住计时，计时到重来一轮。
func TickNpcTimed(unit: Dictionary, fallback: Vector2) -> void:
	var _point: Vector2i = unit.get("aiPoint", Vector2i(-1, -1))
	if _point.x >= 0 and Vector2(_point - unit["cell"]).length() > 1.0:
		if not NpcWalkTo(unit, _point):
			unit["aiRepath"] = 0.6
		return
	if float(unit.get("aiActLeft", 0.0)) <= 0.0:
		var _action: Dictionary = unit.get("aiAction", {})
		unit["aiActLeft"] = NpcDuration(_action, fallback)


# ------------------------------------------------------------------ 生活动作视觉占位
# 2026-11-14 定案第 4 项：sit/sleep/work/eat/use_object 逻辑已通，这里补"可确定的状态
# 反馈"——头顶动作字 + 睡觉调暗；都是静态视觉状态，不伪造动画。真坐姿/睡姿贴图待美术，
# 美术到位后删这两个函数换动画驱动即可；文字与颜色是占位参数，集中在此可调。

## 进入生活动作：头顶动作字 Label + 睡觉暗化。重复进入会先清旧标记。
func NpcLifeVisualEnter(unit: Dictionary, kind: String) -> void:
	NpcLifeVisualExit(unit)
	var _token := unit.get("token") as Control
	if _token == null:
		return
	var _markText := str(LIFE_ACTION_MARKS.get(kind, ""))
	if not _markText.is_empty():
		var _mark := Label.new()
		_mark.name = "LifeActionMark"
		_mark.text = _markText
		_mark.add_theme_font_size_override("font_size", 12)
		_mark.add_theme_color_override("font_color", Color(1.0, 0.92, 0.6))
		_mark.add_theme_color_override("fontOutlineColor", Color(0.0, 0.0, 0.0, 0.85))
		_mark.add_theme_constant_override("outline_size", 3)
		_mark.position = Vector2(world.HeroSize.x * 0.5 - 12.0, -26.0)
		_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_token.add_child(_mark)
		unit["lifeMark"] = _mark
	if kind == "sleep":
		var _sprite := unit.get("sprite") as TextureRect
		if _sprite != null:
			_sprite.modulate = LIFE_SLEEP_DIM
			unit["lifeDimmed"] = true


## 离开生活动作：清动作字、恢复明暗。状态切走 / AI 回落兜底时都调。
func NpcLifeVisualExit(unit: Dictionary) -> void:
	# 躲藏视觉与生活动作共用同一个“离开状态”出口：状态切走/回落兜底都要显形。
	NpcHiddenExit(unit)
	var _mark := unit.get("lifeMark")
	if _mark != null and is_instance_valid(_mark):
		_mark.queue_free()
	unit.erase("lifeMark")
	if bool(unit.get("lifeDimmed", false)):
		var _sprite := unit.get("sprite") as TextureRect
		if _sprite != null:
			_sprite.modulate = Color(1.0, 1.0, 1.0)
	unit.erase("lifeDimmed")


## 交谈：主角在 dist 内发一次 NPC_TALK_REQUESTED；同一状态只发一次，随后站住转向。
func TickNpcTalk(unit: Dictionary) -> void:
	var _hero := HeroCell()
	if _hero.x < 0:
		return
	var _action: Dictionary = unit.get("aiAction", {})
	var _dist := NpcNum(_action.get("dist"), 2.0)
	if Vector2(_hero - unit["cell"]).length() > _dist:
		return
	NpcFaceTo(unit, _hero)
	if bool(unit.get("talkFired", false)):
		return
	var _row: Dictionary = unit.get("row", {})
	var _obj: Dictionary = unit.get("obj", {})
	var _dialogue := str(_row.get("dialogue", ""))
	if _row.is_empty() or _dialogue.is_empty():
		return
	unit["talkFired"] = true
	# 门面原则（2026-11-14 lodfix 定案）：发布走视图闭包（Kernel 只许视图碰）；
	# 没接（假世界/单元探针）就静默跳过，talk_fired 已置位不重发。
	if world == null or not world.talk.is_valid():
		return
	world.talk.call({
		"npcId": str(_obj.get("variant", "")),
		"dialogue": _dialogue,
		"ai": str(_row.get("ai", "")),
		"quest": str(_row.get("quest", "")),
		"name": str(_row.get("name", _obj.get("name", "路人"))),
		"portrait": str(_row.get("portrait", "")),
		"object": _obj,
	})


# ------------------------------------------------------------------ 说一句（2026-11-16 定案）
# AI 动作字典只带 line/target 两个 ID；取词、泡泡、聊天框全走视图门面 say_line。
# 回应时 target 留空 = 用当前 pending 事件的 source；独白不投递、不产生回应事件。

## say 执行分支：换到新状态时只说一次（同状态不重复刷屏）。
func TickNpcSay(unit: Dictionary) -> void:
	if bool(unit.get("sayFired", false)):
		return
	var _action: Dictionary = unit.get("aiAction", {})
	var _lineId := str(_action.get("line", "")).strip_edges()
	if _lineId.is_empty():
		return
	if world == null or not world.SayLine.is_valid():
		return
	unit["sayFired"] = true
	var _speakerId := str((unit.get("obj", {}) as Dictionary).get("id", ""))
	# 目标：动作指定优先；留空则回当前 pending 事件的 source（回应）；都没有就是独白。
	var _targetId := str(_action.get("target", "")).strip_edges()
	if _targetId.is_empty() and AIMgr.IsLive() and AIMgr.Instance.has_method("PendingEventSource"):
		# 回应：目标 = 当前待处理事件的来源（uid → NPC id）；没有来源就是独白。
		var _sourceUid := str(AIMgr.Instance.PendingEventSource(NpcActor(unit))).strip_edges()
		if not _sourceUid.is_empty() and world.NpcIdOfUid.is_valid():
			_targetId = str(world.NpcIdOfUid.call(_sourceUid)).strip_edges()
	# 显示一行（视图按 ID 取词）；面向目标。
	if not _targetId.is_empty():
		var _target := NpcPartnerById(unit, _targetId)
		if not _target.is_empty():
			NpcFaceTo(unit, _target.get("cell", Vector2i(-1, -1)))
	var _meta: Dictionary = {}
	var _raw: Variant = world.SayLine.call(_speakerId, _lineId, _targetId)
	if _raw is Dictionary:
		_meta = _raw
	# 说出话即消费掉自己那件待处理事件（回应完成后不再重复触发）。
	if AIMgr.IsLive() and AIMgr.Instance.has_method("ConsumeEvent"):
		AIMgr.Instance.ConsumeEvent(NpcActor(unit))
	# 这一行期待回应且有明确目标：把这一行的 ID 作为下一轮事件发给对方。
	if bool(_meta.get("expectsResponse", false)) and not _targetId.is_empty() \
			and world.ActorOfNpc.is_valid() and world.DeliverEvent.is_valid():
		var _targetActor: Dictionary = world.ActorOfNpc.call(_targetId)
		if not _targetActor.is_empty():
			world.DeliverEvent.call(_targetActor, str(_meta.get("lineId", _lineId)),
					NpcActor(unit), true)


# ------------------------------------------------------------------ 社交动作（2026-11-15 定案）
# 全部是通用能力：谁是地痞、谁安抚谁、躲去哪，全由行为图 + 数据决定；
# 这里只做“找最近目标 -> 走到位 -> 发一条情绪事件”。跨 NPC 情绪一律走
# EMOTION_EVENT 主题（门面 emotion_event），执行器不直调别人的情绪层。

## 视图门面的近邻快照（NPC）。没接门面/没坐标给空表 = 所有社交条件落空。
func ScanNpcs(unit: Dictionary) -> Array:
	if world == null or not world.NpcScan.is_valid():
		return []
	var _cell: Vector2i = unit.get("cell", Vector2i(-1, -1))
	if _cell.x < 0:
		return []
	var _radius := float(lod.get("npcSocialScanRadius", SOCIAL_SCAN_RADIUS))
	var _raw: Variant = world.NpcScan.call(_cell, _radius)
	return _raw if _raw is Array else []


## 视图门面的近邻快照（可破坏物，type=prop）。没接给空表。
func ScanProps(unit: Dictionary) -> Array:
	if world == null or not world.PropScan.is_valid():
		return []
	var _cell: Vector2i = unit.get("cell", Vector2i(-1, -1))
	if _cell.x < 0:
		return []
	var _radius := float(lod.get("npcSocialScanRadius", SOCIAL_SCAN_RADIUS))
	var _raw: Variant = world.PropScan.call(_cell, _radius)
	return _raw if _raw is Array else []


## 半径内最近的其他 NPC；angry_only = 只要当前情绪为 angry 的（情绪阈值走 emotions.json）。
func NearestNpc(unit: Dictionary, angryOnly: bool, radius: float,
		targetKey := "") -> Dictionary:
	var _selfId := str((unit.get("obj", {}) as Dictionary).get("id", ""))
	var _best: Dictionary = {}
	var _bestDist := INF
	for _raw in ScanNpcs(unit):
		if not (_raw is Dictionary):
			continue
		var _entry: Dictionary = _raw
		if str(_entry.get("id", "")) == _selfId:
			continue
		if not targetKey.is_empty() and str(_entry.get("variant", "")) != targetKey:
			continue
		if angryOnly and not bool(_entry.get("angry", false)):
			continue
		var _dist := float(_entry.get("dist", INF))
		if _dist > radius:
			continue
		if _dist < _bestDist:
			_bestDist = _dist
			_best = _entry
	return _best


## 半径内最近的可破坏物（type=prop）。
func NearestProp(unit: Dictionary, radius: float) -> Dictionary:
	var _best: Dictionary = {}
	var _bestDist := INF
	for _raw in ScanProps(unit):
		if not (_raw is Dictionary):
			continue
		var _entry: Dictionary = _raw
		var _dist := float(_entry.get("dist", INF))
		if _dist > radius:
			continue
		if _dist < _bestDist:
			_bestDist = _dist
			_best = _entry
	return _best


## 走到 target 的 reach 格内。到了返回 true；正在走/走不过去返回 false。
## 目标格本身可能被 NPC/物件占着：在 target 周围 ring_max 圈里挑可站格再寻路。
## 例外：不走 WalkLogic——follow 是“朝目标贴身”，外圈挑格策略和定点走格不同。
func NpcApproach(unit: Dictionary, target: Vector2i, reach: float, ringMax: int = 2) -> bool:
	var _cell: Vector2i = unit.get("cell", Vector2i(-1, -1))
	if target.x < 0 or _cell.x < 0:
		return false
	if Vector2(target - _cell).length() <= reach:
		return true
	var _control = unit.get("control")
	if _control == null or _control.IsMoving():
		return false
	var _size := MapSize()
	var _bestCell := Vector2i(-1, -1)
	var _bestDist := INF
	for _ring in range(1, ringMax + 1):
		for _dx in range(-_ring, _ring + 1):
			for _dy in range(-_ring, _ring + 1):
				if maxi(absi(_dx), absi(_dy)) != _ring:
					continue
				var _candidate := target + Vector2i(_dx, _dy)
				if not WORLD_LOGIC.InBounds(_candidate, _size.x, _size.y):
					continue
				if _candidate == _cell or SolidAt(_candidate) or OccupiedAt(_candidate):
					continue
				var _candidateDist := Vector2(_candidate - _cell).length()
				if _candidateDist < _bestDist:
					_bestDist = _candidateDist
					_bestCell = _candidate
		if _bestCell.x >= 0:
			break
	if _bestCell.x < 0:
		return false
	if not NpcWalkTo(unit, _bestCell):
		unit["aiRepath"] = 0.6
	return false


## 发一条情绪事件（走视图门面 → EMOTION_EVENT 主题；目标按 npc_id 找）。
## source_id/focus_seconds 只给“被搭话方”用：目标收到后站住并面向说话方，持续 focus 秒。
func NpcFireEmotion(npcId: String, eventId: String, sourceId := "", focusSeconds := 0.0) -> void:
	if npcId.is_empty() or world == null or not world.EmotionEvent.is_valid():
		return
	var _payload := {"event": eventId, "npcId": npcId}
	if not sourceId.is_empty() and focusSeconds > 0.0:
		_payload["sourceId"] = sourceId
		_payload["focusSeconds"] = focusSeconds
	world.EmotionEvent.call(_payload)


## 社交对话停顿：对方搭话/安抚自己后，站住并面向对方。
## 只影响执行器（不停行为图本身），时间到自动解除；移动中的那一步让控制器走完。
func NpcSocialFocusTick(unit: Dictionary, delta: float) -> bool:
	var _until := float(unit.get("socialUntil", 0.0)) - delta
	unit["socialUntil"] = _until
	if _until <= 0.0:
		unit.erase("socialPartner")
		unit.erase("socialRole")
		return false
	var _partnerId := str(unit.get("socialPartner", ""))
	if _partnerId.is_empty():
		return false
	var _partner := NpcPartnerById(unit, _partnerId)
	if _partner.is_empty():
		unit.erase("socialPartner")
		unit.erase("socialRole")
		unit["socialUntil"] = 0.0
		return false
	NpcFaceTo(unit, _partner.get("cell", Vector2i(-1, -1)))
	return true


func NpcPartnerById(unit: Dictionary, partnerId: String) -> Dictionary:
	for _raw in ScanNpcs(unit):
		if not (_raw is Dictionary):
			continue
		var _entry: Dictionary = _raw
		if str(_entry.get("id", "")) == partnerId:
			return _entry
	return {}


## 挑衅：走到最近的 NPC 身边 -> 目标收 event（默认 insult=生气），自己收 self_event
## （默认 taunt=上头）。事件名也是动作参数，换一套情绪规则不用改执行器。
## 同状态只发一次；节奏由图的过渡/状态时间控制，不在执行器里写冷却。
## 社交动作开火闸门：默认同状态一次；动作 once=false 时按 repeat 秒重复。
func SocialReadyToFire(unit: Dictionary, action: Dictionary) -> bool:
	if bool(unit.get("aiAction", {}).get("once", true)):
		return not bool(unit.get("actFired", false))
	return float(unit.get("actRepeatLeft", 0.0)) <= 0.0


func TickNpcProvoke(unit: Dictionary) -> void:
	var _action: Dictionary = unit.get("aiAction", {})
	var _dist := NpcNum(_action.get("dist"), 6.0)
	var _reach := maxf(NpcNum(_action.get("reach"), SOCIAL_REACH), 0.5)
	var _targetKey := str(_action.get("target", "")).strip_edges()
	var _target := NearestNpc(unit, false, _dist, _targetKey)
	if _target.is_empty():
		return
	var _targetCell: Vector2i = _target.get("cell", Vector2i(-1, -1))
	if not NpcApproach(unit, _targetCell, _reach):
		return
	NpcFaceTo(unit, _targetCell)
	if not SocialReadyToFire(unit, _action):
		return
	unit["actFired"] = true
	unit["actRepeatLeft"] = maxf(NpcNum(_action.get("repeat"), 4.0), 0.2)
	var _selfId := str((unit.get("obj", {}) as Dictionary).get("id", ""))
	var _focus := maxf(NpcNum(_action.get("focus"), SOCIAL_FOCUS_DEFAULT), 0.5)
	# 说话方也站住面向对方；被搭话方由事件里的 source_id/focus_seconds 进入同一段停顿。
	unit["socialPartner"] = str(_target.get("id", ""))
	unit["socialUntil"] = _focus
	unit["socialRole"] = "speaker"
	var _eventId := str(_action.get("event", "insult")).strip_edges()
	if _eventId.is_empty():
		_eventId = "insult"
	NpcFireEmotion(str(_target.get("id", "")), _eventId, _selfId, _focus)
	var _selfEvent := str(_action.get("selfEvent", "taunt")).strip_edges()
	if not _selfEvent.is_empty():
		NpcFireEmotion(_selfId, _selfEvent)
	# 对话链路（2026-11-16）：动作配了 line 就按 ID 喊一句，并把这句 ID 作为对话事件
	# 投递给目标，对方的 BT 才能按 ID 回应。没配 line 的树行为完全不变。
	var _lineId := str(_action.get("line", "")).strip_edges()
	if not _lineId.is_empty() and world != null and world.SayLine.is_valid():
		var _meta: Dictionary = {}
		var _raw: Variant = world.SayLine.call(_selfId, _lineId, str(_target.get("id", "")))
		if _raw is Dictionary:
			_meta = _raw
		if world.ActorOfNpc.is_valid() and world.DeliverEvent.is_valid():
			var _targetActor: Dictionary = world.ActorOfNpc.call(str(_target.get("id", "")))
			if not _targetActor.is_empty():
				world.DeliverEvent.call(_targetActor, str(_meta.get("lineId", _lineId)),
						NpcActor(unit), true)


## 安抚：走到最近一个正在发怒的 NPC 身边 -> 目标收 event（默认 soothe：降怒/降惧）。
func TickNpcSoothe(unit: Dictionary) -> void:
	var _action: Dictionary = unit.get("aiAction", {})
	var _dist := NpcNum(_action.get("dist"), 6.0)
	var _reach := maxf(NpcNum(_action.get("reach"), SOCIAL_REACH), 0.5)
	var _targetKey := str(_action.get("target", "")).strip_edges()
	var _target := NearestNpc(unit, true, _dist, _targetKey)
	if _target.is_empty():
		return
	var _targetCell: Vector2i = _target.get("cell", Vector2i(-1, -1))
	if not NpcApproach(unit, _targetCell, _reach):
		return
	NpcFaceTo(unit, _targetCell)
	if not SocialReadyToFire(unit, _action):
		return
	unit["actFired"] = true
	unit["actRepeatLeft"] = maxf(NpcNum(_action.get("repeat"), 4.0), 0.2)
	var _selfId := str((unit.get("obj", {}) as Dictionary).get("id", ""))
	var _focus := maxf(NpcNum(_action.get("focus"), SOCIAL_FOCUS_DEFAULT), 0.5)
	unit["socialPartner"] = str(_target.get("id", ""))
	unit["socialUntil"] = _focus
	unit["socialRole"] = "speaker"
	var _eventId := str(_action.get("event", "soothe")).strip_edges()
	if _eventId.is_empty():
		_eventId = "soothe"
	NpcFireEmotion(str(_target.get("id", "")), _eventId, _selfId, _focus)


## 搞破坏：走到最近的可破坏物旁 -> witness 格内目击 NPC 收 event（默认 attacked=目睹威胁）。
## 物件本身暂不做碎裂表现（表现层占位口径）；真实后果是周围 NPC 的情绪。
func TickNpcVandalize(unit: Dictionary) -> void:
	var _action: Dictionary = unit.get("aiAction", {})
	var _dist := NpcNum(_action.get("dist"), 5.0)
	var _reach := maxf(NpcNum(_action.get("reach"), SOCIAL_REACH), 0.5)
	var _witness := maxf(NpcNum(_action.get("witness"), VANDALIZE_WITNESS_RADIUS), 0.0)
	var _target := NearestProp(unit, _dist)
	if _target.is_empty():
		return
	var _targetCell: Vector2i = _target.get("cell", Vector2i(-1, -1))
	if not NpcApproach(unit, _targetCell, _reach):
		return
	NpcFaceTo(unit, _targetCell)
	if not SocialReadyToFire(unit, _action):
		return
	unit["actFired"] = true
	unit["actRepeatLeft"] = maxf(NpcNum(_action.get("repeat"), 4.0), 0.2)
	var _eventId := str(_action.get("event", "attacked")).strip_edges()
	if _eventId.is_empty():
		_eventId = "attacked"
	var _selfId := str((unit.get("obj", {}) as Dictionary).get("id", ""))
	for _raw in ScanNpcs(unit):
		if not (_raw is Dictionary):
			continue
		var _entry: Dictionary = _raw
		if str(_entry.get("id", "")) == _selfId:
			continue
		if float(_entry.get("dist", INF)) > _witness:
			continue
		NpcFireEmotion(str(_entry.get("id", "")), _eventId)


## 躲藏：走回自己的家（出生格），到家后贴图与黄环一起隐藏 = 进屋躲起来。
## 离开躲藏状态由状态切换统一恢复（_npc_life_visual_exit 里 unhide）。
func TickNpcHide(unit: Dictionary) -> void:
	var _home: Vector2i = unit.get("home", Vector2i(-1, -1))
	if _home.x < 0:
		return
	if unit.get("cell", Vector2i(-1, -1)) != _home:
		if not NpcWalkTo(unit, _home):
			unit["aiRepath"] = 0.6
		return
	NpcHiddenEnter(unit)


func NpcHiddenEnter(unit: Dictionary) -> void:
	if bool(unit.get("hidden", false)):
		return
	unit["hidden"] = true
	var _token := unit.get("token") as Control
	if _token != null:
		_token.visible = false
	var _layer := unit.get("xrayLayer") as Control
	if _layer != null and is_instance_valid(_layer):
		_layer.visible = false


func NpcHiddenExit(unit: Dictionary) -> void:
	if not bool(unit.get("hidden", false)):
		return
	unit.erase("hidden")
	var _token := unit.get("token") as Control
	if _token != null and is_instance_valid(_token):
		_token.visible = true
	var _layer := unit.get("xrayLayer") as Control
	if _layer != null and is_instance_valid(_layer):
		_layer.visible = true


func NpcFaceTo(unit: Dictionary, target: Vector2i) -> void:
	var _cell: Vector2i = unit.get("cell", Vector2i(-1, -1))
	if target.x < 0 or _cell.x < 0:
		return
	if world == null or not world.SetFacing.is_valid():
		return
	world.SetFacing.call(unit, WORLD_LOGIC.FacingDir(_cell, target))


## props 里的格子坐标；缺失/区间给 (-1,-1)。
func NpcPoint(action: Dictionary) -> Vector2i:
	return NpcActionPoint(action)


## props 里的点列：[[x,y],...] 或 [{x,y},...]。
func NpcPoints(action: Dictionary) -> Array:
	var _out: Array = []
	var _raw: Variant = action.get("points", [])
	if not (_raw is Array):
		return _out
	for _item in _raw:
		if _item is Array and (_item as Array).size() >= 2:
			var _pair: Array = _item
			if (_pair[0] is int or _pair[0] is float) and (_pair[1] is int or _pair[1] is float):
				_out.append(Vector2i(roundi(float(_pair[0])), roundi(float(_pair[1]))))
		elif _item is Dictionary:
			var _point := NpcActionPoint(_item)
			if _point.x >= 0:
				_out.append(_point)
	return _out


## 动作的时长：duration 数字或 [min,max]，缺省在 fallback 区间里摇。
func NpcDuration(action: Dictionary, fallback: Vector2) -> float:
	return NpcRange(action.get("duration", null), fallback)


## 区间/数字抽值：数字原样，[min,max] 摇一枪，缺失用 fallback 区间。
func NpcRange(raw: Variant, fallback: Vector2) -> float:
	if raw is int or raw is float:
		return maxf(float(raw), 0.1)
	if raw is Array and (raw as Array).size() >= 2:
		return maxf(world.rng.randf_range(float((raw as Array)[0]), float((raw as Array)[1])), 0.1)
	return world.rng.randf_range(fallback.x, fallback.y)


func NpcPickTarget(unit: Dictionary, radius := 3, anchor := "home") -> Vector2i:
	var _home: Vector2i = unit["home"]
	var _origin := _home
	if anchor == "current":
		_origin = unit.get("cell", _home)
	# 地图尺寸每次挑格取一次（原实现也是这样），绑进判定回调，避免 16 次重取。
	var _size := MapSize()
	return WALK_LOGIC.PickWanderCell(world.rng, _origin, radius, NpcCellFree.bind(_size))


## “这格能不能站”的 NPC 口径：英雄格、地图外、地形实体、仓库占用都不要。
## 采样规则（次数/跳过零偏移）与怪物共用 WalkLogic，只有这个判定分属两个门面。
func NpcCellFree(cell: Vector2i, size: Vector2i) -> bool:
	if cell == HeroCell():
		return false
	if not WORLD_LOGIC.InBounds(cell, size.x, size.y):
		return false
	return not SolidAt(cell) and not OccupiedAt(cell)


## 只对 NPC 自己身上的采样点做遮挡判定；敌人 token 没有这层挂件，不会跟着亮。
func NpcOccluded(unit: Dictionary) -> bool:
	var _token := unit.get("token") as Control
	var _sprite := unit.get("sprite") as TextureRect
	if _token == null or _sprite == null or not is_instance_valid(_token) or not is_instance_valid(_sprite):
		return false
	var _texture := _sprite._texture
	var _points: PackedVector2Array = unit.get("occPoints", PackedVector2Array())
	if _texture == null or _points.is_empty():
		return false
	var _flip := _sprite.flip_h
	var _centerX := _sprite.position.x + _sprite.size.x * 0.5
	var _minX := INF
	var _minY := INF
	var _maxX := -INF
	var _maxY := -INF
	var _localPoints := PackedVector2Array()
	for _point in _points:
		var _local := _point
		if _flip:
			_local.x = 2.0 * _centerX - _local.x
		_localPoints.append(_local)
		_minX = minf(_minX, _local.x)
		_minY = minf(_minY, _local.y)
		_maxX = maxf(_maxX, _local.x)
		_maxY = maxf(_maxY, _local.y)
	var _npcRect := Rect2(_token.position + Vector2(_minX, _minY),
		Vector2(_maxX - _minX, _maxY - _minY))
	for _child in WorldObjectChildren():
		if _child == _token or not (_child is Control):
			continue
		var _occ := _child as Control
		if not _occ.visible or not WorldDrawsInFront(_occ, _token):
			continue
		if _occ.has_meta("tornado") or not _occ.has_meta("tex") or not _occ.has_meta("drawnRect"):
			continue
		var _occTex: Texture2D = _occ.get_meta("tex")
		if _occTex == null:
			continue
		var _drawn: Rect2 = _occ.get_meta("drawnRect")
		var _occRect := Rect2(_occ.position + _drawn.position, _drawn.size)
		if not _occRect.intersects(_npcRect):
			continue
		var _covered := 0
		for _local in _localPoints:
			if WorldAlphaAt(_occTex, _drawn, _token.position + _local - _occ.position) > 0.35:
				_covered += 1
				if _covered >= 3:
					return true
	return false


# ------------------------------------------------------------------ 世界门面取数（缺一个按"拿不到"处理）

## 英雄当前格；门面没接给 (-1,-1)（与怪执行器同口径）。
func HeroCell() -> Vector2i:
	if world == null or not world.HeroCell.is_valid():
		return Vector2i(-1, -1)
	var _raw: Variant = world.HeroCell.call()
	return _raw if _raw is Vector2i else Vector2i(-1, -1)


## 当前地图尺寸 (W,H)；门面没接给 (-1,-1)（in_bounds 自然落空）。
func MapSize() -> Vector2i:
	if world == null or not world.MapSize.is_valid():
		return Vector2i(-1, -1)
	var _raw: Variant = world.MapSize.call()
	return _raw if _raw is Vector2i else Vector2i(-1, -1)


## 地形红格；门面没接按"不挡"处理。
func SolidAt(cell: Vector2i) -> bool:
	if world == null or not world.solid.is_valid():
		return false
	return bool(world.solid.call(cell))


## 仓库占用；门面没接按"不挡"处理。
func OccupiedAt(cell: Vector2i) -> bool:
	if world == null or not world.occupied.is_valid():
		return false
	return bool(world.occupied.call(cell))


## ctx.items：世界侧每拍缓存的背包计数；没接给空字典（与怪执行器同口径）。
func CtxItems() -> Dictionary:
	if world != null and world.items.is_valid():
		var _raw: Variant = world.items.call()
		if _raw is Dictionary:
			return _raw
	return {}


## ctx.quests：世界侧每拍缓存的任务状态；没接给空字典。
func CtxQuests() -> Dictionary:
	if world != null and world.quests.is_valid():
		var _raw: Variant = world.quests.call()
		if _raw is Dictionary:
			return _raw
	return {}


## 遮挡判定候选：物件层扁平子件列表；没接给空表（没人挡，不亮）。
func WorldObjectChildren() -> Array:
	if world != null and world.ObjectChildren.is_valid():
		var _raw: Variant = world.ObjectChildren.call()
		if _raw is Array:
			return _raw
	return []


## "谁画在谁前面"；没接按"画在前面=false"处理（不判遮挡）。
func WorldDrawsInFront(occ: Control, token: Control) -> bool:
	if world == null or not world.DrawsInFront.is_valid():
		return false
	return bool(world.DrawsInFront.call(occ, token))


## 物件贴图 alpha 采样；没接按 0（全透明，不判遮挡）。
func WorldAlphaAt(texture: Texture2D, drawn: Rect2, local: Vector2) -> float:
	if world == null or not world.AlphaAt.is_valid():
		return 0.0
	return float(world.AlphaAt.call(texture, drawn, local))
