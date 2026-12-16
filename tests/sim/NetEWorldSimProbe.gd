extends Node

## E2-S1 sim 探针：WorldSim 骨架/状态文档/命令错误码/时钟落账/同 seed 确定性 + 静态禁词守卫。
## 不跑世界场景，不 boot Kernel，不读存档；写好不跑，由主会话统一执行。
## 运行：Godot_v4.5.2-stable_win64_console.exe --headless --path . res://tests/sim/NetEWorldSimProbe.tscn

const SIM_SCRIPT = preload("res://Assets/Scripts/Adventure/sim/WorldSim.gd")
const MODEL = preload("res://Assets/Scripts/Adventure/sim/WorldSimModelDefine.gd")
const PROTOCOL = preload("res://Assets/Scripts/Core/authority/AuthorityModel.gd")
const WORLD_AUTHORITY_SCRIPT = preload("res://Assets/Scripts/Core/authority/WorldAuthority.gd")

const RUN_SEED := 20261119
const SIM_FILES := [
	"res://Assets/Scripts/Adventure/sim/WorldSim.gd",
	"res://Assets/Scripts/Adventure/sim/WorldSimModelDefine.gd",
	"res://Assets/Scripts/Adventure/sim/WorldSimCodec.gd",
]
const FORBIDDEN_TOKENS := [
	"Kernel.", "DataMgr.", "QuestMgr.", "AIMgr.", "ClockMgr.", "UIMgr.", "PoolMgr.",
	"Input.", "OS.", "get_tree()", "Node", "add_child",
	"randi(", "randf(", "randomize(",
]

var passCount := 0
var fail := 0


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	TestStaticGuard()
	TestUnloadedShape()
	TestStateDocument()
	TestFrameAndSnapshot()
	TestCommandErrors()
	TestMovementCommands()
	TestCheckpoint()
	TestTickEvents()
	TestDeterminism()
	print("[NETE_WORLD_SIM] RESULT pass=%d fail=%d" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)


## ---- 用例 1：静态禁词（sim 三源码不得出现全局管理器/场景树/全局随机） ----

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


## ---- 用例 2：未装配形状 + not_loaded ----

func TestUnloadedShape() -> void:
	var _sim: Variant = SIM_SCRIPT.new()
	Check(is_instance_of(_sim, WORLD_AUTHORITY_SCRIPT), "WorldSim 继承权威基类")
	Check(_sim.has_signal("EventsOut") and _sim.has_signal("StateChanged"), "继承 events_out / state_changed 信号")
	Check(str(_sim.AuthorityMode()) == str(PROTOCOL.AUTH_LOCAL), "未装配默认 local")
	Check((_sim.GetState() as Dictionary).is_empty(), "未装配 get_state 为空")
	Check((_sim.GetFrame() as Dictionary).is_empty(), "未装配 get_frame 为空")
	Check((_sim.Snapshot() as Dictionary).is_empty(), "未装配 snapshot 为空")
	Check((_sim.Tick(0.016) as Array).is_empty(), "未装配 tick 为空")
	var _applied: Dictionary = _sim.ApplyCommand({"kind": PROTOCOL.CMD_MOVE, "cell": [1, 1]})
	Check(not bool(_applied.get("ok", true)) and str(_applied.get("error", "")) == MODEL.ERR_NOT_LOADED, "未装配命令回 not_loaded")


## ---- 用例 3：状态文档骨架（plan §3.2） ----

