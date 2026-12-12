extends Node

## 怪物桥（world_view 模块化第 9 块）：执行器门面、活跃窗、挪格与目标。
## 依赖显式注入：状态读/写与动作走窄 host，跨模块对象走 refs。

@warning_ignore("shadowed_global_identifier")
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
@warning_ignore("shadowed_global_identifier")
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
const TILE_W := 176.0
const TILE_H := 88.0
const TILE := Vector2(TILE_W, TILE_H)
const CAMERA_ZOOM := 0.50
const CAMERA_ZOOM_MIN := 0.30
const CAMERA_ZOOM_MAX := 0.90
const CAMERA_ZOOM_STEP := 1.10
const VIEW_MARGIN := 8
const POOL_TTL := 300.0
const MOVE_RANGE := 10
const SHALLOW_WATER_MAX_CELLS := 4
const WORLD_LOGIC_SECONDS := 1.0
const LIGHTNING_STUN_GAME_MINUTES := 5
const LIGHTNING_STUN_RADIUS := 1
const PATH_WINDOW_MARGIN := 5
const PATH_STEP_BUDGET_US := 3500
const PATH_SYNC_BUDGET_US := 4000
const LOAD_SLICE_US := 8000
const LOAD_MAP_SHARE := 0.78
const HERO_GLOW_MARGIN := 6.0
const HERO_GLOW_WIDTH := 3.0
const HERO_XRAY_Z := 4096
const NPC_GLOW_COLOR := Color(1.0, 0.82, 0.28, 1.0)
const NPC_OCCLUSION_INTERVAL := 0.1
const MAP_INDEX := ConstDefine.MAP_INDEX_PATH
const MONSTER_WORLD := preload("res://Assets/Scripts/Adventure/MonsterWorld.gd")
const MONSTER_SCHEDULER := preload("res://Assets/Scripts/Adventure/MonsterScheduler.gd")
const GATHER_PROVIDER := preload("res://Assets/Scripts/Adventure/interactions/GatherProvider.gd")
@warning_ignore("shadowed_global_identifier")
const WORLD_HUD_SCENE := "res://Assets/Resources/UI/World/WorldHud.tscn"
const WORLD_LOADING_SCENE := "res://Assets/Resources/UI/World/WorldLoading.tscn"
const GATHER_LOADING_SCENE := "res://Assets/Resources/UI/World/GatherLoading.tscn"
const VIEW_BATTLE := &"battle"
const FOLLOW_LEASH := 1
const FOLLOW_REPATH_SECONDS := 0.25
const PROP_HEIGHTS := ADVENTURE_MODEL_DEFINE.PROP_HEIGHTS
const HERO_SIZE := Vector2(150, 176)
const HERO_ART_SCALE := 0.8
const HERO_RIG_DIR := "art/units/rig/"
const HERO_HIP_UV_Y := 0.62
const HERO_SPEED_PX := 300.0
const NPC_WALK_SPEED_SCALE := 0.35
const MONSTER_AI_DEFAULT := "monsterGuardBt"
const MONSTER_AI_SYNC_SECONDS := 0.5
const NPC_AI_RESUME_BUFFER := 5.0
const AI_SETTINGS_PATH := "res://Assets/Config/data/aiSettings.json"
const AI_LOD_ENABLED_DEFAULT := true
const AI_LOD_NEAR_INTERVAL_DEFAULT := 0.0
const AI_MONSTER_THINK_BUDGET_MS := 2.0
const AI_MONSTER_PATH_NODE_BUDGET := 400
const AI_LOD_FAR_INTERVAL_DEFAULT := 1.0
const AI_LOD_HYSTERESIS_DEFAULT := 2
const AI_PERCEIVE_RADIUS_DEFAULT := 8
const AI_DIALOGUE_EVENT_TTL_DEFAULT := 5.0
const AI_MOD_ANGER_SPEED_DEFAULT := 0.5
const AI_MOD_FEAR_SPEED_DEFAULT := -0.2
const AI_MOD_ANGER_RADIUS_DEFAULT := 1.0
const TOUCH_MOUSE_GRACE_MS := 350
const FREE_WALK_STEP_PX := 98.0
const HERO_LEG_SWING_DEG := 6.0
const HERO_LEG_LIFT := 2.0
const HERO_BODY_BOB := 1.0
const HOVER_TINT := Color(1.24, 1.21, 1.13, 1.0)
const ARRIVAL_EVENT_GRACE_MS := 500
const STICK_DRAG_THRESHOLD := 18.0
const DEFAULT_REVEAL_STEP := 3
const SPAWN_SHIFT_RING := 8



