extends Control

# 世界场景,等距地表（shader 平铺），森林长树,城镇是房子,矿/资源/怪立绘 .
#region 常量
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

# 常量: 移动范围 .
const MOVE_RANGE := 10

# 世界逻辑一拍,排班,天灾到期,天气位置检测都按现实秒走，不跟帧 .
const WORLD_LOGIC_SECONDS := 1.0

# 点击寻路,视野矩形每边再扩这么多格 .
const PATH_WINDOW_MARGIN := 5

# 点击寻路每帧最多花多少微秒 .
const PATH_STEP_BUDGET_US := 3500

# 常量: 音频偏好 .
const AUDIO_PREFS := preload("res://Assets/Scripts/Audio/AudioPrefs.gd")

# 常量: 世界输入 .
const WORLD_INPUT := preload("res://Assets/Scripts/Adventure/WorldInput.gd")

# 常量: view战斗 .
const VIEW_BATTLE := &"battle"

# 常量: runsnapshot .
const RUN_SNAPSHOT := preload("res://Assets/Scripts/Adventure/RunSnapshot.gd")

# 常量: worldsnapshot .
const WORLD_SNAPSHOT := preload("res://Assets/Scripts/Adventure/WorldSnapshot.gd")

# 环境桥（第 3 块）,天气/灾害/鸟/鱼与排班的接线,拍子与调试入口 .
const WORLD_ENV_BRIDGE := preload("res://Assets/Scripts/Adventure/WorldEnvBridge.gd")

# 常量: world物件view .
const WORLD_OBJECT_VIEW := preload("res://Assets/Scripts/Adventure/WorldObjectView.gd")

# 挖宝透视视图件（收口块）,透视开关状态与光晕差量刷新 .
const WORLD_DIG_VIEW := preload("res://Assets/Scripts/Adventure/WorldDigView.gd")

# 英雄视图（第 5 块）,立绘三层,走路,光晕/透视描边,重建 .
const WORLD_HERO_VIEW := preload("res://Assets/Scripts/Adventure/WorldHeroView.gd")

# 队伍视图（第 6 块）,编号槽,跟随,切人,队伍行为与编辑面板 .
const WORLD_TEAM_VIEW := preload("res://Assets/Scripts/Adventure/WorldTeamView.gd")

# 输入视图（第 7 块）,点地/摇杆/键盘,移动范围,寻路任务,镜头 .
const WORLD_INPUT_VIEW := preload("res://Assets/Scripts/Adventure/WorldInputView.gd")

# 常量: worldNPCview .
const WORLD_NPC_VIEW := preload("res://Assets/Scripts/Adventure/WorldNpcView.gd")

# 怪物桥（第 9 块）,执行器门面,活跃窗,挪格与目标 .
const WORLD_MONSTER_BRIDGE := preload("res://Assets/Scripts/Adventure/WorldMonsterBridge.gd")

# 战斗桥（第 10 块）,战斗宿主,进出战斗,遭遇请求 .
const WORLD_BATTLE_BRIDGE := preload("res://Assets/Scripts/Adventure/WorldBattleBridge.gd")

# 常量: worldHUDbridge .
const WORLD_HUD_BRIDGE := preload("res://Assets/Scripts/Adventure/WorldHudBridge.gd")

# 装载器（第 12 块）,装载/地图选项/层装配/网格/仓库事件/刷拆入口 .
const WORLD_LOADER := preload("res://Assets/Scripts/Adventure/WorldLoader.gd")

# 常量: worldhosts .
const WORLD_HOSTS := preload("res://Assets/Scripts/Adventure/WorldHosts.gd")

# 常量: hero尺寸 .
const HERO_SIZE := Vector2(150, 176)

# 步子跟移动同步,走一格迈一步 .
const HERO_SPEED_PX := 300.0

# 触摸后紧跟着到的模拟鼠标事件,在这个时间窗里当成同一次手势吞掉，避免一次拖动走两遍 .
const TOUCH_MOUSE_GRACE_MS := 350