func TestStateDocument() -> void:
	var _sim: Variant = MakeSim(RUN_SEED)
	var _st: Dictionary = _sim.GetState()
	var _expectedKeys := [
		MODEL.WKEY_V, MODEL.WKEY_RUN, MODEL.WKEY_CONFIG, MODEL.WKEY_MAP,
		PROTOCOL.STATE_CLOCK, PROTOCOL.STATE_HERO, MODEL.WKEY_PARTY, PROTOCOL.STATE_OBJECTS,
		MODEL.WKEY_NPCS, MODEL.WKEY_MONSTERS, PROTOCOL.STATE_FOG, MODEL.WKEY_RESOURCES,
		MODEL.WKEY_WEATHER, MODEL.WKEY_DISASTERS, MODEL.WKEY_WORLD_EVENTS,
		MODEL.WKEY_ENCOUNTER, MODEL.WKEY_FLAGS, MODEL.WKEY_RNG,
	]
	var _missing: Array = []
	for _key in _expectedKeys:
		if not _st.has(_key):
			_missing.append(_key)
	Check(_missing.is_empty(), "状态文档键齐全（缺：%s）" % str(_missing))
	Check(int(_st.get(MODEL.WKEY_V, 0)) == MODEL.STATE_VERSION, "v = 1")
	var _run: Dictionary = _st.get(MODEL.WKEY_RUN, {})
	Check(int(_run.get("seed", 0)) == RUN_SEED and str(_run.get("id", "")) == "runProbe", "run.id / run.seed 落账")
	Check(str(_run.get("authority", "")) == PROTOCOL.AUTH_LOCAL, "run.authority = local")
	var _conf: Dictionary = _st.get(MODEL.WKEY_CONFIG, {})
	Check(is_equal_approx(float(_conf.get("heroSpeedPx", 0.0)), 300.0), "config.hero_speed_px = 300")
	Check(int(_conf.get("revealEvery", 0)) == 3 and int(_conf.get("monsterBattleRounds", -1)) == 0, "config 其余规则默认值")
	Check(int(_conf.get("dayMinutes", 0)) == 4 and int(_conf.get("nightMinutes", 0)) == 2, "config 昼夜分钟随装配")
	var _map: Dictionary = _st.get(MODEL.WKEY_MAP, {})
	Check(int(_map.get("w", 0)) == 32 and int(_map.get("h", 0)) == 32, "map 32 x 32")
	Check(str(_map.get("tiles", "")) == "probe", "map.tiles 原样保留")
	var _clock: Dictionary = _st.get(PROTOCOL.STATE_CLOCK, {})
	Check(is_equal_approx(float(_clock.get("seconds", 1.0)), 0.0) and int(_clock.get("days", 1)) == 0, "clock 初值 0 秒 0 天")
	Check(bool(_clock.get("running", false)) and not bool(_clock.get("battlePaused", true)), "clock running / battle_paused 初值")
	var _hero: Dictionary = _st.get(PROTOCOL.STATE_HERO, {})
	Check((_hero.get("cell", []) as Array) == [4, 4], "hero.cell 出生格")
	Check(int(_hero.get("facing", 0)) == -1 and int(_hero.get("stunUntilMinute", -1)) == 0, "hero.facing / stun 初值")
	Check((_hero.get("path", [1]) as Array).is_empty(), "hero.path 为空")
	Check(int(_hero.get("pathI", -1)) == 0 and is_equal_approx(float(_hero.get("stepT", 1.0)), 0.0), "hero.path_i / step_t 初值")
	var _party: Dictionary = _st.get(MODEL.WKEY_PARTY, {})
	Check(str(_party.get("controlledId", "")) == "1" and (_party.get("members", {}) as Dictionary).is_empty(), "party 控制 1 号，成员空")
	var _fog: Dictionary = _st.get(PROTOCOL.STATE_FOG, {})
	Check(int(_fog.get("w", 0)) == 32 and int(_fog.get("h", 0)) == 32 and str(_fog.get("bits", "x")) == "", "fog 尺寸对齐，位图空")
	var _flags: Dictionary = _st.get(MODEL.WKEY_FLAGS, {})
	Check(not bool(_flags.get("battleActive", true)) and int(_flags.get("gridRev", -1)) == 0, "flags 初值")
	Check((_st.get(PROTOCOL.STATE_OBJECTS, [0]) as Array).is_empty(), "objects 空")
	Check((_st.get(MODEL.WKEY_NPCS, {}) as Dictionary).is_empty(), "npcs 空")
	Check((_st.get(MODEL.WKEY_MONSTERS, {}) as Dictionary).is_empty(), "monsters 空")
	Check((_st.get(MODEL.WKEY_DISASTERS, [0]) as Array).is_empty(), "disasters 空")
	Check((_st.get(MODEL.WKEY_RESOURCES, {}) as Dictionary).keys().size() == 3, "resources 三键骨架")
	Check((_st.get(MODEL.WKEY_WEATHER, {}) as Dictionary).has("entries"), "weather 骨架")
	Check((_st.get(MODEL.WKEY_ENCOUNTER, {}) as Dictionary).get("pendingMonsterId", "x") == "", "encounter 骨架")
	Check((_st.get(MODEL.WKEY_WORLD_EVENTS, {}) as Dictionary).has("timelineIndex"), "world_events 骨架")
	var _rng: Dictionary = _st.get(MODEL.WKEY_RNG, {})
	var _unique := {}
	for _stream in MODEL.RNG_STREAMS:
		Check(typeof(_rng.get(_stream, null)) == TYPE_INT, "rng.%s 是 int state" % str(_stream))
		_unique[int(_rng.get(_stream, 0))] = true
	Check(_unique.size() == 4, "四条 RNG 流初始 state 互不相同")
	var _copied: Dictionary = _sim.GetState()
	var _copiedHero: Dictionary = _copied.get(PROTOCOL.STATE_HERO, {})
	_copiedHero["cell"] = [30, 30]
	var _after: Dictionary = _sim.GetState()
	Check((_after.get(PROTOCOL.STATE_HERO, {}) as Dictionary).get("cell", []) == [4, 4], "get_state 返回深拷贝，外部改动不回写")
	var _fallbackCfg := Config(RUN_SEED)
	_fallbackCfg.erase("heroCell")
	var _fallback: Variant = SIM_SCRIPT.new()
	_fallback.Setup(_fallbackCfg, {})
	Check((_fallback.GetState().get(PROTOCOL.STATE_HERO, {}) as Dictionary).get("cell", []) == [4, 4], "缺 hero_cell 时用 map.starts 出生")


