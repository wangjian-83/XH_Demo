extends Node

# 怪物桥,WorldView 模块化第 9 块,负责怪物执行器门面,活跃窗同步,挪格与目标选择.

@warning_ignore("shadowed_global_identifier")
# 预加载冒险模型定义脚本,取道具高度等静态表.
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
@warning_ignore("shadowed_global_identifier")
# 预加载世界逻辑脚本,提供格子坐标换算与寻路辅助.
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
# 预加载事件话题表,用于派发怪物视野进入与离开事件.
const TOPICS := preload("res://Assets/Scripts/Core/events/Topics.gd")
# 等距格子宽度的像素值.
const TILE_W := 176.0
# 等距格子高度的像素值.
const TILE_H := 88.0
# 单个格子的像素尺寸向量.
const TILE := Vector2(TILE_W, TILE_H)
# 默认镜头缩放倍率.
const CAMERA_ZOOM := 0.50
# 镜头允许的最小缩放倍率.
const CAMERA_ZOOM_MIN := 0.30
# 镜头允许的最大缩放倍率.
const CAMERA_ZOOM_MAX := 0.90
# 每次缩放镜头的倍率步进.
const CAMERA_ZOOM_STEP := 1.10
# 视图裁剪时额外保留的边距格数.
const VIEW_MARGIN := 8
# 对象池节点空闲回收的存活秒数.
const POOL_TTL := 300.0
# 单位单次移动允许的最大格数.
const MOVE_RANGE := 10
# 浅水地块允许的最大连续格数.
const SHALLOW_WATER_MAX_CELLS := 4
# 世界逻辑每次节拍推进的秒数.
const WORLD_LOGIC_SECONDS := 1.0
# 雷击造成的眩晕持续游戏分钟数.
const LIGHTNING_STUN_GAME_MINUTES := 5
# 雷击眩晕影响的范围半径格数.
const LIGHTNING_STUN_RADIUS := 1
# 规划路径时窗口外扩的边距格数.
const PATH_WINDOW_MARGIN := 5
# 单帧路径计算允许的微秒预算.
const PATH_STEP_BUDGET_US := 3500
# 同步路径阶段允许的微秒预算.
const PATH_SYNC_BUDGET_US := 4000
# 加载流程单个时间片的微秒预算.
const LOAD_SLICE_US := 8000
# 加载预算中分配给地图生成的比例.
const LOAD_MAP_SHARE := 0.78
# 英雄描边光晕的外扩边距.
const HERO_GLOW_MARGIN := 6.0
# 英雄描边光晕的线宽.
const HERO_GLOW_WIDTH := 3.0
# 英雄透视显示时使用的绘制层级.
const HERO_XRAY_Z := 4096
# NPC 描边光晕的默认颜色.
const NPC_GLOW_COLOR := Color(1.0, 0.82, 0.28, 1.0)
# NPC 遮挡检测的刷新间隔秒数.
const NPC_OCCLUSION_INTERVAL := 0.1
# 地图索引配置路径.
const MAP_INDEX := ConstDefine.MAP_INDEX_PATH
# 预加载怪物世界适配脚本.
const MONSTER_WORLD := preload("res://Assets/Scripts/Adventure/MonsterWorld.gd")
# 预加载怪物调度器脚本.
const MONSTER_SCHEDULER := preload("res://Assets/Scripts/Adventure/MonsterScheduler.gd")
# 关系库门面, 给怪物/精英的 ctx 喂关系值（与 NPC 同一份）
const RELATION_MGR := preload("res://Assets/Scripts/AI/libraries/relation/RelationMgr.gd")
# 预加载采集点判定提供者脚本.
const GATHER_PROVIDER := preload("res://Assets/Scripts/Adventure/interactions/GatherProvider.gd")
@warning_ignore("shadowed_global_identifier")
# 世界界面场景路径.
const WORLD_HUD_SCENE := "res://Assets/Resources/UI/World/WorldHud.tscn"
# 世界加载界面场景路径.
const WORLD_LOADING_SCENE := "res://Assets/Resources/UI/World/WorldLoading.tscn"
# 采集加载界面场景路径.
const GATHER_LOADING_SCENE := "res://Assets/Resources/UI/World/GatherLoading.tscn"
# 战斗视图的界面宿主标识.
const VIEW_BATTLE := &"battle"
# 跟随单位允许偏离的最大格数.
const FOLLOW_LEASH := 1
# 跟随单位重新寻路的间隔秒数.
const FOLLOW_REPATH_SECONDS := 0.25
# 场景道具的高度映射表.
const PROP_HEIGHTS := ADVENTURE_MODEL_DEFINE.PROP_HEIGHTS
# 英雄占位尺寸的像素向量.
const HERO_SIZE := Vector2(150, 176)
# 英雄美术资源的缩放比例.
const HERO_ART_SCALE := 0.8
# 英雄骨架资源的相对目录.
const HERO_RIG_DIR := "art/units/rig/"
# 英雄贴图胯部位置的纵向坐标比例.
const HERO_HIP_UV_Y := 0.62
# 英雄每秒移动的像素速度.
const HERO_SPEED_PX := 300.0
# NPC 行走速度相对英雄的缩放比例.
const NPC_WALK_SPEED_SCALE := 0.35
# 怪物 AI 状态同步间隔秒数.
const MONSTER_AI_SYNC_SECONDS := 0.5
# NPC 恢复 AI 控制前的缓冲时间.
const NPC_AI_RESUME_BUFFER := 5.0
# AI 设置配置文件路径.
const AI_SETTINGS_PATH := "res://Assets/Config/data/aiSettings.json"
# AI 远近细节分档的默认开关.
const AI_LOD_ENABLED_DEFAULT := true
# AI 近档位的默认思考间隔.
const AI_LOD_NEAR_INTERVAL_DEFAULT := 0.0
# 怪物 AI 每帧思考的毫秒预算.
const AI_MONSTER_THINK_BUDGET_MS := 2.0
# 怪物寻路单次允许展开的节点数预算.
const AI_MONSTER_PATH_NODE_BUDGET := 150
# AI 远档位的默认思考间隔.
const AI_LOD_FAR_INTERVAL_DEFAULT := 1.0
# AI 档位切换的默认滞回次数.
const AI_LOD_HYSTERESIS_DEFAULT := 2
# AI 感知玩家位置的默认半径格数.
const AI_PERCEIVE_RADIUS_DEFAULT := 8
# AI 对话事件的默认存活秒数.
const AI_DIALOGUE_EVENT_TTL_DEFAULT := 5.0
# 愤怒情绪对移动速度的默认修正值.
const AI_MOD_ANGER_SPEED_DEFAULT := 0.5
# 恐惧情绪对移动速度的默认修正值.
const AI_MOD_FEAR_SPEED_DEFAULT := -0.2
# 愤怒情绪扩散的默认半径.
const AI_MOD_ANGER_RADIUS_DEFAULT := 1.0
# 触摸与鼠标输入切换的宽限毫秒数.
const TOUCH_MOUSE_GRACE_MS := 350
# 自由行走动画每步的像素位移.
const FREE_WALK_STEP_PX := 98.0
# 英雄行走时腿部摆动的角度.
const HERO_LEG_SWING_DEG := 6.0
# 英雄行走时腿部抬起的像素高度.
const HERO_LEG_LIFT := 2.0
# 英雄行走时身体上下起伏的像素幅度.
const HERO_BODY_BOB := 1.0
# 单位悬停高亮使用的叠加色调.
const HOVER_TINT := Color(1.24, 1.21, 1.13, 1.0)
# 到达事件判定的宽限毫秒数.
const ARRIVAL_EVENT_GRACE_MS := 500
# 虚拟摇杆开始拖动的像素阈值.
const STICK_DRAG_THRESHOLD := 18.0
# 默认的地图揭示步进格数.
const DEFAULT_REVEAL_STEP := 3
# 出生点被占用时向外偏移的环形半径.
const SPAWN_SHIFT_RING := 8