# 直走顶怪的八方邻格,被挡的那一步朝哪边，就在哪边找怪（斜着顶也算） .
const AROUND_NEIGHBORS := [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1),
]

# 常量: 摇杆dragthreshold .
const STICK_DRAG_THRESHOLD := 18.0

#endregion 常量 END

#region 变量

# 场景中心 .
@onready var SceneCenter: Control = %SceneCenter

# 战斗中心节点 .
@onready var BattleCenter: CanvasLayer = %BattleCenter

# 其他中心节点 .
@onready var OtherCenter: CanvasLayer = %OtherCenter

# 界面中心节点 .
@onready var UiCenter: CanvasLayer = %UIViewCenter

# 地图裁剪 .
@onready var MapClip: Control = %MapClip

# 地图根 .
@onready var MapRoot: Node2D = %MapRoot

# 地面节点 .
@onready var ground: ColorRect = %Ground

# 迷雾节点 .
@onready var fog: ColorRect = %Fog

# 范围覆盖层节点 .
@onready var RangeOverlay: ColorRect = %RangeOverlay

# 范围边界节点 .
@onready var RangeEdge: ColorRect = %RangeEdge

# 物件层节点 .
@onready var ObjectsLayer: Node2D = %Objects

# 挖掘光晕节点 .
@onready var DigGlow: Node2D = %DigGlow

# 天气雨节点 .
@onready var WeatherRain: ColorRect = %Rain

# 天气雪节点 .
@onready var WeatherSnow: ColorRect = %Snow

# 天气迷雾节点 .
@onready var WeatherFog: ColorRect = %WeatherFog

# 天气云节点 .
@onready var WeatherCloud: ColorRect = %CloudShadow

# 天气闪电节点 .
@onready var WeatherFlash: ColorRect = %WeatherFlash

# 天气台风节点 .
@onready var WeatherTyphoon: ColorRect = %Typhoon

# 世界逻辑与渲染的降频闸门,逻辑每秒一拍，渲染两帧一拍 .
var logicTimer := WORLD_LOGIC_SECONDS

# worldlogicelapsed .
var worldLogicElapsed := 0.0

# 天气层 .
var WeatherLayer = null

# 迷雾与小地图件的引用（创建/装配/收尾归装载器 .
var FogLayer = null

# worldfrozen .
var worldFrozen := false

# 待处理遭遇编号 .
var PendingEncounterId := ""

# roommode .
var RoomMode := false

# snapshot .
var snapshot = null

# 环境桥（第 3 块）,天气/灾害/鸟/鱼的行为与拍子都在模块内 .
var env = null

# 物件视图（第 4 块）,流式/层序/遮挡/揭雾都在模块内 .
var objects = null

# 挖宝透视视图件,透视状态与光晕差量刷新在模块内 .
var dig = null

# 英雄视图（第 5 块）,立绘/走路/描边都在模块内 .
var HeroView = null

# 队伍视图（第 6 块）,编号槽/跟随/切人/编辑面板都在模块内 .
var team = null

# 输入视图（第 7 块）,输入/移动/寻路/镜头都在模块内 .
var InputView = null

# NPC .
var npc = null

# 怪物桥（第 9 块）,执行器/活跃窗/挪格都在模块内 .
var monster = null

# 战斗桥（第 10 块）,宿主/进出战斗/遭遇请求都在模块内 .
var battle = null

# HUDview .
var HudView = null

# 装载器（第 12 块）,装载/层装配/网格/仓库事件都在模块内 .
var loader = null

# 已装载 .
var loaded := false

#endregion 变量 END

#region 方法

#region Godot 原生流程（生命周期与帧更新）

