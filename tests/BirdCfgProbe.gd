extends Node

## 临时探针（不加载世界场景）：验收 Editor 的"飞鸟"参数真的落到鸟件与执行器上。
##   A 没配 bird 段 = 兜底默认（= 11-03 之前的写死行为）
##   B 一波几只 / 波内每只隔多久 / 波与波之间等多久：三条区间各管一件事
##   C 同屏最多几只：超出的不放，等下一波
##   D 对象池常驻数与上限跟着同屏数放大
##   E 夜晚刷鸟开关
##   F 雨天刷鸟开关（雨圈压住视野时这一波开不开）
##   G 轨迹勾选：只勾一种就永远只抽这一种；全取消就不刷鸟（自然刷鸟与测试按钮同一口径）
##   H 角色追鸟四档里的"消失"：贴到跟前当场收；另外三档都不许多在画面里消失
## 用法：Godot --headless --path . res://tests/BirdCfgProbe.tscn

const BIRD_LAYER := preload("res://Assets/Scripts/Adventure/BirdLayer.gd")
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")

const TILE := Vector2(176.0, 88.0)
const ZOOM := 0.50
const CLIP_SIZE := Vector2(1280.0, 720.0)
const MAP_W := 128
const MAP_H := 128
const DT := 1.0 / 60.0

var passCount := 0
var fail := 0
var firstFail := ""
var finished := false
var layer: Node2D = null
var mapRoot: Node2D = null
var fog = null
var pool = null
var rain: Polygon2D = null
var mapCenter := Vector2.ZERO
## 驱动记录：每只鸟出生（进登记表）的时刻，秒。
var born: Array = []


class FogStub:

	func IsExplored(_cell: Vector2i) -> bool:
		return true


## 只记不干活：acquire 返回 null，鸟件会自己造一只挂进景物层（原兜底路径）。
class PoolStub:

	var resident := 0
	var limit := 0
	var registers := 0

	func RegisterFactory(_key: StringName, _factory: Callable, prewarm: int,
			res: int, _ttl: float, lim: int) -> void:
		registers += 1
		resident = res
		limit = lim

	func Acquire(_key: StringName, _parent: Node) -> Node2D:
		return null

	func Release(_key: StringName, _node: Node) -> void:
		pass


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
	rain = Polygon2D.new()
	rain.material = ShaderMaterial.new()
	add_child(rain)
	fog = FogStub.new()
	pool = PoolStub.new()
	mapCenter = WORLD_LOGIC.CellCenter(Vector2i(MAP_W / 2, MAP_H / 2), MAP_H, TILE)
	layer = BIRD_LAYER.new()
	add_child(layer)
	layer.call("Setup", _objects, fog, pool, rain, TILE, ZOOM, 300.0)
	layer.call("ConfigureMap", {"width": MAP_W, "height": MAP_H, "tiles": []},
		MAP_W, MAP_H, mapRoot, _clip, {}, {})
	layer.set("birdTimer", 1.0e9)
	layer.call("SetNightOverride", 0)
	CenterCamera()

	CheckDefaults()
	await CheckWaveAndGap()
	await CheckMaxActive()
	CheckPoolScales()
	await CheckNightGate()
	await CheckRainGate()
	CheckShapeWhitelist()
	CheckCustomTracks()
	await CheckVanishMode()
	Finish()


# ------------------------------------------------------------------ 用例

## A：面板/JSON 没给这一段时，鸟件用的就是 11-03 之前那组写死行为。
func CheckDefaults() -> void:
	layer.call("ConfigureFlight", {})
	var _wave: Vector2i = layer.get("waveRange")
	var _rest: Vector2 = layer.get("restRange")
	var _gap: Vector2 = layer.get("gapRange")
	Check(_wave.x == 1 and _wave.y == 3, "a1DefaultWave",
		"默认一波 1~3 只，实际 %s~%s" % [str(_wave.x), str(_wave.y)])
	Check(is_zero_approx(_gap.x) and is_zero_approx(_gap.y), "a2DefaultGap",
		"默认波内不隔时（同一帧全放），实际 %s~%s" % [str(_gap.x), str(_gap.y)])
	Check(absf(_rest.x - 15.0) < 0.001 and absf(_rest.y - 60.0) < 0.001, "a3DefaultRest",
		"默认波间 15~60 秒，实际 %s~%s" % [str(_rest.x), str(_rest.y)])
	Check(int(layer.get("maxActive")) == 3, "a4DefaultActive",
		"默认同屏 3 只，实际 %s" % str(layer.get("maxActive")))
	Check(not bool(layer.get("nightSpawn")), "a5DefaultNight", "默认夜晚不刷鸟")
	Check(bool(layer.get("rainSpawn")), "a6DefaultRain", "默认雨天照刷")
	Check(int(layer.call("BirdShapePool").size()) == 10, "a7DefaultShapes",
		"默认十条轨迹全可用，实际 %d 条" % int(layer.call("BirdShapePool").size()))
	Check(str(layer.call("ChaseMode")) == "flee", "a8DefaultChase",
		"默认追鸟行为 flee，实际 %s" % str(layer.call("ChaseMode")))
	# 面板填反了（大在前）要被夹回小在前。
	layer.call("ConfigureFlight", {"waveMin": 5, "waveMax": 2})
	var _swapped: Vector2i = layer.get("waveRange")
	Check(_swapped.x == 2 and _swapped.y == 5, "a9PairSwapped",
		"区间填反了没对调：%s~%s" % [str(_swapped.x), str(_swapped.y)])


