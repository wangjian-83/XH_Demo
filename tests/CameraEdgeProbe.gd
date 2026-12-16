extends Node

## 一次性探针（只读）：地图右上角相机抖动。
## 英雄瞬移到右上角（等距图 y=0 顶边靠右，镜头 x 已经顶到 clamp 下界），
## 先静止 30 帧，再沿边连走/连点，逐帧记录 map_root.position：
## 打印相邻帧最大位移，x 方向翻转次数，停走后的回弹。
## 抖动来源预期：走动 tween 的目标是没钳过的 WorldLogic.CameraPos，
## 靠边时每步把地图拖出边界，走完又被 _process 的钳位拽回来（一步一跳）。

const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"
const FRAME_LIMIT := 20000
const IDLE_FRAMES := 30
const TILE_W := 176.0
const CAMERA_ZOOM := 0.5

var view: Control = null
var frames := 0
var started := false
var sample := false
var samples: Array = []


func _ready() -> void:
	print("PROBE camera_edge boot")
	if not await Kernel.Boot():
		print("PROBE boot failed")
		get_tree().quit(1)
		return
	var _packed := load(WORLD_SCENE) as PackedScene
	if _packed == null:
		print("PROBE world scene missing")
		get_tree().quit(1)
		return
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	get_tree().root.add_child(_host)
	view = _packed.instantiate() as Control
	_host.add_child(view)


func _process(_delta: float) -> void:
	frames += 1
	if sample and view != null:
		var _root := view.get("MapRoot") as Node2D
		if _root != null:
			samples.append(_root.position)
	if view == null or started:
		return
	if not bool(view.get("loaded")):
		if frames > FRAME_LIMIT:
			print("PROBE timeout waiting world load")
			get_tree().quit(1)
		return
	started = true
	Run()


func Run() -> void:
	await get_tree().process_frame
	var _grid: AStarGrid2D = view.get("loader").get("_grid")
	var _mapW := int(view.get("loader").get("_mapW"))
	var _mapH := int(view.get("loader").get("_mapH"))
	var _clip := (view.get("MapClip") as Control).size
	var _mapSize: Vector2 = view.get("loader").get("_mapSize")
	var _scaled := _mapSize * 0.5
	# 镜头 target.x 顶到下界的条件：x - y > w - clip.x / (TILE_W * zoom)。
	var _cornerSpan := ceili(float(_mapW) - _clip.x / (TILE_W * CAMERA_ZOOM))
	print("PROBE map=%dx%d clip=%s scaled=%s x_bounds=[%.1f, 0.0] y_bounds=[%.1f, 0.0] corner_span=%d" % [
		_mapW, _mapH, str(_clip), str(_scaled), _clip.x - _scaled.x, _clip.y - _scaled.y, _cornerSpan])
	var _run := FindCornerRun(_grid, _mapW, _mapH, _cornerSpan)
	if _run.size() < 2:
		print("PROBE no walkable corner run (run=%d)" % _run.size())
		get_tree().quit(1)
		return
	var _start: Vector2i = _run[0]
	var _farIndex := mini(6, _run.size() - 1)
	var _far: Vector2i = _run[_farIndex]
	print("PROBE corner run start=%s far=%s x-y=%d..%d" % [
		str(_start), str(_far), _start.x - _start.y, _far.x - _far.y])
	view.get("inputView").call("TeleportHero", _start)
	await get_tree().process_frame
	await get_tree().process_frame
	# 1) 静止：右上角站桩，镜头应完全不抖。
	samples.clear()
	sample = true
	for _i in range(IDLE_FRAMES):
		await get_tree().process_frame
	sample = false
	var _idle := Stats()
	print("PROBE idle frames=%d max_step=%.2f flips=%d rest=%s" % [
		int(_idle["frames"]), float(_idle["maxStep"]), int(_idle["flips"]), str(_idle["last"])])
	# 2) 沿边走一整段：停走后再多采 6 帧，抓 tween 目标越界后的回弹。
	samples.clear()
	sample = true
	view.call("MoveHeroTo", _far)
	var _deadline := Time.get_ticks_msec() + 10000
	while bool(view.get("heroView").get("_moving")) and Time.get_ticks_msec() < _deadline:
		await get_tree().process_frame
	for _i in range(6):
		await get_tree().process_frame
	sample = false
	var _walk := Stats()
	print("PROBE walk frames=%d max_step=%.2f flips=%d first=%s last=%s" % [
		int(_walk["frames"]), float(_walk["maxStep"]), int(_walk["flips"]),
		str(_walk["first"]), str(_walk["last"])])
	# 3) 贴着边一格一格连点：能抓“每步都越界再 snap”的高频来回。
	samples.clear()
	sample = true
	var _singles := 0
	for _index in range(_farIndex + 1, _run.size()):
		var _next: Vector2i = _run[_index]
		view.call("MoveHeroTo", _next)
		var _singleDeadline := Time.get_ticks_msec() + 3000
		while bool(view.get("heroView").get("_moving")) and Time.get_ticks_msec() < _singleDeadline:
			await get_tree().process_frame
		await get_tree().process_frame
		_singles += 1
	sample = false
	var _step := Stats()
	print("PROBE singles=%d frames=%d max_step=%.2f flips=%d rest=%s" % [
		_singles, int(_step["frames"]), float(_step["maxStep"]), int(_step["flips"]), str(_step["last"])])
	print("PROBE SUMMARY idle_max_step=%.2f walk_max_step=%.2f single_max_step=%.2f flips=%d" % [
		float(_idle["maxStep"]), float(_walk["maxStep"]), float(_step["maxStep"]),
		int(_walk["flips"]) + int(_step["flips"])])
	get_tree().quit(0)


