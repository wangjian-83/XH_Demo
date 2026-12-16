extends Node

# 队伍视图模块,WorldView 模块化第 6 块,负责编号槽,跟随队员,切换角色,队伍行为与队伍编辑面板

@warning_ignore("shadowed_global_identifier")
# 世界逻辑脚本预加载
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
# 点击移动控制脚本预加载
const CLICK_CONTROL := preload("res://Assets/Scripts/Locomotion/ClickControl.gd")
# 英雄立绘脚本预加载
const HERO_PORTRAIT := preload("res://Assets/Scripts/UI/HeroPortrait.gd")
# 移动模型脚本预加载
const LOCOMOTION_MODEL := preload("res://Assets/Scripts/Locomotion/LocomotionModel.gd")
# 普通地面脚本预加载
const MEDIUM_GROUND := preload("res://Assets/Scripts/Locomotion/MediumGround.gd")
# 世界模拟模型脚本预加载
const SIM_MODEL := preload("res://Assets/Scripts/Adventure/sim/WorldSimModelDefine.gd")

# 等距格子宽度像素
const TILE_W := 176.0
# 等距格子高度像素
const TILE_H := 88.0
# 单个格子的尺寸向量
const TILE := Vector2(TILE_W, TILE_H)
# 英雄棋子显示尺寸
const HERO_SIZE := Vector2(150, 176)
# 英雄立绘缩放比例
const HERO_ART_SCALE := 0.8
# 英雄默认移动速度像素每秒
const HERO_SPEED_PX := 300.0
# 英雄走路摆腿角度
const HERO_LEG_SWING_DEG := 6.0
# 英雄走路抬腿高度
const HERO_LEG_LIFT := 2.0
# 英雄走路身体起伏高度
const HERO_BODY_BOB := 1.0
# 分离队员首次落位挑选邻格时用的偏移顺序
const FOLLOWER_OFFSETS := [
	Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1),
	Vector2i(2, 0), Vector2i(0, 2), Vector2i(-2, 0),
]
# 跟随队员独立行走,离编队格超过这个切比雪夫距离才重新寻路跟上
const FOLLOW_LEASH := 1
# 重新寻路的最小间隔秒数
const FOLLOW_REPATH_SECONDS := 0.25
# 跟随队员补路的节点预算,0 表示不限
const FOLLOW_PATH_NODE_BUDGET := 150

# 窄接口 host,只认组合根递进来的读与写和动作,不拿整个 WorldView
var host: Dictionary = {}


# 注入 host 字典完成装配
func Setup(host: Dictionary) -> void:
	self.host = host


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


# 多参数调用 host 里的回调,失败返回兜底值
func Callv(name: String, args: Array, fallback: Variant = null) -> Variant:
	# 取出 host 中对应名字的回调
	var _cb: Variant = host.get(name)
	if _cb is Callable and (_cb as Callable).is_valid():
		return (_cb as Callable).callv(args)
	return fallback


# 玩家当前控制的角色 id,队伍状态缓存,名单第一人兜底,点编号槽切换
var ControlledId := ""


# 是否处于直接行走模式,读写转发给 host
var DirectWalking:
	get:
		return Call("get__direct_walking")
	set(value):
		CallArg("set__direct_walking", value)


# 跟随队员共用的地面查询对象
var followerGround = null


# 跟随队员棋子字典,键为角色 id
var followerTokens = {}


# 跟随队员运行状态字典,键为角色 id
var followerUnits = {}


# 自由行走受阻标志,读写转发给 host
var FreeBlocked:
	get:
		return Call("get__free_blocked")
	set(value):
		CallArg("set__free_blocked", value)


# 地图碰撞网格对象,读写转发给 host
var grid:
	get:
		return Call("get__grid")
	set(value):
		CallArg("set__grid", value)


# 主控英雄当前所在格子
var HeroCell:
	get:
		return Call("get__hero_cell")
	set(value):
		CallArg("set__hero_cell", value)


# 主控英雄的点击移动控制器
var HeroController:
	get:
		return Call("get__hero_controller")
	set(value):
		CallArg("set__hero_controller", value)


# 主控英雄移动速度像素每秒
var HeroSpeedPx:
	get:
		return Call("get__hero_speed_px")
	set(value):
		CallArg("set__hero_speed_px", value)


# 主控英雄的棋子节点
var HeroToken:
	get:
		return Call("get__hero_token")
	set(value):
		CallArg("set__hero_token", value)


# 世界是否已经加载完成
var loaded:
	get:
		return Call("get__loaded")
	set(value):
		CallArg("set__loaded", value)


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


# 各队员当前行为模式字典
var memberAi = {}


# 各队员当前所在格子字典
var MemberCells = {}


# 主控英雄是否正在移动
var moving:
	get:
		return Call("get__moving")
	set(value):
		CallArg("set__moving", value)


