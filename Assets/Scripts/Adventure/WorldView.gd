extends Control

# 世界主场景,等距地表由 shader 平铺,森林长树,城镇是房子,矿与资源和怪物用立绘
#region 常量
# 世界逻辑静态工具脚本,提供格坐标与贴图适配等纯计算
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")

# 瓦片宽度,单位像素
const TILE_W := 176.0

# 瓦片高度,单位像素
const TILE_H := 88.0

# 单块瓦片的宽高向量
const TILE := Vector2(TILE_W, TILE_H)

# 镜头默认缩放
const CAMERA_ZOOM := 0.50

# 镜头允许的最小缩放
const CAMERA_ZOOM_MIN := 0.30

# 镜头允许的最大缩放
const CAMERA_ZOOM_MAX := 0.90

# 每次调整镜头的缩放倍率
const CAMERA_ZOOM_STEP := 1.10

# 英雄一次可移动的格数半径
const MOVE_RANGE := 10

# 世界逻辑一拍,排班与天灾到期和天气位置检测都按现实秒走,不跟帧
const WORLD_LOGIC_SECONDS := 1.0

# 点击寻路时视野矩形每边额外多取的格数
const PATH_WINDOW_MARGIN := 5

# 点击寻路每帧最多可用的微秒数
const PATH_STEP_BUDGET_US := 3500

# 音频偏好脚本,负责按存档音量一次性应用设置
const AUDIO_PREFS := preload("res://Assets/Scripts/Audio/AudioPrefs.gd")

# 世界输入节点脚本,接收点击与拖动摇杆等输入
const WORLD_INPUT := preload("res://Assets/Scripts/Adventure/WorldInput.gd")
# NPC 关系调试面板
const DEBUG_RELATION_PANEL := preload("res://Assets/Scripts/UI/DebugNpcRelationPanel.gd")

# 战斗界面的注册标识
const VIEW_BATTLE := &"battle"

# 跑局快照脚本,负责单局状态写盘与恢复
const RUN_SNAPSHOT := preload("res://Assets/Scripts/Adventure/RunSnapshot.gd")

# 世界快照脚本,负责世界层状态保存与恢复
const WORLD_SNAPSHOT := preload("res://Assets/Scripts/Adventure/WorldSnapshot.gd")

# 环境桥,负责天气与灾害和鸟和鱼与排班的接线以及拍子和调试入口
const WORLD_ENV_BRIDGE := preload("res://Assets/Scripts/Adventure/WorldEnvBridge.gd")

# 物件视图,负责地图物件与英雄立绘显示
const WORLD_OBJECT_VIEW := preload("res://Assets/Scripts/Adventure/WorldObjectView.gd")

# 挖宝透视视图,负责透视开关状态与光晕差量刷新
const WORLD_DIG_VIEW := preload("res://Assets/Scripts/Adventure/WorldDigView.gd")

# 英雄视图,负责立绘三层与走路和光晕及透视描边和重建
const WORLD_HERO_VIEW := preload("res://Assets/Scripts/Adventure/WorldHeroView.gd")

# 队伍视图,负责编号槽与跟随和切人与队伍行为及编辑面板
const WORLD_TEAM_VIEW := preload("res://Assets/Scripts/Adventure/WorldTeamView.gd")

# 输入视图,负责点地与摇杆和键盘和移动范围与寻路任务及镜头
const WORLD_INPUT_VIEW := preload("res://Assets/Scripts/Adventure/WorldInputView.gd")

# NPC 视图,负责 NPC 行为与对话
const WORLD_NPC_VIEW := preload("res://Assets/Scripts/Adventure/WorldNpcView.gd")

# 怪物桥,负责执行器门面与活跃窗和挪格与目标
const WORLD_MONSTER_BRIDGE := preload("res://Assets/Scripts/Adventure/WorldMonsterBridge.gd")

# 战斗桥,负责战斗宿主与进出战斗和遭遇请求
const WORLD_BATTLE_BRIDGE := preload("res://Assets/Scripts/Adventure/WorldBattleBridge.gd")

# HUD 桥,负责界面场景装载与 HUD 接线
const WORLD_HUD_BRIDGE := preload("res://Assets/Scripts/Adventure/WorldHudBridge.gd")

# 装载器,负责装载与地图选项和层装配与网格和仓库事件及刷拆入口
const WORLD_LOADER := preload("res://Assets/Scripts/Adventure/WorldLoader.gd")

# 世界视图 host 构造脚本,为各模块提供窄接口字典
const WORLD_HOSTS := preload("res://Assets/Scripts/Adventure/WorldHosts.gd")

# 英雄立绘尺寸,单位像素
const HERO_SIZE := Vector2(150, 176)

# 英雄每秒移动像素速度,走一格迈一步
const HERO_SPEED_PX := 300.0

# 触摸后紧跟到达的模拟鼠标事件在这段时间内视为同一次手势吞掉,避免一次拖动走两遍
const TOUCH_MOUSE_GRACE_MS := 350

# 直走顶怪时检查的八方邻格,被挡的那一步朝哪边就在哪边找怪,斜着顶也算
const AROUND_NEIGHBORS := [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1),
]

# 摇杆拖动的阈值距离,单位像素
const STICK_DRAG_THRESHOLD := 18.0

