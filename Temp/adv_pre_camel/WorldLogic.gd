class_name WorldLogic
extends RefCounted

# 世界视图的纯逻辑,等距格投影/反投影,可见格矩形,寻路/迈步规则/行走范围 BFS,, 迷雾新揭开格,走路摆动相位,小地图与大图比例,纹理居中矩形 .
@warning_ignore("shadowed_global_identifier")
# 常量: 冒险模型定义 .
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")

# 常量: 邻格 .
const NEIGHBORS := [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1),
]


# ------------------------------------------------------------------ 九宫格块

# 32 格一块，块坐标 = 格坐标右移 5 位（刷怪定案第 6 步） .
const BLOCK_SIZE := 32
# 常量: 块位移 .
const BLOCK_SHIFT := 5


# 块的格 .
static func BlockOfCell(cell: Vector2i) -> Vector2i:
	return Vector2i(cell.x >> BLOCK_SHIFT, cell.y >> BLOCK_SHIFT)


# ------------------------------------------------------------------ 等距格几何

# inbounds .
static func InBounds(cell: Vector2i, mapW: int, mapH: int) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < mapW and cell.y < mapH


# terrain在 .
static func TerrainAt(map: Dictionary, cell: Vector2i) -> int:
	var _tiles: Array = map.get("tiles", [])
	if cell.y < 0 or cell.y >= _tiles.size():
		return 0
	var _row: Array = _tiles[cell.y]
	if cell.x < 0 or cell.x >= _row.size():
		return 0
	return int(_row[cell.x])


# foresttreehash的 .
static func ForestTreeHashOf(terrain: int, cell: Vector2i) -> int:
	if terrain != ADVENTURE_MODEL_DEFINE.FOREST:
		return -1
	var _treeHash := absi((cell.x * 2654435761) ^ (cell.y * 40503))
	if _treeHash % 100 >= 65:
		return -1
	return _treeHash


# 森林树哈希 .
static func ForestTreeHash(mapData: Dictionary, cell: Vector2i) -> int:
	return ForestTreeHashOf(TerrainAt(mapData, cell), cell)


# 格中心 .
static func CellCenter(cell: Vector2i, mapH: int, tile: Vector2) -> Vector2:
	return Vector2(
		(cell.x - cell.y) * tile.x * 0.5 + mapH * tile.x * 0.5,
		(cell.x + cell.y) * tile.y * 0.5 + tile.y * 0.5
	)


# 世界像素 → 格子（反向投影），出界返回 (-1, -1) .
static func CellAt(local: Vector2, mapW: int, mapH: int, tile: Vector2) -> Vector2i:
	var _cellPos := CellAtFloat(local, mapH, tile)
	var _cell := Vector2i(roundi(_cellPos.x), roundi(_cellPos.y))
	if not InBounds(_cell, mapW, mapH):
		return Vector2i(-1, -1)
	return _cell


# 世界像素 → 格子浮点坐标（反向投影，不取整）,移动中的连续位置用这个 .
static func CellAtFloat(local: Vector2, mapH: int, tile: Vector2) -> Vector2:
	var _u := local - Vector2(mapH * tile.x * 0.5, tile.y * 0.5)
	var _x := (_u.x / (tile.x * 0.5) + _u.y / (tile.y * 0.5)) * 0.5
	var _y := (_u.y / (tile.y * 0.5) - _u.x / (tile.x * 0.5)) * 0.5
	return Vector2(_x, _y)


# 英雄棋子左上角,站在格子中心，底边贴住格子 .
static func HeroPos(cell: Vector2i, mapH: int, tile: Vector2, heroSize: Vector2) -> Vector2:
	return CellCenter(cell, mapH, tile) - Vector2(heroSize.x * 0.5, heroSize.y - 6.0)


# 镜头位置 .
static func CameraPos(cell: Vector2i, mapH: int, tile: Vector2, heroSize: Vector2,
		zoom: float, clipSize: Vector2) -> Vector2:
	var _feet := HeroPos(cell, mapH, tile, heroSize) + Vector2(heroSize.x * 0.5, heroSize.y - 6.0)
	return clipSize * 0.5 - _feet * zoom