# 待处理的遭遇编号
var PendingEncounterId:
	get:
		return Call("get__pending_encounter_id")
	set(value):
		CallArg("set__pending_encounter_id", value)


# 各编号槽队长的角色 id 列表
var slotIds = []
# 编号槽对应的队伍列表,每项含队长与成员
var slotTeams: Array = []


# 收尾,中止跟随队员并清空跟随表,组合根按序调用
func Teardown() -> void:
	# 逐个跟随队员中止行动
	for _unit in followerUnits.values():
		# 取出该队员的移动控制器
		var _control = (_unit as Dictionary).get("control")
		if _control != null:
			_control.Abort()
	followerUnits.clear()
	followerTokens.clear()
	followerGround = null


# 队伍栏是否可见
var teamBarVisible = true


# 队伍编辑面板是否打开
var TeamEditOpen = false


# 回合移动标志,读写转发给 host
var TurnMove:
	get:
		return Call("get__turn_move")
	set(value):
		CallArg("set__turn_move", value)


# 是否允许天气调试面板,读写转发给 host
var WeatherDebugAllowed:
	get:
		return Call("get__weather_debug_allowed")
	set(value):
		CallArg("set__weather_debug_allowed", value)


# 物件所在图层节点
var ObjectsLayer:
	get:
		return Call("getObjectsLayer")
	set(value):
		CallArg("setObjectsLayer", value)


# 队伍编号槽栏控件
var TeamSlotBar:
	get:
		return Call("getTeamSlotBar")
	set(value):
		CallArg("setTeamSlotBar", value)


# 队伍编辑面板控件
var TeamEditPanel:
	get:
		return Call("getTeamEditPanel")
	set(value):
		CallArg("setTeamEditPanel", value)


# 队伍栏折叠切换按钮
var TeamToggle:
	get:
		return Call("getTeamToggle")
	set(value):
		CallArg("setTeamToggle", value)


# 队伍行为面板控件
var AIPanel:
	get:
		return Call("getAiPanel")
	set(value):
		CallArg("setAiPanel", value)


# 天气调试面板控件
var DebugPanel:
	get:
		return Call("getDebugPanel")
	set(value):
		CallArg("setDebugPanel", value)


# 是否处于房间模式
var RoomMode:
	get:
		return Call("getRoomMode")
	set(value):
		CallArg("setRoomMode", value)


# 世界模拟对象,读写转发给 host
var sim:
	get:
		return Call("get__sim")
	set(value):
		CallArg("set__sim", value)


# 把主控英雄所在格子应用给视图
func ApplyHeroCell(cell) -> void:
	CallArg("applyHeroCell", cell)


# 取消当前寻路任务
func CancelPathJob() -> void:
	Call("cancelPathJob")


# 把镜头居中到指定格子
func CenterOn(cell) -> void:
	CallArg("centerOn", cell)


# 查找两格之间的寻路路径
func FindPath(fromCell, toCell) -> Array:
	# 向 host 请求两格之间的路径
	var _path: Variant = Callv("findPath", [fromCell, toCell], [])
	return _path if _path is Array else []


# 带节点预算的寻路,跟随队员补路用,够不着就不再把整张图展开
func FindPathBudgeted(fromCell, toCell, nodeBudget: int) -> Array:
	# 向 host 请求带节点预算的路径
	var _path: Variant = Callv("findPathBudgeted", [fromCell, toCell, nodeBudget], [])
	return _path if _path is Array else []


# 计算英雄胯部支点
func HeroHipPoint(layer, size) -> Vector2:
	# 向 host 请求英雄胯部支点
	var _point: Variant = Callv("heroHipPoint", [layer, size])
	return _point if _point is Vector2 else Vector2.ZERO


# 计算格子对应的英雄像素位置
func HeroPos(cell) -> Vector2:
	# 向 host 请求格子对应的像素位置
	var _pos: Variant = CallArg("heroPos", cell)
	return _pos if _pos is Vector2 else Vector2.ZERO


# 获取英雄三层骨架贴图
func HeroRigTextures(spritePath) -> Dictionary:
	# 向 host 请求英雄骨架贴图
	var _tex: Variant = CallArg("heroRigTextures", spritePath)
	return _tex if _tex is Dictionary else {}


# 获取空闲状态的操作提示文本
func IdleHint() -> String:
	return str(Call("idleHint"))


# 创建英雄立绘层节点
func MakeHeroLayer(texture, pos, size) -> TextureRect:
	# 向 host 请求创建英雄立绘层
	var _node: Variant = Callv("makeHeroLayer", [texture, pos, size])
	return _node if _node is TextureRect else null


