extends Node

## 鱼窝不变量探针（机械验证，不跑断言库）：
## 启动 Kernel → 加载 WorldView.tscn → 等 _loaded → 等真实秒数让 2 秒节流的重铺跑一拍，断言：
##   a) 镜头扫描框内存在“已探索 + 岸外水带”候选时，_fish_spots 非空（保底 3 窝机制）；
##   b) 每个窝格是 WATER，且到最近陆地（图内非水格）的切比雪夫距离在 2..4——
##      即鱼和岸之间隔 1~3 格水；贴岸浅水（距离 1）不许立窝。
##      自动窝可以落在未探索水面（被雾遮住，和树一致），这里不断言已探索；
##   c) 每窝鱼数 3..4；
##   d) 任意两窝欧氏距离 > 2（保底窝间距下限 2，自动窝自身要求 >3）；
##   e) 连续 3 秒稳定：窝格仍是水，鱼数不变，结尾复核离岸带不漂。
## 地图/水域导致前提不成立时打印 SKIP，不算 FAIL。
## 180 秒看门狗，结束时 quit。用法：
##   Godot --headless --path . res://tests/FishInvariantProbe.tscn

@warning_ignore("shadowed_global_identifier")
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
@warning_ignore("shadowed_global_identifier")
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")

const WORLD_SCENE := "res://Assets/Scene/World/WorldView.tscn"
const LOAD_DEADLINE_MS := 90000
const SETTLE_SECONDS := 3.5
const STABILITY_SECONDS := 3.0
const WATCHDOG_SECONDS := 180.0

## 需求口径（2026-12-01 用户定）：鱼只在离岸 1~3 格水的水带里跳。
## 到最近陆格的切比雪夫距离 = 水隔 + 1，所以许可距离是 2..4。
const FISH_SHORE_GAP_MIN := 1
const FISH_SHORE_GAP_MAX := 3
const SHORE_DIST_MIN := FISH_SHORE_GAP_MIN + 1
const SHORE_DIST_MAX := FISH_SHORE_GAP_MAX + 1
const FISH_PER_SPOT_MIN := 3
const FISH_PER_SPOT_MAX := 4
const SPOT_FLOOR := 2.0
const SHORE_UNREACHABLE := 99

var passCount := 0
var fail := 0
var skip := 0
var firstFail := ""
var finished := false


func _ready() -> void:
	ArmWatchdog()
	Run.call_deferred()


func Run() -> void:
	Kernel.Saves.SlotId = "bstreamFishProbe"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.MarkDirty()
	Kernel.Saves.Flush()
	var _bootOk: bool = await Kernel.Boot()
	Check(_bootOk, "kernelBoot")
	if not _bootOk:
		Finish()
		return

	var _packed := load(WORLD_SCENE) as PackedScene
	Check(_packed != null, "worldScene")
	if _packed == null:
		Finish()
		return
	var _host := Control.new()
	_host.size = Vector2(1280, 720)
	get_tree().root.add_child(_host)
	var _view: Node = _packed.instantiate()
	_host.add_child(_view)
	var _loadDeadline := Time.get_ticks_msec() + LOAD_DEADLINE_MS
	while not bool(_view.get("loaded")) and Time.get_ticks_msec() < _loadDeadline:
		await get_tree().process_frame
	var _loaded := bool(_view.get("loaded"))
	Check(_loaded, "worldLoaded")
	if not _loaded:
		Finish()
		return

	var _fish: Variant = _view.get("loader").get("fishLayer")
	var _fog: Variant = _view.get("_fogLayer")
	Check(_fish != null and is_instance_valid(_fish), "FishLayer")
	Check(_fog != null and is_instance_valid(_fog), "fogLayer")
	if _fish == null or not is_instance_valid(_fish):
		Finish()
		return
	if _fog == null or not is_instance_valid(_fog):
		Finish()
		return

	var _map: Dictionary = _view.get("loader").get("map")
	var _mapW := int(_view.get("loader").get("_mapW"))
	var _mapH := int(_view.get("loader").get("_mapH"))

	# 重铺节流是真实秒（FISH_SPOT_REBUILD=2.0）；无头帧率不可控，按秒等，不按帧等。
	await get_tree().create_timer(SETTLE_SECONDS).timeout

	var _spots: Array = _fish.call("Spots")
	var _cellsText: Array = []
	for _raw in _spots:
		var _spotCell: Vector2i = (_raw as Dictionary)["cell"]
		_cellsText.append("%s(离岸%d)" % [str(_spotCell),
			ShoreDistance(_map, _mapW, _mapH, _spotCell)])
	var _consts: Dictionary = (_fish.get_script() as GDScript).get_script_constant_map()
	print("PROBE fish state: rev=%s spots=%d cells=%s" % [
		str(_consts.get("BUILD_REV", "?")), _spots.size(), str(_cellsText)])

	var _candidates := ExpectedCandidates(_fish, _mapW, _mapH, _fog)
	print("PROBE candidates(已探索+岸外水带, 扫描框内)=%d" % _candidates.size())

	# a) 窝非空：有候选还空就是重铺/保底机制坏了；无候选是地图/水域前提问题，记 SKIP。
	if _candidates.is_empty():
		SkipCheck("aFishSpots", "当前视野没有 已探索+岸外水带 的候选（spots=%d）" % _spots.size())
	else:
		Check(not _spots.is_empty(), "aFishSpots",
			"候选 %d 个但 _fish_spots 为空" % _candidates.size())

	if _spots.is_empty():
		SkipCheck("bSpotCell", "没有鱼窝可检查")
		SkipCheck("cFishPerSpot", "没有鱼窝可检查")
		SkipCheck("dSpotSpacing", "没有鱼窝可检查")
	else:
		CheckSpots(_map, _mapW, _mapH, _spots)

	await CheckStability(_fish, _map, _mapW, _mapH)
	Finish()


