extends Node

# 世界装载器,负责地图生成与选项读取,世界层装配,寻路网格构建,物件仓库事件转发,刷怪与拆怪入口.
@warning_ignore("shadowed_global_identifier")
# 冒险数据模型定义脚本,提供物件高度等常量.
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
@warning_ignore("shadowed_global_identifier")
# 世界逻辑工具脚本,提供地形查询,格子坐标换算和寻路函数.
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
# 等距瓦片宽度,单位像素.
const TILE_W := 176.0
# 等距瓦片高度,单位像素.
const TILE_H := 88.0
# 单个等距瓦片的宽高尺寸.
const TILE := Vector2(TILE_W, TILE_H)
# 默认镜头缩放倍率.
const CAMERA_ZOOM := 0.50
# 镜头允许的最小缩放倍率.
const CAMERA_ZOOM_MIN := 0.30
# 镜头允许的最大缩放倍率.
const CAMERA_ZOOM_MAX := 0.90
# 每次缩放时倍率变化的步进.
const CAMERA_ZOOM_STEP := 1.10
# 视野外扩的格子边距,供物件流式加载使用.
const VIEW_MARGIN := 8
# 对象池里闲置节点的保留秒数.
const POOL_TTL := 300.0
# 点击移动的默认最大格数.
const MOVE_RANGE := 10
# 判定浅水时允许的最大连续水格数.
const SHALLOW_WATER_MAX_CELLS := 4
# 世界逻辑每次推进的间隔秒数.
const WORLD_LOGIC_SECONDS := 1.0
# 雷击命中后的眩晕时长,按游戏内分钟计算.
const LIGHTNING_STUN_GAME_MINUTES := 5
# 雷击眩晕影响的格半径.
const LIGHTNING_STUN_RADIUS := 1
# 寻路窗口外扩的边距.
const PATH_WINDOW_MARGIN := 5
# 单次寻路步进的微秒预算.
const PATH_STEP_BUDGET_US := 3500
# 同步寻路允许的微秒预算.
const PATH_SYNC_BUDGET_US := 4000
# 分段加载时每帧最多占用的微秒数.
const LOAD_SLICE_US := 14000
# 地图生成在加载进度条里占的比例.
const LOAD_MAP_SHARE := 0.78
# 英雄描边外扩的像素边距.
const HERO_GLOW_MARGIN := 6.0
# 英雄描边线条的宽度.
const HERO_GLOW_WIDTH := 3.0
# 英雄透视显示时使用的 z 层级.
const HERO_XRAY_Z := 4096
# NPC 描边高亮使用的颜色.
const NPC_GLOW_COLOR := Color(1.0, 0.82, 0.28, 1.0)
# NPC 遮挡检测的刷新间隔秒数.
const NPC_OCCLUSION_INTERVAL := 0.1
# 默认地图索引文件路径.
const MAP_INDEX := ConstDefine.MAP_INDEX_PATH
# 随机地图生成器脚本.
const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
# 地图存档读取脚本。
const MAP_DOC := preload("res://Assets/Scripts/Adventure/MapDocument.gd")
# 世界模拟服务脚本,负责物件仓库,账本和网格构建.
const WORLD_SIM_SCRIPT := preload("res://Assets/Scripts/Adventure/sim/WorldSim.gd")
# 本地世界会话脚本,负责装配模拟服务与权威服务.
const LOCAL_WORLD_SESSION_SCRIPT := preload('res://Assets/Scripts/Core/authority/LocalWorldSession.gd')
# 战败界面场景.
const DEFEAT_SCENE := preload("res://Assets/Resources/UI/Battle/BattleDefeat.tscn")
# 复活所需道具的标识名.
const REVIVE_FEATHER := "羽毛"

# 当前显示的战败界面节点,没有显示时为空.
var pendingDefeatOverlay: Control = null
# 战败界面是否正在处理复活或返回操作.
var pendingReviveBusy := false
# 世界模拟事件与阶段常量定义脚本.
const SIM_MODEL := preload("res://Assets/Scripts/Adventure/sim/WorldSimModelDefine.gd")
# 场景交互服务脚本.
const INTERACTION_SERVICE := preload("res://Assets/Scripts/Adventure/InteractionService.gd")
# 交互物件形状数据读取工具脚本.
const INTERACT_SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")
@warning_ignore("shadowed_global_identifier")
# 物件流式加载与登记层脚本.
const OBJECT_STREAM_LAYER := preload("res://Assets/Scripts/Adventure/ObjectStreamLayer.gd")
# 飞鸟表现层脚本.
const BIRD_LAYER := preload("res://Assets/Scripts/Adventure/BirdLayer.gd")
# 鱼群表现层脚本.
const FISH_LAYER := preload("res://Assets/Scripts/Adventure/FishLayer.gd")
# 天灾表现层脚本.
const DISASTER_LAYER := preload("res://Assets/Scripts/Adventure/DisasterLayer.gd")
# 天气表现层脚本,和迷雾小地图层一样由装载器统一创建.
const WEATHER_LAYER := preload("res://Assets/Scripts/Adventure/WeatherLayer.gd")
# 迷雾与小地图表现层脚本.
const FOG_MINIMAP_LAYER := preload("res://Assets/Scripts/Adventure/FogMinimapLayer.gd")
# 世界 HUD 场景路径.
const WORLD_HUD_SCENE := "res://Assets/Resources/UI/World/WorldHud.tscn"
# 世界加载界面场景路径.
const WORLD_LOADING_SCENE := "res://Assets/Resources/UI/World/WorldLoading.tscn"
# 采集读条界面场景路径.
const GATHER_LOADING_SCENE := "res://Assets/Resources/UI/World/GatherLoading.tscn"
# 视图状态名,进入战斗时切换到这个值.
const VIEW_BATTLE := &"battle"
# 跟随队员离队长的最大格数.
const FOLLOW_LEASH := 1
# 跟随队员重新寻路的时间间隔秒数.
const FOLLOW_REPATH_SECONDS := 0.25
# 各类物件的显示高度表.
const PROP_HEIGHTS := ADVENTURE_MODEL_DEFINE.PROP_HEIGHTS
# 英雄立绘的显示尺寸.
const HERO_SIZE := Vector2(150, 176)
# 英雄立绘缩放比例.
const HERO_ART_SCALE := 0.8
# 英雄骨骼贴图所在目录.
const HERO_RIG_DIR := "art/units/rig/"
# 英雄贴图上胯部位置的纵向 UV 比例.
const HERO_HIP_UV_Y := 0.62
# 英雄默认移动速度,单位像素每秒.
const HERO_SPEED_PX := 300.0
# NPC 行走速度相对英雄速度的比例.
const NPC_WALK_SPEED_SCALE := 0.35
# 怪物 AI 状态同步间隔秒数.
const MONSTER_AI_SYNC_SECONDS := 0.5
# NPC 对话结束后恢复 AI 的缓冲秒数.
const NPC_AI_RESUME_BUFFER := 5.0
# AI 参数配置文件路径.
const AI_SETTINGS_PATH := "res://Assets/Config/data/aiSettings.json"
# AI 分级更新是否默认开启.
const AI_LOD_ENABLED_DEFAULT := true
# 近处 AI 的默认更新间隔秒数.
const AI_LOD_NEAR_INTERVAL_DEFAULT := 0.0
# 单只怪物每次思考的毫秒预算.
const AI_MONSTER_THINK_BUDGET_MS := 2.0
# 怪物寻路可展开的最大节点数.
const AI_MONSTER_PATH_NODE_BUDGET := 400
# 远处 AI 的默认更新间隔秒数.
const AI_LOD_FAR_INTERVAL_DEFAULT := 1.0
# AI 远近档切换的迟滞格数.
const AI_LOD_HYSTERESIS_DEFAULT := 2
# AI 默认感知半径,单位格.
const AI_PERCEIVE_RADIUS_DEFAULT := 8
# AI 对话事件的默认保留秒数.
const AI_DIALOGUE_EVENT_TTL_DEFAULT := 5.0
# 愤怒情绪随时间的默认变化速度.
const AI_MOD_ANGER_SPEED_DEFAULT := 0.5
# 恐惧情绪随时间的默认变化速度.
const AI_MOD_FEAR_SPEED_DEFAULT := -0.2
# 愤怒情绪影响的默认半径.
const AI_MOD_ANGER_RADIUS_DEFAULT := 1.0
# 触摸和鼠标输入切换的宽限毫秒数.
const TOUCH_MOUSE_GRACE_MS := 350
# 自由行走时每步移动的像素数.
const FREE_WALK_STEP_PX := 98.0
# 英雄走路时腿摆动的角度.
const HERO_LEG_SWING_DEG := 6.0
# 英雄走路时抬腿的高度像素.
const HERO_LEG_LIFT := 2.0
# 英雄走路时身体上下起伏的像素.
const HERO_BODY_BOB := 1.0
# 鼠标悬停高亮时叠加的颜色.
const HOVER_TINT := Color(1.24, 1.21, 1.13, 1.0)
# 到点表现与模拟事件去重的毫秒宽限.
const ARRIVAL_EVENT_GRACE_MS := 500
# 虚拟摇杆开始拖动的像素阈值.
const STICK_DRAG_THRESHOLD := 18.0
# 默认每次揭开迷雾推进的格数.
const DEFAULT_REVEAL_STEP := 3
# 出生点找不到空地时向外搜索的最大圈数.
const SPAWN_SHIFT_RING := 8

# 外部宿主传入的回调和节点引用表.
var host: Dictionary = {}
# 外部宿主提供的视图部件引用表.
var refs: Dictionary = {}
# 回调,生成顶部标题文本.
var fnTitleText := Callable()
# 回调,冻结或解除世界运行.
var fnSetWorldFrozen := Callable()
# 回调,处理返回按钮.
var fnBack := Callable()
# 回调,时钟跨天时刷新界面.
var fnClockDayChanged := Callable()
# 回调,时钟分钟变化时触发.
var fnClockMinuteChanged := Callable()
# 回调,查找离指定格最近的空位.
var fnNearestOpenCell := Callable()
# 回调,计算英雄在指定格的世界坐标.
var fnHeroPos := Callable()
# 回调,按比例适配贴图尺寸.
var fnFitTexture := Callable()
# 回调,读取当前游戏内小时数.
var fnGameHours := Callable()
# 回调,读取英雄当前所在格.
var fnHeroCellNow := Callable()
# 回调,判断移动范围是否处于激活状态.
var fnRangeActiveNow := Callable()
# 回调,判断格子能否用于交互行走.
var fnInteractionCellWalkable := Callable()
# 回调,计算交互物件的绘制矩形.
var fnInteractArtRect := Callable()
# 回调,计算交互格中心的世界坐标.
var fnInteractCellCenter := Callable()
# 回调,把世界坐标换算成所在格.
var fnInteractCellAt := Callable()
# 回调,应用房间模式的界面隐藏.
var fnApplyRoomMode := Callable()
# 回调,判断 NPC 物件是否在屋里隐藏,交互服务拦人用.
var fnNpcObjHidden := Callable()
# 回调,同步移动范围的缩放.
var fnSyncRangeScale := Callable()


# 接收宿主表和视图引用,保存全部回调和依赖.
func Setup(host: Dictionary) -> void:
	self.host = host
	refs = self.host.get("refs", {})
	# 逐项保存宿主提供的界面刷新和状态查询回调.
	fnTitleText = self.host.get("fnTitleText", Callable())
	fnSetWorldFrozen = self.host.get("fnSetWorldFrozen", Callable())
	fnBack = self.host.get("fnBack", Callable())
	fnClockDayChanged = self.host.get("fnClockDayChanged", Callable())
	fnClockMinuteChanged = self.host.get("fnClockMinuteChanged", Callable())
	fnNearestOpenCell = self.host.get("fnNearestOpenCell", Callable())
	fnHeroPos = self.host.get("fnHeroPos", Callable())
	fnFitTexture = self.host.get("fnFitTexture", Callable())
	fnGameHours = self.host.get("fnGameHours", Callable())
	# 保存剩余的英雄,交互和房间模式相关回调.
	fnHeroCellNow = self.host.get("fnHeroCellNow", Callable())
	fnRangeActiveNow = self.host.get("fnRangeActiveNow", Callable())
	fnInteractionCellWalkable = self.host.get("fnInteractionCellWalkable", Callable())
	fnInteractArtRect = self.host.get("fnInteractArtRect", Callable())
	fnInteractCellCenter = self.host.get("fnInteractCellCenter", Callable())
	fnInteractCellAt = self.host.get("fnInteractCellAt", Callable())
	fnApplyRoomMode = self.host.get("fnApplyRoomMode", Callable())
	fnNpcObjHidden = self.host.get("fnNpcObjHidden", Callable())
	fnSyncRangeScale = self.host.get("fnSyncRangeScale", Callable())


