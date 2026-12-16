extends Node

## 临时探针（不加载世界场景，避开视图侧的编译依赖）：验证 11-03 定的新回收规则。
##   规则：平时一帧都不问视野；只在"收工请求"那一刻问一次"出画面两格了没"。
##         出画面 → 回池；还在画面里 → 以当前点为新起点重摇一条航线，在此起飞。
##   三个请求时刻：航线飞到 B / 活到 MAX_LIFETIME / 入夜边沿。
## 断言：
##   a) 视野判定次数：bird_in_view 全程 0，bird_out_of_view == 请求次数（每请求一次）；
##   b) 镜头固定：到 B 那一刻回池，且回池时鸟已在画面外；
##   c) 镜头死跟（每帧把鸟钉在画面正中）：150 秒不回收，也不在画面里消失，
##      每次到 B 都换一条新航线继续飞；
##   d) 入夜只在边沿发一次请求：画面里续飞，画面外回池；
##   e) 寿命到点同样只问一次，画面里就续飞。
## 用法：Godot --headless --path . res://tests/BirdReleaseProbe.tscn

const BIRD_LAYER := preload("res://Assets/Scripts/Adventure/BirdLayer.gd")
const BIRD_BRAIN := preload("res://Assets/Scripts/Adventure/BirdBrain.gd")
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")

## 迷雾桩：鸟件的落点/遮挡会问 is_explored，探针一律回答"探索过"。
class FogStub:

	func IsExplored(_cell: Vector2i) -> bool:
		return true


## 转发桩：包住真鸟件，只数"执行器问了视野几次"，几何与航线全部走真实现。
class ApiSpy:

	var real = null
	var inViewAsks := 0
	var outViewAsks := 0
	var relaunchAsks := 0

	func BirdInView(ground: Vector2) -> bool:
		inViewAsks += 1
		return bool(real.BirdInView(ground))

	func BirdOutOfView(ground: Vector2) -> bool:
		outViewAsks += 1
		return bool(real.BirdOutOfView(ground))

	func BirdRelaunchPlan(from: Vector2) -> Dictionary:
		relaunchAsks += 1
		return real.BirdRelaunchPlan(from)

	func BirdActorDist(ground: Vector2) -> float:
		return real.BirdActorDist(ground)

	func BirdEnemyDist(ground: Vector2) -> float:
		return real.BirdEnemyDist(ground)

	func BirdInRain(ground: Vector2) -> bool:
		return real.BirdInRain(ground)

	func BirdCell(ground: Vector2) -> Vector2i:
		return real.BirdCell(ground)

	func BirdMapBounds() -> Rect2:
		return real.BirdMapBounds()

	func BirdFlyZ() -> int:
		return real.BirdFlyZ()

	func BirdZForY(y: float) -> int:
		return real.BirdZForY(y)

	func BirdViewCenter() -> Vector2:
		return real.BirdViewCenter()

	func BirdPerchDist(ground: Vector2, radius: int) -> float:
		return real.BirdPerchDist(ground, radius)

	func BirdLandingNear(ground: Vector2, kinds: Array, maxDist: int) -> Dictionary:
		return real.BirdLandingNear(ground, kinds, maxDist)

	func BirdAwayTarget(ground: Vector2, dir: Vector2, cells: float) -> Vector2:
		return real.BirdAwayTarget(ground, dir, cells)

	func BirdRainAway(ground: Vector2) -> Vector2:
		return real.BirdRainAway(ground)

	func BirdThreatAway(ground: Vector2) -> Vector2:
		return real.BirdThreatAway(ground)


const TILE := Vector2(176.0, 88.0)
const ZOOM := 0.50
const CLIP_SIZE := Vector2(1280.0, 720.0)
const MAP_W := 128
const MAP_H := 128
const DT := 1.0 / 60.0
const MAX_SECONDS := 150.0

var passCount := 0
var fail := 0
var firstFail := ""
var finished := false
var layer: Node2D = null
var mapRoot: Node2D = null
var mapCenter := Vector2.ZERO


func _ready() -> void:
	var _timer := get_tree().create_timer(300.0)
	_timer.timeout.connect(Finish)
	Run.call_deferred()


