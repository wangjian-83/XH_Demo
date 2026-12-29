extends RefCounted

# 统一网格执行器：NPC 与怪共用这一份走格动作实现，状态统一存单位字典，世界差异经世界门面回调适配。
# NPC 侧由 NpcBrain 继承后配 NpcWorld 门面；怪侧由 MonsterBrain 薄适配器持一个实例与单位字典；飞鸟执行器保持独立。

@warning_ignore("shadowed_global_identifier")
# 预载世界逻辑脚本, 供格内判定与朝向计算使用.
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
# 预载共用走格计算模块 (挑格/歇息时长/重试间隔), 不依赖编辑器的 global class 缓存.
const WALK_LOGIC := preload("res://Assets/Scripts/Adventure/WalkLogic.gd")
# 角色范围名单（角色名→角色表 int id 等只读查询）
const ROLE_SCOPE := preload("res://Assets/Scripts/AI/RoleScope.gd")
# 公共打分纯计算（念知识候选按性格/心情权重挑）与性格库门面
const AILOGIC := preload("res://Assets/Scripts/AI/AILogic.gd")

# 没有动作 / 动作不认识时按待机处理 .
const FALLBACK_KIND := "wait"
# 八方邻格, 追踪的落脚点, 贴上的判定都用这一圈 .
const AROUND := [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1),
]
# 正交邻格, 共享一条边的四格, 交战贴边与落脚点用这一圈 .
const EDGE := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
# 英雄格未知时的距离, 当作无限远, 视野条件自然落空 .
const HERO_UNKNOWN_DIST := 9999.0
# 动作缺省值, 行为树没写对应属性时按这些来 .
const WANDER_RADIUS_DEFAULT := 3.0
# 闲逛到点后的停顿缺省秒数 .
const WANDER_PAUSE_DEFAULT := WALK_LOGIC.WANDER_PAUSE_DEFAULT
# 闲逛动作缺省速度, 格每秒 .
const WANDER_SPEED_DEFAULT := 90.0
# 追逐动作缺省速度, 格每秒 .
const CHASE_SPEED_DEFAULT := 130.0
# 追逐时重新算路的间隔缺省, 秒 .
const CHASE_REPATH_DEFAULT := 0.5
# 追到离目标这么近就收脚, 交给行为树切到交战, 单位格按欧氏距离 .
const CHASE_STOP_DEFAULT := 1.6
# 出圈回传时在追逐起点周围找空格的搜索半径, 按切比雪夫环外扩 .
const RECALL_SEARCH_RADIUS := 8
# 回家动作缺省速度, 格每秒 .
const HOME_SPEED_DEFAULT := 110.0
# goto 动作缺省值, 到达半径按欧氏距离算, 另含缺省速度 .
const GOTO_ARRIVE_DEFAULT := 1.0
# goto 动作缺省速度, 格每秒 .
const GOTO_SPEED_DEFAULT := 110.0
# 逃离动作缺省速度, 格每秒 .
const FLEE_SPEED_DEFAULT := 140.0
# 逃离落点搜索的最小半径, 单位格 .
const FLEE_RADIUS_MIN := 8.0
# 逃离落点搜索的最大半径, 单位格 .
const FLEE_RADIUS_MAX := 12.0
# 逃离落点的随机抽样次数 .
const FLEE_ATTEMPTS := 24
# follow 动作缺省值, 贴身距离按欧氏距离算, 另含重算节拍与速度 .
const FOLLOW_STOP_DEFAULT := 2.0
# 跟随时重新算路的间隔缺省, 秒 .
const FOLLOW_REPATH_DEFAULT := 0.5
# 跟随动作缺省速度, 格每秒 .
const FOLLOW_SPEED_DEFAULT := 130.0
# 生活动作缺省值, 巡逻点停留时长, 驻点警戒半径, 定时动作时长与交谈距离 .
const PATROL_WAIT_DEFAULT := Vector2(1.0, 3.0)
# 驻点警戒半径缺省, 目标进入这个范围就转身面向它 .
const GUARD_ALERT_DEFAULT := 6.0
# 生活动作缺省时长, 统一取自 AI 模型定义的生活时长表, 这里只起别名, 不重复写数值 .
const SIT_DURATION_DEFAULT := AIModelDefine.LIFE_DURATIONS["sit"]
# 睡觉动作缺省时长, 取自生活时长表 .
const SLEEP_DURATION_DEFAULT := AIModelDefine.LIFE_DURATIONS["sleep"]
# 工作动作缺省时长, 取自生活时长表 .
const WORK_DURATION_DEFAULT := AIModelDefine.LIFE_DURATIONS["work"]
# 进食动作缺省时长, 取自生活时长表 .
const EAT_DURATION_DEFAULT := AIModelDefine.LIFE_DURATIONS["eat"]
# 使用物件动作缺省时长, 取自生活时长表 .
const OBJECT_DURATION_DEFAULT := AIModelDefine.LIFE_DURATIONS["useObject"]
# NPC 侧使用的旧常量名, 指向同一份生活时长表 .
const SIT_DURATION := SIT_DURATION_DEFAULT
# NPC 睡觉缺省时长别名 .
const SLEEP_DURATION := SLEEP_DURATION_DEFAULT
# NPC 工作缺省时长别名 .
const WORK_DURATION := WORK_DURATION_DEFAULT
# NPC 进食缺省时长别名 .
const EAT_DURATION := EAT_DURATION_DEFAULT
# NPC 用物件缺省时长别名 .
const OBJECT_DURATION := OBJECT_DURATION_DEFAULT
# 交谈距离缺省, 单位格 .
const TALK_DIST_DEFAULT := 2.0
# goto 没给目标格时上下文里的点距离兜底, 当作无限远, 让点附近条件自然落空 .
const POINT_UNKNOWN_DIST := 9999.0
# 世界侧没接时钟时的安全缺省, 取正午, 让白天判断都落进白天分支 .
const DEFAULT_HOUR := 12.0
# 挑不到目标或路被占时的重试间隔, 秒 .
const RETRY_SECONDS := WALK_LOGIC.RETRY_SECONDS
# 贴上按曼哈顿距离 1 格算, 只有共享一条边才算, 斜角不算 .
const ENGAGE_RADIUS := 1
# 视野半径缺省, 单位格, 世界侧会用 aiSettings 里的 perceiveRadiusCells 覆盖 .
const SIGHT_RADIUS_DEFAULT := 8.0
# 离开视野的滞回格数, 避免站在边界上反复唤醒和休眠 .
const SIGHT_EXIT_MARGIN := 1.0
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

# 世界门面对象, 提供格子/寻路/事件等回调.
var world = null
# 注入的 AI 服务, 怪侧由外部注入, NPC 侧为空时走全局单例.
var service = null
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
# 世界门面没给随机数时用的兜底发生器.
var _fallbackRng := RandomNumberGenerator.new()


# 绑定世界接口对象, 后续所有世界查询都经它转发.
func Setup(worldObj) -> void:
	world = worldObj


# 灌入 LOD/情绪调制/感知参数, 世界侧唯一加载点在 WorldNpcView 的 AI 设置.
func ApplySettings(settings: Dictionary) -> void:
	if settings.has("enabled") and (settings["enabled"] is bool):
		lod["enabled"] = settings["enabled"]
	# 遍历需要读取数值的字段, 逐项覆盖到 lod.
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
		var _target: Dictionary = lod["modulation"]
		for _key in ["angerSpeedBonus", "fearSpeedBonus", "angerWanderRadiusBonus"]:
			if (_mod as Dictionary).has(_key) \
					and ((_mod as Dictionary)[_key] is int or (_mod as Dictionary)[_key] is float):
				_target[_key] = float((_mod as Dictionary)[_key])


# 取 NPC 的 AI 图 id, 物件配置优先于 NPC 表行, 最后回落到默认日常图.
func NpcAIIdOf(obj: Dictionary, row: Dictionary) -> String:
	var _aiId := str(obj.get("ai", "")).strip_edges()
	if _aiId.is_empty():
		_aiId = str(row.get("ai", "")).strip_edges()
	if _aiId.is_empty():
		_aiId = str(lod.get("npcDefaultAi", "")).strip_edges()
	return _aiId


# -------- 单位字典与模式读取 --------

# 单位当前所在格.
func CellOf(unit: Dictionary) -> Vector2i:
	var _raw: Variant = unit.get("cell", Vector2i(-1, -1))
	return _raw if _raw is Vector2i else Vector2i(-1, -1)


# 单位当前位置所属的对外状态名.
func StateOf(unit: Dictionary) -> String:
	return str(unit.get("aiState", ""))


# 单位当前动作类别.
func KindOf(unit: Dictionary) -> String:
	return str(unit.get("aiKind", ""))


# 单位当前动作字典.
func ActionOf(unit: Dictionary) -> Dictionary:
	var _raw: Variant = unit.get("aiAction", {})
	return _raw if _raw is Dictionary else {}


# 是否步进模式: 怪侧自己插值迈步, 否则走控制器 (ClickControl) 请求移动.
func StepMode(unit: Dictionary) -> bool:
	return bool(unit.get("_stepMode", false))


# 动作名归一: 统一小写去空白, 空串按待机.
func NormalizeKind(raw: Variant) -> String:
	var _kind := str(raw).strip_edges().to_lower()
	return FALLBACK_KIND if _kind.is_empty() else _kind


# -------- 世界门面安全取数 --------

# 取门面上的字段原值, 字段不存在时返回 null.
func WorldField(name: String) -> Variant:
	if world == null:
		return null
	if world is Dictionary:
		return (world as Dictionary).get(name, null)
	return world.get(name)


# 取门面上可调用的回调, 不存在或无效时返回空 Callable.
func WorldFn(name: String) -> Callable:
	var _raw: Variant = WorldField(name)
	if _raw is Callable and (_raw as Callable).is_valid():
		return _raw as Callable
	return Callable()


# 取世界侧随机数发生器: 单位自带优先, 否则用门面共享的那条序列.
func RngOf(unit: Dictionary = {}) -> RandomNumberGenerator:
	if unit != null and not unit.is_empty():
		var _own: Variant = unit.get("_rng", null)
		if _own is RandomNumberGenerator:
			return _own as RandomNumberGenerator
	var _raw: Variant = WorldField("rng")
	if _raw is RandomNumberGenerator:
		return _raw as RandomNumberGenerator
	return _fallbackRng


# 取英雄当前所在格, 拿不到时返回负一格.
func HeroCell() -> Vector2i:
	var _fn := WorldFn("HeroCell")
	if _fn.is_null():
		return Vector2i(-1, -1)
	var _raw: Variant = _fn.call()
	return _raw if _raw is Vector2i else Vector2i(-1, -1)


# 取当前地图尺寸, 返回宽高, 拿不到返回负一.
func MapSize() -> Vector2i:
	var _fn := WorldFn("MapSize")
	if _fn.is_null():
		return Vector2i(-1, -1)
	var _raw: Variant = _fn.call()
	return _raw if _raw is Vector2i else Vector2i(-1, -1)


# 取地形阻挡格, 撞墙格返回 true.
func SolidAt(cell: Vector2i) -> bool:
	var _fn := WorldFn("solid")
	if _fn.is_null():
		return false
	return bool(_fn.call(cell))


# 取仓库占用格, 被占用返回 true.
func OccupiedAt(cell: Vector2i) -> bool:
	var _fn := WorldFn("occupied")
	if _fn.is_null():
		return false
	return bool(_fn.call(cell))


# 格子能否站: 怪物门面有 CellFree 时直接问它; NPC 门面没有时按 英雄格/图内/阻挡/占用 组合判断.
func CellFree(unit: Dictionary, cell: Vector2i) -> bool:
	var _raw: Variant = WorldField("CellFree")
	if _raw is Callable:
		if not (_raw as Callable).is_valid():
			return false
		return bool((_raw as Callable).call(cell))
	if cell == HeroCell():
		return false
	var _size := MapSize()
	if not WORLD_LOGIC.InBounds(cell, _size.x, _size.y):
		return false
	return not SolidAt(cell) and not OccupiedAt(cell)


# 取世界寻路结果数组, 拿不到返回空数组.
func PathCells(fromCell: Vector2i, toCell: Vector2i) -> Array:
	var _fn := WorldFn("path")
	if _fn.is_null():
		return []
	var _raw: Variant = _fn.call(fromCell, toCell)
	return _raw if _raw is Array else []


# 取当前格的棋子节点: 单位自带 token 优先, 否则按格向门面 TokenAt 查询.
func TokenOf(unit: Dictionary) -> Control:
	var _raw: Variant = unit.get("token", null)
	if _raw is Control and is_instance_valid(_raw):
		return _raw as Control
	var _fn := WorldFn("TokenAt")
	if _fn.is_null():
		return null
	var _hit: Variant = _fn.call(CellOf(unit))
	return _hit as Control


# 把格坐标和棋子尺寸换算成屏幕位置.
func PosOf(cell: Vector2i, size: Vector2) -> Vector2:
	var _fn := WorldFn("PosOf")
	if _fn.is_null():
		return Vector2.ZERO
	var _raw: Variant = _fn.call(cell, size)
	return _raw if _raw is Vector2 else Vector2.ZERO


# 取当前格的棋子节点 .
func Token(unit: Dictionary) -> Control:
	return TokenOf(unit)


# 把格坐标和棋子尺寸换算成屏幕位置 .
func Pos(cell: Vector2i, size: Vector2) -> Vector2:
	return PosOf(cell, size)


# -------- 数值与点位读取 --------

# 从区间或数字里抽值, 数字原样返回, 两元素数组按区间随机, 缺失时用 fallback.
func NumOf(rng: RandomNumberGenerator, raw: Variant, fallback: float) -> float:
	if raw is int or raw is float:
		return float(raw)
	if raw is Array and (raw as Array).size() >= 2:
		return rng.randf_range(float((raw as Array)[0]), float((raw as Array)[1]))
	return fallback


# 读取数值参数, 数字原样返回, 两元素数组按区间随机, 其他情况用 fallback.
func NpcNum(raw: Variant, fallback: float) -> float:
	return NumOf(RngOf(), raw, fallback)


# 取 int 身份 / 类别 id：数字取整, 数字文本转 int, 其余返回 0 .
func IdNumber(raw: Variant) -> int:
	if raw is int or raw is float:
		return int(raw)
	if raw is String:
		var _text := str(raw).strip_edges()
		if _text.is_valid_int():
			return int(_text)
	return 0


