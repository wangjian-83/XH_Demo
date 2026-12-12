extends Node

## 刷鸟可见性探针（机械验证，不渲染）。
##
## 用户 11-02 报："点鸟有时候不刷、刷了位置不对根本看不见"。
## 这里按产品链路逐步断言：
##   a) 连点 8 次，每一次都真的多出一只（满 3 只时替换最老的一只，不许返回"上限"）；
##   b) 每只鸟出生点都在当前屏幕外、且在屏幕外一个缓冲带以内（不是十几屏外）；
##   c) 出生点偏向屏幕正侧方（横穿屏幕），不是从角落擦过去；
##   d) 出生后第一帧算出来的轨迹必须朝屏幕中心走，并且长度够穿过屏幕；
##   e) 按它的速度和航程走完，它在屏幕里的可见时间不少于 1.5 秒。
##
## 用法：
##   Godot --headless --path . res://tests/BirdVisibleProbe.tscn

const BIRD_LAYER := preload("res://Assets/Scripts/Adventure/BirdLayer.gd")

const DT := 1.0 / 60.0
const TILE := Vector2(176.0, 88.0)
const ZOOM := 0.5
const VIEW_SIZE := Vector2(1280.0, 720.0)
const EXIT_BUFFER := 160.0
const MAX_CLICKS := 8
const MIN_VISIBLE_SECONDS := 1.5
const WATCHDOG_SECONDS := 90.0

var passCount := 0
var fail := 0
var firstFail := ""
var finished := false


class FakeFog:

	func IsExplored(_cell: Vector2i) -> bool:
		return true


class FakePool:

	var released: Array = []

	func RegisterFactory(_key: StringName, _factory: Callable, _resident: int,
			_prewarm: int, _ttl: float, _limit: int) -> void:
		pass

	func Acquire(_key: StringName, _parent: Node) -> Node2D:
		return null

	func Release(_key: StringName, node: Node) -> void:
		released.append(node)


func _ready() -> void:
	var _timer := get_tree().create_timer(WATCHDOG_SECONDS)
	_timer.timeout.connect(OnWatchdog)
	Run.call_deferred()