# 视野覆盖到的格矩形（含四周余量），用于流式加载 .
static func VisibleCellRect(rootPosition: Vector2, clipSize: Vector2, mapW: int, mapH: int,
		tile: Vector2, zoom: float, margin: int) -> Rect2i:
	var _inv := 1.0 / zoom
	var _view := Rect2(-rootPosition * _inv, clipSize * _inv)
	var _minX := INF
	var _maxX := -INF
	var _minY := INF
	var _maxY := -INF
	for _corner in [
		_view.position,
		_view.position + Vector2(_view.size.x, 0.0),
		_view.position + Vector2(0.0, _view.size.y),
		_view.position + _view.size,
	]:
		var _px: float = _corner.x
		var _py: float = _corner.y
		var _a: float = (_px - mapH * tile.x * 0.5) / (tile.x * 0.5)
		var _b: float = (_py - tile.y * 0.5) / (tile.y * 0.5)
		_minX = minf(_minX, (_a + _b) * 0.5)
		_maxX = maxf(_maxX, (_a + _b) * 0.5)
		_minY = minf(_minY, (_b - _a) * 0.5)
		_maxY = maxf(_maxY, (_b - _a) * 0.5)
	var _x0 := clampi(floori(_minX) - margin, 0, mapW - 1)
	var _y0 := clampi(floori(_minY) - margin, 0, mapH - 1)
	var _x1 := clampi(ceili(_maxX) + margin, 0, mapW - 1)
	var _y1 := clampi(ceili(_maxY) + margin, 0, mapH - 1)
	return Rect2i(_x0, _y0, maxi(_x1 - _x0 + 1, 0), maxi(_y1 - _y0 + 1, 0))


# 物件立绘左上角,底部对齐格子中心，各类留不同的抬升 .
static func ObjectPos(cell: Vector2i, size: Vector2, objectType: String,
		mapH: int, tile: Vector2) -> Vector2:
	var _center := CellCenter(cell, mapH, tile)
	var _lift := 0.0
	match objectType:
		"town":
			_lift = 0.0
		"mine":
			_lift = 0.0
		"monster":
			_lift = 16.0
		"resource", "chest":
			_lift = 10.0
		"mountain":
			_lift = 0.0
		"rock":
			_lift = 0.0
		"tree":
			_lift = 6.0
	return _center - Vector2(size.x * 0.5, size.y - _lift)


# fit贴图 .
static func FitTexture(controlSize: Vector2, texture: Texture2D, offset: Vector2) -> Rect2:
	var _texSize := Vector2.ZERO
	if texture != null:
		_texSize = texture.get_size()
	if _texSize.x <= 0.0 or _texSize.y <= 0.0:
		return Rect2(offset, controlSize)
	var _fit := minf(controlSize.x / _texSize.x, controlSize.y / _texSize.y)
	var _drawn := _texSize * _fit
	return Rect2(offset + (controlSize - _drawn) * 0.5, _drawn)


# 采样点包围盒，外扩 2 像素 .
static func PointsBounds(points: PackedVector2Array) -> Rect2:
	var _rect := Rect2(points[0], Vector2.ZERO)
	for _point in points:
		_rect = _rect.expand(_point)
	return _rect.grow(2.0)


# ------------------------------------------------------------------ 迈步 / 寻路 / 行走范围

# 是否门步进 .
static func IsGateStep(a: Vector2i, b: Vector2i, gatePairs: Array) -> bool:
	for _raw in gatePairs:
		var _pair: Array = _raw
		if (_pair[0] == a and _pair[1] == b) or (_pair[0] == b and _pair[1] == a):
			return true
	return false


