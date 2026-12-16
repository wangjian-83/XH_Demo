extends SceneTree

## 冒险地图生成器自测：尺寸，连通，物件可达，同种子复现，存读一致。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path <项目> --script res://tests/AdventureMap.gd

const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
@warning_ignore("shadowed_global_identifier")
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")

var passCount := 0
var fail := 0


func _initialize() -> void:
	TestBasic()
	TestDeterminism()
	TestDifferentSeed()
	TestOnePlayer()
	TestSaveLoad()
	TestLargeMap()
	TestBigMaps()
	print("")
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	quit(0 if fail == 0 else 1)


func TestBasic() -> void:
	var _map: Dictionary = GEN.Generate({"width": 32, "height": 32, "players": 2, "seed": 12345})
	var _width := int(_map["width"])
	var _height := int(_map["height"])
	Check(_width == 32 and _height == 32, "尺寸 32x32")
	var _tiles: Array = _map["tiles"]
	Check(_tiles.size() == _height, "行数 = 高度")
	Check((_tiles[0] as Array).size() == _width, "列数 = 宽度")
	var _starts: Array = _map["starts"]
	Check(_starts.size() == 2, "两个出生点")
	var _objects: Array = _map["objects"]
	Check(_objects.size() > 10, "物件数量 > 10（实际 %d）" % _objects.size())
	var _towns := 0
	var _clusterProblems := 0
	var _cityProps := 0
	var _strayCity := 0
	var _townCells: Array = []
	var _gateCells: Array = []
	for _obj in _objects:
		if str(_obj.get("type", "")) == "town":
			_towns += 1
			var _townCell := Vector2i(int(_obj["x"]), int(_obj["y"]))
			_townCells.append(_townCell)
			var _gateCell: Variant = _obj.get("gate", Vector2i(-1, -1))
			if _gateCell is Vector2i and (_gateCell as Vector2i).x >= 0:
				_gateCells.append(_gateCell)
			if (_obj.get("cluster", []) as Array).size() < 2 or not (_gateCell is Vector2i) or (_gateCell as Vector2i).x < 0:
				_clusterProblems += 1
	Check(_towns >= 2 and _towns <= 3, "2~3 组建筑群（实际 %d）" % _towns)
	Check(_clusterProblems == 0, "每组建筑群都有配楼和城门（问题 %d 组）" % _clusterProblems)
	for _obj in _objects:
		if str(_obj.get("type", "")) != "prop" or str(_obj.get("city", "")).is_empty():
			continue
		_cityProps += 1
		var _cell := Vector2i(int(_obj["x"]), int(_obj["y"]))
		# 生成器口径：牌坊离城中心最远 20 格（拥挤时的兜底），石灯/石龛贴着牌坊最远 12 格。
		var _near := false
		for _townCell in _townCells:
			if maxi(absi(_cell.x - _townCell.x), absi(_cell.y - _townCell.y)) <= 20:
				_near = true
		for _gateCell in _gateCells:
			if maxi(absi(_cell.x - _gateCell.x), absi(_cell.y - _gateCell.y)) <= 12:
				_near = true
		if not _near:
			_strayCity += 1
	Check(_cityProps >= _towns * 3 and _strayCity == 0, "城门/石灯/石龛只长在城边（%d 件，散落 %d）" % [_cityProps, _strayCity])
	var _counts: Array = _map["counts"]
	var _wild := int(_counts[ADVENTURE_MODEL_DEFINE.ROAD])
	var _city := int(_counts[ADVENTURE_MODEL_DEFINE.CITY_ROAD])
	Check(_wild + _city > 20, "可行走路面 > 20（野外土路 %d / 城内碎石 %d）" % [_wild, _city])
	Check(_wild > 0 and _city > 0, "野外土路和城内碎石路都生成了（%d / %d）" % [_wild, _city])
	var _water := int((_map["counts"] as Array)[ADVENTURE_MODEL_DEFINE.WATER])
	Check(_water > 20, "水域格 > 20（实际 %d）" % _water)
	var _reachable := ReachableFrom(_tiles, _width, _height, StartCell(_starts[0]))
	for _start in _starts:
		var _hero: Dictionary = (_start as Dictionary)["hero"]
		var _heroCell := Vector2i(int(_hero["x"]), int(_hero["y"]))
		Check(_reachable.has(_heroCell), "出生英雄可达 %s" % str(_heroCell))
		var _town := TownOf(_map, str((_start as Dictionary)["town"]))
		Check(not _town.is_empty() and _reachable.has(Vector2i(int(_town["x"]), int(_town["y"]))), "出生城堡可达")
	var _unreachable := 0
	var _mountainCount := 0
	var _propCount := 0
	var _mountainCells: Dictionary = {}
	for _obj in _objects:
		var _cell := Vector2i(int(_obj["x"]), int(_obj["y"]))
		var _objectType := str(_obj.get("type", ""))
		if _objectType == "prop":
			_propCount += 1
			continue
		if _objectType == "mountain" or _objectType == "rock":
			_mountainCount += 1
			if _objectType == "mountain":
				_mountainCells[_cell] = true
				Check(GEN.DryRing(_tiles, _width, _height, _cell), "山 3×3 无水 %s" % str(_cell))
			Check(int((_tiles[_cell.y] as Array)[_cell.x]) == ADVENTURE_MODEL_DEFINE.ROCK, "山石格是 ROCK %s" % str(_cell))
			continue
		if _objectType == "mine":
			# 矿洞嵌在山脊的 ROCK 格里，靠相邻格交互，不占可行走格。
			continue
		if not _reachable.has(_cell):
			_unreachable += 1
	Check(_unreachable == 0, "所有可交互物件都在可达陆块内（不可达 %d）" % _unreachable)
	Check(_mountainCount >= 3, "山脉/岩石已生成（%d）" % _mountainCount)
	Check(_propCount >= 10, "场景景物已生成（%d）" % _propCount)
	Check(WalkableComponentCount(_tiles, _width, _height) == 1, "全图只有一块连通陆地")
	Check(RockByRoad(_tiles, _width, _height) == 0, "道路两侧无山体（%d 格贴山）" % RockByRoad(_tiles, _width, _height))
	var _mineTotal := 0
	var _mineOnRidge := 0
	for _obj in _objects:
		if str((_obj as Dictionary).get("type", "")) != "mine":
			continue
		_mineTotal += 1
		var _cell := Vector2i(int(_obj["x"]), int(_obj["y"]))
		if MineOnRidge(_cell, _mountainCells) and int((_tiles[_cell.y] as Array)[_cell.x]) == ADVENTURE_MODEL_DEFINE.ROCK:
			_mineOnRidge += 1
	# 32² 小图山脊太短，可能一个矿位都凑不出来（实测 0 个），不要求必须有矿；
	# 只要有矿就必须嵌在山脊上。数量下限由 128/256 的大图用例保证。
	Check(_mineOnRidge == _mineTotal, "矿洞嵌在山脊里（%d/%d）" % [_mineOnRidge, _mineTotal])
	var _used: Dictionary = {}
	var _overlap := 0
	for _obj in _objects:
		var _cell := Vector2i(int(_obj["x"]), int(_obj["y"]))
		if _used.has(_cell):
			_overlap += 1
		_used[_cell] = true
	Check(_overlap == 0, "物件不重叠")
	for _zone in _map["zones"]:
		var _cell := Vector2i(int(_zone["x"]), int(_zone["y"]))
		Check(_reachable.has(_cell), "区域中心在可达陆块 %s" % str(_cell))