## B：一波固定 4 只、每只隔 2 秒放、这一波放完再隔 3 秒开下一波。
func CheckWaveAndGap() -> void:
	layer.call("ConfigureFlight", {
		"waveMin": 4, "waveMax": 4, "gapMin": 2.0, "gapMax": 2.0,
		"restMin": 3.0, "restMax": 3.0, "maxActive": 12})
	born.clear()
	var _count := Drive(20.0)
	print("PROBE B 出生时刻 %s" % TimesText())
	Check(_count >= 8, "b1WaveFlowed",
		"20 秒里只刷出 %d 只（按 4 只一波、波间 3 秒应 >=8）" % _count)
	var _firstGaps := GapsBetween(born.slice(0, 4))
	var _okWave := true
	for _gap in _firstGaps:
		if _gap < 1.85 or _gap > 2.15:
			_okWave = false
	Check(_firstGaps.size() == 3 and _okWave, "b2GapWithinWave",
		"一波内相邻两只的间隔 %s 秒，要求都在 1.85~2.15" % str(_firstGaps))
	var _waveBreak := BiggestBreak(born)
	Check(_waveBreak >= 2.9 and _waveBreak <= 3.3, "b3RestBetweenWaves",
		"波与波之间最长一段空档 %.2f 秒，要求 2.9~3.3（这一波放完再隔一波等待）"
		% _waveBreak)


## C：同屏上限 3 时，一波要放 6 只也只放得进 3 只。
func CheckMaxActive() -> void:
	# 上一段（B）留在场上的鸟会一起算进峰值：先清场，只测这一波的。
	layer.call("ReleaseAllBirds")
	CenterCamera()
	layer.call("ConfigureFlight", {
		"waveMin": 6, "waveMax": 6, "gapMin": 0.0, "gapMax": 0.0,
		"restMin": 5.0, "restMax": 5.0, "maxActive": 3})
	born.clear()
	var _peak := DrivePeak(6.0)
	Check(_peak <= 3, "c1MaxActive",
		"同屏上限 3，实测同时在场峰值 %d 只" % _peak)
	Check(_peak >= 1, "c2StillFlows", "同屏上限 3 时一只都没刷出来")


## D：对象池的常驻数与上限跟着同屏数放大。
func CheckPoolScales() -> void:
	layer.call("ReleaseAllBirds")
	CenterCamera()
	pool.registers = 0
	layer.call("ConfigureFlight", {"maxActive": 8, "waveMin": 1, "waveMax": 1,
		"gapMin": 0.0, "gapMax": 0.0, "restMin": 1.0, "restMax": 1.0})
	# 开波那一帧只摇名额、不放鸟：驱动要超过"等待 + 一帧"才真取到节点、才登记池子。
	Drive(1.5)
	Check(int(pool.resident) == 8 and int(pool.limit) == 16, "d1PoolScaled",
		"同屏 8 只时池子登记的是常驻 %d / 上限 %d，应为 8 / 16"
		% [int(pool.resident), int(pool.limit)])
	layer.call("ReleaseAllBirds")
	CenterCamera()
	layer.call("ConfigureFlight", {"maxActive": 1, "waveMin": 1, "waveMax": 1,
		"gapMin": 0.0, "gapMax": 0.0, "restMin": 1.0, "restMax": 1.0})
	Drive(1.5)
	Check(int(pool.resident) == 2 and int(pool.limit) == 4, "d2PoolFloor",
		"同屏 1 只时池子该留地板数：常驻 %d / 上限 %d，应为 2 / 4"
		% [int(pool.resident), int(pool.limit)])


