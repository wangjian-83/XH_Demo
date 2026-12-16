extends "res://Assets/Scripts/Adventure/interactions/InteractionProvider.gd"

# 宝箱 provider,产出完全由数据编辑器「宝箱」表决定，与采集点同一份产出格式,同一个求值器 .

# 常量: gathernode仓库 .
const GATHER_NODE_STORE := preload("res://Assets/Scripts/Adventure/GatherNodeStore.gd")

# rng .
var rng := RandomNumberGenerator.new()


# init .
func _init() -> void:
	rng.randomize()


# matches .
func Matches(obj: Dictionary) -> bool:
	return str(obj.get("type", "")) == "chest"


# interact .
func Interact(service, obj: Dictionary, _heroCell: Vector2i) -> bool:
	var _params: Dictionary = obj.get("params", {}) if obj.get("params") is Dictionary else {}
	var _override: Variant = _params.get("rewards", [])
	if _override is Array and not (_override as Array).is_empty():
		if not service.RemoveObject(obj):
			return false
		var _overrideLines: Array = service.GrantRewards(_override)
		service.Notify("打开「%s」：%s" % [
			str(obj.get("name", "宝箱")), "、".join(_overrideLines) if not _overrideLines.is_empty() else "空奖励"])
		return true
	var _def := ChestDef(obj, _params)
	if _def.is_empty():
		service.Notify("「%s」没有产出配置。" % str(obj.get("name", "宝箱")))
		return false
	var _outputs: Variant = _def.get("outputs", [])
	if not (_outputs is Array) or (_outputs as Array).is_empty():
		# 行还没填产出：不消耗宝箱，留到数据补齐后再开。
		service.Notify("「%s」里什么也没有。" % str(obj.get("name", _def.get("name", "宝箱"))))
		return false
	var _resolver := Callable()
	if DataMgr.IsLive() and DataMgr.Instance.has_method("TaskLootChance"):
		_resolver = Callable(DataMgr.Instance, "TaskLootChance")
	var _rewards: Array = GATHER_NODE_STORE.EvaluateOutputs(_outputs,
		str(_def.get("mode", "fixed")), rng, _resolver)
	if not service.RemoveObject(obj):
		return false
	var _lines: Array = service.GrantRewards(_rewards)
	service.Notify("打开「%s」：%s" % [
		str(obj.get("name", _def.get("name", "宝箱"))), "、".join(_lines) if not _lines.is_empty() else "空奖励"])
	return true


# 宝箱表行,先按 params/obj 的 chest_id 找 .
func ChestDef(obj: Dictionary, params: Dictionary) -> Dictionary:
	var _rows := ChestRows()
	if _rows.is_empty():
		return {}
	var _key := str(params.get("chestId", obj.get("chestId", ""))).strip_edges()
	if not _key.is_empty():
		for _raw in _rows:
			if _raw is Dictionary and RowKey(_raw) == _key:
				return _raw
	return _rows[rng.randi_range(0, _rows.size() - 1)]


# chestrows .
func ChestRows() -> Array:
	if not DataMgr.IsLive():
		return []
	var _rows: Variant = DataMgr.Instance.Table("chests")
	return _rows if _rows is Array else []


# 行身份键与编辑器/生成期一致,tag → 名称 .
static func RowKey(row: Dictionary) -> String:
	var _key := str(row.get("tag", "")).strip_edges()
	if _key.is_empty():
		_key = str(row.get("name", "")).strip_edges()
	return _key
