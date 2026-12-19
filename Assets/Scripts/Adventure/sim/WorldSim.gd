class_name WorldSim
extends "res://Assets/Scripts/Core/authority/WorldAuthority.gd"

# 世界模拟内核 负责世界物件 刷怪 账本 行走网格 雾 时钟 排班和主角寻路 不依赖场景

# 世界模拟数据模型定义脚本
const MODEL := preload("res://Assets/Scripts/Adventure/sim/WorldSimModelDefine.gd")
# 世界状态编解码脚本
const CODEC := preload("res://Assets/Scripts/Adventure/sim/WorldSimCodec.gd")
# 世界逻辑工具脚本
const LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
# 冒险世界模型定义脚本
const WORLD_MODEL := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
# 时钟逻辑工具脚本
const CLOCK_LOGIC := preload("res://Assets/Scripts/Clock/ClockLogic.gd")
# 世界物件仓库脚本
const STORE_SCRIPT := preload("res://Assets/Scripts/Adventure/WorldObjectStore.gd")
# 世界刷怪器脚本
const SPAWNER_SCRIPT := preload("res://Assets/Scripts/Adventure/WorldSpawner.gd")
# 怪物账本脚本
const LEDGER_SCRIPT := preload("res://Assets/Scripts/Adventure/WorldMonsterLedger.gd")
# 队伍账本脚本
const TEAM_LEDGER_SCRIPT := preload("res://Assets/Scripts/Adventure/WorldTeamLedger.gd")
# 敌方成长脚本
const ENEMY_GROWTH_SCRIPT := preload("res://Assets/Scripts/Adventure/WorldEnemyGrowth.gd")
# 挖掘账本脚本
const DIG_LEDGER_SCRIPT := preload("res://Assets/Scripts/Adventure/WorldDigLedger.gd")
# 世界事件运行时脚本
const RUNTIME_SCRIPT := preload("res://Assets/Scripts/Adventure/WorldEventRuntime.gd")
# 交互形状表脚本
const SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")
# 怪物大脑脚本
const BRAIN_SCRIPT := preload("res://Assets/Scripts/Adventure/MonsterBrain.gd")
# 怪物调度器脚本
const SCHEDULER_SCRIPT := preload("res://Assets/Scripts/Adventure/MonsterScheduler.gd")
# NPC 大脑脚本
const NPC_BRAIN_SCRIPT := preload("res://Assets/Scripts/Adventure/NpcBrain.gd")

# 默认英雄编号
const HERO_ID := "1"

# 配置和状态是否已装载
var loaded := false
# 权威世界状态字典
var state: Dictionary = {}
# 外部注入端口表
var ports: Dictionary = {}
# 随机流名到随机数发生器的映射
var rngStreams: Dictionary = {}
# 动态等级开关 开启后补刷怪物按玩家上阵最高等级重新定级
var monsterDynamicLevel := false
# 动态等级浮动值 默认 2
var monsterDynamicSpread := 2
# 本图怪物等级上下限 0 表示不限制 动态结果也夹在这里
var monsterLevelMin := 0
# 怪物等级上限
var monsterLevelMax := 0
# 静态阻挡格表 键为行列字符串
var blocked: Dictionary = {}

# ---- S2 世界物件与行走网格 地图与视图共用同一份引用 ----
var worldMap: Dictionary = {}
# 地图宽度
var MapW := 0
# 地图高度
var MapH := 0
# 物件仓库实例
var store = null
# 刷怪器实例
var spawner = null
# 怪物账本实例
var ledger = null
# 队伍账本实例 独立订阅仓库信号
var teamLedger = null
# 敌方成长实例 只放内存 不进存档和跑局快照
var enemyGrowth = null
# 挖掘账本实例 记录有货格 挖空天数和已挖次数
var digLedger = null
# 寻路网格实例
var grid: AStarGrid2D = null
# 城门通道对列表
var gatePairs: Array = []
# 按锚点格记录的物件占地偏移
var gridFootprints: Dictionary = {}
# 交互形状表
var interactShapes: Dictionary = {}
# 网格是否已建好
var gridReady := false
# 是否已绑定仓库信号
var objectEventsBound := false
# 网格分帧建图的当前阶段 由视图每帧推进
var gridStage := MODEL.WGRID_STAGE_IDLE
# 深水扫描的中间状态
var gridScan: Dictionary = {}
# 各格是否为深水
var gridDeep: Dictionary = {}
# 建图时扫描到的物件数组
var gridObjects: Array = []
# 建图游标当前行号
var gridY := 0
# 建图游标当前物件序号
var gridObjIndex := 0
# 建图已完成的步数计数
var gridDoneCount := 0

# ---- S5a 怪物 AI 执行器与调度器由仿真持有 ----
var monsterFacade = null
# 怪物行为设置
var monsterSettings: Dictionary = {}
# AI 服务端口
var aiService = null
# 怪物 id 到大脑的映射
var monsterBrains: Dictionary = {}
# 怪物思考调度器
var monsterScheduler = null
# 下次同步活跃窗的倒计时
var monsterAiTimer := 0.0
# 怪物 uid 前缀
var monsterUidPrefix := "monster:local"


# 装配怪物 AI 门面由视图构建
func SetupMonsterAI(facade, settings: Dictionary, aiService = null) -> void:
	DisposeMonsterAI()
	monsterFacade = facade
	monsterSettings = settings.duplicate(true) if settings != null else {}
	self.aiService = aiService
	monsterScheduler = SCHEDULER_SCRIPT.new()
	monsterScheduler.SetBudgetMs(float(monsterSettings.get("monsterThinkBudgetMs", 2.0)))
	monsterAiTimer = 0.0
	# 取运行信息段
	var _run: Dictionary = DictAt(MODEL.WKEY_RUN)
	monsterUidPrefix = "monster:%s" % str(_run.get("id", "runLocal"))


# 取怪物大脑映射表
func MonsterBrains() -> Dictionary:
	return monsterBrains


# 取怪物调度器
func MonsterScheduler():
	return monsterScheduler


# 每帧驱动 先按节拍同步活跃窗 再交给调度器推进
func TickMonsterAI(delta: float) -> void:
	if not loaded or monsterFacade == null or monsterScheduler == null:
		return
	monsterAiTimer -= delta
	if monsterAiTimer <= 0.0:
		monsterAiTimer = float(monsterSettings.get("monsterAiSyncSeconds", 0.5))
		SyncMonsterBrains()
	monsterScheduler.Tick(delta)


# 同步活跃怪物大脑 进入窗口的建大脑 离开窗口的回收
func SyncMonsterBrains() -> void:
	if ledger == null or store == null or monsterFacade == null:
		return
	# 读取当前英雄格
	var _heroArr := HeroCellNow()
	if _heroArr.size() < 2:
		return
	# 英雄格转成向量
	var _hero := Vector2i(int(_heroArr[0]), int(_heroArr[1]))
	# 取活跃窗口内的怪物 id
	var _ids: Array = ledger.ActiveWindowIds(_hero)
	# 记录本次保留的大脑
	var _keep: Dictionary = {}
	# 逐个处理窗口内的怪
	for _rawId in _ids:
		# 怪物 id
		var _id := str(_rawId)
		# 取该怪的账本槽
		var _slot: Dictionary = ledger.Slot(_id)
		if _slot.is_empty() or not bool(_slot.get("alive", false)):
			continue
		# 怪物当前所在格
		var _at: Vector2i = _slot.get("atCell", Vector2i(-1, -1))
		# 取该格上的物件
		var _obj: Dictionary = store.At(_at)
		if _obj.is_empty() or str(_obj.get("type", "")) != "monster":
			continue
		_keep[_id] = true
		if monsterBrains.has(_id):
			continue
		# 日常 AI 优先按角色数据读，读不到才用数据配置的兜底日常
		var _aiId := MonsterDailyAiOf(_obj)
		# 新建怪物大脑
		var _brain = BRAIN_SCRIPT.new()
		_brain.Setup(monsterFacade, _obj, _aiId, "%s:%s" % [monsterUidPrefix, _id],
			_slot.get("cell", _at), aiService)
		_brain.ApplySettings(monsterSettings)
		monsterBrains[_id] = _brain
	# 回收不再活跃的大脑
	for _rawId in monsterBrains.keys():
		if not _keep.has(str(_rawId)):
			DropMonsterBrain(str(_rawId), true)
	# 收集要调度的全部大脑
	var _ordered: Array = []
	# 逐个取出大脑
	for _rawId in monsterBrains.keys():
		_ordered.append(monsterBrains[_rawId])
	monsterScheduler.SetBrains(_ordered)


# 取怪物日常 AI：角色数据配置优先，读不到才用 aiSettings 的兜底日常。
func MonsterDailyAiOf(obj: Dictionary) -> String:
	var _aiId := ResolveMonsterDailyAi(obj)
	if _aiId.is_empty():
		_aiId = str(monsterSettings.get("monsterAiDefault", "")).strip_edges()
	return _aiId


# 经门面向角色数据查 dailyAi，空串表示没配。
func ResolveMonsterDailyAi(obj: Dictionary) -> String:
	if monsterFacade == null:
		return ""
	var _resolver: Variant = null
	if monsterFacade is Dictionary:
		_resolver = (monsterFacade as Dictionary).get("DailyAi", null)
	else:
		_resolver = monsterFacade.get("DailyAi")
	if _resolver is Callable and (_resolver as Callable).is_valid():
		return str((_resolver as Callable).call(obj)).strip_edges()
	return ""


# 收掉一只怪物的大脑 需要时先让它回到原位
func DropMonsterBrain(id: String, recall := false) -> void:
	# 取这只怪的大脑
	var _brain = monsterBrains.get(id)
	if _brain != null:
		if recall:
			_brain.RecallBeforeDrop()
		_brain.Dispose()
	monsterBrains.erase(id)


# 释放全部怪物 AI 资源
func DisposeMonsterAI() -> void:
	# 逐个释放所有大脑
	for _rawId in monsterBrains.keys():
		# 取出该大脑
		var _brain = monsterBrains[_rawId]
		if _brain != null:
			_brain.Dispose()
	monsterBrains.clear()
	if monsterScheduler != null:
		monsterScheduler.Clear()
	monsterFacade = null
	aiService = null
	monsterAiTimer = 0.0


# ---- S5b NPC AI 大脑归仿真 单位和表现仍归视图 ----
var npcBrain = null


# 装配 NPC 大脑
func SetupNpcAI(facade, settings: Dictionary) -> void:
	npcBrain = NPC_BRAIN_SCRIPT.new()
	npcBrain.Setup(facade)
	npcBrain.ApplySettings(settings.duplicate(true) if settings != null else {})


# 取 NPC 大脑实例
func NpcBrain():
	return npcBrain


# 推进 NPC 的 AI 思考
func TickNpcAI(unit: Dictionary, delta: float) -> void:
	if npcBrain != null:
		npcBrain.TickNpcAI(unit, delta)


# NPC 无大脑时的兜底行为
func NpcAIFallback(unit: Dictionary, delta: float) -> void:
	if npcBrain != null:
		npcBrain.NpcAIFallback(unit, delta)


# 推进全体 NPC 的感知
func TickNpcPerception(units: Dictionary) -> void:
	if npcBrain == null or units.is_empty():
		return
	# 逐个推进 NPC 感知
	for _key in units.keys():
		npcBrain.TickPerception(units[_key])


# 让全场 NPC 感知一次战斗发生
func NpcWitnessBattle(units: Dictionary, at: Vector2i) -> void:
	if npcBrain == null or units.is_empty():
		return
	# 逐个通知 NPC 目睹战斗
	for _key in units.keys():
		npcBrain.PerceiveBattle(units[_key], at)


# 释放 NPC AI 资源
func DisposeNpcAI() -> void:
	npcBrain = null


# ---- S6 交互服务 持有和轮询归仿真 实例由视图注入 ----
var interaction = null


# 注入交互服务
func SetInteraction(service) -> void:
	interaction = service


# 取交互服务实例
func Interaction():
	return interaction


# 轮询一次交互服务 返回处理数量
func TickInteraction() -> int:
	if interaction == null:
		return 0
	return int(interaction.PollInteractions())


# ---- S7 天灾状态镜像 权威状态收进仿真 ----
var disasterBridge = null


# 注入天灾桥
func SetDisasterBridge(bridge) -> void:
	disasterBridge = bridge


# 取天灾桥实例
func DisasterBridge():
	return disasterBridge


# 触发一次天灾 决策在仿真 效果由桥执行
func TriggerDisaster(kind: StringName, center: Vector2i, radius: int,
		durationHours: float = 0.0) -> void:
	if disasterBridge != null and disasterBridge.has_method("TriggerDisasterAt"):
		disasterBridge.TriggerDisasterAt(kind, center, radius, durationHours)


# 把天灾桥的灾情和焦土镜像进状态
func MirrorDisasterState() -> void:
	if disasterBridge == null:
		return
	if disasterBridge.has_method("Disasters"):
		state[MODEL.WKEY_DISASTERS] = disasterBridge.Disasters().duplicate(true)
	if disasterBridge.has_method("Scorched"):
		# 收集焦土格坐标
		var _cells: Array = []
		# 逐个处理焦土格
		for _cell in disasterBridge.Scorched().keys():
			if _cell is Vector2i:
				_cells.append([int((_cell as Vector2i).x), int((_cell as Vector2i).y)])
		# 取资源状态子数据。
		var _res: Dictionary = DictAt(MODEL.WKEY_RESOURCES)
		_res["scorched"] = _cells
		state[MODEL.WKEY_RESOURCES] = _res
	# 读天灾桥的网格版本号。
	var _rev: Variant = disasterBridge.get("gridRev")
	if _rev != null:
		# 取标记位子数据。
		var _flags: Dictionary = DictAt(MODEL.WKEY_FLAGS)
		_flags["gridRev"] = int(_rev)
		state[MODEL.WKEY_FLAGS] = _flags


# ---- S3 雾 时钟 世界事件排班 探索表由仿真持有 ----
var explored: Dictionary = {}
# 每步揭雾半径 视图可经设置入口覆盖
var revealRadius := MODEL.WREVEAL_RADIUS_DEFAULT
# 世界事件排班实例 由仿真的时钟小时驱动
var runtime = null
# 世界事件排班配置
var runtimeConfig: Dictionary = {}
# 排班在 tick 内产生的副作用事件 攒到本拍末一次外发
var pendingEvents: Array = []
# 是否正处在 tick 调用中
var inTick := false
# 排班一秒节拍的累计时间
var eventAccum := 1.0
# 当前天气条目的指纹 变化时才发天气事件
var weatherSig := ""
# 探索表是否脏 导出状态时才重编码位图
var fogDirty := true

# ---- S4 主角与队伍逻辑格 寻路命令 点怪后会记下交战意图 ----
var PendingEncounterId := ""
# 回合式点地的移动范围半径
const MOVE_RANGE := 10
# 分离队员找落点时的邻格偏移顺序
const FOLLOWER_OFFSETS: Array = [
	Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1),
	Vector2i(2, 0), Vector2i(0, 2), Vector2i(-2, 0),
]
# 出生格被挡住时逐圈找落点的最远圈数
const SPAWN_SHIFT_RING := 8
# 四个正交邻格偏移
const DIRECT_NEIGHBORS: Array = [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
]
# 八个方向邻格偏移
const AROUND_NEIGHBORS: Array = [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1),
]
# 点击寻路的同步时间预算 微秒
const PATH_SYNC_BUDGET_US := 4000
# 点击寻路每帧步进预算 微秒
const PATH_STEP_BUDGET_US := 3500
# 跨帧推进中的寻路任务数据
var pathJob: Dictionary = {}
# 发起寻路时的网格版本号，网格改动后用它作废旧任务。
var pathRev := 0


