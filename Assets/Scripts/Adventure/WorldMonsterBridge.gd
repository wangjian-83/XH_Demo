extends Node

# 怪物桥（WorldView 模块化第 9 块）,执行器门面,活跃窗,挪格与目标 .

@warning_ignore("shadowed_global_identifier")
# 常量: 冒险模型定义 .
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
@warning_ignore("shadowed_global_identifier")
# 常量: 世界逻辑 .
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
# 常量: 事件话题 .
const TOPICS := preload("res://Assets/Scripts/Core/events/Topics.gd")
# 常量: tilew .
const TILE_W := 176.0
# 常量: tileh .
const TILE_H := 88.0
# 常量: tile .
const TILE := Vector2(TILE_W, TILE_H)
# 常量: 镜头缩放 .
const CAMERA_ZOOM := 0.50
# 常量: 镜头缩放min .
const CAMERA_ZOOM_MIN := 0.30
# 常量: 镜头缩放最大 .
const CAMERA_ZOOM_MAX := 0.90
# 常量: 镜头缩放步进 .
const CAMERA_ZOOM_STEP := 1.10
# 常量: 视图margin .
const VIEW_MARGIN := 8
# 常量: poolttl .
const POOL_TTL := 300.0
# 常量: 移动范围 .
const MOVE_RANGE := 10
# 常量: shallow水最大格 .
const SHALLOW_WATER_MAX_CELLS := 4
# 常量: 世界逻辑seconds .
const WORLD_LOGIC_SECONDS := 1.0
# 常量: lightning眩晕gameminutes .
const LIGHTNING_STUN_GAME_MINUTES := 5
# 常量: lightning眩晕radius .
const LIGHTNING_STUN_RADIUS := 1
# 常量: 路径窗口margin .
const PATH_WINDOW_MARGIN := 5
# 常量: 路径步进budgetus .
const PATH_STEP_BUDGET_US := 3500
# 常量: 路径同步budgetus .
const PATH_SYNC_BUDGET_US := 4000
# 常量: 加载sliceus .
const LOAD_SLICE_US := 8000
# 常量: 加载地图share .
const LOAD_MAP_SHARE := 0.78
# 常量: 英雄光晕margin .
const HERO_GLOW_MARGIN := 6.0
# 常量: 英雄光晕width .
const HERO_GLOW_WIDTH := 3.0
# 常量: 英雄透视z .
const HERO_XRAY_Z := 4096
# 常量: NPC光晕color .
const NPC_GLOW_COLOR := Color(1.0, 0.82, 0.28, 1.0)
# 常量: NPCocclusioninterval .
const NPC_OCCLUSION_INTERVAL := 0.1
# 常量: 地图索引 .
const MAP_INDEX := ConstDefine.MAP_INDEX_PATH
# 常量: 怪物世界 .
const MONSTER_WORLD := preload("res://Assets/Scripts/Adventure/MonsterWorld.gd")
# 常量: 怪物scheduler .
const MONSTER_SCHEDULER := preload("res://Assets/Scripts/Adventure/MonsterScheduler.gd")
# 常量: gatherprovider .
const GATHER_PROVIDER := preload("res://Assets/Scripts/Adventure/interactions/GatherProvider.gd")
@warning_ignore("shadowed_global_identifier")
# 常量: 世界HUD场景 .
const WORLD_HUD_SCENE := "res://Assets/Resources/UI/World/WorldHud.tscn"
# 常量: 世界loading场景 .
const WORLD_LOADING_SCENE := "res://Assets/Resources/UI/World/WorldLoading.tscn"
# 常量: gatherloading场景 .
const GATHER_LOADING_SCENE := "res://Assets/Resources/UI/World/GatherLoading.tscn"
# 常量: 视图战斗 .
const VIEW_BATTLE := &"battle"
# 常量: followleash .
const FOLLOW_LEASH := 1
# 常量: followrepathseconds .
const FOLLOW_REPATH_SECONDS := 0.25
# 常量: propheights .
const PROP_HEIGHTS := ADVENTURE_MODEL_DEFINE.PROP_HEIGHTS
# 常量: 英雄size .
const HERO_SIZE := Vector2(150, 176)
# 常量: 英雄artscale .
const HERO_ART_SCALE := 0.8
# 常量: 英雄骨架方向 .
const HERO_RIG_DIR := "art/units/rig/"
# 常量: 英雄胯部uvy .
const HERO_HIP_UV_Y := 0.62
# 常量: 英雄速度像素 .
const HERO_SPEED_PX := 300.0
# 常量: NPC行走速度scale .
const NPC_WALK_SPEED_SCALE := 0.35
# 常量: 怪物aidefault .
const MONSTER_AI_DEFAULT := "monsterGuardBt"
# 常量: 怪物ai同步seconds .
const MONSTER_AI_SYNC_SECONDS := 0.5
# 常量: NPCai恢复buffer .
const NPC_AI_RESUME_BUFFER := 5.0
# 常量: ai设置路径 .
const AI_SETTINGS_PATH := "res://Assets/Config/data/aiSettings.json"
# 常量: ailod开关default .
const AI_LOD_ENABLED_DEFAULT := true
# 常量: ailodnearintervaldefault .
const AI_LOD_NEAR_INTERVAL_DEFAULT := 0.0
# 常量: ai怪物thinkbudgetms .
const AI_MONSTER_THINK_BUDGET_MS := 2.0
# 常量: ai怪物路径nodebudget .
const AI_MONSTER_PATH_NODE_BUDGET := 150
# 常量: ailodfarintervaldefault .
const AI_LOD_FAR_INTERVAL_DEFAULT := 1.0
# 常量: ailodhysteresisdefault .
const AI_LOD_HYSTERESIS_DEFAULT := 2
# 常量: aiperceiveradiusdefault .
const AI_PERCEIVE_RADIUS_DEFAULT := 8
# 常量: aidialogueeventttldefault .
const AI_DIALOGUE_EVENT_TTL_DEFAULT := 5.0
# 常量: aimodanger速度default .
const AI_MOD_ANGER_SPEED_DEFAULT := 0.5
# 常量: aimodfear速度default .
const AI_MOD_FEAR_SPEED_DEFAULT := -0.2
# 常量: aimodangerradiusdefault .
const AI_MOD_ANGER_RADIUS_DEFAULT := 1.0
# 常量: touchmousegracems .
const TOUCH_MOUSE_GRACE_MS := 350
# 常量: 自由行走步进像素 .
const FREE_WALK_STEP_PX := 98.0
# 常量: 英雄腿摆动deg .
const HERO_LEG_SWING_DEG := 6.0
# 常量: 英雄腿抬起 .
const HERO_LEG_LIFT := 2.0
# 常量: 英雄身体起伏 .
const HERO_BODY_BOB := 1.0
# 常量: hover色调 .
const HOVER_TINT := Color(1.24, 1.21, 1.13, 1.0)
# 常量: 到达eventgracems .
const ARRIVAL_EVENT_GRACE_MS := 500
# 常量: 摇杆dragthreshold .
const STICK_DRAG_THRESHOLD := 18.0
# 常量: default揭示步进 .
const DEFAULT_REVEAL_STEP := 3
# 常量: spawn位移ring .
const SPAWN_SHIFT_RING := 8



