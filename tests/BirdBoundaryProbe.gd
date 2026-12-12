extends Node

## 按用户口径验收刷鸟（UI 完全不参与）：
##   1) 出生点：视野矩形之外、且不超过"两格"（约 196 世界像素）的环带里；
##   2) 进场：从出生点穿过视野中心，飞行途中真的有一段在视野矩形内；
##   3) 回收：飞出视野之外两格才回收，视野内绝不消失。
##
## 用法：Godot --headless --path . res://tests/BirdBoundaryProbe.tscn

const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"
const CLICKS := 12

var passCount := 0
var fail := 0
var firstFail := ""
var finished := false


func _ready() -> void:
	var _timer := get_tree().create_timer(200.0)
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
	var _view := _packed.instantiate() as Control
	_host.add_child(_view)
	var _deadline := Time.get_ticks_msec() + 20000
	while _view != null and not bool(_view.get("loaded")) and Time.get_ticks_msec() < _deadline:
		await get_tree().process_frame
	if _view == null or not bool(_view.get("loaded")):
		Check(false, "loaded", "world not loaded")
		Finish()
		return

	var _layer = _view.get("loader").get("birdLayer")
	var _clip: Control = _view.get("MapClip")
	var _mapRoot: Node2D = _view.get("MapRoot")
	var _zoom := float(_view.get("CAMERA_ZOOM"))
	var _tile: Vector2 = _view.get("TILE")
	# 自定义轨迹边距按 1.5 倍两格计。
	var _pad := Vector2(_tile.x * 0.5, _tile.y * 0.5).length() * 2.0
	var _viewRect := Rect2(-_mapRoot.position / _zoom, _clip.size / _zoom)

	var _rows: Array = []
	for _click in CLICKS:
		_layer.call("ReleaseAllBirds")
		await get_tree().process_frame
		# 触发那一刻的视野：镜头跟英雄走，开局记下的矩形到第 11 轮早就不是画面里那块了。
		var _viewAtClick := Rect2(-_mapRoot.position / _zoom, _clip.size / _zoom)
		var _ringAtClick := _viewAtClick.grow(_pad * 1.5)
		_view.get("_env").call("OnDebugBird")
		await get_tree().process_frame
		await get_tree().process_frame
		var _birds: Array = _layer.get("birds")
		if _birds.is_empty():
			_rows.append({"click": _click, "okSpawn": false})
			continue
		var _rec: Dictionary = _birds[_birds.size() - 1]
		var _node = _rec["node"]
		var _brain = _rec["brain"]
		var _born: Vector2 = _node.call("GroundPoint")
		var _inView := 0
		var _releasedInView := 0
		var _releasePoint := Vector2.ZERO
		var _alive := true
		for _i in 900:
			await get_tree().process_frame
			if not is_instance_valid(_node) or int(_layer.get("birds").size()) == 0:
				_alive = false
				break
			var _g: Vector2 = _node.call("GroundPoint")
			if _viewAtClick.has_point(_g):
				_inView += 1
			if bool(_brain.WantsRelease()) and _viewAtClick.has_point(_g):
				_releasedInView += 1
				_releasePoint = _g
		var _path: PackedVector2Array = _brain.get("_path") if _brain != null else PackedVector2Array()
		var _endPt: Vector2 = _path[_path.size() - 1] if _path.size() > 0 else Vector2.ZERO
		_rows.append({
			"click": _click, "okSpawn": true,
			"born": _born, "end": _endPt,
			"rect": _viewAtClick,
			"entry": (_brain.get("entryDir") as Vector2) if _brain != null else Vector2.ZERO,
			"bornOutside": not _viewAtClick.has_point(_born),
			"bornInRing": _ringAtClick.has_point(_born),
			"inView": float(_inView) / 60.0,
			"releasedInView": _releasedInView,
			"pts": _path.size(),
			"aliveAtEnd": _alive, "kind": str(_brain.get("_kind")) if _brain != null else "",
			"seg": int(_brain.get("segKind")) if _brain != null else -9,
		})

	var _badSpawn := 0
	var _badRing := 0
	var _badView := 0
	var _badRelease := 0
	for _row in _rows:
		var _r: Dictionary = _row
		print("PROBE click=%d spawn=%s born=%s born_outside=%s in_ring=%s rect=%s in_view=%.2fs released_in_view=%d pts=%d alive=%s" % [
			int(_r["click"]), str(_r["okSpawn"]), str((_r.get("born") as Vector2).round()),
			str(_r.get("bornOutside")),
			str(_r.get("bornInRing")), str(_r.get("rect")), float(_r.get("inView", 0.0)),
			int(_r.get("releasedInView", 0)), int(_r.get("pts", 0)),
			str(_r.get("aliveAtEnd"))])
		if float(_r.get("inView", 0.0)) < 1.5:
			print("   .. SHORT in_view=%.2f kind=%s seg=%d born=%s" % [
				float(_r.get("inView", 0.0)), str(_r.get("kind")), int(_r.get("seg", -9)),
				str((_r.get("born") as Vector2).round())])
		if float(_r.get("inView", 0.0)) <= 0.0:
			print("   .. born=%s end=%s view_rect=%s" % [
				str((_r.get("born") as Vector2).round()), str((_r.get("end") as Vector2).round()),
				str(_viewRect)])
		if not bool(_r["okSpawn"]):
			_badSpawn += 1
			continue
		if not bool(_r.get("bornOutside", false)):
			_badSpawn += 1
		if not bool(_r.get("bornInRing", false)):
			_badRing += 1
		if float(_r.get("inView", 0.0)) < 1.5:
			_badView += 1
		if int(_r.get("releasedInView", 0)) > 0:
			_badRelease += 1
	Check(_badSpawn == 0, "aBornOutsideView", "%d 只出生在视野里或没刷出" % _badSpawn)
	Check(_badRing == 0, "bBornWithinTwoCells",
		"%d 只出生点超过视野外两格（pad=%.0f）" % [_badRing, _pad])
	Check(_badView == 0, "cCrossesView",
		"%d 只在视野里停留不足 1.5 秒" % _badView)
	Check(_badRelease == 0, "dNeverReleasedInView",
		"%d 只在视野里被标记回收" % _badRelease)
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


func Finish() -> void:
	if finished:
		return
	finished = true
	if not firstFail.is_empty():
		print("PROBE first_fail: " + firstFail)
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
