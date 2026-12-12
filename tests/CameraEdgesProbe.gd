extends Node

## 相机边缘抖动探针（只读产品代码，不改 WorldView/world_logic）。
## 覆盖矩阵：
##   a) 四边中点 + 四角（网格坐标 x=0 / x=W-1 / y=0 / y=H-1、四角）；
##   b) 每档三种驱动：静止 / 朝边缘外走（含越界点击空操作）/ 沿边逐格横走；
##   c) 真实地图（256×512 > 视口）+ 逻辑地图尺寸改为 接近视口 / 单轴小于视口 / 双轴挤压；
##      最后再模拟一次窗口尺寸变化（看 map_clip.size 是否被 HUD/窗口改变）。
## 每档连续 3 秒逐帧记录 map_root.position：
##   · 相邻帧位移（同轴）；
##   · 同轴反向次数（0.25px 位移迟滞判方向，统计任意 0.2 秒窗口内 >=3 次判 FAIL）；
##   · 停在钳位框外的帧数（证明移动 tween 用了未钳位目标）；
##   · map_clip.size 变化次数；
##   · FAIL 时打印首段位置序列与首个反向点前后序列。
## 运行：Godot --headless --path . res://tests/CameraEdgesProbe.tscn
## 退出码：0 全 PASS；1 有 FAIL；2 看门狗超时。

@warning_ignore("shadowed_global_identifier")
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")

const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"
## 与 WorldView.gd / world_logic.gd 的镜头常量保持一致（只读引用，不写入产品代码）。
const ZOOM := 0.50
const TILE := Vector2(176.0, 88.0)
const HERO_SIZE := Vector2(150.0, 176.0)

const SAMPLE_SECONDS := 3.0
const LOAD_DEADLINE_MS := 60000
const WATCHDOG_SECONDS := 420.0
const FLIP_WINDOW_MS := 200
const FLIP_FAIL_COUNT := 3
## 方向判定用 0.25px 位移迟滞：逐帧位移在高帧率下可能只有 0.001px，按帧比符号会漏判；
## 累计到 0.25px 才认方向，float32 坐标噪声（~0.002px）不会误触发。
const DRIFT_EPS := 0.25
const JUMP_PX := 12.0
const OVERSHOOT_EPS := 0.5
const SAMPLE_LIMIT := 2000
const OPEN_SEARCH_RADIUS := 40

var view: Node = null
var viewControl: Control = null
var mapRoot: Node2D = null
var mapClip: Control = null
var grid: AStarGrid2D = null
var mapW := 0
var mapH := 0

var passCount := 0
var fail := 0
var skip := 0
var failLabels: Array[String] = []
var quitAtMs := 0
var done := false


func _ready() -> void:
	quitAtMs = Time.get_ticks_msec() + int(WATCHDOG_SECONDS * 1000.0)
	Run.call_deferred()


func _process(_delta: float) -> void:
	if done:
		return
	if Time.get_ticks_msec() > quitAtMs:
		print("CE WATCHDOG timeout pass=%d fail=%d skip=%d" % [passCount, fail, skip])
		done = true
		get_tree().quit(2)


