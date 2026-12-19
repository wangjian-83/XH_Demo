extends RefCounted

# NPC 日常执行器，从 WorldView.gd 整体搬出来，行为不变。

@warning_ignore("shadowed_global_identifier")
# 预载世界逻辑脚本, 供格内判定与朝向计算使用.
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")

# 生活动作缺省时长, 统一取自 AIModelDefine 的配置表, 这里只做别名, 不重复写数值.
const SIT_DURATION := AIModelDefine.LIFE_DURATIONS["sit"]
# 睡觉动作的缺省时长, 取自配置表.
const SLEEP_DURATION := AIModelDefine.LIFE_DURATIONS["sleep"]
# 工作动作的缺省时长, 取自配置表.
const WORK_DURATION := AIModelDefine.LIFE_DURATIONS["work"]
# 吃饭动作的缺省时长, 取自配置表.
const EAT_DURATION := AIModelDefine.LIFE_DURATIONS["eat"]
# 使用物件动作的缺省时长, 取自配置表.
const OBJECT_DURATION := AIModelDefine.LIFE_DURATIONS["useObject"]

# 生活动作对应的头顶动作字, 没有专用字的动作取词名首字.
const LIFE_ACTION_MARKS := {
	"sit": "坐", "sleep": "Zzz", "work": "工", "eat": "食", "useObject": "用",
	# 社交动作的头顶动作字, 挑逗/安抚/制住/破坏/躲藏, 真正的情绪结果由情绪事件处理.
	# 键是表现 key（perform 的 anim/type），角色将来按同一个 key 播自己的动画.
	"provoke": "挑", "soothe": "劝", "subdue": "制", "vandalize": "砸", "hide": "躲",
}
# 社交近邻扫描半径 (格), npcNear / npcAngryNear / propNear 的 ctx 快照都按这个上限扫描.
const SOCIAL_SCAN_RADIUS := 12.0
# 社交动作到位半径 (格), 接近到该距离就发事件, 双方站住面对面.
const SOCIAL_REACH := 3.5
# 社交对话停顿缺省时长 (秒), 动作没写 focus 时, 说完或听完一句后双方站住面对彼此.
const SOCIAL_FOCUS_DEFAULT := 4.5
# 一句气泡念完后的呼吸间隔 (秒), 下一句事件等上一句显示完再投递, 两边不抢话.
const SPEECH_GAP_DEFAULT := 0.8
# 气泡结束后再多站一拍的缓冲 (秒), 让等待与社交停顿错开, 切换时不抢步.
const SPEECH_HOLD_PAD := 0.3
# 破坏动作的目击半径 (格), 范围内的 NPC 收到 attacked 事件, 即目睹威胁.
const VANDALIZE_WITNESS_RADIUS := 6.0
# 睡觉时角色贴图的暗色, 只调 sprite, 不碰影子/黄环/头顶挂件.
const LIFE_SLEEP_DIM := Color(0.55, 0.55, 0.62)

# 预载共用走格计算模块 (挑格/歇息时长/重试间隔), 不依赖编辑器的 global class 缓存.
const WALK_LOGIC := preload("res://Assets/Scripts/Adventure/WalkLogic.gd")

# AI LOD 缺省值, aiSettings.json 缺文件或缺字段时使用这组代码默认.
const LOD_ENABLED_DEFAULT := true
# 近档决策间隔缺省值, 单位秒.
const LOD_NEAR_INTERVAL_DEFAULT := 0.0
# 远档决策间隔缺省值, 单位秒.
const LOD_FAR_INTERVAL_DEFAULT := 1.0
# 感知半径缺省值 (格), 英雄格走进这个欧氏半径就算"目睹威胁".
const PERCEIVE_RADIUS_DEFAULT := 8
# 感知复位外扩格数, 离开感知半径这么多格后才重新武装, 防止边缘反复进出连环触发.
const PERCEIVE_EDGE_CELLS := 2
# 情绪调制缺省值, 与 aiSettings.json 的 modulation 段保持同值默认.
const MOD_ANGER_SPEED_DEFAULT := 0.5
# 惧怕对走速的缺省减成, 负值表示变慢.
const MOD_FEAR_SPEED_DEFAULT := -0.2
# 怒气对闲逛半径的缺省加成.
const MOD_ANGER_RADIUS_DEFAULT := 1.0
# 调制后走速乘数下限, 惧怕减成叠满也不许倒着走或卡死.
const EMOTION_SPEED_FLOOR := 0.3

# 世界接口对象, 提供格子/寻路/事件等回调.
var world = null

# LOD/情绪调制/感知参数, 世界侧加载 aiSettings.json 后经 ApplySettings 灌入.
var lod: Dictionary = {
	"enabled": LOD_ENABLED_DEFAULT,
	"nearDecisionInterval": LOD_NEAR_INTERVAL_DEFAULT,
	"farDecisionInterval": LOD_FAR_INTERVAL_DEFAULT,
	"perceiveRadiusCells": PERCEIVE_RADIUS_DEFAULT,
	"npcSocialScanRadius": SOCIAL_SCAN_RADIUS,
	# 情绪调制缺省段, 控制怒气/惧怕对走速和闲逛半径的影响.
	"modulation": {
		"angerSpeedBonus": MOD_ANGER_SPEED_DEFAULT,
		"fearSpeedBonus": MOD_FEAR_SPEED_DEFAULT,
		"angerWanderRadiusBonus": MOD_ANGER_RADIUS_DEFAULT,
	},
}


# 绑定世界接口对象, 后续所有世界查询都经它转发.
func Setup(world) -> void:
	self.world = world


# 灌入 LOD/情绪调制/感知参数, 世界侧唯一加载点在 WorldNpcView 的 AI 设置.
func ApplySettings(settings: Dictionary) -> void:
	if settings.has("enabled") and (settings["enabled"] is bool):
		lod["enabled"] = settings["enabled"]
	# 遍历需要读取数值的四个字段, 逐项覆盖到 lod.
	for _key in ["nearDecisionInterval", "farDecisionInterval", "perceiveRadiusCells",
			"npcSocialScanRadius"]:
		if settings.has(_key) and (settings[_key] is int or settings[_key] is float):
			lod[_key] = float(settings[_key])
	if settings.has("npcDefaultAi"):
		# 读取并清理默认日常行为图 id, 空串不覆盖原值.
		var _defaultAi := str(settings["npcDefaultAi"]).strip_edges()
		if not _defaultAi.is_empty():
			lod["npcDefaultAi"] = _defaultAi
	# 读取情绪调制配置段, 必须是字典才处理.
	var _mod: Variant = settings.get("modulation", null)
	if _mod is Dictionary:
		# 取本地情绪调制字典, 后续把外部数值写进去.
		var _target: Dictionary = lod["modulation"]
		# 遍历三个情绪调制字段, 逐项读取并写入调制字典.
		for _key in ["angerSpeedBonus", "fearSpeedBonus", "angerWanderRadiusBonus"]:
			if (_mod as Dictionary).has(_key) \
					and ((_mod as Dictionary)[_key] is int or (_mod as Dictionary)[_key] is float):
				_target[_key] = float((_mod as Dictionary)[_key])


# 取 NPC 的 AI 图 id, 物件配置优先于 NPC 表行, 最后回落到默认日常图.
func NpcAIIdOf(obj: Dictionary, row: Dictionary) -> String:
	# 先取物件配置里的 AI 图 id 并清理空白.
	var _aiId := str(obj.get("ai", "")).strip_edges()
	if _aiId.is_empty():
		_aiId = str(row.get("ai", "")).strip_edges()
	if _aiId.is_empty():
		_aiId = str(lod.get("npcDefaultAi", "")).strip_edges()
	return _aiId


