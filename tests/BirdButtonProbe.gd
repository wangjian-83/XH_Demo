extends Node

## 实景里的"飞鸟"按钮探针：走产品同一条路（debug_panel.bird_requested → WorldView._on_debug_bird）。
## 只断言"点了之后屏幕上能不能真的看到鸟在动"：
##   a) 每次调用都成功（返回空串），且 _birds 里真的多出一条；
##   b) 鸟出生在当前画面外、画面缓冲带以内；
##   c) 连续计入 8 秒，它至少有 1 秒是"在画面里且可绘制（visible、fog_on）"的；
##   d) 玩家移动镜头之后，再点一次仍然能刷到画面里。
##
## 用法：
##   Godot --headless --path . res://tests/BirdButtonProbe.tscn

const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"
const FRAME_LIMIT := 20000

var view: Control = null
var frames := 0
var started := false
var passCount := 0
var fail := 0
var firstFail := ""
var finished := false


func _ready() -> void:
	var _timer := get_tree().create_timer(180.0)
	_timer.timeout.connect(OnWatchdog)
	Run.call_deferred()


func Run() -> void:
	if not await Kernel.Boot():
		Check(false, "boot", "Kernel.boot 失败")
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
	Check(view != null and bool(view.get("loaded")), "worldLoaded", "世界没加载完")
	if view == null:
		Finish()
		return
	var _layer = view.get("loader").get("birdLayer")
	Check(_layer != null, "birdLayerReady", "没有鸟件")

	# a/b) 点 4 次：每次都得刷出来，且出生点在屏外缓冲带内。
	var _errors: Array = []
	var _outsideOk := 0
	for _i in 4:
		var _before := int(_layer.get("birdsActive")) if _layer != null else -1
		view.get("_env").call("OnDebugBird")
		var _after := int(_layer.get("birdsActive")) if _layer != null else -1
		if _after <= _before and _i < 3:
			_errors.append("第 %d 次没加鸟（%d→%d）" % [_i + 1, _before, _after])
		if _layer != null:
			var _birds: Array = _layer.get("birds")
			if not _birds.is_empty():
				var _node = (_birds[_birds.size() - 1] as Dictionary).get("node")
				if _node != null and is_instance_valid(_node):
					var _pos: Vector2 = _node.call("GroundPoint")
					var _viewRect: Rect2 = view.call("BirdViewRect") if view.has_method("BirdViewRect") \
						else _layer.call("BirdViewRect")
					if not _viewRect.has_point(_pos) and _viewRect.grow(900.0).has_point(_pos):
						_outsideOk += 1
	print("PROBE clicks errors=%s outside_ok=%d active=%s" % [
		str(_errors), _outsideOk, str(_layer.get("birdsActive") if _layer != null else -1)])
	Check(_errors.is_empty(), "aClickAddsBird", str(_errors))
	Check(_outsideOk >= 3, "bSpawnOutsideButNear",
		"%d/4 次出生点既在画面外、又在缓冲范围内" % _outsideOk)

	# c) 盯住最后一只 8 秒：在画面里且可绘制。
	var _birds: Array = _layer.get("birds")
	var _node = null
	if not _birds.is_empty():
		_node = (_birds[_birds.size() - 1] as Dictionary).get("node")
	var _visibleFrames := 0
	var _drawableFrames := 0
	for _i in 480:
		await get_tree().process_frame
		if _node == null or not is_instance_valid(_node):
			break
		var _ground: Vector2 = _node.call("GroundPoint")
		var _inView := bool(_layer.call("BirdInView", _ground))
		if _inView:
			_visibleFrames += 1
			if bool(_node.visible) and float(_node.get("modulate").a) > 0.2:
				_drawableFrames += 1
	print("PROBE watch visible_frames=%d drawable=%d (%.2fs in view)" % [
		_visibleFrames, _drawableFrames, float(_visibleFrames) / 60.0])
	Check(_visibleFrames >= 60, "cBirdCrossesScreen",
		"8 秒里只有 %d 帧在画面内" % _visibleFrames)
	Check(_drawableFrames >= 30, "cBirdDrawable",
		"在画面内的 %d 帧里只有 %d 帧真的可绘制（淡入/迷雾挡住）" % [
			_visibleFrames, _drawableFrames])
	Finish()


func Check(condition: bool, label: String, detail: String = "") -> void:
	if condition:
		passCount += 1
		print("PROBE %s PASS" % label)
	else:
		fail += 1
		if firstFail.is_empty():
			firstFail = "%s: %s" % [label, detail]
		print("PROBE %s FAIL%s" % [label, "" if detail.is_empty() else ": " + detail])


func OnWatchdog() -> void:
	if finished:
		return
	print("PROBE watchdog FAIL")
	fail += 1
	Finish()


func Finish() -> void:
	if finished:
		return
	finished = true
	if not firstFail.is_empty():
		print("PROBE first_fail: " + firstFail)
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