# 窄宿主字典,只认组合根传入的读写回调,依赖对象与动作,不持有整个 WorldView.
var host: Dictionary = {}
# 组合根提供的依赖对象获取表.
var refs: Dictionary = {}
# NPC 模块引用.
var npcMod:
	get: return Ref("npc")
# 战斗模块引用.
var battleMod:
	get: return Ref("battle")
# 装载器模块引用.
var loaderMod:
	get: return Ref("loader")
# 模拟模块引用.
var simMod:
	get: return Ref("sim")
# 物件流式模块引用.
var objectStreamMod:
	get: return Ref("objectStream")
# 物件仓库模块引用.
var objectStoreMod:
	get: return Ref("objectStore")
# 交互模块引用.
var interactionMod:
	get: return Ref("interaction")
# 回调,查询指定格子的单位是否处于眩晕.
var fnIsStunned := Callable()
# 回调,查询指定格子是否正在下雨.
var fnCellInRain := Callable()
# 回调,按格子与上一拍档位查询 AI 视图档位.
var fnAiViewTier := Callable()


# 注入宿主字典并取出 refs 与三个回调.
func Setup(host: Dictionary) -> void:
	self.host = host
	refs = self.host.get("refs", {})
	fnIsStunned = self.host.get("fnIsStunned", Callable())
	fnCellInRain = self.host.get("fnCellInRain", Callable())
	fnAiViewTier = self.host.get("fnAiViewTier", Callable())