# 每拍向 AI 服务要一次意图, 把动作翻成目标格并交给 ClickControl 寻路.
func TickNpcAI(unit: Dictionary, delta: float) -> void:
	unit["aiIdle"] = maxf(float(unit.get("aiIdle", 0.0)) - delta, 0.0)
	unit["aiRepath"] = maxf(float(unit.get("aiRepath", 0.0)) - delta, 0.0)
	unit["aiActLeft"] = maxf(float(unit.get("aiActLeft", 0.0)) - delta, 0.0)
	# 上一句气泡还没念完时, 双方都站定等它念完再继续, 避免两串长气泡同时顶在头上.
	unit["aiTalkWait"] = maxf(float(unit.get("aiTalkWait", 0.0)) - delta, 0.0)
	if float(unit.get("aiTalkWait", 0.0)) > 0.0:
		# 等待期间直接跳过执行, 有对话对象就站定面向对方, 不向 AI 要新意图.
		unit["socialUntil"] = maxf(float(unit.get("socialUntil", 0.0)),
			float(unit.get("aiTalkWait", 0.0)) + SPEECH_HOLD_PAD)
		var _waitPartner := str(unit.get("socialPartner", ""))
		if not _waitPartner.is_empty():
			var _waitTarget := NpcPartnerById(unit, _waitPartner)
			if not _waitTarget.is_empty():
				NpcFaceTo(unit, _waitTarget.get("cell", Vector2i(-1, -1)))
		return
	# 等待刚结束的这一拍把挂起的下一句事件投出去, 对方马上就能接话.
	NpcFlushTalkEvent(unit)
	# 情绪调制走速 (连续量), 每拍把 walk.speed 校正为基准乘乘数, 没有情绪层时乘数恒为 1.
	NpcApplyEmotionModulation(unit)
	# 社交对话停顿, 被搭话或被安抚的一方站住并面向对方, 双方都停了才像在交流.
	if NpcSocialFocusTick(unit, delta):
		return
	# 动作最小持续时间, 图里写了 hold 就至少占这么久, 期间不换状态, 避免动作一闪而过.
	unit["aiHold"] = maxf(float(unit.get("aiHold", 0.0)) - delta, 0.0)
	unit["actRepeatLeft"] = maxf(float(unit.get("actRepeatLeft", 0.0)) - delta, 0.0)
	# 取当前动作剩余的最短锁定时间.
	var _holdLeft := float(unit.get("aiHold", 0.0))
	# 按视野档位判断这一拍是否该向 AI 要意图.
	var _ask := NpcShouldAsk(unit, delta)
	# 既要到决策拍又不能处于动作锁定期才真正询问.
	var _asked := _ask and _holdLeft <= 0.0
	# 存放 AI 服务返回的意图字典, 默认空字典.
	var _reply: Dictionary = {}
	if _asked and AIMgr.IsLive():
		# 取 AI 服务实例, 未启用或为空时跳过询问.
		var _service = AIMgr.Instance
		if _service != null and _service.has_method("ChooseIntent"):
			# 把当前 NPC 的 actor 和 ctx 交给服务选择意图.
			var _got = _service.ChooseIntent(NpcActor(unit), NpcCtx(unit))
			if _got is Dictionary:
				_reply = _got
	if _asked:
		# 取回复里的状态名并清理空白.
		var _state := str(_reply.get("state", "")).strip_edges()
		# 存放回复里的动作字典, 默认空字典.
		var _action: Dictionary = {}
		if _reply.get("action") is Dictionary:
			_action = _reply.get("action")
		# 取动作种类: 原样优先匹配驼峰写法, 全小写写法兜底
		var _nextKindRaw := str(_action.get("action", "")).strip_edges()
		var _nextKind := _nextKindRaw if _nextKindRaw in [
			"useObject", "patrolRoute", "guardPoint"] else _nextKindRaw.to_lower()
		if _state.is_empty() or _nextKind.is_empty():
			# AI 没给出状态时回落到随机散步, 同时撤掉生活动作视觉, NPC 恢复普通样子.
			NpcLifeVisualExit(unit)
			NpcAIFallback(unit, delta)
			return
		if _state != str(unit.get("aiState", "")) or _nextKind != str(unit.get("aiKind", "")):
			unit["aiState"] = _state
			unit["aiKind"] = _nextKind
			# 状态切换时清空计时并重置动作缓存, 准备执行新状态.
			unit["aiStateTime"] = 0.0
			unit["aiIdle"] = 0.0
			unit["aiRepath"] = 0.0
			unit["aiAction"] = _action.duplicate(true)
			unit["gotoTarget"] = NpcActionPoint(_action) if _nextKind == "goto" else Vector2i(-1, -1)
			# 记录目标点/巡逻点序列和起始巡逻下标, 供后续动作分支读取.
			unit["aiPoints"] = NpcPoints(_action)
			unit["aiPatrolI"] = 0
			unit["aiPoint"] = NpcPoint(_action)
			unit["aiActLeft"] = 0.0
			unit["talkFired"] = false
			# say 同状态只说一次, 换状态时复位, 由行为图的过渡控制节奏.
			unit["sayFired"] = false
			# 社交动作同状态只触发一次, 挑衅/安抚/破坏都一样, 换状态时复位.
			unit["actFired"] = false
			unit["actRepeatLeft"] = 0.0
			# 动作最短持续时间 (秒), 0 或缺省表示不额外锁定, 交给行为图过渡.
			unit["aiHold"] = maxf(NpcNum(_action.get("hold"), 0.0), 0.0)
			# 读取动作自带的 speed 参数, 缺省按 0 处理.
			var _actionSpeed := NpcNum(_action.get("speed"), 0.0)
			if _actionSpeed <= 0.0:
				_actionSpeed = float(unit.get("walkSpeedBase", 0.0))
			if _actionSpeed > 0.0:
				unit["aiSpeedBase"] = _actionSpeed
			unit["aiRoll"] = world.rng.randf()
			# 生活动作视觉占位, 换状态先撤旧标记和暗化, 新状态是生活动作再挂新的.
			# 通用表演动作按表现 key（anim，缺省取 type）挂字，角色将来用同一个 key 播自己的动画.
			NpcLifeVisualExit(unit)
			var _markKey := _nextKind
			if _nextKind == "perform":
				_markKey = str(_action.get("anim", "")).strip_edges()
				if _markKey.is_empty():
					_markKey = str(_action.get("type", "provoke")).strip_edges()
			if LIFE_ACTION_MARKS.has(_markKey):
				NpcLifeVisualEnter(unit, _markKey)
			# 按动作种类给生活动作设置剩余时长, 每个分支套用对应缺省值.
			match _nextKind:
				"sit":
					unit["aiActLeft"] = NpcDuration(_action, SIT_DURATION)
				"sleep":
					unit["aiActLeft"] = NpcDuration(_action, SLEEP_DURATION)
				# 工作/吃饭/用物件等分支继续给 aiActLeft 赋值.
				"work":
					unit["aiActLeft"] = NpcDuration(_action, WORK_DURATION)
				"eat":
					unit["aiActLeft"] = NpcDuration(_action, EAT_DURATION)
				"useObject":
					unit["aiActLeft"] = NpcDuration(_action, OBJECT_DURATION)
	# 累计当前状态已持续时间, 重寻路冷却中先跳过执行.
	unit["aiStateTime"] = float(unit.get("aiStateTime", 0.0)) + delta
	if float(unit.get("aiRepath", 0.0)) > 0.0:
		return
	# 取当前动作字典, 后续执行分支都从它读参数.
	var _current: Dictionary = unit.get("aiAction", {})
	# 执行段每拍都跑, 包括远档没问意图的帧, kind 取 unit 里存的上一拍动作种类.
	# asked 帧状态换新时上面已同步写回, 两条路径在这一点上保持一致.
	var _kind := str(unit.get("aiKind", ""))
	match _kind:
		"wander":
			if float(unit.get("aiIdle", 0.0)) > 0.0:
				return
			# 计算本次闲逛半径, 含动作配置和怒气加成.
			var _radius := NpcWanderRadius(unit, _current)
			# 按锚点和半径挑一个闲逛目标格.
			var _target := NpcPickTarget(unit, _radius, str(_current.get("anchor", "home")))
			if not NpcWalkTo(unit, _target):
				unit["aiRepath"] = WALK_LOGIC.RETRY_SECONDS
		"goto":
			# 取 goto 动作的目标格, 没有则视为无效.
			var _point: Vector2i = unit.get("gotoTarget", Vector2i(-1, -1))
			if _point.x < 0:
				return
			# 取到达判定距离, 进入该距离就认为走到了.
			var _arrive := maxf(NpcNum(_current.get("arrive"), 1.0), 0.0)
			if Vector2(_point - unit["cell"]).length() <= _arrive:
				return
			if not NpcWalkTo(unit, _point):
				unit["aiRepath"] = 0.6
		"home":
			# 取 NPC 的家也就是出生格.
			var _home: Vector2i = unit["home"]
			# 已经在家就站住, 不在家就寻路回家.
			if unit["cell"] == _home:
				return
			if not NpcWalkTo(unit, _home):
				unit["aiRepath"] = 0.6
		# 移动类动作分派给跟随/巡逻/守卫/转向处理.
		"follow":
			TickNpcFollow(unit)
		"patrolRoute":
			TickNpcPatrol(unit)
		"guardPoint":
			TickNpcGuard(unit)
		"face":
			TickNpcFace(unit)
		# 生活动作按各自缺省时长计时, 每拍推进剩余时间.
		"sit":
			TickNpcTimed(unit, SIT_DURATION)
		"sleep":
			TickNpcTimed(unit, SLEEP_DURATION)
		# 坐/睡/工作等生活动作走定时执行, 到点重新计时.
		"work":
			TickNpcTimed(unit, WORK_DURATION)
		"eat":
			TickNpcTimed(unit, EAT_DURATION)
		"useObject":
			TickNpcTimed(unit, OBJECT_DURATION)
		# 交谈/说话/社交动作分派给各自子函数, 参数由子函数读取.
		"talk":
			TickNpcTalk(unit)
		"say":
			TickNpcSay(unit)
		"provoke":
			TickNpcProvoke(unit)
		# 挑衅/安抚等社交动作各自靠近目标并触发情绪事件.
		"soothe":
			TickNpcSoothe(unit)
		# 通用表演动作：type 决定目标筛选与默认情绪包，anim 决定表现 key。
		"perform":
			TickNpcPerform(unit)
		"vandalize":
			TickNpcVandalize(unit)
		"hide":
			TickNpcHide(unit)
		_:
			# wait 或未登记动作, 站住不动, 正在迈的那一步由控制器走完.
			pass


# -------- LOD 决策节拍 --------