# 装配仿真 读取运行配置 规则值和地图数据
func Setup(config: Dictionary = {}, ports: Dictionary = {}) -> void:
	self.ports = ports
	enemyGrowth = ENEMY_GROWTH_SCRIPT.new()
	# 动态等级开启后敌方被动成长 等级跟随玩家 不涨经验
	enemyGrowth.Setup(bool(config.get("growthEnabled", true)),
		bool(config.get("enemyExpEnabled", true)),
		bool(config.get("monsterDynamicLevel", false)))
	# 读取运行种子
	var _runSeed := int(config.get("seed", 0))
	monsterDynamicLevel = bool(config.get("monsterDynamicLevel", false))
	monsterDynamicSpread = clampi(int(config.get("monsterDynamicSpread", 2)), 0, 20)
	monsterLevelMin = clampi(int(config.get("monsterLevelMin", 0)), 0, 65535)
	monsterLevelMax = clampi(int(config.get("monsterLevelMax", 0)), monsterLevelMin, 65535)
	# 读取运行 id
	var _runId := str(config.get("runId", "runLocal"))
	# 读取权威模式
	var _authority := str(config.get("authority", PROTOCOL.AUTH_LOCAL))
	# 读取白天时长
	var _dayMinutes := float(config.get("dayMinutes", 0.0))
	# 读取夜晚时长
	var _nightMinutes := float(config.get("nightMinutes", 0.0))
	# 读取时钟是否在走
	var _clockRunning := bool(config.get("clockRunning", true))
	# 地图原始数据
	var _rawMap: Dictionary = {}
	# 读配置里的地图字段
	var _rawMapValue: Variant = config.get("map", {})
	if _rawMapValue is Dictionary:
		_rawMap = _rawMapValue
	# 规范化后的地图状态
	var _mapState := NormalizedMap(_rawMap)
	# 同步地图尺寸 让只装配不接图的场景也能判断越界
	if MapW <= 0:
		MapW = int(_mapState["w"])
	if MapH <= 0:
		MapH = int(_mapState["h"])
	# 读配置里的英雄格
	var _heroCell := CellOf(config.get("heroCell", null))
	if _heroCell.is_empty():
		_heroCell = StartCell(_mapState)
	# 规范化后的制造能力列表
	var _craftCapabilities: Array = []
	# 读配置里的制造能力字段
	var _rawCapabilities: Variant = config.get("craftCapabilities", [])
	if _rawCapabilities is Array:
		# 逐个清洗能力名
		for _rawCapability in _rawCapabilities:
			# 去掉首尾空白的能力名
			var _capability := str(_rawCapability).strip_edges()
			if not _capability.is_empty() and not _craftCapabilities.has(_capability):
				_craftCapabilities.append(_capability)
	# 组装初始状态骨架
	state = {
		MODEL.WKEY_V: MODEL.STATE_VERSION,
		MODEL.WKEY_RUN: {"id": _runId, "seed": _runSeed, "authority": _authority},
		MODEL.WKEY_CONFIG: RulesOf(config),
		MODEL.WKEY_MAP: _mapState,
		# 时钟与英雄初始段
		PROTOCOL.STATE_CLOCK: DefaultClock(_dayMinutes, _nightMinutes, _clockRunning),
		PROTOCOL.STATE_HERO: DefaultHero(_heroCell),
		MODEL.WKEY_PARTY: {"controlledId": HERO_ID, "members": {}},
		PROTOCOL.STATE_OBJECTS: [],
		MODEL.WKEY_NPCS: {},
		MODEL.WKEY_MONSTERS: {},
		# 迷雾与资源初始段
		PROTOCOL.STATE_FOG: {"w": int(_mapState["w"]), "h": int(_mapState["h"]), "bits": ""},
		MODEL.WKEY_RESOURCES: {"treesRemoved": [], "debris": [], "scorched": []},
		MODEL.WKEY_WEATHER: {"entries": []},
		MODEL.WKEY_DISASTERS: [],
		# 世界事件排班初始段
		MODEL.WKEY_WORLD_EVENTS: {
			"nowHour": 0.0, "timelineIndex": 0, "cycleBase": 0,
			"periods": [], "weatherPeriods": [], "weatherSets": [],
		},
		MODEL.WKEY_ENCOUNTER: {"pendingMonsterId": ""},
		MODEL.WKEY_FLAGS: DefaultFlags(),
		# 制造能力和随机流初始段
		MODEL.WKEY_CRAFT_CAPABILITIES: _craftCapabilities,
		MODEL.WKEY_RNG: {"map": 0, "ai": 0, "events": 0, "disaster": 0},
	}
	explored.clear()
	state[PROTOCOL.STATE_FOG] = {"w": int(_mapState["w"]), "h": int(_mapState["h"]), "bits": ""}
	# 应用揭雾半径并重建阻挡表和随机流
	ApplyRevealRadius(config.get("revealRadius", 0.0))
	RebuildBlocked()
	SeedRngs(_runSeed)
	PendingEncounterId = ""
	pathJob = {}
	loaded = true
	StateChanged.emit({"rev": 0, "keys": state.keys()})


# 恢复已有状态 版本不符或缺少关键段时返回失败
func LoadCheckpoint(state: Dictionary) -> bool:
	if self.state.is_empty():
		return false
	if int(self.state.get(MODEL.WKEY_V, 0)) != MODEL.STATE_VERSION:
		return false
	# 核心数据段缺一不可
	for _key in [MODEL.WKEY_RUN, MODEL.WKEY_CONFIG, MODEL.WKEY_MAP, PROTOCOL.STATE_CLOCK, PROTOCOL.STATE_HERO]:
		if not self.state.has(_key):
			return false
	self.state = state.duplicate(true)
	EnsureSkeleton()
	RebuildBlocked()
	RestoreRngs()
	PendingEncounterId = str(DictAt(MODEL.WKEY_ENCOUNTER).get("pendingMonsterId", ""))
	pathJob = {}
	# 先恢复排班 再恢复雾和半径 保证落点规则与当前图一致
	RestoreRuntime()
	RestoreFog()
	ApplyRevealRadius(float(DictAt(MODEL.WKEY_CONFIG).get("revealRadius", 0.0)))
	loaded = true
	StateChanged.emit({"rev": GridRev(), "keys": self.state.keys()})
	return true


# 命令统一入口 按类型分发 返回结果结构
func ApplyCommand(cmd: Dictionary) -> Dictionary:
	if not loaded:
		return Fail(MODEL.ERR_NOT_LOADED)
	# 读命令类型
	var _kind := str(cmd.get("kind", ""))
	if _kind.is_empty():
		return Fail(MODEL.ERR_BAD_COMMAND)
	if cmd.has("baseRev"):
		if int(cmd.get("baseRev", -1)) != GridRev():
			return Fail(MODEL.ERR_STALE_REV)
	# 移动和英雄寻路命令
	if _kind == PROTOCOL.CMD_MOVE:
		return CmdMove(cmd)
	if _kind == MODEL.WCMD_HERO_STEP:
		return CmdHeroStep(cmd)
	if _kind == MODEL.WCMD_HERO_SETTLE:
		return CmdHeroSettle(cmd)
	if _kind == MODEL.WCMD_HERO_TELEPORT:
		return CmdHeroTeleport(cmd)
	# 队伍控制和查询命令
	if _kind == MODEL.WCMD_CONTROL_SWITCH:
		return CmdControlSwitch(cmd)
	if _kind == MODEL.WCMD_MEMBER_AI:
		return CmdMemberAI(cmd)
	# 队员单步与查询命令
	if _kind == MODEL.WCMD_MEMBER_STEP:
		return CmdMemberStep(cmd)
	if _kind == MODEL.WCMD_QUERY_MOVE_RANGE:
		return CmdQueryMoveRange(cmd)
	if _kind == MODEL.WCMD_QUERY_PATH:
		return CmdQueryPath(cmd)
	# 刷怪与存档命令
	if _kind == MODEL.WCMD_SPAWN:
		return CmdSpawn(cmd)
	if _kind == MODEL.WCMD_DESPAWN:
		return CmdDespawn(cmd)
	if _kind == MODEL.WCMD_SNAPSHOT:
		return CmdSnapshot(cmd)
	if _kind == MODEL.WCMD_LOAD_CHECKPOINT:
		return CmdLoadCheckpoint(cmd)
	# 揭雾与时钟命令
	if _kind == MODEL.WCMD_REVEAL:
		return CmdReveal(cmd)
	if _kind == MODEL.WCMD_REVEAL_BUILDINGS:
		return CmdRevealBuildings(cmd)
	if _kind == MODEL.WCMD_CLOCK_CONTROL:
		return CmdClockControl(cmd)
	if _kind == MODEL.WCMD_CRAFT_CAPABILITY:
		return CmdCraftCapability(cmd)
	# 天灾与天气命令
	if _kind == MODEL.WCMD_TRIGGER_DISASTER:
		return CmdTriggerDisaster(cmd)
	if _kind == MODEL.WCMD_SET_WEATHER:
		return CmdSetWeather(cmd)
	if MODEL.IsKnownCmd(_kind):
		return Fail(MODEL.ERR_NOT_IMPLEMENTED)
	return Fail(MODEL.ERR_BAD_COMMAND)


# 推进一个逻辑拍 时钟和世界事件排班都在这里走
func Tick(dt: float) -> Array:
	if not loaded:
		return []
	# 本拍要返回的事件集合
	var _events: Array = []
	# 取时钟状态字典
	var _clock: Dictionary = DictAt(PROTOCOL.STATE_CLOCK)
	# 白天时长分钟
	var _dayMinutes: float = float(_clock.get("dayMinutes", 0.0))
	# 一整天的总分钟数
	var _totalMinutes: float = _dayMinutes + float(_clock.get("nightMinutes", 0.0))
	# 时钟本拍是否推进过
	var _advanced := false
	if bool(_clock.get("running", true)) and not bool(_clock.get("battlePaused", false)):
		_advanced = true
		# 推进前的分钟序号
		var _prevMinute: int = ClockTotalMinute(_clock)
		# 加上本帧时长后的秒数
		var _seconds: float = float(_clock.get("seconds", 0.0)) + maxf(0.0, dt)
		if _dayMinutes > 0.0 and _totalMinutes > 0.0:
			# 一整天的总秒数
			var _daySeconds: float = _totalMinutes * 60.0
			if _seconds >= _daySeconds:
				# 跨过的完整天数
				var _addDays: int = int(floor(_seconds / _daySeconds))
				_seconds = fmod(_seconds, _daySeconds)
				_clock["days"] = int(_clock.get("days", 0)) + _addDays
				_events.append({"kind": MODEL.WEVT_CLOCK_DAY_CHANGED, "day": int(_clock["days"])})
				# 跨天时让到期的怪物整批补刷回来
				if ledger != null:
					ledger.RespawnDue(int(_clock["days"]))
				# 跨天时让到期的挖空格恢复有货
				if digLedger != null:
					digLedger.RefreshDue(int(_clock["days"]))
		_clock["seconds"] = _seconds
		# 推进后的分钟序号
		var _minute: int = ClockTotalMinute(_clock)
		if _minute != _prevMinute:
			_events.append({
				"kind": MODEL.WEVT_CLOCK_MINUTE_CHANGED,
				"minute": _minute,
				"day": int(_clock.get("days", 0)),
			})
		# 写回时钟并在凑满一秒时推进排班
		state[PROTOCOL.STATE_CLOCK] = _clock
		eventAccum += maxf(0.0, dt)
	if _advanced and eventAccum >= 1.0:
		eventAccum = 0.0
		# 排班每秒推进并收集天气变化
		if runtime != null and runtime.IsActive():
			inTick = true
			runtime.Tick(GameHours())
			inTick = false
			state[MODEL.WKEY_WORLD_EVENTS] = runtime.StateDoc()
			state[MODEL.WKEY_WEATHER] = {"entries": runtime.ActiveWeather().duplicate(true)}
			CollectWeatherChanges(_events)
	# 合并副作用事件并镜像天灾状态
	_events.append_array(pendingEvents)
	pendingEvents.clear()
	MirrorDisasterState()
	if not _events.is_empty():
		EventsOut.emit(_events)
	return _events


# 天气条目指纹变化时广播天气事件 附带条目列表
func CollectWeatherChanges(events: Array) -> void:
	# 当前生效的天气条目
	var _entries: Array = runtime.ActiveWeather()
	# 拼出的天气指纹
	var _sig := ""
	# 逐个条目计算指纹
	for _raw in _entries:
		# 类型确认后的天气条目
		var _patch: Dictionary = _raw
		# 条目所在格
		var _cell: Vector2i = Vector2i.ZERO
		# 读出格子字段
		var _cellValue: Variant = _patch.get("cell", null)
		if _cellValue is Vector2i:
			_cell = _cellValue
		_sig += "%s@%d,%d+r%d>%.3f;" % [str(_patch.get("kind", "")),
			_cell.x, _cell.y, int(_patch.get("radius", 0)), float(_patch.get("until", 0.0))]
	if _sig == weatherSig:
		return
	weatherSig = _sig
	events.append({"kind": MODEL.WEVT_WEATHER_CHANGED, "entries": _entries.duplicate(true)})


# 导出完整可序列化状态 深拷贝并带上随机流状态
func GetState() -> Dictionary:
	if not loaded:
		return {}
	FlushFogState()
	# 深拷贝状态
	var _out: Dictionary = state.duplicate(true)
	_out[MODEL.WKEY_RNG] = RngStates()
	return _out


# 导出轻量逐帧数据 只读不改状态
func GetFrame() -> Dictionary:
	if not loaded:
		return {}
	# 取英雄状态
	var _hero: Dictionary = DictAt(PROTOCOL.STATE_HERO)
	# 取时钟状态
	var _clock: Dictionary = DictAt(PROTOCOL.STATE_CLOCK)
	return {
		"rev": GridRev(),
		"clock": _clock.duplicate(true),
		"clockHours": TimeHours(),
		"gameHours": GameHours(),
		# 英雄格与朝向
		"hero": {
			"cell": CellOf(_hero.get("cell", null)),
			"facing": int(_hero.get("facing", -1)),
		},
	}


# 导出存档用的状态子集
func Snapshot() -> Dictionary:
	return GetState()


# 取权威模式
func AuthorityMode() -> String:
	if not loaded:
		return PROTOCOL.AUTH_LOCAL
	return PROTOCOL.ModeFromFlags(DictAt(MODEL.WKEY_RUN), "authority")


## ---- 命令实现 ----

# 点地或点怪命令 仿真算路并记下交战意图
func CmdMove(cmd: Dictionary) -> Dictionary:
	# 先过移动闸门
	var _err := MovementGate(cmd)
	if _err != "":
		return Fail(_err)
	# 解析目标格
	var _cell := CellOf(cmd.get("cell", null))
	if _cell.is_empty():
		return Fail(MODEL.ERR_BAD_COMMAND)
	# 目标格转成向量
	var _raw := Vector2i(int(_cell[0]), int(_cell[1]))
	if not LOGIC.InBounds(_raw, MapW, MapH):
		return Fail(MODEL.ERR_OUT_OF_RANGE)
	# 移动模式 默认步行
	var _mode := str(cmd.get("mode", "walk"))
	# 大地图点选要求目标格可走 实心格直接拒绝
	# 世界点地不走这个标志 不可走时按窗口回退到最近可达点
	# 点怪格按地上有角色处理 目标是走到贴身格后交给遭遇模块开战
	if _mode == "click" and bool(cmd.get("requireWalkable", false)):
		if grid == null or not gridReady:
			return Fail(MODEL.ERR_BLOCKED)
		if IsSolid(_raw) and MonsterObjAt(_raw).is_empty():
			return Fail(MODEL.ERR_BLOCKED)
	# 当前英雄所在格
	var _heroNow := HeroVec()
	# 点怪时寻路只到贴身格 末尾补踩进怪格的一步只作兜底
	var _enter := Vector2i(-1, -1)
	# 实际寻路目标格 默认是原点
	var _at := _raw
	if not MonsterObjAt(_raw).is_empty():
		_enter = _raw
		# 找点怪时的贴身接近格
		var _approach := MonsterApproachCell(_raw)
		if _approach.x < 0:
			return Fail(MODEL.ERR_NO_TARGET)
		if _approach == _heroNow:
			return BeginHeroPath([_heroNow, _enter], _mode == "click", false)
		_at = _approach
	if _at == _heroNow:
		# 已在目标格时是否需要落定
		var _settle := _mode != "click" or bool(cmd.get("wasMoving", false))
		if _settle:
			return CmdHeroSettle({"cell": [_at.x, _at.y]})
		return Ok({})
	if grid == null or not gridReady:
		if IsSolid(_at):
			return Fail(MODEL.ERR_BLOCKED)
		return LegacyMove(DictAt(PROTOCOL.STATE_HERO), [_at.x, _at.y])
	# 点击模式才启用窗口寻路和转向
	var _turn := _mode == "click"
	# 最终算出的路径
	var _path: Array = []
	# 是否回退到了最近可达点
	var _fallback := false
	if _turn:
		# 解析寻路窗口
		var _window := RectOf(cmd.get("window", null))
		if _window.size.x <= 0 or _window.size.y <= 0:
			return Fail(MODEL.ERR_NO_PATH)
		# 建立窗口寻路状态
		var _state := LOGIC.WindowSearchBegin(_heroNow, _at, grid, gatePairs,
			worldMap, MapW, MapH, _window, TileSize(),
			int(cmd.get("maxExpanded", -1)))
		_state["at"] = _at
		_state["enter"] = _enter
		# 本次同步算路的预算 微秒
		var _budget := int(cmd.get("syncBudgetUs", PATH_SYNC_BUDGET_US))
		# 记录开始时刻
		var _started := Time.get_ticks_usec()
		# 这一帧预算有没有用完。
		var _pending := false
		while not bool(_state.get("done", false)):
			# 剩余可用预算 微秒
			var _left: int = _budget - int(Time.get_ticks_usec() - _started)
			if _left <= 0:
				_pending = true
				break
			LOGIC.WindowSearchStep(_state, mini(PATH_STEP_BUDGET_US, _left))
		if _pending:
			# 远距离点选可临时调高每帧步预算 世界点地不传该值
			pathJob = {"state": _state, "turn": true,
				"stepUs": int(cmd.get("stepBudgetUs", 0))}
			return Ok({"pending": true, "target": [_at.x, _at.y]})
		# 取出算好的路径并校验起点
		_path = LOGIC.WindowSearchPath(_state)
		if _path.size() < 2 or (_path[0] as Vector2i) != _heroNow:
			return Fail(MODEL.ERR_NO_PATH)
		_fallback = bool(_state.get("fallback", false))
	# 步行模式直接查全图路径
	else:
		if IsSolid(_at):
			return Fail(MODEL.ERR_BLOCKED)
		_path = LOGIC.FindPath(_heroNow, _at, grid, gatePairs,
			worldMap, MapW, MapH, TileSize())
		if _path.size() < 2:
			return Fail(MODEL.ERR_NO_PATH)
	return Ok(BeginHeroPath(WithEnterStep(_path, _at, _enter), _turn, _fallback))