# 找最近的可行走格
func NearestOpenCell(cell) -> Vector2i:
	# 向 host 查询最近的可行走格
	var _out: Variant = CallArg("nearestOpenCell", cell)
	return _out if _out is Vector2i else cell


# 重建主控英雄视图
func RebuildHero() -> void:
	Call("rebuildHero")


# 按纵向位置重排精灵遮挡顺序
func ResortSprites() -> void:
	Call("resortSprites")


# 设置操作提示文本
func SetHint(text) -> void:
	CallArg("setHint", text)


# 把英雄格同步到像素位置
func SyncHeroCellToPixels() -> void:
	Call("syncHeroCellToPixels")


# 获取柔和阴影贴图
func SoftShadowTexture() -> GradientTexture2D:
	# 向 host 请求柔和阴影贴图
	var _tex: Variant = Call("softShadowTexture")
	return _tex if _tex is GradientTexture2D else null


# 切换队伍栏与相关 HUD 的显示
func ToggleTeamHud() -> void:
	teamBarVisible = not teamBarVisible
	ApplyTeamHudVisibility()


# 应用队伍 HUD 的可见状态
func ApplyTeamHudVisibility() -> void:
	if TeamSlotBar != null:
		TeamSlotBar.visible = teamBarVisible
	if DebugPanel != null:
		DebugPanel.visible = WeatherDebugAllowed and not teamBarVisible
	if TeamToggle != null:
		TeamToggle.text = "队伍 ▾" if teamBarVisible else "队伍 ▸"


# 设置队伍编辑面板的打开状态
func SetTeamEditOpen(open: bool) -> void:
	TeamEditOpen = open
	if TeamEditPanel != null:
		TeamEditPanel.visible = open


# 队伍编辑面板关闭时的回调
func OnTeamEditClosed() -> void:
	SetTeamEditOpen(false)


# 统一输入层入口,按 T 开关队伍编辑面板
func InputToggleTeamEdit() -> bool:
	if not loaded or RoomMode:
		return false
	if UIMgr.IsLive() and UIMgr.Instance.IsModalBlocking():
		return false
	SetTeamEditOpen(not TeamEditOpen)
	return true


# 取世界当前角色名单
func WorldRoster() -> Array:
	return MetaMgr.Instance.WorldRoster() if MetaMgr.IsLive() else []


# 受控角色初始化,主控 id 交给 sim 的受控角色字段管理
func InitControlledId(roster: Array) -> void:
	# 名单第一人作为兜底受控角色
	var _fallback := str(roster[0]) if not roster.is_empty() else ""
	# 优先保留当前受控角色
	var _keep: String = ControlledId
	if _keep.is_empty() or (not roster.is_empty() and not roster.has(_keep)):
		_keep = _fallback
	if not _keep.is_empty() and sim != null and sim.ControlledIdValue() != _keep:
		sim.ApplyCommand({
			"kind": SIM_MODEL.WCMD_CONTROL_SWITCH, "heroId": _keep, "roster": roster,
		})
	# 有效受控角色才写回缓存
	if not _keep.is_empty():
		ControlledId = _keep
	SyncTeamFromSim()


# 点击左侧编号槽,切到该队队长,槽位对应队伍而不是名单下标
func OnTeamSlotPressed(index: int) -> void:
	if index < 0 or index >= slotTeams.size():
		return
	# 取出该编号槽的队长 id
	var _leader := str((slotTeams[index] as Dictionary).get("leader", ""))
	if _leader.is_empty() or not WorldRoster().has(_leader):
		return
	SwitchControlTo(_leader)


# AI 按钮,打开队伍行为面板,喂入名单与名字和当前行为
func OpenAIPanel() -> void:
	if AIPanel == null or not loaded:
		return
	# 收集角色 id 到显示名字的映射
	var _names: Dictionary = {}
	# 取数据管理器实例
	var _data = DataMgr.Instance
	# 遍历世界名单收集角色名字
	for _heroId in WorldRoster():
		# 读取角色定义,数据管理器未就绪时为空
		var _def: Dictionary = _data.Hero(str(_heroId)) if DataMgr.IsLive() else {}
		_names[str(_heroId)] = str(_def.get("name", _heroId))
	AIPanel.call("OpenPanel", WorldRoster(), _names, memberAi)


