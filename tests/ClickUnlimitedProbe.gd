extends Node

## 一次性探针（只读）：验证点击移动的新口径。
##   A 不按 A 点 10 格外的可走格 → 出发并走到（不再受 10 格限制）；
##   B 点在红格（实心）上 → 走到离它最近的可行走格；
##   C 按 A 时仍只认 10 格范围：范围外不动、绿格走一次收手。
##
## 用法：Godot --headless --path . res://tests/ClickUnlimitedProbe.tscn

const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"
const FRAME_LIMIT := 40000
const FAR_RING := 12
const TILE := Vector2(176.0, 88.0)

var view: Control = null
var frames := 0
var started := false
var passed := 0
var failed := 0


func _ready() -> void:
	print("PROBE click_unlimited boot")
	if not await Kernel.Boot():
		print("PROBE boot failed")
		get_tree().quit(1)
		return
	var _packed := load(WORLD_SCENE) as PackedScene
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	get_tree().root.add_child(_host)
	view = _packed.instantiate() as Control
	_host.add_child(view)


func _process(_delta: float) -> void:
	frames += 1
	if view == null or started:
		return
	if not bool(view.get("loaded")):
		if frames > FRAME_LIMIT:
			print("PROBE timeout waiting world load")
			get_tree().quit(1)
		return
	started = true
	Run()


func Check(ok: bool, name: String, detail: String) -> void:
	if ok:
		passed += 1
		print("  PASS %s | %s" % [name, detail])
	else:
		failed += 1
		print("  FAIL %s | %s" % [name, detail])


func WaitMoving(limitMs := 60000) -> void:
	await WaitStarted()
	var _deadline := Time.get_ticks_msec() + limitMs
	while bool(view.get("heroView").get("_moving")) and Time.get_ticks_msec() < _deadline:
		await get_tree().process_frame
	await get_tree().process_frame


func WaitStarted(limitFrames := 600) -> bool:
	var _frames := 0
	while _frames < limitFrames:
		if bool(view.get("heroView").get("_moving")):
			return true
		if not bool(view.get("inputView").SimPathPending()):
			return false
		_frames += 1
		await get_tree().process_frame
	return bool(view.get("heroView").get("_moving"))


