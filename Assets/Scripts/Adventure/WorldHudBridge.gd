extends Node

# HUD 桥,WorldView 模块化第 11 块,负责底栏,聊天,小地图,大地图,面板,读条与提示

@warning_ignore("shadowed_global_identifier")
# 冒险模型定义脚本预加载
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
@warning_ignore("shadowed_global_identifier")
# 世界逻辑脚本预加载
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
# 等距格子宽度像素
const TILE_W := 176.0
# 等距格子高度像素
const TILE_H := 88.0
# 单个格子的尺寸向量
const TILE := Vector2(TILE_W, TILE_H)
# 默认镜头缩放比例
const CAMERA_ZOOM := 0.50
# 最小镜头缩放比例
const CAMERA_ZOOM_MIN := 0.30
# 最大镜头缩放比例
const CAMERA_ZOOM_MAX := 0.90
# 每次缩放的变化倍率
const CAMERA_ZOOM_STEP := 1.10
# 视图裁剪预留边距
const VIEW_MARGIN := 8
# 对象池保留秒数
const POOL_TTL := 300.0
# 可行走范围显示半径
const MOVE_RANGE := 10
# 浅水最大连通格数
const SHALLOW_WATER_MAX_CELLS := 4
# 世界逻辑单步秒数
const WORLD_LOGIC_SECONDS := 1.0
# 雷击眩晕持续的游戏分钟数
const LIGHTNING_STUN_GAME_MINUTES := 5
# 雷击眩晕影响半径格数
const LIGHTNING_STUN_RADIUS := 1
# 路径窗口裁剪预留边距
const PATH_WINDOW_MARGIN := 5
# 每步寻路时间预算微秒
const PATH_STEP_BUDGET_US := 3500
# 同步寻路时间预算微秒
const PATH_SYNC_BUDGET_US := 4000
# 加载每片时间预算微秒
const LOAD_SLICE_US := 8000
# 加载时间片分给地图生成的占比
const LOAD_MAP_SHARE := 0.78
# 英雄光晕外扩边距
const HERO_GLOW_MARGIN := 6.0
# 英雄光晕线宽
const HERO_GLOW_WIDTH := 3.0
# 英雄透视绘制层级
const HERO_XRAY_Z := 4096
# NPC 光晕颜色
const NPC_GLOW_COLOR := Color(1.0, 0.82, 0.28, 1.0)
# NPC 遮挡检测间隔秒数
const NPC_OCCLUSION_INTERVAL := 0.1
# 地图索引路径
const MAP_INDEX := ConstDefine.MAP_INDEX_PATH
# 地图生成器脚本预加载
const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
@warning_ignore("shadowed_global_identifier")
# 世界 HUD 场景路径
const WORLD_HUD_SCENE := "res://Assets/Resources/UI/World/WorldHud.tscn"
# 世界加载界面场景路径
const WORLD_LOADING_SCENE := "res://Assets/Resources/UI/World/WorldLoading.tscn"
# 采集读条场景路径
const GATHER_LOADING_SCENE := "res://Assets/Resources/UI/World/GatherLoading.tscn"
# 战斗视图标识
const VIEW_BATTLE := &"battle"
# 跟随队员脱离编队的最大切比雪夫距离
const FOLLOW_LEASH := 1
# 跟随队员重新寻路的最小间隔秒数
const FOLLOW_REPATH_SECONDS := 0.25
# 物件高度表
const PROP_HEIGHTS := ADVENTURE_MODEL_DEFINE.PROP_HEIGHTS
# 英雄棋子显示尺寸
const HERO_SIZE := Vector2(150, 176)
# 英雄立绘缩放比例
const HERO_ART_SCALE := 0.8
# 英雄骨架贴图所在目录
const HERO_RIG_DIR := "art/units/rig/"
# 英雄胯部在立绘上的纵向比例
const HERO_HIP_UV_Y := 0.62
# 英雄默认移动速度像素每秒
const HERO_SPEED_PX := 300.0
# NPC 行走速度相对缩放
const NPC_WALK_SPEED_SCALE := 0.35
# 怪物 AI 状态同步间隔秒数
const MONSTER_AI_SYNC_SECONDS := 0.5
# NPC AI 暂停后恢复的缓冲秒数
const NPC_AI_RESUME_BUFFER := 5.0
# AI 设置文件路径
const AI_SETTINGS_PATH := "res://Assets/Config/data/aiSettings.json"
# AI 距离分级默认开关
const AI_LOD_ENABLED_DEFAULT := true
# AI 近处默认思考间隔
const AI_LOD_NEAR_INTERVAL_DEFAULT := 0.0
# 怪物 AI 思考时间预算毫秒
const AI_MONSTER_THINK_BUDGET_MS := 2.0
# 怪物寻路节点预算
const AI_MONSTER_PATH_NODE_BUDGET := 400
# AI 远处默认思考间隔
const AI_LOD_FAR_INTERVAL_DEFAULT := 1.0
# AI 距离分级滞回格数
const AI_LOD_HYSTERESIS_DEFAULT := 2
# AI 默认感知半径
const AI_PERCEIVE_RADIUS_DEFAULT := 8
# AI 对话事件默认存活秒数
const AI_DIALOGUE_EVENT_TTL_DEFAULT := 5.0
# AI 愤怒值默认增长速度
const AI_MOD_ANGER_SPEED_DEFAULT := 0.5
# AI 恐惧值默认增长速度
const AI_MOD_FEAR_SPEED_DEFAULT := -0.2
# AI 愤怒扩散默认半径
const AI_MOD_ANGER_RADIUS_DEFAULT := 1.0
# 触屏转鼠标事件的宽限毫秒
const TOUCH_MOUSE_GRACE_MS := 350
# 自由行走每步像素
const FREE_WALK_STEP_PX := 98.0
# 英雄走路摆腿角度
const HERO_LEG_SWING_DEG := 6.0
# 英雄走路抬腿高度
const HERO_LEG_LIFT := 2.0
# 英雄走路身体起伏高度
const HERO_BODY_BOB := 1.0
# 悬停高亮使用的提亮颜色
const HOVER_TINT := Color(1.24, 1.21, 1.13, 1.0)
# 到达事件宽限毫秒
const ARRIVAL_EVENT_GRACE_MS := 500
# 虚拟摇杆拖动阈值
const STICK_DRAG_THRESHOLD := 18.0
# 默认揭示步进格数
const DEFAULT_REVEAL_STEP := 3
# 出生点避让时查找的圈数
const SPAWN_SHIFT_RING := 8