# 读取动作参数, 数字直接用, 区间数组就随机取一个值 .
func Param(unit: Dictionary, name: String, fallback: float) -> float:
	return NumOf(RngOf(unit), ActionOf(unit).get(name, null), fallback)


# 读取时长类参数, 比如停顿时间, 缺省值本身是 [min,max] 区间 .
func Duration(unit: Dictionary, name: String, fallback: Vector2) -> float:
	var _raw: Variant = ActionOf(unit).get(name, null)
	if _raw is Array and (_raw as Array).size() >= 2:
		return RngOf(unit).randf_range(float((_raw as Array)[0]), float((_raw as Array)[1]))
	if _raw is int or _raw is float:
		return float(_raw)
	return RngOf(unit).randf_range(fallback.x, fallback.y)


# 从区间或数字里抽值, 数字原样返回, 两元素数组按区间随机, 缺失时用 fallback 区间.
func NpcRange(raw: Variant, fallback: Vector2) -> float:
	if raw is int or raw is float:
		return maxf(float(raw), 0.1)
	if raw is Array and (raw as Array).size() >= 2:
		return maxf(RngOf().randf_range(float((raw as Array)[0]), float((raw as Array)[1])), 0.1)
	return RngOf().randf_range(fallback.x, fallback.y)


# 计算动作时长, duration 支持数字或区间, 缺省时在 fallback 区间随机.
func NpcDuration(action: Dictionary, fallback: Vector2) -> float:
	return NpcRange(action.get("duration", null), fallback)


# 计算闲逛停留时长, 读动作 pause 参数, 支持区间或数字, 缺省 1.2 到 3.2 秒.
func NpcPauseOf(unit: Dictionary) -> float:
	var _action := ActionOf(unit)
	return WALK_LOGIC.PauseSeconds(RngOf(unit), _action, WALK_LOGIC.WANDER_PAUSE_DEFAULT, 0.1)


# 从动作字典读取目标格坐标, x 和 y 缺省时返回负一格.
func NpcActionPoint(action: Dictionary) -> Vector2i:
	var _rawX: Variant = action.get("x", null)
	var _rawY: Variant = action.get("y", null)
	if (_rawX is int or _rawX is float) and (_rawY is int or _rawY is float):
		return Vector2i(roundi(float(_rawX)), roundi(float(_rawY)))
	return Vector2i(-1, -1)


# 取动作的最终目标格：动作带 place 时向地点库查最近实例的落脚格, 否则退回 x/y 坐标.
func NpcActionTarget(unit: Dictionary, action: Dictionary) -> Vector2i:
	var _place := str(action.get("place", "")).strip_edges()
	if _place.is_empty():
		return NpcActionPoint(action)
	return NpcPlaceCell(unit, _place)


# 按地点种类求最近实例的可站落脚格, 地点库拔掉或没有该地点时返回负一格.
func NpcPlaceCell(unit: Dictionary, kind: String) -> Vector2i:
	var _nearest := WorldFn("PlaceNearest")
	if _nearest.is_null():
		return Vector2i(-1, -1)
	var _from := CellOf(unit)
	if _from.x < 0:
		return Vector2i(-1, -1)
	var _hitRaw: Variant = _nearest.call(kind, _from)
	if not (_hitRaw is Dictionary) or (_hitRaw as Dictionary).is_empty():
		return Vector2i(-1, -1)
	var _hit: Dictionary = _hitRaw
	var _standFn := WorldFn("PlaceStandCell")
	if not _standFn.is_null():
		var _standRaw: Variant = _standFn.call(_hit, unit.get("obj", {}))
		if _standRaw is Vector2i:
			return _standRaw
	var _cell: Vector2i = _hit.get("cell", Vector2i(-1, -1))
	return _cell


# 读取动作里的格子坐标.
func NpcPoint(action: Dictionary) -> Vector2i:
	return NpcActionPoint(action)


# 读取动作里的点列, 支持 [[x,y],...] 或 [{x,y},...] 两种写法.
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


# 按地点种类与坐标解析目标格 .
func ActionTarget(unit: Dictionary, action: Dictionary) -> Vector2i:
	return NpcActionTarget(unit, action)


# 取动作属性里的格子坐标,x 和 y 必须是写死的数字 .
func PointOf(action: Dictionary) -> Vector2i:
	return NpcActionPoint(action)


# 从动作属性里取点列,支持坐标数组或带 x y 的字典数组 .
func PointsFromProps(action: Dictionary) -> Array:
	return NpcPoints(action)


# -------- AI 服务与上下文 --------

# 向 AI 服务询问这一刻的意图, 服务不可用时返回空字典 .
func Ask(unit: Dictionary) -> Dictionary:
	# 优先用注入的 AI 服务, 没有再用全局单例 .
	var _svc = service
	if _svc == null:
		if not AIMgr.IsLive():
			return {}
		_svc = AIMgr.Instance
	if _svc == null or not _svc.has_method("ChooseIntent"):
		return {}
	var _reply = _svc.ChooseIntent(Actor(unit), Ctx(unit))
	return _reply if _reply is Dictionary else {}


# 组装喂给 AI 的当前角色信息, 字段随世界适配: 步进模式为怪, 控制器模式为 NPC .
func Actor(unit: Dictionary) -> Dictionary:
	var _obj: Dictionary = unit.get("obj", {})
	var _row: Dictionary = unit.get("row", {})
	if StepMode(unit):
		return {
			"uid": str(unit.get("_uid", "")),
			"name": str(_obj.get("name", "monster")),
			"side": "enemy",
			"ai": str(unit.get("ai", "")),
			"hp": 1.0,
			"maxHp": 1.0,
		}
	# 关系身份键：人物表 int id（IdText），缺省回退物件变体
	var _npcId := ConstDefine.IdText(_row.get("id", ""))
	if _npcId.is_empty():
		_npcId = ConstDefine.IdText(_obj.get("variant", ""))
	var _viewIdRaw: Variant = WorldField("ViewId")
	var _viewId := int(_viewIdRaw) if (_viewIdRaw is int or _viewIdRaw is float) else 0
	return {
		"uid": "npc:%d:%s" % [_viewId, str(_obj.get("id", ""))],
		"name": str(_obj.get("name", "npc")),
		"side": "neutral",
		"ai": str(unit.get("ai", "")),
		"personality": str(_row.get("personality", "default")),
		"npcId": _npcId,
		"hp": 1.0,
		"maxHp": 1.0,
	}


# 组装日常 AI 的 actor 别名 .
func NpcActor(unit: Dictionary) -> Dictionary:
	return Actor(unit)


# 取该 NPC 当天的固定随机数 (0~1)：按对象编号加游戏日序号散列, 同一天内稳定, 换天重摇。
func NpcDayRoll(unit: Dictionary) -> float:
	var _day := 0
	var _dayFn := WorldFn("DayIndex")
	if not _dayFn.is_null():
		_day = int(_dayFn.call())
	if unit.has("dayRoll") and int(unit.get("dayRollDay", -1)) == _day:
		return float(unit["dayRoll"])
	var _id := str((unit.get("obj", {}) as Dictionary).get("id", ""))
	var _rng := RandomNumberGenerator.new()
	_rng.seed = ("%s|%d" % [_id, _day]).hash()
	var _roll := _rng.randf()
	unit["dayRoll"] = _roll
	unit["dayRollDay"] = _day
	return _roll


# 取怪物门面配置的目标格（步进模式 / 怪物世界用）；没注入或无效返回负一格，不再静默退回英雄格 .
func TargetCell(unit: Dictionary) -> Vector2i:
	var _fn := WorldFn("TargetCell")
	if not _fn.is_null():
		var _raw: Variant = _fn.call(unit.get("obj", {}))
		if _raw is Vector2i:
			return _raw
	return Vector2i(-1, -1)


# 目标类别（tag）参数规整：数组或单个字符串 → 字符串数组；空返回空数组 .
func ScopeTags(raw: Variant) -> Array:
	var _out: Array = []
	if raw is Array:
		for _item in (raw as Array):
			var _tag := str(_item).strip_edges().to_lower()
			if not _tag.is_empty() and not _out.has(_tag):
				_out.append(_tag)
	elif raw is String:
		var _single := str(raw).strip_edges().to_lower()
		if not _single.is_empty():
			_out.append(_single)
	return _out


# 按动作参数解析目标实体（附近快照四类范围里挑最近的）：
# target 写身份键（指定某个人/某个怪身份）或 targetTags 写 tag 多选（挑最近匹配的）；两者都没写/没命中返回空 .
# 同名多只怪按身份取最近；angryOnly 只留发怒的 NPC .
func ResolveTargetEntity(unit: Dictionary, action: Dictionary, angryOnly := false) -> Dictionary:
	var _key := str(action.get("target", "")).strip_edges()
	# 旧写法 "actor"（跟随当前主角）视为没写身份, 交给 targetTags 或步进模式的怪物门面目标
	if _key == "actor":
		_key = ""
	var _tags := ScopeTags(action.get("targetTags", null))
	if _key.is_empty() and _tags.is_empty():
		return {}
	var _radius := maxf(NpcNum(action.get("dist"), SOCIAL_SCAN_RADIUS), 0.0)
	var _selfId := str((unit.get("obj", {}) as Dictionary).get("id", ""))
	var _best: Dictionary = {}
	var _bestDist := INF
	for _raw in ScanNpcs(unit):
		if not (_raw is Dictionary):
			continue
		var _entry: Dictionary = _raw
		if str(_entry.get("id", "")) == _selfId:
			continue
		if not _key.is_empty() and str(_entry.get("variant", "")) != _key:
			continue
		if not _tags.is_empty():
			var _entryTags := ScopeTags(_entry.get("tags", null))
			var _tagHit := false
			for _tag in _tags:
				if _entryTags.has(_tag):
					_tagHit = true
					break
			if not _tagHit:
				continue
		if angryOnly and not bool(_entry.get("angry", false)):
			continue
		var _dist := float(_entry.get("dist", INF))
		if _dist > _radius:
			continue
		if _dist < _bestDist:
			_bestDist = _dist
			_best = _entry
	return _best


# 动作这一拍的目标格：写了 target/targetTags 就按附近快照解析最近匹配实体；
# 没写时怪（步进模式）沿用怪物世界门面配置的目标（targetKind / 精英交战）；居民没目标就不动（不再默认主角）.
func ActionTargetCell(unit: Dictionary) -> Vector2i:
	var _action := ActionOf(unit)
	var _rawKey := str(_action.get("target", "")).strip_edges()
	var _hasKey := not _rawKey.is_empty() and _rawKey != "actor"
	var _hasExplicit := _hasKey or not ScopeTags(_action.get("targetTags", null)).is_empty()
	if _hasExplicit:
		var _hit := ResolveTargetEntity(unit, _action)
		if _hit.is_empty():
			return Vector2i(-1, -1)
		var _cell: Vector2i = _hit.get("cell", Vector2i(-1, -1))
		return _cell
	if StepMode(unit):
		return TargetCell(unit)
	return Vector2i(-1, -1)


# 判断目标是否为玩家, 野怪默认打玩家 .
func IsPlayerTarget(unit: Dictionary) -> bool:
	var _fn := WorldFn("TargetIsPlayer")
	if not _fn.is_null():
		return bool(_fn.call(unit.get("obj", {})))
	var _obj: Dictionary = unit.get("obj", {})
	var _kind := str(_obj.get("targetKind", "")).strip_edges()
	if _kind.is_empty() and IsEliteMonster(unit):
		return false
	return _kind.is_empty() or _kind == "player"


# 精英怪按队伍类型识别（teamKind=elite），不按行为树名字判断。
func IsEliteMonster(unit: Dictionary) -> bool:
	var _obj: Dictionary = unit.get("obj", {})
	return str(_obj.get("teamKind", "")).strip_edges() == "elite"