## b/c/d：逐个窝格检查（水，离岸 2..4，鱼数 3..4）；失败只报第一条差异。
func CheckSpots(map: Dictionary, mapW: int, mapH: int, spots: Array) -> void:
	var _waterBad := ""
	var _shoreBad := ""
	var _countBad := ""
	var _fxBad := ""
	for _rawSpot in spots:
		var _spot: Dictionary = _rawSpot
		var _cell: Vector2i = _spot["cell"]
		if not WORLD_LOGIC.InBounds(_cell, mapW, mapH):
			if _waterBad.is_empty():
				_waterBad = "窝格出界 %s" % str(_cell)
			continue
		if _waterBad.is_empty() and WORLD_LOGIC.TerrainAt(map, _cell) != ADVENTURE_MODEL_DEFINE.WATER:
			_waterBad = "格=%s terrain=%d（应为 WATER=%d）" % [
				str(_cell), WORLD_LOGIC.TerrainAt(map, _cell), ADVENTURE_MODEL_DEFINE.WATER]
		var _shore := ShoreDistance(map, mapW, mapH, _cell)
		if _shoreBad.is_empty() and (_shore < SHORE_DIST_MIN or _shore > SHORE_DIST_MAX):
			_shoreBad = "格=%s 离岸=%d（允许 %d..%d：鱼和岸之间要隔 %d~%d 格水）" % [
				str(_cell), _shore, SHORE_DIST_MIN, SHORE_DIST_MAX,
				FISH_SHORE_GAP_MIN, FISH_SHORE_GAP_MAX]
		var _fishList: Array = _spot["fish"]
		if _countBad.is_empty() and (_fishList.size() < FISH_PER_SPOT_MIN or _fishList.size() > FISH_PER_SPOT_MAX):
			_countBad = "格=%s 鱼数=%d（允许 %d..%d）" % [
				str(_cell), _fishList.size(), FISH_PER_SPOT_MIN, FISH_PER_SPOT_MAX]
		if _fxBad.is_empty():
			for _rawFish in _fishList:
				var _entry: Dictionary = _rawFish
				var _fx: Variant = _entry.get("fx")
				if _fx == null or not is_instance_valid(_fx):
					_fxBad = "格=%s 有失效的鱼节点" % str(_cell)
					break
	Check(_waterBad.is_empty(), "bSpotWater", _waterBad)
	Check(_shoreBad.is_empty(), "bSpotShore", _shoreBad)
	Check(_countBad.is_empty(), "cFishPerSpot", _countBad)
	Check(_fxBad.is_empty(), "cFishNodes", _fxBad)

	# d) 任意两窝欧氏距离 > SPOT_FLOOR（产品判近用 Vector2.length() <= limit：自动窝 3，保底窝 2）。
	var _spacingBad := ""
	for _i in range(spots.size()):
		if not _spacingBad.is_empty():
			break
		var _a: Vector2i = (spots[_i] as Dictionary)["cell"]
		for _j in range(_i + 1, spots.size()):
			var _b: Vector2i = (spots[_j] as Dictionary)["cell"]
			var _euclid := Vector2(_a - _b).length()
			if _euclid <= SPOT_FLOOR:
				_spacingBad = "A=%s B=%s euclid=%.3f（要求 >%.0f）" % [
					str(_a), str(_b), _euclid, SPOT_FLOOR]
				break
	Check(_spacingBad.is_empty(), "dSpotSpacing", _spacingBad)


