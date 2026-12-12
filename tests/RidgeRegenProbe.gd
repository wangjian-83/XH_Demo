extends Node

## 按当前算法重生成同一张图（同 seed/同参数），量「山脉缝合」取不同间距时还剩几道窄缝。
## 只读：不写回 world.json。运行：godot --headless --path <项目> res://tests/RidgeRegenProbe.tscn

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
const INTERACT_SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
const MAP_PATH := "res://Assets/Resources/MapData/world.json"

var done := false
var lastPairs: Array = []


func _process(_delta: float) -> void:
	if done:
		return
	done = true
	Run()
	get_tree().quit(0)


func Run() -> void:
	var _data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH))
	var _baseOptions: Dictionary = (_data.get("options", {}) as Dictionary).duplicate(true)
	GEN.SetManualMassFootprints(INTERACT_SHAPES.LoadShapes())
	var _storedGap := int(_baseOptions.get("ridgeMergeGap", -1))
	print("存档参数 ridge_merge_gap=%d，seed=%s，%dx%d" % [
		_storedGap, str(_data.get("seed")), int(_data.get("width")), int(_data.get("height"))])
	for _gap in [_storedGap, 3, 4, 5]:
		if _gap < 0:
			continue
		var _options := _baseOptions.duplicate(true)
		_options["width"] = int(_data.get("width"))
		_options["height"] = int(_data.get("height"))
		_options["seed"] = int(_data.get("seed"))
		_options["players"] = int(_data.get("players", 2))
		_options["ridgeMergeGap"] = _gap
		var _began := Time.get_ticks_msec()
		var _map: Dictionary = GEN.Generate(_options)
		var _objects: Array = _map.get("objects", [])
		var _tiles: Array = _map.get("tiles", [])
		var _mapW := int(_map.get("width", _options["width"]))
		var _mapH := int(_map.get("height", _options["height"]))
		print("gap=%d 用时 %.1fs：山 %d 座，缝（≤1/≤2/≤3 格视觉缝）%d/%d/%d 对，可行走大区 %d 块，被山图压住的矿 %d 座" % [
			_gap, float(Time.get_ticks_msec() - _began) / 1000.0,
			MountainCount(_objects), SlitPairs(_objects, 3), SlitPairs(_objects, 4),
			SlitPairs(_objects, 5), Regions(_tiles, _objects, _mapW, _mapH),
			BuriedMines(_objects)])
		if _gap == 5:
			SlitPairs(_objects, 3)
			var _realKeep: Dictionary = GEN.RidgeSealKeepClear(
				_tiles, _mapW, _mapH, _map.get("starts", []), _objects, INTERACT_SHAPES.LoadShapes())
			Diagnose(lastPairs, _tiles, _mapW, _mapH, _objects, _realKeep)


func MountainCount(objects: Array) -> int:
	var _count := 0
	for _raw in objects:
		if str((_raw as Dictionary).get("type", "")) == "mountain":
			_count += 1
	return _count


## 有几个矿洞被山/石立绘压住（本格或门前五格被别的山占）。
func BuriedMines(objects: Array) -> int:
	var _ownerOf: Dictionary = {}
	for _raw in objects:
		var _obj: Dictionary = _raw
		if str(_obj.get("type", "")) != "mine":
			continue
		var _mineCell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		_ownerOf[_mineCell] = _mineCell
		for _off in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(2, 0), Vector2i(0, 2), Vector2i(1, 1)]:
			_ownerOf[_mineCell + _off] = _mineCell
	if _ownerOf.is_empty():
		return 0
	var _covered: Dictionary = {}
	for _raw in objects:
		var _obj: Dictionary = _raw
		var _kind := str(_obj.get("type", ""))
		if _kind != "mountain" and _kind != "rock":
			continue
		var _anchor := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		var _variant := str(_obj.get("variant", "big" if _kind == "mountain" else "one"))
		for _rawOff in GEN.MassFootprintOf(_kind, _variant):
			var _cell: Vector2i = _anchor + (_rawOff as Vector2i)
			if _ownerOf.has(_cell):
				_covered[_ownerOf[_cell]] = true
	return _covered.size()


