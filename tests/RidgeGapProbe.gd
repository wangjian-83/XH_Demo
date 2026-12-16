extends Node

## 山脉断档诊断（只读）：拿当前 world.json 的山体，重跑一遍缝合，
## 看不同「山脉缝合」间距能补上多少座山，还剩多少窄缝。不写回任何文件。
## 运行：godot --headless --path <项目> res://tests/RidgeGapProbe.tscn

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
const INTERACT_SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
const MAP_PATH := "res://Assets/Resources/MapData/world.json"

var done := false


func _process(_delta: float) -> void:
	if done:
		return
	done = true
	Run()
	get_tree().quit(0)


func Run() -> void:
	var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH))
	if not (_parsed is Dictionary):
		print("读不到 world.json")
		return
	var _data: Dictionary = _parsed
	var _tiles: Array = _data.get("tiles", [])
	if _tiles.is_empty():
		print("world.json 为无 tiles 模板，跳过断档诊断")
		return
	var _mapW := int(_data.get("width", 0))
	var _mapH := int(_data.get("height", 0))
	var _allObjects: Array = _data.get("objects", [])
	GEN.SetManualMassFootprints(INTERACT_SHAPES.LoadShapes())
	print("地图 %d×%d，物件 %d" % [_mapW, _mapH, _allObjects.size()])
	print("现有断档对：1格缝 %d 对，2格缝 %d 对，3格缝 %d 对" % [
		SlitPairs(_allObjects, 2), SlitPairs(_allObjects, 3), SlitPairs(_allObjects, 4)])
	for _gap in [2, 3, 4, 5]:
		var _trialTiles: Array = _tiles.duplicate(true)
		var _objects: Array = []
		for _raw in _allObjects:
			var _obj: Dictionary = (_raw as Dictionary).duplicate(true)
			# 缝合跑在怪物/宝箱之前：这些物件当时还不在，不能拿它们当障碍。
			var _kind := str(_obj.get("type", ""))
			if _kind == "monster" or _kind == "chest" or _kind == "resource":
				continue
			_objects.append(_obj)
		var _beforeCount := MountainCount(_objects)
		var _beforeSlit := SlitPairs(_objects, 2)
		var _beforeRegions := Regions(_tiles, _objects, _mapW, _mapH)
		GEN.MergeMountainGroups(_trialTiles, _mapW, _mapH, _objects, _gap, {})
		print("缝合间距 %d：补山 %d 座，缝（≤1格/≤2格/≤3格）%d/%d/%d -> %d/%d/%d，可行走大区 %d -> %d 块" % [
			_gap, MountainCount(_objects) - _beforeCount,
			_beforeSlit, SlitPairs(_objects, 3), SlitPairs(_objects, 4),
			SlitPairs(_objects, 2), SlitPairs(_objects, 3), SlitPairs(_objects, 4),
			_beforeRegions, Regions(_trialTiles, _objects, _mapW, _mapH)])


func MountainCount(objects: Array) -> int:
	var _count := 0
	for _raw in objects:
		if str((_raw as Dictionary).get("type", "")) == "mountain":
			_count += 1
	return _count


## 可行走大区数：按运行时口径铺实心（水 + 山石占地 + 封路物件），四连通数 ≥200 格的区。
## 缝合补山如果一刀把地图切成两半，这里会从 1 块变 2 块。
func Regions(tiles: Array, objects: Array, mapW: int, mapH: int) -> int:
	var _solid: Dictionary = {}
	for _y in range(mapH):
		for _x in range(mapW):
			if int(tiles[_y][_x]) == ADVENTURE_MODEL_DEFINE.WATER:
				_solid[Vector2i(_x, _y)] = true
	for _raw in objects:
		var _obj: Dictionary = _raw
		var _kind := str(_obj.get("type", ""))
		var _cell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		if _kind == "mountain":
			for _rawOff in GEN.MassFootprintOf(_kind, str(_obj.get("variant", "big"))):
				_solid[_cell + (_rawOff as Vector2i)] = true
		elif _kind == "rock":
			for _rawOff in GEN.MassFootprintOf(_kind, str(_obj.get("variant", "one"))):
				_solid[_cell + (_rawOff as Vector2i)] = true
		elif _kind == "prop" and bool(_obj.get("block", false)):
			_solid[_cell] = true
		elif _kind == "town" or _kind == "mine":
			_solid[_cell] = true
	var _seen: Dictionary = {}
	var _big := 0
	for _y in range(mapH):
		for _x in range(mapW):
			var _start := Vector2i(_x, _y)
			if _solid.has(_start) or _seen.has(_start):
				continue
			var _queue: Array = [_start]
			_seen[_start] = true
			var _head := 0
			while _head < _queue.size():
				var _current: Vector2i = _queue[_head]
				_head += 1
				for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					var _next: Vector2i = _current + _dir
					if _next.x < 0 or _next.y < 0 or _next.x >= mapW or _next.y >= mapH:
						continue
					if _solid.has(_next) or _seen.has(_next):
						continue
					_seen[_next] = true
					_queue.append(_next)
			if _queue.size() >= 200:
				_big += 1
	return _big


## 跨团最近距离 <= maxDist 的山体对（8 连通分团，去重）。
func SlitPairs(objects: Array, maxDist: int) -> int:
	var _cells: Dictionary = {}
	for _raw in objects:
		var _obj: Dictionary = _raw
		if str(_obj.get("type", "")) != "mountain":
			continue
		_cells[Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))] = true
	var _groupOf: Dictionary = {}
	var _groupId := 0
	for _rawCell in _cells.keys():
		var _cell: Vector2i = _rawCell
		if _groupOf.has(_cell):
			continue
		var _queue: Array = [_cell]
		_groupOf[_cell] = _groupId
		var _head := 0
		while _head < _queue.size():
			var _current: Vector2i = _queue[_head]
			_head += 1
			for _dy in range(-1, 2):
				for _dx in range(-1, 2):
					var _next := _current + Vector2i(_dx, _dy)
					if _next == _current or not _cells.has(_next) or _groupOf.has(_next):
						continue
					_groupOf[_next] = _groupId
					_queue.append(_next)
		_groupId += 1
	var _pairs: Dictionary = {}
	for _rawCell in _cells.keys():
		var _cell: Vector2i = _rawCell
		for _dy in range(-maxDist, maxDist + 1):
			for _dx in range(-maxDist, maxDist + 1):
				var _next := _cell + Vector2i(_dx, _dy)
				if not _cells.has(_next) or int(_groupOf[_next]) == int(_groupOf[_cell]):
					continue
				var _a := _cell
				var _b := _next
				var _key := "%d,%d|%d,%d" % [mini(_a.x, _b.x), mini(_a.y, _b.y), maxi(_a.x, _b.x), maxi(_a.y, _b.y)]
				_pairs[_key] = true
	return _pairs.size()