# 收尾世界,依次拆掉装载器创建的鱼群,飞鸟,物件流式加载和天灾四个表现层.
func Teardown() -> void:
	# 依次拆掉鱼群,飞鸟,物件流式加载和天灾这四个表现层.
	for _layer in [FishLayer, BirdLayer, ObjectStream, DisasterLayer]:
		if _layer != null and is_instance_valid(_layer):
			_layer.Teardown()
	# 停放在池里的节点留在世界场景里会随场景一起释放,所以拆层后把它们统一移到 Kernel 持久节点下.
	# 只在这个低频时机移动节点,不逐帧搬运,避免每帧大量更换父节点造成卡顿.
	if PoolMgr.IsLive() and PoolMgr.Instance.has_method("ReparentIdle"):
		# 取当前场景树,用来查找持久的 Kernel 节点.
		var _tree := Engine.get_main_loop() as SceneTree
		if _tree != null:
			# 找到根节点下的 Kernel 节点,池里的闲置节点会挂到它下面.
			var _kernel: Node = _tree.root.get_node_or_null("Kernel")
			if _kernel != null:
				PoolMgr.Instance.call("ReparentIdle", _kernel)


# 释放世界核心状态,清空怪物与队伍账本,解绑模拟服务并完成收尾.
func ReleaseWorldCore() -> void:
	if monsterLedger != null:
		monsterLedger.Clear()
		monsterLedger = null
	if teamLedger != null:
		teamLedger.Clear()
		teamLedger = null
	# 解绑冒险管理器和模拟服务,释放世界核心状态.
	if AdventureMgr.IsLive():
		AdventureMgr.Instance.UnbindWorldSim()
	if worldSession != null:
		worldSession.Leave('release')
		worldSession = null
		worldAuthority = null
		sim = null
	elif sim != null:
		sim.Teardown()
		sim = null


# 创建天气层和迷雾小地图层,并把它们接到环境桥和物件视图上.
func AssembleViewLayers() -> void:
	# 从宿主回调取天气层要用的界面节点列表.
	var _weatherNodes: Array = Call("fnWeatherNodes")
	# 创建天气表现层实例.
	var _weather := WEATHER_LAYER.new()
	_weather.name = "WeatherLayer"
	OtherCenter.add_child(_weather)
	_weather.Setup(_weatherNodes[0] as ColorRect, _weatherNodes[1] as ColorRect,
		_weatherNodes[2] as ColorRect, _weatherNodes[3] as ColorRect,
		_weatherNodes[4] as ColorRect, MapRoot, MapClip, ObjectsLayer,
		objects.AlphaImage, CameraZoom, TILE, objects.ObjectChildrenFlat)
	WeatherLayer = _weather
	# 取环境桥对象,用来挂接天气层.
	var _env = Ref("env")
	if _env != null:
		_env.AttachWeather(_weather)
	# 从宿主回调取迷雾小地图层要用的界面节点列表.
	var _miniNodes: Array = Call("fnMinimapNodes")
	# 创建迷雾小地图表现层实例.
	var _fogLayer := FOG_MINIMAP_LAYER.new()
	_fogLayer.name = "FogMinimapLayer"
	OtherCenter.add_child(_fogLayer)
	_fogLayer.Setup(_miniNodes[0] as Control, _miniNodes[1] as TextureRect,
		_miniNodes[2] as Panel, _miniNodes[3] as TextureRect, _miniNodes[4] as Panel,
		_miniNodes[5] as Label, _miniNodes[6] as AspectRatioContainer, TILE, PROP_HEIGHTS,
		Kernel.Assets.LoadTexture, _miniNodes[7] as Control, _miniNodes[8] as Control)
	self.FogLayer = _fogLayer
	# 取物件视图对象,用来挂接迷雾小地图层.
	var _objects = Ref("objects")
	if _objects != null:
		_objects.AttachFog(_fogLayer)


# 收尾迷雾小地图层.
func TeardownFogLayer() -> void:
	if FogLayer != null and is_instance_valid(FogLayer):
		FogLayer.Teardown()


# 调用宿主表里的无参回调,不存在或无效时返回空.
func Call(name: String) -> Variant:
	# 从宿主表里取出指定名字的回调.
	var _cb: Variant = host.get(name)
	if _cb is Callable and (_cb as Callable).is_valid():
		return (_cb as Callable).call()
	return null


# 调用宿主表里的单参回调,不存在或无效时返回空.
func CallArg(name: String, arg: Variant) -> Variant:
	# 从宿主表里取出指定名字的回调.
	var _cb: Variant = host.get(name)
	if _cb is Callable and (_cb as Callable).is_valid():
		return (_cb as Callable).call(arg)
	return null


# 读取宿主引用表里的对象,表项是有效回调时先调用再返回.
func Ref(name: String) -> Variant:
	# 从引用表里取出指定名字的对象或回调.
	var _cb: Variant = refs.get(name)
	return _cb.call() if _cb is Callable and (_cb as Callable).is_valid() else _cb


# 世界运行期间由组合根托管的状态,包括地图,网格,账本和各个世界层.
var ArrivalCell:
	get:
		return Call("get__arrival_cell")
	set(value):
		CallArg("set__arrival_cell", value)


# 最近一次到点表现的毫秒时间戳.
var ArrivalMsec:
	get:
		return Call("get__arrival_msec")
	set(value):
		CallArg("set__arrival_msec", value)


# 飞鸟表现层实例.
var BirdLayer = null


# 当前镜头缩放倍率.
var CameraZoom:
	get:
		return Call("get__camera_zoom")
	set(value):
		CallArg("set__camera_zoom", value)


# 时钟管理服务实例.
var clock: Variant = null


# 天灾或破坏产生的碎屑数据表.
var debris: Dictionary = {}


# 天灾表现层实例.
var DisasterLayer = null


# 环境桥对象,负责天气,飞鸟和世界事件.
var env:
	get: return Ref("env")


# 鱼群表现层实例.
var FishLayer = null


# 迷雾小地图层实例.
var FogLayer:
	get:
		return Call("get__fog_layer")
	set(value):
		CallArg("set__fog_layer", value)


# 成对门闸的格子对应表.
var GatePairs: Array = []


# 寻路用的 AStar 网格.
var grid := AStarGrid2D.new()


# 网格上各物件占用的格子表.
var gridFootprints: Dictionary = {}


# 本局出生格,战败复活时回到这里.
var startCell := Vector2i(-1, -1)

# 英雄当前所在格.
var HeroCell:
	get:
		return Call("get__hero_cell")
	set(value):
		CallArg("set__hero_cell", value)


# 英雄移动控制器.
var HeroController:
	get:
		return Call("get__hero_controller")
	set(value):
		CallArg("set__hero_controller", value)


# 英雄在大世界的移动速度,单位像素每秒.
var HeroSpeedPx := 0.0

# 地图配置里的跑速倍率,1.0 表示按角色速度换算出的基准跑速.
var HeroSpeedScale := 1.0


# 英雄眩晕时叠加的色调.
var HeroStunTint:
	get:
		return Call("get__hero_stun_tint")
	set(value):
		CallArg("set__hero_stun_tint", value)


# 英雄眩晕持续到的游戏分钟数.
var HeroStunUntilMinute:
	get:
		return Call("get__hero_stun_until_minute")
	set(value):
		CallArg("set__hero_stun_until_minute", value)


# 英雄在地图表上的棋子节点.
var HeroToken:
	get:
		return Call("get__hero_token")
	set(value):
		CallArg("set__hero_token", value)


# 交互物件的贴图偏移表.
var interactArtOffsets: Dictionary = {}


# 交互物件的贴图尺寸表.
var interactArtSizes: Dictionary = {}


# 交互建筑行的配置数据.
var interactBuildings: Array = []
# 副本表的配置数据, 洞入口按它查进入场景.
var interactCaves: Array = []


# 交互物件的显示名表.
var interactNames: Dictionary = {}


# 交互物件的占地形状表.
var interactShapes: Dictionary = {}


# 交互物件的自定义贴图覆盖表.
var interactSprites: Dictionary = {}


# 场景交互服务实例.
var interaction = null


# 世界是否已经完成装载.
var loaded:
	get:
		return Call("get__loaded")
	set(value):
		CallArg("set__loaded", value)


# 地图配置里的飞鸟参数.
var mapBird: Dictionary = {}


# 地图配置里的昼夜时长.
var mapClock: Dictionary = {}


# 地图配置里的物件分组.
var mapGroups: Array = []


# 地图高度,单位格.
var MapH := 64


# 地图配置里的交互物件表.
var mapInteractables: Dictionary = {}


# 地图在世界坐标里的总尺寸.
var MapSize := Vector2.ZERO


# 地图配置里的调参表.
var mapTuning: Dictionary = {}


# 地图宽度,单位格.
var MapW := 64


# 地图配置里的世界事件表.
var mapWorldEvents: Dictionary = {}


# 地图配置里的音乐区域表.
var mapMusicRegions: Array = []


# 各队员当前所在格的表.
var MemberCells:
	get:
		return Call("get__member_cells")
	set(value):
		CallArg("set__member_cells", value)


# 地图是否开启成长系统.
var mapGrowthEnabled := true
# 地图上的敌人是否提供经验.
var mapEnemyExpEnabled := true
# 是否开启怪物动态等级.
var mapDynamicLevel := false


# 遭遇战的战斗回合上限.
var MonsterBattleRounds := 0


# 怪物账本,记录已击杀怪物和重生排期.
var monsterLedger = null





# 英雄是否正在沿路径移动.
var moving:
	get:
		return Call("get__moving")
	set(value):
		CallArg("set__moving", value)


# 物件仓库,管理地图上的可交互物件.
var ObjectStore = null


# 物件流式加载层实例.
var ObjectStream = null


# 物件视图对象,负责贴图与遮挡排序.
var objects:
	get: return Ref("objects")


# 按格索引的物件表.
var ObjectsByCell: Dictionary = {}


# 移动范围显示是否激活.
var RangeActive:
	get:
		return Call("get__range_active")
	set(value):
		CallArg("set__range_active", value)


# 移动范围覆盖的格子表.
var RangeCells:
	get:
		return Call("get__range_cells")
	set(value):
		CallArg("set__range_cells", value)


# 移动范围的图像数据.
var RangeImage:
	get:
		return Call("get__range_image")
	set(value):
		CallArg("set__range_image", value)


# 移动范围的纹理.
var RangeTexture:
	get:
		return Call("get__range_texture")
	set(value):
		CallArg("set__range_texture", value)


# 所有村落禁区的格子表.
var SettlementCells: Dictionary = {}


# 世界模拟服务实例.
var sim: WORLD_SIM_SCRIPT = null


# 本局快照对象,负责读写存档.
var snapshot:
	get: return Ref("snapshot")


# 怪物刷新器.
var spawner = null


# 队伍账本,管理怪物队伍归属.
var teamLedger = null


# 地表类型图像的像素数据.
var typeImage: Image = null


# 地表类型贴图.
var typeTexture: ImageTexture = null


# 是否显示天气调试面板.
var WeatherDebugAllowed := true


# 世界权威服务实例,负责接收物件刷出与移除命令.
var worldAuthority: WorldAuthority = null


# 世界事件运行器.
var worldEvents = null


# 世界会话实例,负责装配模拟服务与权威服务.
var worldSession: Variant = null