# 按名字取出依赖对象,支持取值函数形式.
func Ref(name: String) -> Variant:
	# 取出依赖项,可能是值也可能是取值回调.
	var _cb: Variant = refs.get(name)
	return _cb.call() if _cb is Callable and (_cb as Callable).is_valid() else _cb


# 按名字调用宿主回调,无效时返回空.
func Call(name: String) -> Variant:
	# 从宿主字典取出回调.
	var _cb: Variant = host.get(name)
	return _cb.call() if _cb is Callable and (_cb as Callable).is_valid() else null


# 按名字带一个参数调用宿主回调,无效时返回空.
func CallArg(name: String, arg: Variant) -> Variant:
	# 从宿主字典取出单参数回调.
	var _cb: Variant = host.get(name)
	return _cb.call(arg) if _cb is Callable and (_cb as Callable).is_valid() else null


# 按名字带参数数组调用宿主回调,无效时返回兜底值.
func Callv(name: String, args: Array, fallback: Variant = null) -> Variant:
	# 从宿主字典取出多参数回调.
	var _cb: Variant = host.get(name)
	return _cb.callv(args) if _cb is Callable and (_cb as Callable).is_valid() else fallback


# 通过宿主读写 AI 物品缓存.
var AiItemsCache:
	get:
		return Call("get__ai_items_cache")
	set(value):
		CallArg("set__ai_items_cache", value)


# 通过宿主读写 AI 任务缓存.
var AiQuestsCache:
	get:
		return Call("get__ai_quests_cache")
	set(value):
		CallArg("set__ai_quests_cache", value)


# 通过宿主读写战斗是否激活.
var BattleActive:
	get:
		return Call("get__battle_active")
	set(value):
		CallArg("set__battle_active", value)


# 通过宿主读写世界时钟.
var clock:
	get:
		return Call("get__clock")
	set(value):
		CallArg("set__clock", value)


# 通过宿主读写网格对象.
var grid:
	get:
		return Call("get__grid")
	set(value):
		CallArg("set__grid", value)


# 通过宿主读写英雄所在格.
var HeroCell:
	get:
		return Call("get__hero_cell")
	set(value):
		CallArg("set__hero_cell", value)


# 通过宿主读写世界是否加载完成.
var loaded:
	get:
		return Call("get__loaded")
	set(value):
		CallArg("set__loaded", value)


# 通过宿主读写地图高度格数.
var MapH:
	get:
		return Call("get__map_h")
	set(value):
		CallArg("set__map_h", value)


# 通过宿主读写地图宽度格数.
var MapW:
	get:
		return Call("get__map_w")
	set(value):
		CallArg("set__map_w", value)


