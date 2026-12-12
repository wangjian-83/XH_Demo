class_name WorldSim
extends "res://Assets/Scripts/Core/authority/WorldAuthority.gd"

# 世界模拟内核（E2-S1 立骨架，E2-S2 接物件/刷怪/账本/行走网格，E2-S3 接雾/时钟/世界事件排班，, E2-S4 接主角/队伍逻辑格与寻路命令）,, scene-free，照 GridBattle 形状 .

# 常量: 模型 .
const MODEL := preload("res://Assets/Scripts/Adventure/sim/WorldSimModelDefine.gd")
# 常量: codec .
const CODEC := preload("res://Assets/Scripts/Adventure/sim/WorldSimCodec.gd")
# 常量: 逻辑 .
const LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
# 常量: 世界模型 .
const WORLD_MODEL := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
# 常量: 时钟逻辑 .
const CLOCK_LOGIC := preload("res://Assets/Scripts/Clock/ClockLogic.gd")
# 常量: 仓库script .
const STORE_SCRIPT := preload("res://Assets/Scripts/Adventure/WorldObjectStore.gd")
# 常量: spawnerscript .
const SPAWNER_SCRIPT := preload("res://Assets/Scripts/Adventure/WorldSpawner.gd")
# 常量: ledgerscript .
const LEDGER_SCRIPT := preload("res://Assets/Scripts/Adventure/WorldMonsterLedger.gd")
# 常量: 队伍ledgerscript .
const TEAM_LEDGER_SCRIPT := preload("res://Assets/Scripts/Adventure/WorldTeamLedger.gd")
# 常量: 敌人成长script .
const ENEMY_GROWTH_SCRIPT := preload("res://Assets/Scripts/Adventure/WorldEnemyGrowth.gd")
# 常量: 挖掘ledgerscript .
const DIG_LEDGER_SCRIPT := preload("res://Assets/Scripts/Adventure/WorldDigLedger.gd")
# 常量: runtimescript .
const RUNTIME_SCRIPT := preload("res://Assets/Scripts/Adventure/WorldEventRuntime.gd")
# 常量: 形状表 .
const SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")
# 常量: brainscript .
const BRAIN_SCRIPT := preload("res://Assets/Scripts/Adventure/MonsterBrain.gd")
# 常量: schedulerscript .
const SCHEDULER_SCRIPT := preload("res://Assets/Scripts/Adventure/MonsterScheduler.gd")
# 常量: NPCbrainscript .
const NPC_BRAIN_SCRIPT := preload("res://Assets/Scripts/Adventure/NpcBrain.gd")

# 常量: 英雄编号 .
const HERO_ID := "1"

# loaded .
var loaded := false
# state .
var state: Dictionary = {}
# ports .
var ports: Dictionary = {}
# 流名 → RandomNumberGenerator .
var rngStreams: Dictionary = {}
# 动态等级,本图开了开关时，补刷按玩家所有上阵角色最高等级 ± 浮动值重算 .
var monsterDynamicLevel := false
# 动态等级浮动值（默认 2） .
var monsterDynamicSpread := 2
# 本图怪物等级上下限（0 = 不限制），补刷时动态结果也要夹在这里 .
var monsterLevelMin := 0
# 怪物等级最大 .
var monsterLevelMax := 0
# "x,y" → true .
var blocked: Dictionary = {}

# ---- S2,世界物件/行走网格所有权 ----, 地图本身（与视图 map 同一引用）,物件数组即仓库的 _objects，不另抄一份 .
var worldMap: Dictionary = {}
# 地图w .
var MapW := 0
# 地图h .
var MapH := 0
# 仓库 .
var store = null
# spawner .
var spawner = null
# ledger .
var ledger = null
# 队伍账本,与怪物账本平级，独立订阅仓库信号 .
var teamLedger = null
# 敌方成长只存当前 sim 内存，不进 _state / objects / 跑局快照 .
var enemyGrowth = null
# 挖掘账本,只存当前场景内存 + 跑局快照（有货格,挖空天,已挖次数） .
var digLedger = null
# 网格 .
var grid: AStarGrid2D = null
# 门pairs .
var gatePairs: Array = []
# 网格占地 .
var gridFootprints: Dictionary = {}
# interact形状表 .
var interactShapes: Dictionary = {}
# 网格ready .
var gridReady := false
# 物件eventsbound .
var objectEventsBound := false
# 网格分帧建图游标（view 每帧调 grid_build_step 推进，规则全在这里） .
var gridStage := MODEL.WGRID_STAGE_IDLE
# 网格扫描 .
var gridScan: Dictionary = {}
# 网格深 .
var gridDeep: Dictionary = {}
# 网格物件 .
var gridObjects: Array = []
# 网格y .
var gridY := 0
# 网格obj索引 .
var gridObjIndex := 0
# 网格done数量 .
var gridDoneCount := 0

# ---- S5a,怪物 AI 所有权 ----, 执行器与调度器由 sim 持有并驱动 .
var monsterFacade = null
# 怪物设置 .
var monsterSettings: Dictionary = {}
# ai服务 .
var aiService = null
# 怪物brains .
var monsterBrains: Dictionary = {}
# 怪物scheduler .
var monsterScheduler = null
# 怪物aitimer .
var monsterAiTimer := 0.0
# 怪物uidprefix .
var monsterUidPrefix := "monster:local"


# 装配怪物 AI,facade = 视图构建的 MonsterWorld（Callable 门面） .
func SetupMonsterAI(facade, settings: Dictionary, aiService = null) -> void:
	DisposeMonsterAI()
	monsterFacade = facade
	monsterSettings = settings.duplicate(true) if settings != null else {}
	self.aiService = aiService
	monsterScheduler = SCHEDULER_SCRIPT.new()
	monsterScheduler.SetBudgetMs(float(monsterSettings.get("monsterThinkBudgetMs", 2.0)))
	monsterAiTimer = 0.0
	var _run: Dictionary = DictAt(MODEL.WKEY_RUN)
	monsterUidPrefix = "monster:%s" % str(_run.get("id", "runLocal"))


# 怪物brains .
func MonsterBrains() -> Dictionary:
	return monsterBrains


# 怪物scheduler .
func MonsterScheduler():
	return monsterScheduler


# 每帧驱动,按节拍同步活跃窗，再交给调度器推进思考/移动 .
func TickMonsterAI(delta: float) -> void:
	if not loaded or monsterFacade == null or monsterScheduler == null:
		return
	monsterAiTimer -= delta
	if monsterAiTimer <= 0.0:
		monsterAiTimer = float(monsterSettings.get("monsterAiSyncSeconds", 0.5))
		SyncMonsterBrains()
	monsterScheduler.Tick(delta)


# 活跃窗 = 账本圈定（与视图旧口径一致）,进窗建执行器，出窗收执行器 .
func SyncMonsterBrains() -> void:
	if ledger == null or store == null or monsterFacade == null:
		return
	var _heroArr := HeroCellNow()
	if _heroArr.size() < 2:
		return
	var _hero := Vector2i(int(_heroArr[0]), int(_heroArr[1]))
	var _ids: Array = ledger.ActiveWindowIds(_hero)
	var _keep: Dictionary = {}
	var _defaultAi := str(monsterSettings.get("monsterAiDefault", "monsterGuardBt"))
	for _rawId in _ids:
		var _id := str(_rawId)
		var _slot: Dictionary = ledger.Slot(_id)
		if _slot.is_empty() or not bool(_slot.get("alive", false)):
			continue
		var _at: Vector2i = _slot.get("atCell", Vector2i(-1, -1))
		var _obj: Dictionary = store.At(_at)
		if _obj.is_empty() or str(_obj.get("type", "")) != "monster":
			continue
		_keep[_id] = true
		if monsterBrains.has(_id):
			continue
		var _aiId := str(_obj.get("worldAi", "")).strip_edges()
		if _aiId.is_empty():
			_aiId = _defaultAi
		var _brain = BRAIN_SCRIPT.new()
		_brain.Setup(monsterFacade, _obj, _aiId, "%s:%s" % [monsterUidPrefix, _id],
			_slot.get("cell", _at), aiService)
		_brain.ApplySettings(monsterSettings)
		monsterBrains[_id] = _brain
	for _rawId in monsterBrains.keys():
		if not _keep.has(str(_rawId)):
			DropMonsterBrain(str(_rawId), true)
	var _ordered: Array = []
	for _rawId in monsterBrains.keys():
		_ordered.append(monsterBrains[_rawId])
	monsterScheduler.SetBrains(_ordered)


# 收执行器 .
func DropMonsterBrain(id: String, recall := false) -> void:
	var _brain = monsterBrains.get(id)
	if _brain != null:
		if recall:
			_brain.RecallBeforeDrop()
		_brain.Dispose()
	monsterBrains.erase(id)


# dispose怪物ai .
func DisposeMonsterAI() -> void:
	for _rawId in monsterBrains.keys():
		var _brain = monsterBrains[_rawId]
		if _brain != null:
			_brain.Dispose()
	monsterBrains.clear()
	if monsterScheduler != null:
		monsterScheduler.Clear()
	monsterFacade = null
	aiService = null
	monsterAiTimer = 0.0


# ---- S5b,NPC AI 所有权（脑归 sim，unit 与表现仍归视图） ---- .
var npcBrain = null


# 装配 NPC 脑,facade = 视图构建的 NpcWorld .
func SetupNpcAI(facade, settings: Dictionary) -> void:
	npcBrain = NPC_BRAIN_SCRIPT.new()
	npcBrain.Setup(facade)
	npcBrain.ApplySettings(settings.duplicate(true) if settings != null else {})


# NPCbrain .
func NpcBrain():
	return npcBrain


# tickNPCai .
func TickNpcAI(unit: Dictionary, delta: float) -> void:
	if npcBrain != null:
		npcBrain.TickNpcAI(unit, delta)


# NPCaifallback .
func NpcAIFallback(unit: Dictionary, delta: float) -> void:
	if npcBrain != null:
		npcBrain.NpcAIFallback(unit, delta)


# tickNPCperception .
func TickNpcPerception(units: Dictionary) -> void:
	if npcBrain == null or units.is_empty():
		return
	for _key in units.keys():
		npcBrain.TickPerception(units[_key])


# NPCwitness战斗 .
func NpcWitnessBattle(units: Dictionary, at: Vector2i) -> void:
	if npcBrain == null or units.is_empty():
		return
	for _key in units.keys():
		npcBrain.PerceiveBattle(units[_key], at)


# disposeNPCai .
func DisposeNpcAI() -> void:
	npcBrain = null


# ---- S6,交互服务所有权（持有与 tick 归 sim，实例由视图装配注入） ---- .
var interaction = null


# 设置interaction .
func SetInteraction(service) -> void:
	interaction = service


# interaction .
func Interaction():
	return interaction


# tickinteraction .
func TickInteraction() -> int:
	if interaction == null:
		return 0
	return int(interaction.PollInteractions())


# ---- S7,天灾状态镜像（权威状态进 sim .
var disasterBridge = null


# 设置天灾桥 .
func SetDisasterBridge(bridge) -> void:
	disasterBridge = bridge


# 天灾桥 .
func DisasterBridge():
	return disasterBridge


# 触发入口,决策走 sim，效果由桥执行（一期=disaster_layer） .
func TriggerDisaster(kind: StringName, center: Vector2i, radius: int,
		durationHours: float = 0.0) -> void:
	if disasterBridge != null and disasterBridge.has_method("TriggerDisasterAt"):
		disasterBridge.TriggerDisasterAt(kind, center, radius, durationHours)


# 把层的灾状态镜像进 state（供快照/未来服务端） .
func MirrorDisasterState() -> void:
	if disasterBridge == null:
		return
	if disasterBridge.has_method("Disasters"):
		state[MODEL.WKEY_DISASTERS] = disasterBridge.Disasters().duplicate(true)
	if disasterBridge.has_method("Scorched"):
		var _cells: Array = []
		for _cell in disasterBridge.Scorched().keys():
			if _cell is Vector2i:
				_cells.append([int((_cell as Vector2i).x), int((_cell as Vector2i).y)])
		var _res: Dictionary = DictAt(MODEL.WKEY_RESOURCES)
		_res["scorched"] = _cells
		state[MODEL.WKEY_RESOURCES] = _res
	var _rev: Variant = disasterBridge.get("gridRev")
	if _rev != null:
		var _flags: Dictionary = DictAt(MODEL.WKEY_FLAGS)
		_flags["gridRev"] = int(_rev)
		state[MODEL.WKEY_FLAGS] = _flags


# ---- S3,雾 / 时钟 / 世界事件排班所有权 ----, 探索表（Vector2i → true）是本仿真的权威 .
var explored: Dictionary = {}
# 每步揭雾半径（格）,Editor 的 tuning.reveal_radius 经 set_reveal_radius 覆写 .
var revealRadius := MODEL.WREVEAL_RADIUS_DEFAULT
# 世界事件排班件（RefCounted）,由 sim 持有，tick 由本 sim 的时钟小时驱动 .
var runtime = null
# runtimeconfig .
var runtimeConfig: Dictionary = {}
# 排班在 tick 内产生的副作用事件（灾落地/事件文本）先攒着，随本拍一次外发 .
var pendingEvents: Array = []
# intick .
var inTick := false
# 排班 1Hz 闸门累计（旧视图 WORLD_LOGIC_SECONDS 口径） .
var eventAccum := 1.0
# 天气条目指纹,变了才发 weather_changed（不逐拍重复发全量） .
var weatherSig := ""
# 探索表脏标记,揭雾只记脏，get_state/snapshot 时才把位图编进状态文档 .
var fogDirty := true

# ---- S4,主角/队伍逻辑格 + 寻路命令所有权 ----, 点怪的交战意图,点怪后 sim 记下目标怪 id，到达贴身格由 hero_path_finished 结算 .
var PendingEncounterId := ""
# A 范围半径（回合式点地只认这个范围内的可达格） .
const MOVE_RANGE := 10
# 分离队员落位挑邻格的偏移顺序,与视图旧表同序，结果才逐格一致 .
const FOLLOWER_OFFSETS: Array = [
	Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1),
	Vector2i(2, 0), Vector2i(0, 2), Vector2i(-2, 0),
]
# 出生格被建筑占住时的落点,逐圈找最近的非实心格（最远 8 圈） .
const SPAWN_SHIFT_RING := 8
# 点怪接近格（正交 4 格）与顶怪判定（八方邻格）,与视图旧表同序 .
const DIRECT_NEIGHBORS: Array = [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
]
# 常量: 周围邻格 .
const AROUND_NEIGHBORS: Array = [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1),
]
# 点击寻路的分帧预算,与视图旧常量同值（点击同步 4ms,每帧 3.5ms） .
const PATH_SYNC_BUDGET_US := 4000
# 常量: 路径步进budgetus .
const PATH_STEP_BUDGET_US := 3500
# 跨帧推进中的点击寻路任务,{state, rev} .
var pathJob: Dictionary = {}
# 发起寻路时的网格修订号（视图在发命令前 set_path_rev）,天灾改网格后视图据此作废任务 .
var pathRev := 0