# 返回按钮.
var BackButton:
	get:
		return Call("getBackButton")
	set(value):
		CallArg("setBackButton", value)


# 大地图关闭按钮.
var BigMapClose:
	get:
		return Call("getBigMapClose")
	set(value):
		CallArg("setBigMapClose", value)


# 迷雾显示层.
var Fog:
	get:
		return Call("getFog")
	set(value):
		CallArg("setFog", value)


# 地面显示层.
var Ground:
	get:
		return Call("getGround")
	set(value):
		CallArg("setGround", value)


# 当前地图数据表.
var Map: Dictionary = {}


# 地图按钮.
var MapButton:
	get:
		return Call("getMapButton")
	set(value):
		CallArg("setMapButton", value)


# 地图裁剪控件.
var MapClip:
	get:
		return Call("getMapClip")
	set(value):
		CallArg("setMapClip", value)


# 地图根节点.
var MapRoot:
	get:
		return Call("getMapRoot")
	set(value):
		CallArg("setMapRoot", value)


# 物件显示层节点.
var ObjectsLayer:
	get:
		return Call("getObjectsLayer")
	set(value):
		CallArg("setObjectsLayer", value)


# 其他表现层的居中容器.
var OtherCenter:
	get:
		return Call("getOtherCenter")
	set(value):
		CallArg("setOtherCenter", value)


# 移动范围边缘层.
var RangeEdge:
	get:
		return Call("getRangeEdge")
	set(value):
		CallArg("setRangeEdge", value)


# 移动范围填充层.
var RangeOverlay:
	get:
		return Call("getRangeOverlay")
	set(value):
		CallArg("setRangeOverlay", value)


# 是否处于房间模式.
var RoomMode:
	get:
		return Call("getRoomMode")
	set(value):
		CallArg("setRoomMode", value)


# 顶部标题标签.
var TitleLabel:
	get:
		return Call("getTitleLabel")
	set(value):
		CallArg("setTitleLabel", value)


# 天气表现层实例.
var WeatherLayer:
	get:
		return Call("getWeatherLayer")
	set(value):
		CallArg("setWeatherLayer", value)


# 天气雨显示层.
var WeatherRain:
	get:
		return Call("getWeatherRain")
	set(value):
		CallArg("setWeatherRain", value)


# 天气台风显示层.
var WeatherTyphoon:
	get:
		return Call("getWeatherTyphoon")
	set(value):
		CallArg("setWeatherTyphoon", value)


# 兼容旧存档,全员零血时按新局补满.
func RestoreLegacyPartyIfNeeded() -> void:
	if not MetaMgr.IsLive() or MetaMgr.Instance.HasPendingDefeat():
		return
	# 旧存档兼容,战败回营地不清血的年代留下的全员零血存档,按开新局处理补满.
	if MetaMgr.Instance.BuildWorldParty().is_empty():
		print("LEGACY 全员0血 → 按新局补满")
		MetaMgr.Instance.RestoreAllHeroesFull()


# 加载世界主流程,依次准备地图,交互数据,模拟服务,表现层和寻路网格.
func LoadWorld() -> bool:
	RestoreLegacyPartyIfNeeded()
	# 分离队伍不跨会话,重启或恢复快照时把分离队员收回角色池,不自动补进主队.
	if MetaMgr.IsLive():
		MetaMgr.Instance.ReturnSplitToPool()
	# 读取本局快照,没有存档时为空表.
	var resumeRequested: bool = AdventureMgr.Instance.takeResumeRequest()
	var exitResumeRequested: bool = AdventureMgr.Instance.takeExitResumeRequest()
	var _snap: Dictionary = snapshot.Take(resumeRequested, exitResumeRequested)
	if resumeRequested and _snap.is_empty():
		returnToCampAfterResumeFailure()
		return false
	# 旧版生成问题留下的坏图,出生点指向的城镇已经不在物件表里,只剩配楼没有主城.
	# 这种图恢复后也无法修好,直接作废旧图重新生成一局.
	if not resumeRequested and not _snap.is_empty() and not SnapshotStartsIntact(_snap.get("map", {})):
		print("SNAPSHOT 地图自检失败：starts 指向的城镇不存在，重新生成")
		snapshot.Invalidate()
		_snap = {}
	# 地图生成任务,只在需要重新生成时创建.
	var _job: Variant = null
	if _snap.is_empty():
		_job = GEN.CreateJob(MapOptions())
		while not _job.Done:
			# 计算这一帧的生成截止时间,按微秒计.
			var _deadline := Time.get_ticks_usec() + LOAD_SLICE_US
			while not _job.Done and Time.get_ticks_usec() < _deadline:
				_job.Step()
			HudView.SetLoading(float(_job.Progress) * LOAD_MAP_SHARE, str(_job.Status))
			await get_tree().process_frame
		Map = _job.Map
	else:
		# 快照恢复,同一张地图和存活物件原样载入,编辑器配置里的昼夜,交互和飞鸟仍按本次入口读取.
		MapOptions()
		Map = _snap["map"]
		HudView.SetLoading(LOAD_MAP_SHARE, "恢复上次进度")
	Map["id"] = "runtime"
	Map["name"] = "随机地图"
	# 取出快照里保存的时钟状态.
	var _savedClock: Variant = _snap.get("clock", {})
	MapW = int(Map.get("width", 64))
	MapH = int(Map.get("height", 64))
	# 先读取手动交互配置,计算物件占地和行走网格都要用到,不能等到后面再补算.
	interactShapes = INTERACT_SHAPES.LoadShapes()
	interactSprites = INTERACT_SHAPES.LoadSprites()
	interactArtSizes = INTERACT_SHAPES.LoadArtSizes()
	interactArtOffsets = INTERACT_SHAPES.LoadArtOffsets()
	interactBuildings = INTERACT_SHAPES.LoadBuildingRows()
	interactCaves = INTERACT_SHAPES.LoadCaveRows()
	interactNames = INTERACT_SHAPES.LoadNames()
	# 取寺庙的占地形状数据,后面打印调试信息用.
	var _templeShape := INTERACT_SHAPES.ShapeOf(interactShapes, "prop:temple")
	print("INTERACT_DATA buildings=%s temple_passage=%d temple_blocked=%d temple_art=%s" % [
		Time.get_datetime_string_from_unix_time(
			FileAccess.get_modified_time(INTERACT_SHAPES.BUILDINGS_PATH)),
		INTERACT_SHAPES.PassageOf(_templeShape).size(),
		INTERACT_SHAPES.BlockedOf(_templeShape).size(),
		str(interactArtSizes.get("prop:temple", "auto"))])
	# 旧地图存档里怪物的名字可能写死成守卫,身份后到而名字先写.
	# 读入后按 enemyId 重新取一次名字,已有地图不用重新生成也能显示真名.
	var _mapEnemies: Array = GEN.LoadEnemies()
	# 遍历地图物件表,把旧怪物名字按身份重新取一遍.
	for _rawMonster in Map.get("objects", []):
		if not (_rawMonster is Dictionary):
			continue
		# 当前遍历到的物件数据.
		var _monsterObj: Dictionary = _rawMonster
		if str(_monsterObj.get("type", "")) != "monster":
			continue
		# 读出怪物的敌人编号并去掉首尾空格.
		var _enemyId := str(_monsterObj.get("enemyId", "")).strip_edges()
		if not _enemyId.is_empty():
			_monsterObj["name"] = GEN.EnemyName(_mapEnemies, _enemyId)
	# 先计算村庄禁区,恢复快照里的旧怪物也要先清掉再放进仓库.
	BuildSettlementCells(Map)
	# 物件仓库和刷怪入口都归模拟服务管理,仓库沿用 map.objects 同一个数组装载,存档格式无需改动.
	SimBoot()
	ObjectStore = sim.Store()
	# 物件行里的 name 覆盖景物和配楼的显示名,城镇与矿洞保留生成时写好的 owner 和 resource 名称.
	for _rawNameObj in Map.get("objects", []):
		if not (_rawNameObj is Dictionary):
			continue
		# 当前遍历到的物件数据.
		var _nameObj: Dictionary = _rawNameObj
		# 山石也跳过,场景物体表的行名是编辑器标签,例如山脉(大山)和石堆.
		# 套到游戏里会把生成器给出的山脉和岩石文案替换掉.
		var _nameType := str(_nameObj.get("type", ""))
		if _nameType == "town" or _nameType == "mine" or _nameType == "resource" \
				or _nameType == "chest" or _nameType == "mountain" or _nameType == "rock":
			continue
		# 计算这个物件在交互配置里的查找键.
		var _nameKey := INTERACT_SHAPES.KeyOf(_nameObj)
		# 从交互名字表里取出配置的行名并去掉首尾空格.
		var _rowName := str(interactNames.get(_nameKey, "")).strip_edges()
		if not _rowName.is_empty():
			_nameObj["name"] = _rowName
	ObjectsByCell = ObjectStore.ByCell()
	gridFootprints = ObjectStore.Footprints()
	spawner = sim.Spawner()
	# 挖掘账本必须在交互服务之前建好,交互服务创建后就会持有它的引用.
	sim.SetupDig(Map.get("digCells", []), Callable(sim, "DayNow"))
	interaction = INTERACTION_SERVICE.new()
	interaction.Setup(ObjectStore, Kernel.Events, DataMgr.Instance,
		HudView.OnInteractionResult, fnInteractionCellWalkable, mapInteractables, interactShapes,
		interactBuildings, fnInteractArtRect, fnInteractCellCenter, fnInteractCellAt, TILE,
		interactCaves)
	interaction.SetDigLedger(sim.DigLedger())
	interaction.SetDoorAutoTrigger(
		InputView.ReadDoorTrigger() == ConstDefine.DOOR_TRIGGER_AUTO)
	# 保存地图引用,供地形查询回调使用.
	var _terrainMap: Dictionary = Map
	interaction.SetTerrainProvider(
		func(cell: Vector2i) -> int: return WORLD_LOGIC.TerrainAt(_terrainMap, cell))
	# 森林地表的树由景物层绘制,不在物件仓库里,这里把判断格子上有没有树和移除树的能力接入交互服务.
	# 每采掉一棵树就标记一次快照变脏,因为树不在仓库里,仓库信号覆盖不到.
	interaction.SetForestTreeProvider(
		func(cell: Vector2i) -> bool:
			return is_instance_valid(ObjectStream) and bool(ObjectStream.HasTreeAt(cell)),
		func(cell: Vector2i) -> bool:
			return is_instance_valid(ObjectStream) and bool(ObjectStream.RemoveTreeAt(cell)))
	interaction.SetTimedUI(Callable(HudView, "StartGatherLoading"))
	# 进屋的 NPC 不参与点击和按键交互，隐藏判定由 NPC 视图提供
	if fnNpcObjHidden.is_valid():
		interaction.SetNpcHiddenCheck(fnNpcObjHidden)
	if sim != null:
		sim.SetInteraction(interaction)
	# 应用地图调参,然后分帧铺设地面并创建迷雾和范围层.
	ApplyTuning()
	HudView.SetLoading(0.78, "铺设地面纹理")
	await get_tree().process_frame
	SetupGround()
	HudView.SetLoading(0.80, "准备迷雾与行走范围")
	await get_tree().process_frame
	SetupLayers()
	# 灾害状态归天灾层所有,物件层通过访问器拿到同一份焦痕引用并写入.
	env.ConfigureDisaster(Map, MapW, MapH, MapRoot, MapClip,
		ObjectsByCell, gridFootprints, debris, typeImage, typeTexture, ObjectStore)
	# 共享登记表按引用交给物件层,清空动作在物件层的 BuildObjectsStaged 里完成.
	ObjectStream.ConfigureMap(Map, MapW, MapH, MapRoot, MapClip,
		ObjectsByCell, gridFootprints, debris, DisasterLayer.Scorched(), ObjectStore)
	# 手动障碍要在 BuildObjectsStaged 计算占地之前传进去.
	ObjectStream.SetInteractShapes(interactShapes)
	ObjectStream.SetArtSizes(interactArtSizes)
	ObjectStream.SetArtOffsets(interactArtOffsets)
	ObjectStream.SetArtOverrides(interactSprites)
	# 飞鸟和鱼归环境桥管理,落点索引直接引用物件层的活数据,飞鸟参数整段传给飞鸟层.
	env.ConfigureBirdsFish(Map, MapW, MapH, MapRoot, MapClip,
		ObjectsByCell, ObjectStream, mapBird)
	HudView.SetLoading(0.82, "绘制小地图")
	await get_tree().process_frame
	HudView.SetupMinimap()
	clock = ClockMgr.Instance
	if ClockMgr.IsLive():
		# 时间状态归模拟服务管理,时钟服务只负责显示,昼夜设定先写入模拟,再从模拟状态同步回来.
		clock.BindSim(sim)
		clock.SetDayNight(float(mapClock.get(ConstDefine.FIELD_DAY_MINUTES, ClockModelDefine.DEFAULT_DAY_MINUTES)),
			float(mapClock.get(ConstDefine.FIELD_NIGHT_MINUTES, ClockModelDefine.DEFAULT_NIGHT_MINUTES)))
		clock.SetLightHours(float(mapClock.get(ConstDefine.FIELD_DUSK_HOUR, ClockModelDefine.DUSK_START_HOUR)),
			float(mapClock.get(ConstDefine.FIELD_DAWN_HOUR, ClockModelDefine.DAWN_START_HOUR)))
		Kernel.Events.Subscribe(Topics.CLOCK_DAY_CHANGED, fnClockDayChanged, 0, false, self)
		# 雷击定身按顶部时钟的分钟数推进,让时钟主动上报分钟变化,不逐帧查询.
		if not clock.MinuteChanged.is_connected(fnClockMinuteChanged):
			clock.MinuteChanged.connect(fnClockMinuteChanged)
		# 快照恢复时时间要在怪物账本和世界事件排班之前写回,日期和排班才能对得上.
		if snapshot.IsRestored() and _savedClock is Dictionary and clock.has_method("ImportState"):
			clock.ImportState(_savedClock)
	await BuildObjectsStaged()
	HudView.SetLoading(0.94, "载入英雄立绘")
	await get_tree().process_frame
	HeroView.BuildHero()
	await BuildGridStaged()
	ConnectObjectStore()
	# 怪物账本归模拟服务管理,天数通过 clock day 端口读取,时钟仍由视图管理,拆分怪物和补刷都走模拟的刷怪入口.
	sim.SetupLedger(npc.AISettings())
	monsterLedger = sim.Ledger()
	# 队伍账本独立维护,单个怪物默认自成一队,teamId 相同的怪物归为一队.
	sim.SetupTeamLedger()
	teamLedger = sim.TeamLedger()
	# 死亡入口在第 4 步接入,战斗结算发出怪物死亡事件,账本记录死亡并拆分对应怪物.
	Kernel.Events.Subscribe(Topics.MONSTER_DIED, monsterLedger.HandleDeath, 0, false, self)
	npc.SetupNpcBrain()
	npc.SetupNpcUnits()
	monster.SetupMonsterAI()
	# 名字标签层先建, 气泡层后建, 同一层深下气泡画在名字上面
	npc.SetupNameTags()
	npc.SetupWorldMarkers()
	npc.SetupNpcSpeech()
	if interaction != null:
		interaction.RebuildCover()
	worldEvents = env.SetupWorldEvents(mapWorldEvents)
	# 取出地图配置里的出生点列表.
	var _starts: Array = Map.get("starts", [])
	if not _starts.is_empty():
		# 取第一个出生点里的英雄坐标信息.
		var _hero: Dictionary = (_starts[0] as Dictionary).get("hero", {})
		HeroCell = Vector2i(int(_hero.get("x", 0)), int(_hero.get("y", 0)))
	startCell = HeroCell
	if snapshot.IsRestored():
		# 取出快照里保存的英雄格坐标.
		var _savedHero: Variant = _snap.get("hero", null)
		if _savedHero is Array and (_savedHero as Array).size() >= 2:
			HeroCell = Vector2i(int((_savedHero as Array)[0]), int((_savedHero as Array)[1]))
	if WORLD_LOGIC.InBounds(HeroCell, MapW, MapH) and grid.is_point_solid(HeroCell):
		# 出生格落在建筑占地里时不凿开障碍,凿开一格等于允许角色站进屋里,用户多次反馈过.
		# 改为把英雄挪到最近的一块空地,城镇和房屋保持完整.
		HeroCell = fnNearestOpenCell.call(HeroCell)
	# 英雄格归模拟服务管理,出生格和存档恢复格计算完后写入模拟,视图缓存再从模拟读回.
	if sim != null:
		sim.SetHeroCell(HeroCell)
		HeroCell = sim.HeroCellValue()
	HeroToken.position = fnHeroPos.call(HeroCell)
	HeroView.SetupHeroLocomotion()
	HudView.SetLoading(0.985, "揭开迷雾")
	await get_tree().process_frame
	objects.ResortSprites()
	# 记录迷雾状态是否从快照成功恢复.
	var _fogRestored := false
	if snapshot.IsRestored():
		# 恢复存档时先写回迷雾,树木和雷击压暗状态,随后 InputView.CenterOn 的首次流式挂载才能按恢复后的状态显示.
		# 迷雾缺失或尺寸不符时退回开局重新揭开,避免整张地图一直黑着.
		_fogRestored = snapshot.Apply(_snap)
	if not _fogRestored:
		objects.RevealBuildings()
		FogLayer.RevealStart(HeroCell)
	objects.ResetReveal(HeroCell)
	# 读档时首屏流式加载可能按迷雾尚未写回的状态把棋子挂成不可见,而 ImportExplored 不会逐格揭雾.
	# 这里按写回后的探索表整体校正一次可见性,避免进场先空一片,走动后才成批弹出.
	if _fogRestored and is_instance_valid(ObjectStream):
		ObjectStream.RefreshVisibility()
	# 揭开迷雾和建筑会在上面那次重排之后补挂棋子,再重排一次,避免开局出现一帧层级为零.
	objects.ResortSprites()
	objects.UpdateOcclusion()
	TitleLabel.text = fnTitleText.call()
	HudView.SetHint(team.IdleHint())
	if interaction != null:
		interaction.UpdateHeroCell(HeroCell, false)
		# 读取当前格上可交互目标的名字.
		var _targetName: String = interaction.CurrentTargetName()
		if not _targetName.is_empty():
			HudView.SetHint("可交互：%s（按 E / 点击）" % _targetName)
	fnSyncRangeScale.call()
	# 连接地图裁剪层的输入和鼠标离开事件,以及返回和地图按钮.
	MapClip.gui_input.connect(InputView.OnMapInput)
	MapClip.mouse_exited.connect(HudView.ClearHoverHighlight)
	MapClip.mouse_exited.connect(InputView.OnMapMouseExited)
	BackButton.pressed.connect(fnBack)
	HudView.UI.homeButton.pressed.connect(returnToHome)
	MapButton.pressed.connect(HudView.ToggleBigMap)
	BigMapClose.pressed.connect(HudView.CloseBigMap)
	InputView.CenterOn(HeroCell)
	MapRoot.modulate = Color(0.92, 0.96, 0.92, 1.0)
	HudView.UpdateHeroLabel()
	# 把镜头对准英雄,刷新界面显示并处理房间模式.
	HudView.UpdateMinimap()
	HudView.ShowCellInfo(HeroCell)
	if RoomMode:
		fnApplyRoomMode.call()
	InputView.ApplyMoveMode()
	HudView.SetLoading(1.0, "进入世界")
	return true