func Run() -> void:
	var _startedMs := Time.get_ticks_msec()
	Kernel.Saves.SlotId = "cameraEdgesProbe"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.MarkDirty()
	Kernel.Saves.Flush()
	if not await Kernel.Boot():
		print("CE boot failed")
		done = true
		get_tree().quit(1)
		return
	var _packed := load(WORLD_SCENE) as PackedScene
	if _packed == null:
		print("CE world scene missing")
		done = true
		get_tree().quit(1)
		return
	var _host := Control.new()
	_host.size = Vector2(1280.0, 720.0)
	get_tree().root.add_child(_host)
	view = _packed.instantiate()
	_host.add_child(view)
	viewControl = view as Control
	var _deadline := Time.get_ticks_msec() + LOAD_DEADLINE_MS
	while not bool(view.get("loaded")) and Time.get_ticks_msec() < _deadline:
		await get_tree().process_frame
	if not bool(view.get("loaded")):
		print("CE world not loaded")
		done = true
		get_tree().quit(1)
		return
	await get_tree().process_frame
	mapRoot = view.get("MapRoot") as Node2D
	mapClip = view.get("MapClip") as Control
	grid = view.get("loader").get("grid") as AStarGrid2D
	mapW = int(view.get("loader").get("MapW"))
	mapH = int(view.get("loader").get("MapH"))
	if mapRoot == null or mapClip == null or grid == null:
		print("CE view refs missing")
		done = true
		get_tree().quit(1)
		return
	var _realSize: Vector2 = view.get("loader").get("MapSize")
	print("CE head map=%dx%d map_size=%s clip=%s zoom=%.2f" % [
		mapW, mapH, str(_realSize), str(mapClip.size), ZOOM])

	var _sites := Sites()
	for _rawSite in _sites:
		var _site: Dictionary = _rawSite
		var _siteLabel := str(_site["name"])
		var _targetCell: Vector2i = _site["cell"]
		var _cell := NearestOpen(_targetCell, OPEN_SEARCH_RADIUS)
		if _cell.x < 0:
			skip += 1
			print("CE site_%s SKIP no_open_cell target=%s" % [_siteLabel, str(_targetCell)])
			continue
		print("CE site_%s target=%s cell=%s offset=%s %s" % [
			_siteLabel, str(_targetCell), str(_cell), str(_cell - _targetCell), Pinned(_cell)])
		await CaseIdle(_siteLabel, _cell)
		await CaseOutward(_siteLabel, _site, _cell)
		await CaseAlong(_siteLabel, _site, _cell)

	await CaseSizes()
	await CaseResize()

	var _elapsed := float(Time.get_ticks_msec() - _startedMs) / 1000.0
	print("CE SUMMARY pass=%d fail=%d skip=%d elapsed=%.1fs" % [passCount, fail, skip, _elapsed])
	if not failLabels.is_empty():
		print("CE FAIL_LABELS %s" % " ".join(PackedStringArray(failLabels)))
	done = true
	get_tree().quit(0 if fail == 0 else 1)


# ------------------------------------------------------------------ 场景档

func Sites() -> Array:
	var _mx := mapW / 2
	var _my := mapH / 2
	var _list: Array = []
	_list.append({"name": "x0Mid", "cell": Vector2i(0, _my),
		"inward": Vector2i(1, 0), "along": Vector2i(0, -1)})
	_list.append({"name": "xmaxMid", "cell": Vector2i(mapW - 1, _my),
		"inward": Vector2i(-1, 0), "along": Vector2i(0, -1)})
	_list.append({"name": "y0Mid", "cell": Vector2i(_mx, 0),
		"inward": Vector2i(0, 1), "along": Vector2i(-1, 0)})
	_list.append({"name": "ymaxMid", "cell": Vector2i(_mx, mapH - 1),
		"inward": Vector2i(0, -1), "along": Vector2i(-1, 0)})
	_list.append({"name": "cornerN", "cell": Vector2i(0, 0),
		"inward": Vector2i(1, 1), "along": Vector2i(1, 0)})
	_list.append({"name": "cornerE", "cell": Vector2i(mapW - 1, 0),
		"inward": Vector2i(-1, 1), "along": Vector2i(0, 1)})
	_list.append({"name": "cornerW", "cell": Vector2i(0, mapH - 1),
		"inward": Vector2i(1, -1), "along": Vector2i(0, -1)})
	_list.append({"name": "cornerS", "cell": Vector2i(mapW - 1, mapH - 1),
		"inward": Vector2i(-1, -1), "along": Vector2i(0, -1)})
	return _list


func CaseIdle(siteLabel: String, cell: Vector2i) -> void:
	view.get("InputView").call("TeleportHero", cell)
	await Settle(0.25)
	await RunCase("idle_" + siteLabel, SAMPLE_SECONDS, Callable())