# 队员行为切换回调,更新行为模式并同步给 sim,驻守时原地站定
func OnMemberAIChanged(heroId: String, mode: String) -> void:
	memberAi[heroId] = mode
	if sim != null:
		sim.ApplyCommand({"kind": SIM_MODEL.WCMD_MEMBER_AI, "heroId": heroId, "mode": mode})
	# 取该队员的运行状态
	var _unit: Dictionary = followerUnits.get(heroId, {})
	if _unit.is_empty():
		return
	# 取出该队员的移动控制器
	var _control = _unit.get("control")
	if _control == null:
		return
	if mode == "follow":
		# 切到跟随模式,立刻允许补路径跟上
		_unit["cooldown"] = 0.0
		return
	# 切回驻守模式,中止当前行走,收在自己当下格子站桩,不瞬移回主控身边
	_control.Abort()
	# 记录驻守时的当前格子
	var _cell: Vector2i = _control.CurrentCell()
	# 取该队员的棋子节点
	var _token := _unit.get("token") as Control
	# 算出当前格子的像素位置
	var _pos := HeroPos(_cell)
	if _token != null:
		_token.position = _pos
	_control.Adopt(_pos, _cell)
	_unit["cell"] = _cell
	_unit["walkAmount"] = 0.0
	ReportMemberCell(heroId, _cell)
	ResortSprites()


# 队伍行为每帧 tick,每个跟随队员用自己的控制器独立行走,驻守的站在自己格子
func TickMemberAI(delta: float) -> void:
	if followerUnits.is_empty() or HeroToken == null:
		return
	# 队员序号用于选编队偏移
	var _index := 0
	# 遍历所有跟随队员
	for _heroId in followerUnits:
		TickFollowerUnit(str(_heroId), followerUnits[_heroId], delta, _index)
		_index += 1


# 单个跟随队员,跟随时按节流朝主控身边的编队格补一条 A 星路径,再用自己的 ClickControl 逐格走
func TickFollowerUnit(id: String, unit: Dictionary, delta: float, index: int) -> void:
	# 取出该队员的移动控制器
	var _control = unit.get("control")
	# 取出该队员的棋子节点
	var _token := unit.get("token") as Control
	if _control == null or _token == null:
		return
	# 跟随模式下按冷却补路径
	if str(memberAi.get(id, "hold")) == "follow":
		unit["cooldown"] = maxf(0.0, float(unit.get("cooldown", 0.0)) - delta)
		if not _control.IsActive() and float(unit["cooldown"]) <= 0.0:
			FollowerRequestFollow(unit, index)
			unit["cooldown"] = FOLLOW_REPATH_SECONDS
	_control.Tick(delta)
	_token.position = _control.Position()
	# 查询该队员是否正在移动
	var _moving: bool = _control.IsMoving()
	if _moving:
		# 取当前移动段的起止格
		var _seg: Dictionary = _control.SegmentCells()
		if not _seg.is_empty():
			SetFollowerFacing(unit, WORLD_LOGIC.FacingDir(_seg["from"], _seg["to"]))
	UpdateFollowerWalk(unit, _moving, delta)
	# 取该队员当前所在格子
	var _cell: Vector2i = _control.CurrentCell()
	if _cell != unit.get("cell"):
		unit["cell"] = _cell
		ReportMemberCell(id, _cell)
		ResortSprites()


# 跟随时补路径,目标是主控当下格加上本人编队偏移
func FollowerRequestFollow(unit: Dictionary, index: int) -> void:
	# 取出该队员的移动控制器
	var _control = unit.get("control")
	# 取出该队员的棋子节点
	var _token := unit.get("token") as Control
	if _control == null or _token == null:
		return
	# 起点取队员自己的格子
	var _from: Vector2i = unit.get("cell", HeroCell)
	# 按序号选编队偏移,超出列表用远端兜底
	var _offset: Vector2i = FOLLOWER_OFFSETS[index] if index < FOLLOWER_OFFSETS.size() else Vector2i(2, 2)
	# 编队格是主控格加上本人偏移
	var _slot: Vector2i = HeroCell + _offset
	# 默认以编队格为寻路目标
	var _target: Vector2i = _slot
	if not WORLD_LOGIC.InBounds(_target, MapW, MapH) or grid.is_point_solid(_target):
		_target = NearestOpenCell(_slot)
	if _target == _from or _target == HeroCell:
		return
	if maxi(absi(_target.x - _from.x), absi(_target.y - _from.y)) <= FOLLOW_LEASH:
		return
	# 带节点预算求到编队格的路径
	var _path: Array = FindPathBudgeted(_from, _target, FOLLOW_PATH_NODE_BUDGET)
	if _path.size() < 2:
		return
	SetFollowerFacing(unit, WORLD_LOGIC.FacingDir(_from, _path[1]))
	_control.RequestMove(_path, _token.position)


# 跟随队员朝向,原始立绘朝左,朝右时水平镜像
func SetFollowerFacing(unit: Dictionary, direction: int) -> void:
	if direction == 0 or direction == int(unit.get("facing", -1)):
		return
	unit["facing"] = direction
	# 朝右时需要水平翻转
	var _flipped := direction > 0
	# 取身体或单张立绘节点
	var _sprite := unit.get("sprite") as TextureRect
	if _sprite != null:
		_sprite.flip_h = _flipped
	# 取左腿立绘节点
	var _legL := unit.get("legL") as TextureRect
	if _legL != null:
		_legL.flip_h = _flipped
	# 取右腿立绘节点
	var _legR := unit.get("legR") as TextureRect
	if _legR != null:
		_legR.flip_h = _flipped


