extends Node

## 飞鸟夜间规则探针（机械验证，不渲染世界，不改系统时间）。
##
## 规则（11-03 改成"收工请求"这一套）：ClockMgr.IsLive() 且 not isDay() 时——
##   a) 不再生成新鸟，待生成计时清 0；
##   b) 场上每只鸟只在"白天→黑夜"那一次边沿各发一次收工请求，不每帧重发；
##   c) 请求那一刻问一次视野：已经到"视野外两格"这条回收线就回池（走对象池那条原路，
##      不靠 visible=false），还在画面里就绝不消失，改以当前点为新起点重摇一条航线继续飞；
##   d) 天亮恢复原来的刷鸟节奏与刷鸟能力。
##
## 夜间判定做成纯函数 is_night_state(clock_live, isDay)，再给鸟件一个只给探针用的
## 注入开关 set_night_override()：headless 里改不了时钟时分，不碰产品路径。
##
## 鸟的执行器用假鸟（同一个方法集）驱动，world 侧用真的 bird_layer，
## 视野用真的 map_root/Control 摆出 1280×720，zoom 0.5（世界矩形 2560×1440）。
##
## 用法：
##   Godot --headless --path . res://tests/BirdNightProbe.tscn

const BIRD_LAYER := preload("res://Assets/Scripts/Adventure/BirdLayer.gd")
const BIRD_BRAIN := preload("res://Assets/Scripts/Adventure/BirdBrain.gd")

## 模拟帧长：固定 1/60，探针不依赖真实帧率。
const DT := 1.0 / 60.0
const WATCHDOG_SECONDS := 60.0
## 与 bird_layer 的默认格尺寸/缩放对齐：视野世界矩形 = VIEW_SIZE / ZOOM。
const TILE := Vector2(176.0, 88.0)
const ZOOM := 0.5
const VIEW_SIZE := Vector2(1280.0, 720.0)
## 与 bird_layer 的 BIRD_EDGE_CELLS / BIRD_RELEASE_TOLERANCE 对齐：
## 回收线 = 视野外 197 像素（两格），贴线 24 像素内就算到线。
const EDGE_PX := 197.0
## 与 bird_brain.CRUISE_SPEED 上限对齐：一帧最多走这么远（判"不瞬移"）。
const MAX_STEP_SPEED := 260.0
## 与 bird_layer 的刷鸟间隔对齐：天亮后计时必须落回这个区间。
const GAP_MIN := 15.0
const GAP_MAX := 60.0
## 与 bird_layer.BIRD_Z 对齐。
const BIRD_Z := 4096
## 续飞后飞到回收线为止最多跑这么多帧（25 秒），跑不完就是卡住了。
const RELIVE_FRAMES := 1500

var passCount := 0
var fail := 0
var firstFail := ""
var finished := false


## 假鸟：bird_brain 用到的方法集，脚点自己挪，不碰渲染。
class FakeBird:
	extends Node2D

	var ground := Vector2.ZERO
	var alt := 0.0
	var perched := false
	var takeoffCount := 0
	var headingNow := 1.0
	var fogOn := true

	func GroundPoint() -> Vector2:
		return ground

	func IsPerched() -> bool:
		return perched

	func TakeOff() -> void:
		perched = false
		takeoffCount += 1

	func Altitude() -> float:
		return alt

	func HoldAltitude(value: float, _delta: float) -> void:
		alt = maxf(value, 0.0)

	func MoveTowardPoint(target: Vector2, speed: float, delta: float) -> float:
		var _to := target - ground
		var _dist := _to.length()
		if _dist <= 0.001 or speed <= 0.0:
			return _dist
		var _step := minf(speed * delta, _dist)
		ground += _to / _dist * _step
		return _dist - _step

	func FaceToward(leg: Vector2) -> void:
		if absf(leg.x) > 0.5:
			headingNow = 1.0 if leg.x > 0.0 else -1.0

	func Heading() -> float:
		return headingNow

	func PerchAt(pos: Vector2) -> void:
		ground = pos
		alt = 0.0
		perched = true


## 假迷雾：鸟件的迷雾刷新只问 is_explored。
class FakeFog:

	func IsExplored(_cell: Vector2i) -> bool:
		return true


## 假对象池：只记录 release，谁被收，收了几次都看得见。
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
	ArmWatchdog()
	Run.call_deferred()