# ====================== 初始化 =================================== .
func _ready() -> void:
	CreateLoaderModule()
	CreateHudModule()
	CreateNpcModule()
	CreateMonsterModule()
	CreateBattleModule()
	CreateEnvModule()
	CreateTeamModule()
	CreateHeroModule()
	CreateObjectModule()
	CreateDigModule()
	CreateInputModule()
	CreateSnapshotModule()
	npc.SetupNpcBrain()
	# UI 场景装载、按钮/摇杆/聊天接线、任务锚点挂接都归 HUD 桥（第 4 步从组合根搬入）。
	HudView.InstallUIScenes()
	var _inputUnit := WORLD_INPUT.new()
	_inputUnit.name = "WorldInput"
	OtherCenter.add_child(_inputUnit)
	battle.RegisterBattleHost()
	Kernel.Events.Subscribe(Topics.BATTLE_STARTED, Callable(battle, "OnBattleStarted"), 0, false, self)
	Kernel.Events.Subscribe(Topics.BATTLE_FINISHED, Callable(battle, "OnBattleFinished"), 0, false, self)
	# 音频域切回世界认"界面已关"而不是"结果已算"：先换场景，再换音乐。
	Kernel.Events.Subscribe(Topics.BATTLE_CLOSED, Callable(battle, "OnBattleClosed"), 0, false, self)
	team.ApplyTeamHudVisibility()
	team.BindTeamSlots()
	InputView.MoveMode = InputView.ReadMoveMode()
	Kernel.Events.Subscribe(Topics.MOVE_MODE_CHANGED, Callable(InputView, "OnMoveModeChanged"), 0, false, self)
	Kernel.Events.Subscribe(Topics.PROFILE_CHANGED, OnProfileChanged, 0, false, self)
	Kernel.Events.Subscribe(Topics.DOOR_TRIGGER_CHANGED, Callable(InputView, "OnDoorTriggerChanged"), 0, false, self)
	Kernel.Events.Subscribe(Topics.DIALOGUE_STARTED, Callable(npc, "OnDialogueStarted"), 0, false, self)
	Kernel.Events.Subscribe(Topics.DIALOGUE_ENDED, Callable(npc, "OnDialogueEnded"), 0, false, self)
	Kernel.Events.Subscribe(Topics.NPC_TALK_REQUESTED, Callable(npc, "OnNpcTalkRequested"), 0, false, self)
	Kernel.Events.Subscribe(Topics.TELEPORT_REQUESTED, OnTeleportRequested, 0, false, self)
	Kernel.Events.Subscribe(Topics.EMOTION_EVENT, Callable(npc, "OnEmotionEvent"), 0, false, self)
	env.SetupDebugPanel(HudView.DebugPanel)
	# 天气件与迷雾/小地图件的创建与 setup 归装载器（层装配）；调用点与时机同旧 _ready。
	loader.AssembleViewLayers()
	HudView.LoadingBegin()
	await loader.LoadWorld()
	loaded = true
	snapshot.Activate()
	team.RefreshFollowers()
	team.RefreshTeamSlotBar()
	if ClockMgr.IsLive():
		loader.clock.StartRun()
	ApplyTestTeleport()
	# 上次战败未处理就下线：进世界直接弹战败界面（复活 / 返回营地）。
	loader.CheckPendingDefeat()
	await HudView.LoadingEnd()
	# BGM 只在世界场景加载完成后启动；登录/选人页保持安静。
	# 开播前按存档里的用户音量应用一次（设置面板拖过就是新值，老档按默认：音乐调低、音效满档）。
	# 进世界音频域 + 按英雄脚下格选曲：地图有音乐区域就放区域曲，没有就放默认曲。
	if AudioMgr.IsLive():
		AUDIO_PREFS.Apply()
		env.StartMusic()

# ====================== 帧更新 ===================================, 镜头每帧锁在英雄脚下那一格,走到哪儿画面跟到哪儿，缩放在常量里 .
func SetWorldFrozen(frozen: bool) -> void:
	worldFrozen = frozen
	for _container in [SceneCenter, OtherCenter, UiCenter]:
		if _container != null and is_instance_valid(_container):
			_container.process_mode = Node.PROCESS_MODE_DISABLED if frozen else Node.PROCESS_MODE_INHERIT