# 读档失败时保留原快照，回到营地提示。
func returnToCampAfterResumeFailure() -> void:
	Kernel.Scene.call_deferred("ChangeScene", ConstDefine.sceneCamp, {
		"characterId": Kernel.Roster.CurrentId(),
		"resumeError": true,
	})


# 创建并配置世界模拟服务,接入地图,物件仓库,队伍账本和迷雾层.
func SimBoot() -> void:
	# 定义查询区域里有没有树的回调.
	var _treePort: Callable = func(center: Vector2i, radius: int) -> bool:
		return is_instance_valid(ObjectStream) and ObjectStream.AreaHasTree(center, radius)
	# 定义判断物件能否被风托起的回调.
	var _liftPort: Callable = func(obj: Dictionary) -> bool:
		return env != null and env.IsWindLiftable(obj)
	# 组装模拟服务的初始配置.
	var _config := {
		"seed": int(Map.get("seed", 0)),
		"map": Map,
		"dayMinutes": float(mapClock.get(ConstDefine.FIELD_DAY_MINUTES,
			ClockModelDefine.DEFAULT_DAY_MINUTES)),
		"nightMinutes": float(mapClock.get(ConstDefine.FIELD_NIGHT_MINUTES,
			ClockModelDefine.DEFAULT_NIGHT_MINUTES)),
		# 其余配置包括时钟初始状态,成长与经验开关,动态等级和制作能力.
		"clockRunning": false,
		"growthEnabled": mapGrowthEnabled,
		"enemyExpEnabled": mapEnemyExpEnabled,
		"monsterDynamicLevel": mapDynamicLevel,
		"craftCapabilities": Map.get("craftCapabilities", []),
	}
	# 组装模拟服务要用的外部能力端口.
	var _ports := {
		"tile": TILE,
		"areaHasTree": _treePort,
		"windLiftable": _liftPort,
	}
	# 通过本地世界会话装配模拟服务与权威服务,再取出模拟服务实例.
	worldSession = LOCAL_WORLD_SESSION_SCRIPT.new()
	worldSession.Enter({
		"sim": WORLD_SIM_SCRIPT.new(),
		"config": _config,
		"ports": _ports,
		"map": Map,
		"mapW": MapW,
		"mapH": MapH,
		"interactShapes": interactShapes,
	})
	sim = worldSession.call("Sim") if worldSession.has_method("Sim") else null
	worldAuthority = worldSession.Authority()
	if AdventureMgr.IsLive():
		AdventureMgr.Instance.BindWorldSim(sim)
	if FogLayer != null and FogLayer.has_method("BindSim"):
		FogLayer.BindSim(sim)


