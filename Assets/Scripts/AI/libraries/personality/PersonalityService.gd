class_name PersonalityService
extends RefCounted

# 性格库真实实现：axes 是性格维度（id int / name 中文名），scores 是每个 NPC 的维度分。
# 全部 id 是 int，名称只作显示；维度与分数全在 data/personality.json 里，代码不点名任何维度。
# 读取按 NPC 表 id 返回 {axisId: value}，没配的维度按 0，读不到 NPC 返回空表时可以按轴默认值补 0。

# 规则表路径（相对配置根） .
const PERSONALITY_PATH := "data/personality.json"

# 规则表原文 .
var rules: Dictionary = {}
# 资源网关引用 .
var assets = null
# 维度定义：axisId -> {id, name}
var axes: Dictionary = {}
# 每个 NPC 的分数：npcId -> {axisId: value}
var scores: Dictionary = {}
# 维度声明顺序 .
var axisOrder: Array = []


# 初始化：读性格规则表并按 int id 建索引，失败返回 false。
func Setup(assetsRef: Variant) -> bool:
	rules = {}
	assets = null
	axes.clear()
	scores.clear()
	axisOrder = []
	if assetsRef == null or not assetsRef.has_method("LoadJson"):
		return false
	var _raw: Variant = assetsRef.LoadJson(PERSONALITY_PATH, {})
	if not (_raw is Dictionary):
		return false
	rules = (_raw as Dictionary).duplicate(true)
	if not _BuildIndex(rules):
		rules = {}
		axes.clear()
		scores.clear()
		axisOrder = []
		return false
	assets = assetsRef
	return true


# 从规则原文建维度与 NPC 分数；缺 axes 或为空视为装载失败。
func _BuildIndex(raw: Dictionary) -> bool:
	var _rawAxes: Variant = raw.get("axes", null)
	if not (_rawAxes is Array) or (_rawAxes as Array).is_empty():
		return false
	for _rawAxis in (_rawAxes as Array):
		if not (_rawAxis is Dictionary):
			continue
		var _axisRow: Dictionary = _rawAxis
		var _axisId := _IntOf(_axisRow.get("id", 0))
		if _axisId <= 0 or axes.has(_axisId):
			continue
		var _axisName := str(_axisRow.get("name", "")).strip_edges()
		if _axisName.is_empty():
			_axisName = str(_axisId)
		axes[_axisId] = {"id": _axisId, "name": _axisName}
		axisOrder.append(_axisId)
	if axes.is_empty():
		return false
	var _rawScores: Variant = raw.get("scores", null)
	if _rawScores is Array:
		for _rawScore in (_rawScores as Array):
			if not (_rawScore is Dictionary):
				continue
			var _row: Dictionary = _rawScore
			var _npcId := _IntOf(_row.get("id", 0))
			if _npcId <= 0:
				continue
			var _map: Dictionary = scores.get(_npcId, {})
			var _entries: Variant = _row.get("items", null)
			if _entries is Array:
				for _rawEntry in (_entries as Array):
					if not (_rawEntry is Dictionary):
						continue
					var _entry: Dictionary = _rawEntry
					var _axisId := _IntOf(_entry.get("axisId", 0))
					if not axes.has(_axisId):
						continue
					var _rawValue: Variant = _entry.get("value", 0)
					if _rawValue is int or _rawValue is float:
						_map[_axisId] = float(_rawValue)
			if not _map.is_empty():
				scores[_npcId] = _map
	return true


# 取 raw 值里的整数 id：数字直接取整，数字文本转 int，其余给兜底 .
static func _IntOf(raw: Variant, fallback: int = 0) -> int:
	if raw is int or raw is float:
		return int(raw)
	if raw is String:
		var _text := str(raw).strip_edges()
		if _text.is_valid_int():
			return int(_text)
	return fallback


# 全部性格维度 id（按数据表顺序） .
func AxisIds() -> Array:
	return axisOrder.duplicate()


# 维度定义 .
func AxisDef(axisId: int) -> Dictionary:
	var _def: Variant = axes.get(axisId, null)
	return _def if _def is Dictionary else {}


# 维度中文名，没配回退 id 文本 .
func AxisName(axisId: int) -> String:
	var _def := AxisDef(axisId)
	if _def.is_empty():
		return str(axisId)
	return str(_def.get("name", axisId))


# 某 NPC 的全部维度分：{axisId: value}，缺失维度补 0；未知 NPC 返回空表 .
func Scores(npcId: int) -> Dictionary:
	if npcId <= 0 or axes.is_empty():
		return {}
	var _stored: Variant = scores.get(npcId, null)
	var _out: Dictionary = {}
	for _rawAxisId in axisOrder:
		var _axisId := int(_rawAxisId)
		var _value := 0.0
		if _stored is Dictionary and (_stored as Dictionary).has(_axisId):
			_value = float((_stored as Dictionary)[_axisId])
		_out[_axisId] = _value
	return _out


# 某 NPC 某维度分，缺省 0 .
func Value(npcId: int, axisId: int) -> float:
	if npcId <= 0 or not axes.has(axisId):
		return 0.0
	var _stored: Variant = scores.get(npcId, null)
	if not (_stored is Dictionary):
		return 0.0
	return float((_stored as Dictionary).get(axisId, 0.0))


# 某维度在所有 NPC 里的声明分数（调试 / 快照用）
func Snapshot(npcId: int) -> Dictionary:
	return {"scores": Scores(npcId)}


# 清空（规则保留） .
func Clear() -> void:
	pass


# 性格分来自规则表, 运行期不改, 因此没有运行时状态要存。
func ExportState() -> Dictionary:
	return {}


# 读档时不需要恢复性格分（重新读规则表即可）。
func ImportState(_state: Dictionary) -> void:
	pass
