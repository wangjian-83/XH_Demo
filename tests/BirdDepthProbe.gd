extends Node

## 近大远小档位探针（机械验证，不渲染）。
##
## 用户 11-03 定的口径：把画面 X、Y 轴中分，离焦点越近越大、越远越小；焦点不在正中央，
## 在正中偏下（屏幕高的 3/4——先按他圈的 1/4 做过，实机看透视反了，镜像到下方）；
## 停在树上的鸟不跟着缩（它站的那棵树不缩）。
## 这里断言三件事：
##   A) 表现层：焦点 1.25×、半程 0.925×、贴边 0.6×；出画面夹到两端；
##      高度本身不再改变大小，只在贴地那 60 像素里把档位平滑收回固定大小。
##   B) 鸟件：脚点 → 离焦点档位 的换算，四个方向各按"到那一侧屏幕边"归一后取直线距离。
##   C) 产品链路：真刷一只鸟，走 tick()，它拿到的档位与它脚点的位置一致。
##
## 用法：
##   Godot --headless --path . res://tests/BirdDepthProbe.tscn

const BIRD_FX := preload("res://Assets/Scripts/Adventure/BirdFlyFx.gd")
const BIRD_LAYER := preload("res://Assets/Scripts/Adventure/BirdLayer.gd")

const DT := 1.0 / 60.0
const TILE := Vector2(176.0, 88.0)
const ZOOM := 0.5
const VIEW_SIZE := Vector2(1280.0, 720.0)
const BASE := 1.89
const NEAR := 1.25
const FAR := 0.60
const FULL_ALT := 60.0
const TOL := 0.0005
const WATCHDOG_SECONDS := 90.0

var passCount := 0
var fail := 0
var firstFail := ""
var finished := false


class FakeFog:

	func IsExplored(_cell: Vector2i) -> bool:
		return true


class FakePool:

	func RegisterFactory(_key: StringName, _factory: Callable, _resident: int,
			_prewarm: int, _ttl: float, _limit: int) -> void:
		pass

	func Acquire(_key: StringName, _parent: Node) -> Node2D:
		return null

	func Release(_key: StringName, _node: Node) -> void:
		pass


## 只用来验鸟件那半边的换算：脚点由测试直接摆，不飞。
class FakeBird:
	extends Node2D

	var DepthT := 0.5
	var fogOn := true
	var g := Vector2.ZERO

	func SetGround(p: Vector2) -> void:
		g = p

	func GroundPoint() -> Vector2:
		return g


func _ready() -> void:
	var _timer := get_tree().create_timer(WATCHDOG_SECONDS)
	_timer.timeout.connect(OnWatchdog)
	Run.call_deferred()


func Run() -> void:
	var _root := Node2D.new()
	_root.name = "ProbeRoot"
	add_child(_root)
	await get_tree().process_frame

	await RunFxChecks(_root)
	await RunWiringChecks(_root)
	Finish()


func RunFxChecks(root: Node) -> void:
	for _spec in [
		[0.0, FULL_ALT, BASE * NEAR, "a1CenterBiggest"],
		[0.5, FULL_ALT, BASE * (NEAR + FAR) * 0.5, "a2MidscreenAverage"],
		[1.0, FULL_ALT, BASE * FAR, "a3EdgeSmallest"],
		[2.0, FULL_ALT, BASE * FAR, "a4OutsideClampedSmall"],
		[-1.0, FULL_ALT, BASE * NEAR, "a5NegativeClampedBig"],
		[1.0, 0.0, BASE, "a6OnGroundFixedSize"],
		[1.0, FULL_ALT * 0.5, BASE * (1.0 + FAR) * 0.5, "a7HalfwayBlend"],
	]:
		await CheckFxScale(root, float(_spec[0]), float(_spec[1]), float(_spec[2]), str(_spec[3]))
	# 高度不再单独决定大小：同一档位、两个高度，必须一样大。
	var _sLow: float = await ReadScale(root, 0.5, 120.0)
	var _sHigh: float = await ReadScale(root, 0.5, 190.0)
	Check(absf(_sLow - _sHigh) < TOL, "a8AltitudeAloneDoesNotShrink",
		"高度 120 与 190 的大小分别是 %.4f / %.4f" % [_sLow, _sHigh])
	# 停在树上：脚点固定、档位再远也回到固定大小。
	var _perch := BIRD_FX.new()
	root.add_child(_perch)
	await get_tree().process_frame
	_perch.StartAt(Vector2(900.0, 200.0), 1.0)
	_perch.set("alt", 120.0)
	for _i in 10:
		_perch.call("_process", DT)
	var _flying := _perch.scale.x
	_perch.DepthT = 1.0
	_perch.PerchAt(Vector2(900.0, 200.0))
	for _i in 60:
		_perch.call("_process", DT)
	var _landed := _perch.scale.x
	Check(absf(_flying - BASE * (NEAR + FAR) * 0.5) < TOL, "a9BeforePerchWasSmall",
		"起飞状态读到的大小 %.4f" % _flying)
	Check(absf(_landed - BASE) < TOL, "a10PerchedBackToFixedSize",
		"停歇之后大小 %.4f（要求 %.4f）" % [_landed, BASE])
	_perch.queue_free()