func TestDeterminism() -> void:
	var _options := {"width": 32, "height": 32, "players": 2, "seed": 777}
	var _a: Dictionary = GEN.Generate(_options)
	var _b: Dictionary = GEN.Generate(_options)
	Check(JSON.stringify(_a) == JSON.stringify(_b), "同种子完全一致")


func TestDifferentSeed() -> void:
	var _a: Dictionary = GEN.Generate({"width": 32, "height": 32, "seed": 1})
	var _b: Dictionary = GEN.Generate({"width": 32, "height": 32, "seed": 2})
	Check(JSON.stringify(_a["tiles"]) != JSON.stringify(_b["tiles"]), "不同种子地形不同")


func TestOnePlayer() -> void:
	var _map: Dictionary = GEN.Generate({"width": 24, "height": 24, "players": 1, "seed": 9})
	Check((_map["starts"] as Array).size() == 1, "单人图只有一个出生点")
	Check(int(_map["players"]) == 1, "players 字段 = 1")


func TestSaveLoad() -> void:
	var _map: Dictionary = GEN.Generate({"width": 24, "height": 24, "seed": 42})
	var _path := "user://map_test.json"
	Check(GEN.SaveMap(_map, _path), "地图写入成功")
	Check(FileAccess.file_exists(_path), "地图文件存在")
	var _loaded: Dictionary = GEN.LoadMap(_path)
	Check(not _loaded.is_empty(), "地图读取成功")
	Check(JSON.stringify(_loaded["tiles"]) == JSON.stringify(_map["tiles"]), "存读后地形一致")
	Check((_loaded["objects"] as Array).size() == (_map["objects"] as Array).size(), "存读后物件数量一致")
	DirAccess.remove_absolute(_path)