# 窄 host,只认组合根递进来的读/写,依赖对象与动作，不拿整个 WorldView .
var host: Dictionary = {}
# refs .
var refs: Dictionary = {}
# NPCmod .
var npcMod:
	get: return Ref("npc")
# 战斗mod .
var battleMod:
	get: return Ref("battle")
# 装载器mod .
var loaderMod:
	get: return Ref("loader")
# 模拟mod .
var simMod:
	get: return Ref("sim")
# 物件流式mod .
var objectStreamMod:
	get: return Ref("objectStream")
# 物件仓库mod .
var objectStoreMod:
	get: return Ref("objectStore")
# interactionmod .
var interactionMod:
	get: return Ref("interaction")
# 回调: 是否stunned .
var fnIsStunned := Callable()
# 回调: 格in雨 .
var fnCellInRain := Callable()
# 回调: ai视图tier .
var fnAiViewTier := Callable()


# 装配 .
func Setup(host: Dictionary) -> void:
	self.host = host
	refs = self.host.get("refs", {})
	fnIsStunned = self.host.get("fnIsStunned", Callable())
	fnCellInRain = self.host.get("fnCellInRain", Callable())
	fnAiViewTier = self.host.get("fnAiViewTier", Callable())


# ref .
func Ref(name: String) -> Variant:
	var _cb: Variant = refs.get(name)
	return _cb.call() if _cb is Callable and (_cb as Callable).is_valid() else _cb


