extends Node

## NPC 视图（world_view 模块化第 8 块）：NPC 单位/立绘/遮挡/气泡/对话暂停/感知与世界标记。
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
const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
const NPC_BRAIN := preload("res://Assets/Scripts/Adventure/NpcBrain.gd")
const NPC_WORLD := preload("res://Assets/Scripts/Adventure/NpcWorld.gd")
const WORLD_MARKERS := preload("res://Assets/Scripts/Adventure/WorldMarkers.gd")
const NPC_SPEECH := preload("res://Assets/Scripts/Adventure/NpcSpeech.gd")
@warning_ignore("shadowed_global_identifier")
const LOCOMOTION_MODEL := preload("res://Assets/Scripts/Locomotion/LocomotionModel.gd")
const CLICK_CONTROL := preload("res://Assets/Scripts/Locomotion/ClickControl.gd")
const MEDIUM_GROUND := preload("res://Assets/Scripts/Locomotion/MediumGround.gd")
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
## 玩家离 NPC 多远才算"脱离"：切比雪夫格数，与 interaction_service 的 NPC 交互半径同口径（3 格）。
const NPC_PLAYER_HOLD_RANGE := 3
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
var hudMod:
	get: return Ref("hud")
var heroMod:
	get: return Ref("hero")
var objectsMod:
	get: return Ref("objects")
var monsterMod:
	get: return Ref("monster")
var fnHeroPos := Callable()
var fnInteractArtRect := Callable()
var fnFitTexture := Callable()
var fnFindPath := Callable()
var fnCellInRain := Callable()


func Setup(host: Dictionary) -> void:
	host = host
	refs = host.get("refs", {})
	fnHeroPos = host.get("fnHeroPos", Callable())
	fnInteractArtRect = host.get("fnInteractArtRect", Callable())
	fnFitTexture = host.get("fnFitTexture", Callable())
	fnFindPath = host.get("fnFindPath", Callable())
	fnCellInRain = host.get("fnCellInRain", Callable())


func Ref(name: String) -> Variant:
	var _cb: Variant = refs.get(name)
	return _cb.call() if _cb is Callable and (_cb as Callable).is_valid() else _cb


func Call(name: String) -> Variant:
	var _cb: Variant = host.get(name)
	return _cb.call() if _cb is Callable and (_cb as Callable).is_valid() else null


func CallArg(name: String, arg: Variant) -> Variant:
	var _cb: Variant = host.get(name)
	return _cb.call(arg) if _cb is Callable and (_cb as Callable).is_valid() else null


## 物件立绘矩形（标记件要的 Callable）：host 没接时给空矩形。
func InteractArtRect(obj: Dictionary) -> Rect2:
	var _rect: Variant = fnInteractArtRect.call(obj)
	return _rect if _rect is Rect2 else Rect2()


var aiItemsCache = {}


var aiLod: Dictionary = {}


var aiLodHysteresis := 2


var aiQuestsCache = {}


var cameraZoom:
	get:
		return Call("get__camera_zoom")
	set(value):
		CallArg("set__camera_zoom", value)


var clock:
	get:
		return Call("get__clock")
	set(value):
		CallArg("set__clock", value)


var fogLayer:
	get:
		return Call("get__fog_layer")
	set(value):
		CallArg("set__fog_layer", value)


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


var heroSpeedPx:
	get:
		return Call("get__hero_speed_px")
	set(value):
		CallArg("set__hero_speed_px", value)


var interaction:
	get:
		return Call("get__interaction")
	set(value):
		CallArg("set__interaction", value)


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


var npcBrain = null


var npcGround = null


var npcOcclusionTimer = 0.0


var npcPauseOnDialogue = true


var npcResumeBuffer = NPC_AI_RESUME_BUFFER


var npcRng = RandomNumberGenerator.new()


var npcSpeech = null


var npcUnits = {}


var npcWalkScale = NPC_WALK_SPEED_SCALE


var objectStore:
	get:
		return Call("get__object_store")
	set(value):
		CallArg("set__object_store", value)


var questIdsCache = []


var sim:
	get:
		return Call("get__sim")
	set(value):
		CallArg("set__sim", value)


var worldMarkers = null


var ground:
	get:
		return Call("getGround")
	set(value):
		CallArg("setGround", value)


var mapClip:
	get:
		return Call("getMapClip")
	set(value):
		CallArg("setMapClip", value)


var mapRoot:
	get:
		return Call("getMapRoot")
	set(value):
		CallArg("setMapRoot", value)


var objectsLayer:
	get:
		return Call("getObjectsLayer")
	set(value):
		CallArg("setObjectsLayer", value)


func AiSettings(path: String = AI_SETTINGS_PATH) -> Dictionary:
	if not aiLod.is_empty():
		return aiLod
	var _settings := {
		"enabled": AI_LOD_ENABLED_DEFAULT,
		"nearDecisionInterval": AI_LOD_NEAR_INTERVAL_DEFAULT,
		"farDecisionInterval": AI_LOD_FAR_INTERVAL_DEFAULT,
		"viewHysteresisCells": AI_LOD_HYSTERESIS_DEFAULT,
		"perceiveRadiusCells": AI_PERCEIVE_RADIUS_DEFAULT,
		# 怪物分帧：每帧思考预算（毫秒）与单次寻路节点预算（0 = 不限）。
		"monsterThinkBudgetMs": AI_MONSTER_THINK_BUDGET_MS,
		"monsterPathNodeBudget": AI_MONSTER_PATH_NODE_BUDGET,
		"NPCWALKSPEEDSCALE": NPC_WALK_SPEED_SCALE,
		"npcSocialScanRadius": 12.0,
		"npcPauseOnDialogue": true,
		"npcDialogueResumeBuffer": NPC_AI_RESUME_BUFFER,
		"npc_dialogue_event_ttl": AI_DIALOGUE_EVENT_TTL_DEFAULT,
		"npcDefaultAi": "城镇日常_bt",
		"modulation": {
			"angerSpeedBonus": AI_MOD_ANGER_SPEED_DEFAULT,
			"fearSpeedBonus": AI_MOD_FEAR_SPEED_DEFAULT,
			"angerWanderRadiusBonus": AI_MOD_ANGER_RADIUS_DEFAULT,
		},
	}
	if FileAccess.file_exists(path):
		var _raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if _raw is Dictionary:
			var _data: Dictionary = _raw
			if _data.has("enabled") and (_data["enabled"] is bool):
				_settings["enabled"] = _data["enabled"]
			for _key in ["nearDecisionInterval", "farDecisionInterval",
					"viewHysteresisCells", "perceiveRadiusCells",
					"monsterThinkBudgetMs", "monsterPathNodeBudget",
					"NPCWALKSPEEDSCALE", "npcSocialScanRadius", "npcDialogueResumeBuffer",
					"npc_dialogue_event_ttl"]:
				if _data.has(_key) and (_data[_key] is int or _data[_key] is float):
					_settings[_key] = _data[_key]
			if _data.has("npcPauseOnDialogue") and _data["npcPauseOnDialogue"] is bool:
				_settings["npcPauseOnDialogue"] = _data["npcPauseOnDialogue"]
			if _data.has("npcDefaultAi"):
				_settings["npcDefaultAi"] = str(_data["npcDefaultAi"])
			var _mod: Variant = _data.get("modulation", null)
			if _mod is Dictionary:
				var _target: Dictionary = _settings["modulation"]
				for _key in ["angerSpeedBonus", "fearSpeedBonus", "angerWanderRadiusBonus"]:
					if (_mod as Dictionary).has(_key) \
							and ((_mod as Dictionary)[_key] is int or (_mod as Dictionary)[_key] is float):
						_target[_key] = (_mod as Dictionary)[_key]
	aiLod = _settings
	aiLodHysteresis = maxi(int(_settings.get("viewHysteresisCells", AI_LOD_HYSTERESIS_DEFAULT)), 0)
	return aiLod


