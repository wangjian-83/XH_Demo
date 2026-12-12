extends RefCounted

# 采药/伐木资源运行时,独立加载两张表，按 gather_id 查立绘与产出列表 .

# 常量: herb路径 .
const HERB_PATH := "res://Assets/Config/data/herb_nodes.json"
# 常量: wood路径 .
const WOOD_PATH := "res://Assets/Config/data/wood_nodes.json"

# herb路径 .
var herbPath := ""
# wood路径 .
var woodPath := ""
# nodes .
var nodes: Dictionary = {}
# ids .
var ids := {"herb": [], "wood": []}


# 装配 .
func Setup(herbPath: String = HERB_PATH, woodPath: String = WOOD_PATH) -> void:
	self.herbPath = herbPath
	self.woodPath = woodPath


# 加载all .
func LoadAll() -> bool:
	nodes.clear()
	ids = {"herb": [], "wood": []}
	LoadKind("herb", herbPath if not herbPath.is_empty() else HERB_PATH)
	LoadKind("wood", woodPath if not woodPath.is_empty() else WOOD_PATH)
	return true


# ids .
func Ids(kind: String) -> Array:
	var _raw: Variant = ids.get(kind, [])
	return (_raw as Array).duplicate() if _raw is Array else []


# default编号 .
func DefaultId(kind: String) -> String:
	var _values := Ids(kind)
	return str(_values[0]) if not _values.is_empty() else ""


# node .
func Node(gatherId: String) -> Dictionary:
	var _raw: Variant = nodes.get(gatherId.strip_edges(), {})
	return (_raw as Dictionary).duplicate(true) if _raw is Dictionary else {}


# 几率池（草药）,把同类整张表的产出合并成一份列表，逐条按各自几率判定 .
func PoolRewards(kind: String, rng: RandomNumberGenerator, chanceResolver: Callable = Callable()) -> Array:
	var _result: Array = []
	for _gatherId in Ids(kind):
		var _def := Node(str(_gatherId))
		if _def.is_empty():
			continue
		_result.append_array(EvaluateOutputs(
			_def.get("outputs", []), str(_def.get("mode", "fixed")), rng, chanceResolver))
	return _result


# 通用产出求值,采集与挖掘共用同一份列表格式 .
static func EvaluateOutputs(rawOutputs: Variant, mode: String, rng: RandomNumberGenerator,
		chanceResolver: Callable = Callable()) -> Array:
	var _result: Array = []
	if not (rawOutputs is Array):
		return _result
	for _raw in (rawOutputs as Array):
		if not (_raw is Dictionary):
			continue
		var _output: Dictionary = _raw
		var _itemId := str(_output.get("item", "")).strip_edges()
		var _minQty := maxi(1, int(_output.get("min", 1)))
		var _maxQty := maxi(_minQty, int(_output.get("max", _minQty)))
		if _itemId.is_empty():
			continue
		# 单条可覆盖模式：固定=必出；动态=按几率判定。没写才沿用行级模式。
		var _entryMode := str(_output.get("mode", "")).strip_edges()
		if _entryMode.is_empty():
			_entryMode = mode
		if _entryMode.to_lower() == "random":
			var _chance := clampf(float(_output.get("chance", 1.0)), 0.0, 1.0)
			if chanceResolver.is_valid():
				_chance = clampf(float(chanceResolver.call(_itemId, _chance)), 0.0, 1.0)
			if _chance <= 0.0 or rng.randf() > _chance:
				continue
		var _qty := _minQty
		if str(_output.get("QuantityMode", "fixed")) == "random":
			_qty = rng.randi_range(_minQty, _maxQty)
		# 金币用货币发放（item 填 gold），其余进背包。
		if _itemId == "gold":
			_result.append({"Type": "gold", "Value": _qty})
		else:
			_result.append({"Type": "item", "Id": _itemId, "Value": _qty})
	return _result


# 加载kind .
func LoadKind(kind: String, path: String) -> void:
	if not FileAccess.file_exists(path):
		return
	var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	# 单池表（草药）：整份文件就是一条采集池记录；多行表（伐木）仍是行数组。
	var _rows: Array = []
	if _parsed is Array:
		_rows = _parsed
	elif _parsed is Dictionary:
		_rows = [_parsed]
	for _raw in _rows:
		if not (_raw is Dictionary):
			continue
		var _row: Dictionary = _raw
		# 采集池键优先 id（草药/伐木单池表就是整份文件那一条），没有 id 才退回 tag / 名称。
		var _gatherId := str(_row.get("id", "")).strip_edges()
		if _gatherId.is_empty():
			_gatherId = str(_row.get("tag", "")).strip_edges()
		if _gatherId.is_empty():
			_gatherId = str(_row.get("name", "")).strip_edges()
		if _gatherId.is_empty() or nodes.has(_gatherId):
			continue
		var _copy := _row.duplicate(true)
		_copy["kind"] = kind
		nodes[_gatherId] = _copy
		var _list: Array = ids[kind] as Array
		_list.append(_gatherId)
		ids[kind] = _list
