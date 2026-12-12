extends Node

## HUD 桥（world_view 模块化第 11 块）：底栏/聊天/小地图/大地图/面板/读条/提示。
## 依赖显式注入：UI 节点与视图状态走窄 host 的读/写闭包，模块内不认 world_view 本体。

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

## 窄 host：只认组合根递进来的读/写与动作，不拿整个 world_view。
var host: Dictionary = {}


func Setup(host: Dictionary) -> void:
	self.host = host


func Call(name: String) -> Variant:
	var _cb: Variant = host.get(name)
	if _cb is Callable and (_cb as Callable).is_valid():
		return (_cb as Callable).call()
	return null


func CallArg(name: String, arg: Variant) -> Variant:
	var _cb: Variant = host.get(name)
	if _cb is Callable and (_cb as Callable).is_valid():
		return (_cb as Callable).call(arg)
	return null


var fogLayer:
	get:
		return Call("get__fog_layer")
	set(value):
		CallArg("set__fog_layer", value)


var gatherCancel: Callable


var gatherDone: Callable


var gatherLoading: Control = null


var heroCell:
	get:
		return Call("get__hero_cell")
	set(value):
		CallArg("set__hero_cell", value)


var heroName:
	get:
		return Call("get__hero_name")
	set(value):
		CallArg("set__hero_name", value)


var heroToken:
	get:
		return Call("get__hero_token")
	set(value):
		CallArg("set__hero_token", value)


var hoverObj: Dictionary = {}


var hoverObjId := ""


var hud: Variant = null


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


var loadingPercent: Label = null


var loadingProgress: ProgressBar = null


var loadingRoot: Control = null


var loadingStatus: Label = null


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


var npcUnits:
	get:
		return Call("get__npc_units")
	set(value):
		CallArg("set__npc_units", value)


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


var objectsByCell:
	get:
		return Call("get__objects_by_cell")
	set(value):
		CallArg("set__objects_by_cell", value)


var AIButton: Button = null


var AIPanel: Control = null


var BackButton: Button = null


var BigMap: Control = null


var BigMapAspect: AspectRatioContainer = null


var BigMapClose: Button = null


var BigMapHero: Panel = null


var BigMapImage: TextureRect = null


var BigMapMarkers: Control = null


var BigMapTitle: Label = null


var BottomBar: PanelContainer = null


var ChatPopup: PanelContainer = null


var BagButton: Button = null


var CraftButton: Button = null


var DebugPanel: Control = null


var DigButton: Button = null


var LoadingUI: CanvasLayer = null


var Map:
	get:
		return Call("get_map")
	set(value):
		CallArg("set_map", value)


var MapButton: Button = null


var MiniHero: Panel = null


var MiniMarkers: Control = null


var MiniTexture: TextureRect = null


var Minimap: Control = null


var QuestDetailAnchor: Control = null


var QuestTrackerAnchor: Control = null


var SettingsButton: Button = null


var ShopButton: Button = null


var TeamEditPanel: Control = null


var TeamSlotBar: Control = null


var TeamToggle: Button = null


var TitleLabel: Label = null


var UI: Control = null


var UICenter:
	get:
		return Call("getUiCenter")
	set(value):
		CallArg("setUiCenter", value)


var VirtualJoystick: Control = null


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
		_pan.connect("CellPicked", Callable(self, "onBigMapCellPicked"))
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
		hud.ChatSubmitted.connect(Callable(self, "onChatSubmitted"))
	SettingsButton.pressed.connect(Callable(self, "openSettings"))
	ShopButton.pressed.connect(Callable(self, "openShop"))
	if BagButton != null:
		BagButton.pressed.connect(Callable(self, "openBag"))
	if CraftButton != null:
		CraftButton.pressed.connect(Callable(self, "openCraft"))
	if DigButton != null:
		DigButton.pressed.connect(func() -> void: Call("fnDigGround"))
	if VirtualJoystick != null and VirtualJoystick.has_signal("DirectionChanged"):
		VirtualJoystick.connect("DirectionChanged",
			func(direction: Vector2) -> void: CallArg("fnStickDirection", direction))
	QuestMgr.Instance.AttachHud(QuestTrackerAnchor, QuestDetailAnchor)
	MakeHudClickThrough(UI)


## 事件文本入口（环境桥经组合根转发）：写到底栏事件框。
func PushEvent(text: String) -> void:
	if hud != null:
		hud.PushEvent(text)