## e) 3 秒稳定性：每帧查窝格仍在水，鱼数仍 3..4；结束时全量复核离岸带。
func CheckStability(fish: Variant, map: Dictionary, mapW: int, mapH: int) -> void:
	var _start := Time.get_ticks_msec()
	var _frames := 0
	var _problems: Array = []
	while Time.get_ticks_msec() - _start < int(STABILITY_SECONDS * 1000.0):
		await get_tree().process_frame
		_frames += 1
		if not is_instance_valid(fish):
			_problems.append("fish_layer 在 3 秒内失效")
			break
		var _spots: Array = fish.call("Spots")
		for _rawSpot in _spots:
			var _spot: Dictionary = _rawSpot
			var _cell: Vector2i = _spot["cell"]
			var _inMap := WORLD_LOGIC.InBounds(_cell, mapW, mapH)
			if _inMap and WORLD_LOGIC.TerrainAt(map, _cell) != ADVENTURE_MODEL_DEFINE.WATER:
				_problems.append("格=%s 在 3 秒内不再是水" % str(_cell))
				break
			var _fishCount := (_spot["fish"] as Array).size()
			if _fishCount < FISH_PER_SPOT_MIN or _fishCount > FISH_PER_SPOT_MAX:
				_problems.append("格=%s 鱼数变成 %d" % [str(_cell), _fishCount])
				break
		if not _problems.is_empty():
			break
	if _problems.is_empty():
		# 结尾复核：3 秒后的窝格仍在 2..4 的岸外水带里。
		var _spots: Array = fish.call("Spots")
		for _rawSpot in _spots:
			var _cell: Vector2i = (_rawSpot as Dictionary)["cell"]
			var _shore := ShoreDistance(map, mapW, mapH, _cell)
			if _shore < SHORE_DIST_MIN or _shore > SHORE_DIST_MAX:
				_problems.append("格=%s 结尾复核离岸=%d（要求 %d..%d）" % [
					str(_cell), _shore, SHORE_DIST_MIN, SHORE_DIST_MAX])
				break
	Check(_problems.is_empty(), "eStability3s", "" if _problems.is_empty() else str(_problems[0]))
	print("PROBE note: 引擎 SCRIPT ERROR 无法在进程内捕获，e 项以 %d 帧状态稳定代替（%.0f 秒窗口）" % [
		_frames, STABILITY_SECONDS])


## 该格到最近非水格（只算图内）的切比雪夫距离；SHORE_DIST_MAX+1 内找不到返回 SHORE_UNREACHABLE。
func ShoreDistance(map: Dictionary, mapW: int, mapH: int, cell: Vector2i) -> int:
	for _radius in range(1, SHORE_DIST_MAX + 2):
		for _dy in range(-_radius, _radius + 1):
			for _dx in range(-_radius, _radius + 1):
				if maxi(absi(_dx), absi(_dy)) != _radius:
					continue
				var _probe := cell + Vector2i(_dx, _dy)
				if not WORLD_LOGIC.InBounds(_probe, mapW, mapH):
					continue
				if WORLD_LOGIC.TerrainAt(map, _probe) != ADVENTURE_MODEL_DEFINE.WATER:
					return _radius
	return SHORE_UNREACHABLE


## 复算候选集（只用于判断“空窝”是 FAIL 还是 SKIP，不参与 b/c/d 判定）：
## 与 _refresh_fish_spots 同口径——镜头中心 ± (_screen_cell_radius()+2) 的方格内，
## 已探索 + is_open_water + 不在摘除黑名单。
func ExpectedCandidates(fish: Variant, mapW: int, mapH: int, fog: Variant) -> Array:
	var _out: Array = []
	var _center: Vector2i = fish.call("CameraCenterCell")
	if _center.x < 0:
		return _out
	var _radius := int(fish.call("ScreenCellRadius")) + 2
	var _banned: Dictionary = fish.get("spotBanned")
	for _y in range(_center.y - _radius, _center.y + _radius + 1):
		for _x in range(_center.x - _radius, _center.x + _radius + 1):
			var _cell := Vector2i(_x, _y)
			if not WORLD_LOGIC.InBounds(_cell, mapW, mapH):
				continue
			if _banned.has(_cell):
				continue
			if not bool(fog.call("IsExplored", _cell)):
				continue
			if not bool(fish.call("IsOpenWater", _cell)):
				continue
			_out.append(_cell)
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


func SkipCheck(label: String, reason: String) -> void:
	skip += 1
	print("PROBE %s SKIP: %s" % [label, reason])


func ArmWatchdog() -> void:
	var _timer := get_tree().create_timer(WATCHDOG_SECONDS)
	_timer.timeout.connect(OnWatchdog)


func OnWatchdog() -> void:
	if finished:
		return
	print("PROBE watchdog FAIL: %.0f 秒未结束（世界加载/鱼窝重铺卡住）" % WATCHDOG_SECONDS)
	fail += 1
	Finish()


func Finish() -> void:
	if finished:
		return
	finished = true
	if not firstFail.is_empty():
		print("PROBE first_fail: " + firstFail)
	if skip > 0:
		print("PROBE skipped: %d" % skip)
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