# process .
func _process(delta: float) -> void:
	if worldFrozen:
		return
	Pw("天气闸")
	dig.Tick()
	var _renderStep: float = env.RenderTick(delta)
	if _renderStep > 0.0:
		Pw("天气画面")
		env.RenderVisual(_renderStep)
	Pw("世界逻辑拍")
	# 时钟与排班归 sim（S3）：时钟逐帧吃 delta（与旧 ClockService 同步），
	# 排班的 1Hz 闸在 sim 内部（旧 WORLD_LOGIC_SECONDS 口径）；事件回来走 loader.OnSimEvents。
	if loader.sim != null:
		loader.sim.Tick(delta)
	logicTimer += delta
	if logicTimer >= WORLD_LOGIC_SECONDS:
		logicTimer = 0.0
		worldLogicElapsed += WORLD_LOGIC_SECONDS
		# 情绪层没有独立节点：搭世界逻辑拍衰减/结算（方法未上线时跳过）。
		if AIMgr.IsLive() and AIMgr.Instance.has_method("TickEmotions"):
			AIMgr.Instance.TickEmotions(WORLD_LOGIC_SECONDS)
		# 对话事件单槽过期：只扫有投递记录的黑板；TTL 已在投递时记入黑板。
		if AIMgr.IsLive() and AIMgr.Instance.has_method("ExpireEvents"):
			AIMgr.Instance.ExpireEvents(worldLogicElapsed)
		# 生活条件的数据快照：背包计数 / 任务状态每秒刷一次，不按帧扫仓库。
		npc.AiItemsCache = npc.BuildItemCounts()
		npc.AiQuestsCache = npc.BuildQuestStates()
		Pw("NPC感知")
		# 感知 fear 事件源：英雄接近的边缘检测按世界 1Hz 拍走（逐件判定在 NpcBrain）。
		npc.TickNpcPerception()
		Pw("灾到期")
		env.ExpireDisasters()
		Pw("天气运行时")
		env.UpdateWeatherRuntime()
		Pw("音乐区域")
		env.UpdateMusicRegion()
	if HeroView.HeroToken == null or MapRoot == null or MapClip == null:
		return
	# 听者 = 主角：声音模块据此给所有带位置的音效算近大远小（一次赋值，开销可忽略）。
	if AudioMgr.IsLive():
		AudioMgr.SetListener(HeroView.HeroToken.position)
	Pw("寻路")
	InputView.TickPathJob()
	if _renderStep > 0.0:
		Pw("云")
		env.UpdateClouds(_renderStep)
	Pw("直走输入")
	InputView.TickDirectControl(delta)
	Pw("走路")
	InputView.TickHeroLocomotion(delta)
	HeroView.UpdateHeroWalk(delta)
	team.TickMemberAI(delta)
	npc.TickNpcUnits(delta)
	monster.TickMonsterAI(delta)
	if loader.interaction != null:
		if loader.sim != null:
			loader.sim.TickInteraction()
		else:
			loader.interaction.PollInteractions()
	npc.TickWorldMarkers(delta)
	HeroView.SyncHeroXray()
	Pw("鱼")
	env.TickFish(delta)
	Pw("鸟")
	env.TickBirds(delta)
	Pw("镜头与流式")
	# 小地图按脚下连续位置刷新：点击与直走两种走法都要覆盖，直走时 moving 不一定为真。
	if HeroView.moving or InputView.DirectWalking:
		HudView.UpdateMinimapLive()
	if HeroView.moving:
		objects.RevealFollowingHero()
		objects.UpdateStreaming()
		if _renderStep > 0.0:
			Pw("台风画面")
			env.UpdateTyphoon(_renderStep)
		return
	# 窗口寻路算完才起步：这期间角色停在半格位置，镜头也要停在原地，别先吸回格心。
	# 直走自由移动的镜头跟连续脚点，点击模式仍锁脚下格心。
	if not InputView.FreeCamera and not InputView.SimPathPending():
		if HeroView.HeroController != null and HeroView.HeroController.ActiveKind() == ConstDefine.MOVE_MODE_DIRECT:
			MapRoot.position = InputView.CameraPosForHero()
		else:
			MapRoot.position = InputView.CameraPosFor(HeroView.HeroCell)
		InputView.ClampCamera()
	objects.UpdateStreaming()
	if _renderStep > 0.0:
		Pw("台风画面")
		env.UpdateTyphoon(_renderStep)

# 退出树 .
func _exit_tree() -> void:
	# 跑局快照（B4）：退树写盘必须早于各件 teardown（模块内部先写盘再断订阅）。
	if snapshot != null:
		snapshot.Teardown()
	npc.Teardown()
	monster.Teardown()
	# 世界内核与账本归装载器：清账本 → 解绑服务 → sim 收尾（顺序与旧 _exit_tree 一致）。
	loader.ReleaseWorldCore()
	QuestMgr.Instance.DetachHud()
	if UIMgr.Instance != null:
		UIMgr.Instance.UnregisterScreenHost(VIEW_BATTLE)
	if ClockMgr.IsLive() and loader.clock != null:
		if loader.clock.MinuteChanged.is_connected(OnClockMinuteChanged):
			loader.clock.MinuteChanged.disconnect(OnClockMinuteChanged)
		loader.clock.StopRun()
		if loader.clock.has_method("UnbindSim"):
			loader.clock.UnbindSim()
	HeroView.Teardown()
	team.Teardown()
	# 世界层各归各件：鱼/鸟/流式/灾害/迷雾都归装载器，天气归环境件。
	loader.Teardown()
	env.Teardown()
	objects.Teardown()
	loader.TeardownFogLayer()
	# 音频最后收（文档十-D m）：世界音乐、雨声、战斗残留一起销毁，登录页保持安静。
	# 快照写盘在最前面，这里已经是收尾末段，顺序与施工文档一致。
	if AudioMgr.IsLive():
		AudioMgr.ResetZones()

#endregion Godot 原生流程（生命周期与帧更新） END

#region 模块装配与 Host
# 模块装配,创建顺序即组合根的顺序表 .
func CreateSnapshotModule() -> void:
	snapshot = WORLD_SNAPSHOT.new()
	snapshot.name = "WorldSnapshot"
	add_child(snapshot)
	snapshot.Setup(WORLD_HOSTS.Snapshot(self), RUN_SNAPSHOT.new())

# 创建环境模块 .
func CreateEnvModule() -> void:
	env = WORLD_ENV_BRIDGE.new()
	env.name = "WorldEnvBridge"
	add_child(env)
	env.Setup(WORLD_HOSTS.EnvBridge(self))

# 创建队伍模块 .
func CreateTeamModule() -> void:
	team = WORLD_TEAM_VIEW.new()
	team.name = "WorldTeamView"
	add_child(team)
	# 窄 host：队伍件只拿自己用到的读/写与动作，不拿整个 WorldView。
	team.Setup(WORLD_HOSTS.Team(self))

# 创建英雄模块 .
func CreateHeroModule() -> void:
	HeroView = WORLD_HERO_VIEW.new()
	HeroView.name = "WorldHeroView"
	add_child(HeroView)
	# 窄 host：英雄件只拿自己用到的读/写与动作，不拿整个 WorldView。
	HeroView.Setup(WORLD_HOSTS.Hero(self))


# refreshherospeed宿主 .
func RefreshHeroSpeedHost() -> void:
	if InputView != null and InputView.has_method("RefreshHeroSpeed"):
		InputView.RefreshHeroSpeed()

# 创建物件模块 .
func CreateObjectModule() -> void:
	objects = WORLD_OBJECT_VIEW.new()
	objects.name = "WorldObjectView"
	add_child(objects)
	objects.Setup(WORLD_HOSTS.Objects(self))

# 创建挖掘模块 .
func CreateDigModule() -> void:
	dig = WORLD_DIG_VIEW.new()
	dig.name = "WorldDigView"
	add_child(dig)
	dig.Setup(WORLD_HOSTS.Dig(self))

# 创建输入模块 .
func CreateInputModule() -> void:
	InputView = WORLD_INPUT_VIEW.new()
	InputView.name = "WorldInputView"
	add_child(InputView)
	# 窄 host：状态读/写、依赖对象与动作显式注入，输入件不拿整个 WorldView。
	var _host := WORLD_HOSTS.Input(self)
	InputView.Setup(_host)