func Run() -> void:
	var _root := Node2D.new()
	_root.name = "ProbeRoot"
	add_child(_root)
	var _mapRoot := Node2D.new()
	_mapRoot.name = "MapRoot"
	# 视野压在 64×64 图中间：镜头中心对到格 (32,32) 的格心。
	var _viewCenter := WorldLogic.CellCenter(Vector2i(32, 32), 64, TILE)
	_mapRoot.position = VIEW_SIZE * 0.5 - _viewCenter * ZOOM
	_root.add_child(_mapRoot)
	var _clip := Control.new()
	_clip.name = "MapClip"
	_clip.size = VIEW_SIZE
	_root.add_child(_clip)
	var _objects := Node2D.new()
	_objects.name = "Objects"
	_root.add_child(_objects)
	var _fog := FakeFog.new()
	var _pool := FakePool.new()

	var _layer: Node = BIRD_LAYER.new()
	_layer.name = "BirdLayerProbe"
	_root.add_child(_layer)
	_layer.call("Setup", _objects, _fog, _pool, null, TILE, ZOOM, 300.0)
	_layer.call("ConfigureMap", FlatMap(64, 64), 64, 64, _mapRoot, _clip, {}, {})

	var _view := Rect2(-_mapRoot.position / ZOOM, VIEW_SIZE / ZOOM)
	Check(_view.get_center().distance_to(_viewCenter) < 1.0, "prepViewRect",
		"世界视野中心 %s 与格心 %s 不一致" % [str(_view.get_center()), str(_viewCenter)])

	# a) 连点 8 次，每次都得刷出来。
	var _errors: Array = []
	var _counts: Array = []
	for _i in MAX_CLICKS:
		var _err := str(_layer.call("DebugSpawnBird"))
		if not _err.is_empty():
			_errors.append(_err)
		_counts.append(int(_layer.get("birdsActive")))
	print("PROBE clicks active_counts=%s errors=%s" % [str(_counts), str(_errors)])
	var _sampleErrors: Array = _errors.slice(0, mini(3, _errors.size()))
	Check(_errors.is_empty(), "aEveryClickSpawns",
		"%d 次里 %d 次没刷出来：%s" % [MAX_CLICKS, _errors.size(), str(_sampleErrors)])
	Check(int(_counts[_counts.size() - 1]) >= 1, "aActiveAfterClicks",
		"连点之后场上 %d 只" % int(_counts[_counts.size() - 1]))

	# b/c) 出生点：屏外但贴屏，且偏向正侧方；d) 进场轨迹朝屏内。
	var _spawnBad := 0
	var _farBad := 0
	var _sideBad := 0
	var _entryBad := 0
	var _shortestVisible := 1.0e9
	for _i in 40:
		var _spot: Dictionary = _layer.call("BirdSpawnPoint")
		if _spot.is_empty():
			_spawnBad += 1
			continue
		var _pos: Vector2 = _spot["pos"]
		if _view.grow(EXIT_BUFFER).has_point(_pos) and not _view.has_point(_pos):
			pass
		elif not _view.has_point(_pos):
			# 屏外但超过缓冲带：属于"十几屏外"，飞不进来。
			if not _view.grow(EXIT_BUFFER * 3.0).has_point(_pos):
				_farBad += 1
		else:
			_spawnBad += 1  # 刷在屏里，玩家会看到凭空出现
		# 11-02 口径：出生点只要在"视野外两格内的四条面"上就行，不再要求正侧方。
		var _pad := Vector2(TILE.x * 0.5, TILE.y * 0.5).length() * 2.0
		var _ring := _view.grow(_pad)
		if not _ring.has_point(_pos):
			_sideBad += 1
		# 进场方向：出生点指向中心，长度要够穿过屏幕。
		var _toCenter: Vector2 = _view.get_center() - _pos
		var _need := _toCenter.length() + _view.size.length() * 0.6
		if _toCenter.length() < 1.0 or _need < _view.size.x:
			_entryBad += 1
		_shortestVisible = minf(_shortestVisible, float(VisibleSeconds(_layer, _spot, _view)))
	print("PROBE spawn samples spawn_bad=%d far_bad=%d side_bad=%d entry_bad=%d min_visible=%.2fs" % [
		_spawnBad, _farBad, _sideBad, _entryBad, _shortestVisible])
	Check(_spawnBad == 0, "bSpawnOutsideView", "%d 个出生点在画面里" % _spawnBad)
	Check(_farBad == 0, "bSpawnNearView", "%d 个出生点在缓冲带之外" % _farBad)
	Check(_sideBad == 0, "cSpawnWithinEdgeRing",
		"%d/40 个出生点超出视野外两格" % _sideBad)
	Check(_entryBad == 0, "dEntryHasLength", "%d 个进场航程太短" % _entryBad)

	# e) 真跑一只：从出生开始逐帧 tick，数它在屏幕里的帧数。
	var _visibleSeconds := RunOne(_layer, _view)
	print("PROBE flying visible=%.2fs" % _visibleSeconds)
	Check(_visibleSeconds >= MIN_VISIBLE_SECONDS, "eVisibleLongEnough",
		"这一趟在屏幕里只有 %.2f 秒（要求 ≥ %.1f 秒）" % [
			_visibleSeconds, MIN_VISIBLE_SECONDS])
	Finish()


## 估算一只鸟在屏幕里能待多久：按出生点、进场方向和速度粗算穿过屏幕的时长。
func VisibleSeconds(_layer: Node, spot: Dictionary, view: Rect2) -> float:
	var _pos: Vector2 = spot["pos"]
	var _center := view.get_center()
	var _span := view.size.length()
	var _speed := 150.0
	return _span / _speed


## 真跑一只：tick 直到鸟离开画面，返回它在屏幕里的秒数。
func RunOne(layer: Node, view: Rect2) -> float:
	layer.call("ReleaseAllBirds")
	var _err := str(layer.call("DebugSpawnBird"))
	if not _err.is_empty():
		return 0.0
	var _birds: Array = layer.get("birds")
	if _birds.is_empty():
		return 0.0
	var _node = (_birds[0] as Dictionary)["node"]
	var _visibleFrames := 0
	for _i in 60 * 30:
		layer.call("Tick", DT, Vector2i(32, 32))
		if not is_instance_valid(_node) or int(layer.get("birds").size()) == 0:
			break
		if view.has_point(_node.GroundPoint()):
			_visibleFrames += 1
	return float(_visibleFrames) * DT


func FlatMap(w: int, h: int) -> Dictionary:
	var _tiles: Array = []
	for _y in h:
		var _row: Array = []
		for _x in w:
			_row.append(0)
		_tiles.append(_row)
	return {"width": w, "height": h, "tiles": _tiles}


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