# 近档每拍都问, 间隔为 0, 远档按 far 决策间隔问.
func NpcShouldAsk(unit: Dictionary, delta: float) -> bool:
	# 社交停顿刚结束的这一拍强制问意图, 不等远档节拍, 避免先迈步把对话事件晾到过期
	if bool(unit.get("aiAskNow", false)):
		unit["aiAskNow"] = false
		unit["aiAskAcc"] = 0.0
		return true
	# 取当前视野档位的决策间隔, 0 表示每拍都问.
	var _interval := NpcDecisionInterval(unit)
	if _interval <= 0.0:
		return true
	unit["aiAskAcc"] = float(unit.get("aiAskAcc", 0.0)) + delta
	if float(unit["aiAskAcc"]) < _interval:
		return false
	unit["aiAskAcc"] = 0.0
	return true


# 取当前视野档位对应的决策间隔 (秒).
func NpcDecisionInterval(unit: Dictionary) -> float:
	# 先判定当前是否处于近档视野.
	var _near := NpcViewNear(unit)
	if not bool(lod.get("enabled", LOD_ENABLED_DEFAULT)):
		return 0.0
	if _near:
		return maxf(float(lod.get("nearDecisionInterval", LOD_NEAR_INTERVAL_DEFAULT)), 0.0)
	return maxf(float(lod.get("farDecisionInterval", LOD_FAR_INTERVAL_DEFAULT)), 0.0)


# 取视野档位, 0 表示近档 (视野内或滞回内), 1 表示远档.
func NpcViewNear(unit: Dictionary) -> bool:
	# 取世界接口的视野档位回调.
	var _raw: Variant = world.get("ViewTier") if world != null else null
	if not (_raw is Callable) or not (_raw as Callable).is_valid():
		return true
	# 用当前格和上拍近档状态查询档位, 0 为近档.
	var _tier := int((_raw as Callable).call(unit.get("cell", Vector2i(-1, -1)),
		bool(unit.get("aiViewNear", false))))
	unit["aiViewNear"] = _tier == 0
	return _tier == 0


# -------- 情绪调制（连续量） --------

# 把情绪值从 0 到 100 映射到 0 到 1, AIMgr 没装或没有情绪层或没有该情绪时返回 0, 乘数恒为 1.
func EmotionNorm(actor: Dictionary, name: String) -> float:
	if not AIMgr.IsLive():
		return 0.0
	# 取该 actor 的全部情绪值字典.
	var _values: Dictionary = AIMgr.Instance.EmotionValues(actor)
	return clampf(float(_values.get(name, 0.0)) / 100.0, 0.0, 1.0)


# 情绪调制走速乘数, 基础 1 加怒气加成再减惧怕减成, 下限常量防止结果为负.
func EmotionSpeedMult(actor: Dictionary) -> float:
	# 取情绪调制配置字典.
	var _mod: Dictionary = lod.get("modulation", {})
	# 从基础 1 开始叠加怒气和惧怕的走速影响.
	var _mult := 1.0 \
		+ EmotionNorm(actor, "angry") * float(_mod.get("angerSpeedBonus", MOD_ANGER_SPEED_DEFAULT)) \
		+ EmotionNorm(actor, "fear") * float(_mod.get("fearSpeedBonus", MOD_FEAR_SPEED_DEFAULT))
	return maxf(_mult, EMOTION_SPEED_FLOOR)


# 情绪调制走速, 把 unit 的 walk 档速度设为基准乘乘数, model 是引用, 写回后下一脚起步就生效.
func NpcApplyEmotionModulation(unit: Dictionary) -> void:
	# 取单位模型字典, 速度写在里面的 walk 档.
	var _model: Dictionary = unit.get("model", {})
	# 动作 speed 优先, 进入状态时记到 aiSpeedBase, 没写动作 speed 才用单位基准速度.
	var _base := float(unit.get("aiSpeedBase", unit.get("walkSpeedBase", 0.0)))
	if _model.is_empty() or _base <= 0.0:
		return
	# 取按移动模式分组的配置.
	var _byMode: Dictionary = _model.get("byMode", {})
	# 取地面移动配置.
	var _ground: Dictionary = _byMode.get("ground", {})
	# 取地面模式的档位表.
	var _tiers: Dictionary = _ground.get("tiers", {})
	# 取行走档位的速度配置.
	var _walk: Dictionary = _tiers.get("walk", {})
	if _walk.is_empty():
		return
	_walk["speed"] = _base * EmotionSpeedMult(NpcActor(unit))


# 计算闲逛半径, 动作 radius 缺省为 3, 再加怒气带来的半径加成.
func NpcWanderRadius(unit: Dictionary, action: Dictionary) -> int:
	# 取情绪调制配置字典.
	var _mod: Dictionary = lod.get("modulation", {})
	# 读取动作半径并取整, 至少为 1.
	var _radius := maxi(int(round(NpcNum(action.get("radius"), 3.0))), 1)
	_radius += int(roundf(EmotionNorm(NpcActor(unit), "angry")
		* float(_mod.get("angerWanderRadiusBonus", MOD_ANGER_RADIUS_DEFAULT))))
	return maxi(_radius, 1)


# -------- 感知 fear 事件源 --------
# attacked 事件表示目睹威胁, 英雄格走进 perceiveRadiusCells 且未冷却时发一次.
# 英雄离开半径加感知复位外扩格数后才复位可再发, 目睹开战走 perceiveBattle.
# 由 WorldView 的开战回调排班, AIMgr 没装时空转, 无事发生.

# 世界 1Hz 拍调用, 由 WorldView 的 NPC 感知回调排班, 负责英雄接近的边缘检测.
func TickPerception(unit: Dictionary) -> void:
	if not AIMgr.IsLive():
		return
	# 取英雄当前所在格.
	var _hero := HeroCell()
	# 取 NPC 当前所在格.
	var _cell: Vector2i = unit.get("cell", Vector2i(-1, -1))
	if _hero.x < 0 or _cell.x < 0:
		return
	# 取感知半径配置.
	var _radius := float(lod.get("perceiveRadiusCells", PERCEIVE_RADIUS_DEFAULT))
	# 计算英雄与 NPC 的欧氏格距离.
	var _dist := Vector2(_hero - _cell).length()
	if bool(unit.get("percepArmed", true)) and _dist <= _radius:
		# 进入感知半径, 发一次 attacked, 冷却到英雄退出半径外两格为止.
		unit["percepArmed"] = false
		AIMgr.Instance.ApplyEmotionEvent(NpcActor(unit), "attacked")
		return
	if _dist > _radius + float(PERCEIVE_EDGE_CELLS):
		unit["percepArmed"] = true


# 目睹开战, 开战位置在感知半径内时同样发一次 attacked, 战斗必在英雄身边开打.
func PerceiveBattle(unit: Dictionary, atCell: Vector2i) -> void:
	if not AIMgr.IsLive():
		return
	# 取 NPC 当前所在格.
	var _cell: Vector2i = unit.get("cell", Vector2i(-1, -1))
	if atCell.x < 0 or _cell.x < 0:
		return
	if Vector2(atCell - _cell).length() > float(lod.get("perceiveRadiusCells", PERCEIVE_RADIUS_DEFAULT)):
		return
	AIMgr.Instance.ApplyEmotionEvent(NpcActor(unit), "attacked")


# 没有 AI 结果时的旧行为, 计时到就在出生格 3 格内挑一格走, 保证 NPC 照样活着.
func NpcAIFallback(unit: Dictionary, delta: float) -> void:
	unit["timer"] = float(unit.get("timer", 0.0)) - delta
	if float(unit["timer"]) > 0.0:
		return
	# 在出生格附近挑一个随机目标格.
	var _target := NpcPickTarget(unit)
	if not NpcWalkTo(unit, _target):
		unit["timer"] = world.rng.randf_range(1.2, 2.6)


# 让控制器走一条到目标格的路, 路被挡或目标无效时返回 false.
func NpcWalkTo(unit: Dictionary, target: Vector2i) -> bool:
	if target.x < 0:
		return false
	# 取 NPC 的移动控制器.
	var _control = unit["control"]
	# 取 NPC 的角色节点, 寻路需要它的当前位置.
	var _token := unit["token"] as Control
	if _control == null or _token == null or _control.IsMoving():
		return false
	if world == null or not world.path.is_valid() or not world.occupied.is_valid():
		return false
	# 向世界接口请求从当前格到目标格的路径.
	var _path: Array = world.path.call(unit["cell"], target)
	if _path.size() < 2:
		return false
	# 逐个检查路径上的格子是否被占用.
	for _rawCell in _path:
		# 把路径点转成格子坐标.
		var _step: Vector2i = _rawCell
		if _step != unit["cell"] and OccupiedAt(_step):
			return false
	_control.RequestMove(_path, _token.position)
	unit["timer"] = 0.0
	return true


# 组装日常 AI 的 actor, uid 带世界实例前缀, 行为树进度按 uid 记账, 拆件前后必须是同一个 uid.
func NpcActor(unit: Dictionary) -> Dictionary:
	# 取 NPC 对应的物件数据.
	var _obj: Dictionary = unit.get("obj", {})
	return {
		# 组装 actor 字段, uid 由世界实例前缀和 NPC id 拼成.
		"uid": "npc:%d:%s" % [world.ViewId, str(_obj.get("id", ""))],
		"name": str(_obj.get("name", "npc")),
		"side": "neutral",
		"ai": str(unit.get("ai", "")),
		"personality": str((unit.get("row", {}) as Dictionary).get("personality", "default")),
		"hp": 1.0,
		"maxHp": 1.0,
	}


