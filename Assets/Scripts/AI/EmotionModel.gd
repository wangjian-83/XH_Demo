extends RefCounted

# 情绪纯计算层：每 actor 一份情绪值，事件加减 + 性格系数 + 随时间衰减。
# 它是唯一写情绪的地方；AIService 只负责节拍调用，事件入口和往黑板的只读镜像。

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


# 设置规则并清空数值。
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
	# 取事件表, 不是字典或没有该事件就直接返回
	var _events: Variant = ruleTable.get("events", {})
	if not (_events is Dictionary) or not (_events as Dictionary).has(eventId):
		return
	# 取该事件对各情绪的增量表, 非字典忽略
	var _deltas: Variant = (_events as Dictionary)[eventId]
	if not (_deltas is Dictionary):
		return
	# 取该 actor 的情绪板活引用
	var _board := Values(actorKey)
	# 遍历事件增量键, 逐项按系数累加并夹在 0 到上限之间
	for _rawName in (_deltas as Dictionary).keys():
		# 情绪名转字符串作为黑板键
		var _name := str(_rawName)
		# 本次事件的原始增量
		var _delta := float((_deltas as Dictionary)[_rawName])
		# 性格系数默认 1.0, 调用方没给就按原值
		var _coeff := 1.0
		# 取该情绪对应的系数, 只有数字才覆盖默认值
		var _rawCoeff: Variant = coeffs.get(_name, null)
		if _rawCoeff is int or _rawCoeff is float:
			_coeff = float(_rawCoeff)
		_board[_name] = clampf(float(_board.get(_name, 0.0)) + _delta * _coeff, 0.0, MAX_VALUE)


# 按现实秒衰减；每情绪各自回落到 0。
func Tick(deltaSeconds: float) -> void:
	if deltaSeconds <= 0.0:
		return
	# 每分钟衰减量, 换算成本拍衰减值
	var _perMinute := float(ruleTable.get("decayPerMinute", DEFAULT_DECAY_PER_MINUTE))
	# 本拍衰减量, 负值按 0 处理
	var _amount := maxf(_perMinute, 0.0) * deltaSeconds / 60.0
	if _amount <= 0.0:
		return
	# 遍历每个 actor 的情绪板, 每个情绪向 0 回落
	for _key in values.keys():
		# 取该 actor 的情绪板, 逐项扣减衰减量
		var _board: Dictionary = values[_key]
		# 每个情绪值减去本拍衰减, 下限为 0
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
	# 取情绪板, 空板直接返回 calm
	var _board := Values(actorKey)
	if _board.is_empty():
		return "calm"
	# 取各情绪阈值表, 不是字典时统一用默认阈值
	var _thresholds: Variant = ruleTable.get("thresholds", {})
	# 记录超过阈值的最高情绪和它的数值
	var _best := ""
	# 最高情绪值初值, 低于 0 保证任何情绪都能覆盖
	var _bestValue := -1.0
	# 遍历情绪板, 选数值达到阈值且最高的一项
	for _name in _board.keys():
		# 取该情绪的阈值, 缺省用默认阈值
		var _threshold := float((_thresholds as Dictionary).get(_name, DEFAULT_THRESHOLD)) \
			if _thresholds is Dictionary else DEFAULT_THRESHOLD
		# 取当前情绪值, 达到阈值且高于当前最佳才更新
		var _value := float(_board[_name])
		if _value >= _threshold and _value > _bestValue:
			_best = str(_name)
			_bestValue = _value
	return _best if not _best.is_empty() else "calm"


# 性格系数表：默认全 1；数据里可按性格名给每个情绪的缩放。
func PersonalityCoeffs(personality: String) -> Dictionary:
	# 取性格系数总表, 不是字典返回空表
	var _all: Variant = ruleTable.get("personalities", {})
	if not (_all is Dictionary):
		return {}
	# 按性格名查系数, 查不到回退 default 性格
	var _raw: Variant = (_all as Dictionary).get(personality, (_all as Dictionary).get("default", {}))
	return _raw if _raw is Dictionary else {}


# 久别重逢阈值（游戏天）：上次对话隔了这么多天再对话算一次重逢。
# 世界侧在对话开始时判定并 dispatch reunion 事件；0 = 关闭重逢判定。
func ReunionDays() -> int:
	return maxi(0, int(ruleTable.get("reunionDays", 3)))


# 生成初始情绪表 .
func InitialValues() -> Dictionary:
	# 生成初始情绪表, 每个情绪初始为 0
	var _out := {}
	# 取规则里声明的情绪名单, 非数组时用内置名单兜底
	var _emotions: Variant = ruleTable.get("emotions", [])
	if _emotions is Array:
		# 按规则名单逐个建 0 值键
		for _name in _emotions:
			_out[str(_name)] = 0.0
	if _out.is_empty():
		# 名单为空时用四个内置情绪兜底
		for _name in ["angry", "moved", "fear", "happy"]:
			_out[_name] = 0.0
	return _out
