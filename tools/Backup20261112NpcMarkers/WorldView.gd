extends Control

## 世界场景：等距地表（shader 平铺），森林长树、城镇是房子、矿/资源/怪立绘。
## 地面 / 迷雾 / 行走范围是三层独立绘制，都对齐同一套等距格。
## 直接点地走到点的那一格，不限格数；点在红格上就走过去站到它最近的可行走格。
## 按 A 才切成回合式：只显示 10 格内的范围，可走绿边、不可走红边，走一次收手。
## 镜头锁定英雄，不再拖动/缩放；挡住英雄的建筑半隐，树保持原色、用穿透轮廓标出角色位置；
## 右上角小地图只显示位置。

## 预载同名模型类：不依赖编辑器的 global class 缓存。
@warning_ignore("shadowed_global_identifier")
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")

## 预载同名逻辑类：不依赖编辑器的 global class 缓存。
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
## 陆地里一两格的小水洼算浅水，可以走；成片的水（海/湖）仍然不可走。
const SHALLOW_WATER_MAX_CELLS := 4
## 世界逻辑一拍：排班、天灾到期、天气位置检测都按现实秒走，不跟帧。
const WORLD_LOGIC_SECONDS := 1.0
## 雷击定身：按顶部游戏时钟的分钟走 5 格（3:05 命中 → 3:10 恢复）；表停/战斗暂停时分钟不走，定身也停。
const LIGHTNING_STUN_GAME_MINUTES := 5
## 雷击命中范围：以落雷格为中心的九宫格；九宫格里的玩家和怪一起定身。
const LIGHTNING_STUN_RADIUS := 1
## 点击寻路：视野矩形每边再扩这么多格；窗口内找不到路就换最近可达点。
const PATH_WINDOW_MARGIN := 5
## 点击寻路每帧最多花多少微秒；窗口扫不完就下一帧接着扫。
const PATH_STEP_BUDGET_US := 3500
## 点击时同步算路的总预算：正常窗口一次算完（不到 1ms），超过这个数才退回分帧。
## 压在 4ms 以内，保证点击调用本身不卡帧（探针按 <5ms 判）。
const PATH_SYNC_BUDGET_US := 4000
const OCCLUDE_ALPHA := 0.40
const ALPHA_GRID := 96
## 读条：每帧最多花在生成上的时间；地图生成占前 78%。
const LOAD_SLICE_US := 8000
const LOAD_MAP_SHARE := 0.78
const HERO_GLOW_MARGIN := 6.0
const HERO_GLOW_WIDTH := 3.0
const HERO_GLOW_SHADER := preload("res://Assets/Resources/Shaders/HeroOutline.gdshader")
## 透视描边挂在物件层之上；物件 z 封顶 4096，这里取同一个上限且是 MapRoot 的末位子节点，同 z 时压在最上面。
const HERO_XRAY_Z := 4096
const MAP_INDEX := ConstDefine.MAP_INDEX_PATH
const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
const MAP_DOC := preload("res://Assets/Scripts/Adventure/MapDocument.gd")
const WORLD_STORE := preload("res://Assets/Scripts/Adventure/WorldObjectStore.gd")
const WORLD_SPAWNER := preload("res://Assets/Scripts/Adventure/WorldSpawner.gd")
const INTERACTION_SERVICE := preload("res://Assets/Scripts/Adventure/InteractionService.gd")
const INTERACT_SHAPES := preload("res://Assets/Scripts/Adventure/InteractShapes.gd")
const WORLD_INPUT := preload("res://Assets/Scripts/Adventure/WorldInput.gd")
const INPUT_MODEL := preload("res://Assets/Scripts/Input/InputModel.gd")
const WEATHER_LAYER := preload("res://Assets/Scripts/Adventure/WeatherLayer.gd")
const FOG_MINIMAP_LAYER := preload("res://Assets/Scripts/Adventure/FogMinimapLayer.gd")
const OBJECT_STREAM_LAYER := preload("res://Assets/Scripts/Adventure/ObjectStreamLayer.gd")
const BIRD_LAYER := preload("res://Assets/Scripts/Adventure/BirdLayer.gd")
const FISH_LAYER := preload("res://Assets/Scripts/Adventure/FishLayer.gd")
const DISASTER_LAYER := preload("res://Assets/Scripts/Adventure/DisasterLayer.gd")
const LOCOMOTION_MODEL := preload("res://Assets/Scripts/Locomotion/LocomotionModel.gd")
const HERO_CONTROLLER := preload("res://Assets/Scripts/Locomotion/HeroController.gd")
const CLICK_CONTROL := preload("res://Assets/Scripts/Locomotion/ClickControl.gd")
const MEDIUM_GROUND := preload("res://Assets/Scripts/Locomotion/MediumGround.gd")
const HERO_PORTRAIT := preload("res://Assets/Scripts/UI/HeroPortrait.gd")
## UI/读条独立场景（2026-11-10 三中心拆分）：运行时 load 进各自中心，控件句柄走薄脚本。
const WORLD_HUD_SCENE := "res://Assets/Resources/UI/World/WorldHud.tscn"
const WORLD_LOADING_SCENE := "res://Assets/Resources/UI/World/WorldLoading.tscn"
const GATHER_LOADING_SCENE := "res://Assets/Resources/UI/World/GatherLoading.tscn"
## 战斗视图 id（battle 模块注册同名 view）；打开时刷进本场景 BattleCenter，世界让位。
const VIEW_BATTLE := &"battle"

## 分离队员首次落位挑的邻格偏移；落到自己格子后站桩，不再跟随主控。
const FOLLOWER_OFFSETS := [
	Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1),
	Vector2i(2, 0), Vector2i(0, 2), Vector2i(-2, 0),
]
## 跟随=独立行走：每人有自己的 ClickControl，朝主控身边的编队格逐格走（亦步亦趋），
## 不是把跟随件每帧瞬移到主控身边。离编队格超过这个切比雪夫距离才重新寻路跟上。
const FOLLOW_LEASH := 1
## 重新寻路的最小间隔（秒）：主控连续走时跟随件按这个节流补路径，避免每帧跑 A*。
const FOLLOW_REPATH_SECONDS := 0.25
## 立绘目标高度表挪到 AdventureModelDefine，编辑器交互点画布与视图共用同一份。
const PROP_HEIGHTS := ADVENTURE_MODEL_DEFINE.PROP_HEIGHTS
const HERO_SIZE := Vector2(150, 176)
const HERO_ART_SCALE := 0.8
## 主角走路：立绘切成上身/左腿/右腿三层，腿绕髋部小幅反相摆动。不是逐帧动画，摆幅大了会僵。
const HERO_RIG_DIR := "art/units/rig/"
const HERO_HIP_UV_Y := 0.62
## 步子跟移动同步：走一格迈一步。相位按"这一帧走了多少格"推进，不按时间——
## 走到半格改道时，剩下的半格只迈半步，腿不会突然甩快再回正。
## 走路速度：屏幕像素/秒。等距格里一步的屏幕距离差得很远（正交步约 98 像素、
## 竖向斜步 88、横向斜步 176），以前按"每格固定 0.3 秒"走，屏幕上就是一步慢一步快；
## 现在按像素速度折算每步时长，屏幕上才是一条匀速。要调快慢只改这一个数。
const HERO_SPEED_PX := 300.0
## NPC 是城镇居民，散步速度只取主角的三成半；等 AI/日常数据接上再按角色配。
const NPC_WALK_SPEED_SCALE := 0.35
## Editor 可调（tuning.heroSpeed）：进图时覆盖上面那个常量。<=0 表示用常量。
var heroSpeedPx := 0.0
## 触摸后紧跟着到的模拟鼠标事件：在这个时间窗里当成同一次手势吞掉，避免一次拖动走两遍。
const TOUCH_MOUSE_GRACE_MS := 350
## 自由移动的腿相位按这个名义格长推进；和点击走位同一套“走一格迈一步”的观感。
const FREE_WALK_STEP_PX := 98.0
const HERO_LEG_SWING_DEG := 6.0
const HERO_LEG_LIFT := 2.0
const HERO_BODY_BOB := 1.0

## 三中心句柄（2026-11-10 拆分）：场景归 SceneCenter，天气/逻辑件归 OtherCenter，UI 归 UIViewCenter，
## 战斗视图归 BattleCenter（layer 0/3/5/6，读条 10 直接挂根永远压顶）。
@onready var sceneCenter: Control = %SceneCenter
@onready var battleCenter: CanvasLayer = %BattleCenter
@onready var otherCenter: CanvasLayer = %OtherCenter
@onready var uiCenter: CanvasLayer = %UIViewCenter
@onready var mapClip: Control = %MapClip
@onready var mapRoot: Node2D = %MapRoot
@onready var ground: ColorRect = %Ground
@onready var fog: ColorRect = %Fog
@onready var rangeOverlay: ColorRect = %RangeOverlay
@onready var rangeEdge: ColorRect = %RangeEdge
@onready var objectsLayer: Node2D = %Objects
## 世界 UI 与读条实例：进树时 load 独立场景，控件句柄经薄脚本（world_hud.gd / world_loading.gd）取。
var ui: Control = null
var loadingUi: CanvasLayer = null
var titleLabel: Label
var backButton: Button
var bottomBar: PanelContainer
var chatPopup: PanelContainer
## 左侧测试按钮列（UI 模块 debug_weather_panel.gd）：全天气 + 飓风 + 飞鸟，点一下触发一次。
var debugPanel: Control
## 组队栏、队伍编辑面板与折叠开关：开关常驻；打开编辑面板时收起天气和队伍栏。
var teamToggle: Button
var teamSlotBar: Control
var teamEditPanel: Control
var minimap: Control
var miniTexture: TextureRect
var miniHero: Panel
var miniMarkers: Control
var settingsButton: Button
var aiButton: Button
var aiPanel: Control
var virtualJoystick: Control
var mapButton: Button
var bigMap: Control
var bigMapAspect: AspectRatioContainer
var bigMapTitle: Label
var bigMapImage: TextureRect
var bigMapMarkers: Control
var bigMapHero: Panel
var bigMapClose: Button
## 任务面板锚点（HUD 壳上的空 Control）：面板由 Quest 模块运行时 load 挂进来，世界只经 QuestMgr 一条线调用。
var questTrackerAnchor: Control
var questDetailAnchor: Control
@onready var weatherRain: ColorRect = %Rain
@onready var weatherSnow: ColorRect = %Snow
@onready var weatherFog: ColorRect = %WeatherFog
@onready var weatherCloud: ColorRect = %CloudShadow
@onready var weatherFlash: ColorRect = %WeatherFlash
@onready var weatherTyphoon: ColorRect = %Typhoon
var loadingRoot: Control
var loadingStatus: Label
var loadingProgress: ProgressBar
var loadingPercent: Label

var map: Dictionary = {}
var mapW := 64
var mapH := 64
var mapSize := Vector2.ZERO
var moving := false
## 点击寻路任务：窗口内 A* 跨帧推进；新点击直接替换旧任务。
var pathState: Dictionary = {}
var pathPending := false
var pathTurnMove := false
## 角色移动中控（Locomotion/HeroController）：点击路径和摇杆自由两种实现由它选。
var heroController = null
## 本次移动首段的镜头起点：改道时从角色当前画面位置接，不从出发格格心重来。
var cameraSegStart := Vector2.ZERO
var heroCell := Vector2i.ZERO
var hoverCell := Vector2i(-1, -1)
var teamBarVisible := true
var teamEditOpen := false
## 随机地图编辑器里的总开关：关掉后天气面板永远不出现（队伍栏显隐也管不到它）。
var weatherDebugAllowed := true
var heroToken: Control
## 英雄定身到哪个游戏分钟（0 = 未定身）：按顶部时钟的分钟比较，3:05 命中记 3:10。
var heroStunUntilMinute := 0
## 定身期间立绘压暗用；记下命中前的 modulate，恢复时原样还回去。
var heroStunTint := Color.WHITE
## 被雷击定身的怪：格 -> 定身结束的游戏分钟。
var monsterStunUntil: Dictionary = {}
var heroName := "领主"
## 当前世界主角（名单里的几号）：换人时只重建立绘，不动格子与位置。
var leaderId := ""
## 玩家当前控制的角色 id；默认 1 号队长，点左侧编号槽可切换。
var controlledId := ""
## 分离队员的世界实例：hero_id -> token（不含当前主控）。
var followerTokens: Dictionary = {}
## 分离队员的独立行走件：hero_id -> {control, cell, facing, walk_phase, walk_amount,
## walk_last_pos, cooldown, sprite, upper, leg_l, leg_r, layer_origin}。跟随用各自的控制器走路。
var followerUnits: Dictionary = {}
## 跟随件共用的地面介质（只读判定走格）：进图建一次，所有跟随件共享。
var followerGround = null
## 出场成员各自的格子（hero_id -> Vector2i）：分离后各站各的，切槽连镜头落到目标自己的格子。
var memberCells: Dictionary = {}
## 队伍行为（hero_id -> hold/follow）：AI 面板设置；驻守站桩、跟随跟主控，不被控制时生效。
var memberAi: Dictionary = {}
## 左侧编号槽 -> 名单 id，点击切换控制。
var slotIds: Array = []
## 进图时读到的英雄数据：移动模型从这里取，没有就用地面步行缺省。
var heroDef: Dictionary = {}
## 世界镜头缩放：滚轮在 [MIN, MAX] 内乘除步进，默认 CAMERA_ZOOM。
var cameraZoom := CAMERA_ZOOM
var grid := AStarGrid2D.new()
var objectsByCell: Dictionary = {}
var typeImage: Image = null
var typeTexture: ImageTexture = null
## 散落残骸登记（视图所有；灾害件经共享引用写入，物件件 configure_map 收同一引用）。
var debris: Dictionary = {}
var worldEvents = null
## 世界逻辑与渲染的降频闸门：逻辑每秒一拍，渲染两帧一拍。
var logicTimer := WORLD_LOGIC_SECONDS
## 进行中的点击寻路任务的网格修订号：中途天灾改了网格就作废，不用旧图继续算。
var pathGridRev := 0
## 天气件（weather_layer.gd，10.2 搬家）：雨雪雾云影风闪电的画面与强度都归它。
var weatherLayer = null
var shadowTexture: GradientTexture2D
## 迷雾与小地图件（fog_minimap_layer.gd，10.2 搬家）：探索/揭雾/小地图都归它。
var fogLayer = null
var objectStream = null
var objectStore = null
var spawner = null
## NPC 角色单位：id -> {obj, token, control, cell, home, sprite, timer}
var npcUnits: Dictionary = {}
var npcGround = null
var npcRng := RandomNumberGenerator.new()
var interaction = null
## true = 这个 World 实例是房间里的迷你世界克隆：隐藏世界 HUD/返回键，Esc 交给 Main 出房。
var roomMode := false
## 地图 JSON 里的交互参数（建筑/资源/宝箱/事件盒），由随机地图面板写盘。
var mapInteractables: Dictionary = {}
## 手动交互设定（全局表，按物件类型）：入口点 + 手画障碍格。
var interactShapes: Dictionary = {}
## 数据表里选的立绘（art/...）：运行时没选就用各物件的默认图。
var interactSprites: Dictionary = {}
## 数据表里手填的立绘尺寸：key -> Vector2(宽,高)；没有就走默认高度/宽度上限。
var interactArtSizes: Dictionary = {}
var interactArtOffsets: Dictionary = {}
var interactBuildings: Array = []
var interactNames: Dictionary = {}
## 地图 JSON 里的 world_events；随机场景进新图时跟选中地图走，不再读 current.json。
var mapWorldEvents: Dictionary = {}
var birdLayer = null
var fishLayer = null
var disasterLayer = null
var rangeImage: Image
var rangeTexture: ImageTexture
var rangeActive := false
var rangeCells: Dictionary = {}
var turnMove := false
## 移动方式（settings/move_mode）：click = 点地寻路；direct = 摇杆/键盘直走。
var moveMode := ConstDefine.MOVE_MODE_CLICK
## 摇杆发上来的原始屏幕方向（任意角度，不吸附八方向）；键盘轮询给八方向。
var stickVec := Vector2.ZERO
## 摇杆手势是否按着：上层用来收/发方向提示；真正的位移在 JoystickControl 里。
var directWalking := false
## 这一帧是否被挡住：只用来切提示，避免每帧重复刷“走不过去”。
var freeBlocked := false
## 浮动摇杆当前被哪种指针按着："" / "touch" / "mouse"。两种只认一种，防止触摸模拟鼠标重复走。
var stickPointer := ""
var stickTouchIndex := -1
## 这一次手势有没有真正拖出死区：没有就按“轻点”处理，保留范围交互。
var stickDragMoved := false
## 按下那一刻的格子：轻点松手时用它决定看哪格/点哪个物件。
var stickPressCell := Vector2i(-1, -1)
## 最近一次收到触摸事件的时间（毫秒）：用来吞掉它后面紧跟的模拟鼠标。
var lastTouchMsec := -10000
var heroPoints: PackedVector2Array = PackedVector2Array()
var heroPointsBase: PackedVector2Array = PackedVector2Array()
var heroSprite: TextureRect = null
var heroUpper: TextureRect = null
var heroLegL: TextureRect = null
var heroLegR: TextureRect = null
var heroLayerOrigin := Vector2.ZERO
var heroGlowRect: TextureRect = null
## 透视描边：树不半隐，贴图上的那圈光晕会被树冠整个盖住；这一层画在物件层上方补轮廓。
var heroXray: Control = null
## 光晕所在的那层（单图=立绘本身；三层=不缩放的 glow_host）。透视描边照它的变换走，两条线才重合。
var heroArtHost: Control = null
var xrayRing: TextureRect = null
var xrayMaterial: ShaderMaterial
var xrayTween: Tween
var xrayOn := false
## 三层立绘的实时合成图：描边不能再用整张静态立绘，否则腿摆起来轮廓不跟着动。
var poseViewport: SubViewport = null
var poseRoot: Control = null
var posePairs: Array = []
var walkPhase := 0.0
var walkAmount := 0.0
## 上一帧的角色像素位置：腿的相位按这一帧走过的距离推。
var walkLastPos := Vector2.ZERO
var heroFacing := -1
var heroLocalRect := Rect2()
## 移动揭雾：脚下格一变就记一格，攒够 _reveal_every 格推一次（Editor 的 tuning.revealStep）。
## 不能挂在补间每步回调上：移动中再点击会 kill 补间，那一步的回调永远不触发，雾就漏了（11-03）。
const DEFAULT_REVEAL_STEP := 3
var revealEvery := DEFAULT_REVEAL_STEP
var revealSteps := 0
var revealCellSeen := Vector2i(-1, -1)

var alphaImages: Dictionary = {}
var occluders: Dictionary = {}
var glowMaterial: ShaderMaterial
var glowTween: Tween
var glowOn := false
var loaded := false
var gridFootprints: Dictionary = {}
var gatePairs: Array = []
var clock: Variant = null
## 底栏 UI 件（UI 模块 hud_bar.gd，挂在 BottomBar 上）：Variant 持有，不引 UI 实现类。
var hud: Variant = null
## 采集/挖掘读条（独立 tscn）：完成回调与取消回调由交互件注入。
var gatherLoading: Control = null
var gatherDone: Callable
var gatherCancel: Callable
## 地图 JSON 里带的昼夜设定：白天/夜晚各多少现实分钟，在随机地图面板里填。
var mapClock: Dictionary = {}
## Editor 可调数值（角色移速 / 初始视野 / 鸟速 / 风速）：跟地图一起存，进图注入各件。
var mapTuning: Dictionary = {}
## 飞鸟参数（面板"飞鸟"那一块 → world_events.bird）：进图灌给鸟件，视图自己不懂刷鸟。
var mapBird: Dictionary = {}


func _ready() -> void:
	InstallUiScenes()
	var _inputUnit := WORLD_INPUT.new()
	_inputUnit.name = "WorldInput"
	otherCenter.add_child(_inputUnit)
	MakeHudClickThrough(ui)
	# 任务系统一条线：把 HUD 壳上的两个锚点交给 Quest 模块，由它 load 独立面板挂上、内部接好追踪→详情。
	QuestMgr.Instance.AttachHud(questTrackerAnchor, questDetailAnchor)
	RegisterBattleHost()
	Kernel.Events.Subscribe(Topics.BATTLE_STARTED, OnBattleStarted, 0, false, self)
	Kernel.Events.Subscribe(Topics.BATTLE_FINISHED, OnBattleFinished, 0, false, self)
	if teamToggle != null:
		teamToggle.pressed.connect(ToggleTeamHud)
	if teamEditPanel != null:
		teamEditPanel.closed.connect(OnTeamEditClosed)
	ApplyTeamHudVisibility()
	BindTeamSlots()
	settingsButton.pressed.connect(OpenSettings)
	if aiButton != null:
		aiButton.pressed.connect(OpenAiPanel)
	if aiPanel != null:
		aiPanel.connect("BehaviorChanged", OnMemberAiChanged)
	if virtualJoystick != null and virtualJoystick.has_signal("DirectionChanged"):
		virtualJoystick.connect("DirectionChanged", OnStickDirection)
	moveMode = ReadMoveMode()
	Kernel.Events.Subscribe(Topics.MOVE_MODE_CHANGED, OnMoveModeChanged, 0, false, self)
	Kernel.Events.Subscribe(Topics.PROFILE_CHANGED, OnProfileChanged, 0, false, self)
	# 底栏三条带与聊天弹窗的行为在 UI 件 hud_bar（9.4 搬家）；这里只接它发上来的聊天行。
	hud = bottomBar
	if hud != null and hud.has_signal("ChatSubmitted"):
		hud.ChatSubmitted.connect(OnChatSubmitted)
	# 测试按钮列：面板只发信号；要动 runtime 与各件的触发逻辑留在 Adventure 这边接。
	if debugPanel != null:
		debugPanel.WeatherRequested.connect(OnDebugWeather)
		debugPanel.BirdRequested.connect(OnDebugBird)
	# 天气件装配（10.2 搬家）：雨雪雾云影闪电归 weather_layer，风材质从件里取引用。
	weatherLayer = WEATHER_LAYER.new()
	weatherLayer.name = "WeatherLayer"
	otherCenter.add_child(weatherLayer)
	weatherLayer.setup(weatherRain, weatherSnow, weatherFog, weatherCloud,
		weatherFlash, mapRoot, mapClip, objectsLayer, AlphaImage,
		cameraZoom, TILE, ObjectChildrenFlat)
	weatherLayer.LightningStrikeRequested.connect(OnWeatherLightningStrike)
	# 迷雾与小地图件装配（10.2 搬家）：小地图/大地图节点与贴图装载器显式传入。
	fogLayer = FOG_MINIMAP_LAYER.new()
	fogLayer.name = "FogMinimapLayer"
	otherCenter.add_child(fogLayer)
	fogLayer.setup(minimap, miniTexture, miniHero,
		bigMapImage, bigMapHero, bigMapTitle, bigMapAspect,
		TILE, PROP_HEIGHTS, Kernel.Assets.LoadTexture, bigMapMarkers, miniMarkers)
	fogLayer.CellsRevealed.connect(OnFogCellsRevealed)
	LoadingBegin()
	await LoadWorld()
	loaded = true
	RefreshFollowers()
	RefreshTeamSlotBar()
	# 读条遮罩还盖着的时候先开表：压色和表盘在遮罩后面算好，遮罩一撤就是该有的样子，不会先亮再闪暗。
	if ClockMgr.IsLive():
		clock.StartRun()
	ApplyTestTeleport()
	await LoadingEnd()