#endregion 常量 END

#region 变量

# 场景中心容器,挂地图与场景内容
@onready var SceneCenter: Control = %SceneCenter

# 战斗界面所在的画布层
@onready var BattleCenter: CanvasLayer = %BattleCenter

# 其他浮层所在的画布层
@onready var OtherCenter: CanvasLayer = %OtherCenter

# HUD 界面所在的画布层
@onready var UiCenter: CanvasLayer = %UIViewCenter

# 地图显示区域的裁剪控件
@onready var MapClip: Control = %MapClip

# 地图根节点,存放偏移后的地表与物件
@onready var MapRoot: Node2D = %MapRoot

# 地表着色器的承载节点
@onready var ground: ColorRect = %Ground

# 迷雾遮罩节点
@onready var fog: ColorRect = %Fog

# 移动范围覆盖层节点
@onready var RangeOverlay: ColorRect = %RangeOverlay

# 移动范围边界节点
@onready var RangeEdge: ColorRect = %RangeEdge

# 物件层的父节点
@onready var ObjectsLayer: Node2D = %Objects

# 挖掘光晕的绘制节点
@onready var DigGlow: Node2D = %DigGlow

# 天气雨效节点
@onready var WeatherRain: ColorRect = %Rain

# 天气雪效节点
@onready var WeatherSnow: ColorRect = %Snow

# 天气迷雾节点
@onready var WeatherFog: ColorRect = %WeatherFog

# 云影节点
@onready var WeatherCloud: ColorRect = %CloudShadow

# 闪电节点
@onready var WeatherFlash: ColorRect = %WeatherFlash

# 台风节点
@onready var WeatherTyphoon: ColorRect = %Typhoon

# 世界逻辑拍计时器,逻辑按固定现实秒数一拍,渲染由环境桥降频
var logicTimer := WORLD_LOGIC_SECONDS

# 世界逻辑已走过的时间,单位秒,用于对话事件过期判定
var worldLogicElapsed := 0.0

# 天气层的引用
var WeatherLayer = null

# 迷雾件与小地图件的引用,创建与装配和收尾都归装载器
var FogLayer = null

# 世界是否被冻结,冻结时场景节点停止处理
var worldFrozen := false

# 建筑内景已打开的现实秒数, 超过 30 秒外面没人看得见, NPC 与怪物模拟停掉
var interiorOpenSeconds := 0.0
# 内景打开多久后冻结外面的人, 30 秒内照常模拟, 玩家能看见人进出
const INTERIOR_FREEZE_AFTER := 30.0

# 待处理的遭遇编号
var PendingEncounterId := ""

# 是否处于房间模式
var RoomMode := false

# 跑局快照件的引用
var snapshot = null

# 环境桥,天气与灾害和鸟和鱼的行为与拍子都在模块内
var env = null

# 物件视图,流式与层序和遮挡和揭雾都在模块内
var objects = null

# 挖宝透视视图,透视状态与光晕差量刷新在模块内
var dig = null

# 英雄视图,立绘与走路和描边都在模块内
var HeroView = null

# 队伍视图,编号槽与跟随和切人和编辑面板都在模块内
var team = null

# 输入视图,输入与移动和寻路和镜头都在模块内
var InputView = null

# NPC 视图件的引用
var npc = null

# 怪物桥,执行器与活跃窗和挪格都在模块内
var monster = null

# 战斗桥,宿主与进出战斗和遭遇请求都在模块内
var battle = null

# HUD 桥件的引用
var HudView = null

# 装载器,装载与层装配和网格和仓库事件都在模块内
var loader = null

# 世界是否已经装载完成
var loaded := false

#endregion 变量 END

#region 方法

#region Godot 原生流程(生命周期与帧更新)