func Run() -> void:
	CheckPureRule()

	var _root := Node2D.new()
	_root.name = "ProbeRoot"
	add_child(_root)
	var _mapRoot := Node2D.new()
	_mapRoot.name = "MapRoot"
	# 视野压在 64×64 图的中间：镜头中心对到格 (32,32) 的格心，出生环带才落在图内。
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
	# 64×64 全草地：白天要能真的找到出生点，夜里则一步都不该走到刷鸟。
	_layer.call("ConfigureMap", FlatMap(64, 64), 64, 64, _mapRoot, _clip, {}, {})

	# 世界视野 = 镜头偏移反推 + 画面尺寸/缩放；和 bird_layer 的算法各自独立算一遍。
	var _view := Rect2(-_mapRoot.position / ZOOM, VIEW_SIZE / ZOOM)
	Check(_view.size == Vector2(2560.0, 1440.0), "prepViewRect",
		"世界视野 %s，探针按 2560×1440 判" % str(_view.size))

	CheckReleaseLine(_layer, _view)
	CheckNightSuppression(_layer)
	CheckExistingBird(_layer, _root, _view)
	CheckTestBirdNightExempt(_layer)
	CheckDayRestore(_layer)

	Finish()


## 纯函数：时钟在走 + 不是白天 = 夜晚；时钟没装按白天（原行为）。
func CheckPureRule() -> void:
	Check(bool(BIRD_LAYER.IsNightState(true, false)), "pureNight",
		"时钟在走且不是白天，应判夜晚")
	Check(not bool(BIRD_LAYER.IsNightState(true, true)), "pureDay",
		"时钟在走且是白天，应判白天")
	Check(not bool(BIRD_LAYER.IsNightState(false, false)), "pureClockOff",
		"时钟模块没装载时应按白天处理，保持原刷鸟行为")
	Check(not bool(BIRD_LAYER.IsNightState(true, true))
		and bool(BIRD_LAYER.IsNightState(true, false))
		and not bool(BIRD_LAYER.IsNightState(false, true))
		and not bool(BIRD_LAYER.IsNightState(false, false)),
		"pureTruthTable", "夜间判定必须是 clock_live and not isDay 这一条")


## 回收线：视野边界外两格（≈197 像素），画面里一律 false，贴线即算到线。
## 航线终点 B 就画在这条线上，判据若不含线上这段，鸟到 B 会被算成"还在画面里"，
## 于是每趟都续飞，永远不回池（11-03 实测过 7 趟 0 回收），所以这条必须单独钉住。
func CheckReleaseLine(layer: Node, view: Rect2) -> void:
	var _center := view.get_center()
	var _inView := Vector2(view.position.x + 10.0, _center.y)
	Check(not bool(layer.call("BirdOutOfView", _inView)), "lineInsideView",
		"画面里的鸟（贴左边 10px）被判成可以回收")
	var _justOut := Vector2(view.position.x - 100.0, _center.y)
	Check(not bool(layer.call("BirdOutOfView", _justOut)), "lineNotYet",
		"刚出画面 100px（还没到两格）不该算看不见")
	var _onLine := Vector2(view.position.x - EDGE_PX, _center.y)
	Check(bool(layer.call("BirdOutOfView", _onLine)), "lineOnEdgeCounts",
		"贴在线上的点（就是航线终点 B 的位置）必须算到线，否则鸟到 B 永不回收")
	var _past := Vector2(view.position.x - 200.0, _center.y)
	Check(bool(layer.call("BirdOutOfView", _past)), "linePastEdge",
		"离开画面 200px（已过两格线）应算看不见")
	var _topOn := Vector2(_center.x, view.position.y - EDGE_PX)
	Check(bool(layer.call("BirdOutOfView", _topOn)), "lineOnEdgeTop",
		"上边贴线同样要算到线（四条边一个口径）")


## 夜里：计时清 0，一只都不刷。
func CheckNightSuppression(layer: Node) -> void:
	layer.call("SetNightOverride", 1)
	layer.set("birdTimer", 0.0)
	for _i in 5:
		layer.call("Tick", DT, Vector2i(10, 10))
	Check(bool(layer.call("IsNight")), "nightFlagOn", "注入夜晚后 isNight() 应为 true")
	Check(int(layer.get("birds").size()) == 0, "nightNoSpawn",
		"夜里刷出了 %d 只鸟（应 0）" % int(layer.get("birds").size()))
	Check(float(layer.get("birdTimer")) == 0.0, "nightTimerCleared",
		"夜里的待生成计时应清 0，实际 %s" % str(layer.get("birdTimer")))