# 跟随队员走路摆动,与主角同一套走路姿态,相位按这一帧走过的格长推进
func UpdateFollowerWalk(unit: Dictionary, moving: bool, delta: float) -> void:
	# 取左腿立绘节点
	var _legL := unit.get("legL") as TextureRect
	# 取右腿立绘节点
	var _legR := unit.get("legR") as TextureRect
	# 取上身立绘节点
	var _upper := unit.get("upper") as TextureRect
	if _legL == null or _legR == null or _upper == null:
		return
	# 取上一帧的走路幅度
	var _prev := float(unit.get("walkAmount", 0.0))
	# 按是否移动推进走路幅度
	var _amount := WORLD_LOGIC.WalkAmountStep(_prev, moving, delta)
	unit["walkAmount"] = _amount
	# 取该队员的移动控制器
	var _control = unit.get("control")
	if moving and _control != null:
		# 取控制器当前像素位置
		var _pos: Vector2 = _control.Position()
		# 取当前移动段的起止格
		var _seg: Dictionary = _control.SegmentCells()
		# 单格像素长度用于换算步态相位
		var _cellLen := 0.0
		if not _seg.is_empty():
			_cellLen = HeroPos(_seg["from"]).distance_to(HeroPos(_seg["to"]))
		# 取上一帧的步态相位
		var _phase := float(unit.get("walkPhase", 0.0))
		if _cellLen > 0.01:
			_phase = fmod(_phase + PI * _pos.distance_to(unit.get("walkLastPos", _pos)) / _cellLen, TAU)
		unit["walkPhase"] = _phase
		unit["walkLastPos"] = _pos
	if not moving and _prev <= 0.0 and _amount <= 0.0:
		return
	# 按相位和幅度算走路姿态
	var _pose := WORLD_LOGIC.WalkPose(float(unit.get("walkPhase", 0.0)), _amount,
		HERO_LEG_SWING_DEG, HERO_LEG_LIFT, HERO_BODY_BOB)
	# 取三层立绘的基准原点
	var _origin: Vector2 = unit.get("layerOrigin", Vector2.ZERO)
	# 取腿摆动角度
	var _angle := float(_pose["angle"])
	_legL.rotation = _angle
	_legR.rotation = -_angle
	_legL.position = _origin + Vector2(0.0, float(_pose["legLY"]))
	_legR.position = _origin + Vector2(0.0, float(_pose["legRY"]))
	_upper.position = _origin + Vector2(0.0, float(_pose["bodyBob"]))


# 名单每人记一个自己的格子,S4 起归 sim,落位规则,邻格挑选,占用判定全在 WorldSim
func AssignMemberCells() -> void:
	if sim != null:
		sim.AssignMemberCells(WorldRoster())
	SyncTeamFromSim()


# 队伍格与行为从 sim 拉回视图缓存,唯一写者仍是 sim,这里是事件驱动或按需刷新
func SyncTeamFromSim() -> void:
	if sim == null:
		return
	MemberCells = sim.MemberCellsMap()
	memberAi = sim.MemberAIMap()
	PendingEncounterId = sim.PendingEncounter()


# 分离队员落格上报,sim 记格并回传移动事件
func ReportMemberCell(heroId: String, cell: Vector2i) -> void:
	if sim != null:
		sim.ApplyCommand({"kind": SIM_MODEL.WCMD_MEMBER_STEP,
			"heroId": heroId, "cell": [cell.x, cell.y]})
		# 从 sim 取同步后的队员格字典
		var _synced: Dictionary = sim.MemberCellsMap()
		if _synced.has(heroId):
			MemberCells[heroId] = _synced[heroId]
			return
	MemberCells[heroId] = cell


# 点槽与编队重置共用,S4 起归 sim,控制权与成员格由 sim 切换
func SwitchControlTo(id: String) -> void:
	if id.is_empty() or id == ControlledId:
		return
	# 先中止主控当前移动与寻路
	if HeroController != null:
		HeroController.Abort()
	CancelPathJob()
	moving = false
	TurnMove = false
	DirectWalking = false
	FreeBlocked = false
	SyncHeroCellToPixels()
	# 默认切到主控当前格
	var _targetCell: Vector2i = HeroCell
	if sim != null:
		# 向 sim 发送控制权切换指令
		var _result: Dictionary = sim.ApplyCommand({
			"kind": SIM_MODEL.WCMD_CONTROL_SWITCH, "heroId": id, "roster": WorldRoster(),
		})
		# 取指令返回的数据
		var _data: Dictionary = _result.get("data", {})
		# 取新受控角色所在格子
		var _cellValue: Variant = _data.get("cell", null)
		if _cellValue is Array and (_cellValue as Array).size() >= 2:
			# 把两元素数组转成格子坐标
			var _arr: Array = _cellValue
			_targetCell = Vector2i(int(_arr[0]), int(_arr[1]))
		match str(_data.get("controlledId", "")):
			"":
				_targetCell = HeroCell
			_:
				ControlledId = str(_data.get("controlledId", id))
		SyncTeamFromSim()
	# sim 不可用时直接在视图里切换受控角色
	else:
		ControlledId = id
		_targetCell = MemberCells.get(id, HeroCell)
	RebuildHero()
	CenterOn(_targetCell)
	ApplyHeroCell(_targetCell)
	RefreshFollowers()
	RefreshTeamSlotBar()
	SetHint(IdleHint())