# 世界的走动规则,目标格能走 .
static func CanStep(from: Vector2i, to: Vector2i, grid: AStarGrid2D, gatePairs: Array,
		mapW: int, mapH: int) -> bool:
	if not InBounds(to, mapW, mapH) or grid.is_point_solid(to):
		return false
	if from.x != to.x and from.y != to.y:
		if IsGateStep(from, to, gatePairs):
			return true
		if grid.is_point_solid(Vector2i(to.x, from.y)) or grid.is_point_solid(Vector2i(from.x, to.y)):
			return false
	return true


# 一步在屏幕上的长度（像素） .
const DEFAULT_TILE := Vector2(176.0, 88.0)


# 两个相邻格之间的屏幕长度 .
static func StepPixels(step: Vector2i, tile: Vector2) -> float:
	return Vector2(step.x * tile.x * 0.5 - step.y * tile.x * 0.5,
		step.x * tile.y * 0.5 + step.y * tile.y * 0.5).length()


# find路径 .
static func FindPath(from: Vector2i, to: Vector2i, grid: AStarGrid2D, gatePairs: Array,
		map: Dictionary, mapW: int, mapH: int, tile := DEFAULT_TILE, nodeBudget := -1) -> Array:
	if from == to:
		return [from]
	if not InBounds(from, mapW, mapH) or not InBounds(to, mapW, mapH) or grid.is_point_solid(to):
		return []
	var _targetPx := CellCenter(to, mapH, tile)
	var _open: Array = []
	var _bestG: Dictionary = {from: 0.0}
	var _came: Dictionary = {}
	var _expanded := 0
	HeapPush(_open, [0.0, 0.0, from])
	while not _open.is_empty():
		var _item: Array = HeapPop(_open)
		var _cell: Vector2i = _item[2]
		var _g: float = _item[1]
		if _cell == to:
			var _path: Array = [to]
			var _cursor := to
			while _came.has(_cursor):
				_cursor = _came[_cursor]
				_path.push_front(_cursor)
			return _path
		if nodeBudget > 0:
			_expanded += 1
			if _expanded > nodeBudget:
				return []
		if _g > float(_bestG.get(_cell, INF)):
			continue
		for _raw in NEIGHBORS:
			var _dir: Vector2i = _raw
			var _next := _cell + _dir
			if not CanStep(_cell, _next, grid, gatePairs, mapW, mapH):
				continue
			var _step := StepPixels(_dir, tile)
			if TerrainAt(map, _next) == ADVENTURE_MODEL_DEFINE.FOREST:
				_step *= 2.0
			var _ng := _g + _step
			if _ng >= float(_bestG.get(_next, INF)):
				continue
			_bestG[_next] = _ng
			_came[_next] = _cell
			# 直线距离是任何路径长度的下界，拿它当估价永远不高估，A* 才保证最短。
			var _h := CellCenter(_next, mapH, tile).distance_to(_targetPx)
			HeapPush(_open, [_ng + _h, _ng, _next])
	return []


# heappush .
static func HeapPush(heap: Array, item: Array) -> void:
	heap.append(item)
	var _i: int = heap.size() - 1
	while _i > 0:
		var _parent: int = (_i - 1) >> 1
		if float(heap[_parent][0]) <= float(item[0]):
			break
		heap[_i] = heap[_parent]
		_i = _parent
	heap[_i] = item


# heappop .
static func HeapPop(heap: Array) -> Array:
	var _top: Array = heap[0]
	var _last: Array = heap.pop_back()
	if not heap.is_empty():
		var _i: int = 0
		var _size: int = heap.size()
		while true:
			var _left: int = _i * 2 + 1
			if _left >= _size:
				break
			var _right: int = _left + 1
			var _child: int = _left
			if _right < _size and float(heap[_right][0]) < float(heap[_left][0]):
				_child = _right
			if float(heap[_child][0]) >= float(_last[0]):
				break
			heap[_i] = heap[_child]
			_i = _child
		heap[_i] = _last
	return _top


# ------------------------------------------------------------------ 视野窗口寻路