# 组装日常 AI 的 ctx, 距离按格计算欧氏距离, 时钟取顶部时钟, dialogue 记录是否正在对话.
func NpcCtx(unit: Dictionary) -> Dictionary:
	# 取 NPC 当前格, 缺失时暂用英雄格.
	var _cell: Vector2i = unit.get("cell", HeroCell())
	# 取英雄当前所在格.
	var _hero := HeroCell()
	# 取当前地图尺寸.
	var _size := MapSize()
	# 初始化英雄到 NPC 的距离, 默认无限远.
	var _actorDist := 9999.0
	if WORLD_LOGIC.InBounds(_hero, _size.x, _size.y) and _cell.x >= 0:
		_actorDist = Vector2(_hero - _cell).length()
	# 取 NPC 的家.
	var _home: Vector2i = unit.get("home", _cell)
	# 初始化 NPC 到家的距离.
	var _homeDist := 9999.0
	if _home.x >= 0 and _cell.x >= 0:
		_homeDist = Vector2(_home - _cell).length()
	# 取 goto 目标点, 没有则视为无效.
	var _point: Vector2i = unit.get("gotoTarget", Vector2i(-1, -1))
	# 初始化 NPC 到目标点的距离.
	var _pointDist := 9999.0
	if _point.x >= 0 and _cell.x >= 0:
		_pointDist = Vector2(_point - _cell).length()
	# 社交距离, 最近的其他 NPC / 最近一个正在发怒的 NPC / 最近的可破坏物.
	# 全部来自视图接口的近邻快照, 隐藏中的 NPC 不返回, 缺失时按无限远处理.
	var _npcDist := 9999.0
	# 初始化最近发怒 NPC 的距离.
	var _npcAngryDist := 9999.0
	# 按 NPC 表区分的目标距离表, 行为树用 npcNear 按 key 找指定 NPC, 不再只能取最近.
	var _npcDists := {}
	# 初始化按变体区分的发怒 NPC 距离表.
	var _npcAngryDists := {}
	# 取自己的 id, 扫描时要跳过自己.
	var _selfId := str((unit.get("obj", {}) as Dictionary).get("id", ""))
	if _cell.x >= 0:
		# 遍历社交扫描范围内的其他 NPC.
		for _entry in ScanNpcs(unit):
			if str(_entry.get("id", "")) == _selfId:
				continue
			# 取该 NPC 与自己的距离.
			var _entryDist := float(_entry.get("dist", 9999.0))
			_npcDist = minf(_npcDist, _entryDist)
			# 取该 NPC 的变体名.
			var _variant := str(_entry.get("variant", "")).strip_edges()
			if not _variant.is_empty():
				_npcDists[_variant] = minf(float(_npcDists.get(_variant, 9999.0)), _entryDist)
			if bool(_entry.get("angry", false)):
				_npcAngryDist = minf(_npcAngryDist, _entryDist)
				if not _variant.is_empty():
					_npcAngryDists[_variant] = minf(
						float(_npcAngryDists.get(_variant, 9999.0)), _entryDist)
	# 初始化最近可破坏物的距离.
	var _propDist := 9999.0
	if _cell.x >= 0:
		# 遍历社交扫描范围内的可破坏物.
		for _entry in ScanProps(unit):
			_propDist = minf(_propDist, float(_entry.get("dist", 9999.0)))
	# 初始化当前小时为正午.
	var _hour := 12.0
	# 初始化昼夜状态为白天.
	var _isDay := true
	# 世界接口没接好时按正午和白天兜底, 和拆件前的缺省行为一致.
	if world.NowHour.is_valid():
		_hour = float(world.NowHour.call())
	if world.IsDay.is_valid():
		_isDay = bool(world.IsDay.call())
	# 汇总距离/时间/环境和任务状态, 组装成 ctx 字典返回.
	return {
		"round": 0,
		"actorDist": _actorDist,
		"homeDist": _homeDist,
		"pointDist": _pointDist,
		"npcDist": _npcDist,
		# 填入各类距离字段, 包括英雄/家/目标点/其他 NPC 与可破坏物.
		"npcAngryDist": _npcAngryDist,
		"npcDists": _npcDists,
		"npcAngryDists": _npcAngryDists,
		"propDist": _propDist,
		"stateTime": float(unit.get("aiStateTime", 0.0)),
		# 当前对外状态名的只读镜像, 纯守卫树用它区分当前阶段和阶段持续时间.
		"selfState": str(unit.get("aiState", "")),
		"hour": _hour,
		"isDay": _isDay,
		"roll": float(unit.get("aiRoll", 0.0)),
		# 填入金币/背包/任务/对话/天气等状态, 供行为树判断.
		"gold": NpcGold(),
		"items": CtxItems(),
		"quests": CtxQuests(),
		"dialogue": bool(unit.get("aiPaused", false)),
		"inRain": bool(world.InRain.call(_cell)) if world != null and world.InRain.is_valid() else false,
		"enemies": [],
		"allies": [],
		"data": null,
	}


# 从动作字典读取目标格坐标, x 和 y 缺省时返回负一格.
func NpcActionPoint(action: Dictionary) -> Vector2i:
	# 取动作字典里的 x 坐标原值.
	var _rawX: Variant = action.get("x", null)
	# 取动作字典里的 y 坐标原值.
	var _rawY: Variant = action.get("y", null)
	if (_rawX is int or _rawX is float) and (_rawY is int or _rawY is float):
		return Vector2i(roundi(float(_rawX)), roundi(float(_rawY)))
	return Vector2i(-1, -1)


# 读取 ctx.gold, 经世界接口取金币数, 由视图灌入 DataMgr 的金币.
func NpcGold() -> int:
	if world == null or not world.gold.is_valid():
		return 0
	return int(world.gold.call())


# 读取数值参数, 数字原样返回, 两元素数组按区间随机, 其他情况用 fallback.
func NpcNum(raw: Variant, fallback: float) -> float:
	if raw is int or raw is float:
		return float(raw)
	if raw is Array and (raw as Array).size() >= 2:
		return world.rng.randf_range(float((raw as Array)[0]), float((raw as Array)[1]))
	return fallback


# 计算闲逛停留时长, 读动作 pause 参数, 支持区间或数字, 缺省 1.2 到 3.2 秒.
func NpcPauseOf(unit: Dictionary) -> float:
	# 取当前动作字典.
	var _action: Dictionary = unit.get("aiAction", {})
	return WALK_LOGIC.PauseSeconds(world.rng, _action, WALK_LOGIC.WANDER_PAUSE_DEFAULT, 0.1)


# 多点巡逻, 按点列循环走, 每到一个点歇 wait 秒再前往下一个点.
func TickNpcPatrol(unit: Dictionary) -> void:
	# 取巡逻点列表.
	var _points: Array = unit.get("aiPoints", [])
	if _points.is_empty():
		return
	if float(unit.get("aiIdle", 0.0)) > 0.0:
		return
	# 取当前巡逻点下标并夹在有效范围内.
	var _index := clampi(int(unit.get("aiPatrolI", 0)), 0, _points.size() - 1)
	# 取当前要去的巡逻点.
	var _target: Vector2i = _points[_index]
	if Vector2(_target - unit["cell"]).length() <= 1.0:
		# 取当前动作字典, 用来读 wait 参数.
		var _action: Dictionary = unit.get("aiAction", {})
		unit["aiIdle"] = NpcRange(_action.get("wait", null), Vector2(1.0, 3.0))
		unit["aiPatrolI"] = (_index + 1) % _points.size()
		return
	if not NpcWalkTo(unit, _target):
		unit["aiRepath"] = 0.6


# 驻点守卫, 先走到点位站住, 英雄进入警戒半径时转身面向英雄.
func TickNpcGuard(unit: Dictionary) -> void:
	# 取驻守点位, 没有则视为无效.
	var _point: Vector2i = unit.get("aiPoint", Vector2i(-1, -1))
	if _point.x < 0:
		return
	if Vector2(_point - unit["cell"]).length() > 1.0:
		if not NpcWalkTo(unit, _point):
			unit["aiRepath"] = 0.6
		return
	# 取英雄当前所在格.
	var _hero := HeroCell()
	# 取当前动作字典.
	var _action: Dictionary = unit.get("aiAction", {})
	# 取警戒半径, 缺省为 6 格.
	var _alert := NpcNum(_action.get("alert"), 6.0)
	if _hero.x >= 0 and Vector2(_hero - _point).length() <= _alert:
		NpcFaceTo(unit, _hero)


# 转向, target 为 actor 或没有指定点时面向英雄, 否则面向指定点.
func TickNpcFace(unit: Dictionary) -> void:
	# 取当前动作字典.
	var _action: Dictionary = unit.get("aiAction", {})
	# 取转向目标点, 没有则视为无效.
	var _target: Vector2i = unit.get("aiPoint", Vector2i(-1, -1))
	if str(_action.get("target", "actor")) == "actor" or _target.x < 0:
		_target = HeroCell()
	if _target.x >= 0:
		NpcFaceTo(unit, _target)


