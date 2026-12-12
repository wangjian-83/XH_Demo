extends Node

## 鸟的进场路径取证：出生点、终结点、屏幕坐标、路径逐点是否落在已探索区。
## 只读，不改产品逻辑。用法：
##   Godot --headless --path . res://tests/BirdTrackProbe.tscn

const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"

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
	var _fog = _view.get("_fogLayer")
	var _mapRoot: Node2D = _view.get("MapRoot")
	var _clip: Control = _view.get("MapClip")
	var _zoom := float(_view.get("CAMERA_ZOOM"))
	var _tile: Vector2 = _view.get("TILE")
	var _mapW := int(_view.get("loader").get("_mapW"))
	var _mapH := int(_view.get("loader").get("_mapH"))
	var _viewRect := Rect2(-_mapRoot.position / _zoom, _clip.size / _zoom)
	# 已探索区的实际覆盖（按 32 像素网格扫一遍，量面积）
	var _explored := 0
	var _total := 0
	for _y in range(0, int(_viewRect.size.y), 32):
		for _x in range(0, int(_viewRect.size.x), 32):
			var _px := _viewRect.position + Vector2(_x, _y)
			var _cell := WorldLogic.CellAt(_px, _mapW, _mapH, _tile)
			_total += 1
			if _cell.x >= 0 and bool(_fog.call("IsExplored", _cell)):
				_explored += 1
	print("PROBE view=%.0fx%.0f explored_in_view=%.1f%% radius=%d" % [
		_viewRect.size.x, _viewRect.size.y, 100.0 * float(_explored) / maxf(1.0, float(_total)),
		int(_fog.call("RevealRadius"))])

	for _attempt in 3:
		_view.get("_env").call("OnDebugBird")
		await get_tree().process_frame
		var _birds: Array = _layer.get("birds")
		if _birds.is_empty():
			Check(false, "spawn_%d" % _attempt, "no bird")
			continue
		var _rec: Dictionary = _birds[_birds.size() - 1]
		var _node = _rec["node"]
		var _brain = _rec["brain"]
		var _ground: Vector2 = _node.call("GroundPoint")
		var _path: PackedVector2Array = _brain.get("_path")
		var _screenBorn := _ground * _zoom + _mapRoot.position
		var _inViewBorn := _viewRect.has_point(_ground)
		var _bornExplored := bool(_fog.call("IsExplored",
			WorldLogic.CellAt(_ground, _mapW, _mapH, _tile)))
		var _ptsInView := 0
		var _ptsExplored := 0
		var _firstIn := -1
		var _lastIn := -1
		for _i in _path.size():
			var _pt: Vector2 = _path[_i]
			var _inside := _viewRect.has_point(_pt)
			if _inside:
				_ptsInView += 1
				if _firstIn < 0:
					_firstIn = _i
				_lastIn = _i
			var _cell := WorldLogic.CellAt(_pt, _mapW, _mapH, _tile)
			if _cell.x >= 0 and bool(_fog.call("IsExplored", _cell)):
				_ptsExplored += 1
		var _endPt: Vector2 = _path[_path.size() - 1] if _path.size() > 0 else Vector2.ZERO
		print("PROBE bird%d born_screen=%s in_view=%s explored=%s | path_pts=%d in_view=%d(%.0f%%) explored=%d(%.0f%%) span=%d..%d end_screen=%s" % [
			_attempt, str(_screenBorn.round()), str(_inViewBorn), str(_bornExplored),
			_path.size(), _ptsInView, 100.0 * float(_ptsInView) / maxf(1.0, float(_path.size())),
			_ptsExplored, 100.0 * float(_ptsExplored) / maxf(1.0, float(_path.size())),
			_firstIn, _lastIn, str((_endPt * _zoom + _mapRoot.position).round())])
		if _attempt == 0:
			Check(not _inViewBorn, "bornOutsideView", "出生点在画面里 %s" % str(_screenBorn))
			Check(_ptsInView * 2 > _path.size(), "pathMostlyInView",
				"路径只有 %d/%d 个点在画面内" % [_ptsInView, _path.size()])
			Check(_ptsExplored * 2 > _path.size(), "pathMostlyExplored",
				"路径只有 %d/%d 个点在已探索区（鸟会隐形）" % [_ptsExplored, _path.size()])

	# 跑一只 10 秒，分三段量"在画面内"与"已探索"
	var _birds2: Array = _layer.get("birds")
	if not _birds2.is_empty():
		var _node2 = (_birds2[0] as Dictionary)["node"]
		var _inViewFrames := 0
		var _exploredFrames := 0
		var _totalFrames := 0
		for _i in 600:
			await get_tree().process_frame
			if not is_instance_valid(_node2):
				break
			_totalFrames += 1
			var _g: Vector2 = _node2.call("GroundPoint")
			if _viewRect.has_point(_g):
				_inViewFrames += 1
				var _c := WorldLogic.CellAt(_g, _mapW, _mapH, _tile)
				if _c.x >= 0 and bool(_fog.call("IsExplored", _c)):
					_exploredFrames += 1
		# 出生点到出画面用了多久、这一段路上速度多快
		var _firstView := -1
		var _lastView := -1
		print("PROBE run frames=%d in_view=%d(%.0f%%) explored_visible=%d(%.0f%%)" % [
			_totalFrames, _inViewFrames, 100.0 * float(_inViewFrames) / maxf(1.0, float(_totalFrames)),
			_exploredFrames, 100.0 * float(_exploredFrames) / maxf(1.0, float(_totalFrames))])
		Check(_exploredFrames >= 300, "runVisibleAfterFix",
			"10 秒里只有 %d 帧真的可见（在已探索区内）" % _exploredFrames)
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