## E：夜晚刷鸟开关。
func CheckNightGate() -> void:
	layer.call("ReleaseAllBirds")
	CenterCamera()
	layer.call("ConfigureFlight", {"waveMin": 2, "waveMax": 2, "gapMin": 0.0,
		"gapMax": 0.0, "restMin": 2.0, "restMax": 2.0, "maxActive": 12})
	layer.call("SetNightOverride", 1)
	born.clear()
	var _blocked := Drive(8.0)
	layer.call("SetNightOverride", 0)
	layer.call("ReleaseAllBirds")
	layer.call("ConfigureFlight", {"waveMin": 2, "waveMax": 2, "gapMin": 0.0,
		"gapMax": 0.0, "restMin": 2.0, "restMax": 2.0, "maxActive": 12,
		"nightSpawn": true})
	layer.call("SetNightOverride", 1)
	born.clear()
	var _allowed := Drive(8.0)
	layer.call("SetNightOverride", 0)
	Check(_blocked == 0, "e1NightClosed",
		"没勾夜晚刷鸟，夜里 8 秒还是刷出了 %d 只" % _blocked)
	Check(_allowed >= 2, "e2NightOpen",
		"勾了夜晚刷鸟，夜里 8 秒只刷出 %d 只（应 >=2）" % _allowed)


## F：雨天刷鸟开关。雨圈圆心放在视野正中、半径 400 世界像素，肯定压住出生带。
func CheckRainGate() -> void:
	SetRain(true, mapCenter, 400.0)
	layer.call("ReleaseAllBirds")
	CenterCamera()
	layer.call("ConfigureFlight", {"waveMin": 2, "waveMax": 2, "gapMin": 0.0,
		"gapMax": 0.0, "restMin": 1.0, "restMax": 1.0, "maxActive": 12,
		"rainSpawn": false})
	born.clear()
	var _blocked := Drive(6.0)
	layer.call("ConfigureFlight", {"waveMin": 2, "waveMax": 2, "gapMin": 0.0,
		"gapMax": 0.0, "restMin": 1.0, "restMax": 1.0, "maxActive": 12})
	layer.call("ReleaseAllBirds")
	CenterCamera()
	born.clear()
	var _allowed := Drive(6.0)
	# 雨再挪走：不压出生带时，取消勾选也照样能刷。
	SetRain(false, mapCenter, 400.0)
	Check(_blocked == 0, "f1RainClosed",
		"取消雨天刷鸟、雨圈压住视野时，6 秒还是刷出 %d 只" % _blocked)
	Check(_allowed >= 2, "f2RainOpen",
		"勾着雨天刷鸟（默认），雨里 6 秒只刷出 %d 只" % _allowed)


## G：轨迹勾选。只勾"短跳"→ 抽一百次全是短跳；全取消 → 摇不出航线、也不刷鸟。
func CheckShapeWhitelist() -> void:
	CenterCamera()
	layer.call("ConfigureFlight", {"shapes": ["hop"]})
	var _off := 0
	for _i in 120:
		var _plan: Dictionary = layer.call("BirdFlightPlan", 0.0)
		if _plan.is_empty() or str(_plan.get("styleId", "")) != "hop":
			_off += 1
	Check(_off == 0, "g1OnlyHop",
		"只勾短跳时 %d/120 次没抽到短跳" % _off)
	layer.call("ConfigureFlight", {"shapes": ["straight", "loopBig"]})
	var _seen := {}
	for _i in 400:
		var _plan: Dictionary = layer.call("BirdFlightPlan", 0.0)
		if _plan.is_empty():
			continue
		_seen[str(_plan.get("styleId", ""))] = true
	Check(_seen.has("straight") and _seen.has("loopBig") and _seen.size() == 2,
		"g2TwoShapes", "勾两条时抽到的集合是 %s，应只有直飞与大椭圆环" % str(_seen.keys()))
	layer.call("ConfigureFlight", {"shapes": []})
	var _planEmpty: Dictionary = layer.call("BirdFlightPlan", 0.0)
	Check(_planEmpty.is_empty(), "g3NonePlanned",
		"十条全取消还能摇出航线：%s" % str(_planEmpty.keys()))
	var _err := str(layer.call("DebugSpawnBird"))
	Check(not _err.is_empty(), "g4DebugBlocked",
		"十条全取消时测试按钮照样刷了鸟（返回空串）")
	layer.call("ConfigureFlight", {})