## 夜里已在场（还停在树上）的一只鸟：入夜那一下发一次收工请求；它还在画面里 ⇒
## 起飞，就地以当前点重摇一条新航线继续飞（不瞬移，绝不在画面里被收），
## 一路飞到回收线才回池，回收那一帧必须已经在线上/线外。
func CheckExistingBird(layer: Node, root: Node2D, view: Rect2) -> void:
	var _bird := FakeBird.new()
	_bird.name = "FakeBird"
	# 贴着画面左边 10px：还在画面里，入夜那次请求必然判它"不许消失"。
	_bird.ground = Vector2(view.position.x + 10.0, view.get_center().y)
	_bird.perched = true
	_bird.z_index = BIRD_Z
	root.add_child(_bird)
	var _brain = BIRD_BRAIN.new()
	_brain.Setup(layer, _bird, 1)
	var _birds: Array = layer.get("birds")
	_birds.append({"node": _bird, "brain": _brain})
	layer.set("birdsActive", 1)
	# 续飞摇到的形状决定这一趟要飞多久：大椭圆三圈要 30 多秒，用例就不确定了。
	# 这里只验回收规则，所以用面板那条白名单把它锁成"直飞"（锁形状不是锁规则）。
	layer.call("ConfigureFlight", {"shapes": ["straight"]})

	# 上一段用例已经把件里的"夜"置上了：清掉它，这一 tick 才是"白天→黑夜"的边沿。
	layer.set("night", false)
	var _start := _bird.ground
	layer.call("Tick", DT, Vector2i(10, 10))
	Check(str(_brain.StateId()) == "entry", "nightRelaunchEntry",
		"入夜后执行器状态 %s（画面里的鸟应换成新航线从 entry 起飞）"
		% str(_brain.StateId()))
	Check(not _bird.perched, "nightPerchedTakeoff", "停在树上的鸟必须起飞后再走")
	Check(_bird.takeoffCount == 1, "nightTakeoffOnce",
		"take_off 调了 %d 次（应 1）" % _bird.takeoffCount)
	Check(int(_bird.z_index) == BIRD_Z, "nightKeepFlyZ",
		"续飞时 z=%d，应保持天上那层 %d" % [int(_bird.z_index), BIRD_Z])
	var _moved := _start.distance_to(_bird.ground)
	Check(_moved > 0.0 and _moved <= MAX_STEP_SPEED * DT + 0.01, "nightNoTeleport",
		"首帧挪了 %.2f 像素（应 0 < x <= %.2f）" % [_moved, MAX_STEP_SPEED * DT])
	Check(not bool(_brain.WantsRelease()), "nightNotFreeInView",
		"鸟还在画面里就被判回收了")
	Check(bool(layer.call("BirdInView", _bird.ground)), "nightStillInView",
		"第一帧之后鸟应还在画面里，实际脚点 %s" % str(_bird.ground))

	# 一帧帧沿新航线往外飞：只在到达回收线之后的那个 tick 回收。
	var _releaseGround := Vector2.ZERO
	var _releaseFrame := -1
	for _i in RELIVE_FRAMES:
		if int(layer.get("birds").size()) == 0:
			break
		layer.call("Tick", DT, Vector2i(10, 10))
		if int(layer.get("birds").size()) == 0:
			_releaseFrame = _i
			_releaseGround = _bird.ground
	Check(_releaseFrame >= 0, "nightReleasedEventually",
		"%d 帧内没飞到回收线（脚点 %s）" % [RELIVE_FRAMES, str(_bird.ground)])
	Check(_releaseFrame >= 0 and bool(layer.call("BirdOutOfView", _releaseGround)),
		"nightReleaseOnLine",
		"回收那一帧脚点 %s 还在回收线以内" % str(_releaseGround))
	Check(_releaseFrame >= 0 and _releaseGround.x > view.end.x, "nightReleaseDirection",
		"贴左边，画面里的鸟应横穿画面后从右侧出屏，回收点 %s" % str(_releaseGround))
	Check(_bird.visible, "nightReleaseNotHidden",
		"回收不是靠 visible=false：可见性被谁直接关了")
	Check(int(layer.get("birdsActive")) == 0, "nightActiveDec",
		"回收后 _birds_active=%s（应 0）" % str(layer.get("birdsActive")))
	var _fakePool := layer.get("poolManager") as FakePool
	var _releasedCount := 0
	var _releasedBird: Variant = null
	if _fakePool != null:
		_releasedCount = _fakePool.released.size()
		if _releasedCount == 1:
			_releasedBird = _fakePool.released[0]
	Check(_releasedCount == 1 and _releasedBird == _bird, "nightReleaseViaPool",
		"池 release 次数 %d（应 1 且是同一只鸟）" % _releasedCount)