# 怪物 AI 节拍计时器.
var monsterAiTimer = 0.0


# 怪物执行器字典,按怪物编号索引.
var monsterBrains = {}


# 怪物 AI 调度器实例.
var monsterScheduler = MONSTER_SCHEDULER.new()


# 怪物世界适配对象,装配后供执行器回调使用.
var monsterWorld = null


# 通过宿主读写物件仓库.
var ObjectStore:
	get:
		return Call("get__object_store")
	set(value):
		CallArg("set__object_store", value)


# 通过宿主读写物件流式模块.
var ObjectStream:
	get:
		return Call("get__object_stream")
	set(value):
		CallArg("set__object_stream", value)


# 通过宿主读写村落占用格集合.
var SettlementCells:
	get:
		return Call("get__settlement_cells")
	set(value):
		CallArg("set__settlement_cells", value)


# 通过宿主读写世界模拟对象.
var sim:
	get:
		return Call("get__sim")
	set(value):
		CallArg("set__sim", value)


# 让所有怪重发一遍视野消息,新玩家角色挂上遭遇模块时调用,先清掉怪那边正在看的状态.
func ResetSightWatchers() -> void:
	if sim != null:
		# 模拟在时遍历模拟持有的怪物大脑.
		for _raw in sim.MonsterBrains().values():
			if _raw != null and _raw.has_method("ResetHeroSight"):
				_raw.ResetHeroSight()
		return
	# 否则遍历本模块自己保存的怪物大脑.
	for _raw in monsterBrains.values():
		if _raw != null and _raw.has_method("ResetHeroSight"):
			_raw.ResetHeroSight()


# 收走全部怪物大脑,模拟在时交给模拟统一处置,否则本模块自己拆执行器与调度器.
func DisposeMonsterBrains() -> void:
	if sim != null:
		sim.DisposeMonsterAI()
		return
	# 逐个取出本地怪物大脑.
	for _rawId in monsterBrains.keys():
		# 读出对应大脑实例.
		var _oldBrain = monsterBrains[_rawId]
		if _oldBrain != null:
			_oldBrain.Dispose()
	monsterBrains.clear()
	monsterScheduler.Clear()


# 收尾,退树时收走大脑并断开世界钩子,由组合根按序调用.
func Teardown() -> void:
	DisposeMonsterBrains()
	monsterWorld = null