# 跟随, 朝英雄走到 stop 距离内, 移动失败时按 repath 间隔重试.
func TickNpcFollow(unit: Dictionary) -> void:
	# 取英雄当前所在格.
	var _hero := HeroCell()
	if _hero.x < 0:
		return
	# 取当前动作字典.
	var _action: Dictionary = unit.get("aiAction", {})
	# 取停止跟随的距离, 缺省为 2 格.
	var _stop := maxf(NpcNum(_action.get("stop"), 2.0), 0.0)
	# 取 NPC 当前所在格.
	var _cell: Vector2i = unit.get("cell", _hero)
	if Vector2(_hero - _cell).length() <= _stop:
		return
	# 取移动控制器, 正在移动时先跳过.
	var _control = unit.get("control")
	if _control == null or _control.IsMoving():
		return
	if float(unit.get("aiRepath", 0.0)) > 0.0:
		return
	NpcApproach(unit, _hero, maxf(_stop, 0.5), 3)
	if not _control.IsMoving():
		unit["aiRepath"] = maxf(NpcNum(_action.get("repath"), 0.5), 0.05)


# 定时生活动作 (坐/睡/工作/吃/用物件), 可选点位先走过去, 站住计时, 计时到重来一轮.
func TickNpcTimed(unit: Dictionary, fallback: Vector2) -> void:
	# 取生活动作的点位, 没有则原地做.
	var _point: Vector2i = unit.get("aiPoint", Vector2i(-1, -1))
	if _point.x >= 0 and Vector2(_point - unit["cell"]).length() > 1.0:
		if not NpcWalkTo(unit, _point):
			unit["aiRepath"] = 0.6
		return
	if float(unit.get("aiActLeft", 0.0)) <= 0.0:
		# 取当前动作字典, 用来读 duration 参数.
		var _action: Dictionary = unit.get("aiAction", {})
		unit["aiActLeft"] = NpcDuration(_action, fallback)


# -------- 生活动作视觉占位
# sit/sleep/work/eat/useObject 的逻辑已经通了，这里补上能确定的状态。
# 反馈, 即头顶动作字加睡觉调暗, 都是静态视觉状态, 不伪造动画. 真坐姿和睡姿贴图待美术,
# 美术到位后删掉这两个函数换动画驱动即可, 文字和颜色是占位参数, 集中在此可调.

# 进入生活动作, 头顶挂动作字 Label, 睡觉时额外调暗贴图.
func NpcLifeVisualEnter(unit: Dictionary, kind: String) -> void:
	NpcLifeVisualExit(unit)
	# 取角色节点, 动作字挂在它上面.
	var _token := unit.get("token") as Control
	if _token == null:
		return
	# 查该动作对应的头顶动作字.
	var _markText := str(LIFE_ACTION_MARKS.get(kind, ""))
	if not _markText.is_empty():
		# 新建头顶动作字标签.
		var _mark := Label.new()
		_mark.name = "LifeActionMark"
		_mark.text = _markText
		_mark.add_theme_font_size_override("font_size", 12)
		_mark.add_theme_color_override("font_color", Color(1.0, 0.92, 0.6))
		_mark.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
		_mark.add_theme_constant_override("outline_size", 3)
		# 设置动作字位置/描边和鼠标穿透, 再挂到角色节点上.
		_mark.position = Vector2(world.HeroSize.x * 0.5 - 12.0, -26.0)
		_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_token.add_child(_mark)
		unit["lifeMark"] = _mark
	if kind == "sleep":
		# 取角色贴图节点, 睡觉时用来调暗.
		var _sprite := unit.get("sprite") as TextureRect
		if _sprite != null:
			_sprite.modulate = LIFE_SLEEP_DIM
			unit["lifeDimmed"] = true


# 离开生活动作, 清掉动作字并恢复贴图明暗.
func NpcLifeVisualExit(unit: Dictionary) -> void:
	# 躲藏视觉与生活动作共用同一个离开状态出口, 状态切走或回落兜底都要显形.
	NpcHiddenExit(unit)
	# 取之前挂上的动作字标签.
	var _mark := unit.get("lifeMark")
	if _mark != null and is_instance_valid(_mark):
		_mark.queue_free()
	unit.erase("lifeMark")
	if bool(unit.get("lifeDimmed", false)):
		# 取角色贴图节点, 用来恢复明暗.
		var _sprite := unit.get("sprite") as TextureRect
		if _sprite != null:
			_sprite.modulate = Color(1.0, 1.0, 1.0)
	unit.erase("lifeDimmed")


# 交谈, 英雄进入 dist 距离内时发一次 NPC 交谈请求事件.
func TickNpcTalk(unit: Dictionary) -> void:
	# 取英雄当前所在格.
	var _hero := HeroCell()
	if _hero.x < 0:
		return
	# 取当前动作字典.
	var _action: Dictionary = unit.get("aiAction", {})
	# 取触发交谈的距离, 缺省为 2 格.
	var _dist := NpcNum(_action.get("dist"), 2.0)
	if Vector2(_hero - unit["cell"]).length() > _dist:
		return
	NpcFaceTo(unit, _hero)
	if bool(unit.get("talkFired", false)):
		return
	# 取 NPC 对应的表行.
	var _row: Dictionary = unit.get("row", {})
	# 取 NPC 对应的物件数据.
	var _obj: Dictionary = unit.get("obj", {})
	# 取表行里配置的对话 id.
	var _dialogue := str(_row.get("dialogue", ""))
	if _row.is_empty() or _dialogue.is_empty():
		return
	unit["talkFired"] = true
	# 世界接口原则, 发布统一走视图闭包, 内核只经视图碰外部.
	# 世界接口没接时（测试用的假世界）直接跳过，talkFired 已经置位就不再发。
	if world == null or not world.talk.is_valid():
		return
	world.talk.call({
		"npcId": str(_obj.get("variant", "")),
		"dialogue": _dialogue,
		# 把 NPC 编号/对话 id/任务/名字/立绘等数据交给视图弹对话.
		"ai": str(_row.get("ai", "")),
		"quest": str(_row.get("quest", "")),
		"name": str(_row.get("name", _obj.get("name", "路人"))),
		"portrait": str(_row.get("portrait", "")),
		"object": _obj,
	})


# -------- 说一句 --------
# AI 动作字典只带 line 和 target 两个 ID, 取词/泡泡/聊天框全走视图接口 SayLine.
# 回应时 target 留空表示用当前 pending 事件的来源, 独白不投递也不产生回应事件.

# say 执行分支, 切到新状态时只说一次, 同状态不重复刷屏.
func TickNpcSay(unit: Dictionary) -> void:
	if bool(unit.get("sayFired", false)):
		return
	# 取当前动作字典.
	var _action: Dictionary = unit.get("aiAction", {})
	# 取动作里配置的台词 id 并清理空白.
	var _lineId := str(_action.get("line", "")).strip_edges()
	if _lineId.is_empty():
		return
	if world == null or not world.SayLine.is_valid():
		return
	unit["sayFired"] = true
	# 取说话者自己的 NPC id.
	var _speakerId := str((unit.get("obj", {}) as Dictionary).get("id", ""))
	# 取目标, 动作指定优先, 留空则回当前 pending 事件的来源, 都没有就是独白.
	var _targetId := str(_action.get("target", "")).strip_edges()
	if _targetId.is_empty() and AIMgr.IsLive() and AIMgr.Instance.has_method("PendingEventSource"):
		# 回应时目标取当前待处理事件的来源, 由 uid 映射到 NPC id, 没有来源就是独白.
		var _sourceUid := str(AIMgr.Instance.PendingEventSource(NpcActor(unit))).strip_edges()
		if not _sourceUid.is_empty() and world.NpcIdOfUid.is_valid():
			_targetId = str(world.NpcIdOfUid.call(_sourceUid)).strip_edges()
	# 显示一行, 视图按 ID 取词, 同时面向目标.
	if not _targetId.is_empty():
		# 在近邻快照里查找目标 NPC.
		var _target := NpcPartnerById(unit, _targetId)
		if not _target.is_empty():
			NpcFaceTo(unit, _target.get("cell", Vector2i(-1, -1)))
	# 存放视图返回的台词元数据.
	var _meta: Dictionary = {}
	# 请视图显示这一行台词并取回元数据.
	var _raw: Variant = world.SayLine.call(_speakerId, _lineId, _targetId)
	if _raw is Dictionary:
		_meta = _raw
	# 说出话后消费掉自己那件待处理事件, 回应完成后不再重复触发.
	if AIMgr.IsLive() and AIMgr.Instance.has_method("ConsumeEvent"):
		AIMgr.Instance.ConsumeEvent(NpcActor(unit))
	var _seconds := float(_meta.get("seconds", 3.2))
	# 不管后面还有没有下一句, 这一句气泡显示期间双方都站住.
	NpcHoldSpeech(unit, _targetId, _seconds)
	# 这一行期待回应且有明确目标时, 等这句气泡念完再把行 ID 作为下一轮事件发给对方.
	if bool(_meta.get("expectsResponse", false)) and not _targetId.is_empty():
		unit["aiTalkWait"] = maxf(_seconds, 0.5) + SPEECH_GAP_DEFAULT
		unit["aiTalkEvent"] = {"target": _targetId,
			"event": str(_meta.get("lineId", _lineId)), "expects": true}


# -------- 社交动作 --------
# 全部是通用能力, 谁是地痞/谁安抚谁/躲去哪都由行为图加数据决定.
# 这里只负责找最近目标, 走到位, 再发一条情绪事件, 跨 NPC 情绪一律走
# 情绪事件主题, 即 EmotionEvent 接口, 执行器不直接调别人的情绪层.