func TestLargeMap() -> void:
	var _started := Time.get_ticks_msec()
	var _map: Dictionary = GEN.Generate({"width": 48, "height": 48, "players": 2, "seed": 2026})
	var _elapsed := Time.get_ticks_msec() - _started
	Check((_map["tiles"] as Array).size() == 48, "48x48 生成成功")
	Check(ReachableFrom(_map["tiles"], 48, 48, StartCell((_map["starts"] as Array)[0])).size() > 200, "48x48 陆块够大")
	print("  INFO 48x48 生成耗时 %d ms" % _elapsed)


## 128/256 两种大图：能生成，山脉连成一条长岭（8 邻接连通）。
func TestBigMaps() -> void:
	for _side in [128, 256]:
		var _started := Time.get_ticks_msec()
		var _map: Dictionary = GEN.Generate({"width": _side, "height": _side, "players": 2, "seed": 2026, "sea": 0.35})
		var _elapsed := Time.get_ticks_msec() - _started
		var _tiles: Array = _map["tiles"]
		Check((_tiles as Array).size() == _side and (_tiles[0] as Array).size() == _side, "%dx%d 生成成功" % [_side, _side])
		Check(int(_map["width"]) == _side and int(_map["height"]) == _side, "%dx%d 尺寸字段正确" % [_side, _side])
		var _objects: Array = _map["objects"]
		var _mountainOk := true
		var _mountainDry := true
		for _obj in _objects:
			var _objectType := str((_obj as Dictionary).get("type", ""))
			if _objectType != "mountain" and _objectType != "rock":
				continue
			var _cell := Vector2i(int(_obj["x"]), int(_obj["y"]))
			if int((_tiles[_cell.y] as Array)[_cell.x]) != ADVENTURE_MODEL_DEFINE.ROCK:
				_mountainOk = false
			if _objectType == "mountain" and not GEN.DryRing(_tiles, _side, _side, _cell):
				_mountainDry = false
		Check(_mountainOk, "%dx%d 山石物件都在 ROCK 格" % [_side, _side])
		Check(_mountainDry, "%dx%d 山的 3×3 里没有水（山不落水）" % [_side, _side])
		var _chain := LongestRockComponent(_tiles, _side)
		Check(_chain >= maxi(40, _side / 5), "%dx%d 山脉连成长岭（最长连通 %d 格）" % [_side, _side, _chain])
		var _pockets := DryRingPockets(_tiles, _side)
		Check(_pockets == 0, "%dx%d 没有被山围死的干地（%d 处）" % [_side, _side, _pockets])
		Check(WalkableComponentCount(_tiles, _side, _side) == 1, "%dx%d 没有孤岛（只有一块连通陆地）" % [_side, _side])
		var _hug := RockByRoad(_tiles, _side, _side)
		Check(_hug == 0, "%dx%d 道路两侧无山体（%d 格贴山）" % [_side, _side, _hug])
		var _clusterBad := 0
		for _obj in _objects:
			if str((_obj as Dictionary).get("type", "")) != "town":
				continue
			var _cluster: Array = (_obj as Dictionary).get("cluster", [])
			if _cluster.size() < 3:
				_clusterBad += 1
			for _i in range(_cluster.size()):
				for _j in range(_i + 1, _cluster.size()):
					var _a: Vector2i = _cluster[_i]
					var _b: Vector2i = _cluster[_j]
					if maxi(absi(_a.x - _b.x), absi(_a.y - _b.y)) < 2:
						_clusterBad += 1
		Check(_clusterBad == 0, "%dx%d 城市建筑多且留出缝隙（问题 %d）" % [_side, _side, _clusterBad])
		var _mountainCells: Dictionary = {}
		for _obj in _objects:
			if str((_obj as Dictionary).get("type", "")) == "mountain":
				_mountainCells[Vector2i(int(_obj["x"]), int(_obj["y"]))] = true
		var _mineTotal := 0
		var _mineOnRidge := 0
		for _obj in _objects:
			if str((_obj as Dictionary).get("type", "")) != "mine":
				continue
			_mineTotal += 1
			var _cell := Vector2i(int(_obj["x"]), int(_obj["y"]))
			if MineOnRidge(_cell, _mountainCells):
				_mineOnRidge += 1
		Check(_mineTotal > 0 and _mineOnRidge == _mineTotal, "%dx%d 矿洞嵌在山脊里（%d/%d）" % [_side, _side, _mineOnRidge, _mineTotal])
		print("  INFO %dx%d 生成耗时 %d ms · 物件 %d · 最长山脉 %d 格" % [_side, _side, _elapsed, _objects.size(), _chain])