# 读取地图配置，生成随机地图需要的选项。
func MapOptions() -> Dictionary:
	# 创建地图数据对象，用来读地图配置。
	var _document := MAP_DOC.new()
	# 必须先打开地图再读选项,options 是按当前地图计算的,顺序反了只会拿到默认的 64x64.
	mapInteractables = {}
	mapWorldEvents = {}
	mapMusicRegions = []
	# 暂存待打开的地图路径,为空时使用默认地图索引.
	var _pendingMap := ""
	if AdventureMgr.Instance != null:
		_pendingMap = str(AdventureMgr.Instance.TakePendingMapPath())
	# 记下地图是否打开成功。
	var _opened := false
	if _pendingMap.is_empty():
		_opened = _document.Open(MAP_INDEX)
	else:
		_opened = _document.OpenMap(_pendingMap)
	if _opened:
		# 地图打开成功后读取时钟,调参,飞鸟,交互物件,世界事件和音乐区域配置.
		mapClock = _document.Clock()
		mapTuning = _document.Tuning()
		mapBird = _document.Bird()
		mapInteractables = _document.Interactables
		mapWorldEvents = _document.WorldEvents()
		mapMusicRegions = _document.MusicRegions()
	mapGroups = _document.Groups
	# 读取地图算出来的生成选项。
	var _options: Dictionary = _document.Options()
	# 左侧天气测试面板用于切换全天气,飓风和飞鸟,在随机地图编辑器里可以关掉.
	WeatherDebugAllowed = bool(_options.get("showWeatherDebug", true))
	team.ApplyTeamHudVisibility()
	_options["contentMode"] = _document.ContentMode
	_options["fixedMonsters"] = _document.FixedMonsters
	_options["monsterDensity"] = _document.MonsterDensity
	_options["monsterRoster"] = _document.MonsterRoster
	_options["monsterRespawnDays"] = _document.MonsterRespawnDays
	_options["monsterBase"] = _document.MonsterBase
	_options["monsterBattleRounds"] = _document.MonsterBattleRounds
	# 把怪物密度,列表,重生天数,基础和动态等级,等级上下限等配置写入生成选项.
	_options["monsterDynamicLevel"] = _document.MonsterDynamicLevel
	_options["monsterDynamicSpread"] = _document.MonsterDynamicSpread
	_options["monsterLevelMin"] = _document.MonsterLevelMin
	_options["monsterLevelMax"] = _document.MonsterLevelMax
	_options["mapLevelCap"] = _document.MapLevelCap
	if MetaMgr.IsLive():
		MetaMgr.Instance.SetHeroLevelCap(_document.MapLevelCap)
	mapDynamicLevel = _document.MonsterDynamicLevel
	if _document.MonsterDynamicLevel and MetaMgr.IsLive():
		# 动态等级取所有上阵角色中的最高等级,包括主队和分离队,只影响怪物和精英,不改变玩家角色.
		var _baseLevel := maxi(1, MetaMgr.Instance.DeployedMaxLevel())
		_options["dynamicLevelBase"] = _baseLevel
	_options["growthEnabled"] = _document.GrowthEnabled
	mapGrowthEnabled = _document.GrowthEnabled
	_options["enemyExpEnabled"] = _document.EnemyExpEnabled
	mapEnemyExpEnabled = _document.EnemyExpEnabled
	_options["minePerZone"] = _document.MinePerZone
	_options["mineSpacing"] = _document.MineSpacing
	_options["dig"] = _document.Dig
	# 模板里的宝箱交互行随地图生成走,生成时按 chest id 和 count 放置宝箱,奖励覆盖写入物件 params.
	_options["chestPlacements"] = mapInteractables.get("chests", [])
	# 遭遇战也读取这个值,发出战斗请求事件时按它携带 maxRounds.
	MonsterBattleRounds = maxi(0, int(_options.get("monsterBattleRounds", 0)))
	# 临时测试手段,命令行带 seed 参数时固定地图种子,方便复用同一张地图调试传送坐标.
	# 不带参数时仍然每局随机,测试完成后这几行代码可以删除.
	var _forcedSeed := 0
	# 遍历命令行传入的用户参数,查找固定种子参数.
	for _rawArg in OS.get_cmdline_user_args():
		# 当前遍历到的命令行参数.
		var _arg := str(_rawArg)
		if _arg.begins_with("--seed="):
			_forcedSeed = int(_arg.substr(7))
	if _forcedSeed > 0:
		_options["seed"] = _forcedSeed
	else:
		# 创建随机数生成器,用来生成本局地图种子.
		var _seedRng := RandomNumberGenerator.new()
		_seedRng.randomize()
		_options["seed"] = int((_seedRng.randi() ^ Time.get_ticks_usec()) & 0x7fffffff)
	print("WORLD SEED %d" % int(_options["seed"]))
	return _options


# 设置地面层尺寸,生成地表类型贴图并传给地面着色器.
func SetupGround() -> void:
	MapSize = Vector2((MapW + MapH) * TILE_W * 0.5, (MapW + MapH) * TILE_H * 0.5)
	Ground.position = Vector2.ZERO
	Ground.size = MapSize
	# 云影几何由天气层负责,这里把地图尺寸传给它.
	WeatherLayer.ConfigureMap(MapSize, MapW, MapH, Map)
	# 取地面着色器材质,取不到就直接返回.
	var _material := Ground.material as ShaderMaterial
	if _material == null:
		return
	# 取出地图的逐格地形号表.
	var _tiles: Array = Map.get("tiles", [])
	# 地表类型图采用整块写入,地形号只占 R 通道,G 和 B 为 0,A 为 255.
	# 先生成 0 到 255 的量化字查表,再按行查表填充 PackedInt32Array.
	# 最后用 to byte array 交给 create from data,省掉逐格 set pixel 的颜色装箱和调用开销.
	# 量化函数 WorldLogic.RgbaWord 的结果与 set pixel 写 RGBA8 逐位一致.
	# 超出范围的地形号按 set pixel 的钳位规则取 0 或 255.
	var _idWords := PackedInt32Array()
	_idWords.resize(256)
	# 为 0 到 255 的每个地形号预先生成 RGBA 量化字.
	for _i in range(256):
		_idWords[_i] = WORLD_LOGIC.RgbaWord(Color(float(_i) / 255.0, 0.0, 0.0, 1.0))
	# 保存整张地表类型图的量化字数组.
	var _words := PackedInt32Array()
	_words.resize(MapW * MapH)
	# 逐行遍历地图高度.
	for _y in range(MapH):
		# 取当前行的地形号数组,缺行时用空数组.
		var _row: Array = _tiles[_y] if _y < _tiles.size() else []
		# 当前行在整张图数组里的起始下标.
		var _base: int = _y * MapW
		# 逐列遍历地图宽度.
		for _x in range(MapW):
			# 取当前格的地形号,缺列时按 0 处理.
			var _terrainId := int(_row[_x]) if _x < _row.size() else 0
			_words[_base + _x] = _idWords[clampi(_terrainId, 0, 255)]
	# 用量化字数组一次性创建地表类型图像.
	var _image := Image.create_from_data(MapW, MapH, false, Image.FORMAT_RGBA8,
		_words.to_byte_array())
	typeImage = _image
	typeTexture = ImageTexture.create_from_image(_image)
	# 把地表类型贴图和等距格几何参数传给地面着色器,区域种子用地图种子打散.
	_material.set_shader_parameter("typeMap", typeTexture)
	_material.set_shader_parameter("mapSize", Vector2(MapW, MapH))
	_material.set_shader_parameter("rectSize", MapSize)
	_material.set_shader_parameter("originOffset", Vector2(MapH * TILE_W * 0.5, TILE_H * 0.5))
	_material.set_shader_parameter("halfW", TILE_W * 0.5)
	_material.set_shader_parameter("halfH", TILE_H * 0.5)
	_material.set_shader_parameter("regionSeed", float(absi(int(Map.get("seed", 0))) % 997) * 1.37)


# 应用地图调参,更新跑速倍率,揭雾半径,风速倍率和揭雾步进.
func ApplyTuning() -> void:
	HeroSpeedScale = 1.0
	if not mapTuning.is_empty():
		# heroSpeed 是跑速倍率,1.0 表示按角色速度换算出的基准跑速,单张地图可以微调.
		HeroSpeedScale = maxf(float(mapTuning.get(ConstDefine.FIELD_HERO_SPEED, 1.0)), 0.0)
		# 读取地图配置里的揭雾半径.
		var _radius := float(mapTuning.get(ConstDefine.FIELD_REVEAL_RADIUS, 0.0))
		if _radius >= 1.0:
			if FogLayer != null and is_instance_valid(FogLayer):
				FogLayer.call("SetRevealRadius", _radius)
			elif sim != null:
				# 迷雾层还没创建时,ApplyTuning 早于 SetupLayers,先把揭雾半径写进模拟服务,规则只有一个写入者.
				sim.SetRevealRadius(_radius)
		# 两档风速倍率,微风档影响雨雪雾和云影,也影响微风中的树,中风档额外影响树.
		if WeatherLayer != null and is_instance_valid(WeatherLayer):
			WeatherLayer.call("SetWindScales",
				float(mapTuning.get(ConstDefine.FIELD_WIND_SPEED_LIGHT, 1.5)),
				float(mapTuning.get(ConstDefine.FIELD_WIND_SPEED_MODERATE, 3.0)))
		objects.SetRevealEvery(maxi(
			int(round(float(mapTuning.get(ConstDefine.FIELD_REVEAL_STEP, DEFAULT_REVEAL_STEP)))), 1))
	RefreshHeroSpeedPx("")


# 计算大世界跑速,等于角色速度点乘以每点像素数和地图倍率,heroId 为空时取主控角色或队长.
func RefreshHeroSpeedPx(heroId: String) -> void:
	HeroSpeedPx = 0.0
	if not MetaMgr.IsLive():
		return
	# 优先使用传入的角色编号,为空时再找主控角色.
	var _id := heroId
	if _id.is_empty() and team != null:
		_id = str(team.ControlledId)
	if _id.is_empty():
		_id = str(MetaMgr.Instance.CaptainId())
	if _id.is_empty():
		return
	HeroSpeedPx = float(MetaMgr.Instance.HeroSpeedPoints(_id)) \
		* ConstDefine.WORLD_PX_PER_SPEED * HeroSpeedScale


# 创建迷雾,移动范围,物件流式,飞鸟,鱼群和天灾等表现层,并设置共用几何参数.
func SetupLayers() -> void:
	RangeActive = false
	RangeCells.clear()
	# 迷雾建图由迷雾层负责,这里把它的纹理交给主迷雾层和天气层.
	FogLayer.ConfigureFog(MapW, MapH)
	RangeImage = Image.create(MapW, MapH, false, Image.FORMAT_RGBA8)
	RangeImage.fill(Color(0, 0, 0, 0))
	RangeTexture = ImageTexture.create_from_image(RangeImage)
	# 取迷雾层的着色器材质,用来传入迷雾纹理.
	var _fogMaterial := Fog.material as ShaderMaterial
	if _fogMaterial != null:
		_fogMaterial.set_shader_parameter("exploredMap", FogLayer.FogTexture())
	# 雨层等距参数和雨丝遮罩由天气层负责,这里把迷雾纹理传给它.
	WeatherLayer.ConfigureRain(FogLayer.FogTexture())
	# 物件登记和流式加载由物件层负责,这里注入贴图图标加载,阴影适配和视图回调.
	ObjectStream = OBJECT_STREAM_LAYER.new()
	OtherCenter.add_child(ObjectStream)
	ObjectStream.Setup(ObjectsLayer, FogLayer, PoolMgr.Instance,
		TILE_W, TILE_H, TILE, CameraZoom, VIEW_MARGIN,
		PROP_HEIGHTS, DISASTER_LAYER.SCORCHED_TINT, HERO_SIZE, HERO_ART_SCALE,
		Kernel.Assets.LoadTexture, Kernel.Assets.LoadIcon,
		HeroView.SoftShadowTexture, fnFitTexture, objects.AlphaAt,
		objects.ApplyTokenAlpha, objects.ResortSprites)
	# 把流式层接到物件视图,传入采集节点表并连接构建进度回调.
	objects.AttachStream(ObjectStream)
	ObjectStream.SetGatherNodes(interaction.GatherNodeStore())
	ObjectStream.BuildProgress.connect(HudView.SetLoading)
	# 飞鸟由飞鸟层负责,对象池保留时间使用对象池保留时长常量,节点注入方式与迷雾层天气层相同.
	BirdLayer = BIRD_LAYER.new()
	OtherCenter.add_child(BirdLayer)
	BirdLayer.Setup(ObjectsLayer, FogLayer, PoolMgr.Instance, WeatherRain,
		TILE, CameraZoom, POOL_TTL, objects.ObjectChildrenFlat)
	# 鱼群由鱼群层负责,直接传入物件父层,迷雾和层序回调,鱼窝按镜头周围岸带即时扫描.
	FishLayer = FISH_LAYER.new()
	OtherCenter.add_child(FishLayer)
	FishLayer.Setup(ObjectsLayer, FogLayer, TILE, CameraZoom,
		objects.ResortSprites)
	# 天灾由天灾层负责,传入 13 个视图回调和共享登记表.
	DisasterLayer = DISASTER_LAYER.new()
	OtherCenter.add_child(DisasterLayer)
	DisasterLayer.Setup(ObjectsLayer, PoolMgr.Instance, ObjectStream, FogLayer,
		WeatherTyphoon, TILE, CameraZoom,
		fnGameHours, fnHeroCellNow, fnRangeActiveNow,
		objects.ResortSprites, HudView.PatchMinimapCells, HudView.UpdateMinimap,
		HudView.ShowCellInfo, HudView.SetHint, InputView.CloseMoveRange)
	env.AttachLayers(DisasterLayer, BirdLayer, FishLayer)
	# 音乐区域来自地图 JSON 的 musicRegions 段,空表表示全图使用默认音乐.
	env.ConfigureMusic(mapMusicRegions)
	# 取移动范围填充层的着色器材质.
	var _rangeMaterial := RangeOverlay.material as ShaderMaterial
	if _rangeMaterial != null:
		_rangeMaterial.set_shader_parameter("rangeMap", RangeTexture)
	# 取移动范围边缘层的着色器材质.
	var _edgeMaterial := RangeEdge.material as ShaderMaterial
	if _edgeMaterial != null:
		_edgeMaterial.set_shader_parameter("rangeMap", RangeTexture)
		_edgeMaterial.set_shader_parameter("blockOnly", true)
	ApplyLayerGeometry(Fog)
	ApplyLayerGeometry(RangeOverlay)
	ApplyLayerGeometry(RangeEdge)
	RangeOverlay.hide()
	RangeEdge.hide()