# 组装 AI 上下文, 距离按格计算欧氏距离, 字段取 NPC 与怪两边的并集 .
func Ctx(unit: Dictionary) -> Dictionary:
	var _cell := CellOf(unit)
	var _hero := HeroCell()
	var _step := StepMode(unit)
	var _targetCell := _hero if not _step else TargetCell(unit)
	var _actorDist := HERO_UNKNOWN_DIST
	if _step:
		if _targetCell.x >= 0 and _cell.x >= 0:
			_actorDist = Vector2(_targetCell - _cell).length()
	else:
		var _size := MapSize()
		if WORLD_LOGIC.InBounds(_hero, _size.x, _size.y) and _cell.x >= 0:
			_actorDist = Vector2(_hero - _cell).length()
	# 追逐范围按本次追逐起点到目标算, 没有起点按 0, 让 chaseFar 自然落空 .
	var _chaseDist := 0.0
	var _chaseOrigin: Vector2i = unit.get("chaseOrigin", Vector2i(-1, -1))
	if _chaseOrigin.x >= 0 and _targetCell.x >= 0:
		_chaseDist = Vector2(_targetCell - _chaseOrigin).length()
	# 回家途中按本次追逐起点算, 步进模式其余时候用出生格 .
	var _home: Vector2i = unit.get("home", _cell)
	var _homeAnchor := _home
	if _step and KindOf(unit) == "home":
		_homeAnchor = HomeTarget(unit)
	var _homeDist := HERO_UNKNOWN_DIST
	if _homeAnchor.x >= 0 and _cell.x >= 0:
		_homeDist = Vector2(_homeAnchor - _cell).length()
	var _point: Vector2i = unit.get("gotoTarget", Vector2i(-1, -1))
	var _pointDist := POINT_UNKNOWN_DIST
	if _point.x >= 0 and _cell.x >= 0:
		_pointDist = Vector2(_point - _cell).length()
	# 社交距离快照: 最近的其他 NPC / 最近发怒 NPC / 最近可破坏物 .
	var _npcDist := HERO_UNKNOWN_DIST
	var _npcAngryDist := HERO_UNKNOWN_DIST
	var _npcDists := {}
	var _npcAngryDists := {}
	var _npcRelations := {}
	var _npcRelationsReverse := {}
	var _selfId := str((unit.get("obj", {}) as Dictionary).get("id", ""))
	# 自身关系身份键：表 int id（NPC 人物表 / 怪与精英角色表），缺省按名字查角色表 id
	var _selfNpcId := ConstDefine.IdText((unit.get("row", {}) as Dictionary).get("id", ""))
	if _selfNpcId.is_empty():
		_selfNpcId = ConstDefine.IdText((unit.get("obj", {}) as Dictionary).get("variant", ""))
	if _selfNpcId.is_empty():
		_selfNpcId = ROLE_SCOPE.HeroIdOfName(str((unit.get("obj", {}) as Dictionary).get("name", "")))
	var _relationValues := WorldFn("RelationValues")
	if _cell.x >= 0:
		for _raw in ScanNpcs(unit):
			if not (_raw is Dictionary):
				continue
			var _entry: Dictionary = _raw
			if str(_entry.get("id", "")) == _selfId:
				continue
			var _entryDist := float(_entry.get("dist", 9999.0))
			_npcDist = minf(_npcDist, _entryDist)
			var _variant := str(_entry.get("variant", "")).strip_edges()
			if not _variant.is_empty():
				_npcDists[_variant] = minf(float(_npcDists.get(_variant, 9999.0)), _entryDist)
				if not _npcRelations.has(_variant) and not _selfNpcId.is_empty() \
						and not _relationValues.is_null():
					var _relSelf: Variant = _relationValues.call(_selfNpcId, _variant)
					if _relSelf is Dictionary and not (_relSelf as Dictionary).is_empty():
						_npcRelations[_variant] = _relSelf
					var _relOther: Variant = _relationValues.call(_variant, _selfNpcId)
					if _relOther is Dictionary and not (_relOther as Dictionary).is_empty():
						_npcRelationsReverse[_variant] = _relOther
			if bool(_entry.get("angry", false)):
				_npcAngryDist = minf(_npcAngryDist, _entryDist)
				if not _variant.is_empty():
					_npcAngryDists[_variant] = minf(
						float(_npcAngryDists.get(_variant, 9999.0)), _entryDist)
	var _propDist := HERO_UNKNOWN_DIST
	if _cell.x >= 0:
		for _raw in ScanProps(unit):
			if _raw is Dictionary:
				_propDist = minf(_propDist, float((_raw as Dictionary).get("dist", 9999.0)))
	# 各地点种类最近距离表, 地点库拔掉时为空表, placeNear 条件自然为假 .
	var _placeDists: Dictionary = {}
	var _placeFn := WorldFn("PlaceDistances")
	if _cell.x >= 0 and not _placeFn.is_null():
		var _rawPlaces: Variant = _placeFn.call(_cell)
		if _rawPlaces is Dictionary:
			_placeDists = _rawPlaces
	var _dayRoll := NpcDayRoll(unit)
	var _inRain := false
	var _rainFn := WorldFn("InRain")
	if not _rainFn.is_null():
		_inRain = bool(_rainFn.call(_cell))
	return {
		"round": 0,
		"actorDist": _actorDist,
		"chaseDist": _chaseDist,
		"homeDist": _homeDist,
		"pointDist": _pointDist,
		"placeDists": _placeDists,
		"npcDist": _npcDist,
		"npcAngryDist": _npcAngryDist,
		"npcDists": _npcDists,
		"npcAngryDists": _npcAngryDists,
		"npcRelations": _npcRelations,
		"npcRelationsReverse": _npcRelationsReverse,
		"propDist": _propDist,
		"stateTime": float(unit.get("aiStateTime", 0.0)),
		"actionDone": ActionDone(unit),
		"interruptGen": int(unit.get("interruptGen", 0)),
		"selfState": StateOf(unit),
		"hour": CtxHour(),
		"isDay": CtxIsDay(),
		"roll": float(unit.get("aiRoll", 0.0)),
		"dayRoll": _dayRoll,
		"gold": WorldGold(),
		"items": WorldItems(),
		"quests": WorldQuests(),
		"dialogue": bool(unit.get("aiPaused", false)),
		"inRain": _inRain,
		"enemies": [],
		"allies": [],
		"data": null,
	}


# 组装日常 AI 的上下文别名 .
func NpcCtx(unit: Dictionary) -> Dictionary:
	return Ctx(unit)


# 上下文小时数, 取顶部时钟的小数小时, 范围 0 到 24 .
func CtxHour() -> float:
	var _fn := WorldFn("NowHour")
	if _fn.is_null():
		return DEFAULT_HOUR
	var _raw: Variant = _fn.call()
	if _raw is int or _raw is float:
		var _hour := float(_raw)
		if _hour >= 0.0 and _hour <= 24.0:
			return _hour
	return DEFAULT_HOUR


# 上下文是否白天, 和顶部时钟走同一条昼夜判定 .
func CtxIsDay() -> bool:
	var _fn := WorldFn("IsDay")
	if _fn.is_null():
		return true
	return bool(_fn.call())


# 上下文金币数, 走世界接口的 gold, 由视图灌入 DataMgr 的金币 .
func WorldGold() -> int:
	var _fn := WorldFn("gold")
	if _fn.is_null():
		return 0
	return int(_fn.call())


# 上下文金币数的 NPC 侧别名 .
func NpcGold() -> int:
	return WorldGold()


# 上下文背包计数, 由世界侧每拍缓存后提供 .
func WorldItems() -> Dictionary:
	var _fn := WorldFn("items")
	if _fn.is_null():
		return {}
	var _raw: Variant = _fn.call()
	return _raw if _raw is Dictionary else {}


# 上下文背包计数的 NPC 侧别名 .
func CtxItems() -> Dictionary:
	return WorldItems()


# 世界侧缓存的当前任务状态字典 .
func WorldQuests() -> Dictionary:
	var _fn := WorldFn("quests")
	if _fn.is_null():
		return {}
	var _raw: Variant = _fn.call()
	return _raw if _raw is Dictionary else {}


# 上下文任务状态的 NPC 侧别名 .
func CtxQuests() -> Dictionary:
	return WorldQuests()


# 当前格是否被眩晕, 是就暂停移动和思考 .
func IsStunned(unit: Dictionary) -> bool:
	var _fn := WorldFn("stunned")
	if _fn.is_null():
		return false
	return bool(_fn.call(CellOf(unit)))


# 当前是否有战斗在进行, 战斗中暂停移动和思考 .
func BattleRunning() -> bool:
	var _fn := WorldFn("BattleActive")
	if _fn.is_null():
		return false
	return bool(_fn.call())


# -------- LOD 决策节拍 --------

# 近档每拍都问, 间隔为 0, 远档按 far 决策间隔问; 社交停顿结束那拍可强制问 .
func ShouldAsk(unit: Dictionary, delta: float) -> bool:
	if bool(unit.get("aiAskNow", false)):
		unit["aiAskNow"] = false
		unit["aiAskAcc"] = 0.0
		return true
	var _interval := DecisionInterval(unit)
	if _interval <= 0.0:
		return true
	unit["aiAskAcc"] = float(unit.get("aiAskAcc", 0.0)) + delta
	if float(unit["aiAskAcc"]) < _interval:
		return false
	unit["aiAskAcc"] = 0.0
	return true


# NPC 侧的决策节拍别名 .
func NpcShouldAsk(unit: Dictionary, delta: float) -> bool:
	return ShouldAsk(unit, delta)


# 返回当前档位的决策间隔, 单位秒 .
func DecisionInterval(unit: Dictionary) -> float:
	var _near := ViewTierNear(unit)
	if not bool(lod.get("enabled", LOD_ENABLED_DEFAULT)):
		return 0.0
	if _near:
		return maxf(float(lod.get("nearDecisionInterval", LOD_NEAR_INTERVAL_DEFAULT)), 0.0)
	return maxf(float(lod.get("farDecisionInterval", LOD_FAR_INTERVAL_DEFAULT)), 0.0)


# NPC 侧的决策间隔别名 .
func NpcDecisionInterval(unit: Dictionary) -> float:
	return DecisionInterval(unit)


# 视野档位, 0 表示近档, 在视野内或滞回内, 1 表示远档 .
func ViewTierNear(unit: Dictionary) -> bool:
	var _fn := WorldFn("ViewTier")
	if _fn.is_null():
		return true
	var _tier := int(_fn.call(CellOf(unit), bool(unit.get("aiViewNear", false))))
	unit["aiViewNear"] = _tier == 0
	return _tier == 0


# NPC 侧的视野档位别名 .
func NpcViewNear(unit: Dictionary) -> bool:
	return ViewTierNear(unit)


# -------- 情绪调制（连续量） --------

# 把情绪值从 0 到 100 映射到 0 到 1, AIMgr 没装或没有情绪层或没有该情绪时返回 0, 乘数恒为 1 .
func EmotionNorm(actor: Dictionary, name: String) -> float:
	if not AIMgr.IsLive():
		return 0.0
	var _values: Dictionary = AIMgr.Instance.EmotionValues(actor)
	return clampf(float(_values.get(name, 0.0)) / 100.0, 0.0, 1.0)


# 情绪调制走速乘数, 基础 1 加怒气加成再减惧怕减成, 下限常量防止结果为负 .
func EmotionSpeedMult(actor: Dictionary) -> float:
	var _mod: Dictionary = lod.get("modulation", {})
	var _mult := 1.0 \
		+ EmotionNorm(actor, "angry") * float(_mod.get("angerSpeedBonus", MOD_ANGER_SPEED_DEFAULT)) \
		+ EmotionNorm(actor, "fear") * float(_mod.get("fearSpeedBonus", MOD_FEAR_SPEED_DEFAULT))
	return maxf(_mult, EMOTION_SPEED_FLOOR)


# 情绪调制走速, 把 unit 的 walk 档速度设为基准乘乘数, model 是引用, 写回后下一脚起步就生效 .
func NpcApplyEmotionModulation(unit: Dictionary) -> void:
	var _model: Dictionary = unit.get("model", {})
	var _base := float(unit.get("aiSpeedBase", unit.get("walkSpeedBase", 0.0)))
	if _model.is_empty() or _base <= 0.0:
		return
	var _byMode: Dictionary = _model.get("byMode", {})
	var _ground: Dictionary = _byMode.get("ground", {})
	var _tiers: Dictionary = _ground.get("tiers", {})
	var _walk: Dictionary = _tiers.get("walk", {})
	if _walk.is_empty():
		return
	_walk["speed"] = _base * EmotionSpeedMult(Actor(unit))


# 计算闲逛半径, 动作 radius 缺省为 3, 再加怒气带来的半径加成 .
# 可选 radiusRef 引用分值（如 emotion.happy）：每分按 radiusScale 增减格数（心情越大走得越远）；没配或没该分值沿用固定半径 .
func NpcWanderRadius(unit: Dictionary, action: Dictionary) -> int:
	var _mod: Dictionary = lod.get("modulation", {})
	var _radius := maxi(int(round(NumOf(RngOf(unit), action.get("radius"),
		WANDER_RADIUS_DEFAULT))), 1)
	var _ref := str(action.get("radiusRef", "")).strip_edges()
	if not _ref.is_empty() and _ref.begins_with("emotion.") and AIMgr.IsLive():
		var _scores: Dictionary = AIMgr.Instance.EmotionValues(Actor(unit))
		var _name := _ref.trim_prefix("emotion.")
		if _scores.has(_name):
			_radius = maxi(int(round(float(_radius) + float(_scores[_name])
				* NpcNum(action.get("radiusScale"), 0.0))), 1)
	_radius += int(roundf(EmotionNorm(Actor(unit), "angry")
		* float(_mod.get("angerWanderRadiusBonus", MOD_ANGER_RADIUS_DEFAULT))))
	return maxi(_radius, 1)


# 按单位当前动作算闲逛半径 .
func WanderRadius(unit: Dictionary) -> int:
	return NpcWanderRadius(unit, ActionOf(unit))


# 迈步速度, 等于动作基础速度乘以情绪调制乘数 .
func Speed(unit: Dictionary) -> float:
	return SpeedBase(unit) * EmotionSpeedMult(Actor(unit))


# 迈步速度的动作取值段, 行为树 speed 参数优先, 没写就按动作类别取缺省 .
func SpeedBase(unit: Dictionary) -> float:
	var kind := KindOf(unit)
	match kind:
		"wander":
			return Param(unit, "speed", WANDER_SPEED_DEFAULT)
		"chase", "engage":
			return Param(unit, "speed", CHASE_SPEED_DEFAULT)
		"goto":
			return Param(unit, "speed", GOTO_SPEED_DEFAULT)
		"flee":
			return Param(unit, "speed", FLEE_SPEED_DEFAULT)
		"follow":
			return Param(unit, "speed", FOLLOW_SPEED_DEFAULT)
		"home":
			return Param(unit, "speed", HOME_SPEED_DEFAULT)
		_:
			return Param(unit, "speed", CHASE_SPEED_DEFAULT)


# -------- 移动与迈步 --------

# 是否正在移动: 步进模式看迈步状态, 控制器模式问控制器 .
func IsMoving(unit: Dictionary) -> bool:
	if StepMode(unit):
		var _to: Vector2i = unit.get("stepTo", Vector2i(-1, -1))
		return _to.x >= 0
	var _control: Variant = unit.get("control", null)
	if _control == null:
		return false
	if _control is Object and _control.has_method("IsMoving"):
		return bool(_control.IsMoving())
	return false


# 校验寻路结果, 起点必须是脚下这格, 沿途每格都必须可站 .
func ValidPath(unit: Dictionary, toCell: Vector2i) -> Array:
	var _cell := CellOf(unit)
	var _walk := PathCells(_cell, toCell)
	if _walk.size() < 2 or _walk[0] != _cell:
		return []
	for _i in range(1, _walk.size()):
		var _step: Vector2i = _walk[_i]
		if not CellFree(unit, _step):
			return []
	return _walk


# 开始走一条路线, 首元素必须是脚下这格 .
func StartPath(unit: Dictionary, walk: Array) -> void:
	if walk.size() < 2:
		return
	unit["path"] = walk
	unit["pathI"] = 0
	BeginStep(unit, walk[1])


# 开始迈出一步, 按格间像素距离和当前速度算出整步时长 .
func BeginStep(unit: Dictionary, toCell: Vector2i) -> void:
	unit["stepTo"] = toCell
	unit["stepT"] = 0.0
	var _dist := 98.0
	var _stepFn := WorldFn("StepPixels")
	if not _stepFn.is_null():
		var _raw: Variant = _stepFn.call(CellOf(unit), toCell)
		if _raw is int or _raw is float:
			_dist = maxf(float(_raw), 1.0)
	unit["stepDur"] = maxf(_dist / maxf(Speed(unit), 1.0), 0.04)


