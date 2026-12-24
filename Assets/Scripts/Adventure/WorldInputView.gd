extends Node

# 输入视图 (WorldView 模块化第 7 块), 负责点地/摇杆/键盘直走/移动范围/寻路任务/镜头 .
@warning_ignore("shadowed_global_identifier")
# 世界逻辑脚本资源, 提供格子坐标换算, 寻路与移动范围计算 .
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
# 地图生成脚本资源, 这里只用来查地形名字 .
const GEN := preload("res://Assets/Scripts/Adventure/MapGenerator.gd")
# 输入模型脚本资源, 提供按键动作名与队伍槽位编号换算 .
const INPUT_MODEL := preload("res://Assets/Scripts/Input/InputModel.gd")
# 世界模拟模型定义, 提供移动指令与错误码常量 .
const SIM_MODEL := preload("res://Assets/Scripts/Adventure/sim/WorldSimModelDefine.gd")
# 移动控制器模型脚本资源, 从英雄定义里解析地面移动参数 .
const LOCOMOTION_MODEL := preload("res://Assets/Scripts/Locomotion/LocomotionModel.gd")
# 主角移动控制器脚本, 负责点击路径与直走两种推进 .
const HERO_CONTROLLER := preload("res://Assets/Scripts/Locomotion/HeroController.gd")
# 地面介质脚本, 绑定网格后判断某格能否被主角踩进去 .
const MEDIUM_GROUND := preload("res://Assets/Scripts/Locomotion/MediumGround.gd")
# 权威协议模型, 提供移动指令类型常量 .
const PROTOCOL := preload("res://Assets/Scripts/Core/authority/AuthorityModel.gd")

# 宿主 .
var host: Dictionary = {}
# 引用 .
var refs: Dictionary = {}
# HUDmod .
var hudMod:
	get: return Ref("hud")
# heromod .
var heroMod:
	get: return Ref("hero")
# 战斗mod .
var battleMod:
	get: return Ref("battle")
# 队伍mod .
var teamMod:
	get: return Ref("team")
# 物件mod .
var objectsMod:
	get: return Ref("objects")
# 天气mod .
var weatherMod:
	get: return Ref("weather")
# 迷雾mod .
var fogMod:
	get: return Ref("fog")
# fishmod .
var fishMod:
	get: return Ref("fish")
# disastermod .
var disasterMod:
	get: return Ref("disaster")
# birdmod .
var birdMod:
	get: return Ref("bird")
# interactionmod .
var interactionMod:
	get: return Ref("interaction")
# 流式mod .
var streamMod:
	get: return Ref("stream")
# simmod .
var simMod:
	get: return Ref("sim")
# 瓦片 .
var tile := Vector2(176.0, 88.0)
# 移动范围 .
var moveRange := 10
# hero尺寸 .
var HeroSize := Vector2(150.0, 176.0)
# cam步进 .
var camStep := 1.10
# cam最小 .
var camMin := 0.30
# cam最大 .
var camMax := 0.90
# 路径margin .
var pathMargin := 5
# 路径步进us .
var pathStepUs := 3500
# 大地图整图寻路每帧允许消耗的时间预算, 单位微秒 .
const MAP_PATH_STEP_US := 8000
# 大地图整图寻路同步段允许消耗的时间预算, 单位微秒 .
const MAP_PATH_SYNC_US := 8000
# 大地图整图寻路最多展开的格子数, 防止退化成全图搜索 .
const MAP_PATH_MAX_EXPANDED := 60000
# touchgrace .
var touchGrace := 350
# 摇杆threshold .
var stickThreshold := 18.0
# herospeedconst .
var heroSpeedConst := 300.0
# 周围邻格 .
var aroundNeighbors: Array = []
# 宿主回调, 玩家点地后尝试让角色走到指定格 .
var fnTryPlayerMove := Callable()
# 宿主回调, 把格子换算成主角脚下的像素位置 .
var fnHeroPos := Callable()
# 宿主回调, 取游戏内当前分钟数, 用来算雷击定身剩余时间 .
var fnClockMinute := Callable()
# 宿主回调, 镜头缩放变化后同步移动范围描边的线宽 .
var fnSyncRangeScale := Callable()
# 宿主回调, 世界地图当前是否可见可接受按键 .
var fnWorldVisible := Callable()
# 宿主回调, 取主角脚下地面点的像素位置 .
var fnHeroGround := Callable()


# 装配 .
func Setup(host: Dictionary) -> void:
	self.host = host
	refs = self.host.get("refs", {})
	tile = self.host.get("cTile", tile)
	moveRange = int(self.host.get("cMoveRange", moveRange))
	HeroSize = self.host.get("cHeroSize", HeroSize)
	# 读取镜头缩放, 路径寻路预算, 触摸宽限与摇杆死区阈值 .
	camStep = float(self.host.get("cCamStep", camStep))
	camMin = float(self.host.get("cCamMin", camMin))
	camMax = float(self.host.get("cCamMax", camMax))
	pathMargin = int(self.host.get("cPathMargin", pathMargin))
	pathStepUs = int(self.host.get("cPathStepUs", pathStepUs))
	touchGrace = int(self.host.get("cTouchGrace", touchGrace))
	stickThreshold = float(self.host.get("cStickThreshold", stickThreshold))
	heroSpeedConst = float(self.host.get("cHeroSpeedPx", heroSpeedConst))
	# 读取邻格表与各项宿主回调, 回调缺省时为空 .
	aroundNeighbors = self.host.get("cAroundNeighbors", aroundNeighbors)
	fnTryPlayerMove = self.host.get("fnTryPlayerMove", Callable())
	fnHeroPos = self.host.get("fnHeroPos", Callable())
	fnClockMinute = self.host.get("fnClockMinute", Callable())
	fnSyncRangeScale = self.host.get("fnSyncRangeScale", Callable())
	fnWorldVisible = self.host.get("fnWorldVisible", Callable())
	fnHeroGround = self.host.get("fnHeroGround", Callable())


# 引用 .
func Ref(name: String) -> Variant:
	# 取出引用表里的注册项, 可能是可直接调用的值 .
	var _cb: Variant = refs.get(name)
	return _cb.call() if _cb is Callable and (_cb as Callable).is_valid() else _cb


# call .
func Call(name: String) -> Variant:
	# 取出宿主表里注册的回调项 .
	var _cb: Variant = host.get(name)
	return _cb.call() if _cb is Callable and (_cb as Callable).is_valid() else null


# callarg .
func CallArg(name: String, arg: Variant) -> Variant:
	# 取出宿主表里的回调项, 稍后带上单个参数调用 .
	var _cb: Variant = host.get(name)
	return _cb.call(arg) if _cb is Callable and (_cb as Callable).is_valid() else null


# 到达格 .
var ArrivalCell = Vector2i(-1, -1)


# 到达毫秒 .
var ArrivalMsec = 0


# 鸟层 .
var BirdLayer:
	get:
		return Call("get__bird_layer")
	set(value):
		CallArg("set__bird_layer", value)


# 镜头segstart .
var cameraSegStart := Vector2.ZERO


# 镜头缩放 .
var CameraZoom := 0.5

# free镜头 .
var FreeCamera := false
# free镜头drag .
var freeCameraDrag := false


# 直接行走 .
var DirectWalking = false


# 天灾层 .
var DisasterLayer:
	get:
		return Call("get__disaster_layer")
	set(value):
		CallArg("set__disaster_layer", value)


# 鱼层 .
var FishLayer:
	get:
		return Call("get__fish_layer")
	set(value):
		CallArg("set__fish_layer", value)


# 迷雾层 .
var FogLayer:
	get:
		return Call("get__fog_layer")
	set(value):
		CallArg("set__fog_layer", value)


# 自由受阻 .
var FreeBlocked = false


# gate配对 .
var GatePairs:
	get:
		return Call("get__gate_pairs")
	set(value):
		CallArg("set__gate_pairs", value)


# 网格 .
var grid:
	get:
		return Call("get__grid")
	set(value):
		CallArg("set__grid", value)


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


# 英雄定义 .
var HeroDef:
	get:
		return Call("get__hero_def")
	set(value):
		CallArg("set__hero_def", value)


# 英雄朝向 .
var HeroFacing:
	get:
		return Call("get__hero_facing")
	set(value):
		CallArg("set__hero_facing", value)


# 英雄速度像素 .
var HeroSpeedPx:
	get:
		return Call("get__hero_speed_px")
	set(value):
		CallArg("set__hero_speed_px", value)


# 英雄眩晕直到分钟 .
var HeroStunUntilMinute:
	get:
		return Call("get__hero_stun_until_minute")
	set(value):
		CallArg("set__hero_stun_until_minute", value)


# 增益轮询计时, 到期不发信号, 靠它把速度收回来 .
var buffSpeedPoll := 0.0

# 上一帧看到的增益速度百分比, 变了才让 loader 重算像素速度 .
var lastBuffSpeedPct := 0.0


# 英雄棋子 .
var HeroToken:
	get:
		return Call("get__hero_token")
	set(value):
		CallArg("set__hero_token", value)


# hover格 .
var hoverCell := Vector2i(-1, -1)


# HUD .
var hud:
	get:
		return Call("get__hud")
	set(value):
		CallArg("set__hud", value)


# interaction .
var interaction:
	get:
		return Call("get__interaction")
	set(value):
		CallArg("set__interaction", value)


# lasttouch毫秒 .
var lastTouchMsec = -10000


# 已装载 .
var loaded:
	get:
		return Call("get__loaded")
	set(value):
		CallArg("set__loaded", value)


# 地图高度 .
var MapH:
	get:
		return Call("get__map_h")
	set(value):
		CallArg("set__map_h", value)


