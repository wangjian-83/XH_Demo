extends Node

## 一次性对照探针（只读）：同一张图，同一出发格，同一目标格，
## 分别用「不按 A 直接点地」和「按 A 开范围后点地」两条入口走一遍，
## 比每一批 cells_revealed 的格数顺序，到达用时，走完后的已探索格总数。
##
## 用法：Godot --headless --path . res://tests/FogMovePathProbe.tscn

const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"
const FRAME_LIMIT := 40000
## 与 WorldView.MOVE_RANGE 同一个数（脚本常量取不到引用，这里对齐一份）。
const MOVE_RANGE := 10

var view: Control = null
var fog = null
var bursts: Array = []
var frames := 0
var started := false


func _ready() -> void:
	print("PROBE fog_move_path boot")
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


## 揭雾批次：记下这一批的格数与发起时的脚下格（_on_hero_step 先写脚下格再揭雾）。
func OnRevealed(cells: Array, animate: bool) -> void:
	bursts.append({"n": cells.size(), "animate": animate, "hero": view.get("heroView").get("_heroCell")})


func ExploredCount() -> int:
	var _explored: Dictionary = fog.get("_explored")
	return _explored.size()


func Run() -> void:
	await get_tree().process_frame
	var _grid: AStarGrid2D = view.get("loader").get("_grid")
	var _mapW := int(view.get("loader").get("_mapW"))
	var _mapH := int(view.get("loader").get("_mapH"))
	fog = view.get("_fogLayer")
	var _mapDict: Dictionary = view.get("loader").get("map")
	print("PROBE map=%dx%d seed=%d radius=%d move_range=%d" % [
		_mapW, _mapH, int(_mapDict.get("seed", 0)),
		int(fog.call("RevealRadius")), MOVE_RANGE])
	var _start := PickStart(_grid, _mapW, _mapH)
	if _start.x < 0:
		print("PROBE no open start")
		get_tree().quit(1)
		return
	# 目标：在 10 格范围里挑 A* 步数最多的那一格，两条入口都必然合法，路线也最长。
	var _cells: Dictionary = view.get("inputView").call("ComputeMoveRange", _start)
	var _target := FarthestCell(_start, _cells, _grid, _mapDict, _mapW, _mapH)
	if _target.x < 0:
		print("PROBE no target")
		get_tree().quit(1)
		return
	var _path: Array = view.call("FindPath", _start, _target)
	print("PROBE start=%s target=%s path_steps=%d" % [str(_start), str(_target), _path.size() - 1])

	var _direct := await Walk(_start, _target, false)
	var _withA := await Walk(_start, _target, true)
	# 范围遮罩那一层的口径：按 A 后画进 range_image 的格数（这些格画在迷雾上方）。
	var _lattice := RangeLattice(_start)

	print("CASE direct bursts=%s ms=%d explored=%d" % [
		str(_direct["seq"]), int(_direct["ms"]), int(_direct["explored"])])
	print("CASE pressA  bursts=%s ms=%d explored=%d" % [
		str(_withA["seq"]), int(_withA["ms"]), int(_withA["explored"])])
	print("CASE range_lattice_cells=%d (画在迷雾上方，不吃已探索裁剪)" % _lattice)
	var _sameSeq: bool = str(_direct["seq"]) == str(_withA["seq"])
	var _sameExplored: bool = int(_direct["explored"]) == int(_withA["explored"])
	print("JUDGE 揭雾批次顺序一致=%s 走完已探索格数一致=%s 用时 direct=%dms pressA=%dms" % [
		str(_sameSeq), str(_sameExplored), int(_direct["ms"]), int(_withA["ms"])])
	print("RESULT: %s" % ("SAME" if _sameSeq and _sameExplored else "DIFFERENT"))
	get_tree().quit(0)


## 跑一遍：重置迷雾 → 传送到出发格 → 按口径发起移动 → 等到达。
func Walk(start: Vector2i, target: Vector2i, useA: bool) -> Dictionary:
	fog.call("ConfigureFog", int(view.get("loader").get("_mapW")), int(view.get("loader").get("_mapH")))
	bursts.clear()
	view.get("inputView").call("TeleportHero", start)
	await get_tree().process_frame
	await get_tree().process_frame
	var _baseline := ExploredCount()
	fog.CellsRevealed.connect(OnRevealed)
	var _began := Time.get_ticks_msec()
	if useA:
		view.get("inputView").call("ToggleMoveRange")
		var _active := bool(view.get("inputView").get("rangeActive"))
		if not _active:
			print("PROBE 按 A 没能开范围")
	var _cellsBefore: int = (view.get("inputView").get("_rangeCells") as Dictionary).size() if useA else -1
	view.call("TryPlayerMove", target)
	var _guard := 0
	while bool(view.get("heroView").get("_moving")) and _guard < FRAME_LIMIT:
		await get_tree().process_frame
		_guard += 1
	await get_tree().process_frame
	fog.CellsRevealed.disconnect(OnRevealed)
	var _seq: Array = []
	for _raw in bursts:
		var _burst: Dictionary = _raw
		_seq.append(int(_burst["n"]))
	if useA:
		print("PROBE pressA 开范围时 range_cells=%d（发起点击前应已收起）" % _cellsBefore)
	return {
		"seq": _seq,
		"ms": Time.get_ticks_msec() - _began,
		"explored": ExploredCount() - _baseline,
		"heroEnd": str(view.get("heroView").get("_heroCell")),
	}


## 按 A 后 range_image 里被画上的格数：可达格 + 边界实心格，与揭雾无关。
func RangeLattice(start: Vector2i) -> int:
	var _cells: Dictionary = view.get("inputView").call("ComputeMoveRange", start)
	var _mapW := int(view.get("loader").get("_mapW"))
	var _mapH := int(view.get("loader").get("_mapH"))
	var _red: Dictionary = WorldLogic.BlockedEdgeCells(
		_cells, start, view.get("loader").get("_grid"), _mapW, _mapH, MOVE_RANGE)
	return _cells.size() + _red.size()


## 找一块半径 10 格全空的出发格，路线不受绕路干扰。
func PickStart(grid: AStarGrid2D, mapW: int, mapH: int) -> Vector2i:
	for _y in range(12, mapH - 12):
		for _x in range(12, mapW - 12):
			var _cell := Vector2i(_x, _y)
			var _ok := true
			for _dy in range(-10, 11):
				for _dx in range(-10, 11):
					if grid.is_point_solid(_cell + Vector2i(_dx, _dy)):
						_ok = false
						break
				if not _ok:
					break
			if _ok:
				return _cell
	return Vector2i(-1, -1)


## 范围内 A* 步数最多的格子。
func FarthestCell(start: Vector2i, cells: Dictionary, grid: AStarGrid2D,
		mapDict: Dictionary, mapW: int, mapH: int) -> Vector2i:
	var _gatePairs: Array = view.get("loader").get("gatePairs")
	var _best := Vector2i(-1, -1)
	var _bestSteps := 0
	for _raw in cells.keys():
		var _cell: Vector2i = _raw
		var _path: Array = WorldLogic.FindPath(start, _cell, grid, _gatePairs,
			mapDict, mapW, mapH)
		if _path.size() > _bestSteps:
			_bestSteps = _path.size()
			_best = _cell
	return _best
