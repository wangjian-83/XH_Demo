class_name WorldSim
extends "res://Assets/Scripts/Core/authority/WorldAuthority.gd"

## 世界模拟内核（E2-S1 立骨架，E2-S2 接物件/刷怪/账本/行走网格，E2-S3 接雾/时钟/世界事件排班，
## E2-S4 接主角/队伍逻辑格与寻路命令）：
## scene-free，照 GridBattle 形状；地图/仓库/刷怪入口/怪物账本/AStarGrid2D/探索表/时钟/排班/
## 英雄格与队伍格的所有者。视图只发命令（方法或 apply_command）并订阅 events_out；
## 不复制实现，视图侧对应的读写已删。
## 禁碰：任何全局管理器、场景树、输入与操作系统接口；跨域数据一律经 setup 注入。

const MODEL := preload("res://Assets/Scripts/Adventure/sim/WorldSimModelDefine.gd")
const CODEC := preload("res://Assets/Scripts/Adventure/sim/WorldSimCodec.gd")
const LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
const WORLD_MODEL := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
const CLOCK_LOGIC := preload("res://Assets/Scripts/Clock/ClockLogic.gd")
const STORE_SCRIPT := preload("res://Assets/Scripts/Adventure/WorldObjectStore.gd")
const SPAWNER_SCRIPT := preload("res://Assets/Scripts/Adventure/WorldSpawner.gd")
const LEDGER_SCRIPT := preload("res://Assets/Scripts/Adventure/WorldMonsterLedger.gd")
const TEAM_LEDGER_SCRIPT := preload("res://Assets/Scripts/Adventure/WorldTeamLedger.gd")
const ENEMY_GROWTH_SCRIPT := preload("res://Assets/Scripts/Adventure/WorldEnemyGrowth.gd")
const DIG_LEDGER_SCRIPT := preload("res://Assets/Scripts/Adventure/WorldDigLedger.gd")
const RUNTIME_SCRIPT := preload("res://Assets/Scripts/Adventure/WorldEventRuntime.gd")
const SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")
const BRAIN_SCRIPT := preload("res://Assets/Scripts/Adventure/MonsterBrain.gd")
const SCHEDULER_SCRIPT := preload("res://Assets/Scripts/Adventure/MonsterScheduler.gd")
const NPC_BRAIN_SCRIPT := preload("res://Assets/Scripts/Adventure/NpcBrain.gd")

const HERO_ID := "1"

var loaded := false
var state: Dictionary = {}
var ports: Dictionary = {}
## 流名 → RandomNumberGenerator；seed 来自 run seed，state 随 checkpoint 往返。
var rng: Dictionary = {}
## 动态等级：本图开了开关时，补刷按玩家所有上阵角色最高等级 ± 浮动值重算。
var monsterDynamicLevel := false
## 动态等级浮动值（默认 2）。
var monsterDynamicSpread := 2
## 本图怪物等级上下限（0 = 不限制），补刷时动态结果也要夹在这里。
var monsterLevelMin := 0
var monsterLevelMax := 0
## "x,y" → true；S1 只认 map.solid 这个占位封格集（真网格见 _grid）。
var blocked: Dictionary = {}

## ---- S2：世界物件/行走网格所有权 ----
## 地图本身（与视图 map 同一引用）：物件数组即仓库的 _objects，不另抄一份。
var worldMap: Dictionary = {}
var mapW := 0
var mapH := 0
var store = null
var spawner = null
var ledger = null
## 队伍账本：与怪物账本平级，独立订阅仓库信号；只做数据聚合。
var teamLedger = null
## 敌方成长只存当前 sim 内存，不进 _state / objects / 跑局快照。
var enemyGrowth = null
## 挖掘账本：只存当前场景内存 + 跑局快照（有货格、挖空天、已挖次数）。
var digLedger = null
var grid: AStarGrid2D = null
var gatePairs: Array = []
var gridFootprints: Dictionary = {}
var interactShapes: Dictionary = {}
var gridReady := false
var objectEventsBound := false
## 网格分帧建图游标（view 每帧调 grid_build_step 推进，规则全在这里）。
var gridStage := MODEL.WGRID_STAGE_IDLE
var gridScan: Dictionary = {}
var gridDeep: Dictionary = {}
var gridObjects: Array = []
var gridY := 0
var gridObjIndex := 0
var gridDoneCount := 0

## ---- S5a：怪物 AI 所有权 ----
## 执行器与调度器由 sim 持有并驱动；world_view 只注入门面（MonsterWorld）与只读别名。
## brains 的 uid 以 run_id 为前缀，跨图唯一。
var monsterFacade = null
var monsterSettings: Dictionary = {}
var aiService = null
var monsterBrains: Dictionary = {}
var monsterScheduler = null
var monsterAiTimer := 0.0
var monsterUidPrefix := "monster:local"


## 装配怪物 AI：facade = 视图构建的 MonsterWorld（Callable 门面）；
## settings = aiSettings.json 口径；ai_service = 可选 AI 服务（一期视图注入 AIMgr）。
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


func MonsterBrains() -> Dictionary:
	return monsterBrains


func MonsterScheduler():
	return monsterScheduler


## 每帧驱动：按节拍同步活跃窗，再交给调度器推进思考/移动。
func TickMonsterAI(delta: float) -> void:
	if not loaded or monsterFacade == null or monsterScheduler == null:
		return
	monsterAiTimer -= delta
	if monsterAiTimer <= 0.0:
		monsterAiTimer = float(monsterSettings.get("MONSTERAISYNCSECONDS", 0.5))
		SyncMonsterBrains()
	monsterScheduler.Tick(delta)


## 活跃窗 = 账本圈定（与视图旧口径一致）：进窗建执行器，出窗收执行器。
func SyncMonsterBrains() -> void:
	if ledger == null or store == null or monsterFacade == null:
		return
	var _heroArr := HeroCellNow()
	if _heroArr.size() < 2:
		return
	var _hero := Vector2i(int(_heroArr[0]), int(_heroArr[1]))
	var _ids: Array = ledger.ActiveWindowIds(_hero)
	var _keep: Dictionary = {}
	var _defaultAi := str(monsterSettings.get("MONSTERAIDEFAULT", "monsterGuardBt"))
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


## 收执行器。recall=true 用于"出活跃窗"：先把追出去的怪传回本次追逐起点/最近空格，
## 再隐藏回收；死亡拆件与退图收尾传 false，不搬已经消失的物件。
func DropMonsterBrain(id: String, recall := false) -> void:
	var _brain = monsterBrains.get(id)
	if _brain != null:
		if recall:
			_brain.RecallBeforeDrop()
		_brain.Dispose()
	monsterBrains.erase(id)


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


## ---- S5b：NPC AI 所有权（脑归 sim，unit 与表现仍归视图） ----
var npcBrain = null


## 装配 NPC 脑：facade = 视图构建的 NpcWorld；settings = aiSettings.json 口径。
func SetupNpcAI(facade, settings: Dictionary) -> void:
	npcBrain = NPC_BRAIN_SCRIPT.new()
	npcBrain.Setup(facade)
	npcBrain.ApplySettings(settings.duplicate(true) if settings != null else {})


func NpcBrain():
	return npcBrain


func TickNpcAI(unit: Dictionary, delta: float) -> void:
	if npcBrain != null:
		npcBrain.TickNpcAI(unit, delta)


func NpcAIFallback(unit: Dictionary, delta: float) -> void:
	if npcBrain != null:
		npcBrain.NpcAIFallback(unit, delta)


func TickNpcPerception(units: Dictionary) -> void:
	if npcBrain == null or units.is_empty():
		return
	for _key in units.keys():
		npcBrain.TickPerception(units[_key])


func NpcWitnessBattle(units: Dictionary, at: Vector2i) -> void:
	if npcBrain == null or units.is_empty():
		return
	for _key in units.keys():
		npcBrain.PerceiveBattle(units[_key], at)


func DisposeNpcAI() -> void:
	npcBrain = null


## ---- S6：交互服务所有权（持有与 tick 归 sim，实例由视图装配注入） ----
var interaction = null


func SetInteraction(service) -> void:
	interaction = service


func Interaction():
	return interaction


func TickInteraction() -> int:
	if interaction == null:
		return 0
	return int(interaction.PollInteractions())


## ---- S7：天灾状态镜像（权威状态进 sim；效果执行仍暂留 disaster_layer） ----
var disasterBridge = null


func SetDisasterBridge(bridge) -> void:
	disasterBridge = bridge


func DisasterBridge():
	return disasterBridge


## 触发入口：决策走 sim，效果由桥执行（一期=disaster_layer）。
func TriggerDisaster(kind: StringName, center: Vector2i, radius: int,
		durationHours: float = 0.0) -> void:
	if disasterBridge != null and disasterBridge.has_method("TriggerDisasterAt"):
		disasterBridge.TriggerDisasterAt(kind, center, radius, durationHours)


## 把层的灾状态镜像进 state（供快照/未来服务端）；layer 仍是效果唯一写者。
func MirrorDisasterState() -> void:
	if disasterBridge == null:
		return
	if disasterBridge.has_method("Disasters"):
		state[MODEL.WKEY_DISASTERS] = disasterBridge.disasters().duplicate(true)
	if disasterBridge.has_method("Scorched"):
		var _cells: Array = []
		for _cell in disasterBridge.scorched().keys():
			if _cell is Vector2i:
				_cells.append([int((_cell as Vector2i).x), int((_cell as Vector2i).y)])
		var _res: Dictionary = DictAt(MODEL.WKEY_RESOURCES)
		_res["scorched"] = _cells
		state[MODEL.WKEY_RESOURCES] = _res
	var _rev: Variant = disasterBridge.get("GridRev")
	if _rev != null:
		var _flags: Dictionary = DictAt(MODEL.WKEY_FLAGS)
		_flags["GridRev"] = int(_rev)
		state[MODEL.WKEY_FLAGS] = _flags