# createNPCmodule .
func CreateNpcModule() -> void:
	npc = WORLD_NPC_VIEW.new()
	npc.name = "WorldNpcView"
	add_child(npc)
	# 窄 host：状态读/写、依赖对象与动作显式注入，NPC 件不拿整个 WorldView。
	var _host := WORLD_HOSTS.Npc(self)
	npc.Setup(_host)

# 创建怪物模块 .
func CreateMonsterModule() -> void:
	monster = WORLD_MONSTER_BRIDGE.new()
	monster.name = "WorldMonsterBridge"
	add_child(monster)
	# 窄 host：状态读/写、依赖对象与动作显式注入，怪物件不拿整个 WorldView。
	var _host := WORLD_HOSTS.Monster(self)
	monster.Setup(_host)

# 创建战斗模块 .
func CreateBattleModule() -> void:
	battle = WORLD_BATTLE_BRIDGE.new()
	battle.name = "WorldBattleBridge"
	add_child(battle)
	# 窄 host：状态读/写、依赖对象与动作显式注入，战斗桥不拿整个 WorldView。
	var _host := WORLD_HOSTS.Battle(self)
	battle.Setup(_host)

# createHUDmodule .
func CreateHudModule() -> void:
	HudView = WORLD_HUD_BRIDGE.new()
	HudView.name = "WorldHudBridge"
	add_child(HudView)
	# 窄 host：UI 节点与视图状态仍挂在 WorldView（探针按旧字段名直读），HUD 件只拿读写闭包与动作。
	var _host := WORLD_HOSTS.Hud(self)
	HudView.Setup(_host)

# 创建装载器模块 .
func CreateLoaderModule() -> void:
	loader = WORLD_LOADER.new()
	loader.name = "WorldLoader"
	add_child(loader)
	# 窄 host：装载顺序敏感，只递需要的读/写、依赖对象与动作，装载器不拿整个 WorldView。
	var _host := WORLD_HOSTS.Loader(self)
	loader.Setup(_host)


# 快照取待处理地图路径 .
func SnapshotTakePendingMapPath() -> String:
	if AdventureMgr.Instance == null:
		return ""
	return str(AdventureMgr.Instance.TakePendingMapPath())

# 快照恢复待处理地图路径 .
func SnapshotRestorePendingMapPath(path: String) -> void:
	if AdventureMgr.Instance != null:
		AdventureMgr.Instance.SetPendingMapPath(path)

# snapshotrestore制造能力 .
func SnapshotRestoreCraftCapabilities(values: Variant) -> void:
	if not AdventureMgr.IsLive():
		return
	var _service = AdventureMgr.Instance
	_service.ClearCraftCapabilities()
	if values is Array:
		for _raw in values:
			_service.AddCraftCapability(str(_raw))


# snapshot挖掘state .
func SnapshotDigState() -> Array:
	if loader.sim == null:
		return []
	var _ledger = loader.sim.DigLedger()
	return _ledger.ExportState() if _ledger != null else []


# snapshotrestore挖掘state .
func SnapshotRestoreDigState(values: Variant) -> void:
	if loader.sim == null or not (values is Array):
		return
	var _ledger = loader.sim.DigLedger()
	if _ledger != null:
		_ledger.Setup(values, Callable(loader.sim, "DayNow"))


# envpushevent .
func EnvPushEvent(text: String) -> void:
	HudView.PushEvent(text)
# debugrevealall迷雾 .
func DebugRevealAllFog() -> void:
	if FogLayer != null and FogLayer.has_method("RevealAllDebug"):
		FogLayer.RevealAllDebug()
	if loader.ObjectStream != null:
		loader.ObjectStream.UpdateStreaming(true)
		loader.ObjectStream.RefreshVisibilityAll()
	HudView.UpdateMinimap()


# debug开关free镜头 .
func DebugToggleFreeCamera() -> bool:
	return InputView.ToggleFreeCamera()


# debugfishreport .
func DebugFishReport() -> String:
	var _fish = loader.FishLayer
	if _fish == null:
		return "鱼件未装载"
	var _report: Dictionary = _fish.DebugReport()
	return "鱼[%s]：候选 %d，视野内候选 %d，当前窝 %d，刚起跳 %d 条" % [
		str(_report.get("rev", "?")), int(_report.get("candidates", 0)),
		int(_report.get("inViewCandidates", 0)), int(_report.get("spots", 0)),
		int(_report.get("jumped", 0))]


# 大地图点选,自由镜头时把镜头中心跳到该格，返回是否生效 .
func DebugCenterCamera(cell: Vector2i) -> bool:
	return InputView.CenterCameraOn(cell)


# 大地图路径to .
func BigMapPathTo(cell: Vector2i) -> bool:
	return InputView.BigMapPathTo(cell)




#endregion 模块装配与 Host END

#region 公共入口
# 队伍视图转发（探针与旧内部调用按原名调视图） .
func InputToggleTeamEdit() -> bool:
	return team.InputToggleTeamEdit()

# controlled编号now .
func ControlledIdNow() -> String:
	return team.ControlledId

# inputtextcaptured .
func InputTextCaptured() -> bool:
	return InputView.InputTextCaptured()

# input就绪 .
func InputReady() -> bool:
	return InputView.InputReady()

# 输入切换大地图 .
func InputToggleBigMap() -> bool:
	return InputView.InputToggleBigMap()

# 输入切换任务详情 .
func InputToggleQuestDetail() -> bool:
	return InputView.InputToggleQuestDetail()

# input打开选人 .
func InputOpenCharacter() -> void:
	InputView.InputOpenCharacter()

# input打开天赋 .
func InputOpenTalent() -> void:
	InputView.InputOpenTalent()

# input打开心法 .
func InputOpenHeartMethod() -> void:
	InputView.InputOpenHeartMethod()

# input队伍槽位 .
func InputTeamSlot(index: int) -> bool:
	return InputView.InputTeamSlot(index)

# input交互 .
func InputInteract() -> bool:
	return InputView.InputInteract()

# 输入切换移动范围 .
func InputToggleMoveRange() -> bool:
	return InputView.InputToggleMoveRange()

# input取消 .
func InputCancel() -> bool:
	return InputView.InputCancel()

#endregion 公共入口 END

#region 兼容转发
#region 环境/天气
# 格in雨 .
func CellInRain(cell: Vector2i)-> bool:
	return env.CellInRain(cell)

# 交互件算"走到哪一格"时问视图这一格能不能站,只认网格，不认物件 .
func ApplyLightningStun(center: Vector2i) -> void:
	env.ApplyLightningStun(center)

# on时钟分钟changed .
func OnClockMinuteChanged(hours: float) -> void:
	env.OnClockMinuteChanged(hours)

# isworld单位stunned .
func IsWorldUnitStunned(cell: Vector2i) -> bool:
	return env.IsWorldUnitStunned(cell)

# 时钟game分钟 .
func ClockGameMinute() -> int:
	return env.ClockGameMinute()

#endregion 环境/天气 END

#region 英雄
# onprofilechanged .
func OnProfileChanged(payload: Variant)-> void:
	return HeroView.OnProfileChanged(payload)

# 主角脚下点（立绘底边中点）,环境/物件/小地图按它换算格与画面位置 .
func HeroGroundPoint() -> Vector2:
	if HeroView.HeroToken == null:
		return WORLD_LOGIC.CellCenter(HeroView.HeroCell, loader.MapH, TILE)
	return HeroView.HeroToken.position + Vector2(HERO_SIZE.x * 0.5, HERO_SIZE.y - 6.0)


# 主角光环开关（物件件与光晕探针按原名调视图） .
func SetHeroGlow(on: bool) -> void:
	HeroView.SetHeroGlow(on)

#endregion 英雄 END

#region 输入
# 第二轮业务转发（探针与模块按原名调视图） .
func TryPlayerMove(cell: Vector2i)-> void:
	return InputView.TryPlayerMove(cell)

# on传送请求 .
func OnTeleportRequested(payload: Variant = null)-> void:
	return InputView.OnTeleportRequested(payload)

# sync范围scale .
func SyncRangeScale()-> void:
	return InputView.SyncRangeScale()

# applytest传送 .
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
		InputView.TeleportHero(Vector2i(int(_parts[0]) - 1, int(_parts[1]) - 1))
	# 临时测试：--talk 进图传送后直接按一次 E，方便验对话面板内容/点击。
	if _wantTalk and loader.interaction != null:
		loader.interaction.call_deferred("TryInteractKey", HeroView.HeroCell)

# 移动英雄到 .
func MoveHeroTo(cell: Vector2i) -> void:
	InputView.MoveHeroTo(cell)

# 范围激活now .
func RangeActiveNow() -> bool:
	return InputView.RangeActive

#endregion 输入 END

#region NPC
# AIviewtier .
func AIViewTier(cell: Vector2i, wasNear: bool) -> int:
	return npc.AIViewTier(cell, wasNear)

#endregion NPC END

#region HUD
# 标题文本 .
func TitleText()-> String:
	return HudView.TitleText()

# on时钟daychanged .
func OnClockDayChanged(day: int)-> void:
	return HudView.OnClockDayChanged(day)

#endregion HUD END

#region 装载器
# 交互art矩形 .
func InteractArtRect(obj: Dictionary)-> Rect2:
	return loader.InteractArtRect(obj)

# interaction格walkable .
func InteractionCellWalkable(cell: Vector2i)-> bool:
	return loader.InteractionCellWalkable(cell)

# 交互格中心 .
func InteractCellCenter(cell: Vector2)-> Vector2:
	return loader.InteractCellCenter(cell)

# 交互格在 .
func InteractCellAt(world: Vector2)-> Vector2i:
	return loader.InteractCellAt(world)

# 挖掘地面 .
func DigGround()-> void:
	return loader.DigGround()

# nearest打开格 .
func NearestOpenCell(cell: Vector2i)-> Vector2i:
	return loader.NearestOpenCell(cell)

# on返回 .
func OnBack()-> void:
	return loader.OnBack()

# endrunand返回 .
func EndRunAndBack()-> void:
	await loader.EndRunAndBack()


# revive在start .
func ReviveAtStart() -> void:
	loader.ReviveAtStart()

# 应用房间模式 .
func ApplyRoomMode()-> void:
	return loader.ApplyRoomMode()

# find路径 .
func FindPath(from: Vector2i, to: Vector2i) -> Array:
	return loader.FindPath(from, to)

# 刷出物件 .
func SpawnObject(kind: StringName, cell: Vector2i, data: Dictionary = {}) -> bool:
	return loader.SpawnObject(kind, cell, data)

# despawn物件 .
func DespawnObject(cell: Vector2i) -> bool:
	return loader.DespawnObject(cell)

#endregion 装载器 END

#endregion 兼容转发 END

#region 显示与调试辅助
# 卡帧记录器的分段打点,记一笔"上一段到此结束,现在起是这一段" .
func Pw(label: String) -> void:
	var _perf: Variant = Kernel.Perf
	if _perf == null:
		return
	_perf.Lap(label)

# fit贴图 .
func FitTexture(controlSize: Vector2, texture: Texture2D, offset: Vector2) -> Rect2:
	return WORLD_LOGIC.FitTexture(controlSize, texture, offset)

# 英雄位置 .
func HeroPos(cell: Vector2i) -> Vector2:
	return WORLD_LOGIC.HeroPos(cell, loader.MapH, TILE, HERO_SIZE)


# 格中心world .
func CellCenterWorld(cell: Vector2i) -> Vector2:
	return WORLD_LOGIC.CellCenter(cell, loader.MapH, TILE)


# 1 游戏小时 = 现实 15 秒 .
func GameHours() -> float:
	if loader.sim == null:
		return 0.0
	return float(loader.sim.GameHours())

# hero格now .
func HeroCellNow() -> Vector2i:
	return HeroView.HeroCell

#endregion 显示与调试辅助 END

#endregion 方法 END