## 从边缘内侧朝边缘走（与点击同一条 move_hero_to 路径），随后补一次越界点击空操作。
func CaseOutward(siteLabel: String, site: Dictionary, edgeCell: Vector2i) -> void:
	var _inward: Vector2i = site["inward"]
	var _start := Vector2i(-1, -1)
	for _rawSteps in [5, 8, 12]:
		var _offset := _inward * int(_rawSteps)
		var _candidate := NearestOpen(edgeCell + _offset, OPEN_SEARCH_RADIUS)
		if _candidate.x >= 0 and _candidate != edgeCell:
			_start = _candidate
			break
	if _start.x < 0:
		skip += 1
		print("CE outward_%s SKIP start_not_found edge=%s" % [siteLabel, str(edgeCell)])
		return
	view.get("InputView").call("TeleportHero", _start)
	await Settle(0.2)
	var _state := {"done": false}
	var _driver := func(s: Dictionary) -> void:
		if bool(s.get("done", false)):
			return
		s["done"] = true
		view.call("MoveHeroTo", edgeCell)
	await RunCase("outward_" + siteLabel, SAMPLE_SECONDS, _driver, _state)
	var _hero: Vector2i = view.get("HeroView").get("HeroCell")
	var _arrived := _hero == edgeCell
	var _before := _hero
	view.call("MoveHeroTo", Vector2i(-1, _before.y))
	view.call("MoveHeroTo", Vector2i(mapW, _before.y))
	await Settle(0.2)
	var _after: Vector2i = view.get("HeroView").get("HeroCell")
	print("CE outward_%s arrived=%s start=%s hero=%s oob_click_delta=%s" % [
		siteLabel, str(_arrived), str(_start), str(_hero), str(_after - _before)])


## 沿边逐格横走：一次只点下一格，停稳立刻再点，复现连续点走的节拍。
func CaseAlong(siteLabel: String, site: Dictionary, edgeCell: Vector2i) -> void:
	var _along: Vector2i = site["along"]
	var _target := NearestOpen(edgeCell + _along * 6, OPEN_SEARCH_RADIUS)
	if _target.x < 0 or _target == edgeCell:
		skip += 1
		print("CE along_%s SKIP end_not_found" % siteLabel)
		return
	var _path: Array = []
	_path.assign(grid.get_id_path(edgeCell, _target))
	if _path.size() < 2:
		skip += 1
		print("CE along_%s SKIP disconnected a=%s b=%s" % [siteLabel, str(edgeCell), str(_target)])
		return
	view.get("InputView").call("TeleportHero", edgeCell)
	await Settle(0.2)
	var _state := {"index": 1, "path": _path, "idle": 0}
	var _driver := func(s: Dictionary) -> void:
		if bool(view.get("HeroView").get("moving")):
			s["idle"] = 0
			return
		# 停稳后至少留一帧让 _process 把镜头钳回去，且确认已经回到钳位框内，再点下一格；
		# 否则会盖住钳位帧、复现不出用户看到的抖动。
		var _idleFrames: int = int(s.get("idle", 0)) + 1
		s["idle"] = _idleFrames
		if _idleFrames < 3:
			return
		if not InsideBounds(mapRoot.position):
			s["idle"] = 0
			return
		var _cells: Array = s["path"]
		var _index: int = int(s["index"])
		if _index >= _cells.size():
			return
		var _nextCell: Vector2i = _cells[_index]
		s["index"] = _index + 1
		s["idle"] = 0
		view.call("MoveHeroTo", _nextCell)
	await RunCase("along_" + siteLabel, SAMPLE_SECONDS, _driver, _state)
	print("CE along_%s cells=%d end=%s" % [siteLabel, _path.size(), str(_target)])


# ------------------------------------------------------------------ 地图尺寸档