# 设置迷雾和范围层的尺寸,并把等距格几何参数传给着色器.
func ApplyLayerGeometry(layer: ColorRect) -> void:
	layer.position = Vector2.ZERO
	layer.size = MapSize
	# 取图层着色器材质,取不到就直接返回.
	var _material := layer.material as ShaderMaterial
	if _material == null:
		return
	_material.set_shader_parameter("mapSize", Vector2(MapW, MapH))
	_material.set_shader_parameter("rectSize", MapSize)
	_material.set_shader_parameter("originOffset", Vector2(MapH * TILE_W * 0.5, TILE_H * 0.5))
	_material.set_shader_parameter("halfW", TILE_W * 0.5)
	_material.set_shader_parameter("halfH", TILE_H * 0.5)


# 按帧准备物件层,重置状态后交给物件流式层构建.
func BuildObjectsStaged() -> void:
	## 各类状态由对应模块自己重置,物件登记,模板池和流式格由物件流式层负责.
	## 模块被移除后重置流程仍要各自检查存活,缺少模块时照常继续.
	if HeroToken != null and is_instance_valid(HeroToken) and HeroStunUntilMinute > 0:
		HeroToken.modulate = HeroStunTint
	HeroStunUntilMinute = 0
	if HeroController != null:
		HeroController.Abort()
	moving = false
	# 取环境桥对象,用来重置怪物眩晕和表现层.
	var _env = Ref("env")
	if _env != null:
		_env.ResetMonsterStuns()
	_env.ResetLayers()
	debris.clear()
	if is_instance_valid(ObjectStream):
		await ObjectStream.BuildObjectsStaged()


# 检查快照里的出生点城镇是否都还在物件表里.
func SnapshotStartsIntact(map: Dictionary) -> bool:
	# 取出地图里的出生点列表.
	var _starts: Array = map.get("starts", [])
	if _starts.is_empty():
		return true
	# 收集地图物件表里所有物件编号.
	var _ids: Dictionary = {}
	# 遍历地图物件表,记录每个物件的编号.
	for _raw in map.get("objects", []):
		if _raw is Dictionary:
			_ids[str((_raw as Dictionary).get("id", ""))] = true
	# 遍历每个出生点,检查它指向的城镇是否存在.
	for _raw in _starts:
		if not (_raw is Dictionary):
			continue
		# 取出出生点指向的城镇编号.
		var _townId := str((_raw as Dictionary).get("town", ""))
		if not _townId.is_empty() and not _ids.has(_townId):
			return false
	return true


# 计算村落禁区格子,并清掉禁区里的怪物.
func BuildSettlementCells(map: Dictionary) -> void:
	SettlementCells.clear()
	# 计算所有村落禁区的矩形范围.
	var _rects: Array = GEN.SettlementRects(map, mapGroups, interactShapes)
	if _rects.is_empty():
		return
	# 遍历每个村落禁区矩形.
	for _rawRect in _rects:
		# 当前遍历到的禁区矩形.
		var _rect: Rect2i = _rawRect
		# 逐行遍历禁区范围,并限制在地图内.
		for _y in range(maxi(_rect.position.y, 0), mini(_rect.end.y, MapH)):
			# 逐列遍历禁区范围,并限制在地图内.
			for _x in range(maxi(_rect.position.x, 0), mini(_rect.end.x, MapW)):
				SettlementCells[Vector2i(_x, _y)] = true
	# 保存清掉禁区怪物后剩下的物件.
	var _kept: Array = []
	# 遍历地图物件表,过滤掉落在村落禁区里的怪物.
	for _raw in (map.get("objects", []) as Array):
		if _raw is Dictionary:
			# 当前遍历到的物件数据.
			var _obj: Dictionary = _raw
			if str(_obj.get("type", "")) == "monster":
				# 计算物件所在格坐标.
				var _cell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
				if SettlementCells.has(_cell):
					continue
		_kept.append(_raw)
	map["objects"] = _kept


# 连接物件仓库和模拟服务的事件.
func ConnectObjectStore() -> void:
	if ObjectStore == null or sim == null:
		return
	sim.BindObjectEvents()
	sim.EventsOut.connect(OnSimEvents)


# 处理模拟服务发出的物件,英雄,时钟和天灾事件.
func OnSimEvents(events: Array) -> void:
	# 遍历模拟服务发来的事件列表.
	for _raw in events:
		if not (_raw is Dictionary):
			continue
		# 当前遍历到的事件数据.
		var _event: Dictionary = _raw
		# 取出事件类型.
		var _kind := str(_event.get("kind", ""))
		if _kind == SIM_MODEL.WEVT_OBJECT_ADDED:
			OnStoreObjectAdded(_event.get("obj", {}), _event.get("cell", Vector2i(-1, -1)))
		elif _kind == SIM_MODEL.WEVT_OBJECT_REMOVED:
			OnStoreObjectRemoved(_event.get("obj", {}), _event.get("cell", Vector2i(-1, -1)),
				_event.get("footprint", []))
		elif _kind == SIM_MODEL.WEVT_OBJECT_MOVED:
			OnStoreObjectMoved(_event.get("obj", {}), _event.get("oldCell", Vector2i(-1, -1)),
				_event.get("newCell", Vector2i(-1, -1)))
		# 物件移动,占地变化和揭雾事件分别交给对应的处理函数同步到视图.
		elif _kind == SIM_MODEL.WEVT_FOOTPRINT_CHANGED:
			OnStoreFootprintChanged(_event.get("cell", Vector2i(-1, -1)),
				_event.get("offsets", []))
		elif _kind == SIM_MODEL.WEVT_FOG_REVEALED:
			if FogLayer != null and is_instance_valid(FogLayer):
				FogLayer.ApplyExplored(_event.get("cells", []), bool(_event.get("animate", true)))
		elif _kind == SIM_MODEL.WEVT_HERO_MOVED:
			# 取出事件里的格子坐标数据.
			var _cellValue: Variant = _event.get("cell", null)
			if _cellValue is Array and (_cellValue as Array).size() >= 2:
				# 当前格子坐标数据,两个元素依次是横纵坐标.
				var _arr: Array = _cellValue
				team.ApplyHeroCell(Vector2i(int(_arr[0]), int(_arr[1])))
		elif _kind == SIM_MODEL.WEVT_HERO_PATH_STARTED:
			InputView.StartHeroPath(_event.get("path", []), bool(_event.get("turn", false)),
				bool(_event.get("fallback", false)))
		elif _kind == SIM_MODEL.WEVT_HERO_PATH_FINISHED:
			# 取出到点事件里的格子坐标数据.
			var _finishedCell: Variant = _event.get("cell", null)
			if not (_finishedCell is Array):
				continue
			# 当前到点格子坐标数据.
			var _fArr: Array = _finishedCell
			if _fArr.size() < 2:
				continue
			# 把坐标数组转换成格子坐标.
			var _fCell := Vector2i(int(_fArr[0]), int(_fArr[1]))
			# 同一格的同一次到点结算,InputView.OnHeroMoveFinished 已经做过表现,这里不重复.
			if _fCell == ArrivalCell \
					and Time.get_ticks_msec() - ArrivalMsec <= ARRIVAL_EVENT_GRACE_MS:
				ArrivalCell = Vector2i(-1, -1)
				continue
			# 英雄没在移动却收到到点事件,说明是模拟服务在原地结算,也就是站在格上点击,补一次到点表现.
			if not moving:
				InputView.AfterHeroArrived(_fCell)
		elif _kind == SIM_MODEL.WEVT_HERO_BLOCKED:
			HudView.SetHint("走不过去")
		elif _kind == SIM_MODEL.WEVT_MEMBER_MOVED:
			# 取出队员移动事件里的格子坐标数据.
			var _memberCell: Variant = _event.get("cell", null)
			if _memberCell is Array and (_memberCell as Array).size() >= 2:
				# 当前队员格子坐标数据.
				var _mArr: Array = _memberCell
				MemberCells[str(_event.get("heroId", ""))] = Vector2i(int(_mArr[0]), int(_mArr[1]))
		elif _kind == SIM_MODEL.WEVT_CLOCK_DAY_CHANGED:
			if ClockMgr.IsLive() and clock != null and clock.has_method("NotifyFromSim"):
				clock.NotifyFromSim("day", int(_event.get("day", 0)))
			if loaded:
				TitleLabel.text = fnTitleText.call()
		# 时钟的分钟和运行状态变化交给时钟服务同步,世界事件文字转给环境桥,天气变化由天气层自己拉取.
		elif _kind == SIM_MODEL.WEVT_CLOCK_MINUTE_CHANGED:
			if ClockMgr.IsLive() and clock != null and clock.has_method("NotifyFromSim"):
				clock.NotifyFromSim("minute")
		elif _kind == SIM_MODEL.WEVT_CLOCK_RUNNING_CHANGED:
			if ClockMgr.IsLive() and clock != null and clock.has_method("NotifyFromSim"):
				clock.NotifyFromSim("running")
		elif _kind == SIM_MODEL.WEVT_WORLD_EVENT_TEXT:
			env.OnWorldEventText(str(_event.get("text", "")))
		elif _kind == SIM_MODEL.WEVT_WEATHER_CHANGED:
			# 天气表现由天气层每秒自己拉取,这条事件只说明模拟服务里的天气条目发生了变化.
			pass
		elif _kind == SIM_MODEL.WEVT_DISASTER_STARTED:
			env.TriggerDisasterAt(StringName(str(_event.get("disaster", ""))),
				_event.get("center", Vector2i(-1, -1)), int(_event.get("radius", 3)),
				float(_event.get("durationHours", 0.0)))


# 处理物件加入仓库后的视图更新.
func OnStoreObjectAdded(obj: Dictionary, cell: Vector2i) -> void:
	if interaction != null:
		interaction.Refresh()
	# 飞鸟只关心怪物威胁格,加入怪物时增量登记一格,其他物件和 NPC 与威胁表无关.
	if is_instance_valid(BirdLayer) and str(obj.get("type", "")) == "monster":
		BirdLayer.OnMonsterAdded(cell)
	if is_instance_valid(ObjectStream):
		ObjectStream.OnObjectAdded(obj, cell)


# 处理物件在仓库里移动后的视图更新.
func OnStoreObjectMoved(obj: Dictionary, oldCell: Vector2i, newCell: Vector2i) -> void:
	if interaction != null:
		interaction.MoveObject(obj, oldCell, newCell)
	# NPC 的棋子是角色棋子,由 npc.TickNpcUnits 自己移动,物件层不再处理.
	if str(obj.get("type", "")) != "npc" and is_instance_valid(ObjectStream):
		ObjectStream.OnObjectMoved(obj, oldCell, newCell)
	# 怪物会移动之后飞鸟的威胁格表增量移动一格,不再每步重扫整张物件表.
	if str(obj.get("type", "")) == "monster" and is_instance_valid(BirdLayer):
		BirdLayer.OnMonsterMoved(oldCell, newCell)