## 临时测试：命令行 --tp=x,y 进图后直接传送到指定格（1 基），方便看组和测帧率。
## 测完与 --test-world/--seed 一起删。
func ApplyTestTeleport() -> void:
	var _wantTalk := false
	for _rawArg in OS.get_cmdline_user_args():
		var _arg := str(_rawArg)
		if _arg == "--talk":
			_wantTalk = true
			continue
		if not _arg.begins_with("--tp="):
			continue
		var _body := _arg.substr(5).replace("，", ",").replace(" ", "")
		var _parts := _body.split(",", false)
		if _parts.size() != 2 or not _parts[0].is_valid_int() or not _parts[1].is_valid_int():
			continue
		TeleportHero(Vector2i(int(_parts[0]) - 1, int(_parts[1]) - 1))
	# 临时测试：--talk 进图传送后直接按一次 E，方便验对话面板内容/点击。
	if _wantTalk and interaction != null:
		interaction.call_deferred("TryInteractKey", heroCell)


## UI 独立场景就位（2026-11-10 三中心拆分）：HUD 刷进 UIViewCenter（layer=5），
## 读条直接挂根（layer=10 永远压顶，不随任何中心显隐）。控件句柄一次性从薄脚本取齐，
## 本文件其余逻辑照旧按变量名用，用法与拆分前一致。
func InstallUiScenes() -> void:
	ui = (load(WORLD_HUD_SCENE) as PackedScene).instantiate()
	uiCenter.add_child(ui)
	loadingUi = (load(WORLD_LOADING_SCENE) as PackedScene).instantiate()
	add_child(loadingUi)
	titleLabel = ui.titleLabel
	backButton = ui.backButton
	bottomBar = ui.bottomBar
	chatPopup = ui.chatPopup
	debugPanel = ui.debugPanel
	teamToggle = ui.teamToggle
	teamSlotBar = ui.teamSlotBar
	teamEditPanel = ui.teamEditPanel
	minimap = ui.minimap
	miniTexture = ui.miniTexture
	miniHero = ui.miniHero
	miniMarkers = ui.miniMarkers
	settingsButton = ui.settingsButton
	aiButton = ui.aiButton


func EnsureGatherLoading() -> void:
	if gatherLoading != null and is_instance_valid(gatherLoading):
		return
	var _packed := load(GATHER_LOADING_SCENE) as PackedScene
	if _packed == null:
		return
	gatherLoading = _packed.instantiate() as Control
	uiCenter.add_child(gatherLoading)
	gatherLoading.connect(&"completed", Callable(self, "OnGatherLoadingCompleted"))
	gatherLoading.connect(&"cancelled", Callable(self, "OnGatherLoadingCancelled"))


## 交互件注入的读条入口：读条完成才执行 action；取消发 cancelled，不执行。
func StartGatherLoading(duration: float, title: String,
		onDone: Callable, onCancel: Callable) -> void:
	EnsureGatherLoading()
	if gatherLoading == null:
		# 读条场景缺失就退回同步执行，别把交互卡死。
		var _out: Variant = onDone.call()
		ShowGatherResult(_out)
		return
	gatherDone = onDone
	gatherCancel = onCancel
	gatherLoading.call("begin", duration, title)


func OnGatherLoadingCompleted() -> void:
	var _done := gatherDone
	gatherDone = Callable()
	gatherCancel = Callable()
	if not _done.is_valid() or gatherLoading == null:
		return
	ShowGatherResult(_done.call())


func OnGatherLoadingCancelled() -> void:
	var _cancel := gatherCancel
	gatherDone = Callable()
	gatherCancel = Callable()
	if _cancel.is_valid():
		_cancel.call()


func ShowGatherResult(out: Variant) -> void:
	if gatherLoading == null or not is_instance_valid(gatherLoading):
		return
	var _success := true
	var _text := ""
	if out is Dictionary:
		var _row: Dictionary = out
		_success = bool(_row.get("success", true))
		_text = str(_row.get("text", ""))
	else:
		_text = str(out)
	gatherLoading.call("ShowResult", _success, _text)
	aiPanel = ui.aiPanel
	virtualJoystick = ui.virtualJoystick
	mapButton = ui.mapButton
	bigMap = ui.bigMap
	bigMapAspect = bigMap.get_node("%Aspect")
	bigMapTitle = bigMap.get_node("%BigMapTitle")
	bigMapImage = bigMap.get_node("%BigMapImage")
	bigMapMarkers = bigMap.get_node("%BigMapMarkers")
	bigMapHero = bigMap.get_node("%BigMapHero")
	bigMapClose = bigMap.get_node("%BigMapClose")
	questTrackerAnchor = ui.questTrackerAnchor
	questDetailAnchor = ui.questDetailAnchor
	loadingRoot = loadingUi.loadingRoot
	loadingStatus = loadingUi.loadingStatus
	loadingProgress = loadingUi.loadingProgress
	loadingPercent = loadingUi.loadingPercent


## 战斗宿主注册（2026-11-10）：战斗视图不走 UI 模块的 screen 层，直接刷进本场景的
## BattleCenter（layer=6）。世界关闭（回营地/进房）时在 _exit_tree 里注销，回落 UI 自有 screen 层。
func RegisterBattleHost() -> void:
	if UIMgr.Instance != null:
		UIMgr.Instance.RegisterScreenHost(VIEW_BATTLE, battleCenter)


## 战斗态（2026-11-10）：世界三块内容（场景/其他/UI）整体让位，战斗视图在 BattleCenter
## 独占画面；战毕恢复原样。读条挂根不随战斗态隐藏，弹窗/吐司在 UI 模块高层 CanvasLayer 上。
func OnBattleStarted(_payload: Variant = null) -> void:
	SetBattleMode(true)


func OnBattleFinished(_payload: Variant = null) -> void:
	SetBattleMode(false)


func SetBattleMode(active: bool) -> void:
	sceneCenter.visible = not active
	otherCenter.visible = not active
	uiCenter.visible = not active


## 逐帧推进：地图生成按阶段出进度，物件/网格按行铺，读条状态行显示当前做的事。
func MakeHudClickThrough(node: Node) -> void:
	for _child in node.get_children():
		# 大地图是一层要挡住下层的遮罩，不能跟着 HUD 一起穿透。
		if _child == bigMap:
			continue
		# 底栏三条带与聊天弹窗归 UI 件 hud_bar 自管鼠标，这里整体跳过。
		if _child == bottomBar or _child == chatPopup:
			continue
		# 队伍编辑面板自己挡鼠标（Frame STOP），不能被 HUD 的穿透改成 IGNORE。
		if _child == teamEditPanel:
			continue
		# AI 行为面板要能拖拽（四条边条 STOP）并挡住自身矩形，同样跳过穿透。
		if _child == aiPanel:
			continue
		if _child is BaseButton or _child is LineEdit or _child is TextEdit:
			continue
		if _child is Control:
			(_child as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		MakeHudClickThrough(_child)


## 队伍栏和天气测试面板互斥：队伍栏显示时天气隐藏；队伍栏收起才显示天气。
## T 只开/关队伍编辑面板，不改这两项的显隐状态。
func ToggleTeamHud() -> void:
	teamBarVisible = not teamBarVisible
	ApplyTeamHudVisibility()


func ApplyTeamHudVisibility() -> void:
	if teamSlotBar != null:
		teamSlotBar.visible = teamBarVisible
	if debugPanel != null:
		debugPanel.visible = weatherDebugAllowed and not teamBarVisible
	if teamToggle != null:
		teamToggle.text = "队伍 ▾" if teamBarVisible else "队伍 ▸"


func SetTeamEditOpen(open: bool) -> void:
	teamEditOpen = open
	if teamEditPanel != null:
		teamEditPanel.visible = open


func OnTeamEditClosed() -> void:
	SetTeamEditOpen(false)


## 统一输入层：T 开关队伍编辑；只有模态弹窗/房间迷你世界不收，大地图开着也能开。
func InputToggleTeamEdit() -> bool:
	if not loaded or roomMode:
		return false
	if UIMgr.IsLive() and UIMgr.Instance.IsModalBlocking():
		return false
	SetTeamEditOpen(not teamEditOpen)
	return true


func LoadWorld() -> void:
	var _job: Variant = GEN.CreateJob(MapOptions())
	while not _job.done:
		var _deadline := Time.get_ticks_usec() + LOAD_SLICE_US
		while not _job.done and Time.get_ticks_usec() < _deadline:
			_job.step()
		SetLoading(float(_job.progress) * LOAD_MAP_SHARE, str(_job.status))
		await get_tree().process_frame
	map = _job.map
	map["id"] = "runtime"
	map["name"] = "随机地图"
	mapW = int(map.get("width", 64))
	mapH = int(map.get("height", 64))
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
	# 物件仓库是这张图的唯一写入口；两张共享登记改成它的活引用，旧读者不用改。
	objectStore = WORLD_STORE.new()
	objectStore.LoadFrom(map.get("objects", []))
	# 行里的 name 覆盖景物/配楼显示名；城镇/矿洞保留 owner/resource 生成名。
	for _rawNameObj in map.get("objects", []):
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
	objectsByCell = objectStore.ByCell()
	gridFootprints = objectStore.footprints()
	spawner = WORLD_SPAWNER.new()
	spawner.setup(objectStore, map, mapW, mapH)
	interaction = INTERACTION_SERVICE.new()
	interaction.setup(objectStore, Kernel.Events, DataMgr.Instance,
		OnInteractionResult, InteractionCellWalkable, mapInteractables, interactShapes,
		interactBuildings, InteractArtRect, InteractCellCenter, InteractCellAt, TILE)
	interaction.SetTerrainProvider(
		func(cell: Vector2i) -> int: return WORLD_LOGIC.TerrainAt(map, cell))
	interaction.SetTimedUI(Callable(self, "StartGatherLoading"))
	ApplyTuning()
	SetLoading(0.78, "铺设地面纹理")
	await get_tree().process_frame
	SetupGround()
	SetLoading(0.80, "准备迷雾与行走范围")
	await get_tree().process_frame
	SetupLayers()
	# 灾害归灾件（10.2 搬家）：scorched 所有权归件，物件件经访问器拿同一份引用转灌。
	disasterLayer.ConfigureMap(map, mapW, mapH, mapRoot, mapClip,
		objectsByCell, gridFootprints, debris, typeImage, typeTexture, objectStore)
	# 共享登记按引用灌给物件件：清空动作在件内 build_objects_staged 里做（10.2 搬家）。
	objectStream.ConfigureMap(map, mapW, mapH, mapRoot, mapClip,
		objectsByCell, gridFootprints, debris, disasterLayer.scorched(), objectStore)
	# 手动障碍要在 build_objects_staged 算占地之前灌进去。
	objectStream.SetInteractShapes(interactShapes)
	objectStream.SetArtSizes(interactArtSizes)
	objectStream.SetArtOffsets(interactArtOffsets)
	objectStream.SetArtOverrides(interactSprites)
	# 鸟归鸟件（10.2 搬家）：落点索引收物件件 specs 活引用（build 里原地清空不换引用）。
	birdLayer.ConfigureMap(map, mapW, mapH, mapRoot, mapClip,
		objectsByCell, objectStream.specs())
	# 面板上"飞鸟"那一块（world_events.bird）整段灌给鸟件：视图不理解刷鸟规则，
	# 也不在这里替它兜底——没配这一段时鸟件用自己的默认值。
	birdLayer.ConfigureFlight(mapBird)
	fishLayer.ConfigureMap(map, mapW, mapH, mapRoot, mapClip)
	SetLoading(0.82, "绘制小地图")
	await get_tree().process_frame
	SetupMinimap()
	clock = ClockMgr.Instance
	if ClockMgr.IsLive():
		clock.SetDayNight(float(mapClock.get(ConstDefine.FIELD_DAY_MINUTES, ClockModelDefine.DEFAULT_DAY_MINUTES)),
			float(mapClock.get(ConstDefine.FIELD_NIGHT_MINUTES, ClockModelDefine.DEFAULT_NIGHT_MINUTES)))
		Kernel.Events.Subscribe(Topics.CLOCK_DAY_CHANGED, OnClockDayChanged, 0, false, self)
		# 雷击定身按顶部时钟的分钟走：让时钟自己来报分钟，不逐帧轮询。
		if not clock.MinuteChanged.is_connected(OnClockMinuteChanged):
			clock.MinuteChanged.connect(OnClockMinuteChanged)
	await BuildObjectsStaged()
	SetLoading(0.94, "载入英雄立绘")
	await get_tree().process_frame
	BuildHero()
	await BuildGridStaged()
	ConnectObjectStore()
	SetupNpcUnits()
	if interaction != null:
		interaction.RebuildCover()
	SetupWorldEvents()
	var _starts: Array = map.get("starts", [])
	if not _starts.is_empty():
		var _hero: Dictionary = (_starts[0] as Dictionary).get("hero", {})
		heroCell = Vector2i(int(_hero.get("x", 0)), int(_hero.get("y", 0)))
	if WORLD_LOGIC.InBounds(heroCell, mapW, mapH) and grid.is_point_solid(heroCell):
		# 出生格落在建筑占地里时不打洞：凿开一格等于屋里能站人（用户 11-04 反复复报）。
		# 把英雄挪到最近的一块空地，城镇/房子保持完整。
		heroCell = NearestOpenCell(heroCell)
	heroToken.position = HeroPos(heroCell)
	SetupHeroLocomotion()
	SetLoading(0.985, "揭开迷雾")
	await get_tree().process_frame
	ResortSprites()
	RevealBuildings()
	fogLayer.RevealStart(heroCell)
	revealCellSeen = heroCell
	revealSteps = 0
	# 揭迷雾/揭建筑会在上面那次重排之后补挂 token，再排一次，避免开局有一帧 z=0。
	ResortSprites()
	UpdateOcclusion()
	titleLabel.text = TitleText()
	SetHint(IdleHint())
	if interaction != null:
		interaction.UpdateHeroCell(heroCell, false)
		var _targetName: String = interaction.CurrentTargetName()
		if not _targetName.is_empty():
			var _trigger: String = interaction.CurrentTargetTrigger()
			SetHint("可交互：%s（%s）" % [_targetName, "按 E" if _trigger == "key" else "点它"])
	SyncRangeScale()
	mapClip.gui_input.connect(OnMapInput)
	backButton.pressed.connect(OnBack)
	mapButton.pressed.connect(ToggleBigMap)
	bigMapClose.pressed.connect(CloseBigMap)
	CenterOn(heroCell)
	mapRoot.modulate = Color(0.92, 0.96, 0.92, 1.0)
	UpdateHeroLabel()
	UpdateMinimap()
	ShowCellInfo(heroCell)
	if roomMode:
		ApplyRoomMode()
	ApplyMoveMode()
	SetLoading(1.0, "进入世界")


func MapOptions() -> Dictionary:
	var _document := MAP_DOC.new()
	# 必须先 open 再取 options：options() 是按当前 map 算的，顺序反了就永远拿默认 64×64。
	mapInteractables = {}
	mapWorldEvents = {}
	var _pendingMap := ""
	if AdventureMgr.Instance != null:
		_pendingMap = str(AdventureMgr.Instance.TakePendingMapPath())
	var _opened := false
	if _pendingMap.is_empty():
		_opened = _document.open(MAP_INDEX)
	else:
		_opened = _document.OpenMap(_pendingMap)
	if _opened:
		mapClock = _document.clock()
		mapTuning = _document.tuning()
		mapBird = _document.bird()
		mapInteractables = _document.interactables
		mapWorldEvents = _document.WorldEvents()
	var _options: Dictionary = _document._options()
	# 左侧天气测试面板（全天气/飓风/飞鸟那列）：随机地图编辑器里能关掉。
	weatherDebugAllowed = bool(_options.get("showWeatherDebug", true))
	ApplyTeamHudVisibility()
	_options["contentMode"] = _document.ContentMode
	_options["fixedMonsters"] = _document.FixedMonsters
	_options["monsterDensity"] = _document.MonsterDensity
	_options["monsterRoster"] = _document.MonsterRoster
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


func LoadingBegin() -> void:
	loadingRoot.visible = true
	loadingRoot.modulate.a = 1.0
	SetLoading(0.0, "准备地图数据")


func LoadingEnd() -> void:
	SetLoading(1.0, "进入世界")
	await get_tree().process_frame
	var _tween := create_tween()
	_tween.tween_property(loadingRoot, "modulate:a", 0.0, 0.25)
	await _tween.finished
	loadingRoot.visible = false


func SetLoading(value: float, text: String) -> void:
	if loadingProgress == null:
		return
	var _ratio := clampf(value, 0.0, 1.0)
	loadingProgress.value = _ratio * 100.0
	loadingStatus.text = text
	loadingPercent.text = "%d%%" % int(round(_ratio * 100.0))


## 镜头每帧锁在英雄脚下那一格：走到哪儿画面跟到哪儿，缩放在常量里。
## 天气与天灾分两层：排班/到期/位置检测每秒一拍；强度平滑、圆圈锚定、云与台风画面两帧一拍，
## 物理运动吃两帧累计 delta，速度不变。其余动画（主角、鱼、鸟、流式）仍逐帧。
## 两帧闸门在天气件里（weather_layer.RenderTick）；件被摘掉时天气全静，世界其余部分照常。
func _process(delta: float) -> void:
	Pw("天气闸")
	var _renderStep := 0.0
	if weatherLayer != null and is_instance_valid(weatherLayer):
		_renderStep = weatherLayer.RenderTick(delta)
		if _renderStep > 0.0:
			Pw("天气画面")
			weatherLayer.UpdateVisual(_renderStep)
			UpdateDisasters(_renderStep)
	Pw("世界逻辑拍")
	logicTimer += delta
	if logicTimer >= WORLD_LOGIC_SECONDS:
		logicTimer = 0.0
		Pw("事件排班")
		TickWorldEvents()
		Pw("灾到期")
		ExpireDisasters()
		Pw("天气运行时")
		if weatherLayer != null and is_instance_valid(weatherLayer):
			weatherLayer.UpdateRuntime(heroCell)
	if heroToken == null or mapRoot == null or mapClip == null:
		return
	Pw("寻路")
	TickPathJob()
	if _renderStep > 0.0 and is_instance_valid(weatherLayer):
		Pw("云")
		weatherLayer.UpdateClouds(_renderStep)
	Pw("直走输入")
	TickDirectControl(delta)
	Pw("走路")
	TickHeroLocomotion(delta)
	UpdateHeroWalk(delta)
	TickMemberAi(delta)
	TickNpcUnits(delta)
	if interaction != null:
		interaction.PollInteractions()
	SyncHeroXray()
	Pw("鱼")
	if is_instance_valid(fishLayer):
		fishLayer.UpdateFishJump(delta)
	Pw("鸟")
	if is_instance_valid(birdLayer):
		# 刷鸟取点要用角色当下的脚下位置与朝向（朝向只分左右）：
		# 朝左就从屏幕左侧进、朝右就从右侧进——这样鸟一定从角色面对的那边飞进来。
		birdLayer.SetHeroAnchor(HeroGroundPoint(), heroFacing)
		birdLayer.tick(delta, heroCell)
	Pw("镜头与流式")
	if moving:
		RevealFollowingHero()
		UpdateMinimapLive()
		UpdateStreaming()
		if _renderStep > 0.0:
			Pw("台风画面")
			UpdateTyphoonVisual(_renderStep)
		return
	# 窗口寻路算完才起步：这期间角色停在半格位置，镜头也要停在原地，别先吸回格心。
	# 直走自由移动的镜头跟连续脚点，点击模式仍锁脚下格心。
	if not pathPending:
		if heroController != null and heroController.ActiveKind() == ConstDefine.MOVE_MODE_DIRECT:
			mapRoot.position = CameraPosForHero()
		else:
			mapRoot.position = CameraPosFor(heroCell)
		ClampCamera()
	UpdateStreaming()
	if _renderStep > 0.0:
		Pw("台风画面")
		UpdateTyphoonVisual(_renderStep)


## 卡帧记录器的分段打点：记一笔"上一段到此结束、现在起是这一段"。
## 记录器没挂上（Kernel.Perf 为空）时一句返回，测量代码全为空转。
func Pw(label: String) -> void:
	var _perf: Variant = Kernel.Perf
	if _perf == null:
		return
	_perf.lap(label)


## 腿的相位按走过的距离推进：一格的屏幕长度对应 π。改道/收心时只走半格就只迈半步，
## 相位不重置，腿不会在点击那一下跳一下。
func AdvanceWalkPhase() -> void:
	if heroController == null:
		return
	if heroController.ActiveKind() == ConstDefine.MOVE_MODE_DIRECT:
		# 自由移动没有格子段，按像素位移折算：走一个名义格长迈一步。
		var _freePos: Vector2 = heroToken.position
		var _freeMoved := _freePos.distance_to(walkLastPos)
		if _freeMoved > 0.001:
			walkPhase = fmod(walkPhase + PI * _freeMoved / FREE_WALK_STEP_PX, TAU)
		walkLastPos = _freePos
		return
	var _posNow: Vector2 = heroController.position()
	var _seg: Dictionary = heroController.SegmentCells()
	var _cellLen := 0.0
	if not _seg.is_empty():
		_cellLen = HeroPos(_seg["from"]).distance_to(HeroPos(_seg["to"]))
	if _cellLen > 0.01:
		walkPhase = fmod(walkPhase + PI * _posNow.distance_to(walkLastPos) / _cellLen, TAU)
	walkLastPos = _posNow


## 走路摆动：左右腿绕髋部反相小幅摆、迈出的那条微微抬起，上身跟着起伏；停下回站姿。
func UpdateHeroWalk(delta: float) -> void:
	# 定身时连走路摆动一起冻住；控制器已暂停，腿别再原地摆。
	if heroStunUntilMinute > 0:
		return
	if heroLegL == null or heroLegR == null:
		return
	var _prevAmount := walkAmount
	walkAmount = WORLD_LOGIC.WalkAmountStep(walkAmount, moving, delta)
	if moving:
		AdvanceWalkPhase()
	# 站着不动且摆动量已经归零：pose 是常量，再算再写一遍一模一样，整帧跳过。
	# 停下那一拍 amount 从正数衰减，最后一帧正好落到 0.0 并写一次站姿，之后一直命中这里。
	if not moving and _prevAmount <= 0.0 and walkAmount <= 0.0:
		return
	var _pose := WORLD_LOGIC.WalkPose(walkPhase, walkAmount, HERO_LEG_SWING_DEG, HERO_LEG_LIFT, HERO_BODY_BOB)
	var _angle := float(_pose["angle"])
	heroLegL.rotation = _angle
	heroLegR.rotation = -_angle
	heroLegL.position = heroLayerOrigin + Vector2(0.0, float(_pose["legLY"]))
	heroLegR.position = heroLayerOrigin + Vector2(0.0, float(_pose["legRY"]))
	heroUpper.position = heroLayerOrigin + Vector2(0.0, float(_pose["bodyBob"]))


func SetupGround() -> void:
	mapSize = Vector2((mapW + mapH) * TILE_W * 0.5, (mapW + mapH) * TILE_H * 0.5)
	ground.position = Vector2.ZERO
	ground.size = mapSize
	# 云影几何归天气件（10.2 搬家）：地图尺寸在这里补给它。
	weatherLayer.ConfigureMap(mapSize, mapW, mapH, map)
	var _material := ground.material as ShaderMaterial
	if _material == null:
		return
	var _tiles: Array = map.get("tiles", [])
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
	_words.resize(mapW * mapH)
	for _y in range(mapH):
		var _row: Array = _tiles[_y] if _y < _tiles.size() else []
		var _base := _y * mapW
		for _x in range(mapW):
			var _terrainId := int(_row[_x]) if _x < _row.size() else 0
			_words[_base + _x] = _idWords[clampi(_terrainId, 0, 255)]
	var _image := Image.create_from_data(mapW, mapH, false, Image.FORMAT_RGBA8,
		_words.to_byte_array())
	typeImage = _image
	typeTexture = ImageTexture.create_from_image(_image)
	_material.set_shader_parameter("type_map", typeTexture)
	_material.set_shader_parameter("map_size", Vector2(mapW, mapH))
	_material.set_shader_parameter("rect_size", mapSize)
	_material.set_shader_parameter("origin_offset", Vector2(mapH * TILE_W * 0.5, TILE_H * 0.5))
	_material.set_shader_parameter("half_w", TILE_W * 0.5)
	_material.set_shader_parameter("half_h", TILE_H * 0.5)
	_material.set_shader_parameter("region_seed", float(absi(int(map.get("seed", 0))) % 997) * 1.37)


## Editor 可调数值落地：角色移速 / 初始视野半径 / 两档风速倍率。
## 全部来自地图 JSON 的 tuning 段（随机地图编辑器写），没配就用各件自己的常量。
## 鸟速倍率 11-03 搬到 world_events.bird，由 configure_flight 灌给鸟件，这里不再管。
func ApplyTuning() -> void:
	heroSpeedPx = 0.0
	if mapTuning.is_empty():
		return
	heroSpeedPx = maxf(float(mapTuning.get(ConstDefine.FIELD_HERO_SPEED, 0.0)), 0.0)
	var _radius := float(mapTuning.get(ConstDefine.FIELD_REVEAL_RADIUS, 0.0))
	if _radius >= 1.0 and fogLayer != null and is_instance_valid(fogLayer):
		fogLayer.call("SetRevealRadius", _radius)
	# 两档风速倍率：微风格管雨/雪/雾/云影，也管微风时的树；中风格只多喂树。
	if weatherLayer != null and is_instance_valid(weatherLayer):
		weatherLayer.call("SetWindScales",
			float(mapTuning.get(ConstDefine.FIELD_WIND_SPEED_LIGHT, 1.5)),
			float(mapTuning.get(ConstDefine.FIELD_WIND_SPEED_MODERATE, 3.0)))
	revealEvery = maxi(
		int(round(float(mapTuning.get(ConstDefine.FIELD_REVEAL_STEP, DEFAULT_REVEAL_STEP)))), 1)


## 迷雾与行走范围各占一层：和地面共用同一份等距格几何参数，互不写入对方纹理。
func SetupLayers() -> void:
	rangeActive = false
	rangeCells.clear()
	# 迷雾建图归迷雾件（10.2 搬家）：这里取它的纹理喂主迷雾层与天气件。
	fogLayer.ConfigureFog(mapW, mapH)
	rangeImage = Image.create(mapW, mapH, false, Image.FORMAT_RGBA8)
	rangeImage.fill(Color(0, 0, 0, 0))
	rangeTexture = ImageTexture.create_from_image(rangeImage)
	var _fogMaterial := fog.material as ShaderMaterial
	if _fogMaterial != null:
		_fogMaterial.set_shader_parameter("explored_map", fogLayer.FogTexture())
	# 雨层等距参数与雨丝遮罩归天气件（10.2 搬家）：迷雾图在这里补给它。
	weatherLayer.ConfigureRain(fogLayer.FogTexture())
	# 物件登记与流式加载归物件件（10.2 搬家）：贴图/图标装载与阴影/适配回调注入视图原件。
	objectStream = OBJECT_STREAM_LAYER.new()
	otherCenter.add_child(objectStream)
	objectStream.setup(objectsLayer, fogLayer, PoolMgr.Instance,
		TILE_W, TILE_H, TILE, cameraZoom, VIEW_MARGIN,
		PROP_HEIGHTS, DISASTER_LAYER.SCORCHED_TINT, HERO_SIZE, HERO_ART_SCALE,
		weatherLayer.windMaterial(), Kernel.Assets.LoadTexture, Kernel.Assets.LoadIcon,
		SoftShadowTexture, FitTexture, AlphaAt,
		ApplyTokenAlpha, ResortSprites)
	objectStream.BuildProgress.connect(SetLoading)
	# 鸟归鸟件（10.2 搬家）：池 TTL 收视图保留的 POOL_TTL，节点注入与迷雾/天气件同款。
	birdLayer = BIRD_LAYER.new()
	otherCenter.add_child(birdLayer)
	birdLayer.setup(objectsLayer, fogLayer, PoolMgr.Instance, weatherRain,
		TILE, cameraZoom, POOL_TTL, ObjectChildrenFlat)
	# 鱼归鱼件（10.2 搬家）：流式格经件间引用（物件件直传），层序走 _resort_sprites 回调。
	fishLayer = FISH_LAYER.new()
	otherCenter.add_child(fishLayer)
	fishLayer.setup(objectsLayer, fogLayer, objectStream, TILE, cameraZoom,
		ResortSprites)
	# 灾害归灾件（10.2 搬家）：13 个视图函数收 Callable 注入，共享登记按引用直传。
	disasterLayer = DISASTER_LAYER.new()
	otherCenter.add_child(disasterLayer)
	disasterLayer.setup(objectsLayer, PoolMgr.Instance, objectStream, fogLayer,
		weatherTyphoon, TILE, cameraZoom,
		GameHours, HeroCellNow, RangeActiveNow,
		ResortSprites, SetupMinimap, UpdateMinimap,
		ShowCellInfo, SetHint, CloseMoveRange)
	var _rangeMaterial := rangeOverlay.material as ShaderMaterial
	if _rangeMaterial != null:
		_rangeMaterial.set_shader_parameter("range_map", rangeTexture)
	var _edgeMaterial := rangeEdge.material as ShaderMaterial
	if _edgeMaterial != null:
		_edgeMaterial.set_shader_parameter("range_map", rangeTexture)
		_edgeMaterial.set_shader_parameter("block_only", true)
	ApplyLayerGeometry(fog)
	ApplyLayerGeometry(rangeOverlay)
	ApplyLayerGeometry(rangeEdge)
	rangeOverlay.hide()
	rangeEdge.hide()


func ApplyLayerGeometry(layer: ColorRect) -> void:
	layer.position = Vector2.ZERO
	layer.size = mapSize
	var _material := layer.material as ShaderMaterial
	if _material == null:
		return
	_material.set_shader_parameter("map_size", Vector2(mapW, mapH))
	_material.set_shader_parameter("rect_size", mapSize)
	_material.set_shader_parameter("origin_offset", Vector2(mapH * TILE_W * 0.5, TILE_H * 0.5))
	_material.set_shader_parameter("half_w", TILE_W * 0.5)
	_material.set_shader_parameter("half_h", TILE_H * 0.5)


func BuildObjectsStaged() -> void:
	## 各件重置各归其主；物件登记、模板池与流式格归流式件（10.2 搬家）。
	## 件被摘后（11.2 逐业务节点不挂）重置线各守各的存活，缺件照走。
	if heroToken != null and is_instance_valid(heroToken) and heroStunUntilMinute > 0:
		heroToken.modulate = heroStunTint
	heroStunUntilMinute = 0
	if heroController != null:
		heroController.abort()
	moving = false
	monsterStunUntil.clear()
	if is_instance_valid(fishLayer):
		fishLayer.ResetForMap()
	if is_instance_valid(birdLayer):
		birdLayer.reset()
	if is_instance_valid(disasterLayer):
		disasterLayer.ResetForMap()
	debris.clear()
	if is_instance_valid(objectStream):
		await objectStream.BuildObjectsStaged()




func CollectMapObject(obj: Dictionary) -> void:
	objectStream.CollectMapObject(obj)














func Pool():
	return PoolMgr.Instance






func UpdateStreaming(force := false) -> void:
	if not is_instance_valid(objectStream):
		return
	objectStream.UpdateStreaming(force)


func AcquireCell(cell: Vector2i) -> void:
	objectStream.AcquireCell(cell)






func _exit_tree() -> void:
	# 任务面板摘除：世界退树时通知 Quest 模块清引用（面板随 HUD 一起释放，这里只防悬空）。
	QuestMgr.Instance.DetachHud()
	# 战斗宿主注销（2026-11-10）：世界退树后战斗回落 UI 自有 screen 层，营地开战斗不受影响。
	if UIMgr.Instance != null:
		UIMgr.Instance.UnregisterScreenHost(VIEW_BATTLE)
	if ClockMgr.IsLive() and clock != null:
		if clock.MinuteChanged.is_connected(OnClockMinuteChanged):
			clock.MinuteChanged.disconnect(OnClockMinuteChanged)
		clock.StopRun()
	# 中控 → 两个实现 → 中控：退树时断开信号，RefCounted 不留下引用环。
	if heroController != null:
		heroController.teardown()
		heroController = null
	# 跟随件控制器是 RefCounted，清掉字典即释放；token 随物件层一起释放。
	for _unit in followerUnits.values():
		var _control = (_unit as Dictionary).get("control")
		if _control != null:
			_control.abort()
	followerUnits.clear()
	followerTokens.clear()
	followerGround = null
	# 件可能已被摘（11.2 逐业务节点不挂），退树时各守各的存活。
	if fishLayer != null and is_instance_valid(fishLayer):
		fishLayer.teardown()
	if birdLayer != null and is_instance_valid(birdLayer):
		birdLayer.teardown()
	if objectStream != null and is_instance_valid(objectStream):
		objectStream.teardown()
	if disasterLayer != null and is_instance_valid(disasterLayer):
		disasterLayer.teardown()
	if fogLayer != null and is_instance_valid(fogLayer):
		fogLayer.teardown()
	if weatherLayer != null and is_instance_valid(weatherLayer):
		weatherLayer.teardown()




## 共享一张径向渐变，拉伸成椭圆就是柔边落影；宽立绘不会像圆角矩形那样变成横条。
func SoftShadowTexture() -> GradientTexture2D:
	if shadowTexture != null:
		return shadowTexture
	var _gradient := Gradient.new()
	_gradient.set_color(0, Color(0.0, 0.0, 0.0, 0.30))
	_gradient.set_color(1, Color(0.0, 0.0, 0.0, 0.0))
	shadowTexture = GradientTexture2D.new()
	shadowTexture._gradient = _gradient
	shadowTexture.fill = GradientTexture2D.FILL_RADIAL
	shadowTexture.fill_from = Vector2(0.5, 0.5)
	shadowTexture.fill_to = Vector2(0.5, 0.0)
	shadowTexture.width = 128
	shadowTexture.height = 64
	return shadowTexture






func BuildHero() -> void:
	var _data = DataMgr.Instance
	var _roster: Array = WorldRoster()
	if controlledId.is_empty() or not _roster.has(controlledId):
		controlledId = str(_roster[0]) if not _roster.is_empty() else ""
	var _heroId := controlledId
	leaderId = _heroId
	var _heroDef: Dictionary = _data.hero(_heroId) if DataMgr.IsLive() and not _heroId.is_empty() else {}
	heroDef = _heroDef
	heroName = str(_heroDef.get("name", "领主"))
	var _texture: Texture2D = null
	if not str(_heroDef.get("sprite", "")).is_empty():
		_texture = Kernel.Assets.LoadTexture(str(_heroDef.get("sprite", "")))
	if _texture == null:
		_texture = Kernel.Assets.LoadIcon(str(_heroDef.get("icon", "knight-banner")))
	heroToken = Control.new()
	heroToken.size = HERO_SIZE
	heroToken.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 脚下只留一块柔边椭圆落影：淡、和角色差不多宽，不要硬边框/色条。
	var _shadow := TextureRect.new()
	_shadow.name = "Shadow"
	_shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shadow.expandMode = TextureRect.EXPAND_IGNORE_SIZE
	_shadow.stretch_mode = TextureRect.STRETCH_SCALE
	_shadow.texture = SoftShadowTexture()
	_shadow.size = Vector2(80.0, 22.0)
	_shadow.position = Vector2((HERO_SIZE.x - 80.0) * 0.5, 136.0)
	_shadow.modulate = Color(1.0, 1.0, 1.0, 0.9)
	heroToken.add_child(_shadow)
	var _sprite: TextureRect
	var _rig := HeroRigTextures(str(_heroDef.get("sprite", "")))
	if _rig.is_empty():
		_sprite = MakeHeroLayer(_texture, Vector2(4, 2), Vector2(HERO_SIZE.x - 8, HERO_SIZE.y - 22))
		_sprite.pivot_offset = Vector2(_sprite.size.x * 0.5, _sprite.size.y)
		_sprite.scale = Vector2(HERO_ART_SCALE, HERO_ART_SCALE)
		BuildHeroGlow(_sprite, _texture)
		heroToken.add_child(_sprite)
	else:
		_sprite = BuildHeroRig(_rig, _texture)
	heroSprite = _sprite
	BuildHeroPoints(_sprite, _texture)
	heroPointsBase = heroPoints.duplicate()
	ApplyHeroFlip()
	RefreshHeroPoints()
	BuildHeroXray(_texture)
	objectsLayer.add_child(heroToken)


## 编队变更：回到 1 号队长；1 号没变就只刷新分离队员站桩与编号槽。
## 换 1 号走切换流程：换下的站桩留格，换上的连镜头落到自己格子。
func OnProfileChanged(_payload: Variant) -> void:
	if not loaded or heroToken == null or not MetaMgr.IsLive():
		return
	var _roster: Array = WorldRoster()
	var _target := str(_roster[0]) if not _roster.is_empty() else ""
	if not _target.is_empty() and _target != controlledId:
		SwitchControlTo(_target)
	else:
		RefreshFollowers()
		RefreshTeamSlotBar()


func WorldRoster() -> Array:
	return MetaMgr.Instance.WorldRoster() if MetaMgr.IsLive() else []


## 点击左侧编号槽：切换控制到该号角色，镜头落到他自己的格子。
func OnTeamSlotPressed(index: int) -> void:
	var _roster: Array = WorldRoster()
	if index < 0 or index >= _roster.size():
		return
	SwitchControlTo(str(_roster[index]))


## AI 按钮：开队伍行为面板，喂名单/名字/当前行为。
func OpenAiPanel() -> void:
	if aiPanel == null or not loaded:
		return
	var _names: Dictionary = {}
	var _data = DataMgr.Instance
	for _heroId in WorldRoster():
		var _def: Dictionary = _data.hero(str(_heroId)) if DataMgr.IsLive() else {}
		_names[str(_heroId)] = str(_def.get("name", _heroId))
	aiPanel.call("OpenPanel", WorldRoster(), _names, memberAi)


func OnMemberAiChanged(heroId: String, mode: String) -> void:
	memberAi[heroId] = mode
	var _unit: Dictionary = followerUnits.get(heroId, {})
	if _unit.is_empty():
		return
	var _control = _unit.get("control")
	if _control == null:
		return
	if mode == "follow":
		# 切跟随：立刻允许补路径跟上。
		_unit["cooldown"] = 0.0
		return
	# 切回驻守：中止当前行走，收在自己当下格子站桩（不瞬移回主控身边）。
	_control.abort()
	var _cell: Vector2i = _control.CurrentCell()
	var _token := _unit.get("token") as Control
	var _pos := HeroPos(_cell)
	if _token != null:
		_token.position = _pos
	_control.adopt(_pos, _cell)
	_unit["cell"] = _cell
	_unit["walkAmount"] = 0.0
	memberCells[heroId] = _cell
	ResortSprites()


## 队伍行为每帧 tick：每个跟随件用自己的控制器独立行走（亦步亦趋），驻守的站自己格子。
## 不再把跟随件每帧瞬移到主控身边——那是旧"携带品"写法，已废。
func TickMemberAi(delta: float) -> void:
	if followerUnits.is_empty() or heroToken == null:
		return
	var _index := 0
	for _heroId in followerUnits:
		TickFollowerUnit(str(_heroId), followerUnits[_heroId], delta, _index)
		_index += 1


## 单个跟随件：跟随时按节流朝主控身边的编队格补一条 A* 路径，再用自己的 ClickControl 逐格走；
## 每帧把控制器位置写回 token，按当前段方向翻面、按位移迈腿，脚下格变了就排一次层序。
func TickFollowerUnit(id: String, unit: Dictionary, delta: float, index: int) -> void:
	var _control = unit.get("control")
	var _token := unit.get("token") as Control
	if _control == null or _token == null:
		return
	if str(memberAi.get(id, "hold")) == "follow":
		unit["cooldown"] = maxf(0.0, float(unit.get("cooldown", 0.0)) - delta)
		if not _control.IsActive() and float(unit["cooldown"]) <= 0.0:
			FollowerRequestFollow(unit, index)
			unit["cooldown"] = FOLLOW_REPATH_SECONDS
	_control.tick(delta)
	_token.position = _control.position()
	var _moving: bool = _control.IsMoving()
	if _moving:
		var _seg: Dictionary = _control.SegmentCells()
		if not _seg.is_empty():
			SetFollowerFacing(unit, WORLD_LOGIC.FacingDir(_seg["from"], _seg["to"]))
	UpdateFollowerWalk(unit, _moving, delta)
	var _cell: Vector2i = _control.CurrentCell()
	if _cell != unit.get("cell"):
		unit["cell"] = _cell
		memberCells[id] = _cell
		ResortSprites()


## 跟随时补路径：目标=主控当下格+本人编队偏移；格被封就挑最近空位。离目标不超过 FOLLOW_LEASH
## 就不动（站桩），超过才寻路跟上。路径交给自己控制器，从 token 当下像素位置起步。
func FollowerRequestFollow(unit: Dictionary, index: int) -> void:
	var _control = unit.get("control")
	var _token := unit.get("token") as Control
	if _control == null or _token == null:
		return
	var _from: Vector2i = unit.get("cell", heroCell)
	var _offset: Vector2i = FOLLOWER_OFFSETS[index] if index < FOLLOWER_OFFSETS.size() else Vector2i(2, 2)
	var _slot: Vector2i = heroCell + _offset
	var _target: Vector2i = _slot
	if not WORLD_LOGIC.InBounds(_target, mapW, mapH) or grid.is_point_solid(_target):
		_target = NearestOpenCell(_slot)
	if _target == _from or _target == heroCell:
		return
	if maxi(absi(_target.x - _from.x), absi(_target.y - _from.y)) <= FOLLOW_LEASH:
		return
	var _path: Array = FindPath(_from, _target)
	if _path.size() < 2:
		return
	SetFollowerFacing(unit, WORLD_LOGIC.FacingDir(_from, _path[1]))
	_control.RequestMove(_path, _token.position)


## 跟随件朝向：原始立绘朝左，朝右镜像；三层各自翻一次等于整张翻面。
func SetFollowerFacing(unit: Dictionary, direction: int) -> void:
	if direction == 0 or direction == int(unit.get("facing", -1)):
		return
	unit["facing"] = direction
	var _flipped := direction > 0
	var _sprite := unit.get("sprite") as TextureRect
	if _sprite != null:
		_sprite.flip_h = _flipped
	var _legL := unit.get("legL") as TextureRect
	if _legL != null:
		_legL.flip_h = _flipped
	var _legR := unit.get("legR") as TextureRect
	if _legR != null:
		_legR.flip_h = _flipped


## 跟随件走路摆动：与主角同一套 walk_pose，相位按这一帧走过的格长推进；单张立绘没有腿就只走位。
func UpdateFollowerWalk(unit: Dictionary, moving: bool, delta: float) -> void:
	var _legL := unit.get("legL") as TextureRect
	var _legR := unit.get("legR") as TextureRect
	var _upper := unit.get("upper") as TextureRect
	if _legL == null or _legR == null or _upper == null:
		return
	var _prev := float(unit.get("walkAmount", 0.0))
	var _amount := WORLD_LOGIC.WalkAmountStep(_prev, moving, delta)
	unit["walkAmount"] = _amount
	var _control = unit.get("control")
	if moving and _control != null:
		var _pos: Vector2 = _control.position()
		var _seg: Dictionary = _control.SegmentCells()
		var _cellLen := 0.0
		if not _seg.is_empty():
			_cellLen = HeroPos(_seg["from"]).distance_to(HeroPos(_seg["to"]))
		var _phase := float(unit.get("walkPhase", 0.0))
		if _cellLen > 0.01:
			_phase = fmod(_phase + PI * _pos.distance_to(unit.get("walkLastPos", _pos)) / _cellLen, TAU)
		unit["walkPhase"] = _phase
		unit["walkLastPos"] = _pos
	if not moving and _prev <= 0.0 and _amount <= 0.0:
		return
	var _pose := WORLD_LOGIC.WalkPose(float(unit.get("walkPhase", 0.0)), _amount,
		HERO_LEG_SWING_DEG, HERO_LEG_LIFT, HERO_BODY_BOB)
	var _origin: Vector2 = unit.get("layerOrigin", Vector2.ZERO)
	var _angle := float(_pose["angle"])
	_legL.rotation = _angle
	_legR.rotation = -_angle
	_legL.position = _origin + Vector2(0.0, float(_pose["legLY"]))
	_legR.position = _origin + Vector2(0.0, float(_pose["legRY"]))
	_upper.position = _origin + Vector2(0.0, float(_pose["bodyBob"]))


## 名单每人记一个自己的格子：主控用当下格；分离队员保留旧格，首次出场挑主控邻格。
## 落位后即站桩：主控走远不带动；格子被主控踩住或别人占用的另挑。
func AssignMemberCells() -> void:
	var _roster: Array = WorldRoster()
	for _id in memberCells.keys():
		if not _roster.has(_id):
			memberCells.erase(_id)
			memberAi.erase(_id)
	if not controlledId.is_empty():
		memberCells[controlledId] = heroCell
	var _used: Dictionary = {heroCell: true}
	for _heroId in _roster:
		var _id := str(_heroId)
		if _id == controlledId or not memberCells.has(_id):
			continue
		var _kept: Vector2i = memberCells[_id]
		if _kept != heroCell:
			_used[_kept] = true
	for _heroId in _roster:
		var _id := str(_heroId)
		if _id == controlledId:
			continue
		if memberCells.has(_id):
			var _kept: Vector2i = memberCells[_id]
			if _kept != heroCell:
				continue
		var _cell := NearestOpenCell(heroCell)
		for _offset in FOLLOWER_OFFSETS:
			var _candidate: Vector2i = heroCell + (_offset as Vector2i)
			if not _used.has(_candidate) and WORLD_LOGIC.InBounds(_candidate, mapW, mapH) \
					and not grid.is_point_solid(_candidate):
				_cell = _candidate
				break
		memberCells[_id] = _cell
		_used[_cell] = true


## 点槽/编队重置共用：换下的收心站桩记格，换上的从自己格子接管控制与镜头。
func SwitchControlTo(id: String) -> void:
	if id.is_empty() or id == controlledId:
		return
	if heroController != null:
		heroController.abort()
	CancelPathJob()
	moving = false
	turnMove = false
	directWalking = false
	freeBlocked = false
	SyncHeroCellToPixels()
	AssignMemberCells()
	memberCells[controlledId] = heroCell
	controlledId = id
	var _targetCell: Vector2i = memberCells.get(id, heroCell)
	heroCell = _targetCell
	RebuildHero()
	CenterOn(heroCell)
	OnHeroStep(heroCell)
	RefreshFollowers()
	RefreshTeamSlotBar()
	SetHint(IdleHint())


## 分离队员按各自格子站桩生成，带编号；每人配一个独立行走控制器（跟随用）；主控不生成跟随件。
func RefreshFollowers() -> void:
	for _token in followerTokens.values():
		if is_instance_valid(_token):
			_token.queue_free()
	followerTokens.clear()
	followerUnits.clear()
	if not loaded or objectsLayer == null:
		return
	AssignMemberCells()
	if followerGround == null:
		followerGround = MEDIUM_GROUND.new()
		followerGround.bind(grid, mapW, mapH)
	var _roster: Array = WorldRoster()
	var _number := 0
	for _heroId in _roster:
		_number += 1
		var _id := str(_heroId)
		if _id == controlledId:
			continue
		var _cell: Vector2i = memberCells[_id]
		var _unit: Dictionary = {
			"cell": _cell, "facing": -1, "walkPhase": 0.0, "walkAmount": 0.0,
			"walkLastPos": HeroPos(_cell), "cooldown": 0.0,
			"sprite": null, "upper": null, "legL": null, "legR": null,
			"layerOrigin": Vector2.ZERO,
		}
		var _token := BuildFollowerToken(_id, _number, _unit)
		_token.position = HeroPos(_cell)
		objectsLayer.add_child(_token)
		followerTokens[_id] = _token
		_unit["token"] = _token
		_unit["control"] = MakeFollowerControl(_id, _cell, _token.position)
		followerUnits[_id] = _unit
	ResortSprites()


## 跟随件自己的点击移动控制器：模型来自该英雄数据，步行速度跟主控一致（才跟得上）；
## 地面介质共享一份，投影/反推格与主角同口径。控制器不认节点/相机/输入。
func MakeFollowerControl(heroId: String, cell: Vector2i, pos: Vector2):
	var _data = DataMgr.Instance
	var _def: Dictionary = _data.hero(heroId) if DataMgr.IsLive() else {}
	var _model := LOCOMOTION_MODEL.FromUnit(_def)
	var _speed := heroSpeedPx if heroSpeedPx > 0.0 else HERO_SPEED_PX
	var _byMode: Dictionary = _model["byMode"]
	var _groundBlock: Dictionary = _byMode["ground"]
	var _tiers: Dictionary = _groundBlock["tiers"]
	var _walk: Dictionary = _tiers["walk"]
	_walk["speed"] = _speed
	var _control = CLICK_CONTROL.new()
	_control.setup(_model, {"ground": followerGround}, cell,
		func(c: Vector2i) -> Vector2: return HeroPos(c),
		pos,
		func(p: Vector2) -> Vector2i:
			var _feet := p + Vector2(HERO_SIZE.x * 0.5, HERO_SIZE.y - 6.0)
			return WORLD_LOGIC.CellAt(_feet, mapW, mapH, TILE))
	return _control


func BuildFollowerToken(heroId: String, number: int, unit: Dictionary) -> Control:
	var _data = DataMgr.Instance
	var _def: Dictionary = _data.hero(heroId) if DataMgr.IsLive() else {}
	var _texture: Texture2D = null
	if not str(_def.get("sprite", "")).is_empty():
		_texture = Kernel.Assets.LoadTexture(str(_def.get("sprite", "")))
	if _texture == null:
		_texture = Kernel.Assets.LoadIcon(str(_def.get("icon", "knight-banner")))
	var _token := Control.new()
	_token.size = HERO_SIZE
	_token.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var _shadow := TextureRect.new()
	_shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shadow.expandMode = TextureRect.EXPAND_IGNORE_SIZE
	_shadow.stretch_mode = TextureRect.STRETCH_SCALE
	_shadow.texture = SoftShadowTexture()
	_shadow.size = Vector2(80.0, 22.0)
	_shadow.position = Vector2((HERO_SIZE.x - 80.0) * 0.5, 136.0)
	_shadow.modulate = Color(1.0, 1.0, 1.0, 0.9)
	_token.add_child(_shadow)
	# 有切好的三层立绘就用三层（走起路来摆腿），没有就退回单张（仍独立走位+翻面）。
	var _rig := HeroRigTextures(str(_def.get("sprite", "")))
	if _rig.is_empty():
		var _sprite := MakeHeroLayer(_texture, Vector2(4, 2), Vector2(HERO_SIZE.x - 8, HERO_SIZE.y - 22))
		_sprite.pivot_offset = Vector2(_sprite.size.x * 0.5, _sprite.size.y)
		_sprite.scale = Vector2(HERO_ART_SCALE, HERO_ART_SCALE)
		_token.add_child(_sprite)
		unit["sprite"] = _sprite
	else:
		BuildFollowerRig(_token, _rig, unit)
	var _badge := Label.new()
	_badge.text = str(number)
	_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_badge.add_theme_font_size_override("font_size", 22)
	_badge.add_theme_color_override("font_color", Color(0.91, 0.78, 0.48, 1))
	_badge.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_badge.add_theme_constant_override("outline_size", 4)
	_badge.position = Vector2(HERO_SIZE.x * 0.5 - 8, 10)
	_token.add_child(_badge)
	return _token


## 跟随件三层立绘：与主角同尺寸/支点，但不做光晕/透视描边（跟随件不需要）。
func BuildFollowerRig(token: Control, rig: Dictionary, unit: Dictionary) -> void:
	var _baseSize := Vector2(HERO_SIZE.x - 8, HERO_SIZE.y - 22)
	var _pivot := Vector2(_baseSize.x * 0.5, _baseSize.y)
	var _pos := Vector2(4, 2) + _pivot * (1.0 - HERO_ART_SCALE)
	var _size := _baseSize * HERO_ART_SCALE
	unit["layerOrigin"] = _pos
	var _upper := MakeHeroLayer(rig["upper"], _pos, _size)
	var _legL := MakeHeroLayer(rig["legL"], _pos, _size)
	var _legR := MakeHeroLayer(rig["legR"], _pos, _size)
	var _hip := HeroHipPoint(_upper, _size)
	_legL.pivot_offset = _hip
	_legR.pivot_offset = _hip
	token.add_child(_legL)
	token.add_child(_legR)
	token.add_child(_upper)
	unit["upper"] = _upper
	unit["legL"] = _legL
	unit["legR"] = _legR
	unit["sprite"] = _upper


## 左侧编号槽：1 号队长 + 分离队员，按名单顺序上肖像与编号，点击切换控制。
func RefreshTeamSlotBar() -> void:
	if teamSlotBar == null:
		return
	var _grid := teamSlotBar.get_node_or_null("Grid") as GridContainer
	if _grid == null:
		return
	var _roster: Array = WorldRoster()
	slotIds = _roster
	var _data = DataMgr.Instance
	for _child in _grid.get_children():
		var _cell := _child as Button
		if _cell == null:
			continue
		var _n := int(str(_cell.name).trim_prefix("Slot"))
		var _index := _n - 1
		if _index < 0 or _index >= _roster.size():
			_cell.visible = false
			continue
		var _id := str(_roster[_index])
		var _def: Dictionary = _data.hero(_id) if DataMgr.IsLive() else {}
		var _portrait := _cell.get_node_or_null("Portrait") as TextureRect
		if _portrait != null:
			_portrait.texture = HERO_PORTRAIT.texture(Kernel.Assets, _def)
			_portrait.visible = true
		var _num := _cell.get_node_or_null("Num") as Label
		if _num == null:
			_num = Label.new()
			_num.name = "Num"
			_num.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_num.add_theme_font_size_override("font_size", 12)
			_num.add_theme_color_override("font_color", Color(0.91, 0.78, 0.48, 1))
			_num.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
			_num.add_theme_constant_override("outline_size", 3)
			_num.position = Vector2(3, 0)
			_cell.add_child(_num)
		_num.text = str(_n)
		_cell.text = ""
		_cell.visible = true
		_cell.tooltip_text = "%d号 · %s" % [_n, str(_def.get("name", _id))]
		_cell.modulate = Color.WHITE if _id == controlledId else Color(1, 1, 1, 0.55)


## 编号槽点击只接一次：按节点名 SlotN 绑定到名单下标 N-1。
func BindTeamSlots() -> void:
	if teamSlotBar == null:
		return
	var _grid := teamSlotBar.get_node_or_null("Grid") as GridContainer
	if _grid == null:
		return
	for _child in _grid.get_children():
		var _cell := _child as Button
		if _cell == null:
			continue
		var _n := int(str(_cell.name).trim_prefix("Slot"))
		if _n >= 1:
			_cell.pressed.connect(OnTeamSlotPressed.bind(_n - 1))


## 重建立绘：落在 _hero_cell（切换流程已换成目标自己的格子），控制器从该格重接。
func RebuildHero() -> void:
	if heroToken == null:
		return
	DisposeHeroArt()
	BuildHero()
	heroToken.position = HeroPos(heroCell)
	walkLastPos = heroToken.position
	SetupHeroLocomotion()
	if heroStunUntilMinute > 0:
		heroToken.modulate = heroStunTint
	ResortSprites()
	if objectStream != null and is_instance_valid(objectStream) and objectStream.has_method("RebuildOrder"):
		objectStream.RebuildOrder()
	UpdateOcclusion()
	UpdateHeroLabel()
	UpdateMinimap()
	SyncHeroXray()


func DisposeHeroArt() -> void:
	if glowTween != null and glowTween.is_valid():
		glowTween.kill()
	glowTween = null
	glowOn = false
	if xrayTween != null and xrayTween.is_valid():
		xrayTween.kill()
	xrayTween = null
	xrayOn = false
	FreeHeroNode(heroXray)
	FreeHeroNode(poseViewport)
	FreeHeroNode(heroToken)
	heroToken = null
	heroSprite = null
	heroUpper = null
	heroLegL = null
	heroLegR = null
	heroGlowRect = null
	glowMaterial = null
	heroArtHost = null
	heroXray = null
	xrayRing = null
	xrayMaterial = null
	poseViewport = null
	poseRoot = null
	posePairs = []
	heroLayerOrigin = Vector2.ZERO
	heroPoints = PackedVector2Array()
	heroPointsBase = PackedVector2Array()
	heroLocalRect = Rect2()


func FreeHeroNode(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	var _parent := node.get_parent()
	if _parent != null:
		_parent.remove_child(node)
	node.queue_free()


## 有切好的三层立绘就用三层，没有就退回单张。
func HeroRigTextures(spritePath: String) -> Dictionary:
	var _base := spritePath.get_file().get_basename()
	if _base.is_empty():
		return {}
	var _upper := Kernel.Assets.LoadTexture(HERO_RIG_DIR + _base + "upper.webp")
	var _legL := Kernel.Assets.LoadTexture(HERO_RIG_DIR + _base + "LegL.webp")
	var _legR := Kernel.Assets.LoadTexture(HERO_RIG_DIR + _base + "LegR.webp")
	if _upper == null or _legL == null or _legR == null:
		return {}
	return {"upper": _upper, "legL": _legL, "legR": _legR}


func MakeHeroLayer(texture: Texture2D, pos: Vector2, size: Vector2) -> TextureRect:
	var _layer := TextureRect.new()
	_layer.position = pos
	_layer.size = size
	_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.expandMode = TextureRect.EXPAND_IGNORE_SIZE
	_layer.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_layer.pivot_offset = Vector2(size.x * 0.5, size.y)
	_layer.texture = texture
	return _layer


## 三层共用同一块画布尺寸，翻面时各自镜像一次就等于整张图镜像，位置不会错。
func BuildHeroRig(rig: Dictionary, fullTexture: Texture2D) -> TextureRect:
	var _baseSize := Vector2(HERO_SIZE.x - 8, HERO_SIZE.y - 22)
	var _pivot := Vector2(_baseSize.x * 0.5, _baseSize.y)
	var _pos := Vector2(4, 2) + _pivot * (1.0 - HERO_ART_SCALE)
	var _size := _baseSize * HERO_ART_SCALE
	heroLayerOrigin = _pos
	var _upper := MakeHeroLayer(rig["upper"], _pos, _size)
	var _legL := MakeHeroLayer(rig["legL"], _pos, _size)
	var _legR := MakeHeroLayer(rig["legR"], _pos, _size)
	var _hip := HeroHipPoint(_upper, _size)
	_legL.pivot_offset = _hip
	_legR.pivot_offset = _hip
	var _glowHost := Control.new()
	_glowHost.position = _pos
	_glowHost.size = _size
	_glowHost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	heroToken.add_child(_glowHost)
	BuildHeroGlow(_glowHost, fullTexture)
	heroToken.add_child(_legL)
	heroToken.add_child(_legR)
	heroLegL = _legL
	heroLegR = _legR
	heroUpper = _upper
	heroToken.add_child(_upper)
	return _upper


## 髋部支点：立绘在层里的实际绘制矩形中线、纵向 62% 处。
func HeroHipPoint(layer: TextureRect, size: Vector2) -> Vector2:
	var _drawn := FitTexture(size, layer.texture, Vector2.ZERO)
	return _drawn.position + Vector2(_drawn.size.x * 0.5, _drawn.size.y * HERO_HIP_UV_Y)


## 描边层挂在立绘下面当子节点：和立绘同一个 pivot/缩放，光晕始终贴着轮廓走。
func BuildHeroGlow(sprite: Control, texture: Texture2D) -> void:
	if texture == null:
		return
	var _glow := MakeOutlineRect(sprite.size, texture)
	var _material := MakeOutlineMaterial(_glow.size)
	_glow.material = _material
	sprite.add_child(_glow)
	heroGlowRect = _glow
	glowMaterial = _material
	heroArtHost = sprite


## 按宿主控件里立绘的实际绘制矩形外扩一圈做描边控件；光晕和透视描边共用，两条线才会完全重合。
func MakeOutlineRect(hostSize: Vector2, texture: Texture2D) -> TextureRect:
	var _drawn := FitTexture(hostSize, texture, Vector2.ZERO)
	var _margin := HERO_GLOW_MARGIN
	var _glow := TextureRect.new()
	_glow.position = _drawn.position - Vector2(_margin, _margin)
	_glow.size = _drawn.size + Vector2(_margin, _margin) * 2.0
	_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_glow.expandMode = TextureRect.EXPAND_IGNORE_SIZE
	_glow.stretch_mode = TextureRect.STRETCH_SCALE
	_glow.texture = texture
	return _glow


func MakeOutlineMaterial(size: Vector2) -> ShaderMaterial:
	var _material := ShaderMaterial.new()
	_material.shader = HERO_GLOW_SHADER
	_material.set_shader_parameter("strength", 0.0)
	_material.set_shader_parameter("step_uv", Vector2(HERO_GLOW_WIDTH, HERO_GLOW_WIDTH) / size)
	return _material


## 树挡住英雄时不半隐，立绘上的光晕跟着身体一起被树冠盖住，等于什么都看不见。
## 再挂一份同形状的描边到物件层上面：只在"不半隐的遮挡物"盖住英雄时淡入，
## 身体被挡住了，轮廓仍然画在树冠上。
func BuildHeroXray(texture: Texture2D) -> void:
	if texture == null or heroSprite == null:
		return
	var _layer := Control.new()
	_layer.name = "HeroXray"
	_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.size = heroSprite.size
	_layer.z_index = HERO_XRAY_Z
	mapRoot.add_child(_layer)
	var _ring := MakeOutlineRect(heroSprite.size, texture)
	xrayMaterial = MakeOutlineMaterial(_ring.size)
	_ring.material = xrayMaterial
	_ring.visible = false
	_layer.add_child(_ring)
	heroXray = _layer
	xrayRing = _ring
	# 三层立绘有走路摆腿，描边贴图换成实时合成图；单张立绘没有腿，继续用静态贴图。
	if heroLegL != null:
		BuildHeroPose(texture)
	SyncHeroXray()


## 把三层立绘实时合成到一块小 Viewport，光晕和透视描边都改采样它，腿摆动时轮廓跟着动。
## 合成坐标照搬原来"整张贴图外扩一圈"的映射（静态站姿下与旧描边逐像素重合）；
## 三层按脚→上身的顺序叠，和角色本体的绘制顺序一致，髋部接缝不会多出一条线。
func BuildHeroPose(texture: Texture2D) -> void:
	if texture == null or heroGlowRect == null or heroArtHost == null or heroUpper == null:
		return
	var _drawn := FitTexture(heroArtHost.size, texture, Vector2.ZERO)
	if _drawn.size.x <= 0.0 or _drawn.size.y <= 0.0:
		return
	var _ringSize := heroGlowRect.size
	var _stretch := Vector2(_ringSize.x / _drawn.size.x, _ringSize.y / _drawn.size.y)
	var _base := heroArtHost.position + _drawn.position
	poseViewport = SubViewport.new()
	poseViewport.size = Vector2i(ceili(_ringSize.x), ceili(_ringSize.y))
	poseViewport.transparent_bg = true
	poseViewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(poseViewport)
	poseRoot = Control.new()
	poseRoot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	poseRoot.scale = _stretch
	poseRoot.position = -Vector2(_stretch.x * _base.x, _stretch.y * _base.y)
	poseViewport.add_child(poseRoot)
	posePairs = []
	for _raw in [heroLegL, heroLegR, heroUpper]:
		var _src := _raw as TextureRect
		if _src == null:
			continue
		var _copy := TextureRect.new()
		_copy.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_copy.expandMode = _src.expandMode
		_copy.stretch_mode = _src.stretch_mode
		_copy.texture = _src.texture
		_copy.size = _src.size
		_copy.pivot_offset = _src.pivot_offset
		_copy.position = _src.position
		_copy.rotation = _src.rotation
		_copy.scale = _src.scale
		_copy.flip_h = _src.flip_h
		poseRoot.add_child(_copy)
		posePairs.append([_src, _copy])
	var _poseTexture := poseViewport.get_texture()
	heroGlowRect.texture = _poseTexture
	xrayRing.texture = _poseTexture
	# 合成图里已经按每一层自己的镜像画好了，描边层不能再翻一次。
	heroGlowRect.flip_h = false
	xrayRing.flip_h = false


## 透视描边是物件层外的独立控件：每帧把立绘层的位移/缩放/镜像抄过来，两条轮廓严丝合缝。
func SyncHeroXray() -> void:
	if heroXray == null or heroArtHost == null or heroToken == null:
		return
	heroXray.position = heroToken.position + heroArtHost.position
	heroXray.scale = heroArtHost.scale
	heroXray.pivot_offset = heroArtHost.pivot_offset
	if xrayRing != null and heroGlowRect != null:
		xrayRing.flip_h = heroGlowRect.flip_h
	# 合成图里的三层跟着走路姿势走：上身起伏、两条腿绕髋部摆。
	for _raw in posePairs:
		var _pair: Array = _raw
		var _src := _pair[0] as TextureRect
		var _copy := _pair[1] as TextureRect
		if _src == null or _copy == null:
			continue
		_copy.position = _src.position
		_copy.rotation = _src.rotation
		_copy.scale = _src.scale
		_copy.pivot_offset = _src.pivot_offset
		_copy.flip_h = _src.flip_h


## 英雄身上取一批不透明采样点（棋子局部坐标）：遮挡判定拿它们去对立绘逐点查 alpha。
func BuildHeroPoints(sprite: TextureRect, texture: Texture2D) -> void:
	heroPoints = PackedVector2Array()
	var _drawn := FitTexture(sprite.size, texture, Vector2.ZERO)
	var _pivot := sprite.pivot_offset
	var _artScale := sprite.scale
	var _cols := 7
	var _rows := 9
	for _gy in range(_rows):
		for _gx in range(_cols):
			var _local := _drawn.position + Vector2(
				(float(_gx) + 0.5) / float(_cols), (float(_gy) + 0.5) / float(_rows)) * _drawn.size
			if texture != null and AlphaAt(texture, _drawn, _local) <= 0.35:
				continue
			heroPoints.append(sprite.position + _pivot + (_local - _pivot) * _artScale)
	if heroPoints.is_empty():
		heroPoints.append(sprite.position + _pivot)
	heroLocalRect = WORLD_LOGIC.PointsBounds(heroPoints)


## 走路朝向：等距地图上 +x 往屏幕右、+y 往屏幕左；两个方向抵消时 WorldLogic.FacingDir 返 0，保持原朝向。
func SetHeroFacing(direction: int) -> void:
	if heroSprite == null or direction == 0 or direction == heroFacing:
		return
	heroFacing = direction
	ApplyHeroFlip()
	RefreshHeroPoints()
	UpdateOcclusion()


## 三层立绘各自镜像：三块画布一样大，合起来就是整张图翻面。
func ApplyHeroFlip() -> void:
	var _flipped := heroFacing > 0
	if heroSprite != null:
		heroSprite.flip_h = _flipped
	if heroLegL != null:
		heroLegL.flip_h = _flipped
	if heroLegR != null:
		heroLegR.flip_h = _flipped
	if heroGlowRect != null:
		# 有实时合成图时，镜像已经画进合成图里了，描边再翻一次会翻反。
		heroGlowRect.flip_h = _flipped if poseViewport == null else false


## 立绘原始朝左，朝右时水平镜像；遮挡采样点跟着镜像，否则挡树判定会对不上像素。
func RefreshHeroPoints() -> void:
	if heroPointsBase.is_empty():
		return
	if heroFacing <= 0:
		heroPoints = heroPointsBase.duplicate()
	else:
		var _centerX := heroSprite.position.x + heroSprite.size.x * 0.5
		heroPoints = PackedVector2Array()
		for _point in heroPointsBase:
			heroPoints.append(Vector2(2.0 * _centerX - _point.x, _point.y))
	heroLocalRect = WORLD_LOGIC.PointsBounds(heroPoints)


## 会封格的物件：道具看 block（牌坊是门洞，不算）；山/石/城镇/矿洞一律算。
## 标记障碍与后来“路格放行后的实体封回”共用这一条，免得两处判据走偏。
func BlocksCell(obj: Dictionary) -> bool:
	var _objectType := str(obj.get("type", ""))
	if _objectType == "prop":
		# 牌坊这类"门"默认整件不封；但编辑器里手画过红格时，按红格封（门洞格仍由门前放行保留）。
		if ADVENTURE_MODEL_DEFINE.GATE_PASSABLE_PROPS.has(str(obj.get("variant", ""))) \
				and ManualBlocked(obj).is_empty():
			return false
		return bool(obj.get("block", false))
	# 资源点/宝箱默认不封路；编辑器里手画过障碍才按手画格封。
	if _objectType == "resource" or _objectType == "chest":
		return not ManualBlocked(obj).is_empty()
	return _objectType == "mountain" or _objectType == "rock" or _objectType == "town" or _objectType == "mine"


func HasManualShape(obj: Dictionary) -> bool:
	if interactShapes.is_empty():
		return false
	var _shape := INTERACT_SHAPES.ShapeOf(interactShapes, INTERACT_SHAPES.KeyOf(obj))
	return INTERACT_SHAPES.HasBlocked(_shape)


func ManualBlocked(obj: Dictionary) -> Array:
	if interactShapes.is_empty():
		return []
	var _key := INTERACT_SHAPES.KeyOf(obj)
	if not INTERACT_SHAPES.HasShape(interactShapes, _key):
		return []
	return INTERACT_SHAPES.BlockedOf(INTERACT_SHAPES.ShapeOf(interactShapes, _key))


## NPC 角色单位：和玩家/队友同一套 ClickControl + MediumGround + WorldLogic 寻路；
## AI 只负责挑目标格，位移/逐格/像素插值全交给控制器。地图物件层不再画 NPC。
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
		_token.position = HeroPos(_cell)
		objectsLayer.add_child(_token)
		var _model := LOCOMOTION_MODEL.FromUnit({})
		var _walk: Dictionary = _model["byMode"]["ground"]["tiers"]["walk"]
		_walk["speed"] = (heroSpeedPx if heroSpeedPx > 0.0 else HERO_SPEED_PX) \
			* NPC_WALK_SPEED_SCALE
		var _control = CLICK_CONTROL.new()
		_control.setup(_model, {"ground": npcGround}, _cell,
			func(c: Vector2i) -> Vector2: return HeroPos(c),
			_token.position,
			func(p: Vector2) -> Vector2i:
				var _feet := p + Vector2(HERO_SIZE.x * 0.5, HERO_SIZE.y - 6.0)
				return WORLD_LOGIC.CellAt(_feet, mapW, mapH, TILE))
		npcUnits[str(_obj.get("id", ""))] = {
			"obj": _obj, "token": _token, "sprite": _token.get_meta("sprite", null),
			"control": _control, "cell": _cell, "home": _cell, "facing": -1,
			"timer": npcRng.randf_range(0.6, 3.2), "walking": false,
		}


func BuildNpcToken(row: Dictionary) -> Control:
	var _token := Control.new()
	_token.size = HERO_SIZE
	_token.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var _shadow := TextureRect.new()
	_shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shadow.expandMode = TextureRect.EXPAND_IGNORE_SIZE
	_shadow.stretch_mode = TextureRect.STRETCH_SCALE
	_shadow.texture = SoftShadowTexture()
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
	var _sprite := MakeHeroLayer(_texture, Vector2(4, 2),
		Vector2(HERO_SIZE.x - 8, HERO_SIZE.y - 22))
	_sprite.pivot_offset = Vector2(_sprite.size.x * 0.5, _sprite.size.y)
	_sprite.scale = Vector2(HERO_ART_SCALE, HERO_ART_SCALE)
	_token.add_child(_sprite)
	_token.set_meta("sprite", _sprite)
	return _token


## 每帧：控制器先走，token 跟像素位置；跨格才改仓库格（交互靠它）。
## 空闲且计时到 → AI 在出生格 3 格内挑一格，走玩家同一条 WorldLogic 寻路。
func TickNpcUnits(delta: float) -> void:
	if not loaded or npcUnits.is_empty():
		return
	if UIMgr.IsLive() and UIMgr.Instance.IsModalBlocking():
		return
	for _key in npcUnits.keys():
		var _unit: Dictionary = npcUnits[_key]
		var _control = _unit["control"]
		var _token := _unit["token"] as Control
		if _control == null or _token == null or not is_instance_valid(_token):
			continue
		_control.tick(delta)
		_token.position = _control.position()
		var _moving: bool = _control.IsMoving()
		if _moving:
			var _seg: Dictionary = _control.SegmentCells()
			if not _seg.is_empty():
				SetNpcFacing(_unit, WORLD_LOGIC.FacingDir(_seg["from"], _seg["to"]))
		elif bool(_unit.get("walking", false)):
			_unit["walking"] = false
			_unit["timer"] = npcRng.randf_range(1.2, 3.8)
		_unit["walking"] = _moving
		var _cell: Vector2i = _control.CurrentCell()
		if _cell != _unit["cell"]:
			var _oldCell: Vector2i = _unit["cell"]
			# 只推进逻辑格；推不动（压到建筑/别的 NPC）就中止这条路回原格，
			# 绝不能把 old_cell 上的建筑当成 NPC 搬走。
			if not objectStore.MoveNpc(_unit["obj"], _oldCell, _cell):
				var _backPos := HeroPos(_oldCell)
				_control.abort()
				_control.adopt(_backPos, _oldCell)
				_token.position = _backPos
				_unit["timer"] = npcRng.randf_range(1.0, 2.2)
				_unit["walking"] = false
				continue
			_unit["cell"] = _cell
			# 不为 NPC 每步整层重排 z：物件件的层序缓存和视图全排序交替写会把
			# 建筑/树的层序反复顶回旧值，看起来像建筑在飘/闪。NPC token 的下沿 z
			# 留到下一次正常 _resort_sprites（英雄换格等）一起校准。
		if _moving:
			continue
		_unit["timer"] = float(_unit["timer"]) - delta
		if float(_unit["timer"]) > 0.0:
			continue
		var _target := NpcPickTarget(_unit)
		if _target.x < 0:
			_unit["timer"] = npcRng.randf_range(1.2, 2.6)
			continue
		var _path: Array = FindPath(_unit["cell"], _target)
		if _path.size() < 2:
			_unit["timer"] = npcRng.randf_range(1.2, 2.6)
			continue
		# 网格只认地形/已有障碍；路径别穿别的建筑/NPC（建筑占地没进网格的补丁口）。
		var _blocked := false
		for _rawCell in _path:
			var _step: Vector2i = _rawCell
			if _step != _unit["cell"] and objectStore.has(_step):
				_blocked = true
				break
		if _blocked:
			_unit["timer"] = npcRng.randf_range(1.2, 2.6)
			continue
		_control.RequestMove(_path, _token.position)
		_unit["timer"] = 0.0


func NpcPickTarget(unit: Dictionary) -> Vector2i:
	var _home: Vector2i = unit["home"]
	for _attempt in range(16):
		var _offset := Vector2i(npcRng.randi_range(-3, 3),
			npcRng.randi_range(-3, 3))
		if _offset == Vector2i.ZERO:
			continue
		var _cell := _home + _offset
		if _cell == heroCell or not WORLD_LOGIC.InBounds(_cell, mapW, mapH):
			continue
		if grid.is_point_solid(_cell) or objectStore.has(_cell):
			continue
		return _cell
	return Vector2i(-1, -1)


func SetNpcFacing(unit: Dictionary, direction: int) -> void:
	if direction == 0 or direction == int(unit.get("facing", -1)):
		return
	unit["facing"] = direction
	var _sprite := unit.get("sprite") as TextureRect
	if _sprite != null:
		_sprite.flip_h = direction > 0


## 物件仓库接线：增删改只认这三条信号，谁也不用逐帧轮询。
func ConnectObjectStore() -> void:
	if objectStore == null:
		return
	objectStore.ObjectAdded.connect(OnStoreObjectAdded)
	objectStore.ObjectAdded.connect(objectStream.OnObjectAdded)
	objectStore.ObjectRemoved.connect(OnStoreObjectRemoved)
	objectStore.ObjectRemoved.connect(objectStream.OnObjectRemoved)
	objectStore.ObjectMoved.connect(OnStoreObjectMoved)
	objectStore.FootprintChanged.connect(OnStoreFootprintChanged)


func OnStoreObjectAdded(obj: Dictionary, _cell: Vector2i) -> void:
	if interaction != null:
		interaction.refresh()
	# NPC 散步每走一格都会增删；鸟落点只关心会挡路的物件，不为 NPC 重刷。
	if is_instance_valid(birdLayer) and str(obj.get("type", "")) != "npc":
		birdLayer.RefreshMonsters()


## NPC 挪格走轻量路径：交互只平移这件的格表，物件件摘/挂一次 token；
## 不重建交互整表、不取消玩家寻路、不刷鸟落点。
func OnStoreObjectMoved(obj: Dictionary, oldCell: Vector2i, newCell: Vector2i) -> void:
	if interaction != null:
		interaction.MoveObject(obj, oldCell, newCell)
	# NPC 的 token 是角色 token，由 _tick_npc_units 自己挪，物件层不再管。
	if str(obj.get("type", "")) != "npc" and is_instance_valid(objectStream):
		objectStream.OnObjectMoved(obj, oldCell, newCell)


func OnStoreObjectRemoved(obj: Dictionary, cell: Vector2i, footprint: Array) -> void:
	var _isNpc := str(obj.get("type", "")) == "npc"
	if footprint.is_empty():
		if WORLD_LOGIC.InBounds(cell, mapW, mapH):
			grid.set_point_solid(cell, false)
	else:
		for _rawOff in footprint:
			var _blocked := cell + (_rawOff as Vector2i)
			if WORLD_LOGIC.InBounds(_blocked, mapW, mapH):
				grid.set_point_solid(_blocked, false)
	# NPC 挪格不是玩家路线变化，别把正在走的寻路取消掉。
	if not _isNpc:
		CancelPathJob()
	if interaction != null:
		interaction.refresh()
	if is_instance_valid(birdLayer) and not _isNpc:
		birdLayer.RefreshMonsters()


## 占地回填后封格：路面只封锚点，塔基/矿洞整块保封，与装载期那两遍规则同口径。
func OnStoreFootprintChanged(cell: Vector2i, offsets: Array) -> void:
	var _obj: Dictionary = objectStore.at(cell)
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
			if not WORLD_LOGIC.InBounds(_blocked, mapW, mapH):
				continue
			if not _tower and not _mine and _off != Vector2i.ZERO and IsRoadCell(_blocked):
				continue
			grid.set_point_solid(_blocked, true)
	ReleaseInteractPassages()
	CancelPathJob()
	if interaction != null:
		interaction.refresh()


func IsRoadCell(cell: Vector2i) -> bool:
	var _terrain := WORLD_LOGIC.TerrainAt(map, cell)
	return _terrain >= ADVENTURE_MODEL_DEFINE.ROAD and _terrain <= ADVENTURE_MODEL_DEFINE.BRIDGE


## 场景内的刷/拆就这两条：场景管理器只调它们，其余由仓库信号驱动。
func SpawnObject(kind: StringName, cell: Vector2i, data: Dictionary = {}) -> bool:
	if cell == heroCell:
		return false
	# 红格（障碍）里什么都不刷；蓝格（可走圈）里只挡会封路的物件，花草/资源这类不挡路的可以留。
	var _blocks := BlocksKind(kind, data)
	if CellInInteractArea(cell, _blocks):
		return false
	return spawner.spawn(kind, cell, data) if spawner != null else false


func BlocksKind(kind: StringName, data: Dictionary) -> bool:
	if kind == &"monster" or kind == &"resource" or kind == &"chest":
		return false
	if kind == &"prop":
		return bool(data.get("block", false))
	return true


## 这一格是否落在任意物件画的格子里。include_passage=false 只看红格（本体），
## true 连蓝格（可走圈）一起看：会封路的物件不能刷进可走圈。
func CellInInteractArea(cell: Vector2i, includePassage: bool) -> bool:
	if interactShapes.is_empty() or objectStore == null:
		return false
	for _raw in objectStore.all():
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		var _shape := INTERACT_SHAPES.ShapeOf(interactShapes, INTERACT_SHAPES.KeyOf(_obj))
		if _shape.is_empty():
			continue
		var _anchor := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		if _anchor.x < 0:
			continue
		for _rawOff in INTERACT_SHAPES.BlockedOf(_shape):
			if _anchor + (_rawOff as Vector2i) == cell:
				return true
		if not includePassage:
			continue
		for _rawOff in INTERACT_SHAPES.PassageOf(_shape):
			if _anchor + (_rawOff as Vector2i) == cell:
				return true
	return false


func DespawnObject(cell: Vector2i) -> bool:
	return spawner.despawn(cell) if spawner != null else false


func BuildGridStaged() -> void:
	grid = AStarGrid2D.new()
	grid.region = Rect2i(0, 0, mapW, mapH)
	grid.cellSize = Vector2(1, 1)
	grid.diagonalMode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.update()
	var _objects: Array = map.get("objects", [])
	var _total := mapH + _objects.size()
	var _done := 0
	# 先按四连通块分出“成片的水”；一两格的小水洼是浅水，不封。
	# 512² 上整块 BFS 要 0.3s，这里按时间片跨帧推进，扫完才进按行循环。
	var _waterScan := WORLD_LOGIC.DeepWaterScanBegin(map, mapW, mapH, SHALLOW_WATER_MAX_CELLS)
	while not WORLD_LOGIC.DeepWaterScanStep(_waterScan, LOAD_SLICE_US):
		SetLoading(0.95, "分析水面 %d/%d 行" % [
			mini(int(_waterScan.get("y", 0)) + 1, mapH), mapH])
		await get_tree().process_frame
	var _deepWater: Dictionary = WORLD_LOGIC.DeepWaterScanResult(_waterScan)
	var _deadline := Time.get_ticks_usec() + LOAD_SLICE_US
	for _y in range(mapH):
		for _x in range(mapW):
			var _terrainId := WORLD_LOGIC.TerrainAt(map, Vector2i(_x, _y))
			# 水面不可走；岩地只是地表纹理，山石由物件挡，山脚可以走。
			if _terrainId == ADVENTURE_MODEL_DEFINE.WATER and _deepWater.has(Vector2i(_x, _y)):
				grid.set_point_solid(Vector2i(_x, _y), true)
			elif _terrainId == ADVENTURE_MODEL_DEFINE.FOREST:
				grid.set_point_weight_scale(Vector2i(_x, _y), 2.0)
		_done += 1
		if Time.get_ticks_usec() >= _deadline:
			SetLoading(0.95 + 0.03 * float(_done) / float(maxi(_total, 1)),
				"建立寻路网格 %d/%d" % [_y + 1, mapH])
			await get_tree().process_frame
			_deadline = Time.get_ticks_usec() + LOAD_SLICE_US
	for _raw in _objects:
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		if not BlocksCell(_obj):
			continue
		var _cell := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		if _cell.x >= 0 and _cell.y >= 0 and _cell.x < mapW and _cell.y < mapH:
			if gridFootprints.has(_cell):
				for _rawOff in gridFootprints[_cell]:
					var _off: Vector2i = _rawOff
					var _blocked := _cell + _off
					if WORLD_LOGIC.InBounds(_blocked, mapW, mapH):
						grid.set_point_solid(_blocked, true)
			else:
				grid.set_point_solid(_cell, true)
		_done += 1
		if Time.get_ticks_usec() >= _deadline:
			SetLoading(0.95 + 0.03 * float(_done) / float(maxi(_total, 1)),
				"标记障碍 %d/%d" % [_done - mapH, _objects.size()])
			await get_tree().process_frame
			_deadline = Time.get_ticks_usec() + LOAD_SLICE_US
	# 路格兜底放行：物件 footprint 按立绘占地整块封，山体/建筑压到路上时会连带把画面
	# 明明没有遮挡的路格判红。物件标完之后统一把全图路格（ROAD..BRIDGE：土路/砖石路/
	# 石阶/石板地/石桥）放回可走；路只认自己的地形，footprint 不参与封路。规则就这一条，
	# 不认 seed、不认尺寸、不认单张图；路地形与深水互斥，不会把水放走。
	var _tiles: Array = map.get("tiles", [])
	for _y in range(mapH):
		var _row: Array = _tiles[_y] if _y < _tiles.size() else []
		var _rowW := mini(mapW, _row.size())
		for _x in range(_rowW):
			var _roadTerrain := int(_row[_x])
			if _roadTerrain >= ADVENTURE_MODEL_DEFINE.ROAD and _roadTerrain <= ADVENTURE_MODEL_DEFINE.BRIDGE:
				grid.set_point_solid(Vector2i(_x, _y), false)
		if Time.get_ticks_usec() >= _deadline:
			SetLoading(0.98, "放行道路 %d/%d 行" % [_y + 1, mapH])
			await get_tree().process_frame
			_deadline = Time.get_ticks_usec() + LOAD_SLICE_US
	# 放行只解 footprint 的连带：路格上真的有实体（物件锚点、城门塔基两格）仍按原规则封死，
	# 否则矿洞/建筑/塔基一旦压着路地形就会被当成路走进去。锚点只看“自己格被不被占”，
	# 不再看 footprint 扩出去的那些格——那些才是这次要放开的路面。
	for _raw in _objects:
		if not (_raw is Dictionary):
			continue
		var _solidObj: Dictionary = _raw
		if not BlocksCell(_solidObj):
			continue
		var _solidCell := Vector2i(int(_solidObj.get("x", -1)), int(_solidObj.get("y", -1)))
		if not WORLD_LOGIC.InBounds(_solidCell, mapW, mapH):
			continue
		var _offsets: Array = gridFootprints.get(_solidCell, [])
		var _tower := (str(_solidObj.get("type", "")) == "prop"
			and str(_solidObj.get("variant", "")) == "watchtower")
		# 矿洞本体是实心障碍：整块 footprint 都保封，哪怕有一格盖在路地形上；
		# 否则路面放行会从矿洞山体里开出一条可走缝。
		var _mine := str(_solidObj.get("type", "")) == "mine"
		# 房子/城镇主楼同理：立绘下半盖到的格是屋里地面，压着路也还是在屋里；
		# 放行就等于把屋里地板开成路（用户 11-04 看到的"人站在屋里"就是这条放出来的）。
		var _building := str(_solidObj.get("type", "")) == "town" \
			or (str(_solidObj.get("type", "")) == "prop"
				and ADVENTURE_MODEL_DEFINE.BUILDING_PROPS.has(str(_solidObj.get("variant", ""))))
		# 手画过占地的物件：每一格都是用户点的障碍，压着路也不放行。
		var _manual := HasManualShape(_solidObj)
		if _offsets.is_empty():
			grid.set_point_solid(_solidCell, true)
			continue
		for _rawOff in _offsets:
			var _keepOff: Vector2i = _rawOff
			# 塔基/矿洞/房子/手画占地整块保封；其他 footprint（树/山/石）只保锚点，外扩格归还给路。
			if not _tower and not _mine and not _building and not _manual and _keepOff != Vector2i.ZERO:
				continue
			var _keepCell := _solidCell + _keepOff
			if WORLD_LOGIC.InBounds(_keepCell, mapW, mapH):
				grid.set_point_solid(_keepCell, true)
	# 编辑器画出的可行走区（通道）最后统一放行：山/石是背景立绘，不吃掉可走区；
	# 建筑/矿洞这类结构的障碍仍然优先（红格不能被别人的蓝格开洞），水/熔岩不放行。
	ReleaseInteractPassages()
	# 城门不能被隔壁压死：牌坊那格、瞭望塔的锚点格与门缝格，就算被别的建筑占地盖到，
	# 也照常放行——占地只封实体，不许把出村的路封了（用户 11-04：门被堵住、出不了村）。
	for _rawGate in _objects:
		if not (_rawGate is Dictionary):
			continue
		var _gateObj: Dictionary = _rawGate
		if str(_gateObj.get("type", "")) != "prop":
			continue
		var _gateVariant := str(_gateObj.get("variant", ""))
		var _isTowerGate := _gateVariant == "watchtower"
		if not _isTowerGate and not ADVENTURE_MODEL_DEFINE.GATE_PASSABLE_PROPS.has(_gateVariant):
			continue
		var _gateCell := Vector2i(int(_gateObj.get("x", -1)), int(_gateObj.get("y", -1)))
		# 编辑器里手画过门的物件：只按数据里标成可走的门格放行（锚点/塔门缝），
		# 不整圈开洞，但门本身也不许被隔壁建筑的障碍压死。
		if HasManualShape(_gateObj):
			var _gateShape := INTERACT_SHAPES.ShapeOf(interactShapes, INTERACT_SHAPES.KeyOf(_gateObj))
			var _gatePassage: Array = INTERACT_SHAPES.PassageOf(_gateShape)
			if _gatePassage.has(Vector2i.ZERO) and WORLD_LOGIC.InBounds(_gateCell, mapW, mapH):
				grid.set_point_solid(_gateCell, false)
			if _isTowerGate and _gatePassage.has(ADVENTURE_MODEL_DEFINE.WATCHTOWER_PASSAGE):
				var _towerDoor := _gateCell + ADVENTURE_MODEL_DEFINE.WATCHTOWER_PASSAGE
				if WORLD_LOGIC.InBounds(_towerDoor, mapW, mapH):
					grid.set_point_solid(_towerDoor, false)
			continue
		if WORLD_LOGIC.InBounds(_gateCell, mapW, mapH):
			grid.set_point_solid(_gateCell, false)
		if _isTowerGate:
			var _passageCell := _gateCell + ADVENTURE_MODEL_DEFINE.WATCHTOWER_PASSAGE
			if WORLD_LOGIC.InBounds(_passageCell, mapW, mapH):
				grid.set_point_solid(_passageCell, false)
	# 瞭望塔门缝：塔基按立绘墙身采（渲染件那边已把锚点格与门缝格留着不封），
	# 格子网里没有“门洞格”，只能把“锚点 ↔ 锚点+门缝偏移”记成一条可通行的边。
	gatePairs = WORLD_LOGIC.GatePassages(_objects, grid, mapW, mapH,
		ADVENTURE_MODEL_DEFINE.WATCHTOWER_PASSAGE)
	# 灾件可走性绑定：_gate_pairs 是整组重赋值，必须赋完再绑（10.2 搬家时序）。
	disasterLayer.BindWalkability(grid, gatePairs)
	# 新图/新网格：进行中的点击寻路任务作废。
	CancelPathJob()


## 把编辑器画的两份数据落进寻路网格：红格保封，蓝格放行，水/熔岩不放行。
## 生成期已经保证"红不压蓝、蓝不压红"，所以正常情况下不会互相冲突；
## 旧图若还留着重叠，红格优先（重新生成一张图即可）。
func ReleaseInteractPassages() -> void:
	if interactShapes.is_empty() or objectStore == null:
		return
	var _blocked: Dictionary = {}
	for _raw in objectStore.all():
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		if not BlocksCell(_obj):
			continue
		var _anchor := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		if _anchor.x < 0:
			continue
		var _type := str(_obj.get("type", ""))
		var _shape := INTERACT_SHAPES.ShapeOf(interactShapes, INTERACT_SHAPES.KeyOf(_obj))
		if _shape.is_empty() and (_type == "mountain" or _type == "rock"):
			continue
		var _offsets: Array = gridFootprints.get(_anchor, []) if not _shape.is_empty() else []
		if _offsets.is_empty():
			_offsets = [Vector2i.ZERO]
		for _rawOff in _offsets:
			var _cell: Vector2i = _anchor + (_rawOff as Vector2i)
			if WORLD_LOGIC.InBounds(_cell, mapW, mapH):
				_blocked[_cell] = true
	for _raw in objectStore.all():
		if not (_raw is Dictionary):
			continue
		var _obj: Dictionary = _raw
		var _shape := INTERACT_SHAPES.ShapeOf(interactShapes, INTERACT_SHAPES.KeyOf(_obj))
		if not INTERACT_SHAPES.HasPassage(_shape):
			continue
		var _anchor := Vector2i(int(_obj.get("x", -1)), int(_obj.get("y", -1)))
		if _anchor.x < 0:
			continue
		# 通道 + 交互点/点击点：门点必须站得住。
		var _walkOffsets: Array = INTERACT_SHAPES.PassageOf(_shape)
		for _rawPoint in [INTERACT_SHAPES.PointOf(_shape), INTERACT_SHAPES.ClickPointOf(_shape)]:
			if _rawPoint is Vector2:
				var _pointCell: Vector2i = INTERACT_SHAPES.PointCell(_rawPoint)
				if not _walkOffsets.has(_pointCell):
					_walkOffsets.append(_pointCell)
		for _rawOff in _walkOffsets:
			var _cell: Vector2i = _anchor + (_rawOff as Vector2i)
			if not WORLD_LOGIC.InBounds(_cell, mapW, mapH):
				continue
			if _blocked.has(_cell):
				continue
			var _terrain := WORLD_LOGIC.TerrainAt(map, _cell)
			if _terrain == ADVENTURE_MODEL_DEFINE.WATER or _terrain == ADVENTURE_MODEL_DEFINE.LAVA:
				continue
			grid.set_point_solid(_cell, false)


## 八方向 A*，每步 1 格（林地 2 格代价）；边规则跟范围 BFS 用同一个 WorldLogic.CanStep。
## 外部探针（tests/world）按原名调用，所以这里留一层转发。
## 正常点击不走这里，走 window_search；这里只给 A 范围模式和旧探针用。
func FindPath(from: Vector2i, to: Vector2i) -> Array:
	return WORLD_LOGIC.FindPath(from, to, grid, gatePairs, map, mapW, mapH, TILE)


## 外部探针（tests/world）按原名调用：转发给迷雾件（脚印轮廓规则随件走）。
func RockFootprint(variant: String) -> Array:
	return fogLayer.RockFootprint(variant)


## 统一层序：立绘按“下沿中心”的 Y、鱼跳按水线 Y 升序，Y 相同按 X 降序，发连续 z
## （1 留给范围层，避开 Godot z_index 上限）。鱼用水线而不是空中鱼身，跳起来才不会来回钻树。
## 结果：越靠下（屏幕 Y 越大）越在后画、盖住上面的；同一水平线 X 越小越在后画、盖住右侧（负值盖正值）。
## Objects 子节点的拍平口径（2026-11-11 分组后）：经物件件 order_children() 拿"组内 token +
## 直挂零散"的完整表；物件件没起（早期重排）时退回直挂子节点。天气/鸟件注入的也是它。
func ObjectChildrenFlat() -> Array:
	if objectStream != null and is_instance_valid(objectStream):
		return objectStream.OrderChildren()
	return objectsLayer.get_children() if objectsLayer != null else []


func ResortSprites() -> void:
	var _entries: Array = []
	for _child in ObjectChildrenFlat():
		if _child is Control:
			var _token := _child as Control
			_entries.append({
				"node": _token,
				"y": _token.position.y + _token.size.y,
				"x": _token.position.x + _token.size.x * 0.5,
			})
		elif _child is Node2D and _child.has_meta("fishFx"):
			var _fx := _child as Node2D
			_entries.append({
				"node": _fx,
				"y": _fx.position.y,
				"x": _fx.position.x,
			})
	_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var _ay := float(a["y"])
		var _by := float(b["y"])
		if not is_equal_approx(_ay, _by):
			return _ay < _by
		return float(a["x"]) > float(b["x"])
	)
	for _i in range(_entries.size()):
		(_entries[_i]["node"] as CanvasItem).z_index = mini(_i + 2, 4096)
	UpdateOcclusion()


## 画在英雄之后（z 更大）且立绘真的盖住英雄身上那些采样点 -> 该立绘半隐，英雄描边亮起。
func UpdateOcclusion() -> void:
	if heroToken == null or heroPoints.is_empty():
		return
	var _heroZ := heroToken.z_index
	var _heroRect := Rect2(heroToken.position + heroLocalRect.position, heroLocalRect.size)
	var _fresh: Dictionary = {}
	var _opaqueCovered := false
	for _child in ObjectChildrenFlat():
		if _child == heroToken or not (_child is Control):
			continue
		var _token := _child as Control
		if _token.has_meta("tornado"):
			continue
		if not _token.visible or _token.z_index <= _heroZ:
			continue
		if not _token.has_meta("tex"):
			continue
		var _texture: Texture2D = _token.get_meta("tex")
		if _texture == null:
			continue
		var _drawn: Rect2 = _token.get_meta("drawnRect")
		if not Rect2(_token.position + _drawn.position, _drawn.size).intersects(_heroRect):
			continue
		if TokenCoversHero(_token, _texture, _drawn):
			_fresh[_token] = true
			if TokenOccludeAlpha(_token) >= 0.99:
				_opaqueCovered = true
	for _raw in occluders.keys():
		var _old := _raw as Control
		if not _fresh.has(_old) and is_instance_valid(_old):
			SetTokenOccluded(_old, false)
	for _raw in _fresh.keys():
		SetTokenOccluded(_raw as Control, true)
	occluders = _fresh
	SetHeroGlow(not _fresh.is_empty())
	SetHeroXray(_opaqueCovered)


func TokenCoversHero(token: Control, texture: Texture2D, drawn: Rect2) -> bool:
	var _covered := 0
	for _point in heroPoints:
		if AlphaAt(texture, drawn, heroToken.position + _point - token.position) > 0.35:
			_covered += 1
			if _covered >= 3:
				return true
	return false


## 树不参与半隐：挡住角色时保持原色，靠角色描边提示位置。
## 之前树被压到 0.40 alpha，走近时看起来像树凭空消失（用户 11-05 复报）。
## 山体（大山/小丘）、碎石、矿洞同样不半隐——它们是地形件，压透明度看起来像山塌了；
## 改成让角色描边压在它们上面透出来（用户 11-05 定案）。
func TokenOccludeAlpha(token: Control) -> float:
	var _poolKey := str(token.get_meta("poolKey", ""))
	if _poolKey.begins_with("tree:") or _poolKey.begins_with("prop:tree_"):
		return 1.0
	if _poolKey.begins_with("mountain:") or _poolKey.begins_with("rock:") \
			or _poolKey.begins_with("mine"):
		return 1.0
	return OCCLUDE_ALPHA


func SetTokenOccluded(token: Control, occluded: bool) -> void:
	token.set_meta("occAlpha", TokenOccludeAlpha(token) if occluded else 1.0)
	ApplyTokenAlpha(token)


## 迷雾淡入和遮挡半隐各占一个系数，相乘后写进 modulate，互不覆盖。
func ApplyTokenAlpha(token: Control) -> void:
	token.modulate.a = float(token.get_meta("fadeAlpha", 1.0)) * float(token.get_meta("occAlpha", 1.0))


func SetTokenFade(token: Control, value: float) -> void:
	token.set_meta("fadeAlpha", value)
	ApplyTokenAlpha(token)


func SetHeroGlow(on: bool) -> void:
	if glowMaterial == null or on == glowOn:
		return
	glowOn = on
	if glowTween != null and glowTween.is_valid():
		glowTween.kill()
	var _current := float(glowMaterial.get_shader_parameter("strength"))
	var _target := 1.0 if on else 0.0
	glowTween = create_tween()
	glowTween.tween_method(
		func(value: float) -> void: glowMaterial.set_shader_parameter("strength", value),
		_current, _target, 0.18
	)


## 透视描边只对不半隐的遮挡物（树 / 山石 / 矿洞）亮：会半隐的建筑本来就透出角色，不必再压一圈线。
func SetHeroXray(on: bool) -> void:
	if xrayRing == null or xrayMaterial == null or on == xrayOn:
		return
	xrayOn = on
	if xrayTween != null and xrayTween.is_valid():
		xrayTween.kill()
	var _current := float(xrayMaterial.get_shader_parameter("strength"))
	if on:
		xrayRing.show()
	xrayTween = create_tween()
	xrayTween.tween_method(
		func(value: float) -> void: xrayMaterial.set_shader_parameter("strength", value),
		_current, 1.0 if on else 0.0, 0.18
	)
	if not on:
		xrayTween.tween_callback(xrayRing.hide)


## STRETCH_KEEP_ASPECT_CENTERED 下纹理实际落在控件里的矩形（含外层 offset）。
## 外部探针（tests/world_npc_size_probe）按原名调用，所以这里留一层转发。
func FitTexture(controlSize: Vector2, texture: Texture2D, offset: Vector2) -> Rect2:
	return WORLD_LOGIC.FitTexture(controlSize, texture, offset)


## 只留 96×96 的缩略图当 alpha 遮罩：判定遮挡够用，也不把整张大图常驻内存。
func AlphaImage(texture: Texture2D) -> Image:
	var _key := texture.get_instance_id()
	if alphaImages.has(_key):
		return alphaImages[_key]
	var _source := texture.get_image()
	var _image: Image = null
	if _source != null and not _source.is_empty():
		_image = _source.duplicate()
		if _image.is_compressed():
			_image.decompress()
		_image.resize(ALPHA_GRID, ALPHA_GRID, Image.INTERPOLATE_BILINEAR)
	alphaImages[_key] = _image
	return _image


func AlphaAt(texture: Texture2D, drawn: Rect2, local: Vector2) -> float:
	if texture == null or drawn.size.x <= 0.0 or drawn.size.y <= 0.0:
		return 1.0
	if not drawn.has_point(local):
		return 0.0
	var _image := AlphaImage(texture)
	if _image == null or _image.is_empty():
		return 1.0
	var _uv := (local - drawn.position) / drawn.size
	var _px := clampi(int(_uv.x * float(_image.get_width())), 0, _image.get_width() - 1)
	var _py := clampi(int(_uv.y * float(_image.get_height())), 0, _image.get_height() - 1)
	return _image.get_pixel(_px, _py).a


func OnMapInput(event: InputEvent) -> void:
	if not loaded:
		return
	if event is InputEventMouseButton:
		var _wheel := event as InputEventMouseButton
		if _wheel.pressed and (_wheel.button_index == MOUSE_BUTTON_WHEEL_UP
				or _wheel.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			ZoomCamera(1 if _wheel.button_index == MOUSE_BUTTON_WHEEL_UP else -1)
			return
	# 直走 + 触屏（或调试版）：整个平面都是摇杆区，按下就出，拖动给方向。
	if FloatingStickEnabled() and HandleFloatingStickInput(event):
		return
	if event is InputEventMouseMotion:
		var _cell := CellAt()
		if _cell != hoverCell:
			hoverCell = _cell
			ShowCellInfo(_cell)
		return
	if event is InputEventMouseButton:
		var _button := event as InputEventMouseButton
		if not _button.pressed:
			return
		if _button.button_index == MOUSE_BUTTON_LEFT:
			# 雷击定身期间点地无效；鼠标悬停照常看格信息。
			if heroStunUntilMinute > 0:
				var _remain := maxi(1, heroStunUntilMinute - ClockGameMinute())
				SetHint("雷击定身中 · 剩余 %d 游戏分钟" % _remain)
				print("CLICK_IGNORED_STUN remain=%d now=%d until=%d" % [
					_remain, ClockGameMinute(), heroStunUntilMinute])
				return
			var _cell := CellAt()
			if _cell.x >= 0:
				ShowCellInfo(_cell)
				var _direct := EffectiveMoveMode() == ConstDefine.MOVE_MODE_DIRECT
				# A 范围是点地模式的辅助层：摇杆/键盘直走时不参与，切过来时已经收起。
				if rangeActive:
					if _direct:
						CloseMoveRange()
					else:
						TryPlayerMove(_cell)
						return
				if interaction != null:
					# 直走模式下点地图不走位：只放行范围内能直接生效的交互物点选。
					var _action: Dictionary = interaction.HandleCellClick(
						_cell, heroCell, not _direct)
					if bool(_action.get("handled", false)):
						return
					if _direct:
						return
					var _walkTo: Vector2i = _action.get("walkTo", _cell)
					TryPlayerMove(_walkTo)
				else:
					if _direct:
						return
					TryPlayerMove(_cell)


## 踏进一格：排层序。揭雾不在这里做——移动中按脚下格攒够步数才推（_reveal_following_hero）；
## 传送到点这类没有移动推进的情况直接调到这里，就地揭一次。
## 第二参数保留给旧探针；腿的摆动已经按距离算，不再用步时长。
func OnHeroStep(cell: Vector2i, _nextStepTime := 0.0) -> void:
	heroCell = cell
	if moving and heroController != null \
			and heroController.ActiveKind() == ConstDefine.MOVE_MODE_CLICK:
		var _next: Vector2i = heroController.NextCell()
		if _next != cell:
			SetHeroFacing(WORLD_LOGIC.FacingDir(cell, _next))
	if interaction != null:
		interaction.UpdateHeroCell(cell, false)
	if not moving:
		RevealAround(cell)
	ResortSprites()
	UpdateMinimap()


## 移动中按脚下格推雾：格一变就记一格，攒够 _reveal_every 格推一次；终点由 _on_hero_move_finished 补。
## 必须按像素位置反推脚下格，而不是等每步回调——移动中再点击会中止旧路，那一步的回调不再触发。
func RevealFollowingHero() -> void:
	if heroToken == null:
		return
	var _cell := WORLD_LOGIC.CellAt(HeroGroundPoint(), mapW, mapH, TILE)
	if _cell.x < 0 or _cell == revealCellSeen:
		return
	revealCellSeen = _cell
	revealSteps += 1
	if revealSteps < revealEvery:
		return
	revealSteps = 0
	RevealAround(_cell)


## 点地行军：每步按屏幕像素距离折算时间，屏幕上是一条匀速；
## 移动中再点会先按角色当下的像素位置对齐所在格，再从那里起新路径。
## 位移交给 Locomotion 控制器，这里只做校验、发请求、收结果。
func MoveHeroTo(cell: Vector2i) -> void:
	if not loaded or not WORLD_LOGIC.InBounds(cell, mapW, mapH):
		return
	# 雷击定身期间不接受新目的地；已经在走的移动在 _start_hero_stun 里暂停。
	if heroStunUntilMinute > 0:
		return
	# 直接起步（按 A、探针）前先取消挂起的窗口寻路，否则旧任务算完会把这次的新目标顶掉。
	CancelPathJob()
	# 打断旧路径：先清 _moving 再做下面的可达性校验——否则"该格不可走"提前 return 时，
	# 英雄会永久卡死在 _moving=true（旧路径已中止，再没人来收尾）。
	if moving:
		if heroController != null:
			heroController.abort()
		moving = false
		# 走到半格时 _hero_cell 还停在出发格：新路径从旧格起算，第一步就是往回走，
		# 屏幕上看着就是"点一下先弹回去"。这里先按像素位置把所在格对上。
		SyncHeroCellToPixels()
	if grid.is_point_solid(cell):
		ShowCellInfo(cell)
		return
	if cell == heroCell:
		SettleHeroOnCell()
		return
	var _path := FindPath(heroCell, cell)
	if _path.size() < 2:
		ShowCellInfo(cell)
		return
	StartHeroPath(_path)


## 点击入口：窗口内算路；算完再起步。红格和"到不了"都走同一条回退规则。
func RequestHeroMove(cell: Vector2i) -> void:
	if not loaded or not WORLD_LOGIC.InBounds(cell, mapW, mapH):
		return
	if heroStunUntilMinute > 0:
		return
	var _wasMoving := moving
	if moving:
		if heroController != null:
			heroController.abort()
		moving = false
		SyncHeroCellToPixels()
	CancelPathJob()
	if cell == heroCell:
		if _wasMoving:
			SettleHeroOnCell()
		return
	var _window := PathWindow(cell)
	if _window.size.x <= 0 or _window.size.y <= 0:
		SetHint("走不过去")
		return
	pathState = WORLD_LOGIC.WindowSearchBegin(heroCell, cell, grid, gatePairs,
		map, mapW, mapH, _window, TILE)
	pathPending = true
	pathTurnMove = true
	pathGridRev = int(disasterLayer.GridRev) if disasterLayer != null else 0
	# 点击当下把窗口内 A* 算完：正常窗口不到 1ms，点完立刻起步，不等下一帧。
	# 超过 4ms（红格/不可达要把整个窗口扫完）才留给 _tick_path_job 分帧，保证点击调用不卡帧。
	var _started := Time.get_ticks_usec()
	while not bool(pathState.get("done", false)):
		var _left := PATH_SYNC_BUDGET_US - int(Time.get_ticks_usec() - _started)
		if _left <= 0:
			return
		WORLD_LOGIC.WindowSearchStep(pathState, mini(PATH_STEP_BUDGET_US, _left))
	FinishPathJob()


## 每帧推一片窗口 A*；扫完才起步，扫不完下一帧接着扫。
func TickPathJob() -> void:
	if not pathPending:
		return
	if pathState.is_empty():
		pathPending = false
		return
	if disasterLayer != null and int(disasterLayer.GridRev) != pathGridRev:
		CancelPathJob()
		return
	if not WORLD_LOGIC.WindowSearchStep(pathState, PATH_STEP_BUDGET_US):
		return
	FinishPathJob()


func FinishPathJob() -> void:
	if not pathPending:
		return
	pathPending = false
	var _state := pathState
	pathState = {}
	var _turn := pathTurnMove
	pathTurnMove = false
	if _state.is_empty():
		return
	var _path: Array = WORLD_LOGIC.WindowSearchPath(_state)
	if _path.size() < 2:
		SetHint("走不过去")
		return
	if heroStunUntilMinute > 0:
		return
	if (_path[0] as Vector2i) != heroCell:
		SetHint("走不过去")
		return
	StartHeroPath(_path, _turn)


func CancelPathJob() -> void:
	pathPending = false
	pathState = {}
	pathTurnMove = false
	pathGridRev = 0


## 点击寻路窗口：当前视野包围盒 + 每边 PATH_WINDOW_MARGIN 格，并上英雄/点击格 ±1。
## 出窗一律当不可达；要严格按可见菱形收角，再在这里加格心投影过滤。
func PathWindow(click: Vector2i) -> Rect2i:
	var _rect := WORLD_LOGIC.VisibleCellRect(mapRoot.position, mapClip.size,
		mapW, mapH, TILE, cameraZoom, PATH_WINDOW_MARGIN)
	var _x0 := mini(_rect.position.x, mini(click.x, heroCell.x) - 1)
	var _y0 := mini(_rect.position.y, mini(click.y, heroCell.y) - 1)
	var _x1 := maxi(_rect.position.x + _rect.size.x - 1,
		maxi(click.x, heroCell.x) + 1)
	var _y1 := maxi(_rect.position.y + _rect.size.y - 1,
		maxi(click.y, heroCell.y) + 1)
	_x0 = maxi(_x0, 0)
	_y0 = maxi(_y0, 0)
	_x1 = mini(_x1, mapW - 1)
	_y1 = mini(_y1, mapH - 1)
	return Rect2i(_x0, _y0, maxi(_x1 - _x0 + 1, 0), maxi(_y1 - _y0 + 1, 0))


## 真正起步：点击路径交给中控的 ClickControl，这里只把路径交出去。
func StartHeroPath(path: Array, turnMove := false) -> bool:
	if path.size() < 2:
		SetHint("走不过去")
		return false
	if heroController == null \
			or heroController.ActiveKind() != ConstDefine.MOVE_MODE_CLICK:
		return false
	# 朝向按第一段的方向定；路径中途拐弯由 _on_hero_step 逐格更新。
	SetHeroFacing(WORLD_LOGIC.FacingDir(heroCell, path[1]))
	# 第一段从身体当下的像素位置出发，不是从格心：走半格改道时不许先弹回去。
	if not heroController.RequestMove(path, heroToken.position):
		SetHint("走不过去")
		return false
	# 腿的相位从当前位置接着算，改道不重置。
	walkLastPos = heroToken.position
	# 首段的镜头从角色此刻的画面位置接着走；走到半格改道时不能从出发格格心重来，
	# 否则镜头会先弹回上一格、角色在屏幕上看着就是"闪一下往回退"。
	cameraSegStart = mapRoot.position
	moving = true
	if turnMove:
		turnMove = true
	SetHint("行军中…")
	return true


## 每帧推进主角移动并写位置/镜头。镜头按当前这一段两端的格取钳好的目标再线性插值，
## 与原来 tween 从格到格的插值同形，靠边时不会先冲出去再被拽回来。
func TickHeroLocomotion(delta: float) -> void:
	if heroController == null:
		return
	var _before: Vector2 = heroController.position()
	var _wasActive: bool = heroController.IsActive()
	heroController.tick(delta)
	var _after: Vector2 = heroController.position()
	if heroController.ActiveKind() == ConstDefine.MOVE_MODE_DIRECT:
		# 自由移动：位置直接来自 JoystickControl，镜头跟连续脚点，不按格子段插值。
		heroToken.position = _after
		var _moved := _after - _before
		moving = heroController.IsMoving() and _moved.length() > 0.0001
		if _moved.length() > 0.0001:
			if absf(_moved.x) > 0.5:
				SetHeroFacing(1 if _moved.x > 0.0 else -1)
			if freeBlocked:
				freeBlocked = false
				SetHint("行军中…")
			mapRoot.position = CameraPosForHero()
		return
	moving = heroController.IsActive()
	if not _wasActive:
		return
	# 收尾那一帧也要写：mover 会把最后一点距离走完，不写就会差几像素停在格前。
	heroToken.position = _after
	if not moving:
		heroToken.position = HeroPos(heroCell)
		return
	var _seg: Dictionary = heroController.SegmentCells()
	if _seg.is_empty():
		return
	var _index := int(_seg.get("index", 0))
	var _fromPx := CameraPosFor(_seg["from"])
	if _index == 0:
		_fromPx = cameraSegStart
	var _toPx := CameraPosFor(_seg["to"])
	mapRoot.position = _fromPx.lerp(_toPx, float(_seg["t"]))


## 建主角移动控制器：模型来自英雄数据（没写=地面步行）；地图 tuning 设了速度就覆盖 walk 档。
func SetupHeroLocomotion() -> void:
	var _model := LOCOMOTION_MODEL.FromUnit(heroDef)
	var _speed := heroSpeedPx if heroSpeedPx > 0.0 else HERO_SPEED_PX
	var _byMode: Dictionary = _model["byMode"]
	var _groundBlock: Dictionary = _byMode["ground"]
	var _tiers: Dictionary = _groundBlock["tiers"]
	var _walk: Dictionary = _tiers["walk"]
	_walk["speed"] = _speed
	var _ground = MEDIUM_GROUND.new()
	_ground.bind(grid, mapW, mapH)
	heroController = HERO_CONTROLLER.new()
	heroController.setup(_model, {"ground": _ground}, heroCell,
		func(cell: Vector2i) -> Vector2: return HeroPos(cell),
		heroToken.position,
		func(pos: Vector2) -> Vector2i:
			var _feet := pos + Vector2(HERO_SIZE.x * 0.5, HERO_SIZE.y - 6.0)
			return WORLD_LOGIC.CellAt(_feet, mapW, mapH, TILE))
	heroController.StepReached.connect(OnHeroStep)
	heroController.finished.connect(OnHeroMoveFinished)
	heroController.blocked.connect(OnHeroBlocked)
	heroController.SetStrategy(EffectiveMoveMode())


## 按角色当下的像素位置反推所在格。补间中途打断时 _hero_cell 落后于画面上的人。
func SyncHeroCellToPixels() -> void:
	if heroToken == null:
		return
	var _center := heroToken.position + Vector2(HERO_SIZE.x * 0.5, HERO_SIZE.y - 6.0)
	var _cell := WORLD_LOGIC.CellAt(_center, mapW, mapH, TILE)
	if _cell.x >= 0:
		heroCell = _cell
		if heroController != null:
			heroController.SetCell(_cell)


## 打断后点的就是脚下这格：把角色从半格位置收回格心，别停在两格之间。
func SettleHeroOnCell() -> void:
	var _target := HeroPos(heroCell)
	if heroToken.position.distance_to(_target) < 0.5:
		OnHeroMoveFinished(heroCell)
		return
	# 用一条"起点到它自己"的一步路收心，位移仍由 mover 推进。
	if heroController == null \
			or heroController.ActiveKind() != ConstDefine.MOVE_MODE_CLICK \
			or not heroController.RequestMove([heroCell, heroCell], heroToken.position):
		heroToken.position = _target
		OnHeroMoveFinished(heroCell)
		return
	# 收心这一步的两端是同一格，镜头从当前位置接，避免沿用上一条路径的起点。
	cameraSegStart = mapRoot.position
	moving = true


## 走完一条路：更新所在格与各处提示。被中止的移动不会走到这里。
func OnHeroMoveFinished(lastCell: Vector2i) -> void:
	heroCell = lastCell
	moving = false
	if heroController != null \
			and heroController.ActiveKind() == ConstDefine.MOVE_MODE_DIRECT:
		directWalking = false
		freeBlocked = false
	# 到点结算再推一次：打断/连点期间攒着没推的那几格，到这里一并补上。
	RevealAround(lastCell)
	revealCellSeen = lastCell
	revealSteps = 0
	# _turn_move 在这里读并清：点地发起的移动走完才出"移动结束 · 按 A 继续"。
	var _suffix := ""
	if turnMove:
		_suffix = " · 按 A 继续"
		turnMove = false
	if _suffix.is_empty():
		SetHint(IdleHint())
	else:
		SetHint("移动结束" + _suffix)
	UpdateHeroLabel()
	UpdateMinimap()
	ShowCellInfo(heroCell)
	var _obj: Dictionary = objectsByCell.get(heroCell, {})
	if not _obj.is_empty() and str(_obj.get("type", "")) == "monster":
		SetHint("遭遇「%s」（战斗下一节接入）" % str(_obj.get("name", "怪物")))
	if not _suffix.is_empty():
		AppendHint(_suffix)
	if interaction != null:
		interaction.UpdateHeroCell(lastCell, true)
		var _targetName: String = interaction.CurrentTargetName()
		if not _targetName.is_empty():
			var _trigger: String = interaction.CurrentTargetTrigger()
			SetHint("可交互：%s（%s）" % [_targetName, "按 E" if _trigger == "key" else "点它"])
		else:
			var _groundName: String = interaction.GroundTargetName(
				lastCell + Vector2i(heroFacing, 0))
			if not _groundName.is_empty():
				SetHint("可交互：%s（按 E 挖掘）" % _groundName)


## /m 命令用：不走路径，立刻把英雄挪到指定格；视野、镜头、迷雾、小地图一起刷新。
func TeleportHero(cell: Vector2i) -> void:
	if not loaded or map.is_empty() or not WORLD_LOGIC.InBounds(cell, mapW, mapH):
		return
	if heroController != null:
		heroController.abort()
	CancelPathJob()
	moving = false
	turnMove = false
	if rangeActive:
		CloseMoveRange()
	heroCell = cell
	heroToken.position = HeroPos(cell)
	walkLastPos = heroToken.position
	directWalking = false
	freeBlocked = false
	if heroController != null:
		heroController.teleport(heroToken.position, cell)
	grid.set_point_solid(cell, false)
	OnHeroStep(cell)
	revealCellSeen = cell
	revealSteps = 0
	CenterOn(cell)
	UpdateHeroLabel()
	UpdateMinimap()
	ShowCellInfo(cell)
	SetHint("传送到 (%d, %d) · %s" % [
		cell.x + 1, cell.y + 1,
		GEN.TerrainName(WORLD_LOGIC.TerrainAt(map, cell)),
	])


# ------------------------------------------------------------------ 迷雾 / 行走范围

# ------------------------------------------------------------------ 统一输入（Input 模块）

## 世界键位入口：world_input.gd 把统一动作转到这里；键位表与顺位在 Input 模块。
## 加载完且世界可见才收键（营地/房间切走后 world 被隐藏，不抢键）。
func InputReady() -> bool:
	return loaded and is_visible_in_tree()


func InputToggleBigMap() -> bool:
	if roomMode:
		return false
	ToggleBigMap()
	return true


## L 开关任务详情：世界只管房间态守卫，开关/拆解全交 Quest 模块（QuestMgr 一条线）。
func InputToggleQuestDetail() -> bool:
	if roomMode:
		return false
	return QuestMgr.Instance.ToggleDetail()


func InputOpenCharacter() -> void:
	Kernel.Events.Dispatch(Topics.CHARACTER_OPEN_REQUESTED)


## 1~0 快捷切队：与点编号槽同路；弹窗/聊天开着不抢键，超出名单不切。
func InputTeamSlot(index: int) -> bool:
	if not InputReady() or roomMode:
		return false
	if UIMgr.IsLive() and UIMgr.Instance.IsModalBlocking():
		return false
	if hud != null and hud.has_method("IsChatOpen") and bool(hud.IsChatOpen()):
		return false
	var _roster: Array = WorldRoster()
	if index < 0 or index >= _roster.size():
		return false
	OnTeamSlotPressed(index)
	return true


func InputInteract() -> bool:
	if heroStunUntilMinute > 0:
		return false
	if UIMgr.IsLive() and UIMgr.Instance.IsModalBlocking():
		return false
	if interaction != null and interaction.TryInteractKey(heroCell,
			heroCell + Vector2i(heroFacing, 0)):
		return true
	return false


func InputToggleMoveRange() -> bool:
	if heroStunUntilMinute > 0:
		return false
	if UIMgr.IsLive() and UIMgr.Instance.IsModalBlocking():
		return false
	if EffectiveMoveMode() != ConstDefine.MOVE_MODE_CLICK:
		return false
	ToggleMoveRange()
	return true


func InputCancel() -> bool:
	# UI 弹窗压在最上面：先让 UI 单元收 Esc，最后才轮到大地图/队伍面板。
	if UIMgr.IsLive() and UIMgr.Instance.IsModalOpen():
		return false
	if QuestMgr.Instance.CloseDetailIfOpen():
		return true
	if bigMap.visible:
		CloseBigMap()
		return true
	if aiPanel != null and aiPanel.visible:
		aiPanel.visible = false
		return true
	if teamEditOpen:
		SetTeamEditOpen(false)
		return true
	return false


func ToggleMoveRange() -> void:
	if heroStunUntilMinute > 0:
		return
	if EffectiveMoveMode() != ConstDefine.MOVE_MODE_CLICK:
		return
	CancelPathJob()
	if not rangeActive and moving:
		# 走的途中按 A：范围以角色此刻真正站的那一格为圆心算，
		# 不然范围会落在出发格上、跟画面上的人错开一格。
		SyncHeroCellToPixels()
	if rangeActive:
		CloseMoveRange()
		SetHint("移动范围已收起 · 按 A 重新显示")
		return
	rangeActive = true
	rangeCells = ComputeMoveRange(heroCell)
	PaintRange(heroCell)
	rangeOverlay.show()
	rangeEdge.show()
	SetHint("移动范围 %d 格 · 点绿边内的格子移动 · 再按 A 收起" % MOVE_RANGE)


## 与战斗一致：八方向 BFS，每步算 1 格，斜穿必须两侧正交格都能走。
## 外部探针（tests/world）按原名调用，所以这里留一层转发。
func ComputeMoveRange(start: Vector2i) -> Dictionary:
	return WORLD_LOGIC.ComputeMoveRange(start, grid, gatePairs, mapW, mapH, MOVE_RANGE)


## 只把可达格画进独立遮罩：有值 = 可走并描绿边，不可走/不可达一律不画。
func PaintRange(start: Vector2i) -> void:
	if rangeImage == null:
		return
	rangeImage.fill(Color(0, 0, 0, 0))
	for _rawCell in rangeCells.keys():
		var _cell: Vector2i = _rawCell
		if WORLD_LOGIC.InBounds(_cell, mapW, mapH) and not fogLayer.RockMasked(_cell):
			rangeImage.set_pixel(_cell.x, _cell.y, Color(1.0, 0.0, 0.0, 1.0))
	var _redCells := WORLD_LOGIC.BlockedEdgeCells(
		rangeCells, start, grid, mapW, mapH, MOVE_RANGE)
	for _rawCell in _redCells.keys():
		var _cell: Vector2i = _rawCell
		rangeImage.set_pixel(_cell.x, _cell.y, Color(0.0, 1.0, 0.0, 1.0))
	rangeTexture.update(rangeImage)


func CloseMoveRange() -> void:
	rangeActive = false
	rangeCells.clear()
	if rangeImage != null:
		rangeImage.fill(Color(0, 0, 0, 0))
		rangeTexture.update(rangeImage)
	rangeOverlay.hide()
	rangeEdge.hide()


func TryPlayerMove(cell: Vector2i) -> void:
	ShowCellInfo(cell)
	# 移动中点地：可达就交给 move_hero_to 打断旧路径立刻改走；
	# 走半格时 _hero_cell 还停在出发格，这里先对它一次，判定才跟画面上的人一致。
	if moving:
		SyncHeroCellToPixels()
	if cell == heroCell:
		if moving:
			MoveHeroTo(cell)
		else:
			CancelPathJob()
		return
	if rangeActive:
		# 按 A：只认 10 格范围内的可达格，范围外/红格都不走。
		CancelPathJob()
		if not rangeCells.has(cell):
			var _dist := maxi(absi(cell.x - heroCell.x), absi(cell.y - heroCell.y))
			if _dist <= MOVE_RANGE:
				SetHint("该格不可走 · 再按 A 收起")
			else:
				SetHint("超出移动范围（%d 格）· 再按 A 收起" % MOVE_RANGE)
			return
		turnMove = true
		CloseMoveRange()
		MoveHeroTo(cell)
		return
	# 不按 A：点击格和红格都进窗口寻路；窗口内到不了就自动换最近可达点。
	RequestHeroMove(cell)


# ------------------------------------------------------------------ 摇杆 / 键盘直走

## 每帧一次：只读方向、切换起步/收步、给提示；位移全部交给 JoystickControl。
func TickDirectControl(_delta: float) -> void:
	# 弹窗/聊天/大图在这帧打开了：当前手势作废，摇杆收掉，人也停下。
	if stickPointer != "" and not DirectInputAllowed():
		CancelFloatingStick()
	if EffectiveMoveMode() != ConstDefine.MOVE_MODE_DIRECT:
		return
	var _dir := PollDirectVector()
	if _dir.length() <= 0.0001 or not DirectInputAllowed():
		if directWalking:
			StopDirectWalk()
		return
	if not directWalking:
		directWalking = true
		freeBlocked = false
		walkLastPos = heroToken.position
		SetHint("行军中…")
	if heroController != null:
		heroController.SetDirection(_dir)


## 聊天输入框开着时，世界快捷键整组让位：打字归输入框，M/B/E 这些不再抢。
func InputTextCaptured() -> bool:
	return hud != null and hud.has_method("IsChatOpen") and bool(hud.IsChatOpen())


## 这一帧有没有直走输入：模态弹窗、聊天输入框、房间迷你世界不收；大地图开着照走。
func DirectInputAllowed() -> bool:
	if not loaded or roomMode:
		return false
	if heroStunUntilMinute > 0:
		return false
	if UIMgr.IsLive() and UIMgr.Instance.IsModalBlocking():
		return false
	if hud != null and hud.has_method("IsChatOpen") and bool(hud.IsChatOpen()):
		return false
	var _focus := get_viewport().gui_get_focus_owner()
	if _focus is LineEdit or _focus is TextEdit:
		return false
	return true


## 摇杆优先；没摸摇杆时读键盘。摇杆给任意角度，键盘给八方向。
func PollDirectVector() -> Vector2:
	if not DirectInputAllowed():
		return Vector2.ZERO
	if stickVec.length() > 0.0001:
		return stickVec
	return KeyboardScreenVector()


## WASD / 方向键：按的是屏幕方向，不是格子轴；键位来自 InputMap，改键后这里不用动。
func KeyboardScreenVector() -> Vector2:
	return Input.get_vector(
		INPUT_MODEL.InputActionName(INPUT_MODEL.ACTION_MOVE_LEFT),
		INPUT_MODEL.InputActionName(INPUT_MODEL.ACTION_MOVE_RIGHT),
		INPUT_MODEL.InputActionName(INPUT_MODEL.ACTION_MOVE_UP),
		INPUT_MODEL.InputActionName(INPUT_MODEL.ACTION_MOVE_DOWN))


## 摇杆发来的是原始归一化向量：角度原样保留，不吸附八方向；松手时为零。
func OnStickDirection(direction: Vector2) -> void:
	if EffectiveMoveMode() != ConstDefine.MOVE_MODE_DIRECT:
		stickVec = Vector2.ZERO
		return
	stickVec = direction


func StopDirectWalk() -> void:
	if not directWalking:
		return
	directWalking = false
	freeBlocked = false
	if heroController != null:
		heroController.SetDirection(Vector2.ZERO)
		if not heroController.IsActive() and loaded:
			SetHint(IdleHint())


## 直走被挡：JoystickControl 只在撞住那一拍发一次，这里只负责提示。
func OnHeroBlocked(reason: String) -> void:
	if heroController == null or heroController.ActiveKind() != ConstDefine.MOVE_MODE_DIRECT:
		return
	if reason == "cell" and not freeBlocked:
		freeBlocked = true
		SetHint("前方走不过去")


func CameraPosForHero() -> Vector2:
	if heroToken == null or mapClip == null:
		return mapRoot.position
	var _feet := HeroGroundPoint()
	return ClampedCameraPos(mapClip.size * 0.5 - _feet * cameraZoom)


# ------------------------------------------------------------------ 浮动摇杆（平面输入）

## 触屏/平板（或调试版桌面）才把整个地图平面当摇杆区；点击模式下不接。
func FloatingStickPlatform() -> bool:
	return PlatformBridge.UsesTouchControls() or OS.is_debug_build()


func FloatingStickEnabled() -> bool:
	if EffectiveMoveMode() != ConstDefine.MOVE_MODE_DIRECT:
		return false
	if not FloatingStickPlatform():
		return false
	return DirectInputAllowed()


## 平面上的触摸/鼠标先走这里。返回 true = 这一下已经被摇杆吃掉，不再当点地处理。
func HandleFloatingStickInput(event: InputEvent) -> bool:
	if event is InputEventScreenTouch:
		var _touch := event as InputEventScreenTouch
		lastTouchMsec = Time.get_ticks_msec()
		if _touch.pressed:
			# 第一根手指控制摇杆；后续手指不抢方向。
			if stickPointer != "touch":
				stickTouchIndex = _touch.index
				BeginFloatingStick("touch", _touch.position)
			return true
		if stickPointer == "touch" and _touch.index == stickTouchIndex:
			FinishFloatingStick()
			return true
		return stickPointer == "touch"
	if event is InputEventScreenDrag:
		var _drag := event as InputEventScreenDrag
		lastTouchMsec = Time.get_ticks_msec()
		if stickPointer == "touch" and _drag.index == stickTouchIndex:
			UpdateFloatingStick(_drag.position)
			return true
		return stickPointer == "touch"
	if event is InputEventMouseButton:
		var _button := event as InputEventMouseButton
		if _button.button_index != MOUSE_BUTTON_LEFT:
			return false
		# 触摸平台上，触摸后面常跟一条模拟鼠标：同一个手势只认触摸，鼠标余波吞掉。
		if stickPointer == "touch":
			return true
		if Time.get_ticks_msec() - lastTouchMsec < TOUCH_MOUSE_GRACE_MS:
			return true
		if _button.pressed:
			if stickPointer != "mouse":
				BeginFloatingStick("mouse", MouseViewportPos(_button))
			return true
		if stickPointer == "mouse":
			FinishFloatingStick()
			return true
		return false
	if event is InputEventMouseMotion and stickPointer == "mouse":
		UpdateFloatingStick(MouseViewportPos(event as InputEventMouseMotion))
		return true
	return false


func BeginFloatingStick(pointer: String, viewportPos: Vector2) -> void:
	if pointer == "mouse":
		stickTouchIndex = -1
	stickPointer = pointer
	stickDragMoved = false
	stickPressCell = CellAtViewport(viewportPos)
	if virtualJoystick != null:
		virtualJoystick.call("BeginAt", viewportPos)


func UpdateFloatingStick(viewportPos: Vector2) -> void:
	if virtualJoystick != null:
		virtualJoystick.call("UpdatePointer", viewportPos)
	if stickVec.length() > 0.0001:
		stickDragMoved = true


func FinishFloatingStick() -> void:
	var _wasTouch := stickPointer == "touch"
	var _moved := stickDragMoved
	var _cell := stickPressCell
	stickPointer = ""
	stickTouchIndex = -1
	stickDragMoved = false
	stickPressCell = Vector2i(-1, -1)
	if _wasTouch:
		lastTouchMsec = Time.get_ticks_msec()
	if virtualJoystick != null:
		virtualJoystick.call("EndDrag")
	# 没有拖出死区 = 轻点：保留原来的看格信息/点范围内交互物；不走路。
	if not _moved and _cell.x >= 0:
		HandlePlaneTap(_cell)


func CancelFloatingStick() -> void:
	var _wasTouch := stickPointer == "touch"
	stickPointer = ""
	stickTouchIndex = -1
	stickDragMoved = false
	stickPressCell = Vector2i(-1, -1)
	if _wasTouch:
		lastTouchMsec = Time.get_ticks_msec()
	if virtualJoystick != null:
		virtualJoystick.call("ResetStick")


## 直走模式下轻点平面：只看格信息，点到范围内能立即生效的交互物就交互，不走位。
func HandlePlaneTap(cell: Vector2i) -> void:
	if not WORLD_LOGIC.InBounds(cell, mapW, mapH):
		return
	ShowCellInfo(cell)
	if heroStunUntilMinute > 0:
		var _remain := maxi(1, heroStunUntilMinute - ClockGameMinute())
		SetHint("雷击定身中 · 剩余 %d 游戏分钟" % _remain)
		return
	if interaction != null:
		interaction.HandleCellClick(cell, heroCell, false)


## 触点/鼠标位置 → 脚下格。触摸事件是视口坐标，鼠标事件是 map_clip 本地坐标，
## 两边都先换到 map_root 本地再取格。
func CellAtViewport(viewportPos: Vector2) -> Vector2i:
	if mapRoot == null:
		return Vector2i(-1, -1)
	var _local := mapRoot.get_global_transform_with_canvas().affine_inverse() * viewportPos
	return WORLD_LOGIC.CellAt(_local, mapW, mapH, TILE)


func MouseViewportPos(event: InputEventMouse) -> Vector2:
	return mapClip.get_global_transform_with_canvas() * event.position


func ReadMoveMode() -> String:
	var _saves: Variant = Kernel.Saves
	if _saves == null:
		return ConstDefine.MOVE_MODE_CLICK
	var _mode := str(_saves.GetValue(
		ConstDefine.FIELD_MOVE_MODE, ConstDefine.MOVE_MODE_CLICK))
	return _mode if _mode == ConstDefine.MOVE_MODE_DIRECT else ConstDefine.MOVE_MODE_CLICK


## 房间里的迷你世界没有自己的 HUD：那边固定按点地走，免得切到直走后没有摇杆可用。
func EffectiveMoveMode() -> String:
	return ConstDefine.MOVE_MODE_CLICK if roomMode else moveMode


func IdleHint() -> String:
	if EffectiveMoveMode() == ConstDefine.MOVE_MODE_DIRECT:
		return "WASD / 方向键移动 · 触屏按住画面出摇杆 · 按 E 交互 · 回车聊天"
	return "按 A 显示可行走范围 · 按 B 开角色面板 · 按 E 交互 · 回车聊天"


## 设置面板里切了移动方式：立刻换手感，并把摇杆收起来/露出来。
func OnMoveModeChanged(payload: Variant) -> void:
	var _mode := str(payload)
	if _mode != ConstDefine.MOVE_MODE_DIRECT and _mode != ConstDefine.MOVE_MODE_CLICK:
		return
	if _mode == moveMode:
		return
	moveMode = _mode
	stickVec = Vector2.ZERO
	CancelFloatingStick()
	if rangeActive:
		CloseMoveRange()
	CancelPathJob()
	if directWalking:
		StopDirectWalk()
	if heroController != null:
		heroController.abort()
		moving = false
		# 切到点击时先把直走停在格内的位置对到最近格，点击镜头才不会突然跳格。
		var _canSettle := EffectiveMoveMode() == ConstDefine.MOVE_MODE_CLICK \
			and loaded and heroToken != null and heroStunUntilMinute <= 0
		if _canSettle:
			SyncHeroCellToPixels()
		heroController.SetStrategy(EffectiveMoveMode())
		heroController.SetCell(heroCell)
		if _canSettle:
			SettleHeroOnCell()
	ApplyMoveMode()
	if loaded:
		SetHint(IdleHint())


func ApplyMoveMode() -> void:
	var _direct := EffectiveMoveMode() == ConstDefine.MOVE_MODE_DIRECT
	# 浮动摇杆平时不占屏幕：只有手指按在平面上才出现。
	# 触屏/平板和调试版桌面才接这套；正式桌面版只留键盘。
	if not _direct or not FloatingStickPlatform():
		CancelFloatingStick()
	if not _direct:
		stickVec = Vector2.ZERO
		directWalking = false


func OpenSettings() -> void:
	Kernel.Events.Dispatch(Topics.SETTINGS_OPEN_REQUESTED)


## 出生格被建筑占住时的落点：逐圈找最近的非实心格（最远 8 圈）。
const SPAWN_SHIFT_RING := 8

func NearestOpenCell(cell: Vector2i) -> Vector2i:
	for _ring in range(1, SPAWN_SHIFT_RING + 1):
		for _dy in range(-_ring, _ring + 1):
			for _dx in range(-_ring, _ring + 1):
				if maxi(absi(_dx), absi(_dy)) != _ring:
					continue
				var _cand := cell + Vector2i(_dx, _dy)
				if not WORLD_LOGIC.InBounds(_cand, mapW, mapH):
					continue
				if grid.is_point_solid(_cand):
					continue
				return _cand
	return cell


## 己方城镇揭雾：转发给迷雾件（阵营与 cluster/gate 解析规则随件走）。
func RevealBuildings() -> void:
	fogLayer.RevealBuildings(map.get("objects", []), map.get("starts", []))


## 外部探针（tests/_disaster_probe、tests/_typhoon_shot）按原名调用：转发给迷雾件。
func RevealAround(center: Vector2i, animate := true) -> void:
	fogLayer.RevealAround(center, animate)


## 迷雾件上抛的揭雾格子：按原口径逐格揭立绘（物件池归视图）。
## 揭雾可能补挂了锚点 token（山体/矿洞/建筑的一角进了已探索区）：矩形没动也要排一次层序。
func OnFogCellsRevealed(cells: Array, animate: bool) -> void:
	if not is_instance_valid(objectStream):
		return
	var _mounted := false
	for _rawCell in cells:
		var _cell: Vector2i = _rawCell
		if RevealTokens(_cell, animate):
			_mounted = true
	if _mounted:
		objectStream.FlushOrder()


## 揭这一格的立绘；返回本次是否新挂/点亮了 token（决定要不要补一次层序）。
## 除本格自己的物件外，还要把"盖住这一格"的锚点对象补挂到锚点上：
## 山体 footprint 已进已探索区但锚点还在雾里时，token 仍挂在锚点、只按覆盖索引找回来。
func RevealTokens(cell: Vector2i, animate: bool) -> bool:
	var _mounted := false
	if objectStream.StreamCells().has(cell) and not objectStream.CellTokens().has(cell):
		AcquireCell(cell)
		_mounted = objectStream.CellTokens().has(cell)
	var _fresh: Array = objectStream.RevealCoverTokens(cell)
	for _raw in _fresh:
		if not (_raw is Control):
			continue
		var _coverToken := _raw as Control
		if not is_instance_valid(_coverToken):
			continue
		_mounted = true
		_coverToken.visible = true
		FadeTokenIn(_coverToken, animate)
	var _tokens: Array = objectStream.CellTokens().get(cell, [])
	for _raw in _tokens:
		if not (_raw is Control):
			continue
		var _token := _raw as Control
		if not is_instance_valid(_token):
			continue
		_token.visible = true
		FadeTokenIn(_token, animate)
	return _mounted


## token 揭出时的淡入：animate 为真从 0 淡到 1，否则直接满亮度。
func FadeTokenIn(token: Control, animate: bool) -> void:
	if animate:
		SetTokenFade(token, 0.0)
		var _tween := token.create_tween()
		_tween.tween_method(
			func(value: float) -> void: SetTokenFade(token, value), 0.0, 1.0, 0.22
		)
	else:
		SetTokenFade(token, 1.0)


func SyncRangeScale() -> void:
	var _width := 2.4 / cameraZoom
	var _material := rangeOverlay.material as ShaderMaterial
	if _material != null:
		_material.set_shader_parameter("line_width", _width)
	var _edgeMaterial := rangeEdge.material as ShaderMaterial
	if _edgeMaterial != null:
		_edgeMaterial.set_shader_parameter("line_width", _width)


func CenterOn(cell: Vector2i) -> void:
	mapRoot.scale = Vector2(cameraZoom, cameraZoom)
	mapRoot.position = mapClip.size * 0.5 - WORLD_LOGIC.CellCenter(cell, mapH, TILE) * cameraZoom
	ClampCamera()
	UpdateStreaming(true)
	SyncRangeScale()


## 滚轮缩放：以角色为中心换缩放档；各件自己的 zoom 缓存一起换，下一拍按新视野刷。
func ZoomCamera(direction: int) -> void:
	var _factor := CAMERA_ZOOM_STEP if direction > 0 else 1.0 / CAMERA_ZOOM_STEP
	var _nextZoom := clampf(cameraZoom * _factor, CAMERA_ZOOM_MIN, CAMERA_ZOOM_MAX)
	if is_equal_approx(_nextZoom, cameraZoom):
		return
	cameraZoom = _nextZoom
	mapRoot.scale = Vector2(cameraZoom, cameraZoom)
	ApplyCameraZoomToLayers()
	SyncRangeScale()
	var _target := CameraPosFor(heroCell)
	if heroController != null and heroController.ActiveKind() == ConstDefine.MOVE_MODE_DIRECT:
		_target = CameraPosForHero()
	mapRoot.position = _target
	ClampCamera()
	if moving:
		cameraSegStart = mapRoot.position
	UpdateStreaming(true)


func ApplyCameraZoomToLayers() -> void:
	if objectStream != null and is_instance_valid(objectStream):
		objectStream.SetCameraZoom(cameraZoom)
	if fishLayer != null and is_instance_valid(fishLayer):
		fishLayer.SetCameraZoom(cameraZoom)
	if birdLayer != null and is_instance_valid(birdLayer):
		birdLayer.SetCameraZoom(cameraZoom)
	if weatherLayer != null and is_instance_valid(weatherLayer):
		weatherLayer.SetCameraZoom(cameraZoom)
	if disasterLayer != null and is_instance_valid(disasterLayer):
		disasterLayer.SetCameraZoom(cameraZoom)


## 镜头目标：英雄脚下居中，再按地图边界钳一次。走动推进也必须吃同一份钳好的目标，
## 否则靠边时把地图拖出边界、每一步走完又被 _process 拽回来，贴着边就是一跳一跳。
func CameraPosFor(cell: Vector2i) -> Vector2:
	return ClampedCameraPos(WORLD_LOGIC.CameraPos(
		cell, mapH, TILE, HERO_SIZE, cameraZoom, mapClip.size))


## 边界钳位：地图比视口小的那轴居中，大的那轴钳在 [视口-地图, 0]。
func ClampedCameraPos(pos: Vector2) -> Vector2:
	var _scaled := mapSize * cameraZoom
	var _view := mapClip.size
	var _out := pos
	if _scaled.x <= _view.x:
		_out.x = (_view.x - _scaled.x) * 0.5
	else:
		_out.x = clampf(_out.x, _view.x - _scaled.x, 0.0)
	if _scaled.y <= _view.y:
		_out.y = (_view.y - _scaled.y) * 0.5
	else:
		_out.y = clampf(_out.y, _view.y - _scaled.y, 0.0)
	return _out


func ClampCamera() -> void:
	mapRoot.position = ClampedCameraPos(mapRoot.position)


func CellAt() -> Vector2i:
	return WORLD_LOGIC.CellAt(mapRoot.get_local_mouse_position(), mapW, mapH, TILE)


## 外部探针（tests/world_npc_size_probe）按原名调用，所以这里留一层转发。
func HeroPos(cell: Vector2i) -> Vector2:
	return WORLD_LOGIC.HeroPos(cell, mapH, TILE, HERO_SIZE)


## 角色脚下那一点（立绘底边中心），刷鸟取进场高度用。走动时取真实像素位置，
## 不然补间中途脚点和画面上的人会差一格。
func HeroGroundPoint() -> Vector2:
	if heroToken == null:
		return WORLD_LOGIC.CellCenter(heroCell, mapH, TILE)
	return heroToken.position + Vector2(HERO_SIZE.x * 0.5, HERO_SIZE.y - 6.0)


func ShowCellInfo(cell: Vector2i) -> void:
	if cell.x < 0 or not WORLD_LOGIC.InBounds(cell, mapW, mapH):
		SetCellInfo(" ")
		return
	var _text := "(%d, %d) · %s" % [
		cell.x + 1, cell.y + 1, GEN.TerrainName(WORLD_LOGIC.TerrainAt(map, cell)),
	]
	var _obj: Dictionary = objectsByCell.get(cell, {})
	if not _obj.is_empty():
		_text += " · " + GEN.ObjectName(_obj)
	SetCellInfo(_text)


## 交互件的结果只往 HUD 聊天里喂一行；物件增删/发奖都在件内完成。
func OnInteractionResult(text: String) -> void:
	if hud != null:
		hud.PushChat(text)
	else:
		AppendHint(text)


## 交互件算"走到哪一格"时问视图这一格能不能站：只认网格，不认物件。
func InteractionCellWalkable(cell: Vector2i) -> bool:
	if not WORLD_LOGIC.InBounds(cell, mapW, mapH):
		return false
	return not grid.is_point_solid(cell)


## 交互点按“立绘矩形 UV”定位：问物件件这张立绘实际画在世界哪个矩形里。
## setup 早于物件件创建；真正读取发生在 rebuild_cover（物件件已就绪）之后。
func InteractArtRect(obj: Dictionary) -> Rect2:
	if objectStream == null:
		return Rect2()
	return objectStream.ArtRectOf(obj)


## 浮点格坐标 -> 世界像素（交互点落在格子内任意位置也能用）。
func InteractCellCenter(cell: Vector2) -> Vector2:
	var _origin := WORLD_LOGIC.CellCenter(Vector2i.ZERO, mapH, TILE)
	return _origin + Vector2(
		(cell.x - cell.y) * TILE.x * 0.5,
		(cell.x + cell.y) * TILE.y * 0.5)


## 世界像素 -> 格：交互点走位先落到它正下方最近的格。
func InteractCellAt(world: Vector2) -> Vector2i:
	return WORLD_LOGIC.CellAt(world, mapW, mapH, TILE)


func UpdateHeroLabel() -> void:
	SetHeroLabel("%s · (%d, %d) · %s" % [
		heroName, heroCell.x + 1, heroCell.y + 1,
		GEN.TerrainName(WORLD_LOGIC.TerrainAt(map, heroCell)),
	])


## 提示/信息三条带归 UI 件 hud_bar：这里只留转接，_hud 没挂上时静默跳过。
func SetHint(text: String) -> void:
	if hud != null:
		hud.SetHint(text)


func AppendHint(text: String) -> void:
	if hud != null:
		hud.AppendHint(text)


func SetCellInfo(text: String) -> void:
	if hud != null:
		hud.SetCellInfo(text)


func SetHeroLabel(text: String) -> void:
	if hud != null:
		hud.SetHeroLabel(text)


# ------------------------------------------------------------------ 小地图

## 小地图底图与迷雾材质：转发给迷雾件（配色与绘制规则随件走）。
func SetupMinimap() -> void:
	fogLayer.SetupMinimap(map.get("tiles", []))
	if objectStore != null:
		fogLayer.SetMapObjects(objectStore.all())


## 小地图英雄点：转发给迷雾件（大图锚点逻辑随件走）。
func UpdateMinimap() -> void:
	fogLayer.UpdateMinimap(heroCell)


## 移动途中逐帧刷新：按脚下像素位置折算成浮点格，点跟着人连续走。
func UpdateMinimapLive() -> void:
	if heroToken == null:
		return
	fogLayer.UpdateMinimapAt(WORLD_LOGIC.CellAtFloat(HeroGroundPoint(), mapH, TILE))


func ToggleBigMap() -> void:
	if bigMap.visible:
		CloseBigMap()
	else:
		OpenBigMap()


func OpenBigMap() -> void:
	if not loaded:
		return
	CancelPathJob()
	UpdateMinimap()
	if objectStore != null:
		fogLayer.RefreshBigMapMarkers(objectStore.all())
	bigMap.show()


func CloseBigMap() -> void:
	bigMap.hide()


## 天气测试档：一次只开一种，暴雨 = 大雨 + 闪电 + 薄雾；云影是单独的开关，可以和任意天气叠。
## 天灾测试：四种灾种各自落地，区域都以玩家所在格为中心。
## 地震：地面碎石化 + 撒碎石堆，东西原样留着；雷击：同样的地面，打到的东西压暗；
## 火山：一片焦土；台风：把东西卷上天，转着不下来。
## 世界事件运行时：读地图 JSON 里的 world_events，排班跟游戏时钟走。
func SetupWorldEvents() -> void:
	var _config: Dictionary = mapWorldEvents
	if _config.is_empty():
		_config = WorldEventRuntime.LoadConfig()
	if _config.is_empty():
		return
	worldEvents = WorldEventRuntime.new()
	worldEvents.name = "WorldEventRuntime"
	add_child(worldEvents)
	# 落点与落地成灾由视图显式给方法引用（10.3 断回叫）：排班件不再拿视图。
	worldEvents.setup(_config,
		PickWeatherCell, PickDisasterCell, TriggerDisasterAt)
	if not worldEvents.WorldEvent.is_connected(OnWorldEventText):
		worldEvents.WorldEvent.connect(OnWorldEventText)
	# 排班件建好了补给天气件：它要查当前天气与雷击雨旗。
	if weatherLayer != null:
		weatherLayer.BindWorldEvents(worldEvents)


## 排班件吐一条事件文本 → 转给 UI 底栏事件框。
func OnWorldEventText(text: String) -> void:
	if hud != null:
		hud.PushEvent(text)


## 聊天回显统一走 UI 底栏：hud_bar 没挂上时丢弃。channel 空 = 系统消息。
func PushChat(text: String, channel: String = "", subchannel: String = "") -> void:
	if hud != null:
		hud.PushChat(text, channel, subchannel)


## UI 底栏发上来的聊天行：命令字（/m 传送）是世界的活，普通行回显进对应频道/子频道。
func OnChatSubmitted(line: String, channel: String = "world", subchannel: String = "") -> void:
	if TryDebugCommand(line):
		return
	PushChat("我：" + line, channel, subchannel)


## 输入框命令：/m x,y（坐标从 1 起，中英文逗号都认）按回车直接传送。
func TryDebugCommand(line: String) -> bool:
	if line.substr(0, 2).to_lower() != "/m":
		return false
	var _body := line.substr(2).strip_edges()
	_body = _body.replace("，", ",").replace(" ", "").replace("　", "")
	var _parts := _body.split(",", false)
	if _parts.size() != 2 or not _parts[0].is_valid_int() or not _parts[1].is_valid_int():
		PushChat("用法：/m x,y（例：/m 64,149，中文逗号也行）")
		return true
	var _cell := Vector2i(int(_parts[0]) - 1, int(_parts[1]) - 1)
	if not WORLD_LOGIC.InBounds(_cell, mapW, mapH):
		PushChat("坐标超出地图：x 1~%d，y 1~%d" % [mapW, mapH])
		return true
	TeleportHero(_cell)
	PushChat("已传送到 (%d, %d)" % [_cell.x + 1, _cell.y + 1])
	return true


## 世界事件排班：每秒推一拍，到点的天气/天灾在一秒内落地；时钟停走时不动。
func TickWorldEvents() -> void:
	if worldEvents == null or not ClockMgr.IsLive():
		return
	if not bool(clock.IsRunning()):
		return
	var _hours := float(clock.DaysElapsed()) * 24.0 + float(clock.TimeHours())
	worldEvents.tick(_hours)


## 给排班挑落点：随机陆地格，避开深水和城镇/矿洞附近。
## 台风还要额外保证 7×7 里有树/小石头可卷，否则计算照跑但地上什么都不剩。
func PickDisasterCell(rng: RandomNumberGenerator, disasterKind := "") -> Vector2i:
	var _fallback := Vector2i(-1, -1)
	for _attempt in 80:
		var _cell := Vector2i(
			rng.randi_range(0, maxi(mapW - 1, 0)),
			rng.randi_range(0, maxi(mapH - 1, 0)))
		if not WORLD_LOGIC.InBounds(_cell, mapW, mapH):
			continue
		if WORLD_LOGIC.TerrainAt(map, _cell) == ADVENTURE_MODEL_DEFINE.WATER:
			continue
		var _blocked := false
		for _oy in range(-1, 2):
			for _ox in range(-1, 2):
				var _obj: Dictionary = objectsByCell.get(_cell + Vector2i(_ox, _oy), {})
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


func AreaHasLiftable(center: Vector2i, radius: int) -> bool:
	# 摘件后（探针把物件件摘掉）这边不该再去刷 specs：没有物件件就等于这片没东西可卷。
	if objectStream == null or not is_instance_valid(objectStream):
		return false
	# 树可能还没建 spec（>256 大图懒树）：问物件件按 tiles + 树哈希判一片有没有树。
	if objectStream.AreaHasTree(center, radius):
		return true
	for _dy in range(-radius, radius + 1):
		for _dx in range(-radius, radius + 1):
			var _cell := center + Vector2i(_dx, _dy)
			if not WORLD_LOGIC.InBounds(_cell, mapW, mapH):
				continue
			var _obj: Dictionary = objectsByCell.get(_cell, {})
			if not _obj.is_empty() and IsWindLiftable(_obj):
				return true
	return false


## 给天气排班挑落点：实现搬进天气件（排班 Callable 与探针仍按这个名字调视图）。
func PickWeatherCell(rng: RandomNumberGenerator) -> Vector2i:
	return weatherLayer.PickWeatherCell(rng)


func TriggerDisaster(kind: StringName) -> void:
	TriggerDisasterAt(kind, heroCell, disasterLayer.DISASTER_TEST_RADIUS)


## center 是落点：测试按钮打玩家脚下，运行时用排班挑出来的随机格。
## duration_hours 只对台风有效；<=0 就用默认持续时长。
func TriggerDisasterAt(kind: StringName, center: Vector2i, radius: int,
		durationHours := 0.0) -> void:
	if not loaded or map.is_empty():
		return
	disasterLayer.TriggerDisasterAt(kind, center, radius, durationHours)
	# 雷击只压暗立绘、不动地面：落点九宫格里的角色还会被定身（顶部时钟 5 个游戏分钟）。
	if kind == &"thunder":
		ApplyLightningStun(center)
	CancelPathJob()




## 1 游戏小时 = 现实 15 秒；排班和台风结束都按同一把尺子算。
func GameHours() -> float:
	if not ClockMgr.IsLive():
		return 0.0
	return float(clock.DaysElapsed()) * 24.0 + float(clock.TimeHours())


## 顶部时钟走到第几个游戏分钟（从第 0 天 00:00 起算）；定身按这个单位记。
func ClockGameMinute() -> int:
	return int(floor(GameHours() * 60.0))


## 雷击定身：按顶部游戏时钟的分钟算，命中时记「当前分钟 + 5」，到点那一分钟恢复。
## 范围是落雷格九宫格；玩家和场景里的怪都吃同一条规则。
func ApplyLightningStun(center: Vector2i) -> void:
	if not ClockMgr.IsLive() or clock == null:
		return
	var _until := ClockGameMinute() + LIGHTNING_STUN_GAME_MINUTES
	var _heroCell := heroCell
	if moving and heroToken != null:
		# 走路补间走到半格时 _hero_cell 还停在出发格：按脚下像素现算，命中判定才不错位。
		var _live := WORLD_LOGIC.CellAt(HeroGroundPoint(), mapW, mapH, TILE)
		if _live.x >= 0:
			_heroCell = _live
	if IsInStunBox(_heroCell, center):
		StartHeroStun(_until, _heroCell)
	for _dy in range(-LIGHTNING_STUN_RADIUS, LIGHTNING_STUN_RADIUS + 1):
		for _dx in range(-LIGHTNING_STUN_RADIUS, LIGHTNING_STUN_RADIUS + 1):
			var _cell := center + Vector2i(_dx, _dy)
			if not WORLD_LOGIC.InBounds(_cell, mapW, mapH):
				continue
			var _obj: Dictionary = objectsByCell.get(_cell, {})
			if not _obj.is_empty() and str(_obj.get("type", "")) == "monster":
				monsterStunUntil[_cell] = _until


func IsInStunBox(cell: Vector2i, center: Vector2i) -> bool:
	return absi(cell.x - center.x) <= LIGHTNING_STUN_RADIUS \
		and absi(cell.y - center.y) <= LIGHTNING_STUN_RADIUS


## 玩家被雷击：立绘压暗、走路暂停；同一段里再被劈只刷新结束时间。
func StartHeroStun(until: int, liveCell: Vector2i) -> void:
	if heroStunUntilMinute > 0:
		heroStunUntilMinute = until
		return
	heroStunUntilMinute = until
	heroCell = liveCell
	SetHint("雷击定身 · %d 游戏分钟" % LIGHTNING_STUN_GAME_MINUTES)
	print("HERO_STUN until=%d now=%d cell=%s" % [until, ClockGameMinute(), str(liveCell)])
	CancelPathJob()
	if heroToken != null and is_instance_valid(heroToken):
		heroStunTint = heroToken.modulate
		heroToken.modulate = Color(DISASTER_LAYER.SCORCHED_TINT.r,
			DISASTER_LAYER.SCORCHED_TINT.g, DISASTER_LAYER.SCORCHED_TINT.b, heroStunTint.a)
	if heroController != null:
		if heroController.ActiveKind() == ConstDefine.MOVE_MODE_DIRECT:
			# 直走没有可恢复的路径：收掉手势和方向，定身结束不自己走。
			directWalking = false
			freeBlocked = false
			CancelFloatingStick()
			heroController.abort()
			moving = false
		elif moving:
			heroController.pause()


## 顶部时钟跨过一分钟：到点就恢复立绘/继续走路；同步清掉过期的怪定身。
func OnClockMinuteChanged(_hours: float) -> void:
	if heroStunUntilMinute <= 0 and monsterStunUntil.is_empty():
		return
	var _now := ClockGameMinute()
	if heroStunUntilMinute > 0 and _now >= heroStunUntilMinute:
		EndHeroStun()
	if monsterStunUntil.is_empty():
		return
	for _rawCell in monsterStunUntil.keys():
		if _now >= int(monsterStunUntil[_rawCell]):
			monsterStunUntil.erase(_rawCell)


func EndHeroStun() -> void:
	heroStunUntilMinute = 0
	SetHint("定身结束")
	if heroToken != null and is_instance_valid(heroToken):
		heroToken.modulate = heroStunTint
	if heroController != null:
		heroController.resume()


## 世界单位定身查询：玩家/怪同一条规则；将来敌方 AI 追人前先问这一句。
func IsWorldUnitStunned(cell: Vector2i) -> bool:
	if cell == heroCell and heroStunUntilMinute > 0:
		return true
	return monsterStunUntil.has(cell)


## 灾件要的当前英雄格（视图成员收口成 Callable，件不直读视图状态）。
func HeroCellNow() -> Vector2i:
	return heroCell


## 灾件要的移动范围开关（收口成 Callable，同上）。
func RangeActiveNow() -> bool:
	return rangeActive


## 生效天灾活引用：探针口（aftermath 等要改 until_hour 字段，必须拿同一份数组）。
func Disasters() -> Array:
	return disasterLayer.Disasters() if disasterLayer != null else []


## 台风物件的空中运动：位置和挂 token 都是视觉状态，吃渲染拍的两帧累计 delta。
## 到期判定不在这里，由 _expire_disasters 每秒查一次。
func UpdateDisasters(delta: float) -> void:
	if disasterLayer != null:
		disasterLayer.UpdateDisasters(delta)


## 天灾到期每秒查一次：时间到就整批落地，不依赖渲染拍。
func ExpireDisasters() -> void:
	if disasterLayer != null:
		disasterLayer.ExpireDisasters()


## 龙卷风的屏幕层：把台风底部格心投影到屏幕，起风淡入、结束淡出，位置跟着镜头走。
## 风柱本身是 shader 画的，不依赖被卷物件是否在视野里。
func UpdateTyphoonVisual(delta: float) -> void:
	if disasterLayer != null:
		disasterLayer.UpdateTyphoonVisual(delta)


## 台风能卷的只有植物和小石头：树、灌木，以及单个的小石头；大石头和土丘都不动。
func IsWindLiftable(obj: Dictionary) -> bool:
	return disasterLayer.IsWindLiftable(obj)


## 调试按钮的天气直切：转发给天气件（10.2 搬家后原逻辑在 weather_layer）。
func SetWeather(kind: StringName) -> void:
	weatherLayer.SetWeather(kind)


func ToggleCloudShadow() -> void:
	weatherLayer.ToggleCloudShadow()


## 风：吹起来时云飘得更快、雾被吹散变薄；风停后雾自己慢慢重新聚厚。
## 两档风都在测试面板上各有按钮（走 runtime 的排班件）；这里只给探针留一个满档开关。
func ToggleWind() -> void:
	weatherLayer.ToggleWind()


# ------------------------------------------------------------ 测试按钮列（重建版）

## 天气按钮：把该天气立刻钉在玩家位置，替换现有全部天气；画面不等一秒拍，立刻推一拍。
## thunder 不走这里——雷是雨的附属，见 _debug_strike_now；typhoon 走天灾链，见 _debug_trigger_typhoon。
func OnDebugWeather(kind: String) -> void:
	if not loaded:
		return
	if kind == "typhoon":
		DebugTriggerTyphoon()
		return
	if worldEvents == null:
		return
	if kind == "thunder":
		DebugStrikeNow()
		return
	worldEvents.DebugSetWeather(kind, heroCell)
	weatherLayer.UpdateRuntime(heroCell)
	weatherLayer.UpdateVisual(0.016)
	if kind == "cloud":
		# 面板的"云"是测试按钮：清掉当前一波立刻重开，不用等自然节奏。
		weatherLayer.DebugRestartClouds()


## 雷击按钮：没雨先补一场大雨钉在玩家位置，再立刻劈一次（绕开勾选与概率，链路照旧）。
func DebugStrikeNow() -> void:
	var _hasRain := false
	for _entry in worldEvents.ActiveWeather():
		if str(_entry.get("kind", "")) in ["lightRain", "moderateRain", "heavyRain"]:
			_hasRain = true
			break
	if not _hasRain:
		worldEvents.DebugSetWeather("heavyRain", heroCell)
	weatherLayer.UpdateRuntime(heroCell)
	weatherLayer.UpdateVisual(0.016)
	var _cell := heroCell + Vector2i(randi_range(-3, 3), randi_range(-3, 3))
	weatherLayer.DebugStrikeLightning(
		_cell if WORLD_LOGIC.InBounds(_cell, mapW, mapH) else heroCell)


## 飓风按钮：在玩家脚下起一场台风；附近有树/小石头就卷上天，没有也照样出风柱。
func DebugTriggerTyphoon() -> void:
	if disasterLayer == null:
		return
	TriggerDisasterAt(&"typhoon", heroCell, disasterLayer.DISASTER_TEST_RADIUS)


## 飞鸟按钮：立刻飞进一只；失败原因写进左下角事件栏。
func OnDebugBird() -> void:
	if not loaded or birdLayer == null:
		return
	var _error := str(birdLayer.DebugSpawnBird())
	hud.PushEvent("测试：一只鸟飞进来了" if _error.is_empty() else "测试：" + _error)


## 天气件命中雷击往上报：落地成灾走灾害链（原 _try_lightning_strike 尾行）。
func OnWeatherLightningStrike(cell: Vector2i) -> void:
	TriggerDisasterAt(&"thunder", cell, 2)




## 顶栏只放地图名和当前游戏日期：日期从进入游戏那天算，每满 24 个游戏小时加一天。
func TitleText() -> String:
	var _mapName := str(map.get("name", "世界"))
	if not ClockMgr.IsLive():
		return _mapName
	return "%s · %s" % [_mapName, str(clock.DateText())]


func OnClockDayChanged(_day: int) -> void:
	if loaded:
		titleLabel.text = TitleText()


func OnBack() -> void:
	if roomMode:
		Kernel.Events.Dispatch(Topics.ROOM_EXIT_REQUESTED)
		return
	AdventureMgr.Instance.OpenCamp()


## 迷你世界克隆：这是房间内容，不是主世界。隐藏世界自己的 HUD/返回键，Esc 交给 Main 出房。
func ApplyRoomMode() -> void:
	titleLabel.visible = false
	backButton.visible = false
	mapButton.visible = false
	settingsButton.visible = false
	minimap.visible = false
	if debugPanel != null:
		debugPanel.visible = false
	bigMap.visible = false
	bottomBar.visible = false
	chatPopup.visible = false