## 窄 host：只认组合根递进来的读/写、依赖对象与动作，不拿整个 world_view。
var host: Dictionary = {}
var refs: Dictionary = {}
var npcMod:
	get: return Ref("npc")
var battleMod:
	get: return Ref("battle")
var loaderMod:
	get: return Ref("loader")
var simMod:
	get: return Ref("sim")
var objectStreamMod:
	get: return Ref("ObjectStream")
var objectStoreMod:
	get: return Ref("ObjectStore")
var interactionMod:
	get: return Ref("interaction")
var fnIsStunned := Callable()
var fnCellInRain := Callable()
var fnAiViewTier := Callable()


func Setup(host: Dictionary) -> void:
	host = host
	refs = host.get("refs", {})
	fnIsStunned = host.get("fnIsStunned", Callable())
	fnCellInRain = host.get("fnCellInRain", Callable())
	fnAiViewTier = host.get("fnAiViewTier", Callable())


func Ref(name: String) -> Variant:
	var _cb: Variant = refs.get(name)
	return _cb.call() if _cb is Callable and (_cb as Callable).is_valid() else _cb


func Call(name: String) -> Variant:
	var _cb: Variant = host.get(name)
	return _cb.call() if _cb is Callable and (_cb as Callable).is_valid() else null


func CallArg(name: String, arg: Variant) -> Variant:
	var _cb: Variant = host.get(name)
	return _cb.call(arg) if _cb is Callable and (_cb as Callable).is_valid() else null


func Callv(name: String, args: Array, fallback: Variant = null) -> Variant:
	var _cb: Variant = host.get(name)
	return _cb.callv(args) if _cb is Callable and (_cb as Callable).is_valid() else fallback


var aiItemsCache:
	get:
		return Call("get__ai_items_cache")
	set(value):
		CallArg("set__ai_items_cache", value)


var aiQuestsCache:
	get:
		return Call("get__ai_quests_cache")
	set(value):
		CallArg("set__ai_quests_cache", value)


var battleActive:
	get:
		return Call("get__battle_active")
	set(value):
		CallArg("set__battle_active", value)


var clock:
	get:
		return Call("get__clock")
	set(value):
		CallArg("set__clock", value)


var grid:
	get:
		return Call("get__grid")
	set(value):
		CallArg("set__grid", value)


var heroCell:
	get:
		return Call("get__hero_cell")
	set(value):
		CallArg("set__hero_cell", value)


var loaded:
	get:
		return Call("get__loaded")
	set(value):
		CallArg("set__loaded", value)


var mapH:
	get:
		return Call("get__map_h")
	set(value):
		CallArg("set__map_h", value)


var mapW:
	get:
		return Call("get__map_w")
	set(value):
		CallArg("set__map_w", value)


var monsterAiTimer = 0.0


var monsterBrains = {}


var monsterScheduler = MONSTER_SCHEDULER.new()


var monsterWorld = null


var objectStore:
	get:
		return Call("get__object_store")
	set(value):
		CallArg("set__object_store", value)


var objectStream:
	get:
		return Call("get__object_stream")
	set(value):
		CallArg("set__object_stream", value)


var settlementCells:
	get:
		return Call("get__settlement_cells")
	set(value):
		CallArg("set__settlement_cells", value)


var sim:
	get:
		return Call("get__sim")
	set(value):
		CallArg("set__sim", value)


## 收走大脑：sim 在时由 sim 统一处置，否则本模块自己拆执行器与调度器。
func DisposeMonsterBrains() -> void:
	if sim != null:
		sim.DisposeMonsterAI()
		return
	for _rawId in monsterBrains.keys():
		var _oldBrain = monsterBrains[_rawId]
		if _oldBrain != null:
			_oldBrain.dispose()
	monsterBrains.clear()
	monsterScheduler.clear()


## 收尾：退树时收走大脑并断开世界钩子（组合根按序调用）。
func Teardown() -> void:
	DisposeMonsterBrains()
	monsterWorld = null


func SetupMonsterAi() -> void:
	DisposeMonsterBrains()
	monsterAiTimer = 0.0
	var _world = MONSTER_WORLD.new()
	_world.PosOf = func(cell: Vector2i, size: Vector2) -> Vector2:
		return WORLD_LOGIC.ObjectPos(cell, size, "monster", mapH, TILE)
	_world.HeroCell = func() -> Vector2i:
		return heroCell
	_world.TargetCell = func(obj: Dictionary) -> Vector2i:
		return MonsterTargetCell(obj)
	_world.CellFree = func(cell: Vector2i) -> bool:
		return MonsterCellFree(cell)
	# 怪物寻路走节点预算（aiSettings.monsterPathNodeBudget，0 = 不限）：
	# 够不着的目标不再把整张图展开；执行器按 _repath 节拍重试。
	_world.path = func(from_cell: Vector2i, to_cell: Vector2i) -> Array:
		return loaderMod.FindPathBudgeted(from_cell, to_cell,
			int(npcMod.AiSettings().get("monsterPathNodeBudget", AI_MONSTER_PATH_NODE_BUDGET)))
	_world.TokenAt = func(cell: Vector2i) -> Control:
		return MonsterTokenAt(cell)
	_world.move = func(obj: Dictionary, old_cell: Vector2i, new_cell: Vector2i) -> bool:
		return MoveMonster(obj, old_cell, new_cell)
	_world.battle = func(obj: Dictionary) -> void:
		battleMod.RequestMonsterBattle(obj)
	_world.TargetTeam = func(obj: Dictionary) -> String:
		return MonsterTargetTeam(obj)
	_world.TargetIsPlayer = func(obj: Dictionary) -> bool:
		return MonsterTargetIsPlayer(obj)
	_world.BattleAuto = func(obj: Dictionary, target_team_id: String) -> void:
		battleMod.RequestMonsterBattle(obj, "monsterAuto", true, target_team_id)
	_world.WorkPoint = func(obj: Dictionary) -> Vector2i:
		return MonsterWorkPoint(obj)
	_world.ConsumeResource = func(obj: Dictionary) -> bool:
		return MonsterConsumeResource(obj)
	_world.stunned = func(cell: Vector2i) -> bool:
		return fnIsStunned.call(cell)
	_world.StepPixels = func(from_cell: Vector2i, to_cell: Vector2i) -> float:
		return WORLD_LOGIC.StepPixels(to_cell - from_cell, TILE)
	_world.BattleActive = func() -> bool:
		return battleActive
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
		return aiItemsCache
	_world.quests = func() -> Dictionary:
		return aiQuestsCache
	# 金币：数据模块没装/无接口按 0（与 NPC 门面同款守卫；执行器经门面 gold 取）。
	_world.gold = func() -> int:
		if not DataMgr.IsLive():
			return 0
		var _data = DataMgr.Instance
		if _data == null or not _data.has_method("GetCurrency"):
			return 0
		return int(_data.GetCurrency("gold"))
	# AI LOD 档位判定：执行器带上一拍档位进来，滞回（进=视口矩形/离=外扩矩形）在视图侧。
	_world.ViewTier = func(cell: Vector2i, was_near: bool) -> int:
		return fnAiViewTier.call(cell, was_near)
	monsterWorld = _world
	if sim != null:
		var _aiService = AIMgr.Instance if AIMgr.IsLive() else null
		sim.SetupMonsterAI(_world, npcMod.AiSettings(), _aiService)
		monsterBrains = sim.MonsterBrains()
		monsterScheduler = sim.MONSTER_SCHEDULER()
		var _settings: Dictionary = npcMod.AiSettings()
		print("MONSTER_SCHEDULER active budget=%.1fms path_nodes=%d"
			% [float(_settings.get("monsterThinkBudgetMs", AI_MONSTER_THINK_BUDGET_MS)),
				int(_settings.get("monsterPathNodeBudget", AI_MONSTER_PATH_NODE_BUDGET))])
	monsterAiTimer = 0.0


## 每帧：按节拍同步活跃窗里的执行器，再逐个推一帧。进战斗时整段让位；
## 普通面板不再停 AI（面板开着世界照常跑，开战由战斗服务关面板）。
func TickMonsterAi(delta: float) -> void:
	if not loaded or monsterWorld == null:
		return
	if battleActive:
		return
	if sim != null:
		sim.TickMonsterAI(delta)


## 活跃窗 = 英雄所在块 ±1（96×96 格）：进窗建执行器，出窗收执行器。
## 执行器的状态进度在 AIService 里按 uid 记账，收掉不丢状态；下次进窗接着跑。
func SyncMonsterBrains() -> void:
	if sim == null:
		return
	sim.SyncMonsterBrains()
	monsterBrains = sim.MonsterBrains()


## 收掉一只怪的执行器：迈到一半的脚收回格心，token 不留在两格之间。
func DropMonsterBrain(id: String) -> void:
	if sim != null:
		sim.DropMonsterBrain(id)
		return
	var _brain = monsterBrains.get(id)
	if _brain != null:
		_brain.dispose()
	monsterBrains.erase(id)


## 怪物当前目标：野怪默认玩家；精英树默认最近敌对队伍；显式 object 仍按 id 找物件。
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
	return heroCell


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


## 精英交战模式：active = 玩家与敌队取近（会打玩家）；缺失/passive = 只打敌队。
func EliteEngageMode(obj: Dictionary) -> String:
	return "active" if str(obj.get("engageMode", "passive")).strip_edges().to_lower() == "active" else "passive"


## 精英当前目标：passive 只考虑敌对队伍；active 在玩家与最近敌队之间取近。
## 返回 {kind: player/team, team: 队伍 id, cell: 目标格}；都没有给空字典。
func EliteTarget(obj: Dictionary) -> Dictionary:
	var _from := Vector2i(int(obj.get("x", -1)), int(obj.get("y", -1)))
	if _from.x < 0:
		return {}
	var _best: Dictionary = {}
	var _bestDistance := INF
	if EliteEngageMode(obj) == "active" and heroCell.x >= 0:
		_best = {"kind": "player", "team": "", "cell": heroCell}
		_bestDistance = Vector2(heroCell - _from).length_squared()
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


func MonsterTargetIsPlayer(obj: Dictionary) -> bool:
	var _kind := str(obj.get("targetKind", "")).strip_edges()
	if _kind.is_empty() and str(obj.get("worldAi", "")) == "enemyHeroBt":
		return str(EliteTarget(obj).get("kind", "")) == "player"
	return _kind.is_empty() or _kind == "player"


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


func MonsterConsumeResource(obj: Dictionary) -> bool:
	var _target := NearestGatherable(obj, 1)
	if _target.is_empty() or interactionMod == null:
		return false
	return bool(interactionMod.RemoveObject(_target))


func NearestGatherable(obj: Dictionary, radius: int) -> Dictionary:
	if objectStore == null:
		return {}
	var _gather := GATHER_PROVIDER.new()
	var _origin := Vector2i(int(obj.get("x", -1)), int(obj.get("y", -1)))
	var _best: Dictionary = {}
	var _bestDistance := radius + 1
	for _raw in objectStore.all():
		if not (_raw is Dictionary) or not _gather.matches(_raw as Dictionary):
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


func MonsterTargetObject(obj: Dictionary) -> Dictionary:
	if objectStore == null:
		return {}
	var _targetId := str(obj.get("targetId", "")).strip_edges()
	for _raw in objectStore.all():
		if _raw is Dictionary and str((_raw as Dictionary).get("id", "")) == _targetId:
			return _raw as Dictionary
	return {}


## 怪能不能站这一格：图内、不是英雄格、非红格、没有物件（资源/宝箱/NPC 也不踩）。
## 村庄禁区：村庄组盒 + 城镇中心簇（生成期与运行期同一份口径）。
## 恢复快照里的旧怪若落在禁区内，先拆掉再交给 sim 装仓库。
func MonsterCellFree(cell: Vector2i) -> bool:
	if not WORLD_LOGIC.InBounds(cell, mapW, mapH):
		return false
	if cell == heroCell:
		return false
	if settlementCells.has(cell):
		return false
	if grid.is_point_solid(cell):
		return false
	if objectStore != null and objectStore.has(cell):
		return false
	return true


## 这格的怪物 token：流式件按格挂出来的池节点（没进视野就是 null）。
func MonsterTokenAt(cell: Vector2i) -> Control:
	if not is_instance_valid(objectStream):
		return null
	for _raw in objectStream.CellTokens().get(cell, []):
		var _token := _raw as Control
		if _token == null or not is_instance_valid(_token):
			continue
		if str(_token.get_meta("poolKey", "")).begins_with("monster:"):
			return _token
	return null


## 怪落账挪一格：仓库挪件（拒绝被占格）+ 网格封格随动（旧格放开、新格封上）。
## 旧格若有别的物件 footprint 压着就不放开，宁可留着也别把建筑占地打开。
func MoveMonster(obj: Dictionary, oldCell: Vector2i, newCell: Vector2i) -> bool:
	if sim == null:
		return false
	if settlementCells.has(newCell):
		return false
	# 旧格被别的占地压着时不放开：占地表只有视图有；判据在 sim 落账之后才求值，
	# 与旧实现"先挪仓库、再看占地"的顺序一致。
	var _coveredCheck: Callable = func() -> bool:
		return is_instance_valid(objectStream) and objectStream.CoverAnchors().has(oldCell)
	return sim.MoveObject(obj, oldCell, newCell, true, _coveredCheck)


## 事件传送：payload {cell: Vector2i}；非法格直接忽略。