# 装配,config 认 run 元信息（seed/run_id/authority/hero_cell/clock_running）,, 规则值（hero_speed_px 等）与 map（w/h/tiles/starts/objects/solid） .
func Setup(config: Dictionary = {}, ports: Dictionary = {}) -> void:
	self.ports = ports
	enemyGrowth = ENEMY_GROWTH_SCRIPT.new()
	# 动态等级开启 = 敌方被动成长：不涨经验、等级跟随玩家，装备/金币照常。
	enemyGrowth.Setup(bool(config.get("growthEnabled", true)),
		bool(config.get("enemyExpEnabled", true)),
		bool(config.get("monsterDynamicLevel", false)))
	var _runSeed := int(config.get("seed", 0))
	monsterDynamicLevel = bool(config.get("monsterDynamicLevel", false))
	monsterDynamicSpread = clampi(int(config.get("monsterDynamicSpread", 2)), 0, 20)
	monsterLevelMin = clampi(int(config.get("monsterLevelMin", 0)), 0, 65535)
	monsterLevelMax = clampi(int(config.get("monsterLevelMax", 0)), monsterLevelMin, 65535)
	var _runId := str(config.get("runId", "runLocal"))
	var _authority := str(config.get("authority", PROTOCOL.AUTH_LOCAL))
	var _dayMinutes := float(config.get("dayMinutes", 0.0))
	var _nightMinutes := float(config.get("nightMinutes", 0.0))
	var _clockRunning := bool(config.get("clockRunning", true))
	var _rawMap: Dictionary = {}
	var _rawMapValue: Variant = config.get("map", {})
	if _rawMapValue is Dictionary:
		_rawMap = _rawMapValue
	var _mapState := NormalizedMap(_rawMap)
	# setup 也收下地图尺寸：S1 那种只 setup 不 attach_world 的装配，move 的界内判定才有着落。
	if MapW <= 0:
		MapW = int(_mapState["w"])
	if MapH <= 0:
		MapH = int(_mapState["h"])
	var _heroCell := CellOf(config.get("heroCell", null))
	if _heroCell.is_empty():
		_heroCell = StartCell(_mapState)
	var _craftCapabilities: Array = []
	var _rawCapabilities: Variant = config.get("craftCapabilities", [])
	if _rawCapabilities is Array:
		for _rawCapability in _rawCapabilities:
			var _capability := str(_rawCapability).strip_edges()
			if not _capability.is_empty() and not _craftCapabilities.has(_capability):
				_craftCapabilities.append(_capability)
	state = {
		MODEL.WKEY_V: MODEL.STATE_VERSION,
		MODEL.WKEY_RUN: {"id": _runId, "seed": _runSeed, "authority": _authority},
		MODEL.WKEY_CONFIG: RulesOf(config),
		MODEL.WKEY_MAP: _mapState,
		PROTOCOL.STATE_CLOCK: DefaultClock(_dayMinutes, _nightMinutes, _clockRunning),
		PROTOCOL.STATE_HERO: DefaultHero(_heroCell),
		MODEL.WKEY_PARTY: {"controlledId": HERO_ID, "members": {}},
		PROTOCOL.STATE_OBJECTS: [],
		MODEL.WKEY_NPCS: {},
		MODEL.WKEY_MONSTERS: {},
		PROTOCOL.STATE_FOG: {"w": int(_mapState["w"]), "h": int(_mapState["h"]), "bits": ""},
		MODEL.WKEY_RESOURCES: {"treesRemoved": [], "debris": [], "scorched": []},
		MODEL.WKEY_WEATHER: {"entries": []},
		MODEL.WKEY_DISASTERS: [],
		MODEL.WKEY_WORLD_EVENTS: {
			"nowHour": 0.0, "timelineIndex": 0, "cycleBase": 0,
			"periods": [], "weatherPeriods": [], "weatherSets": [],
		},
		MODEL.WKEY_ENCOUNTER: {"pendingMonsterId": ""},
		MODEL.WKEY_FLAGS: DefaultFlags(),
		MODEL.WKEY_CRAFT_CAPABILITIES: _craftCapabilities,
		MODEL.WKEY_RNG: {"map": 0, "ai": 0, "events": 0, "disaster": 0},
	}
	explored.clear()
	state[PROTOCOL.STATE_FOG] = {"w": int(_mapState["w"]), "h": int(_mapState["h"]), "bits": ""}
	ApplyRevealRadius(config.get("revealRadius", 0.0))
	RebuildBlocked()
	SeedRngs(_runSeed)
	PendingEncounterId = ""
	pathJob = {}
	loaded = true
	StateChanged.emit({"rev": 0, "keys": state.keys()})


# 存量状态恢复（B4 快照 / 远程进房）,v 与核心键不符返回 false，当前状态保持不动 .
func LoadCheckpoint(state: Dictionary) -> bool:
	if self.state.is_empty():
		return false
	if int(self.state.get(MODEL.WKEY_V, 0)) != MODEL.STATE_VERSION:
		return false
	for _key in [MODEL.WKEY_RUN, MODEL.WKEY_CONFIG, MODEL.WKEY_MAP, PROTOCOL.STATE_CLOCK, PROTOCOL.STATE_HERO]:
		if not self.state.has(_key):
			return false
	self.state = state.duplicate(true)
	EnsureSkeleton()
	RebuildBlocked()
	RestoreRngs()
	PendingEncounterId = str(DictAt(MODEL.WKEY_ENCOUNTER).get("pendingMonsterId", ""))
	pathJob = {}
	# 排班先于雾/半径：恢复的排班状态要挂在同一份 config 上，落点规则才和当前图一致。
	RestoreRuntime()
	RestoreFog()
	ApplyRevealRadius(float(DictAt(MODEL.WKEY_CONFIG).get("revealRadius", 0.0)))
	loaded = true
	StateChanged.emit({"rev": GridRev(), "keys": self.state.keys()})
	return true


# 命令入口,返回 {ok, error, code, data, rev} .
func ApplyCommand(cmd: Dictionary) -> Dictionary:
	if not loaded:
		return Fail(MODEL.ERR_NOT_LOADED)
	var _kind := str(cmd.get("kind", ""))
	if _kind.is_empty():
		return Fail(MODEL.ERR_BAD_COMMAND)
	if cmd.has("baseRev"):
		if int(cmd.get("baseRev", -1)) != GridRev():
			return Fail(MODEL.ERR_STALE_REV)
	if _kind == PROTOCOL.CMD_MOVE:
		return CmdMove(cmd)
	if _kind == MODEL.WCMD_HERO_STEP:
		return CmdHeroStep(cmd)
	if _kind == MODEL.WCMD_HERO_SETTLE:
		return CmdHeroSettle(cmd)
	if _kind == MODEL.WCMD_HERO_TELEPORT:
		return CmdHeroTeleport(cmd)
	if _kind == MODEL.WCMD_CONTROL_SWITCH:
		return CmdControlSwitch(cmd)
	if _kind == MODEL.WCMD_MEMBER_AI:
		return CmdMemberAI(cmd)
	if _kind == MODEL.WCMD_MEMBER_STEP:
		return CmdMemberStep(cmd)
	if _kind == MODEL.WCMD_QUERY_MOVE_RANGE:
		return CmdQueryMoveRange(cmd)
	if _kind == MODEL.WCMD_QUERY_PATH:
		return CmdQueryPath(cmd)
	if _kind == MODEL.WCMD_SPAWN:
		return CmdSpawn(cmd)
	if _kind == MODEL.WCMD_DESPAWN:
		return CmdDespawn(cmd)
	if _kind == MODEL.WCMD_SNAPSHOT:
		return CmdSnapshot(cmd)
	if _kind == MODEL.WCMD_LOAD_CHECKPOINT:
		return CmdLoadCheckpoint(cmd)
	if _kind == MODEL.WCMD_REVEAL:
		return CmdReveal(cmd)
	if _kind == MODEL.WCMD_REVEAL_BUILDINGS:
		return CmdRevealBuildings(cmd)
	if _kind == MODEL.WCMD_CLOCK_CONTROL:
		return CmdClockControl(cmd)
	if _kind == MODEL.WCMD_CRAFT_CAPABILITY:
		return CmdCraftCapability(cmd)
	if _kind == MODEL.WCMD_TRIGGER_DISASTER:
		return CmdTriggerDisaster(cmd)
	if _kind == MODEL.WCMD_SET_WEATHER:
		return CmdSetWeather(cmd)
	if MODEL.IsKnownCmd(_kind):
		return Fail(MODEL.ERR_NOT_IMPLEMENTED)
	return Fail(MODEL.ERR_BAD_COMMAND)


# 逻辑拍,推进时钟（S1 起）+ 世界事件排班（S3），返回本拍事件并 events_out 一次 .
func Tick(dt: float) -> Array:
	if not loaded:
		return []
	var _events: Array = []
	var _clock: Dictionary = DictAt(PROTOCOL.STATE_CLOCK)
	var _dayMinutes: float = float(_clock.get("dayMinutes", 0.0))
	var _totalMinutes: float = _dayMinutes + float(_clock.get("nightMinutes", 0.0))
	var _advanced := false
	if bool(_clock.get("running", true)) and not bool(_clock.get("battlePaused", false)):
		_advanced = true
		var _prevMinute: int = ClockTotalMinute(_clock)
		var _seconds: float = float(_clock.get("seconds", 0.0)) + maxf(0.0, dt)
		if _dayMinutes > 0.0 and _totalMinutes > 0.0:
			var _daySeconds: float = _totalMinutes * 60.0
			if _seconds >= _daySeconds:
				var _addDays: int = int(floor(_seconds / _daySeconds))
				_seconds = fmod(_seconds, _daySeconds)
				_clock["days"] = int(_clock.get("days", 0)) + _addDays
				_events.append({"kind": MODEL.WEVT_CLOCK_DAY_CHANGED, "day": int(_clock["days"])})
				# 日切补刷（刷怪定案第 5 步）：到期怪整批补回，不建单怪 Timer。
				if ledger != null:
					ledger.RespawnDue(int(_clock["days"]))
				# 挖掘：到期挖空格恢复有货。
				if digLedger != null:
					digLedger.RefreshDue(int(_clock["days"]))
		_clock["seconds"] = _seconds
		var _minute: int = ClockTotalMinute(_clock)
		if _minute != _prevMinute:
			_events.append({
				"kind": MODEL.WEVT_CLOCK_MINUTE_CHANGED,
				"minute": _minute,
				"day": int(_clock.get("days", 0)),
			})
		state[PROTOCOL.STATE_CLOCK] = _clock
		eventAccum += maxf(0.0, dt)
	if _advanced and eventAccum >= 1.0:
		eventAccum = 0.0
		if runtime != null and runtime.IsActive():
			inTick = true
			runtime.Tick(GameHours())
			inTick = false
			state[MODEL.WKEY_WORLD_EVENTS] = runtime.StateDoc()
			state[MODEL.WKEY_WEATHER] = {"entries": runtime.ActiveWeather().duplicate(true)}
			CollectWeatherChanges(_events)
	_events.append_array(pendingEvents)
	pendingEvents.clear()
	MirrorDisasterState()
	if not _events.is_empty():
		EventsOut.emit(_events)
	return _events


# 天气条目指纹变了就发 weather_changed（条目逐条带 kind/cell/radius/until）,, 表现侧仍由 1Hz update_runtime 自己拉强度，这条事件只补齐协议形状 .
func CollectWeatherChanges(events: Array) -> void:
	var _entries: Array = runtime.ActiveWeather()
	var _sig := ""
	for _raw in _entries:
		var _patch: Dictionary = _raw
		var _cell: Vector2i = Vector2i.ZERO
		var _cellValue: Variant = _patch.get("cell", null)
		if _cellValue is Vector2i:
			_cell = _cellValue
		_sig += "%s@%d,%d+r%d>%.3f;" % [str(_patch.get("kind", "")),
			_cell.x, _cell.y, int(_patch.get("radius", 0)), float(_patch.get("until", 0.0))]
	if _sig == weatherSig:
		return
	weatherSig = _sig
	events.append({"kind": MODEL.WEVT_WEATHER_CHANGED, "entries": _entries.duplicate(true)})


# 完整可序列化状态（存档 / 远程进房）,深拷贝 + 实时 RNG 流状态，外部改动不回写 .
func GetState() -> Dictionary:
	if not loaded:
		return {}
	FlushFogState()
	var _out: Dictionary = state.duplicate(true)
	_out[MODEL.WKEY_RNG] = RngStates()
	return _out


# 轻量逐帧视图数据,只读，不改状态 .
func GetFrame() -> Dictionary:
	if not loaded:
		return {}
	var _hero: Dictionary = DictAt(PROTOCOL.STATE_HERO)
	var _clock: Dictionary = DictAt(PROTOCOL.STATE_CLOCK)
	return {
		"rev": GridRev(),
		"clock": _clock.duplicate(true),
		"clockHours": TimeHours(),
		"gameHours": GameHours(),
		"hero": {
			"cell": CellOf(_hero.get("cell", null)),
			"facing": int(_hero.get("facing", -1)),
		},
	}


# 持久化子集（B4 用）,S1 阶段与 get_state 同体，S8 再拆静态地图与动态状态 .
func Snapshot() -> Dictionary:
	return GetState()


# authority模式 .
func AuthorityMode() -> String:
	if not loaded:
		return PROTOCOL.AUTH_LOCAL
	return PROTOCOL.ModeFromFlags(DictAt(MODEL.WKEY_RUN), "authority")


## ---- 命令实现（S1 最小语义，S4 接真寻路） ----

# 点地/点怪,sim 算路并记交战意图 .
func CmdMove(cmd: Dictionary) -> Dictionary:
	var _err := MovementGate(cmd)
	if _err != "":
		return Fail(_err)
	var _cell := CellOf(cmd.get("cell", null))
	if _cell.is_empty():
		return Fail(MODEL.ERR_BAD_COMMAND)
	var _raw := Vector2i(int(_cell[0]), int(_cell[1]))
	if not LOGIC.InBounds(_raw, MapW, MapH):
		return Fail(MODEL.ERR_OUT_OF_RANGE)
	var _mode := str(cmd.get("mode", "walk"))
	# 大地图点选（require_walkable）：目标格必须能走——实心格直接拒绝，不建窗口、不进寻路。
	# 世界点地不传这个标志，红格照旧按窗口回退“朝最近可达点走”。
	# 怪格按地上的角色算：点它 = 走到贴身格，贴上（同格/共享一条边）由玩家身上的遭遇模块开战，不按“地形不可走”拒绝。
	if _mode == "click" and bool(cmd.get("requireWalkable", false)):
		if grid == null or not gridReady:
			return Fail(MODEL.ERR_BLOCKED)
		if IsSolid(_raw) and MonsterObjAt(_raw).is_empty():
			return Fail(MODEL.ERR_BLOCKED)
	var _heroNow := HeroVec()
	# 点怪：寻路只到贴身格，贴上即由玩家身上的遭遇模块开战；末尾补踩进怪格的一步只作兜底。
	var _enter := Vector2i(-1, -1)
	var _at := _raw
	if not MonsterObjAt(_raw).is_empty():
		_enter = _raw
		var _approach := MonsterApproachCell(_raw)
		if _approach.x < 0:
			return Fail(MODEL.ERR_NO_TARGET)
		if _approach == _heroNow:
			return BeginHeroPath([_heroNow, _enter], _mode == "click", false)
		_at = _approach
	if _at == _heroNow:
		var _settle := _mode != "click" or bool(cmd.get("wasMoving", false))
		if _settle:
			return CmdHeroSettle({"cell": [_at.x, _at.y]})
		return Ok({})
	if grid == null or not gridReady:
		if IsSolid(_at):
			return Fail(MODEL.ERR_BLOCKED)
		return LegacyMove(DictAt(PROTOCOL.STATE_HERO), [_at.x, _at.y])
	var _turn := _mode == "click"
	var _path: Array = []
	var _fallback := false
	if _turn:
		var _window := RectOf(cmd.get("window", null))
		if _window.size.x <= 0 or _window.size.y <= 0:
			return Fail(MODEL.ERR_NO_PATH)
		var _state := LOGIC.WindowSearchBegin(_heroNow, _at, grid, gatePairs,
			worldMap, MapW, MapH, _window, TileSize(),
			int(cmd.get("maxExpanded", -1)))
		_state["at"] = _at
		_state["enter"] = _enter
		var _budget := int(cmd.get("syncBudgetUs", PATH_SYNC_BUDGET_US))
		var _started := Time.get_ticks_usec()
		var _pending := false
		while not bool(_state.get("done", false)):
			var _left: int = _budget - int(Time.get_ticks_usec() - _started)
			if _left <= 0:
				_pending = true
				break
			LOGIC.WindowSearchStep(_state, mini(PATH_STEP_BUDGET_US, _left))
		if _pending:
			# step_us：大地图远点选把"每帧步预算"临时调高（世界点地不传，用视图的默认值）。
			pathJob = {"state": _state, "turn": true,
				"stepUs": int(cmd.get("stepBudgetUs", 0))}
			return Ok({"pending": true, "target": [_at.x, _at.y]})
		_path = LOGIC.WindowSearchPath(_state)
		if _path.size() < 2 or (_path[0] as Vector2i) != _heroNow:
			return Fail(MODEL.ERR_NO_PATH)
		_fallback = bool(_state.get("fallback", false))
	else:
		if IsSolid(_at):
			return Fail(MODEL.ERR_BLOCKED)
		_path = LOGIC.FindPath(_heroNow, _at, grid, gatePairs,
			worldMap, MapW, MapH, TileSize())
		if _path.size() < 2:
			return Fail(MODEL.ERR_NO_PATH)
	return Ok(BeginHeroPath(WithEnterStep(_path, _at, _enter), _turn, _fallback))