## AI LOD 档位判定：0=视野内（近档每拍决策），1=视野外（远档降频）。
## 进入视野按视口格矩形（WorldLogic.VisibleCellRect margin 0）；离开视野按外扩
## view_hysteresis_cells 的矩形（滞回防抖：贴边进出不翻档）。was_near 是执行器记的
## 上一拍档位。第三档（渲染范围外）不在这里判：怪执行器出活跃窗由
## _monster_mod._sync_monster_brains 收掉（回池，已有）；NPC 无回池，远档已覆盖降智口径。
func AiViewTier(cell: Vector2i, wasNear: bool) -> int:
	if cell.x < 0:
		return 1
	if mapRoot == null or mapClip == null:
		return 0
	if WORLD_LOGIC.VisibleCellRect(mapRoot.position, mapClip.size, mapW, mapH, TILE,
			cameraZoom, 0).has_point(cell):
		return 0
	if wasNear and WORLD_LOGIC.VisibleCellRect(mapRoot.position, mapClip.size, mapW, mapH,
			TILE, cameraZoom, aiLodHysteresis).has_point(cell):
		return 0
	return 1


## 感知 fear 事件源（2026-11-14 定案）：世界 1Hz 拍逐 NPC 做英雄接近的边缘检测。
## 逐件判定在 npc_brain.tick_perception（执行器层），这里只排班；AIMgr 没装时执行器内落空。
func TickNpcPerception() -> void:
	if npcBrain == null or npcUnits.is_empty():
		return
	if sim != null:
		sim.TickNpcPerception(npcUnits)
		return
	for _key in npcUnits.keys():
		npcBrain.TickPerception(npcUnits[_key])


## 目睹开战（2026-11-14 定案）：开战位置取英雄格（战斗必在英雄身边开打，请求里没有坐标），
## 感知半径内的 NPC 同样发一次 attacked；逐件判定在 npc_brain.perceive_battle。
func NpcWitnessBattle() -> void:
	if npcBrain == null or npcUnits.is_empty():
		return
	var _at: Vector2i = heroCell
	if _at.x < 0:
		return
	if sim != null:
		sim.NpcWitnessBattle(npcUnits, _at)
		return
	for _key in npcUnits.keys():
		npcBrain.PerceiveBattle(npcUnits[_key], _at)


## 收尾：退树时收走 AI 大脑与气泡（组合根按序调用，先于音频收尾）。
func Teardown() -> void:
	if sim != null:
		sim.DisposeNpcAI()
	npcBrain = null
	if npcSpeech != null:
		npcSpeech.clear()
		npcSpeech = null


func SetupNpcBrain() -> void:
	var _npcSettings := AiSettings()
	npcWalkScale = float(_npcSettings.get("NPCWALKSPEEDSCALE", NPC_WALK_SPEED_SCALE))
	npcPauseOnDialogue = bool(_npcSettings.get("npcPauseOnDialogue", true))
	npcResumeBuffer = float(_npcSettings.get("npcDialogueResumeBuffer", NPC_AI_RESUME_BUFFER))
	var _world = NPC_WORLD.new()
	_world.HeroCell = func() -> Vector2i:
		return heroCell
	_world.path = func(from_cell: Vector2i, to_cell: Vector2i) -> Array:
		return fnFindPath.call(from_cell, to_cell)
	_world.solid = func(cell: Vector2i) -> bool:
		return grid.is_point_solid(cell)
	_world.occupied = func(cell: Vector2i) -> bool:
		return objectStore.has(cell)
	_world.MapSize = func() -> Vector2i:
		return Vector2i(mapW, mapH)
	# 时钟两条：顶部时钟的小数小时与昼夜判定；没接（表没活）按正午/白天兜底，
	# 和拆件前 _npc_ctx 的缺省一致（怪门面同两条，缺省哨兵不同：那边 -1 表示没接）。
	_world.NowHour = func() -> float:
		if not ClockMgr.IsLive() or clock == null:
			return 12.0
		return float(clock.TimeHours())
	_world.IsDay = func() -> bool:
		if not ClockMgr.IsLive() or clock == null:
			return true
		return bool(clock.IsDay())
	_world.InRain = func(cell: Vector2i) -> bool:
		return fnCellInRain.call(cell)
	# 数据缓存：世界每秒刷一份快照，执行器读缓存不扫仓库（与怪门面同口径）。
	_world.items = func() -> Dictionary:
		return aiItemsCache
	_world.quests = func() -> Dictionary:
		return aiQuestsCache
	_world.QuestIds = func() -> Array:
		return NpcQuestIds()
	# 交谈请求发布：执行器只组 payload，Kernel.Events 只许视图碰（2026-11-14 lodfix 门面定案）。
	_world.talk = func(payload: Dictionary) -> void:
		Kernel.Events.Dispatch(Topics.NPC_TALK_REQUESTED, payload)
	# 社交近邻（2026-11-15）：执行器只做“最近谁/多远”，这里出快照；
	# angry 走情绪层当前情绪（阈值仍由 emotions.json 定），隐藏中的 NPC 不进快照。
	_world.NpcScan = func(cell: Vector2i, radius: float) -> Array:
		var _out: Array = []
		if cell.x < 0:
			return _out
		for _rawKey in npcUnits.keys():
			var _unit: Dictionary = npcUnits[_rawKey]
			if bool(_unit.get("hidden", false)):
				continue
			var _unitCell: Vector2i = _unit.get("cell", Vector2i(-1, -1))
			if _unitCell.x < 0:
				continue
			var _dist := Vector2(_unitCell - cell).length()
			if _dist > radius:
				continue
			var _angry := false
			if AIMgr.IsLive() and AIMgr.Instance.has_method("CurrentEmotion"):
				_angry = str(AIMgr.Instance.CurrentEmotion(NpcActor(_unit))) == "angry"
			var _obj: Dictionary = _unit.get("obj", {})
			_out.append({
				"id": str(_rawKey),
				"variant": str(_obj.get("variant", "")),
				"cell": _unitCell,
				"dist": _dist,
				"angry": _angry,
				"name": str(_obj.get("name", "")),
			})
		return _out
	# 可破坏物快照：只认仓库里的 prop（建筑/树/石灯都在内）；锚点距离，不展开占地。
	_world.PropScan = func(cell: Vector2i, radius: float) -> Array:
		var _out: Array = []
		if cell.x < 0 or objectStore == null:
			return _out
		# 按格索引扫一个方框，不遍历整张图的物件表（每帧每个 NPC 都要取一次 ctx）。
		var _span := int(ceilf(radius))
		var _byCell: Dictionary = objectStore.ByCell()
		for _dy in range(-_span, _span + 1):
			for _dx in range(-_span, _span + 1):
				var _objCell := cell + Vector2i(_dx, _dy)
				var _raw: Variant = _byCell.get(_objCell, null)
				if not (_raw is Dictionary):
					continue
				var _obj: Dictionary = _raw
				if str(_obj.get("type", "")) != "prop":
					continue
				var _dist := Vector2(_objCell - cell).length()
				if _dist > radius:
					continue
				_out.append({
					"id": str(_obj.get("id", "")),
					"cell": _objCell,
					"dist": _dist,
					"variant": str(_obj.get("variant", "")),
				})
		return _out
	# 跨 NPC 情绪事件：执行器只组 payload，事件总线只许视图碰（EMOTION_EVENT 已有消费端）。
	_world.EmotionEvent = func(payload: Dictionary) -> void:
		Kernel.Events.Dispatch(Topics.EMOTION_EVENT, payload)
	# 金币：数据模块没装/无接口按 0（执行器经门面 gold 取，DataMgr 只许视图碰）。
	_world.gold = func() -> int:
		if not DataMgr.IsLive():
			return 0
		var _data = DataMgr.Instance
		if _data == null or not _data.has_method("GetCurrency"):
			return 0
		return int(_data.GetCurrency("gold"))
	# 转向走视图私有口径：翻贴图还要同步黄环，执行器只发方向。
	_world.SetFacing = func(_unit: Dictionary, direction: int) -> void:
		SetNpcFacing(_unit, direction)
	# 遮挡判定三件套：物件层子件 / 谁画在谁前面 / alpha 采样，全是视图的绘制私有算法。
	_world.ObjectChildren = func() -> Array:
		return objectsMod.ObjectChildrenFlat()
	_world.DrawsInFront = func(occ: Control, token: Control) -> bool:
		return DrawsInFront(occ, token)
	_world.AlphaAt = func(texture: Texture2D, drawn: Rect2, local: Vector2) -> float:
		return objectsMod.AlphaAt(texture, drawn, local)
	# AI LOD 档位判定：执行器带上一拍档位进来，滞回（进=视口矩形/离=外扩矩形）在视图侧。
	_world.ViewTier = func(cell: Vector2i, was_near: bool) -> int:
		return AiViewTier(cell, was_near)
	# actor uid 的世界实例前缀与 token 逻辑尺寸：拆件前用 get_instance_id()/HERO_SIZE，值不变。
	_world.ViewId = get_instance_id()
	_world.HeroSize = HERO_SIZE
	# 同一条随机序列：视图与执行器共用 _npc_rng，和拆件前完全一样。
	_world.rng = npcRng
	if sim != null:
		sim.SetupNpcAI(_world, AiSettings())
		npcBrain = sim.NPC_BRAIN()
	else:
		npcBrain = NPC_BRAIN.new()
		npcBrain.Setup(_world)
		npcBrain.ApplySettings(AiSettings())
	# 对话事件投递由视图灌门面；TTL 走同一份配置（投递时记入黑板，逻辑拍只推时钟）。
	var _dialogueTtl := maxf(float(AiSettings().get(
			"npc_dialogue_event_ttl", AI_DIALOGUE_EVENT_TTL_DEFAULT)), 0.0)
	_world.DialogueEventTtl = _dialogueTtl
	_world.DeliverEvent = func(target_actor: Dictionary, event_id: String,
			source_actor: Dictionary, expects_response: bool) -> bool:
		if not AIMgr.IsLive():
			return false
		return bool(AIMgr.Instance.DeliverEvent(target_actor, event_id, source_actor,
				target_actor, expects_response, _dialogueTtl))
	# say 显示闭包：转调对白层按 ID 取词/显示；执行器只读返回的 expects_response。
	_world.SayLine = func(speaker_id: String, line_id: String, target_id: String) -> Dictionary:
		return npcSpeech.SayLine(speaker_id, line_id, target_id) if npcSpeech != null else {}
	_world.ActorOfNpc = func(npc_id: String) -> Dictionary:
		var _targetUnit: Dictionary = npcUnits.get(npc_id, {})
		if _targetUnit.is_empty():
			return {}
		return npcBrain.NpcActor(_targetUnit)
	_world.NpcIdOfUid = func(uid: String) -> String:
		# actor uid 形如 npc:<view_id>:<id>，取最后一段；不是本世界的 uid 给空。
		var _prefix := "npc:%d:" % get_instance_id()
		return uid.trim_prefix(_prefix) if uid.begins_with(_prefix) else ""


func SetupNpcUnits() -> void:
	npcUnits.clear()
	npcRng.randomize()
	if objectStore == null or objectsLayer == null:
		return
	npcGround = MEDIUM_GROUND.new()
	npcGround.bind(grid, mapW, mapH)
	var _npcs := GEN.LoadNpcs()
	for _raw in objectStore.all():
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		if str(_obj.get("type", "")) != "npc":
			continue
		var _row := GEN.NpcOf(_npcs, str(_obj.get("variant", "")))
		if _row.is_empty():
			continue
		var _cell: Vector2i = objectStore.CellOf(_obj)
		if _cell.x < 0:
			continue
		var _token := BuildNpcToken(_row)
		_token.position = fnHeroPos.call(_cell)
		objectsLayer.add_child(_token)
		var _model := LOCOMOTION_MODEL.FromUnit({})
		var _walk: Dictionary = _model["byMode"]["ground"]["tiers"]["walk"]
		_walk["speed"] = (heroSpeedPx if heroSpeedPx > 0.0 else HERO_SPEED_PX) \
			* npcWalkScale
		var _control = CLICK_CONTROL.new()
		_control.Setup(_model, {"ground": npcGround}, _cell,
			func(c: Vector2i) -> Vector2: return fnHeroPos.call(c),
			_token.position,
			func(p: Vector2) -> Vector2i:
				var _feet := p + Vector2(HERO_SIZE.x * 0.5, HERO_SIZE.y - 6.0)
				return WORLD_LOGIC.CellAt(_feet, mapW, mapH, TILE))
		var _unit := {
			"obj": _obj, "row": _row, "token": _token, "sprite": _token.get_meta("sprite", null),
			"control": _control, "cell": _cell, "home": _cell, "facing": 0,
			# 立绘朝向（NPC 表 art_face，缺省向左）：朝右画的图翻面方向要取反。
			"facesRight": str(_row.get("artFace", "left")).strip_edges().to_lower() == "right",
			"timer": npcRng.randf_range(0.6, 3.2), "walking": false,
			"aiPaused": false,
			# 交互按住：玩家在身边就一直站住，离开 resume_buffer 秒后才继续原 AI。
			"holdByPlayer": false, "holdWait": 0.0,
			# 情绪调制走速的基准与模型引用：执行器每拍把 walk.speed 写回 基准×乘数。
			"model": _model, "walkSpeedBase": float(_walk["speed"]),
			# LOD 档位（unit 带上一拍档位进来算滞回）与决策节拍累计。
			"aiViewNear": false, "aiAskAcc": 0.0,
			# 感知 fear 事件源的边缘状态：进入感知半径发一次，离开半径+2 格才复位。
			"percepArmed": true,
			# 日常 AI：图 id 与运行态（状态/时间/动作/停留/重算/目标点/随机值）
			"ai": NpcAiIdOf(_obj, _row),
			"aiState": "", "aiKind": "", "aiStateTime": 0.0,
			"aiIdle": 0.0, "aiRepath": 0.0,
			"aiAction": {}, "gotoTarget": Vector2i(-1, -1),
			"aiPoints": [], "aiPatrolI": 0, "aiPoint": Vector2i(-1, -1),
			"aiActLeft": 0.0, "aiRoll": 0.0, "talkFired": false,
		}
		npcUnits[str(_obj.get("id", ""))] = _unit
		BuildNpcXray(_unit)


## NPC 黄色透视环：和玩家白环共用同一份轮廓补齐算法，只换颜色与宿主。
## 环单独挂在物件层上方，否则被树冠/山体盖住时描边也跟着看不见。
## 不遍历其它角色类型：怪物、敌人和将来敌对玩家都不在这里，天然没有高亮。
func BuildNpcXray(unit: Dictionary) -> void:
	var _sprite := unit.get("sprite") as TextureRect
	var _token := unit.get("token") as Control
	if _sprite == null or _token == null or mapRoot == null:
		return
	# 敌对的“NPC 类型”也不给黄环：将来网络游戏的敌对玩家若走 npc 表，这里直接挡掉。
	var _obj: Dictionary = unit.get("obj", {})
	if bool(_obj.get("hostile", false)):
		return
	var _faction := str(_obj.get("faction", ""))
	if _faction == "enemy" or _faction == "hostile":
		return
	var _texture := _sprite._texture
	if _texture == null:
		return
	var _layer := Control.new()
	_layer.name = "NpcXray"
	_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.size = _sprite.size
	_layer.z_index = HERO_XRAY_Z
	mapRoot.add_child(_layer)
	var _ring: TextureRect = heroMod.MakeOutlineRect(_sprite.size, _texture)
	var _material: ShaderMaterial = heroMod.MakeOutlineMaterial(_ring.size)
	_material.set_shader_parameter("glowColor", NPC_GLOW_COLOR)
	_ring._material = _material
	_ring.visible = false
	_layer.add_child(_ring)
	unit["xrayLayer"] = _layer
	unit["xrayRing"] = _ring
	unit["xrayMat"] = _material
	unit["xrayOn"] = false
	unit["occPoints"] = BuildNpcPoints(_sprite, _texture)
	SyncNpcXray(unit)


## 和英雄一样按立绘实际绘制矩形取网格点，跳过透明像素；NPC 立绘是静态一张图，
## 不做实时合成，只在翻面时镜像采样点。
func BuildNpcPoints(sprite: TextureRect, texture: Texture2D) -> PackedVector2Array:
	var _points := PackedVector2Array()
	var _drawn: Rect2 = fnFitTexture.call(sprite.size, texture, Vector2.ZERO)
	var _pivot := sprite.pivot_offset
	var _artScale := sprite.scale
	var _cols := 3
	var _rows := 4
	for _gy in range(_rows):
		for _gx in range(_cols):
			var _local: Vector2 = _drawn.position + Vector2(
				(float(_gx) + 0.5) / float(_cols), (float(_gy) + 0.5) / float(_rows)) * _drawn.size
			if objectsMod.AlphaAt(texture, _drawn, _local) <= 0.35:
				continue
			_points.append(sprite.position + _pivot + (_local - _pivot) * _artScale)
	if _points.is_empty():
		_points.append(sprite.position + _pivot)
	return _points


## 环的位置/缩放/轴心/翻面每帧照 NPC 立绘抄一遍；NPC 走动时黄环不会漂。
func SyncNpcXray(unit: Dictionary) -> void:
	var _layer := unit.get("xrayLayer") as Control
	var _token := unit.get("token") as Control
	var _sprite := unit.get("sprite") as TextureRect
	if _layer == null or _token == null or _sprite == null:
		return
	if not is_instance_valid(_layer) or not is_instance_valid(_token) or not is_instance_valid(_sprite):
		return
	_layer.position = _token.position + _sprite.position
	_layer.scale = _sprite.scale
	_layer.pivot_offset = _sprite.pivot_offset
	var _ring := unit.get("xrayRing") as TextureRect
	if _ring != null:
		_ring.flip_h = _sprite.flip_h


## 只对 NPC 自己身上的采样点做遮挡判定；敌人 token 没有这层挂件，不会跟着亮。
func UpdateNpcOcclusion(unit: Dictionary) -> void:
	SetNpcGlow(unit, NpcOccluded(unit))


## 逻辑在 npc_brain.gd（拆件定案）：这里薄转发保住旧调用面（探针/黄环同步按名调）。
func NpcOccluded(unit: Dictionary) -> bool:
	return npcBrain.NpcOccluded(unit)


## 按当前像素下沿判断“谁画在谁前面”，和 _objects_mod.resort_sprites 的同一套口径。
## 不能只看 token.z_index：NPC 每走一格不重排 z，走过后 z 会停在旧值，
## 黄环就会在她已经走到树前面时还亮着。同下沿时 X 更小的后画（在更前面）。
func DrawsInFront(occ: Control, token: Control) -> bool:
	var _occY := occ.position.y + occ.size.y
	var _npcY := token.position.y + token.size.y
	if _occY < _npcY - 0.5:
		return false
	if _occY > _npcY + 0.5:
		return true
	var _occX := occ.position.x + occ.size.x * 0.5
	var _npcX := token.position.x + token.size.x * 0.5
	return _occX <= _npcX


func SetNpcGlow(unit: Dictionary, on: bool) -> void:
	var _material := unit.get("xrayMat") as ShaderMaterial
	var _ring := unit.get("xrayRing") as TextureRect
	if _material == null or _ring == null:
		return
	if on == bool(unit.get("xrayOn", false)):
		return
	unit["xrayOn"] = on
	var _tween: Tween = unit.get("xrayTween")
	if _tween != null and _tween.is_valid():
		_tween.kill()
	var _current := float(_material.get_shader_parameter("strength"))
	if on and is_instance_valid(_ring):
		_ring.show()
	_tween = create_tween()
	_tween.tween_method(
		func(value: float) -> void: _material.set_shader_parameter("strength", value),
		_current, 1.0 if on else 0.0, 0.18
	)
	if not on:
		_tween.tween_callback(_ring.hide)
	unit["xrayTween"] = _tween


func BuildNpcToken(row: Dictionary) -> Control:
	var _token := Control.new()
	_token.size = HERO_SIZE
	_token.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var _shadow := TextureRect.new()
	_shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shadow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shadow.stretch_mode = TextureRect.STRETCH_SCALE
	_shadow._texture = heroMod.SoftShadowTexture()
	_shadow.size = Vector2(80.0, 22.0)
	_shadow.position = Vector2((HERO_SIZE.x - 80.0) * 0.5, 136.0)
	_shadow.modulate = Color(1.0, 1.0, 1.0, 0.9)
	_token.add_child(_shadow)
	var _texture: Texture2D = null
	var _path := str(row.get("portrait", ""))
	if not _path.is_empty():
		_texture = Kernel.Assets.LoadTexture(_path)
	if _texture == null:
		_texture = Kernel.Assets.LoadIcon("knight-banner")
	var _sprite: TextureRect = heroMod.MakeHeroLayer(_texture, Vector2(4, 2),
		Vector2(HERO_SIZE.x - 8, HERO_SIZE.y - 22))
	_sprite.pivot_offset = Vector2(_sprite.size.x * 0.5, _sprite.size.y)
	_sprite.scale = Vector2(HERO_ART_SCALE, HERO_ART_SCALE)
	_token.add_child(_sprite)
	_token.set_meta("sprite", _sprite)
	return _token


## 每帧：控制器先走，token 跟像素位置；跨格才改仓库格（交互靠它）。
## 空闲且计时到 → AI 在出生格 3 格内挑一格，走玩家同一条 WorldLogic 寻路。
## 普通面板不再停 NPC；对话中的单个 NPC 仍由 DIALOGUE_STARTED/ENDED 暂停。
func TickNpcUnits(delta: float) -> void:
	if not loaded or npcUnits.is_empty():
		return
	npcOcclusionTimer -= delta
	var _checkOcclusion: bool = npcOcclusionTimer <= 0.0
	if _checkOcclusion:
		npcOcclusionTimer = NPC_OCCLUSION_INTERVAL
	for _key in npcUnits.keys():
		var _unit: Dictionary = npcUnits[_key]
		var _control = _unit["control"]
		var _token := _unit["token"] as Control
		if _control == null or _token == null or not is_instance_valid(_token):
			continue
		_control.tick(delta)
		_token.position = _control.position()
		SyncNpcXray(_unit)
		if _checkOcclusion:
			UpdateNpcOcclusion(_unit)
		# 交互开着：默认硬暂停（aiSettings.npc_pause_on_dialogue）；关掉后由行为图的
		# dialogue_active 分支决定对话中做什么，对话状态只作 ctx 输入。
		# 交互按住：玩家在 NPC_PLAYER_HOLD_RANGE 格内就一直站住；
		# 离开后数满 resume_buffer 秒才恢复原 AI（ai_state 未清，继续之前的日常图）。
		if bool(_unit.get("holdByPlayer", false)):
			var _heroCell: Vector2i = heroCell
			var _unitCell: Vector2i = _unit.get("cell", Vector2i(-1, -1))
			var _near: bool = _heroCell.x >= 0 and _unitCell.x >= 0 \
				and maxi(absi(_heroCell.x - _unitCell.x), absi(_heroCell.y - _unitCell.y)) \
					<= NPC_PLAYER_HOLD_RANGE
			if _near:
				_unit["holdWait"] = npcResumeBuffer
			else:
				_unit["holdWait"] = float(_unit.get("holdWait", npcResumeBuffer)) - delta
				if float(_unit["holdWait"]) <= 0.0:
					_unit["holdByPlayer"] = false
					_unit["holdWait"] = 0.0
					_unit["aiPaused"] = false
					_unit["walking"] = false
					_unit["timer"] = 0.0
		if bool(_unit.get("aiPaused", false)) and npcPauseOnDialogue:
			_unit["walking"] = false
			continue
		var _moving: bool = _control.IsMoving()
		if _moving:
			var _seg: Dictionary = _control.SegmentCells()
			if not _seg.is_empty():
				SetNpcFacing(_unit, WORLD_LOGIC.FacingDir(_seg["from"], _seg["to"]))
		elif bool(_unit.get("walking", false)):
			_unit["walking"] = false
			_unit["timer"] = npcRng.randf_range(1.2, 3.8)
			# 闲逛走到点后歇一下（时长由动作的 pause 参数定）。
			if str(_unit.get("aiKind", "")) == "wander":
				_unit["aiIdle"] = NpcPauseOf(_unit)
		_unit["walking"] = _moving
		var _cell: Vector2i = _control.CurrentCell()
		if _cell != _unit["cell"]:
			var _oldCell: Vector2i = _unit["cell"]
			# 只推进逻辑格；推不动（压到建筑/别的 NPC）就中止这条路回原格，
			# 绝不能把 old_cell 上的建筑当成 NPC 搬走。NPC 挪格不封格（seal=false）。
			if not sim.MoveObject(_unit["obj"], _oldCell, _cell, false):
				var _backPos: Vector2 = fnHeroPos.call(_oldCell)
				_control.abort()
				_control.adopt(_backPos, _oldCell)
				_token.position = _backPos
				_unit["timer"] = npcRng.randf_range(1.0, 2.2)
				_unit["walking"] = false
				continue
			_unit["cell"] = _cell
			# 不为 NPC 每步整层重排 z：物件件的层序缓存和视图全排序交替写会把
			# 建筑/树的层序反复顶回旧值，看起来像建筑在飘/闪。NPC token 的下沿 z
			# 留到下一次正常 _objects_mod.resort_sprites（英雄换格等）一起校准。
		if _moving:
			continue
		TickNpcAi(_unit, delta)
	# NPC 之间的层序：每帧按脚下位置做局部交换（不是整层重排），避免两个人交错时
	# 互相当对方是空气；与 NPC 每步不整层重排的定案兼容。
	SortNpcZ()


## NPC token 之间按位置校正 z：下沿 Y 大的在前；同高时 X 小的在前（与 _objects_mod.resort_sprites 同口径）。
## 只交换 NPC 自己的 z 槽，不动物件层顺序；隐藏/无效 token 跳过。
func SortNpcZ() -> void:
	var _tokens: Array = []
	for _rawKey in npcUnits.keys():
		var _unit: Dictionary = npcUnits[_rawKey]
		if bool(_unit.get("hidden", false)):
			continue
		var _token := _unit.get("token") as Control
		if _token != null and is_instance_valid(_token) and _token.visible:
			_tokens.append(_token)
	if _tokens.size() < 2:
		return
	for _i in range(_tokens.size()):
		for _j in range(_i + 1, _tokens.size()):
			var _a := _tokens[_i] as Control
			var _b := _tokens[_j] as Control
			var _aY := _a.position.y + _a.size.y
			var _bY := _b.position.y + _b.size.y
			var _aFront := false
			if _aY > _bY + 0.5:
				_aFront = true
			elif absf(_aY - _bY) <= 0.5:
				var _aX := _a.position.x + _a.size.x * 0.5
				var _bX := _b.position.x + _b.size.x * 0.5
				_aFront = _aX <= _bX
			if _aFront and _a.z_index < _b.z_index:
				var _tmp := _a.z_index
				_a.z_index = _b.z_index
				_b.z_index = _tmp
			elif not _aFront and _a.z_index > _b.z_index:
				var _tmp2 := _a.z_index
				_a.z_index = _b.z_index
				_b.z_index = _tmp2


## NPC 的 AI 图 id：物件 ai > NPC 表行 ai > 默认日常图（逻辑在 npc_brain.gd，薄转发）。
func NpcAiIdOf(obj: Dictionary, row: Dictionary) -> String:
	return npcBrain.NpcAiIdOf(obj, row)


## 每拍向 AI 服务要一次意图，把动作翻成“挑目标格 -> 现有 ClickControl 寻路”。
## 没有 AI 结果时回退旧的随机散步，保证 NPC 不会站死。
## 逻辑在 npc_brain.gd（拆件定案）：这里薄转发保住旧调用面（探针/每拍单元循环按名调）。
func TickNpcAi(unit: Dictionary, delta: float) -> void:
	if sim != null:
		sim.TickNpcAI(unit, delta)
		return
	npcBrain.TickNpcAi(unit, delta)


## 没有 AI 结果时的旧行为：计时到就在出生格 3 格内挑一格（保证 NPC 照样活着）。
func NpcAiFallback(unit: Dictionary, delta: float) -> void:
	if sim != null:
		sim.NpcAiFallback(unit, delta)
		return
	npcBrain.NpcAiFallback(unit, delta)


## 让控制器走一条到目标格的路；路径占用/不可达返回 false（调用方设冷却）。
func NpcWalkTo(unit: Dictionary, target: Vector2i) -> bool:
	return npcBrain.NpcWalkTo(unit, target)


## 日常 AI 的 actor：uid 带世界实例前缀，行为树进度按 uid 记账。
func NpcActor(unit: Dictionary) -> Dictionary:
	return npcBrain.NpcActor(unit)


## 日常 AI 的 ctx：距离按格（欧氏），时钟走顶部时钟，dialogue 记“正在对话”。
func NpcCtx(unit: Dictionary) -> Dictionary:
	return npcBrain.NpcCtx(unit)


func NpcActionPoint(action: Dictionary) -> Vector2i:
	return npcBrain.NpcActionPoint(action)


## NPC ctx.gold：世界玩家的金币（数据模块没装/无接口按 0）。
func NpcGold() -> int:
	return npcBrain.NpcGold()


## 背包计数快照：def_id -> qty（DataMgr 没装给空字典）。
## 2026-11-14 lodfix 门面定案：DataMgr 只许视图碰，构建逻辑从 npc_brain 搬回视图
##（此前 npc_brain 直调 DataMgr，--script 探针编译挂 Kernel/DataMgr 同根因）。
func BuildItemCounts() -> Dictionary:
	var _out: Dictionary = {}
	if not DataMgr.IsLive():
		return _out
	var _data = DataMgr.Instance
	if _data == null or not _data.has_method("AllStacks"):
		return _out
	for _raw in _data.AllStacks():
		if not (_raw is Dictionary):
			continue
		var _stack: Dictionary = _raw
		var _defId := str(_stack.get("defId", "")).strip_edges()
		if _defId.is_empty():
			continue
		_out[_defId] = int(_out.get(_defId, 0)) + int(_stack.get("qty", 0))
	return _out


## 任务状态快照：quest_id -> 0 未接 / 1 可接 / 2 已完成（QuestMgr 只许视图碰，同上搬回）。
func BuildQuestStates() -> Dictionary:
	var _out: Dictionary = {}
	for _rawId in NpcQuestIds():
		var _questId := str(_rawId)
		var _state := 0
		if QuestMgr.QuestComplete(_questId):
			_state = 2
		elif QuestMgr.QuestAvailable(_questId):
			_state = 1
		_out[_questId] = _state
	return _out


## 任务 ID 表懒加载（原 _build_quest_states 的缓存口径原样保留）：缓存空才读盘，
## 读一次随世界常驻；执行器经门面 quest_ids 闭包取这份缓存。
func NpcQuestIds() -> Array:
	if questIdsCache.is_empty():
		questIdsCache = LoadQuestIds()
	return questIdsCache


## 任务 ID 表只读一次（内容表随包走；读不到就空表，quest_state 自然落空）。
func LoadQuestIds() -> Array:
	var _out: Array = []
	var _path := "res://Assets/Config/data/quests.json"
	if not FileAccess.file_exists(_path):
		return _out
	var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(_path))
	if not (_parsed is Array):
		return _out
	for _row in _parsed:
		if _row is Dictionary:
			var _questId := str((_row as Dictionary).get("id", "")).strip_edges()
			if not _questId.is_empty():
				_out.append(_questId)
	return _out


func NpcNum(raw: Variant, fallback: float) -> float:
	return npcBrain.NpcNum(raw, fallback)


## 闲逛的停留时长：动作 pause 参数（[min,max] 或数字），缺省 1.2–3.2 秒。逻辑在 npc_brain.gd。
func NpcPauseOf(unit: Dictionary) -> float:
	return npcBrain.NpcPauseOf(unit)


## 多点巡逻：按点列循环走，每到一个点歇 wait 秒。逻辑在 npc_brain.gd，薄转发。
func TickNpcPatrol(unit: Dictionary) -> void:
	npcBrain.TickNpcPatrol(unit)


## 驻点：走到点位站住；主角进警戒半径就转向（只转向）。逻辑在 npc_brain.gd，薄转发。
func TickNpcGuard(unit: Dictionary) -> void:
	npcBrain.TickNpcGuard(unit)


## 转向：指定点/主角；站住只翻朝向。逻辑在 npc_brain.gd，薄转发。
func TickNpcFace(unit: Dictionary) -> void:
	npcBrain.TickNpcFace(unit)


## 定时生活动作（坐/睡/工作/吃/用物件）：可选点位先走，站住计时，计时到重来一轮。
## 逻辑在 npc_brain.gd，薄转发。
func TickNpcTimed(unit: Dictionary, fallback: Vector2) -> void:
	npcBrain.TickNpcTimed(unit, fallback)


## 进入生活动作：头顶动作字 Label + 睡觉暗化。重复进入会先清旧标记。
## 逻辑在 npc_brain.gd（拆件定案；LIFE_ACTION_MARKS/LIFE_SLEEP_DIM 一并搬走），薄转发。
func NpcLifeVisualEnter(unit: Dictionary, kind: String) -> void:
	npcBrain.NpcLifeVisualEnter(unit, kind)


## 离开生活动作：清动作字、恢复明暗。状态切走 / AI 回落兜底时都调。薄转发。
func NpcLifeVisualExit(unit: Dictionary) -> void:
	npcBrain.NpcLifeVisualExit(unit)


## 交谈：主角在 dist 内发一次 NPC_TALK_REQUESTED；同一状态只发一次，随后站住转向。
## 逻辑在 npc_brain.gd，薄转发。
func TickNpcTalk(unit: Dictionary) -> void:
	npcBrain.TickNpcTalk(unit)


func NpcFaceTo(unit: Dictionary, target: Vector2i) -> void:
	npcBrain.NpcFaceTo(unit, target)


## props 里的格子坐标；缺失/区间给 (-1,-1)。逻辑在 npc_brain.gd，薄转发。
func NpcPoint(action: Dictionary) -> Vector2i:
	return npcBrain.NpcPoint(action)


## props 里的点列：[[x,y],...] 或 [{x,y},...]。逻辑在 npc_brain.gd，薄转发。
func NpcPoints(action: Dictionary) -> Array:
	return npcBrain.NpcPoints(action)


## 动作的时长：duration 数字或 [min,max]，缺省在 fallback 区间里摇。逻辑在 npc_brain.gd，薄转发。
func NpcDuration(action: Dictionary, fallback: Vector2) -> float:
	return npcBrain.NpcDuration(action, fallback)


## 区间/数字抽值：数字原样，[min,max] 摇一枪，缺失用 fallback 区间。逻辑在 npc_brain.gd，薄转发。
func NpcRange(raw: Variant, fallback: Vector2) -> float:
	return npcBrain.NpcRange(raw, fallback)


func NpcPickTarget(unit: Dictionary, radius := 3) -> Vector2i:
	return npcBrain.NpcPickTarget(unit, radius)


# ------------------------------------------------------------------ 怪物世界 AI（按 JSON 执行）

## 执行器共用的世界门面：怪执行器不认视图，只走这里的 Callable。
## 挪格这一条把"仓库落账 + 网格封格随动"合成一次——怪格是封死的，走完旧格要放开、新格要封上。
## 交互按住：站住、撤销脚下的路，等玩家离开 NPC_PLAYER_HOLD_RANGE 格后再数 resume_buffer 秒
## 才放行（_tick_npc_units 的 hold 段负责倒计时）。aiSettings.npc_pause_on_dialogue 关掉时
## 按配置不按住，由行为图的 dialogue_active 分支自己决定对话中做什么。
func HoldNpcForPlayer(unit: Dictionary) -> void:
	if unit.is_empty() or not npcPauseOnDialogue:
		return
	unit["aiPaused"] = true
	unit["holdByPlayer"] = true
	unit["holdWait"] = npcResumeBuffer
	unit["walking"] = false
	unit["timer"] = 0.0
	var _control = unit.get("control")
	if _control != null and _control.IsMoving():
		_control.abort()


## 任何 NPC 交互请求（对话 / 直接触发商店·传授 / NPC 主动搭话）都先按住：
## 面板开着时不许走，玩家离开后 5 秒再继续原 AI。
func OnNpcTalkRequested(payload: Variant = null) -> void:
	HoldNpcForPlayer(NpcUnitFromPayload(payload))


func OnDialogueStarted(payload: Variant = null) -> void:
	var _unit := NpcUnitFromPayload(payload)
	if _unit.is_empty():
		return
	HoldNpcForPlayer(_unit)
	# 情绪层事件源（2026-11-14 定案）：
	# 久别重逢——上次对话隔了 reunion_days 个游戏天再开口，先记一次“重逢”再记“交谈”；
	# 首次见面（没记过天）不算重逢。天数记在 NPC 单位上，跟世界实例走。
	var _today := WorldDay()
	var _lastDay := int(_unit.get("lastTalkDay", -1))
	if AIMgr.IsLive() and AIMgr.Instance.has_method("ApplyEmotionEvent"):
		var _actor := NpcActor(_unit)
		if _today >= 0 and _lastDay >= 0 and _today - _lastDay >= ReunionDays():
			AIMgr.Instance.ApplyEmotionEvent(_actor, "reunion")
		AIMgr.Instance.ApplyEmotionEvent(_actor, "talk")
	if _today >= 0:
		_unit["lastTalkDay"] = _today


func OnDialogueEnded(payload: Variant = null) -> void:
	var _unit := NpcUnitFromPayload(payload)
	if _unit.is_empty():
		return
	# 面板关掉不等于放行：玩家还在身边就继续站住，离开后再等 resume_buffer 秒才恢复原 AI。
	HoldNpcForPlayer(_unit)


## 事件传送：payload {cell: Vector2i}；非法格直接忽略。
func OnEmotionEvent(payload: Variant = null) -> void:
	if not (payload is Dictionary):
		return
	var _eventId := str((payload as Dictionary).get("event", "")).strip_edges()
	if _eventId.is_empty():
		return
	var _unit := NpcUnitFromPayload(payload)
	if _unit.is_empty():
		# object 没带 / 不是同一份引用时按 npc_id 兜底（_npc_units 以 object id 为键）。
		var _npcId := str((payload as Dictionary).get("npcId", "")).strip_edges()
		if not _npcId.is_empty() and npcUnits.has(_npcId):
			_unit = npcUnits[_npcId] as Dictionary
	if _unit.is_empty() or not AIMgr.IsLive() or not AIMgr.Instance.has_method("ApplyEmotionEvent"):
		return
	AIMgr.Instance.ApplyEmotionEvent(NpcActor(_unit), _eventId)
	# 被搭话/被安抚：记下说话方，执行器停住并面向对方（对话不是各说各话）。
	if payload is Dictionary:
		var _sourceId := str((payload as Dictionary).get("sourceId", "")).strip_edges()
		var _focus := float((payload as Dictionary).get("focusSeconds", 0.0))
		if not _sourceId.is_empty() and _focus > 0.0:
			_unit["socialPartner"] = _sourceId
			_unit["socialUntil"] = _focus
			_unit["socialRole"] = "listener"


## 当前游戏天（时钟服务的天数）；时钟没装返回 -1（不判重逢）。
func WorldDay() -> int:
	if not ClockMgr.IsLive() or clock == null or not clock.has_method("DaysElapsed"):
		return -1
	return int(clock.DaysElapsed())


## 久别重逢阈值（emotions.json reunion_days）；AI 层没装按 0 = 不判重逢。
func ReunionDays() -> int:
	if not AIMgr.IsLive() or not AIMgr.Instance.has_method("EmotionReunionDays"):
		return 0
	return int(AIMgr.Instance.EmotionReunionDays())


## 消息 payload → NPC 单位；object 缺了或不是字典就返回空。
func NpcUnitFromPayload(payload: Variant) -> Dictionary:
	if not (payload is Dictionary):
		return {}
	var _objV: Variant = (payload as Dictionary).get("object", null)
	if not (_objV is Dictionary):
		return {}
	return NpcUnitOf(_objV)


## object 字典 → NPC 单位。同一份引用按 id 直接命中；
## 不是同一份再按内容兜底扫一遍（NPC 数量少，扫不贵）。
func NpcUnitOf(obj: Dictionary) -> Dictionary:
	var _key := str(obj.get("id", ""))
	if not _key.is_empty() and npcUnits.has(_key):
		var _unit: Dictionary = npcUnits[_key]
		if _unit.get("obj") == obj:
			return _unit
	for _unitKey in npcUnits.keys():
		var _unit: Dictionary = npcUnits[_unitKey]
		if _unit.get("obj") == obj:
			return _unit
	return {}


func SetNpcFacing(unit: Dictionary, direction: int) -> void:
	if direction == 0 or direction == int(unit.get("facing", 0)):
		return
	unit["facing"] = direction
	var _sprite := unit.get("sprite") as TextureRect
	if _sprite != null:
		# 绝大多数立绘默认朝左（往右走才镜像）；art_face=right 的图整条反过来。
		_sprite.flip_h = (direction > 0) != bool(unit.get("facesRight", false))
	SyncNpcXray(unit)


## 世界头顶气泡层：NPC 的“!”/“...”跟 token 走，静态目标进范围补“...”。
## 敌人不进这张表，所以没有任何头顶挂件（2026-11-12 定案）。
func SetupWorldMarkers() -> void:
	if interaction == null or fogLayer == null or mapRoot == null:
		return
	if worldMarkers != null:
		worldMarkers.clear()
	worldMarkers = WORLD_MARKERS.new()
	worldMarkers.Setup(mapRoot, npcUnits, Callable(self, "InteractArtRect"),
		func(cell: Vector2i) -> Vector2: return fnHeroPos.call(cell),
		func(obj: Dictionary) -> String: return interaction.NpcQuestId(obj),
		func(quest_id: String) -> bool: return QuestMgr.Instance.QuestAvailable(quest_id),
		func(cell: Vector2i) -> bool: return fogLayer.IsExplored(cell),
		func() -> float: return cameraZoom,
		HERO_SIZE, HERO_XRAY_Z)


func TickWorldMarkers(delta: float) -> void:
	if worldMarkers == null or interaction == null:
		return
	worldMarkers.tick(delta, interaction.InRangeObjects())


## 对白层装配（2026-11-16 ID 驱动定案）：台词表在 data/npc_speech.json 的 lines 段。
## 对白层只按 ID 取词/显示，开口权全在行为树 say；不再按状态/情绪自动冒泡。
func SetupNpcSpeech() -> void:
	if npcSpeech != null:
		npcSpeech.clear()
		npcSpeech = null
	if npcUnits.is_empty() or worldMarkers == null:
		return
	var _data: Variant = Kernel.Assets.LoadJson("data/npc_speech.json", {})
	if not (_data is Dictionary) or (_data as Dictionary).is_empty():
		return
	var _lines: Variant = (_data as Dictionary).get("lines", {})
	print("NPC_SPEECH active lines=%d" % (
			(_lines as Dictionary).size() if _lines is Dictionary else 0))
	npcSpeech = NPC_SPEECH.new()
	npcSpeech.Setup(npcUnits, _data,
		func(npc_id: String, text: String, seconds: float, tone: String,
				speaker_name: String, target_name: String) -> void:
			if worldMarkers != null:
				worldMarkers.say(npc_id, text, seconds, tone)
			# NPC 对白同时进底栏聊天框：说话人[对谁]：内容；channel=world。
			var _who := speaker_name if not speaker_name.is_empty() else npc_id
			if not target_name.is_empty():
				_who += "对" + target_name
			hudMod.PushChat(_who + "：" + text, "world"))


## 物件事件接线（S2）：封格/解封/占地规则已在 sim 里做完再外发；
## 视图只订阅 sim 事件做流式/鸟/交互覆盖，不再直接连仓库信号。
