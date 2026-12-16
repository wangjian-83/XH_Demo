extends Node

## 逐帧打点：路径点数，胡萝卜下标，真实位移与真实耗时。
## 用法：Godot --headless --path . res://tests/BirdFrameProbe.tscn

const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"

var view: Control = null
var frames := 0
var started := false


func _ready() -> void:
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
		if frames > 20000:
			print("PROBE timeout")
			get_tree().quit(1)
		return
	started = true
	Run()


func Run() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var _layer = view.get("loader").get("birdLayer")
	var _mapRoot: Node2D = view.get("MapRoot")
	var _zoom := float(view.get("CAMERA_ZOOM"))
	_layer.call("ReleaseAllBirds")
	await get_tree().process_frame
	view.get("_env").call("OnDebugBird")
	await get_tree().process_frame
	var _birds: Array = _layer.get("birds")
	if _birds.is_empty():
		print("PROBE no bird")
		get_tree().quit(1)
		return
	var _rec: Dictionary = _birds[_birds.size() - 1]
	var _node = _rec["node"]
	var _brain = _rec["brain"]
	var _prev: Vector2 = _node.call("GroundPoint")
	var _t0 := Time.get_ticks_usec()
	var _lastT := _t0
	var _dist := 0.0
	for _i in 240:
		await get_tree().process_frame
		var _g: Vector2 = _node.call("GroundPoint")
		_dist += _g.distance_to(_prev)
		_prev = _g
		var _now := Time.get_ticks_usec()
		if _i % 30 == 0 or _i < 6:
			var _path: PackedVector2Array = _brain.get("_path")
			var _sp := _g * _zoom + _mapRoot.position
			print("PROBE f=%d t=%.3f dt=%.2fms path=%d idx=%d kind=%s entry=%s speed=%.0f ground_screen=%s moved=%.1f" % [
				_i, float(_now - _t0) / 1.0e6, float(_now - _lastT) / 1000.0,
				_path.size(), int(_brain.get("pathIdx")), str(_brain.get("_kind")),
				str(_brain.get("entryDir")), float(_brain.get("_speed")),
				str(_sp.round()), _dist])
		_lastT = _now
	var _elapsed := float(Time.get_ticks_usec() - _t0) / 1.0e6
	print("PROBE TOTAL frames=240 elapsed=%.3fs moved=%.1fpx real_speed=%.0fpx/s" % [
		_elapsed, _dist, _dist / maxf(_elapsed, 0.001)])
	get_tree().quit(0)