# 窄接口 host,只认组合根递进来的读与写和动作,不拿整个 WorldView
var host: Dictionary = {}
# 已渲染过的在线聊天消息 id 集合（避免历史与批量广播重复显示）
var seenChatMsgIds: Dictionary = {}
# 事件总线句柄（优先取 host 注入，否则取冒险模块服务暴露的 Events）
var chatEventBus: Variant = null


# 取事件总线引用（零全局底座耦合）
func ResolveEventBus() -> Variant:
	if chatEventBus != null:
		return chatEventBus
	var _injected: Variant = host.get("events", null)
	if _injected != null:
		chatEventBus = _injected
		return chatEventBus
	if AdventureMgr.IsLive() and AdventureMgr.Instance.has_method("Events"):
		chatEventBus = AdventureMgr.Instance.Events()
	return chatEventBus


# 注入 host 字典完成装配
func Setup(host: Dictionary) -> void:
	self.host = host
	# 进屋/出屋与公屏聊天事件统一走事件总线订阅
	var _bus: Variant = ResolveEventBus()
	if _bus is Object and (_bus as Object).has_method("Subscribe"):
		(_bus as Object).call("Subscribe", Topics.NPC_ENTERED_BUILDING, OnNpcEnteredBuilding, 0, false, self)
		(_bus as Object).call("Subscribe", Topics.NPC_LEFT_BUILDING, OnNpcLeftBuilding, 0, false, self)
		(_bus as Object).call("Subscribe", Topics.CHAT_MESSAGE_RECEIVED, OnRemoteChatMessages, 0, false, self)
		(_bus as Object).call("Subscribe", Topics.CHAT_HISTORY_UPDATED, OnRemoteChatHistory, 0, false, self)
		(_bus as Object).call("Subscribe", Topics.CHAT_SEND_ACK, OnRemoteChatSendAck, 0, false, self)
		(_bus as Object).call("Subscribe", Topics.CHAT_SYSTEM_NOTICE, OnRemoteChatSystemNotice, 0, false, self)


# 退树时退掉本模块的订阅
func _exit_tree() -> void:
	var _bus: Variant = ResolveEventBus()
	if _bus is Object and (_bus as Object).has_method("UnsubscribeOwner"):
		(_bus as Object).call("UnsubscribeOwner", self)
	seenChatMsgIds.clear()


# 进屋消息写进底栏事件框
func OnNpcEnteredBuilding(payload: Variant) -> void:
	if not (payload is Dictionary):
		return
	var _p: Dictionary = payload
	PushEvent("%s进了%s" % [str(_p.get("npcName", "")), _BuildingName(_p)])


# 出屋消息写进底栏事件框
func OnNpcLeftBuilding(payload: Variant) -> void:
	if not (payload is Dictionary):
		return
	var _p: Dictionary = payload
	PushEvent("%s离开了%s" % [str(_p.get("npcName", "")), _BuildingName(_p)])


# 取消息里的建筑名, 缺失时用建筑兜底
func _BuildingName(p: Dictionary) -> String:
	var _name := str(p.get("buildingName", ""))
	return _name if not _name.is_empty() else "建筑"


# 无参调用 host 里的回调
func Call(name: String) -> Variant:
	# 取出 host 中对应名字的回调
	var _cb: Variant = host.get(name)
	if _cb is Callable and (_cb as Callable).is_valid():
		return (_cb as Callable).call()
	return null