# 走到贴身格后补一步踩进怪格（只有真的走到贴身格才补；回退到最近可达点时不补） .
func WithEnterStep(path: Array, at: Vector2i, enter: Vector2i) -> Array:
	if enter.x < 0 or path.is_empty():
		return path
	if (path[path.size() - 1] as Vector2i) != at:
		return path
	var _out: Array = path.duplicate()
	_out.append(enter)
	return _out


# 无行走网格时的直线占位路径（S1 探针语义 .
func LegacyMove(hero: Dictionary, cell: Array) -> Dictionary:
	var _path := LinePath(hero.get("cell", null), cell)
	hero["path"] = _path
	hero["pathI"] = 0
	hero["stepT"] = 0.0
	state[PROTOCOL.STATE_HERO] = hero
	BumpRev()
	EmitStateChanged(["hero"])
	return Ok({"path": _path, "target": cell})


# cmd英雄步进 .
func CmdHeroStep(cmd: Dictionary) -> Dictionary:
	var _err := MovementGate(cmd)
	if _err != "":
		return Fail(_err)
	var _cell := CellOf(cmd.get("cell", null))
	if _cell.is_empty():
		return Fail(MODEL.ERR_BAD_COMMAND)
	_err = CellError(_cell)
	if _err != "":
		return Fail(_err)
	var _hero: Dictionary = DictAt(PROTOCOL.STATE_HERO)
	if CellEqual(_hero.get("cell", null), _cell):
		return Ok({})
	var _at := Vector2i(int(_cell[0]), int(_cell[1]))
	_hero["cell"] = [_at.x, _at.y]
	_hero["path"] = []
	_hero["pathI"] = 0
	_hero["stepT"] = 0.0
	state[PROTOCOL.STATE_HERO] = _hero
	BumpRev()
	EmitStateChanged(["hero"])
	EventsOut.emit([{"kind": MODEL.WEVT_HERO_MOVED, "cell": [_at.x, _at.y],
		"facing": int(_hero.get("facing", -1))}])
	return Ok({})


# 半格收心/走完落点,落格,清路径与寻路任务，并结算点怪交战意图 .
func CmdHeroSettle(cmd: Dictionary) -> Dictionary:
	var _err := MovementGate(cmd)
	if _err != "":
		return Fail(_err)
	var _cell := CellOf(cmd.get("cell", null))
	if _cell.is_empty():
		return Fail(MODEL.ERR_BAD_COMMAND)
	_err = CellError(_cell)
	if _err != "":
		return Fail(_err)
	var _at := Vector2i(int(_cell[0]), int(_cell[1]))
	var _hero: Dictionary = DictAt(PROTOCOL.STATE_HERO)
	var _changed := HeroVec() != _at
	_hero["cell"] = [_at.x, _at.y]
	_hero["path"] = []
	_hero["pathI"] = 0
	_hero["stepT"] = 0.0
	state[PROTOCOL.STATE_HERO] = _hero
	pathJob = {}
	if _changed:
		BumpRev()
		EmitStateChanged(["hero"])
	var _encounter := TakeEncounterResult(_at)
	var _events: Array = []
	if _changed:
		_events.append({"kind": MODEL.WEVT_HERO_MOVED, "cell": [_at.x, _at.y],
			"facing": int(_hero.get("facing", -1))})
	_events.append({"kind": MODEL.WEVT_HERO_PATH_FINISHED, "cell": [_at.x, _at.y],
		"encounter": _encounter})
	EventsOut.emit(_events)
	return Ok({"encounter": _encounter, "settled": true})


# cmd英雄teleport .
func CmdHeroTeleport(cmd: Dictionary) -> Dictionary:
	var _err := MovementGate(cmd)
	if _err != "":
		return Fail(_err)
	var _cell := CellOf(cmd.get("cell", null))
	if _cell.is_empty():
		return Fail(MODEL.ERR_BAD_COMMAND)
	_err = CellError(_cell)
	if _err != "":
		return Fail(_err)
	var _at := Vector2i(int(_cell[0]), int(_cell[1]))
	var _hero: Dictionary = DictAt(PROTOCOL.STATE_HERO)
	_hero["cell"] = [_at.x, _at.y]
	_hero["path"] = []
	_hero["pathI"] = 0
	_hero["stepT"] = 0.0
	state[PROTOCOL.STATE_HERO] = _hero
	pathJob = {}
	SetPendingEncounter("")
	BumpRev()
	EmitStateChanged(["hero"])
	EventsOut.emit([{"kind": MODEL.WEVT_HERO_MOVED, "cell": [_at.x, _at.y],
		"facing": int(_hero.get("facing", -1))}])
	return Ok({})


# cmd快照 .
func CmdSnapshot(_cmd: Dictionary) -> Dictionary:
	return Ok({"state": GetState()})


# cmd加载checkpoint .
func CmdLoadCheckpoint(cmd: Dictionary) -> Dictionary:
	var _stateValue: Variant = cmd.get("state", null)
	if not (_stateValue is Dictionary):
		return Fail(MODEL.ERR_BAD_COMMAND)
	if not LoadCheckpoint(_stateValue as Dictionary):
		return Fail(MODEL.ERR_BAD_COMMAND)
	return Ok({})


## ---- S2：世界物件 / 刷怪 / 账本 / 行走网格（唯一所有者） ----

# 接管一张图,仓库从 map.objects 原样装载（同一数组引用，B4 存档读写零改动），, 刷怪入口同库 .
func AttachWorld(mapData: Dictionary, mapW: int, mapH: int) -> void:
	if state.is_empty():
		Setup({}, ports)
	worldMap = mapData
	self.MapW = mapW
	self.MapH = mapH
	state[MODEL.WKEY_MAP] = NormalizedMap(mapData)
	RebuildBlocked()
	store = STORE_SCRIPT.new()
	store.LoadFrom(mapData.get("objects", []))
	state[PROTOCOL.STATE_OBJECTS] = store.All()
	spawner = SPAWNER_SCRIPT.new()
	spawner.Setup(store, mapData, mapW, mapH)
	gridFootprints = store.Footprints()
	grid = null
	gridReady = false
	gridStage = MODEL.WGRID_STAGE_IDLE
	gatePairs = []
	objectEventsBound = false
	ledger = null


# 仓库信号 → 网格跟动 + events_out .
func BindObjectEvents() -> void:
	if store == null or objectEventsBound:
		return
	objectEventsBound = true
	store.ObjectAdded.connect(OnStoreObjectAdded)
	store.ObjectRemoved.connect(OnStoreObjectRemoved)
	store.ObjectMoved.connect(OnStoreObjectMoved)
	store.FootprintChanged.connect(OnStoreFootprintChanged)


# 怪物账本,天数走 clock_day 端口（S2 时钟仍归视图），拆件/补刷走本 sim 的刷怪入口 .
func SetupLedger() -> void:
	if store == null:
		return
	if ledger == null:
		ledger = LEDGER_SCRIPT.new()
	ledger.Setup(store, Callable(self, "LedgerDayNow"),
		Callable(self, "LedgerDespawnNow"), Callable(self, "LedgerSpawnNow"),
		Callable(self, "DynamicMonsterLevel"), monsterDynamicSpread,
		monsterLevelMin, monsterLevelMax)


# 动态等级基准,开了开关时返回所有上阵角色的最高等级（主队 + 分离队） .
func DynamicMonsterLevel() -> int:
	if not monsterDynamicLevel or not MetaMgr.IsLive():
		return 0
	return maxi(0, MetaMgr.Instance.DeployedMaxLevel())


# 队伍账本,只订阅仓库增删挪，不依赖怪物账本 .
func SetupTeamLedger() -> void:
	if store == null:
		return
	if teamLedger == null:
		teamLedger = TEAM_LEDGER_SCRIPT.new()
	teamLedger.Setup(store)


# 设置interact形状表 .
func SetInteractShapes(shapes: Dictionary) -> void:
	interactShapes = shapes


# 世界地图 .
func WorldMap() -> Dictionary:
	return worldMap


# 仓库 .
func Store():
	return store


# spawner .
func Spawner():
	return spawner


# ledger .
func Ledger():
	return ledger


# 队伍ledger .
func TeamLedger():
	return teamLedger


# 敌人成长 .
func EnemyGrowth():
	return enemyGrowth


# 挖掘账本,地图生成结果在装载时灌入 .
func SetupDig(rows: Array, dayNow: Callable = Callable()) -> void:
	if digLedger == null:
		digLedger = DIG_LEDGER_SCRIPT.new()
	digLedger.Setup(rows, dayNow)


# 挖掘ledger .
func DigLedger():
	return digLedger


# 当前游戏内天数,挖掘刷新与挖空记账共用这一份时钟 .
func DayNow() -> int:
	return maxi(0, int(DictAt(PROTOCOL.STATE_CLOCK).get("days", 0)))


# 网格 .
func Grid() -> AStarGrid2D:
	return grid


# 门pairs .
func GatePairs() -> Array:
	return gatePairs


# 唯一刷/拆入口,英雄格不刷 .
func SpawnObject(kind: StringName, cell: Vector2i, data: Dictionary = {}) -> bool:
	if spawner == null:
		return false
	if CellEqual(cell, HeroCellNow()):
		return false
	var _blocks := BlocksKind(kind, data)
	if CellInInteractArea(cell, _blocks):
		return false
	return spawner.Spawn(kind, cell, data)


# despawn物件 .
func DespawnObject(cell: Vector2i) -> bool:
	if spawner == null:
		return false
	return spawner.Despawn(cell)


# 物件挪格,仓库落账 + 网格随动一次做完 .
func MoveObject(obj: Dictionary, oldCell: Vector2i, newCell: Vector2i, seal: bool,
		keepOldCheck: Callable = Callable()) -> bool:
	if store == null:
		return false
	if not store.MoveNpc(obj, oldCell, newCell):
		return false
	if seal and gridReady:
		if LOGIC.InBounds(newCell, MapW, MapH):
			grid.set_point_solid(newCell, true)
		if LOGIC.InBounds(oldCell, MapW, MapH):
			var _keepOld := keepOldCheck.is_valid() and bool(keepOldCheck.call())
			if not _keepOld:
				grid.set_point_solid(oldCell, false)
	return true


# 单格放行（传送落地等强制移动用）,只解一格，不动别的 .
func OpenCell(cell: Vector2i) -> void:
	if gridReady and LOGIC.InBounds(cell, MapW, MapH):
		grid.set_point_solid(cell, false)


# 网格分帧建图,begin 收下当前地图（换图探针也走这条）并起状态机 .
func GridBuildBegin(mapData: Dictionary, mapW: int, mapH: int,
		shallowWaterMax: int) -> void:
	worldMap = mapData
	self.MapW = mapW
	self.MapH = mapH
	state[MODEL.WKEY_MAP] = NormalizedMap(mapData)
	grid = AStarGrid2D.new()
	grid.region = Rect2i(0, 0, self.MapW, self.MapH)
	grid.cell_size = Vector2(1, 1)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	gridReady = true
	if store != null:
		gridFootprints = store.Footprints()
	var _objectsValue: Variant = worldMap.get("objects", [])
	if _objectsValue is Array:
		gridObjects = _objectsValue
	else:
		gridObjects = []
	gatePairs = []
	gridScan = LOGIC.DeepWaterScanBegin(worldMap, self.MapW, self.MapH, shallowWaterMax)
	gridDeep = {}
	gridY = 0
	gridObjIndex = 0
	gridDoneCount = 0
	gridStage = MODEL.WGRID_STAGE_WATER


# 网格构建步进 .
func GridBuildStep(budgetUsec: int) -> Dictionary:
	if gridStage == MODEL.WGRID_STAGE_IDLE:
		return GridReport(true)
	var _deadline := Time.get_ticks_usec() + maxi(budgetUsec, 1)
	while true:
		if gridStage == MODEL.WGRID_STAGE_WATER:
			var _left := maxi(_deadline - Time.get_ticks_usec(), 1)
			if not LOGIC.DeepWaterScanStep(gridScan, _left):
				return GridReport(false)
			gridDeep = LOGIC.DeepWaterScanResult(gridScan)
			gridStage = MODEL.WGRID_STAGE_TERRAIN
		elif gridStage == MODEL.WGRID_STAGE_TERRAIN:
			while gridY < MapH:
				var _y := gridY
				for _x in range(MapW):
					var _terrainId := LOGIC.TerrainAt(worldMap, Vector2i(_x, _y))
					# 水面不可走；岩地只是地表纹理，山石由物件挡，山脚可以走。
					if _terrainId == WORLD_MODEL.WATER and gridDeep.has(Vector2i(_x, _y)):
						grid.set_point_solid(Vector2i(_x, _y), true)
					elif _terrainId == WORLD_MODEL.FOREST:
						grid.set_point_weight_scale(Vector2i(_x, _y), 2.0)
				gridY += 1
				gridDoneCount += 1
				if Time.get_ticks_usec() >= _deadline:
					return GridReport(false)
			gridObjIndex = 0
			gridStage = MODEL.WGRID_STAGE_OBJECTS
		elif gridStage == MODEL.WGRID_STAGE_OBJECTS:
			while gridObjIndex < gridObjects.size():
				GridSealObject(gridObjects[gridObjIndex])
				gridObjIndex += 1
				if Time.get_ticks_usec() >= _deadline:
					return GridReport(false)
			gridY = 0
			gridStage = MODEL.WGRID_STAGE_ROADS
		elif gridStage == MODEL.WGRID_STAGE_ROADS:
			var _tiles: Array = worldMap.get("tiles", [])
			while gridY < MapH:
				var _rowY := gridY
				var _row: Array = _tiles[_rowY] if _rowY < _tiles.size() else []
				var _rowW := mini(MapW, _row.size())
				for _x in range(_rowW):
					var _roadTerrain := int(_row[_x])
					if _roadTerrain >= WORLD_MODEL.ROAD and _roadTerrain <= WORLD_MODEL.BRIDGE:
						grid.set_point_solid(Vector2i(_x, _rowY), false)
				gridY += 1
				if Time.get_ticks_usec() >= _deadline:
					return GridReport(false)
			GridFinish()
			gridStage = MODEL.WGRID_STAGE_DONE
			return GridReport(true)
		else:
			return GridReport(true)
	return GridReport(true)