## ---- S3：雾 / 时钟 / 世界事件排班所有权 ----
## 探索表（Vector2i → true）是本仿真的权威；视图的迷雾纹理/小地图只是这份的显示副本。
var explored: Dictionary = {}
## 每步揭雾半径（格）：Editor 的 tuning.reveal_radius 经 set_reveal_radius 覆写。
var revealRadius := MODEL.WREVEAL_RADIUS_DEFAULT
## 世界事件排班件（RefCounted）：由 sim 持有，tick 由本 sim 的时钟小时驱动。
var runtime = null
var runtimeConfig: Dictionary = {}
## 排班在 tick 内产生的副作用事件（灾落地/事件文本）先攒着，随本拍一次外发。
var pendingEvents: Array = []
var inTick := false
## 排班 1Hz 闸门累计（旧视图 WORLD_LOGIC_SECONDS 口径）；初值 1.0 = 首拍立刻排一次。
var eventAccum := 1.0
## 天气条目指纹：变了才发 weather_changed（不逐拍重复发全量）。
var weatherSig := ""
## 探索表脏标记：揭雾只记脏，get_state/snapshot 时才把位图编进状态文档。
var fogDirty := true

## ---- S4：主角/队伍逻辑格 + 寻路命令所有权 ----
## 点怪的交战意图：点怪后 sim 记下目标怪 id，到达贴身格由 hero_path_finished 结算。
var pendingEncounterId := ""
## A 范围半径（回合式点地只认这个范围内的可达格）；视图的 MOVE_RANGE 同值。
const MOVE_RANGE := 10
## 分离队员落位挑邻格的偏移顺序：与视图旧表同序，结果才逐格一致。
const FOLLOWER_OFFSETS: Array = [
	Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1),
	Vector2i(2, 0), Vector2i(0, 2), Vector2i(-2, 0),
]
## 出生格被建筑占住时的落点：逐圈找最近的非实心格（最远 8 圈）。
const SPAWN_SHIFT_RING := 8
## 点怪接近格（正交 4 格）与顶怪判定（八方邻格）：与视图旧表同序。
const DIRECT_NEIGHBORS: Array = [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
]
const AROUND_NEIGHBORS: Array = [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1),
]
## 点击寻路的分帧预算：与视图旧常量同值（点击同步 4ms、每帧 3.5ms）。
const PATH_SYNC_BUDGET_US := 4000
const PATH_STEP_BUDGET_US := 3500
## 跨帧推进中的点击寻路任务：{state, rev}；算完由 hero_path_started/hero_blocked 事件收尾。
var pathJob: Dictionary = {}
## 发起寻路时的网格修订号（视图在发命令前 set_path_rev）：天灾改网格后视图据此作废任务。
var pathRev := 0


## 装配：config 认 run 元信息（seed/run_id/authority/hero_cell/clock_running）、
## 规则值（hero_speed_px 等）与 map（w/h/tiles/starts/objects/solid）；
## ports 存引用：S2 用 hero_cell（视图当前英雄格）与 clock_day（账本天数），缺省走 state 兜底。
func Setup(config: Dictionary = {}, ports: Dictionary = {}) -> void:
	self.ports = ports
	enemyGrowth = ENEMY_GROWTH_SCRIPT.new()
	# 动态等级开启 = 敌方被动成长：不涨经验、等级跟随玩家，装备/金币照常。
	enemyGrowth.Setup(bool(config.get("GrowthEnabled", true)),
		bool(config.get("EnemyExpEnabled", true)),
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
	var _clockRunning := bool(config.get("ClockRunning", true))
	var _rawMap: Dictionary = {}
	var _rawMapValue: Variant = config.get("map", {})
	if _rawMapValue is Dictionary:
		_rawMap = _rawMapValue
	var _mapState := NormalizedMap(_rawMap)
	# setup 也收下地图尺寸：S1 那种只 setup 不 attach_world 的装配，move 的界内判定才有着落。
	if mapW <= 0:
		mapW = int(_mapState["w"])
	if mapH <= 0:
		mapH = int(_mapState["h"])
	var _heroCell := CellOf(config.get("HeroCell", null))
	if _heroCell.is_empty():
		_heroCell = StartCell(_mapState)
	var _craftCapabilities: Array = []
	var _rawCapabilities: Variant = config.get("CraftCapabilities", [])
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
		MODEL.WKEY_PARTY: {"ControlledId": HERO_ID, "members": {}},
		PROTOCOL.STATE_OBJECTS: [],
		MODEL.WKEY_NPCS: {},
		MODEL.WKEY_MONSTERS: {},
		PROTOCOL.STATE_FOG: {"w": int(_mapState["w"]), "h": int(_mapState["h"]), "bits": ""},
		MODEL.WKEY_RESOURCES: {"treesRemoved": [], "debris": [], "scorched": []},
		MODEL.WKEY_WEATHER: {"entries": []},
		MODEL.WKEY_DISASTERS: [],
		MODEL.WKEY_WORLD_EVENTS: {
			"NowHour": 0.0, "timelineIndex": 0, "cycleBase": 0,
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
	pendingEncounterId = ""
	pathJob = {}
	loaded = true
	StateChanged.emit({"rev": 0, "keys": state.keys()})


## 存量状态恢复（B4 快照 / 远程进房）：v 与核心键不符返回 false，当前状态保持不动。
func LoadCheckpoint(state: Dictionary) -> bool:
	if state.is_empty():
		return false
	if int(state.get(MODEL.WKEY_V, 0)) != MODEL.STATE_VERSION:
		return false
	for _key in [MODEL.WKEY_RUN, MODEL.WKEY_CONFIG, MODEL.WKEY_MAP, PROTOCOL.STATE_CLOCK, PROTOCOL.STATE_HERO]:
		if not state.has(_key):
			return false
	self.state = state.duplicate(true)
	EnsureSkeleton()
	RebuildBlocked()
	RestoreRngs()
	pendingEncounterId = str(DictAt(MODEL.WKEY_ENCOUNTER).get("pendingMonsterId", ""))
	pathJob = {}
	# 排班先于雾/半径：恢复的排班状态要挂在同一份 config 上，落点规则才和当前图一致。
	RestoreRuntime()
	RestoreFog()
	ApplyRevealRadius(float(DictAt(MODEL.WKEY_CONFIG).get("revealRadius", 0.0)))
	loaded = true
	StateChanged.emit({"rev": GridRev(), "keys": self.state.keys()})
	return true


## 命令入口：返回 {ok, error, code, data, rev}；错误码见 Model.ERR_*。
## move / hero_step / hero_teleport 落账；snapshot / load_checkpoint 走命令通道；
## 其余已知 kind 返回 not_implemented，未知 kind 返回 bad_command。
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


## 逻辑拍：推进时钟（S1 起）+ 世界事件排班（S3），返回本拍事件并 events_out 一次。
## 时钟按传入 dt 连续推进（旧 ClockService 每帧一步）；排班内部按 1 秒闸门走一拍
## （旧视图 WORLD_LOGIC_SECONDS 口径）；停表/战斗暂停时两者都不动。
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
			runtime.tick(GameHours())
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


## 天气条目指纹变了就发 weather_changed（条目逐条带 kind/cell/radius/until）：
## 表现侧仍由 1Hz update_runtime 自己拉强度，这条事件只补齐协议形状。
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


## 完整可序列化状态（存档 / 远程进房）：深拷贝 + 实时 RNG 流状态，外部改动不回写。
func GetState() -> Dictionary:
	if not loaded:
		return {}
	FlushFogState()
	var _out: Dictionary = state.duplicate(true)
	_out[MODEL.WKEY_RNG] = RngStates()
	return _out


## 轻量逐帧视图数据：只读，不改状态。
func GetFrame() -> Dictionary:
	if not loaded:
		return {}
	var _hero: Dictionary = DictAt(PROTOCOL.STATE_HERO)
	var _clock: Dictionary = DictAt(PROTOCOL.STATE_CLOCK)
	return {
		"rev": GridRev(),
		"clock": _clock.duplicate(true),
		"clockHours": TimeHours(),
		"GameHours": GameHours(),
		"hero": {
			"cell": CellOf(_hero.get("cell", null)),
			"facing": int(_hero.get("facing", -1)),
		},
	}


## 持久化子集（B4 用）：S1 阶段与 get_state 同体，S8 再拆静态地图与动态状态。
func Snapshot() -> Dictionary:
	return GetState()


func AuthorityMode() -> String:
	if not loaded:
		return PROTOCOL.AUTH_LOCAL
	return PROTOCOL.ModeFromFlags(DictAt(MODEL.WKEY_RUN), "authority")


## ---- 命令实现（S1 最小语义，S4 接真寻路） ----

## 点地/点怪：sim 算路并记交战意图。mode = walk（直给终点，全图 A*）
## 或 click（窗口 A*，跨帧推进；红格/不可达按窗口回退规则换最近可达点）。
## data 返回 {path, target, turn}；分帧未完成时返回 {pending: true}，完成由 hero_path_started 事件通知。
func CmdMove(cmd: Dictionary) -> Dictionary:
	var _err := MovementGate(cmd)
	if _err != "":
		return Fail(_err)
	var _cell := CellOf(cmd.get("cell", null))
	if _cell.is_empty():
		return Fail(MODEL.ERR_BAD_COMMAND)
	var _raw := Vector2i(int(_cell[0]), int(_cell[1]))
	if not LOGIC.InBounds(_raw, mapW, mapH):
		return Fail(MODEL.ERR_OUT_OF_RANGE)
	var _mode := str(cmd.get("mode", "walk"))
	# 大地图点选（require_walkable）：目标格必须能走——实心格直接拒绝，不建窗口、不进寻路。
	# 世界点地不传这个标志，红格照旧按窗口回退“朝最近可达点走”。
	# 怪格按地上的角色算：点它 = 走到贴身格交战，不按“地形不可走”拒绝。
	if _mode == "click" and bool(cmd.get("requireWalkable", false)):
		if grid == null or not gridReady:
			return Fail(MODEL.ERR_BLOCKED)
		if IsSolid(_raw) and MonsterObjAt(_raw).is_empty():
			return Fail(MODEL.ERR_BLOCKED)
	var _approach := MonsterApproachCell(_raw)
	if _approach.x < 0:
		SetPendingEncounter("")
		return Fail(MODEL.ERR_NO_TARGET)
	SetPendingEncounter(MonsterIdAt(_raw))
	var _at := _approach
	var _heroNow := HeroVec()
	if _at == _heroNow:
		var _settle := _mode != "click" or bool(cmd.get("wasMoving", false)) \
			or not pendingEncounterId.is_empty()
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
			worldMap, mapW, mapH, _window, TileSize(),
			int(cmd.get("maxExpanded", -1)))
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
			worldMap, mapW, mapH, TileSize())
		if _path.size() < 2:
			return Fail(MODEL.ERR_NO_PATH)
	return Ok(BeginHeroPath(_path, _turn, _fallback))