## ---- 用例 4：get_frame / snapshot 不改状态 ----

func TestFrameAndSnapshot() -> void:
	var _sim: Variant = MakeSim(RUN_SEED)
	var _before := Digest(_sim.GetState())
	var _frame: Dictionary = _sim.GetFrame()
	Check(_frame.has("rev") and _frame.has("clock") and _frame.has("hero"), "get_frame 三键齐全")
	Check((_frame.get("hero", {}) as Dictionary).get("cell", []) == [4, 4], "get_frame.hero.cell 对齐")
	Check(int(_frame.get("rev", -1)) == 0, "get_frame.rev = 0")
	_sim.GetFrame()
	Check(Digest(_sim.GetState()) == _before, "get_frame 不改状态")
	Check(Digest(_sim.Snapshot()) == Digest(_sim.GetState()), "snapshot = get_state")


## ---- 用例 5：命令错误码（固定集合） ----

func TestCommandErrors() -> void:
	var _sim: Variant = MakeSim(RUN_SEED)
	var _changed: Array = []
	_sim.StateChanged.connect(func(payload: Dictionary) -> void: _changed.append(payload))
	var _before := Digest(_sim.GetState())
	var _unknown: Dictionary = _sim.ApplyCommand({"kind": "warp"})
	Check(IsError(_unknown, MODEL.ERR_BAD_COMMAND), "未知 kind → bad_command")
	Check(_unknown.has("ok") and _unknown.has("error") and _unknown.has("code") and _unknown.has("data") and _unknown.has("rev"), "错误返回五键齐全")
	Check(int(_unknown.get("code", -1)) == MODEL.CodeOf(MODEL.ERR_BAD_COMMAND), "bad_command 数字码对齐")
	Check(IsError(_sim.ApplyCommand({}), MODEL.ERR_BAD_COMMAND), "空命令 → bad_command")
	Check(IsError(_sim.ApplyCommand({"kind": MODEL.WCMD_DIG, "cell": [4, 4]}), MODEL.ERR_NOT_IMPLEMENTED), "已知未实现 dig → not_implemented")
	Check(IsError(_sim.ApplyCommand({"kind": PROTOCOL.CMD_INTERACT, "targetId": "npc1"}), MODEL.ERR_NOT_IMPLEMENTED), "E1 interact → not_implemented")
	Check(IsError(_sim.ApplyCommand({"kind": PROTOCOL.CMD_MOVE}), MODEL.ERR_BAD_COMMAND), "move 缺 cell → bad_command")
	Check(IsError(_sim.ApplyCommand({"kind": PROTOCOL.CMD_MOVE, "cell": "3,4"}), MODEL.ERR_BAD_COMMAND), "move cell 字符串 → bad_command")
	Check(IsError(_sim.ApplyCommand({"kind": PROTOCOL.CMD_MOVE, "cell": [-1, 0]}), MODEL.ERR_OUT_OF_RANGE), "move 负格 → out_of_range")
	Check(IsError(_sim.ApplyCommand({"kind": PROTOCOL.CMD_MOVE, "cell": [32, 32]}), MODEL.ERR_OUT_OF_RANGE), "move 越界 → out_of_range")
	Check(IsError(_sim.ApplyCommand({"kind": PROTOCOL.CMD_MOVE, "cell": [10, 10]}), MODEL.ERR_BLOCKED), "move 封格 → blocked")
	Check(IsError(_sim.ApplyCommand({"kind": PROTOCOL.CMD_MOVE, "cell": [5, 5], "heroId": "2"}), MODEL.ERR_NOT_OWNER), "move 非控制英雄 → not_owner")
	Check(IsError(_sim.ApplyCommand({"kind": PROTOCOL.CMD_MOVE, "cell": [5, 5], "baseRev": 99}), MODEL.ERR_STALE_REV), "base_rev 过期 → stale_rev")
	for _err in [MODEL.ERR_BAD_COMMAND, MODEL.ERR_NOT_LOADED, MODEL.ERR_OUT_OF_RANGE, MODEL.ERR_BLOCKED,
			MODEL.ERR_NO_PATH, MODEL.ERR_NO_TARGET, MODEL.ERR_BUSY, MODEL.ERR_BATTLE_BUSY,
			MODEL.ERR_STALE_REV, MODEL.ERR_NOT_OWNER, MODEL.ERR_NOT_IMPLEMENTED]:
		Check(MODEL.CodeOf(str(_err)) > 0, "错误码 %s 有稳定数字" % str(_err))
	Check(_changed.is_empty(), "失败命令不发 state_changed")
	Check(Digest(_sim.GetState()) == _before, "失败命令不改状态")