# 拆掉 sim 持有的一切（退树/换图用）,先断仓库信号再抛引用，避免 RefCounted 引用环 .
func Teardown() -> void:
	if ledger != null:
		ledger.Clear()
		ledger = null
	if teamLedger != null:
		teamLedger.Clear()
		teamLedger = null
	if enemyGrowth != null:
		enemyGrowth.Clear()
		enemyGrowth = null
	if store != null and objectEventsBound:
		if store.ObjectAdded.is_connected(OnStoreObjectAdded):
			store.ObjectAdded.disconnect(OnStoreObjectAdded)
		if store.ObjectRemoved.is_connected(OnStoreObjectRemoved):
			store.ObjectRemoved.disconnect(OnStoreObjectRemoved)
		if store.ObjectMoved.is_connected(OnStoreObjectMoved):
			store.ObjectMoved.disconnect(OnStoreObjectMoved)
		if store.FootprintChanged.is_connected(OnStoreFootprintChanged):
			store.FootprintChanged.disconnect(OnStoreFootprintChanged)
	objectEventsBound = false
	store = null
	spawner = null
	grid = null
	gridObjects = []
	gridReady = false
	gridStage = MODEL.WGRID_STAGE_IDLE
	gatePairs = []
	worldMap = {}


## ---- 仓库信号：网格跟动 + 事件外发（事件顺序与旧视图订阅一致） ----

# 当仓库物件added .
func OnStoreObjectAdded(obj: Dictionary, cell: Vector2i) -> void:
	# 怪禁止穿越：补刷/新刷的怪当场封格；死亡拆件由 removed 的空 footprint 分支解封。
	if str(obj.get("type", "")) == "monster" and gridReady \
			and LOGIC.InBounds(cell, MapW, MapH):
		grid.set_point_solid(cell, true)
	EmitObjectEvent({"kind": PROTOCOL.EVENT_OBJECT_ADDED, "obj": obj, "cell": cell})


# 当仓库物件removed .
func OnStoreObjectRemoved(obj: Dictionary, cell: Vector2i, footprint: Array) -> void:
	if gridReady:
		if footprint.is_empty():
			if LOGIC.InBounds(cell, MapW, MapH):
				grid.set_point_solid(cell, false)
		else:
			for _rawOff in footprint:
				var _blocked := cell + (_rawOff as Vector2i)
				if LOGIC.InBounds(_blocked, MapW, MapH):
					grid.set_point_solid(_blocked, false)
	EmitObjectEvent({
		"kind": PROTOCOL.EVENT_OBJECT_REMOVED,
		"obj": obj, "cell": cell, "footprint": footprint,
	})


# 当仓库物件moved .
func OnStoreObjectMoved(obj: Dictionary, oldCell: Vector2i, newCell: Vector2i) -> void:
	EmitObjectEvent({
		"kind": MODEL.WEVT_OBJECT_MOVED,
		"obj": obj, "oldCell": oldCell, "newCell": newCell,
	})


# 占地回填后封格,路面只封锚点，塔基/矿洞整块保封，与装载期那两遍规则同口径 .
func OnStoreFootprintChanged(cell: Vector2i, offsets: Array) -> void:
	if not gridReady or store == null:
		return
	var _obj: Dictionary = store.At(cell)
	if _obj.is_empty() or not BlocksCell(_obj):
		return
	var _tower := str(_obj.get("type", "")) == "prop" \
		and str(_obj.get("variant", "")) == "watchtower"
	var _mine := str(_obj.get("type", "")) == "mine"
	if offsets.is_empty():
		grid.set_point_solid(cell, true)
	else:
		for _rawOff in offsets:
			var _off: Vector2i = _rawOff
			var _blocked := cell + _off
			if not LOGIC.InBounds(_blocked, MapW, MapH):
				continue
			if not _tower and not _mine and _off != Vector2i.ZERO and IsRoadCell(_blocked):
				continue
			grid.set_point_solid(_blocked, true)
	ReleaseInteractPassages()
	EmitObjectEvent({
		"kind": MODEL.WEVT_FOOTPRINT_CHANGED, "cell": cell, "offsets": offsets,
	})


# emit物件event .
func EmitObjectEvent(event: Dictionary) -> void:
	EventsOut.emit([event])


## ---- 网格构建内部（逐段与旧 WorldView 同口径） ----

# 网格seal物件 .
func GridSealObject(raw: Variant) -> void:
	if not (raw is Dictionary):
		return
	var _obj: Dictionary = raw
	if not BlocksCell(_obj):
		return
	var _cell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
	if _cell.x >= 0 and _cell.y >= 0 and _cell.x < MapW and _cell.y < MapH:
		if gridFootprints.has(_cell):
			for _rawOff in gridFootprints[_cell]:
				var _off: Vector2i = _rawOff
				var _blocked := _cell + _off
				if LOGIC.InBounds(_blocked, MapW, MapH):
					grid.set_point_solid(_blocked, true)
		else:
			grid.set_point_solid(_cell, true)
	gridDoneCount += 1


# 路格放行之后的结构回封,塔基/矿洞/房子/手画占地整块保封，其他 footprint 只保锚点 .
func GridResealStructures() -> void:
	for _raw in gridObjects:
		if not (_raw is Dictionary):
			continue
		var _solidObj: Dictionary = _raw
		if not BlocksCell(_solidObj):
			continue
		var _solidCell := Vector2i(int(_solidObj.get("x", -1)), int(_solidObj.get("y", -1)))
		if not LOGIC.InBounds(_solidCell, MapW, MapH):
			continue
		var _offsets: Array = gridFootprints.get(_solidCell, [])
		var _tower := str(_solidObj.get("type", "")) == "prop" \
			and str(_solidObj.get("variant", "")) == "watchtower"
		var _mine := str(_solidObj.get("type", "")) == "mine"
		# 建筑只认建筑数据表（新加变体自动回封）；表缺失时退回旧白名单。
		var _building := str(_solidObj.get("type", "")) == "town" \
			or (str(_solidObj.get("type", "")) == "prop" \
				and (SHAPES.IsBuildingKey(interactShapes, SHAPES.KeyOf(_solidObj)) \
					or WORLD_MODEL.BUILDING_PROPS.has(str(_solidObj.get("variant", "")))))
		var _manual := HasManualShape(_solidObj)
		if _offsets.is_empty():
			grid.set_point_solid(_solidCell, true)
			continue
		for _rawOff in _offsets:
			var _keepOff: Vector2i = _rawOff
			if not _tower and not _mine and not _building and not _manual and _keepOff != Vector2i.ZERO:
				continue
			var _keepCell := _solidCell + _keepOff
			if LOGIC.InBounds(_keepCell, MapW, MapH):
				grid.set_point_solid(_keepCell, true)


# 城门不能被隔壁压死,牌坊那格,瞭望塔锚点与门缝格照常放行 .
func GridReleaseGates() -> void:
	# 与通道放行同一道守卫：这格要是别的建筑的红格，门也不许把它打开。
	var _blocked: Dictionary = BlockedCellsMap()
	for _rawGate in gridObjects:
		if not (_rawGate is Dictionary):
			continue
		var _gateObj: Dictionary = _rawGate
		if str(_gateObj.get("type", "")) != "prop":
			continue
		var _gateVariant := str(_gateObj.get("variant", ""))
		var _isTowerGate := _gateVariant == "watchtower"
		if not _isTowerGate and not WORLD_MODEL.GATE_PASSABLE_PROPS.has(_gateVariant):
			continue
		var _gateCell := Vector2i(int(_gateObj.get("x", -1)), int(_gateObj.get("y", -1)))
		if HasManualShape(_gateObj):
			var _gateShape := SHAPES.ShapeOf(interactShapes, SHAPES.KeyOf(_gateObj))
			var _gatePassage: Array = SHAPES.PassageOf(_gateShape)
			if _gatePassage.has(Vector2i.ZERO) and LOGIC.InBounds(_gateCell, MapW, MapH) \
					and not _blocked.has(_gateCell):
				grid.set_point_solid(_gateCell, false)
			if _isTowerGate and _gatePassage.has(WORLD_MODEL.WATCHTOWER_PASSAGE):
				var _towerDoor := _gateCell + WORLD_MODEL.WATCHTOWER_PASSAGE
				if LOGIC.InBounds(_towerDoor, MapW, MapH) and not _blocked.has(_towerDoor):
					grid.set_point_solid(_towerDoor, false)
			continue
		if LOGIC.InBounds(_gateCell, MapW, MapH) and not _blocked.has(_gateCell):
			grid.set_point_solid(_gateCell, false)
		if _isTowerGate:
			var _passageCell := _gateCell + WORLD_MODEL.WATCHTOWER_PASSAGE
			if LOGIC.InBounds(_passageCell, MapW, MapH) and not _blocked.has(_passageCell):
				grid.set_point_solid(_passageCell, false)


# 网格完成 .
func GridFinish() -> void:
	GridResealStructures()
	ReleaseInteractPassages()
	GridReleaseGates()
	gatePairs = LOGIC.GatePassages(gridObjects, grid, MapW, MapH,
		WORLD_MODEL.WATCHTOWER_PASSAGE)


# 网格报告 .
func GridReport(done: bool) -> Dictionary:
	return {
		"done": done or gridStage == MODEL.WGRID_STAGE_DONE,
		"stage": gridStage,
		"y": gridY,
		"scanY": int(gridScan.get("y", 0)),
		"doneCount": gridDoneCount,
		"objectsDone": maxi(0, gridDoneCount - MapH),
		"objectsTotal": gridObjects.size(),
	}


# 编辑器画的两份数据落进寻路网格,红格保封，蓝格放行，水/熔岩不放行 .
func BlockedCellsMap() -> Dictionary:
	var _blocked: Dictionary = {}
	if store == null:
		return _blocked
	for _raw in store.All():
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		if not BlocksCell(_obj):
			continue
		var _anchor := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		if _anchor.x < 0:
			continue
		var _type := str(_obj.get("type", ""))
		var _shape := SHAPES.ShapeOf(interactShapes, SHAPES.KeyOf(_obj))
		if _shape.is_empty() and (_type == "mountain" or _type == "rock"):
			continue
		var _offsets: Array = gridFootprints.get(_anchor, []) if not _shape.is_empty() else []
		if _offsets.is_empty():
			_offsets = [Vector2i.ZERO]
		for _rawOff in _offsets:
			var _cell: Vector2i = _anchor + (_rawOff as Vector2i)
			if LOGIC.InBounds(_cell, MapW, MapH):
				_blocked[_cell] = true
	return _blocked


# releaseinteract通道 .
func ReleaseInteractPassages() -> void:
	if interactShapes.is_empty() or store == null or grid == null:
		return
	var _blocked: Dictionary = BlockedCellsMap()
	for _raw in store.All():
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		var _shape := SHAPES.ShapeOf(interactShapes, SHAPES.KeyOf(_obj))
		if not SHAPES.HasPassage(_shape):
			continue
		var _anchor := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		if _anchor.x < 0:
			continue
		# 通道照常放行；交互点/点击点只是圆心落点，压着本物件手画红格的点格保持实心。
		var _ownBlocked: Dictionary = {}
		for _rawOwn in SHAPES.BlockedOf(_shape):
			_ownBlocked[_rawOwn] = true
		var _walkOffsets: Array = SHAPES.PassageOf(_shape)
		for _rawPoint in [SHAPES.PointOf(_shape), SHAPES.ClickPointOf(_shape)]:
			if _rawPoint is Vector2:
				var _pointCell: Vector2i = SHAPES.PointCell(_rawPoint)
				if _ownBlocked.has(_pointCell) or _walkOffsets.has(_pointCell):
					continue
				_walkOffsets.append(_pointCell)
		for _rawOff in _walkOffsets:
			var _cell: Vector2i = _anchor + (_rawOff as Vector2i)
			if not LOGIC.InBounds(_cell, MapW, MapH):
				continue
			if _blocked.has(_cell):
				continue
			var _terrain := LOGIC.TerrainAt(worldMap, _cell)
			if _terrain == WORLD_MODEL.WATER or _terrain == WORLD_MODEL.LAVA:
				continue
			grid.set_point_solid(_cell, false)


## ---- 行走网格判据（自 WorldView 原样搬入；视图不再持有这些规则） ----

# 会封格的物件,道具看 block（牌坊是门洞，不算） .
func BlocksCell(obj: Dictionary) -> bool:
	var _objectType := str(obj.get("type", ""))
	if _objectType == "prop":
		if WORLD_MODEL.GATE_PASSABLE_PROPS.has(str(obj.get("variant", ""))) \
				and ManualBlocked(obj).is_empty():
			return false
		return bool(obj.get("block", false))
	if _objectType == "resource" or _objectType == "chest":
		return not ManualBlocked(obj).is_empty()
	return _objectType == "mountain" or _objectType == "rock" or _objectType == "town" \
		or _objectType == "mine" or _objectType == "monster"


# 是否有manual形状 .
func HasManualShape(obj: Dictionary) -> bool:
	if interactShapes.is_empty():
		return false
	var _shape := SHAPES.ShapeOf(interactShapes, SHAPES.KeyOf(obj))
	return SHAPES.HasBlocked(_shape)


# manual受阻 .
func ManualBlocked(obj: Dictionary) -> Array:
	if interactShapes.is_empty():
		return []
	var _key := SHAPES.KeyOf(obj)
	if not SHAPES.HasShape(interactShapes, _key):
		return []
	return SHAPES.BlockedOf(SHAPES.ShapeOf(interactShapes, _key))


# 是否道路格 .
func IsRoadCell(cell: Vector2i) -> bool:
	var _terrain := LOGIC.TerrainAt(worldMap, cell)
	return _terrain >= WORLD_MODEL.ROAD and _terrain <= WORLD_MODEL.BRIDGE


# blockskind .
func BlocksKind(kind: StringName, data: Dictionary) -> bool:
	if kind == &"monster" or kind == &"resource" or kind == &"chest":
		return false
	if kind == &"prop":
		return bool(data.get("block", false))
	return true


# 这一格是否落在任意物件画的格子里 .
func CellInInteractArea(cell: Vector2i, includePassage: bool) -> bool:
	if interactShapes.is_empty() or store == null:
		return false
	for _raw in store.All():
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		var _shape := SHAPES.ShapeOf(interactShapes, SHAPES.KeyOf(_obj))
		if _shape.is_empty():
			continue
		var _anchor := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		if _anchor.x < 0:
			continue
		for _rawOff in SHAPES.BlockedOf(_shape):
			if _anchor + (_rawOff as Vector2i) == cell:
				return true
		if not includePassage:
			continue
		for _rawOff in SHAPES.PassageOf(_shape):
			if _anchor + (_rawOff as Vector2i) == cell:
				return true
	return false