# 真正走到贴身格时补上踩进怪格的一步 回退时不补
func WithEnterStep(path: Array, at: Vector2i, enter: Vector2i) -> Array:
	if enter.x < 0 or path.is_empty():
		return path
	if (path[path.size() - 1] as Vector2i) != at:
		return path
	# 复制一份路径
	var _out: Array = path.duplicate()
	_out.append(enter)
	return _out


# 没有行走网格时的直线占位路径
func LegacyMove(hero: Dictionary, cell: Array) -> Dictionary:
	# 生成直线路径
	var _path := LinePath(hero.get("cell", null), cell)
	hero["path"] = _path
	hero["pathI"] = 0
	hero["stepT"] = 0.0
	state[PROTOCOL.STATE_HERO] = hero
	BumpRev()
	EmitStateChanged(["hero"])
	return Ok({"path": _path, "target": cell})


# 英雄单步落格命令
func CmdHeroStep(cmd: Dictionary) -> Dictionary:
	# 先过移动闸门
	var _err := MovementGate(cmd)
	if _err != "":
		return Fail(_err)
	# 解析目标格
	var _cell := CellOf(cmd.get("cell", null))
	if _cell.is_empty():
		return Fail(MODEL.ERR_BAD_COMMAND)
	_err = CellError(_cell)
	if _err != "":
		return Fail(_err)
	# 取英雄状态
	var _hero: Dictionary = DictAt(PROTOCOL.STATE_HERO)
	if CellEqual(_hero.get("cell", null), _cell):
		return Ok({})
	# 目标格转成向量
	var _at := Vector2i(int(_cell[0]), int(_cell[1]))
	_hero["cell"] = [_at.x, _at.y]
	_hero["path"] = []
	_hero["pathI"] = 0
	_hero["stepT"] = 0.0
	state[PROTOCOL.STATE_HERO] = _hero
	# 推进版本号并广播英雄移动事件。
	BumpRev()
	EmitStateChanged(["hero"])
	EventsOut.emit([{"kind": MODEL.WEVT_HERO_MOVED, "cell": [_at.x, _at.y],
		"facing": int(_hero.get("facing", -1))}])
	return Ok({})


# 英雄落定命令 落格清路径并结算点怪遭遇
func CmdHeroSettle(cmd: Dictionary) -> Dictionary:
	# 先过移动闸门
	var _err := MovementGate(cmd)
	if _err != "":
		return Fail(_err)
	# 解析目标格
	var _cell := CellOf(cmd.get("cell", null))
	if _cell.is_empty():
		return Fail(MODEL.ERR_BAD_COMMAND)
	_err = CellError(_cell)
	if _err != "":
		return Fail(_err)
	# 目标格转成向量
	var _at := Vector2i(int(_cell[0]), int(_cell[1]))
	# 取英雄状态
	var _hero: Dictionary = DictAt(PROTOCOL.STATE_HERO)
	# 位置是否发生变化
	var _changed := HeroVec() != _at
	_hero["cell"] = [_at.x, _at.y]
	_hero["path"] = []
	_hero["pathI"] = 0
	_hero["stepT"] = 0.0
	state[PROTOCOL.STATE_HERO] = _hero
	# 清掉寻路任务并按需广播位置变化
	pathJob = {}
	if _changed:
		BumpRev()
		EmitStateChanged(["hero"])
	# 结算落点附近的遭遇怪
	var _encounter := TakeEncounterResult(_at)
	# 本拍要广播的事件
	var _events: Array = []
	if _changed:
		_events.append({"kind": MODEL.WEVT_HERO_MOVED, "cell": [_at.x, _at.y],
			"facing": int(_hero.get("facing", -1))})
	_events.append({"kind": MODEL.WEVT_HERO_PATH_FINISHED, "cell": [_at.x, _at.y],
		"encounter": _encounter})
	EventsOut.emit(_events)
	return Ok({"encounter": _encounter, "settled": true})


# 英雄传送命令 直接落格并清掉路径与交战意图
func CmdHeroTeleport(cmd: Dictionary) -> Dictionary:
	# 先过移动闸门
	var _err := MovementGate(cmd)
	if _err != "":
		return Fail(_err)
	# 解析目标格
	var _cell := CellOf(cmd.get("cell", null))
	if _cell.is_empty():
		return Fail(MODEL.ERR_BAD_COMMAND)
	_err = CellError(_cell)
	if _err != "":
		return Fail(_err)
	# 目标格转成向量
	var _at := Vector2i(int(_cell[0]), int(_cell[1]))
	# 取英雄状态
	var _hero: Dictionary = DictAt(PROTOCOL.STATE_HERO)
	_hero["cell"] = [_at.x, _at.y]
	_hero["path"] = []
	_hero["pathI"] = 0
	_hero["stepT"] = 0.0
	state[PROTOCOL.STATE_HERO] = _hero
	pathJob = {}
	SetPendingEncounter("")
	# 推进版本号并广播英雄状态。
	BumpRev()
	EmitStateChanged(["hero"])
	EventsOut.emit([{"kind": MODEL.WEVT_HERO_MOVED, "cell": [_at.x, _at.y],
		"facing": int(_hero.get("facing", -1))}])
	return Ok({})


# 快照命令 返回完整可序列化状态
func CmdSnapshot(_cmd: Dictionary) -> Dictionary:
	return Ok({"state": GetState()})


# 加载存档命令 校验字段后恢复状态
func CmdLoadCheckpoint(cmd: Dictionary) -> Dictionary:
	# 读命令里的状态字段
	var _stateValue: Variant = cmd.get("state", null)
	if not (_stateValue is Dictionary):
		return Fail(MODEL.ERR_BAD_COMMAND)
	if not LoadCheckpoint(_stateValue as Dictionary):
		return Fail(MODEL.ERR_BAD_COMMAND)
	return Ok({})


## ---- S2 世界物件 刷怪 账本 行走网格 唯一所有者 ----

# 接管一张地图 仓库直接从地图物件数组装载 同一数组引用 存档读写不用改
func AttachWorld(mapData: Dictionary, mapW: int, mapH: int) -> void:
	if state.is_empty():
		Setup({}, ports)
	worldMap = mapData
	self.MapW = mapW
	self.MapH = mapH
	state[MODEL.WKEY_MAP] = NormalizedMap(mapData)
	RebuildBlocked()
	# 从地图物件数组建立仓库
	store = STORE_SCRIPT.new()
	store.LoadFrom(mapData.get("objects", []))
	state[PROTOCOL.STATE_OBJECTS] = store.All()
	# 建立刷怪器并绑定仓库和地图数据
	spawner = SPAWNER_SCRIPT.new()
	spawner.Setup(store, mapData, mapW, mapH)
	gridFootprints = store.Footprints()
	grid = null
	gridReady = false
	gridStage = MODEL.WGRID_STAGE_IDLE
	gatePairs = []
	objectEventsBound = false
	ledger = null


# 绑定仓库信号 让网格跟随物件变化并外发事件
func BindObjectEvents() -> void:
	if store == null or objectEventsBound:
		return
	objectEventsBound = true
	store.ObjectAdded.connect(OnStoreObjectAdded)
	store.ObjectRemoved.connect(OnStoreObjectRemoved)
	store.ObjectMoved.connect(OnStoreObjectMoved)
	store.FootprintChanged.connect(OnStoreFootprintChanged)


# 建立怪物账本 天数走时钟端口 拆件和补刷走本仿真的入口
func SetupLedger(windowSettings: Dictionary = {}) -> void:
	if store == null:
		return
	if ledger == null:
		ledger = LEDGER_SCRIPT.new()
	ledger.Setup(store, Callable(self, "LedgerDayNow"),
		Callable(self, "LedgerDespawnNow"), Callable(self, "LedgerSpawnNow"),
		Callable(self, "DynamicMonsterLevel"), monsterDynamicSpread,
		monsterLevelMin, monsterLevelMax, LOGIC.activeWindowRadius(windowSettings))


# 动态等级基准 开启开关时取所有上阵角色的最高等级
func DynamicMonsterLevel() -> int:
	if not monsterDynamicLevel or not MetaMgr.IsLive():
		return 0
	return maxi(0, MetaMgr.Instance.DeployedMaxLevel())


# 建立队伍账本 只订阅仓库增删挪 不依赖怪物账本
func SetupTeamLedger() -> void:
	if store == null:
		return
	if teamLedger == null:
		teamLedger = TEAM_LEDGER_SCRIPT.new()
	teamLedger.Setup(store)


# 设置交互形状表
func SetInteractShapes(shapes: Dictionary) -> void:
	interactShapes = shapes


# 取世界地图字典
func WorldMap() -> Dictionary:
	return worldMap


# 取仓库实例
func Store():
	return store


# 取刷怪器实例
func Spawner():
	return spawner


# 取怪物账本实例
func Ledger():
	return ledger


# 取队伍账本实例
func TeamLedger():
	return teamLedger


# 取敌方成长实例
func EnemyGrowth():
	return enemyGrowth


# 建立挖掘账本 地图生成结果装载时灌入
func SetupDig(rows: Array, dayNow: Callable = Callable()) -> void:
	if digLedger == null:
		digLedger = DIG_LEDGER_SCRIPT.new()
	digLedger.Setup(rows, dayNow)


# 取挖掘账本实例
func DigLedger():
	return digLedger


# 取当前游戏内天数 挖掘刷新和挖空记账共用
func DayNow() -> int:
	return maxi(0, int(DictAt(PROTOCOL.STATE_CLOCK).get("days", 0)))


# 取寻路网格实例
func Grid() -> AStarGrid2D:
	return grid


# 取城门通道对列表
func GatePairs() -> Array:
	return gatePairs


# 唯一刷怪入口 英雄格和交互区不刷
func SpawnObject(kind: StringName, cell: Vector2i, data: Dictionary = {}) -> bool:
	if spawner == null:
		return false
	if CellEqual(cell, HeroCellNow()):
		return false
	# 判断该类型物件是否封格
	var _blocks := BlocksKind(kind, data)
	if CellInInteractArea(cell, _blocks):
		return false
	return spawner.Spawn(kind, cell, data)


# 拆除指定格的物件
func DespawnObject(cell: Vector2i) -> bool:
	if spawner == null:
		return false
	return spawner.Despawn(cell)


# 移动物件 仓库落账和网格封格一次做完
func MoveObject(obj: Dictionary, oldCell: Vector2i, newCell: Vector2i, seal: bool,
		keepOldCheck: Callable = Callable()) -> bool:
	if store == null:
		return false
	if not store.MoveNpc(obj, oldCell, newCell):
		return false
	# 开启封格时同步更新网格
	if seal and gridReady:
		if LOGIC.InBounds(newCell, MapW, MapH):
			grid.set_point_solid(newCell, true)
		if LOGIC.InBounds(oldCell, MapW, MapH):
			# 判断旧格是否需要保持封格
			var _keepOld := keepOldCheck.is_valid() and bool(keepOldCheck.call())
			if not _keepOld:
				grid.set_point_solid(oldCell, false)
	return true


# 强制放行单格 传送落地等场合用 只解一格
func OpenCell(cell: Vector2i) -> void:
	if gridReady and LOGIC.InBounds(cell, MapW, MapH):
		grid.set_point_solid(cell, false)


# 开始分帧建网格 收下当前地图并启动状态机
func GridBuildBegin(mapData: Dictionary, mapW: int, mapH: int,
		shallowWaterMax: int) -> void:
	worldMap = mapData
	self.MapW = mapW
	self.MapH = mapH
	state[MODEL.WKEY_MAP] = NormalizedMap(mapData)
	# 新建寻路网格并设定区域与斜走规则
	grid = AStarGrid2D.new()
	grid.region = Rect2i(0, 0, self.MapW, self.MapH)
	grid.cell_size = Vector2(1, 1)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	gridReady = true
	# 重新取仓库物件占地
	if store != null:
		gridFootprints = store.Footprints()
	# 读地图物件数组
	var _objectsValue: Variant = worldMap.get("objects", [])
	if _objectsValue is Array:
		gridObjects = _objectsValue
	else:
		gridObjects = []
	gatePairs = []
	# 初始化扫描状态与游标
	gridScan = LOGIC.DeepWaterScanBegin(worldMap, self.MapW, self.MapH, shallowWaterMax)
	gridDeep = {}
	gridY = 0
	gridObjIndex = 0
	gridDoneCount = 0
	gridStage = MODEL.WGRID_STAGE_WATER


# 推进网格分帧构建一步 预算用完先返回阶段报告
func GridBuildStep(budgetUsec: int) -> Dictionary:
	if gridStage == MODEL.WGRID_STAGE_IDLE:
		return GridReport(true)
	# 本步预算的截止时间
	var _deadline := Time.get_ticks_usec() + maxi(budgetUsec, 1)
	while true:
		if gridStage == MODEL.WGRID_STAGE_WATER:
			# 剩余可用微秒
			var _left := maxi(_deadline - Time.get_ticks_usec(), 1)
			if not LOGIC.DeepWaterScanStep(gridScan, _left):
				return GridReport(false)
			gridDeep = LOGIC.DeepWaterScanResult(gridScan)
			gridStage = MODEL.WGRID_STAGE_TERRAIN
		elif gridStage == MODEL.WGRID_STAGE_TERRAIN:
			while gridY < MapH:
				# 当前处理的行号
				var _y := gridY
				# 遍历这一行的列
				for _x in range(MapW):
					# 取该格地形类型
					var _terrainId := LOGIC.TerrainAt(worldMap, Vector2i(_x, _y))
					# 水面不可走 岩地只是地表纹理 山石由物件阻挡 山脚可以走
					if _terrainId == WORLD_MODEL.WATER and gridDeep.has(Vector2i(_x, _y)):
						grid.set_point_solid(Vector2i(_x, _y), true)
					elif _terrainId == WORLD_MODEL.FOREST:
						grid.set_point_weight_scale(Vector2i(_x, _y), 2.0)
				gridY += 1
				gridDoneCount += 1
				if Time.get_ticks_usec() >= _deadline:
					return GridReport(false)
			# 地形扫完转入物件封格阶段
			gridObjIndex = 0
			gridStage = MODEL.WGRID_STAGE_OBJECTS
		elif gridStage == MODEL.WGRID_STAGE_OBJECTS:
			# 逐个处理物件封格
			while gridObjIndex < gridObjects.size():
				GridSealObject(gridObjects[gridObjIndex])
				gridObjIndex += 1
				if Time.get_ticks_usec() >= _deadline:
					return GridReport(false)
			# 物件封完转入道路阶段
			gridY = 0
			gridStage = MODEL.WGRID_STAGE_ROADS
		elif gridStage == MODEL.WGRID_STAGE_ROADS:
			# 读地图的地表数组
			var _tiles: Array = worldMap.get("tiles", [])
			while gridY < MapH:
				# 当前处理的行号
				var _rowY := gridY
				# 取该行数据 越界时用空数组
				var _row: Array = _tiles[_rowY] if _rowY < _tiles.size() else []
				# 本行可处理的列数
				var _rowW := mini(MapW, _row.size())
				# 遍历本行的列
				for _x in range(_rowW):
					# 取该格地表类型
					var _roadTerrain := int(_row[_x])
					if _roadTerrain >= WORLD_MODEL.ROAD and _roadTerrain <= WORLD_MODEL.BRIDGE:
						grid.set_point_solid(Vector2i(_x, _rowY), false)
				gridY += 1
				if Time.get_ticks_usec() >= _deadline:
					return GridReport(false)
			# 道路放行完收尾并标记完成
			GridFinish()
			gridStage = MODEL.WGRID_STAGE_DONE
			return GridReport(true)
		else:
			return GridReport(true)
	return GridReport(true)


# 拆掉仿真持有的一切 先断仓库信号再清引用 避免引用环
func Teardown() -> void:
	if ledger != null:
		ledger.Clear()
		ledger = null
	if teamLedger != null:
		teamLedger.Clear()
		teamLedger = null
	# 清理敌方成长
	if enemyGrowth != null:
		enemyGrowth.Clear()
		enemyGrowth = null
	# 断开仓库上的四个信号连接
	if store != null and objectEventsBound:
		if store.ObjectAdded.is_connected(OnStoreObjectAdded):
			store.ObjectAdded.disconnect(OnStoreObjectAdded)
		if store.ObjectRemoved.is_connected(OnStoreObjectRemoved):
			store.ObjectRemoved.disconnect(OnStoreObjectRemoved)
		if store.ObjectMoved.is_connected(OnStoreObjectMoved):
			store.ObjectMoved.disconnect(OnStoreObjectMoved)
		if store.FootprintChanged.is_connected(OnStoreFootprintChanged):
			store.FootprintChanged.disconnect(OnStoreFootprintChanged)
	# 清空其余持有的引用
	objectEventsBound = false
	store = null
	spawner = null
	grid = null
	gridObjects = []
	gridReady = false
	gridStage = MODEL.WGRID_STAGE_IDLE
	gatePairs = []
	worldMap = {}


## ---- 仓库信号 网格跟随与事件外发 ----

