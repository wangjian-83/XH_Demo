extends Node

## 用真实 world.json 的尺寸/种子/地形参数，对比旧口径与新默认口径的矿洞数量。
## 只读，不写盘。运行：godot --headless --path <项目> res://tests/MineWorldScaleProbe.tscn

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
const MAP_PATH := "res://Assets/Resources/MapData/world.json"

var done := false


func _process(_delta: float) -> void:
	if done:
		return
	done = true
	Run()
	get_tree().quit(0)


func Run() -> void:
	var _data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH))
	var _base: Dictionary = (_data.get("options", {}) as Dictionary).duplicate(true)
	_base["width"] = int(_data.get("width"))
	_base["height"] = int(_data.get("height"))
	_base["seed"] = int(_data.get("seed"))
	_base["players"] = int(_data.get("players", 1))
	for _key in ["minePerZone", "mineSpacing"]:
		_base.erase(_key)
	var _zones := (_data.get("zones", []) as Array).size()
	var _stored := 0
	for _raw in _data.get("objects", []):
		if _raw is Dictionary and str((_raw as Dictionary).get("type", "")) == "mine":
			_stored += 1
	print("world.json：%dx%d · %d 区 · 存档里 %d 座矿" % [
		int(_base["width"]), int(_base["height"]), _zones, _stored])

	var _rows := [
		{"label": "新默认（每区1 / 间距4）", "opts": {}},
		{"label": "每区2 / 间距4", "opts": {"minePerZone": 2}},
		{"label": "每区1 / 间距0", "opts": {"mineSpacing": 0}},
		{"label": "每区1 / 间距8", "opts": {"mineSpacing": 8}},
	]
	for _row in _rows:
		var _opts := _base.duplicate()
		for _key in (_row["opts"] as Dictionary).keys():
			_opts[_key] = _row["opts"][_key]
		var _map: Dictionary = GEN.Generate(_opts)
		var _mines: Array = []
		for _raw in _map.get("objects", []):
			if _raw is Dictionary and str((_raw as Dictionary).get("type", "")) == "mine":
				_mines.append(_raw)
		print("  %s → %d 座（%.1f 座/区），最小间距 %d" % [
			_row["label"], _mines.size(), float(_mines.size()) / maxf(1.0, float(_zones)), MinGap(_mines)])
		var _grid: Dictionary = {}
		for _raw in _mines:
			var _m: Dictionary = _raw
			_grid[Vector2i(int(_m["x"]), int(_m["y"]))] = true
		print("     坐标：%s" % CellsText(_mines))


func MinGap(mines: Array) -> int:
	var _best := -1
	for _i in range(mines.size()):
		for _j in range(_i + 1, mines.size()):
			var _a: Dictionary = mines[_i]
			var _b: Dictionary = mines[_j]
			var _gap := maxi(absi(int(_a["x"]) - int(_b["x"])), absi(int(_a["y"]) - int(_b["y"])))
			if _best < 0 or _gap < _best:
				_best = _gap
	return _best


func CellsText(mines: Array) -> String:
	var _parts: PackedStringArray = []
	for _i in range(mini(mines.size(), 12)):
		var _m: Dictionary = mines[_i]
		_parts.append("(%d,%d)" % [int(_m["x"]), int(_m["y"])])
	return ", ".join(_parts)
