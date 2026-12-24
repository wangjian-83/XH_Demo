class_name ValueAxisModel
extends RefCounted

# 通用值轴引擎：一张规则表 + 每个持有者一份轴值表。
# 轴名 / 上下限 / 初始值 / 每分钟衰减 / 事件增量全在规则 JSON 里，
# 代码不点名任何轴；加一条轴只改数据表。

# 单轴默认上下限 .
const DEFAULT_MIN := 0.0
const DEFAULT_MAX := 100.0
# 单轴默认衰减（每分钟，向 initial 回落） .
const DEFAULT_DECAY_PER_MINUTE := 0.0

# 规则表：{axes: {轴名: {label, min, max, initial, decayPerMinute, tickMode}}, events: {事件: {轴: 增量}}}
var rules: Dictionary = {}
# 持有者键 -> {轴名: 值}
var values: Dictionary = {}


# 装载规则表，要求至少一条轴；返回是否成功。
func Load(data: Dictionary) -> bool:
	rules = {}
	values.clear()
	# 轴定义表 .
	var _raw: Variant = data.get("axes", null)
	if not (_raw is Dictionary) or (_raw as Dictionary).is_empty():
		return false
	rules = data.duplicate(true)
	return true


# 全部轴名（按数据表顺序）。
func Axes() -> Array:
	# 轴定义表 .
	var _axes: Variant = rules.get("axes", {})
	if not (_axes is Dictionary):
		return []
	return (_axes as Dictionary).keys()


# 单轴定义，未知轴返回空字典。
func AxisDef(axis: String) -> Dictionary:
	# 轴定义表 .
	var _axes: Variant = rules.get("axes", {})
	if not (_axes is Dictionary) or not (_axes as Dictionary).has(axis):
		return {}
	var _def: Variant = (_axes as Dictionary)[axis]
	return _def if _def is Dictionary else {}


# 轴中文名，没配返回原 id。
func AxisLabel(axis: String) -> String:
	var _def := AxisDef(axis)
	return str(_def.get("label", axis)) if not _def.is_empty() else axis


# 轴的初始值 .
func InitialOf(axis: String) -> float:
	var _def := AxisDef(axis)
	if _def.is_empty():
		return 0.0
	return float(_def.get("initial", DEFAULT_MIN))


# 夹在轴自己的上下限里 .
func ClampAxis(axis: String, value: float) -> float:
	var _def := AxisDef(axis)
	var _min := float(_def.get("min", DEFAULT_MIN)) if not _def.is_empty() else DEFAULT_MIN
	var _max := float(_def.get("max", DEFAULT_MAX)) if not _def.is_empty() else DEFAULT_MAX
	return clampf(value, _min, _max)


# 读持有者的全部轴值（只读：已有记录缺轴按 initial 补全，没有记录返回空字典；读不建记录）.
func Values(ownerKey: String) -> Dictionary:
	if ownerKey.is_empty() or not values.has(ownerKey):
		return {}
	var _stored: Dictionary = values[ownerKey]
	var _out: Dictionary = {}
	for _axis in Axes():
		var _name := str(_axis)
		_out[_name] = float(_stored.get(_name, InitialOf(_name)))
	return _out


# 单轴取值（只读）：有记录读记录/缺轴按 initial，没记录按轴 initial；读不建记录 .
func Value(ownerKey: String, axis: String) -> float:
	if ownerKey.is_empty() or not values.has(ownerKey):
		return InitialOf(axis)
	var _stored: Dictionary = values[ownerKey]
	if not _stored.has(axis):
		return InitialOf(axis)
	return float(_stored[axis])


# 写前确保记录存在（带全部轴 initial 初值）并返回活引用；只有写入才建记录 .
func Ensure(ownerKey: String) -> Dictionary:
	if ownerKey.is_empty():
		return {}
	if not values.has(ownerKey):
		var _board: Dictionary = {}
		for _axis in Axes():
			_board[str(_axis)] = InitialOf(str(_axis))
		values[ownerKey] = _board
	var _existing: Dictionary = values[ownerKey]
	# 数据表后来加了轴，老记录补齐初值，不改已有值 .
	for _axis in Axes():
		var _name := str(_axis)
		if not _existing.has(_name):
			_existing[_name] = InitialOf(_name)
	return _existing