## 矿洞所在格是不是山脊的一部分（8 邻域内还有山体立绘）。
func MineOnRidge(cell: Vector2i, mountains: Dictionary) -> bool:
	for _dy in range(-1, 2):
		for _dx in range(-1, 2):
			if _dx == 0 and _dy == 0:
				continue
			if mountains.has(cell + Vector2i(_dx, _dy)):
				return true
	return false


func RockByRoad(tiles: Array, width: int, height: int) -> int:
	var _count := 0
	for _y in range(height):
		for _x in range(width):
			if not GEN.IsPath(int(tiles[_y][_x])):
				continue
			var _blocked := false
			for _dy in range(-2, 3):
				for _dx in range(-2, 3):
					var _nx := _x + _dx
					var _ny := _y + _dy
					if _nx < 0 or _ny < 0 or _nx >= width or _ny >= height:
						continue
					if int(tiles[_ny][_nx]) == ADVENTURE_MODEL_DEFINE.ROCK:
						_blocked = true
			if _blocked:
				_count += 1
	return _count


func WalkableComponentCount(tiles: Array, width: int, height: int) -> int:
	var _seen: Dictionary = {}
	var _count := 0
	for _y in range(height):
		for _x in range(width):
			var _start := Vector2i(_x, _y)
			if _seen.has(_start) or int(tiles[_y][_x]) == ADVENTURE_MODEL_DEFINE.WATER or int(tiles[_y][_x]) == ADVENTURE_MODEL_DEFINE.ROCK:
				continue
			_count += 1
			var _queue: Array = [_start]
			var _head := 0
			_seen[_start] = true
			while _head < _queue.size():
				var _cell: Vector2i = _queue[_head]
				_head += 1
				for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					var _next: Vector2i = _cell + _dir
					if _next.x < 0 or _next.y < 0 or _next.x >= width or _next.y >= height:
						continue
					if _seen.has(_next) or int(tiles[_next.y][_next.x]) == ADVENTURE_MODEL_DEFINE.WATER or int(tiles[_next.y][_next.x]) == ADVENTURE_MODEL_DEFINE.ROCK:
						continue
					_seen[_next] = true
					_queue.append(_next)
	return _count


