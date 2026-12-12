extends Node

## 点"飞鸟"按钮 10 次，每次量：刷没刷出、出生点、在"真正看得见的区域"里待了多久。
## "看得见的区域"= 视口扣掉四条 HUD：顶栏、底栏、左侧测试按钮列、右上小地图。
## 用法：
##   Godot --headless --path . res://tests/BirdClickProbe.tscn

const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"
const CLICKS := 10
## HUD 遮挡矩形（1280×720 视口，按截图量的）。
const HUD_RECTS := [
	Rect2(0, 0, 1280, 58),      # 顶栏
	Rect2(0, 566, 1280, 154),   # 底栏
	Rect2(0, 58, 115, 380),     # 左侧测试按钮列
	Rect2(1058, 58, 222, 215),  # 右上小地图
]

var view: Control = null
var frames := 0
var started := false
var passCount := 0
var fail := 0
var firstFail := ""
var finished := false


func _ready() -> void:
	var _timer := get_tree().create_timer(180.0)
	_timer.timeout.connect(Finish)
	Run.call_deferred()


func Run() -> void:
	if not await Kernel.Boot():
		Check(false, "boot", "boot failed")
		Finish()
		return
	var _packed := load(WORLD_SCENE) as PackedScene
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	get_tree().root.add_child(_host)
	view = _packed.instantiate() as Control
	_host.add_child(view)
	var _deadline := Time.get_ticks_msec() + 20000
	while view != null and not bool(view.get("loaded")) and Time.get_ticks_msec() < _deadline:
		await get_tree().process_frame
	if view == null or not bool(view.get("loaded")):
		Check(false, "loaded", "world not loaded")
		Finish()
		return

	var _layer = view.get("loader").get("birdLayer")
	var _mapRoot: Node2D = view.get("MapRoot")
	var _zoom := float(view.get("CAMERA_ZOOM"))
	var _rows: Array = []
	for _click in CLICKS:
		# 每次先清场，避免"满 3 只替换最老"影响计时。
		_layer.call("ReleaseAllBirds")
		await get_tree().process_frame
		view.get("_env").call("OnDebugBird")
		await get_tree().process_frame
		var _birds: Array = _layer.get("birds")
		if _birds.is_empty():
			_rows.append({"click": _click, "spawned": false, "safe": 0.0, "view": 0.0})
			continue
		# 出生那一帧 brain 还没 tick，路径是空的；等一帧再读，才是"进场轨迹"的真实样子。
		await get_tree().process_frame
		var _node = (_birds[_birds.size() - 1] as Dictionary)["node"]
		var _brain = (_birds[_birds.size() - 1] as Dictionary)["brain"]
		var _ground0: Vector2 = _node.call("GroundPoint")
		var _screen0 := _ground0 * _zoom + _mapRoot.position
		var _entryDir := Vector2(_brain.get("entryDir")) if _brain != null else Vector2.ZERO
		var _path0: PackedVector2Array = _brain.get("_path") if _brain != null else PackedVector2Array()
		var _endScreen := (_path0[_path0.size() - 1] * _zoom + _mapRoot.position) \
			if _path0.size() > 0 else Vector2.ZERO
		var _path1 := _path0
		var _despawn := bool(_brain.WantsRelease()) if _brain != null else true
		var _safeFrames := 0
		var _viewFrames := 0
		# 新链路进场到屏幕中心约 6~8 秒（旧参数更快，4 秒窗口已不够）。
		for _i in 480:
			await get_tree().process_frame
			if not is_instance_valid(_node):
				break
			var _g: Vector2 = _node.call("GroundPoint")
			var _sp := _g * _zoom + _mapRoot.position
			if Rect2(Vector2.ZERO, Vector2(1280, 720)).has_point(_sp):
				_viewFrames += 1
				if InSafe(_sp):
					_safeFrames += 1
		_rows.append({
			"click": _click, "spawned": true,
			"spawn": _screen0, "safe": float(_safeFrames) / 60.0,
			"view": float(_viewFrames) / 60.0,
			"entry": _entryDir, "end": _endScreen, "pts": _path0.size(),
			"pts1": _path1.size(), "despawn": _despawn,
		})
	for _row in _rows:
		var _r: Dictionary = _row
		print("PROBE click=%d spawned=%s spawn=%s entry=%s end=%s pts=%d->%d despawn=%s view=%.2fs safe=%.2fs" % [
			int(_r["click"]), str(_r["spawned"]),
			str((_r.get("spawn") as Vector2).round()) if _r.has("spawn") else "-",
			str((_r.get("entry") as Vector2).round()) if _r.has("entry") else "-",
			str((_r.get("end") as Vector2).round()) if _r.has("end") else "-",
			int(_r.get("pts", 0)), int(_r.get("pts1", 0)), str(_r.get("despawn")),
			float(_r["view"]), float(_r["safe"])])
	var _spawned := 0
	var _shortSafe := 0
	for _row in _rows:
		var _r: Dictionary = _row
		if bool(_r["spawned"]):
			_spawned += 1
		if float(_r["safe"]) < 1.0:
			_shortSafe += 1
	Check(_spawned == CLICKS, "aAllClicksSpawn",
		"%d/%d 次真的刷出了鸟" % [_spawned, CLICKS])
	Check(_shortSafe <= 2, "bVisibleInSafeArea",
		"%d/%d 只鸟在可见区里待不满 1 秒" % [_shortSafe, CLICKS])
	Finish()


func InSafe(screen: Vector2) -> bool:
	for _raw in HUD_RECTS:
		if (_raw as Rect2).has_point(screen):
			return false
	return true


func Check(condition: bool, label: String, detail: String = "") -> void:
	if condition:
		passCount += 1
		print("PROBE %s PASS" % label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = "%s: %s" % [label, detail]
		print("PROBE %s FAIL%s" % [label, "" if detail.is_empty() else ": " + detail])


func Finish() -> void:
	if finished:
		return
	finished = true
	if not firstFail.is_empty():
		print("PROBE first_fail: " + firstFail)
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