# 单轴改值（增量，按轴上下限夹紧）。
func Add(ownerKey: String, axis: String, delta: float) -> void:
	if ownerKey.is_empty() or AxisDef(axis).is_empty():
		return
	var _board := Ensure(ownerKey)
	_board[axis] = ClampAxis(axis, float(_board.get(axis, InitialOf(axis))) + delta)


# 直接设值（按轴上下限夹紧）。
func Set(ownerKey: String, axis: String, value: float) -> void:
	if ownerKey.is_empty() or AxisDef(axis).is_empty():
		return
	var _board := Ensure(ownerKey)
	_board[axis] = ClampAxis(axis, value)


# 事件入口：按事件表给各轴加减，未知事件无效果。
func ApplyEvent(ownerKey: String, eventId: String) -> void:
	if ownerKey.is_empty():
		return
	# 事件增量表 .
	var _events: Variant = rules.get("events", {})
	if not (_events is Dictionary) or not (_events as Dictionary).has(eventId):
		return
	var _deltas: Variant = (_events as Dictionary)[eventId]
	if not (_deltas is Dictionary):
		return
	for _rawAxis in (_deltas as Dictionary).keys():
		var _axis := str(_rawAxis)
		if AxisDef(_axis).is_empty():
			continue
		Add(ownerKey, _axis, float((_deltas as Dictionary)[_rawAxis]))


# 按现实秒推进衰减：每个轴按自己的 decayPerMinute 向 initial 回落（decayMode 决定方向）。
# 返回本拍数值确实发生变化的持有者键列表，供服务层发出衰减通知。
func Tick(deltaSeconds: float) -> Array:
	var _changed: Array = []
	if deltaSeconds <= 0.0:
		return _changed
	# 本拍占一分钟的比例 .
	var _minutes := deltaSeconds / 60.0
	for _ownerKey in values.keys():
		var _board: Dictionary = values[_ownerKey]
		var _ownerChanged := false
		for _axis in _board.keys():
			var _def := AxisDef(str(_axis))
			if _def.is_empty():
				continue
			# 衰减开关（缺省开）：关掉后这条轴不随时间变化 .
			if not bool(_def.get("decay", true)):
				continue
			var _decay := float(_def.get("decayPerMinute", DEFAULT_DECAY_PER_MINUTE))
			if _decay <= 0.0:
				continue
			var _initial := float(_def.get("initial", DEFAULT_MIN))
			var _current := float(_board[_axis])
			# 高于初始值向初始值回落，低于初始值也回涨，方向由 decayMode 决定 .
			var _toward := str(_def.get("decayMode", "down"))
			var _amount := _decay * _minutes
			if _toward == "toward":
				if _current > _initial:
					_board[_axis] = maxf(_current - _amount, _initial)
				elif _current < _initial:
					_board[_axis] = minf(_current + _amount, _initial)
			elif _toward == "up":
				# 向上漂移，比如饥饿随时间上涨，封顶到轴的上限 .
				var _max := float(_def.get("max", DEFAULT_MAX))
				_board[_axis] = minf(_current + _amount, _max)
			else:
				# 向下衰减到轴的下限，比如精力随时间消耗 .
				var _min := float(_def.get("min", DEFAULT_MIN))
				_board[_axis] = maxf(_current - _amount, _min)
			if not is_equal_approx(float(_board[_axis]), _current):
				_ownerChanged = true
		if _ownerChanged:
			_changed.append(_ownerKey)
	return _changed


# 持有者快照（深拷贝）。
func Snapshot(ownerKey: String) -> Dictionary:
	if ownerKey.is_empty() or not values.has(ownerKey):
		return {}
	return (values[ownerKey] as Dictionary).duplicate(true)


# 清空全部数值（规则表保留）。
func Clear() -> void:
	values.clear()
