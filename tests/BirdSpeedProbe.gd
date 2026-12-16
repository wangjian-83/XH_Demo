extends Node

## 一只鸟从出生到离开画面，逐帧记录：屏幕位置，速度，路径剩余点。
## 只读。用法：
##   Godot --headless --path . res://tests/BirdSpeedProbe.tscn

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
	var _draw := func() -> void:
		pass
	for _attempt in 3:
		_layer.call("ReleaseAllBirds")
		await get_tree().process_frame
		view.get("_env").call("OnDebugBird")
		await get_tree().process_frame
		var _birds: Array = _layer.get("birds")
		if _birds.is_empty():
			continue
		var _rec: Dictionary = _birds[_birds.size() - 1]
		var _node = _rec["node"]
		var _brain = _rec["brain"]
		var _prev := (_node.call("GroundPoint") as Vector2)
		var _prevT := Time.get_ticks_usec()
		var _inViewRun := 0
		var _total := 0
		var _speedView := 0.0
		var _speedViewN := 0
		var _pathLen := (_brain.get("_path") as PackedVector2Array).size()
		for _i in 600:
			await get_tree().process_frame
			if not is_instance_valid(_node):
				break
			_total += 1
			var _g: Vector2 = _node.call("GroundPoint")
			var _now := Time.get_ticks_usec()
			var _dt := maxf(float(_now - _prevT) / 1.0e6, 0.0001)
			var _sp := _g * _zoom + _mapRoot.position
			var _inside := Rect2(Vector2.ZERO, Vector2(1280, 720)).has_point(_sp)
			if _inside:
				_inViewRun += 1
				_speedView += _g.distance_to(_prev) / _dt
				_speedViewN += 1
			_prev = _g
			_prevT = _now
		var _kind := str(_brain.get("_kind"))
		var _speedField := float(_brain.get("_speed"))
		var _scaleField := float(_brain.get("speedScale"))
		print("PROBE attempt=%d kind=%s speed=%.0f scale=%.2f path=%d frames=%d in_view=%d avg_speed_in_view=%.0f px/s" % [
			_attempt, _kind, _speedField, _scaleField, _pathLen, _total, _inViewRun,
			_speedView / maxf(1.0, float(_speedViewN))])
	get_tree().quit(0)