# 队员头上编号表示队伍编号,1 是主队,2 是分离队,不是人头序号,分离队两人都显示 2 才像一支队
func TeamSlotOf(heroId: String, fallback: int) -> int:
	if not MetaMgr.IsLive():
		return fallback
	if (MetaMgr.Instance.Team() as Array).has(heroId):
		return 1
	if (MetaMgr.Instance.SplitTeam() as Array).has(heroId):
		return 2
	return fallback


# 分离队员按各自格子站桩生成,带队伍编号
func RefreshFollowers() -> void:
	# 清理旧的跟随队员棋子
	for _token in followerTokens.values():
		if is_instance_valid(_token):
			_token.queue_free()
	followerTokens.clear()
	followerUnits.clear()
	if not loaded or ObjectsLayer == null:
		return
	# 分配队员格并准备跟随地面查询
	AssignMemberCells()
	if followerGround == null:
		followerGround = MEDIUM_GROUND.new()
		followerGround.Bind(grid, MapW, MapH)
	# 取当前世界角色名单
	var _roster: Array = WorldRoster()
	# 名单序号用于兜底编号
	var _number := 0
	# 遍历名单生成跟随队员
	for _heroId in _roster:
		_number += 1
		# 角色 id 转成字符串
		var _id := str(_heroId)
		if _id == ControlledId:
			continue
		# 取该队员分配到的格子
		var _cell: Vector2i = MemberCells[_id]
		# 初始化跟随队员运行状态
		var _unit: Dictionary = {
			"cell": _cell, "facing": -1, "walkPhase": 0.0, "walkAmount": 0.0,
			"walkLastPos": HeroPos(_cell), "cooldown": 0.0,
			"sprite": null, "upper": null, "legL": null, "legR": null,
			"layerOrigin": Vector2.ZERO,
		}
		# 构建该队员的棋子节点
		var _token := BuildFollowerToken(_id, TeamSlotOf(_id, _number), _unit)
		_token.position = HeroPos(_cell)
		ObjectsLayer.add_child(_token)
		followerTokens[_id] = _token
		_unit["token"] = _token
		_unit["control"] = MakeFollowerControl(_id, _cell, _token.position)
		followerUnits[_id] = _unit
	ResortSprites()


# 跟随队员自己的点击移动控制器,模型来自该英雄数据,步行速度跟主控一致才跟得上
func MakeFollowerControl(heroId: String, cell: Vector2i, pos: Vector2):
	# 取数据管理器实例
	var _data = DataMgr.Instance
	# 读取角色定义,数据管理器未就绪时为空
	var _def: Dictionary = _data.Hero(heroId) if DataMgr.IsLive() else {}
	# 从角色定义构建移动模型
	var _model := LOCOMOTION_MODEL.FromUnit(_def)
	# 步行速度跟主控一致才跟得上
	var _speed: float = HeroSpeedPx if HeroSpeedPx > 0.0 else HERO_SPEED_PX
	# 取移动模型按模式分组的配置
	var _byMode: Dictionary = _model["byMode"]
	# 取地面移动配置块
	var _groundBlock: Dictionary = _byMode["ground"]
	# 取地面档位表
	var _tiers: Dictionary = _groundBlock["tiers"]
	# 取步行档位配置
	var _walk: Dictionary = _tiers["walk"]
	_walk["speed"] = _speed
	# 创建点击移动控制器
	var _control = CLICK_CONTROL.new()
	_control.Setup(_model, {"ground": followerGround}, cell,
		func(c: Vector2i) -> Vector2: return HeroPos(c),
		pos,
		func(p: Vector2) -> Vector2i:
			# 以脚底位置换算所在格
			var _feet := p + Vector2(HERO_SIZE.x * 0.5, HERO_SIZE.y - 6.0)
			return WORLD_LOGIC.CellAt(_feet, MapW, MapH, TILE))
	return _control