## ---- S3：雾 / 时钟 / 世界事件排班（唯一所有者） ----

# 每步揭雾半径,视图的 tuning 经这里落进规则 .
func SetRevealRadius(value: float) -> void:
	if value < 1.0:
		return
	revealRadius = int(roundf(value))
	var _rules: Dictionary = DictAt(MODEL.WKEY_CONFIG)
	_rules["revealRadius"] = revealRadius
	state[MODEL.WKEY_CONFIG] = _rules


# 揭示radius .
func RevealRadius() -> int:
	return revealRadius


# 应用揭示radius .
func ApplyRevealRadius(value: Variant) -> void:
	if not (value is float or value is int):
		return
	if float(value) >= 1.0:
		revealRadius = int(roundf(float(value)))
		var _rules: Dictionary = DictAt(MODEL.WKEY_CONFIG)
		_rules["revealRadius"] = revealRadius
		state[MODEL.WKEY_CONFIG] = _rules


# 探索表只读视图（探针与 B4 用）,改它不会回写，写入口只有 reveal_around/reveal_buildings/import_explored .
func Explored() -> Dictionary:
	return explored


# 是否已探索 .
func IsExplored(cell: Vector2i) -> bool:
	return explored.has(cell)


# 揭雾唯一写入口,按视野圆取新格（未探索 + 界内），写表并外发 fog_revealed .
func RevealAround(center: Vector2i, radius: int, animate: bool = true) -> Array:
	if not loaded or MapW <= 0 or MapH <= 0:
		return []
	var _touched := LOGIC.RevealCells(center, maxi(radius, 1), explored,
		MapW, MapH, TileSize())
	return ApplyRevealed(_touched, animate)


# 开局揭一次（半径 Model.WREVEAL_START_RADIUS，不淡入） .
func RevealStart(center: Vector2i, animate: bool = false) -> Array:
	return RevealAround(center, MODEL.WREVEAL_START_RADIUS, animate)


# 己方城镇揭雾,建筑格 + cluster + gate 各按当前半径揭一次 .
func RevealBuildings(animate: bool = false) -> Array:
	if store == null:
		return []
	var _ownerSide := PlayerSide()
	var _touched: Array = []
	for _raw in store.All():
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		if str(_obj.get("type", "")) != "town" or str(_obj.get("owner", "")) != _ownerSide:
			continue
		var _footprint: Array = [Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))]
		for _rawCell in _obj.get("cluster", []):
			var _clusterCell := CellAny(_rawCell)
			if _clusterCell.x >= 0:
				_footprint.append(_clusterCell)
		var _gateCell := CellAny(_obj.get("gate", null))
		if _gateCell.x >= 0:
			_footprint.append(_gateCell)
		for _value in _footprint:
			var _cell: Vector2i = _value
			if _cell.x < 0 or not LOGIC.InBounds(_cell, MapW, MapH):
				continue
			for _rawNew in LOGIC.RevealCells(_cell, revealRadius, explored, MapW, MapH, TileSize()):
				explored[_rawNew] = true
				_touched.append(_rawNew)
	if _touched.is_empty():
		return []
	EmitRevealed(_touched, animate)
	SyncFogState()
	return _touched


# B4 恢复用,整表替换（先清空），不发 fog_revealed（立绘由恢复后的首轮流式自己铺） .
func ImportExplored(cells: Dictionary) -> void:
	explored.clear()
	for _rawKey in cells.keys():
		var _cell: Vector2i = _rawKey if _rawKey is Vector2i else CODEC.CellFromWire(_rawKey)
		if _cell.x < 0 or not LOGIC.InBounds(_cell, MapW, MapH):
			continue
		explored[_cell] = true
	SyncFogState()


# B4 导出用,探索表浅拷贝（键 Vector2i） .
func ExportExplored() -> Dictionary:
	return explored.duplicate()


# 应用revealed .
func ApplyRevealed(touched: Array, animate: bool) -> Array:
	if touched.is_empty():
		return []
	for _rawCell in touched:
		explored[_rawCell] = true
	EmitRevealed(touched, animate)
	SyncFogState()
	return touched


# emitrevealed .
func EmitRevealed(cells: Array, animate: bool) -> void:
	EventsOut.emit([{
		"kind": MODEL.WEVT_FOG_REVEALED, "cells": cells, "animate": animate,
	}])


# 状态文档里的 fog 子文档,与 B4 位图同格式（空集是空串） .
func SyncFogState() -> void:
	fogDirty = true


# flush迷雾state .
func FlushFogState() -> void:
	if not fogDirty:
		return
	fogDirty = false
	var _map: Dictionary = DictAt(MODEL.WKEY_MAP)
	var _w := int(_map.get("w", MapW))
	var _h := int(_map.get("h", MapH))
	if _w <= 0:
		_w = MapW
	if _h <= 0:
		_h = MapH
	state[PROTOCOL.STATE_FOG] = {"w": _w, "h": _h,
		"bits": CODEC.FogPack(explored, _w, _h)}


# 恢复迷雾 .
func RestoreFog() -> void:
	explored.clear()
	var _map: Dictionary = DictAt(MODEL.WKEY_MAP)
	if MapW <= 0:
		MapW = int(_map.get("w", 0))
	if MapH <= 0:
		MapH = int(_map.get("h", 0))
	var _fog: Dictionary = DictAt(PROTOCOL.STATE_FOG)
	var _w := int(_fog.get("w", MapW))
	var _h := int(_fog.get("h", MapH))
	if _w <= 0 or _h <= 0:
		fogDirty = true
		return
	var _cells := CODEC.FogUnpack(str(_fog.get("bits", "")), _w, _h)
	if _cells.is_empty():
		fogDirty = true
		return
	for _rawKey in _cells.keys():
		var _cell: Vector2i = _rawKey
		if LOGIC.InBounds(_cell, MapW, MapH):
			explored[_cell] = true
	# 恢复来的状态文档里 fog.bits 已经是这一份，不用再编码一遍。
	fogDirty = false


# 玩家side .
func PlayerSide() -> String:
	var _startsValue: Variant = DictAt(MODEL.WKEY_MAP).get("starts", [])
	if not (_startsValue is Array) or (_startsValue as Array).is_empty():
		return "blue"
	var _first: Variant = (_startsValue as Array)[0]
	if _first is Dictionary:
		return str((_first as Dictionary).get("owner", "blue"))
	return "blue"


# tilesize .
func TileSize() -> Vector2:
	var _tileValue: Variant = ports.get("tile", Vector2(176.0, 88.0))
	if _tileValue is Vector2:
		return _tileValue
	return Vector2(176.0, 88.0)


## ---- 时钟（状态归 sim；视图 ClockMgr 退为显示壳） ----

# 当前游戏小时（0–24 小数） .
func TimeHours() -> float:
	var _clock: Dictionary = DictAt(PROTOCOL.STATE_CLOCK)
	var _dayMinutes: float = float(_clock.get("dayMinutes", 0))
	var _nightMinutes: float = float(_clock.get("nightMinutes", 0))
	var _hourSeconds: float = CLOCK_LOGIC.HourSecondsOf(_dayMinutes, _nightMinutes)
	if _hourSeconds <= 0.0:
		return 0.0
	return CLOCK_LOGIC.HoursFromSeconds(float(_clock.get("seconds", 0.0)), _hourSeconds)


# 游戏总小时（天数×24 + 当日小时）,排班与台风到期同一把尺子 .
func GameHours() -> float:
	return float(DaysElapsed()) * 24.0 + TimeHours()


# 顶部时钟走到第几个游戏分钟（从第 0 天 00:00 起算） .
func GameMinute() -> int:
	return int(floor(GameHours() * 60.0))


# 天数,日切时已累加进 clock.days，这里直接读（秒数已被回卷到一天内） .
func DaysElapsed() -> int:
	return int(DictAt(PROTOCOL.STATE_CLOCK).get("days", 0))


# 从第 0 天 00:00 起算的游戏分钟序号,定身/分钟事件按这个单位记（与旧 ClockService 同口径） .
func ClockTotalMinute(clock: Dictionary) -> int:
	var _hourSeconds: float = CLOCK_LOGIC.HourSecondsOf(
		float(clock.get("dayMinutes", 0)), float(clock.get("nightMinutes", 0)))
	if _hourSeconds <= 0.0:
		return 0
	return int(floor(ClockTotalSeconds(clock) / _hourSeconds * 60.0))


# 累计秒（天数×一天秒数 + 当日秒）,B4 快照的 totalSeconds 口径（不随日切清零） .
func ClockTotalSeconds(clock: Dictionary) -> float:
	var _hourSeconds: float = CLOCK_LOGIC.HourSecondsOf(
		float(clock.get("dayMinutes", 0)), float(clock.get("nightMinutes", 0)))
	# 一天 = 24 个游戏小时（ClockLogic 只提供换算函数，24 是隐含口径，这里写字面量）。
	var _daySeconds: float = _hourSeconds * 24.0
	return float(clock.get("days", 0)) * maxf(_daySeconds, 0.0) \
		+ float(clock.get("seconds", 0.0))


# hourseconds .
func HourSeconds() -> float:
	var _clock: Dictionary = DictAt(PROTOCOL.STATE_CLOCK)
	return CLOCK_LOGIC.HourSecondsOf(
		float(_clock.get("dayMinutes", 0)), float(_clock.get("nightMinutes", 0)))


# 时钟running .
func ClockRunning() -> bool:
	return bool(DictAt(PROTOCOL.STATE_CLOCK).get("running", true))


# 开表 .
func StartClock(initialHours: float = -1.0) -> void:
	if not loaded:
		return
	var _clock: Dictionary = DictAt(PROTOCOL.STATE_CLOCK)
	if not bool(_clock.get("initialized", false)):
		_clock["initialized"] = true
		if initialHours >= 0.0:
			var _hourSeconds: float = CLOCK_LOGIC.HourSecondsOf(
				float(_clock.get("dayMinutes", 0)), float(_clock.get("nightMinutes", 0)))
			if _hourSeconds > 0.0:
				_clock["seconds"] = initialHours * _hourSeconds
	if bool(_clock.get("running", true)):
		state[PROTOCOL.STATE_CLOCK] = _clock
		return
	_clock["running"] = true
	state[PROTOCOL.STATE_CLOCK] = _clock
	EmitClockRunning(true)


# 停止时钟 .
func StopClock() -> void:
	if not loaded:
		return
	var _clock: Dictionary = DictAt(PROTOCOL.STATE_CLOCK)
	if not bool(_clock.get("running", true)):
		return
	_clock["running"] = false
	state[PROTOCOL.STATE_CLOCK] = _clock
	EmitClockRunning(false)


# 设置战斗paused .
func SetBattlePaused(paused: bool) -> void:
	if not loaded:
		return
	var _clock: Dictionary = DictAt(PROTOCOL.STATE_CLOCK)
	if bool(_clock.get("battlePaused", false)) == paused:
		return
	_clock["battlePaused"] = paused
	state[PROTOCOL.STATE_CLOCK] = _clock


# 昼夜设定变了就重算换算量（状态里的 day/night 分钟就是唯一源头，这里只校验落账） .
func SetDayNight(dayMinutes: float, nightMinutes: float) -> void:
	if dayMinutes <= 0.0 or nightMinutes <= 0.0:
		return
	var _clock: Dictionary = DictAt(PROTOCOL.STATE_CLOCK)
	_clock["dayMinutes"] = dayMinutes
	_clock["nightMinutes"] = nightMinutes
	state[PROTOCOL.STATE_CLOCK] = _clock
	var _rules: Dictionary = DictAt(MODEL.WKEY_CONFIG)
	_rules["dayMinutes"] = int(dayMinutes)
	_rules["nightMinutes"] = int(nightMinutes)
	state[MODEL.WKEY_CONFIG] = _rules


# emit时钟running .
func EmitClockRunning(running: bool) -> void:
	EventsOut.emit([{"kind": MODEL.WEVT_CLOCK_RUNNING_CHANGED, "running": running}])


# B4 快照 export,时间三件套（起点日期 / 当前秒 / 天数），与旧 clock_service 同形 .
func ExportClockState() -> Dictionary:
	var _clock: Dictionary = DictAt(PROTOCOL.STATE_CLOCK)
	return {
		"totalSeconds": ClockTotalSeconds(_clock),
		"days": int(_clock.get("days", 0)),
	}


# B4 快照 import,恢复后算一次读数并把"已初始化"置上（start_run 不再按系统时间覆盖） .
func ImportClockState(state: Dictionary) -> void:
	if self.state.is_empty():
		return
	if not loaded:
		return
	var _clock: Dictionary = DictAt(PROTOCOL.STATE_CLOCK)
	var _total: float = maxf(float(state.get("totalSeconds", ClockTotalSeconds(_clock))), 0.0)
	var _days: int = int(state.get("days", int(_clock.get("days", 0))))
	var _hourSeconds: float = CLOCK_LOGIC.HourSecondsOf(
		float(_clock.get("dayMinutes", 0)), float(_clock.get("nightMinutes", 0)))
	var _daySeconds: float = _hourSeconds * 24.0
	var _seconds: float = _total
	if _daySeconds > 0.0:
		_seconds = fmod(_total, _daySeconds)
		if not state.has("days"):
			_days = int(floor(_total / _daySeconds))
	_clock["seconds"] = _seconds
	_clock["days"] = _days
	_clock["initialized"] = true
	self.state[PROTOCOL.STATE_CLOCK] = _clock
	EventsOut.emit([{
		"kind": MODEL.WEVT_CLOCK_MINUTE_CHANGED,
		"minute": ClockTotalMinute(_clock),
		"day": int(_clock["days"]),
		"restored": true,
	}])


## ---- 世界事件排班（Runtime 由 sim 持有；落点/落地/骰子/小时尺全部端口注入） ----

# 装配排班,config 是地图里的 world_events 段 .
func SetupWorldEvents(config: Dictionary) -> void:
	runtimeConfig = config.duplicate(true)
	runtime = null
	weatherSig = ""
	state[MODEL.WKEY_WORLD_EVENTS] = EmptyWorldEventsDoc()
	if config.is_empty():
		return
	runtime = RUNTIME_SCRIPT.new()
	var _ports := {
		"pickWeather": Callable(self, "PickWeatherCell"),
		"pickDisaster": Callable(self, "PickDisasterCell"),
		"triggerDisaster": Callable(self, "TriggerDisasterAtPort"),
		"hourSeconds": Callable(self, "HourSeconds"),
		"rng": rngStreams["events"],
	}
	runtime.Setup(config, _ports)
	runtime.WorldEvent.connect(OnRuntimeText)
	state[MODEL.WKEY_WORLD_EVENTS] = runtime.StateDoc()


# 排班件引用（RefCounted .
func WorldEvents() -> RefCounted:
	return runtime


# 激活天气 .
func ActiveWeather() -> Array:
	return runtime.ActiveWeather() if runtime != null else []


# 调试/探针,钉一种天气（规则与旧 debug_set_weather 同口径） .
func DebugSetWeather(kind: String, cell: Vector2i, radius: int = 60,
		durationHours: float = 6.0) -> void:
	if runtime == null:
		return
	runtime.DebugSetWeather(kind, cell, radius, durationHours)
	state[MODEL.WKEY_WEATHER] = {"entries": runtime.ActiveWeather().duplicate(true)}


# 天气件查询的三条只读口（lamps）,排班件不在时按最保守值回答 .
func RainAllowsLightning(kind: String) -> bool:
	return runtime != null and bool(runtime.RainAllowsLightning(kind))