# 说话停顿: 气泡显示期间加呼吸间隔, 说话人与听话人都站住面向对方.
func NpcHoldSpeech(unit: Dictionary, targetId: String, seconds: float) -> void:
	var _hold := maxf(seconds, 0.5) + SPEECH_GAP_DEFAULT + SPEECH_HOLD_PAD
	unit["socialUntil"] = maxf(float(unit.get("socialUntil", 0.0)), _hold)
	if targetId.is_empty():
		return
	if world != null and world.HoldDialogue.is_valid():
		var _selfId := str((unit.get("obj", {}) as Dictionary).get("id", ""))
		world.HoldDialogue.call(targetId, _hold, _selfId)


# 投递下一句对话事件: 等上一句气泡念完再加呼吸间隔, 双方站定不抢话.
func NpcDeliverLine(unit: Dictionary, targetId: String, eventId: String,
		expects: bool, seconds: float) -> void:
	if targetId.is_empty() or eventId.is_empty():
		return
	# 上一句气泡念完后再加一段呼吸间隔, 两边都不在这段时间里开口.
	var _delay := maxf(seconds, 0.5) + SPEECH_GAP_DEFAULT
	NpcHoldSpeech(unit, targetId, seconds)
	unit["aiTalkWait"] = _delay
	# 挂起的事件等气泡念完再投递, 参数记在单位上, 不依赖外部时钟.
	unit["aiTalkEvent"] = {"target": targetId, "event": eventId, "expects": expects}


# 补发挂起的下一句事件, 由 TickNpcAI 在等待结束时调用.
func NpcFlushTalkEvent(unit: Dictionary) -> void:
	var _raw: Variant = unit.get("aiTalkEvent", null)
	if not (_raw is Dictionary):
		return
	var _event: Dictionary = _raw
	unit.erase("aiTalkEvent")
	if not bool(_event.get("expects", true)):
		return
	if world == null or not world.ActorOfNpc.is_valid() or not world.DeliverEvent.is_valid():
		return
	var _targetActor: Dictionary = world.ActorOfNpc.call(str(_event.get("target", "")))
	if _targetActor.is_empty():
		return
	world.DeliverEvent.call(_targetActor, str(_event.get("event", "")),
		NpcActor(unit), true)


# 取视图接口的近邻快照, 只含 NPC.
func ScanNpcs(unit: Dictionary) -> Array:
	if world == null or not world.NpcScan.is_valid():
		return []
	# 取扫描中心格, 没有则直接返回空列表.
	var _cell: Vector2i = unit.get("cell", Vector2i(-1, -1))
	if _cell.x < 0:
		return []
	# 取社交近邻扫描半径.
	var _radius := float(lod.get("npcSocialScanRadius", SOCIAL_SCAN_RADIUS))
	# 向世界接口查询该范围内的 NPC 快照.
	var _raw: Variant = world.NpcScan.call(_cell, _radius)
	return _raw if _raw is Array else []


# 取视图接口的近邻快照, 只含可破坏物, type 为 prop.
func ScanProps(unit: Dictionary) -> Array:
	if world == null or not world.PropScan.is_valid():
		return []
	# 取扫描中心格, 没有则直接返回空列表.
	var _cell: Vector2i = unit.get("cell", Vector2i(-1, -1))
	if _cell.x < 0:
		return []
	# 取社交近邻扫描半径.
	var _radius := float(lod.get("npcSocialScanRadius", SOCIAL_SCAN_RADIUS))
	# 向世界接口查询该范围内的可破坏物快照.
	var _raw: Variant = world.PropScan.call(_cell, _radius)
	return _raw if _raw is Array else []


# 找半径内最近的其他 NPC, 可按发怒状态和指定变体过滤.
func NearestNpc(unit: Dictionary, angryOnly: bool, radius: float,
		targetKey := "") -> Dictionary:
	# 取自己的 id, 扫描时要跳过自己.
	var _selfId := str((unit.get("obj", {}) as Dictionary).get("id", ""))
	# 记录当前找到的最近 NPC.
	var _best: Dictionary = {}
	# 记录当前最近距离, 初始为无穷大.
	var _bestDist := INF
	# 遍历近邻快照里的 NPC 条目.
	for _raw in ScanNpcs(unit):
		if not (_raw is Dictionary):
			continue
		# 把条目转成字典方便读取.
		var _entry: Dictionary = _raw
		if str(_entry.get("id", "")) == _selfId:
			continue
		if not targetKey.is_empty() and str(_entry.get("variant", "")) != targetKey:
			continue
		if angryOnly and not bool(_entry.get("angry", false)):
			continue
		# 取该候选与自己的距离.
		var _dist := float(_entry.get("dist", INF))
		if _dist > radius:
			continue
		if _dist < _bestDist:
			_bestDist = _dist
			_best = _entry
	return _best


# 找半径内最近的可破坏物, type 为 prop.
func NearestProp(unit: Dictionary, radius: float) -> Dictionary:
	# 记录当前找到的最近可破坏物.
	var _best: Dictionary = {}
	# 记录当前最近距离, 初始为无穷大.
	var _bestDist := INF
	# 遍历近邻快照里的可破坏物条目.
	for _raw in ScanProps(unit):
		if not (_raw is Dictionary):
			continue
		# 把条目转成字典方便读取.
		var _entry: Dictionary = _raw
		# 取该候选与自己的距离.
		var _dist := float(_entry.get("dist", INF))
		if _dist > radius:
			continue
		if _dist < _bestDist:
			_bestDist = _dist
			_best = _entry
	return _best


# 走到目标格的 reach 距离内, 先找目标周围可用落脚格再寻路.
func NpcApproach(unit: Dictionary, target: Vector2i, reach: float, ringMax: int = 2) -> bool:
	# 取 NPC 当前所在格.
	var _cell: Vector2i = unit.get("cell", Vector2i(-1, -1))
	if target.x < 0 or _cell.x < 0:
		return false
	if Vector2(target - _cell).length() <= reach:
		return true
	# 取移动控制器, 正在移动时先返回.
	var _control = unit.get("control")
	if _control == null or _control.IsMoving():
		return false
	# 取地图尺寸, 用来过滤越界格.
	var _size := MapSize()
	# 记录找到的最佳落脚格.
	var _bestCell := Vector2i(-1, -1)
	# 记录最佳落脚格到 NPC 的距离.
	var _bestDist := INF
	# 从目标周围第一圈开始逐圈向外找落脚格.
	for _ring in range(1, ringMax + 1):
		# 遍历当前圈的横向偏移.
		for _dx in range(-_ring, _ring + 1):
			# 遍历当前圈的纵向偏移.
			for _dy in range(-_ring, _ring + 1):
				if maxi(absi(_dx), absi(_dy)) != _ring:
					continue
				# 拼出候选落脚格坐标.
				var _candidate := target + Vector2i(_dx, _dy)
				if not WORLD_LOGIC.InBounds(_candidate, _size.x, _size.y):
					continue
				if _candidate == _cell or SolidAt(_candidate) or OccupiedAt(_candidate):
					continue
				# 计算候选格到 NPC 当前格的距离.
				var _candidateDist := Vector2(_candidate - _cell).length()
				if _candidateDist < _bestDist:
					_bestDist = _candidateDist
					_bestCell = _candidate
		# 找到本圈可用落脚格就停止外扩, 最后交给寻路走过去.
		if _bestCell.x >= 0:
			break
	if _bestCell.x < 0:
		return false
	if not NpcWalkTo(unit, _bestCell):
		unit["aiRepath"] = 0.6
	return false


# 发一条情绪事件, 走视图接口的情绪事件回调.
func NpcFireEmotion(npcId: String, eventId: String, sourceId := "", focusSeconds := 0.0) -> void:
	if npcId.is_empty() or world == null or not world.EmotionEvent.is_valid():
		return
	# 组装情绪事件的数据，至少带事件名和目标 NPC id。
	var _payload := {"event": eventId, "npcId": npcId}
	if not sourceId.is_empty() and focusSeconds > 0.0:
		_payload["sourceId"] = sourceId
		_payload["focusSeconds"] = focusSeconds
	world.EmotionEvent.call(_payload)


# 社交对话停顿, 被搭话或被安抚后站住并面向对方, 计时结束自动解除.
func NpcSocialFocusTick(unit: Dictionary, delta: float) -> bool:
	# 扣减社交停顿剩余时间.
	var _until := float(unit.get("socialUntil", 0.0)) - delta
	unit["socialUntil"] = _until
	if _until <= 0.0:
		# 从生效跨到结束的这一拍标记强制问意图, 停顿期间收到的对话事件要马上回应
		if _until + delta > 0.0:
			unit["aiAskNow"] = true
		unit.erase("socialPartner")
		unit.erase("socialRole")
		return false
	# 取社交对象的 NPC id.
	var _partnerId := str(unit.get("socialPartner", ""))
	if _partnerId.is_empty():
		return false
	# 在近邻快照里查找社交对象.
	var _partner := NpcPartnerById(unit, _partnerId)
	if _partner.is_empty():
		# 社交对象不见了也视为停顿结束, 下一拍强制问意图
		unit["aiAskNow"] = true
		unit.erase("socialPartner")
		unit.erase("socialRole")
		unit["socialUntil"] = 0.0
		return false
	NpcFaceTo(unit, _partner.get("cell", Vector2i(-1, -1)))
	return true


