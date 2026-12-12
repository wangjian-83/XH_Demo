extends Node

## 纯逻辑探针：视野+5格窗口内的可续算 A*。
## 判据：
##   1 开阔地能找到到点击格的完整路径，且不越窗；
##   2 点击格可走但被墙隔开：不越窗，自动换到离点击格最近、且比英雄更近的可达格；
##   3 点击格不可走：换到点击格旁边最近的可达格；
##   4 点击格被围死：换到包围圈外最近的可达格；
##   5 窗口边界：墙外有路也不许出窗；
##   6 分多次切片与一次跑完，路径一致；
##   7 瞭望塔门缝那条斜边仍能走；
##   8 41×41 全开窗口的最坏展开，单次切片不超过 8ms。
##
## 用法：Godot --headless --path . res://tests/WindowSearchProbe.tscn

const TILE := Vector2(176.0, 88.0)

var passed := 0
var failed := 0


func _ready() -> void:
	print("PROBE window_search start")
	TestOpenPath()
	TestWallFallback()
	TestSolidClick()
	TestEnclosedGoal()
	TestWindowBoundary()
	TestSlicedEqualsOneshot()
	TestGateEdge()
	TestWorstCaseBudget()
	print("RESULT: %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)


func Check(ok: bool, name: String, detail: String) -> void:
	if ok:
		passed += 1
		print("  PASS %s | %s" % [name, detail])
	else:
		failed += 1
		print("  FAIL %s | %s" % [name, detail])


# ------------------------------------------------------------------ 用例

func TestOpenPath() -> void:
	var _grid := MakeGrid(21, 21, [])
	var _map := MakeMap(21, 21)
	var _window := Rect2i(0, 0, 21, 21)
	var _hero := Vector2i(10, 10)
	var _click := Vector2i(15, 10)
	var _state := WorldLogic.WindowSearchBegin(_hero, _click, _grid, [], _map, 21, 21, _window, TILE)
	var _path := Run(_state)
	Check(_path.size() >= 2, "开阔地找到路径", "steps=%d" % _path.size())
	Check(PathStartEnd(_path, _hero, _click), "起终点正确", "start=%s end=%s" % [
		str(First(_path)), str(Last(_path))])
	Check(PathInWindow(_path, _window), "路径不越窗", "window=%s" % str(_window))
	Check(WorldLogic.WindowSearchTarget(_state) == _click, "目标就是点击格", "target=%s" % str(
		WorldLogic.WindowSearchTarget(_state)))


func TestWallFallback() -> void:
	var _solids: Array = []
	for _y in range(21):
		_solids.append(Vector2i(12, _y))
	var _grid := MakeGrid(21, 21, _solids)
	var _map := MakeMap(21, 21)
	var _window := Rect2i(0, 0, 21, 21)
	var _hero := Vector2i(10, 10)
	var _click := Vector2i(15, 10)
	var _state := WorldLogic.WindowSearchBegin(_hero, _click, _grid, [], _map, 21, 21, _window, TILE)
	var _path := Run(_state)
	var _target: Vector2i = WorldLogic.WindowSearchTarget(_state)
	Check(_target.x == 11, "墙边落在最近可达列", "target=%s" % str(_target))
	Check(Closer(_target, _click, _hero), "目标比英雄更接近点击点", "target=%s hero=%s click=%s" % [
		str(_target), str(_hero), str(_click)])
	Check(not _grid.is_point_solid(_target), "目标可走", str(_target))
	Check(PathStartEnd(_path, _hero, _target), "路径终点是新目标", "end=%s" % str(Last(_path)))
	Check(PathInWindow(_path, _window), "回退路径不越窗", "window=%s" % str(_window))


func TestSolidClick() -> void:
	var _grid := MakeGrid(21, 21, [Vector2i(15, 10)])
	var _map := MakeMap(21, 21)
	var _window := Rect2i(0, 0, 21, 21)
	var _hero := Vector2i(10, 10)
	var _click := Vector2i(15, 10)
	var _state := WorldLogic.WindowSearchBegin(_hero, _click, _grid, [], _map, 21, 21, _window, TILE)
	var _path := Run(_state)
	var _target: Vector2i = WorldLogic.WindowSearchTarget(_state)
	var _ring := maxi(absi(_target.x - _click.x), absi(_target.y - _click.y))
	Check(_ring == 1, "红格落在旁边", "target=%s ring=%d" % [str(_target), _ring])
	Check(Closer(_target, _click, _hero), "红格目标比英雄更接近点击点", "target=%s" % str(_target))
	Check(PathStartEnd(_path, _hero, _target), "红格路径终点正确", "end=%s" % str(Last(_path)))


func TestEnclosedGoal() -> void:
	var _solids: Array = []
	for _dy in range(-1, 2):
		for _dx in range(-1, 2):
			if _dx == 0 and _dy == 0:
				continue
			_solids.append(Vector2i(15 + _dx, 10 + _dy))
	var _grid := MakeGrid(21, 21, _solids)
	var _map := MakeMap(21, 21)
	var _window := Rect2i(0, 0, 21, 21)
	var _hero := Vector2i(5, 10)
	var _click := Vector2i(15, 10)
	var _state := WorldLogic.WindowSearchBegin(_hero, _click, _grid, [], _map, 21, 21, _window, TILE)
	var _path := Run(_state)
	var _target: Vector2i = WorldLogic.WindowSearchTarget(_state)
	var _outside := absi(_target.x - _click.x) > 1 or absi(_target.y - _click.y) > 1
	Check(_outside, "围死目标落在圈外", "target=%s" % str(_target))
	Check(Closer(_target, _click, _hero), "圈外目标比英雄更接近点击点", "target=%s" % str(_target))
	Check(PathStartEnd(_path, _hero, _target), "围死目标路径终点正确", "end=%s" % str(Last(_path)))


func TestWindowBoundary() -> void:
	var _solids: Array = []
	for _y in range(5, 26):
		_solids.append(Vector2i(18, _y))
	var _grid := MakeGrid(41, 41, _solids)
	var _map := MakeMap(41, 41)
	var _window := Rect2i(5, 5, 21, 21)
	var _hero := Vector2i(15, 15)
	var _click := Vector2i(20, 15)
	var _state := WorldLogic.WindowSearchBegin(_hero, _click, _grid, [], _map, 41, 41, _window, TILE)
	var _path := Run(_state)
	var _target: Vector2i = WorldLogic.WindowSearchTarget(_state)
	Check(_target.x <= 17, "墙外有路也不出去", "target=%s" % str(_target))
	Check(BestGInWindow(_state, _window), "搜索格全在窗口内", "window=%s" % str(_window))
	Check(PathInWindow(_path, _window), "路径全在窗口内", "steps=%d" % _path.size())
	Check(_target != _click, "点击格仍不可达", "target=%s" % str(_target))


func TestSlicedEqualsOneshot() -> void:
	var _grid := MakeGrid(41, 41, [])
	var _map := MakeMap(41, 41)
	var _window := Rect2i(0, 0, 41, 41)
	var _hero := Vector2i(5, 5)
	var _click := Vector2i(35, 35)
	var _one := WorldLogic.WindowSearchBegin(_hero, _click, _grid, [], _map, 41, 41, _window, TILE)
	var _onePath := Run(_one)
	var _sliced := WorldLogic.WindowSearchBegin(_hero, _click, _grid, [], _map, 41, 41, _window, TILE)
	var _slices := 0
	while not WorldLogic.WindowSearchStep(_sliced, 50):
		_slices += 1
		if _slices > 10000:
			break
	var _slicedPath: Array = WorldLogic.WindowSearchPath(_sliced)
	Check(_slices > 1, "确实分成多片", "slices=%d" % _slices)
	Check(_onePath == _slicedPath, "切片结果与一次跑完一致", "one=%d sliced=%d" % [
		_onePath.size(), _slicedPath.size()])


func TestGateEdge() -> void:
	var _grid := AStarGrid2D.new()
	_grid.region = Rect2i(0, 0, 5, 5)
	_grid.cell_size = TILE
	_grid.update()
	for _y in range(5):
		for _x in range(5):
			_grid.set_point_solid(Vector2i(_x, _y), true)
	for _cell in [Vector2i(1, 1), Vector2i(2, 1), Vector2i(2, 2), Vector2i(3, 3),
			Vector2i(4, 3), Vector2i(4, 4)]:
		_grid.set_point_solid(_cell, false)
	var _gates := [[Vector2i(2, 2), Vector2i(3, 3)]]
	var _map := MakeMap(5, 5)
	var _window := Rect2i(0, 0, 5, 5)
	var _hero := Vector2i(1, 1)
	var _click := Vector2i(4, 4)
	var _state := WorldLogic.WindowSearchBegin(_hero, _click, _grid, _gates, _map, 5, 5, _window, TILE)
	var _path := Run(_state)
	var _hasGate := false
	for _i in range(_path.size() - 1):
		if (_path[_i] as Vector2i) == Vector2i(2, 2) and (_path[_i + 1] as Vector2i) == Vector2i(3, 3):
			_hasGate = true
	Check(_path.size() >= 2 and (_path[_path.size() - 1] as Vector2i) == _click, "门缝路径到达", str(_path))
	Check(_hasGate, "门缝斜边被使用", str(_path))


func TestWorstCaseBudget() -> void:
	var _grid := MakeGrid(41, 41, [Vector2i(30, 20)])
	var _map := MakeMap(41, 41)
	var _window := Rect2i(0, 0, 41, 41)
	var _hero := Vector2i(20, 20)
	var _click := Vector2i(30, 20)
	var _state := WorldLogic.WindowSearchBegin(_hero, _click, _grid, [], _map, 41, 41, _window, TILE)
	var _slices := 0
	var _maxSliceUs := 0
	var _started := Time.get_ticks_usec()
	while true:
		var _t0 := Time.get_ticks_usec()
		var _done := WorldLogic.WindowSearchStep(_state, 3500)
		_maxSliceUs = maxi(_maxSliceUs, Time.get_ticks_usec() - _t0)
		_slices += 1
		if _done or _slices > 1000:
			break
	var _totalUs := Time.get_ticks_usec() - _started
	var _stats: Dictionary = WorldLogic.WindowSearchStats(_state)
	print("  PERF 41x41 total=%.1fms slices=%d max_slice=%.2fms expanded=%d visited=%d" % [
		float(_totalUs) / 1000.0, _slices, float(_maxSliceUs) / 1000.0,
		int(_stats.get("expanded", 0)), int(_stats.get("visited", 0))])
	Check(bool(_stats.get("done", false)), "最坏档跑完", str(_stats))
	Check(int(_stats.get("expanded", 0)) > 1500, "确实展开满窗口", "expanded=%d" % int(
		_stats.get("expanded", 0)))
	Check(_maxSliceUs < 8000, "单次切片不超过 8ms", "max=%.2fms" % (float(_maxSliceUs) / 1000.0))
	Check(BestGInWindow(_state, _window), "最坏档也不越窗", "window=%s" % str(_window))


# ------------------------------------------------------------------ 工具

func MakeGrid(w: int, h: int, solids: Array) -> AStarGrid2D:
	var _grid := AStarGrid2D.new()
	_grid.region = Rect2i(0, 0, w, h)
	_grid.cell_size = TILE
	_grid.update()
	for _raw in solids:
		_grid.set_point_solid(_raw as Vector2i, true)
	return _grid


func MakeMap(w: int, h: int) -> Dictionary:
	var _tiles: Array = []
	for _y in range(h):
		var _row: Array = []
		_row.resize(w)
		_row.fill(0)
		_tiles.append(_row)
	return {"tiles": _tiles}


func Run(state: Dictionary, budgetUsec := 1000000) -> Array:
	var _guard := 0
	while not WorldLogic.WindowSearchStep(state, budgetUsec):
		_guard += 1
		if _guard > 10000:
			break
	return WorldLogic.WindowSearchPath(state)


func PathStartEnd(path: Array, start: Vector2i, end: Vector2i) -> bool:
	if path.size() < 2:
		return false
	return (path[0] as Vector2i) == start and (path[path.size() - 1] as Vector2i) == end


func First(path: Array) -> Vector2i:
	return path[0] as Vector2i if not path.is_empty() else Vector2i(-1, -1)


func Last(path: Array) -> Vector2i:
	return path[path.size() - 1] as Vector2i if not path.is_empty() else Vector2i(-1, -1)


func PathInWindow(path: Array, window: Rect2i) -> bool:
	for _raw in path:
		if not window.has_point(_raw as Vector2i):
			return false
	return true


func BestGInWindow(state: Dictionary, window: Rect2i) -> bool:
	var _bestG: Dictionary = state.get("bestG", {})
	for _raw in _bestG.keys():
		if not window.has_point(_raw as Vector2i):
			return false
	return true


func Closer(cell: Vector2i, click: Vector2i, hero: Vector2i) -> bool:
	var _clickPx := WorldLogic.CellCenter(click, 41, TILE)
	var _cellPx := WorldLogic.CellCenter(cell, 41, TILE)
	var _heroPx := WorldLogic.CellCenter(hero, 41, TILE)
	return _cellPx.distance_to(_clickPx) < _heroPx.distance_to(_clickPx)