# call .
func Call(name: String) -> Variant:
	var _cb: Variant = host.get(name)
	return _cb.call() if _cb is Callable and (_cb as Callable).is_valid() else null


# callarg .
func CallArg(name: String, arg: Variant) -> Variant:
	var _cb: Variant = host.get(name)
	return _cb.call(arg) if _cb is Callable and (_cb as Callable).is_valid() else null


# callv .
func Callv(name: String, args: Array, fallback: Variant = null) -> Variant:
	var _cb: Variant = host.get(name)
	return _cb.callv(args) if _cb is Callable and (_cb as Callable).is_valid() else fallback


# aiitemscache .
var AiItemsCache:
	get:
		return Call("get__ai_items_cache")
	set(value):
		CallArg("set__ai_items_cache", value)


# aiquestscache .
var AiQuestsCache:
	get:
		return Call("get__ai_quests_cache")
	set(value):
		CallArg("set__ai_quests_cache", value)


# 战斗激活 .
var BattleActive:
	get:
		return Call("get__battle_active")
	set(value):
		CallArg("set__battle_active", value)


# 时钟 .
var clock:
	get:
		return Call("get__clock")
	set(value):
		CallArg("set__clock", value)


# 网格 .
var grid:
	get:
		return Call("get__grid")
	set(value):
		CallArg("set__grid", value)


# 英雄格 .
var HeroCell:
	get:
		return Call("get__hero_cell")
	set(value):
		CallArg("set__hero_cell", value)


# loaded .
var loaded:
	get:
		return Call("get__loaded")
	set(value):
		CallArg("set__loaded", value)


# 地图h .
var MapH:
	get:
		return Call("get__map_h")
	set(value):
		CallArg("set__map_h", value)


# 地图w .
var MapW:
	get:
		return Call("get__map_w")
	set(value):
		CallArg("set__map_w", value)


# 怪物aitimer .
var monsterAiTimer = 0.0


# 怪物brains .
var monsterBrains = {}


# 怪物scheduler .
var monsterScheduler = MONSTER_SCHEDULER.new()


# 怪物世界 .
var monsterWorld = null


# 物件仓库 .
var ObjectStore:
	get:
		return Call("get__object_store")
	set(value):
		CallArg("set__object_store", value)


# 物件流式 .
var ObjectStream:
	get:
		return Call("get__object_stream")
	set(value):
		CallArg("set__object_stream", value)


# 村落格 .
var SettlementCells:
	get:
		return Call("get__settlement_cells")
	set(value):
		CallArg("set__settlement_cells", value)


# 模拟 .
var sim:
	get:
		return Call("get__sim")
	set(value):
		CallArg("set__sim", value)


# 让所有怪重发一遍视野消息：新玩家角色挂上遭遇模块时用，怪那边先清“正在看”的状态 .
func ResetSightWatchers() -> void:
	if sim != null:
		for _raw in sim.MonsterBrains().values():
			if _raw != null and _raw.has_method("ResetHeroSight"):
				_raw.ResetHeroSight()
		return
	for _raw in monsterBrains.values():
		if _raw != null and _raw.has_method("ResetHeroSight"):
			_raw.ResetHeroSight()


# 收走大脑,sim 在时由 sim 统一处置，否则本模块自己拆执行器与调度器 .
func DisposeMonsterBrains() -> void:
	if sim != null:
		sim.DisposeMonsterAI()
		return
	for _rawId in monsterBrains.keys():
		var _oldBrain = monsterBrains[_rawId]
		if _oldBrain != null:
			_oldBrain.Dispose()
	monsterBrains.clear()
	monsterScheduler.Clear()


# 收尾,退树时收走大脑并断开世界钩子（组合根按序调用） .
func Teardown() -> void:
	DisposeMonsterBrains()
	monsterWorld = null