func CaseSizes() -> void:
	var _realSize: Vector2 = view.get("loader").get("MapSize")
	var _view: Vector2 = mapClip.size
	var _variants: Array = [
		{"name": "nearExact", "size": _view / ZOOM},
		{"name": "nearEps", "size": _view / ZOOM + Vector2(0.02, 0.02)},
		{"name": "axisYSmall", "size": Vector2(_realSize.x, 600.0)},
		{"name": "squeezeBoth", "size": Vector2(64000.0, 11000.0)},
	]
	var _sites: Array = [
		{"name": "eastLand", "cell": Vector2i(mapW - 1, 0),
			"inward": Vector2i(-1, 1), "along": Vector2i(0, 1)},
		{"name": "northMid", "cell": Vector2i(mapW / 2, 0),
			"inward": Vector2i(-1, 1), "along": Vector2i(-1, 0)},
	]
	for _rawSite in _sites:
		var _site: Dictionary = _rawSite
		var _siteLabel := str(_site["name"])
		var _targetCell: Vector2i = _site["cell"]
		var _cell := NearestOpen(_targetCell, OPEN_SEARCH_RADIUS)
		if _cell.x < 0:
			skip += 1
			print("CE size_%s SKIP" % _siteLabel)
			continue
		view.get("InputView").call("TeleportHero", _cell)
		await Settle(0.2)
		for _rawVariant in _variants:
			var _variant: Dictionary = _rawVariant
			var _variantSize: Vector2 = _variant["size"]
			var _label := "size_%s_%s" % [str(_variant["name"]), _siteLabel]
			view.get("loader").set("MapSize", _variantSize)
			view.get("InputView").call("ClampCamera")
			await Settle(0.05)
			print("CE %s cell=%s %s" % [_label, str(_cell), Pinned(_cell)])
			await RunCase(_label, SAMPLE_SECONDS, Callable())
		view.get("loader").set("MapSize", _realSize)
		view.get("InputView").call("ClampCamera")
		await Settle(0.05)

	# 双轴挤压 + 沿边逐格：用真实可走的东侧地块，制造“两轴同时被钳”的边角。
	view.get("loader").set("MapSize", Vector2(64000.0, 11000.0))
	view.get("InputView").call("ClampCamera")
	await Settle(0.05)
	var _eastSite: Dictionary = _sites[0]
	var _eastTarget: Vector2i = _eastSite["cell"]
	var _eastCell := NearestOpen(_eastTarget, OPEN_SEARCH_RADIUS)
	if _eastCell.x >= 0:
		await CaseAlong("squeezeEast", _eastSite, _eastCell)
	else:
		skip += 1
		print("CE squeeze_east SKIP")
	view.get("loader").set("MapSize", _realSize)
	view.get("InputView").call("ClampCamera")
	await Settle(0.05)


## 模拟窗口/HUD 改变 MapClip 尺寸：看相机是否只平移一次、还是逐帧来回。
func CaseResize() -> void:
	var _targetCell := Vector2i(mapW - 1, 0)
	var _cell := NearestOpen(_targetCell, OPEN_SEARCH_RADIUS)
	if _cell.x < 0 or viewControl == null:
		skip += 1
		print("CE resize SKIP")
		return
	view.get("InputView").call("TeleportHero", _cell)
	await Settle(0.25)
	var _original := viewControl.size
	var _state := {"done": false}
	var _driver := func(s: Dictionary) -> void:
		if bool(s.get("done", false)):
			return
		s["done"] = true
		viewControl.size = Vector2(1024.0, 640.0)
	await RunCase("resizeOnce", SAMPLE_SECONDS, _driver)
	viewControl.size = _original
	await Settle(0.4)


# ------------------------------------------------------------------ 逐帧记录