# 仓库新增物件时 怪物当场封格 然后外发新增事件
func OnStoreObjectAdded(obj: Dictionary, cell: Vector2i) -> void:
	# 怪物禁止穿越 新刷的怪当场封格 死亡拆件由移除分支解封
	if str(obj.get("type", "")) == "monster" and gridReady \
			and LOGIC.InBounds(cell, MapW, MapH):
		grid.set_point_solid(cell, true)
	EmitObjectEvent({"kind": PROTOCOL.EVENT_OBJECT_ADDED, "obj": obj, "cell": cell})


# 仓库移除物件时 按占地解开对应格并外发移除事件
func OnStoreObjectRemoved(obj: Dictionary, cell: Vector2i, footprint: Array) -> void:
	if gridReady:
		if footprint.is_empty():
			if LOGIC.InBounds(cell, MapW, MapH):
				grid.set_point_solid(cell, false)
		else:
			# 遍历物件占地的每个偏移
			for _rawOff in footprint:
				# 算出实际被挡的格
				var _blocked := cell + (_rawOff as Vector2i)
				if LOGIC.InBounds(_blocked, MapW, MapH):
					grid.set_point_solid(_blocked, false)
	EmitObjectEvent({
		"kind": PROTOCOL.EVENT_OBJECT_REMOVED,
		"obj": obj, "cell": cell, "footprint": footprint,
	})


# 仓库物件挪格时外发物件移动事件
func OnStoreObjectMoved(obj: Dictionary, oldCell: Vector2i, newCell: Vector2i) -> void:
	EmitObjectEvent({
		"kind": MODEL.WEVT_OBJECT_MOVED,
		"obj": obj, "oldCell": oldCell, "newCell": newCell,
	})


# 占地回填后重新封格 路面只封锚点 塔基和矿洞整块保封
func OnStoreFootprintChanged(cell: Vector2i, offsets: Array) -> void:
	if not gridReady or store == null:
		return
	# 从仓库取该格上的物件
	var _obj: Dictionary = store.At(cell)
	if _obj.is_empty() or not BlocksCell(_obj):
		return
	# 是否为瞭望塔
	var _tower := str(_obj.get("type", "")) == "prop" \
		and str(_obj.get("variant", "")) == "watchtower"
	# 是否为矿洞
	var _mine := str(_obj.get("type", "")) == "mine"
	if offsets.is_empty():
		grid.set_point_solid(cell, true)
	else:
		# 遍历物件占地的每个偏移
		for _rawOff in offsets:
			# 偏移转成向量
			var _off: Vector2i = _rawOff
			# 实际被挡的格
			var _blocked := cell + _off
			if not LOGIC.InBounds(_blocked, MapW, MapH):
				continue
			if not _tower and not _mine and _off != Vector2i.ZERO and IsRoadCell(_blocked):
				continue
			grid.set_point_solid(_blocked, true)
	# 放行通道并外发占地变化事件
	ReleaseInteractPassages()
	EmitObjectEvent({
		"kind": MODEL.WEVT_FOOTPRINT_CHANGED, "cell": cell, "offsets": offsets,
	})


# 外发单个物件事件
func EmitObjectEvent(event: Dictionary) -> void:
	EventsOut.emit([event])


## ---- 网格构建内部 规则与旧视图逐段一致 ----

# 按物件占地给网格封格
func GridSealObject(raw: Variant) -> void:
	if not (raw is Dictionary):
		return
	# 类型确认后的物件字典
	var _obj: Dictionary = raw
	if not BlocksCell(_obj):
		return
	# 物件锚点格
	var _cell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
	if _cell.x >= 0 and _cell.y >= 0 and _cell.x < MapW and _cell.y < MapH:
		if gridFootprints.has(_cell):
			# 遍历该格的占地偏移
			for _rawOff in gridFootprints[_cell]:
				# 偏移转成向量
				var _off: Vector2i = _rawOff
				# 实际被挡的格
				var _blocked := _cell + _off
				if LOGIC.InBounds(_blocked, MapW, MapH):
					grid.set_point_solid(_blocked, true)
		else:
			grid.set_point_solid(_cell, true)
	gridDoneCount += 1


# 放行路格之后回封建筑结构 塔基 矿洞 房子和手画占地整块保封
func GridResealStructures() -> void:
	# 遍历地图里的所有物件
	for _raw in gridObjects:
		if not (_raw is Dictionary):
			continue
		# 类型确认后的物件字典
		var _solidObj: Dictionary = _raw
		if not BlocksCell(_solidObj):
			continue
		# 物件锚点格
		var _solidCell := Vector2i(int(_solidObj.get("x", -1)), int(_solidObj.get("y", -1)))
		if not LOGIC.InBounds(_solidCell, MapW, MapH):
			continue
		# 取该物件的占地偏移表
		var _offsets: Array = gridFootprints.get(_solidCell, [])
		# 是否为瞭望塔
		var _tower := str(_solidObj.get("type", "")) == "prop" \
			and str(_solidObj.get("variant", "")) == "watchtower"
		# 是否为矿洞
		var _mine := str(_solidObj.get("type", "")) == "mine"
		# 建筑只认建筑数据表 表缺失时退回旧白名单; 洞按建筑同口径保封整块占地
		var _building := str(_solidObj.get("type", "")) == "town" or str(_solidObj.get("type", "")) == "cave" \
			or (str(_solidObj.get("type", "")) == "prop" \
				and (SHAPES.IsBuildingKey(interactShapes, SHAPES.KeyOf(_solidObj)) \
					or WORLD_MODEL.BUILDING_PROPS.has(str(_solidObj.get("variant", "")))))
		# 是否有手画形状
		var _manual := HasManualShape(_solidObj)
		if _offsets.is_empty():
			grid.set_point_solid(_solidCell, true)
			continue
		# 遍历占地偏移
		for _rawOff in _offsets:
			# 偏移转成向量
			var _keepOff: Vector2i = _rawOff
			if not _tower and not _mine and not _building and not _manual and _keepOff != Vector2i.ZERO:
				continue
			# 实际要保封的格
			var _keepCell := _solidCell + _keepOff
			if LOGIC.InBounds(_keepCell, MapW, MapH):
				grid.set_point_solid(_keepCell, true)


# 城门不能被旁边建筑压死 牌坊格 瞭望塔锚点与门缝格照常放行
func GridReleaseGates() -> void:
	# 与通道放行同一道守卫 这格若是别的建筑的红格 门也不许打开
	var _blocked: Dictionary = BlockedCellsMap()
	# 遍历所有物件找城门
	for _rawGate in gridObjects:
		if not (_rawGate is Dictionary):
			continue
		# 类型确认后的物件字典
		var _gateObj: Dictionary = _rawGate
		if str(_gateObj.get("type", "")) != "prop":
			continue
		# 取物件变体名
		var _gateVariant := str(_gateObj.get("variant", ""))
		# 是否为瞭望塔类城门
		var _isTowerGate := _gateVariant == "watchtower"
		if not _isTowerGate and not WORLD_MODEL.GATE_PASSABLE_PROPS.has(_gateVariant):
			continue
		# 城门锚点格
		var _gateCell := Vector2i(int(_gateObj.get("x", -1)), int(_gateObj.get("y", -1)))
		if HasManualShape(_gateObj):
			# 取该物件的手画形状
			var _gateShape := SHAPES.ShapeOf(interactShapes, SHAPES.KeyOf(_gateObj))
			# 取形状上的通道偏移
			var _gatePassage: Array = SHAPES.PassageOf(_gateShape)
			if _gatePassage.has(Vector2i.ZERO) and LOGIC.InBounds(_gateCell, MapW, MapH) \
					and not _blocked.has(_gateCell):
				grid.set_point_solid(_gateCell, false)
			if _isTowerGate and _gatePassage.has(WORLD_MODEL.WATCHTOWER_PASSAGE):
				# 瞭望塔旁的门洞格
				var _towerDoor := _gateCell + WORLD_MODEL.WATCHTOWER_PASSAGE
				if LOGIC.InBounds(_towerDoor, MapW, MapH) and not _blocked.has(_towerDoor):
					grid.set_point_solid(_towerDoor, false)
			continue
		if LOGIC.InBounds(_gateCell, MapW, MapH) and not _blocked.has(_gateCell):
			grid.set_point_solid(_gateCell, false)
		if _isTowerGate:
			# 瞭望塔的通道格
			var _passageCell := _gateCell + WORLD_MODEL.WATCHTOWER_PASSAGE
			if LOGIC.InBounds(_passageCell, MapW, MapH) and not _blocked.has(_passageCell):
				grid.set_point_solid(_passageCell, false)


# 网格构建收尾 回封结构 放行通道并整理城门通道对
func GridFinish() -> void:
	GridResealStructures()
	ReleaseInteractPassages()
	GridReleaseGates()
	gatePairs = LOGIC.GatePassages(gridObjects, grid, MapW, MapH,
		WORLD_MODEL.WATCHTOWER_PASSAGE)


# 组装当前网格构建阶段报告
func GridReport(done: bool) -> Dictionary:
	return {
		"done": done or gridStage == MODEL.WGRID_STAGE_DONE,
		"stage": gridStage,
		"y": gridY,
		# 扫描进度与物件计数
		"scanY": int(gridScan.get("y", 0)),
		"doneCount": gridDoneCount,
		"objectsDone": maxi(0, gridDoneCount - MapH),
		"objectsTotal": gridObjects.size(),
	}


# 收集所有物件挡住的格子 红格保封 蓝格放行 水和熔岩不放行
func BlockedCellsMap() -> Dictionary:
	# 收集出的阻挡格表
	var _blocked: Dictionary = {}
	if store == null:
		return _blocked
	# 遍历仓库里所有物件
	for _raw in store.All():
		if not (_raw is Dictionary):
			continue
		# 类型确认后的物件字典
		var _obj: Dictionary = _raw
		if not BlocksCell(_obj):
			continue
		# 物件锚点格
		var _anchor := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		if _anchor.x < 0:
			continue
		# 物件类型名
		var _type := str(_obj.get("type", ""))
		# 取物件的手画形状
		var _shape := SHAPES.ShapeOf(interactShapes, SHAPES.KeyOf(_obj))
		if _shape.is_empty() and (_type == "mountain" or _type == "rock"):
			continue
		# 有形状时看实际占地 否则只算锚点; 洞没画形状也吃自动建筑占地
		var _offsets: Array = gridFootprints.get(_anchor, []) if (not _shape.is_empty() or _type == "cave") else []
		if _offsets.is_empty():
			_offsets = [Vector2i.ZERO]
		# 遍历占地偏移
		for _rawOff in _offsets:
			# 实际被挡的格
			var _cell: Vector2i = _anchor + (_rawOff as Vector2i)
			if LOGIC.InBounds(_cell, MapW, MapH):
				_blocked[_cell] = true
	return _blocked


# 放行交互形状上的通道格 让角色能走到交互点
func ReleaseInteractPassages() -> void:
	if interactShapes.is_empty() or store == null or grid == null:
		return
	# 先收集所有建筑挡住的格
	var _blocked: Dictionary = BlockedCellsMap()
	# 遍历仓库里所有物件
	for _raw in store.All():
		if not (_raw is Dictionary):
			continue
		# 类型确认后的物件字典
		var _obj: Dictionary = _raw
		# 取物件的手画形状
		var _shape := SHAPES.ShapeOf(interactShapes, SHAPES.KeyOf(_obj))
		if not SHAPES.HasPassage(_shape):
			continue
		# 物件锚点格
		var _anchor := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		if _anchor.x < 0:
			continue
		# 通道照常放行 交互点只是圆心落点 压着手画红格的点保持实心
		var _ownBlocked: Dictionary = {}
		# 遍历自身手画红格偏移
		for _rawOwn in SHAPES.BlockedOf(_shape):
			_ownBlocked[_rawOwn] = true
		# 待放行的通道偏移列表
		var _walkOffsets: Array = SHAPES.PassageOf(_shape)
		# 交互点和点击点也加入放行
		for _rawPoint in [SHAPES.PointOf(_shape), SHAPES.ClickPointOf(_shape)]:
			if _rawPoint is Vector2:
				# 点击点转成格坐标
				var _pointCell: Vector2i = SHAPES.PointCell(_rawPoint)
				if _ownBlocked.has(_pointCell) or _walkOffsets.has(_pointCell):
					continue
				_walkOffsets.append(_pointCell)
		# 逐个放行待走偏移
		for _rawOff in _walkOffsets:
			# 实际放行的格
			var _cell: Vector2i = _anchor + (_rawOff as Vector2i)
			if not LOGIC.InBounds(_cell, MapW, MapH):
				continue
			if _blocked.has(_cell):
				continue
			# 取该格地形类型
			var _terrain := LOGIC.TerrainAt(worldMap, _cell)
			if _terrain == WORLD_MODEL.WATER or _terrain == WORLD_MODEL.LAVA:
				continue
			grid.set_point_solid(_cell, false)


## ---- 行走网格判据 视图不再持有这些规则 ----

# 判断物件是否会封格 道具看阻挡标记 牌坊是门洞不算
func BlocksCell(obj: Dictionary) -> bool:
	# 取物件类型名
	var _objectType := str(obj.get("type", ""))
	if _objectType == "prop":
		if WORLD_MODEL.GATE_PASSABLE_PROPS.has(str(obj.get("variant", ""))) \
				and ManualBlocked(obj).is_empty():
			return false
		return bool(obj.get("block", false))
	# 洞（副本FB）入口按建筑同口径挡路
	if _objectType == "cave":
		return true
	# 资源点和宝箱只看手画红格
	if _objectType == "resource" or _objectType == "chest":
		return not ManualBlocked(obj).is_empty()
	return _objectType == "mountain" or _objectType == "rock" or _objectType == "town" \
		or _objectType == "mine" or _objectType == "monster"


# 判断物件是否有手画形状
func HasManualShape(obj: Dictionary) -> bool:
	if interactShapes.is_empty():
		return false
	# 取物件的手画形状
	var _shape := SHAPES.ShapeOf(interactShapes, SHAPES.KeyOf(obj))
	return SHAPES.HasBlocked(_shape)


# 交手画形状里被挡住的偏移
func ManualBlocked(obj: Dictionary) -> Array:
	if interactShapes.is_empty():
		return []
	# 取物件的形状钥匙
	var _key := SHAPES.KeyOf(obj)
	if not SHAPES.HasShape(interactShapes, _key):
		return []
	return SHAPES.BlockedOf(SHAPES.ShapeOf(interactShapes, _key))


# 判断该格是否为道路或桥
func IsRoadCell(cell: Vector2i) -> bool:
	# 取该格地形类型
	var _terrain := LOGIC.TerrainAt(worldMap, cell)
	return _terrain >= WORLD_MODEL.ROAD and _terrain <= WORLD_MODEL.BRIDGE


# 按物件类型判断新生成物件是否封格
func BlocksKind(kind: StringName, data: Dictionary) -> bool:
	if kind == &"monster" or kind == &"resource" or kind == &"chest":
		return false
	if kind == &"prop":
		return bool(data.get("block", false))
	if kind == &"cave":
		return true
	return true


# 判断该格是否落在任意物件画的格子里
func CellInInteractArea(cell: Vector2i, includePassage: bool) -> bool:
	if interactShapes.is_empty() or store == null:
		return false
	# 遍历仓库里所有物件
	for _raw in store.All():
		if not (_raw is Dictionary):
			continue
		# 类型确认后的物件字典
		var _obj: Dictionary = _raw
		# 取物件的手画形状
		var _shape := SHAPES.ShapeOf(interactShapes, SHAPES.KeyOf(_obj))
		if _shape.is_empty():
			continue
		# 物件锚点格
		var _anchor := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		if _anchor.x < 0:
			continue
		# 遍历手画红格偏移
		for _rawOff in SHAPES.BlockedOf(_shape):
			if _anchor + (_rawOff as Vector2i) == cell:
				return true
		if not includePassage:
			continue
		# 遍历通道偏移
		for _rawOff in SHAPES.PassageOf(_shape):
			if _anchor + (_rawOff as Vector2i) == cell:
				return true
	return false


## ---- S3 雾 时钟 世界事件排班 唯一所有者 ----

# 设置每步揭雾半径 并写回规则配置
func SetRevealRadius(value: float) -> void:
	if value < 1.0:
		return
	revealRadius = int(roundf(value))
	# 取规则配置字典
	var _rules: Dictionary = DictAt(MODEL.WKEY_CONFIG)
	_rules["revealRadius"] = revealRadius
	state[MODEL.WKEY_CONFIG] = _rules


# 取当前每步揭雾半径
func RevealRadius() -> int:
	return revealRadius


# 从配置值应用揭雾半径 只认合法的正数
func ApplyRevealRadius(value: Variant) -> void:
	if not (value is float or value is int):
		return
	if float(value) >= 1.0:
		revealRadius = int(roundf(float(value)))
		# 取规则配置字典
		var _rules: Dictionary = DictAt(MODEL.WKEY_CONFIG)
		_rules["revealRadius"] = revealRadius
		state[MODEL.WKEY_CONFIG] = _rules


# 探索表只读视图 改它不会回写 写入口只有揭雾和导入两处
func Explored() -> Dictionary:
	return explored


# 判断该格是否已探索
func IsExplored(cell: Vector2i) -> bool:
	return explored.has(cell)


# 揭雾唯一写入口 按视野圆取新格 写表并外发揭雾事件
func RevealAround(center: Vector2i, radius: int, animate: bool = true) -> Array:
	if not loaded or MapW <= 0 or MapH <= 0:
		return []
	# 按视野圆收集新揭开的格子
	var _touched := LOGIC.RevealCells(center, maxi(radius, 1), explored,
		MapW, MapH, TileSize())
	return ApplyRevealed(_touched, animate)