# 地图尺寸 .
var MapSize:
	get:
		return Call("get__map_size")
	set(value):
		CallArg("set__map_size", value)


# 地图宽度 .
var MapW:
	get:
		return Call("get__map_w")
	set(value):
		CallArg("set__map_w", value)


# 移动模式 .
var MoveMode = ConstDefine.MOVE_MODE_CLICK


# 移动中 .
var moving:
	get:
		return Call("get__moving")
	set(value):
		CallArg("set__moving", value)


# 物件流式 .
var ObjectStream:
	get:
		return Call("get__object_stream")
	set(value):
		CallArg("set__object_stream", value)


# 物件 .
var objects:
	get:
		return Call("get__objects")
	set(value):
		CallArg("set__objects", value)


# 待处理遭遇编号 .
var pendingEncounterId:
	get:
		return Call("get__pending_encounter_id")
	set(value):
		CallArg("set__pending_encounter_id", value)


# 范围激活 .
var RangeActive = false


# 范围格 .
var RangeCells = {}


# 范围图像 .
var RangeImage = null


# 范围贴图 .
var RangeTexture = null


# 模拟 .
var sim:
	get:
		return Call("get__sim")
	set(value):
		CallArg("set__sim", value)


# 摇杆dragmoved .
var stickDragMoved = false


# 摇杆pointer .
var stickPointer = ""


# 摇杆press格 .
var stickPressCell = Vector2i(-1, -1)


# 摇杆pressviewport .
var stickPressViewport = Vector2.ZERO


# 摇杆shown .
var stickShown = false


# 摇杆touchindex .
var stickTouchIndex = -1


# 摇杆vec .
var stickVec = Vector2.ZERO


# 队伍编辑打开 .
var TeamEditOpen:
	get:
		return Call("get__team_edit_open")
	set(value):
		CallArg("set__team_edit_open", value)


# 回合移动 .
var TurnMove = false


# 行走最后位置 .
var WalkLastPos:
	get:
		return Call("get__walk_last_pos")
	set(value):
		CallArg("set__walk_last_pos", value)


# AI面板 .
var AIPanel:
	get:
		return Call("getAiPanel")
	set(value):
		CallArg("setAiPanel", value)


# 大地图 .
var BigMap:
	get:
		return Call("getBigMap")
	set(value):
		CallArg("setBigMap", value)


# 地面 .
var Ground:
	get:
		return Call("getGround")
	set(value):
		CallArg("setGround", value)


# 地图 .
var Map:
	get:
		return Call("getMap")
	set(value):
		CallArg("setMap", value)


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


# virtual摇杆 .
var VirtualJoystick:
	get:
		return Call("getVirtualJoystick")
	set(value):
		CallArg("setVirtualJoystick", value)


# 天气层 .
var WeatherLayer:
	get:
		return Call("getWeatherLayer")
	set(value):
		CallArg("setWeatherLayer", value)


