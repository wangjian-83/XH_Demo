extends Node

# HUD 桥（WorldView 模块化第 11 块）,底栏/聊天/小地图/大地图/面板/读条/提示 .

@warning_ignore("shadowed_global_identifier")
# 常量: 冒险模型定义 .
const ADVENTURE_MODEL_DEFINE := preload("res://Assets/Scripts/Adventure/AdventureModelDefine.gd")
@warning_ignore("shadowed_global_identifier")
# 常量: 世界逻辑 .
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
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
# 常量: 生成 .
const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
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
const AI_MONSTER_PATH_NODE_BUDGET := 400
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

# 窄 host,只认组合根递进来的读/写与动作，不拿整个 WorldView .
var host: Dictionary = {}


# 装配 .
func Setup(host: Dictionary) -> void:
	self.host = host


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


# 迷雾层 .
var FogLayer:
	get:
		return Call("get__fog_layer")
	set(value):
		CallArg("set__fog_layer", value)


# gathercancel .
var gatherCancel: Callable


# gatherdone .
var gatherDone: Callable


# gatherloading .
var gatherLoading: Control = null


# 英雄格 .
var HeroCell:
	get:
		return Call("get__hero_cell")
	set(value):
		CallArg("set__hero_cell", value)


# 英雄名字 .
var HeroName:
	get:
		return Call("get__hero_name")
	set(value):
		CallArg("set__hero_name", value)


# 英雄棋子 .
var HeroToken:
	get:
		return Call("get__hero_token")
	set(value):
		CallArg("set__hero_token", value)


# hoverobj .
var hoverObj: Dictionary = {}


# hoverobj编号 .
var hoverObjId := ""


# HUD .
var hud: Variant = null


# interaction .
var interaction:
	get:
		return Call("get__interaction")
	set(value):
		CallArg("set__interaction", value)


# loaded .
var loaded:
	get:
		return Call("get__loaded")
	set(value):
		CallArg("set__loaded", value)


# loadingpercent .
var loadingPercent: Label = null


# loading进度 .
var loadingProgress: ProgressBar = null


# loadingroot .
var loadingRoot: Control = null


# loading状态 .
var loadingStatus: Label = null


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


# NPCunits .
var NpcUnits:
	get:
		return Call("get__npc_units")
	set(value):
		CallArg("set__npc_units", value)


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


# 物件按格 .
var ObjectsByCell:
	get:
		return Call("get__objects_by_cell")
	set(value):
		CallArg("set__objects_by_cell", value)


# aibutton .
var AIButton: Button = null


# aipanel .
var AIPanel: Control = null


# back按钮 .
var BackButton: Button = null


# 大地图 .
var BigMap: Control = null


# 大地图aspect .
var BigMapAspect: AspectRatioContainer = null


# 大地图关闭 .
var BigMapClose: Button = null


# 大地图英雄 .
var BigMapHero: Panel = null


# 大地图图像 .
var BigMapImage: TextureRect = null


# 大地图标记 .
var BigMapMarkers: Control = null


# 大地图标题 .
var BigMapTitle: Label = null


# 底栏 .
var BottomBar: PanelContainer = null


# 聊天弹窗 .
var ChatPopup: PanelContainer = null


# 背包按钮 .
var BagButton: Button = null


# 制造按钮 .
var CraftButton: Button = null


# 调试面板 .
var DebugPanel: Control = null


# 挖掘按钮 .
var DigButton: Button = null


# loading界面 .
var LoadingUI: CanvasLayer = null


# 地图 .
var Map:
	get:
		return Call("getMap")
	set(value):
		CallArg("setMap", value)


# 地图按钮 .
var MapButton: Button = null


# 小英雄 .
var MiniHero: Panel = null


# 小标记 .
var MiniMarkers: Control = null


# 小贴图 .
var MiniTexture: TextureRect = null


# 小地图 .
var Minimap: Control = null


# 任务详情锚点 .
var QuestDetailAnchor: Control = null


# 任务追踪锚点 .
var QuestTrackerAnchor: Control = null


# 设置按钮 .
var SettingsButton: Button = null


# 商店按钮 .
var ShopButton: Button = null


# 队伍edit面板 .
var TeamEditPanel: Control = null


# 队伍slot栏 .
var TeamSlotBar: Control = null


# 队伍切换 .
var TeamToggle: Button = null


# 标题标签 .
var TitleLabel: Label = null


# 界面 .
var UI: Control = null