# windowsearchbegin .
static func WindowSearchBegin(from: Vector2i, click: Vector2i, grid: AStarGrid2D,
		gatePairs: Array, map: Dictionary, mapW: int, mapH: int, window: Rect2i,
		tile := DEFAULT_TILE, maxExpanded := -1) -> Dictionary:
	var _clickPx := CellCenter(click, mapH, tile)
	var _fromPx := CellCenter(from, mapH, tile)
	var _goalOk := InBounds(click, mapW, mapH) and window.has_point(click) \
		and not grid.is_point_solid(click)
	var _open: Array = []
	var _state := {
		"grid": grid,
		"gates": gatePairs,
		"map": map,
		"w": mapW,
		"h": mapH,
		"tile": tile,
		"window": window,
		"from": from,
		"click": click,
		"clickPx": _clickPx,
		"fromPx": _fromPx,
		"fromClick": _fromPx.distance_to(_clickPx),
		"hasGoal": _goalOk,
		"goal": click if _goalOk else Vector2i(-1, -1),
		"goalPx": _clickPx,
		"open": _open,
		"bestG": {from: 0.0},
		"came": {},
		"visited": [],
		"expanded": 0,
		"maxExpanded": maxExpanded,
		"done": false,
		"path": [],
		"target": Vector2i(-1, -1),
		"fallback": false,
	}
	if not InBounds(from, mapW, mapH) or not window.has_point(from):
		_state["done"] = true
		return _state
	if from == click:
		_state["done"] = true
		_state["path"] = [from]
		_state["target"] = from
		return _state
	var _h0 := _fromPx.distance_to(_clickPx) if _goalOk else 0.0
	HeapPush(_open, [_h0, 0.0, from])
	return _state


# 推一片 .
static func WindowSearchStep(state: Dictionary, budgetUsec: int) -> bool:
	if bool(state["done"]):
		return true
	var _open: Array = state["open"]
	var _bestG: Dictionary = state["bestG"]
	var _came: Dictionary = state["came"]
	var _visited: Array = state["visited"]
	var _grid: AStarGrid2D = state["grid"]
	var _gates: Array = state["gates"]
	var _map: Dictionary = state["map"]
	var _w: int = int(state["w"])
	var _h: int = int(state["h"])
	var _tile: Vector2 = state["tile"]
	var _window: Rect2i = state["window"]
	var _from: Vector2i = state["from"]
	var _goal: Vector2i = state["goal"]
	var _goalPx: Vector2 = state["goalPx"]
	var _hasGoal := bool(state["hasGoal"])
	var _expanded := int(state["expanded"])
	var _deadline := Time.get_ticks_usec() + maxi(budgetUsec, 1)
	while not _open.is_empty():
		var _item: Array = HeapPop(_open)
		var _cell: Vector2i = _item[2]
		var _g: float = _item[1]
		if _g > float(_bestG.get(_cell, INF)):
			continue
		_expanded += 1
		if _hasGoal and _cell == _goal:
			state["expanded"] = _expanded
			state["done"] = true
			state["target"] = _goal
			state["path"] = WindowBuildPath(_came, _from, _goal)
			return true
		_visited.append(_cell)
		var _cap := int(state["maxExpanded"])
		if _cap > 0 and _expanded >= _cap:
			# 展开预算用尽：不再铺新前沿，按已弹出的可达格收尾（比出发更近点击的最近格）。
			state["expanded"] = _expanded
			WindowFinishFallback(state)
			return true
		for _raw in NEIGHBORS:
			var _dir: Vector2i = _raw
			var _next := _cell + _dir
			if not _window.has_point(_next):
				continue
			if not CanStep(_cell, _next, _grid, _gates, _w, _h):
				continue
			var _step := StepPixels(_dir, _tile)
			if TerrainAt(_map, _next) == ADVENTURE_MODEL_DEFINE.FOREST:
				_step *= 2.0
			var _ng := _g + _step
			if _ng >= float(_bestG.get(_next, INF)):
				continue
			_bestG[_next] = _ng
			_came[_next] = _cell
			var _estimate := 0.0
			if _hasGoal:
				_estimate = CellCenter(_next, _h, _tile).distance_to(_goalPx)
			HeapPush(_open, [_ng + _estimate, _ng, _next])
		if Time.get_ticks_usec() >= _deadline:
			break
	state["expanded"] = _expanded
	if _open.is_empty():
		WindowFinishFallback(state)
	return bool(state["done"])