# 初始化,按组合根顺序创建各模块并装载世界与界面
func _ready() -> void:
	CreateLoaderModule()
	CreateHudModule()
	CreateNpcModule()
	CreateMonsterModule()
	CreateBattleModule()
	# 依次创建环境与队伍和英雄和物件以及挖掘与输入和快照模块
	CreateEnvModule()
	CreateTeamModule()
	CreateHeroModule()
	CreateObjectModule()
	CreateDigModule()
	CreateInputModule()
	CreateSnapshotModule()
	npc.SetupNpcBrain()
	# UI 场景装载与按钮和摇杆及聊天接线与任务锚点挂接都归 HUD 桥
	HudView.InstallUIScenes()
	# 世界输入节点,挂到其他中心节点下接管点击与摇杆
	var _inputUnit := WORLD_INPUT.new()
	_inputUnit.name = "WorldInput"
	OtherCenter.add_child(_inputUnit)
	battle.RegisterBattleHost()
	Kernel.Events.Subscribe(Topics.BATTLE_STARTED, Callable(battle, "OnBattleStarted"), 0, false, self)
	Kernel.Events.Subscribe(Topics.BATTLE_FINISHED, Callable(battle, "OnBattleFinished"), 0, false, self)
	# 音频域切回世界认"界面已关"而不是"结果已算",先换场景再换音乐
	Kernel.Events.Subscribe(Topics.BATTLE_CLOSED, Callable(battle, "OnBattleClosed"), 0, false, self)
	team.ApplyTeamHudVisibility()
	team.BindTeamSlots()
	InputView.MoveMode = InputView.ReadMoveMode()
	Kernel.Events.Subscribe(Topics.MOVE_MODE_CHANGED, Callable(InputView, "OnMoveModeChanged"), 0, false, self)
	Kernel.Events.Subscribe(Topics.PROFILE_CHANGED, OnProfileChanged, 0, false, self)
	# 订阅门触发器与对话和传送等事件,并挂接调试面板
	Kernel.Events.Subscribe(Topics.DOOR_TRIGGER_CHANGED, Callable(InputView, "OnDoorTriggerChanged"), 0, false, self)
	Kernel.Events.Subscribe(Topics.DIALOGUE_STARTED, Callable(npc, "OnDialogueStarted"), 0, false, self)
	Kernel.Events.Subscribe(Topics.DIALOGUE_ENDED, Callable(npc, "OnDialogueEnded"), 0, false, self)
	Kernel.Events.Subscribe(Topics.NPC_TALK_REQUESTED, Callable(npc, "OnNpcTalkRequested"), 0, false, self)
	Kernel.Events.Subscribe(Topics.TELEPORT_REQUESTED, OnTeleportRequested, 0, false, self)
	Kernel.Events.Subscribe(Topics.EMOTION_EVENT, Callable(npc, "OnEmotionEvent"), 0, false, self)
	# 建筑/洞进入请求：点建筑进全屏内景占位界面（按在屋名单刷 NPC）
	Kernel.Events.Subscribe(Topics.ROOM_ENTER_REQUESTED, OnRoomEnterRequested, 0, false, self)
	env.SetupDebugPanel(HudView.DebugPanel)
	# NPC 关系调试面板: 正式游戏不可见, 按 F10 开关
	CreateDebugRelationPanel()
	# 天气件与迷雾和小地图件的创建与 setup 归装载器的层装配,调用方与时机与旧流程一致
	loader.AssembleViewLayers()
	HudView.LoadingBegin()
	var worldReady: bool = await loader.LoadWorld()
	if not worldReady:
		return
	loaded = true
	snapshot.markPlaying()
	if snapshot.snapshotEnabled and not snapshot.RoomMode():
		Kernel.exitSaveHandler = saveForExit
		Kernel.exitCancelHandler = cancelExitSave
	# 世界数据装载完成,激活快照并刷新队伍显示
	snapshot.Activate()
	team.RefreshFollowers()
	team.RefreshTeamSlotBar()
	if ClockMgr.IsLive():
		loader.clock.StartRun()
	ApplyTestTeleport()
	# 上次战败未处理就下线,进世界直接弹战败界面,可选复活或返回营地
	loader.CheckPendingDefeat()
	await HudView.LoadingEnd()
	# BGM 只在世界场景加载完成后启动,登录与选人页保持安静
	# 开播前按存档里的用户音量应用一次,设置面板改过就是新值,老档用默认值,音乐调低且音效满档
	# 进入世界音频域并按英雄脚下格选曲,地图有音乐区域就放区域曲,没有就放默认曲
	if AudioMgr.IsLive():
		AUDIO_PREFS.Apply()
		env.StartMusic()

# 帧更新,逐帧推进逻辑与渲染,镜头锁在英雄所在格附近
func SetWorldFrozen(frozen: bool) -> void:
	worldFrozen = frozen
	# 依次冻结或恢复三个画布中心的处理模式
	for _container in [SceneCenter, OtherCenter, UiCenter]:
		if _container != null and is_instance_valid(_container):
			_container.process_mode = Node.PROCESS_MODE_DISABLED if frozen else Node.PROCESS_MODE_INHERIT


