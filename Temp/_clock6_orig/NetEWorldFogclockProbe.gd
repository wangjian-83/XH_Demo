extends Node

## E2-S3 探针：WorldSim 接管 雾/时钟/世界事件排班 后的语义、往返与确定性。
## 覆盖：fog 揭示逐格/位图往返、clock 推进/暂停/日切/导出导入、排班同 seed 序列相等、
## 灾落点确定性、视图不再写 _explored/clock、sim 三件源码禁词。
## 不跑世界场景、不 boot Kernel；写好不跑，由主会话统一执行。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/sim/_netE_world_fogclock_probe.tscn

const SIM_SCRIPT = preload("res://Assets/Scripts/Adventure/sim/WorldSim.gd")
const MODEL = preload("res://Assets/Scripts/Adventure/sim/WorldSimModelDefine.gd")
const PROTOCOL = preload("res://Assets/Scripts/Core/authority/AuthorityModel.gd")
const WORLD_LOGIC = preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
const ADVENTURE_MODEL_DEFINE = preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
const RUN_SNAPSHOT = preload("res://Assets/Scripts/Adventure/RunSnapshot.gd")
const FOG_LAYER = preload("res://Assets/Scripts/Adventure/FogMinimapLayer.gd")
const RUNTIME_SCRIPT = preload("res://Assets/Scripts/Adventure/WorldEventRuntime.gd")
const CLOCK_SCRIPT = preload("res://Assets/Scripts/Clock/ClockService.gd")

const RUN_SEED := 20261119
const MAP_W := 32
const MAP_H := 32
const SIM_FILES := [
	"res://Assets/Scripts/Adventure/sim/WorldSim.gd",
	"res://Assets/Scripts/Adventure/sim/WorldSimModelDefine.gd",
	"res://Assets/Scripts/Adventure/sim/WorldSimCodec.gd",
	"res://Assets/Scripts/Adventure/WorldEventRuntime.gd",
]
const FORBIDDEN_TOKENS := [
	"Kernel.", "DataMgr.", "QuestMgr.", "AIMgr.", "ClockMgr.", "UIMgr.", "PoolMgr.",
	"Input.", "OS.", "get_tree()", "Node", "add_child",
	"randi(", "randf(", "randomize(",
]
const VIEW_PATH := "res://Assets/Scripts/Adventure/WorldView.gd"