# 开局揭一次雾 用初始半径且不播淡入动画
func RevealStart(center: Vector2i, animate: bool = false) -> Array:
	return RevealAround(center, MODEL.WREVEAL_START_RADIUS, animate)


# 揭开己方城镇区域的雾 建筑格 城群和城门各揭一次
func RevealBuildings(animate: bool = false) -> Array:
	if store == null:
		return []
	# 取玩家所属阵营
	var _ownerSide := PlayerSide()
	# 累计新揭开的格子
	var _touched: Array = []
	# 遍历仓库里所有物件
	for _raw in store.All():
		if not (_raw is Dictionary):
			continue
		# 类型确认后的物件字典
		var _obj: Dictionary = _raw
		if str(_obj.get("type", "")) != "town" or str(_obj.get("owner", "")) != _ownerSide:
			continue
		# 城镇自己的占地列表
		var _footprint: Array = [Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))]
		# 逐个加入城群格子
		for _rawCell in _obj.get("cluster", []):
			# 解析城群里的格子
			var _clusterCell := CellAny(_rawCell)
			if _clusterCell.x >= 0:
				_footprint.append(_clusterCell)
		# 解析城门格
		var _gateCell := CellAny(_obj.get("gate", null))
		if _gateCell.x >= 0:
			_footprint.append(_gateCell)
		# 逐个处理城镇的据点格
		for _value in _footprint:
			# 取出当前据点格
			var _cell: Vector2i = _value
			if _cell.x < 0 or not LOGIC.InBounds(_cell, MapW, MapH):
				continue
			# 按半径揭开该据点周围
			for _rawNew in LOGIC.RevealCells(_cell, revealRadius, explored, MapW, MapH, TileSize()):
				explored[_rawNew] = true
				_touched.append(_rawNew)
	if _touched.is_empty():
		return []
	EmitRevealed(_touched, animate)
	SyncFogState()
	return _touched


# 从存档恢复探索表 整表替换且不广播事件
func ImportExplored(cells: Dictionary) -> void:
	explored.clear()
	# 逐个处理传入的格子键
	for _rawKey in cells.keys():
		# 兼容向量和线格式两种键
		var _cell: Vector2i = _rawKey if _rawKey is Vector2i else CODEC.CellFromWire(_rawKey)
		if _cell.x < 0 or not LOGIC.InBounds(_cell, MapW, MapH):
			continue
		explored[_cell] = true
	SyncFogState()


# 导出探索表浅拷贝 给存档用
func ExportExplored() -> Dictionary:
	return explored.duplicate()


# 应用新揭开的格子 写入探索表并广播
func ApplyRevealed(touched: Array, animate: bool) -> Array:
	if touched.is_empty():
		return []
	# 逐个登记新揭开的格子
	for _rawCell in touched:
		explored[_rawCell] = true
	EmitRevealed(touched, animate)
	SyncFogState()
	return touched


# 广播揭雾事件
func EmitRevealed(cells: Array, animate: bool) -> void:
	EventsOut.emit([{
		"kind": MODEL.WEVT_FOG_REVEALED, "cells": cells, "animate": animate,
	}])


# 标记迷雾状态已变化 等导出状态时再统一重编码
func SyncFogState() -> void:
	fogDirty = true


# 把迷雾位图写回状态数据，只在脏标记置位时做。
func FlushFogState() -> void:
	if not fogDirty:
		return
	fogDirty = false
	# 取地图状态字典
	var _map: Dictionary = DictAt(MODEL.WKEY_MAP)
	# 地图宽度 缺省用当前宽度
	var _w := int(_map.get("w", MapW))
	# 地图高度 缺省用当前高度
	var _h := int(_map.get("h", MapH))
	if _w <= 0:
		_w = MapW
	if _h <= 0:
		_h = MapH
	state[PROTOCOL.STATE_FOG] = {"w": _w, "h": _h,
		"bits": CODEC.FogPack(explored, _w, _h)}


# 从状态数据恢复探索表。
func RestoreFog() -> void:
	explored.clear()
	# 取地图状态字典
	var _map: Dictionary = DictAt(MODEL.WKEY_MAP)
	if MapW <= 0:
		MapW = int(_map.get("w", 0))
	if MapH <= 0:
		MapH = int(_map.get("h", 0))
	# 取迷雾状态子数据。
	var _fog: Dictionary = DictAt(PROTOCOL.STATE_FOG)
	# 位图宽度
	var _w := int(_fog.get("w", MapW))
	# 位图高度
	var _h := int(_fog.get("h", MapH))
	if _w <= 0 or _h <= 0:
		fogDirty = true
		return
	# 解包位图得到探索格表
	var _cells := CODEC.FogUnpack(str(_fog.get("bits", "")), _w, _h)
	if _cells.is_empty():
		fogDirty = true
		return
	# 逐个检查解出的格子
	for _rawKey in _cells.keys():
		# 取出格子向量
		var _cell: Vector2i = _rawKey
		if LOGIC.InBounds(_cell, MapW, MapH):
			explored[_cell] = true
	# 恢复来的位图已经是这一份 不用再编码一遍
	fogDirty = false


# 取玩家所属阵营 默认取地图第一个进场点的主人
func PlayerSide() -> String:
	# 读地图进场点列表
	var _startsValue: Variant = DictAt(MODEL.WKEY_MAP).get("starts", [])
	if not (_startsValue is Array) or (_startsValue as Array).is_empty():
		return "blue"
	# 取第一个进场点
	var _first: Variant = (_startsValue as Array)[0]
	if _first is Dictionary:
		return str((_first as Dictionary).get("owner", "blue"))
	return "blue"


# 取单格像素尺寸 默认 176 乘 88
func TileSize() -> Vector2:
	# 读取单格像素尺寸端口
	var _tileValue: Variant = ports.get("tile", Vector2(176.0, 88.0))
	if _tileValue is Vector2:
		return _tileValue
	return Vector2(176.0, 88.0)


## ---- 时钟 状态归仿真 视图只负责显示 ----

# 取当前游戏内小时 范围 0 到 24 的小数
func TimeHours() -> float:
	# 取时钟状态字典
	var _clock: Dictionary = DictAt(PROTOCOL.STATE_CLOCK)
	# 白天时长分钟
	var _dayMinutes: float = float(_clock.get("dayMinutes", 0))
	# 夜晚时长分钟
	var _nightMinutes: float = float(_clock.get("nightMinutes", 0))
	# 换算成一个游戏小时的秒数
	var _hourSeconds: float = CLOCK_LOGIC.HourSecondsOf(_dayMinutes, _nightMinutes)
	if _hourSeconds <= 0.0:
		return 0.0
	return CLOCK_LOGIC.HoursFromSeconds(float(_clock.get("seconds", 0.0)), _hourSeconds)


# 取游戏总小时 天数乘 24 加当日小时 排班和台风到期共用
func GameHours() -> float:
	return float(DaysElapsed()) * 24.0 + TimeHours()


# 取从第 0 天零点起算的游戏分钟序号
func GameMinute() -> int:
	return int(floor(GameHours() * 60.0))


# 取当前游戏内天数 日切时已经累加进去
func DaysElapsed() -> int:
	return int(DictAt(PROTOCOL.STATE_CLOCK).get("days", 0))


# 算时钟总分钟序号 定身和分钟事件都用这个单位
func ClockTotalMinute(clock: Dictionary) -> int:
	# 先算一个游戏小时的秒数
	var _hourSeconds: float = CLOCK_LOGIC.HourSecondsOf(
		float(clock.get("dayMinutes", 0)), float(clock.get("nightMinutes", 0)))
	if _hourSeconds <= 0.0:
		return 0
	return int(floor(ClockTotalSeconds(clock) / _hourSeconds * 60.0))


# 算累计游戏秒 天数乘一天秒数加当日秒 不随日切清零
func ClockTotalSeconds(clock: Dictionary) -> float:
	# 先算一个游戏小时的秒数
	var _hourSeconds: float = CLOCK_LOGIC.HourSecondsOf(
		float(clock.get("dayMinutes", 0)), float(clock.get("nightMinutes", 0)))
	# 一天按 24 个游戏小时算 这里直接写字面量
	var _daySeconds: float = _hourSeconds * 24.0
	return float(clock.get("days", 0)) * maxf(_daySeconds, 0.0) \
		+ float(clock.get("seconds", 0.0))


# 取一个游戏小时对应的秒数
func HourSeconds() -> float:
	# 取时钟状态字典
	var _clock: Dictionary = DictAt(PROTOCOL.STATE_CLOCK)
	return CLOCK_LOGIC.HourSecondsOf(
		float(_clock.get("dayMinutes", 0)), float(_clock.get("nightMinutes", 0)))


# 时钟当前是否在走
func ClockRunning() -> bool:
	return bool(DictAt(PROTOCOL.STATE_CLOCK).get("running", true))


# 启动时钟 首次启动时可指定起始小时
func StartClock(initialHours: float = -1.0) -> void:
	if not loaded:
		return
	# 取时钟状态字典
	var _clock: Dictionary = DictAt(PROTOCOL.STATE_CLOCK)
	if not bool(_clock.get("initialized", false)):
		_clock["initialized"] = true
		if initialHours >= 0.0:
			# 算一个游戏小时的秒数
			var _hourSeconds: float = CLOCK_LOGIC.HourSecondsOf(
				float(_clock.get("dayMinutes", 0)), float(_clock.get("nightMinutes", 0)))
			if _hourSeconds > 0.0:
				_clock["seconds"] = initialHours * _hourSeconds
	# 已经在走就只刷新状态
	if bool(_clock.get("running", true)):
		state[PROTOCOL.STATE_CLOCK] = _clock
		return
	_clock["running"] = true
	state[PROTOCOL.STATE_CLOCK] = _clock
	EmitClockRunning(true)


# 停止时钟
func StopClock() -> void:
	if not loaded:
		return
	# 取时钟状态字典
	var _clock: Dictionary = DictAt(PROTOCOL.STATE_CLOCK)
	if not bool(_clock.get("running", true)):
		return
	_clock["running"] = false
	state[PROTOCOL.STATE_CLOCK] = _clock
	EmitClockRunning(false)


# 设置战斗暂停状态 暂停期间时钟不推进
func SetBattlePaused(paused: bool) -> void:
	if not loaded:
		return
	# 取时钟状态字典
	var _clock: Dictionary = DictAt(PROTOCOL.STATE_CLOCK)
	if bool(_clock.get("battlePaused", false)) == paused:
		return
	_clock["battlePaused"] = paused
	state[PROTOCOL.STATE_CLOCK] = _clock


# 设置昼夜时长 并同步写回规则配置
func SetDayNight(dayMinutes: float, nightMinutes: float) -> void:
	if dayMinutes <= 0.0 or nightMinutes <= 0.0:
		return
	# 取时钟状态字典
	var _clock: Dictionary = DictAt(PROTOCOL.STATE_CLOCK)
	_clock["dayMinutes"] = dayMinutes
	_clock["nightMinutes"] = nightMinutes
	state[PROTOCOL.STATE_CLOCK] = _clock
	# 取规则配置字典
	var _rules: Dictionary = DictAt(MODEL.WKEY_CONFIG)
	_rules["dayMinutes"] = int(dayMinutes)
	_rules["nightMinutes"] = int(nightMinutes)
	state[MODEL.WKEY_CONFIG] = _rules


# 广播时钟启停变化事件
func EmitClockRunning(running: bool) -> void:
	EventsOut.emit([{"kind": MODEL.WEVT_CLOCK_RUNNING_CHANGED, "running": running}])


# 导出时钟快照 只存累计秒和天数
func ExportClockState() -> Dictionary:
	# 取时钟状态字典
	var _clock: Dictionary = DictAt(PROTOCOL.STATE_CLOCK)
	return {
		"totalSeconds": ClockTotalSeconds(_clock),
		"days": int(_clock.get("days", 0)),
	}


# 导入时钟快照 恢复读数并标记已初始化
func ImportClockState(state: Dictionary) -> void:
	if self.state.is_empty():
		return
	if not loaded:
		return
	# 取时钟状态字典
	var _clock: Dictionary = DictAt(PROTOCOL.STATE_CLOCK)
	# 读累计秒 缺省用当前累计值
	var _total: float = maxf(float(state.get("totalSeconds", ClockTotalSeconds(_clock))), 0.0)
	# 读天数 缺省用当前天数
	var _days: int = int(state.get("days", int(_clock.get("days", 0))))
	# 算一个游戏小时的秒数
	var _hourSeconds: float = CLOCK_LOGIC.HourSecondsOf(
		float(_clock.get("dayMinutes", 0)), float(_clock.get("nightMinutes", 0)))
	# 一天的总秒数
	var _daySeconds: float = _hourSeconds * 24.0
	# 当日秒数初值取累计秒
	var _seconds: float = _total
	if _daySeconds > 0.0:
		_seconds = fmod(_total, _daySeconds)
		if not state.has("days"):
			_days = int(floor(_total / _daySeconds))
	# 写回秒数和天数并标记已初始化
	_clock["seconds"] = _seconds
	_clock["days"] = _days
	_clock["initialized"] = true
	self.state[PROTOCOL.STATE_CLOCK] = _clock
	# 广播时钟恢复事件
	EventsOut.emit([{
		"kind": MODEL.WEVT_CLOCK_MINUTE_CHANGED,
		"minute": ClockTotalMinute(_clock),
		"day": int(_clock["days"]),
		"restored": true,
	}])


## ---- 世界事件排班 由仿真持有 落点落地骰子全部端口注入 ----

# 装配世界事件排班 读取地图里的世界事件配置段
func SetupWorldEvents(config: Dictionary) -> void:
	runtimeConfig = config.duplicate(true)
	runtime = null
	weatherSig = ""
	state[MODEL.WKEY_WORLD_EVENTS] = EmptyWorldEventsDoc()
	if config.is_empty():
		return
	runtime = RUNTIME_SCRIPT.new()
	# 排班端口集合
	var _ports := {
		"pickWeather": Callable(self, "PickWeatherCell"),
		"pickDisaster": Callable(self, "PickDisasterCell"),
		"triggerDisaster": Callable(self, "TriggerDisasterAtPort"),
		"hourSeconds": Callable(self, "HourSeconds"),
		"rng": rngStreams["events"],
	}
	# 建好排班并接上事件回调
	runtime.Setup(config, _ports)
	runtime.WorldEvent.connect(OnRuntimeText)
	state[MODEL.WKEY_WORLD_EVENTS] = runtime.StateDoc()


# 取排班件引用
func WorldEvents() -> RefCounted:
	return runtime


# 取当前生效的天气条目
func ActiveWeather() -> Array:
	return runtime.ActiveWeather() if runtime != null else []


# 调试或测试时直接指定一种天气。
func DebugSetWeather(kind: String, cell: Vector2i, radius: int = 60,
		durationHours: float = 6.0) -> void:
	if runtime == null:
		return
	runtime.DebugSetWeather(kind, cell, radius, durationHours)
	state[MODEL.WKEY_WEATHER] = {"entries": runtime.ActiveWeather().duplicate(true)}


# 查询天气是否允许落雷 排班件不在时按保守值回答
func RainAllowsLightning(kind: String) -> bool:
	return runtime != null and bool(runtime.RainAllowsLightning(kind))


# 查询该天气是否允许打雷
func RainAllowsThunder(kind: String) -> bool:
	return runtime != null and bool(runtime.RainAllowsThunder(kind))


# 取当前落雷概率
func ThunderChance() -> float:
	return runtime.ThunderChance() if runtime != null else 0.08


# 上报一次落雷 交给排班记录
func ReportThunder(cell: Vector2i, radius: int = 2) -> void:
	if runtime != null:
		runtime.ReportDisaster("thunder", cell, radius)


# 给排班挑天灾落点 随机陆地格 避开深水和城镇矿洞周围
func PickDisasterCell(rng: RandomNumberGenerator, disasterKind := "") -> Vector2i:
	# 记录第一个可用的候选格
	var _fallback := Vector2i(-1, -1)
	# 取按格索引的物件表
	var _objectsByCell: Dictionary = store.ByCell() if store != null else {}
	# 最多尝试 80 次
	for _attempt in 80:
		# 随机选一个格子
		var _cell := Vector2i(
			rng.randi_range(0, maxi(MapW - 1, 0)),
			rng.randi_range(0, maxi(MapH - 1, 0)))
		if not LOGIC.InBounds(_cell, MapW, MapH):
			continue
		if LOGIC.TerrainAt(worldMap, _cell) == WORLD_MODEL.WATER:
			continue
		# 该格是否挨着城镇或矿洞
		var _blocked := false
		# 遍历周围三行
		for _oy in range(-1, 2):
			# 遍历周围三列
			for _ox in range(-1, 2):
				# 查该位置的物件
				var _obj: Dictionary = _objectsByCell.get(_cell + Vector2i(_ox, _oy), {})
				if _obj.is_empty():
					continue
				# 取物件类型
				var _kind := str(_obj.get("type", ""))
				if _kind == "town" or _kind == "mine":
					_blocked = true
		if _blocked:
			continue
		# 记下第一个可用候选格
		if _fallback.x < 0:
			_fallback = _cell
		if disasterKind == "typhoon" and not AreaHasLiftable(_cell, 3):
			continue
		return _cell
	return _fallback