# 窗口搜索路径 .
static func WindowSearchPath(state: Dictionary) -> Array:
	var _path: Array = state.get("path", [])
	return _path


# 窗口搜索目标 .
static func WindowSearchTarget(state: Dictionary) -> Vector2i:
	var _target: Vector2i = state.get("target", Vector2i(-1, -1))
	return _target


# windowsearchstats .
static func WindowSearchStats(state: Dictionary) -> Dictionary:
	var _visited: Array = state.get("visited", [])
	var _path: Array = state.get("path", [])
	return {
		"done": bool(state.get("done", false)),
		"expanded": int(state.get("expanded", 0)),
		"visited": _visited.size(),
		"hasGoal": bool(state.get("hasGoal", false)),
		"target": state.get("target", Vector2i(-1, -1)),
		"pathLen": _path.size(),
		"fallback": bool(state.get("fallback", false)),
	}


# 窗口扫完仍没到点击格,从已弹出的可达格里挑新目标 .
static func WindowFinishFallback(state: Dictionary) -> void:
	if bool(state["done"]):
		return
	var _visited: Array = state["visited"]
	var _bestG: Dictionary = state["bestG"]
	var _from: Vector2i = state["from"]
	var _h: int = int(state["h"])
	var _tile: Vector2 = state["tile"]
	var _clickPx: Vector2 = state["clickPx"]
	var _fromClick := float(state["fromClick"])
	var _best := Vector2i(-1, -1)
	var _bestDist := _fromClick
	var _bestCost := INF
	for _raw in _visited:
		var _cell: Vector2i = _raw
		if _cell == _from:
			continue
		var _d := CellCenter(_cell, _h, _tile).distance_to(_clickPx)
		if _d >= _fromClick - 0.001:
			continue
		var _cost := float(_bestG.get(_cell, INF))
		if _d < _bestDist - 0.001 or (absf(_d - _bestDist) <= 0.001 and _cost < _bestCost):
			_best = _cell
			_bestDist = _d
			_bestCost = _cost
	state["done"] = true
	state["fallback"] = true
	state["target"] = _best
	state["path"] = [] if _best.x < 0 else WindowBuildPath(state["came"], _from, _best)


# 窗口构建路径 .
static func WindowBuildPath(came: Dictionary, from: Vector2i, to: Vector2i) -> Array:
	if to == from:
		return [from]
	if not came.has(to):
		return []
	var _path: Array = [to]
	var _cursor := to
	while _cursor != from:
		if not came.has(_cursor):
			return []
		_cursor = came[_cursor]
		_path.push_front(_cursor)
	return _path


# compute移动范围 .
static func ComputeMoveRange(start: Vector2i, grid: AStarGrid2D, gatePairs: Array,
		mapW: int, mapH: int, maxRange: int, cellLimit := -1) -> Dictionary:
	var _result: Dictionary = {}
	var _depth: Dictionary = {start: 0}
	var _frontier: Array = [start]
	var _head := 0
	while _head < _frontier.size():
		if cellLimit > 0 and _result.size() >= cellLimit:
			break
		var _cell: Vector2i = _frontier[_head]
		_head += 1
		var _steps := int(_depth.get(_cell, 0))
		if _steps >= maxRange:
			continue
		for _raw in NEIGHBORS:
			var _dir: Vector2i = _raw
			var _next := _cell + _dir
			if _depth.has(_next) or not CanStep(_cell, _next, grid, gatePairs, mapW, mapH):
				continue
			_depth[_next] = _steps + 1
			_result[_next] = true
			_frontier.append(_next)
	return _result