## 无行走网格时的直线占位路径（S1 探针语义；真实世界网格必建，走不到这里）。
func LegacyMove(hero: Dictionary, cell: Array) -> Dictionary:
	var _path := LinePath(hero.get("cell", null), cell)
	hero["path"] = _path
	hero["pathI"] = 0
	hero["stepT"] = 0.0
	state[PROTOCOL.STATE_HERO] = hero
	BumpRev()
	EmitStateChanged(["hero"])
	return Ok({"path": _path, "target": cell})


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


## 半格收心/走完落点：落格、清路径与寻路任务，并结算点怪交战意图。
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


func CmdSnapshot(_cmd: Dictionary) -> Dictionary:
	return Ok({"state": GetState()})


func CmdLoadCheckpoint(cmd: Dictionary) -> Dictionary:
	var _stateValue: Variant = cmd.get("state", null)
	if not (_stateValue is Dictionary):
		return Fail(MODEL.ERR_BAD_COMMAND)
	if not LoadCheckpoint(_stateValue as Dictionary):
		return Fail(MODEL.ERR_BAD_COMMAND)
	return Ok({})


## ---- S2：世界物件 / 刷怪 / 账本 / 行走网格（唯一所有者） ----

## 接管一张图：仓库从 map.objects 原样装载（同一数组引用，B4 存档读写零改动），
## 刷怪入口同库；账本由视图在装载中途调 setup_ledger（时序与 S2 前一致）。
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


## 仓库信号 → 网格跟动 + events_out；视图在这一拍之后订阅 events_out（与旧时序一致）。
func BindObjectEvents() -> void:
	if store == null or objectEventsBound:
		return
	objectEventsBound = true
	store.ObjectAdded.connect(OnStoreObjectAdded)
	store.ObjectRemoved.connect(OnStoreObjectRemoved)
	store.ObjectMoved.connect(OnStoreObjectMoved)
	store.FootprintChanged.connect(OnStoreFootprintChanged)


## 怪物账本：天数走 clock_day 端口（S2 时钟仍归视图），拆件/补刷走本 sim 的刷怪入口。
func SetupLedger() -> void:
	if store == null:
		return
	if ledger == null:
		ledger = LEDGER_SCRIPT.new()
	ledger.Setup(store, Callable(self, "ledgerDayNow"),
		Callable(self, "ledgerDespawnNow"), Callable(self, "ledgerSpawnNow"),
		Callable(self, "dynamicMonsterLevel"), monsterDynamicSpread,
		monsterLevelMin, monsterLevelMax)


## 动态等级基准：开了开关时返回所有上阵角色的最高等级（主队 + 分离队）；否则 0（补刷保持原等级）。
## 只用于怪与精英，不修改玩家角色。
func DynamicMonsterLevel() -> int:
	if not monsterDynamicLevel or not MetaMgr.IsLive():
		return 0
	return maxi(0, MetaMgr.Instance.DeployedMaxLevel())


## 队伍账本：只订阅仓库增删挪，不依赖怪物账本；单怪默认一队，team_id 相同归同队。
func SetupTeamLedger() -> void:
	if store == null:
		return
	if teamLedger == null:
		teamLedger = TEAM_LEDGER_SCRIPT.new()
	teamLedger.Setup(store)


func SetInteractShapes(shapes: Dictionary) -> void:
	interactShapes = shapes


func WorldMap() -> Dictionary:
	return worldMap


func Store():
	return store


func Spawner():
	return spawner


func Ledger():
	return ledger


func TeamLedger():
	return teamLedger


func EnemyGrowth():
	return enemyGrowth


## 挖掘账本：地图生成结果在装载时灌入；日切刷新走到期格。
func SetupDig(rows: Array, dayNow: Callable = Callable()) -> void:
	if digLedger == null:
		digLedger = DIG_LEDGER_SCRIPT.new()
	digLedger.setup(rows, dayNow)


func DigLedger():
	return digLedger


## 当前游戏内天数：挖掘刷新与挖空记账共用这一份时钟。
func DayNow() -> int:
	return maxi(0, int(DictAt(PROTOCOL.STATE_CLOCK).get("days", 0)))


func Grid() -> AStarGrid2D:
	return grid


func GatePairs() -> Array:
	return gatePairs


## 唯一刷/拆入口：英雄格不刷；红蓝占地按"会不会封路"分档拦；越界/仓库占用由入口拒。
func SpawnObject(kind: StringName, cell: Vector2i, data: Dictionary = {}) -> bool:
	if spawner == null:
		return false
	if CellEqual(cell, HeroCellNow()):
		return false
	var _blocks := BlocksKind(kind, data)
	if CellInInteractArea(cell, _blocks):
		return false
	return spawner.Spawn(kind, cell, data)


func DespawnObject(cell: Vector2i) -> bool:
	if spawner == null:
		return false
	return spawner.Despawn(cell)


## 物件挪格：仓库落账 + 网格随动一次做完。seal=false 用于 NPC（不封格）；
## keep_old_check 在落账之后才求值——"旧格是否被别的占地压着"由视图判（它才有占地表），
## 求值时刻与旧实现一致（先挪账、再决定旧格放不放开）。
func MoveObject(obj: Dictionary, oldCell: Vector2i, newCell: Vector2i, seal: bool,
		keepOldCheck: Callable = Callable()) -> bool:
	if store == null:
		return false
	if not store.MoveNpc(obj, oldCell, newCell):
		return false
	if seal and gridReady:
		if LOGIC.InBounds(newCell, mapW, mapH):
			grid.set_point_solid(newCell, true)
		if LOGIC.InBounds(oldCell, mapW, mapH):
			var _keepOld := keepOldCheck.is_valid() and bool(keepOldCheck.call())
			if not _keepOld:
				grid.set_point_solid(oldCell, false)
	return true


## 单格放行（传送落地等强制移动用）：只解一格，不动别的。
func OpenCell(cell: Vector2i) -> void:
	if gridReady and LOGIC.InBounds(cell, mapW, mapH):
		grid.set_point_solid(cell, false)


## 网格分帧建图：begin 收下当前地图（换图探针也走这条）并起状态机；step 按时间预算推进。
## 规则与旧视图逐行同口径：深水→林地权重→物件 occupancy/footprint→路格放行
## →结构回封→通道放行→门缝放行→门缝边表。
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
			while gridY < mapH:
				var _y := gridY
				for _x in range(mapW):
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
			while gridY < mapH:
				var _rowY := gridY
				var _row: Array = _tiles[_rowY] if _rowY < _tiles.size() else []
				var _rowW := mini(mapW, _row.size())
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


## 拆掉 sim 持有的一切（退树/换图用）：先断仓库信号再抛引用，避免 RefCounted 引用环。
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

func OnStoreObjectAdded(obj: Dictionary, cell: Vector2i) -> void:
	# 怪禁止穿越：补刷/新刷的怪当场封格；死亡拆件由 removed 的空 footprint 分支解封。
	if str(obj.get("type", "")) == "monster" and gridReady \
			and LOGIC.InBounds(cell, mapW, mapH):
		grid.set_point_solid(cell, true)
	EmitObjectEvent({"kind": PROTOCOL.EVENT_OBJECT_ADDED, "obj": obj, "cell": cell})


func OnStoreObjectRemoved(obj: Dictionary, cell: Vector2i, footprint: Array) -> void:
	if gridReady:
		if footprint.is_empty():
			if LOGIC.InBounds(cell, mapW, mapH):
				grid.set_point_solid(cell, false)
		else:
			for _rawOff in footprint:
				var _blocked := cell + (_rawOff as Vector2i)
				if LOGIC.InBounds(_blocked, mapW, mapH):
					grid.set_point_solid(_blocked, false)
	EmitObjectEvent({
		"kind": PROTOCOL.EVENT_OBJECT_REMOVED,
		"obj": obj, "cell": cell, "footprint": footprint,
	})