var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	TestStaticGuard()
	TestViewOwnershipGuard()
	TestFogReveal()
	TestFogSnapshotRoundtrip()
	TestClockSemantics()
	TestClockSnapshotRoundtrip()
	TestScheduleDeterminism()
	TestDisasterCellDeterminism()
	print("[NETE_WORLD_FOGCLOCK] RESULT pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)


## ---- 用例 1：sim / runtime 源码禁词 ----

func TestStaticGuard() -> void:
	for _path in SIM_FILES:
		var _file := FileAccess.open(_path, FileAccess.READ)
		var _src := ""
		if _file != null:
			_src = _file.get_as_text()
			_file.close()
		Check(not _src.is_empty(), "能读取 " + str(_path))
		var _offenders: Array = []
		for _token in FORBIDDEN_TOKENS:
			if _src.contains(str(_token)):
				_offenders.append(_token)
		Check(_offenders.is_empty(), "%s 无禁词（命中：%s）" % [str(_path).get_file(), str(_offenders)])


## ---- 用例 2：视图夺权守卫（不再写探索表/时钟状态，只经 sim） ----

func TestViewOwnershipGuard() -> void:
	var _file := FileAccess.open(VIEW_PATH, FileAccess.READ)
	var _src := ""
	if _file != null:
		_src = _file.get_as_text()
		_file.close()
	Check(not _src.is_empty(), "能读取 world_view.gd")
	for _direct in ["_fog_layer._explored", "_fog_layer._explored[", "_explored["]:
		Check(not _src.contains(str(_direct)), "视图无 %s 直写" % str(_direct))
	for _banned in ["_clock.totalSeconds", "_clock.gameDays", "_clock.clockRunning",
			"_clock._minute", "_clock._sync_real_time"]:
		Check(not _src.contains(str(_banned)), "视图无 %s 直写" % str(_banned))
	Check(not _src.contains("WorldEventRuntime.new("), "视图不再自建排班 Node")
	for _delegated in ["_sim.Tick(", "_sim.SetupWorldEvents(", "_fog_layer.BindSim(",
			"_clock.BindSim("]:
		Check(_src.contains(str(_delegated)), "视图经 %s 委托" % str(_delegated))


## ---- 用例 3：雾揭示逐格/圆口径/事件 ----

func TestFogReveal() -> void:
	var _sim: Variant = MakeSim(RUN_SEED)
	var _events: Array = CollectEvents(_sim)
	Check(_sim.Explored().is_empty(), "开局探索表为空")
	var _startBox: Array = _sim.RevealStart(Vector2i(8, 8))
	Check(_startBox.size() == 61, "开局 4 格圆 = 61 格（实际 %d）" % _startBox.size())
	Check(_sim.IsExplored(Vector2i(8, 8)) and _sim.IsExplored(Vector2i(5, 5)),
		"开局圆内格已探索")
	Check(not _sim.IsExplored(Vector2i(0, 0)), "圆外格未探索")
	Check(HasEventKind(_events, MODEL.WEVT_FOG_REVEALED), "reveal_start 发 fog_revealed")
	var _before: int = _sim.Explored().size()
	_events.clear()
	var _again: Array = _sim.RevealStart(Vector2i(8, 8))
	Check(_again.is_empty() and _sim.Explored().size() == _before, "重复揭同一圈无新格")
	Check(_events.is_empty(), "无新格不发事件")
	_events.clear()
	var _exploredBefore: Dictionary = _sim.Explored().duplicate()
	var _expected := WORLD_LOGIC.RevealCells(Vector2i(16, 16), _sim.RevealRadius(),
		_exploredBefore, MAP_W, MAP_H, Vector2(176.0, 88.0))
	var _step: Array = _sim.RevealAround(Vector2i(16, 16), _sim.RevealRadius(), true)
	Check(_step.size() == _expected.size(),
		"reveal_around 与 WorldLogic 圆口径相等（%d vs %d）" % [_step.size(), _expected.size()])
	for _raw in _expected:
		if not _sim.IsExplored(_raw):
			Check(false, "圆内格 %s 未落表" % str(_raw))
			return
	Check(true, "reveal 逐格落表")
	var _evCells: Array = []
	for _raw in _events:
		if _raw is Dictionary and str((_raw as Dictionary).get("kind", "")) == MODEL.WEVT_FOG_REVEALED:
			_evCells = (_raw as Dictionary).get("cells", [])
	Check(_evCells.size() == _step.size(), "事件携带本批新格")
	_sim.SetRevealRadius(2.0)
	Check(_sim.RevealRadius() == 2, "set_reveal_radius 落账")
	var _smallExpected := WORLD_LOGIC.RevealCells(Vector2i(16, 16), 2,
		_sim.Explored(), MAP_W, MAP_H, Vector2(176.0, 88.0))
	var _small: Array = _sim.RevealAround(Vector2i(16, 16), _sim.RevealRadius(), false)
	Check(_small.size() == _smallExpected.size(),
		"半径 2 与 WorldLogic 圆口径相等（%d vs %d）" % [_small.size(), _smallExpected.size()])


## ---- 用例 4：雾位图走 B4 格式往返 + 迷雾件转接 sim ----

func TestFogSnapshotRoundtrip() -> void:
	var _sim: Variant = MakeSim(RUN_SEED)
	_sim.RevealStart(Vector2i(8, 8))
	_sim.RevealAround(Vector2i(20, 20), 5, false)
	var _explored: Dictionary = _sim.ExportExplored()
	Check(not _explored.is_empty(), "export_explored 非空")
	var _packed := RUN_SNAPSHOT.PackFog(_explored, MAP_W, MAP_H)
	Check(not _packed.is_empty(), "B4 pack_fog 非空")
	var _unpacked := RUN_SNAPSHOT.UnpackFog(_packed, MAP_W, MAP_H)
	Check(SameCells(_explored, _unpacked), "pack/unpack 逐格相等")
	var _simB: Variant = MakeSim(RUN_SEED)
	_simB.ImportExplored(_unpacked)
	Check(SameCells(_explored, _simB.ExportExplored()), "sim import/export 往返相等")
	var _fogState: Dictionary = _simB.GetState().get(PROTOCOL.STATE_FOG, {})
	Check(str(_fogState.get("bits", "")) == _packed, "状态文档 fog.bits 与 B4 位图同串")
	var _restored: Variant = SIM_SCRIPT.new()
	_restored.LoadCheckpoint(_simB.GetState())
	Check(SameCells(_explored, _restored.ExportExplored()), "load_checkpoint 后探索表原样")
	# 迷雾件转接：bind_sim 后 export/import 都读写 sim 的表
	var _fog = FOG_LAYER.new()
	_fog.BindSim(_sim)
	_fog.ConfigureFog(MAP_W, MAP_H)
	Check(_fog.ExportExplored().is_empty(), "bind_sim + configure_fog 后 sim 表清空")
	_fog.ImportExplored(_unpacked)
	Check(SameCells(_explored, _sim.ExportExplored()), "迷雾件 import 写进 sim")
	Check(SameCells(_explored, _fog.ExportExplored()), "迷雾件 export 读 sim")
	var _img: Image = _fog.get("fogImage")
	Check(_img != null and _img.get_pixel(8, 8).a > 0.5, "迷雾纹理按 sim 表重画")
	_fog.BindSim(null)
	_fog.teardown()
	_fog.free()


## ---- 用例 5：时钟推进/暂停/日切/战斗暂停 ----

func TestClockSemantics() -> void:
	var _sim: Variant = MakeSim(RUN_SEED)
	Check(is_equal_approx(_sim.TimeHours(), 0.0) and _sim.DaysElapsed() == 0, "时钟初值 0 时 0 天")
	var _events: Array = CollectEvents(_sim)
	_sim.Tick(60.0)
	var _clock: Dictionary = _sim.GetState().get(PROTOCOL.STATE_CLOCK, {})
	Check(absf(float(_clock.get("seconds", 0.0)) - 60.0) < 0.001, "60 秒后 clock.seconds")
	Check(is_equal_approx(_sim.TimeHours(), 60.0 / 15.0), "time_hours = 秒/15（4+2 分钟昼夜）")
	Check(HasEventKind(_events, MODEL.WEVT_CLOCK_MINUTE_CHANGED), "首分钟发 clock_minute_changed")
	Check(_sim.GameMinute() == 240, "game_minute = 240（60 现实秒 = 4 游戏小时）")
	_events.clear()
	_sim.Tick(300.0)
	Check(_sim.DaysElapsed() == 1, "跨 6 分钟日切 → days = 1")
	Check(absf(float(_sim.GetState().get(PROTOCOL.STATE_CLOCK, {}).get("seconds", 1.0))) < 0.001,
		"日切后秒数回卷")
	Check(HasEventKind(_events, MODEL.WEVT_CLOCK_DAY_CHANGED), "日切发 clock_day_changed")
	_sim.SetBattlePaused(true)
	var _frozen := float(_sim.GetState().get(PROTOCOL.STATE_CLOCK, {}).get("seconds", 0.0))
	_sim.Tick(120.0)
	Check(absf(float(_sim.GetState().get(PROTOCOL.STATE_CLOCK, {}).get("seconds", 9.0)) - _frozen) < 0.001,
		"战斗暂停时时钟不走")
	_sim.SetBattlePaused(false)
	_events.clear()
	_sim.StopClock()
	Check(not _sim.ClockRunning(), "stop_clock 停表")
	Check(HasEventKind(_events, MODEL.WEVT_CLOCK_RUNNING_CHANGED), "停表发 clock_running_changed")
	_sim.Tick(120.0)
	Check(absf(float(_sim.GetState().get(PROTOCOL.STATE_CLOCK, {}).get("seconds", 9.0)) - _frozen) < 0.001,
		"停表时时钟不走")
	_events.clear()
	_sim.StartClock(6.0)
	Check(_sim.ClockRunning(), "start_clock 开表")
	Check(HasEventKind(_events, MODEL.WEVT_CLOCK_RUNNING_CHANGED), "开表发 clock_running_changed")
	Check(absf(_sim.TimeHours() - 6.0) < 0.001, "首次开表按系统 6 点起表")
	_sim.StopClock()
	_sim.StartClock(12.0)
	Check(absf(_sim.TimeHours() - 6.0) < 0.001, "二次开表不覆盖已初始化时间")


## ---- 用例 6：时钟导出导入 + 显示壳转接 ----

func TestClockSnapshotRoundtrip() -> void:
	var _sim: Variant = MakeSim(RUN_SEED)
	_sim.Tick(12345.5)
	var _stateOut: Dictionary = _sim.ExportClockState()
	Check(absf(float(_stateOut.get("totalSeconds", 0.0)) - 12345.5) < 0.001, "export total_seconds")
	Check(int(_stateOut.get("days", -1)) == _sim.DaysElapsed(), "export days 与读数一致")
	var _simB: Variant = MakeSim(RUN_SEED)
	_simB.ImportClockState({"totalSeconds": 12345.5, "days": int(_stateOut["days"])})
	Check(absf(_simB.TimeHours() - _sim.TimeHours()) < 0.001, "import 后 time_hours 对齐")
	Check(_simB.DaysElapsed() == _sim.DaysElapsed(), "import 后 days 对齐")
	_simB.StartClock(9.0)
	Check(absf(_simB.TimeHours() - _sim.TimeHours()) < 0.001, "import 后 start_clock 不覆盖")
	var _clock: Node = CLOCK_SCRIPT.new()
	add_child(_clock)
	_clock.SetDayNight(4.0, 2.0)
	_clock.BindSim(_simB)
	_clock.ImportState({"startDateUnix": 86400, "totalSeconds": 12345.5,
		"days": int(_stateOut["days"])})
	var _shellOut: Dictionary = _clock.ExportState()
	Check(absf(float(_shellOut.get("totalSeconds", 0.0)) - 12345.5) < 0.001, "显示壳 export 读 sim")
	Check(int(_shellOut.get("startDateUnix", 0)) == 86400, "显示壳保留日历基准")
	Check(absf(_clock.TimeHours() - _simB.TimeHours()) < 0.001, "显示壳 time_hours 读 sim")
	Check(_clock.IsRunning() == _simB.ClockRunning(), "显示壳 is_running 读 sim")
	var _nextSim: Variant = MakeSim(RUN_SEED)
	_clock.UnbindSim()
	_clock.BindSim(_nextSim)
	Check(absf(_nextSim.TimeHours() - _simB.TimeHours()) < 0.001,
		"换世界实例后时间原样续走（跨场景携带）")
	_clock.UnbindSim()
	_clock.queue_free()


## ---- 用例 7：同 seed 排班序列相等（100 游戏小时） ----

func TestScheduleDeterminism() -> void:
	var _config := EventConfig("random", RUN_SEED)
	var _runA := ScheduleTrace(_config, 100.0, true)
	var _runB := ScheduleTrace(_config, 100.0, true)
	Check(Canon(_runA["timeline"]) == Canon(_runB["timeline"]),
		"同 seed 排班序列相等（%d 条）" % (_runA["timeline"] as Array).size())
	Check((_runA["timeline"] as Array).size() > 0, "随机模式 100 小时内有事件")
	var _runC := ScheduleTrace(EventConfig("random", RUN_SEED + 7), 100.0, true)
	Check(Canon(_runA["timeline"]) != Canon(_runC["timeline"]), "换 seed 排班序列不同")
	# 固定模式：时间轴按天，两条同 seed 必须完全一致
	var _fixedCfg := EventConfig("fixed", RUN_SEED)
	var _fixedA := ScheduleTrace(_fixedCfg, 24.0 * 9.0, false)
	var _fixedB := ScheduleTrace(_fixedCfg, 24.0 * 9.0, false)
	Check(Canon(_fixedA["timeline"]) == Canon(_fixedB["timeline"]),
		"固定模式同 seed 时间轴一致（%d 条）" % (_fixedA["timeline"] as Array).size())
	Check((_fixedA["timeline"] as Array).size() > 0, "固定模式时间轴有事件")
	# 天气排班进入 active_weather（雾带浓度）
	var _fogSeen := false
	for _raw in _runA["timeline"]:
		if str((_raw as Dictionary).get("kind", "")) == "weather" \
				and str((_raw as Dictionary).get("weather", "")) == "fog":
			_fogSeen = true
	Check(_fogSeen, "随机天气池排出过雾")


## ---- 用例 8：灾落点确定性 ----

func TestDisasterCellDeterminism() -> void:
	var _simA: Variant = MakeSim(RUN_SEED)
	var _simB: Variant = MakeSim(RUN_SEED)
	var _cellsA: Array = []
	var _cellsB: Array = []
	for _i in range(20):
		var _rngA := RandomNumberGenerator.new()
		_rngA.seed = RUN_SEED + _i
		var _rngB := RandomNumberGenerator.new()
		_rngB.seed = RUN_SEED + _i
		_cellsA.append(_simA.get("_env").call("PickWeatherCell", _rngA))
		_cellsB.append(_simB.get("_env").call("PickWeatherCell", _rngB))
	Check(Canon(_cellsA) == Canon(_cellsB), "天气落点同 seed 相等")
	var _kindRngA := RandomNumberGenerator.new()
	_kindRngA.seed = RUN_SEED
	var _kindRngB := RandomNumberGenerator.new()
	_kindRngB.seed = RUN_SEED
	var _disasterA: Array = []
	var _disasterB: Array = []
	for _i in range(12):
		_disasterA.append(_simA.get("_env").call("PickDisasterCell", _kindRngA, "quake"))
		_disasterB.append(_simB.get("_env").call("PickDisasterCell", _kindRngB, "quake"))
	Check(Canon(_disasterA) == Canon(_disasterB), "灾落点同 seed 相等")
	var _valid := true
	for _raw in _disasterA:
		var _cell: Vector2i = _raw
		if _cell.x >= 0 and WORLD_LOGIC.TerrainAt(_simA.WorldMap(), _cell) == ADVENTURE_MODEL_DEFINE.WATER:
			_valid = false
	Check(_valid, "灾落点不落在水面")


## ---- 装配 ----

func MakeSim(seed: int) -> Variant:
	var _map := TinyMap()
	var _sim: Variant = SIM_SCRIPT.new()
	_sim.Setup(Config(seed, _map), {"tile": Vector2(176.0, 88.0)})
	_sim.AttachWorld(_map, MAP_W, MAP_H)
	return _sim


func Config(seed: int, map: Dictionary) -> Dictionary:
	return {
		"seed": seed,
		"runId": "runProbe",
		"authority": PROTOCOL.AUTH_LOCAL,
		"HeroCell": [8, 8],
		"dayMinutes": 4,
		"nightMinutes": 2,
		"map": map,
	}


## 32×32 平地：对角留一条水带（供"灾落点避水"断言），其余全草。
func TinyMap() -> Dictionary:
	var _tiles: Array = []
	for _y in range(MAP_H):
		var _row: Array = []
		for _x in range(MAP_W):
			_row.append(ADVENTURE_MODEL_DEFINE.WATER if _x == _y else ADVENTURE_MODEL_DEFINE.GRASS)
		_tiles.append(_row)
	return {
		"width": MAP_W, "height": MAP_H, "tiles": _tiles,
		"starts": [{"owner": "blue", "hero": {"x": 8, "y": 8}}],
		"objects": [],
	}


## 世界事件配置：随机模式给足池子（天灾三种 + 天气若干），固定模式给一条时间轴。
func EventConfig(mode: String, seed: int) -> Dictionary:
	if mode == "fixed":
		return {
			"mode": "fixed",
			"seed": seed,
			"disaster": {
				"pool": ["quake"],
				"timeline": [
					{"day": 1, "kinds": ["quake"]},
					{"day": 3, "kinds": ["volcano"]},
					{"day": 7, "kinds": ["typhoon"]},
				],
			},
			"weatherSets": [{
				"name": "probeSet", "mode": "repeat", "repeatDays": 2,
				"durationHours": 2.0, "radius": 30, "members": ["lightRain"],
			}],
		}
	return {
		"mode": mode,
		"seed": seed,
		"randomParams": {
			"disasterPool": ["quake", "volcano", "typhoon"],
			"weatherPool": ["lightRain", "moderateRain", "fog", "cloud"],
		},
	}


## 排班轨迹：独立 Runtime 实例 + 固定种子，tick 到 target_hours，收事件文本与天气落地。
## use_rng = true 时用固定 seed 的 RandomNumberGenerator 当骰子（模拟 sim 的 events 流）。
func ScheduleTrace(config: Dictionary, targetHours: float, useRng: bool) -> Dictionary:
	var _runtime = RUNTIME_SCRIPT.new()
	var _rng := RandomNumberGenerator.new()
	_rng.seed = int(config.get("seed", 1))
	var _timeline: Array = []
	var _pickWeather: Callable = func(r: RandomNumberGenerator) -> Vector2i:
		return Vector2i(r.randi_range(1, MAP_W - 2), r.randi_range(1, MAP_H - 2))
	var _pickDisaster: Callable = func(r: RandomNumberGenerator, _kind: String) -> Vector2i:
		return Vector2i(r.randi_range(1, MAP_W - 2), r.randi_range(1, MAP_H - 2))
	var _trigger: Callable = func(kind: StringName, cell: Vector2i, radius: int, dur: float) -> void:
		_timeline.append({"kind": "disaster", "disaster": str(kind), "cell": [cell.x, cell.y],
			"radius": radius, "duration": dur})
	var _hourSecondsPort: Callable = func() -> float:
		return 15.0
	_runtime.WorldEvent.connect(func(text: String) -> void:
		_timeline.append({"kind": "text", "text": text}))
	var _ports := {
		"pickWeather": _pickWeather,
		"pickDisaster": _pickDisaster,
		"TriggerDisaster": _trigger,
		"HourSeconds": _hourSecondsPort,
	}
	if useRng:
		_ports["rng"] = _rng
	_runtime.Setup(config, _ports)
	var _hours := 0.0
	while _hours < targetHours:
		_hours += 1.0
		_runtime.Tick(_hours)
		for _raw in _runtime.ActiveWeather():
			_timeline.append({"kind": "weather", "weather": str((_raw as Dictionary).get("kind", "")),
				"cell": [int((_raw as Dictionary)["cell"].x), int((_raw as Dictionary)["cell"].y)]})
	return {"timeline": _timeline, "runtime": _runtime}


## ---- 工具 ----

func CollectEvents(sim: Variant) -> Array:
	var _out: Array = []
	sim.EventsOut.connect(func(events: Array) -> void: _out.append_array(events))
	return _out


func HasEventKind(events: Array, kind: String) -> bool:
	for _raw in events:
		if _raw is Dictionary and str((_raw as Dictionary).get("kind", "")) == kind:
			return true
	return false


func SameCells(a: Dictionary, b: Dictionary) -> bool:
	if a.size() != b.size():
		return false
	for _key in a.keys():
		var _cell: Vector2i = _key
		if not b.has(_cell):
			return false
	return true


func Canon(value: Variant) -> String:
	return var_to_str(value)


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)
