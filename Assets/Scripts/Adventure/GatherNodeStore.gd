extends RefCounted

# 采药和伐木资源的运行时数据, 单独加载两张表, 按 gatherId 查立绘和产出列表 .

# 草药节点表 herbNodes.json 的路径 .
const HERB_PATH := "res://Assets/Config/data/herbNodes.json"
# 伐木节点表 woodNodes.json 的路径 .
const WOOD_PATH := "res://Assets/Config/data/woodNodes.json"

# 草药表路径, 为空时用默认常量路径 .
var herbPath := ""
# 伐木表路径, 为空时用默认常量路径 .
var woodPath := ""
# 采集节点定义, 按 gatherId 存放 .
var nodes: Dictionary = {}
# 两类采集节点的 gatherId 列表 .
var ids := {"herb": [], "wood": []}


# 保存两张表的路径 .
func Setup(herbPath: String = HERB_PATH, woodPath: String = WOOD_PATH) -> void:
	self.herbPath = herbPath
	self.woodPath = woodPath


# 清空并重新加载两类采集节点表 .
func LoadAll() -> bool:
	nodes.clear()
	ids = {"herb": [], "wood": []}
	LoadKind("herb", herbPath if not herbPath.is_empty() else HERB_PATH)
	LoadKind("wood", woodPath if not woodPath.is_empty() else WOOD_PATH)
	return true


# 取某一类节点的 gatherId 列表副本 .
func Ids(kind: String) -> Array:
	# 取这类节点的编号列表原始值 .
	var _raw: Variant = ids.get(kind, [])
	return (_raw as Array).duplicate() if _raw is Array else []


# 取某一类节点的第一个 gatherId, 没有时返回空串 .
func DefaultId(kind: String) -> String:
	# 取这类节点的编号列表副本 .
	var _values := Ids(kind)
	return str(_values[0]) if not _values.is_empty() else ""


# 按 gatherId 取节点定义的深拷贝 .
func Node(gatherId: String) -> Dictionary:
	# 按编号取节点定义原始值 .
	var _raw: Variant = nodes.get(gatherId.strip_edges(), {})
	return (_raw as Dictionary).duplicate(true) if _raw is Dictionary else {}


# 几率池, 把同类整张表的产出合并成一份列表, 逐条按各自几率判定 .
func PoolRewards(kind: String, rng: RandomNumberGenerator, chanceResolver: Callable = Callable()) -> Array:
	# 汇总后的产出列表 .
	var _result: Array = []
	# 遍历这一类节点的每个编号 .
	for _gatherId in Ids(kind):
		# 取节点定义的深拷贝 .
		var _def := Node(str(_gatherId))
		if _def.is_empty():
			continue
		_result.append_array(EvaluateOutputs(
			_def.get("outputs", []), str(_def.get("mode", "fixed")), rng, chanceResolver))
	return _result


# 通用产出求值, 采集和挖掘共用同一份列表格式 .
static func EvaluateOutputs(rawOutputs: Variant, mode: String, rng: RandomNumberGenerator,
		chanceResolver: Callable = Callable()) -> Array:
	# 求值后的产出列表 .
	var _result: Array = []
	if not (rawOutputs is Array):
		return _result
	# 遍历每条原始产出 .
	for _raw in (rawOutputs as Array):
		if not (_raw is Dictionary):
			continue
		# 当前产出条目 .
		var _output: Dictionary = _raw
		# 取物品编号 .
		var _itemId := str(_output.get("item", "")).strip_edges()
		# 最小数量, 至少为 1 .
		var _minQty := maxi(1, int(_output.get("min", 1)))
		# 最大数量, 不小于最小数量 .
		var _maxQty := maxi(_minQty, int(_output.get("max", _minQty)))
		if _itemId.is_empty():
			continue
		# 单条可以覆盖模式, fixed 表示必出, random 表示按几率判定, 没写才沿用行级模式 .
		var _entryMode := str(_output.get("mode", "")).strip_edges()
		if _entryMode.is_empty():
			_entryMode = mode
		if _entryMode.to_lower() == "random":
			# 取单条几率并限制在 0 到 1 .
			var _chance := clampf(float(_output.get("chance", 1.0)), 0.0, 1.0)
			if chanceResolver.is_valid():
				_chance = clampf(float(chanceResolver.call(_itemId, _chance)), 0.0, 1.0)
			if _chance <= 0.0 or rng.randf() > _chance:
				continue
		# 默认按固定数量发放 .
		var _qty := _minQty
		if str(_output.get("quantityMode", "fixed")) == "random":
			_qty = rng.randi_range(_minQty, _maxQty)
		# 金币用货币发放, item 填 gold, 其余进背包 .
		if _itemId == "gold":
			_result.append({"Type": "gold", "Value": _qty})
		else:
			_result.append({"Type": "item", "Id": _itemId, "Value": _qty})
	return _result


# 读入一类采集节点表, 支持单池对象和行数组两种格式 .
func LoadKind(kind: String, path: String) -> void:
	if not FileAccess.file_exists(path):
		return
	# 解析 JSON 文本 .
	var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	# 单池表(草药)整份文件就是一条采集池记录, 多行表(伐木)仍是行数组 .
	var _rows: Array = []
	if _parsed is Array:
		_rows = _parsed
	elif _parsed is Dictionary:
		_rows = [_parsed]
	# 遍历表里的每一行 .
	for _raw in _rows:
		if not (_raw is Dictionary):
			continue
		# 当前数据行 .
		var _row: Dictionary = _raw
		# 采集池键优先取 id, 没有 id 才退回 tag 或名称 .
		var _gatherId := str(_row.get("id", "")).strip_edges()
		if _gatherId.is_empty():
			_gatherId = str(_row.get("tag", "")).strip_edges()
		if _gatherId.is_empty():
			_gatherId = str(_row.get("name", "")).strip_edges()
		if _gatherId.is_empty() or nodes.has(_gatherId):
			continue
		# 深拷贝一份, 避免改动原始行 .
		var _copy := _row.duplicate(true)
		_copy["kind"] = kind
		nodes[_gatherId] = _copy
		# 取这类节点的编号列表 .
		var _list: Array = ids[kind] as Array
		_list.append(_gatherId)
		ids[kind] = _list