# 范围图里要描红边的格子,紧贴可达格,超出范围,本身实心 .
static func BlockedEdgeCells(rangeCells: Dictionary, start: Vector2i, grid: AStarGrid2D,
		mapW: int, mapH: int, maxRange: int) -> Dictionary:
	var _redCells: Dictionary = {}
	for _rawCell in rangeCells.keys():
		var _cell: Vector2i = _rawCell
		for _rawDir in NEIGHBORS:
			var _dir: Vector2i = _rawDir
			var _edge := _cell + _dir
			if not InBounds(_edge, mapW, mapH) or rangeCells.has(_edge) or _redCells.has(_edge):
				continue
			if maxi(absi(_edge.x - start.x), absi(_edge.y - start.y)) > maxRange:
				continue
			if grid.is_point_solid(_edge):
				_redCells[_edge] = true
	return _redCells


# gatepassages .
static func GatePassages(objects: Array, grid: AStarGrid2D, mapW: int, mapH: int,
		passage: Vector2i) -> Array:
	var _pairs: Array = []
	for _raw in objects:
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		if str(_obj.get("type", "")) != "prop" or str(_obj.get("variant", "")) != "watchtower":
			continue
		var _cell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		var _back := _cell + passage
		if not InBounds(_cell, mapW, mapH) or not InBounds(_back, mapW, mapH):
			continue
		if grid.is_point_solid(_cell) or grid.is_point_solid(_back):
			continue
		_pairs.append([_cell, _back])
	return _pairs


# ------------------------------------------------------------------ 水面

# deepwater格 .
static func DeepWaterCells(map: Dictionary, mapW: int, mapH: int, maxCells: int) -> Dictionary:
	var _deep: Dictionary = {}
	var _seen: Dictionary = {}
	for _y in range(mapH):
		for _x in range(mapW):
			var _start := Vector2i(_x, _y)
			if _seen.has(_start) or TerrainAt(map, _start) != ADVENTURE_MODEL_DEFINE.WATER:
				continue
			var _group: Array = [_start]
			_seen[_start] = true
			var _head := 0
			while _head < _group.size():
				var _cell: Vector2i = _group[_head]
				_head += 1
				for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					var _next: Vector2i = _cell + _dir
					if not InBounds(_next, mapW, mapH) or _seen.has(_next):
						continue
					if TerrainAt(map, _next) != ADVENTURE_MODEL_DEFINE.WATER:
						continue
					_seen[_next] = true
					_group.append(_next)
			if _group.size() > maxCells:
				for _rawCell in _group:
					_deep[_rawCell] = true
	return _deep


# deepwaterscanbegin .
static func DeepWaterScanBegin(map: Dictionary, mapW: int, mapH: int, maxCells: int) -> Dictionary:
	return {
		"map": map,
		"w": mapW,
		"h": mapH,
		"max": maxCells,
		"x": 0,
		"y": 0,
		"active": false,
		"group": [],
		"head": 0,
		"seen": {},
		"deep": {},
		"done": mapW <= 0 or mapH <= 0,
	}