# 按编号在近邻快照里找指定 NPC.
func NpcPartnerById(unit: Dictionary, partnerId: String) -> Dictionary:
	# 遍历近邻快照查找匹配编号的 NPC.
	for _raw in ScanNpcs(unit):
		if not (_raw is Dictionary):
			continue
		# 把条目转成字典方便读取.
		var _entry: Dictionary = _raw
		if str(_entry.get("id", "")) == partnerId:
			return _entry
	return {}


# 挑衅, 走到最近的 NPC 身边, 目标收 event 默认 insult 表示生气, 自己收 selfEvent 默认 taunt 表示上头.
func SocialReadyToFire(unit: Dictionary, _action: Dictionary) -> bool:
	if bool(unit.get("aiAction", {}).get("once", true)):
		return not bool(unit.get("actFired", false))
	return float(unit.get("actRepeatLeft", 0.0)) <= 0.0


# 挑衅动作的每拍执行（旧词条兼容入口）.
func TickNpcProvoke(unit: Dictionary) -> void:
	TickNpcPerformType(unit, "provoke")


# 安抚动作的每拍执行（旧词条兼容入口）.
func TickNpcSoothe(unit: Dictionary) -> void:
	TickNpcPerformType(unit, "soothe")


# 通用表演动作（perform）：对目标 NPC 走近 / 面向 / 一状态触发一次 / 发情绪包 / 可选说台词。
# type 只决定目标筛选与默认参数（挑衅 / 安抚 / 制住…），anim 是表现 key（角色按它播自己的动画）。
# 旧动作 provoke / soothe 保留为兼容入口，内部转调这里，行为与原来逐位一致。
func TickNpcPerform(unit: Dictionary) -> void:
	# 取当前动作字典.
	var _action: Dictionary = unit.get("aiAction", {})
	# 表演类型, 缺省按挑衅处理.
	var _type := str(_action.get("type", "provoke")).strip_edges().to_lower()
	if _type.is_empty():
		_type = "provoke"
	TickNpcPerformType(unit, _type)


# 按表演类型执行：挑衅 / 安抚 / 制住 等只是参数差异，走同一套靠近与结算。
func TickNpcPerformType(unit: Dictionary, typeName: String) -> void:
	# 取当前动作字典.
	var _action: Dictionary = unit.get("aiAction", {})
	# 目标筛选: 显式配了 targetFilter 就按它（any / angry），缺省按类型（安抚找发怒者）.
	var _filter := str(_action.get("targetFilter", "")).strip_edges().to_lower()
	var _angryOnly := typeName == "soothe"
	if _filter == "angry":
		_angryOnly = true
	elif _filter == "any":
		_angryOnly = false
	# 取寻找目标的距离上限, 缺省为 6 格.
	var _dist := NpcNum(_action.get("dist"), 6.0)
	# 取到位半径, 缺省为 3.5 格.
	var _reach := maxf(NpcNum(_action.get("reach"), SOCIAL_REACH), 0.5)
	# 取目标变体过滤条件, 空串表示不限.
	var _targetKey := str(_action.get("target", "")).strip_edges()
	# 找距离内最近的 NPC 作为表演目标.
	var _target := NearestNpc(unit, _angryOnly, _dist, _targetKey)
	if _target.is_empty():
		return
	# 取目标 NPC 当前所在格.
	var _targetCell: Vector2i = _target.get("cell", Vector2i(-1, -1))
	if not NpcApproach(unit, _targetCell, _reach):
		return
	NpcFaceTo(unit, _targetCell)
	if not SocialReadyToFire(unit, _action):
		return
	unit["actFired"] = true
	unit["actRepeatLeft"] = maxf(NpcNum(_action.get("repeat"), 4.0), 0.2)
	# 取自己的 NPC id.
	var _selfId := str((unit.get("obj", {}) as Dictionary).get("id", ""))
	# 取社交对话停顿秒数, 缺省为 4.5 秒.
	var _focus := maxf(NpcNum(_action.get("focus"), SOCIAL_FOCUS_DEFAULT), 0.5)
	# 说话方也站住面向对方, 被搭话方由事件里的来源 ID 和停顿秒数进入同一段停顿.
	unit["socialPartner"] = str(_target.get("id", ""))
	unit["socialUntil"] = _focus
	unit["socialRole"] = "speaker"
	# 取目标要收的情绪事件名, 各类型的缺省事件不同, 配了 event 就以配的为准.
	var _eventDefault := "insult" if typeName == "provoke" else ("soothe" if typeName == "soothe" else "")
	var _eventId := str(_action.get("event", "")).strip_edges()
	if _eventId.is_empty():
		_eventId = _eventDefault
	if not _eventId.is_empty():
		NpcFireEmotion(str(_target.get("id", "")), _eventId, _selfId, _focus)
	# 取自己要收的情绪事件名, 只有挑衅类型默认 taunt, 其余类型不配就不发.
	var _selfDefault := "taunt" if typeName == "provoke" else ""
	var _selfEvent := str(_action.get("selfEvent", "")).strip_edges()
	if _selfEvent.is_empty():
		_selfEvent = _selfDefault
	if not _selfEvent.is_empty():
		NpcFireEmotion(_selfId, _selfEvent)
	# 对话流程。动作配了 line 就按 ID 说一句，并把这句 ID 作为对话事件发出去。
	# 投递给目标, 对方的 AI 才能按 ID 回应, 没配 line 的树行为完全不变.
	var _lineId := str(_action.get("line", "")).strip_edges()
	if not _lineId.is_empty() and world != null and world.SayLine.is_valid():
		# 存放视图返回的台词元数据.
		var _meta: Dictionary = {}
		# 请视图播放这一句台词并取回元数据.
		var _raw: Variant = world.SayLine.call(_selfId, _lineId, str(_target.get("id", "")))
		if _raw is Dictionary:
			_meta = _raw
		NpcDeliverLine(unit, str(_target.get("id", "")), str(_meta.get("lineId", _lineId)),
			true, float(_meta.get("seconds", 3.2)))


# 搞破坏, 走到最近的可破坏物旁, witness 格内的目击 NPC 收 event 默认 attacked 表示目睹威胁.
func TickNpcVandalize(unit: Dictionary) -> void:
	# 取当前动作字典.
	var _action: Dictionary = unit.get("aiAction", {})
	# 取寻找可破坏物的距离上限, 缺省为 5 格.
	var _dist := NpcNum(_action.get("dist"), 5.0)
	# 取到位半径, 缺省为 3.5 格.
	var _reach := maxf(NpcNum(_action.get("reach"), SOCIAL_REACH), 0.5)
	# 取目击半径, 缺省为 6 格.
	var _witness := maxf(NpcNum(_action.get("witness"), VANDALIZE_WITNESS_RADIUS), 0.0)
	# 找距离内最近的可破坏物作为目标.
	var _target := NearestProp(unit, _dist)
	if _target.is_empty():
		return
	# 取目标可破坏物的格子坐标.
	var _targetCell: Vector2i = _target.get("cell", Vector2i(-1, -1))
	if not NpcApproach(unit, _targetCell, _reach):
		return
	NpcFaceTo(unit, _targetCell)
	if not SocialReadyToFire(unit, _action):
		return
	unit["actFired"] = true
	unit["actRepeatLeft"] = maxf(NpcNum(_action.get("repeat"), 4.0), 0.2)
	# 取目击者要收的情绪事件名, 缺省为 attacked.
	var _eventId := str(_action.get("event", "attacked")).strip_edges()
	if _eventId.is_empty():
		_eventId = "attacked"
	# 取自己的 NPC id.
	var _selfId := str((unit.get("obj", {}) as Dictionary).get("id", ""))
	# 遍历近邻范围内的 NPC, 找出目击者.
	for _raw in ScanNpcs(unit):
		if not (_raw is Dictionary):
			continue
		# 把条目转成字典方便读取.
		var _entry: Dictionary = _raw
		if str(_entry.get("id", "")) == _selfId:
			continue
		if float(_entry.get("dist", INF)) > _witness:
			continue
		NpcFireEmotion(str(_entry.get("id", "")), _eventId)


# 躲藏, 走回自己的家也就是出生格, 到家后把贴图和黄环一起隐藏, 等于进屋躲起来.
func TickNpcHide(unit: Dictionary) -> void:
	# 取 NPC 的家也就是出生格.
	var _home: Vector2i = unit.get("home", Vector2i(-1, -1))
	if _home.x < 0:
		return
	if unit.get("cell", Vector2i(-1, -1)) != _home:
		if not NpcWalkTo(unit, _home):
			unit["aiRepath"] = 0.6
		return
	NpcHiddenEnter(unit)


# 进入躲藏状态, 隐藏角色贴图和透视层.
func NpcHiddenEnter(unit: Dictionary) -> void:
	if bool(unit.get("hidden", false)):
		return
	unit["hidden"] = true
	# 取角色节点, 躲藏时隐藏它.
	var _token := unit.get("token") as Control
	if _token != null:
		_token.visible = false
	# 取透视层节点, 躲藏时一起隐藏.
	var _layer := unit.get("xrayLayer") as Control
	if _layer != null and is_instance_valid(_layer):
		_layer.visible = false


# 退出躲藏状态, 恢复角色贴图和透视层显示.
func NpcHiddenExit(unit: Dictionary) -> void:
	if not bool(unit.get("hidden", false)):
		return
	unit.erase("hidden")
	# 取角色节点, 退出躲藏时恢复显示.
	var _token := unit.get("token") as Control
	if _token != null and is_instance_valid(_token):
		_token.visible = true
	# 取透视层节点, 退出躲藏时恢复显示.
	var _layer := unit.get("xrayLayer") as Control
	if _layer != null and is_instance_valid(_layer):
		_layer.visible = true