func CheckFxScale(root: Node, t: float, alt: float, want: float, label: String) -> void:
	var _got: float = await ReadScale(root, t, alt)
	Check(absf(_got - want) < TOL, label,
		"档位 %.2f 高度 %.0f → %.4f（要求 %.4f）" % [t, alt, _got, want])


func ReadScale(root: Node, t: float, alt: float) -> float:
	var _bird := BIRD_FX.new()
	root.add_child(_bird)
	await get_tree().process_frame
	_bird.StartAt(Vector2(400.0, 400.0), 1.0)
	_bird.DepthT = t
	_bird.set("alt", alt)
	for _i in 6:
		_bird.call("_process", DT)
	var _got := _bird.scale.x
	_bird.queue_free()
	return _got


func RunWiringChecks(root: Node) -> void:
	var _mapRoot := Node2D.new()
	var _viewCenter := CellCenter(Vector2i(32, 32))
	_mapRoot.position = VIEW_SIZE * 0.5 - _viewCenter * ZOOM
	root.add_child(_mapRoot)
	var _clip := Control.new()
	_clip.size = VIEW_SIZE
	root.add_child(_clip)
	var _objects := Node2D.new()
	root.add_child(_objects)
	var _layer: Node = BIRD_LAYER.new()
	root.add_child(_layer)
	_layer.call("Setup", _objects, FakeFog.new(), FakePool.new(), null, TILE, ZOOM, 300.0)
	_layer.call("ConfigureMap", FlatMap(64, 64), 64, 64, _mapRoot, _clip, {}, {})
	await get_tree().process_frame

	var _view := Rect2(-_mapRoot.position / ZOOM, VIEW_SIZE / ZOOM)
	# 焦点比例直接从 bird_layer 的常量读，免得探针和代码各写一份、改了不报错。
	# （必须走实例的 get_script()：在类本身上调 get_script_constant_map() 编译就不过。）
	var _consts: Dictionary = _layer.get_script().get_script_constant_map()
	var _fxRatio := float(_consts.get("BIRD_FOCUS_X_RATIO", 0.5))
	var _fyRatio := float(_consts.get("BIRD_FOCUS_Y_RATIO", 0.25))
	var _focus := _view.position + _view.size * Vector2(_fxRatio, _fyRatio)
	var _halfX := _view.size.x * 0.5
	var _up := _focus.y - _view.position.y
	var _down := _view.end.y - _focus.y
	Check(absf(_fyRatio - 0.75) < 0.001, "b0FocusIsLowerQuarter",
		"焦点纵向比例 %.3f（11-03 实机后镜像到下方 = 0.75）" % _fyRatio)

	# B) 档位换算：焦点 0，四条屏幕边都正好 1
	var _cases: Array = [
		[_focus, 0.0, "b1FocusBiggest"],
		[_focus + Vector2(_halfX, 0.0), 1.0, "b2RightEdge"],
		[_focus - Vector2(_halfX, 0.0), 1.0, "b3LeftEdge"],
		[_focus - Vector2(0.0, _up), 1.0, "b4TopEdge"],
		[_focus + Vector2(0.0, _down), 1.0, "b5BottomEdge"],
		[_focus - Vector2(0.0, _up * 0.5), 0.5, "b6HalfWayUp"],
		[_focus + Vector2(0.0, _down * 0.5), 0.5, "b7HalfWayDown"],
		[_focus + Vector2(_halfX * 0.6, _down * 0.6), sqrt(0.72), "b8QuarterDiagonal"],
		[_focus + Vector2(_halfX * 3.0, 0.0), 1.0, "b9FarOutsideClamped"],
		# 同样的像素偏移：往下已过半程、往上才刚起步，必须按各自那侧的边距归一。
		[_focus - Vector2(0.0, _down * 0.5), _down * 0.5 / _up, "b10SamePixelsUpIsNear"],
	]
	var _fakeBirds: Array = []
	for _spec in _cases:
		var _fake := FakeBird.new()
		root.add_child(_fake)
		_fake.SetGround(_spec[0] as Vector2)
		_fakeBirds.append(_fake)
		_layer.get("birds").append({"node": _fake})
	var _before: Array = []
	for _fake in _fakeBirds:
		_before.append(float(_fake.DepthT))
	print("PROBE layer_before=%s" % str(_before))
	_layer.call("UpdateBirdDepth")
	for _i in _cases.size():
		var _want := float(_cases[_i][1])
		var _got := float((_fakeBirds[_i] as FakeBird).DepthT)
		Check(absf(_got - _want) < 0.001, str(_cases[_i][2]),
			"脚点 %s → 档位 %.4f（要求 %.4f）" % [str(_cases[_i][0].round()), _got, _want])
	for _fake in _fakeBirds:
		_fake.queue_free()

	# C) 产品链路：真鸟走 tick()，档位必须跟着脚点变
	# 先把节拍闸拉上：当白天、名额 1 只、下一波等很久，免得 tick 里又刷出别的鸟来。
	_layer.call("SetNightOverride", 0)
	_layer.set("maxActive", 1)
	_layer.set("birdTimer", 9999.0)
	_layer.call("ReleaseAllBirds")
	var _err := str(_layer.call("DebugSpawnBird"))
	Check(_err.is_empty(), "c1SpawnOk", _err)
	var _birds: Array = _layer.get("birds")
	Check(_birds.size() == 1, "c2OneBirdOnField", "场上 %d 只" % _birds.size())
	if _birds.is_empty():
		return
	var _rec: Dictionary = _birds[0]
	# 摘掉执行器：这半边只验"脚点 → 档位 → 大小"这条链，不让 AI 每帧把鸟挪走。
	_rec["brain"] = null
	var _node = _rec["node"]
	# 出生点在画面外：档位应当是 1（最小档）
	for _i in 4:
		_layer.call("Tick", DT, Vector2i(32, 32))
	Check(absf(float(_node.DepthT) - 1.0) < 0.001, "c3SpawnIsFar",
		"出生时读到档位 %.4f（画面外应为 1.000）" % float(_node.DepthT))
	# 把脚点摆到焦点，再走一帧 tick：档位应当是 0（最大档）
	_node.set("ground", _focus)
	_node.set("alt", 120.0)
	_layer.call("Tick", DT, Vector2i(32, 32))
	for _i in 4:
		_node.call("_process", DT)
	Check(absf(float(_node.DepthT)) < 0.001, "c4FocusIsNear",
		"摆到焦点后档位 %.4f" % float(_node.DepthT))
	Check(absf(float(_node.scale.x) - BASE * NEAR) < TOL, "c5FocusScaleMatchesBand",
		"焦点大小 %.4f（要求 %.4f）" % [float(_node.scale.x), BASE * NEAR])
	# 左右与上下同档：横向偏半个屏幕、纵向偏到下半程的一半，必须一样大。
	_node.set("ground", _focus + Vector2(_halfX * 0.5, 0.0))
	_layer.call("Tick", DT, Vector2i(32, 32))
	_node.call("_process", DT)
	var _scaleX: float = _node.scale.x
	_node.set("ground", _focus + Vector2(0.0, _down * 0.5))
	_layer.call("Tick", DT, Vector2i(32, 32))
	_node.call("_process", DT)
	Check(absf(_scaleX - float(_node.scale.x)) < TOL, "c6XAndYSymmetric",
		"横向 %.4f 纵向 %.4f" % [_scaleX, float(_node.scale.x)])
	_layer.call("ReleaseAllBirds")


func CellCenter(cell: Vector2i) -> Vector2:
	var _x := float(cell.x - cell.y)
	var _y := float(cell.x + cell.y)
	return Vector2(_x * TILE.x * 0.5, _y * TILE.y * 0.5)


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