## ---- 用例 6：move / hero_step / hero_teleport 落账 ----

func TestMovementCommands() -> void:
	var _sim: Variant = MakeSim(RUN_SEED)
	var _changed: Array = []
	_sim.StateChanged.connect(func(payload: Dictionary) -> void: _changed.append(payload))
	var _move: Dictionary = _sim.ApplyCommand({"kind": PROTOCOL.CMD_MOVE, "cell": [8, 9]})
	Check(bool(_move.get("ok", false)), "move 成功")
	var _data: Dictionary = _move.get("data", {})
	Check((_data.get("target", []) as Array) == [8, 9], "move data.target")
	var _path: Array = _data.get("path", [])
	Check(_path.size() == 9, "move 路径步数 = 曼哈顿距离 9")
	Check(not _path.is_empty() and (_path[0] as Array) == [5, 4] and (_path[_path.size() - 1] as Array) == [8, 9], "move 路径首尾格")
	var _stateAfterMove: Dictionary = _sim.GetState()
	var _heroAfterMove: Dictionary = _stateAfterMove.get(PROTOCOL.STATE_HERO, {})
	Check(_heroAfterMove.get("cell", []) == [4, 4], "move 不直接改 hero.cell")
	Check(Canon(_heroAfterMove.get("path", [])) == Canon(_path), "move 落账 hero.path")
	Check(int(_move.get("rev", -1)) == 1 and int((_stateAfterMove.get(MODEL.WKEY_FLAGS, {}) as Dictionary).get("gridRev", -1)) == 1, "move 后 rev = 1")
	var _firstKey := ""
	if not _changed.is_empty():
		var _firstKeys: Array = (_changed[0] as Dictionary).get("keys", [])
		if not _firstKeys.is_empty():
			_firstKey = str(_firstKeys[0])
	Check(_changed.size() == 1 and _firstKey == "hero", "move 发一次 state_changed(hero)")
	var _second: Dictionary = _sim.ApplyCommand({"kind": PROTOCOL.CMD_MOVE, "cell": [9, 9], "baseRev": 1})
	Check(bool(_second.get("ok", false)) and int(_second.get("rev", -1)) == 2, "带当前 base_rev 的 move 通过，rev = 2")
	var _step: Dictionary = _sim.ApplyCommand({"kind": MODEL.WCMD_HERO_STEP, "cell": [5, 4]})
	Check(bool(_step.get("ok", false)), "hero_step 成功")
	var _afterStep: Dictionary = _sim.GetState().get(PROTOCOL.STATE_HERO, {})
	Check(_afterStep.get("cell", []) == [5, 4] and (_afterStep.get("path", [1]) as Array).is_empty(), "hero_step 落格并清路径")
	Check(int(_step.get("rev", -1)) == 3, "hero_step 后 rev = 3")
	var _digestStep := Digest(_sim.GetState())
	var _repeated: Dictionary = _sim.ApplyCommand({"kind": MODEL.WCMD_HERO_STEP, "cell": [5, 4]})
	Check(bool(_repeated.get("ok", false)) and int(_repeated.get("rev", -1)) == 3, "重复 hero_step 幂等（rev 不变）")
	Check(Digest(_sim.GetState()) == _digestStep, "重复 hero_step 状态不变")
	Check(IsError(_sim.ApplyCommand({"kind": MODEL.WCMD_HERO_STEP, "cell": [10, 10]}), MODEL.ERR_BLOCKED), "hero_step 封格 → blocked")
	Check(IsError(_sim.ApplyCommand({"kind": MODEL.WCMD_HERO_STEP, "cell": [99, 99]}), MODEL.ERR_OUT_OF_RANGE), "hero_step 越界 → out_of_range")
	var _teleport: Dictionary = _sim.ApplyCommand({"kind": MODEL.WCMD_HERO_TELEPORT, "cell": [12, 12]})
	Check(bool(_teleport.get("ok", false)) and int(_teleport.get("rev", -1)) == 4, "hero_teleport 成功 rev = 4")
	Check((_sim.GetState().get(PROTOCOL.STATE_HERO, {}) as Dictionary).get("cell", []) == [12, 12], "hero_teleport 落格")
	var _digestTeleport := Digest(_sim.GetState())
	Check(IsError(_sim.ApplyCommand({"kind": MODEL.WCMD_HERO_TELEPORT, "cell": [40, 4]}), MODEL.ERR_OUT_OF_RANGE), "hero_teleport 越界 → out_of_range")
	Check(Digest(_sim.GetState()) == _digestTeleport, "失败 teleport 不改状态")
	var _busyState: Dictionary = _sim.GetState()
	var _busyFlags: Dictionary = _busyState.get(MODEL.WKEY_FLAGS, {})
	_busyFlags["battleActive"] = true
	var _busy: Variant = SIM_SCRIPT.new()
	_busy.LoadCheckpoint(_busyState)
	Check(IsError(_busy.ApplyCommand({"kind": PROTOCOL.CMD_MOVE, "cell": [3, 3]}), MODEL.ERR_BATTLE_BUSY), "战斗中 move → battle_busy")
	Check(IsError(_busy.ApplyCommand({"kind": MODEL.WCMD_HERO_STEP, "cell": [3, 3]}), MODEL.ERR_BATTLE_BUSY), "战斗中 hero_step → battle_busy")


## ---- 用例 7：checkpoint 往返 / 校验 / 命令通道 ----

func TestCheckpoint() -> void:
	var _simA: Variant = MakeSim(RUN_SEED)
	_simA.ApplyCommand({"kind": MODEL.WCMD_HERO_STEP, "cell": [4, 5]})
	_simA.ApplyCommand({"kind": PROTOCOL.CMD_MOVE, "cell": [7, 7]})
	var _checkpoint: Dictionary = _simA.GetState()
	var _simB: Variant = MakeSim(RUN_SEED)
	Check(bool(_simB.LoadCheckpoint(_checkpoint)), "load_checkpoint 有效档返回 true")
	Check(Canon(_simB.GetState()) == Canon(_checkpoint), "checkpoint 往返整份相等")
	Check((_simB.GetState().get(PROTOCOL.STATE_HERO, {}) as Dictionary).get("cell", []) == [4, 5], "恢复 hero.cell")
	Check(int((_simB.GetState().get(MODEL.WKEY_FLAGS, {}) as Dictionary).get("gridRev", -1)) == 2, "恢复 grid_rev")
	Check(Canon(_simB.GetState().get(MODEL.WKEY_RNG, {})) == Canon(_checkpoint.get(MODEL.WKEY_RNG, {})), "恢复 RNG 流 state")
	var _keep := Digest(_simB.GetState())
	Check(not bool(_simB.LoadCheckpoint({})), "空 checkpoint 返回 false")
	Check(Digest(_simB.GetState()) == _keep, "空 checkpoint 不改状态")
	var _badVersion := _checkpoint.duplicate(true)
	_badVersion[MODEL.WKEY_V] = 2
	Check(not bool(_simB.LoadCheckpoint(_badVersion)), "v 不符返回 false")
	var _badMissing := _checkpoint.duplicate(true)
	_badMissing.erase(PROTOCOL.STATE_HERO)
	Check(not bool(_simB.LoadCheckpoint(_badMissing)), "缺 hero 返回 false")
	Check(Digest(_simB.GetState()) == _keep, "非法 checkpoint 不改状态")
	var _snapCmd: Dictionary = _simA.ApplyCommand({"kind": MODEL.WCMD_SNAPSHOT})
	Check(bool(_snapCmd.get("ok", false)), "snapshot 命令成功")
	Check(Canon((_snapCmd.get("data", {}) as Dictionary).get("state", {})) == Canon(_simA.GetState()), "snapshot 命令返回当前状态")
	var _simC: Variant = MakeSim(RUN_SEED)
	var _loadCmd: Dictionary = _simC.ApplyCommand({"kind": MODEL.WCMD_LOAD_CHECKPOINT, "state": _checkpoint})
	Check(bool(_loadCmd.get("ok", false)), "load_checkpoint 命令通道成功")
	Check(Canon(_simC.GetState()) == Canon(_checkpoint), "命令通道恢复后状态相等")


## ---- 用例 8：tick 时钟与事件形状 ----

func TestTickEvents() -> void:
	var _sim: Variant = MakeSim(RUN_SEED)
	var _outEvents: Array = []
	_sim.EventsOut.connect(func(events: Array) -> void: _outEvents.append(events))
	var _ev1: Array = _sim.Tick(61.0)
	Check(_outEvents.size() == 1 and _outEvents[0] == _ev1, "tick 返回事件并 events_out 发同一份")
	Check(HasEventKind(_ev1, MODEL.WEVT_CLOCK_MINUTE_CHANGED), "61 秒 → clock_minute_changed")
	Check(EventsAllHaveKind(_ev1), "事件都有非空 kind")
	var _clock1: Dictionary = _sim.GetState().get(PROTOCOL.STATE_CLOCK, {})
	Check(absf(float(_clock1.get("seconds", 0.0)) - 61.0) < 0.001 and int(_clock1.get("days", -1)) == 0, "61 秒后 clock.seconds")
	var _ev2: Array = _sim.Tick(299.0)
	var _clock2: Dictionary = _sim.GetState().get(PROTOCOL.STATE_CLOCK, {})
	Check(int(_clock2.get("days", 0)) == 1, "跨 6 分钟日切 → days = 1")
	Check(absf(float(_clock2.get("seconds", 1.0))) < 0.001, "日切后秒数回卷到 0")
	Check(HasEventKind(_ev2, MODEL.WEVT_CLOCK_DAY_CHANGED), "日切发 clock_day_changed")
	Check(EventsAllHaveKind(_ev2), "日切事件形状")
	Check(_outEvents.size() == 2, "两次 tick 各发一次 events_out")
	var _pausedState: Dictionary = _sim.GetState()
	var _pausedClockState: Dictionary = _pausedState.get(PROTOCOL.STATE_CLOCK, {})
	_pausedClockState["battlePaused"] = true
	_sim.LoadCheckpoint(_pausedState)
	_sim.Tick(120.0)
	var _pausedClock: Dictionary = _sim.GetState().get(PROTOCOL.STATE_CLOCK, {})
	Check(int(_pausedClock.get("days", -1)) == 1 and absf(float(_pausedClock.get("seconds", 99.0))) < 0.001, "battle_paused 时时钟不走")
	var _stoppedState: Dictionary = _sim.GetState()
	var _stoppedClockState: Dictionary = _stoppedState.get(PROTOCOL.STATE_CLOCK, {})
	_stoppedClockState["battlePaused"] = false
	_stoppedClockState["running"] = false
	_sim.LoadCheckpoint(_stoppedState)
	_sim.Tick(120.0)
	var _stoppedClock: Dictionary = _sim.GetState().get(PROTOCOL.STATE_CLOCK, {})
	Check(absf(float(_stoppedClock.get("seconds", 99.0))) < 0.001, "running=false 时时钟不走")


## ---- 用例 9：同 seed 同命令日志两次运行状态哈希一致 ----