## I：自定义进场轨迹。归一化点按当前视野矩形换算；起点就是第一个点；
## 曲线模式会插值成更多点；每次刷鸟在「默认 + 自定义」之间随机。
func CheckCustomTracks() -> void:
	CenterCamera()
	var _view: Rect2 = layer.call("BirdViewRect")
	var _track := {"mode": "polyline",
		"points": [[-0.1, 0.5], [0.5, 0.3], [1.05, 0.5]]}
	layer.call("ConfigureFlight", {"shapes": ["straight"], "tracks": [_track]})
	Check((layer.get("tracks") as Array).size() == 1, "i1TracksLoaded",
		"配置了 1 条轨迹，鸟件读到 %d 条" % (layer.get("tracks") as Array).size())
	var _expected := _view.position + Vector2(-0.1 * _view.size.x, 0.5 * _view.size.y)
	var _spot: Dictionary = layer.call("CustomTrackSpot", _track, 0.0)
	Check(not _spot.is_empty(), "i2SpotNotEmpty", "自定义轨迹算不出出生点")
	if not _spot.is_empty():
		Check((_spot["pos"] as Vector2).distance_to(_expected) < 1.5, "i2SpotFirstPoint",
			"出生点没落在第一个点上：%s vs %s" % [str(_spot["pos"]), str(_expected)])
		var _route: PackedVector2Array = (_spot["plan"] as Dictionary).get("route", PackedVector2Array())
		Check(_route.size() >= 3, "i3RoutePoints",
			"折线轨迹应该原样带 %d 个点，实际 %d" % [3, _route.size()])
	var _curveTrack := {"mode": "curve", "curve": 0.8,
		"points": [[-0.2, 0.6], [0.5, 0.2], [1.2, 0.6]]}
	var _curveSpot: Dictionary = layer.call("CustomTrackSpot", _curveTrack, 0.0)
	if _curveSpot.is_empty():
		Check(false, "i4Curve", "曲线轨迹算不出出生点")
	else:
		var _curveRoute: PackedVector2Array = (_curveSpot["plan"] as Dictionary).get("route", PackedVector2Array())
		Check(_curveRoute.size() > 3, "i4Curve",
			"曲线轨迹应该插值出多于 3 个点，实际 %d" % _curveRoute.size())
	# 随机池：配了轨迹就先在小池里抽（默认线占一格），抽到自定义时计划里带 route。
	var _customHits := 0
	for _i in 60:
		var _pick: Dictionary = layer.call("BirdSpawnPoint", 0.0)
		if _pick.is_empty():
			continue
		if (_pick.get("plan", {}) as Dictionary).has("route"):
			_customHits += 1
	Check(_customHits > 0, "i5CustomPicked",
		"配了自定义轨迹但 60 次出生一次都没抽到它")
	# 清空轨迹后必须回到只走默认。
	layer.call("ConfigureFlight", {})
	Check((layer.get("tracks") as Array).is_empty(), "i6TracksCleared",
		"清空配置后鸟件里还留着 %d 条轨迹" % (layer.get("tracks") as Array).size())