## 顶边靠右找一段连续可走的横排（等距图 y 固定，x 递减），整段都落在镜头 x 越界区。
## 先找 10 格长的，找不到退到 3 格；实在没有就返回空（那角本来就是水/石头，抖动看不到）。
func FindCornerRun(grid: AStarGrid2D, mapW: int, mapH: int, cornerSpan: int) -> Array:
	for _want in [10, 3]:
		var _run := ScanCornerRun(grid, mapW, mapH, _want, cornerSpan)
		if not _run.is_empty():
			return _run
	return []


func ScanCornerRun(grid: AStarGrid2D, mapW: int, mapH: int, want: int, cornerSpan: int) -> Array:
	for _y in range(0, mini(14, mapH)):
		for _x0 in range(mapW - 1, maxi(mapW - 44, 0), -1):
			if _x0 - _y < cornerSpan:
				continue
			var _run: Array = []
			for _k in range(want):
				var _x := _x0 - _k
				if _x < 0:
					break
				var _cell := Vector2i(_x, _y)
				if _cell.x - _cell.y < cornerSpan:
					break
				if grid.is_point_solid(_cell):
					break
				_run.append(_cell)
			if _run.size() < want:
				continue
			var _from: Vector2i = _run[0]
			var _to: Vector2i = _run[_run.size() - 1]
			var _path: Array = view.call("FindPath", _from, _to)
			if _path.size() >= 2:
				return _run
	return []


func Stats() -> Dictionary:
	var _maxStep := 0.0
	var _total := 0.0
	var _flips := 0
	var _lastDir := 0
	for _i in range(1, samples.size()):
		var _delta: Vector2 = (samples[_i] as Vector2) - (samples[_i - 1] as Vector2)
		var _dist: float = _delta.length()
		_maxStep = maxf(_maxStep, _dist)
		_total += _dist
		if absf(_delta.x) > 0.5:
			var _dir: int = 1 if _delta.x > 0.0 else -1
			if _lastDir != 0 and _dir != _lastDir:
				_flips += 1
			_lastDir = _dir
	var _first := Vector2.ZERO
	var _last := Vector2.ZERO
	if not samples.is_empty():
		_first = samples[0]
		_last = samples[samples.size() - 1]
	return {
		"frames": samples.size(), "maxStep": _maxStep, "total": _total,
		"flips": _flips, "first": _first, "last": _last,
	}