# 推进当前这一步, 屏幕位置按棋子实际尺寸在两端插值, 到点才落账 .
func AdvanceStep(unit: Dictionary, delta: float) -> void:
	var _stepTo: Vector2i = unit.get("stepTo", Vector2i(-1, -1))
	if _stepTo.x < 0:
		return
	var _cell := CellOf(unit)
	var _stepT := float(unit.get("stepT", 0.0)) + delta
	unit["stepT"] = _stepT
	var _stepDur := float(unit.get("stepDur", 0.0))
	var _frac := clampf(_stepT / maxf(_stepDur, 0.001), 0.0, 1.0)
	var _token := TokenOf(unit)
	if _token != null:
		var _size: Vector2 = _token.size
		_token.position = Pos(_cell, _size).lerp(Pos(_stepTo, _size), _frac)
		FaceTokenStep(unit, _token, _stepTo - _cell)
	if _stepT < _stepDur:
		return
	var _moveFn := WorldFn("move")
	if not _moveFn.is_null() and bool(_moveFn.call(unit.get("obj", {}), _cell, _stepTo)):
		unit["cell"] = _stepTo
		unit["pathI"] = int(unit.get("pathI", 0)) + 1
	else:
		StopWalk(unit)
		unit["stepTo"] = Vector2i(-1, -1)
		unit["stepT"] = 0.0
		SnapToken(unit)
		unit["aiRepath"] = RETRY_SECONDS
		return
	var _after := TokenOf(unit)
	if _after != null:
		_after.position = Pos(CellOf(unit), _after.size)
	unit["stepTo"] = Vector2i(-1, -1)
	unit["stepT"] = 0.0
	var _path: Array = unit.get("path", [])
	var _index := int(unit.get("pathI", 0))
	if _index + 1 < _path.size():
		# 追人途中目标换格, 这一步走完就作废剩余路径, 下一步按新目标重算 .
		var kind := KindOf(unit)
		if (kind == "chase" or kind == "engage") and TargetCell(unit) != chaseTargetOf(unit):
			_path.clear()
			unit["path"] = []
			unit["pathI"] = 0
			return
		BeginStep(unit, _path[_index + 1])
	else:
		_path.clear()
		unit["path"] = []
		unit["pathI"] = 0
		if KindOf(unit) == "wander":
			unit["aiIdle"] = WALK_LOGIC.PauseSeconds(RngOf(unit), ActionOf(unit),
				WANDER_PAUSE_DEFAULT)


# 不再迈新步, 清空当前路线 .
func StopWalk(unit: Dictionary) -> void:
	unit["path"] = []
	unit["pathI"] = 0


# 把棋子收回脚下格心, 只在不该继续插值时用, 比如销毁或换图 .
func SnapToken(unit: Dictionary) -> void:
	var _token := TokenOf(unit)
	if _token != null:
		_token.position = Pos(CellOf(unit), _token.size)


# 取当前追逐路径对应的目标格 .
func chaseTargetOf(unit: Dictionary) -> Vector2i:
	var _raw: Variant = unit.get("chaseTarget", Vector2i(-1, -1))
	return _raw if _raw is Vector2i else Vector2i(-1, -1)


# 控制器模式走一条到目标格的路, 路被挡或目标无效时返回 false .
func WalkTo(unit: Dictionary, target: Vector2i) -> bool:
	if target.x < 0:
		return false
	if StepMode(unit):
		var _walk := ValidPath(unit, target)
		if _walk.is_empty():
			return false
		StartPath(unit, _walk)
		return true
	var _control: Variant = unit.get("control", null)
	var _token: Variant = unit.get("token", null)
	if _control == null or _token == null or not (_token is Control) or _control.IsMoving():
		return false
	if world == null or WorldFn("path").is_null() or WorldFn("occupied").is_null():
		return false
	var _cell := CellOf(unit)
	var _path := PathCells(_cell, target)
	if _path.size() < 2:
		return false
	for _rawCell in _path:
		var _step: Vector2i = _rawCell
		if _step != _cell and OccupiedAt(_step):
			return false
	_control.RequestMove(_path, (_token as Control).position)
	unit["timer"] = 0.0
	return true


# 让控制器走一条到目标格的路的 NPC 侧别名 .
func NpcWalkTo(unit: Dictionary, target: Vector2i) -> bool:
	return WalkTo(unit, target)


# 朝目标格转向: 步进模式按左右翻转, 控制器模式交给世界门面 SetFacing .
func FaceTo(unit: Dictionary, target: Vector2i) -> void:
	var _cell := CellOf(unit)
	if target.x < 0 or _cell.x < 0:
		return
	if StepMode(unit):
		var _token := TokenOf(unit)
		if _token != null:
			FaceTokenStep(unit, _token, target - _cell)
		return
	var _fn := WorldFn("SetFacing")
	if _fn.is_null():
		return
	_fn.call(unit, WORLD_LOGIC.FacingDir(_cell, target))


# 让 NPC 面向目标格 .
func NpcFaceTo(unit: Dictionary, target: Vector2i) -> void:
	FaceTo(unit, target)


# 朝向和 NPC 同一套逻辑, 只翻左右, 同方向不重复写 .
func FaceTokenStep(unit: Dictionary, token: Control, step: Vector2i) -> void:
	var _dir := WORLD_LOGIC.FacingDir(Vector2i.ZERO, step)
	if _dir == 0 or _dir == int(unit.get("facing", 0)):
		return
	unit["facing"] = _dir
	if token != null:
		var _sprite := token.get_node_or_null("Sprite") as TextureRect
		if _sprite != null:
			_sprite.flip_h = _dir > 0


# 视野事件: 英雄进入半径发 enter, 超出半径加滞回发 exit, 只发消息不驱动 AI .
func TickHeroSight(unit: Dictionary) -> void:
	if world == null or CellOf(unit).x < 0:
		return
	var _hero := HeroCell()
	if _hero.x < 0:
		return
	var _radius := SightRadius(unit)
	var _distance := Vector2(_hero - CellOf(unit)).length()
	var _watching := bool(unit.get("watchingHero", false))
	var _cb := WorldFn("SightChanged")
	var _handle: Variant = unit.get("_brainHandle", self)
	if not _watching:
		if _distance <= _radius:
			unit["watchingHero"] = true
			if not _cb.is_null():
				_cb.call(unit.get("obj", {}), true, _handle)
	elif _distance > _radius + SIGHT_EXIT_MARGIN:
		unit["watchingHero"] = false
		if not _cb.is_null():
			_cb.call(unit.get("obj", {}), false, _handle)


# 取视野半径, 优先物件自带值, 再问 AI 服务, 再问世界, 最后用缺省 .
func SightRadius(unit: Dictionary) -> float:
	var _cached := float(unit.get("sightRadiusCached", -1.0))
	if _cached > 0.0:
		return _cached
	var _radius := 0.0
	var _obj: Dictionary = unit.get("obj", {})
	var _explicit := float(_obj.get("sightRadius", 0.0))
	if _explicit > 0.0:
		_radius = _explicit
	elif service != null and service.has_method("SightRadius"):
		_radius = float(service.SightRadius(str(unit.get("ai", ""))))
	if _radius <= 0.0:
		var _fn := WorldFn("SightRadius")
		if not _fn.is_null():
			_radius = maxf(0.0, float(_fn.call()))
	if _radius <= 0.0:
		_radius = SIGHT_RADIUS_DEFAULT
	unit["sightRadiusCached"] = _radius
	return _radius


# 清掉正在看英雄的状态, 新玩家角色挂上来时先让下一次视野检查重发进入事件 .
func ResetHeroSight(unit: Dictionary) -> void:
	if bool(unit.get("watchingHero", false)) and world != null:
		var _cb := WorldFn("SightChanged")
		if not _cb.is_null():
			_cb.call(unit.get("obj", {}), false, unit.get("_brainHandle", self))
	unit["watchingHero"] = false


# -------- 每拍驱动与动作分派 --------

# NPC 侧每拍入口: 社交停顿/情绪调制/分档询问/切状态/执行当前动作 .
func TickNpcAI(unit: Dictionary, delta: float) -> void:
	unit["aiIdle"] = maxf(float(unit.get("aiIdle", 0.0)) - delta, 0.0)
	unit["aiRepath"] = maxf(float(unit.get("aiRepath", 0.0)) - delta, 0.0)
	unit["aiActLeft"] = maxf(float(unit.get("aiActLeft", 0.0)) - delta, 0.0)
	# 上一句气泡还没念完时, 双方都站定等它念完再继续, 避免两串长气泡同时顶在头上.
	unit["aiTalkWait"] = maxf(float(unit.get("aiTalkWait", 0.0)) - delta, 0.0)
	if float(unit.get("aiTalkWait", 0.0)) > 0.0:
		unit["socialUntil"] = maxf(float(unit.get("socialUntil", 0.0)),
			float(unit.get("aiTalkWait", 0.0)) + SPEECH_HOLD_PAD)
		var _waitPartner := str(unit.get("socialPartner", ""))
		if not _waitPartner.is_empty():
			var _waitTarget := NpcPartnerById(unit, _waitPartner)
			if not _waitTarget.is_empty():
				FaceTo(unit, _waitTarget.get("cell", Vector2i(-1, -1)))
		return
	# 等待刚结束的这一拍把挂起的下一句事件投出去, 对方马上就能接话.
	NpcFlushTalkEvent(unit)
	# 情绪调制走速 (连续量), 每拍把 walk.speed 校正为基准乘乘数, 没有情绪层时乘数恒为 1.
	NpcApplyEmotionModulation(unit)
	# 社交对话停顿, 被搭话或被安抚的一方站住并面向对方, 双方都停了才像在交流.
	if NpcSocialFocusTick(unit, delta):
		return
	unit["aiHold"] = maxf(float(unit.get("aiHold", 0.0)) - delta, 0.0)
	unit["actRepeatLeft"] = maxf(float(unit.get("actRepeatLeft", 0.0)) - delta, 0.0)
	var _holdLeft := float(unit.get("aiHold", 0.0))
	# 流程步骤处于最短停留 hold 期间不问行为树，保证 stepSequence 不在同一动作内每帧重入
	var _ask := _holdLeft <= 0.0 and ShouldAsk(unit, delta)
	if _ask:
		var _reply := Ask(unit)
		var _state := str(_reply.get("state", "")).strip_edges()
		var _action: Dictionary = {}
		if _reply.get("action") is Dictionary:
			_action = _reply.get("action")
		var _nextKindRaw := str(_action.get("action", "")).strip_edges().to_lower()
		if _state.is_empty() or _nextKindRaw.is_empty():
			# AI 没给出状态时回落到随机散步, 同时撤掉生活动作视觉, NPC 恢复普通样子.
			NpcLeaveBuilding(unit)
			NpcLifeVisualExit(unit)
			NpcAIFallback(unit, delta)
			return
		if _state != StateOf(unit) or _nextKindRaw != KindOf(unit) or bool(_action.get("_restartStep", false)):
			Enter(unit, _state, _action)
	unit["aiStateTime"] = float(unit.get("aiStateTime", 0.0)) + delta
	if float(unit.get("aiRepath", 0.0)) > 0.0:
		return
	ExecKind(unit)


# 步进模式移动相位, 每帧都跑, 迈完这一步, 推进状态时间和重算与站桩计时 .
func TickUnitMotion(unit: Dictionary, delta: float) -> void:
	if world == null or CellOf(unit).x < 0:
		return
	unit["aiStateTime"] = float(unit.get("aiStateTime", 0.0)) + delta
	unit["thinkDelta"] = float(unit.get("thinkDelta", 0.0)) + delta
	TickHeroSight(unit)
	if BattleRunning() or IsStunned(unit):
		return
	AdvanceStep(unit, delta)
	UpdateWorkVisual(unit)
	unit["aiRepath"] = float(unit.get("aiRepath", 0.0)) - delta
	unit["aiIdle"] = float(unit.get("aiIdle", 0.0)) - delta
	unit["aiActLeft"] = float(unit.get("aiActLeft", 0.0)) - delta


# 步进模式思考相位, 可分帧调用, 组上下文问 AI 再按动作推进 .
func TickUnitThink(unit: Dictionary) -> void:
	if world == null or CellOf(unit).x < 0:
		return
	if BattleRunning() or IsStunned(unit):
		unit["thinkDelta"] = 0.0
		return
	var _thinkDt := float(unit.get("thinkDelta", 0.0))
	unit["thinkDelta"] = 0.0
	var _reply: Dictionary = {}
	if ShouldAsk(unit, _thinkDt):
		_reply = Ask(unit)
	if not _reply.is_empty():
		var _state := str(_reply.get("state", ""))
		var _action: Dictionary = {}
		if _reply.get("action") is Dictionary:
			_action = _reply.get("action")
		var _actionKind := str(_action.get("action", "")).to_lower().strip_edges()
		if not _state.is_empty() and (_state != StateOf(unit) or _actionKind != KindOf(unit)):
			Enter(unit, _state, _action)
	if StateOf(unit).is_empty():
		StopWalk(unit)
		return
	ExecKind(unit)


# 进入新状态, 切动作类别, 重置计时和本次随机值, 准备生活动作参数 .
func Enter(unit: Dictionary, state: String, action: Dictionary) -> void:
	WorkVisualExit(unit)
	var _step := StepMode(unit)
	var _previousKind := KindOf(unit)
	var _kind := NormalizeKind(action.get("action", FALLBACK_KIND))
	# 离开回家动作时从建筑在屋名单里移除并显形, 发一条出门消息 .
	if not _step and _kind != "home":
		NpcLeaveBuilding(unit)
	unit["aiState"] = state
	unit["aiStateTime"] = 0.0
	unit["aiKind"] = _kind
	unit["aiStepDone"] = false
	UpdateChaseOrigin(unit, _previousKind)
	unit["aiAction"] = action.duplicate(true)
	unit["aiIdle"] = 0.0
	unit["aiRepath"] = 0.0
	unit["gotoTarget"] = Vector2i(-1, -1)
	if _kind == "goto":
		unit["gotoTarget"] = ActionTarget(unit, action)
	unit["aiPoints"] = NpcPoints(action)
	unit["aiPatrolI"] = 0
	unit["aiPoint"] = ActionTarget(unit, action)
	unit["aiActLeft"] = 0.0
	unit["talkFired"] = false
	unit["sayFired"] = false
	unit["actFired"] = false
	unit["actRepeatLeft"] = 0.0
	if not _step:
		# 动作最短持续时间 (秒), 0 或缺省表示不额外锁定, 交给行为图过渡.
		unit["aiHold"] = maxf(NpcNum(action.get("hold"), 0.0), 0.0)
		# 读取动作自带的 speed 参数, 缺省按 0 处理.
		var _actionSpeed := NpcNum(action.get("speed"), 0.0)
		if _actionSpeed <= 0.0:
			_actionSpeed = float(unit.get("walkSpeedBase", 0.0))
		if _actionSpeed > 0.0:
			unit["aiSpeedBase"] = _actionSpeed
	# 摇一次本次状态的随机值, 再按动作类别准备生活参数 .
	unit["aiRoll"] = RngOf(unit).randf()
	if not _step:
		# 生活动作视觉占位, 换状态先撤旧标记和暗化, 新状态是生活动作再挂新的.
		NpcLifeVisualExit(unit)
		var _markKey := _kind
		if _kind == "useobject":
			_markKey = "useObject"
		if _kind == "perform":
			_markKey = str(action.get("anim", "")).strip_edges()
			if _markKey.is_empty():
				_markKey = str(action.get("type", "provoke")).strip_edges()
		if LIFE_ACTION_MARKS.has(_markKey):
			NpcLifeVisualEnter(unit, _markKey)
	match _kind:
		"sit":
			SetEnteredDuration(unit, action, SIT_DURATION_DEFAULT)
		"sleep":
			SetEnteredDuration(unit, action, SLEEP_DURATION_DEFAULT)
		"work":
			SetEnteredDuration(unit, action, WORK_DURATION_DEFAULT)
			unit["workDone"] = false
		"eat":
			SetEnteredDuration(unit, action, EAT_DURATION_DEFAULT)
		"useobject":
			SetEnteredDuration(unit, action, OBJECT_DURATION_DEFAULT)