## 跨团最近距离 <= maxDist 的山体对（8 连通分团，去重）。
## 两团锚点相距 d 格时，画面上大约留 d-2 格缝（大山立绘横向各压出 1 格）。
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
	lastPairs = []
	for _rawCell in _cells.keys():
		var _cell: Vector2i = _rawCell
		for _dy in range(-maxDist, maxDist + 1):
			for _dx in range(-maxDist, maxDist + 1):
				var _next := _cell + Vector2i(_dx, _dy)
				if not _cells.has(_next) or int(_groupOf[_next]) == int(_groupOf[_cell]):
					continue
				var _key := "%d,%d|%d,%d" % [mini(_cell.x, _next.x), mini(_cell.y, _next.y),
					maxi(_cell.x, _next.x), maxi(_cell.y, _next.y)]
				if not _pairs.has(_key):
					_pairs[_key] = true
					lastPairs.append([_cell, _next])
	return _pairs.size()


## 剩下的缝为什么补不上：中点沾水（补山也要求 3×3 无水）/ 中点有别的物件 / 其它。
func Diagnose(pairs: Array, tiles: Array, mapW: int, mapH: int, objects: Array,
		keepClear: Dictionary) -> void:
	var _taken: Dictionary = {}
	for _raw in objects:
		var _obj: Dictionary = _raw
		var _kind := str(_obj.get("type", ""))
		if _kind == "monster" or _kind == "chest" or _kind == "resource":
			continue
		_taken[Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))] = _kind
	var _wet := 0
	var _blocked := 0
	var _kept := 0
	var _open := 0
	for _raw in pairs:
		var _a: Vector2i = _raw[0]
		var _b: Vector2i = _raw[1]
		var _mid := Vector2i(roundi((_a.x + _b.x) * 0.5), roundi((_a.y + _b.y) * 0.5))
		if _taken.has(_mid):
			_blocked += 1
			continue
		if keepClear.has(_mid):
			_kept += 1
			continue
		var _wetRing := false
		for _dy in range(-1, 2):
			for _dx in range(-1, 2):
				var _c := _mid + Vector2i(_dx, _dy)
				if _c.x < 0 or _c.y < 0 or _c.x >= mapW or _c.y >= mapH \
						or int(tiles[_c.y][_c.x]) == ADVENTURE_MODEL_DEFINE.WATER:
					_wetRing = true
		if _wetRing:
			_wet += 1
		else:
			_open += 1
	print("  缝的成因（中点）：沾水 %d，被物件占 %d，被净空保护 %d，干地却还留着 %d" % [
		_wet, _blocked, _kept, _open])


## 可行走大区数：按运行时口径铺实心（水 + 山石占地 + 封路物件），四连通数 ≥200 格的区。
func Regions(tiles: Array, objects: Array, mapW: int, mapH: int) -> int:
	var _solid: Dictionary = {}
	# 水按运行时口径分深浅：一两格的水洼是可走的浅水，只有成片的深水才封路。
	var _scan: Dictionary = WORLD_LOGIC.DeepWaterScanBegin({"tiles": tiles}, mapW, mapH, 4)
	while not WORLD_LOGIC.DeepWaterScanStep(_scan, 1000000):
		pass
	var _deep: Dictionary = WORLD_LOGIC.DeepWaterScanResult(_scan)
	for _rawCell in _deep.keys():
		_solid[_rawCell] = true
	for _raw in objects:
		var _obj: Dictionary = _raw
		var _kind := str(_obj.get("type", ""))
		var _cell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		if _kind == "mountain" or _kind == "rock":
			var _variant := str(_obj.get("variant", "big" if _kind == "mountain" else "one"))
			for _rawOff in GEN.MassFootprintOf(_kind, _variant):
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