# 装配怪物 AI,创建怪物世界适配对象并绑定各回调,再交给模拟初始化.
func SetupMonsterAI() -> void:
	DisposeMonsterBrains()
	monsterAiTimer = 0.0
	# 创建怪物世界适配对象.
	var _world = MONSTER_WORLD.new()
	_world.PosOf = func(cell: Vector2i, size: Vector2) -> Vector2:
		return WORLD_LOGIC.ObjectPos(cell, size, "monster", MapH, TILE)
	_world.HeroCell = func() -> Vector2i:
		return HeroCell
	_world.TargetCell = func(obj: Dictionary) -> Vector2i:
		return MonsterTargetCell(obj)
	_world.DailyAi = func(obj: Dictionary) -> String:
		return MonsterDailyAi(obj)
	_world.CellFree = func(cell: Vector2i) -> bool:
		return MonsterCellFree(cell)
	# 怪物寻路走节点预算,取 aiSettings 里的 monsterPathNodeBudget,0 表示不限.
	# 够不着的目标不再展开整张图,执行器按重新寻路节拍重试.
	_world.path = func(_fromCell: Vector2i, _toCell: Vector2i) -> Array:
		return loaderMod.FindPathBudgeted(_fromCell, _toCell,
			int(npcMod.AISettings().get("monsterPathNodeBudget", AI_MONSTER_PATH_NODE_BUDGET)))
	# 绑定 token 查询,按格取怪物池节点.
	_world.TokenAt = func(cell: Vector2i) -> Control:
		return MonsterTokenAt(cell)
	_world.move = func(obj: Dictionary, _oldCell: Vector2i, _newCell: Vector2i) -> bool:
		return MoveMonster(obj, _oldCell, _newCell)
	_world.TargetIsPlayer = func(obj: Dictionary) -> bool:
		return MonsterTargetIsPlayer(obj)
	# 怪物/精英也能看见四类范围、读关系库（与 NPC 共用同一份扫描与关系值）
	_world.NpcScan = func(cell: Vector2i, radius: float) -> Array:
		var _npc = Ref("npc")
		if _npc == null or not _npc.has_method("ScopeScan"):
			return []
		return _npc.ScopeScan(cell, radius)
	_world.RelationValues = func(holder: String, target: String) -> Dictionary:
		return RELATION_MGR.Instance.Values(holder, target)
	# 绑定工作点回调,精英去找采集点旁站位.
	_world.WorkPoint = func(obj: Dictionary) -> Vector2i:
		return MonsterWorkPoint(obj)
	_world.ConsumeResource = func(obj: Dictionary) -> bool:
		return MonsterConsumeResource(obj)
	_world.stunned = func(cell: Vector2i) -> bool:
		return fnIsStunned.call(cell)
	# 绑定步长与战斗激活回调,移动耗时与战斗态都从视图取.
	_world.StepPixels = func(_fromCell: Vector2i, _toCell: Vector2i) -> float:
		return WORLD_LOGIC.StepPixels(_toCell - _fromCell, TILE)
	_world.BattleActive = func() -> bool:
		return BattleActive
	# 时钟两条回调,顶部时钟的小数小时取 0 到 24,以及昼夜判定,执行器没拿到就按正午或白天兜底.
	# 时钟没活时小时回调返回负一作为区间外哨兵,大脑端据此认为没接时钟.
	_world.NowHour = func() -> float:
		if not ClockMgr.IsLive() or clock == null:
			return -1.0
		return float(clock.TimeHours())
	# 绑定昼夜判定回调,时钟没活时按白天处理.
	_world.IsDay = func() -> bool:
		if not ClockMgr.IsLive() or clock == null:
			return true
		return bool(clock.IsDay())
	# 绑定下雨查询,物品缓存与任务缓存回调.
	_world.InRain = func(cell: Vector2i) -> bool:
		return fnCellInRain.call(cell)
	_world.items = func() -> Dictionary:
		return AiItemsCache
	_world.quests = func() -> Dictionary:
		return AiQuestsCache
	# 金币回调,数据模块没装或无接口时按 0 处理,与 NPC 门面同款守卫,执行器经门面取金币.
	_world.gold = func() -> int:
		if not DataMgr.IsLive():
			return 0
		# 取数据模块实例.
		var _data = DataMgr.Instance
		if _data == null or not _data.has_method("GetCurrency"):
			return 0
		return int(_data.GetCurrency("gold"))
	# AI LOD 档位判定,执行器带上上一拍档位进来,滞回规则在视图侧,进用视口矩形离用外扩矩形.
	_world.ViewTier = func(cell: Vector2i, _wasNear: bool) -> int:
		return fnAiViewTier.call(cell, _wasNear)
	_world.SightRadius = func() -> float:
		return float(npcMod.AISettings().get("perceiveRadiusCells", AI_PERCEIVE_RADIUS_DEFAULT))
	_world.SightChanged = func(obj: Dictionary, entered: bool, brain: Variant) -> void:
		if Kernel.Events == null:
			return
		# 默认没有玩家目标编号.
		var _targetId := ""
		# 取队伍模块引用.
		var _team = Ref("team")
		if _team != null:
			_targetId = str(_team.ControlledId)
		Kernel.Events.Dispatch(
			TOPICS.MONSTER_SIGHT_ENTER if entered else TOPICS.MONSTER_SIGHT_EXIT,
			{"id": str(obj.get("id", "")), "object": obj, "brain": brain,
				"targetId": _targetId})
	monsterWorld = _world
	if sim != null:
		# 取 AI 服务实例,服务没启动时为空.
		var _aiService = AIMgr.Instance if AIMgr.IsLive() else null
		sim.SetupMonsterAI(_world, npcMod.AISettings(), _aiService)
		monsterBrains = sim.MonsterBrains()
		monsterScheduler = sim.MonsterScheduler()
		# 读取 AI 设置字典.
		var _settings: Dictionary = npcMod.AISettings()
		print("MONSTER_SCHEDULER active budget=%.1fms path_nodes=%d"
			% [float(_settings.get("monsterThinkBudgetMs", AI_MONSTER_THINK_BUDGET_MS)),
				int(_settings.get("monsterPathNodeBudget", AI_MONSTER_PATH_NODE_BUDGET))])
	monsterAiTimer = 0.0