func OnStoreObjectMoved(obj: Dictionary, oldCell: Vector2i, newCell: Vector2i) -> void:
	EmitObjectEvent({
		"kind": MODEL.WEVT_OBJECT_MOVED,
		"obj": obj, "oldCell": oldCell, "newCell": newCell,
	})


## 占地回填后封格：路面只封锚点，塔基/矿洞整块保封，与装载期那两遍规则同口径。
## 非封格物件（资源/宝箱/树等）不动网格、也不外发事件 —— 与旧视图早退一致。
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
			if not LOGIC.InBounds(_blocked, mapW, mapH):
				continue
			if not _tower and not _mine and _off != Vector2i.ZERO and IsRoadCell(_blocked):
				continue
			grid.set_point_solid(_blocked, true)
	ReleaseInteractPassages()
	EmitObjectEvent({
		"kind": MODEL.WEVT_FOOTPRINT_CHANGED, "cell": cell, "offsets": offsets,
	})


func EmitObjectEvent(event: Dictionary) -> void:
	EventsOut.emit([event])


## ---- 网格构建内部（逐段与旧 world_view 同口径） ----

func GridSealObject(raw: Variant) -> void:
	if not (raw is Dictionary):
		return
	var _obj: Dictionary = raw
	if not BlocksCell(_obj):
		return
	var _cell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
	if _cell.x >= 0 and _cell.y >= 0 and _cell.x < mapW and _cell.y < mapH:
		if gridFootprints.has(_cell):
			for _rawOff in gridFootprints[_cell]:
				var _off: Vector2i = _rawOff
				var _blocked := _cell + _off
				if LOGIC.InBounds(_blocked, mapW, mapH):
					grid.set_point_solid(_blocked, true)
		else:
			grid.set_point_solid(_cell, true)
	gridDoneCount += 1


## 路格放行之后的结构回封：塔基/矿洞/房子/手画占地整块保封，其他 footprint 只保锚点。
func GridResealStructures() -> void:
	for _raw in gridObjects:
		if not (_raw is Dictionary):
			continue
		var _solidObj: Dictionary = _raw
		if not BlocksCell(_solidObj):
			continue
		var _solidCell := Vector2i(int(_solidObj.get("x", -1)), int(_solidObj.get("y", -1)))
		if not LOGIC.InBounds(_solidCell, mapW, mapH):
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
			if LOGIC.InBounds(_keepCell, mapW, mapH):
				grid.set_point_solid(_keepCell, true)


## 城门不能被隔壁压死：牌坊那格、瞭望塔锚点与门缝格照常放行。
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
			if _gatePassage.has(Vector2i.ZERO) and LOGIC.InBounds(_gateCell, mapW, mapH) \
					and not _blocked.has(_gateCell):
				grid.set_point_solid(_gateCell, false)
			if _isTowerGate and _gatePassage.has(WORLD_MODEL.WATCHTOWER_PASSAGE):
				var _towerDoor := _gateCell + WORLD_MODEL.WATCHTOWER_PASSAGE
				if LOGIC.InBounds(_towerDoor, mapW, mapH) and not _blocked.has(_towerDoor):
					grid.set_point_solid(_towerDoor, false)
			continue
		if LOGIC.InBounds(_gateCell, mapW, mapH) and not _blocked.has(_gateCell):
			grid.set_point_solid(_gateCell, false)
		if _isTowerGate:
			var _passageCell := _gateCell + WORLD_MODEL.WATCHTOWER_PASSAGE
			if LOGIC.InBounds(_passageCell, mapW, mapH) and not _blocked.has(_passageCell):
				grid.set_point_solid(_passageCell, false)


func GridFinish() -> void:
	GridResealStructures()
	ReleaseInteractPassages()
	GridReleaseGates()
	gatePairs = LOGIC.GatePassages(gridObjects, grid, mapW, mapH,
		WORLD_MODEL.WATCHTOWER_PASSAGE)


func GridReport(done: bool) -> Dictionary:
	return {
		"done": done or gridStage == MODEL.WGRID_STAGE_DONE,
		"stage": gridStage,
		"y": gridY,
		"scanY": int(gridScan.get("y", 0)),
		"doneCount": gridDoneCount,
		"objectsDone": maxi(0, gridDoneCount - mapH),
		"objectsTotal": gridObjects.size(),
	}


## 编辑器画的两份数据落进寻路网格：红格保封，蓝格放行，水/熔岩不放行。
## 旧图若还留着重叠，红格优先（重新生成一张图即可）。
## 所有会封路物件的手画/采样占地并集：放行类规则（通道/城门/点格）一律先查它，
## 任何建筑的红格都不会被邻件的放行规则打开。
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
			if LOGIC.InBounds(_cell, mapW, mapH):
				_blocked[_cell] = true
	return _blocked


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
			if not LOGIC.InBounds(_cell, mapW, mapH):
				continue
			if _blocked.has(_cell):
				continue
			var _terrain := LOGIC.TerrainAt(worldMap, _cell)
			if _terrain == WORLD_MODEL.WATER or _terrain == WORLD_MODEL.LAVA:
				continue
			grid.set_point_solid(_cell, false)


## ---- 行走网格判据（自 world_view 原样搬入；视图不再持有这些规则） ----

## 会封格的物件：道具看 block（牌坊是门洞，不算）；山/石/城镇/矿洞/怪一律算。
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


func HasManualShape(obj: Dictionary) -> bool:
	if interactShapes.is_empty():
		return false
	var _shape := SHAPES.ShapeOf(interactShapes, SHAPES.KeyOf(obj))
	return SHAPES.HasBlocked(_shape)


func ManualBlocked(obj: Dictionary) -> Array:
	if interactShapes.is_empty():
		return []
	var _key := SHAPES.KeyOf(obj)
	if not SHAPES.HasShape(interactShapes, _key):
		return []
	return SHAPES.BlockedOf(SHAPES.ShapeOf(interactShapes, _key))


func IsRoadCell(cell: Vector2i) -> bool:
	var _terrain := LOGIC.TerrainAt(worldMap, cell)
	return _terrain >= WORLD_MODEL.ROAD and _terrain <= WORLD_MODEL.BRIDGE


func BlocksKind(kind: StringName, data: Dictionary) -> bool:
	if kind == &"monster" or kind == &"resource" or kind == &"chest":
		return false
	if kind == &"prop":
		return bool(data.get("block", false))
	return true


## 这一格是否落在任意物件画的格子里。include_passage=false 只看红格（本体），
## true 连蓝格（可走圈）一起看：会封路的物件不能刷进可走圈。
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

## 每步揭雾半径：视图的 tuning 经这里落进规则；非法值（<1）忽略。
func SetRevealRadius(value: float) -> void:
	if value < 1.0:
		return
	revealRadius = int(roundf(value))
	var _rules: Dictionary = DictAt(MODEL.WKEY_CONFIG)
	_rules["revealRadius"] = revealRadius
	state[MODEL.WKEY_CONFIG] = _rules


func RevealRadius() -> int:
	return revealRadius


func ApplyRevealRadius(value: Variant) -> void:
	if not (value is float or value is int):
		return
	if float(value) >= 1.0:
		revealRadius = int(roundf(float(value)))
		var _rules: Dictionary = DictAt(MODEL.WKEY_CONFIG)
		_rules["revealRadius"] = revealRadius
		state[MODEL.WKEY_CONFIG] = _rules


## 探索表只读视图（探针与 B4 用）：改它不会回写，写入口只有 reveal_around/reveal_buildings/import_explored。
func Explored() -> Dictionary:
	return explored


func IsExplored(cell: Vector2i) -> bool:
	return explored.has(cell)


## 揭雾唯一写入口：按视野圆取新格（未探索 + 界内），写表并外发 fog_revealed。
## 返回本批新揭的格子（Vector2i）；没新格返回空数组、不发事件。
func RevealAround(center: Vector2i, radius: int, animate: bool = true) -> Array:
	if not loaded or mapW <= 0 or mapH <= 0:
		return []
	var _touched := LOGIC.RevealCells(center, maxi(radius, 1), explored,
		mapW, mapH, TileSize())
	return ApplyRevealed(_touched, animate)


## 开局揭一次（半径 Model.WREVEAL_START_RADIUS，不淡入）；之后走路走 reveal_around。
func RevealStart(center: Vector2i, animate: bool = false) -> Array:
	return RevealAround(center, MODEL.WREVEAL_START_RADIUS, animate)


## 己方城镇揭雾：建筑格 + cluster + gate 各按当前半径揭一次；中立/敌方城镇不揭。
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
			if _cell.x < 0 or not LOGIC.InBounds(_cell, mapW, mapH):
				continue
			for _rawNew in LOGIC.RevealCells(_cell, revealRadius, explored, mapW, mapH, TileSize()):
				explored[_rawNew] = true
				_touched.append(_rawNew)
	if _touched.is_empty():
		return []
	EmitRevealed(_touched, animate)
	SyncFogState()
	return _touched


## B4 恢复用：整表替换（先清空），不发 fog_revealed（立绘由恢复后的首轮流式自己铺）。
## 表对象原地清空再填（视图侧 _explored 是同一引用，不换对象）。
func ImportExplored(cells: Dictionary) -> void:
	explored.clear()
	for _rawKey in cells.keys():
		var _cell: Vector2i = _rawKey if _rawKey is Vector2i else CODEC.CellFromWire(_rawKey)
		if _cell.x < 0 or not LOGIC.InBounds(_cell, mapW, mapH):
			continue
		explored[_cell] = true
	SyncFogState()