## H：追鸟四档里"消失"这档 = 角色贴到跟前当场收；另外三档都不许多在画面里消失。
func CheckVanishMode() -> void:
	for _mode in ["flee", "fleeFast", "repeat", "vanish"]:
		layer.call("ReleaseAllBirds")
		CenterCamera()
		layer.call("ConfigureFlight", {"chase": _mode, "waveMin": 1, "waveMax": 1,
			"gapMin": 0.0, "gapMax": 0.0, "restMin": 30.0, "restMax": 30.0})
		var _err := str(layer.call("DebugSpawnBird"))
		if not _err.is_empty():
			Check(false, "h0_spawn_" + _mode, "刷鸟失败：" + _err)
			continue
		var _rec: Dictionary = (layer.get("birds") as Array)[0]
		var _node = _rec["node"]
		var _brain = _rec["brain"]
		# 出生点在视野外两格：先让它飞进画面，才有"画面里"这件事可测。
		# 这一阶段角色必须待在图的角上：贴到 12 格以内 vanish 档会当场收掉，
		# 而出生点离图心本来就只剩约 12 格，角色放图心会测不到"画面里"那一步。
		var _farCell := Vector2i(2, 2)
		var _flewIn := false
		for _i in int(25.0 / DT):
			var _g0: Vector2 = _node.call("GroundPoint")
			if (layer.call("BirdViewRect") as Rect2).has_point(_g0):
				_flewIn = true
				break
			layer.call("Tick", DT, _farCell)
		if not _flewIn:
			Check(false, "h_pre_in_view_" + _mode, "25 秒内这只鸟没飞进画面，测不了")
			continue
		# 角色挪到鸟脚下那一格：四档都进了"近到会被惊飞"的那一步。
		var _popped := false
		var _lives := -1.0
		for _i in int(4.0 / DT):
			var _ground: Vector2 = _node.call("GroundPoint")
			var _cell := WORLD_LOGIC.CellAt(_ground, MAP_W, MAP_H, TILE)
			layer.call("Tick", DT, _cell)
			layer.call("SetHeroAnchor", _ground, -1)
			var _alive := false
			for _raw in layer.get("birds"):
				if (_raw as Dictionary).get("node") == _node:
					_alive = true
					break
			if not _alive:
				_popped = true
				_lives = float(_i) * DT
				break
		var _view: Rect2 = layer.call("BirdViewRect")
		var _inViewAtPop := _view.has_point(_node.call("GroundPoint")) if _popped else false
		print("PROBE H mode=%s popped=%s t=%.2f 画面内=%s state=%s" % [
			_mode, str(_popped), _lives, str(_inViewAtPop), str(_brain.StateId())])
		if _mode == "vanish":
			Check(_popped and _inViewAtPop, "h1VanishInView",
				"消失档：角色贴着鸟 4 秒没收掉（popped=%s 画面内=%s）"
				% [str(_popped), str(_inViewAtPop)])
			Check(_lives >= 0.0 and _lives <= 1.2, "h2VanishFast",
				"消失档回收用了 %.2f 秒，应在 1.2 秒内（距离按 0.5 秒一拍问）" % _lives)
		else:
			# 这一段允许它正常飞出去回收，只盯"不许在画面里被收"这一条。
			Check(not _inViewAtPop, "h3_" + _mode + "noPop",
				"%s 档鸟在画面里被收掉了（%.2f 秒，画面内=%s）"
				% [_mode, _lives, str(_inViewAtPop)])


# ------------------------------------------------------------------ 驱动与工具

## 按秒数驱动鸟件；返回这段时间里出生的只数。
func Drive(seconds: float) -> int:
	return DrivePeak(seconds)


## 同样驱动，但顺便记录"同时在场"的峰值；返回值 = 出生只数（_born 已填）。
func DrivePeak(seconds: float) -> int:
	var _peak := 0
	var _seen: Array = []
	for _i in int(seconds / DT):
		layer.call("Tick", DT, Vector2i(MAP_W / 2, MAP_H / 2))
		for _raw in layer.get("birds"):
			var _rec: Dictionary = _raw
			var _node = _rec.get("node")
			if _node == null or not is_instance_valid(_node):
				continue
			if not _seen.has(_node):
				_seen.append(_node)
				born.append(float(_i) * DT)
		_peak = maxi(_peak, int((layer.get("birds") as Array).size()))
	return _seen.size()


func CenterCamera() -> void:
	var _viewSize := CLIP_SIZE / ZOOM
	mapRoot.position = -(mapCenter - _viewSize * 0.5) * ZOOM
	layer.call("SetHeroAnchor", mapCenter, -1)


func SetRain(on: bool, center: Vector2, radius: float) -> void:
	rain.visible = on
	var _mat := rain.material as ShaderMaterial
	_mat.set_shader_parameter("area_on", 1.0 if on else 0.0)
	# shader 里的 area_center 是屏幕坐标：世界点 × 缩放 + 地图位移，与雨层写入口径一致。
	_mat.set_shader_parameter("area_center", center * ZOOM + mapRoot.position)
	_mat.set_shader_parameter("area_radius", radius * ZOOM)


func GapsBetween(times: Array) -> Array:
	var _out: Array = []
	for _i in range(1, times.size()):
		_out.append(snappedf(float(times[_i]) - float(times[_i - 1]), 0.01))
	return _out


func BiggestBreak(times: Array) -> float:
	var _best := 0.0
	for _i in range(1, times.size()):
		_best = maxf(_best, float(times[_i]) - float(times[_i - 1]))
	return _best


func TimesText() -> String:
	var _out := ""
	for _t in born:
		_out += "%.2f " % float(_t)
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