# deepwaterscan步进 .
static func DeepWaterScanStep(state: Dictionary, budgetUsec: int) -> bool:
	if bool(state.get("done", false)):
		return true
	var _map: Dictionary = state["map"]
	var _mapW: int = int(state["w"])
	var _mapH: int = int(state["h"])
	var _maxCells: int = int(state["max"])
	var _seen: Dictionary = state["seen"]
	var _deep: Dictionary = state["deep"]
	var _group: Array = state["group"]
	var _head: int = int(state["head"])
	var _x: int = int(state["x"])
	var _y: int = int(state["y"])
	var _active := bool(state["active"])
	var _deadline := Time.get_ticks_usec() + maxi(budgetUsec, 1)
	# 扫描阶段每扫这么多格才看一次表：逐格取时会把这半段的优势吃掉。
	var _scanTick := 256
	while true:
		if not _active:
			if _y >= _mapH:
				state["done"] = true
				state["x"] = _x
				state["y"] = _y
				state["active"] = false
				state["group"] = []
				state["head"] = 0
				return true
			# 先看表再找起点：本分支暂停时手上没有半截连通块（active 一定是 false），
			# 断点只落在格与格之间，起点不会连同已标记的 seen 一起丢掉。
			_scanTick -= 1
			if _scanTick <= 0:
				_scanTick = 256
				if Time.get_ticks_usec() >= _deadline:
					state["x"] = _x
					state["y"] = _y
					state["active"] = false
					state["group"] = _group
					state["head"] = _head
					return false
			var _start := Vector2i(_x, _y)
			_x += 1
			if _x >= _mapW:
				_x = 0
				_y += 1
			if not _seen.has(_start) and TerrainAt(_map, _start) == ADVENTURE_MODEL_DEFINE.WATER:
				_group = [_start]
				_head = 0
				_seen[_start] = true
				_active = true
			continue
		if _head < _group.size():
			var _cell: Vector2i = _group[_head]
			_head += 1
			for _dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
				var _next: Vector2i = _cell + _dir
				if not InBounds(_next, _mapW, _mapH) or _seen.has(_next):
					continue
				if TerrainAt(_map, _next) != ADVENTURE_MODEL_DEFINE.WATER:
					continue
				_seen[_next] = true
				_group.append(_next)
			if Time.get_ticks_usec() >= _deadline:
				state["x"] = _x
				state["y"] = _y
				state["active"] = true
				state["group"] = _group
				state["head"] = _head
				return false
			continue
		# 当前连通块啃完：超过 max_cells 才整块记成深水，然后回去扫下一个起点。
		if _group.size() > _maxCells:
			for _rawCell in _group:
				_deep[_rawCell] = true
		_group = []
		_head = 0
		_active = false
		if Time.get_ticks_usec() >= _deadline:
			state["x"] = _x
			state["y"] = _y
			state["active"] = false
			state["group"] = _group
			state["head"] = _head
			return false
	return true


# deepwaterscanresult .
static func DeepWaterScanResult(state: Dictionary) -> Dictionary:
	var _deep: Dictionary = state.get("deep", {})
	return _deep


# ------------------------------------------------------------------ 图像字节

# rgbaword .
static func RgbaWord(color: Color) -> int:
	var _r := int(clampf(color.r * 255.0, 0.0, 255.0))
	var _g := int(clampf(color.g * 255.0, 0.0, 255.0))
	var _b := int(clampf(color.b * 255.0, 0.0, 255.0))
	var _a := int(clampf(color.a * 255.0, 0.0, 255.0))
	var _word := _r | (_g << 8) | (_b << 16) | (_a << 24)
	# 收进有符号 32 位（A 在最高字节，值常常“溢出”成负数），PackedInt32Array 存的就是这两补数。
	if _word >= 0x80000000:
		_word -= 0x100000000
	return _word


# ------------------------------------------------------------------ 迷雾

# 视野形状,屏幕上的圆（用户 11-02 口径） .
static func RevealCells(center: Vector2i, radius: int, explored: Dictionary,
		mapW: int, mapH: int, tile: Vector2) -> Array:
	var _out: Array = []
	var _half := Vector2(tile.x * 0.5, tile.y * 0.5)
	var _limit := float(radius) * _half.length()
	for _dy in range(-radius, radius + 1):
		for _dx in range(-radius, radius + 1):
			# 两个格心的世界距离 = 差值的投影长度；原点偏移在相减时抵消，不用传 map_h。
			var _delta := Vector2((_dx - _dy) * _half.x, (_dx + _dy) * _half.y)
			if _delta.length() > _limit:
				continue
			var _cell := center + Vector2i(_dx, _dy)
			if not InBounds(_cell, mapW, mapH) or explored.has(_cell):
				continue
			_out.append(_cell)
	return _out


# ------------------------------------------------------------------ 走路摆动