## B4 导出用：探索表浅拷贝（键 Vector2i）。
func ExportExplored() -> Dictionary:
	return explored.duplicate()


func ApplyRevealed(touched: Array, animate: bool) -> Array:
	if touched.is_empty():
		return []
	for _rawCell in touched:
		explored[_rawCell] = true
	EmitRevealed(touched, animate)
	SyncFogState()
	return touched


func EmitRevealed(cells: Array, animate: bool) -> void:
	EventsOut.emit([{
		"kind": MODEL.WEVT_FOG_REVEALED, "cells": cells, "animate": animate,
	}])


## 状态文档里的 fog 子文档：与 B4 位图同格式（空集是空串）。
## 揭雾每步只记脏、不整图打包（512² 每次打包太贵）；get_state/snapshot 时才编码一次。
func SyncFogState() -> void:
	fogDirty = true


func FlushFogState() -> void:
	if not fogDirty:
		return
	fogDirty = false
	var _map: Dictionary = DictAt(MODEL.WKEY_MAP)
	var _w := int(_map.get("w", mapW))
	var _h := int(_map.get("h", mapH))
	if _w <= 0:
		_w = mapW
	if _h <= 0:
		_h = mapH
	state[PROTOCOL.STATE_FOG] = {"w": _w, "h": _h,
		"bits": CODEC.FogPack(explored, _w, _h)}


func RestoreFog() -> void:
	explored.clear()
	var _map: Dictionary = DictAt(MODEL.WKEY_MAP)
	if mapW <= 0:
		mapW = int(_map.get("w", 0))
	if mapH <= 0:
		mapH = int(_map.get("h", 0))
	var _fog: Dictionary = DictAt(PROTOCOL.STATE_FOG)
	var _w := int(_fog.get("w", mapW))
	var _h := int(_fog.get("h", mapH))
	if _w <= 0 or _h <= 0:
		fogDirty = true
		return
	var _cells := CODEC.FogUnpack(str(_fog.get("bits", "")), _w, _h)
	if _cells.is_empty():
		fogDirty = true
		return
	for _rawKey in _cells.keys():
		var _cell: Vector2i = _rawKey
		if LOGIC.InBounds(_cell, mapW, mapH):
			explored[_cell] = true
	# 恢复来的状态文档里 fog.bits 已经是这一份，不用再编码一遍。
	fogDirty = false


func PlayerSide() -> String:
	var _startsValue: Variant = DictAt(MODEL.WKEY_MAP).get("starts", [])
	if not (_startsValue is Array) or (_startsValue as Array).is_empty():
		return "blue"
	var _first: Variant = (_startsValue as Array)[0]
	if _first is Dictionary:
		return str((_first as Dictionary).get("owner", "blue"))
	return "blue"


func TileSize() -> Vector2:
	var _tileValue: Variant = ports.get("tile", Vector2(176.0, 88.0))
	if _tileValue is Vector2:
		return _tileValue
	return Vector2(176.0, 88.0)


## ---- 时钟（状态归 sim；视图 ClockMgr 退为显示壳） ----

## 当前游戏小时（0–24 小数）；表没开也返回当前读数（停表只是不再累加）。
func TimeHours() -> float:
	var _clock: Dictionary = DictAt(PROTOCOL.STATE_CLOCK)
	var _dayMinutes: float = float(_clock.get("dayMinutes", 0))
	var _nightMinutes: float = float(_clock.get("nightMinutes", 0))
	var _hourSeconds: float = CLOCK_LOGIC.HourSecondsOf(_dayMinutes, _nightMinutes)
	if _hourSeconds <= 0.0:
		return 0.0
	return CLOCK_LOGIC.HoursFromSeconds(float(_clock.get("seconds", 0.0)), _hourSeconds)


## 游戏总小时（天数×24 + 当日小时）：排班与台风到期同一把尺子。
func GameHours() -> float:
	return float(DaysElapsed()) * 24.0 + TimeHours()


## 顶部时钟走到第几个游戏分钟（从第 0 天 00:00 起算）；定身按这个单位记。
func GameMinute() -> int:
	return int(floor(GameHours() * 60.0))


## 天数：日切时已累加进 clock.days，这里直接读（秒数已被回卷到一天内）。
func DaysElapsed() -> int:
	return int(DictAt(PROTOCOL.STATE_CLOCK).get("days", 0))


## 从第 0 天 00:00 起算的游戏分钟序号：定身/分钟事件按这个单位记（与旧 ClockService 同口径）。
func ClockTotalMinute(clock: Dictionary) -> int:
	var _hourSeconds: float = CLOCK_LOGIC.HourSecondsOf(
		float(clock.get("dayMinutes", 0)), float(clock.get("nightMinutes", 0)))
	if _hourSeconds <= 0.0:
		return 0
	return int(floor(ClockTotalSeconds(clock) / _hourSeconds * 60.0))


## 累计秒（天数×一天秒数 + 当日秒）：B4 快照的 total_seconds 口径（不随日切清零）。
func ClockTotalSeconds(clock: Dictionary) -> float:
	var _hourSeconds: float = CLOCK_LOGIC.HourSecondsOf(
		float(clock.get("dayMinutes", 0)), float(clock.get("nightMinutes", 0)))
	# 一天 = 24 个游戏小时（ClockLogic 只提供换算函数，24 是隐含口径，这里写字面量）。
	var _daySeconds: float = _hourSeconds * 24.0
	return float(clock.get("days", 0)) * maxf(_daySeconds, 0.0) \
		+ float(clock.get("seconds", 0.0))


func HourSeconds() -> float:
	var _clock: Dictionary = DictAt(PROTOCOL.STATE_CLOCK)
	return CLOCK_LOGIC.HourSecondsOf(
		float(_clock.get("dayMinutes", 0)), float(_clock.get("nightMinutes", 0)))


func ClockRunning() -> bool:
	return bool(DictAt(PROTOCOL.STATE_CLOCK).get("running", true))


## 开表；第一次开表按传入的初始小时起表（视图把系统时分秒折算好再进来），
## 已初始化过的局（B4 恢复/二次进图）不再覆盖。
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


func StopClock() -> void:
	if not loaded:
		return
	var _clock: Dictionary = DictAt(PROTOCOL.STATE_CLOCK)
	if not bool(_clock.get("running", true)):
		return
	_clock["running"] = false
	state[PROTOCOL.STATE_CLOCK] = _clock
	EmitClockRunning(false)


func SetBattlePaused(paused: bool) -> void:
	if not loaded:
		return
	var _clock: Dictionary = DictAt(PROTOCOL.STATE_CLOCK)
	if bool(_clock.get("battlePaused", false)) == paused:
		return
	_clock["battlePaused"] = paused
	state[PROTOCOL.STATE_CLOCK] = _clock


## 昼夜设定变了就重算换算量（状态里的 day/night 分钟就是唯一源头，这里只校验落账）。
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


func EmitClockRunning(running: bool) -> void:
	EventsOut.emit([{"kind": MODEL.WEVT_CLOCK_RUNNING_CHANGED, "running": running}])


## B4 快照 export：时间三件套（起点日期 / 当前秒 / 天数），与旧 clock_service 同形。
func ExportClockState() -> Dictionary:
	var _clock: Dictionary = DictAt(PROTOCOL.STATE_CLOCK)
	return {
		"totalSeconds": ClockTotalSeconds(_clock),
		"days": int(_clock.get("days", 0)),
	}


## B4 快照 import：恢复后算一次读数并把"已初始化"置上（start_run 不再按系统时间覆盖）。
## 恢复过的时间就是这一局的起点，视图侧按分钟事件重绘表盘。
## state 只给 total_seconds(+days) 时按当前昼夜把累计秒拆回"天数 + 当日秒"。
func ImportClockState(state: Dictionary) -> void:
	if state.is_empty():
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

## 装配排班：config 是地图里的 world_events 段；空配置就停摆（与旧行为一致）。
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
		"TriggerDisaster": Callable(self, "TriggerDisasterAtPort"),
		"HourSeconds": Callable(self, "HourSeconds"),
		"rng": rng["events"],
	}
	runtime.setup(config, _ports)
	runtime.WorldEvent.connect(OnRuntimeText)
	state[MODEL.WKEY_WORLD_EVENTS] = runtime.StateDoc()


## 排班件引用（RefCounted；未装配为 null）。类型显式返回，调用方才能用 := 推断。
func WorldEvents() -> RefCounted:
	return runtime


func ActiveWeather() -> Array:
	return runtime.ActiveWeather() if runtime != null else []


## 调试/探针：钉一种天气（规则与旧 debug_set_weather 同口径）。
func DebugSetWeather(kind: String, cell: Vector2i, radius: int = 60,
		durationHours: float = 6.0) -> void:
	if runtime == null:
		return
	runtime.DebugSetWeather(kind, cell, radius, durationHours)
	state[MODEL.WKEY_WEATHER] = {"entries": runtime.ActiveWeather().duplicate(true)}


## 天气件查询的三条只读口（lamps）：排班件不在时按最保守值回答。
func RainAllowsLightning(kind: String) -> bool:
	return runtime != null and bool(runtime.RainAllowsLightning(kind))


func RainAllowsThunder(kind: String) -> bool:
	return runtime != null and bool(runtime.RainAllowsThunder(kind))


func ThunderChance() -> float:
	return runtime.ThunderChance() if runtime != null else 0.08