func EnsureGatherLoading() -> void:
	if gatherLoading != null and is_instance_valid(gatherLoading):
		return
	var _packed := load(GATHER_LOADING_SCENE) as PackedScene
	if _packed == null:
		return
	gatherLoading = _packed.instantiate() as Control
	UICenter.add_child(gatherLoading)
	gatherLoading.connect(&"Completed", Callable(self, "onGatherLoadingCompleted"))
	gatherLoading.connect(&"Cancelled", Callable(self, "onGatherLoadingCancelled"))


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
	gatherLoading.call("Begin", duration, title)


func OnGatherLoadingCompleted() -> void:
	var _done: Callable = gatherDone
	gatherDone = Callable()
	gatherCancel = Callable()
	if not _done.is_valid() or gatherLoading == null:
		return
	ShowGatherResult(_done.call())


func OnGatherLoadingCancelled() -> void:
	var _cancel: Callable = gatherCancel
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


## 采集读条进行中：任何移动指令（点地/摇杆/键盘/传送）都先中断采集再执行——
## 可以强制移动，但会中断（用户 11-14 定案）。不在读条时什么都不做。
func CancelGatherOnMove() -> void:
	if gatherLoading == null or not is_instance_valid(gatherLoading):
		return
	if bool(gatherLoading.call("IsRunning")):
		gatherLoading.call("Cancel")


## 逐帧推进：地图生成按阶段出进度，物件/网格按行铺，读条状态行显示当前做的事。
func MakeHudClickThrough(node: Node) -> void:
	for _child in node.get_children():
		# 大地图是一层要挡住下层的遮罩，不能跟着 HUD 一起穿透。
		if _child == BigMap:
			continue
		# 底栏三条带与聊天弹窗归 UI 件 hud_bar 自管鼠标，这里整体跳过。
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
## 两帧闸门在天气件里（weather_layer.render_tick）；件被摘掉时天气全静，世界其余部分照常。
func IdleHint() -> String:
	if Call("fnEffectiveMoveMode") == ConstDefine.MOVE_MODE_DIRECT:
		return "WASD / 方向键移动 · 触屏按住画面出摇杆 · 按 E 交互 · 回车聊天"
	return "按 A 显示可行走范围 · 按 B 开角色面板 · 按 E 交互 · 回车聊天"


func OpenSettings() -> void:
	Kernel.Events.Dispatch(Topics.SETTINGS_OPEN_REQUESTED)


func OpenShop() -> void:
	if UIMgr.IsLive():
		UIMgr.Instance.OpenPopup(&"shop", {}, true)


## 包裹：与 B 键同一条事件，界面层负责开关角色/背包面板。
func OpenBag() -> void:
	Kernel.Events.Dispatch(Topics.CHARACTER_OPEN_REQUESTED)


## 制作面板：再点一次关掉；打开时制作视图自己会把右侧角色面板一并打开。
func OpenCraft() -> void:
	if not UIMgr.IsLive():
		return
	if UIMgr.Instance.IsViewOpen(&"craft"):
		UIMgr.Instance.CloseView(&"craft")
		return
	UIMgr.Instance.OpenPopup(&"craft", {}, false)


## 出生格被建筑占住时的落点：逐圈找最近的非实心格（最远 8 圈）。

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


func ClearHoverHighlight() -> void:
	SetObjectTint(hoverObj, false)
	hoverObj = {}
	hoverObjId = ""


## 提亮目标立绘：NPC 提自己的 token，物件/森林树提锚点格挂出来的 token。
## 只动 RGB，alpha 留给迷雾淡入/遮挡半隐（物件件的 update_occlusion 每帧写 alpha）。
func SetObjectTint(obj: Dictionary, on: bool) -> void:
	if obj.is_empty():
		return
	if str(obj.get("type", "")) == "npc":
		var _unit: Dictionary = npcUnits.get(str(obj.get("id", "")), {})
		TintToken(_unit.get("token") as Control, on)
		return
	var _cell := Vector2i(int(obj.get("x", -1)), int(obj.get("y", -1)))
	if _cell.x < 0 or not is_instance_valid(objectStream):
		return
	for _raw in objectStream.CellTokens().get(_cell, []):
		if _raw is Control:
			TintToken(_raw as Control, on)