# 每帧更新世界逻辑拍与角色移动和镜头跟随
func _process(delta: float) -> void:
	if worldFrozen:
		return
	# 内景开着的秒数累计, 到 30 秒外面的人停摆
	if UIMgr.IsLive() and UIMgr.Instance.IsViewOpen(&"buildingInterior"):
		interiorOpenSeconds += delta
	else:
		interiorOpenSeconds = 0.0
	Pw("天气闸")
	dig.Tick()
	# 环境桥给出的渲染步长,大于零时本帧才更新画面
	var _renderStep: float = env.RenderTick(delta)
	if _renderStep > 0.0:
		Pw("天气画面")
		env.RenderVisual(_renderStep)
	Pw("世界逻辑拍")
	# 时钟与排班归 sim,时钟逐帧吃 delta,与旧时钟服务保持同步,
	# 排班的每秒闸在 sim 内部,事件回来走装载器的回调
	if loader.sim != null:
		loader.sim.Tick(delta)
	logicTimer += delta
	if logicTimer >= WORLD_LOGIC_SECONDS:
		logicTimer = 0.0
		worldLogicElapsed += WORLD_LOGIC_SECONDS
		# 情绪层没有独立节点,搭世界逻辑拍做衰减与结算,方法未上线时跳过
		if AIMgr.IsLive() and AIMgr.Instance.has_method("TickEmotions"):
			AIMgr.Instance.TickEmotions(WORLD_LOGIC_SECONDS)
		# 对话事件单槽过期,只扫有投递记录的黑板,TTL 已在投递时记入黑板
		if AIMgr.IsLive() and AIMgr.Instance.has_method("ExpireEvents"):
			AIMgr.Instance.ExpireEvents(worldLogicElapsed)
		# 生活条件的数据快照,背包计数与任务状态每秒刷一次,不按帧扫仓库
		npc.AiItemsCache = npc.BuildItemCounts()
		npc.AiQuestsCache = npc.BuildQuestStates()
		Pw("NPC感知")
		# 感知 fear 事件源,英雄接近的边缘检测按世界每秒一拍走,逐件判定在 NpcBrain
		npc.TickNpcPerception()
		Pw("灾到期")
		env.ExpireDisasters()
		Pw("天气运行时")
		env.UpdateWeatherRuntime()
		Pw("音乐区域")
		env.UpdateMusicRegion()
	if HeroView.HeroToken == null or MapRoot == null or MapClip == null:
		return
	# 听者设为主角,声音模块据此给带位置的音效算远近衰减,一次赋值开销可忽略
	if AudioMgr.IsLive():
		AudioMgr.SetListener(HeroView.HeroToken.position)
	Pw("寻路")
	InputView.TickPathJob()
	# 按渲染拍更新云影,随后进入直走输入与角色移动
	if _renderStep > 0.0:
		Pw("云")
		env.UpdateClouds(_renderStep)
	Pw("直走输入")
	InputView.TickDirectControl(delta)
	Pw("走路")
	InputView.TickHeroLocomotion(delta)
	HeroView.UpdateHeroWalk(delta)
	# 各模块逐帧推进队员与 NPC 和怪物行为,并轮询交互
	team.TickMemberAI(delta)
	# 内景开着且超过 30 秒时外面的人停摆, 时钟天气照走, 关内景时再一次性对齐
	if not InteriorPeopleFrozen():
		npc.TickNpcUnits(delta)
		monster.TickMonsterAI(delta)
	if loader.interaction != null:
		if loader.sim != null:
			loader.sim.TickInteraction()
		else:
			loader.interaction.PollInteractions()
	npc.TickWorldMarkers(delta)
	# 同步英雄透视描边并推进鱼群和鸟群,最后准备镜头与流式
	HeroView.SyncHeroXray()
	Pw("鱼")
	env.TickFish(delta)
	Pw("鸟")
	env.TickBirds(delta)
	Pw("镜头与流式")
	# 小地图按脚下连续位置刷新,点击与直走两种走法都要覆盖,直走时 moving 不一定为真
	if HeroView.moving or InputView.DirectWalking:
		HudView.UpdateMinimapLive()
	if HeroView.moving:
		objects.RevealFollowingHero()
		objects.UpdateStreaming()
		if _renderStep > 0.0:
			Pw("台风画面")
			env.UpdateTyphoon(_renderStep)
		return
	# 窗口寻路算完才起步,这期间角色停在半格位置,镜头也要停在原地,别先吸回格心
	# 直走自由移动的镜头跟连续脚点,点击模式仍锁脚下格心
	if not InputView.FreeCamera and not InputView.SimPathPending():
		if HeroView.HeroController != null and HeroView.HeroController.ActiveKind() == ConstDefine.MOVE_MODE_DIRECT:
			MapRoot.position = InputView.CameraPosForHero()
		else:
			MapRoot.position = InputView.CameraPosFor(HeroView.HeroCell)
		InputView.ClampCamera()
	# 镜头定位完成后更新流式物件与台风画面
	objects.UpdateStreaming()
	if _renderStep > 0.0:
		Pw("台风画面")
		env.UpdateTyphoon(_renderStep)

# 退出场景树时依次收尾各模块并释放世界资源
func saveForExit() -> bool:
	if not loaded or snapshot == null or not snapshot.snapshotEnabled or snapshot.RoomMode() or snapshot.runEnded:
		Kernel.exitCancelHandler = Callable()
		return true
	SetWorldFrozen(true)
	if QuestMgr.IsLive():
		QuestMgr.Instance.PersistCharacterProgress()
	Kernel.Saves.MarkDirty()
	if snapshot.saveForExit():
		return true
	SetWorldFrozen(false)
	if UIMgr.IsLive():
		UIMgr.Instance.Toast("退出进度保存失败，请重试")
	return false


func cancelExitSave() -> void:
	var exitResumeStore = load("res://Assets/Scripts/Adventure/ExitResumeStore.gd")
	exitResumeStore.clear(Kernel.Account.AuthUid(), Kernel.Roster.CurrentId())
	SetWorldFrozen(false)
	if UIMgr.IsLive():
		UIMgr.Instance.Toast("退出存档未完成，请检查网络后重试")


func _exit_tree() -> void:
	if Kernel.exitSaveHandler == saveForExit:
		Kernel.exitSaveHandler = Callable()
		Kernel.exitCancelHandler = Callable()
	# 跑局快照退树写盘必须早于各件收尾,模块内部先写盘再断订阅
	if snapshot != null:
		snapshot.Teardown()
	npc.Teardown()
	monster.Teardown()
	# 世界内核与账本归装载器,先清账本再解绑服务再收尾 sim,顺序与旧退出流程一致
	loader.ReleaseWorldCore()
	QuestMgr.Instance.DetachHud()
	if UIMgr.Instance != null:
		UIMgr.Instance.UnregisterScreenHost(VIEW_BATTLE)
	# 时钟仍在运行时断开分钟回调并停止本局
	if ClockMgr.IsLive() and loader.clock != null:
		if loader.clock.MinuteChanged.is_connected(OnClockMinuteChanged):
			loader.clock.MinuteChanged.disconnect(OnClockMinuteChanged)
		loader.clock.StopRun()
		if loader.clock.has_method("UnbindSim"):
			loader.clock.UnbindSim()
	HeroView.Teardown()
	team.Teardown()
	# 世界层各归各件,鱼与鸟和流式与灾害与迷雾都归装载器,天气归环境件
	loader.Teardown()
	env.Teardown()
	objects.Teardown()
	loader.TeardownFogLayer()
	# 音频最后收,世界音乐与雨声和战斗残留一起销毁,登录页保持安静
	# 快照写盘放在最前面。这里已经是收尾阶段，顺序保持不变。
	if AudioMgr.IsLive():
		AudioMgr.ResetZones()

#endregion Godot 原生流程(生命周期与帧更新) END

#region 模块装配与 Host
# 模块装配,创建顺序即组合根的顺序表
func CreateSnapshotModule() -> void:
	snapshot = WORLD_SNAPSHOT.new()
	snapshot.name = "WorldSnapshot"
	add_child(snapshot)
	snapshot.Setup(WORLD_HOSTS.Snapshot(self), RUN_SNAPSHOT.forCurrentCharacter(true))

# 创建环境桥并注入窄 host,负责天气与灾害等环境表现
func CreateEnvModule() -> void:
	env = WORLD_ENV_BRIDGE.new()
	env.name = "WorldEnvBridge"
	add_child(env)
	env.Setup(WORLD_HOSTS.EnvBridge(self))

# 创建队伍视图并注入窄 host,负责英雄队伍槽与跟随
func CreateTeamModule() -> void:
	team = WORLD_TEAM_VIEW.new()
	team.name = "WorldTeamView"
	add_child(team)
	# 窄 host,队伍件只拿自己用到的读写与动作,不拿整个 WorldView
	team.Setup(WORLD_HOSTS.Team(self))

# 创建英雄视图并注入窄 host,负责立绘与走路表现
func CreateHeroModule() -> void:
	HeroView = WORLD_HERO_VIEW.new()
	HeroView.name = "WorldHeroView"
	add_child(HeroView)
	# 窄 host,英雄件只拿自己用到的读写与动作,不拿整个 WorldView
	HeroView.Setup(WORLD_HOSTS.Hero(self))


# 刷新英雄移动速度的 host 转发,转给输入视图处理
func RefreshHeroSpeedHost() -> void:
	if InputView != null and InputView.has_method("RefreshHeroSpeed"):
		InputView.RefreshHeroSpeed()

# 创建物件视图并注入窄 host,负责流式与层序和遮挡
func CreateObjectModule() -> void:
	objects = WORLD_OBJECT_VIEW.new()
	objects.name = "WorldObjectView"
	add_child(objects)
	objects.Setup(WORLD_HOSTS.Objects(self))

# 创建挖宝透视视图并注入窄 host,负责透视与光晕
func CreateDigModule() -> void:
	dig = WORLD_DIG_VIEW.new()
	dig.name = "WorldDigView"
	add_child(dig)
	dig.Setup(WORLD_HOSTS.Dig(self))

# 创建输入视图并注入窄 host,负责点地与摇杆和镜头
func CreateInputModule() -> void:
	InputView = WORLD_INPUT_VIEW.new()
	InputView.name = "WorldInputView"
	add_child(InputView)
	# 窄 host,状态读写与依赖对象和动作显式注入,输入件不拿整个 WorldView
	var _host := WORLD_HOSTS.Input(self)
	InputView.Setup(_host)

# 创建 NPC 视图并注入窄 host,负责 NPC 行为与对话
func CreateNpcModule() -> void:
	npc = WORLD_NPC_VIEW.new()
	npc.name = "WorldNpcView"
	add_child(npc)
	# 窄 host,状态读写与依赖对象和动作显式注入,NPC 件不拿整个 WorldView
	var _host := WORLD_HOSTS.Npc(self)
	npc.Setup(_host)

# 创建怪物桥并注入窄 host,负责怪物执行器与活跃窗
func CreateMonsterModule() -> void:
	monster = WORLD_MONSTER_BRIDGE.new()
	monster.name = "WorldMonsterBridge"
	add_child(monster)
	# 窄 host,状态读写与依赖对象和动作显式注入,怪物件不拿整个 WorldView
	var _host := WORLD_HOSTS.Monster(self)
	monster.Setup(_host)

# 创建战斗桥并注入窄 host,负责战斗宿主与遭遇请求
func CreateBattleModule() -> void:
	battle = WORLD_BATTLE_BRIDGE.new()
	battle.name = "WorldBattleBridge"
	add_child(battle)
	# 窄 host,状态读写与依赖对象和动作显式注入,战斗桥不拿整个 WorldView
	var _host := WORLD_HOSTS.Battle(self)
	battle.Setup(_host)