# 处理物件从仓库移除后的视图更新.
func OnStoreObjectRemoved(obj: Dictionary, cell: Vector2i, footprint: Array) -> void:
	# 判断被移除的物件是不是 NPC.
	var _isNpc := str(obj.get("type", "")) == "npc"
	# 怪物死亡或被拆分时立刻收掉执行器,避免已经消失的怪物再走下一步.
	if str(obj.get("type", "")) == "monster":
		monster.DropMonsterBrain(str(obj.get("id", "")))
	# NPC 换格不属于玩家路线变化,不要取消正在进行的寻路.
	if not _isNpc:
		InputView.CancelPathJob()
	if interaction != null:
		interaction.Refresh()
	if is_instance_valid(BirdLayer) and str(obj.get("type", "")) == "monster":
		BirdLayer.OnMonsterRemoved(cell)
	if is_instance_valid(ObjectStream):
		ObjectStream.OnObjectRemoved(obj, cell, footprint)


# 处理物件占地变化,取消寻路并刷新交互.
func OnStoreFootprintChanged(_cell: Vector2i, _offsets: Array) -> void:
	InputView.CancelPathJob()
	if interaction != null:
		interaction.Refresh()


# 请求模拟服务在指定格刷出物件.
func SpawnObject(kind: StringName, cell: Vector2i, data: Dictionary = {}) -> bool:
	if worldAuthority != null:
		var _res: Dictionary = worldAuthority.ApplyCommand({
			"kind": SIM_MODEL.WCMD_SPAWN,
			"objectKind": str(kind),
			"cell": [cell.x, cell.y],
			"data": data,
		})
		return bool(_res.get("ok", false))
	if sim == null:
		return false
	return sim.SpawnObject(kind, cell, data)


# 请求模拟服务移除指定格的物件.
func DespawnObject(cell: Vector2i) -> bool:
	if worldAuthority != null:
		var _res: Dictionary = worldAuthority.ApplyCommand({
			"kind": SIM_MODEL.WCMD_DESPAWN,
			"cell": [cell.x, cell.y],
		})
		return bool(_res.get("ok", false))
	if sim == null:
		return false
	return sim.DespawnObject(cell)


# 分帧构建寻路网格,并绑定天灾层的可走性判断.
func BuildGridStaged() -> void:
	if sim == null:
		return
	sim.GridBuildBegin(Map, MapW, MapH, SHALLOW_WATER_MAX_CELLS)
	grid = sim.Grid()
	# 执行一步网格构建,并拿到当前进度信息.
	var _info: Dictionary = sim.GridBuildStep(LOAD_SLICE_US)
	while not bool(_info.get("done", false)):
		HudView.SetLoading(GridBuildRatio(_info), GridBuildText(_info))
		await get_tree().process_frame
		_info = sim.GridBuildStep(LOAD_SLICE_US)
	GatePairs = sim.GatePairs()
	# 天灾层绑定可走性时 GatePairs 是整组重新赋值,必须赋值完成后再绑定.
	DisasterLayer.BindWalkability(grid, GatePairs)
	# 新地图和新网格会让进行中的点击寻路任务作废.
	InputView.CancelPathJob()


# 计算寻路网格构建进度比例,水面阶段为 0.95,建网和标障碍从 0.95 递增到 0.98,放行道路为 0.98.
func GridBuildRatio(info: Dictionary) -> float:
	if str(info.get("stage", "")) == SIM_MODEL.WGRID_STAGE_ROADS:
		return 0.98
	# 计算进度分母,包括地图行数和物件总数,至少为 1.
	var _total := maxi(MapH + int(info.get("objectsTotal", 0)), 1)
	return 0.95 + 0.03 * float(int(info.get("doneCount", 0))) / float(_total)


# 返回寻路网格构建进度条上显示的文字.
func GridBuildText(info: Dictionary) -> String:
	# 取出网格构建当前所处阶段.
	var _stage := str(info.get("stage", ""))
	if _stage == SIM_MODEL.WGRID_STAGE_WATER:
		return "分析水面 %d/%d 行" % [mini(int(info.get("scanY", 0)) + 1, MapH), MapH]
	if _stage == SIM_MODEL.WGRID_STAGE_TERRAIN:
		return "建立寻路网格 %d/%d" % [mini(int(info.get("y", 0)), MapH), MapH]
	# 标障碍阶段显示已处理物件数和总物件数,放行道路阶段按地图行数显示.
	if _stage == SIM_MODEL.WGRID_STAGE_OBJECTS:
		return "标记障碍 %d/%d" % [int(info.get("objectsDone", 0)),
			int(info.get("objectsTotal", 0))]
	if _stage == SIM_MODEL.WGRID_STAGE_ROADS:
		return "放行道路 %d/%d 行" % [mini(int(info.get("y", 0)), MapH), MapH]
	return "建立寻路网格"


# 计算从起点格到终点格的寻路路径.
func FindPath(from: Vector2i, to: Vector2i) -> Array:
	if sim != null:
		return sim.QueryPath(from, to)
	return WORLD_LOGIC.FindPath(from, to, grid, GatePairs, Map, MapW, MapH, TILE)


# 带微秒预算限制的寻路,预算不大于零时直接走普通寻路.
func FindPathBudgeted(from: Vector2i, to: Vector2i, budget: int) -> Array:
	if budget <= 0:
		return FindPath(from, to)
	if sim != null:
		return sim.QueryPath(from, to, budget)
	return WORLD_LOGIC.FindPath(from, to, grid, GatePairs, Map, MapW, MapH, TILE, budget)


# 读取指定岩石变体的占地格列表.
func RockFootprint(variant: String) -> Array:
	return FogLayer.RockFootprint(variant)


## 在保持宽高比居中的拉伸模式下,计算纹理实际落在控件里的矩形,包含外层 offset 偏移.
## 外部测试按原名调用，所以这里留一层转发。


# 英雄当前朝向.
var heroFacing:
	get:
		return Call("get__hero_facing")
	set(value):
		CallArg("set__hero_facing", value)


# 世界 HUD 视图对象.
var HudView:
	get: return Ref("hud")


# 计算交互物件在地图上的绘制矩形,森林树单独取景物层的数据.
func InteractArtRect(obj: Dictionary) -> Rect2:
	if ObjectStream == null:
		return Rect2()
	if str(obj.get("type", "")) == "forestTree":
		# 计算森林树所在格坐标.
		var _cell := Vector2i(int(obj.get("x", -1)), int(obj.get("y", -1)))
		return ObjectStream.ForestTreeArtRect(_cell)
	return ObjectStream.ArtRectOf(obj)


# 判断指定格是否在地图内且可以行走.
func InteractionCellWalkable(cell: Vector2i) -> bool:
	if not WORLD_LOGIC.InBounds(cell, MapW, MapH):
		return false
	return not grid.is_point_solid(cell)


## 把浮点格坐标换算成世界坐标,交互点落在格子内任意位置也能使用.


# 把格子中心换算成世界像素坐标,支持浮点格坐标.
func InteractCellCenter(cell: Vector2) -> Vector2:
	# 计算原点格中心的世界坐标,作为换算基准.
	var _origin := WORLD_LOGIC.CellCenter(Vector2i.ZERO, MapH, TILE)
	return _origin + Vector2(
		(cell.x - cell.y) * TILE.x * 0.5,
		(cell.x + cell.y) * TILE.y * 0.5)


## 把世界坐标换算成所在格,交互点走位先落到它正下方最近的格子.


# 把世界像素坐标换算成地形格子坐标.
func InteractCellAt(world: Vector2) -> Vector2i:
	return WORLD_LOGIC.CellAt(world, MapW, MapH, TILE)


# 处理挖掘地面操作,检查状态,障碍,可走性和目标格后调用交互服务.
func DigGround() -> void:
	if not loaded or interaction == null:
		return
	if HeroStunUntilMinute > 0:
		return
	if UIMgr.IsLive() and UIMgr.Instance.IsModalBlocking():
		return
	# 计算当前要挖掘的目标格.
	var _cell: Vector2i = DigTargetCell()
	if _cell.x < 0:
		HudView.SetHint("这里不能挖")
		return
	if ObjectStore != null and ObjectStore.Has(_cell):
		HudView.SetHint("面前有物件，挖不了")
		return
	# 建筑占地,水面和山体这类不可走格都不能挖,别对着别人的房基挖石头.
	if not InteractionCellWalkable(_cell):
		HudView.SetHint("这里不能挖")
		return
	if not interaction.InteractGround(_cell, HeroCell, "button"):
		HudView.SetHint("这里不能挖")


# 计算挖掘目标格,脚下有可挖物就先挖脚下,否则挖面朝的那一格,再不行就找周围可挖格.
func DigTargetCell() -> Vector2i:
	# 英雄脚下所在格.
	var _feet: Vector2i = HeroCell
	# 把英雄朝向转成横向偏移.
	var _facing := Vector2i(HeroView.HeroFacing, 0)
	# 计算英雄面前的格子.
	var _front := _feet + _facing
	# 取挖掘账本,交互服务不存在时为空.
	var _ledger = interaction.DigLedger() if interaction != null else null
	if _ledger == null:
		return _front
	if _ledger.HasGoods(_feet):
		return _feet
	if _ledger.HasGoods(_front):
		return _front
	# 按朝向和周围八格顺序依次检查可挖目标.
	for _offset: Vector2i in [_facing, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
			Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]:
		# 计算当前检查的候选格.
		var _cell := _feet + _offset
		if _ledger.HasGoods(_cell):
			return _cell
	return _front


## 事件传送使用 cell 字段指定目标格,非法格直接忽略.


# 从指定格向外按圈查找最近的可走空格.
func NearestOpenCell(cell: Vector2i) -> Vector2i:
	if sim != null:
		return sim.NearestOpenCell(cell)
	# 从内到外逐圈搜索,最多搜索出生点偏移最大圈数.
	for _ring in range(1, SPAWN_SHIFT_RING + 1):
		# 遍历当前圈内的纵向偏移.
		for _dy in range(-_ring, _ring + 1):
			# 遍历当前圈内的横向偏移.
			for _dx in range(-_ring, _ring + 1):
				if maxi(absi(_dx), absi(_dy)) != _ring:
					continue
				# 计算当前候选格坐标.
				var _cand := cell + Vector2i(_dx, _dy)
				if not WORLD_LOGIC.InBounds(_cand, MapW, MapH):
					continue
				if grid.is_point_solid(_cand):
					continue
				return _cand
	return cell


var returningToHome := false
var returningToCamp := false


# 保存当前地图和角色进度，直接回到场景选择页。
func returnToHome() -> void:
	if RoomMode or not loaded or returningToHome or returningToCamp:
		return
	if not snapshot.ownsCurrentCharacter():
		if UIMgr.IsLive():
			UIMgr.Instance.Toast("角色编号无效或重复，无法保存")
		return
	returningToHome = true
	fnSetWorldFrozen.call(true)
	HudView.beginReturnProgress("正在返回主页")
	HudView.SetLoading(0.05, "准备保存当前角色")
	await get_tree().process_frame
	if QuestMgr.IsLive():
		QuestMgr.Instance.PersistCharacterProgress()
	Kernel.Saves.MarkDirty()
	HudView.SetLoading(0.30, "正在保存角色进度")
	await get_tree().process_frame
	var result: Dictionary = await Kernel.Saves.FlushAsync()
	var saved := false
	if bool(result.get("ok", false)):
		HudView.SetLoading(0.60, "正在整理地图与角色记录")
		await get_tree().process_frame
		var homeRecord: Dictionary = snapshot.prepareHomeRecord()
		HudView.SetLoading(0.78, "正在写入场景快照")
		await get_tree().process_frame
		saved = await snapshot.writeHomeRecord(homeRecord)
	if not saved:
		HudView.hideReturnProgress()
		if UIMgr.IsLive():
			UIMgr.Instance.Toast("进度保存失败，请稍后重试")
		fnSetWorldFrozen.call(false)
		returningToHome = false
		return
	HudView.SetLoading(0.95, "正在打开主页")
	await get_tree().process_frame
	var changed: bool = await Kernel.Scene.ChangeScene(
		ConstDefine.SCENE_CHARACTER_SELECT,
		{"characterId": Kernel.Roster.CurrentId()}
	)
	if not changed:
		snapshot.cancelHomeSave()
		HudView.hideReturnProgress()
		if UIMgr.IsLive():
			UIMgr.Instance.Toast("返回主页失败，请稍后重试")
		fnSetWorldFrozen.call(false)
		returningToHome = false