func Run() -> void:
	if not await Kernel.Boot():
		Check(false, "boot", "Kernel.boot 失败")
		Finish()
		return
	mapRoot = Node2D.new()
	add_child(mapRoot)
	var _objects := Node2D.new()
	mapRoot.add_child(_objects)
	var _clip := Control.new()
	_clip.size = CLIP_SIZE
	add_child(_clip)
	layer = BIRD_LAYER.new()
	add_child(layer)
	layer.call("Setup", _objects, FogStub.new(), PoolMgr.Instance, null, TILE, ZOOM, 300.0)
	layer.call("ConfigureMap", {"width": MAP_W, "height": MAP_H, "tiles": []},
		MAP_W, MAP_H, mapRoot, _clip, {}, {})
	layer.set("birdTimer", 1.0e9)
	mapCenter = WORLD_LOGIC.CellCenter(Vector2i(MAP_W / 2, MAP_H / 2), MAP_H, TILE)

	var _fixedCase := Fly(false)
	Check(int(_fixedCase["inView"]) == 0, "a1NoInViewPoll",
		"bird_in_view 被问了 %d 次（新规则应为 0：只在收工那一刻问 out_of_view）"
		% int(_fixedCase["inView"]))
	Check(int(_fixedCase["outView"]) == int(_fixedCase["requests"]),
		"a2OneAskPerRequest", "bird_out_of_view %d 次，请求 %d 次"
		% [int(_fixedCase["outView"]), int(_fixedCase["requests"])])
	Check(bool(_fixedCase["released"]), "b1FixedCameraReleased",
		"镜头固定时鸟到 B 没回池（跑了 %.1f 秒）" % float(_fixedCase["t"]))
	Check(not bool(_fixedCase["popped"]), "b2FixedNoInViewPop",
		"鸟在画面里被回收了（t=%.1f 请求 %d 次）"
		% [float(_fixedCase["t"]), int(_fixedCase["requests"])])

	var _followCase := Fly(true)
	Check(int(_followCase["inView"]) == 0, "c1FollowNoPoll",
		"跟随场景里 bird_in_view 被问了 %d 次" % int(_followCase["inView"]))
	Check(int(_followCase["frames"]) >= int(MAX_SECONDS / DT), "c2FollowFullWindow",
		"跟随场景只跑了 %d 帧，样本不够" % int(_followCase["frames"]))
	Check(int(_followCase["relaunch"]) >= 1, "c3FollowRelaunch",
		"跟随场景里续飞 %d 次（鸟到 B 应在画面里重摇航线，不该继续走旧的往外飞）"
		% int(_followCase["relaunch"]))
	Check(not bool(_followCase["popped"]), "c4FollowNeverPops",
		"跟随场景里鸟在画面里消失了（请求 %d 次 续飞 %d 次）"
		% [int(_followCase["requests"]), int(_followCase["relaunch"])])
	Check(not bool(_followCase["released"]), "c5FollowKeepsFlying",
		"跟随 %.0f 秒里鸟被回收了（t=%.1f 续飞 %d 次）——B 方案下不该发生"
		% [MAX_SECONDS, float(_followCase["t"]), int(_followCase["relaunch"])])
	Check(int(_followCase["outView"]) <= int(_followCase["requests"]),
		"c6AsksMatchRequests", "%d 帧问了 %d 次视野，请求只有 %d 次"
		% [int(_followCase["frames"]), int(_followCase["outView"]),
			int(_followCase["requests"])])

	# d) 入夜：只在白天→黑夜那一次边沿发请求。画面里续飞，画面外回池。
	layer.call("SetNightOverride", 0)
	var _nightIn := NightCase(true)
	var _nightOut := NightCase(false)
	layer.call("SetNightOverride", 0)
	Check(int(_nightIn["requests"]) == 1, "d1NightSingleRequest",
		"入夜后 %d 帧里发了 %d 次收工请求（只许边沿那一次）"
		% [int(_nightIn["frames"]), int(_nightIn["requests"])])
	Check(int(_nightIn["relaunch"]) == 1, "d2NightInViewRelaunch",
		"入夜时画面里的鸟续飞 %d 次（应为 1）" % int(_nightIn["relaunch"]))
	Check(not bool(_nightIn["released"]) and not bool(_nightIn["popped"]),
		"d3NightNoPop", "入夜时画面里的鸟被回收了")
	Check(bool(_nightOut["released"]), "d4NightOutsideReleased",
		"入夜时画面外的鸟没回池（请求 %d 次）" % int(_nightOut["requests"]))
	Check(not bool(_nightOut["popped"]), "d5NightOutsideClean",
		"入夜时画面外的鸟在画面里被回收")

	var _life := LifetimeCase()
	Check(int(_life["outView"]) == 1, "e1LifetimeSingleAsk",
		"寿命到点后 %d 帧问了 %d 次视野（只许那一次）"
		% [int(_life["frames"]), int(_life["outView"])])
	Check(int(_life["relaunch"]) == 1, "e2LifetimeRelaunch",
		"寿命到点，鸟在画面里：续飞 %d 次（应为 1）" % int(_life["relaunch"]))
	Check(not bool(_life["popped"]) and not bool(_life["released"]),
		"e3LifetimeNoPop", "寿命到点时鸟在画面里被回收")
	Finish()


## 放一只鸟飞完一整趟；follow=镜头每帧把鸟钉在鸟身上。返回调用计数与结局。
func Fly(follow: bool) -> Dictionary:
	return Case(follow, MAX_SECONDS)


## 入夜用例：inside=true 鸟站在画面正中；false 把镜头挪开，让鸟在"视野外两格"之外。
## 窗口只取 1 秒：这段时间里唯一合法的请求时刻就是入夜那一下的边沿。
func NightCase(inside: bool) -> Dictionary:
	return Case(false, 1.0, true, inside)