func ReportThunder(cell: Vector2i, radius: int = 2) -> void:
	if runtime != null:
		runtime.ReportDisaster("thunder", cell, radius)


## 给排班挑落点：随机陆地格，避开深水与城镇/矿洞九宫格。
## 台风额外保证 7×7 里有树/小石头可卷，否则计算照跑但地上什么都不剩。
func PickDisasterCell(rng: RandomNumberGenerator, disasterKind := "") -> Vector2i:
	var _fallback := Vector2i(-1, -1)
	var _objectsByCell: Dictionary = store.ByCell() if store != null else {}
	for _attempt in 80:
		var _cell := Vector2i(
			rng.randi_range(0, maxi(mapW - 1, 0)),
			rng.randi_range(0, maxi(mapH - 1, 0)))
		if not LOGIC.InBounds(_cell, mapW, mapH):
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


## 台风可卷判定（排班挑落点用）：树问视图端口（已采/已卷走的树不算，物件件才有这本账）；
## 端口没接时退回纯树哈希（探针场景）。其余可卷种类同样走端口（名单归 S7 的灾件）。
func AreaHasLiftable(center: Vector2i, radius: int) -> bool:
	var _treePort: Variant = ports.get("AreaHasTree", null)
	var _hasTreePort := _treePort is Callable and (_treePort as Callable).is_valid()
	if _hasTreePort and bool((_treePort as Callable).call(center, radius)):
		return true
	var _objectsByCell: Dictionary = store.ByCell() if store != null else {}
	var _liftPort: Variant = ports.get("windLiftable", null)
	var _usePort := _liftPort is Callable and (_liftPort as Callable).is_valid()
	for _dy in range(-radius, radius + 1):
		for _dx in range(-radius, radius + 1):
			var _cell := center + Vector2i(_dx, _dy)
			if not LOGIC.InBounds(_cell, mapW, mapH):
				continue
			if not _hasTreePort and LOGIC.ForestTreeHash(worldMap, _cell) >= 0:
				return true
			var _obj: Dictionary = _objectsByCell.get(_cell, {})
			if _obj.is_empty():
				continue
			if _usePort and bool((_liftPort as Callable).call(_obj)):
				return true
	return false


## 给排班的下雨落点：随便一块陆地，不躲城镇（天上下雨不看城里城外）。
func PickWeatherCell(rng: RandomNumberGenerator) -> Vector2i:
	for _attempt in 60:
		var _cell := Vector2i(
			rng.randi_range(0, maxi(mapW - 1, 0)),
			rng.randi_range(0, maxi(mapH - 1, 0)))
		if not LOGIC.InBounds(_cell, mapW, mapH):
			continue
		if LOGIC.TerrainAt(worldMap, _cell) == WORLD_MODEL.WATER:
			continue
		return _cell
	return Vector2i(-1, -1)


## 排班落地口：sim 只发事件（S7 之前由视图收事件转灾件），不碰灾状态。
func TriggerDisasterAtPort(kind: StringName, center: Vector2i, radius: int,
		durationHours: float = 0.0) -> void:
	QueueEvent({
		"kind": MODEL.WEVT_DISASTER_STARTED,
		"disaster": str(kind), "center": center, "radius": radius,
		"durationHours": durationHours,
	})


func OnRuntimeText(text: String) -> void:
	QueueEvent({"kind": MODEL.WEVT_WORLD_EVENT_TEXT, "text": text})


## tick 内产生的副作用事件并入本拍返回；tick 外（调试钉天气/探针）当场外发。
func QueueEvent(event: Dictionary) -> void:
	if inTick:
		pendingEvents.append(event)
		return
	EventsOut.emit([event])


func RestoreRuntime() -> void:
	if runtimeConfig.is_empty():
		return
	runtime = RUNTIME_SCRIPT.new()
	var _ports := {
		"pickWeather": Callable(self, "PickWeatherCell"),
		"pickDisaster": Callable(self, "PickDisasterCell"),
		"TriggerDisaster": Callable(self, "TriggerDisasterAtPort"),
		"HourSeconds": Callable(self, "HourSeconds"),
		"rng": rng["events"],
		"skipBuild": true,
	}
	runtime.setup(runtimeConfig, _ports)
	runtime.WorldEvent.connect(OnRuntimeText)
	runtime.LoadState(DictAt(MODEL.WKEY_WORLD_EVENTS))
	state[MODEL.WKEY_WORLD_EVENTS] = runtime.StateDoc()


func EmptyWorldEventsDoc() -> Dictionary:
	return {
		"NowHour": 0.0, "timelineIndex": 0, "cycleBase": 0,
		"periods": [], "weatherPeriods": [], "weatherSets": [],
	}


## ---- S3 命令实现 ----

func CmdReveal(cmd: Dictionary) -> Dictionary:
	var _cell := CellOf(cmd.get("cell", cmd.get("center", null)))
	if _cell.is_empty():
		return Fail(MODEL.ERR_BAD_COMMAND)
	var _radius := int(cmd.get("radius", revealRadius))
	var _animate := bool(cmd.get("animate", true))
	var _touched := RevealAround(Vector2i(int(_cell[0]), int(_cell[1])), maxi(_radius, 1), _animate)
	return Ok({"cells": _touched.size()})


func CmdRevealBuildings(cmd: Dictionary) -> Dictionary:
	var _touched := RevealBuildings(bool(cmd.get("animate", false)))
	return Ok({"cells": _touched.size()})


func CmdClockControl(cmd: Dictionary) -> Dictionary:
	var _action := str(cmd.get("action", ""))
	if _action == "start":
		StartClock(float(cmd.get("initialHours", -1.0)))
	elif _action == "stop":
		StopClock()
	elif _action == "battlePause":
		SetBattlePaused(bool(cmd.get("paused", false)))
	elif _action == "SetDayNight":
		SetDayNight(float(cmd.get("dayMinutes", 0.0)), float(cmd.get("nightMinutes", 0.0)))
	else:
		return Fail(MODEL.ERR_BAD_COMMAND)
	return Ok({"clock": DictAt(PROTOCOL.STATE_CLOCK)})


func CraftCapabilities() -> Array:
	var _raw: Variant = state.get(MODEL.WKEY_CRAFT_CAPABILITIES, [])
	return (_raw as Array).duplicate() if _raw is Array else []


func HasCraftCapability(capability: String) -> bool:
	return CraftCapabilities().has(capability.strip_edges())


func AddCraftCapability(capability: String) -> bool:
	var _key := capability.strip_edges()
	var _values := CraftCapabilities()
	if _key.is_empty() or _values.has(_key):
		return false
	_values.append(_key)
	StoreCraftCapabilities(_values)
	return true


func RemoveCraftCapability(capability: String) -> bool:
	var _key := capability.strip_edges()
	var _values := CraftCapabilities()
	if not _values.has(_key):
		return false
	_values.erase(_key)
	StoreCraftCapabilities(_values)
	return true


func ClearCraftCapabilities() -> bool:
	if CraftCapabilities().is_empty():
		return false
	StoreCraftCapabilities([])
	return true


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
	return Ok({"CraftCapabilities": CraftCapabilities()})


func StoreCraftCapabilities(values: Array) -> void:
	state[MODEL.WKEY_CRAFT_CAPABILITIES] = values.duplicate()
	BumpRev()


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

## 英雄当前格（Vector2i）。视图的 _hero_cell 只是本状态的事件驱动缓存。
func HeroCellValue() -> Vector2i:
	var _cell := CellOf(DictAt(PROTOCOL.STATE_HERO).get("cell", null))
	if _cell.is_empty():
		return Vector2i(-1, -1)
	return Vector2i(int(_cell[0]), int(_cell[1]))


## 当前控制角色 id（party.controlled_id）。
func ControlledIdValue() -> String:
	return str(DictAt(MODEL.WKEY_PARTY).get("ControlledId", HERO_ID))


## 队伍格只读表（hero_id → Vector2i）：与 party.members 同一份数据，按需转成格类型。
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


## 队伍行为只读表（hero_id → hold/follow）。
func MemberAIMap() -> Dictionary:
	var _out: Dictionary = {}
	var _members: Dictionary = DictAt(MODEL.WKEY_PARTY).get("members", {})
	for _rawId in _members.keys():
		var _row: Dictionary = _members[_rawId] if _members[_rawId] is Dictionary else {}
		_out[str(_rawId)] = str(_row.get("ai", "hold"))
	return _out


## 点怪交战意图（怪 id；空 = 没有）。
func PendingEncounter() -> String:
	return pendingEncounterId


## 名单清洗 + 队员落位：主控格跟英雄格；分离队员保留旧格，首次出场挑邻格（不占英雄格/别人格）。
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
	var _controlled := str(_party.get("ControlledId", HERO_ID))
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
			if not _used.has(_candidate) and LOGIC.InBounds(_candidate, mapW, mapH) \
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


## 最近的可走格（逐圈找）：出生格被建筑占住时用，最远 SPAWN_SHIFT_RING 圈。
func NearestOpenCell(cell: Vector2i) -> Vector2i:
	for _ring in range(1, SPAWN_SHIFT_RING + 1):
		for _dy in range(-_ring, _ring + 1):
			for _dx in range(-_ring, _ring + 1):
				if maxi(absi(_dx), absi(_dy)) != _ring:
					continue
				var _cand := cell + Vector2i(_dx, _dy)
				if not LOGIC.InBounds(_cand, mapW, mapH):
					continue
				if IsSolid(_cand):
					continue
				return _cand
	return cell