# 装配怪物ai .
func SetupMonsterAI() -> void:
	DisposeMonsterBrains()
	monsterAiTimer = 0.0
	var _world = MONSTER_WORLD.new()
	_world.PosOf = func(cell: Vector2i, size: Vector2) -> Vector2:
		return WORLD_LOGIC.ObjectPos(cell, size, "monster", MapH, TILE)
	_world.HeroCell = func() -> Vector2i:
		return HeroCell
	_world.TargetCell = func(obj: Dictionary) -> Vector2i:
		return MonsterTargetCell(obj)
	_world.CellFree = func(cell: Vector2i) -> bool:
		return MonsterCellFree(cell)
	# 怪物寻路走节点预算（aiSettings.monsterPathNodeBudget，0 = 不限）：
	# 够不着的目标不再把整张图展开；执行器按 _repath 节拍重试。
	_world.path = func(_fromCell: Vector2i, _toCell: Vector2i) -> Array:
		return loaderMod.FindPathBudgeted(_fromCell, _toCell,
			int(npcMod.AISettings().get("monsterPathNodeBudget", AI_MONSTER_PATH_NODE_BUDGET)))
	_world.TokenAt = func(cell: Vector2i) -> Control:
		return MonsterTokenAt(cell)
	_world.move = func(obj: Dictionary, _oldCell: Vector2i, _newCell: Vector2i) -> bool:
		return MoveMonster(obj, _oldCell, _newCell)
	_world.TargetIsPlayer = func(obj: Dictionary) -> bool:
		return MonsterTargetIsPlayer(obj)
	_world.WorkPoint = func(obj: Dictionary) -> Vector2i:
		return MonsterWorkPoint(obj)
	_world.ConsumeResource = func(obj: Dictionary) -> bool:
		return MonsterConsumeResource(obj)
	_world.stunned = func(cell: Vector2i) -> bool:
		return fnIsStunned.call(cell)
	_world.StepPixels = func(_fromCell: Vector2i, _toCell: Vector2i) -> float:
		return WORLD_LOGIC.StepPixels(_toCell - _fromCell, TILE)
	_world.BattleActive = func() -> bool:
		return BattleActive
	# 时钟两条：顶部时钟的小数小时（0–24）与昼夜判定；执行器没拿到就按正午/白天兜底。
	# 时钟没活时 now_hour 给 -1（区间外哨兵），brain 端认成"没接"。
	_world.NowHour = func() -> float:
		if not ClockMgr.IsLive() or clock == null:
			return -1.0
		return float(clock.TimeHours())
	_world.IsDay = func() -> bool:
		if not ClockMgr.IsLive() or clock == null:
			return true
		return bool(clock.IsDay())
	_world.InRain = func(cell: Vector2i) -> bool:
		return fnCellInRain.call(cell)
	_world.items = func() -> Dictionary:
		return AiItemsCache
	_world.quests = func() -> Dictionary:
		return AiQuestsCache
	# 金币：数据模块没装/无接口按 0（与 NPC 门面同款守卫；执行器经门面 gold 取）。
	_world.gold = func() -> int:
		if not DataMgr.IsLive():
			return 0
		var _data = DataMgr.Instance
		if _data == null or not _data.has_method("GetCurrency"):
			return 0
		return int(_data.GetCurrency("gold"))
	# AI LOD 档位判定：执行器带上一拍档位进来，滞回（进=视口矩形/离=外扩矩形）在视图侧。
	_world.ViewTier = func(cell: Vector2i, _wasNear: bool) -> int:
		return fnAiViewTier.call(cell, _wasNear)
	_world.SightRadius = func() -> float:
		return float(npcMod.AISettings().get("perceiveRadiusCells", AI_PERCEIVE_RADIUS_DEFAULT))
	_world.SightChanged = func(obj: Dictionary, entered: bool, brain: Variant) -> void:
		if Kernel.Events == null:
			return
		var _targetId := ""
		var _team = Ref("team")
		if _team != null:
			_targetId = str(_team.ControlledId)
		Kernel.Events.Dispatch(
			TOPICS.MONSTER_SIGHT_ENTER if entered else TOPICS.MONSTER_SIGHT_EXIT,
			{"id": str(obj.get("id", "")), "object": obj, "brain": brain,
				"targetId": _targetId})
	monsterWorld = _world
	if sim != null:
		var _aiService = AIMgr.Instance if AIMgr.IsLive() else null
		sim.SetupMonsterAI(_world, npcMod.AISettings(), _aiService)
		monsterBrains = sim.MonsterBrains()
		monsterScheduler = sim.MonsterScheduler()
		var _settings: Dictionary = npcMod.AISettings()
		print("MONSTER_SCHEDULER active budget=%.1fms path_nodes=%d"
			% [float(_settings.get("monsterThinkBudgetMs", AI_MONSTER_THINK_BUDGET_MS)),
				int(_settings.get("monsterPathNodeBudget", AI_MONSTER_PATH_NODE_BUDGET))])
	monsterAiTimer = 0.0