# 让 NPC 面向目标格, 朝向计算交给世界逻辑模块.
func NpcFaceTo(unit: Dictionary, target: Vector2i) -> void:
	# 取 NPC 当前所在格.
	var _cell: Vector2i = unit.get("cell", Vector2i(-1, -1))
	if target.x < 0 or _cell.x < 0:
		return
	if world == null or not world.SetFacing.is_valid():
		return
	world.SetFacing.call(unit, WORLD_LOGIC.FacingDir(_cell, target))


# 读取动作里的格子坐标.
func NpcPoint(action: Dictionary) -> Vector2i:
	return NpcActionPoint(action)


# 读取动作里的点列, 支持 [[x,y],...] 或 [{x,y},...] 两种写法.
func NpcPoints(action: Dictionary) -> Array:
	# 存放解析出来的巡逻点列表.
	var _out: Array = []
	# 取 points 字段的原始值.
	var _raw: Variant = action.get("points", [])
	if not (_raw is Array):
		return _out
	# 逐项解析点坐标, 支持数组和字典两种写法.
	for _item in _raw:
		if _item is Array and (_item as Array).size() >= 2:
			# 把数组形式的点转成数组读取.
			var _pair: Array = _item
			if (_pair[0] is int or _pair[0] is float) and (_pair[1] is int or _pair[1] is float):
				_out.append(Vector2i(roundi(float(_pair[0])), roundi(float(_pair[1]))))
		elif _item is Dictionary:
			# 从字典形式的点里读坐标.
			var _point := NpcActionPoint(_item)
			if _point.x >= 0:
				_out.append(_point)
	return _out


# 计算动作时长, duration 支持数字或区间, 缺省时在 fallback 区间随机.
func NpcDuration(action: Dictionary, fallback: Vector2) -> float:
	return NpcRange(action.get("duration", null), fallback)


# 从区间或数字里抽值, 数字原样返回, 两元素数组按区间随机, 缺失时用 fallback 区间.
func NpcRange(raw: Variant, fallback: Vector2) -> float:
	if raw is int or raw is float:
		return maxf(float(raw), 0.1)
	if raw is Array and (raw as Array).size() >= 2:
		return maxf(world.rng.randf_range(float((raw as Array)[0]), float((raw as Array)[1])), 0.1)
	return world.rng.randf_range(fallback.x, fallback.y)


# 挑选闲逛目标格, anchor 为 current 时从当前位置出发, 否则从家出发.
func NpcPickTarget(unit: Dictionary, radius := 3, anchor := "home") -> Vector2i:
	# 取 NPC 的家作为默认锚点.
	var _home: Vector2i = unit["home"]
	# 默认从家出发挑目标格.
	var _origin := _home
	if anchor == "current":
		_origin = unit.get("cell", _home)
	# 地图尺寸每轮挑格只取一次, 绑进判定回调, 避免重复查询.
	var _size := MapSize()
	return WALK_LOGIC.PickWanderCell(world.rng, _origin, radius, NpcCellFree.bind(_size))


# 判断格子能否站 NPC, 英雄格/地图外/地形实体/仓库占用都不能站.
func NpcCellFree(cell: Vector2i, size: Vector2i) -> bool:
	if cell == HeroCell():
		return false
	if not WORLD_LOGIC.InBounds(cell, size.x, size.y):
		return false
	return not SolidAt(cell) and not OccupiedAt(cell)


# 只对 NPC 自己身上的采样点做遮挡判定, 判断是否被前景物件挡住.
func NpcOccluded(unit: Dictionary) -> bool:
	# 取角色节点, 没有就判定为未遮挡.
	var _token := unit.get("token") as Control
	# 取角色贴图节点.
	var _sprite := unit.get("sprite") as TextureRect
	if _token == null or _sprite == null or not is_instance_valid(_token) or not is_instance_valid(_sprite):
		return false
	# 取贴图资源, 后续采样 alpha 用.
	var _texture := _sprite.texture
	# 取角色身上的遮挡采样点.
	var _points: PackedVector2Array = unit.get("occPoints", PackedVector2Array())
	if _texture == null or _points.is_empty():
		return false
	# 记录贴图是否水平翻转.
	var _flip := _sprite.flip_h
	# 计算贴图水平中心线, 翻转时按它镜像.
	var _centerX := _sprite.position.x + _sprite.size.x * 0.5
	# 初始化采样点包围盒左边界.
	var _minX := INF
	# 初始化采样点包围盒上边界.
	var _minY := INF
	# 初始化采样点包围盒右边界.
	var _maxX := -INF
	# 初始化采样点包围盒下边界.
	var _maxY := -INF
	# 存放翻转修正后的采样点.
	var _localPoints := PackedVector2Array()
	# 逐个处理采样点, 必要时镜像并更新包围盒.
	for _point in _points:
		# 复制当前采样点坐标, 准备做翻转修正.
		var _local := _point
		if _flip:
			_local.x = 2.0 * _centerX - _local.x
		_localPoints.append(_local)
		_minX = minf(_minX, _local.x)
		_minY = minf(_minY, _local.y)
		_maxX = maxf(_maxX, _local.x)
		_maxY = maxf(_maxY, _local.y)
	# 用包围盒构造 NPC 的矩形区域.
	var _npcRect := Rect2(_token.position + Vector2(_minX, _minY),
		Vector2(_maxX - _minX, _maxY - _minY))
	# 遍历物件层子节点, 找出可能挡住 NPC 的前景物件.
	for _child in WorldObjectChildren():
		if _child == _token or not (_child is Control):
			continue
		# 把子节点转成控件方便读取.
		var _occ := _child as Control
		if not _occ.visible or not WorldDrawsInFront(_occ, _token):
			continue
		if _occ.has_meta("tornado") or not _occ.has_meta("tex") or not _occ.has_meta("drawnRect"):
			continue
		# 取遮挡物件的贴图资源.
		var _occTex: Texture2D = _occ.get_meta("tex")
		if _occTex == null:
			continue
		# 取物件实际绘制矩形.
		var _drawn: Rect2 = _occ.get_meta("drawnRect")
		# 计算物件在场景中的实际绘制区域.
		var _occRect := Rect2(_occ.position + _drawn.position, _drawn.size)
		if not _occRect.intersects(_npcRect):
			continue
		# 记录被该物件遮住的采样点数量.
		var _covered := 0
		# 逐个采样点检查是否落在遮挡物件的透明区外.
		for _local in _localPoints:
			if WorldAlphaAt(_occTex, _drawn, _token.position + _local - _occ.position) > 0.35:
				_covered += 1
				if _covered >= 3:
					return true
	return false


# -------- 世界接口取数, 缺回调时按拿不到处理

# 取英雄当前格, 拿不到时返回负一格.
func HeroCell() -> Vector2i:
	if world == null or not world.HeroCell.is_valid():
		return Vector2i(-1, -1)
	# 调用世界接口取英雄格原值.
	var _raw: Variant = world.HeroCell.call()
	return _raw if _raw is Vector2i else Vector2i(-1, -1)


# 取当前地图尺寸, 返回宽高.
func MapSize() -> Vector2i:
	if world == null or not world.MapSize.is_valid():
		return Vector2i(-1, -1)
	# 调用世界接口取地图尺寸原值.
	var _raw: Variant = world.MapSize.call()
	return _raw if _raw is Vector2i else Vector2i(-1, -1)


# 取地形阻挡格, 撞墙格返回 true.
func SolidAt(cell: Vector2i) -> bool:
	if world == null or not world.solid.is_valid():
		return false
	return bool(world.solid.call(cell))


# 取仓库占用格, 被占用返回 true.
func OccupiedAt(cell: Vector2i) -> bool:
	if world == null or not world.occupied.is_valid():
		return false
	return bool(world.occupied.call(cell))


# 取 ctx.items, 世界侧每拍缓存的背包计数.
func CtxItems() -> Dictionary:
	if world != null and world.items.is_valid():
		# 调用世界接口取背包计数原值.
		var _raw: Variant = world.items.call()
		if _raw is Dictionary:
			return _raw
	return {}


# 取 ctx.quests, 世界侧每拍缓存的任务状态.
func CtxQuests() -> Dictionary:
	if world != null and world.quests.is_valid():
		# 调用世界接口取任务状态原值.
		var _raw: Variant = world.quests.call()
		if _raw is Dictionary:
			return _raw
	return {}


# 取遮挡判定候选, 即物件层的扁平子节点列表.
func WorldObjectChildren() -> Array:
	if world != null and world.ObjectChildren.is_valid():
		# 调用世界接口取物件子节点列表原值.
		var _raw: Variant = world.ObjectChildren.call()
		if _raw is Array:
			return _raw
	return []


# 判断前景物件是否画在角色前面.
func WorldDrawsInFront(occ: Control, token: Control) -> bool:
	if world == null or not world.DrawsInFront.is_valid():
		return false
	return bool(world.DrawsInFront.call(occ, token))


# 采样物件贴图在指定位置的 alpha 值.
func WorldAlphaAt(texture: Texture2D, drawn: Rect2, local: Vector2) -> float:
	if world == null or not world.AlphaAt.is_valid():
		return 0.0
	return float(world.AlphaAt.call(texture, drawn, local))