# 雨allowsthunder .
func RainAllowsThunder(kind: String) -> bool:
	return runtime != null and bool(runtime.RainAllowsThunder(kind))


# thunderchance .
func ThunderChance() -> float:
	return runtime.ThunderChance() if runtime != null else 0.08


# 报告thunder .
func ReportThunder(cell: Vector2i, radius: int = 2) -> void:
	if runtime != null:
		runtime.ReportDisaster("thunder", cell, radius)


# 给排班挑落点,随机陆地格，避开深水与城镇/矿洞九宫格 .
func PickDisasterCell(rng: RandomNumberGenerator, disasterKind := "") -> Vector2i:
	var _fallback := Vector2i(-1, -1)
	var _objectsByCell: Dictionary = store.ByCell() if store != null else {}
	for _attempt in 80:
		var _cell := Vector2i(
			rng.randi_range(0, maxi(MapW - 1, 0)),
			rng.randi_range(0, maxi(MapH - 1, 0)))
		if not LOGIC.InBounds(_cell, MapW, MapH):
			continue
		if LOGIC.TerrainAt(worldMap, _cell) == WORLD_MODEL.WATER:
			continue
		var _blocked := false
		for _oy in range(-1, 2):
			for _ox in range(-1, 2):
				var _obj: Dictionary = _objectsByCell.get(_cell + Vector2i(_ox, _oy), {})
				if _obj.is_empty():
					continue
				var _kind := str(_obj.get("type", ""))
				if _kind == "town" or _kind == "mine":
					_blocked = true
		if _blocked:
			continue
		if _fallback.x < 0:
			_fallback = _cell
		if disasterKind == "typhoon" and not AreaHasLiftable(_cell, 3):
			continue
		return _cell
	return _fallback


# 台风可卷判定（排班挑落点用）,树问视图端口（已采/已卷走的树不算，物件件才有这本账） .
func AreaHasLiftable(center: Vector2i, radius: int) -> bool:
	var _treePort: Variant = ports.get("areaHasTree", null)
	var _hasTreePort := _treePort is Callable and (_treePort as Callable).is_valid()
	if _hasTreePort and bool((_treePort as Callable).call(center, radius)):
		return true
	var _objectsByCell: Dictionary = store.ByCell() if store != null else {}
	var _liftPort: Variant = ports.get("windLiftable", null)
	var _usePort := _liftPort is Callable and (_liftPort as Callable).is_valid()
	for _dy in range(-radius, radius + 1):
		for _dx in range(-radius, radius + 1):
			var _cell := center + Vector2i(_dx, _dy)
			if not LOGIC.InBounds(_cell, MapW, MapH):
				continue
			if not _hasTreePort and LOGIC.ForestTreeHash(worldMap, _cell) >= 0:
				return true
			var _obj: Dictionary = _objectsByCell.get(_cell, {})
			if _obj.is_empty():
				continue
			if _usePort and bool((_liftPort as Callable).call(_obj)):
				return true
	return false


# 给排班的下雨落点,随便一块陆地，不躲城镇（天上下雨不看城里城外） .
func PickWeatherCell(rng: RandomNumberGenerator) -> Vector2i:
	for _attempt in 60:
		var _cell := Vector2i(
			rng.randi_range(0, maxi(MapW - 1, 0)),
			rng.randi_range(0, maxi(MapH - 1, 0)))
		if not LOGIC.InBounds(_cell, MapW, MapH):
			continue
		if LOGIC.TerrainAt(worldMap, _cell) == WORLD_MODEL.WATER:
			continue
		return _cell
	return Vector2i(-1, -1)


# 排班落地口,sim 只发事件（S7 之前由视图收事件转灾件），不碰灾状态 .
func TriggerDisasterAtPort(kind: StringName, center: Vector2i, radius: int,
		durationHours: float = 0.0) -> void:
	QueueEvent({
		"kind": MODEL.WEVT_DISASTER_STARTED,
		"disaster": str(kind), "center": center, "radius": radius,
		"durationHours": durationHours,
	})


# 当runtime文本 .
func OnRuntimeText(text: String) -> void:
	QueueEvent({"kind": MODEL.WEVT_WORLD_EVENT_TEXT, "text": text})


# tick 内产生的副作用事件并入本拍返回 .
func QueueEvent(event: Dictionary) -> void:
	if inTick:
		pendingEvents.append(event)
		return
	EventsOut.emit([event])


# 恢复runtime .
func RestoreRuntime() -> void:
	if runtimeConfig.is_empty():
		return
	runtime = RUNTIME_SCRIPT.new()
	var _ports := {
		"pickWeather": Callable(self, "PickWeatherCell"),
		"pickDisaster": Callable(self, "PickDisasterCell"),
		"triggerDisaster": Callable(self, "TriggerDisasterAtPort"),
		"hourSeconds": Callable(self, "HourSeconds"),
		"rng": rngStreams["events"],
		"skipBuild": true,
	}
	runtime.Setup(runtimeConfig, _ports)
	runtime.WorldEvent.connect(OnRuntimeText)
	runtime.LoadState(DictAt(MODEL.WKEY_WORLD_EVENTS))
	state[MODEL.WKEY_WORLD_EVENTS] = runtime.StateDoc()


# empty世界eventsdoc .
func EmptyWorldEventsDoc() -> Dictionary:
	return {
		"nowHour": 0.0, "timelineIndex": 0, "cycleBase": 0,
		"periods": [], "weatherPeriods": [], "weatherSets": [],
	}


## ---- S3 命令实现 ----

# cmd揭示 .
func CmdReveal(cmd: Dictionary) -> Dictionary:
	var _cell := CellOf(cmd.get("cell", cmd.get("center", null)))
	if _cell.is_empty():
		return Fail(MODEL.ERR_BAD_COMMAND)
	var _radius := int(cmd.get("radius", revealRadius))
	var _animate := bool(cmd.get("animate", true))
	var _touched := RevealAround(Vector2i(int(_cell[0]), int(_cell[1])), maxi(_radius, 1), _animate)
	return Ok({"cells": _touched.size()})


# cmd揭示buildings .
func CmdRevealBuildings(cmd: Dictionary) -> Dictionary:
	var _touched := RevealBuildings(bool(cmd.get("animate", false)))
	return Ok({"cells": _touched.size()})


# cmd时钟控制 .
func CmdClockControl(cmd: Dictionary) -> Dictionary:
	var _action := str(cmd.get("action", ""))
	if _action == "start":
		StartClock(float(cmd.get("initialHours", -1.0)))
	elif _action == "stop":
		StopClock()
	elif _action == "battlePause":
		SetBattlePaused(bool(cmd.get("paused", false)))
	elif _action == "setDayNight":
		SetDayNight(float(cmd.get("dayMinutes", 0.0)), float(cmd.get("nightMinutes", 0.0)))
	else:
		return Fail(MODEL.ERR_BAD_COMMAND)
	return Ok({"clock": DictAt(PROTOCOL.STATE_CLOCK)})


# 制造capabilities .
func CraftCapabilities() -> Array:
	var _raw: Variant = state.get(MODEL.WKEY_CRAFT_CAPABILITIES, [])
	return (_raw as Array).duplicate() if _raw is Array else []


# 是否有制造capability .
func HasCraftCapability(capability: String) -> bool:
	return CraftCapabilities().has(capability.strip_edges())


# 添加制造capability .
func AddCraftCapability(capability: String) -> bool:
	var _key := capability.strip_edges()
	var _values := CraftCapabilities()
	if _key.is_empty() or _values.has(_key):
		return false
	_values.append(_key)
	StoreCraftCapabilities(_values)
	return true


# 移除制造capability .
func RemoveCraftCapability(capability: String) -> bool:
	var _key := capability.strip_edges()
	var _values := CraftCapabilities()
	if not _values.has(_key):
		return false
	_values.erase(_key)
	StoreCraftCapabilities(_values)
	return true


# 清空制造capabilities .
func ClearCraftCapabilities() -> bool:
	if CraftCapabilities().is_empty():
		return false
	StoreCraftCapabilities([])
	return true


# cmd制造capability .
func CmdCraftCapability(cmd: Dictionary) -> Dictionary:
	var _action := str(cmd.get("action", ""))
	var _capability := str(cmd.get("capability", "")).strip_edges()
	if _action in ["add", "remove"] and _capability.is_empty():
		return Fail(MODEL.ERR_BAD_COMMAND)
	match _action:
		"add":
			AddCraftCapability(_capability)
		"remove":
			RemoveCraftCapability(_capability)
		"clear":
			ClearCraftCapabilities()
		_:
			return Fail(MODEL.ERR_BAD_COMMAND)
	EmitStateChanged([MODEL.WKEY_CRAFT_CAPABILITIES])
	return Ok({"craftCapabilities": CraftCapabilities()})


# 仓库制造capabilities .
func StoreCraftCapabilities(values: Array) -> void:
	state[MODEL.WKEY_CRAFT_CAPABILITIES] = values.duplicate()
	BumpRev()


# cmdtrigger天灾 .
func CmdTriggerDisaster(cmd: Dictionary) -> Dictionary:
	var _kind := str(cmd.get("disaster", cmd.get("kindName", "")))
	if _kind.is_empty():
		return Fail(MODEL.ERR_BAD_COMMAND)
	var _cell := CellOf(cmd.get("cell", cmd.get("center", null)))
	if _cell.is_empty():
		return Fail(MODEL.ERR_BAD_COMMAND)
	TriggerDisasterAtPort(StringName(_kind), Vector2i(int(_cell[0]), int(_cell[1])),
		int(cmd.get("radius", 3)), float(cmd.get("durationHours", 0.0)))
	return Ok({})


# cmd设置天气 .
func CmdSetWeather(cmd: Dictionary) -> Dictionary:
	var _kind := str(cmd.get("weather", cmd.get("weatherKind", "")))
	if _kind.is_empty():
		return Fail(MODEL.ERR_BAD_COMMAND)
	var _cell := CellOf(cmd.get("cell", null))
	if _cell.is_empty():
		return Fail(MODEL.ERR_BAD_COMMAND)
	DebugSetWeather(_kind, Vector2i(int(_cell[0]), int(_cell[1])),
		int(cmd.get("radius", 60)), float(cmd.get("durationHours", 6.0)))
	return Ok({})


## ---- S4：主角/队伍逻辑格 + 寻路命令（唯一所有者） ----

# 英雄当前格（Vector2i） .
func HeroCellValue() -> Vector2i:
	var _cell := CellOf(DictAt(PROTOCOL.STATE_HERO).get("cell", null))
	if _cell.is_empty():
		return Vector2i(-1, -1)
	return Vector2i(int(_cell[0]), int(_cell[1]))


# 当前控制角色 id（party.controlled_id） .
func ControlledIdValue() -> String:
	return str(DictAt(MODEL.WKEY_PARTY).get("controlledId", HERO_ID))


# 队伍格只读表（hero_id → Vector2i）,与 party.members 同一份数据，按需转成格类型 .
func MemberCellsMap() -> Dictionary:
	var _out: Dictionary = {}
	var _members: Dictionary = DictAt(MODEL.WKEY_PARTY).get("members", {})
	for _rawId in _members.keys():
		var _row: Dictionary = _members[_rawId] if _members[_rawId] is Dictionary else {}
		var _cell := CellOf(_row.get("cell", null))
		if _cell.is_empty():
			continue
		_out[str(_rawId)] = Vector2i(int(_cell[0]), int(_cell[1]))
	return _out


# 队伍行为只读表（hero_id → hold/follow） .
func MemberAIMap() -> Dictionary:
	var _out: Dictionary = {}
	var _members: Dictionary = DictAt(MODEL.WKEY_PARTY).get("members", {})
	for _rawId in _members.keys():
		var _row: Dictionary = _members[_rawId] if _members[_rawId] is Dictionary else {}
		_out[str(_rawId)] = str(_row.get("ai", "hold"))
	return _out


# 点怪交战意图（怪 id .
func PendingEncounter() -> String:
	return PendingEncounterId


# 名单清洗 + 队员落位,主控格跟英雄格 .
func AssignMemberCells(roster: Array) -> Dictionary:
	if not loaded:
		return {}
	var _party: Dictionary = DictAt(MODEL.WKEY_PARTY)
	var _members: Dictionary = {}
	var _rawMembers: Variant = _party.get("members", {})
	if _rawMembers is Dictionary:
		_members = _rawMembers
	var _ids: Array = []
	for _rawId in roster:
		_ids.append(str(_rawId))
	for _rawId in _members.keys():
		if not _ids.has(str(_rawId)):
			_members.erase(_rawId)
	var _controlled := str(_party.get("controlledId", HERO_ID))
	var _hero := HeroCellValue()
	if not _controlled.is_empty():
		var _row: Dictionary = _members.get(_controlled, {}) if _members.get(_controlled) is Dictionary else {}
		_row["cell"] = [_hero.x, _hero.y]
		_members[_controlled] = _row
	var _used: Dictionary = {_hero: true}
	for _rawId in _ids:
		var _id := str(_rawId)
		if _id == _controlled or not _members.has(_id):
			continue
		var _keptRow: Dictionary = _members[_id] if _members[_id] is Dictionary else {}
		var _kept := CellAny(_keptRow.get("cell", null))
		if _kept.x >= 0 and _kept != _hero:
			_used[_kept] = true
	for _rawId in _ids:
		var _id := str(_rawId)
		if _id == _controlled:
			continue
		if _members.has(_id):
			var _row: Dictionary = _members[_id] if _members[_id] is Dictionary else {}
			var _kept := CellAny(_row.get("cell", null))
			if _kept.x >= 0 and _kept != _hero:
				continue
		var _cell := NearestOpenCell(_hero)
		for _rawOff in FOLLOWER_OFFSETS:
			var _offset: Vector2i = _rawOff
			var _candidate := _hero + _offset
			if not _used.has(_candidate) and LOGIC.InBounds(_candidate, MapW, MapH) \
					and not IsSolid(_candidate):
				_cell = _candidate
				break
		var _rowNew: Dictionary = _members.get(_id, {}) if _members.get(_id) is Dictionary else {}
		_rowNew["cell"] = [_cell.x, _cell.y]
		if not _rowNew.has("ai"):
			_rowNew["ai"] = "hold"
		_members[_id] = _rowNew
		_used[_cell] = true
	_party["members"] = _members
	state[MODEL.WKEY_PARTY] = _party
	return MemberCellsMap()


# 最近的可走格（逐圈找）,出生格被建筑占住时用，最远 SPAWN_SHIFT_RING 圈 .
func NearestOpenCell(cell: Vector2i) -> Vector2i:
	for _ring in range(1, SPAWN_SHIFT_RING + 1):
		for _dy in range(-_ring, _ring + 1):
			for _dx in range(-_ring, _ring + 1):
				if maxi(absi(_dx), absi(_dy)) != _ring:
					continue
				var _cand := cell + Vector2i(_dx, _dy)
				if not LOGIC.InBounds(_cand, MapW, MapH):
					continue
				if IsSolid(_cand):
					continue
				return _cand
	return cell


# A 范围,cells 为可达格集合,edges 为补红边的不可走格（探针与视图画层共用） .
func QueryMoveRange(start: Vector2i) -> Dictionary:
	if grid == null or not gridReady:
		return {"cells": {}, "edges": {}}
	var _cells := LOGIC.ComputeMoveRange(start, grid, gatePairs, MapW, MapH, MOVE_RANGE)
	var _edges := LOGIC.BlockedEdgeCells(_cells, start, grid, MapW, MapH, MOVE_RANGE)
	return {"cells": _cells, "edges": _edges}


