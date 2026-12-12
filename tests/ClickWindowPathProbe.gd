extends Node

## 世界视图集成探针：点击寻路改成窗口任务后，验证
##   A 普通可走目标：点击不阻塞，任务起步，走到目标；
##   B 红格目标：落到可走格，且比出发格更接近点击点；
##   C 同一帧连点三次：只保留最后一次任务；
##   D 天灾刚改过网格修订号时点红格：点击调用仍 <5ms，任务照常完成。
##
## 用法：Godot --headless --path . res://tests/ClickWindowPathProbe.tscn

const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"
const TILE := Vector2(176.0, 88.0)
const FRAME_LIMIT := 40000

var view: Control = null
var frames := 0
var started := false
var passed := 0
var failed := 0
var trackFrames := false
var lastTickUs := 0
var maxFrameUs := 0


func _ready() -> void:
	print("PROBE click_window boot")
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
	if trackFrames:
		var _now := Time.get_ticks_usec()
		if lastTickUs > 0:
			maxFrameUs = maxi(maxFrameUs, _now - lastTickUs)
		lastTickUs = _now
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
	var _grid: AStarGrid2D = view.get("loader").get("_grid")
	var _w := int(view.get("loader").get("_mapW"))
	var _h := int(view.get("loader").get("_mapH"))
	var _start: Vector2i = view.get("heroView").get("_heroCell")
	print("PROBE map=%dx%d hero=%s" % [_w, _h, str(_start)])

	# ---- A 普通可走目标
	var _target := PickWalkable(_grid, _start, _w, _h, 2, 6)
	if _target.x < 0:
		Check(false, "找可走目标", "无")
	else:
		var _clickUs := Click(_target)
		Check(_clickUs < 5000, "点击不阻塞", "call=%.2fms" % (float(_clickUs) / 1000.0))
		Check(await WaitStarted(), "窗口寻路起步", "pending=%s" % str(view.get("inputView").SimPathPending()))
		await WaitFinished()
		Check(Vector2i(view.get("heroView").get("_heroCell")) == _target, "走到可走目标", "end=%s target=%s" % [
			str(view.get("heroView").get("_heroCell")), str(_target)])
		print("  INFO A frame_max=%.2fms" % (float(maxFrameUs) / 1000.0))

	# ---- B 红格目标
	view.get("inputView").call("TeleportHero", _start)
	await get_tree().process_frame
	await get_tree().process_frame
	var _solid := PickSolid(_grid, _start, _w, _h, 3, 8)
	if _solid.x < 0:
		Check(false, "找红格目标", "无")
	else:
		var _clickUs := Click(_solid)
		Check(_clickUs < 5000, "红格点击不阻塞", "call=%.2fms" % (float(_clickUs) / 1000.0))
		var _started := await WaitStarted()
		await WaitFinished()
		var _end: Vector2i = view.get("heroView").get("_heroCell")
		Check(_started and not _grid.is_point_solid(_end), "红格落到可走格", "solid=%s end=%s" % [
			str(_solid), str(_end)])
		Check(Closer(_end, _solid, _start, _h), "红格方向正确", "end=%s click=%s from=%s" % [
			str(_end), str(_solid), str(_start)])
		print("  INFO B frame_max=%.2fms" % (float(maxFrameUs) / 1000.0))

	# ---- C 同一帧连点三次
	view.get("inputView").call("TeleportHero", _start)
	await get_tree().process_frame
	await get_tree().process_frame
	var _targets := PickWalkables(_grid, _start, _w, _h, 2, 5, 3)
	if _targets.size() < 3:
		Check(false, "找三个可走目标", "count=%d" % _targets.size())
	else:
		Click(_targets[0])
		Click(_targets[1])
		var _lastClickUs := Click(_targets[2])
		Check(_lastClickUs < 5000, "连点最后一击不阻塞", "call=%.2fms" % (
			float(_lastClickUs) / 1000.0))
		var _started := await WaitStarted()
		await WaitFinished()
		var _end: Vector2i = view.get("heroView").get("_heroCell")
		Check(_started and _end == _targets[2], "连点只走最后一次", "end=%s last=%s" % [
			str(_end), str(_targets[2])])
		print("  INFO C frame_max=%.2fms" % (float(maxFrameUs) / 1000.0))

	# ---- D 天灾刚改过网格修订号时点红格
	view.get("inputView").call("TeleportHero", _start)
	await get_tree().process_frame
	await get_tree().process_frame
	var _solid2 := PickSolid(_grid, _start, _w, _h, 3, 8)
	if _solid2.x < 0:
		Check(false, "改网格后找红格", "无")
	else:
		var _disaster = view.get("loader").get("disasterLayer")
		if _disaster != null:
			_disaster.GridRev += 1
		var _clickUs := Click(_solid2)
		Check(_clickUs < 5000, "改网格后点击不阻塞", "call=%.2fms" % (
			float(_clickUs) / 1000.0))
		var _started := await WaitStarted()
		await WaitFinished()
		Check(_started, "改网格后任务仍完成", "end=%s" % str(view.get("heroView").get("_heroCell")))
		print("  INFO D frame_max=%.2fms" % (float(maxFrameUs) / 1000.0))

	print("RESULT: %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)


func Click(cell: Vector2i) -> int:
	trackFrames = true
	lastTickUs = Time.get_ticks_usec()
	maxFrameUs = 0
	var _started := Time.get_ticks_usec()
	view.call("TryPlayerMove", cell)
	return Time.get_ticks_usec() - _started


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
	trackFrames = false


func PickWalkable(grid: AStarGrid2D, start: Vector2i, w: int, h: int,
		minRing: int, maxRing: int) -> Vector2i:
	for _ring in range(minRing, maxRing + 1):
		for _dy in range(-_ring, _ring + 1):
			for _dx in range(-_ring, _ring + 1):
				if maxi(absi(_dx), absi(_dy)) != _ring:
					continue
				var _cell := start + Vector2i(_dx, _dy)
				if _cell.x < 1 or _cell.y < 1 or _cell.x >= w - 1 or _cell.y >= h - 1:
					continue
				if grid.is_point_solid(_cell):
					continue
				if (view.call("FindPath", start, _cell) as Array).size() < 2:
					continue
				return _cell
	return Vector2i(-1, -1)


func PickWalkables(grid: AStarGrid2D, start: Vector2i, w: int, h: int,
		minRing: int, maxRing: int, count: int) -> Array:
	var _out: Array = []
	for _ring in range(minRing, maxRing + 1):
		for _dy in range(-_ring, _ring + 1):
			for _dx in range(-_ring, _ring + 1):
				if maxi(absi(_dx), absi(_dy)) != _ring:
					continue
				var _cell := start + Vector2i(_dx, _dy)
				if _cell.x < 1 or _cell.y < 1 or _cell.x >= w - 1 or _cell.y >= h - 1:
					continue
				if grid.is_point_solid(_cell):
					continue
				if (view.call("FindPath", start, _cell) as Array).size() < 2:
					continue
				_out.append(_cell)
				if _out.size() >= count:
					return _out
	return _out


func PickSolid(grid: AStarGrid2D, start: Vector2i, w: int, h: int,
		minRing: int, maxRing: int) -> Vector2i:
	for _ring in range(minRing, maxRing + 1):
		for _dy in range(-_ring, _ring + 1):
			for _dx in range(-_ring, _ring + 1):
				if maxi(absi(_dx), absi(_dy)) != _ring:
					continue
				var _cell := start + Vector2i(_dx, _dy)
				if _cell.x < 1 or _cell.y < 1 or _cell.x >= w - 1 or _cell.y >= h - 1:
					continue
				if not grid.is_point_solid(_cell):
					continue
				return _cell
	return Vector2i(-1, -1)


func Closer(cell: Vector2i, click: Vector2i, from: Vector2i, mapH: int) -> bool:
	var _clickPx := WorldLogic.CellCenter(click, mapH, TILE)
	var _cellPx := WorldLogic.CellCenter(cell, mapH, TILE)
	var _fromPx := WorldLogic.CellCenter(from, mapH, TILE)
	return _cellPx.distance_to(_clickPx) < _fromPx.distance_to(_clickPx)