# 判断区域里是否有可被台风卷走的树或物件
func AreaHasLiftable(center: Vector2i, radius: int) -> bool:
	# 读取区域有树端口
	var _treePort: Variant = ports.get("areaHasTree", null)
	# 端口是否可用
	var _hasTreePort := _treePort is Callable and (_treePort as Callable).is_valid()
	if _hasTreePort and bool((_treePort as Callable).call(center, radius)):
		return true
	# 取按格索引的物件表
	var _objectsByCell: Dictionary = store.ByCell() if store != null else {}
	# 读取可卷物件端口
	var _liftPort: Variant = ports.get("windLiftable", null)
	# 端口是否可用
	var _usePort := _liftPort is Callable and (_liftPort as Callable).is_valid()
	# 遍历区域内的行
	for _dy in range(-radius, radius + 1):
		# 遍历区域内的列
		for _dx in range(-radius, radius + 1):
			# 当前检查格
			var _cell := center + Vector2i(_dx, _dy)
			if not LOGIC.InBounds(_cell, MapW, MapH):
				continue
			if not _hasTreePort and LOGIC.ForestTreeHash(worldMap, _cell) >= 0:
				return true
			# 取该格上的物件
			var _obj: Dictionary = _objectsByCell.get(_cell, {})
			if _obj.is_empty():
				continue
			if _usePort and bool((_liftPort as Callable).call(_obj)):
				return true
	return false


# 给排班挑下雨落点 随机陆地格 不避开城镇
func PickWeatherCell(rng: RandomNumberGenerator) -> Vector2i:
	# 最多尝试 60 次
	for _attempt in 60:
		# 随机选一个格子
		var _cell := Vector2i(
			rng.randi_range(0, maxi(MapW - 1, 0)),
			rng.randi_range(0, maxi(MapH - 1, 0)))
		if not LOGIC.InBounds(_cell, MapW, MapH):
			continue
		if LOGIC.TerrainAt(worldMap, _cell) == WORLD_MODEL.WATER:
			continue
		return _cell
	return Vector2i(-1, -1)


# 排班落地口 只广播天灾开始事件 不碰天灾状态
func TriggerDisasterAtPort(kind: StringName, center: Vector2i, radius: int,
		durationHours: float = 0.0) -> void:
	QueueEvent({
		"kind": MODEL.WEVT_DISASTER_STARTED,
		"disaster": str(kind), "center": center, "radius": radius,
		"durationHours": durationHours,
	})


# 收到排班发来的世界事件文本
func OnRuntimeText(text: String) -> void:
	QueueEvent({"kind": MODEL.WEVT_WORLD_EVENT_TEXT, "text": text})


# 记录 tick 内产生的副作用事件 等本拍统一外发
func QueueEvent(event: Dictionary) -> void:
	if inTick:
		pendingEvents.append(event)
		return
	EventsOut.emit([event])


# 从存档恢复世界事件排班 带着端口重建并灌入旧状态
func RestoreRuntime() -> void:
	if runtimeConfig.is_empty():
		return
	runtime = RUNTIME_SCRIPT.new()
	# 排班所需端口集合
	var _ports := {
		"pickWeather": Callable(self, "PickWeatherCell"),
		"pickDisaster": Callable(self, "PickDisasterCell"),
		"triggerDisaster": Callable(self, "TriggerDisasterAtPort"),
		"hourSeconds": Callable(self, "HourSeconds"),
		"rng": rngStreams["events"],
		"skipBuild": true,
	}
	# 挂上端口并恢复旧状态
	runtime.Setup(runtimeConfig, _ports)
	runtime.WorldEvent.connect(OnRuntimeText)
	runtime.LoadState(DictAt(MODEL.WKEY_WORLD_EVENTS))
	state[MODEL.WKEY_WORLD_EVENTS] = runtime.StateDoc()


# 构造空的世界事件排班数据。
func EmptyWorldEventsDoc() -> Dictionary:
	return {
		"nowHour": 0.0, "timelineIndex": 0, "cycleBase": 0,
		"periods": [], "weatherPeriods": [], "weatherSets": [],
	}


## ---- S3 命令实现 ----

# 揭雾命令 按圆心和半径揭开新格
func CmdReveal(cmd: Dictionary) -> Dictionary:
	# 解析揭雾圆心格
	var _cell := CellOf(cmd.get("cell", cmd.get("center", null)))
	if _cell.is_empty():
		return Fail(MODEL.ERR_BAD_COMMAND)
	# 揭雾半径 缺省用当前设定
	var _radius := int(cmd.get("radius", revealRadius))
	# 是否播放淡入动画
	var _animate := bool(cmd.get("animate", true))
	# 执行揭雾并取新揭格
	var _touched := RevealAround(Vector2i(int(_cell[0]), int(_cell[1])), maxi(_radius, 1), _animate)
	return Ok({"cells": _touched.size()})


# 揭开己方城镇建筑区域的雾
func CmdRevealBuildings(cmd: Dictionary) -> Dictionary:
	# 揭开己方城镇建筑并取新揭格
	var _touched := RevealBuildings(bool(cmd.get("animate", false)))
	return Ok({"cells": _touched.size()})


# 时钟控制命令 支持开始 停止 战斗暂停 昼夜设定
func CmdClockControl(cmd: Dictionary) -> Dictionary:
	# 控制动作名
	var _action := str(cmd.get("action", ""))
	if _action == "start":
		StartClock(float(cmd.get("initialHours", -1.0)))
	elif _action == "stop":
		StopClock()
	elif _action == "battlePause":
		SetBattlePaused(bool(cmd.get("paused", false)))
	# 昼夜时长设定
	elif _action == "setDayNight":
		SetDayNight(float(cmd.get("dayMinutes", 0.0)), float(cmd.get("nightMinutes", 0.0)))
	else:
		return Fail(MODEL.ERR_BAD_COMMAND)
	return Ok({"clock": DictAt(PROTOCOL.STATE_CLOCK)})


# 读取当前制造能力列表
func CraftCapabilities() -> Array:
	# 读状态里的制造能力数组
	var _raw: Variant = state.get(MODEL.WKEY_CRAFT_CAPABILITIES, [])
	return (_raw as Array).duplicate() if _raw is Array else []


# 判断是否拥有某项制造能力
func HasCraftCapability(capability: String) -> bool:
	return CraftCapabilities().has(capability.strip_edges())


# 新增一项制造能力 已存在或为空时返回失败
func AddCraftCapability(capability: String) -> bool:
	# 去掉首尾空白的能力名
	var _key := capability.strip_edges()
	# 读当前列表副本
	var _values := CraftCapabilities()
	if _key.is_empty() or _values.has(_key):
		return false
	_values.append(_key)
	StoreCraftCapabilities(_values)
	return true


# 移除一项制造能力 不存在时返回失败
func RemoveCraftCapability(capability: String) -> bool:
	# 去掉首尾空白的能力名
	var _key := capability.strip_edges()
	# 读当前列表副本
	var _values := CraftCapabilities()
	if not _values.has(_key):
		return false
	_values.erase(_key)
	StoreCraftCapabilities(_values)
	return true


# 清空制造能力列表
func ClearCraftCapabilities() -> bool:
	if CraftCapabilities().is_empty():
		return false
	StoreCraftCapabilities([])
	return true


# 制造能力命令 支持新增 移除 清空
func CmdCraftCapability(cmd: Dictionary) -> Dictionary:
	# 命令动作名
	var _action := str(cmd.get("action", ""))
	# 要去掉空白的能力名
	var _capability := str(cmd.get("capability", "")).strip_edges()
	if _action in ["add", "remove"] and _capability.is_empty():
		return Fail(MODEL.ERR_BAD_COMMAND)
	# 按动作分发处理
	match _action:
		"add":
			AddCraftCapability(_capability)
		"remove":
			RemoveCraftCapability(_capability)
		"clear":
			ClearCraftCapabilities()
		_:
			return Fail(MODEL.ERR_BAD_COMMAND)
	# 广播制造能力变化
	EmitStateChanged([MODEL.WKEY_CRAFT_CAPABILITIES])
	return Ok({"craftCapabilities": CraftCapabilities()})


# 写入制造能力列表，并推进版本号。
func StoreCraftCapabilities(values: Array) -> void:
	state[MODEL.WKEY_CRAFT_CAPABILITIES] = values.duplicate()
	BumpRev()


# 触发天灾命令 校验名字和位置后交给排班端口
func CmdTriggerDisaster(cmd: Dictionary) -> Dictionary:
	# 天灾类型名
	var _kind := str(cmd.get("disaster", cmd.get("kindName", "")))
	if _kind.is_empty():
		return Fail(MODEL.ERR_BAD_COMMAND)
	# 落点中心格
	var _cell := CellOf(cmd.get("cell", cmd.get("center", null)))
	if _cell.is_empty():
		return Fail(MODEL.ERR_BAD_COMMAND)
	TriggerDisasterAtPort(StringName(_kind), Vector2i(int(_cell[0]), int(_cell[1])),
		int(cmd.get("radius", 3)), float(cmd.get("durationHours", 0.0)))
	return Ok({})


# 设置天气命令 调试或剧情直接钉一种天气
func CmdSetWeather(cmd: Dictionary) -> Dictionary:
	# 天气类型名
	var _kind := str(cmd.get("weather", cmd.get("weatherKind", "")))
	if _kind.is_empty():
		return Fail(MODEL.ERR_BAD_COMMAND)
	# 天气中心格
	var _cell := CellOf(cmd.get("cell", null))
	if _cell.is_empty():
		return Fail(MODEL.ERR_BAD_COMMAND)
	DebugSetWeather(_kind, Vector2i(int(_cell[0]), int(_cell[1])),
		int(cmd.get("radius", 60)), float(cmd.get("durationHours", 6.0)))
	return Ok({})


## ---- S4 主角与队伍逻辑格 寻路命令 ----

# 取英雄当前格的向量写法
func HeroCellValue() -> Vector2i:
	# 从状态读出英雄格
	var _cell := CellOf(DictAt(PROTOCOL.STATE_HERO).get("cell", null))
	if _cell.is_empty():
		return Vector2i(-1, -1)
	return Vector2i(int(_cell[0]), int(_cell[1]))


# 取当前控制角色 id
func ControlledIdValue() -> String:
	return str(DictAt(MODEL.WKEY_PARTY).get("controlledId", HERO_ID))


# 导出队伍成员格表 与状态里同一份数据 转成向量
func MemberCellsMap() -> Dictionary:
	# 输出的成员格表
	var _out: Dictionary = {}
	# 取队伍成员表
	var _members: Dictionary = DictAt(MODEL.WKEY_PARTY).get("members", {})
	# 逐个遍历成员
	for _rawId in _members.keys():
		# 取该成员的行数据
		var _row: Dictionary = _members[_rawId] if _members[_rawId] is Dictionary else {}
		# 解析该成员所在格
		var _cell := CellOf(_row.get("cell", null))
		if _cell.is_empty():
			continue
		_out[str(_rawId)] = Vector2i(int(_cell[0]), int(_cell[1]))
	return _out


# 导出队伍成员行为表 只有待命和跟随两种
func MemberAIMap() -> Dictionary:
	# 输出的成员行为表
	var _out: Dictionary = {}
	# 取队伍成员表
	var _members: Dictionary = DictAt(MODEL.WKEY_PARTY).get("members", {})
	# 逐个遍历成员
	for _rawId in _members.keys():
		# 取该成员的行数据
		var _row: Dictionary = _members[_rawId] if _members[_rawId] is Dictionary else {}
		_out[str(_rawId)] = str(_row.get("ai", "hold"))
	return _out


# 取点怪留下的待结算遭遇 id
func PendingEncounter() -> String:
	return PendingEncounterId


# 按名单清洗队员并给缺格队员找落点 主控格跟随英雄格
func AssignMemberCells(roster: Array) -> Dictionary:
	if not loaded:
		return {}
	# 取队伍状态字典
	var _party: Dictionary = DictAt(MODEL.WKEY_PARTY)
	# 清洗后保留的成员表
	var _members: Dictionary = {}
	# 读出原有成员表
	var _rawMembers: Variant = _party.get("members", {})
	if _rawMembers is Dictionary:
		_members = _rawMembers
	# 本名单内的角色 id 列表
	var _ids: Array = []
	# 逐个登记名单里的 id
	for _rawId in roster:
		_ids.append(str(_rawId))
	# 清掉不在名单里的旧成员
	for _rawId in _members.keys():
		if not _ids.has(str(_rawId)):
			_members.erase(_rawId)
	# 当前控制角色 id
	var _controlled := str(_party.get("controlledId", HERO_ID))
	# 当前英雄所在格
	var _hero := HeroCellValue()
	if not _controlled.is_empty():
		# 取主控角色的行数据
		var _row: Dictionary = _members.get(_controlled, {}) if _members.get(_controlled) is Dictionary else {}
		_row["cell"] = [_hero.x, _hero.y]
		_members[_controlled] = _row
	# 已占用的格子集合 英雄格先占上
	var _used: Dictionary = {_hero: true}
	# 先登记已保留的队员格
	for _rawId in _ids:
		# 当前队员 id
		var _id := str(_rawId)
		if _id == _controlled or not _members.has(_id):
			continue
		# 取该队员原来的行数据
		var _keptRow: Dictionary = _members[_id] if _members[_id] is Dictionary else {}
		# 解析原来保留的格子
		var _kept := CellAny(_keptRow.get("cell", null))
		if _kept.x >= 0 and _kept != _hero:
			_used[_kept] = true
	# 再给缺格的队员分配落点
	for _rawId in _ids:
		# 当前队员 id
		var _id := str(_rawId)
		if _id == _controlled:
			continue
		if _members.has(_id):
			# 取该队员的行数据
			var _row: Dictionary = _members[_id] if _members[_id] is Dictionary else {}
			# 解析已有格子是否可用
			var _kept := CellAny(_row.get("cell", null))
			if _kept.x >= 0 and _kept != _hero:
				continue
		# 默认落点取最近可走格
		var _cell := NearestOpenCell(_hero)
		# 按固定偏移顺序找空邻格
		for _rawOff in FOLLOWER_OFFSETS:
			# 偏移转成向量
			var _offset: Vector2i = _rawOff
			# 候选落点格
			var _candidate := _hero + _offset
			if not _used.has(_candidate) and LOGIC.InBounds(_candidate, MapW, MapH) \
					and not IsSolid(_candidate):
				_cell = _candidate
				break
		# 取或新建该队员行
		var _rowNew: Dictionary = _members.get(_id, {}) if _members.get(_id) is Dictionary else {}
		_rowNew["cell"] = [_cell.x, _cell.y]
		if not _rowNew.has("ai"):
			_rowNew["ai"] = "hold"
		_members[_id] = _rowNew
		_used[_cell] = true
	_party["members"] = _members
	state[MODEL.WKEY_PARTY] = _party
	return MemberCellsMap()


# 从近到远逐圈找最近的可走格 最多找指定圈数
func NearestOpenCell(cell: Vector2i) -> Vector2i:
	# 逐圈向外找
	for _ring in range(1, SPAWN_SHIFT_RING + 1):
		# 遍历该圈的行偏移
		for _dy in range(-_ring, _ring + 1):
			# 遍历该圈的列偏移
			for _dx in range(-_ring, _ring + 1):
				if maxi(absi(_dx), absi(_dy)) != _ring:
					continue
				# 候选格坐标
				var _cand := cell + Vector2i(_dx, _dy)
				if not LOGIC.InBounds(_cand, MapW, MapH):
					continue
				if IsSolid(_cand):
					continue
				return _cand
	return cell


# 计算移动范围 返回可达格集合和补红边的不可走格
func QueryMoveRange(start: Vector2i) -> Dictionary:
	if grid == null or not gridReady:
		return {"cells": {}, "edges": {}}
	# 算出可达格集合
	var _cells := LOGIC.ComputeMoveRange(start, grid, gatePairs, MapW, MapH, MOVE_RANGE)
	# 算出补红边的不可走格
	var _edges := LOGIC.BlockedEdgeCells(_cells, start, grid, MapW, MapH, MOVE_RANGE)
	return {"cells": _cells, "edges": _edges}


# 在地图上查询完整路径 预算不为正时限制展开格数
func QueryPath(from: Vector2i, to: Vector2i, budget: int = -1) -> Array:
	if grid == null or not gridReady:
		return []
	return LOGIC.FindPath(from, to, grid, gatePairs, worldMap, MapW, MapH,
		TileSize(), budget)


# 找点怪时的贴身接近格 在四个正交邻格里挑离英雄最近的
func MonsterApproachCell(cell: Vector2i) -> Vector2i:
	# 先确认该格有怪物
	var _obj := MonsterObjAt(cell)
	if _obj.is_empty():
		return cell
	# 当前英雄所在格
	var _hero := HeroCellValue()
	# 目前找到的最近邻格
	var _best := Vector2i(-1, -1)
	# 目前最近的距离 初始取大值
	var _bestDist := 1 << 30
	# 遍历四个正交邻格
	for _rawOff in DIRECT_NEIGHBORS:
		# 邻格偏移转成向量
		var _offset: Vector2i = _rawOff
		# 候选接近格
		var _near := cell + _offset
		if not LOGIC.InBounds(_near, MapW, MapH):
			continue
		if IsSolid(_near):
			continue
		# 与英雄的曼哈顿距离
		var _dist := absi(_near.x - _hero.x) + absi(_near.y - _hero.y)
		if _dist < _bestDist:
			_best = _near
			_bestDist = _dist
	return _best


