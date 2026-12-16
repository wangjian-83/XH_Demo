extends Node

## 点击起步延迟探针：静止点击，移动中点击，各量"点击到 _moving=true"的帧数与毫秒数。

const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"

var view: Control = null
var frames := 0
var started := false


func _ready() -> void:
	if not await Kernel.Boot():
		get_tree().quit(1)
		return
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	get_tree().root.add_child(_host)
	view = (load(WORLD_SCENE) as PackedScene).instantiate() as Control
	_host.add_child(view)


func _process(_delta: float) -> void:
	frames += 1
	if view == null or started:
		return
	if not bool(view.get("loaded")):
		return
	started = true
	Run()


func Run() -> void:
	await get_tree().process_frame
	var _grid: AStarGrid2D = view.get("loader").get("_grid")
	var _mapW := int(view.get("loader").get("_mapW"))
	var _mapH := int(view.get("loader").get("_mapH"))
	var _start := Vector2i(-1, -1)
	for _y in range(6, _mapH - 6):
		for _x in range(6, _mapW - 20):
			var _ok := true
			for _i in range(12):
				if _grid.is_point_solid(Vector2i(_x + _i, _y)):
					_ok = false
					break
			if _ok:
				_start = Vector2i(_x, _y)
				break
		if _start.x >= 0:
			break
	if _start.x < 0:
		print("LAT no lane")
		get_tree().quit(1)
		return
	view.get("inputView").call("TeleportHero", _start)
	await get_tree().process_frame
	await get_tree().process_frame
	# 静止点击：点到 8 格外
	await Measure("idle", _start + Vector2i(8, 0), 0)
	await WaitStop()
	# 移动中点击：先走起来，10 帧后改点更远处
	view.get("inputView").call("TeleportHero", _start)
	await get_tree().process_frame
	await get_tree().process_frame
	view.call("MoveHeroTo", _start + Vector2i(6, 0))
	await WaitMoving()
	for _i in range(10):
		await get_tree().process_frame
	await Measure("moving", _start + Vector2i(12, 0), 1)
	get_tree().quit(0)


func Measure(label: String, target: Vector2i, _kind: int) -> void:
	var _t0 := Time.get_ticks_usec()
	var _f0 := Engine.get_process_frames()
	view.call("TryPlayerMove", target)
	var _callMs := float(Time.get_ticks_usec() - _t0) / 1000.0
	var _waited := 0
	while not bool(view.get("heroView").get("_moving")) and _waited < 600:
		await get_tree().process_frame
		_waited += 1
	var _ms := float(Time.get_ticks_usec() - _t0) / 1000.0
	var _frames := Engine.get_process_frames() - _f0
	print("LAT %s frames=%d ms=%.1f call_ms=%.2f moving=%s" % [
		label, _frames, _ms, _callMs, str(view.get("heroView").get("_moving"))])


func WaitMoving() -> void:
	var _deadline := Time.get_ticks_msec() + 3000
	while not bool(view.get("heroView").get("_moving")) and Time.get_ticks_msec() < _deadline:
		await get_tree().process_frame


func WaitStop() -> void:
	var _deadline := Time.get_ticks_msec() + 20000
	while bool(view.get("heroView").get("_moving")) and Time.get_ticks_msec() < _deadline:
		await get_tree().process_frame