## A 范围：cells 为可达格集合、edges 为补红边的不可走格（探针与视图画层共用）。
func QueryMoveRange(start: Vector2i) -> Dictionary:
	if grid == null or not gridReady:
		return {"cells": {}, "edges": {}}
	var _cells := LOGIC.ComputeMoveRange(start, grid, gatePairs, mapW, mapH, MOVE_RANGE)
	var _edges := LOGIC.BlockedEdgeCells(_cells, start, grid, mapW, mapH, MOVE_RANGE)
	return {"cells": _cells, "edges": _edges}


## 全图 A* 查询（预览/跟随补路）：预算 ≤ 0 不限展开格数。
func QueryPath(from: Vector2i, to: Vector2i, budget: int = -1) -> Array:
	if grid == null or not gridReady:
		return []
	return LOGIC.FindPath(from, to, grid, gatePairs, worldMap, mapW, mapH,
		TileSize(), budget)


## 点怪接近格（正交 4 格里离英雄最近的可走格）；非怪格原样返回，四邻全死返回 (-1,-1)。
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
		if not LOGIC.InBounds(_near, mapW, mapH):
			continue
		if IsSolid(_near):
			continue
		var _dist := absi(_near.x - _hero.x) + absi(_near.y - _hero.y)
		if _dist < _bestDist:
			_best = _near
			_bestDist = _dist
	return _best


## 直走顶怪：被挡方向（屏幕向量）上点积最大的那格怪；没有返回空字典。
func BumpMonster(dir: Vector2) -> Dictionary:
	if dir.length() <= 0.0001:
		return {}
	var _dirN := dir.normalized()
	var _hero := HeroCellValue()
	var _best: Dictionary = {}
	var _bestDot := 0.3
	for _rawOff in AROUND_NEIGHBORS:
		var _offset: Vector2i = _rawOff
		var _monster := MonsterObjAt(_hero + _offset)
		if _monster.is_empty():
			continue
		var _stepScreen := Vector2(float(_offset.x - _offset.y),
			float(_offset.x + _offset.y) * 0.5).normalized()
		var _dot := _stepScreen._dot(_dirN)
		if _dot > _bestDot:
			_bestDot = _dot
			_best = _monster
	return _best


## 分帧寻路任务是否还在算（视图用它决定镜头是否先停在原地）。
func PathPending() -> bool:
	return not pathJob.is_empty()


## 发起寻路的网格修订号（视图在发 move 命令前设置；天灾改格后据此作废分帧任务）。
func PathRev() -> int:
	return pathRev


func SetPathRev(value: int) -> void:
	pathRev = value


## 每帧推一片窗口 A*：算完发 hero_path_started/hero_blocked；返回 {pending}。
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


## 立即把剩余预算跑完（点击同步算路的兜底入口）。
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


## 作废进行中的寻路任务（换目标/传送/网格改动）；不发提示，调用方各自决定文案。
func CancelPathJob() -> void:
	pathJob = {}


## 加载期落英雄格（不发事件、不 bump rev）：出生格与 B4 恢复格由视图装载时灌入。
func SetHeroCell(cell: Vector2i) -> void:
	var _hero: Dictionary = DictAt(PROTOCOL.STATE_HERO)
	_hero["cell"] = [cell.x, cell.y]
	_hero["path"] = []
	_hero["pathI"] = 0
	_hero["stepT"] = 0.0
	state[PROTOCOL.STATE_HERO] = _hero
	pendingEncounterId = ""
	pathJob = {}


func CmdControlSwitch(cmd: Dictionary) -> Dictionary:
	var _id := str(cmd.get("heroId", ""))
	var _party: Dictionary = DictAt(MODEL.WKEY_PARTY)
	if _id.is_empty() or _id == str(_party.get("ControlledId", HERO_ID)):
		return Ok({"cell": CellWire(HeroCellValue()),
			"ControlledId": ControlledIdValue()})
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
	var _oldId := str(_party.get("ControlledId", HERO_ID))
	var _oldRow: Dictionary = _members.get(_oldId, {}) if _members.get(_oldId) is Dictionary else {}
	_oldRow["cell"] = [_hero.x, _hero.y]
	_members[_oldId] = _oldRow
	_party["members"] = _members
	_party["ControlledId"] = _id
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
	pendingEncounterId = ""
	pathJob = {}
	BumpRev()
	EmitStateChanged(["hero", "party"])
	EventsOut.emit([{"kind": MODEL.WEVT_HERO_MOVED, "cell": [_target.x, _target.y],
		"facing": int(_heroRow.get("facing", -1))}])
	return Ok({"cell": [_target.x, _target.y], "ControlledId": _id,
		"members": MemberCellsMap()})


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


## 分离队员走一格上报：跟随件由视图控制器推进，落格归 sim（只校验界内，走不走得动由控制器判）。
func CmdMemberStep(cmd: Dictionary) -> Dictionary:
	var _id := str(cmd.get("heroId", ""))
	var _cell := CellOf(cmd.get("cell", null))
	if _id.is_empty() or _cell.is_empty():
		return Fail(MODEL.ERR_BAD_COMMAND)
	var _at := Vector2i(int(_cell[0]), int(_cell[1]))
	if not LOGIC.InBounds(_at, mapW, mapH):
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


func CmdQueryMoveRange(cmd: Dictionary) -> Dictionary:
	var _cell := CellOf(cmd.get("start", cmd.get("cell", null)))
	if _cell.is_empty():
		return Fail(MODEL.ERR_BAD_COMMAND)
	var _start := Vector2i(int(_cell[0]), int(_cell[1]))
	if not LOGIC.InBounds(_start, mapW, mapH):
		return Fail(MODEL.ERR_OUT_OF_RANGE)
	return Ok(QueryMoveRange(_start))


func CmdQueryPath(cmd: Dictionary) -> Dictionary:
	var _from := CellAny(cmd.get("from", null))
	var _to := CellAny(cmd.get("to", null))
	if _from.x < 0 or _to.x < 0:
		return Fail(MODEL.ERR_BAD_COMMAND)
	if not LOGIC.InBounds(_from, mapW, mapH) or not LOGIC.InBounds(_to, mapW, mapH):
		return Fail(MODEL.ERR_OUT_OF_RANGE)
	var _path := QueryPath(_from, _to, int(cmd.get("budget", -1)))
	return Ok({"path": CellsWire(_path)})


## 起步：落账 hero.path 并发 hero_path_started（视图据此把路径交给控制器）。
## fallback = 目标不可达/超预算，路径只到"离点击最近的可达点"（视图给提示用）。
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


## 分帧任务收尾：拿到路就起步，拿不到发 hero_blocked（视图提示"走不过去"）。
## 英雄在算路期间被别的命令挪过格时（起终点对不上）按 blocked 处理，不硬套旧路。
func FinishWindowSearch(state: Dictionary) -> Dictionary:
	var _path := LOGIC.WindowSearchPath(state)
	var _hero := HeroCellValue()
	if _path.size() < 2 or (_path[0] as Vector2i) != _hero:
		EventsOut.emit([{"kind": MODEL.WEVT_HERO_BLOCKED, "cell": CellWire(_hero)}])
		return {"pending": false, "blocked": true}
	return BeginHeroPath(_path, true, bool(state.get("fallback", false)))


## 点格上的怪 id（没有空串）。
func MonsterIdAt(cell: Vector2i) -> String:
	var _obj := MonsterObjAt(cell)
	if _obj.is_empty():
		return ""
	return str(_obj.get("id", ""))


func MonsterObjAt(cell: Vector2i) -> Dictionary:
	if store == null:
		return {}
	var _obj: Dictionary = store.At(cell)
	if _obj.is_empty() or str(_obj.get("type", "")) != "monster":
		return {}
	return _obj


## 地形可走判定（大地图点选的先验口径）：越界/网格未就绪视为不可走；
## 怪封出来的格子按“角色”放行（点怪 = 走到贴身格交战），和山/水/建筑占地区分开。
func CellWalkable(cell: Vector2i) -> bool:
	if not LOGIC.InBounds(cell, mapW, mapH) or grid == null or not gridReady:
		return false
	if not grid.is_point_solid(cell):
		return true
	return not MonsterObjAt(cell).is_empty()


func IsSolid(cell: Vector2i) -> bool:
	if grid != null and gridReady:
		return grid.is_point_solid(cell)
	return blocked.has(CellKey(cell.x, cell.y))


func SetPendingEncounter(id: String) -> void:
	pendingEncounterId = id
	var _encounter: Dictionary = DictAt(MODEL.WKEY_ENCOUNTER)
	_encounter["pendingMonsterId"] = id
	state[MODEL.WKEY_ENCOUNTER] = _encounter


## 落地结算：身边（八方）就是记下的那只怪才算命中，返回其 id。
func TakeEncounterResult(cell: Vector2i) -> String:
	var _wanted := pendingEncounterId
	SetPendingEncounter("")
	if _wanted.is_empty():
		return ""
	for _rawOff in AROUND_NEIGHBORS:
		var _offset: Vector2i = _rawOff
		var _monster := MonsterObjAt(cell + _offset)
		if not _monster.is_empty() and str(_monster.get("id", "")) == _wanted:
			return _wanted
	return ""


func CellWire(cell: Vector2i) -> Array:
	return [cell.x, cell.y]


func CellsWire(cells: Array) -> Array:
	var _out: Array = []
	for _raw in cells:
		if _raw is Vector2i:
			var _cell: Vector2i = _raw
			_out.append([_cell.x, _cell.y])
	return _out


## 寻路窗口参数：认 Rect2i / {x,y,w,h} / [x,y,w,h]；解析失败返回空矩形（视图按"走不过去"处理）。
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