# 构建跟随队员棋子
func BuildFollowerToken(heroId: String, number: int, unit: Dictionary) -> Control:
	# 取数据管理器实例
	var _data = DataMgr.Instance
	# 读取角色定义,数据管理器未就绪时为空
	var _def: Dictionary = _data.Hero(heroId) if DataMgr.IsLive() else {}
	# 默认没有角色贴图
	var _texture: Texture2D = null
	if not str(_def.get("sprite", "")).is_empty():
		_texture = Kernel.Assets.LoadTexture(str(_def.get("sprite", "")))
	if _texture == null:
		_texture = Kernel.Assets.LoadIcon(str(_def.get("icon", "knight-banner")))
	# 创建跟随队员棋子根节点
	var _token := Control.new()
	_token.size = HERO_SIZE
	_token.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 创建脚下柔和阴影层
	var _shadow := TextureRect.new()
	_shadow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shadow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_shadow.stretch_mode = TextureRect.STRETCH_SCALE
	_shadow.texture = SoftShadowTexture()
	_shadow.size = Vector2(80.0, 22.0)
	_shadow.position = Vector2((HERO_SIZE.x - 80.0) * 0.5, 136.0)
	_shadow.modulate = Color(1.0, 1.0, 1.0, 0.9)
	_token.add_child(_shadow)
	# 有切好的三层立绘就用三层,走起路来摆腿,没有就退回单张,仍可独立走位与翻面
	var _rig := HeroRigTextures(str(_def.get("sprite", "")))
	if _rig.is_empty():
		# 退回单张立绘并放到角色脚边
		var _sprite := MakeHeroLayer(_texture, Vector2(4, 2), Vector2(HERO_SIZE.x - 8, HERO_SIZE.y - 22))
		_sprite.pivot_offset = Vector2(_sprite.size.x * 0.5, _sprite.size.y)
		_sprite.scale = Vector2(HERO_ART_SCALE, HERO_ART_SCALE)
		_token.add_child(_sprite)
		unit["sprite"] = _sprite
	else:
		BuildFollowerRig(_token, _rig, unit)
	# 创建头顶队伍编号标签
	var _badge := Label.new()
	_badge.text = str(number)
	_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 设置编号标签的字号颜色描边与位置
	_badge.add_theme_font_size_override("font_size", 22)
	_badge.add_theme_color_override("font_color", Color(0.91, 0.78, 0.48, 1))
	_badge.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_badge.add_theme_constant_override("outline_size", 4)
	_badge.position = Vector2(HERO_SIZE.x * 0.5 - 8, 10)
	_token.add_child(_badge)
	return _token


# 跟随队员三层立绘,与主角同尺寸和支点,但不做光晕与透视描边,跟随队员不需要
func BuildFollowerRig(token: Control, rig: Dictionary, unit: Dictionary) -> void:
	# 三层立绘的基础尺寸
	var _baseSize := Vector2(HERO_SIZE.x - 8, HERO_SIZE.y - 22)
	# 支点在立绘底边中点
	var _pivot := Vector2(_baseSize.x * 0.5, _baseSize.y)
	# 按缩放比例换算缩放后的落点
	var _pos := Vector2(4, 2) + _pivot * (1.0 - HERO_ART_SCALE)
	# 缩放后的立绘尺寸
	var _size := _baseSize * HERO_ART_SCALE
	unit["layerOrigin"] = _pos
	# 创建上身立绘层
	var _upper := MakeHeroLayer(rig["upper"], _pos, _size)
	# 创建左腿立绘层
	var _legL := MakeHeroLayer(rig["legL"], _pos, _size)
	# 创建右腿立绘层
	var _legR := MakeHeroLayer(rig["legR"], _pos, _size)
	# 计算胯部支点用于腿部旋转
	var _hip := HeroHipPoint(_upper, _size)
	_legL.pivot_offset = _hip
	_legR.pivot_offset = _hip
	# 按先腿后身体顺序挂到棋子
	token.add_child(_legL)
	token.add_child(_legR)
	token.add_child(_upper)
	unit["upper"] = _upper
	unit["legL"] = _legL
	unit["legR"] = _legR
	unit["sprite"] = _upper


# 当前队伍结构,主队占 1 槽,分离队占 2 槽
func TeamSlots() -> Array:
	# 收集主队与分离队
	var _teams: Array = []
	if MetaMgr.IsLive():
		# 取主队名单
		var _mainTeam: Array = MetaMgr.Instance.Team()
		# 取分离队名单
		var _split: Array = MetaMgr.Instance.SplitTeam()
		if not _mainTeam.is_empty():
			_teams.append({"leader": str(_mainTeam[0]), "members": _mainTeam.duplicate()})
		if not _split.is_empty():
			_teams.append({"leader": str(_split[0]), "members": _split.duplicate()})
	if _teams.is_empty():
		# 队伍为空时退回世界名单
		var _roster: Array = WorldRoster()
		if not _roster.is_empty():
			_teams.append({"leader": str(_roster[0]), "members": _roster.duplicate()})
	return _teams