func RunCase(label: String, seconds: float, driver: Callable,
		initialState: Dictionary = {}) -> void:
	var _mapSize: Vector2 = view.get("loader").get("MapSize")
	var _bounds := ClampBounds(_mapSize, mapClip.size)
	var _lo: Vector2 = _bounds["lo"]
	var _hi: Vector2 = _bounds["hi"]
	var _pinned: Vector2 = _bounds["pinned"]
	var _start := Time.get_ticks_msec()
	var _duration := int(round(seconds * 1000.0))
	var _prev: Vector2 = mapRoot.position
	var _prevSize: Vector2 = mapClip.size
	var _lastSignX := 0
	var _lastSignY := 0
	var _accX := 0.0
	var _accY := 0.0
	var _flipsX: Array[int] = []
	var _flipsY: Array[int] = []
	var _frames := 0
	var _movingFrames := 0
	var _sizeChanges := 0
	var _maxDx := 0.0
	var _maxDy := 0.0
	var _jumps := 0
	var _overFrames := 0
	var _overMax := 0.0
	var _firstFlipAt := -1
	var _samples: Array = []
	# 驱动状态必须由调用方给的这一份：along_* 靠它带 path/index，内部新建会把路径丢掉、用例空跑。
	var _state: Dictionary = initialState
	while Time.get_ticks_msec() - _start < _duration:
		if driver.is_valid():
			driver.call(_state)
		await get_tree().process_frame
		var _now := Time.get_ticks_msec()
		var _pos: Vector2 = mapRoot.position
		var _delta := _pos - _prev
		_frames += 1
		if bool(view.get("HeroView").get("moving")):
			_movingFrames += 1
		var _sizeNow: Vector2 = mapClip.size
		if _sizeNow != _prevSize:
			_sizeChanges += 1
			_prevSize = _sizeNow
			_bounds = ClampBounds(_mapSize, _sizeNow)
			_lo = _bounds["lo"]
			_hi = _bounds["hi"]
			_pinned = _bounds["pinned"]
		_maxDx = maxf(_maxDx, absf(_delta.x))
		_maxDy = maxf(_maxDy, absf(_delta.y))
		if absf(_delta.x) > JUMP_PX or absf(_delta.y) > JUMP_PX:
			_jumps += 1
		if _pinned.x > 0.5:
			var _overX := maxf(_lo.x - _pos.x, _pos.x - _hi.x)
			if _overX > OVERSHOOT_EPS:
				_overFrames += 1
				_overMax = maxf(_overMax, _overX)
		if _pinned.y > 0.5:
			var _overY := maxf(_lo.y - _pos.y, _pos.y - _hi.y)
			if _overY > OVERSHOOT_EPS:
				_overFrames += 1
				_overMax = maxf(_overMax, _overY)
		_accX += _delta.x
		if absf(_accX) > DRIFT_EPS:
			var _signX: int = 1 if _accX > 0.0 else -1
			if _lastSignX != 0 and _signX != _lastSignX:
				_flipsX.append(_now)
				if _firstFlipAt < 0:
					_firstFlipAt = _now - _start
			_lastSignX = _signX
			_accX = 0.0
		_accY += _delta.y
		if absf(_accY) > DRIFT_EPS:
			var _signY: int = 1 if _accY > 0.0 else -1
			if _lastSignY != 0 and _signY != _lastSignY:
				_flipsY.append(_now)
				if _firstFlipAt < 0:
					_firstFlipAt = _now - _start
			_lastSignY = _signY
			_accY = 0.0
		if _samples.size() < SAMPLE_LIMIT:
			_samples.append(Vector3(float(_now - _start), _pos.x, _pos.y))
		_prev = _pos
	var _maxWindow := maxi(MaxInWindow(_flipsX), MaxInWindow(_flipsY))
	var _ok := _maxWindow < FLIP_FAIL_COUNT
	if _ok:
		passCount += 1
	else:
		fail += 1
		failLabels.append(label)
	print("CE %s %s frames=%d moving=%d flips_x=%d flips_y=%d max_flip_200ms=%d max_dx=%.2f max_dy=%.2f jumps=%d over_frames=%d over_max=%.2f size_changes=%d" % [
		label, "PASS" if _ok else "FAIL", _frames, _movingFrames,
		_flipsX.size(), _flipsY.size(), _maxWindow, _maxDx, _maxDy,
		_jumps, _overFrames, _overMax, _sizeChanges])
	if not _ok:
		PrintSamples(label, _samples, _firstFlipAt)


func MaxInWindow(times: Array[int]) -> int:
	var _best := 0
	var _head := 0
	for _i in times.size():
		while times[_i] - times[_head] > FLIP_WINDOW_MS:
			_head += 1
		_best = maxi(_best, _i - _head + 1)
	return _best