# 判断朝某方向直走时顶到的怪 只认正交邻格并按方向点积挑最正的
func BumpMonster(dir: Vector2) -> Dictionary:
	if dir.length() <= 0.0001:
		return {}
	# 把方向向量缩放到单位长度
	var _dirN := dir.normalized()
	# 当前英雄所在格
	var _hero := HeroCellValue()
	# 目前最正对的怪物
	var _best: Dictionary = {}
	# 点积门槛 太小就不算正对
	var _bestDot := 0.3
	# 遍历四个正交邻格
	for _rawOff in DIRECT_NEIGHBORS:
		# 邻格偏移转成向量
		var _offset: Vector2i = _rawOff
		# 查该邻格上的怪物
		var _monster := MonsterObjAt(_hero + _offset)
		if _monster.is_empty():
			continue
		# 该步进方向在屏幕上的向量
		var _stepScreen := Vector2(float(_offset.x - _offset.y),
			float(_offset.x + _offset.y) * 0.5).normalized()
		# 与输入方向的点积
		var _dot := _stepScreen.dot(_dirN)
		if _dot > _bestDot:
			_bestDot = _dot
			_best = _monster
	return _best


# 分帧寻路任务是否还在计算
func PathPending() -> bool:
	return not pathJob.is_empty()


# 发起寻路时的网格版本号。
func PathRev() -> int:
	return pathRev


# 记录发起寻路时的网格版本号。
func SetPathRev(value: int) -> void:
	pathRev = value


# 每帧推进一片窗口寻路 算完就起步或广播受阻
func TickPathJob(budgetUsec: int = PATH_STEP_BUDGET_US) -> Dictionary:
	if pathJob.is_empty():
		return {"pending": false}
	# 取出寻路任务状态
	var _state: Dictionary = pathJob.get("state", {})
	if _state.is_empty():
		pathJob = {}
		return {"pending": false}
	if not LOGIC.WindowSearchStep(_state, maxi(maxi(budgetUsec, int(pathJob.get("stepUs", 0))), 1)):
		return {"pending": true}
	pathJob = {}
	return FinishWindowSearch(_state)


# 立刻把剩余寻路预算跑完 用于点击同步算路的兜底
func FinishPathJob() -> Dictionary:
	if pathJob.is_empty():
		return {"pending": false}
	# 取出寻路任务状态
	var _state: Dictionary = pathJob.get("state", {})
	pathJob = {}
	if _state.is_empty():
		return {"pending": false}
	# 循环保护计数
	var _guard := 0
	while not bool(_state.get("done", false)) and _guard < 200000:
		LOGIC.WindowSearchStep(_state, PATH_STEP_BUDGET_US * 8)
		_guard += 1
	return FinishWindowSearch(_state)


# 作废正在进行的寻路任务 换目标传送或网格改动时调用
func CancelPathJob() -> void:
	pathJob = {}


# 加载期间直接把英雄放到格子上，不广播事件也不推进版本号。
func SetHeroCell(cell: Vector2i) -> void:
	# 取英雄状态字典
	var _hero: Dictionary = DictAt(PROTOCOL.STATE_HERO)
	_hero["cell"] = [cell.x, cell.y]
	_hero["path"] = []
	_hero["pathI"] = 0
	_hero["stepT"] = 0.0
	state[PROTOCOL.STATE_HERO] = _hero
	PendingEncounterId = ""
	pathJob = {}


# 切换当前控制角色
func CmdControlSwitch(cmd: Dictionary) -> Dictionary:
	# 要切换到的新角色 id
	var _id := str(cmd.get("heroId", ""))
	# 取队伍状态字典
	var _party: Dictionary = DictAt(MODEL.WKEY_PARTY)
	if _id.is_empty() or _id == str(_party.get("controlledId", HERO_ID)):
		return Ok({"cell": CellWire(HeroCellValue()),
			"controlledId": ControlledIdValue()})
	# 读命令里的名单字段
	var _rosterValue: Variant = cmd.get("roster", [])
	# 类型确认后的名单数组
	var _roster: Array = _rosterValue if _rosterValue is Array else []
	# 名单非空时只认名单内的 id 不在名单里的人不能接管控制权
	if not _roster.is_empty():
		# 是否在名单内
		var _listed := false
		# 逐个比对名单
		for _rawId in _roster:
			if str(_rawId) == _id:
				_listed = true
				break
		if not _listed:
			return Fail(MODEL.ERR_NOT_OWNER)
	AssignMemberCells(_roster)
	_party = DictAt(MODEL.WKEY_PARTY)
	# 取成员表
	var _members: Dictionary = _party.get("members", {})
	# 旧控制角色的当前格
	var _hero := HeroCellValue()
	# 旧控制角色 id
	var _oldId := str(_party.get("controlledId", HERO_ID))
	# 取旧控制角色的行数据
	var _oldRow: Dictionary = _members.get(_oldId, {}) if _members.get(_oldId) is Dictionary else {}
	_oldRow["cell"] = [_hero.x, _hero.y]
	_members[_oldId] = _oldRow
	_party["members"] = _members
	_party["controlledId"] = _id
	state[MODEL.WKEY_PARTY] = _party
	# 取新控制角色的行数据
	var _newRow: Dictionary = _members.get(_id, {}) if _members.get(_id) is Dictionary else {}
	# 读新角色所在格
	var _target := CellAny(_newRow.get("cell", null))
	if _target.x < 0:
		_target = _hero
	# 取英雄状态字典
	var _heroRow: Dictionary = DictAt(PROTOCOL.STATE_HERO)
	_heroRow["cell"] = [_target.x, _target.y]
	_heroRow["path"] = []
	_heroRow["pathI"] = 0
	_heroRow["stepT"] = 0.0
	state[PROTOCOL.STATE_HERO] = _heroRow
	PendingEncounterId = ""
	pathJob = {}
	# 推进版本号并广播状态变化。
	BumpRev()
	EmitStateChanged(["hero", "party"])
	EventsOut.emit([{"kind": MODEL.WEVT_HERO_MOVED, "cell": [_target.x, _target.y],
		"facing": int(_heroRow.get("facing", -1))}])
	return Ok({"cell": [_target.x, _target.y], "controlledId": _id,
		"members": MemberCellsMap()})


# 设置队员行为模式 待命或跟随
func CmdMemberAI(cmd: Dictionary) -> Dictionary:
	# 目标角色 id
	var _id := str(cmd.get("heroId", ""))
	if _id.is_empty():
		return Fail(MODEL.ERR_BAD_COMMAND)
	# 期望切换的行为模式 默认待命
	var _mode := str(cmd.get("mode", "hold"))
	# 取队伍状态字典
	var _party: Dictionary = DictAt(MODEL.WKEY_PARTY)
	# 取队伍成员表
	var _members: Dictionary = _party.get("members", {})
	# 取该成员那一行 没有则用空字典
	var _row: Dictionary = _members.get(_id, {}) if _members.get(_id) is Dictionary else {}
	_row["ai"] = _mode
	if not _row.has("cell"):
		# 当前英雄格 用于给成员补格
		var _hero := HeroCellValue()
		_row["cell"] = [_hero.x, _hero.y]
	_members[_id] = _row
	_party["members"] = _members
	state[MODEL.WKEY_PARTY] = _party
	EmitStateChanged(["party"])
	return Ok({"ai": _mode})


# 分离队员走一格上报 视图控制器负责推进 落格只在这里校验界内
func CmdMemberStep(cmd: Dictionary) -> Dictionary:
	# 上报的队员 id
	var _id := str(cmd.get("heroId", ""))
	# 上报的目标格
	var _cell := CellOf(cmd.get("cell", null))
	if _id.is_empty() or _cell.is_empty():
		return Fail(MODEL.ERR_BAD_COMMAND)
	# 目标格转成向量
	var _at := Vector2i(int(_cell[0]), int(_cell[1]))
	if not LOGIC.InBounds(_at, MapW, MapH):
		return Fail(MODEL.ERR_OUT_OF_RANGE)
	# 取队伍状态字典
	var _party: Dictionary = DictAt(MODEL.WKEY_PARTY)
	# 取队伍成员表
	var _members: Dictionary = _party.get("members", {})
	# 取该成员那一行
	var _row: Dictionary = _members.get(_id, {}) if _members.get(_id) is Dictionary else {}
	# 是否与原来同格
	var _same := CellEqual(_row.get("cell", null), [_at.x, _at.y])
	_row["cell"] = [_at.x, _at.y]
	if not _row.has("ai"):
		_row["ai"] = "hold"
	_members[_id] = _row
	_party["members"] = _members
	state[MODEL.WKEY_PARTY] = _party
	# 格子没变就不广播移动事件
	if _same:
		return Ok({})
	EventsOut.emit([{"kind": MODEL.WEVT_MEMBER_MOVED, "heroId": _id,
		"cell": [_at.x, _at.y]}])
	return Ok({})


# 查询移动范围命令 起点格必填且要在图内
func CmdQueryMoveRange(cmd: Dictionary) -> Dictionary:
	# 从命令里解析起点格
	var _cell := CellOf(cmd.get("start", cmd.get("cell", null)))
	if _cell.is_empty():
		return Fail(MODEL.ERR_BAD_COMMAND)
	# 起点转成向量
	var _start := Vector2i(int(_cell[0]), int(_cell[1]))
	if not LOGIC.InBounds(_start, MapW, MapH):
		return Fail(MODEL.ERR_OUT_OF_RANGE)
	return Ok(QueryMoveRange(_start))


# 查询两点间路径命令 返回坐标数组
func CmdQueryPath(cmd: Dictionary) -> Dictionary:
	# 解析起点格
	var _from := CellAny(cmd.get("from", null))
	# 解析终点格
	var _to := CellAny(cmd.get("to", null))
	if _from.x < 0 or _to.x < 0:
		return Fail(MODEL.ERR_BAD_COMMAND)
	if not LOGIC.InBounds(_from, MapW, MapH) or not LOGIC.InBounds(_to, MapW, MapH):
		return Fail(MODEL.ERR_OUT_OF_RANGE)
	# 按预算查询完整路径
	var _path := QueryPath(_from, _to, int(cmd.get("budget", -1)))
	return Ok({"path": CellsWire(_path)})


# 英雄起步 写入路径并广播英雄路径开始事件
func BeginHeroPath(path: Array, turn: bool, fallback := false) -> Dictionary:
	# 路径转成线格式数组
	var _wire := CellsWire(path)
	# 取英雄状态字典
	var _hero: Dictionary = DictAt(PROTOCOL.STATE_HERO)
	_hero["path"] = _wire
	_hero["pathI"] = 0
	_hero["stepT"] = 0.0
	state[PROTOCOL.STATE_HERO] = _hero
	BumpRev()
	EmitStateChanged(["hero"])
	# 广播英雄迈步事件 附带是否转向与是否回退
	EventsOut.emit([{"kind": MODEL.WEVT_HERO_PATH_STARTED, "path": _wire,
		"turn": turn, "fallback": fallback}])
	return {"path": _wire, "target": _wire[_wire.size() - 1], "turn": turn,
		"fallback": fallback}


# 分帧寻路收尾 拿到有效路径就起步 否则广播受阻事件提示走不过去
func FinishWindowSearch(state: Dictionary) -> Dictionary:
	# 从搜索结果取出路径
	var _path := LOGIC.WindowSearchPath(state)
	# 当前英雄所在格
	var _hero := HeroCellValue()
	if _path.size() < 2 or (_path[0] as Vector2i) != _hero:
		EventsOut.emit([{"kind": MODEL.WEVT_HERO_BLOCKED, "cell": CellWire(_hero)}])
		return {"pending": false, "blocked": true}
	# 寻路目标格
	var _atCell: Vector2i = state.get("at", _hero)
	# 需要补踩的怪格 没有则为负一
	var _enterCell: Vector2i = state.get("enter", Vector2i(-1, -1))
	return BeginHeroPath(WithEnterStep(_path, _atCell, _enterCell),
		true, bool(state.get("fallback", false)))


# 取指定格上的怪物 id 没有怪物时返回空串
func MonsterIdAt(cell: Vector2i) -> String:
	# 取该格上的怪物物件
	var _obj := MonsterObjAt(cell)
	if _obj.is_empty():
		return ""
	return str(_obj.get("id", ""))


# 取指定格上的怪物物件 不是怪物时返回空字典
func MonsterObjAt(cell: Vector2i) -> Dictionary:
	if store == null:
		return {}
	# 从仓库取该格物件
	var _obj: Dictionary = store.At(cell)
	if _obj.is_empty() or str(_obj.get("type", "")) != "monster":
		return {}
	return _obj


# 地形可走判定 越界或网格未就绪都算不可走
func CellWalkable(cell: Vector2i) -> bool:
	if not LOGIC.InBounds(cell, MapW, MapH) or grid == null or not gridReady:
		return false
	if not grid.is_point_solid(cell):
		return true
	return not MonsterObjAt(cell).is_empty()


# 该格是否实心不可走 网格未就绪时查静态阻挡表
func IsSolid(cell: Vector2i) -> bool:
	if grid != null and gridReady:
		return grid.is_point_solid(cell)
	return blocked.has(CellKey(cell.x, cell.y))


# 记下待触发的遭遇怪 id 并同步到状态
func SetPendingEncounter(id: String) -> void:
	PendingEncounterId = id
	# 取遭遇状态子数据。
	var _encounter: Dictionary = DictAt(MODEL.WKEY_ENCOUNTER)
	_encounter["pendingMonsterId"] = id
	state[MODEL.WKEY_ENCOUNTER] = _encounter


# 落地结算 只有身旁八格里就是记下的那只怪才算命中并返回其 id
func TakeEncounterResult(cell: Vector2i) -> String:
	# 记下待结算的怪 id
	var _wanted := PendingEncounterId
	SetPendingEncounter("")
	if _wanted.is_empty():
		return ""
	# 遍历八方向邻格
	for _rawOff in AROUND_NEIGHBORS:
		# 邻格偏移转成向量
		var _offset: Vector2i = _rawOff
		# 查邻格上的怪物
		var _monster := MonsterObjAt(cell + _offset)
		if not _monster.is_empty() and str(_monster.get("id", "")) == _wanted:
			return _wanted
	return ""


# 单格转成两元素数组的线格式
func CellWire(cell: Vector2i) -> Array:
	return [cell.x, cell.y]


# 格子数组逐项转成两元素数组的线格式
func CellsWire(cells: Array) -> Array:
	# 输出用的线格式数组
	var _out: Array = []
	# 逐个处理输入格子
	for _raw in cells:
		if _raw is Vector2i:
			# 取出当前格子向量
			var _cell: Vector2i = _raw
			_out.append([_cell.x, _cell.y])
	return _out


# 解析寻路窗口参数 兼容 Rect2i 字典和四元素数组
func RectOf(value: Variant) -> Rect2i:
	if value is Rect2i:
		# 直接传入的矩形
		var _rect: Rect2i = value
		return _rect
	if value is Rect2:
		# 浮点矩形转整数矩形
		var _rectF: Rect2 = value
		return Rect2i(int(_rectF.position.x), int(_rectF.position.y),
			int(_rectF.size.x), int(_rectF.size.y))
	if value is Dictionary:
		# 字典写法 x y w h
		var _dict: Dictionary = value
		return Rect2i(int(_dict.get("x", 0)), int(_dict.get("y", 0)),
			int(_dict.get("w", 0)), int(_dict.get("h", 0)))
	if value is Array:
		# 四元素数组写法
		var _arr: Array = value
		if _arr.size() >= 4:
			return Rect2i(int(_arr[0]), int(_arr[1]), int(_arr[2]), int(_arr[3]))
	return Rect2i()


# ---- 账本端口 天数 拆件 补刷 ----

# 怪物账本取当前天数 优先问端口 没有端口就读时钟状态
func LedgerDayNow() -> int:
	# 读取天数端口
	var _portValue: Variant = ports.get("clockDay", null)
	if _portValue is Callable and (_portValue as Callable).is_valid():
		return maxi(0, int((_portValue as Callable).call()))
	return maxi(0, int(DictAt(PROTOCOL.STATE_CLOCK).get("days", 0)))


# 怪物账本请求拆件 直接走本仿真的拆件入口
func LedgerDespawnNow(cell: Vector2i) -> bool:
	return DespawnObject(cell)


# 补刷落点规则 森林树格上不补怪 树不在仓库里 用树哈希判断
func LedgerSpawnNow(cell: Vector2i, data: Dictionary) -> bool:
	if LOGIC.ForestTreeHash(worldMap, cell) >= 0:
		return false
	return SpawnObject(&"monster", cell, data)


# 取当前英雄格 优先读状态 没有则问端口
func HeroCellNow() -> Array:
	# 先读状态里的英雄格
	var _stateCell := CellOf(DictAt(PROTOCOL.STATE_HERO).get("cell", null))
	if not _stateCell.is_empty():
		return _stateCell
	# 读取英雄格端口
	var _portValue: Variant = ports.get("heroCell", null)
	if _portValue is Callable and (_portValue as Callable).is_valid():
		return CellOf((_portValue as Callable).call())
	return _stateCell