# 全图 A* 查询（预览/跟随补路）,预算 ≤ 0 不限展开格数 .
func QueryPath(from: Vector2i, to: Vector2i, budget: int = -1) -> Array:
	if grid == null or not gridReady:
		return []
	return LOGIC.FindPath(from, to, grid, gatePairs, worldMap, MapW, MapH,
		TileSize(), budget)


# 点怪接近格（正交 4 格里离英雄最近的可走格） .
func MonsterApproachCell(cell: Vector2i) -> Vector2i:
	var _obj := MonsterObjAt(cell)
	if _obj.is_empty():
		return cell
	var _hero := HeroCellValue()
	var _best := Vector2i(-1, -1)
	var _bestDist := 1 << 30
	for _rawOff in DIRECT_NEIGHBORS:
		var _offset: Vector2i = _rawOff
		var _near := cell + _offset
		if not LOGIC.InBounds(_near, MapW, MapH):
			continue
		if IsSolid(_near):
			continue
		var _dist := absi(_near.x - _hero.x) + absi(_near.y - _hero.y)
		if _dist < _bestDist:
			_best = _near
			_bestDist = _dist
	return _best


# 直走顶怪,被挡方向（屏幕向量）上点积最大的那格怪；只认共享一条边的正交邻格 .
func BumpMonster(dir: Vector2) -> Dictionary:
	if dir.length() <= 0.0001:
		return {}
	var _dirN := dir.normalized()
	var _hero := HeroCellValue()
	var _best: Dictionary = {}
	var _bestDot := 0.3
	for _rawOff in DIRECT_NEIGHBORS:
		var _offset: Vector2i = _rawOff
		var _monster := MonsterObjAt(_hero + _offset)
		if _monster.is_empty():
			continue
		var _stepScreen := Vector2(float(_offset.x - _offset.y),
			float(_offset.x + _offset.y) * 0.5).normalized()
		var _dot := _stepScreen.dot(_dirN)
		if _dot > _bestDot:
			_bestDot = _dot
			_best = _monster
	return _best


# 分帧寻路任务是否还在算（视图用它决定镜头是否先停在原地） .
func PathPending() -> bool:
	return not pathJob.is_empty()


# 发起寻路的网格修订号（视图在发 move 命令前设置 .
func PathRev() -> int:
	return pathRev


# 设置路径rev .
func SetPathRev(value: int) -> void:
	pathRev = value


# 每帧推一片窗口 A*,算完发 hero_path_started/hero_blocked .
func TickPathJob(budgetUsec: int = PATH_STEP_BUDGET_US) -> Dictionary:
	if pathJob.is_empty():
		return {"pending": false}
	var _state: Dictionary = pathJob.get("state", {})
	if _state.is_empty():
		pathJob = {}
		return {"pending": false}
	if not LOGIC.WindowSearchStep(_state, maxi(maxi(budgetUsec, int(pathJob.get("stepUs", 0))), 1)):
		return {"pending": true}
	pathJob = {}
	return FinishWindowSearch(_state)


# 立即把剩余预算跑完（点击同步算路的兜底入口） .
func FinishPathJob() -> Dictionary:
	if pathJob.is_empty():
		return {"pending": false}
	var _state: Dictionary = pathJob.get("state", {})
	pathJob = {}
	if _state.is_empty():
		return {"pending": false}
	var _guard := 0
	while not bool(_state.get("done", false)) and _guard < 200000:
		LOGIC.WindowSearchStep(_state, PATH_STEP_BUDGET_US * 8)
		_guard += 1
	return FinishWindowSearch(_state)


# 作废进行中的寻路任务（换目标/传送/网格改动） .
func CancelPathJob() -> void:
	pathJob = {}


# 加载期落英雄格（不发事件,不 bump rev）,出生格与 B4 恢复格由视图装载时灌入 .
func SetHeroCell(cell: Vector2i) -> void:
	var _hero: Dictionary = DictAt(PROTOCOL.STATE_HERO)
	_hero["cell"] = [cell.x, cell.y]
	_hero["path"] = []
	_hero["pathI"] = 0
	_hero["stepT"] = 0.0
	state[PROTOCOL.STATE_HERO] = _hero
	PendingEncounterId = ""
	pathJob = {}


# cmd控制切换 .
func CmdControlSwitch(cmd: Dictionary) -> Dictionary:
	var _id := str(cmd.get("heroId", ""))
	var _party: Dictionary = DictAt(MODEL.WKEY_PARTY)
	if _id.is_empty() or _id == str(_party.get("controlledId", HERO_ID)):
		return Ok({"cell": CellWire(HeroCellValue()),
			"controlledId": ControlledIdValue()})
	var _rosterValue: Variant = cmd.get("roster", [])
	var _roster: Array = _rosterValue if _rosterValue is Array else []
	# 名单非空时只认名单内的 id：不在名单的人不能接管控制权（与视图旧口径一致）。
	if not _roster.is_empty():
		var _listed := false
		for _rawId in _roster:
			if str(_rawId) == _id:
				_listed = true
				break
		if not _listed:
			return Fail(MODEL.ERR_NOT_OWNER)
	AssignMemberCells(_roster)
	_party = DictAt(MODEL.WKEY_PARTY)
	var _members: Dictionary = _party.get("members", {})
	var _hero := HeroCellValue()
	var _oldId := str(_party.get("controlledId", HERO_ID))
	var _oldRow: Dictionary = _members.get(_oldId, {}) if _members.get(_oldId) is Dictionary else {}
	_oldRow["cell"] = [_hero.x, _hero.y]
	_members[_oldId] = _oldRow
	_party["members"] = _members
	_party["controlledId"] = _id
	state[MODEL.WKEY_PARTY] = _party
	var _newRow: Dictionary = _members.get(_id, {}) if _members.get(_id) is Dictionary else {}
	var _target := CellAny(_newRow.get("cell", null))
	if _target.x < 0:
		_target = _hero
	var _heroRow: Dictionary = DictAt(PROTOCOL.STATE_HERO)
	_heroRow["cell"] = [_target.x, _target.y]
	_heroRow["path"] = []
	_heroRow["pathI"] = 0
	_heroRow["stepT"] = 0.0
	state[PROTOCOL.STATE_HERO] = _heroRow
	PendingEncounterId = ""
	pathJob = {}
	BumpRev()
	EmitStateChanged(["hero", "party"])
	EventsOut.emit([{"kind": MODEL.WEVT_HERO_MOVED, "cell": [_target.x, _target.y],
		"facing": int(_heroRow.get("facing", -1))}])
	return Ok({"cell": [_target.x, _target.y], "controlledId": _id,
		"members": MemberCellsMap()})


# cmdmemberai .
func CmdMemberAI(cmd: Dictionary) -> Dictionary:
	var _id := str(cmd.get("heroId", ""))
	if _id.is_empty():
		return Fail(MODEL.ERR_BAD_COMMAND)
	var _mode := str(cmd.get("mode", "hold"))
	var _party: Dictionary = DictAt(MODEL.WKEY_PARTY)
	var _members: Dictionary = _party.get("members", {})
	var _row: Dictionary = _members.get(_id, {}) if _members.get(_id) is Dictionary else {}
	_row["ai"] = _mode
	if not _row.has("cell"):
		var _hero := HeroCellValue()
		_row["cell"] = [_hero.x, _hero.y]
	_members[_id] = _row
	_party["members"] = _members
	state[MODEL.WKEY_PARTY] = _party
	EmitStateChanged(["party"])
	return Ok({"ai": _mode})


# 分离队员走一格上报,跟随件由视图控制器推进，落格归 sim（只校验界内，走不走得动由控制器判） .
func CmdMemberStep(cmd: Dictionary) -> Dictionary:
	var _id := str(cmd.get("heroId", ""))
	var _cell := CellOf(cmd.get("cell", null))
	if _id.is_empty() or _cell.is_empty():
		return Fail(MODEL.ERR_BAD_COMMAND)
	var _at := Vector2i(int(_cell[0]), int(_cell[1]))
	if not LOGIC.InBounds(_at, MapW, MapH):
		return Fail(MODEL.ERR_OUT_OF_RANGE)
	var _party: Dictionary = DictAt(MODEL.WKEY_PARTY)
	var _members: Dictionary = _party.get("members", {})
	var _row: Dictionary = _members.get(_id, {}) if _members.get(_id) is Dictionary else {}
	var _same := CellEqual(_row.get("cell", null), [_at.x, _at.y])
	_row["cell"] = [_at.x, _at.y]
	if not _row.has("ai"):
		_row["ai"] = "hold"
	_members[_id] = _row
	_party["members"] = _members
	state[MODEL.WKEY_PARTY] = _party
	if _same:
		return Ok({})
	EventsOut.emit([{"kind": MODEL.WEVT_MEMBER_MOVED, "heroId": _id,
		"cell": [_at.x, _at.y]}])
	return Ok({})


# cmdquery移动范围 .
func CmdQueryMoveRange(cmd: Dictionary) -> Dictionary:
	var _cell := CellOf(cmd.get("start", cmd.get("cell", null)))
	if _cell.is_empty():
		return Fail(MODEL.ERR_BAD_COMMAND)
	var _start := Vector2i(int(_cell[0]), int(_cell[1]))
	if not LOGIC.InBounds(_start, MapW, MapH):
		return Fail(MODEL.ERR_OUT_OF_RANGE)
	return Ok(QueryMoveRange(_start))


# cmdquery路径 .
func CmdQueryPath(cmd: Dictionary) -> Dictionary:
	var _from := CellAny(cmd.get("from", null))
	var _to := CellAny(cmd.get("to", null))
	if _from.x < 0 or _to.x < 0:
		return Fail(MODEL.ERR_BAD_COMMAND)
	if not LOGIC.InBounds(_from, MapW, MapH) or not LOGIC.InBounds(_to, MapW, MapH):
		return Fail(MODEL.ERR_OUT_OF_RANGE)
	var _path := QueryPath(_from, _to, int(cmd.get("budget", -1)))
	return Ok({"path": CellsWire(_path)})


# 起步,落账 hero.path 并发 hero_path_started（视图据此把路径交给控制器） .
func BeginHeroPath(path: Array, turn: bool, fallback := false) -> Dictionary:
	var _wire := CellsWire(path)
	var _hero: Dictionary = DictAt(PROTOCOL.STATE_HERO)
	_hero["path"] = _wire
	_hero["pathI"] = 0
	_hero["stepT"] = 0.0
	state[PROTOCOL.STATE_HERO] = _hero
	BumpRev()
	EmitStateChanged(["hero"])
	EventsOut.emit([{"kind": MODEL.WEVT_HERO_PATH_STARTED, "path": _wire,
		"turn": turn, "fallback": fallback}])
	return {"path": _wire, "target": _wire[_wire.size() - 1], "turn": turn,
		"fallback": fallback}


# 分帧任务收尾,拿到路就起步，拿不到发 hero_blocked（视图提示"走不过去"） .
func FinishWindowSearch(state: Dictionary) -> Dictionary:
	var _path := LOGIC.WindowSearchPath(state)
	var _hero := HeroCellValue()
	if _path.size() < 2 or (_path[0] as Vector2i) != _hero:
		EventsOut.emit([{"kind": MODEL.WEVT_HERO_BLOCKED, "cell": CellWire(_hero)}])
		return {"pending": false, "blocked": true}
	var _atCell: Vector2i = state.get("at", _hero)
	var _enterCell: Vector2i = state.get("enter", Vector2i(-1, -1))
	return BeginHeroPath(WithEnterStep(_path, _atCell, _enterCell),
		true, bool(state.get("fallback", false)))


# 点格上的怪 id（没有空串） .
func MonsterIdAt(cell: Vector2i) -> String:
	var _obj := MonsterObjAt(cell)
	if _obj.is_empty():
		return ""
	return str(_obj.get("id", ""))


# 怪物objat .
func MonsterObjAt(cell: Vector2i) -> Dictionary:
	if store == null:
		return {}
	var _obj: Dictionary = store.At(cell)
	if _obj.is_empty() or str(_obj.get("type", "")) != "monster":
		return {}
	return _obj


# 地形可走判定（大地图点选的先验口径）,越界/网格未就绪视为不可走 .
func CellWalkable(cell: Vector2i) -> bool:
	if not LOGIC.InBounds(cell, MapW, MapH) or grid == null or not gridReady:
		return false
	if not grid.is_point_solid(cell):
		return true
	return not MonsterObjAt(cell).is_empty()


# 是否solid .
func IsSolid(cell: Vector2i) -> bool:
	if grid != null and gridReady:
		return grid.is_point_solid(cell)
	return blocked.has(CellKey(cell.x, cell.y))


# 设置待处理遭遇 .
func SetPendingEncounter(id: String) -> void:
	PendingEncounterId = id
	var _encounter: Dictionary = DictAt(MODEL.WKEY_ENCOUNTER)
	_encounter["pendingMonsterId"] = id
	state[MODEL.WKEY_ENCOUNTER] = _encounter


# 落地结算,身边（八方）就是记下的那只怪才算命中，返回其 id .
func TakeEncounterResult(cell: Vector2i) -> String:
	var _wanted := PendingEncounterId
	SetPendingEncounter("")
	if _wanted.is_empty():
		return ""
	for _rawOff in AROUND_NEIGHBORS:
		var _offset: Vector2i = _rawOff
		var _monster := MonsterObjAt(cell + _offset)
		if not _monster.is_empty() and str(_monster.get("id", "")) == _wanted:
			return _wanted
	return ""


# 格wire .
func CellWire(cell: Vector2i) -> Array:
	return [cell.x, cell.y]


# 格wire .
func CellsWire(cells: Array) -> Array:
	var _out: Array = []
	for _raw in cells:
		if _raw is Vector2i:
			var _cell: Vector2i = _raw
			_out.append([_cell.x, _cell.y])
	return _out


# 寻路窗口参数,认 Rect2i / {x,y,w,h} / [x,y,w,h] .
func RectOf(value: Variant) -> Rect2i:
	if value is Rect2i:
		var _rect: Rect2i = value
		return _rect
	if value is Rect2:
		var _rectF: Rect2 = value
		return Rect2i(int(_rectF.position.x), int(_rectF.position.y),
			int(_rectF.size.x), int(_rectF.size.y))
	if value is Dictionary:
		var _dict: Dictionary = value
		return Rect2i(int(_dict.get("x", 0)), int(_dict.get("y", 0)),
			int(_dict.get("w", 0)), int(_dict.get("h", 0)))
	if value is Array:
		var _arr: Array = value
		if _arr.size() >= 4:
			return Rect2i(int(_arr[0]), int(_arr[1]), int(_arr[2]), int(_arr[3]))
	return Rect2i()


## ---- 账本端口（天数 / 拆件 / 补刷） ----

# ledgerdaynow .
func LedgerDayNow() -> int:
	var _portValue: Variant = ports.get("clockDay", null)
	if _portValue is Callable and (_portValue as Callable).is_valid():
		return maxi(0, int((_portValue as Callable).call()))
	return maxi(0, int(DictAt(PROTOCOL.STATE_CLOCK).get("days", 0)))


# ledgerdespawnnow .
func LedgerDespawnNow(cell: Vector2i) -> bool:
	return DespawnObject(cell)


# 补刷落点同生成期口径,森林树格上不补（树不在仓库，靠树哈希判） .
func LedgerSpawnNow(cell: Vector2i, data: Dictionary) -> bool:
	if LOGIC.ForestTreeHash(worldMap, cell) >= 0:
		return false
	return SpawnObject(&"monster", cell, data)