func TintToken(token: Control, on: bool) -> void:
	if token == null or not is_instance_valid(token):
		return
	if on:
		token.modulate = Color(HOVER_TINT.r, HOVER_TINT.g, HOVER_TINT.b, token.modulate.a)
	else:
		token.modulate = Color(1.0, 1.0, 1.0, token.modulate.a)


## 外部探针（tests/world_npc_size_probe）按原名调用，所以这里留一层转发。
func ShowCellInfo(cell: Vector2i) -> void:
	if cell.x < 0 or not WORLD_LOGIC.InBounds(cell, mapW, mapH):
		SetCellInfo(" ")
		return
	var _text := "(%d, %d) · %s" % [
		cell.x + 1, cell.y + 1, GEN.TerrainName(WORLD_LOGIC.TerrainAt(Map, cell)),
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
func UpdateHeroLabel() -> void:
	SetHeroLabel("%s · (%d, %d) · %s" % [
		heroName, heroCell.x + 1, heroCell.y + 1,
		GEN.TerrainName(WORLD_LOGIC.TerrainAt(Map, heroCell)),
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
	fogLayer.SetupMinimap(Map.get("tiles", []))
	if objectStore != null:
		fogLayer.SetMapObjects(objectStore.All())


## 灾后只补受灾格的小地图底色（整图重建 450ms，不能每次灾害都跑）。
func PatchMinimapCells(cells: Array) -> void:
	fogLayer.PatchMinimapCells(cells)


## 小地图英雄点：转发给迷雾件（大图锚点逻辑随件走）。
func UpdateMinimap() -> void:
	fogLayer.UpdateMinimap(heroCell)


## 移动途中逐帧刷新：按脚下像素位置折算成浮点格，点跟着人连续走。
func UpdateMinimapLive() -> void:
	if heroToken == null:
		return
	var _perf: Variant = Kernel.Perf
	var _started := Time.get_ticks_usec()
	fogLayer.UpdateMinimapAt(WORLD_LOGIC.CellAtFloat(Call("fnHeroGround"), mapH, TILE))
	if _perf != null:
		_perf.call("NoteSpan", "小地图live", Time.get_ticks_usec() - _started)


func ToggleBigMap() -> void:
	if BigMap.visible:
		CloseBigMap()
	else:
		OpenBigMap()


func OpenBigMap() -> void:
	if not loaded:
		return
	Call("fnCancelPathJob")
	UpdateMinimap()
	if objectStore != null:
		fogLayer.RefreshBigMapMarkers(objectStore.All())
	BigMap.show()


func CloseBigMap() -> void:
	BigMap.hide()


## 大地图点选：自由镜头时把镜头跳到该格（调试）；普通模式下这是“去哪”指令——
## 目标必须可行走，世界侧直接拒绝实心格并提示，可走目标复用世界点地的寻路管线。
## 无论发起与否都收起大地图：拒绝/寻路的提示在底栏，收起来才看得见。
func OnBigMapCellPicked(cell: Vector2i) -> void:
	if cell.x < 0:
		return
	var _centered: bool = bool(CallArg("fnFreeCameraCenter", cell))
	if not _centered:
		var _started: bool = bool(CallArg("fnBigMapPathTo", cell))
		print("BIGMAP_PICK cell=(%d,%d) path=%s" % [cell.x, cell.y, str(_started)])
	CloseBigMap()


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
	if not WORLD_LOGIC.InBounds(_cell, mapW, mapH):
		PushChat("坐标超出地图：x 1~%d，y 1~%d" % [mapW, mapH])
		return true
	CallArg("fnTeleportHero", _cell)
	PushChat("已传送到 (%d, %d)" % [_cell.x + 1, _cell.y + 1])
	return true


var clock:
	get:
		return Call("get__clock")
	set(value):
		CallArg("set__clock", value)


func TitleText() -> String:
	var _mapName := str(Map.get("name", "世界"))
	if not ClockMgr.IsLive():
		return _mapName
	return "%s · %s" % [_mapName, str(clock.DateText())]


func OnClockDayChanged(_day: int) -> void:
	if loaded:
		TitleLabel.text = TitleText()
	# 日切补刷（S3 归 sim）：sim.tick 跨天时自己调 ledger.respawn_due，这里不再补刷。


## 怪物死亡消息（Topics.MONSTER_DIED）转发账本：记死亡天 + despawn_object 拆件。
## 战斗接入后在结算处 dispatch 这条消息即可；账本没建（世界没装载）时消息静默丢弃。