# handlefree镜头input .
func HandleFreeCameraInput(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		# 只处理鼠标右键, 按下开始拖动, 松开结束拖动 .
		var _button := event as InputEventMouseButton
		if _button.button_index == MOUSE_BUTTON_RIGHT:
			# 自由镜头下右键直接按住拖动, 不要求 Alt .
			freeCameraDrag = _button.pressed
		return
	if event is InputEventMouseMotion and freeCameraDrag:
		# 拖动中按鼠标位移平移镜头, 再按边界钳一次 .
		var _motion := event as InputEventMouseMotion
		MapRoot.position += _motion.relative
		ClampCamera()


# 自由镜头下把镜头中心跳到指定格, 供大地图点选调用 .
func CenterCameraOn(cell: Vector2i) -> bool:
	if not FreeCamera or MapClip == null:
		return false
	MapRoot.position = MapClip.size * 0.5 - WORLD_LOGIC.CellCenter(cell, MapH, tile) * CameraZoom
	ClampCamera()
	objectsMod.UpdateStreaming(true)
	return true


# 开关free镜头 .
func ToggleFreeCamera() -> bool:
	FreeCamera = not FreeCamera
	freeCameraDrag = false
	# 打开自由镜头时先中止寻路与行走, 并清掉直走和受阻状态 .
	if FreeCamera:
		CancelPathJob()
		if HeroController != null:
			HeroController.Abort()
		moving = false
		DirectWalking = false
		FreeBlocked = false
	# 关掉自由镜头时镜头回到主角脚下, 再钳一次边界 .
	else:
		MapRoot.position = CameraPosForHero()
		ClampCamera()
	return FreeCamera


# 当地图输入 .
func OnMapInput(event: InputEvent) -> void:
	if not loaded:
		return
	if FreeCamera:
		HandleFreeCameraInput(event)
		return
	if event is InputEventMouseButton:
		# 滚轮按下时按方向缩放镜头, 放大或缩小一档 .
		var _wheel := event as InputEventMouseButton
		if _wheel.pressed and (_wheel.button_index == MOUSE_BUTTON_WHEEL_UP
				or _wheel.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			ZoomCamera(1 if _wheel.button_index == MOUSE_BUTTON_WHEEL_UP else -1)
			return
	# 直走模式加触屏或调试版时整个平面都是摇杆区, 按下就出, 拖动给方向 .
	if FloatingStickEnabled() and HandleFloatingStickInput(event):
		return
	if event is InputEventMouseMotion:
		# 鼠标所在的格子, 变了才刷新格信息与鱼窝高亮 .
		var _cell: Vector2i = WORLD_LOGIC.CellAt(MapRoot.get_local_mouse_position(), MapW, MapH, tile)
		if _cell != hoverCell:
			hoverCell = _cell
			hudMod.ShowCellInfo(_cell)
			# 鱼窝标记悬停高亮, 鼠标移上去变金色, 确认这格可以钓 .
			if fishMod != null and is_instance_valid(fishMod):
				fishMod.call("SetHoverCell", _cell)
		hudMod.UpdateHoverHighlight(_cell)
		return
	if event is InputEventMouseButton:
		# 只处理按下事件, 抬起时直接忽略 .
		var _button := event as InputEventMouseButton
		if not _button.pressed:
			return
		if _button.button_index == MOUSE_BUTTON_LEFT:
			# 雷击定身期间点地无效, 鼠标悬停照常看格信息 .
			if HeroStunUntilMinute > 0:
				# 定身剩余游戏分钟数, 至少显示 1 分钟 .
				var _remain := maxi(1, HeroStunUntilMinute - fnClockMinute.call())
				hudMod.SetHint("雷击定身中 · 剩余 %d 游戏分钟" % _remain)
				print("CLICK_IGNORED_STUN remain=%d now=%d until=%d" % [
					_remain, fnClockMinute.call(), HeroStunUntilMinute])
				return
			# 点击位置对应的格子, 越界时横坐标为负直接忽略 .
			var _cell: Vector2i = WORLD_LOGIC.CellAt(MapRoot.get_local_mouse_position(), MapW, MapH, tile)
			if _cell.x >= 0:
				hudMod.ShowCellInfo(_cell)
				# 当前是否直走模式, 决定点击后走位还是只处理交互 .
				var _direct := EffectiveMoveMode() == ConstDefine.MOVE_MODE_DIRECT
				# 鱼点, 走到窝旁 2 格内点一下直接开钓鱼面板, 不要求装备鱼竿 .
				# 放在交互件之前, 鱼窝不是物件交互件不认它, 直走模式下也照样生效 .
				if TryOpenFishing(_cell):
					return
				# A 范围是点地模式的辅助层, 摇杆或键盘直走时不参与, 切过来时已经收起 .
				if RangeActive:
					if _direct:
						CloseMoveRange()
					else:
						fnTryPlayerMove.call(_cell)
						return
				if interaction != null:
					# 直走模式下点地图不走位, 只放行范围内能直接生效的交互物点选 .
					var _action: Dictionary = interaction.HandleCellClick(
						_cell, HeroCell, not _direct)
					if bool(_action.get("handled", false)):
						return
					if _direct:
						return
					# 交互件给出的落脚格, 没给就去点击格 .
					var _walkTo: Vector2i = _action.get("walkTo", _cell)
					fnTryPlayerMove.call(_walkTo)
				else:
					if _direct:
						return
					fnTryPlayerMove.call(_cell)


# onhero步进 .
func OnHeroStep(cell: Vector2i, _nextStepTime := 0.0) -> void:
	ReportHeroCell(cell)


# applyhero格 .
func ApplyHeroCell(cell: Vector2i) -> void:
	HeroCell = cell
	# 直走进行中位置是连续插值, 逐格上报只服务 sim 与怪物视野和遭遇判定;
	# 整层排序, 交互范围, 揭雾与小地图留到松手收格时做一次, 避免每格全量刷新 .
	var _directLive: bool = HeroController != null \
		and HeroController.ActiveKind() == ConstDefine.MOVE_MODE_DIRECT \
		and bool(HeroController.IsMoving())
	if moving and HeroController != null \
			and HeroController.ActiveKind() == ConstDefine.MOVE_MODE_CLICK:
		# 移动中拿下一格, 用当前格到下一格的方向更新朝向 .
		var _next: Vector2i = HeroController.NextCell()
		if _next != cell:
			heroMod.SetHeroFacing(WORLD_LOGIC.FacingDir(cell, _next))
	if interaction != null and not _directLive:
		interaction.UpdateHeroCell(cell, false)
	if not moving and not _directLive and FogLayer != null:
		objectsMod.RevealAround(cell)
	if not _directLive:
		objectsMod.ResortSprites()
	# 走路途中小地图由 WorldView 每帧按脚下连续位置刷新, 调用 UpdateMinimapLive;
	# 这里再按格心刷新一次会把点拽到还没走到的格子上, 表现为移动中小地图来回偏移 .
	if FogLayer != null and not moving and not _directLive:
		hudMod.UpdateMinimap()


# reporthero格 .
func ReportHeroCell(cell: Vector2i) -> void:
	if sim == null:
		ApplyHeroCell(cell)
		return
	# 把踩格上报给模拟, 返回是否被受理 .
	var _result: Dictionary = sim.ApplyCommand({"kind": SIM_MODEL.WCMD_HERO_STEP, "cell": [cell.x, cell.y]})
	if not bool(_result.get("ok", false)):
		# 上报失败时以模拟里的权威格为准, 修正本地缓存 .
		var _simCell: Vector2i = sim.HeroCellValue()
		if _simCell.x >= 0 and _simCell != HeroCell:
			ApplyHeroCell(_simCell)


# 这一格上的怪, 没有时返回空字典 .
func MoveHeroTo(cell: Vector2i) -> void:
	if not loaded or not WORLD_LOGIC.InBounds(cell, MapW, MapH):
		return
	# 雷击定身期间不接受新目的地, 已经在走的移动在开始定身时暂停 .
	if HeroStunUntilMinute > 0:
		return
	# 采集中给新目的地算强制移动，先中断采集，再按这条指令走。
	hudMod.CancelGatherOnMove()
	# 直接起步前（比如按 A 或测试调用），先取消挂起的窗口寻路，否则旧任务算完后会把这次的新目标顶掉。
	CancelPathJob()
	# 打断旧路径时先清 moving 再做可达性判定, 否则目标格不可走提前 return 时,
	# 英雄会永久卡死在 moving 为 true 的状态, 旧路径已中止再没人来收尾 .
	if moving:
		if HeroController != null:
			HeroController.Abort()
		moving = false
		# 走到半格时 HeroCell 还停在出发格, 新路径从旧格起算第一步就是往回走,
		# 屏幕上看着就是点一下先弹回去, 这里先按像素位置把所在格对上 .
		SyncHeroCellToPixels()
	# 向模拟发步行指令, 由它判定目标格并生成路径 .
	var _result: Dictionary = sim.ApplyCommand({"kind": PROTOCOL.CMD_MOVE, "cell": [cell.x, cell.y],
		"mode": "walk"})
	if not bool(_result.get("ok", false)):
		battleMod.SyncPendingEncounter()
		hudMod.ShowCellInfo(cell)
		return
	battleMod.SyncPendingEncounter()


# 鼠标离开世界地图时清悬停格与鱼窝标记高亮, 不然最后指着的窝会一直亮着 .
func OnMapMouseExited() -> void:
	hoverCell = Vector2i(-1, -1)
	if fishMod != null and is_instance_valid(fishMod):
		fishMod.call("SetHoverCell", Vector2i(-1, -1))


# 鱼点点击, 格上是鱼窝且在视野内时打开钓鱼面板, 不要求装备鱼竿也不限距离, 视野内就能甩竿 .
func TryOpenFishing(cell: Vector2i) -> bool:
	if fishMod == null or not is_instance_valid(fishMod):
		return false
	if not bool(fishMod.call("HasSpot", cell)):
		return false
	if HeroStunUntilMinute > 0:
		return false
	# 鱼窝在视野外时只提示, 点地模式下顺手走过去 .
	if not CellInView(cell):
		hudMod.SetHint("鱼点不在视野内")
		if EffectiveMoveMode() != ConstDefine.MOVE_MODE_DIRECT:
			fnTryPlayerMove.call(cell)
		return true
	if UIMgr.IsLive() and UIMgr.Instance.IsViewOpen(&"fishing"):
		return true
	# 钓鱼面板已打开就直接返回, 否则登记鱼窝并打断正在走的移动 .
	fishMod.call("RegisterSpot", cell)
	if moving:
		if HeroController != null:
			HeroController.Abort()
		moving = false
		SyncHeroCellToPixels()
	CancelPathJob()
	# 打开面板只是到岸边准备, 不换姿态也不拉线;
	# 甩杆时切钓鱼姿态, 并让这窝鱼停止跳出水面;
	# 收线时竿收回并回站立, 这窝鱼进 10 秒静默;
	# 咬钩窗口 onBite(true/false) 时英雄鱼漂扑腾, 鱼点标记急促翻腾, 这期间鱼不跳 .
	var _onCast := func() -> void:
		heroMod.call("SetFishing", true, cell)
		fishMod.call("HoldSpot", cell)
	# 收线回调, 退出钓鱼姿态并放掉鱼窝的占位 .
	var _onReel := func() -> void:
		heroMod.call("SetFishing", false)
		fishMod.call("SetBite", cell, false)
		fishMod.call("ReleaseHold", cell)
	# 咬钩窗口回调, 按开关同时驱动英雄鱼漂和鱼点标记 .
	var _onBite := func(on: bool) -> void:
		heroMod.call("SetFishingBite", on)
		fishMod.call("SetBite", cell, on)
	# 上鱼过场起点, 取鱼窝格当前的屏幕全局画布位置, 相机开着时随时求值 .
	var _spotScreen := func() -> Vector2:
		# 取地图根节点, 没挂好时返回零向量 .
		var _root: Variant = MapRoot
		if _root == null or not is_instance_valid(_root):
			return Vector2.ZERO
		return (_root as Node2D).get_global_transform() \
			* WORLD_LOGIC.CellCenter(cell, MapH, tile)
	# 打开钓鱼弹窗并拿到面板节点, 面板没起来时为空 .
	var _view: Variant = null
	if UIMgr.IsLive():
		_view = UIMgr.Instance.OpenPopup(&"fishing", {"spot": [cell.x, cell.y],
			"onCast": _onCast, "onReel": _onReel, "onBite": _onBite,
			"spotScreenPos": _spotScreen},
			true, 0.0)
	if _view == null or not is_instance_valid(_view):
		# 面板没起来时, 例如 UI 模块没装载, 别把手工登记和钓鱼姿态留在场上 .
		heroMod.call("SetFishing", false)
		fishMod.call("SetBite", cell, false)
		fishMod.call("ReleaseHold", cell)
		FishingReleaseSpot(cell)
		return false
	# 面板关闭时同样清掉钓鱼姿态, 咬钩状态与鱼窝占位 .
	_view.Closed.connect(func(_v: Variant, _r: Dictionary) -> void:
		heroMod.call("SetFishing", false)
		fishMod.call("SetBite", cell, false)
		fishMod.call("ReleaseHold", cell)
		FishingReleaseSpot(cell))
	return true


# 该格现在是否在镜头可视范围内, 含一点边距, 贴边的鱼窝也能钓 .
func CellInView(cell: Vector2i) -> bool:
	if MapRoot == null or MapClip == null:
		return false
	# 当前镜头能看到的格子矩形, 边距放宽 1 格 .
	var _rect := WORLD_LOGIC.VisibleCellRect(MapRoot.position, MapClip.size,
		MapW, MapH, tile, CameraZoom, 1)
	return _rect.has_point(cell)


# fishingreleasespot .
func FishingReleaseSpot(cell: Vector2i) -> void:
	if fishMod != null and is_instance_valid(fishMod):
		fishMod.call("ReleaseSpot", cell)


# 请求hero移动 .
func RequestHeroMove(cell: Vector2i, requireWalkable := false,
		stepBudgetUs := 0, maxExpanded := -1, syncBudgetUs := -1) -> String:
	if not loaded or not WORLD_LOGIC.InBounds(cell, MapW, MapH):
		return "invalid"
	if HeroStunUntilMinute > 0:
		return "stun"
	# 采集中点了别处算强制移动，先中断采集。读条时人走了采集就断。
	hudMod.CancelGatherOnMove()
	# 记下发起前是否在移动, 传给模拟用于判定打断 .
	var _wasMoving: bool = moving
	if moving:
		if HeroController != null:
			HeroController.Abort()
		moving = false
		SyncHeroCellToPixels()
	CancelPathJob()
	# 大地图点选走整图窗口, 局部窗口 A* 的视野与点击与英雄包围盒是给屏幕内点地用的,
	# 跨图长路要绕障碍时会被盒子边切死, 表现为走不过去或半路回退, 整图窗口靠启发
	# 只展开一条走廊, 上限 maxExpanded 兜底, 不会退化成全图 Dijkstra .
	var _window: Rect2i
	if requireWalkable:
		_window = Rect2i(0, 0, MapW, MapH)
	else:
		_window = PathWindow(cell)
	# 窗口为空说明目标不可用, 直接提示走不过去 .
	if _window.size.x <= 0 or _window.size.y <= 0:
		hudMod.SetHint("走不过去")
		return "noPath"
	if DisasterLayer != null:
		sim.SetPathRev(int(DisasterLayer.GridRev))
	# 组装点击移动指令, 带上窗口, 步行限制与预算参数 .
	var _cmd := {
		"kind": PROTOCOL.CMD_MOVE, "cell": [cell.x, cell.y], "mode": "click",
		"window": _window, "wasMoving": _wasMoving,
		"requireWalkable": requireWalkable, "maxExpanded": maxExpanded,
	}
	if stepBudgetUs > 0:
		_cmd["stepBudgetUs"] = stepBudgetUs
	if syncBudgetUs > 0:
		_cmd["syncBudgetUs"] = syncBudgetUs
	# 向模拟提交移动指令并同步待处理遭遇 .
	var _result: Dictionary = sim.ApplyCommand(_cmd)
	battleMod.SyncPendingEncounter()
	if not bool(_result.get("ok", false)):
		# 指令失败时按错误码给出对应提示 .
		var _err := str(_result.get("error", ""))
		if _err == SIM_MODEL.ERR_BLOCKED:
			hudMod.SetHint("目标不可行走")
		elif _err == SIM_MODEL.ERR_NO_PATH or _err == SIM_MODEL.ERR_NO_TARGET:
			hudMod.SetHint("走不过去")
		return _err
	return ""


# 大地图路径to .
func BigMapPathTo(cell: Vector2i) -> bool:
	if not loaded or not WORLD_LOGIC.InBounds(cell, MapW, MapH):
		return false
	if FreeCamera:
		return false
	if HeroStunUntilMinute > 0:
		# 定身剩余游戏分钟数, 至少显示 1 分钟 .
		var _remain := maxi(1, HeroStunUntilMinute - int(fnClockMinute.call()))
		hudMod.SetHint("雷击定身中 · 剩余 %d 游戏分钟" % _remain)
		return false
	# 目标先验, 地形不可走如山或水或建筑占地时直接拒绝, 不切控制器也不发指令 .
	# 怪格按角色放行, 走到贴身格交战, 和 sim 里 requireWalkable 的判断保持一致 .
	if sim == null or not bool(sim.call("CellWalkable", cell)):
		hudMod.SetHint("目标不可行走")
		return false
	if DirectWalking:
		StopDirectWalk()
	# 标记是否临时把直走控制器借给点击路径 .
	var _borrowedClick := false
	if HeroController != null \
			and HeroController.ActiveKind() != ConstDefine.MOVE_MODE_CLICK:
		HeroController.SetStrategy(ConstDefine.MOVE_MODE_CLICK)
		_borrowedClick = true
	# 用整图窗口参数发起移动, 返回空串表示成功 .
	var _err := RequestHeroMove(cell, true,
		MAP_PATH_STEP_US, MAP_PATH_MAX_EXPANDED, MAP_PATH_SYNC_US)
	if _err != "":
		# 没发起来就把控制器还回去, 别让直走模式平白变成点击模式 .
		if _borrowedClick and HeroController != null \
				and HeroController.ActiveKind() == ConstDefine.MOVE_MODE_CLICK \
				and not HeroController.IsActive() \
				and EffectiveMoveMode() == ConstDefine.MOVE_MODE_DIRECT:
			HeroController.SetStrategy(ConstDefine.MOVE_MODE_DIRECT)
		return false
	if sim != null and sim.PathPending():
		hudMod.SetHint("寻路中…")
	return true


# tick路径job .
func TickPathJob() -> void:
	if sim == null or not sim.PathPending():
		return
	if DisasterLayer != null and int(DisasterLayer.GridRev) != sim.PathRev():
		CancelPathJob()
		return
	sim.TickPathJob(pathStepUs)


# 同步算完时把剩余预算一次性跑掉, 作为点击同步分支的兜底 .
func FinishPathJob() -> void:
	if sim != null:
		sim.FinishPathJob()


# 作废进行中的寻路任务,视图提示由调用方决定 .
func CancelPathJob() -> void:
	if sim != null:
		sim.CancelPathJob()


# 分帧寻路是否还在算, 镜头是否先停在原地 .
func SimPathPending() -> bool:
	return sim != null and sim.PathPending()


# 路径window .
func PathWindow(click: Vector2i) -> Rect2i:
	# 当前镜头可见的格子矩形, 按路径边距放宽 .
	var _rect := WORLD_LOGIC.VisibleCellRect(MapRoot.position, MapClip.size,
		MapW, MapH, tile, CameraZoom, pathMargin)
	# 窗口左边界取视野与点击和英雄格的较小值再外扩 1 格 .
	var _x0 := mini(_rect.position.x, mini(click.x, HeroCell.x) - 1)
	# 窗口上边界取视野与点击和英雄格的较小值再外扩 1 格 .
	var _y0 := mini(_rect.position.y, mini(click.y, HeroCell.y) - 1)
	# 窗口右边界取视野与点击和英雄格的较大值再外扩 1 格 .
	var _x1 := maxi(_rect.position.x + _rect.size.x - 1,
		maxi(click.x, HeroCell.x) + 1)
	# 窗口下边界取视野与点击和英雄格的较大值再外扩 1 格 .
	var _y1 := maxi(_rect.position.y + _rect.size.y - 1,
		maxi(click.y, HeroCell.y) + 1)
	_x0 = maxi(_x0, 0)
	_y0 = maxi(_y0, 0)
	_x1 = mini(_x1, MapW - 1)
	_y1 = mini(_y1, MapH - 1)
	return Rect2i(_x0, _y0, maxi(_x1 - _x0 + 1, 0), maxi(_y1 - _y0 + 1, 0))


# starthero路径 .
func StartHeroPath(path: Array, turnMove := false, fallback := false) -> bool:
	# 把路径统一转成格子数组, 少于两格无法起步 .
	var _cells := CellsToVec(path)
	if _cells.size() < 2:
		hudMod.SetHint("走不过去")
		return false
	if HeroToken == null or HeroController == null \
			or HeroController.ActiveKind() != ConstDefine.MOVE_MODE_CLICK:
		return false
	# 朝向按第一段的方向定, 路径中途拐弯由 OnHeroStep 逐格更新 .
	heroMod.SetHeroFacing(WORLD_LOGIC.FacingDir(HeroCell, _cells[1]))
	# 第一段从身体当下的像素位置出发而不是从格心, 走半格改道时不许先弹回去 .
	if not HeroController.RequestMove(_cells, HeroToken.position):
		hudMod.SetHint("走不过去")
		return false
	# 腿的相位从当前位置接着算, 改道不重置 .
	WalkLastPos = HeroToken.position
	# 首段的镜头从角色此刻的画面位置接着走, 走到半格改道时不能从出发格格心重来,
	# 否则镜头会先弹回上一格, 角色在屏幕上看着就是闪一下往回退 .
	cameraSegStart = MapRoot.position
	moving = true
	if turnMove:
		turnMove = true
	if fallback:
		# 目标被挡住或超出预算时路径只到离点击最近的可达点, 明说一句, 别让人以为停住了 .
		hudMod.SetHint("目标走不到 · 先走到最近可达点")
	else:
		hudMod.SetHint("行军中…")
	return true


# 格tovec .
func CellsToVec(cells: Array) -> Array:
	# 转换后的格子列表 .
	var _out: Array = []
	# 逐个兼容 Vector2i 与二元数组两种写法 .
	for _raw in cells:
		if _raw is Vector2i:
			# 已经是格子类型直接收下 .
			var _asVec: Vector2i = _raw
			_out.append(_asVec)
		elif _raw is Array:
			# 数组写法要求至少含横纵两项 .
			var _arr: Array = _raw
			if _arr.size() >= 2:
				_out.append(Vector2i(int(_arr[0]), int(_arr[1])))
	return _out


# 每帧推进主角移动并写位置/镜头 .
func TickHeroLocomotion(delta: float) -> void:
	if HeroController == null:
		return
	PollBuffSpeed(delta)
	# 推进前的控制器位置, 用来算这一帧的位移 .
	var _before: Vector2 = HeroController.Position()
	# 推进前是否在移动, 用来判断收尾那一帧 .
	var _wasActive: bool = HeroController.IsActive()
	HeroController.Tick(delta)
	# 推进后的控制器位置, 直接写回英雄棋子 .
	var _after: Vector2 = HeroController.Position()
	if HeroController.ActiveKind() == ConstDefine.MOVE_MODE_DIRECT:
		# 自由移动时位置直接来自摇杆控制, 镜头跟连续脚点, 不按格子段插值 .
		HeroToken.position = _after
		# 本帧位移, 有位移才更新朝向和提示 .
		var _moved := _after - _before
		moving = HeroController.IsMoving() and _moved.length() > 0.0001
		if _moved.length() > 0.0001:
			if absf(_moved.x) > 0.5:
				heroMod.SetHeroFacing(1 if _moved.x > 0.0 else -1)
			# 有位移时更新朝向, 清理受阻提示, 非自由镜头下让镜头跟随脚点 .
			if FreeBlocked:
				FreeBlocked = false
				hudMod.SetHint("行军中…")
			if not FreeCamera:
				MapRoot.position = CameraPosForHero()
		return
	moving = HeroController.IsActive()
	if not _wasActive:
		return
	# 收尾那一帧也要写, mover 会把最后一点距离走完, 不写就会差几像素停在格前 .
	HeroToken.position = _after
	if not moving:
		HeroToken.position = fnHeroPos.call(HeroCell)
		return
	# 当前所在格子段, 段信息为空时这帧不写镜头 .
	var _seg: Dictionary = HeroController.SegmentCells()
	if _seg.is_empty():
		return
	# 线段下标, 0 表示第一段 .
	var _index := int(_seg.get("Index", 0))
	# 段起点对应的镜头位置 .
	var _fromPx := CameraPosFor(_seg["from"])
	if _index == 0:
		_fromPx = cameraSegStart
	# 段终点对应的镜头位置 .
	var _toPx := CameraPosFor(_seg["to"])
	if not FreeCamera:
		MapRoot.position = _fromPx.lerp(_toPx, float(_seg["t"]))


# 增益到期不发信号, 只能自己轮询 .
func PollBuffSpeed(delta: float) -> void:
	if not MetaMgr.IsLive():
		return
	# 速度点已含增益, 组装单位时已结算, 增益增减会改速度点, 变了就让 loader 重算像素速度 .
	var _pct := float(MetaMgr.Instance.BuffMods().get("speedPct", 0.0))
	if not is_equal_approx(_pct, lastBuffSpeedPct):
		lastBuffSpeedPct = _pct
		buffSpeedPoll = 0.0
		Call("refreshHeroSpeedPx")
		HeroController.SetTierSpeed(BaseHeroSpeed())
		return
	# 增益百分比没变时, 若速度已经对齐就跳过, 否则每 0.5 秒校正一次 .
	if is_equal_approx(HeroController.Speed(), BaseHeroSpeed()):
		return
	buffSpeedPoll += delta
	if buffSpeedPoll < 0.5:
		return
	buffSpeedPoll = 0.0
	HeroController.SetTierSpeed(BaseHeroSpeed())


# 增益生效/到期都走这里 .
func RefreshHeroSpeed() -> void:
	if host.is_empty() or not loaded:
		return
	# 重置轮询状态并读当前增益百分比, 刷新像素速度后再对齐档位速度 .
	buffSpeedPoll = 0.0
	lastBuffSpeedPct = float(MetaMgr.Instance.BuffMods().get("speedPct", 0.0)) if MetaMgr.IsLive() else 0.0
	Call("refreshHeroSpeedPx")
	if HeroController != null and HeroToken != null:
		HeroController.SetTierSpeed(BaseHeroSpeed())
		return
	SetupHeroLocomotion()


# 基础主角像素速度, loader 已按角色速度点换算好像素每秒 .
func BaseHeroSpeed() -> float:
	return HeroSpeedPx if HeroSpeedPx > 0.0 else heroSpeedConst


# 加成后的主角像素速度, 速度点里已含增益, 这里不再重复乘 .
func BuffedHeroSpeed() -> float:
	return BaseHeroSpeed()


# 建主角移动控制器, 模型来自英雄数据, 没写时按地面步行处理 .
func SetupHeroLocomotion() -> void:
	# 先按当前主控重算像素速度, 换人后速度跟着角色走 .
	Call("refreshHeroSpeedPx")
	# 从英雄定义解析移动模型, 得到各介质的档位表 .
	var _model: Dictionary = LOCOMOTION_MODEL.FromUnit(HeroDef)
	# 主角当前含增益的像素速度 .
	var _speed := BuffedHeroSpeed()
	# 按介质分组的移动参数 .
	var _byMode: Dictionary = _model["byMode"]
	# 地面介质的参数块 .
	var _groundBlock: Dictionary = _byMode["ground"]
	# 地面各速度档位的字典 .
	var _tiers: Dictionary = _groundBlock["tiers"]
	# 解析地面默认档位名 .
	var _walkName := LOCOMOTION_MODEL.ResolvedTierName(_model, "ground")
	# 取默认档位参数, 没有时新建一份 .
	var _walk: Dictionary = _tiers.get(_walkName, {})
	if _walk.is_empty():
		_tiers[_walkName] = _walk
	_walk["speed"] = _speed
	# 新建地面介质并绑定当前网格 .
	var _ground = MEDIUM_GROUND.new()
	_ground.Bind(grid, MapW, MapH)
	# 怪格在网格里是封的, 主角可以踩进去, 贴上是同格或共享一条边, 由玩家身上的遭遇模块判开战 .
	_ground.extraPass = func(cell: Vector2i) -> bool:
		return sim != null and not sim.MonsterObjAt(cell).is_empty()
	HeroController = HERO_CONTROLLER.new()
	HeroController.Setup(_model, {"ground": _ground}, HeroCell,
		func(cell: Vector2i) -> Vector2: return fnHeroPos.call(cell),
		HeroToken.position,
		func(pos: Vector2) -> Vector2i:
			# 以脚底中心判定格子, 纵向略收一点 .
			var _feet := pos + Vector2(HeroSize.x * 0.5, HeroSize.y - 6.0)
			return WORLD_LOGIC.CellAt(_feet, MapW, MapH, tile))
	HeroController.StepReached.connect(OnHeroStep)
	HeroController.Finished.connect(OnHeroMoveFinished)
	HeroController.Blocked.connect(OnHeroBlocked)
	HeroController.SetStrategy(EffectiveMoveMode())


# 按角色当下的像素位置反推所在格 .
func SyncHeroCellToPixels() -> void:
	if HeroToken == null:
		return
	# 用棋子位置加脚底偏移算出脚点 .
	var _center: Vector2 = HeroToken.position + Vector2(HeroSize.x * 0.5, HeroSize.y - 6.0)
	# 脚点所在格, 越界时横坐标为负 .
	var _cell := WORLD_LOGIC.CellAt(_center, MapW, MapH, tile)
	if _cell.x >= 0:
		ReportHeroCell(_cell)
		if HeroController != null:
			HeroController.SetCell(_cell)


# 打断后点的就是脚下这格, 把角色从半格位置收回格心, 别停在两格之间 .
func SettleHeroOnCell() -> void:
	# 当前记账格对应的格心像素位置 .
	var _target: Vector2 = fnHeroPos.call(HeroCell)
	if HeroToken.position.distance_to(_target) < 0.5:
		OnHeroMoveFinished(HeroCell)
		return
	# 用一条起点到它自己的一步路收心, 位移仍由 mover 推进 .
	if HeroController == null \
			or HeroController.ActiveKind() != ConstDefine.MOVE_MODE_CLICK \
			or not HeroController.RequestMove([HeroCell, HeroCell], HeroToken.position):
		HeroToken.position = _target
		OnHeroMoveFinished(HeroCell)
		return
	# 收心这一步的两端是同一格, 镜头从当前位置接, 避免沿用上一条路径的起点 .
	cameraSegStart = MapRoot.position
	moving = true


# onhero移动finished .
func OnHeroMoveFinished(lastCell: Vector2i) -> void:
	moving = false
	if HeroController != null \
			and HeroController.ActiveKind() == ConstDefine.MOVE_MODE_DIRECT:
		DirectWalking = false
		FreeBlocked = false
	ArrivalCell = lastCell
	ArrivalMsec = Time.get_ticks_msec()
	# 标记模拟是否受理了落位结算 .
	var _settled := false
	if sim != null:
		# 向模拟提交落位结算指令 .
		var _result: Dictionary = sim.ApplyCommand({
			"kind": SIM_MODEL.WCMD_HERO_SETTLE, "cell": [lastCell.x, lastCell.y],
		})
		_settled = bool(_result.get("ok", false))
		if not _settled and HeroCell != lastCell:
			ApplyHeroCell(lastCell)
	else:
		ApplyHeroCell(lastCell)
	# 缓存和 sim 的权威格对齐。settle 事件里的英雄位置事件也可能已经写过一次，这里重复执行也不会出问题。
	if _settled and sim != null:
		# 取模拟里的权威格, 与本地缓存不一致时以它为准 .
		var _simCell: Vector2i = sim.HeroCellValue()
		if _simCell.x >= 0 and _simCell != HeroCell:
			ApplyHeroCell(_simCell)
	AfterHeroArrived(lastCell)


# 到点后的表现半,揭雾收尾,提示,交互格,小地图 .
func AfterHeroArrived(lastCell: Vector2i) -> void:
	# 到点结算再推一次, 打断或连点期间攒着没推的那几格, 到这里一并补上 .
	objectsMod.RevealAround(lastCell)
	objects.ResetReveal(lastCell)
	# TurnMove 在这里读并清, 点地发起的移动走完才出移动结束和按 A 继续的提示 .
	var _suffix := ""
	if TurnMove:
		_suffix = " · 按 A 继续"
		TurnMove = false
	# 回合制移动走完时提示按 A 继续, 否则恢复队伍待机提示 .
	if _suffix.is_empty():
		hudMod.SetHint(teamMod.IdleHint())
	else:
		hudMod.SetHint("移动结束" + _suffix)
	# 刷新英雄标签, 小地图与当前格信息 .
	hudMod.UpdateHeroLabel()
	hudMod.UpdateMinimap()
	hudMod.ShowCellInfo(HeroCell)
	if not _suffix.is_empty():
		hudMod.AppendHint(_suffix)
	if interaction != null:
		interaction.UpdateHeroCell(lastCell, true)
		# 当前可交互目标名, 有名字就刷新提示 .
		var _targetName: String = interaction.CurrentTargetName()
		if not _targetName.is_empty():
			hudMod.SetHint("可交互：%s（按 E / 点击）" % _targetName)


# 传送hero .
func TeleportHero(cell: Vector2i) -> void:
	if not loaded or Map.is_empty() or not WORLD_LOGIC.InBounds(cell, MapW, MapH):
		return
	# 传送是强制移动, 采集中先中断采集, 点怪的交战意图一并作废, 传送落地不自动开战 .
	hudMod.CancelGatherOnMove()
	if HeroController != null:
		HeroController.Abort()
	CancelPathJob()
	moving = false
	TurnMove = false
	if RangeActive:
		CloseMoveRange()
	if sim != null:
		# 向模拟提交传送指令 .
		var _result: Dictionary = sim.ApplyCommand({
			"kind": SIM_MODEL.WCMD_HERO_TELEPORT, "cell": [cell.x, cell.y],
		})
		battleMod.SyncPendingEncounter()
		if bool(_result.get("ok", false)):
			# 模拟受理后打开落点格, 否则只更新本地缓存 .
			sim.OpenCell(cell)
		else:
			ApplyHeroCell(cell)
	else:
		ApplyHeroCell(cell)
	# 直接摆好英雄棋子, 清掉直走与受阻状态, 再通知控制器传送 .
	HeroToken.position = fnHeroPos.call(cell)
	WalkLastPos = HeroToken.position
	DirectWalking = false
	FreeBlocked = false
	if HeroController != null:
		HeroController.Teleport(HeroToken.position, cell)
	# 落位后的表现半与逐格踏进一致, 处理交互格, 揭雾, 层序和小地图, 即旧 OnHeroStep 的职责 .
	ApplyHeroCell(cell)
	objects.ResetReveal(cell)
	CenterOn(cell)
	hudMod.UpdateHeroLabel()
	hudMod.UpdateMinimap()
	hudMod.ShowCellInfo(cell)
	# 刷新界面并按地形给出传送落点提示 .
	hudMod.SetHint("传送到 (%d, %d) · %s" % [
		cell.x + 1, cell.y + 1,
		GEN.TerrainName(WORLD_LOGIC.TerrainAt(Map, cell)),
	])


# ==== 迷雾 / 行走范围 ====

# ==== 统一输入 (Input 模块) ====

# input就绪 .
func InputReady() -> bool:
	return loaded and fnWorldVisible.call()


# 输入切换大地图 .
func InputToggleBigMap() -> bool:
	if RoomMode:
		return false
	hudMod.ToggleBigMap()
	return true


# input开关任务detail .
func InputToggleQuestDetail() -> bool:
	if RoomMode:
		return false
	return QuestMgr.Instance.ToggleDetail()


# input打开选人 .
func InputOpenCharacter() -> void:
	Kernel.Events.Dispatch(Topics.CHARACTER_OPEN_REQUESTED)


# input打开天赋 .
func InputOpenTalent() -> void:
	Kernel.Events.Dispatch(Topics.PANEL_OPEN_REQUESTED, {"panel": "talent"})


# input打开心法 .
func InputOpenHeartMethod() -> void:
	Kernel.Events.Dispatch(Topics.PANEL_OPEN_REQUESTED, {"panel": "heartMethod"})


# 1 到 0 快捷切队, 与点编号槽同路 .
func InputTeamSlot(index: int) -> bool:
	if not InputReady() or RoomMode:
		return false
	if UIMgr.IsLive() and UIMgr.Instance.IsModalBlocking():
		return false
	if hud != null and hud.has_method("IsChatOpen") and bool(hud.IsChatOpen()):
		return false
	# 世界里的队伍名单, 槽位编号超出范围时忽略 .
	var _roster: Array = teamMod.WorldRoster()
	if index < 0 or index >= _roster.size():
		return false
	teamMod.OnTeamSlotPressed(index)
	return true


# input交互 .
func InputInteract() -> bool:
	if HeroStunUntilMinute > 0:
		return false
	if UIMgr.IsLive() and UIMgr.Instance.IsModalBlocking():
		return false
	if interaction != null and interaction.TryInteractKey(HeroCell,
			HeroCell + Vector2i(HeroFacing, 0)):
		return true
	return false


# 输入切换移动范围 .
func InputToggleMoveRange() -> bool:
	if HeroStunUntilMinute > 0:
		return false
	if UIMgr.IsLive() and UIMgr.Instance.IsModalBlocking():
		return false
	if EffectiveMoveMode() != ConstDefine.MOVE_MODE_CLICK:
		return false
	ToggleMoveRange()
	return true


# input取消 .
func InputCancel() -> bool:
	# UI 弹窗压在最上面, 先让 UI 单元收 Esc, 最后才轮到大地图或队伍面板 .
	if UIMgr.IsLive() and UIMgr.Instance.IsModalOpen():
		return false
	if QuestMgr.Instance.CloseDetailIfOpen():
		return true
	if BigMap.visible:
		hudMod.CloseBigMap()
		return true
	# 依次收起 AI 面板与队伍编辑, 都没有打开时返回未处理 .
	if AIPanel != null and AIPanel.visible:
		AIPanel.visible = false
		return true
	if TeamEditOpen:
		teamMod.SetTeamEditOpen(false)
		return true
	return false


# 切换移动范围 .
func ToggleMoveRange() -> void:
	if HeroStunUntilMinute > 0:
		return
	if EffectiveMoveMode() != ConstDefine.MOVE_MODE_CLICK:
		return
	CancelPathJob()
	if not RangeActive and moving:
		# 走的途中按 A 时范围以角色此刻真正站的那一格为圆心算,
		# 不然范围会落在出发格上, 跟画面上的人错开一格 .
		SyncHeroCellToPixels()
	if RangeActive:
		CloseMoveRange()
		hudMod.SetHint("移动范围已收起 · 按 A 重新显示")
		return
	# 展开范围时算出可达格并涂色, 显示遮罩与边界, 给出提示 .
	RangeActive = true
	RangeCells = ComputeMoveRange(HeroCell)
	PaintRange(HeroCell)
	RangeOverlay.show()
	RangeEdge.show()
	hudMod.SetHint("移动范围 %d 格 · 点绿边内的格子移动 · 再按 A 收起" % MoveRangeRadius())


# compute移动范围 .
func ComputeMoveRange(start: Vector2i) -> Dictionary:
	if sim != null:
		# 优先问模拟要可达格, 拿不到再走本地计算 .
		var _cells: Dictionary = sim.QueryMoveRange(start).get("cells", {})
		if not _cells.is_empty():
			return _cells
	return WORLD_LOGIC.ComputeMoveRange(start, grid, GatePairs, MapW, MapH, moveRange)


# 移动范围radius .
func MoveRangeRadius() -> int:
	return moveRange


# 只把可达格和相邻封锁边画进独立遮罩, 可达格涂红, 边界封锁格涂绿, 其余一律不画 .
func PaintRange(start: Vector2i) -> void:
	if RangeImage == null:
		return
	RangeImage.fill(Color(0, 0, 0, 0))
	# 可达格涂红, 跳过越界格和被岩石遮住的格 .
	for _rawCell in RangeCells.keys():
		# 当前遍历到的格子 .
		var _cell: Vector2i = _rawCell
		if WORLD_LOGIC.InBounds(_cell, MapW, MapH) and not FogLayer.RockMasked(_cell):
			RangeImage.set_pixel(_cell.x, _cell.y, Color(1.0, 0.0, 0.0, 1.0))
	# 算出可达范围边上紧邻的封锁格, 这些格涂绿提示不能走 .
	var _redCells := WORLD_LOGIC.BlockedEdgeCells(
		RangeCells, start, grid, MapW, MapH, moveRange)
	# 封锁边界格涂绿 .
	for _rawCell in _redCells.keys():
		# 当前遍历到的边界格 .
		var _cell: Vector2i = _rawCell
		RangeImage.set_pixel(_cell.x, _cell.y, Color(0.0, 1.0, 0.0, 1.0))
	RangeTexture.update(RangeImage)


# 关闭移动范围 .
func CloseMoveRange() -> void:
	RangeActive = false
	RangeCells.clear()
	if RangeImage != null:
		RangeImage.fill(Color(0, 0, 0, 0))
		RangeTexture.update(RangeImage)
	RangeOverlay.hide()
	RangeEdge.hide()


# tick直接control .
func TickDirectControl(_delta: float) -> void:
	# 弹窗或聊天或大图在这帧打开了, 当前手势作废, 摇杆收掉, 人也停下 .
	if stickPointer != "" and not DirectInputAllowed():
		CancelFloatingStick()
	if FreeCamera:
		return
	if EffectiveMoveMode() != ConstDefine.MOVE_MODE_DIRECT:
		return
	# 当前直走方向, 来自摇杆或键盘 .
	var _dir := PollDirectVector()
	if _dir.length() <= 0.0001 or not DirectInputAllowed():
		if DirectWalking:
			StopDirectWalk()
		return
	if not DirectWalking:
		DirectWalking = true
		FreeBlocked = false
		WalkLastPos = HeroToken.position
		# 采集过程中推摇杆或键盘算强制移动，先中断采集。
		hudMod.CancelGatherOnMove()
		# 拖动摇杆表示玩家自己接管移动, 轻点资源挂着的走过去再交互作废 .
		if interaction != null:
			interaction.ClearPending()
		hudMod.SetHint("行军中…")
	if HeroController != null:
		# 上一次轻点资源可能把控制器借给点击路径, 一动摇杆立刻拿回直走 .
		if HeroController.ActiveKind() != ConstDefine.MOVE_MODE_DIRECT:
			HeroController.SetStrategy(ConstDefine.MOVE_MODE_DIRECT)
		HeroController.SetDirection(_dir)


# inputtextcaptured .
func InputTextCaptured() -> bool:
	return hud != null and hud.has_method("IsChatOpen") and bool(hud.IsChatOpen())


# 这一帧有没有直走输入,模态弹窗,聊天输入框,房间迷你世界不收 .
func DirectInputAllowed() -> bool:
	if not loaded or RoomMode:
		return false
	if HeroStunUntilMinute > 0:
		return false
	if UIMgr.IsLive() and UIMgr.Instance.IsModalBlocking():
		return false
	# 战斗或建筑内景等 screen 层界面接管画面时也不收直走
	if UIMgr.IsLive() and UIMgr.Instance.HasScreenView():
		return false
	if hud != null and hud.has_method("IsChatOpen") and bool(hud.IsChatOpen()):
		return false
	# 文本框获得焦点时不收直走输入 .
	var _focus := get_viewport().gui_get_focus_owner()
	if _focus is LineEdit or _focus is TextEdit:
		return false
	return true


# 摇杆优先 .
func PollDirectVector() -> Vector2:
	if not DirectInputAllowed():
		return Vector2.ZERO
	if stickVec.length() > 0.0001:
		return stickVec
	return KeyboardScreenVector()


# keyboardscreenvector .
func KeyboardScreenVector() -> Vector2:
	return Input.get_vector(
		INPUT_MODEL.InputActionName(INPUT_MODEL.ACTION_MOVE_LEFT),
		INPUT_MODEL.InputActionName(INPUT_MODEL.ACTION_MOVE_RIGHT),
		INPUT_MODEL.InputActionName(INPUT_MODEL.ACTION_MOVE_UP),
		INPUT_MODEL.InputActionName(INPUT_MODEL.ACTION_MOVE_DOWN))


# 摇杆发来的是原始方向向量, 角度原样保留, 不吸附八方向 .
func OnStickDirection(direction: Vector2) -> void:
	if EffectiveMoveMode() != ConstDefine.MOVE_MODE_DIRECT:
		stickVec = Vector2.ZERO
		return
	stickVec = direction


# 停止直接行走 .
func StopDirectWalk() -> void:
	if not DirectWalking:
		return
	DirectWalking = false
	FreeBlocked = false
	if HeroController != null:
		HeroController.SetDirection(Vector2.ZERO)
	# 松手时把角色收进脚下那格, 不收的话人会停在两格之间, 而挖掘或天气落点或怪追击或小地图
	# 读的都是记账的主角格, 画面和记账对不上, 就会出现站在反光上却挖不了 .
	if loaded and HeroToken != null and HeroStunUntilMinute <= 0:
		SyncHeroCellToPixels()
		SettleHeroOnCell()
	if HeroController != null and not HeroController.IsActive() and loaded:
		hudMod.SetHint(teamMod.IdleHint())


# onhero受阻 .
func OnHeroBlocked(reason: String) -> void:
	if HeroController == null or HeroController.ActiveKind() != ConstDefine.MOVE_MODE_DIRECT:
		return
	if reason == "cell":
		if not FreeBlocked:
			FreeBlocked = true
			hudMod.SetHint("前方走不过去")


# 镜头位置用于英雄 .
func CameraPosForHero() -> Vector2:
	if HeroToken == null or MapClip == null:
		return MapRoot.position
	# 主角脚下地面点的像素位置, 按镜头缩放置中 .
	var _feet: Vector2 = fnHeroGround.call()
	return ClampedCameraPos(MapClip.size * 0.5 - _feet * CameraZoom)


# ==== 浮动摇杆 (平面输入) ====

# 触屏或平板或调试版桌面才把整个地图平面当摇杆区 .
func FloatingStickPlatform() -> bool:
	return PlatformBridge.UsesTouchControls() or OS.is_debug_build()


# floating摇杆enabled .
func FloatingStickEnabled() -> bool:
	if EffectiveMoveMode() != ConstDefine.MOVE_MODE_DIRECT:
		return false
	if not FloatingStickPlatform():
		return false
	return DirectInputAllowed()


# 平面上的触摸/鼠标先走这里 .
func HandleFloatingStickInput(event: InputEvent) -> bool:
	if event is InputEventScreenTouch:
		# 触摸按下开始摇杆, 抬起结束摇杆 .
		var _touch := event as InputEventScreenTouch
		lastTouchMsec = Time.get_ticks_msec()
		if _touch.pressed:
			# 第一根手指控制摇杆, 后续手指不抢方向 .
			if stickPointer != "touch":
				stickTouchIndex = _touch.index
				BeginFloatingStick("touch", _touch.position)
			return true
		if stickPointer == "touch" and _touch.index == stickTouchIndex:
			FinishFloatingStick()
			return true
		return stickPointer == "touch"
	if event is InputEventScreenDrag:
		# 拖动只认控制摇杆的那根手指 .
		var _drag := event as InputEventScreenDrag
		lastTouchMsec = Time.get_ticks_msec()
		if stickPointer == "touch" and _drag.index == stickTouchIndex:
			UpdateFloatingStick(_drag.position)
			return true
		return stickPointer == "touch"
	if event is InputEventMouseButton:
		# 鼠标只认左键, 并过滤触摸后紧跟的模拟鼠标 .
		var _button := event as InputEventMouseButton
		if _button.button_index != MOUSE_BUTTON_LEFT:
			return false
		# 触摸平台上触摸后面常跟一条模拟鼠标, 同一个手势只认触摸, 鼠标余波吞掉 .
		if stickPointer == "touch":
			return true
		if Time.get_ticks_msec() - lastTouchMsec < touchGrace:
			return true
		if _button.pressed:
			if stickPointer != "mouse":
				BeginFloatingStick("mouse", MouseViewportPos(_button))
			return true
		# 鼠标松开时结束摇杆, 移动中则持续更新指针位置 .
		if stickPointer == "mouse":
			FinishFloatingStick()
			return true
		return false
	if event is InputEventMouseMotion and stickPointer == "mouse":
		UpdateFloatingStick(MouseViewportPos(event as InputEventMouseMotion))
		return true
	return false


# beginfloating摇杆 .
func BeginFloatingStick(pointer: String, viewportPos: Vector2) -> void:
	if pointer == "mouse":
		stickTouchIndex = -1
	stickPointer = pointer
	stickDragMoved = false
	stickShown = false
	stickPressViewport = viewportPos
	stickPressCell = CellAtViewport(viewportPos)
	# 罗盘等拖过阈值再弹, 轻点是点击用来查看格子或交互, 不是拖拽 .
	if VirtualJoystick != null:
		VirtualJoystick.call("ResetStick")


# updatefloating摇杆 .
func UpdateFloatingStick(viewportPos: Vector2) -> void:
	if not stickShown:
		if viewportPos.distance_to(stickPressViewport) < stickThreshold:
			return
		stickShown = true
		stickDragMoved = true
		if VirtualJoystick != null:
			VirtualJoystick.call("BeginAt", stickPressViewport)
	# 摇杆已显示后, 每次移动都同步指针位置 .
	if VirtualJoystick != null:
		VirtualJoystick.call("UpdatePointer", viewportPos)


# finishfloating摇杆 .
func FinishFloatingStick() -> void:
	# 记下这次是否触摸手势, 结束时用于刷新触摸时间 .
	var _wasTouch: bool = stickPointer == "touch"
	# 记下这次是否拖出过死区 .
	var _moved: bool = stickDragMoved
	# 记下按下时所在的格子, 轻点时要用 .
	var _cell: Vector2i = stickPressCell
	stickPointer = ""
	stickTouchIndex = -1
	stickDragMoved = false
	stickShown = false
	stickPressViewport = Vector2.ZERO
	stickPressCell = Vector2i(-1, -1)
	# 触摸结束后刷新触摸时间, 并让虚拟摇杆收尾 .
	if _wasTouch:
		lastTouchMsec = Time.get_ticks_msec()
	if VirtualJoystick != null:
		VirtualJoystick.call("EndDrag")
	# 没有拖出死区就是轻点, 保留原来的看格信息或点范围内交互物, 不走路 .
	if not _moved and _cell.x >= 0:
		HandlePlaneTap(_cell)


# 取消floating摇杆 .
func CancelFloatingStick() -> void:
	# 记下这次是否触摸手势, 取消时用于刷新触摸时间 .
	var _wasTouch: bool = stickPointer == "touch"
	stickPointer = ""
	stickTouchIndex = -1
	stickDragMoved = false
	stickShown = false
	stickPressViewport = Vector2.ZERO
	stickPressCell = Vector2i(-1, -1)
	# 触摸取消后刷新触摸时间, 并让虚拟摇杆复位 .
	if _wasTouch:
		lastTouchMsec = Time.get_ticks_msec()
	if VirtualJoystick != null:
		VirtualJoystick.call("ResetStick")


# 轻点平面,看格信息 .
func HandlePlaneTap(cell: Vector2i) -> void:
	if not WORLD_LOGIC.InBounds(cell, MapW, MapH):
		return
	hudMod.ShowCellInfo(cell)
	if HeroStunUntilMinute > 0:
		# 定身剩余游戏分钟数, 至少显示 1 分钟 .
		var _remain := maxi(1, HeroStunUntilMinute - fnClockMinute.call())
		hudMod.SetHint("雷击定身中 · 剩余 %d 游戏分钟" % _remain)
		return
	# 鱼点, 直走或触屏轻点走同一入口, 也能开钓鱼面板 .
	if TryOpenFishing(cell):
		return
	if interaction == null:
		return
	if interaction.ObjectAt(cell).is_empty():
		# 空地轻点只结算眼前够得着的交互, 不走路, 走路靠拖动 .
		interaction.HandleCellClick(cell, HeroCell, false)
		return
	# 点的是物件格, 交给交互件处理并拿到结果 .
	var _action: Dictionary = interaction.HandleCellClick(cell, HeroCell, true)
	if bool(_action.get("handled", false)):
		return
	# 直走模式要走路, 这一次路径交给点击控制器, 下一次拖动摇杆会自动切回直走 .
	if HeroController != null \
			and HeroController.ActiveKind() != ConstDefine.MOVE_MODE_CLICK:
		HeroController.SetStrategy(ConstDefine.MOVE_MODE_CLICK)
	fnTryPlayerMove.call(_action.get("walkTo", cell))


# 把触点或鼠标的视口位置换算成脚下格 .
func CellAtViewport(viewportPos: Vector2) -> Vector2i:
	if MapRoot == null:
		return Vector2i(-1, -1)
	# 把视口坐标转成地图根节点的本地坐标再查格 .
	var _local: Vector2 = MapRoot.get_global_transform_with_canvas().affine_inverse() * viewportPos
	return WORLD_LOGIC.CellAt(_local, MapW, MapH, tile)


# mouseviewport位置 .
func MouseViewportPos(event: InputEventMouse) -> Vector2:
	return MapClip.get_global_transform_with_canvas() * event.position


# read移动mode .
func ReadMoveMode() -> String:
	# 取存档入口, 没有存档时默认点击移动 .
	var _saves: Variant = Kernel.Saves
	if _saves == null:
		return ConstDefine.MOVE_MODE_CLICK
	# 读存档里的移动模式, 只接受直走, 其余都按点击处理 .
	var _mode := str(_saves.GetValue(
		ConstDefine.FIELD_MOVE_MODE, ConstDefine.MOVE_MODE_CLICK))
	return _mode if _mode == ConstDefine.MOVE_MODE_DIRECT else ConstDefine.MOVE_MODE_CLICK


# readdoortrigger .
func ReadDoorTrigger() -> String:
	# 取存档入口, 没有存档时默认确认式开门 .
	var _saves: Variant = Kernel.Saves
	if _saves == null:
		return ConstDefine.DOOR_TRIGGER_CONFIRM
	# 读存档里的开门触发方式, 只接受自动, 其余都按确认处理 .
	var _mode := str(_saves.GetValue(
		ConstDefine.FIELD_DOOR_TRIGGER, ConstDefine.DOOR_TRIGGER_CONFIRM))
	return _mode if _mode == ConstDefine.DOOR_TRIGGER_AUTO else ConstDefine.DOOR_TRIGGER_CONFIRM


# 设置面板切了触发方式后把最新的开关状态转给交互件, 正在跑的世界当场生效 .
func OnDoorTriggerChanged(payload: Variant) -> void:
	if interaction == null:
		return
	# 数据里是自动触发就打开自动开门。
	var _auto := str(payload) == ConstDefine.DOOR_TRIGGER_AUTO
	interaction.SetDoorAutoTrigger(_auto)


# effective移动mode .
func EffectiveMoveMode() -> String:
	return ConstDefine.MOVE_MODE_CLICK if RoomMode else MoveMode


# on移动modechanged .
func OnMoveModeChanged(payload: Variant) -> void:
	# 新移动模式, 只认点击和直走两种 .
	var _mode := str(payload)
	if _mode != ConstDefine.MOVE_MODE_DIRECT and _mode != ConstDefine.MOVE_MODE_CLICK:
		return
	if _mode == MoveMode:
		return
	MoveMode = _mode
	# 清掉摇杆方向与浮动摇杆, 收起移动范围并取消进行中的寻路 .
	stickVec = Vector2.ZERO
	CancelFloatingStick()
	if RangeActive:
		CloseMoveRange()
	CancelPathJob()
	# 停掉直走并中止控制器, 再按新模式切换策略 .
	if DirectWalking:
		StopDirectWalk()
	if HeroController != null:
		HeroController.Abort()
		moving = false
		# 切到点击时先把直走停在格内的位置对到最近格, 点击镜头才不会突然跳格 .
		var _canSettle: bool = EffectiveMoveMode() == ConstDefine.MOVE_MODE_CLICK \
			and loaded and HeroToken != null and HeroStunUntilMinute <= 0
		if _canSettle:
			SyncHeroCellToPixels()
		HeroController.SetStrategy(EffectiveMoveMode())
		HeroController.SetCell(HeroCell)
		if _canSettle:
			SettleHeroOnCell()
	# 应用移动模式并恢复待机提示 .
	ApplyMoveMode()
	if loaded:
		hudMod.SetHint(teamMod.IdleHint())


# 应用移动模式 .
func ApplyMoveMode() -> void:
	# 当前是否直走模式, 不是就收掉浮动摇杆并清方向 .
	var _direct := EffectiveMoveMode() == ConstDefine.MOVE_MODE_DIRECT
	# 浮动摇杆平时不占屏幕, 只有手指按在平面上才出现 .
	# 触屏或平板和调试版桌面才接这套, 正式桌面版只留键盘 .
	if not _direct or not FloatingStickPlatform():
		CancelFloatingStick()
	if not _direct:
		stickVec = Vector2.ZERO
		DirectWalking = false


# 中心当 .
func CenterOn(cell: Vector2i) -> void:
	# 自由镜头下不被切人或传送或跟随把镜头拽走, 关掉自由镜头时再回角色 .
	if FreeCamera:
		return
	MapRoot.scale = Vector2(CameraZoom, CameraZoom)
	MapRoot.position = MapClip.size * 0.5 - WORLD_LOGIC.CellCenter(cell, MapH, tile) * CameraZoom
	ClampCamera()
	objectsMod.UpdateStreaming(true)
	fnSyncRangeScale.call()


# 滚轮缩放,以角色为中心换缩放档 .
func ZoomCamera(direction: int) -> void:
	if FreeCamera:
		return
	# 按方向取放大或缩小倍率 .
	var _factor: float = camStep if direction > 0 else 1.0 / camStep
	# 乘倍率后钳到允许的缩放范围 .
	var _nextZoom := clampf(CameraZoom * _factor, camMin, camMax)
	if is_equal_approx(_nextZoom, CameraZoom):
		return
	CameraZoom = _nextZoom
	MapRoot.scale = Vector2(CameraZoom, CameraZoom)
	ApplyCameraZoomToLayers()
	fnSyncRangeScale.call()
	# 以主角所在格为缩放中心, 直走时用连续脚点 .
	var _target := CameraPosFor(HeroCell)
	if HeroController != null and HeroController.ActiveKind() == ConstDefine.MOVE_MODE_DIRECT:
		_target = CameraPosForHero()
	MapRoot.position = _target
	ClampCamera()
	if moving:
		cameraSegStart = MapRoot.position
	objectsMod.UpdateStreaming(true)


# apply镜头缩放tolayers .
func ApplyCameraZoomToLayers() -> void:
	if ObjectStream != null and is_instance_valid(ObjectStream):
		ObjectStream.SetCameraZoom(CameraZoom)
	if FishLayer != null and is_instance_valid(FishLayer):
		FishLayer.SetCameraZoom(CameraZoom)
	# 鸟层, 天气层与天灾层也同步镜头缩放 .
	if BirdLayer != null and is_instance_valid(BirdLayer):
		BirdLayer.SetCameraZoom(CameraZoom)
	if WeatherLayer != null and is_instance_valid(WeatherLayer):
		WeatherLayer.SetCameraZoom(CameraZoom)
	if DisasterLayer != null and is_instance_valid(DisasterLayer):
		DisasterLayer.SetCameraZoom(CameraZoom)


# 镜头目标, 英雄脚下居中, 再按地图边界钳一次 .
func CameraPosFor(cell: Vector2i) -> Vector2:
	return ClampedCameraPos(WORLD_LOGIC.CameraPos(
		cell, MapH, tile, HeroSize, CameraZoom, MapClip.size))


# 边界钳位, 地图比视口小的那轴居中, 大的那轴钳在视口减地图到 0 的区间 .
func ClampedCameraPos(pos: Vector2) -> Vector2:
	# 缩放后的整张地图像素尺寸 .
	var _scaled: Vector2 = MapSize * CameraZoom
	# 视口区域尺寸 .
	var _view: Vector2 = MapClip.size
	# 从建议位置开始, 逐轴钳到边界内 .
	var _out := pos
	if _scaled.x <= _view.x:
		_out.x = (_view.x - _scaled.x) * 0.5
	else:
		_out.x = clampf(_out.x, _view.x - _scaled.x, 0.0)
	# 纵向同理, 地图矮于视口时居中, 否则钳在边界内 .
	if _scaled.y <= _view.y:
		_out.y = (_view.y - _scaled.y) * 0.5
	else:
		_out.y = clampf(_out.y, _view.y - _scaled.y, 0.0)
	return _out


# clamp镜头 .
func ClampCamera() -> void:
	MapRoot.position = ClampedCameraPos(MapRoot.position)


# tryplayer移动 .
func TryPlayerMove(cell: Vector2i) -> void:
	hudMod.ShowCellInfo(cell)
	# 移动中点地时可达就交给 MoveHeroTo 打断旧路径立刻改走;
	# 走半格时 HeroCell 还停在出发格, 这里先对它一次, 判定才跟画面上的人一致 .
	if moving:
		SyncHeroCellToPixels()
	if cell == HeroCell:
		if moving:
			MoveHeroTo(cell)
		else:
			CancelPathJob()
		return
	if RangeActive:
		# 按 A 时只认 10 格范围内的可达格, 范围外或红格都不走 .
		CancelPathJob()
		if not RangeCells.has(cell):
			# 切比雪夫距离, 用来区分超范围和范围内但不可走 .
			var _dist := maxi(absi(cell.x - HeroCell.x), absi(cell.y - HeroCell.y))
			if _dist <= moveRange:
				hudMod.SetHint("该格不可走 · 再按 A 收起")
			else:
				hudMod.SetHint("超出移动范围（%d 格）· 再按 A 收起" % moveRange)
			return
		# 点在可达范围内就标记回合移动, 收起范围并立刻走过去 .
		TurnMove = true
		CloseMoveRange()
		MoveHeroTo(cell)
		return
	# 不按 A 时点击格和红格都进窗口寻路, 窗口内到不了就自动换最近可达点 .
	RequestHeroMove(cell)


# ==== 摇杆 / 键盘直走 ====

# 出生格被占住时逐圈找最近可走格的最大圈数 .
const SPAWN_SHIFT_RING := 8


# on传送请求 .
func OnTeleportRequested(payload: Variant = null) -> void:
	if not (payload is Dictionary):
		return
	# 取数据里的目标格，是合法格子才传送。
	var _cell: Variant = (payload as Dictionary).get("cell", null)
	if _cell is Vector2i and (_cell as Vector2i).x >= 0 and (_cell as Vector2i).y >= 0:
		TeleportHero(_cell)


## 拉伸保持比例居中模式下, 纹理实际落在控件里的矩形, 含外层偏移 .
## 外部测试按原名调用，所以这里留一层转发。


# sync范围scale .
func SyncRangeScale() -> void:
	# 按镜头缩放反算描边线宽, 缩放后视觉粗细不变 .
	var _width: float = 2.4 / CameraZoom
	# 范围覆盖层材质, 写入线宽参数 .
	var _material := RangeOverlay.material as ShaderMaterial
	if _material != null:
		_material.set_shader_parameter("lineWidth", _width)
	# 范围边界材质, 写入线宽参数 .
	var _edgeMaterial := RangeEdge.material as ShaderMaterial
	if _edgeMaterial != null:
		_edgeMaterial.set_shader_parameter("lineWidth", _width)