# 视图在 S2 仍持有英雄格 .
func HeroCellNow() -> Array:
	var _stateCell := CellOf(DictAt(PROTOCOL.STATE_HERO).get("cell", null))
	if not _stateCell.is_empty():
		return _stateCell
	var _portValue: Variant = ports.get("heroCell", null)
	if _portValue is Callable and (_portValue as Callable).is_valid():
		return CellOf((_portValue as Callable).call())
	return _stateCell


# cmdspawn .
func CmdSpawn(cmd: Dictionary) -> Dictionary:
	var _objectKind := str(cmd.get("objectKind", cmd.get("spawnKind", "")))
	if _objectKind.is_empty():
		return Fail(MODEL.ERR_BAD_COMMAND)
	var _cell := CellOf(cmd.get("cell", null))
	if _cell.is_empty():
		return Fail(MODEL.ERR_BAD_COMMAND)
	var _dataValue: Variant = cmd.get("data", {})
	var _data: Dictionary = {}
	if _dataValue is Dictionary:
		_data = _dataValue
	var _at := Vector2i(int(_cell[0]), int(_cell[1]))
	if not SpawnObject(StringName(_objectKind), _at, _data):
		return Fail(MODEL.ERR_BLOCKED)
	var _spawned: Dictionary = {}
	if store != null:
		_spawned = store.At(_at)
	return Ok({"id": str(_spawned.get("id", ""))})


# cmddespawn .
func CmdDespawn(cmd: Dictionary) -> Dictionary:
	var _cell := CellOf(cmd.get("cell", null))
	if _cell.is_empty():
		return Fail(MODEL.ERR_BAD_COMMAND)
	if not DespawnObject(Vector2i(int(_cell[0]), int(_cell[1]))):
		return Fail(MODEL.ERR_NO_TARGET)
	return Ok({})


# 移动类命令的前置闸门,战斗中让位,非控制英雄拒绝,雷击定身期间不受理 .
func MovementGate(cmd: Dictionary) -> String:
	if bool(DictAt(MODEL.WKEY_FLAGS).get("battleActive", false)):
		return MODEL.ERR_BATTLE_BUSY
	var _controlled := str(DictAt(MODEL.WKEY_PARTY).get("controlledId", HERO_ID))
	if cmd.has("heroId") and str(cmd.get("heroId", "")) != _controlled:
		return MODEL.ERR_NOT_OWNER
	if int(DictAt(PROTOCOL.STATE_HERO).get("stunUntilMinute", 0)) > 0:
		return MODEL.ERR_BUSY
	return ""


## ---- 状态骨架 / 校验 ----

# rules的 .
func RulesOf(config: Dictionary) -> Dictionary:
	return {
		"heroSpeedPx": float(config.get("heroSpeedPx", 300.0)),
		"revealEvery": int(config.get("revealEvery", 3)),
		"revealRadius": int(roundf(float(config.get("revealRadius", 0.0)))),
		"npcWalkScale": float(config.get("npcWalkScale", 0.35)),
		"monsterBattleRounds": int(config.get("monsterBattleRounds", 0)),
		"growthEnabled": bool(config.get("growthEnabled", true)),
		"enemyExpEnabled": bool(config.get("enemyExpEnabled", true)),
		"tuning": DupValue(config.get("tuning", {})),
		"aiSettings": DupValue(config.get("aiSettings", {})),
		"dayMinutes": float(config.get("dayMinutes", 0.0)),
		"nightMinutes": float(config.get("nightMinutes", 0.0)),
	}


# 地图状态按引用收（不复制）,objects 必须与仓库 _objects 同一数组，, tiles/starts 也不该在 sim 里再存一份 —— 单一真源，get_state 输出时才深拷贝 .
func NormalizedMap(raw: Dictionary) -> Dictionary:
	return {
		"w": int(raw.get("w", raw.get("width", 0))),
		"h": int(raw.get("h", raw.get("height", 0))),
		"tiles": raw.get("tiles", ""),
		"starts": raw.get("starts", []),
		"objects": raw.get("objects", []),
		"solid": raw.get("solid", []),
	}


# default时钟 .
func DefaultClock(dayMinutes: float, nightMinutes: float, running: bool) -> Dictionary:
	return {
		"seconds": 0.0, "days": 0,
		"dayMinutes": dayMinutes, "nightMinutes": nightMinutes,
		"running": running, "battlePaused": false, "initialized": false,
	}


# default英雄 .
func DefaultHero(cell: Array) -> Dictionary:
	return {
		"id": HERO_ID, "cell": cell, "facing": -1, "stunUntilMinute": 0,
		"path": [], "pathI": 0, "stepT": 0.0,
	}


# defaultflags .
func DefaultFlags() -> Dictionary:
	return {"battleActive": false, "gridRev": 0}


# 旧档/远程进房缺键时补骨架，保证 get_state 始终结构齐全（不覆盖已有值） .
func EnsureSkeleton() -> void:
	if not state.has(MODEL.WKEY_V):
		state[MODEL.WKEY_V] = MODEL.STATE_VERSION
	if not state.has(MODEL.WKEY_RUN):
		state[MODEL.WKEY_RUN] = {"id": "runLocal", "seed": 0, "authority": PROTOCOL.AUTH_LOCAL}
	if not state.has(MODEL.WKEY_CONFIG):
		state[MODEL.WKEY_CONFIG] = RulesOf({})
	if not state.has(MODEL.WKEY_MAP):
		state[MODEL.WKEY_MAP] = NormalizedMap({})
	else:
		var _map: Dictionary = DictAt(MODEL.WKEY_MAP)
		if not _map.has("w"):
			_map["w"] = int(_map.get("width", 0))
		if not _map.has("h"):
			_map["h"] = int(_map.get("height", 0))
		if not _map.has("tiles"):
			_map["tiles"] = ""
		if not _map.has("starts"):
			_map["starts"] = []
		if not _map.has("objects"):
			_map["objects"] = []
		if not _map.has("solid"):
			_map["solid"] = []
		state[MODEL.WKEY_MAP] = _map
	if not state.has(PROTOCOL.STATE_CLOCK):
		state[PROTOCOL.STATE_CLOCK] = DefaultClock(0, 0, true)
	if not state.has(PROTOCOL.STATE_HERO):
		state[PROTOCOL.STATE_HERO] = DefaultHero([0, 0])
	if not state.has(MODEL.WKEY_PARTY):
		state[MODEL.WKEY_PARTY] = {"controlledId": HERO_ID, "members": {}}
	if not state.has(PROTOCOL.STATE_OBJECTS):
		state[PROTOCOL.STATE_OBJECTS] = []
	if not state.has(MODEL.WKEY_NPCS):
		state[MODEL.WKEY_NPCS] = {}
	if not state.has(MODEL.WKEY_MONSTERS):
		state[MODEL.WKEY_MONSTERS] = {}
	if not state.has(PROTOCOL.STATE_FOG):
		state[PROTOCOL.STATE_FOG] = {"w": 0, "h": 0, "bits": ""}
	if not state.has(MODEL.WKEY_RESOURCES):
		state[MODEL.WKEY_RESOURCES] = {"treesRemoved": [], "debris": [], "scorched": []}
	if not state.has(MODEL.WKEY_WEATHER):
		state[MODEL.WKEY_WEATHER] = {"entries": []}
	if not state.has(MODEL.WKEY_DISASTERS):
		state[MODEL.WKEY_DISASTERS] = []
	if not state.has(MODEL.WKEY_WORLD_EVENTS):
		state[MODEL.WKEY_WORLD_EVENTS] = {
			"nowHour": 0.0, "timelineIndex": 0, "cycleBase": 0,
			"periods": [], "weatherPeriods": [], "weatherSets": [],
		}
	if not state.has(MODEL.WKEY_ENCOUNTER):
		state[MODEL.WKEY_ENCOUNTER] = {"pendingMonsterId": ""}
	if not state.has(MODEL.WKEY_FLAGS):
		state[MODEL.WKEY_FLAGS] = DefaultFlags()
	if not state.has(MODEL.WKEY_CRAFT_CAPABILITIES):
		state[MODEL.WKEY_CRAFT_CAPABILITIES] = []


# 重建受阻 .
func RebuildBlocked() -> void:
	blocked.clear()
	var _solidValue: Variant = DictAt(MODEL.WKEY_MAP).get("solid", [])
	if not (_solidValue is Array):
		return
	var _solid: Array = _solidValue
	for _raw in _solid:
		var _cell := CellOf(_raw)
		if _cell.is_empty():
			continue
		blocked[CellKey(int(_cell[0]), int(_cell[1]))] = true


# 开始格 .
func StartCell(mapState: Dictionary) -> Array:
	var _starts: Variant = mapState.get("starts", [])
	if not (_starts is Array) or (_starts as Array).is_empty():
		return [0, 0]
	var _first: Variant = (_starts as Array)[0]
	var _cell := CellOf(_first)
	if not _cell.is_empty():
		return _cell
	if _first is Dictionary:
		var _hero := CellOf((_first as Dictionary).get("hero", null))
		if not _hero.is_empty():
			return _hero
	return [0, 0]


# 格error .
func CellError(cell: Array) -> String:
	var _map: Dictionary = DictAt(MODEL.WKEY_MAP)
	var _width := int(_map.get("w", 0))
	var _height := int(_map.get("h", 0))
	var _x := int(cell[0])
	var _y := int(cell[1])
	if _width > 0 and _height > 0:
		if _x < 0 or _y < 0 or _x >= _width or _y >= _height:
			return MODEL.ERR_OUT_OF_RANGE
	if blocked.has(CellKey(_x, _y)):
		return MODEL.ERR_BLOCKED
	return ""


# S1 占位路径,先 x 后 y 的直线推进（不含起点） .
func LinePath(fromValue: Variant, target: Array) -> Array:
	var _from := CellOf(fromValue)
	if _from.is_empty():
		return []
	var _x := int(_from[0])
	var _y := int(_from[1])
	var _tx := int(target[0])
	var _ty := int(target[1])
	var _path: Array = []
	while _x != _tx:
		_x += 1 if _tx > _x else -1
		_path.append([_x, _y])
	while _y != _ty:
		_y += 1 if _ty > _y else -1
		_path.append([_x, _y])
	return _path


# 格的 .
func CellOf(value: Variant) -> Array:
	if value is Vector2i:
		var _asVector: Vector2i = value
		return [_asVector.x, _asVector.y]
	if value is Array:
		var _arr: Array = value
		if _arr.size() >= 2 and IsNumber(_arr[0]) and IsNumber(_arr[1]):
			return [int(_arr[0]), int(_arr[1])]
		return []
	if value is Dictionary:
		var _dict: Dictionary = value
		if IsNumber(_dict.get("x", null)) and IsNumber(_dict.get("y", null)):
			return [int(_dict.get("x", 0)), int(_dict.get("y", 0))]
	return []


# 英雄格的 Vector2i 视图（内部算法用） .
func HeroVec() -> Vector2i:
	return HeroCellValue()


# 存档读回的城格可能是 Vector2i,[x,y],字典或 "(x, y)" 字符串（run_snapshot 口径）,四种都认 .
func CellAny(value: Variant) -> Vector2i:
	if value is String:
		var _text := (value as String).strip_edges()
		if _text.begins_with("(") and _text.ends_with(")"):
			var _parts := _text.substr(1, _text.length() - 2).split(",", false)
			if _parts.size() >= 2 and _parts[0].strip_edges().is_valid_int() \
					and _parts[1].strip_edges().is_valid_int():
				return Vector2i(int(_parts[0].strip_edges()), int(_parts[1].strip_edges()))
		return Vector2i(-1, -1)
	var _cell := CellOf(value)
	if _cell.is_empty():
		return Vector2i(-1, -1)
	return Vector2i(int(_cell[0]), int(_cell[1]))


# 格equal .
func CellEqual(a: Variant, b: Array) -> bool:
	if b.size() < 2:
		return false
	var _cell := CellOf(a)
	return not _cell.is_empty() and int(_cell[0]) == int(b[0]) and int(_cell[1]) == int(b[1])


# 格键 .
func CellKey(x: int, y: int) -> String:
	return "%d,%d" % [x, y]


## ---- RNG 流 / 修订号 / 返回 ----

# seedrngs .
func SeedRngs(runSeed: int) -> void:
	var _overridesValue: Variant = ports.get("rngSeeds", {})
	var _overrides: Dictionary = {}
	if _overridesValue is Dictionary:
		_overrides = _overridesValue
	rngStreams.clear()
	for _stream in MODEL.RNG_STREAMS:
		var _rng := RandomNumberGenerator.new()
		_rng.seed = DeriveSeed(runSeed, str(_stream))
		var _overrideValue := int(_overrides.get(_stream, 0))
		if _overrideValue != 0:
			_rng.seed = _overrideValue
		rngStreams[str(_stream)] = _rng


# 恢复rngs .
func RestoreRngs() -> void:
	var _states: Dictionary = DictAt(MODEL.WKEY_RNG)
	var _runSeed := int(DictAt(MODEL.WKEY_RUN).get("seed", 0))
	rngStreams.clear()
	for _stream in MODEL.RNG_STREAMS:
		var _rng := RandomNumberGenerator.new()
		var _stateValue: Variant = _states.get(_stream, null)
		if IsNumber(_stateValue):
			_rng.state = int(_stateValue)
		else:
			_rng.seed = DeriveSeed(_runSeed, str(_stream))
		rngStreams[str(_stream)] = _rng


# rngstates .
func RngStates() -> Dictionary:
	var _out := {}
	for _stream in MODEL.RNG_STREAMS:
		var _rng: Variant = rngStreams.get(_stream, null)
		if _rng == null:
			_out[str(_stream)] = 0
		else:
			_out[str(_stream)] = int((_rng as RandomNumberGenerator).state)
	return _out


# deriveseed .
func DeriveSeed(runSeed: int, stream: String) -> int:
	return runSeed + int(MODEL.RNG_SEED_OFFSETS.get(stream, 0))


# 网格rev .
func GridRev() -> int:
	return int(DictAt(MODEL.WKEY_FLAGS).get("gridRev", 0))


# bumprev .
func BumpRev() -> int:
	var _flags: Dictionary = DictAt(MODEL.WKEY_FLAGS)
	var _rev := int(_flags.get("gridRev", 0)) + 1
	_flags["gridRev"] = _rev
	state[MODEL.WKEY_FLAGS] = _flags
	return _rev


# emitstatechanged .
func EmitStateChanged(keys: Array) -> void:
	StateChanged.emit({"rev": GridRev(), "keys": keys})


# ok .
func Ok(data: Dictionary = {}) -> Dictionary:
	return {"ok": true, "error": "", "code": 0, "data": data, "rev": GridRev()}


# fail .
func Fail(err: String) -> Dictionary:
	return {"ok": false, "error": err, "code": MODEL.CodeOf(err), "data": {}, "rev": GridRev()}


## ---- 小工具 ----

# dictat .
func DictAt(key: String) -> Dictionary:
	var _value: Variant = state.get(key, {})
	if _value is Dictionary:
		return _value as Dictionary
	return {}


# dup值 .
func DupValue(value: Variant) -> Variant:
	if value is Dictionary:
		return (value as Dictionary).duplicate(true)
	if value is Array:
		return (value as Array).duplicate(true)
	return value


# 是否number .
func IsNumber(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT
