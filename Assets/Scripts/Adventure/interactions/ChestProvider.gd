extends "res://Assets/Scripts/Adventure/interactions/InteractionProvider.gd"

# 宝箱提供器, 产出完全由数据编辑器的宝箱表决定, 和采集点用同一份产出格式和同一个求值器 .

# 采集节点仓库, 复用它的产出求值器 .
const GATHER_NODE_STORE := preload("res://Assets/Scripts/Adventure/GatherNodeStore.gd")

# 宝箱产出用的随机数生成器 .
var rng := RandomNumberGenerator.new()


# 初始化随机数种子 .
func _init() -> void:
	rng.randomize()


# 认领宝箱物件 .
func Matches(obj: Dictionary) -> bool:
	return str(obj.get("type", "")) == "chest"


# 打开宝箱, 先消耗物件再发奖励 .
func Interact(service, obj: Dictionary, _heroCell: Vector2i) -> bool:
	# 取物件参数, 不是字典时按空字典处理 .
	var _params: Dictionary = obj.get("params", {}) if obj.get("params") is Dictionary else {}
	# 取参数里直接指定的奖励列表 .
	var _override: Variant = _params.get("rewards", [])
	if _override is Array and not (_override as Array).is_empty():
		if not service.RemoveObject(obj):
			return false
		# 发放直接指定的奖励并拿到展示文本 .
		var _overrideLines: Array = service.GrantRewards(_override)
		service.Notify("打开「%s」：%s" % [
			str(obj.get("name", "宝箱")), " / ".join(_overrideLines) if not _overrideLines.is_empty() else "空奖励"])
		return true
	# 查宝箱表拿到这一箱的配置 .
	var _def := ChestDef(obj, _params)
	if _def.is_empty():
		service.Notify("「%s」没有产出配置。" % str(obj.get("name", "宝箱")))
		return false
	# 取这一箱的产出配置 .
	var _outputs: Variant = _def.get("outputs", [])
	if not (_outputs is Array) or (_outputs as Array).is_empty():
		# 行还没填产出, 不消耗宝箱, 留到数据补齐后再开 .
		service.Notify("「%s」里什么也没有。" % str(obj.get("name", _def.get("name", "宝箱"))))
		return false
	# 任务掉落几率修正回调, 默认无效 .
	var _resolver := Callable()
	if DataMgr.IsLive() and DataMgr.Instance.has_method("TaskLootChance"):
		_resolver = Callable(DataMgr.Instance, "TaskLootChance")
	# 按产出配置求值出实际奖励 .
	var _rewards: Array = GATHER_NODE_STORE.EvaluateOutputs(_outputs,
		str(_def.get("mode", "fixed")), rng, _resolver)
	if not service.RemoveObject(obj):
		return false
	# 发放奖励并拿到展示文本 .
	var _lines: Array = service.GrantRewards(_rewards)
	service.Notify("打开「%s」：%s" % [
		str(obj.get("name", _def.get("name", "宝箱"))), " / ".join(_lines) if not _lines.is_empty() else "空奖励"])
	return true


# 取宝箱表行, 先按 params 和 obj 的 chestId 找, 找不到就随机取一行 .
func ChestDef(obj: Dictionary, params: Dictionary) -> Dictionary:
	# 取宝箱表全部行 .
	var _rows := ChestRows()
	if _rows.is_empty():
		return {}
	# 取指定的宝箱编号 .
	var _key := str(params.get("chestId", obj.get("chestId", ""))).strip_edges()
	if not _key.is_empty():
		# 遍历宝箱表行 .
		for _raw in _rows:
			if _raw is Dictionary and RowKey(_raw) == _key:
				return _raw
	return _rows[rng.randi_range(0, _rows.size() - 1)]


# 取宝箱表的所有行 .
func ChestRows() -> Array:
	if not DataMgr.IsLive():
		return []
	# 取宝箱表数据 .
	var _rows: Variant = DataMgr.Instance.Table("chests")
	return _rows if _rows is Array else []


# 行身份键, 和编辑器及生成期保持一致, 优先 tag, 其次名称 .
static func RowKey(row: Dictionary) -> String:
	# 先取行里的 tag .
	var _key := str(row.get("tag", "")).strip_edges()
	if _key.is_empty():
		_key = str(row.get("name", "")).strip_edges()
	return _key
