extends RefCounted

# 情绪纯计算层：每 actor 一份情绪值，事件加减 + 性格系数 + 随时间衰减。
# 它是唯一写情绪的地方；AIService 只负责节拍调用、事件入口和往黑板的只读镜像。

# 情绪值封顶（0–100）。当前情绪 = 超阈值里最高的一项，否则 calm。
const MAX_VALUE := 100.0
# 情绪默认阈值 .
const DEFAULT_THRESHOLD := 50.0
# 每分钟默认衰减 .
const DEFAULT_DECAY_PER_MINUTE := 2.0

# 情绪规则表 .
var ruleTable: Dictionary = {}
# actor key -> {emotion: value}
var values: Dictionary = {}


# 装配规则并清空数值 .
func Setup(rules: Dictionary) -> void:
	ruleTable = rules.duplicate(true)
	values.clear()


# 清空情绪数值 .
func Clear() -> void:
	values.clear()


# 事件入口：按事件表加减，性格系数按情绪名缩放；未知事件无效果。
func ApplyEvent(actorKey: String, eventId: String, coeffs: Dictionary = {}) -> void:
	if actorKey.is_empty():
		return
	var _events: Variant = ruleTable.get("events", {})
	if not (_events is Dictionary) or not (_events as Dictionary).has(eventId):
		return
	var _deltas: Variant = (_events as Dictionary)[eventId]
	if not (_deltas is Dictionary):
		return
	var _board := Values(actorKey)
	for _rawName in (_deltas as Dictionary).keys():
		var _name := str(_rawName)
		var _delta := float((_deltas as Dictionary)[_rawName])
		var _coeff := 1.0
		var _rawCoeff: Variant = coeffs.get(_name, null)
		if _rawCoeff is int or _rawCoeff is float:
			_coeff = float(_rawCoeff)
		_board[_name] = clampf(float(_board.get(_name, 0.0)) + _delta * _coeff, 0.0, MAX_VALUE)


# 按现实秒衰减；每情绪各自回落到 0。
func Tick(deltaSeconds: float) -> void:
	if deltaSeconds <= 0.0:
		return
	var _perMinute := float(ruleTable.get("decayPerMinute", DEFAULT_DECAY_PER_MINUTE))
	var _amount := maxf(_perMinute, 0.0) * deltaSeconds / 60.0
	if _amount <= 0.0:
		return
	for _key in values.keys():
		var _board: Dictionary = values[_key]
		for _name in _board.keys():
			_board[_name] = maxf(float(_board[_name]) - _amount, 0.0)


# 该 actor 的情绪值（活引用；AIService 每次只读镜像）。
func Values(actorKey: String) -> Dictionary:
	if actorKey.is_empty():
		return {}
	if not values.has(actorKey):
		values[actorKey] = InitialValues()
	return values[actorKey]


# 当前情绪：超过各自阈值的最高项；都没有就是 calm。
func Current(actorKey: String) -> String:
	var _board := Values(actorKey)
	if _board.is_empty():
		return "calm"
	var _thresholds: Variant = ruleTable.get("thresholds", {})
	var _best := ""
	var _bestValue := -1.0
	for _name in _board.keys():
		var _threshold := float((_thresholds as Dictionary).get(_name, DEFAULT_THRESHOLD)) \
			if _thresholds is Dictionary else DEFAULT_THRESHOLD
		var _value := float(_board[_name])
		if _value >= _threshold and _value > _bestValue:
			_best = str(_name)
			_bestValue = _value
	return _best if not _best.is_empty() else "calm"


# 性格系数表：默认全 1；数据里可按性格名给每个情绪的缩放。
func PersonalityCoeffs(personality: String) -> Dictionary:
	var _all: Variant = ruleTable.get("personalities", {})
	if not (_all is Dictionary):
		return {}
	var _raw: Variant = (_all as Dictionary).get(personality, (_all as Dictionary).get("default", {}))
	return _raw if _raw is Dictionary else {}


# 久别重逢阈值（游戏天）：上次对话隔了这么多天再对话算一次重逢。
# 世界侧在对话开始时判定并 dispatch reunion 事件；0 = 关闭重逢判定。
func ReunionDays() -> int:
	return maxi(0, int(ruleTable.get("reunionDays", 3)))


# 生成初始情绪表 .
func InitialValues() -> Dictionary:
	var _out := {}
	var _emotions: Variant = ruleTable.get("emotions", [])
	if _emotions is Array:
		for _name in _emotions:
			_out[str(_name)] = 0.0
	if _out.is_empty():
		for _name in ["angry", "moved", "fear", "happy"]:
			_out[_name] = 0.0
	return _out