func PrintSamples(label: String, samples: Array, firstFlipAt: int) -> void:
	var _headParts: Array[String] = []
	for _i in mini(samples.size(), 36):
		var _sample: Vector3 = samples[_i]
		_headParts.append("%d:(%.1f,%.1f)" % [int(_sample.x), _sample.y, _sample.z])
	print("CE %s first_frames: %s" % [label, " ".join(PackedStringArray(_headParts))])
	if firstFlipAt < 0:
		return
	var _flipIndex := -1
	for _i in samples.size():
		var _sample2: Vector3 = samples[_i]
		if int(_sample2.x) >= firstFlipAt - 120:
			_flipIndex = _i
			break
	if _flipIndex < 0:
		return
	var _ctxParts: Array[String] = []
	for _i in range(maxi(0, _flipIndex - 3), mini(samples.size(), _flipIndex + 10)):
		var _sample3: Vector3 = samples[_i]
		_ctxParts.append("%d:(%.1f,%.1f)" % [int(_sample3.x), _sample3.y, _sample3.z])
	print("CE %s flip_context: %s" % [label, " ".join(PackedStringArray(_ctxParts))])


# ------------------------------------------------------------------ 小工具

func Open(cell: Vector2i) -> bool:
	if not WORLD_LOGIC.InBounds(cell, mapW, mapH):
		return false
	return not grid.is_point_solid(cell)


func NearestOpen(target: Vector2i, radius: int) -> Vector2i:
	var _best := Vector2i(-1, -1)
	var _bestD := 1 << 30
	for _dy in range(-radius, radius + 1):
		for _dx in range(-radius, radius + 1):
			var _cell := target + Vector2i(_dx, _dy)
			if not Open(_cell):
				continue
			var _d := absi(_dx) + absi(_dy)
			if _d < _bestD:
				_bestD = _d
				_best = _cell
	return _best


func ClampBounds(mapSize: Vector2, view: Vector2) -> Dictionary:
	var _scaled := mapSize * ZOOM
	var _lo := Vector2.ZERO
	var _hi := Vector2.ZERO
	var _pinned := Vector2.ZERO
	if _scaled.x <= view.x:
		_lo.x = (view.x - _scaled.x) * 0.5
		_hi.x = _lo.x
	else:
		_lo.x = view.x - _scaled.x
		_hi.x = 0.0
		_pinned.x = 1.0
	if _scaled.y <= view.y:
		_lo.y = (view.y - _scaled.y) * 0.5
		_hi.y = _lo.y
	else:
		_lo.y = view.y - _scaled.y
		_hi.y = 0.0
		_pinned.y = 1.0
	return {"lo": _lo, "hi": _hi, "pinned": _pinned}


## 当前 _map_size 下，这一格的镜头目标落在“跟随 / 居中 / 钳位”哪一档。
func Pinned(cell: Vector2i) -> String:
	var _view: Vector2 = mapClip.size
	var _mapSize: Vector2 = view.get("loader").get("MapSize")
	var _bounds := ClampBounds(_mapSize, _view)
	var _lo: Vector2 = _bounds["lo"]
	var _hi: Vector2 = _bounds["hi"]
	var _pinned: Vector2 = _bounds["pinned"]
	var _target := WORLD_LOGIC.CameraPos(cell, mapH, TILE, HERO_SIZE, ZOOM, _view)
	var _stateX := "follow"
	if _pinned.x <= 0.5:
		_stateX = "center"
	elif _target.x < _lo.x or _target.x > _hi.x:
		_stateX = "clamp"
	var _stateY := "follow"
	if _pinned.y <= 0.5:
		_stateY = "center"
	elif _target.y < _lo.y or _target.y > _hi.y:
		_stateY = "clamp"
	return "x=%s y=%s target=%s" % [_stateX, _stateY, str(_target)]


## 当前 map_root.position 是否已经落在钳位框内（钳位轴带 0.01px 容差）。
func InsideBounds(pos: Vector2) -> bool:
	var _view: Vector2 = mapClip.size
	var _mapSize: Vector2 = view.get("loader").get("MapSize")
	var _bounds := ClampBounds(_mapSize, _view)
	var _lo: Vector2 = _bounds["lo"]
	var _hi: Vector2 = _bounds["hi"]
	var _pinned: Vector2 = _bounds["pinned"]
	if _pinned.x > 0.5 and (pos.x < _lo.x - 0.01 or pos.x > _hi.x + 0.01):
		return false
	if _pinned.y > 0.5 and (pos.y < _lo.y - 0.01 or pos.y > _hi.y + 0.01):
		return false
	return true


func Settle(seconds: float) -> void:
	if seconds > 0.0:
		await get_tree().create_timer(seconds).timeout