# 每帧,按节拍同步活跃窗里的执行器，再逐个推一帧 .
func TickMonsterAI(delta: float) -> void:
	if not loaded or monsterWorld == null:
		return
	if BattleActive:
		return
	if sim != null:
		sim.TickMonsterAI(delta)


# 活跃窗 = 英雄所在块 ±1（96×96 格）,进窗建执行器，出窗收执行器 .
func SyncMonsterBrains() -> void:
	if sim == null:
		return
	sim.SyncMonsterBrains()
	monsterBrains = sim.MonsterBrains()


# 收掉一只怪的执行器,迈到一半的脚收回格心，token 不留在两格之间 .
func DropMonsterBrain(id: String) -> void:
	if sim != null:
		sim.DropMonsterBrain(id)
		return
	var _brain = monsterBrains.get(id)
	if _brain != null:
		_brain.Dispose()
	monsterBrains.erase(id)


# 怪物当前目标,野怪默认玩家 .
func MonsterTargetCell(obj: Dictionary) -> Vector2i:
	var _kind := str(obj.get("targetKind", "")).strip_edges()
	if _kind.is_empty() and str(obj.get("worldAi", "")) == "enemyHeroBt":
		var _pick := EliteTarget(obj)
		return _pick.get("cell", Vector2i(-1, -1))
	if _kind == "nearestEnemy":
		var _teamId := MonsterTargetTeam(obj)
		var _ledger = sim.TeamLedger() if sim != null else null
		if _ledger != null and not _teamId.is_empty():
			return _ledger.LeaderCell(_teamId)
		return Vector2i(-1, -1)
	if _kind == "object":
		var _targetObj := MonsterTargetObject(obj)
		if not _targetObj.is_empty():
			return Vector2i(int(_targetObj.get("x", -1)), int(_targetObj.get("y", -1)))
	return HeroCell


# 怪物目标队伍 .
func MonsterTargetTeam(obj: Dictionary) -> String:
	var _ledger = sim.TeamLedger() if sim != null else null
	if _ledger == null:
		return ""
	var _kind := str(obj.get("targetKind", "")).strip_edges()
	if _kind.is_empty() and str(obj.get("worldAi", "")) == "enemyHeroBt":
		var _pick := EliteTarget(obj)
		return str(_pick.get("team", "")) if str(_pick.get("kind", "")) == "team" else ""
	if _kind == "object":
		var _targetObj := MonsterTargetObject(obj)
		return _ledger.TeamOf(str(_targetObj.get("id", ""))) if not _targetObj.is_empty() else ""
	if _kind != "nearestEnemy":
		return ""
	var _actorTeam: String = _ledger.TeamOf(str(obj.get("id", "")))
	return _ledger.NearestHostileTeam(
		Vector2i(int(obj.get("x", -1)), int(obj.get("y", -1))), _actorTeam)


# 精英交战模式,active = 玩家与敌队取近（会打玩家） .
func EliteEngageMode(obj: Dictionary) -> String:
	return "active" if str(obj.get("engageMode", "passive")).strip_edges().to_lower() == "active" else "passive"


# 精英当前目标,passive 只考虑敌对队伍 .
func EliteTarget(obj: Dictionary) -> Dictionary:
	var _from := Vector2i(int(obj.get("x", -1)), int(obj.get("y", -1)))
	if _from.x < 0:
		return {}
	var _best: Dictionary = {}
	var _bestDistance := INF
	if EliteEngageMode(obj) == "active" and HeroCell.x >= 0:
		_best = {"kind": "player", "team": "", "cell": HeroCell}
		_bestDistance = Vector2(HeroCell - _from).length_squared()
	var _ledger = sim.TeamLedger() if sim != null else null
	if _ledger != null:
		var _actorTeam: String = _ledger.TeamOf(str(obj.get("id", "")))
		var _teamId: String = str(_ledger.NearestHostileTeam(_from, _actorTeam))
		if not _teamId.is_empty():
			var _cell: Vector2i = _ledger.LeaderCell(_teamId)
			var _distance := Vector2(_cell - _from).length_squared()
			if _cell.x >= 0 and _distance < _bestDistance:
				_best = {"kind": "team", "team": _teamId, "cell": _cell}
				_bestDistance = _distance
	return _best