# 左侧编号槽按队伍编号,不是按人头,主队是 1,分离队是 2
func RefreshTeamSlotBar() -> void:
	if TeamSlotBar == null:
		return
	# 取编号槽容器
	var _grid := TeamSlotBar.get_node_or_null("Grid") as GridContainer
	if _grid == null:
		return
	# 取当前队伍槽数据
	var _teams: Array = TeamSlots()
	slotTeams = _teams
	slotIds = _teams.map(func(_team: Dictionary) -> String: return str(_team.get("leader", "")))
	# 取数据管理器实例
	var _data = DataMgr.Instance
	# 遍历编号槽按钮刷新显示
	for _child in _grid.get_children():
		# 当前子节点按按钮处理
		var _cell := _child as Button
		if _cell == null:
			continue
		# 从节点名 SlotN 解析编号
		var _n := int(str(_cell.name).trim_prefix("Slot"))
		# 节点编号转成队伍下标
		var _index := _n - 1
		if _index < 0 or _index >= _teams.size():
			_cell.visible = false
			continue
		# 取该槽对应的队伍数据
		var _team: Dictionary = _teams[_index]
		# 取队伍队长 id
		var _id := str(_team.get("leader", ""))
		# 取队伍成员列表
		var _members: Array = _team.get("members", [])
		# 读取队长角色定义,数据管理器未就绪时为空
		var _def: Dictionary = _data.Hero(_id) if DataMgr.IsLive() else {}
		# 取槽位里的头像控件
		var _portrait := _cell.get_node_or_null("Portrait") as TextureRect
		if _portrait != null:
			_portrait.texture = HERO_PORTRAIT.Texture(Kernel.Assets, _def)
			_portrait.visible = true
		# 取槽位编号标签
		var _num := _cell.get_node_or_null("Num") as Label
		if _num == null:
			_num = Label.new()
			_num.name = "Num"
			# 设置编号标签的字号颜色与位置
			_num.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_num.add_theme_font_size_override("font_size", 12)
			_num.add_theme_color_override("font_color", Color(0.91, 0.78, 0.48, 1))
			_num.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
			_num.add_theme_constant_override("outline_size", 3)
			_num.position = Vector2(3, 0)
			_cell.add_child(_num)
		# 填入槽位编号,显隐,提示与当前队伍高亮
		_num.text = str(_index + 1)
		_cell.text = ""
		_cell.visible = true
		_cell.tooltip_text = "%d队 · %s（%d人）" % [_index + 1, str(_def.get("name", _id)), _members.size()]
		_cell.modulate = Color.WHITE if _members.has(ControlledId) else Color(1, 1, 1, 0.55)


# 编号槽点击只接一次,按节点名 SlotN 绑定到队伍下标 N 减 1
func BindTeamSlots() -> void:
	BindHudButtons()
	if TeamSlotBar == null:
		return
	# 取编号槽容器
	var _grid := TeamSlotBar.get_node_or_null("Grid") as GridContainer
	if _grid == null:
		return
	# 遍历编号槽按钮接线
	for _child in _grid.get_children():
		# 当前子节点按按钮处理
		var _cell := _child as Button
		if _cell == null:
			continue
		# 从节点名 SlotN 解析编号
		var _n := int(str(_cell.name).trim_prefix("Slot"))
		if _n >= 1:
			_cell.pressed.connect(OnTeamSlotPressed.bind(_n - 1))


# HUD 装配期接线,第 4 步从组合根搬入,包括队伍折叠,编辑面板,AI 行为面板
func BindHudButtons() -> void:
	if TeamToggle != null and not TeamToggle.pressed.is_connected(ToggleTeamHud):
		TeamToggle.pressed.connect(ToggleTeamHud)
	if TeamEditPanel != null and not TeamEditPanel.is_connected("Closed", OnTeamEditClosed):
		TeamEditPanel.connect("Closed", OnTeamEditClosed)
	# 从 host 取 AI 按钮节点
	var _aiBtn = Call("getAiButton")
	if _aiBtn is BaseButton and not (_aiBtn as BaseButton).pressed.is_connected(OpenAIPanel):
		(_aiBtn as BaseButton).pressed.connect(OpenAIPanel)
	if AIPanel != null and not AIPanel.is_connected("BehaviorChanged", OnMemberAIChanged):
		AIPanel.connect("BehaviorChanged", OnMemberAIChanged)


## 加载 aiSettings.json。缺文件或缺字段就用代码里的默认值，会话内缓存，测试可以传假路径。
## 验证缺文件分支,每个裸实例首次调用生效,复测时换实例