func TestDeterminism() -> void:
	var _runA := Replay(RUN_SEED)
	var _runB := Replay(RUN_SEED)
	var _runC := Replay(RUN_SEED + 1)
	Check(str(_runA["digest"]) == str(_runB["digest"]), "同 seed 两次运行 get_state 哈希相同")
	Check(Canon(_runA["state"]) == Canon(_runB["state"]), "同 seed 两次运行状态逐项相等")
	Check(str(_runA["eventsDigest"]) == str(_runB["eventsDigest"]), "同 seed 两次运行事件轨迹相同")
	Check(str(_runA["digest"]) != str(_runC["digest"]), "换 seed 状态哈希不同")
	var _stateA: Dictionary = _runA["state"]
	Check(int((_stateA.get(MODEL.WKEY_FLAGS, {}) as Dictionary).get("gridRev", -1)) == 4, "命令日志 rev 递增到 4")
	Check((_stateA.get(PROTOCOL.STATE_HERO, {}) as Dictionary).get("cell", []) == [6, 7], "命令日志终点格")


func Replay(seed: int) -> Dictionary:
	var _sim: Variant = MakeSim(seed)
	var _trace: Array = []
	_trace.append(_sim.Tick(0.5))
	var _log: Array = [
		{"kind": MODEL.WCMD_HERO_STEP, "cell": [4, 5]},
		{"kind": PROTOCOL.CMD_MOVE, "cell": [9, 9]},
		{"kind": MODEL.WCMD_HERO_TELEPORT, "cell": [6, 6]},
		{"kind": MODEL.WCMD_HERO_STEP, "cell": [6, 7]},
		{"kind": MODEL.WCMD_SNAPSHOT},
	]
	for _cmd in _log:
		var _applied: Dictionary = _sim.ApplyCommand(_cmd)
		if not bool(_applied.get("ok", false)):
			_trace.append({"kind": "commandFailed", "error": str(_applied.get("error", ""))})
		_trace.append(_sim.Tick(0.25))
	var _st: Dictionary = _sim.GetState()
	return {"state": _st, "digest": Digest(_st), "eventsDigest": Digest(_trace)}


## ---- 工具 ----

func MakeSim(seed: int) -> Variant:
	var _sim: Variant = SIM_SCRIPT.new()
	_sim.Setup(Config(seed), FakePorts())
	return _sim


## 假端口：S1 只用 rng_seeds（空 = 全部按 run seed 派生），其余键占位证明注入可用。
func FakePorts() -> Dictionary:
	return {
		"content": {"npcs": [], "enemies": [], "items": [], "questIds": []},
		"inventory": {},
		"quests": {},
		"ai": null,
		"rngSeeds": {},
		"perf": func(_label: String, _ms: float) -> void: pass,
	}


func Config(seed: int) -> Dictionary:
	return {
		"seed": seed,
		"runId": "runProbe",
		"authority": PROTOCOL.AUTH_LOCAL,
		"heroCell": [4, 4],
		"dayMinutes": 4,
		"nightMinutes": 2,
		"map": {
			"w": 32, "h": 32,
			"tiles": "probe",
			"starts": [{"owner": "blue", "hero": {"x": 4, "y": 4}}],
			"objects": [],
			"solid": [[10, 10], [11, 10]],
		},
	}


func IsError(result: Dictionary, expected: String) -> bool:
	return not bool(result.get("ok", true)) and str(result.get("error", "")) == expected


func HasEventKind(events: Array, kind: String) -> bool:
	for _raw in events:
		if _raw is Dictionary and str((_raw as Dictionary).get("kind", "")) == kind:
			return true
	return false


func EventsAllHaveKind(events: Array) -> bool:
	for _raw in events:
		if not (_raw is Dictionary) or str((_raw as Dictionary).get("kind", "")).is_empty():
			return false
	return true


func Digest(value: Variant) -> String:
	var _ctx := HashingContext.new()
	_ctx.start(HashingContext.HASH_SHA256)
	_ctx.update(var_to_str(value).to_utf8_buffer())
	return _ctx.finish().hex_encode().substr(0, 16)


func Canon(value: Variant) -> String:
	return var_to_str(value)


func Check(condition: bool, label: String) -> void:
	if condition:
		passCount += 1
		print("  PASS " + label)
	else:
		fail += 1
		print("  FAIL " + label)