## 寿命用例：鸟钉回画面正中，把 _lifetime 顶到 MAX_LIFETIME 再往下跑几帧。
func LifetimeCase() -> Dictionary:
	var _started := SpawnSpy()
	if _started.is_empty():
		return {}
	var _node = _started["node"]
	var _brain = _started["brain"]
	var _spy: ApiSpy = _started["spy"]
	var _g: Vector2 = _node.call("GroundPoint")
	mapRoot.position = CLIP_SIZE * 0.5 - _g * ZOOM
	_brain.set("lifetime", BIRD_BRAIN.MAX_LIFETIME)
	# 只跑 1 秒：这段时间里合法请求只有"寿命到点"那一下。
	return Drive(_started, 1.0, false, true)


## 公共流程：清场→对准图心→刷一只鸟→换转发桩→（可选入夜）→按秒数驱动。
func Case(follow: bool, seconds: float, night: bool = false,
		keepCenter: bool = true) -> Dictionary:
	var _started := SpawnSpy()
	if _started.is_empty():
		return {}
	var _node = _started["node"]
	var _brain = _started["brain"]
	var _spy: ApiSpy = _started["spy"]
	var _g: Vector2 = _node.call("GroundPoint")
	if night:
		# 入夜规则只管产品鸟：debug 刷的是测试鸟（豁免夜间），这里取消豁免才测得到边沿请求。
		_brain.set("testBird", false)
		# 先跑一帧白天，把件里的 _night 复位：不然上一轮的"夜"会吃掉这一次的边沿。
		layer.call("Tick", DT, Vector2i(MAP_W / 2, MAP_H / 2))
		if keepCenter:
			# 画面里：把镜头挪到让鸟正好在画面正中。
			mapRoot.position = CLIP_SIZE * 0.5 - _g * ZOOM
		else:
			# 画面外：镜头挪开整整一屏，鸟越出"视野外两格"这条线。
			mapRoot.position = Vector2(-(mapCenter.x + 1400.0) * ZOOM,
				-(mapCenter.y + 1400.0) * ZOOM)
		layer.call("SetNightOverride", 1)
	return Drive(_started, seconds, follow, false)


## 装好一只鸟 + 转发桩；返回 {"node","brain","spy"}，失败返回 {}。
func SpawnSpy() -> Dictionary:
	layer.call("ReleaseAllBirds")
	var _viewSize := CLIP_SIZE / ZOOM
	mapRoot.position = -(mapCenter - _viewSize * 0.5) * ZOOM
	layer.call("SetNightOverride", 0)
	layer.call("SetHeroAnchor", mapCenter, -1)
	var _err := str(layer.call("DebugSpawnBird"))
	if not _err.is_empty():
		Check(false, "spawn", "刷鸟失败：" + _err)
		return {}
	var _birds: Array = layer.get("birds")
	var _rec: Dictionary = _birds[_birds.size() - 1]
	var _node = _rec["node"]
	var _brain = _rec["brain"]
	var _spy := ApiSpy.new()
	_spy.real = layer
	_brain.set("_w", _spy)
	return {"node": _node, "brain": _brain, "spy": _spy}


## 逐帧驱动鸟件；每帧按 follow/keep_center 决定镜头，统计视野调用与结局。
func Drive(started: Dictionary, seconds: float, follow: bool,
		pinCenter: bool) -> Dictionary:
	var _node = started["node"]
	var _brain = started["brain"]
	var _spy: ApiSpy = started["spy"]
	var _frames := 0
	var _released := false
	var _popped := false
	var _startRelaunch := _spy.relaunchAsks
	for _i in int(seconds / DT):
		var _g: Vector2 = _node.call("GroundPoint")
		if follow or pinCenter:
			mapRoot.position = CLIP_SIZE * 0.5 - _g * ZOOM
			layer.call("SetHeroAnchor", _g, -1)
		layer.call("Tick", DT, Vector2i(MAP_W / 2, MAP_H / 2))
		_frames = _i + 1
		var _alive := false
		for _raw in layer.get("birds"):
			if (_raw as Dictionary).get("node") == _node:
				_alive = true
				break
		if not _alive:
			_released = true
			# "画面里消失"的判据就是这张：回收那一刻它是否还在可见矩形内。
			_popped = layer.call("BirdViewRect").has_point(_g)
			break
	var _out := {"inView": _spy.inViewAsks, "outView": _spy.outViewAsks,
		"requests": _spy.outViewAsks, "relaunch": _spy.relaunchAsks - _startRelaunch,
		"released": _released, "popped": _popped, "frames": _frames,
		"t": float(_frames) * DT}
	print("PROBE case frames=%d t=%.1f in_view=%d out_view=%d relaunch=%d released=%s popped=%s state=%s life=%.1f" % [
		_frames, float(_frames) * DT, _spy.inViewAsks, _spy.outViewAsks,
		_out["relaunch"], str(_released), str(_popped), str(_brain.StateId()),
		float(_brain.get("lifetime"))])
	return _out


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