# 进入状态时定时生活动作的剩余时长, 步进模式与控制器模式各自的缺省区间一致 .
func SetEnteredDuration(unit: Dictionary, action: Dictionary, fallback: Vector2) -> void:
	if StepMode(unit):
		unit["aiActLeft"] = Duration(unit, "duration", fallback)
	else:
		unit["aiActLeft"] = NpcDuration(action, fallback)


# 按动作类别分派到对应的每拍执行函数 .
func ExecKind(unit: Dictionary) -> void:
	var kind := KindOf(unit)
	match kind:
		"wander":
			TickWander(unit)
		"chase":
			TickChase(unit)
		"engage":
			TickEngage(unit)
		"home":
			TickHome(unit)
		"goto":
			TickGoto(unit)
		"flee":
			TickFlee(unit)
		"follow":
			TickNpcFollow(unit)
		"approach":
			TickNpcApproach(unit)
		"patrolroute":
			TickNpcPatrol(unit)
		"guardpoint":
			TickNpcGuard(unit)
		"face":
			TickNpcFace(unit)
		"sit":
			TickNpcTimed(unit, SIT_DURATION_DEFAULT)
		"sleep":
			TickNpcTimed(unit, SLEEP_DURATION_DEFAULT)
		"work":
			TickNpcTimed(unit, WORK_DURATION_DEFAULT)
		"eat":
			TickNpcTimed(unit, EAT_DURATION_DEFAULT)
		"useobject":
			TickNpcTimed(unit, OBJECT_DURATION_DEFAULT)
		"talk":
			if StepMode(unit):
				TickNpcFace(unit)
			else:
				TickNpcTalk(unit)
		"say":
			TickNpcSay(unit)
		"recite":
			TickNpcRecite(unit)
		"provoke":
			TickNpcProvoke(unit)
		"soothe":
			TickNpcSoothe(unit)
		"perform":
			TickNpcPerform(unit)
		"vandalize":
			TickNpcVandalize(unit)
		"hide":
			TickNpcHide(unit)
		_:
			# wait / skip / pass / none 或不认识的动作, 步进模式收住剩下的路, 控制器模式站住等下一步.
			if StepMode(unit):
				StopWalk(unit)


# 当前动作是否已完成（供流程步骤 / 业务条件 actionDone 用）：
# 移动类看“到位且不在走”，说/念/表演看“已触发且对话停顿结束”，定时生活动作看计时剩余耗尽；最短停留 hold 未到一律未完。
func ActionDone(unit: Dictionary) -> bool:
	# 单步超时兜底：动作可写 timeout（秒，默认 20；<=0 不限）防没词可说/找不到路把整件事卡死
	var _timeout := Param(unit, "timeout", 20.0)
	if _timeout > 0.0 and float(unit.get("aiStateTime", 0.0)) >= _timeout:
		return true
	if float(unit.get("aiHold", 0.0)) > 0.0:
		return false
	if bool(unit.get("aiStepDone", false)):
		return true
	if float(unit.get("socialUntil", 0.0)) > 0.0 or float(unit.get("aiTalkWait", 0.0)) > 0.0:
		return false
	var _cell := CellOf(unit)
	if _cell.x < 0:
		return false
	match KindOf(unit):
		"say", "recite":
			return bool(unit.get("sayFired", false))
		"talk":
			return bool(unit.get("talkFired", false))
		"provoke", "soothe", "perform", "vandalize":
			return bool(unit.get("actFired", false))
		"goto":
			var _point: Vector2i = unit.get("gotoTarget", Vector2i(-1, -1))
			if _point.x < 0:
				return false
			return not IsMoving(unit) and Vector2(_point - _cell).length() \
				<= maxf(Param(unit, "arrive", GOTO_ARRIVE_DEFAULT), 0.05)
		"approach":
			if IsMoving(unit):
				return false
			var _target := ResolveTargetEntity(unit, ActionOf(unit))
			if _target.is_empty():
				return false
			var _reach := maxf(Param(unit, "reach", 2.0), 0.5)
			return Vector2((_target.get("cell", _cell) as Vector2i) - _cell).length() <= _reach
		"home":
			return bool(unit.get("insideBuilding", false))
		"sit", "sleep", "work", "eat", "useobject":
			var _point: Vector2i = unit.get("aiPoint", Vector2i(-1, -1))
			if _point.x >= 0 and Vector2(_point - _cell).length() > Param(unit, "arrive", 1.0):
				return false
			return not IsMoving(unit) and float(unit.get("aiActLeft", 0.0)) <= 0.0
		"wander":
			return not IsMoving(unit) and float(unit.get("aiIdle", 0.0)) > 0.0
		"hide":
			return bool(unit.get("hidden", false)) or bool(unit.get("insideBuilding", false))
		"face":
			return true
		"wait", "skip", "pass", "none":
			return not IsMoving(unit)
		_:
			return not IsMoving(unit)


# 没有 AI 结果时的旧行为, 计时到就在出生格附近挑一格走, 保证 NPC 照样活着.
func NpcAIFallback(unit: Dictionary, delta: float) -> void:
	unit["timer"] = float(unit.get("timer", 0.0)) - delta
	if float(unit["timer"]) > 0.0:
		return
	var _target := NpcPickTarget(unit)
	if not WalkTo(unit, _target):
		unit["timer"] = RngOf(unit).randf_range(1.2, 2.6)


# -------- 选点与寻路 --------

# 在出生格半径内的空地里随机挑一个闲逛点 .
func PickWanderCell(unit: Dictionary, anchor := "home") -> Vector2i:
	var _radius := WanderRadius(unit)
	var _home: Vector2i = unit.get("home", CellOf(unit))
	var _origin := _home if anchor != "current" else CellOf(unit)
	return WALK_LOGIC.PickWanderCell(RngOf(unit), _origin, _radius,
		func(cell: Vector2i) -> bool: return CellFree(unit, cell))


# 挑选闲逛目标格, anchor 为 current 时从当前位置出发, 否则从家出发.
func NpcPickTarget(unit: Dictionary, radius := 3, anchor := "home") -> Vector2i:
	var _home: Vector2i = unit.get("home", CellOf(unit))
	var _origin := _home
	if anchor == "current":
		_origin = CellOf(unit)
	return WALK_LOGIC.PickWanderCell(RngOf(unit), _origin, radius,
		func(cell: Vector2i) -> bool: return CellFree(unit, cell))


# 在目标周围八方邻格里找离自己最近的一块空地 .
func PickApproachCell(unit: Dictionary, targetCell: Vector2i) -> Vector2i:
	var _best := Vector2i(-1, -1)
	var _bestDist := INF
	var _cell := CellOf(unit)
	for _offset: Vector2i in AROUND:
		var _candidate := targetCell + _offset
		if not CellFree(unit, _candidate):
			continue
		var _dist := Vector2(_candidate - _cell).length()
		if _dist < _bestDist:
			_best = _candidate
			_bestDist = _dist
	return _best


# 在目标正交邻格里找离自己最近的一块空地 .
func PickEdgeCell(unit: Dictionary, targetCell: Vector2i) -> Vector2i:
	var _best := Vector2i(-1, -1)
	var _bestDist := INF
	var _cell := CellOf(unit)
	for _offset: Vector2i in EDGE:
		var _candidate := targetCell + _offset
		if not CellFree(unit, _candidate):
			continue
		var _dist := Vector2(_candidate - _cell).length()
		if _dist < _bestDist:
			_best = _candidate
			_bestDist = _dist
	return _best


# 挑选逃离落点, 在 8 到 12 格的圆环里随机抽一批候选, 取离威胁比现在更远里最远的那个 .
func PickFleeCell(unit: Dictionary, threat: Vector2i) -> Vector2i:
	var _cell := CellOf(unit)
	var _best := Vector2i(-1, -1)
	var _bestFar := Vector2(threat - _cell).length()
	var _rng := RngOf(unit)
	for _attempt in range(FLEE_ATTEMPTS):
		var _angle := _rng.randf_range(0.0, TAU)
		var _radius := _rng.randf_range(FLEE_RADIUS_MIN, FLEE_RADIUS_MAX)
		var _candidate := _cell + Vector2i(roundi(cos(_angle) * _radius), roundi(sin(_angle) * _radius))
		if not CellFree(unit, _candidate):
			continue
		var _far := Vector2(_candidate - threat).length()
		if _far > _bestFar:
			_best = _candidate
			_bestFar = _far
	return _best


# 找起点周围最近的可站格, 先查起点本身, 再按切比雪夫环逐圈外扩 .
func NearestFreeNear(unit: Dictionary, origin: Vector2i) -> Vector2i:
	var _cell := CellOf(unit)
	for _radius in range(RECALL_SEARCH_RADIUS + 1):
		var _best := Vector2i(-1, -1)
		var _bestDist := INF
		for _dy in range(-_radius, _radius + 1):
			for _dx in range(-_radius, _radius + 1):
				if maxi(absi(_dx), absi(_dy)) != _radius:
					continue
				var _candidate := origin + Vector2i(_dx, _dy)
				if not CellFree(unit, _candidate):
					continue
				var _dist := Vector2(_candidate - _cell).length()
				if _dist < _bestDist:
					_best = _candidate
					_bestDist = _dist
		if _best.x >= 0:
			return _best
	return Vector2i(-1, -1)


# 回家目标,本次追逐有起点就回起点,没有才回出生格 .
func HomeTarget(unit: Dictionary) -> Vector2i:
	var _origin: Vector2i = unit.get("chaseOrigin", Vector2i(-1, -1))
	return _origin if _origin.x >= 0 else unit.get("home", CellOf(unit))


# 追逐起点只在进入一条新的追逐时快照,离开追逐和交战时清空 .
func UpdateChaseOrigin(unit: Dictionary, previousKind: String) -> void:
	var kind := KindOf(unit)
	var _origin: Vector2i = unit.get("chaseOrigin", Vector2i(-1, -1))
	if kind == "chase":
		if _origin.x < 0 or (previousKind != "chase" and previousKind != "engage"):
			unit["chaseOrigin"] = CellOf(unit)
		return
	if kind == "engage" or kind == "home":
		return
	unit["chaseOrigin"] = Vector2i(-1, -1)


# 出圈回收前回传,本次追逐有起点且还没回到起点时,瞬移到起点或最近的空格 .
func RecallBeforeDrop(unit: Dictionary) -> bool:
	var _origin: Vector2i = unit.get("chaseOrigin", Vector2i(-1, -1))
	var _cell := CellOf(unit)
	if world == null or _origin.x < 0 or _cell == _origin:
		return false
	var _target := NearestFreeNear(unit, _origin)
	if _target.x < 0:
		return false
	unit["path"] = []
	unit["pathI"] = 0
	unit["stepTo"] = Vector2i(-1, -1)
	unit["stepT"] = 0.0
	unit["stepDur"] = 0.0
	var _moveFn := WorldFn("move")
	if _moveFn.is_null() or not bool(_moveFn.call(unit.get("obj", {}), _cell, _target)):
		return false
	unit["cell"] = _target
	SnapToken(unit)
	unit["aiIdle"] = 0.0
	unit["aiRepath"] = 0.0
	return true


# -------- 动作执行 --------

# 闲逛,在出生格半径内挑一格走过去,到了歇一下再挑下一格 .
func TickWander(unit: Dictionary) -> void:
	if StepMode(unit):
		if IsMoving(unit) or float(unit.get("aiIdle", 0.0)) > 0.0:
			return
		var _target := PickWanderCell(unit, str(ActionOf(unit).get("anchor", "home")))
		if _target.x < 0:
			unit["aiIdle"] = RETRY_SECONDS
			return
		var _walk := ValidPath(unit, _target)
		if _walk.is_empty():
			unit["aiIdle"] = RETRY_SECONDS
			return
		StartPath(unit, _walk)
		return
	if float(unit.get("aiIdle", 0.0)) > 0.0:
		return
	var _radius := WanderRadius(unit)
	var _target2 := NpcPickTarget(unit, _radius, str(ActionOf(unit).get("anchor", "home")))
	if not WalkTo(unit, _target2):
		unit["aiRepath"] = RETRY_SECONDS


# goto 动作,走到属性指定的格子,进入到达半径就站住,路不通时原地按节拍重试 .
func TickGoto(unit: Dictionary) -> void:
	var _point: Vector2i = unit.get("gotoTarget", Vector2i(-1, -1))
	if StepMode(unit):
		if _point.x < 0:
			StopWalk(unit)
			return
		if Vector2(_point - CellOf(unit)).length() <= Param(unit, "arrive", GOTO_ARRIVE_DEFAULT):
			StopWalk(unit)
			return
		if IsMoving(unit) or float(unit.get("aiRepath", 0.0)) > 0.0:
			return
		unit["aiRepath"] = RETRY_SECONDS
		WalkTo(unit, _point)
		return
	if _point.x < 0:
		return
	var _arrive := maxf(NpcNum(ActionOf(unit).get("arrive"), GOTO_ARRIVE_DEFAULT), 0.0)
	if Vector2(_point - CellOf(unit)).length() <= _arrive:
		return
	if not WalkTo(unit, _point):
		unit["aiRepath"] = RETRY_SECONDS