# 单参数调用 host 里的回调
func CallArg(name: String, arg: Variant) -> Variant:
	# 取出 host 中对应名字的回调
	var _cb: Variant = host.get(name)
	if _cb is Callable and (_cb as Callable).is_valid():
		return (_cb as Callable).call(arg)
	return null


# 小地图迷雾层对象,读写转发给 host
var FogLayer:
	get:
		return Call("get__fog_layer")
	set(value):
		CallArg("set__fog_layer", value)


# 采集读条取消回调
var gatherCancel: Callable


# 采集读条完成回调
var gatherDone: Callable


# 采集读条控件实例
var gatherLoading: Control = null


# 主控英雄当前所在格子
var HeroCell:
	get:
		return Call("get__hero_cell")
	set(value):
		CallArg("set__hero_cell", value)


# 当前英雄显示名字
var HeroName:
	get:
		return Call("get__hero_name")
	set(value):
		CallArg("set__hero_name", value)


# 主控英雄的棋子节点
var HeroToken:
	get:
		return Call("get__hero_token")
	set(value):
		CallArg("set__hero_token", value)


# 当前鼠标悬停的物件数据
var hoverObj: Dictionary = {}


# 当前悬停物件的编号
var hoverObjId := ""


# 底栏 HUD 控件引用
var hud: Variant = null


# 交互服务对象,读写转发给 host
var interaction:
	get:
		return Call("get__interaction")
	set(value):
		CallArg("set__interaction", value)


# 世界是否已经加载完成
var loaded:
	get:
		return Call("get__loaded")
	set(value):
		CallArg("set__loaded", value)


# 加载进度百分比标签
var loadingPercent: Label = null


# 加载进度条
var loadingProgress: ProgressBar = null


# 加载界面根节点
var loadingRoot: Control = null


# 加载状态文本标签
var loadingStatus: Label = null


# 地图高度格数
var MapH:
	get:
		return Call("get__map_h")
	set(value):
		CallArg("set__map_h", value)


# 地图宽度格数
var MapW:
	get:
		return Call("get__map_w")
	set(value):
		CallArg("set__map_w", value)


# NPC 单位字典,读写转发给 host
var NpcUnits:
	get:
		return Call("get__npc_units")
	set(value):
		CallArg("set__npc_units", value)


# 物件仓库对象,读写转发给 host
var ObjectStore:
	get:
		return Call("get__object_store")
	set(value):
		CallArg("set__object_store", value)


# 物件流式层对象,读写转发给 host
var ObjectStream:
	get:
		return Call("get__object_stream")
	set(value):
		CallArg("set__object_stream", value)


# 按格索引的物件表,读写转发给 host
var ObjectsByCell:
	get:
		return Call("get__objects_by_cell")
	set(value):
		CallArg("set__objects_by_cell", value)


# 队伍 AI 按钮
var AIButton: Button = null


# 队伍行为面板
var AIPanel: Control = null


# 返回按钮
var BackButton: Button = null


# 大地图面板
var BigMap: Control = null


# 大地图比例容器
var BigMapAspect: AspectRatioContainer = null


# 大地图关闭按钮
var BigMapClose: Button = null


# 大地图上的英雄标记
var BigMapHero: Panel = null


# 大地图底图
var BigMapImage: TextureRect = null


# 大地图标记层
var BigMapMarkers: Control = null


# 大地图标题标签
var BigMapTitle: Label = null


# 底栏面板
var BottomBar: PanelContainer = null


# 聊天弹窗面板
var ChatPopup: PanelContainer = null


# 背包按钮
var BagButton: Button = null


# 制造按钮
var CraftButton: Button = null


# 天气调试面板
var DebugPanel: Control = null


# 挖掘按钮
var DigButton: Button = null


# 加载界面层
var LoadingUI: CanvasLayer = null


# 地图数据对象，读写转发给 host。
var Map:
	get:
		return Call("getMap")
	set(value):
		CallArg("setMap", value)


# 地图按钮
var MapButton: Button = null


# 小地图上的英雄标记
var MiniHero: Panel = null


# 小地图标记层
var MiniMarkers: Control = null


# 小地图底图贴图
var MiniTexture: TextureRect = null


# 小地图控件
var Minimap: Control = null


# 任务详情面板锚点
var QuestDetailAnchor: Control = null


# 任务追踪面板锚点
var QuestTrackerAnchor: Control = null


# 设置按钮
var SettingsButton: Button = null


# 商店按钮
var ShopButton: Button = null


# 队伍编辑面板
var TeamEditPanel: Control = null


# 队伍编号槽栏
var TeamSlotBar: Control = null


# 队伍栏折叠切换按钮
var TeamToggle: Button = null


# 标题文本标签
var TitleLabel: Label = null


# 世界 HUD 根节点
var UI: Control = null


# UI 中心容器,读写转发给 host
var UICenter:
	get:
		return Call("getUiCenter")
	set(value):
		CallArg("setUiCenter", value)


# 虚拟摇杆控件
var VirtualJoystick: Control = null


# 加载世界 HUD 与加载界面并绑定控件
func InstallUIScenes() -> void:
	UI = (load(WORLD_HUD_SCENE) as PackedScene).instantiate()
	UICenter.add_child(UI)
	LoadingUI = (load(WORLD_LOADING_SCENE) as PackedScene).instantiate()
	CallArg("fnAddChild", LoadingUI)
	# 取 HUD 场景里的底栏,聊天,调试与队伍控件
	TitleLabel = UI.TitleLabel
	BackButton = UI.BackButton
	BottomBar = UI.BottomBar
	ChatPopup = UI.ChatPopup
	DebugPanel = UI.DebugPanel
	TeamToggle = UI.TeamToggle
	TeamSlotBar = UI.TeamSlotBar
	TeamEditPanel = UI.TeamEditPanel
	# 取小地图相关控件
	Minimap = UI.Minimap
	MiniTexture = UI.MiniTexture
	MiniHero = UI.MiniHero
	MiniMarkers = UI.MiniMarkers
	# 取功能按钮,面板与摇杆控件
	SettingsButton = UI.SettingsButton
	ShopButton = UI.ShopButton
	BagButton = UI.BagButton
	CraftButton = UI.CraftButton
	AIButton = UI.AIButton
	AIPanel = UI.AIPanel
	DigButton = UI.DigButton
	VirtualJoystick = UI.VirtualJoystick
	MapButton = UI.MapButton
	# 取大地图面板与子节点
	BigMap = UI.BigMap
	BigMapAspect = BigMap.get_node("%Aspect")
	BigMapTitle = BigMap.get_node("%BigMapTitle")
	BigMapImage = BigMap.get_node("%BigMapImage")
	BigMapMarkers = BigMap.get_node("%BigMapMarkers")
	BigMapHero = BigMap.get_node("%BigMapHero")
	BigMapClose = BigMap.get_node("%BigMapClose")
	# 取大地图里的点选平移节点
	var _pan: Node = BigMap.get_node_or_null("Center/Frame/Margin/Box/MapArea/Aspect/Pan")
	if _pan != null and _pan.has_signal("CellPicked"):
		_pan.connect("CellPicked", Callable(self, "OnBigMapCellPicked"))
	QuestTrackerAnchor = UI.QuestTrackerAnchor
	QuestDetailAnchor = UI.QuestDetailAnchor
	loadingRoot = LoadingUI.loadingRoot
	loadingStatus = LoadingUI.loadingStatus
	loadingProgress = LoadingUI.loadingProgress
	loadingPercent = LoadingUI.loadingPercent
	# 装配期接线,第 4 步从组合根搬入,按钮,面板,摇杆,聊天,任务锚点都归 HUD 桥
	# 跨模块动作走 host 注入的 Callable,不直接调用别的模块
	hud = BottomBar
	if hud != null and hud.has_signal("ChatSubmitted"):
		hud.ChatSubmitted.connect(Callable(self, "OnChatSubmitted"))
	if hud != null and hud.has_signal("ChatPanelToggled"):
		hud.ChatPanelToggled.connect(Callable(self, "OnChatPanelToggled"))
	# 接线设置,商店,背包,制作与挖掘按钮
	SettingsButton.pressed.connect(Callable(self, "OpenSettings"))
	ShopButton.pressed.connect(Callable(self, "OpenShop"))
	if BagButton != null:
		BagButton.pressed.connect(Callable(self, "OpenBag"))
	if CraftButton != null:
		CraftButton.pressed.connect(Callable(self, "OpenCraft"))
	if DigButton != null:
		DigButton.pressed.connect(func() -> void: Call("fnDigGround"))
	# 摇杆方向变化转发给 host
	if VirtualJoystick != null and VirtualJoystick.has_signal("DirectionChanged"):
		VirtualJoystick.connect("DirectionChanged",
			func(direction: Vector2) -> void: CallArg("fnStickDirection", direction))
	# 挂接任务 HUD 并让 HUD 控件默认鼠标穿透
	QuestMgr.Instance.AttachHud(QuestTrackerAnchor, QuestDetailAnchor)
	MakeHudClickThrough(UI)


# 事件文本入口,环境桥经组合根转发,写到底栏事件框
func PushEvent(text: String) -> void:
	if hud != null:
		hud.PushEvent(text)


# 确保采集读条实例已经创建
func EnsureGatherLoading() -> void:
	if gatherLoading != null and is_instance_valid(gatherLoading):
		return
	# 加载采集读条场景包
	var _packed := load(GATHER_LOADING_SCENE) as PackedScene
	if _packed == null:
		return
	gatherLoading = _packed.instantiate() as Control
	UICenter.add_child(gatherLoading)
	if not gatherLoading.is_inside_tree():
		# 父节点正忙没挂上,留着一个没进树的实例会让读条永远不结算,交互永久卡住
		gatherLoading = null
		return
	gatherLoading.connect(&"Completed", Callable(self, "OnGatherLoadingCompleted"))
	gatherLoading.connect(&"Cancelled", Callable(self, "OnGatherLoadingCancelled"))


# 交互件注入的读条入口,读条完成才执行动作回调
func StartGatherLoading(duration: float, title: String,
		onDone: Callable, onCancel: Callable) -> void:
	EnsureGatherLoading()
	if gatherLoading == null:
		# 读条场景缺失就退回同步执行,别把交互卡死
		var _out: Variant = onDone.call()
		ShowGatherResult(_out)
		return
	gatherDone = onDone
	gatherCancel = onCancel
	gatherLoading.call("Begin", duration, title)


# 采集读条完成时的回调
func OnGatherLoadingCompleted() -> void:
	# 取出并清空完成回调
	var _done: Callable = gatherDone
	gatherDone = Callable()
	gatherCancel = Callable()
	if not _done.is_valid() or gatherLoading == null:
		return
	ShowGatherResult(_done.call())


# 采集读条取消时的回调
func OnGatherLoadingCancelled() -> void:
	# 取出并清空取消回调
	var _cancel: Callable = gatherCancel
	gatherDone = Callable()
	gatherCancel = Callable()
	if _cancel.is_valid():
		_cancel.call()


# 显示采集读条结果
func ShowGatherResult(out: Variant) -> void:
	if gatherLoading == null or not is_instance_valid(gatherLoading):
		return
	# 默认按成功处理结果
	var _success := true
	# 结果文本默认为空
	var _text := ""
	if out is Dictionary:
		# 结果是字典时读取成功标志与文本
		var _row: Dictionary = out
		_success = bool(_row.get("success", true))
		_text = str(_row.get("text", ""))
	else:
		_text = str(out)
	gatherLoading.call("ShowResult", _success, _text)


# 采集读条时，点地，摇杆，键盘，传送等移动指令都会先中断采集再执行。可以强制移动，但会中断采集。
func CancelGatherOnMove() -> void:
	if gatherLoading == null or not is_instance_valid(gatherLoading):
		return
	if bool(gatherLoading.call("IsRunning")):
		gatherLoading.call("Cancel")


# 递归设置 HUD 子控件的鼠标穿透,按钮,输入框与需要挡鼠标的面板除外
func MakeHudClickThrough(node: Node) -> void:
	# 遍历子节点决定是否穿透
	for _child in node.get_children():
		# 大地图是一层要挡住下层的遮罩,不能跟着 HUD 一起穿透
		if _child == BigMap:
			continue
		# 底栏三条带与聊天弹窗由 HudBar 自己管理鼠标,这里整体跳过
		if _child == BottomBar or _child == ChatPopup:
			continue
		# 队伍编辑面板自己挡住鼠标,不能被 HUD 穿透改成 IGNORE
		if _child == TeamEditPanel:
			continue
		# AI 行为面板要能拖拽并挡住自身矩形,同样跳过穿透
		if _child == AIPanel:
			continue
		if _child is BaseButton or _child is LineEdit or _child is TextEdit:
			continue
		if _child is Control:
			(_child as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		MakeHudClickThrough(_child)


# 开始加载显示并重置进度
func LoadingBegin() -> void:
	LoadingUI.call("setTitle", "正在进入世界")
	loadingRoot.visible = true
	loadingRoot.modulate.a = 1.0
	SetLoading(0.0, "准备地图数据")


func beginReturnProgress(title: String) -> void:
	LoadingUI.call("setTitle", title)
	loadingRoot.modulate.a = 1.0
	loadingRoot.visible = true
	SetLoading(0.0, "准备处理")


func hideReturnProgress() -> void:
	loadingRoot.visible = false


# 结束加载显示并淡出加载界面
func LoadingEnd() -> void:
	SetLoading(1.0, "进入世界")
	await get_tree().process_frame
	# 创建淡出补间动画
	var _tween := create_tween()
	_tween.tween_property(loadingRoot, "modulate:a", 0.0, 0.25)
	await _tween.finished
	loadingRoot.visible = false


# 设置加载进度与状态文本
func SetLoading(value: float, text: String) -> void:
	if loadingProgress == null:
		return
	# 进度限制在 0 到 1 之间
	var _ratio := clampf(value, 0.0, 1.0)
	loadingProgress.value = _ratio * 100.0
	loadingStatus.text = text
	loadingPercent.text = "%d%%" % int(round(_ratio * 100.0))


# 按当前移动模式返回空闲操作提示文本
func IdleHint() -> String:
	if Call("fnEffectiveMoveMode") == ConstDefine.MOVE_MODE_DIRECT:
		return "WASD / 方向键移动 · 触屏按住画面出摇杆 · 按 E 交互 · 回车聊天"
	return "按 A 显示可行走范围 · 按 B 开角色面板 · 按 E 交互 · 回车聊天"


# 打开设置面板
func OpenSettings() -> void:
	Kernel.Events.Dispatch(Topics.SETTINGS_OPEN_REQUESTED)


# 打开商店弹窗
func OpenShop() -> void:
	if UIMgr.IsLive():
		UIMgr.Instance.OpenPopup(&"shop", {}, true)


# 打开背包,与 B 键同一条事件,界面层负责开关角色与背包面板
func OpenBag() -> void:
	Kernel.Events.Dispatch(Topics.CHARACTER_OPEN_REQUESTED)


# 打开或关闭制作面板
func OpenCraft() -> void:
	if not UIMgr.IsLive():
		return
	if UIMgr.Instance.IsViewOpen(&"craft"):
		UIMgr.Instance.CloseView(&"craft")
		return
	UIMgr.Instance.OpenPopup(&"craft", {}, false)


# 更新鼠标悬停高亮,按当前格查询悬停物件

# 只在新旧悬停物件变化时切换提亮状态
func UpdateHoverHighlight(cell: Vector2i) -> void:
	# 默认没有悬停物件
	var _obj: Dictionary = {}
	if loaded and cell.x >= 0 and interaction != null:
		_obj = interaction.ObjectAt(cell)
	# 空物件用空编号否则取物件编号
	var _id: String = "" if _obj.is_empty() else str(interaction.ObjectId(_obj))
	if _id == hoverObjId:
		return
	SetObjectTint(hoverObj, false)
	hoverObj = _obj
	hoverObjId = _id
	SetObjectTint(_obj, true)


# 清空悬停高亮
func ClearHoverHighlight() -> void:
	SetObjectTint(hoverObj, false)
	hoverObj = {}
	hoverObjId = ""


# 提亮目标立绘,NPC 提自己的棋子,物件与森林树提锚点格挂出来的棋子
func SetObjectTint(obj: Dictionary, on: bool) -> void:
	if obj.is_empty():
		return
	if str(obj.get("type", "")) == "npc":
		# 按 NPC 编号取单位数据
		var _unit: Dictionary = NpcUnits.get(str(obj.get("id", "")), {})
		TintToken(_unit.get("token") as Control, on)
		return
	# 物件所在格取锚点坐标
	var _cell := Vector2i(int(obj.get("x", -1)), int(obj.get("y", -1)))
	if _cell.x < 0 or not is_instance_valid(ObjectStream):
		return
	# 遍历该格挂出的所有棋子
	for _raw in ObjectStream.CellTokens().get(_cell, []):
		if _raw is Control:
			TintToken(_raw as Control, on)


# 按开关设置棋子的高亮色调
func TintToken(token: Control, on: bool) -> void:
	if token == null or not is_instance_valid(token):
		return
	if on:
		token.modulate = Color(HOVER_TINT.r, HOVER_TINT.g, HOVER_TINT.b, token.modulate.a)
	else:
		token.modulate = Color(1.0, 1.0, 1.0, token.modulate.a)


# 外部测试按原名调用，这里保留一层转发，显示格子信息。
func ShowCellInfo(cell: Vector2i) -> void:
	if cell.x < 0 or not WORLD_LOGIC.InBounds(cell, MapW, MapH):
		SetCellInfo(" ")
		return
	# 拼接格子坐标与地形名
	var _text := "(%d, %d) · %s" % [
		cell.x + 1, cell.y + 1, GEN.TerrainName(WORLD_LOGIC.TerrainAt(Map, cell)),
	]
	# 查该格是否有物件
	var _obj: Dictionary = ObjectsByCell.get(cell, {})
	if not _obj.is_empty():
		_text += " · " + GEN.ObjectName(_obj)
	SetCellInfo(_text)


# 交互结果输出到 HUD 聊天,没挂 HUD 时退回提示
func OnInteractionResult(text: String) -> void:
	if hud != null:
		hud.PushChat(text)
	else:
		AppendHint(text)


# 刷新英雄标签,显示名字,坐标与所在地形
func UpdateHeroLabel() -> void:
	SetHeroLabel("%s · (%d, %d) · %s" % [
		HeroName, HeroCell.x + 1, HeroCell.y + 1,
		GEN.TerrainName(WORLD_LOGIC.TerrainAt(Map, HeroCell)),
	])


# 提示与信息三条带由 HudBar 负责,这里只做转接,hud 没挂上时静默跳过
func SetHint(text: String) -> void:
	if hud != null:
		hud.SetHint(text)


# 追加一条提示文本
func AppendHint(text: String) -> void:
	if hud != null:
		hud.AppendHint(text)


# 设置格子信息文本
func SetCellInfo(text: String) -> void:
	if hud != null:
		hud.SetCellInfo(text)


# 设置英雄标签文本
func SetHeroLabel(text: String) -> void:
	if hud != null:
		hud.SetHeroLabel(text)


# 小地图相关逻辑

# 小地图底图与迷雾材质转发给迷雾件,配色与绘制规则随件走
func SetupMinimap() -> void:
	FogLayer.SetupMinimap(Map.get("tiles", []))
	if ObjectStore != null:
		FogLayer.SetMapObjects(ObjectStore.All())


# 灾后只补受灾格的小地图底色,整图重建耗时 450 毫秒,不能每次灾害都跑
func PatchMinimapCells(cells: Array) -> void:
	FogLayer.PatchMinimapCells(cells)


# 小地图英雄点转发给迷雾件,大图锚点逻辑随件走
func UpdateMinimap() -> void:
	FogLayer.UpdateMinimap(HeroCell)


# 移动途中逐帧刷新,按脚下像素位置折算成浮点格,点跟着人连续走
func UpdateMinimapLive() -> void:
	if HeroToken == null:
		return
	# 取性能统计对象
	var _perf: Variant = Kernel.Perf
	# 记录开始时间微秒
	var _started := Time.get_ticks_usec()
	FogLayer.UpdateMinimapAt(WORLD_LOGIC.CellAtFloat(Call("fnHeroGround"), MapH, TILE))
	if _perf != null:
		_perf.call("NoteSpan", "小地图live", Time.get_ticks_usec() - _started)


# 切换大地图开关
func ToggleBigMap() -> void:
	if BigMap.visible:
		CloseBigMap()
	else:
		OpenBigMap()


# 打开大地图并刷新标记
func OpenBigMap() -> void:
	if not loaded:
		return
	Call("fnCancelPathJob")
	UpdateMinimap()
	if ObjectStore != null:
		FogLayer.RefreshBigMapMarkers(ObjectStore.All())
	BigMap.show()


# 关闭大地图
func CloseBigMap() -> void:
	BigMap.hide()


# 大地图点选,自由镜头时把镜头跳到该格,否则尝试寻路前往
func OnBigMapCellPicked(cell: Vector2i) -> void:
	if cell.x < 0:
		return
	# 先尝试让自由镜头跳过去
	var _centered: bool = bool(CallArg("fnFreeCameraCenter", cell))
	if not _centered:
		# 否则尝试寻路前往该格
		var _started: bool = bool(CallArg("fnBigMapPathTo", cell))
		print("BIGMAP_PICK cell=(%d,%d) path=%s" % [cell.x, cell.y, str(_started)])
	CloseBigMap()


# 聊天回显统一走 UI 底栏,HudBar 没挂上时丢弃
func PushChat(text: String, channel: String = "", subchannel: String = "", speakerName: String = "", targetName: String = "") -> void:
	if hud != null:
		hud.PushChat(text, channel, subchannel, speakerName, targetName)


# 聊天面板开合转发给 SocialService（打开才订阅本线、关闭即退订）
func OnChatPanelToggled(open: bool) -> void:
	var _bus: Variant = ResolveEventBus()
	if _bus is Object and (_bus as Object).has_method("Dispatch"):
		(_bus as Object).call("Dispatch", Topics.CHAT_UI_PANEL_TOGGLED, {"open": open})


# UI 底栏发上来的聊天行,斜杠命令是世界的活,世界频道优先交给 SocialService 发送
func OnChatSubmitted(line: String, channel: String = "world", subchannel: String = "") -> void:
	if TryDebugCommand(line):
		return
	if channel == "world":
		var _bus: Variant = ResolveEventBus()
		if _bus is Object and (_bus as Object).has_method("Dispatch"):
			var _req: Dictionary = {
				"text": line,
				"channel": channel,
				"subchannel": subchannel,
				"handled": false,
			}
			(_bus as Object).call("Dispatch", Topics.CHAT_UI_SEND_REQUEST, _req)
			if bool(_req.get("handled", false)):
				return
	PushChat("我：" + line, channel, subchannel, "我")


# 收到公屏聊天批量推送
func OnRemoteChatMessages(payload: Variant) -> void:
	if not (payload is Dictionary):
		return
	var _msgs: Variant = (payload as Dictionary).get("messages", [])
	if _msgs is Array:
		RenderRemoteChatList(_msgs as Array)


# 收到频道历史消息
func OnRemoteChatHistory(payload: Variant) -> void:
	if not (payload is Dictionary):
		return
	var _msgs: Variant = (payload as Dictionary).get("messages", [])
	if _msgs is Array:
		RenderRemoteChatList(_msgs as Array)


# 去重渲染远端聊天消息（昵称与正文经 PushChat 内的 add_text 输出，防 BBCode 注入）
func RenderRemoteChatList(messages: Array) -> void:
	for _raw in messages:
		if not (_raw is Dictionary):
			continue
		var _msg: Dictionary = _raw
		var _id: String = str(_msg.get("id", ""))
		if not _id.is_empty():
			if seenChatMsgIds.has(_id):
				continue
			seenChatMsgIds[_id] = true
			if seenChatMsgIds.size() > 300:
				seenChatMsgIds.clear()
		var _nick: String = str(_msg.get("nickname", "玩家"))
		var _text: String = str(_msg.get("text", ""))
		if not _text.is_empty():
			PushChat("%s：%s" % [_nick, _text], "world", "综合", _nick)


# 发送回执失败时展示明确中文提示
func OnRemoteChatSendAck(payload: Variant) -> void:
	if not (payload is Dictionary):
		return
	var _ack: Dictionary = payload
	if bool(_ack.get("ok", false)):
		return
	var _err: String = str(_ack.get("error", ""))
	var _hint := "消息发送失败，请稍后再试"
	match _err:
		"sensitiveWord", "contentBlocked":
			_hint = "消息包含违规内容，未发送"
		"rateLimited":
			_hint = "发言过快，请稍后再发"
		"messageTooLong":
			_hint = "消息过长，请精简后再发"
		"notSubscribed":
			_hint = "尚未接入聊天频道，请重新打开面板"
		"auditUnavailable":
			_hint = "内容审核服务暂不可用，请稍后再试"
	PushChat("[系统] " + _hint)


# 顶号或鉴权失效等系统通知展示
func OnRemoteChatSystemNotice(payload: Variant) -> void:
	if not (payload is Dictionary):
		return
	var _type: String = str((payload as Dictionary).get("type", ""))
	var _reason: String = str((payload as Dictionary).get("reason", ""))
	if _reason == "accountBanned":
		PushChat("[系统] 账号已被封禁，聊天已断开")
	elif _reason == "accountDeleted":
		PushChat("[系统] 账号已注销，聊天已断开")
	elif _reason == "minorRestricted":
		PushChat("[系统] 当前处于未成年人防沉迷限制时段，聊天已断开")
	elif _reason == "realnameRequired":
		PushChat("[系统] 请先完成实名认证")
	elif _type == "system.kicked" or _reason == "replaced":
		PushChat("[系统] 账号已在其他设备登录，聊天已断开")
	elif _type == "auth.expired" or _reason == "authExpired":
		PushChat("[系统] 登录状态已过期，请重新登录")


# 输入框命令,斜杠 m 按坐标传送,坐标从 1 起,中英文逗号都认（仅调试构建开放）
func TryDebugCommand(line: String) -> bool:
	if not OS.is_debug_build():
		return false
	# 去掉聊天行首尾空白
	var _trimmed := line.strip_edges()
	# 转成小写便于匹配命令
	var _lower := _trimmed.to_lower()
	if _lower == "fog" or _lower == "/fog":
		Call("fnRevealAllFog")
		PushChat("迷雾已全开（fog）")
		return true
	if _lower == "fish" or _lower == "/fish":
		PushChat(str(Call("fnFishReport")))
		return true
	if _lower == "localcamera" or _lower == "/localcamera":
		# 切换自由镜头并取新状态
		var _on: bool = bool(Call("fnToggleFreeCamera"))
		if _on:
			PushChat("自由镜头开：右键拖动平移；再输 localCamera 回角色")
		else:
			PushChat("自由镜头关：镜头回角色，移动恢复")
		return true
	if line.substr(0, 2).to_lower() != "/m":
		return false
	# 取斜杠 m 后面的坐标文本
	var _body := line.substr(2).strip_edges()
	_body = _body.replace("，", ",").replace(" ", "").replace("　", "")
	# 按逗号拆出横纵坐标
	var _parts := _body.split(",", false)
	if _parts.size() != 2 or not _parts[0].is_valid_int() or not _parts[1].is_valid_int():
		PushChat("用法：/m x,y（例：/m 64,149，中文逗号也行）")
		return true
	# 玩家坐标从 1 起,转成从 0 起的格子
	var _cell := Vector2i(int(_parts[0]) - 1, int(_parts[1]) - 1)
	if not WORLD_LOGIC.InBounds(_cell, MapW, MapH):
		PushChat("坐标超出地图：x 1~%d，y 1~%d" % [MapW, MapH])
		return true
	CallArg("fnTeleportHero", _cell)
	PushChat("已传送到 (%d, %d)" % [_cell.x + 1, _cell.y + 1])
	return true


# 时钟对象,读写转发给 host
var clock:
	get:
		return Call("get__clock")
	set(value):
		CallArg("set__clock", value)


# 生成标题文本,包含地图名与日期
func TitleText() -> String:
	# 取地图名,缺失时用世界作默认
	var _mapName := str(Map.get("name", "世界"))
	if not ClockMgr.IsLive():
		return _mapName
	return "%s · %s" % [_mapName, str(clock.DateText())]


# 时钟跨天时的回调,刷新标题日期
func OnClockDayChanged(_day: int) -> void:
	if loaded:
		TitleLabel.text = TitleText()
	# 日切补刷已归 sim,sim 跨天时自己补刷,这里不再处理


## 怪物死亡消息转发给账本,记录死亡天并拆解物件
## 战斗接入后在结算处派发这条消息即可,账本没建时消息静默丢弃