# 每帧,按节拍同步活跃窗里的执行器,再逐个推进一步.
func TickMonsterAI(delta: float) -> void:
	if not loaded or monsterWorld == null:
		return
	if BattleActive:
		return
	if sim != null:
		sim.TickMonsterAI(delta)


# 活跃窗为英雄所在块前后各一块,即 96 乘 96 格,进窗建执行器,出窗收执行器.
func SyncMonsterBrains() -> void:
	if sim == null:
		return
	sim.SyncMonsterBrains()
	monsterBrains = sim.MonsterBrains()


# 收掉一只怪的执行器,迈到一半的脚收回格心,token 不留在两格之间.
func DropMonsterBrain(id: String) -> void:
	if sim != null:
		sim.DropMonsterBrain(id)
		return
	# 从本地字典取出这只怪的执行器.
	var _brain = monsterBrains.get(id)
	if _brain != null:
		_brain.Dispose()
	monsterBrains.erase(id)


# 怪物日常 AI：按敌人编号查角色数据行的 dailyAi，没配返回空串。
func MonsterDailyAi(obj: Dictionary) -> String:
	# 敌人编号,优先 enemyId,兼容旧物件上的 enemy 字段
	var _enemyId := str(obj.get("enemyId", "")).strip_edges()
	if _enemyId.is_empty():
		_enemyId = str(obj.get("enemy", "")).strip_edges()
	if _enemyId.is_empty() or not DataMgr.IsLive():
		return ""
	var _data = DataMgr.Instance
	if _data == null or not _data.has_method("Enemy"):
		return ""
	var _row: Dictionary = _data.Enemy(_enemyId)
	return str(_row.get("dailyAi", "")).strip_edges()


# 精英怪按队伍类型识别（teamKind=elite），不按行为树名字判断。
func IsEliteMonster(obj: Dictionary) -> bool:
	return str(obj.get("teamKind", "")).strip_edges() == "elite"


# 怪物当前目标,野怪默认玩家.
func MonsterTargetCell(obj: Dictionary) -> Vector2i:
	# 读取目标类型并去掉首尾空白.
	var _kind := str(obj.get("targetKind", "")).strip_edges()
	if _kind.is_empty() and IsEliteMonster(obj):
		# 精英按交战规则挑选目标.
		var _pick := EliteTarget(obj)
		return _pick.get("cell", Vector2i(-1, -1))
	if _kind == "nearestEnemy":
		# 取怪物要打的队伍编号.
		var _teamId := MonsterTargetTeam(obj)
		# 取模拟里的队伍账本.
		var _ledger = sim.TeamLedger() if sim != null else null
		if _ledger != null and not _teamId.is_empty():
			return _ledger.LeaderCell(_teamId)
		return Vector2i(-1, -1)
	if _kind == "object":
		# 按编号找目标物件.
		var _targetObj := MonsterTargetObject(obj)
		if not _targetObj.is_empty():
			return Vector2i(int(_targetObj.get("x", -1)), int(_targetObj.get("y", -1)))
	return HeroCell