# 回家,走回本次追逐起点,没有追过就回出生格; NPC 到家进绑定建筑 .
func TickHome(unit: Dictionary) -> void:
	if StepMode(unit):
		var _target := HomeTarget(unit)
		if CellOf(unit) == _target:
			StopWalk(unit)
			return
		if IsMoving(unit) or float(unit.get("aiRepath", 0.0)) > 0.0:
			return
		unit["aiRepath"] = RETRY_SECONDS
		WalkTo(unit, _target)
		return
	# 家格在绑定建筑的大门口（没有绑定就是出生格），走到门口就算到家。
	var _home: Vector2i = unit.get("home", CellOf(unit))
	if CellOf(unit) == _home:
		NpcEnterBuilding(unit)
		return
	if not WalkTo(unit, _home):
		unit["aiRepath"] = RETRY_SECONDS


# 追踪和跟随的步进实现,朝目标贴身圈走,够近就收脚 .
func TickChaseTo(unit: Dictionary, stopDefault: float) -> void:
	if IsMoving(unit):
		return
	var _targetCell := ActionTargetCell(unit)
	if _targetCell.x < 0:
		StopWalk(unit)
		return
	if Vector2(_targetCell - CellOf(unit)).length() <= Param(unit, "stop", stopDefault):
		StopWalk(unit)
		return
	if float(unit.get("aiRepath", 0.0)) > 0.0:
		return
	unit["aiRepath"] = maxf(Param(unit, "repath", CHASE_REPATH_DEFAULT), 0.05)
	var _target := PickApproachCell(unit, _targetCell)
	if _target.x < 0:
		return
	var _walk := ValidPath(unit, _target)
	if not _walk.is_empty():
		unit["chaseTarget"] = _targetCell
		StartPath(unit, _walk)


# 追踪,按节拍重算到目标贴身圈的路线 .
func TickChase(unit: Dictionary) -> void:
	if StepMode(unit):
		TickChaseTo(unit, CHASE_STOP_DEFAULT)
		return
	var _targetCell := ActionTargetCell(unit)
	if _targetCell.x < 0:
		return
	var _action := ActionOf(unit)
	var _stop := maxf(NpcNum(_action.get("stop"), CHASE_STOP_DEFAULT), 0.0)
	if Vector2(_targetCell - CellOf(unit)).length() <= _stop:
		return
	var _control: Variant = unit.get("control", null)
	if _control == null or _control.IsMoving():
		return
	if float(unit.get("aiRepath", 0.0)) > 0.0:
		return
	NpcApproach(unit, _targetCell, maxf(_stop, 0.5), 3)
	if not _control.IsMoving():
		unit["aiRepath"] = maxf(NpcNum(_action.get("repath"), CHASE_REPATH_DEFAULT), 0.05)


# 跟随,跟目标保持 stop 距离,不顶上去开战,开战只有 engage 会发起 .
func TickNpcFollow(unit: Dictionary) -> void:
	if StepMode(unit):
		TickChaseTo(unit, FOLLOW_STOP_DEFAULT)
		return
	var _targetCell := ActionTargetCell(unit)
	if _targetCell.x < 0:
		return
	var _action := ActionOf(unit)
	var _stop := maxf(NpcNum(_action.get("stop"), FOLLOW_STOP_DEFAULT), 0.0)
	var _cell := CellOf(unit)
	if Vector2(_targetCell - _cell).length() <= _stop:
		return
	var _control: Variant = unit.get("control", null)
	if _control == null or _control.IsMoving():
		return
	if float(unit.get("aiRepath", 0.0)) > 0.0:
		return
	NpcApproach(unit, _targetCell, maxf(_stop, 0.5), 3)
	if not _control.IsMoving():
		unit["aiRepath"] = maxf(NpcNum(_action.get("repath"), FOLLOW_REPATH_DEFAULT), 0.05)


# 走近某人：走到目标到位距离内站住并面向对方，不发任何情绪事件也不开口.
func TickNpcApproach(unit: Dictionary) -> void:
	var _action := ActionOf(unit)
	if StepMode(unit):
		if IsMoving(unit):
			return
		var _targetCell := ActionTargetCell(unit)
		if _targetCell.x < 0:
			return
		var _reachStep := maxf(Param(unit, "reach", 2.0), 0.5)
		if Vector2(_targetCell - CellOf(unit)).length() <= _reachStep:
			StopWalk(unit)
			FaceTo(unit, _targetCell)
			return
		TickChaseTo(unit, _reachStep)
		return
	# 取到位距离, 缺省 2 格.
	var _reach := maxf(NpcNum(_action.get("reach"), 2.0), 0.5)
	# 目标：动作 target（或黑板 target.npc）/ targetTags 指定的最近实体；都没写/没命中就不动
	var _target := ResolveTargetEntity(unit, _action)
	if _target.is_empty():
		return
	var _targetCell2: Vector2i = _target.get("cell", Vector2i(-1, -1))
	if not NpcApproach(unit, _targetCell2, _reach):
		return
	FaceTo(unit, _targetCell2)


# 交战,还没贴上就继续追到共享一条边 .
func TickEngage(unit: Dictionary) -> void:
	var _targetCell := ActionTargetCell(unit)
	if _targetCell.x < 0:
		return
	var _cell := CellOf(unit)
	if absi(_targetCell.x - _cell.x) + absi(_targetCell.y - _cell.y) > ENGAGE_RADIUS:
		if StepMode(unit):
			TickEngageApproach(unit, _targetCell)
		else:
			var _control: Variant = unit.get("control", null)
			if _control == null or _control.IsMoving():
				return
			if float(unit.get("aiRepath", 0.0)) > 0.0:
				return
			NpcApproach(unit, _targetCell, 0.5, 1)
			if not _control.IsMoving():
				unit["aiRepath"] = maxf(NpcNum(ActionOf(unit).get("repath"), CHASE_REPATH_DEFAULT), 0.05)
		return
	if StepMode(unit):
		StopWalk(unit)
	else:
		FaceTo(unit, _targetCell)
	if BattleRunning():
		return


# 交战未贴边,朝目标正交邻格里最近的空格走,不按追踪的停步圈收脚 .
func TickEngageApproach(unit: Dictionary, targetCell: Vector2i) -> void:
	if IsMoving(unit) or float(unit.get("aiRepath", 0.0)) > 0.0:
		return
	unit["aiRepath"] = maxf(Param(unit, "repath", CHASE_REPATH_DEFAULT), 0.05)
	var _target := PickEdgeCell(unit, targetCell)
	if _target.x < 0:
		return
	var _walk := ValidPath(unit, _target)
	if not _walk.is_empty():
		unit["chaseTarget"] = targetCell
		StartPath(unit, _walk)


# 逃离,没在走时挑一个离威胁更远,图内可站,离自己 8 到 12 格的格子走过去 .
func TickFlee(unit: Dictionary) -> void:
	if IsMoving(unit):
		return
	var _threat := ActionTargetCell(unit)
	if _threat.x < 0:
		return
	var _target := PickFleeCell(unit, _threat)
	if StepMode(unit):
		if _target.x < 0:
			unit["aiRepath"] = RETRY_SECONDS
			return
		var _walk := ValidPath(unit, _target)
		if _walk.is_empty():
			unit["aiRepath"] = RETRY_SECONDS
			return
		StartPath(unit, _walk)
		return
	if not WalkTo(unit, _target):
		unit["aiRepath"] = RETRY_SECONDS


# 多点巡逻,按点列循环走,每到一个点歇 wait 秒 .
func TickNpcPatrol(unit: Dictionary) -> void:
	var _points: Array = unit.get("aiPoints", [])
	var _step := StepMode(unit)
	var _action := ActionOf(unit)
	if _step:
		if _points.is_empty():
			StopWalk(unit)
			return
		if float(unit.get("aiIdle", 0.0)) > 0.0:
			return
		var _index := clampi(int(unit.get("aiPatrolI", 0)), 0, _points.size() - 1)
		var _target: Vector2i = _points[_index]
		if Vector2(_target - CellOf(unit)).length() <= Param(unit, "arrive", 1.0):
			unit["aiIdle"] = Duration(unit, "wait", PATROL_WAIT_DEFAULT)
			unit["aiPatrolI"] = (_index + 1) % _points.size()
			return
		if IsMoving(unit) or float(unit.get("aiRepath", 0.0)) > 0.0:
			return
		unit["aiRepath"] = RETRY_SECONDS
		WalkTo(unit, _target)
		return
	if _points.is_empty():
		return
	if float(unit.get("aiIdle", 0.0)) > 0.0:
		return
	var _index2 := clampi(int(unit.get("aiPatrolI", 0)), 0, _points.size() - 1)
	var _target2: Vector2i = _points[_index2]
	if Vector2(_target2 - CellOf(unit)).length() <= 1.0:
		unit["aiIdle"] = NpcRange(_action.get("wait", null), Vector2(1.0, 3.0))
		unit["aiPatrolI"] = (_index2 + 1) % _points.size()
		return
	if not WalkTo(unit, _target2):
		unit["aiRepath"] = RETRY_SECONDS


# 驻点,先走到点位站住,再警戒附近目标（按动作 target/targetTags/黑板目标解析, 怪没写走怪物门面目标） .
func TickNpcGuard(unit: Dictionary) -> void:
	var _point: Vector2i = unit.get("aiPoint", Vector2i(-1, -1))
	var _step := StepMode(unit)
	if _step:
		if _point.x < 0:
			StopWalk(unit)
			return
		if Vector2(_point - CellOf(unit)).length() > Param(unit, "arrive", 1.0):
			if IsMoving(unit) or float(unit.get("aiRepath", 0.0)) > 0.0:
				return
			unit["aiRepath"] = RETRY_SECONDS
			WalkTo(unit, _point)
			return
		StopWalk(unit)
	elif _point.x < 0:
		return
	elif Vector2(_point - CellOf(unit)).length() > 1.0:
		if not WalkTo(unit, _point):
			unit["aiRepath"] = RETRY_SECONDS
		return
	# 到点后：目标进警戒半径就转向（居民没写目标不转, 不再默认主角）
	var _targetCell := ActionTargetCell(unit)
	var _alert := NpcNum(ActionOf(unit).get("alert"), GUARD_ALERT_DEFAULT)
	if _targetCell.x < 0 or Vector2(_targetCell - _point).length() > _alert:
		return
	if _step:
		var _token := TokenOf(unit)
		if _token != null:
			FaceTokenStep(unit, _token, _targetCell - CellOf(unit))
	else:
		FaceTo(unit, _targetCell)


# 转向,面向目标点或当前动作目标（target / targetTags / 黑板目标解析出的最近实体）.
func TickNpcFace(unit: Dictionary) -> void:
	var _step := StepMode(unit)
	if _step:
		StopWalk(unit)
	var _action := ActionOf(unit)
	var _target: Vector2i = unit.get("aiPoint", Vector2i(-1, -1))
	var _hasTargetParam := not str(_action.get("target", "")).strip_edges().is_empty() \
		or not ScopeTags(_action.get("targetTags", null)).is_empty()
	# 写了目标参数或没给指定点 → 按动作目标解析实体；都没有就不动（旧 "actor" 不再默认主角）
	if _hasTargetParam or _target.x < 0:
		_target = ActionTargetCell(unit)
	if _target.x < 0:
		return
	if _step:
		var _token := TokenOf(unit)
		if _token != null:
			FaceTokenStep(unit, _token, _target - CellOf(unit))
	else:
		FaceTo(unit, _target)


# 定时生活动作 (坐/睡/工作/吃/用物件), 可选点位先走过去, 站住计时, 计时到重来一轮 .
func TickNpcTimed(unit: Dictionary, fallback: Vector2) -> void:
	var _action := ActionOf(unit)
	if StepMode(unit):
		var _point: Vector2i = unit.get("aiPoint", Vector2i(-1, -1))
		if KindOf(unit) == "work" and _point.x < 0 and IsEliteMonster(unit):
			var _wp := WorldFn("WorkPoint")
			if not _wp.is_null():
				var _rawPoint: Variant = _wp.call(unit.get("obj", {}))
				if _rawPoint is Vector2i:
					_point = _rawPoint
					unit["aiPoint"] = _rawPoint
		if _point.x >= 0 and Vector2(_point - CellOf(unit)).length() > Param(unit, "arrive", 1.0):
			if IsMoving(unit) or float(unit.get("aiRepath", 0.0)) > 0.0:
				return
			unit["aiRepath"] = RETRY_SECONDS
			WalkTo(unit, _point)
			return
		StopWalk(unit)
		if float(unit.get("aiActLeft", 0.0)) <= 0.0:
			if KindOf(unit) == "work" and not bool(unit.get("workDone", false)):
				unit["workDone"] = true
				var _consume := WorldFn("ConsumeResource")
				if not _consume.is_null():
					_consume.call(unit.get("obj", {}))
			unit["aiActLeft"] = Duration(unit, "duration", fallback)
		return
	var _point2: Vector2i = unit.get("aiPoint", Vector2i(-1, -1))
	if _point2.x >= 0 and Vector2(_point2 - CellOf(unit)).length() > 1.0:
		if not WalkTo(unit, _point2):
			unit["aiRepath"] = RETRY_SECONDS
		return
	if float(unit.get("aiActLeft", 0.0)) <= 0.0:
		# 记一次本轮完成锁存，防止决策节拍晚于计时归零时错过完成瞬间
		unit["aiStepDone"] = true
		unit["aiActLeft"] = NpcDuration(_action, fallback)


# 工作表现,工作状态下让精灵摆动并挂上工字标记 .
func UpdateWorkVisual(unit: Dictionary) -> void:
	if KindOf(unit) != "work":
		WorkVisualExit(unit)
		return
	var _token := TokenOf(unit)
	var _sprite: TextureRect = null
	if _token != null:
		_sprite = _token.get_node_or_null("Sprite") as TextureRect
	if _token == null or _sprite == null:
		WorkVisualExit(unit)
		return
	var _workToken: Variant = unit.get("workToken", null)
	var _workSprite: Variant = unit.get("workSprite", null)
	if _workToken != _token or _workSprite != _sprite:
		WorkVisualExit(unit)
		unit["workToken"] = _token
		unit["workSprite"] = _sprite
		unit["workBaseRotation"] = _sprite.rotation
		unit["workBasePosition"] = _sprite.position
		var _oldMark := _token.get_node_or_null("MonsterWorkMark") as Label
		if _oldMark != null:
			_oldMark.queue_free()
		var _mark := Label.new()
		_mark.name = "MonsterWorkMark"
		_mark.text = "工"
		_mark.add_theme_font_size_override("font_size", 12)
		_mark.add_theme_color_override("font_color", Color(1.0, 0.92, 0.6))
		_mark.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
		_mark.add_theme_constant_override("outline_size", 3)
		_mark.position = Vector2(_token.size.x * 0.5 - 12.0, -26.0)
		_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_token.add_child(_mark)
		unit["workMark"] = _mark
	var _phase := float(unit.get("aiStateTime", 0.0)) * 8.0
	var _baseRot: float = unit.get("workBaseRotation", 0.0)
	var _basePos: Vector2 = unit.get("workBasePosition", Vector2.ZERO)
	_sprite.rotation = _baseRot + sin(_phase) * 0.035
	_sprite.position = _basePos + Vector2(0.0, absf(sin(_phase)) * 2.0)


# 退出工作表现,还原精灵旋转和位置并移除工字标记 .
func WorkVisualExit(unit: Dictionary) -> void:
	var _sprite: Variant = unit.get("workSprite", null)
	if is_instance_valid(_sprite):
		var _baseRot: float = unit.get("workBaseRotation", 0.0)
		var _basePos: Vector2 = unit.get("workBasePosition", Vector2.ZERO)
		(_sprite as TextureRect).rotation = _baseRot
		(_sprite as TextureRect).position = _basePos
	var _mark: Variant = unit.get("workMark", null)
	if is_instance_valid(_mark):
		(_mark as Label).queue_free()
	unit["workToken"] = null
	unit["workSprite"] = null
	unit["workMark"] = null


# 交谈, 目标（身份 / 类别多选 / 黑板目标）进入触发距离时发一次 NPC 交谈请求事件.
func TickNpcTalk(unit: Dictionary) -> void:
	var _action := ActionOf(unit)
	var _target := ResolveTargetEntity(unit, _action)
	if _target.is_empty():
		return
	var _targetCell: Vector2i = _target.get("cell", Vector2i(-1, -1))
	var _dist := NpcNum(_action.get("dist"), TALK_DIST_DEFAULT)
	if Vector2(_targetCell - CellOf(unit)).length() > _dist:
		return
	FaceTo(unit, _targetCell)
	if bool(unit.get("talkFired", false)):
		return
	var _row: Dictionary = unit.get("row", {})
	var _obj: Dictionary = unit.get("obj", {})
	var _dialogue := str(_row.get("dialogue", ""))
	if _row.is_empty() or _dialogue.is_empty():
		return
	unit["talkFired"] = true
	var _talkFn := WorldFn("talk")
	if _talkFn.is_null():
		return
	_talkFn.call({
		"npcId": str(_obj.get("variant", "")),
		"dialogue": _dialogue,
		"ai": str(_row.get("ai", "")),
		"quest": str(_row.get("quest", "")),
		"name": str(_row.get("name", _obj.get("name", "路人"))),
		"portrait": str(_row.get("portrait", "")),
		"object": _obj,
	})


# -------- 说一句 --------
# say 执行分支, 切到新状态时只说一次, 同状态不重复刷屏.
func TickNpcSay(unit: Dictionary) -> void:
	if bool(unit.get("sayFired", false)):
		return
	var _action := ActionOf(unit)
	var _lineId := str(_action.get("line", "")).strip_edges()
	if _lineId.is_empty():
		return
	var _sayFn := WorldFn("SayLine")
	if _sayFn.is_null():
		return
	var _dist := maxf(NpcNum(_action.get("dist"), SOCIAL_SCAN_RADIUS), 0.5)
	var _needTarget := bool(_action.get("needTarget", false))
	var _speakerId := str((unit.get("obj", {}) as Dictionary).get("id", ""))
	var _targetId := ""
	var _targetCell := Vector2i(-1, -1)
	# 显式写了目标（身份键）：按附近实体解析，目标不在附近就不认
	var _rawTarget := str(_action.get("target", "")).strip_edges()
	if _rawTarget == "actor":
		_rawTarget = ""
	if not _rawTarget.is_empty():
		var _hit := ResolveTargetEntity(unit, {"target": _rawTarget, "dist": _dist})
		if not _hit.is_empty():
			_targetId = str(_hit.get("id", ""))
			_targetCell = _hit.get("cell", Vector2i(-1, -1))
	# 没写目标：优先回应事件来源（被搭话 / 对话事件驱动）
	if _targetId.is_empty() and _rawTarget.is_empty() and AIMgr.IsLive() \
			and AIMgr.Instance.has_method("PendingEventSource"):
		var _sourceUid := str(AIMgr.Instance.PendingEventSource(Actor(unit))).strip_edges()
		var _idFn := WorldFn("NpcIdOfUid")
		if not _sourceUid.is_empty() and not _idFn.is_null():
			_targetId = str(_idFn.call(_sourceUid)).strip_edges()
	# 再退到行为树黑板当前目标（relationNear 等条件写入的 target.npc），同样要求真在附近
	if _targetId.is_empty() and _rawTarget.is_empty() and AIMgr.IsLive() \
			and AIMgr.Instance.has_method("Blackboard"):
		var _bb: Dictionary = AIMgr.Instance.Blackboard(Actor(unit))
		var _bbTarget := str(_bb.get("target.npc", "")).strip_edges()
		if not _bbTarget.is_empty():
			var _hit2 := ResolveTargetEntity(unit, {"target": _bbTarget, "dist": _dist})
			if not _hit2.is_empty():
				_targetId = str(_hit2.get("id", ""))
				_targetCell = _hit2.get("cell", Vector2i(-1, -1))
	# 需要明确目标但周围没有这个人：不说空话，直接收住本步
	if _needTarget and _targetId.is_empty():
		unit["sayFired"] = true
		return
	unit["sayFired"] = true
	if not _targetId.is_empty():
		if _targetCell.x >= 0:
			FaceTo(unit, _targetCell)
		else:
			var _target := NpcPartnerById(unit, _targetId)
			if not _target.is_empty():
				FaceTo(unit, _target.get("cell", Vector2i(-1, -1)))
	var _meta: Dictionary = {}
	var _raw: Variant = _sayFn.call(_speakerId, _lineId, _targetId)
	if _raw is Dictionary:
		_meta = _raw
	if AIMgr.IsLive() and AIMgr.Instance.has_method("ConsumeEvent"):
		AIMgr.Instance.ConsumeEvent(Actor(unit))
	var _seconds := float(_meta.get("seconds", 3.2))
	NpcHoldSpeech(unit, _targetId, _seconds)
	if bool(_meta.get("expectsResponse", false)) and not _targetId.is_empty():
		unit["aiTalkWait"] = maxf(_seconds, 0.5) + SPEECH_GAP_DEFAULT
		unit["aiTalkEvent"] = {"target": _targetId,
			"event": str(_meta.get("lineId", _lineId)), "expects": true}


# 念知识：按知识类别 id 查说话人自己的类别→条目索引，有内容就说一次；
# 目标可选，写了身份/类别就找最近匹配并面向，找不到就不说；没写就对着黑板目标或独白。
func TickNpcRecite(unit: Dictionary) -> void:
	if bool(unit.get("sayFired", false)):
		return
	var _action := ActionOf(unit)
	var _typeId := IdNumber(_action.get("category", 0))
	if _typeId <= 0:
		return
	var _row: Dictionary = unit.get("row", {})
	var _obj: Dictionary = unit.get("obj", {})
	var _npcId := IdNumber(_row.get("id", 0))
	if _npcId <= 0:
		_npcId = IdNumber(_obj.get("variant", 0))
	if _npcId <= 0:
		return
	var _textFn := WorldFn("KnowledgeText")
	var _sayTextFn := WorldFn("SayText")
	if _textFn.is_null() or _sayTextFn.is_null():
		return
	# 同类别多条候选时按条目权重 + 当前情绪/性格分挑一条
	var _emotionValues: Dictionary = {}
	if AIMgr.IsLive():
		_emotionValues = AIMgr.Instance.EmotionValues(Actor(unit))
	var _personalityValues: Dictionary = {}
	if AIMgr.IsLive():
		_personalityValues = AIMgr.Instance.PersonalityValues({"npcId": _npcId})
	var _scoreValues := AILOGIC.ScoreValuesOf(_emotionValues, _personalityValues)
	var _text := str(_textFn.call(_npcId, _typeId, _scoreValues)).strip_edges()
	if _text.is_empty():
		return
	var _rawKey := str(_action.get("target", "")).strip_edges()
	var _hasTargetSpec := (not _rawKey.is_empty() and _rawKey != "actor") \
		or not ScopeTags(_action.get("targetTags", null)).is_empty()
	var _targetId := ""
	if _hasTargetSpec:
		var _target := ResolveTargetEntity(unit, _action)
		# 目标不在附近时不把流程卡死：转为独白念出（面向不变），有目标才面向对方
		if not _target.is_empty():
			_targetId = str(_target.get("id", ""))
			FaceTo(unit, _target.get("cell", Vector2i(-1, -1)))
	unit["sayFired"] = true
	var _selfId := str(_obj.get("id", ""))
	var _raw: Variant = _sayTextFn.call(_selfId, _text, _targetId)
	var _meta: Dictionary = _raw if _raw is Dictionary else {}
	var _seconds := float(_meta.get("seconds", 3.2))
	NpcHoldSpeech(unit, _targetId, _seconds)


# 说话停顿: 气泡显示期间加呼吸间隔, 说话人与听话人都站住面向对方.
func NpcHoldSpeech(unit: Dictionary, targetId: String, seconds: float) -> void:
	var _hold := maxf(seconds, 0.5) + SPEECH_GAP_DEFAULT + SPEECH_HOLD_PAD
	unit["socialUntil"] = maxf(float(unit.get("socialUntil", 0.0)), _hold)
	if targetId.is_empty():
		return
	var _holdFn := WorldFn("HoldDialogue")
	if not _holdFn.is_null():
		var _selfId := str((unit.get("obj", {}) as Dictionary).get("id", ""))
		_holdFn.call(targetId, _hold, _selfId)


# 投递下一句对话事件: 等上一句气泡念完再加呼吸间隔, 双方站定不抢话.
func NpcDeliverLine(unit: Dictionary, targetId: String, eventId: String,
		expects: bool, seconds: float) -> void:
	if targetId.is_empty() or eventId.is_empty():
		return
	var _delay := maxf(seconds, 0.5) + SPEECH_GAP_DEFAULT
	NpcHoldSpeech(unit, targetId, seconds)
	unit["aiTalkWait"] = _delay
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
	var _actorFn := WorldFn("ActorOfNpc")
	var _deliverFn := WorldFn("DeliverEvent")
	if _actorFn.is_null() or _deliverFn.is_null():
		return
	var _targetActor: Dictionary = _actorFn.call(str(_event.get("target", "")))
	if _targetActor.is_empty():
		return
	_deliverFn.call(_targetActor, str(_event.get("event", "")), Actor(unit), true)


# -------- 社交动作 --------
# 取视图接口的近邻快照, 只含 NPC.
func ScanNpcs(unit: Dictionary) -> Array:
	var _fn := WorldFn("NpcScan")
	if _fn.is_null():
		return []
	var _cell := CellOf(unit)
	if _cell.x < 0:
		return []
	var _radius := float(lod.get("npcSocialScanRadius", SOCIAL_SCAN_RADIUS))
	var _raw: Variant = _fn.call(_cell, _radius)
	return _raw if _raw is Array else []


# 取视图接口的近邻快照, 只含可破坏物, type 为 prop.
func ScanProps(unit: Dictionary) -> Array:
	var _fn := WorldFn("PropScan")
	if _fn.is_null():
		return []
	var _cell := CellOf(unit)
	if _cell.x < 0:
		return []
	var _radius := float(lod.get("npcSocialScanRadius", SOCIAL_SCAN_RADIUS))
	var _raw: Variant = _fn.call(_cell, _radius)
	return _raw if _raw is Array else []


# 找半径内最近的其他 NPC, 可按发怒状态和指定变体过滤.
func NearestNpc(unit: Dictionary, angryOnly: bool, radius: float, targetKey := "") -> Dictionary:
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


# 找半径内最近的可破坏物, type 为 prop.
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


# 走到目标格的 reach 距离内, 先找目标周围可用落脚格再寻路.
func NpcApproach(unit: Dictionary, target: Vector2i, reach: float, ringMax: int = 2) -> bool:
	var _cell := CellOf(unit)
	if target.x < 0 or _cell.x < 0:
		return false
	if Vector2(target - _cell).length() <= reach:
		return true
	if StepMode(unit):
		return false
	var _control: Variant = unit.get("control", null)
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
	if not WalkTo(unit, _bestCell):
		unit["aiRepath"] = RETRY_SECONDS
	return false


# 发一条情绪事件, 走视图接口的情绪事件回调.
func NpcFireEmotion(npcId: String, eventId: String, sourceId := "", focusSeconds := 0.0) -> void:
	if npcId.is_empty():
		return
	var _fn := WorldFn("EmotionEvent")
	if _fn.is_null():
		return
	var _payload := {"event": eventId, "npcId": npcId}
	if not sourceId.is_empty():
		_payload["sourceId"] = sourceId
		if focusSeconds > 0.0:
			_payload["focusSeconds"] = focusSeconds
	_fn.call(_payload)


# 当前受控角色的角色编号（关系库按角色记事件来源），未注入回调时为空串。
func NpcControlledRoleId() -> String:
	var _fn := WorldFn("ControlledRoleId")
	if _fn.is_null():
		return ""
	return str(_fn.call()).strip_edges()


# 社交对话停顿, 被搭话或被安抚后站住并面向对方, 计时结束自动解除.
func NpcSocialFocusTick(unit: Dictionary, delta: float) -> bool:
	var _until := float(unit.get("socialUntil", 0.0)) - delta
	unit["socialUntil"] = _until
	if _until <= 0.0:
		# 从生效跨到结束的这一拍标记强制问意图, 停顿期间收到的对话事件要马上回应
		if _until + delta > 0.0:
			unit["aiAskNow"] = true
		unit.erase("socialPartner")
		unit.erase("socialRole")
		return false
	var _partnerId := str(unit.get("socialPartner", ""))
	if _partnerId.is_empty():
		return false
	var _partner := NpcPartnerById(unit, _partnerId)
	if _partner.is_empty():
		unit["aiAskNow"] = true
		unit.erase("socialPartner")
		unit.erase("socialRole")
		unit["socialUntil"] = 0.0
		return false
	FaceTo(unit, _partner.get("cell", Vector2i(-1, -1)))
	return true


# 按编号在近邻快照里找指定 NPC.
func NpcPartnerById(unit: Dictionary, partnerId: String) -> Dictionary:
	for _raw in ScanNpcs(unit):
		if not (_raw is Dictionary):
			continue
		var _entry: Dictionary = _raw
		if str(_entry.get("id", "")) == partnerId:
			return _entry
	return {}


# 社交动作是否可触发: once 型只看本状态是否发过, 否则看冷却是否到点.
func SocialReadyToFire(unit: Dictionary, action: Dictionary) -> bool:
	if bool(action.get("once", true)):
		return not bool(unit.get("actFired", false))
	return float(unit.get("actRepeatLeft", 0.0)) <= 0.0


# 挑衅动作的每拍执行（旧词条兼容入口）.
func TickNpcProvoke(unit: Dictionary) -> void:
	TickNpcPerformType(unit, "provoke")


# 安抚动作的每拍执行（旧词条兼容入口）.
func TickNpcSoothe(unit: Dictionary) -> void:
	TickNpcPerformType(unit, "soothe")


# 通用表演动作（perform）：对目标 NPC 走近 / 面向 / 一状态触发一次 / 发情绪包 / 可选说台词。
func TickNpcPerform(unit: Dictionary) -> void:
	var _action := ActionOf(unit)
	var _type := str(_action.get("type", "provoke")).strip_edges().to_lower()
	if _type.is_empty():
		_type = "provoke"
	TickNpcPerformType(unit, _type)


# 按表演类型执行：挑衅 / 安抚 / 制住 等只是参数差异，走同一套靠近与结算。
func TickNpcPerformType(unit: Dictionary, typeName: String) -> void:
	var _action := ActionOf(unit)
	var _filter := str(_action.get("targetFilter", "")).strip_edges().to_lower()
	var _angryOnly := typeName == "soothe"
	if _filter == "angry":
		_angryOnly = true
	elif _filter == "any":
		_angryOnly = false
	var _reach := maxf(NpcNum(_action.get("reach"), SOCIAL_REACH), 0.5)
	# 目标：动作 target（或黑板 target.npc）/ targetTags 指定的最近实体（soothe 默认只挑发怒的）
	var _target := ResolveTargetEntity(unit, _action, _angryOnly)
	if _target.is_empty():
		return
	var _targetCell: Vector2i = _target.get("cell", Vector2i(-1, -1))
	if not NpcApproach(unit, _targetCell, _reach):
		return
	FaceTo(unit, _targetCell)
	if not SocialReadyToFire(unit, _action):
		return
	unit["actFired"] = true
	unit["actRepeatLeft"] = maxf(NpcNum(_action.get("repeat"), 4.0), 0.2)
	var _selfId := str((unit.get("obj", {}) as Dictionary).get("id", ""))
	var _focus := maxf(NpcNum(_action.get("focus"), SOCIAL_FOCUS_DEFAULT), 0.5)
	unit["socialPartner"] = str(_target.get("id", ""))
	unit["socialUntil"] = _focus
	unit["socialRole"] = "speaker"
	var _eventDefault := "insult" if typeName == "provoke" else ("soothe" if typeName == "soothe" else "")
	var _eventId := str(_action.get("event", "")).strip_edges()
	if _eventId.is_empty():
		_eventId = _eventDefault
	if not _eventId.is_empty():
		NpcFireEmotion(str(_target.get("id", "")), _eventId, _selfId, _focus)
	var _selfDefault := "taunt" if typeName == "provoke" else ""
	var _selfEvent := str(_action.get("selfEvent", "")).strip_edges()
	if _selfEvent.is_empty():
		_selfEvent = _selfDefault
	if not _selfEvent.is_empty():
		NpcFireEmotion(_selfId, _selfEvent)
	var _lineId := str(_action.get("line", "")).strip_edges()
	var _sayFn := WorldFn("SayLine")
	if not _lineId.is_empty() and not _sayFn.is_null():
		var _meta: Dictionary = {}
		var _raw: Variant = _sayFn.call(_selfId, _lineId, str(_target.get("id", "")))
		if _raw is Dictionary:
			_meta = _raw
		NpcDeliverLine(unit, str(_target.get("id", "")), str(_meta.get("lineId", _lineId)),
			true, float(_meta.get("seconds", 3.2)))


# 搞破坏, 走到最近的可破坏物旁, witness 格内的目击 NPC 收 event 默认 attacked 表示目睹威胁.
func TickNpcVandalize(unit: Dictionary) -> void:
	var _action := ActionOf(unit)
	var _dist := NpcNum(_action.get("dist"), 5.0)
	var _reach := maxf(NpcNum(_action.get("reach"), SOCIAL_REACH), 0.5)
	var _witness := maxf(NpcNum(_action.get("witness"), VANDALIZE_WITNESS_RADIUS), 0.0)
	var _target := NearestProp(unit, _dist)
	if _target.is_empty():
		return
	var _targetCell: Vector2i = _target.get("cell", Vector2i(-1, -1))
	if not NpcApproach(unit, _targetCell, _reach):
		return
	FaceTo(unit, _targetCell)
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
		NpcFireEmotion(str(_entry.get("id", "")), _eventId, _selfId)


# 躲藏, 走回自己的家也就是出生格, 到家后把贴图和黄环一起隐藏, 等于进屋躲起来.
func TickNpcHide(unit: Dictionary) -> void:
	var _home: Vector2i = unit.get("home", Vector2i(-1, -1))
	if _home.x < 0:
		return
	if CellOf(unit) != _home:
		if not WalkTo(unit, _home):
			unit["aiRepath"] = RETRY_SECONDS
		return
	NpcHiddenEnter(unit)


# -------- 感知 fear 事件源 --------

# 世界 1Hz 拍调用, 负责英雄接近的边缘检测.
func TickPerception(unit: Dictionary) -> void:
	if not AIMgr.IsLive():
		return
	var _hero := HeroCell()
	var _cell := CellOf(unit)
	if _hero.x < 0 or _cell.x < 0:
		return
	var _radius := float(lod.get("perceiveRadiusCells", PERCEIVE_RADIUS_DEFAULT))
	var _dist := Vector2(_hero - _cell).length()
	if bool(unit.get("percepArmed", true)) and _dist <= _radius:
		unit["percepArmed"] = false
		AIMgr.Instance.ApplyEmotionEvent(Actor(unit), "attacked", NpcControlledRoleId())
		return
	if _dist > _radius + float(PERCEIVE_EDGE_CELLS):
		unit["percepArmed"] = true


# 目睹开战, 开战位置在感知半径内时同样发一次 attacked.
func PerceiveBattle(unit: Dictionary, atCell: Vector2i) -> void:
	if not AIMgr.IsLive():
		return
	var _cell := CellOf(unit)
	if atCell.x < 0 or _cell.x < 0:
		return
	if Vector2(atCell - _cell).length() > float(lod.get("perceiveRadiusCells", PERCEIVE_RADIUS_DEFAULT)):
		return
	AIMgr.Instance.ApplyEmotionEvent(Actor(unit), "attacked", NpcControlledRoleId())


# -------- 生活动作视觉与隐藏 / 进屋 --------

# 进入生活动作, 头顶挂动作字 Label, 睡觉时额外调暗贴图.
func NpcLifeVisualEnter(unit: Dictionary, kind: String) -> void:
	NpcLifeVisualExit(unit)
	var _token: Variant = unit.get("token", null)
	if _token == null or not (_token is Control):
		return
	var _markText := str(LIFE_ACTION_MARKS.get(kind, ""))
	if _markText.is_empty() and kind.to_lower() == "useobject":
		_markText = str(LIFE_ACTION_MARKS.get("useObject", ""))
	if not _markText.is_empty():
		var _mark := Label.new()
		_mark.name = "LifeActionMark"
		_mark.text = _markText
		_mark.add_theme_font_size_override("font_size", 12)
		_mark.add_theme_color_override("font_color", Color(1.0, 0.92, 0.6))
		_mark.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
		_mark.add_theme_constant_override("outline_size", 3)
		var _heroW := 0.0
		var _hs: Variant = WorldField("HeroSize")
		if _hs is Vector2:
			var _heroSize: Vector2 = _hs
			_heroW = _heroSize.x
		_mark.position = Vector2(_heroW * 0.5 - 12.0, -26.0)
		_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		(_token as Control).add_child(_mark)
		unit["lifeMark"] = _mark
	if kind == "sleep":
		var _sprite: Variant = unit.get("sprite", null)
		if _sprite != null and _sprite is TextureRect:
			(_sprite as TextureRect).modulate = LIFE_SLEEP_DIM
			unit["lifeDimmed"] = true


# 离开生活动作, 清掉动作字并恢复贴图明暗.
func NpcLifeVisualExit(unit: Dictionary) -> void:
	NpcHiddenExit(unit)
	var _mark: Variant = unit.get("lifeMark", null)
	if _mark != null and is_instance_valid(_mark):
		(_mark as Node).queue_free()
	unit.erase("lifeMark")
	if bool(unit.get("lifeDimmed", false)):
		var _sprite: Variant = unit.get("sprite", null)
		if _sprite != null and _sprite is TextureRect:
			(_sprite as TextureRect).modulate = Color(1.0, 1.0, 1.0)
	unit.erase("lifeDimmed")


# 进屋：走到绑定建筑的大门后隐藏人物，并在建筑在屋名单里记一条（id + 名字），再发进屋消息。
func NpcEnterBuilding(unit: Dictionary) -> void:
	if bool(unit.get("insideBuilding", false)):
		return
	var _bound: Variant = (unit.get("obj", {}) as Dictionary).get("homeBuilding", null)
	if not (_bound is Array) or (_bound as Array).size() < 2:
		return
	var _buildingCell := Vector2i(int((_bound as Array)[0]), int((_bound as Array)[1]))
	var _enterFn := WorldFn("NpcEnterBuilding")
	if not _enterFn.is_null():
		var _ok: Variant = _enterFn.call(unit, _buildingCell)
		if _ok is bool and not bool(_ok):
			return
	NpcHiddenEnter(unit)
	unit["insideBuilding"] = true


# 出屋：从在屋名单里移除并显形，发一条出门消息，动作切走时调用。
func NpcLeaveBuilding(unit: Dictionary) -> void:
	if not bool(unit.get("insideBuilding", false)):
		return
	var _bound: Variant = (unit.get("obj", {}) as Dictionary).get("homeBuilding", null)
	var _leaveFn := WorldFn("NpcLeaveBuilding")
	if not _leaveFn.is_null() and _bound is Array and (_bound as Array).size() >= 2:
		var _buildingCell := Vector2i(int((_bound as Array)[0]), int((_bound as Array)[1]))
		_leaveFn.call(unit, _buildingCell)
	unit.erase("insideBuilding")
	unit.erase("hidden")
	var _token: Variant = unit.get("token", null)
	if _token is Control and is_instance_valid(_token):
		(_token as Control).visible = true
	var _layer: Variant = unit.get("xrayLayer", null)
	if _layer is Control and is_instance_valid(_layer):
		(_layer as Control).visible = true


# 进入躲藏状态, 隐藏角色贴图和透视层.
func NpcHiddenEnter(unit: Dictionary) -> void:
	if bool(unit.get("hidden", false)):
		return
	unit["hidden"] = true
	var _token: Variant = unit.get("token", null)
	if _token is Control:
		(_token as Control).visible = false
	var _layer: Variant = unit.get("xrayLayer", null)
	if _layer is Control and is_instance_valid(_layer):
		(_layer as Control).visible = false


# 退出躲藏状态, 恢复角色贴图和透视层显示.
func NpcHiddenExit(unit: Dictionary) -> void:
	if not bool(unit.get("hidden", false)):
		return
	unit.erase("hidden")
	var _token: Variant = unit.get("token", null)
	if _token is Control and is_instance_valid(_token):
		(_token as Control).visible = true
	var _layer: Variant = unit.get("xrayLayer", null)
	if _layer is Control and is_instance_valid(_layer):
		(_layer as Control).visible = true


# 只对 NPC 自己身上的采样点做遮挡判定, 判断是否被前景物件挡住.
func NpcOccluded(unit: Dictionary) -> bool:
	var _token: Variant = unit.get("token", null)
	var _sprite: Variant = unit.get("sprite", null)
	if _token == null or _sprite == null:
		return false
	if not (_token is Control) or not (_sprite is TextureRect):
		return false
	if not is_instance_valid(_token) or not is_instance_valid(_sprite):
		return false
	var _texture := (_sprite as TextureRect).texture
	var _points: PackedVector2Array = unit.get("occPoints", PackedVector2Array())
	if _texture == null or _points.is_empty():
		return false
	var _flip := (_sprite as TextureRect).flip_h
	var _centerX := (_sprite as TextureRect).position.x + (_sprite as TextureRect).size.x * 0.5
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
	var _tokenPos := (_token as Control).position
	var _npcRect := Rect2(_tokenPos + Vector2(_minX, _minY),
		Vector2(_maxX - _minX, _maxY - _minY))
	for _child in WorldObjectChildren():
		if _child == _token or not (_child is Control):
			continue
		var _occ := _child as Control
		if not _occ.visible or not WorldDrawsInFront(_occ, _token as Control):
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
			if WorldAlphaAt(_occTex, _drawn, _tokenPos + _local - _occ.position) > 0.35:
				_covered += 1
				if _covered >= 3:
					return true
	return false


# -------- 世界接口取数（遮挡判定） --------

# 取遮挡判定候选, 即物件层的扁平子节点列表.
func WorldObjectChildren() -> Array:
	var _fn := WorldFn("ObjectChildren")
	if _fn.is_null():
		return []
	var _raw: Variant = _fn.call()
	return _raw if _raw is Array else []


# 判断前景物件是否画在角色前面.
func WorldDrawsInFront(occ: Control, token: Control) -> bool:
	var _fn := WorldFn("DrawsInFront")
	if _fn.is_null():
		return false
	return bool(_fn.call(occ, token))


# 采样物件贴图在指定位置的 alpha 值.
func WorldAlphaAt(texture: Texture2D, drawn: Rect2, local: Vector2) -> float:
	var _fn := WorldFn("AlphaAt")
	if _fn.is_null():
		return 0.0
	return float(_fn.call(texture, drawn, local))