## 测试面板刷的鸟不受夜晚规则影响（用户 11-02）：入夜边沿不给它发收工请求。
## 看得见的差别：发了请求就会把 _lifetime 清零并重摇航线；豁免则寿命继续累。
func CheckTestBirdNightExempt(layer: Node) -> void:
	layer.call("SetNightOverride", 0)
	layer.set("night", false)
	var _err := str(layer.call("DebugSpawnBird"))
	Check(_err.is_empty(), "testSpawnAtNight", "夜里点测试刷鸟返回：%s" % _err)
	var _birds: Array = layer.get("birds")
	Check(_birds.size() == 1, "testSpawnAdded", "夜里测试刷鸟后场上有 %d 只" % _birds.size())
	if _birds.size() != 1:
		layer.call("ReleaseAllBirds")
		return
	var _rec: Dictionary = _birds[0]
	var _brain = _rec.get("brain")
	Check(_brain != null and bool(_brain.IsTestBird()), "testBirdFlag",
		"测试鸟没打上夜间豁免标记")
	for _i in 4:
		layer.call("Tick", DT, Vector2i(10, 10))
	var _before := float(_brain.get("lifetime"))
	layer.call("SetNightOverride", 1)
	layer.set("night", false)
	layer.call("Tick", DT, Vector2i(10, 10))
	var _after := float(_brain.get("lifetime"))
	Check(_after > _before, "testBirdNotReleased",
		"入夜边沿把测试鸟的寿命从 %.4f 变成 %.4f（豁免失效，被发了收工请求）"
		% [_before, _after])
	layer.call("ReleaseAllBirds")
	Check(int(layer.get("birds").size()) == 0, "testBirdCleaned",
		"测试鸟没清干净，后面天亮用例会被带偏")


## 天亮：恢复刷鸟节奏（不立刻补一波），刷鸟能力也恢复。
func CheckDayRestore(layer: Node) -> void:
	layer.call("SetNightOverride", 0)
	layer.call("Tick", DT, Vector2i(10, 10))
	Check(not bool(layer.call("IsNight")), "dayIsNightOff", "天亮后 isNight() 应为 false")
	var _gap := float(layer.get("birdTimer"))
	Check(_gap >= GAP_MIN - DT and _gap <= GAP_MAX, "dayRhythmRestored",
		"天亮后待生成计时 %s 不在 %s~%s 秒" % [str(_gap), str(GAP_MIN), str(GAP_MAX)])
	Check(int(layer.get("birds").size()) == 0, "dayNoInstantBurst",
		"天亮那一刻立刻补刷了 %d 只" % int(layer.get("birds").size()))

	# 把计时压到 0 再走几帧：白天必须重新能刷出鸟，且 z 仍是天上那层。
	# 波次节拍是"到点先摇这一波几只，下一帧才真放第一只"，所以这里要走过两帧以上。
	layer.set("birdTimer", 0.0)
	for _i in 5:
		layer.call("Tick", DT, Vector2i(10, 10))
	var _spawned: Array = layer.get("birds")
	Check(_spawned.size() >= 1, "daySpawnResumed", "白天压到 0 计时后一只都没刷出来")
	var _zOk := true
	for _raw in _spawned:
		var _node = (_raw as Dictionary).get("node")
		if _node == null or int(_node.z_index) != BIRD_Z:
			_zOk = false
	Check(_zOk, "daySpawnKeepFlyZ", "白天刷出的鸟 z 不是 %d" % BIRD_Z)


## 64×64 全草地（GRASS=0）：够白天找到画面外的出生点，夜里用不到。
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


func ArmWatchdog() -> void:
	var _timer := get_tree().create_timer(WATCHDOG_SECONDS)
	_timer.timeout.connect(OnWatchdog)


func OnWatchdog() -> void:
	if finished:
		return
	print("PROBE watchdog FAIL: %.0f 秒未结束" % WATCHDOG_SECONDS)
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