func LedgerDayNow() -> int:
	var _portValue: Variant = ports.get("clockDay", null)
	if _portValue is Callable and (_portValue as Callable).is_valid():
		return maxi(0, int((_portValue as Callable).call()))
	return maxi(0, int(DictAt(PROTOCOL.STATE_CLOCK).get("days", 0)))


func LedgerDespawnNow(cell: Vector2i) -> bool:
	return DespawnObject(cell)


## 补刷落点同生成期口径：森林树格上不补（树不在仓库，靠树哈希判）；
## 物件/占地/英雄格由 spawn_object 内部各自把住（仓库占用、红格、占地）。
func LedgerSpawnNow(cell: Vector2i, data: Dictionary) -> bool:
	if LOGIC.ForestTreeHash(worldMap, cell) >= 0:
		return false
	return SpawnObject(&"monster", cell, data)


## 视图在 S2 仍持有英雄格；没接端口时退回 state.hero.cell。
## 英雄格的内部口径（S4）：state.hero.cell 是唯一真源；
## 端口 hero_cell 只在上层尚未灌状态时兜底（老装配/探针），不参与跑图期判定。
func HeroCellNow() -> Array:
	var _stateCell := CellOf(DictAt(PROTOCOL.STATE_HERO).get("cell", null))
	if not _stateCell.is_empty():
		return _stateCell
	var _portValue: Variant = ports.get("HeroCell", null)
	if _portValue is Callable and (_portValue as Callable).is_valid():
		return CellOf((_portValue as Callable).call())
	return _stateCell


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


func CmdDespawn(cmd: Dictionary) -> Dictionary:
	var _cell := CellOf(cmd.get("cell", null))
	if _cell.is_empty():
		return Fail(MODEL.ERR_BAD_COMMAND)
	if not DespawnObject(Vector2i(int(_cell[0]), int(_cell[1]))):
		return Fail(MODEL.ERR_NO_TARGET)
	return Ok({})


## 移动类命令的前置闸门：战斗中让位、非控制英雄拒绝、雷击定身期间不受理。
## 定身结束分钟由 S7 的定身命令写入 hero.stun_until_minute（当前恒 0，行为与现状一致）。
func MovementGate(cmd: Dictionary) -> String:
	if bool(DictAt(MODEL.WKEY_FLAGS).get("BattleActive", false)):
		return MODEL.ERR_BATTLE_BUSY
	var _controlled := str(DictAt(MODEL.WKEY_PARTY).get("ControlledId", HERO_ID))
	if cmd.has("heroId") and str(cmd.get("heroId", "")) != _controlled:
		return MODEL.ERR_NOT_OWNER
	if int(DictAt(PROTOCOL.STATE_HERO).get("stunUntilMinute", 0)) > 0:
		return MODEL.ERR_BUSY
	return ""


## ---- 状态骨架 / 校验 ----

func RulesOf(config: Dictionary) -> Dictionary:
	return {
		"HeroSpeedPx": float(config.get("HeroSpeedPx", 300.0)),
		"revealEvery": int(config.get("revealEvery", 3)),
		"revealRadius": int(roundf(float(config.get("revealRadius", 0.0)))),
		"npcWalkScale": float(config.get("npcWalkScale", 0.35)),
		"MonsterBattleRounds": int(config.get("MonsterBattleRounds", 0)),
		"GrowthEnabled": bool(config.get("GrowthEnabled", true)),
		"EnemyExpEnabled": bool(config.get("EnemyExpEnabled", true)),
		"tuning": DupValue(config.get("tuning", {})),
		"aiSettings": DupValue(config.get("aiSettings", {})),
		"dayMinutes": float(config.get("dayMinutes", 0.0)),
		"nightMinutes": float(config.get("nightMinutes", 0.0)),
	}


## 地图状态按引用收（不复制）：objects 必须与仓库 _objects 同一数组，
## tiles/starts 也不该在 sim 里再存一份 —— 单一真源，get_state 输出时才深拷贝。
func NormalizedMap(raw: Dictionary) -> Dictionary:
	return {
		"w": int(raw.get("w", raw.get("width", 0))),
		"h": int(raw.get("h", raw.get("height", 0))),
		"tiles": raw.get("tiles", ""),
		"starts": raw.get("starts", []),
		"objects": raw.get("objects", []),
		"solid": raw.get("solid", []),
	}


func DefaultClock(dayMinutes: float, nightMinutes: float, running: bool) -> Dictionary:
	return {
		"seconds": 0.0, "days": 0,
		"dayMinutes": dayMinutes, "nightMinutes": nightMinutes,
		"running": running, "battlePaused": false, "initialized": false,
	}


func DefaultHero(cell: Array) -> Dictionary:
	return {
		"id": HERO_ID, "cell": cell, "facing": -1, "stunUntilMinute": 0,
		"path": [], "pathI": 0, "stepT": 0.0,
	}


func DefaultFlags() -> Dictionary:
	return {"BattleActive": false, "GridRev": 0}


## 旧档/远程进房缺键时补骨架，保证 get_state 始终结构齐全（不覆盖已有值）。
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
		state[MODEL.WKEY_PARTY] = {"ControlledId": HERO_ID, "members": {}}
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
			"NowHour": 0.0, "timelineIndex": 0, "cycleBase": 0,
			"periods": [], "weatherPeriods": [], "weatherSets": [],
		}
	if not state.has(MODEL.WKEY_ENCOUNTER):
		state[MODEL.WKEY_ENCOUNTER] = {"pendingMonsterId": ""}
	if not state.has(MODEL.WKEY_FLAGS):
		state[MODEL.WKEY_FLAGS] = DefaultFlags()
	if not state.has(MODEL.WKEY_CRAFT_CAPABILITIES):
		state[MODEL.WKEY_CRAFT_CAPABILITIES] = []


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


## S1 占位路径：先 x 后 y 的直线推进（不含起点）；正式寻路/窗口 A* 归 S4。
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


## 英雄格的 Vector2i 视图（内部算法用）；非法格返回 (-1,-1)。
func HeroVec() -> Vector2i:
	return HeroCellValue()


## 存档读回的城格可能是 Vector2i、[x,y]、字典或 "(x, y)" 字符串（run_snapshot 口径）：四种都认。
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


func CellEqual(a: Variant, b: Array) -> bool:
	if b.size() < 2:
		return false
	var _cell := CellOf(a)
	return not _cell.is_empty() and int(_cell[0]) == int(b[0]) and int(_cell[1]) == int(b[1])


func CellKey(x: int, y: int) -> String:
	return "%d,%d" % [x, y]


## ---- RNG 流 / 修订号 / 返回 ----

func SeedRngs(runSeed: int) -> void:
	var _overridesValue: Variant = ports.get("rngSeeds", {})
	var _overrides: Dictionary = {}
	if _overridesValue is Dictionary:
		_overrides = _overridesValue
	_rng.clear()
	for _stream in MODEL.RNG_STREAMS:
		var _rng := RandomNumberGenerator.new()
		_rng.seed = DeriveSeed(runSeed, str(_stream))
		var _overrideValue := int(_overrides.get(_stream, 0))
		if _overrideValue != 0:
			_rng.seed = _overrideValue
		_rng[str(_stream)] = _rng


func RestoreRngs() -> void:
	var _states: Dictionary = DictAt(MODEL.WKEY_RNG)
	var _runSeed := int(DictAt(MODEL.WKEY_RUN).get("seed", 0))
	_rng.clear()
	for _stream in MODEL.RNG_STREAMS:
		var _rng := RandomNumberGenerator.new()
		var _stateValue: Variant = _states.get(_stream, null)
		if IsNumber(_stateValue):
			_rng.state = int(_stateValue)
		else:
			_rng.seed = DeriveSeed(_runSeed, str(_stream))
		_rng[str(_stream)] = _rng


func RngStates() -> Dictionary:
	var _out := {}
	for _stream in MODEL.RNG_STREAMS:
		var _rng: Variant = _rng.get(_stream, null)
		if _rng == null:
			_out[str(_stream)] = 0
		else:
			_out[str(_stream)] = int((_rng as RandomNumberGenerator).state)
	return _out


func DeriveSeed(runSeed: int, stream: String) -> int:
	return runSeed + int(MODEL.RNG_SEED_OFFSETS.get(stream, 0))


func GridRev() -> int:
	return int(DictAt(MODEL.WKEY_FLAGS).get("GridRev", 0))


func BumpRev() -> int:
	var _flags: Dictionary = DictAt(MODEL.WKEY_FLAGS)
	var _rev := int(_flags.get("GridRev", 0)) + 1
	_flags["GridRev"] = _rev
	state[MODEL.WKEY_FLAGS] = _flags
	return _rev


func EmitStateChanged(keys: Array) -> void:
	StateChanged.emit({"rev": GridRev(), "keys": keys})


func Ok(data: Dictionary = {}) -> Dictionary:
	return {"ok": true, "error": "", "code": 0, "data": data, "rev": GridRev()}


func Fail(err: String) -> Dictionary:
	return {"ok": false, "error": err, "code": MODEL.CodeOf(err), "data": {}, "rev": GridRev()}


## ---- 小工具 ----

func DictAt(key: String) -> Dictionary:
	var _value: Variant = state.get(key, {})
	if _value is Dictionary:
		return _value as Dictionary
	return {}


func DupValue(value: Variant) -> Variant:
	if value is Dictionary:
		return (value as Dictionary).duplicate(true)
	if value is Array:
		return (value as Array).duplicate(true)
	return value


func IsNumber(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT
