extends SceneTree

## 宝箱接线探针（只读）：数据行 → 采集同款求值器 → 生成期 chest_id/奖励覆盖 → 同 seed 确定性。

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
const STORE := preload("res://Assets/Scripts/Adventure/GatherNodeStore.gd")


func _init() -> void:
	var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://Assets/Config/data/chests.json"))
	var _rows: Array = _parsed if _parsed is Array else []
	print("CHEST_ROWS=%d" % _rows.size())
	var _rng := RandomNumberGenerator.new()
	_rng.seed = 99
	for _raw in _rows:
		var _row: Dictionary = _raw
		var _got := {}
		var _goldLow := 9999
		var _goldHigh := -1
		for _i in range(200):
			var _rewards: Array = STORE.EvaluateOutputs(_row.get("outputs", []), str(_row.get("mode", "fixed")), _rng)
			for _reward in _rewards:
				var _entry: Dictionary = _reward
				var _type := str(_entry.get("Type", ""))
				var _itemId := "gold" if _type == "gold" else str(_entry.get("Id", ""))
				_got[_itemId] = int(_got.get(_itemId, 0)) + 1
				if _type == "gold":
					_goldLow = mini(_goldLow, int(_entry.get("Value", 0)))
					_goldHigh = maxi(_goldHigh, int(_entry.get("Value", 0)))
		print("ROW name=%s mode=%s kinds=%s gold=%s~%s" % [
			str(_row.get("name", "")), str(_row.get("mode", "")), str(_got.keys()), str(_goldLow), str(_goldHigh)])
	var _placements := [
		{"chestId": "黄金宝箱", "count": 2},
		{"chestId": "随机宝箱", "count": 3, "rewards": [{"Type": "item", "Id": "木材", "Value": 2}]},
	]
	var _map: Dictionary = GEN.Generate({"width": 128, "height": 128, "seed": 7, "chestPlacements": _placements})
	var _chests := ChestsOf(_map)
	print("TEMPLATE_MAP chests=%d" % _chests.size())
	for _chest in _chests:
		var _params: Dictionary = _chest.get("params", {}) if _chest.get("params") is Dictionary else {}
		print("  TEMPLATE_CHEST name=%s chest_id=%s has_rewards=%s" % [
			str(_chest.get("name", "")), str(_params.get("chestId", "")), str(_params.has("rewards"))])
	var _map2: Dictionary = GEN.Generate({"width": 128, "height": 128, "seed": 7})
	var _map3: Dictionary = GEN.Generate({"width": 128, "height": 128, "seed": 7})
	var _chests2 := ChestsOf(_map2)
	print("DEFAULT_MAP chests=%d" % _chests2.size())
	for _chest in _chests2:
		var _params: Dictionary = _chest.get("params", {}) if _chest.get("params") is Dictionary else {}
		print("  DEFAULT_CHEST name=%s chest_id=%s" % [
			str(_chest.get("name", "")), str(_params.get("chestId", ""))])
	print("DETERMINISTIC=%s" % str(JSON.stringify(IdsOf(_map2)) == JSON.stringify(IdsOf(_map3))))
	quit(0)


func ChestsOf(map: Dictionary) -> Array:
	var _out: Array = []
	for _raw in (map.get("objects", []) as Array):
		if _raw is Dictionary and str((_raw as Dictionary).get("type", "")) == "chest":
			_out.append(_raw)
	return _out


func IdsOf(map: Dictionary) -> Array:
	var _out: Array = []
	for _chest in ChestsOf(map):
		var _params: Dictionary = _chest.get("params", {}) if _chest.get("params") is Dictionary else {}
		_out.append([str(_chest.get("name", "")), str(_params.get("chestId", ""))])
	return _out