# uicenter .
var UICenter:
	get:
		return Call("getUiCenter")
	set(value):
		CallArg("setUiCenter", value)


# virtual摇杆 .
var VirtualJoystick: Control = null


# installuiscenes .
func InstallUIScenes() -> void:
	UI = (load(WORLD_HUD_SCENE) as PackedScene).instantiate()
	UICenter.add_child(UI)
	LoadingUI = (load(WORLD_LOADING_SCENE) as PackedScene).instantiate()
	CallArg("fnAddChild", LoadingUI)
	TitleLabel = UI.TitleLabel
	BackButton = UI.BackButton
	BottomBar = UI.BottomBar
	ChatPopup = UI.ChatPopup
	DebugPanel = UI.DebugPanel
	TeamToggle = UI.TeamToggle
	TeamSlotBar = UI.TeamSlotBar
	TeamEditPanel = UI.TeamEditPanel
	Minimap = UI.Minimap
	MiniTexture = UI.MiniTexture
	MiniHero = UI.MiniHero
	MiniMarkers = UI.MiniMarkers
	SettingsButton = UI.SettingsButton
	ShopButton = UI.ShopButton
	BagButton = UI.BagButton
	CraftButton = UI.CraftButton
	AIButton = UI.AIButton
	AIPanel = UI.AIPanel
	DigButton = UI.DigButton
	VirtualJoystick = UI.VirtualJoystick
	MapButton = UI.MapButton
	BigMap = UI.BigMap
	BigMapAspect = BigMap.get_node("%Aspect")
	BigMapTitle = BigMap.get_node("%BigMapTitle")
	BigMapImage = BigMap.get_node("%BigMapImage")
	BigMapMarkers = BigMap.get_node("%BigMapMarkers")
	BigMapHero = BigMap.get_node("%BigMapHero")
	BigMapClose = BigMap.get_node("%BigMapClose")
	var _pan: Node = BigMap.get_node_or_null("Center/Frame/Margin/Box/MapArea/Aspect/Pan")
	if _pan != null and _pan.has_signal("CellPicked"):
		_pan.connect("CellPicked", Callable(self, "OnBigMapCellPicked"))
	QuestTrackerAnchor = UI.QuestTrackerAnchor
	QuestDetailAnchor = UI.QuestDetailAnchor
	loadingRoot = LoadingUI.loadingRoot
	loadingStatus = LoadingUI.loadingStatus
	loadingProgress = LoadingUI.loadingProgress
	loadingPercent = LoadingUI.loadingPercent
	# 装配期接线（第 4 步从组合根搬入）：按钮/面板/摇杆/聊天/任务锚点都归 HUD 桥；
	# 跨模块动作走 host 注入的 Callable，不直接点别的模块。
	hud = BottomBar
	if hud != null and hud.has_signal("ChatSubmitted"):
		hud.ChatSubmitted.connect(Callable(self, "OnChatSubmitted"))
	SettingsButton.pressed.connect(Callable(self, "OpenSettings"))
	ShopButton.pressed.connect(Callable(self, "OpenShop"))
	if BagButton != null:
		BagButton.pressed.connect(Callable(self, "OpenBag"))
	if CraftButton != null:
		CraftButton.pressed.connect(Callable(self, "OpenCraft"))
	if DigButton != null:
		DigButton.pressed.connect(func() -> void: Call("fnDigGround"))
	if VirtualJoystick != null and VirtualJoystick.has_signal("DirectionChanged"):
		VirtualJoystick.connect("DirectionChanged",
			func(direction: Vector2) -> void: CallArg("fnStickDirection", direction))
	QuestMgr.Instance.AttachHud(QuestTrackerAnchor, QuestDetailAnchor)
	MakeHudClickThrough(UI)


# 事件文本入口（环境桥经组合根转发）,写到底栏事件框 .
func PushEvent(text: String) -> void:
	if hud != null:
		hud.PushEvent(text)


# ensuregatherloading .
func EnsureGatherLoading() -> void:
	if gatherLoading != null and is_instance_valid(gatherLoading):
		return
	var _packed := load(GATHER_LOADING_SCENE) as PackedScene
	if _packed == null:
		return
	gatherLoading = _packed.instantiate() as Control
	UICenter.add_child(gatherLoading)
	if not gatherLoading.is_inside_tree():
		# 父节点正忙没挂上：留着一个没进树的实例，读条永远不会结算，交互就永久卡住。
		gatherLoading = null
		return
	gatherLoading.connect(&"Completed", Callable(self, "OnGatherLoadingCompleted"))
	gatherLoading.connect(&"Cancelled", Callable(self, "OnGatherLoadingCancelled"))


# 交互件注入的读条入口,读条完成才执行 action .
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
	gatherLoading.call("Begin", duration, title)


# 当gatherloadingcompleted .
func OnGatherLoadingCompleted() -> void:
	var _done: Callable = gatherDone
	gatherDone = Callable()
	gatherCancel = Callable()
	if not _done.is_valid() or gatherLoading == null:
		return
	ShowGatherResult(_done.call())


# 当gatherloadingcancelled .
func OnGatherLoadingCancelled() -> void:
	var _cancel: Callable = gatherCancel
	gatherDone = Callable()
	gatherCancel = Callable()
	if _cancel.is_valid():
		_cancel.call()


# showgather结果 .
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


# 采集读条进行中,任何移动指令（点地/摇杆/键盘/传送）都先中断采集再执行——, 可以强制移动，但会中断（用户 11-14 定案） .
func CancelGatherOnMove() -> void:
	if gatherLoading == null or not is_instance_valid(gatherLoading):
		return
	if bool(gatherLoading.call("IsRunning")):
		gatherLoading.call("Cancel")


# 逐帧推进,地图生成按阶段出进度，物件/网格按行铺，读条状态行显示当前做的事 .
func MakeHudClickThrough(node: Node) -> void:
	for _child in node.get_children():
		# 大地图是一层要挡住下层的遮罩，不能跟着 HUD 一起穿透。
		if _child == BigMap:
			continue
		# 底栏三条带与聊天弹窗归 UI 件 HudBar 自管鼠标，这里整体跳过。
		if _child == BottomBar or _child == ChatPopup:
			continue
		# 队伍编辑面板自己挡鼠标（Frame STOP），不能被 HUD 的穿透改成 IGNORE。
		if _child == TeamEditPanel:
			continue
		# AI 行为面板要能拖拽（四条边条 STOP）并挡住自身矩形，同样跳过穿透。
		if _child == AIPanel:
			continue
		if _child is BaseButton or _child is LineEdit or _child is TextEdit:
			continue
		if _child is Control:
			(_child as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		MakeHudClickThrough(_child)


# loading开始 .
func LoadingBegin() -> void:
	loadingRoot.visible = true
	loadingRoot.modulate.a = 1.0
	SetLoading(0.0, "准备地图数据")


# loadingend .
func LoadingEnd() -> void:
	SetLoading(1.0, "进入世界")
	await get_tree().process_frame
	var _tween := create_tween()
	_tween.tween_property(loadingRoot, "modulate:a", 0.0, 0.25)
	await _tween.finished
	loadingRoot.visible = false


# 设置loading .
func SetLoading(value: float, text: String) -> void:
	if loadingProgress == null:
		return
	var _ratio := clampf(value, 0.0, 1.0)
	loadingProgress.value = _ratio * 100.0
	loadingStatus.text = text
	loadingPercent.text = "%d%%" % int(round(_ratio * 100.0))


# 镜头每帧锁在英雄脚下那一格,走到哪儿画面跟到哪儿，缩放在常量里 .
func IdleHint() -> String:
	if Call("fnEffectiveMoveMode") == ConstDefine.MOVE_MODE_DIRECT:
		return "WASD / 方向键移动 · 触屏按住画面出摇杆 · 按 E 交互 · 回车聊天"
	return "按 A 显示可行走范围 · 按 B 开角色面板 · 按 E 交互 · 回车聊天"


# 打开设置 .
func OpenSettings() -> void:
	Kernel.Events.Dispatch(Topics.SETTINGS_OPEN_REQUESTED)


# 打开商店 .
func OpenShop() -> void:
	if UIMgr.IsLive():
		UIMgr.Instance.OpenPopup(&"shop", {}, true)


# 包裹,与 B 键同一条事件，界面层负责开关角色/背包面板 .
func OpenBag() -> void:
	Kernel.Events.Dispatch(Topics.CHARACTER_OPEN_REQUESTED)


# 制作面板,再点一次关掉 .
func OpenCraft() -> void:
	if not UIMgr.IsLive():
		return
	if UIMgr.Instance.IsViewOpen(&"craft"):
		UIMgr.Instance.CloseView(&"craft")
		return
	UIMgr.Instance.OpenPopup(&"craft", {}, false)


## 出生格被建筑占住时的落点：逐圈找最近的非实心格（最远 8 圈）。

# 更新hoverhighlight .
func UpdateHoverHighlight(cell: Vector2i) -> void:
	var _obj: Dictionary = {}
	if loaded and cell.x >= 0 and interaction != null:
		_obj = interaction.ObjectAt(cell)
	var _id: String = "" if _obj.is_empty() else str(interaction.ObjectId(_obj))
	if _id == hoverObjId:
		return
	SetObjectTint(hoverObj, false)
	hoverObj = _obj
	hoverObjId = _id
	SetObjectTint(_obj, true)


# 清空hoverhighlight .
func ClearHoverHighlight() -> void:
	SetObjectTint(hoverObj, false)
	hoverObj = {}
	hoverObjId = ""


# 提亮目标立绘,NPC 提自己的 token，物件/森林树提锚点格挂出来的 token .
func SetObjectTint(obj: Dictionary, on: bool) -> void:
	if obj.is_empty():
		return
	if str(obj.get("type", "")) == "npc":
		var _unit: Dictionary = NpcUnits.get(str(obj.get("id", "")), {})
		TintToken(_unit.get("token") as Control, on)
		return
	var _cell := Vector2i(int(obj.get("x", -1)), int(obj.get("y", -1)))
	if _cell.x < 0 or not is_instance_valid(ObjectStream):
		return
	for _raw in ObjectStream.CellTokens().get(_cell, []):
		if _raw is Control:
			TintToken(_raw as Control, on)


# 色调棋子 .
func TintToken(token: Control, on: bool) -> void:
	if token == null or not is_instance_valid(token):
		return
	if on:
		token.modulate = Color(HOVER_TINT.r, HOVER_TINT.g, HOVER_TINT.b, token.modulate.a)
	else:
		token.modulate = Color(1.0, 1.0, 1.0, token.modulate.a)


# 外部探针（tests/world_npc_size_probe）按原名调用，所以这里留一层转发 .
func ShowCellInfo(cell: Vector2i) -> void:
	if cell.x < 0 or not WORLD_LOGIC.InBounds(cell, MapW, MapH):
		SetCellInfo(" ")
		return
	var _text := "(%d, %d) · %s" % [
		cell.x + 1, cell.y + 1, GEN.TerrainName(WORLD_LOGIC.TerrainAt(Map, cell)),
	]
	var _obj: Dictionary = ObjectsByCell.get(cell, {})
	if not _obj.is_empty():
		_text += " · " + GEN.ObjectName(_obj)
	SetCellInfo(_text)


# 交互件的结果只往 HUD 聊天里喂一行 .
func OnInteractionResult(text: String) -> void:
	if hud != null:
		hud.PushChat(text)
	else:
		AppendHint(text)


# 交互件算"走到哪一格"时问视图这一格能不能站,只认网格，不认物件 .
func UpdateHeroLabel() -> void:
	SetHeroLabel("%s · (%d, %d) · %s" % [
		HeroName, HeroCell.x + 1, HeroCell.y + 1,
		GEN.TerrainName(WORLD_LOGIC.TerrainAt(Map, HeroCell)),
	])


# 提示/信息三条带归 UI 件 HudBar,这里只留转接，_hud 没挂上时静默跳过 .
func SetHint(text: String) -> void:
	if hud != null:
		hud.SetHint(text)


# appendhint .
func AppendHint(text: String) -> void:
	if hud != null:
		hud.AppendHint(text)


# 设置格info .
func SetCellInfo(text: String) -> void:
	if hud != null:
		hud.SetCellInfo(text)


# 设置英雄标签 .
func SetHeroLabel(text: String) -> void:
	if hud != null:
		hud.SetHeroLabel(text)


# ------------------------------------------------------------------ 小地图

# 小地图底图与迷雾材质,转发给迷雾件（配色与绘制规则随件走） .
func SetupMinimap() -> void:
	FogLayer.SetupMinimap(Map.get("tiles", []))
	if ObjectStore != null:
		FogLayer.SetMapObjects(ObjectStore.All())


# 灾后只补受灾格的小地图底色（整图重建 450ms，不能每次灾害都跑） .
func PatchMinimapCells(cells: Array) -> void:
	FogLayer.PatchMinimapCells(cells)


# 小地图英雄点,转发给迷雾件（大图锚点逻辑随件走） .
func UpdateMinimap() -> void:
	FogLayer.UpdateMinimap(HeroCell)


# 移动途中逐帧刷新,按脚下像素位置折算成浮点格，点跟着人连续走 .
func UpdateMinimapLive() -> void:
	if HeroToken == null:
		return
	var _perf: Variant = Kernel.Perf
	var _started := Time.get_ticks_usec()
	FogLayer.UpdateMinimapAt(WORLD_LOGIC.CellAtFloat(Call("fnHeroGround"), MapH, TILE))
	if _perf != null:
		_perf.call("NoteSpan", "小地图live", Time.get_ticks_usec() - _started)


# 切换大地图 .
func ToggleBigMap() -> void:
	if BigMap.visible:
		CloseBigMap()
	else:
		OpenBigMap()


# 打开大地图 .
func OpenBigMap() -> void:
	if not loaded:
		return
	Call("fnCancelPathJob")
	UpdateMinimap()
	if ObjectStore != null:
		FogLayer.RefreshBigMapMarkers(ObjectStore.All())
	BigMap.show()


# 关闭大地图 .
func CloseBigMap() -> void:
	BigMap.hide()


# 大地图点选,自由镜头时把镜头跳到该格（调试） .
func OnBigMapCellPicked(cell: Vector2i) -> void:
	if cell.x < 0:
		return
	var _centered: bool = bool(CallArg("fnFreeCameraCenter", cell))
	if not _centered:
		var _started: bool = bool(CallArg("fnBigMapPathTo", cell))
		print("BIGMAP_PICK cell=(%d,%d) path=%s" % [cell.x, cell.y, str(_started)])
	CloseBigMap()


# 聊天回显统一走 UI 底栏,HudBar 没挂上时丢弃 .
func PushChat(text: String, channel: String = "", subchannel: String = "") -> void:
	if hud != null:
		hud.PushChat(text, channel, subchannel)


# UI 底栏发上来的聊天行,命令字（/m 传送）是世界的活，普通行回显进对应频道/子频道 .
func OnChatSubmitted(line: String, channel: String = "world", subchannel: String = "") -> void:
	if TryDebugCommand(line):
		return
	PushChat("我：" + line, channel, subchannel)


# 输入框命令,/m x,y（坐标从 1 起，中英文逗号都认）按回车直接传送 .
func TryDebugCommand(line: String) -> bool:
	var _trimmed := line.strip_edges()
	var _lower := _trimmed.to_lower()
	if _lower == "fog" or _lower == "/fog":
		Call("fnRevealAllFog")
		PushChat("迷雾已全开（fog）")
		return true
	if _lower == "fish" or _lower == "/fish":
		PushChat(str(Call("fnFishReport")))
		return true
	if _lower == "localcamera" or _lower == "/localcamera":
		var _on: bool = bool(Call("fnToggleFreeCamera"))
		if _on:
			PushChat("自由镜头开：右键拖动平移；再输 localCamera 回角色")
		else:
			PushChat("自由镜头关：镜头回角色，移动恢复")
		return true
	if line.substr(0, 2).to_lower() != "/m":
		return false
	var _body := line.substr(2).strip_edges()
	_body = _body.replace("，", ",").replace(" ", "").replace("　", "")
	var _parts := _body.split(",", false)
	if _parts.size() != 2 or not _parts[0].is_valid_int() or not _parts[1].is_valid_int():
		PushChat("用法：/m x,y（例：/m 64,149，中文逗号也行）")
		return true
	var _cell := Vector2i(int(_parts[0]) - 1, int(_parts[1]) - 1)
	if not WORLD_LOGIC.InBounds(_cell, MapW, MapH):
		PushChat("坐标超出地图：x 1~%d，y 1~%d" % [MapW, MapH])
		return true
	CallArg("fnTeleportHero", _cell)
	PushChat("已传送到 (%d, %d)" % [_cell.x + 1, _cell.y + 1])
	return true


# 时钟 .
var clock:
	get:
		return Call("get__clock")
	set(value):
		CallArg("set__clock", value)


# 标题文本 .
func TitleText() -> String:
	var _mapName := str(Map.get("name", "世界"))
	if not ClockMgr.IsLive():
		return _mapName
	return "%s · %s" % [_mapName, str(clock.DateText())]


# 当时钟daychanged .
func OnClockDayChanged(_day: int) -> void:
	if loaded:
		TitleLabel.text = TitleText()
	# 日切补刷（S3 归 sim）：sim.Tick 跨天时自己调 ledger.RespawnDue，这里不再补刷。


## 怪物死亡消息（Topics.MONSTER_DIED）转发账本：记死亡天 + DespawnObject 拆件。
## 战斗接入后在结算处 dispatch 这条消息即可；账本没建（世界没装载）时消息静默丢弃。
