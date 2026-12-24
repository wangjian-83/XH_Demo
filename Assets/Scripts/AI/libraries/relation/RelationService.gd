class_name RelationService
extends RefCounted

# 关系库真实实现：每个持有者（NPC）对每个对象（另一个 NPC）存一张通用值轴表。
# 轴名 / 上下限 / 事件增量全部来自 data/valueAxes.json，代码不点名任何轴。
# 存储形状：holder -> target -> {轴名: 值}。

# 关系规则表路径（相对配置根） .
const AXES_PATH := "data/valueAxes.json"
# 通用值轴引擎 .
const VALUE_AXIS := preload("res://Assets/Scripts/AI/libraries/axis/ValueAxisModel.gd")

# 关系值变更信号: (持有者, 目标) 每次改值后发一次, 调试面板等订阅方即时刷新
signal Changed(holder: String, target: String)
# 关系值因时间衰减而变化（连续变化）: 面板等订阅方据此按低频刷新显示
signal Decayed(holder: String, target: String)

# 关系轴引擎 .
var axis = null
# 资源网关引用（保留，方便将来存盘） .
var assets = null
# 成对初始关系（规则表 seeds 段）：键为 "持有者>对象"，值 {轴名: 初值} .
var seeds: Dictionary = {}


# 初始化：读关系规则表，失败返回 false。
func Setup(assetsRef: Variant) -> bool:
	axis = null
	assets = null
	seeds = {}
	if assetsRef == null or not assetsRef.has_method("LoadJson"):
		return false
	var _raw: Variant = assetsRef.LoadJson(AXES_PATH, {})
	if not (_raw is Dictionary):
		return false
	var _model = VALUE_AXIS.new()
	if not _model.Load(_raw as Dictionary):
		return false
	axis = _model
	assets = assetsRef
	var _rawSeeds: Variant = (_raw as Dictionary).get("seeds", null)
	if _rawSeeds is Dictionary:
		seeds = (_rawSeeds as Dictionary).duplicate(true)
	ApplySeeds()
	return true


# 把规则表 seeds 段的成对初始关系灌进值轴；未知轴与非法值跳过，超出范围的按轴上下限夹紧。
func ApplySeeds() -> void:
	if axis == null:
		return
	for _rawPair in seeds.keys():
		var _pairKey := str(_rawPair).strip_edges()
		var _row: Variant = seeds[_rawPair]
		if _pairKey.is_empty() or not _pairKey.contains(">") or not (_row is Dictionary):
			continue
		var _board: Dictionary = axis.Ensure(_pairKey)
		for _rawAxis in (_row as Dictionary).keys():
			var _axisName := str(_rawAxis).strip_edges()
			var _rawValue: Variant = (_row as Dictionary)[_rawAxis]
			if _axisName.is_empty() or not (_rawValue is int or _rawValue is float):
				continue
			if axis.AxisDef(_axisName).is_empty():
				continue
			_board[_axisName] = axis.ClampAxis(_axisName, float(_rawValue))


# 持有者对目标的全部关系轴（只读；库里没有记录返回空字典，读不建记录）。
func Values(holder: String, target: String) -> Dictionary:
	if axis == null or holder.is_empty() or target.is_empty():
		return {}
	return axis.Values(holder + ">" + target)


# 单轴取值（只读）：库里有记录读记录，没记录按轴 initial（0）；读不建记录 .
func Value(holder: String, target: String, axisName: String) -> float:
	if axis == null or holder.is_empty() or target.is_empty():
		return 0.0
	return axis.Value(holder + ">" + target, axisName)


# 单轴改值（增量，按轴上下限夹紧）；改完立刻发变更信号。
func Add(holder: String, target: String, axisName: String, delta: float) -> void:
	if axis == null or holder.is_empty() or target.is_empty():
		return
	axis.Add(holder + ">" + target, axisName, delta)
	Changed.emit(holder, target)


# 事件入口：按关系事件表给各轴加减；改完立刻发变更信号。
func ApplyEvent(holder: String, target: String, eventId: String) -> void:
	if axis == null or holder.is_empty() or target.is_empty():
		return
	axis.ApplyEvent(holder + ">" + target, eventId)
	Changed.emit(holder, target)


# 按现实秒推进衰减；有值变化的对发衰减通知（连续变化, 与事件触发的 Changed 分开） .
func Tick(deltaSeconds: float) -> void:
	if axis == null:
		return
	for _rawOwner in axis.Tick(deltaSeconds):
		var _ownerKey := str(_rawOwner)
		var _sep := _ownerKey.find(">")
		if _sep <= 0 or _sep >= _ownerKey.length() - 1:
			continue
		Decayed.emit(_ownerKey.substr(0, _sep), _ownerKey.substr(_sep + 1))


# 持有者的全部关系快照：{目标: {轴名: 值}}，深拷贝。
func Snapshot(holder: String) -> Dictionary:
	var _out: Dictionary = {}
	if axis == null or holder.is_empty():
		return _out
	var _prefix := holder + ">"
	for _key in axis.values.keys():
		var _keyText := str(_key)
		if _keyText.begins_with(_prefix):
			_out[_keyText.trim_prefix(_prefix)] = (axis.values[_key] as Dictionary).duplicate(true)
	return _out


# 关系轴名表，供黑板镜像与探针 .
func AxisNames() -> Array:
	return axis.Axes() if axis != null else []


# 关系轴中文名，没配回退轴 id .
func AxisLabel(axisName: String) -> String:
	return axis.AxisLabel(axisName) if axis != null else axisName


# 清空运行时关系值，回到规则初始状态（含 seeds 段的成对初值） .
func Clear() -> void:
	if axis != null:
		axis.Clear()
		ApplySeeds()


# 导出运行时关系值（存档用）：只存实际算出来的数值, 不存规则。
func ExportState() -> Dictionary:
	if axis == null:
		return {}
	return {"values": axis.values.duplicate(true)}


# 导入运行时关系值（读档用）；空表时清空后按规则初始状态（含 seeds）补齐 .
func ImportState(state: Dictionary) -> void:
	if axis == null:
		return
	axis.Clear()
	ApplySeeds()
	var _values: Variant = state.get("values", null)
	if _values is Dictionary:
		for _key in (_values as Dictionary).keys():
			var _board: Variant = (_values as Dictionary)[_key]
			if _board is Dictionary:
				axis.values[str(_key)] = (_board as Dictionary).duplicate(true)
