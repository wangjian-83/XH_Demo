extends Node

## 只读探针：红格点击的耗时（旧 515ms 场景的替代测量）。
## 判据：
##   1 天灾刚改过网格修订号时点击，调用仍 <5ms（只建任务）；
##   2 任务起步并完成；
##   3 任务期间单帧最大不超过 50ms（headless 噪声容忍）。
##
## 用法：Godot --headless --path . res://tests/ClickSolidTimeProbe.tscn

const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"
const TILE := Vector2(176.0, 88.0)
const FRAME_LIMIT := 40000

var view: Control = null
var frames := 0
var started := false
var passed := 0
var failed := 0
var track := false
var lastUs := 0
var maxUs := 0


func _ready() -> void:
	print("PROBE click_solid_time start")
	if not await Kernel.Boot():
		print("PROBE boot failed")
		get_tree().quit(1)
		return
	var _packed := load(WORLD_SCENE) as PackedScene
	if _packed == null:
		print("PROBE no scene")
		get_tree().quit(1)
		return
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	get_tree().root.add_child(_host)
	view = _packed.instantiate() as Control
	_host.add_child(view)


func _process(_delta: float) -> void:
	frames += 1
	if track:
		var _now := Time.get_ticks_usec()
		if lastUs > 0:
			maxUs = maxi(maxUs, _now - lastUs)
		lastUs = _now
	if view == null or started:
		return
	if not bool(view.get("loaded")):
		if frames > FRAME_LIMIT:
			print("PROBE load timeout")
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


func Run() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	# 本机存档若留着 settings/move_mode=direct，点击走位会被直走模式接管：
	# 探针按点地走测，只在内存里切回 click，不写用户存档。
	view.get("inputView").set("moveMode", "click")
	var _controller = view.get("heroView").get("heroController")
	if _controller != null:
		_controller.SetStrategy("click")
	var _grid: AStarGrid2D = view.get("loader").get("_grid")
	var _w := int(view.get("loader").get("_mapW"))
	var _h := int(view.get("loader").get("_mapH"))
	var _hero: Vector2i = view.get("heroView").get("_heroCell")
	var _reach: Dictionary = WorldLogic.ComputeMoveRange(
		_hero, _grid, view.get("loader").get("gatePairs"), _w, _h, 13)
	var _solid := PickSolid(_grid, _hero, _w, _h, _reach)
	print("PROBE map=%dx%d hero=%s solid=%s" % [_w, _h, str(_hero), str(_solid)])
	if _solid.x < 0:
		Check(false, "找红格", "无")
	else:
		# 模拟旧版"缓存刚作废"的天灾窗口：改一次网格修订号。
		var _disaster = view.get("loader").get("disasterLayer")
		if _disaster != null:
			_disaster.GridRev += 1
		var _t0 := Time.get_ticks_usec()
		view.call("TryPlayerMove", _solid)
		var _callUs := Time.get_ticks_usec() - _t0
		track = true
		lastUs = Time.get_ticks_usec()
		maxUs = 0
		var _started := await WaitStarted()
		await WaitFinished()
		track = false
		print("  PERF call=%.2fms frame_max=%.2fms started=%s end=%s" % [
			float(_callUs) / 1000.0, float(maxUs) / 1000.0, str(_started),
			str(view.get("heroView").get("_heroCell"))])
		Check(_callUs < 5000, "点击调用不阻塞", "call=%.2fms" % (float(_callUs) / 1000.0))
		Check(_started, "任务起步并完成", "end=%s" % str(view.get("heroView").get("_heroCell")))
		Check(maxUs < 50000, "任务期间单帧不超过 50ms", "max=%.2fms" % (
			float(maxUs) / 1000.0))
	print("RESULT: %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)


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


func WaitFinished(limitMs := 60000) -> void:
	var _deadline := Time.get_ticks_msec() + limitMs
	while bool(view.get("heroView").get("_moving")) and Time.get_ticks_msec() < _deadline:
		await get_tree().process_frame
	await get_tree().process_frame


func PickSolid(grid: AStarGrid2D, hero: Vector2i, w: int, h: int,
		reach: Dictionary) -> Vector2i:
	for _ring in range(3, 9):
		for _dy in range(-_ring, _ring + 1):
			for _dx in range(-_ring, _ring + 1):
				if maxi(absi(_dx), absi(_dy)) != _ring:
					continue
				var _cell := hero + Vector2i(_dx, _dy)
				if _cell.x < 1 or _cell.y < 1 or _cell.x >= w - 1 or _cell.y >= h - 1:
					continue
				if not grid.is_point_solid(_cell):
					continue
				for _dir in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
						Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
					var _next: Vector2i = _cell + _dir
					if reach.has(_next) and Closer(_next, _cell, hero, h):
						return _cell
	return Vector2i(-1, -1)


func Closer(cell: Vector2i, click: Vector2i, from: Vector2i, mapH: int) -> bool:
	var _clickPx := WorldLogic.CellCenter(click, mapH, TILE)
	var _cellPx := WorldLogic.CellCenter(cell, mapH, TILE)
	var _fromPx := WorldLogic.CellCenter(from, mapH, TILE)
	return _cellPx.distance_to(_clickPx) < _fromPx.distance_to(_clickPx)