# 创建 HUD 桥并注入窄 host,负责界面场景与按钮接线
func CreateHudModule() -> void:
	HudView = WORLD_HUD_BRIDGE.new()
	HudView.name = "WorldHudBridge"
	add_child(HudView)
	# 窄接口 host。UI 节点和视图状态还挂在 WorldView 上，测试按旧字段名直接读；HUD 只拿读写闭包和动作。
	var _host := WORLD_HOSTS.Hud(self)
	HudView.Setup(_host)

# 创建装载器并注入窄 host,负责装载与层装配和网格
func CreateLoaderModule() -> void:
	loader = WORLD_LOADER.new()
	loader.name = "WorldLoader"
	add_child(loader)
	# 窄 host,装载顺序敏感,只递需要的读写与依赖对象和动作,装载器不拿整个 WorldView
	var _host := WORLD_HOSTS.Loader(self)
	loader.Setup(_host)


# 快照取出待处理的地图路径
func SnapshotTakePendingMapPath() -> String:
	if AdventureMgr.Instance == null:
		return ""
	return str(AdventureMgr.Instance.TakePendingMapPath())

# 快照恢复待处理的地图路径
func SnapshotRestorePendingMapPath(path: String) -> void:
	if AdventureMgr.Instance != null:
		AdventureMgr.Instance.SetPendingMapPath(path)

# 快照恢复制造能力列表,先清空再逐条写入
func SnapshotRestoreCraftCapabilities(values: Variant) -> void:
	if not AdventureMgr.IsLive():
		return
	# 冒险管理器的单例引用,用于读写制造能力
	var _service = AdventureMgr.Instance
	_service.ClearCraftCapabilities()
	if values is Array:
		# 逐条把传入的能力名写入制造能力列表
		for _raw in values:
			_service.AddCraftCapability(str(_raw))


# 快照导出挖掘状态数组
# 各 AI 库的运行时数值, 存进跑局快照（只存值, 不存规则）。
# 挂 NPC 关系调试面板（隐藏, F10 开关, 只读）
func CreateDebugRelationPanel() -> void:
	var _panel: Control = DEBUG_RELATION_PANEL.new()
	_panel.name = "DebugNpcRelationPanel"
	_panel.visible = false
	UiCenter.add_child(_panel)


func SnapshotAiLibraries() -> Dictionary:
	if not AIMgr.IsLive() or AIMgr.Instance == null:
		return {}
	if not AIMgr.Instance.has_method("ExportLibrariesState"):
		return {}
	var _raw: Variant = AIMgr.Instance.ExportLibrariesState()
	return _raw if _raw is Dictionary else {}


# 从跑局快照还原各 AI 库的运行时数值; 没有存档时由装载期保持初始状态。
func SnapshotRestoreAiLibraries(state: Variant) -> void:
	if not AIMgr.IsLive() or AIMgr.Instance == null:
		return
	if not AIMgr.Instance.has_method("ImportLibrariesState"):
		return
	AIMgr.Instance.ImportLibrariesState(state if state is Dictionary else {})


func SnapshotDigState() -> Array:
	if loader.sim == null:
		return []
	# 取出模拟器的挖掘账本
	var _ledger = loader.sim.DigLedger()
	return _ledger.ExportState() if _ledger != null else []


# 快照恢复挖掘状态数组
func SnapshotRestoreDigState(values: Variant) -> void:
	if loader.sim == null or not (values is Array):
		return
	# 取出模拟器的挖掘账本用于恢复
	var _ledger = loader.sim.DigLedger()
	if _ledger != null:
		_ledger.Setup(values, Callable(loader.sim, "DayNow"))


# 环境桥推送界面事件到 HUD
func EnvPushEvent(text: String) -> void:
	HudView.PushEvent(text)
# 调试用揭开全部迷雾,并刷新流式与可见性
func DebugRevealAllFog() -> void:
	if FogLayer != null and FogLayer.has_method("RevealAllDebug"):
		FogLayer.RevealAllDebug()
	if loader.ObjectStream != null:
		loader.ObjectStream.UpdateStreaming(true)
		loader.ObjectStream.RefreshVisibilityAll()
	HudView.UpdateMinimap()


# 调试用开关自由镜头,返回切换后的状态
func DebugToggleFreeCamera() -> bool:
	return InputView.ToggleFreeCamera()


# 调试用输出鱼件状态报告
func DebugFishReport() -> String:
	# 取出鱼群层实例用于输出调试报告
	var _fish = loader.FishLayer
	if _fish == null:
		return "鱼件未装载"
	# 鱼群层返回的状态字典
	var _report: Dictionary = _fish.DebugReport()
	return "鱼[%s]：候选 %d，视野内候选 %d，当前窝 %d，刚起跳 %d 条" % [
		str(_report.get("rev", "?")), int(_report.get("candidates", 0)),
		int(_report.get("inViewCandidates", 0)), int(_report.get("spots", 0)),
		int(_report.get("jumped", 0))]


# 大地图点选,自由镜头时把镜头中心跳到该格,返回是否生效
func DebugCenterCamera(cell: Vector2i) -> bool:
	return InputView.CenterCameraOn(cell)


# 大地图点选后让英雄寻路到目标格
func BigMapPathTo(cell: Vector2i) -> bool:
	return InputView.BigMapPathTo(cell)




#endregion 模块装配与 Host END

#region 公共入口
# 队伍视图转发。测试和旧的内部调用按原名调视图。
func InputToggleTeamEdit() -> bool:
	return team.InputToggleTeamEdit()

# 当前受控英雄的编号
func ControlledIdNow() -> String:
	return team.ControlledId

# 输入框是否正在捕获文字
func InputTextCaptured() -> bool:
	return InputView.InputTextCaptured()

# 输入视图是否已就绪
func InputReady() -> bool:
	return InputView.InputReady()

# 转发输入视图切换大地图
func InputToggleBigMap() -> bool:
	return InputView.InputToggleBigMap()

# 转发输入视图切换任务详情
func InputToggleQuestDetail() -> bool:
	return InputView.InputToggleQuestDetail()

# 转发输入视图打开选人界面
func InputOpenCharacter() -> void:
	InputView.InputOpenCharacter()

# 转发输入视图打开天赋界面
func InputOpenTalent() -> void:
	InputView.InputOpenTalent()

# 转发输入视图打开心法界面
func InputOpenHeartMethod() -> void:
	InputView.InputOpenHeartMethod()

# 转发输入视图切换到指定队伍槽位
func InputTeamSlot(index: int) -> bool:
	return InputView.InputTeamSlot(index)

# 转发输入视图执行一次交互
func InputInteract() -> bool:
	return InputView.InputInteract()

# 转发输入视图切换移动范围显示
func InputToggleMoveRange() -> bool:
	return InputView.InputToggleMoveRange()

# 转发输入视图执行取消操作
func InputCancel() -> bool:
	return InputView.InputCancel()

#endregion 公共入口 END

#region 兼容转发
#region 环境/天气
# 判断某格是否处在降雨中
func CellInRain(cell: Vector2i)-> bool:
	return env.CellInRain(cell)

# 交互件算"走到哪一格"时询问视图该格能否站立,只认网格不认物件
func ApplyLightningStun(center: Vector2i) -> void:
	env.ApplyLightningStun(center)

# 时钟分钟变化时通知环境桥
func OnClockMinuteChanged(hours: float) -> void:
	env.OnClockMinuteChanged(hours)

# 判断世界单位是否处于眩晕状态
func IsWorldUnitStunned(cell: Vector2i) -> bool:
	return env.IsWorldUnitStunned(cell)

# 当前游戏时钟的总分钟数
func ClockGameMinute() -> int:
	return env.ClockGameMinute()

#endregion 环境/天气 END

#region 英雄
# 存档变化时通知英雄视图刷新
func OnProfileChanged(payload: Variant)-> void:
	HeroView.OnProfileChanged(payload)

# 主角脚下点,取立绘底边中点,环境与物件和小地图按它换算格与画面位置
func HeroGroundPoint() -> Vector2:
	if HeroView.HeroToken == null:
		return WORLD_LOGIC.CellCenter(HeroView.HeroCell, loader.MapH, TILE)
	return HeroView.HeroToken.position + Vector2(HERO_SIZE.x * 0.5, HERO_SIZE.y - 6.0)


# 主角光环开关。物件和光晕测试按原名调视图。
func SetHeroGlow(on: bool) -> void:
	HeroView.SetHeroGlow(on)

#endregion 英雄 END

#region 输入
# 第二轮业务转发。测试和模块按原名调视图。
func TryPlayerMove(cell: Vector2i)-> void:
	InputView.TryPlayerMove(cell)

# 传送请求到达时转发给输入视图
func OnTeleportRequested(payload: Variant = null)-> void:
	InputView.OnTeleportRequested(payload)

# 建筑/洞进入请求：全屏内景占位界面（按这栋建筑的在屋名单刷 NPC），像战斗一样独占画面
func OnRoomEnterRequested(payload: Variant = null) -> void:
	if not (payload is Dictionary) or not UIMgr.IsLive():
		return
	var _building: Dictionary = {}
	var _raw: Variant = (payload as Dictionary).get("building", null)
	if _raw is Dictionary:
		_building = _raw
	if UIMgr.Instance.IsViewOpen(&"buildingInterior"):
		UIMgr.Instance.CloseView(&"buildingInterior")
	# 内景是覆盖画面的虚拟空间，但世界不冻结：NPC 的 AI 继续跑，进屋出屋照常发生，界面名单跟着事件刷新
	interiorOpenSeconds = 0.0
	var _view: UIView = UIMgr.Instance.OpenScreen(&"buildingInterior", {"building": _building})
	if _view != null:
		# 关内景时把外面的人一次性对齐到当前时间与天气
		_view.Closed.connect(func(_v: UIView, _r: Dictionary) -> void:
			if is_instance_valid(self):
				AlignNpcAfterInterior())


# 内景开着超过 30 秒，外面已经没人看得见，NPC 与怪物模拟停掉；时钟天气不受影响
func InteriorPeopleFrozen() -> bool:
	return UIMgr.IsLive() and UIMgr.Instance.IsViewOpen(&"buildingInterior") \
		and interiorOpenSeconds >= INTERIOR_FREEZE_AFTER


# 内景关闭后一次性对齐：每个 NPC 按当前时间、天气和自身状态重新要一次意图，不逐步补拍
func AlignNpcAfterInterior() -> void:
	interiorOpenSeconds = 0.0
	if npc == null:
		return
	npc.AlignNpcIntentAfterInterior()

# 同步范围覆盖层的缩放
func SyncRangeScale()-> void:
	InputView.SyncRangeScale()

# 应用测试用传送与对话参数
func ApplyTestTeleport() -> void:
	# 是否带 talk 参数,决定传送后是否自动按一次交互
	var _wantTalk := false
	# 遍历启动命令行里的用户参数
	for _rawArg in OS.get_cmdline_user_args():
		# 当前参数的字符串形式
		var _arg := str(_rawArg)
		if _arg == "--talk":
			_wantTalk = true
			continue
		if not _arg.begins_with("--tp="):
			continue
		# 去掉 tp 前缀并清掉中文逗号和空格
		var _body := _arg.substr(5).replace("，", ",").replace(" ", "")
		# 按逗号拆成行列两段
		var _parts := _body.split(",", false)
		if _parts.size() != 2 or not _parts[0].is_valid_int() or not _parts[1].is_valid_int():
			continue
		InputView.TeleportHero(Vector2i(int(_parts[0]) - 1, int(_parts[1]) - 1))
	# 临时测试,带 talk 参数进图传送后直接按一次 E,方便验证对话面板内容与点击
	if _wantTalk and loader.interaction != null:
		loader.interaction.call_deferred("TryInteractKey", HeroView.HeroCell)

# 让英雄移动到指定格
func MoveHeroTo(cell: Vector2i) -> void:
	InputView.MoveHeroTo(cell)

# 移动范围当前是否处于激活状态
func RangeActiveNow() -> bool:
	return InputView.RangeActive

#endregion 输入 END

#region NPC
# 根据与英雄的距离取 NPC 的 AI 视野档位
func AIViewTier(cell: Vector2i, wasNear: bool) -> int:
	return npc.AIViewTier(cell, wasNear)

#endregion NPC END

#region HUD
# 当前界面标题文本
func TitleText()-> String:
	return HudView.TitleText()

# 天数变化时通知 HUD 刷新
func OnClockDayChanged(day: int)-> void:
	HudView.OnClockDayChanged(day)

#endregion HUD END

#region 装载器
# 取交互物件的立绘矩形
func InteractArtRect(obj: Dictionary)-> Rect2:
	return loader.InteractArtRect(obj)

# 判断交互格是否可以行走
func InteractionCellWalkable(cell: Vector2i)-> bool:
	return loader.InteractionCellWalkable(cell)

# 取交互格中心的世界坐标
func InteractCellCenter(cell: Vector2)-> Vector2:
	return loader.InteractCellCenter(cell)

# 由世界坐标反查所在交互格
func InteractCellAt(world: Vector2)-> Vector2i:
	return loader.InteractCellAt(world)

# 挖掘当前英雄脚下的地面
func DigGround()-> void:
	loader.DigGround()

# 寻找离目标最近的空格
func NearestOpenCell(cell: Vector2i)-> Vector2i:
	return loader.NearestOpenCell(cell)

# 返回上一级并收起世界界面
func OnBack()-> void:
	loader.OnBack()

# 结束本局并返回营地
func EndRunAndBack()-> void:
	await loader.EndRunAndBack()


# 在起点复活并重新开始
func ReviveAtStart() -> void:
	loader.ReviveAtStart()

# 应用房间模式的界面与地图设置
func ApplyRoomMode()-> void:
	loader.ApplyRoomMode()

# 计算从起点到终点的寻路路径
func FindPath(from: Vector2i, to: Vector2i) -> Array:
	return loader.FindPath(from, to)

# 在指定格刷出物件
func SpawnObject(kind: StringName, cell: Vector2i, data: Dictionary = {}) -> bool:
	return loader.SpawnObject(kind, cell, data)

# 移除指定格上的物件
func DespawnObject(cell: Vector2i) -> bool:
	return loader.DespawnObject(cell)

#endregion 装载器 END

#endregion 兼容转发 END

#region 显示与调试辅助
# 卡帧记录器的分段打点,记一笔"上一段到此结束,现在起是这一段"
func Pw(label: String) -> void:
	# 取出性能打点器,未启用时为空
	var _perf: Variant = Kernel.Perf
	if _perf == null:
		return
	_perf.Lap(label)

# 按控件尺寸等比适配贴图并返回绘制矩形
func FitTexture(controlSize: Vector2, texture: Texture2D, offset: Vector2) -> Rect2:
	return WORLD_LOGIC.FitTexture(controlSize, texture, offset)

# 按格子计算英雄立绘的绘制位置
func HeroPos(cell: Vector2i) -> Vector2:
	return WORLD_LOGIC.HeroPos(cell, loader.MapH, TILE, HERO_SIZE)


# 取某格中心的世界坐标
func CellCenterWorld(cell: Vector2i) -> Vector2:
	return WORLD_LOGIC.CellCenter(cell, loader.MapH, TILE)


# 游戏内一小时对应现实 15 秒
func GameHours() -> float:
	if loader.sim == null:
		return 0.0
	return float(loader.sim.GameHours())

# 英雄当前所在格
func HeroCellNow() -> Vector2i:
	return HeroView.HeroCell

#endregion 显示与调试辅助 END

#endregion 方法 END