# 怪物目标队伍,按目标类型返回敌对队伍编号.
func MonsterTargetTeam(obj: Dictionary) -> String:
	# 取模拟里的队伍账本.
	var _ledger = sim.TeamLedger() if sim != null else null
	if _ledger == null:
		return ""
	# 读取目标类型并去掉首尾空白.
	var _kind := str(obj.get("targetKind", "")).strip_edges()
	if _kind.is_empty() and IsEliteMonster(obj):
		# 精英按交战规则挑选目标.
		var _pick := EliteTarget(obj)
		return str(_pick.get("team", "")) if str(_pick.get("kind", "")) == "team" else ""
	if _kind == "object":
		# 按编号找目标物件.
		var _targetObj := MonsterTargetObject(obj)
		return _ledger.TeamOf(str(_targetObj.get("id", ""))) if not _targetObj.is_empty() else ""
	if _kind != "nearestEnemy":
		return ""
	# 查怪物自己所属队伍.
	var _actorTeam: String = _ledger.TeamOf(str(obj.get("id", "")))
	return _ledger.NearestHostileTeam(
		Vector2i(int(obj.get("x", -1)), int(obj.get("y", -1))), _actorTeam)


# 精英交战模式,active 表示玩家与敌队都取最近的打,否则为 passive.
func EliteEngageMode(obj: Dictionary) -> String:
	return "active" if str(obj.get("engageMode", "passive")).strip_edges().to_lower() == "active" else "passive"


# 精英当前目标,passive 只考虑敌对队伍,active 会把玩家算进来.
func EliteTarget(obj: Dictionary) -> Dictionary:
	# 取怪物当前所在格.
	var _from := Vector2i(int(obj.get("x", -1)), int(obj.get("y", -1)))
	if _from.x < 0:
		return {}
	# 记录当前最优目标.
	var _best: Dictionary = {}
	# 最优目标的距离初值设为无穷大.
	var _bestDistance := INF
	if EliteEngageMode(obj) == "active" and HeroCell.x >= 0:
		_best = {"kind": "player", "team": "", "cell": HeroCell}
		_bestDistance = Vector2(HeroCell - _from).length_squared()
	# 取模拟里的队伍账本.
	var _ledger = sim.TeamLedger() if sim != null else null
	if _ledger != null:
		# 查怪物自己所属队伍.
		var _actorTeam: String = _ledger.TeamOf(str(obj.get("id", "")))
		# 找最近的敌对队伍.
		var _teamId: String = str(_ledger.NearestHostileTeam(_from, _actorTeam))
		if not _teamId.is_empty():
			# 取敌对队伍的队长所在格.
			var _cell: Vector2i = _ledger.LeaderCell(_teamId)
			# 算队长格到怪物的平方距离.
			var _distance := Vector2(_cell - _from).length_squared()
			if _cell.x >= 0 and _distance < _bestDistance:
				_best = {"kind": "team", "team": _teamId, "cell": _cell}
				_bestDistance = _distance
	return _best


# 怪物目标是否玩家.
func MonsterTargetIsPlayer(obj: Dictionary) -> bool:
	# 读取目标类型并去掉首尾空白.
	var _kind := str(obj.get("targetKind", "")).strip_edges()
	if _kind.is_empty() and IsEliteMonster(obj):
		return str(EliteTarget(obj).get("kind", "")) == "player"
	return _kind.is_empty() or _kind == "player"


# 怪物工作点,只有精英会用,找最近的采集点旁边空格.
func MonsterWorkPoint(obj: Dictionary) -> Vector2i:
	if not IsEliteMonster(obj):
		return Vector2i(-1, -1)
	# 在十二格内找最近的可采集物.
	var _target := NearestGatherable(obj, 12)
	if _target.is_empty():
		return Vector2i(-1, -1)
	# 取采集物所在格.
	var _cell := Vector2i(int(_target.get("x", -1)), int(_target.get("y", -1)))
	# 依次尝试八个相邻格,找可站的空位.
	for _offset: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
			Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
		# 算出候选站位.
		var _stand := _cell + _offset
		if MonsterCellFree(_stand):
			return _stand
	return Vector2i(-1, -1)


# 怪物消耗资源,找到相邻可采集物后从交互模块移除.
func MonsterConsumeResource(obj: Dictionary) -> bool:
	# 在相邻一格内找可采集物.
	var _target := NearestGatherable(obj, 1)
	if _target.is_empty() or interactionMod == null:
		return false
	return bool(interactionMod.RemoveObject(_target))