# 处理返回按钮，房间模式退出房间，主世界结束本局后回营地。
func OnBack() -> void:
	if RoomMode:
		Kernel.Events.Dispatch(Topics.ROOM_EXIT_REQUESTED)
		return
	if not loaded or returningToHome or returningToCamp:
		return
	if not UIMgr.IsLive():
		await EndRunAndBack()
		return
	UIMgr.Instance.Confirm(
		"返回营地",
		"返回营地将结束本局。需要保留地图进度时，请使用返回主页。",
		EndRunAndBack,
		Callable(),
		"返回营地",
		"取消"
	)

# 上线检查,上次战败后没有复活也没有回营地就下线时,直接弹出战败界面.
func CheckPendingDefeat() -> void:
	if RoomMode or not MetaMgr.IsLive() or not MetaMgr.Instance.HasPendingDefeat():
		return
	ShowPendingDefeat()


# 显示上次遗留的战败界面,提供复活和返回营地两个选择.
func ShowPendingDefeat() -> void:
	if pendingDefeatOverlay != null and is_instance_valid(pendingDefeatOverlay):
		return
	# 实例化战败界面.
	var _node: Control = DEFEAT_SCENE.instantiate()
	Call("getBattleCenter").add_child(_node)
	_node.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_node.z_as_relative = false
	_node.z_index = 4096
	# 冻结世界,记录当前覆盖层状态并刷新复活消耗,最后接上复活和返回按钮事件.
	fnSetWorldFrozen.call(true)
	pendingDefeatOverlay = _node
	pendingReviveBusy = false
	_node.SetBusy(false)
	RefreshPendingCost(_node)
	_node.RevivePressed.connect(func() -> void: PendingDefeatRevive(_node))
	_node.BackPressed.connect(func() -> void: PendingDefeatBack(_node))


# 读取当前拥有的复活羽毛数量.
func FeatherCount() -> int:
	# 取数据服务,用来查询道具数量.
	var _data := Kernel.GetService("data")
	return int(_data.CountItem(REVIVE_FEATHER)) if _data != null else 0


# 刷新战败界面上的复活消耗和羽毛数量.
func RefreshPendingCost(node: Control) -> void:
	# 读取本次复活需要的羽毛数量.
	var _cost: int = MetaMgr.Instance.ReviveCost() if MetaMgr.IsLive() else 1
	node.SetReviveCost(_cost, FeatherCount())


# 设置战败界面是否处于复活处理中.
func SetPendingReviveBusy(node: Control, value: bool) -> void:
	pendingReviveBusy = value
	if is_instance_valid(node):
		node.SetBusy(value)


# 处理战败界面的复活操作,羽毛不足时引导看广告,足够时扣除羽毛并复活.
func PendingDefeatRevive(node: Control) -> void:
	if pendingReviveBusy or not is_instance_valid(node):
		return
	SetPendingReviveBusy(node, true)
	# 读取本次复活需要的羽毛数量.
	var _cost: int = MetaMgr.Instance.ReviveCost() if MetaMgr.IsLive() else 1
	# 读取当前拥有的羽毛数量.
	var _owned := FeatherCount()
	# 羽毛不够时提示观看广告获取羽毛,界面不可用就直接取消忙碌状态.
	if _owned < _cost:
		if not UIMgr.IsLive():
			SetPendingReviveBusy(node, false)
			return
		UIMgr.Instance.Confirm("羽毛不足",
			"复活需要羽毛 ×%d（拥有 %d）。\n观看一段视频可获得 1 个羽毛。" % [_cost, _owned],
			func() -> void: OnPendingFeatherAd(node),
			func() -> void: SetPendingReviveBusy(node, false), "确定", "取消")
		return
	# 取数据服务,用来扣除复活羽毛.
	var _data := Kernel.GetService("data")
	if _data == null:
		SetPendingReviveBusy(node, false)
		return
	var _isRemoteFeather := bool(_data.IsFeatherRemote()) if _data.has_method("IsFeatherRemote") else false
	var _spendRes: Dictionary = await _data.SpendFeatherAsync("revive", "", "", _cost)
	if not is_instance_valid(self) or not is_instance_valid(node):
		return
	if not bool(_spendRes.get("ok", false)):
		RefreshPendingCost(node)
		if UIMgr.IsLive():
			var _err := str(_spendRes.get("error", ""))
			UIMgr.Instance.Toast("羽毛不足，请先获取羽毛。" if _err == "insufficientFunds" else "复活请求失败，请稍后重试。")
		SetPendingReviveBusy(node, false)
		return
	if MetaMgr.IsLive():
		if not _isRemoteFeather:
			MetaMgr.Instance.MarkRevive()
		MetaMgr.Instance.SetPendingDefeat(false)
	ClosePendingOverlay(node)
	ReviveAtStart()


# 播放激励视频广告,观看成功后发放一个复活羽毛并刷新消耗显示.
func OnPendingFeatherAd(node: Control) -> void:
	# 播放激励视频广告并等待结果.
	var _result: Dictionary = await Kernel.Ads.ShowRewarded()
	if not is_instance_valid(self):
		return
	if not (bool(_result.get("ok", false)) and bool(_result.get("rewarded", false)) and bool(_result.get("granted", false))):
		if UIMgr.IsLive():
			UIMgr.Instance.Toast("广告未能完成，请稍后再试。")
		SetPendingReviveBusy(node, false)
		return
	# 取数据服务,用来发放羽毛奖励.
	var _data := Kernel.GetService("data")
	if _data != null:
		var _adRes: Dictionary = await _data.ClaimFeatherAdRewardAsync(str(_result.get("requestId", "")))
		if not is_instance_valid(self):
			return
		if not bool(_adRes.get("ok", false)) and UIMgr.IsLive():
			var _adErr := str(_adRes.get("error", ""))
			if _adErr == "adDailyLimit":
				UIMgr.Instance.Toast("今日广告奖励已达上限。")
			elif _adErr == "adCooldown":
				var _waitSec := maxi(1, int(ceil(float(_adRes.get("retryAfterMs", 1000)) / 1000.0)))
				UIMgr.Instance.Toast("广告冷却中，请 %d 秒后再试。" % _waitSec)
			else:
				UIMgr.Instance.Toast("奖励领取失败，请稍后再试。")
	if is_instance_valid(node):
		RefreshPendingCost(node)
	SetPendingReviveBusy(node, false)


# 处理战败界面的返回营地操作,清除待处理战败状态并结束本局.
func PendingDefeatBack(node: Control) -> void:
	if pendingReviveBusy or not is_instance_valid(node):
		return
	SetPendingReviveBusy(node, true)
	if MetaMgr.IsLive():
		MetaMgr.Instance.SetPendingDefeat(false)
	ClosePendingOverlay(node)
	await EndRunAndBack()


# 关闭战败界面并解除世界冻结.
func ClosePendingOverlay(node: Control) -> void:
	pendingDefeatOverlay = null
	if is_instance_valid(node):
		node.queue_free()
	fnSetWorldFrozen.call(false)


## 本局收尾统一出口,返回营地都走这里,保证快照只在这一处作废.
## 落点是角色选择的场景选择页,再次进入世界时由该页的进入按钮重新生成一张新地图.


# 在出生点复活,把英雄传送回出生格并恢复全队状态.
func ReviveAtStart() -> void:
	if RoomMode or not loaded:
		return
	if MetaMgr.IsLive():
		MetaMgr.Instance.SetPendingDefeat(false)
	# 从本局出生格开始计算复活位置.
	var _cell := startCell
	if _cell.x < 0 or not WORLD_LOGIC.InBounds(_cell, MapW, MapH):
		return
	if grid.is_point_solid(_cell):
		_cell = fnNearestOpenCell.call(_cell)
	# 传送英雄到出生格,揭开出生点迷雾并恢复全队状态,最后给出复活提示.
	InputView.TeleportHero(_cell)
	if FogLayer != null:
		FogLayer.RevealStart(_cell)
	if MetaMgr.IsLive():
		MetaMgr.Instance.RestoreAllHeroesFull()
	HudView.SetHint("复活 · 回到出生点，全队状态已恢复")


# 结束本局并返回角色选择页,清理日常增益,分离队伍和战败状态.
func EndRunAndBack() -> void:
	if RoomMode or returningToHome or returningToCamp:
		return
	returningToCamp = true
	fnSetWorldFrozen.call(true)
	HudView.beginReturnProgress("正在返回营地")
	HudView.SetLoading(0.08, "正在准备结束本局")
	await get_tree().process_frame
	# 返回营地就是结束本局,等同开始新剧情,日常增益不跨局,退出游戏恢复同局时不清除.
	HudView.SetLoading(0.35, "正在整理队伍与角色状态")
	await get_tree().process_frame
	if MetaMgr.IsLive():
		MetaMgr.Instance.ClearBuffs()
		MetaMgr.Instance.SetPendingDefeat(false)
		# 本局结束等于开新局,分离队伍收回角色池,所有角色状态恢复满.
		MetaMgr.Instance.ReturnSplitToPool()
		MetaMgr.Instance.RestoreAllHeroesFull()
	HudView.SetLoading(0.70, "正在更新角色记录")
	await get_tree().process_frame
	if QuestMgr.IsLive():
		QuestMgr.Instance.PersistCharacterProgress()
	# 回营地保持同一角色激活，无需重复写入 characterState 快照 .
	Kernel.Saves.MarkDirty()
	snapshot.EndRun()
	if AdventureMgr.IsLive():
		AdventureMgr.Instance.UnbindWorldSim()
	HudView.SetLoading(0.95, "正在打开营地")
	await get_tree().process_frame
	var changed: bool = await Kernel.Scene.ChangeScene(
		ConstDefine.sceneCamp,
		{"characterId": Kernel.Roster.CurrentId()}
	)
	if not changed:
		HudView.hideReturnProgress()
		fnSetWorldFrozen.call(false)
		returningToCamp = false
		if UIMgr.IsLive():
			UIMgr.Instance.Toast("返回营地失败，请重试")


## 迷你世界克隆属于房间内容而不是主世界,隐藏世界自己的 HUD 和返回键,退出房间交给 Main 处理.


# 应用房间模式,隐藏世界界面的标题,返回,地图,设置,小地图和底栏等控件.
func ApplyRoomMode() -> void:
	TitleLabel.visible = false
	BackButton.visible = false
	HudView.UI.homeButton.visible = false
	MapButton.visible = false
	SettingsButton.visible = false
	Minimap.visible = false
	# 调试面板存在时也一并隐藏,再关掉大地图,底栏和聊天弹窗.
	if DebugPanel != null:
		DebugPanel.visible = false
	BigMap.visible = false
	BottomBar.visible = false
	ChatPopup.visible = false


# 战斗视图对象.
var battle:
	get: return Ref("battle")


# 英雄视图对象.
var HeroView:
	get: return Ref("hero")


# 输入视图对象.
var InputView:
	get: return Ref("input")


# 怪物视图对象.
var monster:
	get: return Ref("monster")


# NPC 视图对象.
var npc:
	get: return Ref("npc")


# 队伍界面对象.
var team:
	get: return Ref("team")


# 大地图界面.
var BigMap:
	get:
		return Call("getBigMap")
	set(value):
		CallArg("setBigMap", value)


# 底部工具栏.
var BottomBar:
	get:
		return Call("getBottomBar")
	set(value):
		CallArg("setBottomBar", value)


# 聊天弹窗.
var ChatPopup:
	get:
		return Call("getChatPopup")
	set(value):
		CallArg("setChatPopup", value)


# 调试面板.
var DebugPanel:
	get:
		return Call("getDebugPanel")
	set(value):
		CallArg("setDebugPanel", value)


# 小地图界面.
var Minimap:
	get:
		return Call("getMinimap")
	set(value):
		CallArg("setMinimap", value)


# 设置按钮.
var SettingsButton:
	get:
		return Call("getSettingsButton")
	set(value):
		CallArg("setSettingsButton", value)