func Run() -> void:
	await get_tree().process_frame
	var _grid: AStarGrid2D = view.get("loader").get("_grid")
	var _mapW := int(view.get("loader").get("_mapW"))
	var _mapH := int(view.get("loader").get("_mapH"))
	var _start := PickStart(_grid, _mapW, _mapH)
	if _start.x < 0:
		print("PROBE no open start")
		get_tree().quit(1)
		return
	print("PROBE start=%s" % str(_start))

	# ---- A 不按 A：点 10 格外也走
	view.get("inputView").call("TeleportHero", _start)
	await get_tree().process_frame
	await get_tree().process_frame
	var _far := FarWalkable(_grid, _start, _mapW, _mapH)
	if _far.x < 0:
		Check(false, "找 10 格外可走点", "无")
	else:
		var _span := maxi(absi(_far.x - _start.x), absi(_far.y - _start.y))
		view.call("TryPlayerMove", _far)
		var _started := await WaitStarted()
		Check(_span > 10 and _started, "不按A点10格外出发",
			"far=%s span=%d" % [str(_far), _span])
		await WaitMoving()
		Check(view.get("heroView").get("_heroCell") == _far, "不限格数走到目标", "end=%s" % str(view.get("heroView").get("_heroCell")))

	# ---- B 点红格：走到最近可走格
	view.get("inputView").call("TeleportHero", _start)
	await get_tree().process_frame
	await get_tree().process_frame
	var _reach: Dictionary = WorldLogic.ComputeMoveRange(
		_start, _grid, view.get("loader").get("gatePairs"), _mapW, _mapH, 13)
	var _solid := SolidWithReachableNeighbor(_grid, _start, _mapW, _mapH, _reach)
	if _solid.x < 0:
		Check(false, "找旁边有可达格的实心格", "无")
	else:
		view.call("TryPlayerMove", _solid)
		var _started := await WaitStarted()
		await WaitMoving(20000)
		var _end: Vector2i = view.get("heroView").get("_heroCell")
		Check(_started and not _grid.is_point_solid(_end) and Closer(_end, _solid, _start, _mapH),
			"点红格落到更近的可走格", "solid=%s end=%s" % [str(_solid), str(_end)])

	# ---- C 按 A：范围外不动，绿格走一次收手
	view.get("inputView").call("TeleportHero", _start)
	await get_tree().process_frame
	await get_tree().process_frame
	view.get("inputView").call("ToggleMoveRange")
	var _cells: Dictionary = view.get("inputView").get("_rangeCells")
	var _outside := OutsideRange(_grid, _cells, _start, _mapW, _mapH)
	if _outside.x >= 0:
		view.call("TryPlayerMove", _outside)
		await get_tree().process_frame
		await get_tree().process_frame
		Check(view.get("heroView").get("_heroCell") == _start and bool(view.get("inputView").get("rangeActive")),
			"按A点范围外不动", "outside=%s" % str(_outside))
	var _inside: Vector2i = _cells.keys()[0]
	view.call("TryPlayerMove", _inside)
	await get_tree().process_frame
	Check(bool(view.get("heroView").get("_moving")), "按A点绿格出发", "inside=%s" % str(_inside))
	await WaitMoving(20000)
	Check(view.get("heroView").get("_heroCell") == _inside and not bool(view.get("inputView").get("rangeActive")),
		"按A走到绿格并收手", "end=%s" % str(view.get("heroView").get("_heroCell")))

	print("RESULT: %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)


## 找一块够大的空地：远处点得到、A 范围也画得开。
func PickStart(grid: AStarGrid2D, mapW: int, mapH: int) -> Vector2i:
	for _margin in [22, 16, 12]:
		for _y in range(_margin, mapH - _margin):
			for _x in range(_margin, mapW - _margin):
				var _cell := Vector2i(_x, _y)
				var _ok := true
				for _dy in range(-8, 9):
					for _dx in range(-8, 9):
						if grid.is_point_solid(_cell + Vector2i(_dx, _dy)):
							_ok = false
							break
					if not _ok:
						break
				if _ok:
					return _cell
	return Vector2i(-1, -1)


## 10 格开外、走得到的一格。
func FarWalkable(grid: AStarGrid2D, start: Vector2i, mapW: int, mapH: int) -> Vector2i:
	for _radius in [FAR_RING, FAR_RING + 2]:
		for _dx in range(-_radius, _radius + 1):
			for _dy in range(-_radius, _radius + 1):
				if maxi(absi(_dx), absi(_dy)) != _radius:
					continue
				var _cell := start + Vector2i(_dx, _dy)
				if not WorldLogic.InBounds(_cell, mapW, mapH) or grid.is_point_solid(_cell):
					continue
				if (view.call("FindPath", start, _cell) as Array).size() >= 2:
					return _cell
	return Vector2i(-1, -1)


## 附近一个实心格，且它旁边有一格可达、且比出发格更接近点击点。
## 起点是半径 8 的空地，所以从 8 圈外开始找；13 圈内保证落在视野窗口里。
func SolidWithReachableNeighbor(grid: AStarGrid2D, start: Vector2i, mapW: int,
		mapH: int, reach: Dictionary) -> Vector2i:
	for _radius in range(8, 14):
		for _dx in range(-_radius, _radius + 1):
			for _dy in range(-_radius, _radius + 1):
				if maxi(absi(_dx), absi(_dy)) != _radius:
					continue
				var _cell := start + Vector2i(_dx, _dy)
				if not WorldLogic.InBounds(_cell, mapW, mapH) or not grid.is_point_solid(_cell):
					continue
				for _dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
						Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
					var _next: Vector2i = _cell + _dir
					if not reach.has(_next):
						continue
					if Closer(_next, _cell, start, mapH):
						return _cell
	return Vector2i(-1, -1)


func Closer(cell: Vector2i, click: Vector2i, from: Vector2i, mapH: int) -> bool:
	var _clickPx := WorldLogic.CellCenter(click, mapH, TILE)
	var _cellPx := WorldLogic.CellCenter(cell, mapH, TILE)
	var _fromPx := WorldLogic.CellCenter(from, mapH, TILE)
	return _cellPx.distance_to(_clickPx) < _fromPx.distance_to(_clickPx)


## 10 格范围外、可走的一格。
func OutsideRange(grid: AStarGrid2D, cells: Dictionary, start: Vector2i,
		mapW: int, mapH: int) -> Vector2i:
	for _radius in [11, 12]:
		for _dx in range(-_radius, _radius + 1):
			for _dy in range(-_radius, _radius + 1):
				if maxi(absi(_dx), absi(_dy)) != _radius:
					continue
				var _cell := start + Vector2i(_dx, _dy)
				if not WorldLogic.InBounds(_cell, mapW, mapH) or grid.is_point_solid(_cell):
					continue
				if not cells.has(_cell):
					return _cell
	return Vector2i(-1, -1)