## 不挨水也不挨图边，只被山岩围住的可行走小块（玩家走不进去的死角）。
func DryRingPockets(tiles: Array, side: int) -> int:
	var _comp := {}
	var _cellsBy: Array = []
	var _sizes: Array = []
	for _y in range(side):
		for _x in range(side):
			var _start := Vector2i(_x, _y)
			if _comp.has(_start) or int(tiles[_y][_x]) == ADVENTURE_MODEL_DEFINE.WATER or int(tiles[_y][_x]) == ADVENTURE_MODEL_DEFINE.ROCK:
				continue
			var _queue: Array = [_start]
			var _head := 0
			_comp[_start] = _sizes.size()
			while _head < _queue.size():
				var _cell: Vector2i = _queue[_head]
				_head += 1
				for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					var _next: Vector2i = _cell + _dir
					if _next.x < 0 or _next.y < 0 or _next.x >= side or _next.y >= side:
						continue
					if _comp.has(_next) or int(tiles[_next.y][_next.x]) == ADVENTURE_MODEL_DEFINE.WATER or int(tiles[_next.y][_next.x]) == ADVENTURE_MODEL_DEFINE.ROCK:
						continue
					_comp[_next] = _sizes.size()
					_queue.append(_next)
			_sizes.append(_queue.size())
			_cellsBy.append(_queue)
	if _sizes.size() <= 1:
		return 0
	var _main := 0
	for _i in range(_sizes.size()):
		if _sizes[_i] > _sizes[_main]:
			_main = _i
	var _count := 0
	for _i in range(_sizes.size()):
		if _i == _main:
			continue
		var _ringed := false
		var _coastal := false
		for _cell in _cellsBy[_i]:
			for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var _next: Vector2i = _cell + _dir
				if _next.x < 0 or _next.y < 0 or _next.x >= side or _next.y >= side:
					_coastal = true
					continue
				var _terrain := int(tiles[_next.y][_next.x])
				if _terrain == ADVENTURE_MODEL_DEFINE.WATER:
					_coastal = true
				elif _terrain == ADVENTURE_MODEL_DEFINE.ROCK:
					_ringed = true
		if _ringed and not _coastal:
			_count += 1
	return _count


func LongestRockComponent(tiles: Array, side: int) -> int:
	var _visited: Dictionary = {}
	var _best := 0
	for _y in range(side):
		for _x in range(side):
			var _start := Vector2i(_x, _y)
			if _visited.has(_start) or int(tiles[_y][_x]) != ADVENTURE_MODEL_DEFINE.ROCK:
				continue
			var _queue: Array = [_start]
			var _head := 0
			_visited[_start] = true
			while _head < _queue.size():
				var _cell: Vector2i = _queue[_head]
				_head += 1
				for _dy in range(-1, 2):
					for _dx in range(-1, 2):
						if _dx == 0 and _dy == 0:
							continue
						var _next := _cell + Vector2i(_dx, _dy)
						if _next.x < 0 or _next.y < 0 or _next.x >= side or _next.y >= side:
							continue
						if _visited.has(_next) or int(tiles[_next.y][_next.x]) != ADVENTURE_MODEL_DEFINE.ROCK:
							continue
						_visited[_next] = true
						_queue.append(_next)
			_best = maxi(_best, _queue.size())
	return _best


func ReachableFrom(tiles: Array, width: int, height: int, start: Vector2i) -> Dictionary:
	var _visited: Dictionary = {}
	if start.x < 0:
		return _visited
	var _queue: Array = [start]
	_visited[start] = true
	var _head := 0
	while _head < _queue.size():
		var _cell: Vector2i = _queue[_head]
		_head += 1
		for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var _next: Vector2i = _cell + _dir
			if _next.x < 0 or _next.y < 0 or _next.x >= width or _next.y >= height:
				continue
			if _visited.has(_next):
				continue
			var _terrain := int(tiles[_next.y][_next.x])
			if _terrain == ADVENTURE_MODEL_DEFINE.WATER or _terrain == ADVENTURE_MODEL_DEFINE.ROCK:
				continue
			_visited[_next] = true
			_queue.append(_next)
	return _visited


func StartCell(start: Dictionary) -> Vector2i:
	var _hero: Dictionary = start.get("hero", {})
	return Vector2i(int(_hero.get("x", -1)), int(_hero.get("y", -1)))


func TownOf(map: Dictionary, townId: String) -> Dictionary:
	for _obj in map["objects"]:
		if str(_obj.get("id", "")) == townId:
			return _obj
	return {}


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS ", label)
	else:
		fail += 1
		print("  FAIL ", label)