# 找指定范围内最近的可采集物件,距离相同按编号排序.
func NearestGatherable(obj: Dictionary, radius: int) -> Dictionary:
	if ObjectStore == null:
		return {}
	# 创建采集点判定提供者.
	var _gather := GATHER_PROVIDER.new()
	# 取怪物当前格作为原点.
	var _origin := Vector2i(int(obj.get("x", -1)), int(obj.get("y", -1)))
	# 记录最近的可采集物件.
	var _best: Dictionary = {}
	# 初始距离设为半径加一.
	var _bestDistance := radius + 1
	# 遍历物件仓库里的所有物件.
	for _raw in ObjectStore.All():
		if not (_raw is Dictionary) or not _gather.Matches(_raw as Dictionary):
			continue
		# 把当前项当作候选物件.
		var _candidate: Dictionary = _raw
		# 取候选物件所在格.
		var _cell := Vector2i(int(_candidate.get("x", -1)), int(_candidate.get("y", -1)))
		# 用切比雪夫距离算格子间距.
		var _distance := maxi(absi(_cell.x - _origin.x), absi(_cell.y - _origin.y))
		if _distance == 0 or _distance > radius:
			continue
		if _distance < _bestDistance or (_distance == _bestDistance
				and str(_candidate.get("id", "")) < str(_best.get("id", ""))):
			_best = _candidate
			_bestDistance = _distance
	return _best


# 怪物目标物件,按目标编号在物件仓库里找.
func MonsterTargetObject(obj: Dictionary) -> Dictionary:
	if ObjectStore == null:
		return {}
	# 读取目标编号并去掉首尾空白.
	var _targetId := str(obj.get("targetId", "")).strip_edges()
	# 遍历物件仓库里的所有物件.
	for _raw in ObjectStore.All():
		if _raw is Dictionary and str((_raw as Dictionary).get("id", "")) == _targetId:
			return _raw as Dictionary
	return {}


# 怪能不能站这一格,要求在地图内,不是英雄格,不在村落,不是红格,也没有物件占用.
func MonsterCellFree(cell: Vector2i) -> bool:
	if not WORLD_LOGIC.InBounds(cell, MapW, MapH):
		return false
	if cell == HeroCell:
		return false
	# 村落格不允许怪物站立.
	if SettlementCells.has(cell):
		return false
	if grid.is_point_solid(cell):
		return false
	# 有物件占用的格子也不踩,资源与宝箱和 NPC 都算.
	if ObjectStore != null and ObjectStore.Has(cell):
		return false
	return true


# 取这一格的怪物 token,来自流式件按格挂出的池节点,没进视野时为 null.
func MonsterTokenAt(cell: Vector2i) -> Control:
	if not is_instance_valid(ObjectStream):
		return null
	# 遍历这一格上挂的流式节点.
	for _raw in ObjectStream.CellTokens().get(cell, []):
		# 转成控件后检查有效性.
		var _token := _raw as Control
		if _token == null or not is_instance_valid(_token):
			continue
		if str(_token.get_meta("poolKey", "")).begins_with("monster:"):
			return _token
	return null


# 怪落账挪一格,仓库挪件并拒绝被占格,网格封格随动,旧格放开新格封上.
func MoveMonster(obj: Dictionary, oldCell: Vector2i, newCell: Vector2i) -> bool:
	if sim == null:
		return false
	if SettlementCells.has(newCell):
		return false
	# 旧格被别的占地压着时不放开,占地表只有视图有,判据在模拟落账之后才求值.
	# 这样与旧实现先挪仓库再看占地的顺序一致.
	var _coveredCheck: Callable = func() -> bool:
		return is_instance_valid(ObjectStream) and ObjectStream.CoverAnchors().has(oldCell)
	return sim.MoveObject(obj, oldCell, newCell, true, _coveredCheck)


## 事件传送。数据里带目标格 cell，非法格直接忽略。