# 生成物件命令 校验参数后走唯一生成入口
func CmdSpawn(cmd: Dictionary) -> Dictionary:
	# 生成的物件类型
	var _objectKind := str(cmd.get("objectKind", cmd.get("spawnKind", "")))
	if _objectKind.is_empty():
		return Fail(MODEL.ERR_BAD_COMMAND)
	# 生成位置格
	var _cell := CellOf(cmd.get("cell", null))
	if _cell.is_empty():
		return Fail(MODEL.ERR_BAD_COMMAND)
	# 附加数据字段
	var _dataValue: Variant = cmd.get("data", {})
	# 规范化后的附加数据
	var _data: Dictionary = {}
	if _dataValue is Dictionary:
		_data = _dataValue
	# 生成位置转成向量
	var _at := Vector2i(int(_cell[0]), int(_cell[1]))
	if not SpawnObject(StringName(_objectKind), _at, _data):
		return Fail(MODEL.ERR_BLOCKED)
	# 生成后从仓库读回的物件
	var _spawned: Dictionary = {}
	if store != null:
		_spawned = store.At(_at)
	return Ok({"id": str(_spawned.get("id", ""))})


# 拆除物件命令 目标格没有可拆物件时报错
func CmdDespawn(cmd: Dictionary) -> Dictionary:
	# 要拆除的格
	var _cell := CellOf(cmd.get("cell", null))
	if _cell.is_empty():
		return Fail(MODEL.ERR_BAD_COMMAND)
	if not DespawnObject(Vector2i(int(_cell[0]), int(_cell[1]))):
		return Fail(MODEL.ERR_NO_TARGET)
	return Ok({})


# 移动类命令的公共闸门 战斗中让位 非当前控制角色拒绝 雷击定身期间不受理
func MovementGate(cmd: Dictionary) -> String:
	if bool(DictAt(MODEL.WKEY_FLAGS).get("battleActive", false)):
		return MODEL.ERR_BATTLE_BUSY
	# 当前控制角色 id
	var _controlled := str(DictAt(MODEL.WKEY_PARTY).get("controlledId", HERO_ID))
	if cmd.has("heroId") and str(cmd.get("heroId", "")) != _controlled:
		return MODEL.ERR_NOT_OWNER
	if int(DictAt(PROTOCOL.STATE_HERO).get("stunUntilMinute", 0)) > 0:
		return MODEL.ERR_BUSY
	return ""


# ---- 状态骨架与校验 ----

# 从配置里整理出规则字段表
func RulesOf(config: Dictionary) -> Dictionary:
	return {
		"heroSpeedPx": float(config.get("heroSpeedPx", 300.0)),
		"revealEvery": int(config.get("revealEvery", 3)),
		"revealRadius": int(roundf(float(config.get("revealRadius", 0.0)))),
		"npcWalkScale": float(config.get("npcWalkScale", 0.35)),
		"monsterBattleRounds": int(config.get("monsterBattleRounds", 0)),
		# 敌方成长与经验开关
		"growthEnabled": bool(config.get("growthEnabled", true)),
		"enemyExpEnabled": bool(config.get("enemyExpEnabled", true)),
		"tuning": DupValue(config.get("tuning", {})),
		"aiSettings": DupValue(config.get("aiSettings", {})),
		# 昼夜时长配置
		"dayMinutes": float(config.get("dayMinutes", 0.0)),
		"nightMinutes": float(config.get("nightMinutes", 0.0)),
	}


# 把地图数据整理成统一结构 按引用持有不复制 输出状态时才深拷贝
func NormalizedMap(raw: Dictionary) -> Dictionary:
	return {
		"w": int(raw.get("w", raw.get("width", 0))),
		"h": int(raw.get("h", raw.get("height", 0))),
		"tiles": raw.get("tiles", ""),
		"starts": raw.get("starts", []),
		"objects": raw.get("objects", []),
		"solid": raw.get("solid", []),
	}


# 构造默认时钟状态
func DefaultClock(dayMinutes: float, nightMinutes: float, running: bool) -> Dictionary:
	return {
		"seconds": 0.0, "days": 0,
		"dayMinutes": dayMinutes, "nightMinutes": nightMinutes,
		"running": running, "battlePaused": false, "initialized": false,
	}


# 构造默认英雄状态
func DefaultHero(cell: Array) -> Dictionary:
	return {
		"id": HERO_ID, "cell": cell, "facing": -1, "stunUntilMinute": 0,
		"path": [], "pathI": 0, "stepT": 0.0,
	}


# 构造默认标记位状态
func DefaultFlags() -> Dictionary:
	return {"battleActive": false, "gridRev": 0}


# 旧存档或远程进房缺少字段时补齐骨架 不覆盖已有值
func EnsureSkeleton() -> void:
	if not state.has(MODEL.WKEY_V):
		state[MODEL.WKEY_V] = MODEL.STATE_VERSION
	if not state.has(MODEL.WKEY_RUN):
		# 运行信息缺失时补默认运行段
		state[MODEL.WKEY_RUN] = {"id": "runLocal", "seed": 0, "authority": PROTOCOL.AUTH_LOCAL}
	if not state.has(MODEL.WKEY_CONFIG):
		state[MODEL.WKEY_CONFIG] = RulesOf({})
	if not state.has(MODEL.WKEY_MAP):
		state[MODEL.WKEY_MAP] = NormalizedMap({})
	else:
		# 取地图状态字典
		var _map: Dictionary = DictAt(MODEL.WKEY_MAP)
		if not _map.has("w"):
			_map["w"] = int(_map.get("width", 0))
		if not _map.has("h"):
			_map["h"] = int(_map.get("height", 0))
		# 补齐地图缺失字段
		if not _map.has("tiles"):
			_map["tiles"] = ""
		if not _map.has("starts"):
			_map["starts"] = []
		if not _map.has("objects"):
			_map["objects"] = []
		if not _map.has("solid"):
			_map["solid"] = []
		state[MODEL.WKEY_MAP] = _map
	# 时钟状态缺失时补默认时钟
	if not state.has(PROTOCOL.STATE_CLOCK):
		state[PROTOCOL.STATE_CLOCK] = DefaultClock(0, 0, true)
	if not state.has(PROTOCOL.STATE_HERO):
		state[PROTOCOL.STATE_HERO] = DefaultHero([0, 0])
	if not state.has(MODEL.WKEY_PARTY):
		state[MODEL.WKEY_PARTY] = {"controlledId": HERO_ID, "members": {}}
	# 队伍与物件等结构缺失时补默认值
	if not state.has(PROTOCOL.STATE_OBJECTS):
		state[PROTOCOL.STATE_OBJECTS] = []
	if not state.has(MODEL.WKEY_NPCS):
		state[MODEL.WKEY_NPCS] = {}
	if not state.has(MODEL.WKEY_MONSTERS):
		state[MODEL.WKEY_MONSTERS] = {}
	# 迷雾状态缺失时补空迷雾
	if not state.has(PROTOCOL.STATE_FOG):
		state[PROTOCOL.STATE_FOG] = {"w": 0, "h": 0, "bits": ""}
	if not state.has(MODEL.WKEY_RESOURCES):
		state[MODEL.WKEY_RESOURCES] = {"treesRemoved": [], "debris": [], "scorched": []}
	if not state.has(MODEL.WKEY_WEATHER):
		state[MODEL.WKEY_WEATHER] = {"entries": []}
	if not state.has(MODEL.WKEY_DISASTERS):
		state[MODEL.WKEY_DISASTERS] = []
	# 世界事件状态缺失时补空排班
	if not state.has(MODEL.WKEY_WORLD_EVENTS):
		state[MODEL.WKEY_WORLD_EVENTS] = {
			"nowHour": 0.0, "timelineIndex": 0, "cycleBase": 0,
			"periods": [], "weatherPeriods": [], "weatherSets": [],
		}
	# 遭遇与标记位默认值
	if not state.has(MODEL.WKEY_ENCOUNTER):
		state[MODEL.WKEY_ENCOUNTER] = {"pendingMonsterId": ""}
	if not state.has(MODEL.WKEY_FLAGS):
		state[MODEL.WKEY_FLAGS] = DefaultFlags()
	# 制造能力缺失时补空列表
	if not state.has(MODEL.WKEY_CRAFT_CAPABILITIES):
		state[MODEL.WKEY_CRAFT_CAPABILITIES] = []


# 按地图里的静态阻挡格重建阻挡表
func RebuildBlocked() -> void:
	blocked.clear()
	# 读静态阻挡数组
	var _solidValue: Variant = DictAt(MODEL.WKEY_MAP).get("solid", [])
	if not (_solidValue is Array):
		return
	# 类型确认后的阻挡数组
	var _solid: Array = _solidValue
	# 逐个处理阻挡项
	for _raw in _solid:
		# 解析阻挡格坐标
		var _cell := CellOf(_raw)
		if _cell.is_empty():
			continue
		blocked[CellKey(int(_cell[0]), int(_cell[1]))] = true


# 取地图的默认出生格 没配时退回原点
func StartCell(mapState: Dictionary) -> Array:
	# 读地图的进场点列表
	var _starts: Variant = mapState.get("starts", [])
	if not (_starts is Array) or (_starts as Array).is_empty():
		return [0, 0]
	# 取第一个进场点
	var _first: Variant = (_starts as Array)[0]
	# 先尝试直接解析成格子
	var _cell := CellOf(_first)
	if not _cell.is_empty():
		return _cell
	if _first is Dictionary:
		# 再尝试读字典里的 hero 字段
		var _hero := CellOf((_first as Dictionary).get("hero", null))
		if not _hero.is_empty():
			return _hero
	return [0, 0]


# 校验目标格 越界返回越界错误 撞阻挡返回受阻错误
func CellError(cell: Array) -> String:
	# 取地图状态字典
	var _map: Dictionary = DictAt(MODEL.WKEY_MAP)
	# 地图宽度
	var _width := int(_map.get("w", 0))
	# 地图高度
	var _height := int(_map.get("h", 0))
	# 目标格列号
	var _x := int(cell[0])
	# 目标格行号
	var _y := int(cell[1])
	if _width > 0 and _height > 0:
		if _x < 0 or _y < 0 or _x >= _width or _y >= _height:
			return MODEL.ERR_OUT_OF_RANGE
	if blocked.has(CellKey(_x, _y)):
		return MODEL.ERR_BLOCKED
	return ""


# 最早的直线占位路径 先横后竖推进 不包含起点
func LinePath(fromValue: Variant, target: Array) -> Array:
	# 起点解析成格子
	var _from := CellOf(fromValue)
	if _from.is_empty():
		return []
	# 当前列号
	var _x := int(_from[0])
	# 当前行号
	var _y := int(_from[1])
	# 目标列号
	var _tx := int(target[0])
	# 目标行号
	var _ty := int(target[1])
	# 逐步累积的路径
	var _path: Array = []
	while _x != _tx:
		_x += 1 if _tx > _x else -1
		_path.append([_x, _y])
	while _y != _ty:
		_y += 1 if _ty > _y else -1
		_path.append([_x, _y])
	return _path


# 解析格子输入 兼容 Vector2i 数组和字典三种写法
func CellOf(value: Variant) -> Array:
	if value is Vector2i:
		# Vector2i 直接取行列
		var _asVector: Vector2i = value
		return [_asVector.x, _asVector.y]
	if value is Array:
		# 数组写法取前两项
		var _arr: Array = value
		if _arr.size() >= 2 and IsNumber(_arr[0]) and IsNumber(_arr[1]):
			return [int(_arr[0]), int(_arr[1])]
		return []
	if value is Dictionary:
		# 字典写法读 x 和 y
		var _dict: Dictionary = value
		if IsNumber(_dict.get("x", null)) and IsNumber(_dict.get("y", null)):
			return [int(_dict.get("x", 0)), int(_dict.get("y", 0))]
	return []


# 取英雄格并转成 Vector2i 给内部算法用
func HeroVec() -> Vector2i:
	return HeroCellValue()


# 解析存档里各种写法的格子 兼容 Vector2i 数组 字典和带括号字符串
func CellAny(value: Variant) -> Vector2i:
	if value is String:
		# 去掉首尾空白后的文本
		var _text := (value as String).strip_edges()
		if _text.begins_with("(") and _text.ends_with(")"):
			# 拆括号内逗号分隔的两段
			var _parts := _text.substr(1, _text.length() - 2).split(",", false)
			if _parts.size() >= 2 and _parts[0].strip_edges().is_valid_int() \
					and _parts[1].strip_edges().is_valid_int():
				return Vector2i(int(_parts[0].strip_edges()), int(_parts[1].strip_edges()))
		return Vector2i(-1, -1)
	# 其他类型走通用格子解析
	var _cell := CellOf(value)
	if _cell.is_empty():
		return Vector2i(-1, -1)
	return Vector2i(int(_cell[0]), int(_cell[1]))


# 判断变量里的格子是否与给定两元素数组相同
func CellEqual(a: Variant, b: Array) -> bool:
	if b.size() < 2:
		return false
	# 解析左值格子
	var _cell := CellOf(a)
	return not _cell.is_empty() and int(_cell[0]) == int(b[0]) and int(_cell[1]) == int(b[1])


# 把行列坐标拼成字符串键
func CellKey(x: int, y: int) -> String:
	return "%d,%d" % [x, y]


# ---- 随机流，版本号，返回结构 ----

# 初始化各条随机数流 按种子偏移派生 端口可覆盖某个流的种子
func SeedRngs(runSeed: int) -> void:
	# 读取随机种子覆盖表
	var _overridesValue: Variant = ports.get("rngSeeds", {})
	# 类型确认后的覆盖字典
	var _overrides: Dictionary = {}
	if _overridesValue is Dictionary:
		_overrides = _overridesValue
	rngStreams.clear()
	# 遍历所有随机流名
	for _stream in MODEL.RNG_STREAMS:
		# 新建一条随机数流
		var _rng := RandomNumberGenerator.new()
		_rng.seed = DeriveSeed(runSeed, str(_stream))
		# 该流被覆盖的种子
		var _overrideValue := int(_overrides.get(_stream, 0))
		if _overrideValue != 0:
			_rng.seed = _overrideValue
		rngStreams[str(_stream)] = _rng


# 从状态里恢复各条随机数流 没存状态时按种子重新派生
func RestoreRngs() -> void:
	# 取存档里的随机流状态表
	var _states: Dictionary = DictAt(MODEL.WKEY_RNG)
	# 取运行种子
	var _runSeed := int(DictAt(MODEL.WKEY_RUN).get("seed", 0))
	rngStreams.clear()
	# 遍历所有随机流名
	for _stream in MODEL.RNG_STREAMS:
		# 新建一条随机数流
		var _rng := RandomNumberGenerator.new()
		# 该流存档状态值
		var _stateValue: Variant = _states.get(_stream, null)
		if IsNumber(_stateValue):
			_rng.state = int(_stateValue)
		else:
			_rng.seed = DeriveSeed(_runSeed, str(_stream))
		rngStreams[str(_stream)] = _rng


# 导出各条随机数流当前状态 给存档快照用
func RngStates() -> Dictionary:
	# 导出的状态表
	var _out := {}
	# 遍历所有随机流名
	for _stream in MODEL.RNG_STREAMS:
		# 取已存在的随机流
		var _rng: Variant = rngStreams.get(_stream, null)
		if _rng == null:
			_out[str(_stream)] = 0
		else:
			_out[str(_stream)] = int((_rng as RandomNumberGenerator).state)
	return _out


# 由运行种子和流名算出该流的种子
func DeriveSeed(runSeed: int, stream: String) -> int:
	return runSeed + int(MODEL.RNG_SEED_OFFSETS.get(stream, 0))


# 取当前网格版本号。
func GridRev() -> int:
	return int(DictAt(MODEL.WKEY_FLAGS).get("gridRev", 0))


# 网格版本号加一并写回状态，返回新值。
func BumpRev() -> int:
	# 取标记位状态字典
	var _flags: Dictionary = DictAt(MODEL.WKEY_FLAGS)
	# 版本号加一。
	var _rev := int(_flags.get("gridRev", 0)) + 1
	_flags["gridRev"] = _rev
	state[MODEL.WKEY_FLAGS] = _flags
	return _rev


# 广播状态变化，带上版本号和变化的键。
func EmitStateChanged(keys: Array) -> void:
	StateChanged.emit({"rev": GridRev(), "keys": keys})


# 构造成功返回结构
func Ok(data: Dictionary = {}) -> Dictionary:
	return {"ok": true, "error": "", "code": 0, "data": data, "rev": GridRev()}


# 构造失败返回结构 错误码由错误名映射得到
func Fail(err: String) -> Dictionary:
	return {"ok": false, "error": err, "code": MODEL.CodeOf(err), "data": {}, "rev": GridRev()}


# ---- 小工具 ----

# 按顶层键读状态里的字典 类型不对时返回空字典
func DictAt(key: String) -> Dictionary:
	# 按钥匙取状态值
	var _value: Variant = state.get(key, {})
	if _value is Dictionary:
		return _value as Dictionary
	return {}


# 深拷贝字典或数组 其他类型原样返回
func DupValue(value: Variant) -> Variant:
	if value is Dictionary:
		return (value as Dictionary).duplicate(true)
	if value is Array:
		return (value as Array).duplicate(true)
	return value


# 判断值是否为数字 整数或浮点都算
func IsNumber(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT
