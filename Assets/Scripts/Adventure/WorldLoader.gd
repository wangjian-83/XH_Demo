extends Node

# 装载器（WorldView 模块化第 12 块）,装载/地图选项/层装配/网格/仓库事件/刷拆入口 .
@warning_ignore("shadowed_global_identifier")
# 常量: 冒险模型定义 .
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
@warning_ignore("shadowed_global_identifier")
# 常量: 世界逻辑 .
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
# 常量: 瓦片宽度 .
const TILE_W := 176.0
# 常量: 瓦片高度 .
const TILE_H := 88.0
# 常量: 瓦片 .
const TILE := Vector2(TILE_W, TILE_H)
# 常量: 镜头缩放 .
const CAMERA_ZOOM := 0.50
# 常量: 镜头缩放最小 .
const CAMERA_ZOOM_MIN := 0.30
# 常量: 镜头缩放最大 .
const CAMERA_ZOOM_MAX := 0.90
# 常量: 镜头缩放步进 .
const CAMERA_ZOOM_STEP := 1.10
# 常量: viewmargin .
const VIEW_MARGIN := 8
# 常量: poolttl .
const POOL_TTL := 300.0
# 常量: 移动范围 .
const MOVE_RANGE := 10
# 常量: shallowwater最大格 .
const SHALLOW_WATER_MAX_CELLS := 4
# 常量: worldlogicseconds .
const WORLD_LOGIC_SECONDS := 1.0
# 常量: lightning眩晕gameminutes .
const LIGHTNING_STUN_GAME_MINUTES := 5
# 常量: lightning眩晕radius .
const LIGHTNING_STUN_RADIUS := 1
# 常量: 路径windowmargin .
const PATH_WINDOW_MARGIN := 5
# 常量: 路径步进budgetus .
const PATH_STEP_BUDGET_US := 3500
# 常量: 路径syncbudgetus .
const PATH_SYNC_BUDGET_US := 4000
# 常量: loadsliceus .
const LOAD_SLICE_US := 14000
# 常量: load地图share .
const LOAD_MAP_SHARE := 0.78
# 常量: hero光晕margin .
const HERO_GLOW_MARGIN := 6.0
# 常量: hero光晕width .
const HERO_GLOW_WIDTH := 3.0
# 常量: hero透视z .
const HERO_XRAY_Z := 4096
# 常量: NPC光晕color .
const NPC_GLOW_COLOR := Color(1.0, 0.82, 0.28, 1.0)
# 常量: NPCocclusioninterval .
const NPC_OCCLUSION_INTERVAL := 0.1
# 常量: 地图索引 .
const MAP_INDEX := ConstDefine.MAP_INDEX_PATH
# 常量: 生成 .
const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
# 常量: 地图doc .
const MAP_DOC := preload("res://Assets/Scripts/Adventure/MapDocument.gd")
# 常量: worldsimscript .
const WORLD_SIM_SCRIPT := preload("res://Assets/Scripts/Adventure/sim/WorldSim.gd")
# 常量: defeat场景 .
const DEFEAT_SCENE := preload("res://Assets/Resources/UI/Battle/BattleDefeat.tscn")
# 常量: revivefeather .
const REVIVE_FEATHER := "羽毛"

# 待处理战败的常驻画面（世界内直接弹 .
var pendingDefeatOverlay: Control = null
# 待处理revivebusy .
var pendingReviveBusy := false
# 常量: 模拟模型 .
const SIM_MODEL := preload("res://Assets/Scripts/Adventure/sim/WorldSimModelDefine.gd")
# 常量: interactionservice .
const INTERACTION_SERVICE := preload("res://Assets/Scripts/Adventure/InteractionService.gd")
# 常量: 交互shapes .
const INTERACT_SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")
@warning_ignore("shadowed_global_identifier")
# 常量: 物件流式层 .
const OBJECT_STREAM_LAYER := preload("res://Assets/Scripts/Adventure/ObjectStreamLayer.gd")
# 常量: 鸟层 .
const BIRD_LAYER := preload("res://Assets/Scripts/Adventure/BirdLayer.gd")
# 常量: 鱼层 .
const FISH_LAYER := preload("res://Assets/Scripts/Adventure/FishLayer.gd")
# 常量: 天灾层 .
const DISASTER_LAYER := preload("res://Assets/Scripts/Adventure/DisasterLayer.gd")
# 天气件与迷雾/小地图件的创建也归装载器（2026-11-30 收口,层装配整体在装载器） .
const WEATHER_LAYER := preload("res://Assets/Scripts/Adventure/WeatherLayer.gd")
# 常量: 迷雾小地图层 .
const FOG_MINIMAP_LAYER := preload("res://Assets/Scripts/Adventure/FogMinimapLayer.gd")
# 常量: worldHUD场景 .
const WORLD_HUD_SCENE := "res://Assets/Resources/UI/World/WorldHud.tscn"
# 常量: worldloading场景 .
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
# 常量: hero尺寸 .
const HERO_SIZE := Vector2(150, 176)
# 常量: heroartscale .
const HERO_ART_SCALE := 0.8
# 常量: 英雄骨架方向 .
const HERO_RIG_DIR := "art/units/rig/"
# 常量: herohipuvy .
const HERO_HIP_UV_Y := 0.62
# 常量: 英雄速度像素 .
const HERO_SPEED_PX := 300.0
# 常量: NPCwalkspeedscale .
const NPC_WALK_SPEED_SCALE := 0.35
# 常量: 怪物AIdefault .
const MONSTER_AI_DEFAULT := "monsterGuardBt"
# 常量: 怪物AIsyncseconds .
const MONSTER_AI_SYNC_SECONDS := 0.5
# 常量: NPCAIresumebuffer .
const NPC_AI_RESUME_BUFFER := 5.0
# 常量: AIsettings路径 .
const AI_SETTINGS_PATH := "res://Assets/Config/data/aiSettings.json"
# 常量: AIlodenableddefault .
const AI_LOD_ENABLED_DEFAULT := true
# 常量: AIlodnearintervaldefault .
const AI_LOD_NEAR_INTERVAL_DEFAULT := 0.0
# 常量: AI怪物thinkbudgetms .
const AI_MONSTER_THINK_BUDGET_MS := 2.0
# 常量: AI怪物路径nodebudget .
const AI_MONSTER_PATH_NODE_BUDGET := 400
# 常量: AIlodfarintervaldefault .
const AI_LOD_FAR_INTERVAL_DEFAULT := 1.0
# 常量: AIlodhysteresisdefault .
const AI_LOD_HYSTERESIS_DEFAULT := 2
# 常量: AIperceiveradiusdefault .
const AI_PERCEIVE_RADIUS_DEFAULT := 8
# 常量: AIdialogueeventttldefault .
const AI_DIALOGUE_EVENT_TTL_DEFAULT := 5.0
# 常量: AImodangerspeeddefault .
const AI_MOD_ANGER_SPEED_DEFAULT := 0.5
# 常量: AImodfearspeeddefault .
const AI_MOD_FEAR_SPEED_DEFAULT := -0.2
# 常量: AImodangerradiusdefault .
const AI_MOD_ANGER_RADIUS_DEFAULT := 1.0
# 常量: touchmousegracems .
const TOUCH_MOUSE_GRACE_MS := 350
# 常量: 自由行走步进像素 .
const FREE_WALK_STEP_PX := 98.0
# 常量: hero腿摆动deg .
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
# 常量: defaultreveal步进 .
const DEFAULT_REVEAL_STEP := 3
# 常量: 刷出shift环 .
const SPAWN_SHIFT_RING := 8

# 宿主 .
var host: Dictionary = {}
# 引用 .
var refs: Dictionary = {}
# 回调: 标题文本 .
var fnTitleText := Callable()
# 回调: setworldfrozen .
var fnSetWorldFrozen := Callable()
# 回调: 返回 .
var fnBack := Callable()
# 回调: 时钟daychanged .
var fnClockDayChanged := Callable()
# 回调: 时钟分钟changed .
var fnClockMinuteChanged := Callable()
# 回调: nearest打开格 .
var fnNearestOpenCell := Callable()
# 回调: 英雄位置 .
var fnHeroPos := Callable()
# 回调: fit贴图 .
var fnFitTexture := Callable()
# 回调: gamehours .
var fnGameHours := Callable()
# 回调: hero格now .
var fnHeroCellNow := Callable()
# 回调: 范围激活now .
var fnRangeActiveNow := Callable()
# 回调: interaction格walkable .
var fnInteractionCellWalkable := Callable()
# 回调: 交互art矩形 .
var fnInteractArtRect := Callable()
# 回调: 交互格中心 .
var fnInteractCellCenter := Callable()
# 回调: 交互格在 .
var fnInteractCellAt := Callable()
# 回调: 应用房间模式 .
var fnApplyRoomMode := Callable()
# 回调: sync范围scale .
var fnSyncRangeScale := Callable()


# 装配 .
func Setup(host: Dictionary) -> void:
	self.host = host
	refs = self.host.get("refs", {})
	fnTitleText = self.host.get("fnTitleText", Callable())
	fnSetWorldFrozen = self.host.get("fnSetWorldFrozen", Callable())
	fnBack = self.host.get("fnBack", Callable())
	fnClockDayChanged = self.host.get("fnClockDayChanged", Callable())
	fnClockMinuteChanged = self.host.get("fnClockMinuteChanged", Callable())
	fnNearestOpenCell = self.host.get("fnNearestOpenCell", Callable())
	fnHeroPos = self.host.get("fnHeroPos", Callable())
	fnFitTexture = self.host.get("fnFitTexture", Callable())
	fnGameHours = self.host.get("fnGameHours", Callable())
	fnHeroCellNow = self.host.get("fnHeroCellNow", Callable())
	fnRangeActiveNow = self.host.get("fnRangeActiveNow", Callable())
	fnInteractionCellWalkable = self.host.get("fnInteractionCellWalkable", Callable())
	fnInteractArtRect = self.host.get("fnInteractArtRect", Callable())
	fnInteractCellCenter = self.host.get("fnInteractCellCenter", Callable())
	fnInteractCellAt = self.host.get("fnInteractCellAt", Callable())
	fnApplyRoomMode = self.host.get("fnApplyRoomMode", Callable())
	fnSyncRangeScale = self.host.get("fnSyncRangeScale", Callable())


# 收尾,装载器建的四个世界层（鱼/鸟/流式/灾害）随世界一起拆（组合根按序调用） .
func Teardown() -> void:
	for _layer in [FishLayer, BirdLayer, ObjectStream, DisasterLayer]:
		if _layer != null and is_instance_valid(_layer):
			_layer.Teardown()
	# 停放中的 token 原地留在世界场景里会随场景释放：拆层后一次性搬进 Kernel 持久宿主 .
	# 只在这一低频时机搬树，不参与逐帧收挂（逐帧搬运是移动卡帧的根因） 。
	if PoolMgr.IsLive() and PoolMgr.Instance.has_method("ReparentIdle"):
		var _tree := Engine.get_main_loop() as SceneTree
		if _tree != null:
			var _kernel: Node = _tree.root.get_node_or_null("Kernel")
			if _kernel != null:
				PoolMgr.Instance.call("ReparentIdle", _kernel)


# releaseworldcore .
func ReleaseWorldCore() -> void:
	if monsterLedger != null:
		monsterLedger.Clear()
		monsterLedger = null
	if teamLedger != null:
		teamLedger.Clear()
		teamLedger = null
	if AdventureMgr.IsLive():
		AdventureMgr.Instance.UnbindWorldSim()
	if sim != null:
		sim.Teardown()
		sim = null


# assembleviewlayers .
func AssembleViewLayers() -> void:
	var _weatherNodes: Array = Call("fnWeatherNodes")
	var _weather := WEATHER_LAYER.new()
	_weather.name = "WeatherLayer"
	OtherCenter.add_child(_weather)
	_weather.Setup(_weatherNodes[0] as ColorRect, _weatherNodes[1] as ColorRect,
		_weatherNodes[2] as ColorRect, _weatherNodes[3] as ColorRect,
		_weatherNodes[4] as ColorRect, MapRoot, MapClip, ObjectsLayer,
		objects.AlphaImage, CameraZoom, TILE, objects.ObjectChildrenFlat)
	WeatherLayer = _weather
	var _env = Ref("env")
	if _env != null:
		_env.AttachWeather(_weather)
	var _miniNodes: Array = Call("fnMinimapNodes")
	var _fogLayer := FOG_MINIMAP_LAYER.new()
	_fogLayer.name = "FogMinimapLayer"
	OtherCenter.add_child(_fogLayer)
	_fogLayer.Setup(_miniNodes[0] as Control, _miniNodes[1] as TextureRect,
		_miniNodes[2] as Panel, _miniNodes[3] as TextureRect, _miniNodes[4] as Panel,
		_miniNodes[5] as Label, _miniNodes[6] as AspectRatioContainer, TILE, PROP_HEIGHTS,
		Kernel.Assets.LoadTexture, _miniNodes[7] as Control, _miniNodes[8] as Control)
	self.FogLayer = _fogLayer
	var _objects = Ref("objects")
	if _objects != null:
		_objects.AttachFog(_fogLayer)


# teardown迷雾层 .
func TeardownFogLayer() -> void:
	if FogLayer != null and is_instance_valid(FogLayer):
		FogLayer.Teardown()


# call .
func Call(name: String) -> Variant:
	var _cb: Variant = host.get(name)
	if _cb is Callable and (_cb as Callable).is_valid():
		return (_cb as Callable).call()
	return null


# callarg .
func CallArg(name: String, arg: Variant) -> Variant:
	var _cb: Variant = host.get(name)
	if _cb is Callable and (_cb as Callable).is_valid():
		return (_cb as Callable).call(arg)
	return null


# 引用 .
func Ref(name: String) -> Variant:
	var _cb: Variant = refs.get(name)
	return _cb.call() if _cb is Callable and (_cb as Callable).is_valid() else _cb


# 装载期世界状态（第 3 步从组合根迁入）,地图/网格/账本/世界层的唯一所有者 .
var ArrivalCell:
	get:
		return Call("get__arrival_cell")
	set(value):
		CallArg("set__arrival_cell", value)


# 到达毫秒 .
var ArrivalMsec:
	get:
		return Call("get__arrival_msec")
	set(value):
		CallArg("set__arrival_msec", value)


# 鸟层 .
var BirdLayer = null


# 镜头缩放 .
var CameraZoom:
	get:
		return Call("get__camera_zoom")
	set(value):
		CallArg("set__camera_zoom", value)


# 时钟 .
var clock: Variant = null


# debris .
var debris: Dictionary = {}


# 天灾层 .
var DisasterLayer = null


# 环境 .
var env:
	get: return Ref("env")


# 鱼层 .
var FishLayer = null


# 迷雾层 .
var FogLayer:
	get:
		return Call("get__fog_layer")
	set(value):
		CallArg("set__fog_layer", value)


# gate配对 .
var GatePairs: Array = []


# 网格 .
var grid := AStarGrid2D.new()


# 网格占地 .
var gridFootprints: Dictionary = {}


# 本局出生格（战败复生回这里） .
var startCell := Vector2i(-1, -1)

# 英雄格 .
var HeroCell:
	get:
		return Call("get__hero_cell")
	set(value):
		CallArg("set__hero_cell", value)


# hero控制器 .
var HeroController:
	get:
		return Call("get__hero_controller")
	set(value):
		CallArg("set__hero_controller", value)


# 英雄速度像素 .
var HeroSpeedPx := 0.0

# 地图 tuning 的跑速倍率（heroSpeed），1.0 = 按角色速度换算出的基准跑速 .
var HeroSpeedScale := 1.0


# 英雄眩晕色调 .
var HeroStunTint:
	get:
		return Call("get__hero_stun_tint")
	set(value):
		CallArg("set__hero_stun_tint", value)


# 英雄眩晕直到分钟 .
var HeroStunUntilMinute:
	get:
		return Call("get__hero_stun_until_minute")
	set(value):
		CallArg("set__hero_stun_until_minute", value)


# 英雄棋子 .
var HeroToken:
	get:
		return Call("get__hero_token")
	set(value):
		CallArg("set__hero_token", value)


# 交互artoffsets .
var interactArtOffsets: Dictionary = {}


# 交互artsizes .
var interactArtSizes: Dictionary = {}


# 交互buildings .
var interactBuildings: Array = []


# 交互名字 .
var interactNames: Dictionary = {}


# 交互shapes .
var interactShapes: Dictionary = {}


# 交互sprites .
var interactSprites: Dictionary = {}


# interaction .
var interaction = null


# 已装载 .
var loaded:
	get:
		return Call("get__loaded")
	set(value):
		CallArg("set__loaded", value)


# 地图鸟 .
var mapBird: Dictionary = {}


# 地图时钟 .
var mapClock: Dictionary = {}


# 地图组 .
var mapGroups: Array = []


# 地图高度 .
var MapH := 64


# 地图interactables .
var mapInteractables: Dictionary = {}


# 地图尺寸 .
var MapSize := Vector2.ZERO


# 地图调参 .
var mapTuning: Dictionary = {}


# 地图宽度 .
var MapW := 64


# 地图world事件 .
var mapWorldEvents: Dictionary = {}


# 地图musicregions .
var mapMusicRegions: Array = []


# member格 .
var MemberCells:
	get:
		return Call("get__member_cells")
	set(value):
		CallArg("set__member_cells", value)


# 地图成长开关 .
var mapGrowthEnabled := true
# 地图敌人经验开关 .
var mapEnemyExpEnabled := true
# 地图dynamiclevel .
var mapDynamicLevel := false


# 怪物战斗回合 .
var MonsterBattleRounds := 0


# 怪物ledger .
var monsterLedger = null





# 移动中 .
var moving:
	get:
		return Call("get__moving")
	set(value):
		CallArg("set__moving", value)


# 物件仓库 .
var ObjectStore = null


# 物件流式 .
var ObjectStream = null


# 物件 .
var objects:
	get: return Ref("objects")


# 物件按格 .
var ObjectsByCell: Dictionary = {}


# 范围激活 .
var RangeActive:
	get:
		return Call("get__range_active")
	set(value):
		CallArg("set__range_active", value)


# 范围格 .
var RangeCells:
	get:
		return Call("get__range_cells")
	set(value):
		CallArg("set__range_cells", value)


# 范围图像 .
var RangeImage:
	get:
		return Call("get__range_image")
	set(value):
		CallArg("set__range_image", value)


# 范围贴图 .
var RangeTexture:
	get:
		return Call("get__range_texture")
	set(value):
		CallArg("set__range_texture", value)


# 村落格 .
var SettlementCells: Dictionary = {}


# 模拟 .
var sim: WORLD_SIM_SCRIPT = null


# 快照 .
var snapshot:
	get: return Ref("snapshot")


# spawner .
var spawner = null


# 队伍ledger .
var teamLedger = null


# 类型图像 .
var typeImage: Image = null


# 类型贴图 .
var typeTexture: ImageTexture = null


# 天气调试允许 .
var WeatherDebugAllowed := true


# world事件 .
var worldEvents = null


# 返回按钮 .
var BackButton:
	get:
		return Call("getBackButton")
	set(value):
		CallArg("setBackButton", value)


# 大地图关闭 .
var BigMapClose:
	get:
		return Call("getBigMapClose")
	set(value):
		CallArg("setBigMapClose", value)


# 迷雾 .
var Fog:
	get:
		return Call("getFog")
	set(value):
		CallArg("setFog", value)


# 地面 .
var Ground:
	get:
		return Call("getGround")
	set(value):
		CallArg("setGround", value)


# 地图 .
var Map: Dictionary = {}


# 地图按钮 .
var MapButton:
	get:
		return Call("getMapButton")
	set(value):
		CallArg("setMapButton", value)


# 地图裁剪 .
var MapClip:
	get:
		return Call("getMapClip")
	set(value):
		CallArg("setMapClip", value)


# 地图根 .
var MapRoot:
	get:
		return Call("getMapRoot")
	set(value):
		CallArg("setMapRoot", value)


# 物件层 .
var ObjectsLayer:
	get:
		return Call("getObjectsLayer")
	set(value):
		CallArg("setObjectsLayer", value)


# 其他中心 .
var OtherCenter:
	get:
		return Call("getOtherCenter")
	set(value):
		CallArg("setOtherCenter", value)


# 范围边界 .
var RangeEdge:
	get:
		return Call("getRangeEdge")
	set(value):
		CallArg("setRangeEdge", value)


# 范围覆盖层 .
var RangeOverlay:
	get:
		return Call("getRangeOverlay")
	set(value):
		CallArg("setRangeOverlay", value)


# 房间模式 .
var RoomMode:
	get:
		return Call("getRoomMode")
	set(value):
		CallArg("setRoomMode", value)


# 标题标签 .
var TitleLabel:
	get:
		return Call("getTitleLabel")
	set(value):
		CallArg("setTitleLabel", value)


# 天气层 .
var WeatherLayer:
	get:
		return Call("getWeatherLayer")
	set(value):
		CallArg("setWeatherLayer", value)


# 天气雨 .
var WeatherRain:
	get:
		return Call("getWeatherRain")
	set(value):
		CallArg("setWeatherRain", value)


# 天气台风 .
var WeatherTyphoon:
	get:
		return Call("getWeatherTyphoon")
	set(value):
		CallArg("setWeatherTyphoon", value)


# restorelegacypartyifneeded .
func RestoreLegacyPartyIfNeeded() -> void:
	if not MetaMgr.IsLive() or MetaMgr.Instance.HasPendingDefeat():
		return
	# 旧存档兼容：战败回营不清血的年代留下的"全员 0 血"存档，等同开新局补满。
	if MetaMgr.Instance.BuildWorldParty().is_empty():
		print("LEGACY 全员0血 → 按新局补满")
		MetaMgr.Instance.RestoreAllHeroesFull()


# 加载世界 .
func LoadWorld() -> void:
	RestoreLegacyPartyIfNeeded()
	# 分离队不跨会话：重启/恢复快照进来一律收回角色池，不自动补进主队。
	if MetaMgr.IsLive():
		MetaMgr.Instance.ReturnSplitToPool()
	var _snap: Dictionary = snapshot.Take()
	# 旧版生成 bug 留下的坏图：starts 指向的城镇已不在 objects 里（出生点只剩配楼、主城立绘消失）。
	# 这种图恢复进来也无法修复，作废旧图重新生成一局。
	if not _snap.is_empty() and not SnapshotStartsIntact(_snap.get("map", {})):
		print("SNAPSHOT 地图自检失败：starts 指向的城镇不存在，重新生成")
		snapshot.Invalidate()
		_snap = {}
	var _job: Variant = null
	if _snap.is_empty():
		_job = GEN.CreateJob(MapOptions())
		while not _job.Done:
			var _deadline := Time.get_ticks_usec() + LOAD_SLICE_US
			while not _job.Done and Time.get_ticks_usec() < _deadline:
				_job.Step()
			HudView.SetLoading(float(_job.Progress) * LOAD_MAP_SHARE, str(_job.Status))
			await get_tree().process_frame
		Map = _job.Map
	else:
		# 快照恢复（B4）：同一张图与活物件原样载入；编辑器配置（昼夜/交互/飞鸟）仍按本次入口读一份。
		MapOptions()
		Map = _snap["map"]
		HudView.SetLoading(LOAD_MAP_SHARE, "恢复上次进度")
	Map["id"] = "runtime"
	Map["name"] = "随机地图"
	var _savedClock: Variant = _snap.get("clock", {})
	MapW = int(Map.get("width", 64))
	MapH = int(Map.get("height", 64))
	# 手动交互设定先读进来：占地建规格和行走网格都要用，晚读不补算。
	interactShapes = INTERACT_SHAPES.LoadShapes()
	interactSprites = INTERACT_SHAPES.LoadSprites()
	interactArtSizes = INTERACT_SHAPES.LoadArtSizes()
	interactArtOffsets = INTERACT_SHAPES.LoadArtOffsets()
	interactBuildings = INTERACT_SHAPES.LoadBuildingRows()
	interactNames = INTERACT_SHAPES.LoadNames()
	var _templeShape := INTERACT_SHAPES.ShapeOf(interactShapes, "prop:temple")
	print("INTERACT_DATA buildings=%s temple_passage=%d temple_blocked=%d temple_art=%s" % [
		Time.get_datetime_string_from_unix_time(
			FileAccess.get_modified_time(INTERACT_SHAPES.BUILDINGS_PATH)),
		INTERACT_SHAPES.PassageOf(_templeShape).size(),
		INTERACT_SHAPES.BlockedOf(_templeShape).size(),
		str(interactArtSizes.get("prop:temple", "auto"))])
	# 旧的图存档里怪的名字可能是写死的「守卫」（身份后到、名字先写）：
	# 读进来先按 enemyId 重取一遍，存量图不用重新生成也能显示真名。
	var _mapEnemies: Array = GEN.LoadEnemies()
	for _rawMonster in Map.get("objects", []):
		if not (_rawMonster is Dictionary):
			continue
		var _monsterObj: Dictionary = _rawMonster
		if str(_monsterObj.get("type", "")) != "monster":
			continue
		var _enemyId := str(_monsterObj.get("enemyId", "")).strip_edges()
		if not _enemyId.is_empty():
			_monsterObj["name"] = GEN.EnemyName(_mapEnemies, _enemyId)
	# 村庄禁区先算：恢复快照里的旧怪也要先清掉再进仓库。
	BuildSettlementCells(Map)
	# 物件仓库/刷怪入口归 sim（S2）：仓库按 map.objects 同一数组装载，B4 存档读写零改动。
	SimBoot()
	ObjectStore = sim.Store()
	# 行里的 name 覆盖景物/配楼显示名；城镇/矿洞保留 owner/resource 生成名。
	for _rawNameObj in Map.get("objects", []):
		if not (_rawNameObj is Dictionary):
			continue
		var _nameObj: Dictionary = _rawNameObj
		# 山石也跳过：场景物体表的行名是"山脉（大山）/石堆"这种编辑器标签，
		# 套到游戏里会把生成器给的"山脉/岩石"文案换掉。
		var _nameType := str(_nameObj.get("type", ""))
		if _nameType == "town" or _nameType == "mine" or _nameType == "resource" \
				or _nameType == "chest" or _nameType == "mountain" or _nameType == "rock":
			continue
		var _nameKey := INTERACT_SHAPES.KeyOf(_nameObj)
		var _rowName := str(interactNames.get(_nameKey, "")).strip_edges()
		if not _rowName.is_empty():
			_nameObj["name"] = _rowName
	ObjectsByCell = ObjectStore.ByCell()
	gridFootprints = ObjectStore.Footprints()
	spawner = sim.Spawner()
	# 挖掘账本要在交互件之前建好：DigProvider 创建后就持有它的引用。
	sim.SetupDig(Map.get("digCells", []), Callable(sim, "DayNow"))
	interaction = INTERACTION_SERVICE.new()
	interaction.Setup(ObjectStore, Kernel.Events, DataMgr.Instance,
		HudView.OnInteractionResult, fnInteractionCellWalkable, mapInteractables, interactShapes,
		interactBuildings, fnInteractArtRect, fnInteractCellCenter, fnInteractCellAt, TILE)
	interaction.SetDigLedger(sim.DigLedger())
	interaction.SetDoorAutoTrigger(
		InputView.ReadDoorTrigger() == ConstDefine.DOOR_TRIGGER_AUTO)
	var _terrainMap: Dictionary = Map
	interaction.SetTerrainProvider(
		func(cell: Vector2i) -> int: return WORLD_LOGIC.TerrainAt(_terrainMap, cell))
	# 森林地表的树是景物层画的，不在物件仓库：把“这格有没有树 / 采掉这格的树”接进交互件。
	# 采掉一棵就记一次快照脏（树不在仓库，信号覆盖不到）。
	interaction.SetForestTreeProvider(
		func(cell: Vector2i) -> bool:
			return is_instance_valid(ObjectStream) and bool(ObjectStream.HasTreeAt(cell)),
		func(cell: Vector2i) -> bool:
			return is_instance_valid(ObjectStream) and bool(ObjectStream.RemoveTreeAt(cell)))
	interaction.SetTimedUI(Callable(HudView, "StartGatherLoading"))
	if sim != null:
		sim.SetInteraction(interaction)
	ApplyTuning()
	HudView.SetLoading(0.78, "铺设地面纹理")
	await get_tree().process_frame
	SetupGround()
	HudView.SetLoading(0.80, "准备迷雾与行走范围")
	await get_tree().process_frame
	SetupLayers()
	# 灾害归灾件（10.2 搬家）：scorched 所有权归件，物件件经访问器拿同一份引用转灌。
	env.ConfigureDisaster(Map, MapW, MapH, MapRoot, MapClip,
		ObjectsByCell, gridFootprints, debris, typeImage, typeTexture, ObjectStore)
	# 共享登记按引用灌给物件件：清空动作在件内 BuildObjectsStaged 里做（10.2 搬家）。
	ObjectStream.ConfigureMap(Map, MapW, MapH, MapRoot, MapClip,
		ObjectsByCell, gridFootprints, debris, DisasterLayer.Scorched(), ObjectStore)
	# 手动障碍要在 BuildObjectsStaged 算占地之前灌进去。
	ObjectStream.SetInteractShapes(interactShapes)
	ObjectStream.SetArtSizes(interactArtSizes)
	ObjectStream.SetArtOffsets(interactArtOffsets)
	ObjectStream.SetArtOverrides(interactSprites)
	# 鸟与鱼归环境桥：落点索引收物件件 specs 活引用，飞鸟参数整段灌给鸟件。
	env.ConfigureBirdsFish(Map, MapW, MapH, MapRoot, MapClip,
		ObjectsByCell, ObjectStream, mapBird)
	HudView.SetLoading(0.82, "绘制小地图")
	await get_tree().process_frame
	HudView.SetupMinimap()
	clock = ClockMgr.Instance
	if ClockMgr.IsLive():
		# S3：时间状态归 sim，时钟服务退显示壳；昼夜设定先落 sim，再由 sim 的 state 转接。
		clock.BindSim(sim)
		clock.SetDayNight(float(mapClock.get(ConstDefine.FIELD_DAY_MINUTES, ClockModelDefine.DEFAULT_DAY_MINUTES)),
			float(mapClock.get(ConstDefine.FIELD_NIGHT_MINUTES, ClockModelDefine.DEFAULT_NIGHT_MINUTES)))
		Kernel.Events.Subscribe(Topics.CLOCK_DAY_CHANGED, fnClockDayChanged, 0, false, self)
		# 雷击定身按顶部时钟的分钟走：让时钟自己来报分钟，不逐帧轮询。
		if not clock.MinuteChanged.is_connected(fnClockMinuteChanged):
			clock.MinuteChanged.connect(fnClockMinuteChanged)
		# 快照恢复（B4）：时间在怪物账本/世界事件排班之前灌回，日期与排班当天口径一致。
		if snapshot.IsRestored() and _savedClock is Dictionary and clock.has_method("ImportState"):
			clock.ImportState(_savedClock)
	await BuildObjectsStaged()
	HudView.SetLoading(0.94, "载入英雄立绘")
	await get_tree().process_frame
	HeroView.BuildHero()
	await BuildGridStaged()
	ConnectObjectStore()
	# 账本归 sim（S2）：天数经 clock_day 端口（时钟仍归视图），拆件/补刷走 sim 刷怪入口。
	sim.SetupLedger()
	monsterLedger = sim.Ledger()
	# 队伍账本（独立底座）：单怪默认一队，teamId 相同归同队。
	sim.SetupTeamLedger()
	teamLedger = sim.TeamLedger()
	# 死亡入口（刷怪定案第 4 步）：战斗结算发 MONSTER_DIED，账本记死 + 拆件。
	Kernel.Events.Subscribe(Topics.MONSTER_DIED, monsterLedger.HandleDeath, 0, false, self)
	npc.SetupNpcBrain()
	npc.SetupNpcUnits()
	monster.SetupMonsterAI()
	npc.SetupWorldMarkers()
	npc.SetupNpcSpeech()
	if interaction != null:
		interaction.RebuildCover()
	worldEvents = env.SetupWorldEvents(mapWorldEvents)
	var _starts: Array = Map.get("starts", [])
	if not _starts.is_empty():
		var _hero: Dictionary = (_starts[0] as Dictionary).get("hero", {})
		HeroCell = Vector2i(int(_hero.get("x", 0)), int(_hero.get("y", 0)))
	startCell = HeroCell
	if snapshot.IsRestored():
		var _savedHero: Variant = _snap.get("hero", null)
		if _savedHero is Array and (_savedHero as Array).size() >= 2:
			HeroCell = Vector2i(int((_savedHero as Array)[0]), int((_savedHero as Array)[1]))
	if WORLD_LOGIC.InBounds(HeroCell, MapW, MapH) and grid.is_point_solid(HeroCell):
		# 出生格落在建筑占地里时不打洞：凿开一格等于屋里能站人（用户 11-04 反复复报）。
		# 把英雄挪到最近的一块空地，城镇/房子保持完整。
		HeroCell = fnNearestOpenCell.call(HeroCell)
	# S4：英雄格归 sim；出生格/B4 恢复格同上算完后灌进 sim，视图缓存从 sim 读回。
	if sim != null:
		sim.SetHeroCell(HeroCell)
		HeroCell = sim.HeroCellValue()
	HeroToken.position = fnHeroPos.call(HeroCell)
	HeroView.SetupHeroLocomotion()
	HudView.SetLoading(0.985, "揭开迷雾")
	await get_tree().process_frame
	objects.ResortSprites()
	var _fogRestored := false
	if snapshot.IsRestored():
		# 雾/树/雷击压暗先灌回：随后 InputView.CenterOn 的首轮流式挂 token 才能按恢复后的状态显示。
		# 雾缺失/尺寸不符时退回开局重揭，别让整张图永远黑着。
		_fogRestored = snapshot.Apply(_snap)
	if not _fogRestored:
		objects.RevealBuildings()
		FogLayer.RevealStart(HeroCell)
	objects.ResetReveal(HeroCell)
	# 读档：首屏流式可能已按“雾未灌回”把 token 挂成不可见，而 ImportExplored 不发逐格揭雾。
	# 这里按灌回后的探索表整体校正一次可见性，避免进场先空一片、走动后才成批弹出。
	if _fogRestored and is_instance_valid(ObjectStream):
		ObjectStream.RefreshVisibility()
	# 揭迷雾/揭建筑会在上面那次重排之后补挂 token，再排一次，避免开局有一帧 z=0。
	objects.ResortSprites()
	objects.UpdateOcclusion()
	TitleLabel.text = fnTitleText.call()
	HudView.SetHint(team.IdleHint())
	if interaction != null:
		interaction.UpdateHeroCell(HeroCell, false)
		var _targetName: String = interaction.CurrentTargetName()
		if not _targetName.is_empty():
			HudView.SetHint("可交互：%s（按 E / 点击）" % _targetName)
	fnSyncRangeScale.call()
	MapClip.gui_input.connect(InputView.OnMapInput)
	MapClip.mouse_exited.connect(HudView.ClearHoverHighlight)
	MapClip.mouse_exited.connect(InputView.OnMapMouseExited)
	BackButton.pressed.connect(fnBack)
	MapButton.pressed.connect(HudView.ToggleBigMap)
	BigMapClose.pressed.connect(HudView.CloseBigMap)
	InputView.CenterOn(HeroCell)
	MapRoot.modulate = Color(0.92, 0.96, 0.92, 1.0)
	HudView.UpdateHeroLabel()
	HudView.UpdateMinimap()
	HudView.ShowCellInfo(HeroCell)
	if RoomMode:
		fnApplyRoomMode.call()
	InputView.ApplyMoveMode()
	HudView.SetLoading(1.0, "进入世界")


# simboot .
func SimBoot() -> void:
	var _treePort: Callable = func(center: Vector2i, radius: int) -> bool:
		return is_instance_valid(ObjectStream) and ObjectStream.AreaHasTree(center, radius)
	var _liftPort: Callable = func(obj: Dictionary) -> bool:
		return env != null and env.IsWindLiftable(obj)
	var _config := {
		"seed": int(Map.get("seed", 0)),
		"map": Map,
		"dayMinutes": float(mapClock.get(ConstDefine.FIELD_DAY_MINUTES,
			ClockModelDefine.DEFAULT_DAY_MINUTES)),
		"nightMinutes": float(mapClock.get(ConstDefine.FIELD_NIGHT_MINUTES,
			ClockModelDefine.DEFAULT_NIGHT_MINUTES)),
		"clockRunning": false,
		"growthEnabled": mapGrowthEnabled,
		"enemyExpEnabled": mapEnemyExpEnabled,
		"monsterDynamicLevel": mapDynamicLevel,
		"craftCapabilities": Map.get("craftCapabilities", []),
	}
	var _ports := {
		"tile": TILE,
		"areaHasTree": _treePort,
		"windLiftable": _liftPort,
	}
	sim = WORLD_SIM_SCRIPT.new()
	sim.Setup(_config, _ports)
	sim.AttachWorld(Map, MapW, MapH)
	sim.SetInteractShapes(interactShapes)
	if AdventureMgr.IsLive():
		AdventureMgr.Instance.BindWorldSim(sim)
	if FogLayer != null and FogLayer.has_method("BindSim"):
		FogLayer.BindSim(sim)


# 地图选项 .
func MapOptions() -> Dictionary:
	var _document := MAP_DOC.new()
	# 必须先 open 再取 options：options() 是按当前 map 算的，顺序反了就永远拿默认 64×64。
	mapInteractables = {}
	mapWorldEvents = {}
	mapMusicRegions = []
	var _pendingMap := ""
	if AdventureMgr.Instance != null:
		_pendingMap = str(AdventureMgr.Instance.TakePendingMapPath())
	var _opened := false
	if _pendingMap.is_empty():
		_opened = _document.Open(MAP_INDEX)
	else:
		_opened = _document.OpenMap(_pendingMap)
	if _opened:
		mapClock = _document.Clock()
		mapTuning = _document.Tuning()
		mapBird = _document.Bird()
		mapInteractables = _document.Interactables
		mapWorldEvents = _document.WorldEvents()
		mapMusicRegions = _document.MusicRegions()
	mapGroups = _document.Groups
	var _options: Dictionary = _document.Options()
	# 左侧天气测试面板（全天气/飓风/飞鸟那列）：随机地图编辑器里能关掉。
	WeatherDebugAllowed = bool(_options.get("showWeatherDebug", true))
	team.ApplyTeamHudVisibility()
	_options["contentMode"] = _document.ContentMode
	_options["fixedMonsters"] = _document.FixedMonsters
	_options["monsterDensity"] = _document.MonsterDensity
	_options["monsterRoster"] = _document.MonsterRoster
	_options["monsterRespawnDays"] = _document.MonsterRespawnDays
	_options["monsterBase"] = _document.MonsterBase
	_options["monsterBattleRounds"] = _document.MonsterBattleRounds
	_options["monsterDynamicLevel"] = _document.MonsterDynamicLevel
	_options["monsterDynamicSpread"] = _document.MonsterDynamicSpread
	_options["monsterLevelMin"] = _document.MonsterLevelMin
	_options["monsterLevelMax"] = _document.MonsterLevelMax
	_options["mapLevelCap"] = _document.MapLevelCap
	if MetaMgr.IsLive():
		MetaMgr.Instance.SetHeroLevelCap(_document.MapLevelCap)
	mapDynamicLevel = _document.MonsterDynamicLevel
	if _document.MonsterDynamicLevel and MetaMgr.IsLive():
		# 动态等级取所有上阵角色的最高等级（主队 + 分离队）；只用于怪与精英，不碰玩家角色。
		var _baseLevel := maxi(1, MetaMgr.Instance.DeployedMaxLevel())
		_options["dynamicLevelBase"] = _baseLevel
	_options["growthEnabled"] = _document.GrowthEnabled
	mapGrowthEnabled = _document.GrowthEnabled
	_options["enemyExpEnabled"] = _document.EnemyExpEnabled
	mapEnemyExpEnabled = _document.EnemyExpEnabled
	_options["minePerZone"] = _document.MinePerZone
	_options["mineSpacing"] = _document.MineSpacing
	_options["dig"] = _document.Dig
	# 模板「宝箱」交互行随生成走：生成期按 chest_id/count 落宝箱，奖励覆盖写进物件 params。
	_options["chestPlacements"] = mapInteractables.get("chests", [])
	# 遭遇战斗也用它：请求发 BATTLE_REQUESTED 时按这个值带 maxRounds。
	MonsterBattleRounds = maxi(0, int(_options.get("monsterBattleRounds", 0)))
	# 临时测试：命令行带 --seed=N 时固定地图种子，方便复用同一张图给传送坐标；
	# 不带参数仍是每局随机。测试完这五行删掉。
	var _forcedSeed := 0
	for _rawArg in OS.get_cmdline_user_args():
		var _arg := str(_rawArg)
		if _arg.begins_with("--seed="):
			_forcedSeed = int(_arg.substr(7))
	if _forcedSeed > 0:
		_options["seed"] = _forcedSeed
	else:
		var _seedRng := RandomNumberGenerator.new()
		_seedRng.randomize()
		_options["seed"] = int((_seedRng.randi() ^ Time.get_ticks_usec()) & 0x7fffffff)
	print("WORLD SEED %d" % int(_options["seed"]))
	return _options


# 镜头每帧锁在英雄脚下那一格,走到哪儿画面跟到哪儿，缩放在常量里 .
func SetupGround() -> void:
	MapSize = Vector2((MapW + MapH) * TILE_W * 0.5, (MapW + MapH) * TILE_H * 0.5)
	Ground.position = Vector2.ZERO
	Ground.size = MapSize
	# 云影几何归天气件（10.2 搬家）：地图尺寸在这里补给它。
	WeatherLayer.ConfigureMap(MapSize, MapW, MapH, Map)
	var _material := Ground.material as ShaderMaterial
	if _material == null:
		return
	var _tiles: Array = Map.get("tiles", [])
	# 地表类型图整块快写：地形号只占 R 通道（G/B=0、A=255），先把 0..255 的量化双字
	# 算成查表，再按行查表灌 PackedInt32Array，最后一趟 to_byte_array() 交给
	# create_from_data——省掉逐格 set_pixel 的 Color 装箱与调用开销。
	# 量化走 WorldLogic.RgbaWord，截断口径与 set_pixel 写 RGBA8 逐位一致；
	# 超界地形号按 set_pixel 的钳位取 0/255。
	var _idWords := PackedInt32Array()
	_idWords.resize(256)
	for _i in range(256):
		_idWords[_i] = WORLD_LOGIC.RgbaWord(Color(float(_i) / 255.0, 0.0, 0.0, 1.0))
	var _words := PackedInt32Array()
	_words.resize(MapW * MapH)
	for _y in range(MapH):
		var _row: Array = _tiles[_y] if _y < _tiles.size() else []
		var _base: int = _y * MapW
		for _x in range(MapW):
			var _terrainId := int(_row[_x]) if _x < _row.size() else 0
			_words[_base + _x] = _idWords[clampi(_terrainId, 0, 255)]
	var _image := Image.create_from_data(MapW, MapH, false, Image.FORMAT_RGBA8,
		_words.to_byte_array())
	typeImage = _image
	typeTexture = ImageTexture.create_from_image(_image)
	_material.set_shader_parameter("type_map", typeTexture)
	_material.set_shader_parameter("map_size", Vector2(MapW, MapH))
	_material.set_shader_parameter("rect_size", MapSize)
	_material.set_shader_parameter("origin_offset", Vector2(MapH * TILE_W * 0.5, TILE_H * 0.5))
	_material.set_shader_parameter("half_w", TILE_W * 0.5)
	_material.set_shader_parameter("half_h", TILE_H * 0.5)
	_material.set_shader_parameter("region_seed", float(absi(int(Map.get("seed", 0))) % 997) * 1.37)


# apply调参 .
func ApplyTuning() -> void:
	HeroSpeedScale = 1.0
	if not mapTuning.is_empty():
		# heroSpeed 是倍率：1.0 = 按角色速度换算出的基准跑速，单张图可微调。
		HeroSpeedScale = maxf(float(mapTuning.get(ConstDefine.FIELD_HERO_SPEED, 1.0)), 0.0)
		var _radius := float(mapTuning.get(ConstDefine.FIELD_REVEAL_RADIUS, 0.0))
		if _radius >= 1.0:
			if FogLayer != null and is_instance_valid(FogLayer):
				FogLayer.call("SetRevealRadius", _radius)
			elif sim != null:
				# 迷雾件还没建（_ApplyTuning 早于 _SetupLayers）：直接落进 sim，规则只有一个写者。
				sim.SetRevealRadius(_radius)
		# 两档风速倍率：微风格管雨/雪/雾/云影，也管微风时的树；中风格只多喂树。
		if WeatherLayer != null and is_instance_valid(WeatherLayer):
			WeatherLayer.call("SetWindScales",
				float(mapTuning.get(ConstDefine.FIELD_WIND_SPEED_LIGHT, 1.5)),
				float(mapTuning.get(ConstDefine.FIELD_WIND_SPEED_MODERATE, 3.0)))
		objects.SetRevealEvery(maxi(
			int(round(float(mapTuning.get(ConstDefine.FIELD_REVEAL_STEP, DEFAULT_REVEAL_STEP)))), 1))
	RefreshHeroSpeedPx("")


# 大世界跑速 = 角色速度点 × WORLD_PX_PER_SPEED（15 像素/秒每点，即基准 20 点 = 300px）× 地图倍率；heroId 空 = 主控/队长。
func RefreshHeroSpeedPx(heroId: String) -> void:
	HeroSpeedPx = 0.0
	if not MetaMgr.IsLive():
		return
	var _id := heroId
	if _id.is_empty() and team != null:
		_id = str(team.ControlledId)
	if _id.is_empty():
		_id = str(MetaMgr.Instance.CaptainId())
	if _id.is_empty():
		return
	HeroSpeedPx = float(MetaMgr.Instance.HeroSpeedPoints(_id)) \
		* ConstDefine.WORLD_PX_PER_SPEED * HeroSpeedScale


# 迷雾与行走范围各占一层,和地面共用同一份等距格几何参数，互不写入对方纹理 .
func SetupLayers() -> void:
	RangeActive = false
	RangeCells.clear()
	# 迷雾建图归迷雾件（10.2 搬家）：这里取它的纹理喂主迷雾层与天气件。
	FogLayer.ConfigureFog(MapW, MapH)
	RangeImage = Image.create(MapW, MapH, false, Image.FORMAT_RGBA8)
	RangeImage.fill(Color(0, 0, 0, 0))
	RangeTexture = ImageTexture.create_from_image(RangeImage)
	var _fogMaterial := Fog.material as ShaderMaterial
	if _fogMaterial != null:
		_fogMaterial.set_shader_parameter("explored_map", FogLayer.FogTexture())
	# 雨层等距参数与雨丝遮罩归天气件（10.2 搬家）：迷雾图在这里补给它。
	WeatherLayer.ConfigureRain(FogLayer.FogTexture())
	# 物件登记与流式加载归物件件（10.2 搬家）：贴图/图标装载与阴影/适配回调注入视图原件。
	ObjectStream = OBJECT_STREAM_LAYER.new()
	OtherCenter.add_child(ObjectStream)
	ObjectStream.Setup(ObjectsLayer, FogLayer, PoolMgr.Instance,
		TILE_W, TILE_H, TILE, CameraZoom, VIEW_MARGIN,
		PROP_HEIGHTS, DISASTER_LAYER.SCORCHED_TINT, HERO_SIZE, HERO_ART_SCALE,
		Kernel.Assets.LoadTexture, Kernel.Assets.LoadIcon,
		HeroView.SoftShadowTexture, fnFitTexture, objects.AlphaAt,
		objects.ApplyTokenAlpha, objects.ResortSprites)
	objects.AttachStream(ObjectStream)
	ObjectStream.SetGatherNodes(interaction.GatherNodeStore())
	ObjectStream.BuildProgress.connect(HudView.SetLoading)
	# 鸟归鸟件（10.2 搬家）：池 TTL 收视图保留的 POOL_TTL，节点注入与迷雾/天气件同款。
	BirdLayer = BIRD_LAYER.new()
	OtherCenter.add_child(BirdLayer)
	BirdLayer.Setup(ObjectsLayer, FogLayer, PoolMgr.Instance, WeatherRain,
		TILE, CameraZoom, POOL_TTL, objects.ObjectChildrenFlat)
	# 鱼归鱼件（10.2 搬家）：物件父层/迷雾/层序回调直传，鱼窝按镜头周围岸带现扫。
	FishLayer = FISH_LAYER.new()
	OtherCenter.add_child(FishLayer)
	FishLayer.Setup(ObjectsLayer, FogLayer, TILE, CameraZoom,
		objects.ResortSprites)
	# 灾害归灾件（10.2 搬家）：13 个视图函数收 Callable 注入，共享登记按引用直传。
	DisasterLayer = DISASTER_LAYER.new()
	OtherCenter.add_child(DisasterLayer)
	DisasterLayer.Setup(ObjectsLayer, PoolMgr.Instance, ObjectStream, FogLayer,
		WeatherTyphoon, TILE, CameraZoom,
		fnGameHours, fnHeroCellNow, fnRangeActiveNow,
		objects.ResortSprites, HudView.PatchMinimapCells, HudView.UpdateMinimap,
		HudView.ShowCellInfo, HudView.SetHint, InputView.CloseMoveRange)
	env.AttachLayers(DisasterLayer, BirdLayer, FishLayer)
	# 音乐区域：地图 JSON 的 musicRegions 段；空表 = 全图默认曲。
	env.ConfigureMusic(mapMusicRegions)
	var _rangeMaterial := RangeOverlay.material as ShaderMaterial
	if _rangeMaterial != null:
		_rangeMaterial.set_shader_parameter("range_map", RangeTexture)
	var _edgeMaterial := RangeEdge.material as ShaderMaterial
	if _edgeMaterial != null:
		_edgeMaterial.set_shader_parameter("range_map", RangeTexture)
		_edgeMaterial.set_shader_parameter("block_only", true)
	ApplyLayerGeometry(Fog)
	ApplyLayerGeometry(RangeOverlay)
	ApplyLayerGeometry(RangeEdge)
	RangeOverlay.hide()
	RangeEdge.hide()


# apply层geometry .
func ApplyLayerGeometry(layer: ColorRect) -> void:
	layer.position = Vector2.ZERO
	layer.size = MapSize
	var _material := layer.material as ShaderMaterial
	if _material == null:
		return
	_material.set_shader_parameter("map_size", Vector2(MapW, MapH))
	_material.set_shader_parameter("rect_size", MapSize)
	_material.set_shader_parameter("origin_offset", Vector2(MapH * TILE_W * 0.5, TILE_H * 0.5))
	_material.set_shader_parameter("half_w", TILE_W * 0.5)
	_material.set_shader_parameter("half_h", TILE_H * 0.5)


# build物件staged .
func BuildObjectsStaged() -> void:
	## 各件重置各归其主；物件登记、模板池与流式格归流式件（10.2 搬家）。
	## 件被摘后（11.2 逐业务节点不挂）重置线各守各的存活，缺件照走。
	if HeroToken != null and is_instance_valid(HeroToken) and HeroStunUntilMinute > 0:
		HeroToken.modulate = HeroStunTint
	HeroStunUntilMinute = 0
	if HeroController != null:
		HeroController.Abort()
	moving = false
	var _env = Ref("env")
	if _env != null:
		_env.ResetMonsterStuns()
	_env.ResetLayers()
	debris.clear()
	if is_instance_valid(ObjectStream):
		await ObjectStream.BuildObjectsStaged()


# snapshot起点完好 .
func SnapshotStartsIntact(map: Dictionary) -> bool:
	var _starts: Array = map.get("starts", [])
	if _starts.is_empty():
		return true
	var _ids: Dictionary = {}
	for _raw in map.get("objects", []):
		if _raw is Dictionary:
			_ids[str((_raw as Dictionary).get("id", ""))] = true
	for _raw in _starts:
		if not (_raw is Dictionary):
			continue
		var _townId := str((_raw as Dictionary).get("town", ""))
		if not _townId.is_empty() and not _ids.has(_townId):
			return false
	return true


# 构建村落格 .
func BuildSettlementCells(map: Dictionary) -> void:
	SettlementCells.clear()
	var _rects: Array = GEN.SettlementRects(map, mapGroups, interactShapes)
	if _rects.is_empty():
		return
	for _rawRect in _rects:
		var _rect: Rect2i = _rawRect
		for _y in range(maxi(_rect.position.y, 0), mini(_rect.end.y, MapH)):
			for _x in range(maxi(_rect.position.x, 0), mini(_rect.end.x, MapW)):
				SettlementCells[Vector2i(_x, _y)] = true
	var _kept: Array = []
	for _raw in (map.get("objects", []) as Array):
		if _raw is Dictionary:
			var _obj: Dictionary = _raw
			if str(_obj.get("type", "")) == "monster":
				var _cell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
				if SettlementCells.has(_cell):
					continue
		_kept.append(_raw)
	map["objects"] = _kept


# connect物件仓库 .
func ConnectObjectStore() -> void:
	if ObjectStore == null or sim == null:
		return
	sim.BindObjectEvents()
	sim.EventsOut.connect(OnSimEvents)


# onsim事件 .
func OnSimEvents(events: Array) -> void:
	for _raw in events:
		if not (_raw is Dictionary):
			continue
		var _event: Dictionary = _raw
		var _kind := str(_event.get("kind", ""))
		if _kind == SIM_MODEL.WEVT_OBJECT_ADDED:
			OnStoreObjectAdded(_event.get("obj", {}), _event.get("cell", Vector2i(-1, -1)))
		elif _kind == SIM_MODEL.WEVT_OBJECT_REMOVED:
			OnStoreObjectRemoved(_event.get("obj", {}), _event.get("cell", Vector2i(-1, -1)),
				_event.get("footprint", []))
		elif _kind == SIM_MODEL.WEVT_OBJECT_MOVED:
			OnStoreObjectMoved(_event.get("obj", {}), _event.get("oldCell", Vector2i(-1, -1)),
				_event.get("newCell", Vector2i(-1, -1)))
		elif _kind == SIM_MODEL.WEVT_FOOTPRINT_CHANGED:
			OnStoreFootprintChanged(_event.get("cell", Vector2i(-1, -1)),
				_event.get("offsets", []))
		elif _kind == SIM_MODEL.WEVT_FOG_REVEALED:
			if FogLayer != null and is_instance_valid(FogLayer):
				FogLayer.ApplyExplored(_event.get("cells", []), bool(_event.get("animate", true)))
		elif _kind == SIM_MODEL.WEVT_HERO_MOVED:
			var _cellValue: Variant = _event.get("cell", null)
			if _cellValue is Array and (_cellValue as Array).size() >= 2:
				var _arr: Array = _cellValue
				team.ApplyHeroCell(Vector2i(int(_arr[0]), int(_arr[1])))
		elif _kind == SIM_MODEL.WEVT_HERO_PATH_STARTED:
			InputView.StartHeroPath(_event.get("path", []), bool(_event.get("turn", false)),
				bool(_event.get("fallback", false)))
		elif _kind == SIM_MODEL.WEVT_HERO_PATH_FINISHED:
			var _finishedCell: Variant = _event.get("cell", null)
			if not (_finishedCell is Array):
				continue
			var _fArr: Array = _finishedCell
			if _fArr.size() < 2:
				continue
			var _fCell := Vector2i(int(_fArr[0]), int(_fArr[1]))
			# 同一格的同一次结算：InputView.OnHeroMoveFinished 刚做过表现半，不重复。
			if _fCell == ArrivalCell \
					and Time.get_ticks_msec() - ArrivalMsec <= ARRIVAL_EVENT_GRACE_MS:
				ArrivalCell = Vector2i(-1, -1)
				continue
			# 没在走路却收到到点事件 = sim 的原地结算（站在格上点它）：补一次到点表现。
			if not moving:
				InputView.AfterHeroArrived(_fCell)
		elif _kind == SIM_MODEL.WEVT_HERO_BLOCKED:
			HudView.SetHint("走不过去")
		elif _kind == SIM_MODEL.WEVT_MEMBER_MOVED:
			var _memberCell: Variant = _event.get("cell", null)
			if _memberCell is Array and (_memberCell as Array).size() >= 2:
				var _mArr: Array = _memberCell
				MemberCells[str(_event.get("heroId", ""))] = Vector2i(int(_mArr[0]), int(_mArr[1]))
		elif _kind == SIM_MODEL.WEVT_CLOCK_DAY_CHANGED:
			if ClockMgr.IsLive() and clock != null and clock.has_method("NotifyFromSim"):
				clock.NotifyFromSim("day", int(_event.get("day", 0)))
			if loaded:
				TitleLabel.text = fnTitleText.call()
		elif _kind == SIM_MODEL.WEVT_CLOCK_MINUTE_CHANGED:
			if ClockMgr.IsLive() and clock != null and clock.has_method("NotifyFromSim"):
				clock.NotifyFromSim("minute")
		elif _kind == SIM_MODEL.WEVT_CLOCK_RUNNING_CHANGED:
			if ClockMgr.IsLive() and clock != null and clock.has_method("NotifyFromSim"):
				clock.NotifyFromSim("running")
		elif _kind == SIM_MODEL.WEVT_WORLD_EVENT_TEXT:
			env.OnWorldEventText(str(_event.get("text", "")))
		elif _kind == SIM_MODEL.WEVT_WEATHER_CHANGED:
			# 天气表现由天气件 1Hz UpdateRuntime 自己拉；这条事件只表明 sim 的天气条目变了。
			pass
		elif _kind == SIM_MODEL.WEVT_DISASTER_STARTED:
			env.TriggerDisasterAt(StringName(str(_event.get("disaster", ""))),
				_event.get("center", Vector2i(-1, -1)), int(_event.get("radius", 3)),
				float(_event.get("durationHours", 0.0)))


# 视图半,交互覆盖表 + 流式件 + 鸟威胁表 .
func OnStoreObjectAdded(obj: Dictionary, cell: Vector2i) -> void:
	if interaction != null:
		interaction.Refresh()
	# 鸟只关心“怪物威胁格”：加怪时增量登记一格；其它物件/ NPC 与威胁表无关。
	if is_instance_valid(BirdLayer) and str(obj.get("type", "")) == "monster":
		BirdLayer.OnMonsterAdded(cell)
	if is_instance_valid(ObjectStream):
		ObjectStream.OnObjectAdded(obj, cell)


# on仓库物件moved .
func OnStoreObjectMoved(obj: Dictionary, oldCell: Vector2i, newCell: Vector2i) -> void:
	if interaction != null:
		interaction.MoveObject(obj, oldCell, newCell)
	# NPC 的 token 是角色 token，由 npc.TickNpcUnits 自己挪，物件层不再管。
	if str(obj.get("type", "")) != "npc" and is_instance_valid(ObjectStream):
		ObjectStream.OnObjectMoved(obj, oldCell, newCell)
	# 怪会走之后鸟的威胁格表增量挪一格（不再每步重扫整张物件表）。
	if str(obj.get("type", "")) == "monster" and is_instance_valid(BirdLayer):
		BirdLayer.OnMonsterMoved(oldCell, newCell)


# on仓库物件removed .
func OnStoreObjectRemoved(obj: Dictionary, cell: Vector2i, footprint: Array) -> void:
	var _isNpc := str(obj.get("type", "")) == "npc"
	# 怪死了/被拆：执行器立刻收掉，别让已经消失的怪再迈下一步。
	if str(obj.get("type", "")) == "monster":
		monster.DropMonsterBrain(str(obj.get("id", "")))
	# NPC 挪格不是玩家路线变化，别把正在走的寻路取消掉。
	if not _isNpc:
		InputView.CancelPathJob()
	if interaction != null:
		interaction.Refresh()
	if is_instance_valid(BirdLayer) and str(obj.get("type", "")) == "monster":
		BirdLayer.OnMonsterRemoved(cell)
	if is_instance_valid(ObjectStream):
		ObjectStream.OnObjectRemoved(obj, cell, footprint)


# on仓库footprintchanged .
func OnStoreFootprintChanged(_cell: Vector2i, _offsets: Array) -> void:
	InputView.CancelPathJob()
	if interaction != null:
		interaction.Refresh()


# 刷出物件 .
func SpawnObject(kind: StringName, cell: Vector2i, data: Dictionary = {}) -> bool:
	if sim == null:
		return false
	return sim.SpawnObject(kind, cell, data)


# despawn物件 .
func DespawnObject(cell: Vector2i) -> bool:
	if sim == null:
		return false
	return sim.DespawnObject(cell)


# build网格staged .
func BuildGridStaged() -> void:
	if sim == null:
		return
	sim.GridBuildBegin(Map, MapW, MapH, SHALLOW_WATER_MAX_CELLS)
	grid = sim.Grid()
	var _info: Dictionary = sim.GridBuildStep(LOAD_SLICE_US)
	while not bool(_info.get("done", false)):
		HudView.SetLoading(GridBuildRatio(_info), GridBuildText(_info))
		await get_tree().process_frame
		_info = sim.GridBuildStep(LOAD_SLICE_US)
	GatePairs = sim.GatePairs()
	# 灾件可走性绑定：GatePairs 是整组重赋值，必须赋完再绑（10.2 搬家时序）。
	DisasterLayer.BindWalkability(grid, GatePairs)
	# 新图/新网格：进行中的点击寻路任务作废。
	InputView.CancelPathJob()


# 读条比例与文案,与旧实现同口径（水面 95%，建网/标障碍 95%+3%，放行道路 98%） .
func GridBuildRatio(info: Dictionary) -> float:
	if str(info.get("stage", "")) == SIM_MODEL.WGRID_STAGE_ROADS:
		return 0.98
	var _total := maxi(MapH + int(info.get("objectsTotal", 0)), 1)
	return 0.95 + 0.03 * float(int(info.get("doneCount", 0))) / float(_total)


# 网格构建文本 .
func GridBuildText(info: Dictionary) -> String:
	var _stage := str(info.get("stage", ""))
	if _stage == SIM_MODEL.WGRID_STAGE_WATER:
		return "分析水面 %d/%d 行" % [mini(int(info.get("scanY", 0)) + 1, MapH), MapH]
	if _stage == SIM_MODEL.WGRID_STAGE_TERRAIN:
		return "建立寻路网格 %d/%d" % [mini(int(info.get("y", 0)), MapH), MapH]
	if _stage == SIM_MODEL.WGRID_STAGE_OBJECTS:
		return "标记障碍 %d/%d" % [int(info.get("objectsDone", 0)),
			int(info.get("objectsTotal", 0))]
	if _stage == SIM_MODEL.WGRID_STAGE_ROADS:
		return "放行道路 %d/%d 行" % [mini(int(info.get("y", 0)), MapH), MapH]
	return "建立寻路网格"


# find路径 .
func FindPath(from: Vector2i, to: Vector2i) -> Array:
	if sim != null:
		return sim.QueryPath(from, to)
	return WORLD_LOGIC.FindPath(from, to, grid, GatePairs, Map, MapW, MapH, TILE)


# find路径budgeted .
func FindPathBudgeted(from: Vector2i, to: Vector2i, budget: int) -> Array:
	if budget <= 0:
		return FindPath(from, to)
	if sim != null:
		return sim.QueryPath(from, to, budget)
	return WORLD_LOGIC.FindPath(from, to, grid, GatePairs, Map, MapW, MapH, TILE, budget)


# rockfootprint .
func RockFootprint(variant: String) -> Array:
	return FogLayer.RockFootprint(variant)


## STRETCH_KEEP_ASPECT_CENTERED 下纹理实际落在控件里的矩形（含外层 offset）。
## 外部探针（tests/world_npc_size_probe）按原名调用，所以这里留一层转发。


# 英雄朝向 .
var heroFacing:
	get:
		return Call("get__hero_facing")
	set(value):
		CallArg("set__hero_facing", value)


# HUDview .
var HudView:
	get: return Ref("hud")


# 交互art矩形 .
func InteractArtRect(obj: Dictionary) -> Rect2:
	if ObjectStream == null:
		return Rect2()
	if str(obj.get("type", "")) == "forestTree":
		var _cell := Vector2i(int(obj.get("x", -1)), int(obj.get("y", -1)))
		return ObjectStream.ForestTreeArtRect(_cell)
	return ObjectStream.ArtRectOf(obj)


# interaction格walkable .
func InteractionCellWalkable(cell: Vector2i) -> bool:
	if not WORLD_LOGIC.InBounds(cell, MapW, MapH):
		return false
	return not grid.is_point_solid(cell)


## 浮点格坐标 -> 世界像素（交互点落在格子内任意位置也能用）。


# 交互格中心 .
func InteractCellCenter(cell: Vector2) -> Vector2:
	var _origin := WORLD_LOGIC.CellCenter(Vector2i.ZERO, MapH, TILE)
	return _origin + Vector2(
		(cell.x - cell.y) * TILE.x * 0.5,
		(cell.x + cell.y) * TILE.y * 0.5)


## 世界像素 -> 格：交互点走位先落到它正下方最近的格。


# 交互格在 .
func InteractCellAt(world: Vector2) -> Vector2i:
	return WORLD_LOGIC.CellAt(world, MapW, MapH, TILE)


# 挖掘地面 .
func DigGround() -> void:
	if not loaded or interaction == null:
		return
	if HeroStunUntilMinute > 0:
		return
	if UIMgr.IsLive() and UIMgr.Instance.IsModalBlocking():
		return
	var _cell: Vector2i = DigTargetCell()
	if _cell.x < 0:
		HudView.SetHint("这里不能挖")
		return
	if ObjectStore != null and ObjectStore.Has(_cell):
		HudView.SetHint("面前有物件，挖不了")
		return
	# 建筑占地/水面/山体这类不可走格也挖不了：别对着别人的房基挖石头。
	if not InteractionCellWalkable(_cell):
		HudView.SetHint("这里不能挖")
		return
	if not interaction.InteractGround(_cell, HeroCell, "button"):
		HudView.SetHint("这里不能挖")


# 挖掘目标,脚下有货挖脚下（人站在光晕上就是要挖这格），否则挖面朝那格 .
func DigTargetCell() -> Vector2i:
	var _feet: Vector2i = HeroCell
	var _facing := Vector2i(HeroView.HeroFacing, 0)
	var _front := _feet + _facing
	var _ledger = interaction.DigLedger() if interaction != null else null
	if _ledger == null:
		return _front
	if _ledger.HasGoods(_feet):
		return _feet
	if _ledger.HasGoods(_front):
		return _front
	for _offset: Vector2i in [_facing, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
			Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
		var _cell := _feet + _offset
		if _ledger.HasGoods(_cell):
			return _cell
	return _front


## 事件传送：payload {cell: Vector2i}；非法格直接忽略。


# nearest打开格 .
func NearestOpenCell(cell: Vector2i) -> Vector2i:
	if sim != null:
		return sim.NearestOpenCell(cell)
	for _ring in range(1, SPAWN_SHIFT_RING + 1):
		for _dy in range(-_ring, _ring + 1):
			for _dx in range(-_ring, _ring + 1):
				if maxi(absi(_dx), absi(_dy)) != _ring:
					continue
				var _cand := cell + Vector2i(_dx, _dy)
				if not WORLD_LOGIC.InBounds(_cand, MapW, MapH):
					continue
				if grid.is_point_solid(_cand):
					continue
				return _cand
	return cell


# on返回 .
func OnBack() -> void:
	if RoomMode:
		Kernel.Events.Dispatch(Topics.ROOM_EXIT_REQUESTED)
		return
	# 返回营地 = 本局结束：先作废快照再走，退树补写与计时器都不再落盘。
	if not loaded:
		return
	if not UIMgr.IsLive():
		await EndRunAndBack()
		return
	UIMgr.Instance.Confirm(
		"返回营地",
		"返回营地将放弃当前地图进度并结束本局，下次进入世界会重新生成一张新地图。确定返回营地吗？",
		EndRunAndBack,
		Callable(),
		"返回营地",
		"取消"
	)


# 上线检测,上次战败没复活也没回营就下线 → 直接弹战败界面（复活 / 返回营地） .
func CheckPendingDefeat() -> void:
	if RoomMode or not MetaMgr.IsLive() or not MetaMgr.Instance.HasPendingDefeat():
		return
	ShowPendingDefeat()


# show待处理defeat .
func ShowPendingDefeat() -> void:
	if pendingDefeatOverlay != null and is_instance_valid(pendingDefeatOverlay):
		return
	var _node: Control = DEFEAT_SCENE.instantiate()
	Call("getBattleCenter").add_child(_node)
	_node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_node.z_as_relative = false
	_node.z_index = 4096
	fnSetWorldFrozen.call(true)
	pendingDefeatOverlay = _node
	pendingReviveBusy = false
	_node.SetBusy(false)
	RefreshPendingCost(_node)
	_node.RevivePressed.connect(func() -> void: PendingDefeatRevive(_node))
	_node.BackPressed.connect(func() -> void: PendingDefeatBack(_node))


# feathercount .
func FeatherCount() -> int:
	var _data := Kernel.GetService("data")
	return int(_data.CountItem(REVIVE_FEATHER)) if _data != null else 0


# refresh待处理cost .
func RefreshPendingCost(node: Control) -> void:
	var _cost: int = MetaMgr.Instance.ReviveCost() if MetaMgr.IsLive() else 1
	node.SetReviveCost(_cost, FeatherCount())


# set待处理revivebusy .
func SetPendingReviveBusy(node: Control, value: bool) -> void:
	pendingReviveBusy = value
	if is_instance_valid(node):
		node.SetBusy(value)


# 待处理defeatrevive .
func PendingDefeatRevive(node: Control) -> void:
	if pendingReviveBusy or not is_instance_valid(node):
		return
	SetPendingReviveBusy(node, true)
	var _cost: int = MetaMgr.Instance.ReviveCost() if MetaMgr.IsLive() else 1
	var _owned := FeatherCount()
	if _owned < _cost:
		if not UIMgr.IsLive():
			SetPendingReviveBusy(node, false)
			return
		UIMgr.Instance.Confirm("羽毛不足",
			"复活需要羽毛 ×%d（拥有 %d）。\n观看一段视频可获得 1 个羽毛。" % [_cost, _owned],
			func() -> void: OnPendingFeatherAd(node),
			func() -> void: SetPendingReviveBusy(node, false), "确定", "取消")
		return
	var _data := Kernel.GetService("data")
	if _data == null or not _data.TakeItem(REVIVE_FEATHER, _cost):
		SetPendingReviveBusy(node, false)
		return
	if MetaMgr.IsLive():
		MetaMgr.Instance.MarkRevive()
		MetaMgr.Instance.SetPendingDefeat(false)
	ClosePendingOverlay(node)
	ReviveAtStart()


# on待处理featherad .
func OnPendingFeatherAd(node: Control) -> void:
	var _result: Dictionary = await Kernel.Ads.ShowRewarded()
	if not (bool(_result.get("ok", false)) and bool(_result.get("rewarded", false)) and bool(_result.get("granted", false))):
		if UIMgr.IsLive():
			UIMgr.Instance.Toast("广告未能完成，请稍后再试。")
		SetPendingReviveBusy(node, false)
		return
	var _data := Kernel.GetService("data")
	if _data != null:
		_data.AddItem(REVIVE_FEATHER, 1)
	if is_instance_valid(node):
		RefreshPendingCost(node)
	SetPendingReviveBusy(node, false)


# 待处理defeat返回 .
func PendingDefeatBack(node: Control) -> void:
	if pendingReviveBusy or not is_instance_valid(node):
		return
	SetPendingReviveBusy(node, true)
	if MetaMgr.IsLive():
		MetaMgr.Instance.SetPendingDefeat(false)
	ClosePendingOverlay(node)
	await EndRunAndBack()


# 关闭待处理覆盖层 .
func ClosePendingOverlay(node: Control) -> void:
	pendingDefeatOverlay = null
	if is_instance_valid(node):
		node.queue_free()
	fnSetWorldFrozen.call(false)


## 本局收尾统一出口：返回营地走这里，保证快照只在这一处作废。
## 落点是角色选择的场景选择页；再进世界由该页的进入按钮重新生成一张新图。


# revive在start .
func ReviveAtStart() -> void:
	if RoomMode or not loaded:
		return
	if MetaMgr.IsLive():
		MetaMgr.Instance.SetPendingDefeat(false)
	var _cell := startCell
	if _cell.x < 0 or not WORLD_LOGIC.InBounds(_cell, MapW, MapH):
		return
	if grid.is_point_solid(_cell):
		_cell = fnNearestOpenCell.call(_cell)
	InputView.TeleportHero(_cell)
	if FogLayer != null:
		FogLayer.RevealStart(_cell)
	if MetaMgr.IsLive():
		MetaMgr.Instance.RestoreAllHeroesFull()
	HudView.SetHint("复活 · 回到出生点，全队状态已恢复")


# endrunand返回 .
func EndRunAndBack() -> void:
	if RoomMode:
		return
	# 返回营地 = 本局结束，等同开新剧情：日常增益不跨局（退出游戏恢复同局时不清）。
	if MetaMgr.IsLive():
		MetaMgr.Instance.ClearBuffs()
		MetaMgr.Instance.SetPendingDefeat(false)
		# 本局结束 = 开新局：分离队回角色池，角色状态恢复满。
		MetaMgr.Instance.ReturnSplitToPool()
		MetaMgr.Instance.RestoreAllHeroesFull()
	snapshot.EndRun()
	if AdventureMgr.IsLive():
		AdventureMgr.Instance.UnbindWorldSim()
	await Kernel.Scene.ChangeScene(
		ConstDefine.SCENE_CHARACTER_SELECT,
		{ConstDefine.FIELD_SELECT_PAGE: ConstDefine.SELECT_PAGE_SCENE}
	)


## 迷你世界克隆：这是房间内容，不是主世界。隐藏世界自己的 HUD/返回键，Esc 交给 Main 出房。


# 应用房间模式 .
func ApplyRoomMode() -> void:
	TitleLabel.visible = false
	BackButton.visible = false
	MapButton.visible = false
	SettingsButton.visible = false
	Minimap.visible = false
	if DebugPanel != null:
		DebugPanel.visible = false
	BigMap.visible = false
	BottomBar.visible = false
	ChatPopup.visible = false


# 战斗 .
var battle:
	get: return Ref("battle")


# 英雄视图 .
var HeroView:
	get: return Ref("hero")


# 输入视图 .
var InputView:
	get: return Ref("input")


# 怪物 .
var monster:
	get: return Ref("monster")


# NPC .
var npc:
	get: return Ref("npc")


# 队伍 .
var team:
	get: return Ref("team")


# 大地图 .
var BigMap:
	get:
		return Call("getBigMap")
	set(value):
		CallArg("setBigMap", value)


# 底栏 .
var BottomBar:
	get:
		return Call("getBottomBar")
	set(value):
		CallArg("setBottomBar", value)


# 聊天弹窗 .
var ChatPopup:
	get:
		return Call("getChatPopup")
	set(value):
		CallArg("setChatPopup", value)


# 调试面板 .
var DebugPanel:
	get:
		return Call("getDebugPanel")
	set(value):
		CallArg("setDebugPanel", value)


# 小地图 .
var Minimap:
	get:
		return Call("getMinimap")
	set(value):
		CallArg("setMinimap", value)


# 设置按钮 .
var SettingsButton:
	get:
		return Call("getSettingsButton")
	set(value):
		CallArg("setSettingsButton", value)