# 行走量步进 .
static func WalkAmountStep(current: float, moving: bool, delta: float) -> float:
	return move_toward(current, 1.0 if moving else 0.0, delta * (14.0 if moving else 8.0))


# 相位推进速率,走一格迈一步，长路线频率封顶 .
static func WalkRate(stepTime: float, stepsPerCell: float, maxHz: float) -> float:
	return minf(PI * stepsPerCell / maxf(stepTime, 0.01), TAU * maxHz)


# 某一相位下腿的角度/抬升,上身的起伏（相对层原点） .
static func WalkPose(phase: float, amount: float, swingDeg: float, legLift: float,
		bodyBob: float) -> Dictionary:
	var _swing := sin(phase) * amount
	var _angle := deg_to_rad(swingDeg) * _swing
	return {
		"angle": _angle,
		"legLY": -legLift * maxf(0.0, _swing),
		"legRY": -legLift * maxf(0.0, -_swing),
		"bodyBob": bodyBob * amount * (0.5 - 0.5 * cos(phase * 2.0)),
	}


# 朝向方向 .
static func FacingDir(fromCell: Vector2i, toCell: Vector2i) -> int:
	var _screenDx := (toCell.x - fromCell.x) - (toCell.y - fromCell.y)
	if _screenDx == 0:
		return 0
	return 1 if _screenDx > 0 else -1


# ------------------------------------------------------------------ 小地图 / 曲线

# 小地图上的英雄点,格子中心按等距投影落在「图真正画出来的矩形」里，再偏半个点 .
static func MinimapHeroPos(cell: Vector2i, mapW: int, mapH: int, drawn: Rect2) -> Vector2:
	return MinimapHeroPosF(Vector2(cell), mapW, mapH, drawn)


# 浮点格坐标版本,移动途中按脚下的连续位置算，点才不会一格一格跳 .
static func MinimapHeroPosF(cellPos: Vector2, mapW: int, mapH: int, drawn: Rect2) -> Vector2:
	return drawn.position + IsoAnchorF(cellPos, mapW, mapH) * drawn.size - Vector2(3, 3)


# 大图英雄点锚点,按格子在等距包围盒里的比例（0..1） .
static func CellAnchor(cell: Vector2i, mapW: int, mapH: int) -> Vector2:
	return CellAnchorF(Vector2(cell), mapW, mapH)


# 格anchorf .
static func CellAnchorF(cellPos: Vector2, mapW: int, mapH: int) -> Vector2:
	return IsoAnchorF(cellPos, mapW, mapH)


# isoanchorf .
static func IsoAnchorF(cellPos: Vector2, mapW: int, mapH: int) -> Vector2:
	var _span := float(maxi(mapW + mapH, 1))
	return Vector2(
		(cellPos.x - cellPos.y + float(mapH)) / _span,
		(cellPos.x + cellPos.y + 1.0) / _span)


# isoanchorview .
static func IsoAnchorView(cellPos: Vector2, mapH: int, viewCenter: Vector2, viewSpan: Vector2) -> Vector2:
	var _u := cellPos.x - cellPos.y + float(mapH)
	var _v := (cellPos.x + cellPos.y) * 0.5 + 0.5
	var _left := viewCenter.x - viewSpan.x * 0.5
	var _top := viewCenter.y - viewSpan.y * 0.5
	return Vector2(
		(_u - _left) / maxf(viewSpan.x, 1.0),
		(_v - _top) / maxf(viewSpan.y, 1.0))


# 一维滑动平均,把逐列算出来的曲线抹平，避免相邻列一跳一跳 .
static func SmoothCurve(values: PackedFloat32Array, radius: int) -> PackedFloat32Array:
	var _out := PackedFloat32Array()
	_out.resize(values.size())
	var _count := values.size()
	for _i in _count:
		var _total := 0.0
		var _hits := 0
		for _k in range(-radius, radius + 1):
			var _j := clampi(_i + _k, 0, _count - 1)
			_total += values[_j]
			_hits += 1
		_out[_i] = _total / float(maxi(_hits, 1))
	return _out