# 怪物目标是否玩家 .
func MonsterTargetIsPlayer(obj: Dictionary) -> bool:
	var _kind := str(obj.get("targetKind", "")).strip_edges()
	if _kind.is_empty() and str(obj.get("worldAi", "")) == "enemyHeroBt":
		return str(EliteTarget(obj).get("kind", "")) == "player"
	return _kind.is_empty() or _kind == "player"


# 怪物work点 .
func MonsterWorkPoint(obj: Dictionary) -> Vector2i:
	if str(obj.get("worldAi", "")) != "enemyHeroBt":
		return Vector2i(-1, -1)
	var _target := NearestGatherable(obj, 12)
	if _target.is_empty():
		return Vector2i(-1, -1)
	var _cell := Vector2i(int(_target.get("x", -1)), int(_target.get("y", -1)))
	for _offset: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
			Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
		var _stand := _cell + _offset
		if MonsterCellFree(_stand):
			return _stand
	return Vector2i(-1, -1)


# 怪物consumeresource .
func MonsterConsumeResource(obj: Dictionary) -> bool:
	var _target := NearestGatherable(obj, 1)
	if _target.is_empty() or interactionMod == null:
		return false
	return bool(interactionMod.RemoveObject(_target))


# nearestgatherable .
func NearestGatherable(obj: Dictionary, radius: int) -> Dictionary:
	if ObjectStore == null:
		return {}
	var _gather := GATHER_PROVIDER.new()
	var _origin := Vector2i(int(obj.get("x", -1)), int(obj.get("y", -1)))
	var _best: Dictionary = {}
	var _bestDistance := radius + 1
	for _raw in ObjectStore.All():
		if not (_raw is Dictionary) or not _gather.Matches(_raw as Dictionary):
			continue
		var _candidate: Dictionary = _raw
		var _cell := Vector2i(int(_candidate.get("x", -1)), int(_candidate.get("y", -1)))
		var _distance := maxi(absi(_cell.x - _origin.x), absi(_cell.y - _origin.y))
		if _distance == 0 or _distance > radius:
			continue
		if _distance < _bestDistance or (_distance == _bestDistance
				and str(_candidate.get("id", "")) < str(_best.get("id", ""))):
			_best = _candidate
			_bestDistance = _distance
	return _best


# 怪物目标物件 .
func MonsterTargetObject(obj: Dictionary) -> Dictionary:
	if ObjectStore == null:
		return {}
	var _targetId := str(obj.get("targetId", "")).strip_edges()
	for _raw in ObjectStore.All():
		if _raw is Dictionary and str((_raw as Dictionary).get("id", "")) == _targetId:
			return _raw as Dictionary
	return {}


# 怪能不能站这一格,图内,不是英雄格,非红格,没有物件（资源/宝箱/NPC 也不踩） .
func MonsterCellFree(cell: Vector2i) -> bool:
	if not WORLD_LOGIC.InBounds(cell, MapW, MapH):
		return false
	if cell == HeroCell:
		return false
	if SettlementCells.has(cell):
		return false
	if grid.is_point_solid(cell):
		return false
	if ObjectStore != null and ObjectStore.Has(cell):
		return false
	return true


# 这格的怪物 token,流式件按格挂出来的池节点（没进视野就是 null） .
func MonsterTokenAt(cell: Vector2i) -> Control:
	if not is_instance_valid(ObjectStream):
		return null
	for _raw in ObjectStream.CellTokens().get(cell, []):
		var _token := _raw as Control
		if _token == null or not is_instance_valid(_token):
			continue
		if str(_token.get_meta("poolKey", "")).begins_with("monster:"):
			return _token
	return null


# 怪落账挪一格,仓库挪件（拒绝被占格）+ 网格封格随动（旧格放开,新格封上） .
func MoveMonster(obj: Dictionary, oldCell: Vector2i, newCell: Vector2i) -> bool:
	if sim == null:
		return false
	if SettlementCells.has(newCell):
		return false
	# 旧格被别的占地压着时不放开：占地表只有视图有；判据在 sim 落账之后才求值，
	# 与旧实现"先挪仓库、再看占地"的顺序一致。
	var _coveredCheck: Callable = func() -> bool:
		return is_instance_valid(ObjectStream) and ObjectStream.CoverAnchors().has(oldCell)
	return sim.MoveObject(obj, oldCell, newCell, true, _coveredCheck)


## 事件传送：payload {cell: Vector2i}；非法格直接忽略。
