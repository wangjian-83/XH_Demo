extends Node

## 实机截图取证：点"飞鸟"按钮，按帧记录鸟的屏幕位置/可见性并截屏。
## 需要真实窗口（GL）。用法：
##   Godot --path . res://tests/BirdShotProbe.tscn

const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"
const SHOTS := [1, 20, 60, 120, 200, 320]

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
	var _clip: Control = view.get("MapClip")
	var _zoom := float(view.get("CAMERA_ZOOM"))
	print("PROBE view_px=%s zoom=%.2f" % [str(_clip.size), _zoom])
	view.get("_env").call("OnDebugBird")
	await get_tree().process_frame
	var _birds: Array = _layer.get("birds")
	if _birds.is_empty():
		print("PROBE no bird after click")
		get_tree().quit(1)
		return
	var _node = (_birds[_birds.size() - 1] as Dictionary)["node"]
	var _brain = (_birds[_birds.size() - 1] as Dictionary)["brain"]
	var _shotIndex := 0
	for _frame in range(360):
		await get_tree().process_frame
		if not is_instance_valid(_node):
			print("PROBE f=%d node freed" % _frame)
			break
		if _shotIndex < SHOTS.size() and _frame + 1 == int(SHOTS[_shotIndex]):
			await RenderingServer.frame_post_draw
			var _img := get_viewport().get_texture().get_image()
			if _img != null:
				_img.save_png("res://tests/birdShot_%d.png" % (_frame + 1))
			Report(_frame + 1, _node, _brain, _mapRoot, _zoom, _clip)
			_shotIndex += 1
	if _shotIndex < SHOTS.size():
		await RenderingServer.frame_post_draw
		Report(-1, _node, _brain, _mapRoot, _zoom, _clip)
	print("PROBE done")
	get_tree().quit(0)


func Report(frame: int, node, brain, mapRoot: Node2D, zoom: float, clip: Control) -> void:
	var _ground: Vector2 = node.call("GroundPoint")
	var _pos: Vector2 = node.position
	var _screenG := _ground * zoom + mapRoot.position
	var _screenP := _pos * zoom + mapRoot.position
	var _inView := Rect2(Vector2.ZERO, clip.size).has_point(_screenG)
	var _path: PackedVector2Array = brain.get("_path") if brain != null else PackedVector2Array()
	var _idx := int(brain.get("pathIdx")) if brain != null else -1
	var _modulateA := float(node.get("modulate").a)
	var _scaleNow: Vector2 = node.scale
	print("PROBE f=%d ground_screen=%s pos_screen=%s in_view=%s visible=%s alpha=%.2f scale=%s z=%d path=%d idx=%d fog_on=%s" % [
		frame, str(_screenG.round()), str(_screenP.round()), str(_inView),
		str(node.visible), _modulateA, str(_scaleNow), int(node.z_index),
		_path.size(), _idx, str(node.get("FogOn"))])
