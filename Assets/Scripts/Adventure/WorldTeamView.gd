extends Node

# 队伍视图（WorldView 模块化第 6 块）,编号槽,跟随队员,切人,队伍行为与队伍编辑面板 .

@warning_ignore("shadowed_global_identifier")
# 常量: 世界逻辑 .
const WORLD_LOGIC := preload("res://Assets/Scripts/Adventure/WorldLogic.gd")
# 常量: click控制 .
const CLICK_CONTROL := preload("res://Assets/Scripts/Locomotion/ClickControl.gd")
# 常量: 英雄立绘 .
const HERO_PORTRAIT := preload("res://Assets/Scripts/UI/HeroPortrait.gd")
# 常量: locomotion模型 .
const LOCOMOTION_MODEL := preload("res://Assets/Scripts/Locomotion/LocomotionModel.gd")
# 常量: medium地面 .
const MEDIUM_GROUND := preload("res://Assets/Scripts/Locomotion/MediumGround.gd")
# 常量: 模拟模型 .
const SIM_MODEL := preload("res://Assets/Scripts/Adventure/sim/WorldSimModelDefine.gd")

# 常量: tilew .
const TILE_W := 176.0
# 常量: tileh .
const TILE_H := 88.0
# 常量: tile .
const TILE := Vector2(TILE_W, TILE_H)
# 常量: 英雄size .
const HERO_SIZE := Vector2(150, 176)
# 常量: 英雄artscale .
const HERO_ART_SCALE := 0.8
# 常量: 英雄速度像素 .
const HERO_SPEED_PX := 300.0
# 常量: 英雄腿摆动deg .
const HERO_LEG_SWING_DEG := 6.0
# 常量: 英雄腿抬起 .
const HERO_LEG_LIFT := 2.0
# 常量: 英雄身体起伏 .
const HERO_BODY_BOB := 1.0
# 分离队员首次落位挑的邻格偏移 .
const FOLLOWER_OFFSETS := [
	Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1),
	Vector2i(2, 0), Vector2i(0, 2), Vector2i(-2, 0),
]
# 跟随=独立行走,离编队格超过这个切比雪夫距离才重新寻路跟上 .
const FOLLOW_LEASH := 1
# 重新寻路的最小间隔（秒） .
const FOLLOW_REPATH_SECONDS := 0.25
# 跟随件补路的节点预算（0 = 不限） .
const FOLLOW_PATH_NODE_BUDGET := 150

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


# callv .
func Callv(name: String, args: Array, fallback: Variant = null) -> Variant:
	var _cb: Variant = host.get(name)
	if _cb is Callable and (_cb as Callable).is_valid():
		return (_cb as Callable).callv(args)
	return fallback


# 玩家当前控制的角色 id（队伍状态的缓存,名单第一人兜底，点编号槽切换） .
var ControlledId := ""


# 直接行走 .
var DirectWalking:
	get:
		return Call("get__direct_walking")
	set(value):
		CallArg("set__direct_walking", value)


# follower地面 .
var followerGround = null


# followertokens .
var followerTokens = {}


# followerunits .
var followerUnits = {}


# 自由受阻 .
var FreeBlocked:
	get:
		return Call("get__free_blocked")
	set(value):
		CallArg("set__free_blocked", value)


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


# 英雄controller .
var HeroController:
	get:
		return Call("get__hero_controller")
	set(value):
		CallArg("set__hero_controller", value)


# 英雄速度像素 .
var HeroSpeedPx:
	get:
		return Call("get__hero_speed_px")
	set(value):
		CallArg("set__hero_speed_px", value)


# 英雄棋子 .
var HeroToken:
	get:
		return Call("get__hero_token")
	set(value):
		CallArg("set__hero_token", value)


# loaded .
var loaded:
	get:
		return Call("get__loaded")
	set(value):
		CallArg("set__loaded", value)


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


# memberai .
var memberAi = {}


# member格 .
var MemberCells = {}


# 移动中 .
var moving:
	get:
		return Call("get__moving")
	set(value):
		CallArg("set__moving", value)


# 待处理遭遇编号 .
var PendingEncounterId:
	get:
		return Call("get__pending_encounter_id")
	set(value):
		CallArg("set__pending_encounter_id", value)


# slotids .
var slotIds = []
# 编号槽对应的队伍列表,[{leader, members}] .
var slotTeams: Array = []


# 收尾,中止跟随队员并清空跟随表（组合根按序调用） .
func Teardown() -> void:
	for _unit in followerUnits.values():
		var _control = (_unit as Dictionary).get("control")
		if _control != null:
			_control.Abort()
	followerUnits.clear()
	followerTokens.clear()
	followerGround = null


# 队伍栏可见 .
var teamBarVisible = true


# 队伍edit打开 .
var TeamEditOpen = false


# 回合移动 .
var TurnMove:
	get:
		return Call("get__turn_move")
	set(value):
		CallArg("set__turn_move", value)


# 天气调试允许 .
var WeatherDebugAllowed:
	get:
		return Call("get__weather_debug_allowed")
	set(value):
		CallArg("set__weather_debug_allowed", value)


# 物件层 .
var ObjectsLayer:
	get:
		return Call("getObjectsLayer")
	set(value):
		CallArg("setObjectsLayer", value)


# 队伍slot栏 .
var TeamSlotBar:
	get:
		return Call("getTeamSlotBar")
	set(value):
		CallArg("setTeamSlotBar", value)


# 队伍edit面板 .
var TeamEditPanel:
	get:
		return Call("getTeamEditPanel")
	set(value):
		CallArg("setTeamEditPanel", value)


# 队伍切换 .
var TeamToggle:
	get:
		return Call("getTeamToggle")
	set(value):
		CallArg("setTeamToggle", value)


# aipanel .
var AIPanel:
	get:
		return Call("getAiPanel")
	set(value):
		CallArg("setAiPanel", value)


# 调试面板 .
var DebugPanel:
	get:
		return Call("getDebugPanel")
	set(value):
		CallArg("setDebugPanel", value)


# 房间模式 .
var RoomMode:
	get:
		return Call("getRoomMode")
	set(value):
		CallArg("setRoomMode", value)


# 模拟 .
var sim:
	get:
		return Call("get__sim")
	set(value):
		CallArg("set__sim", value)


# 应用英雄格 .
func ApplyHeroCell(cell) -> void:
	CallArg("applyHeroCell", cell)


# cancel路径任务 .
func CancelPathJob() -> void:
	Call("cancelPathJob")


# 中心当 .
func CenterOn(cell) -> void:
	CallArg("centerOn", cell)


# find路径 .
func FindPath(fromCell, toCell) -> Array:
	var _path: Variant = Callv("findPath", [fromCell, toCell], [])
	return _path if _path is Array else []


# 带节点预算的寻路（跟随件补路用：够不着就不再把整张图展开） .
func FindPathBudgeted(fromCell, toCell, nodeBudget: int) -> Array:
	var _path: Variant = Callv("findPathBudgeted", [fromCell, toCell, nodeBudget], [])
	return _path if _path is Array else []


# 英雄胯部点 .
func HeroHipPoint(layer, size) -> Vector2:
	var _point: Variant = Callv("heroHipPoint", [layer, size])
	return _point if _point is Vector2 else Vector2.ZERO


# 英雄位置 .
func HeroPos(cell) -> Vector2:
	var _pos: Variant = CallArg("heroPos", cell)
	return _pos if _pos is Vector2 else Vector2.ZERO


# 英雄骨架textures .
func HeroRigTextures(spritePath) -> Dictionary:
	var _tex: Variant = CallArg("heroRigTextures", spritePath)
	return _tex if _tex is Dictionary else {}


# idlehint .
func IdleHint() -> String:
	return str(Call("idleHint"))


# make英雄层 .
func MakeHeroLayer(texture, pos, size) -> TextureRect:
	var _node: Variant = Callv("makeHeroLayer", [texture, pos, size])
	return _node if _node is TextureRect else null


# nearest打开格 .
func NearestOpenCell(cell) -> Vector2i:
	var _out: Variant = CallArg("nearestOpenCell", cell)
	return _out if _out is Vector2i else cell


# 重建英雄 .
func RebuildHero() -> void:
	Call("rebuildHero")


# resort精灵 .
func ResortSprites() -> void:
	Call("resortSprites")


# 设置hint .
func SetHint(text) -> void:
	CallArg("setHint", text)


# 同步英雄格到pixels .
func SyncHeroCellToPixels() -> void:
	Call("syncHeroCellToPixels")


# 柔和阴影贴图 .
func SoftShadowTexture() -> GradientTexture2D:
	var _tex: Variant = Call("softShadowTexture")
	return _tex if _tex is GradientTexture2D else null


# 切换队伍HUD .
func ToggleTeamHud() -> void:
	teamBarVisible = not teamBarVisible
	ApplyTeamHudVisibility()


# 应用队伍HUDvisibility .
func ApplyTeamHudVisibility() -> void:
	if TeamSlotBar != null:
		TeamSlotBar.visible = teamBarVisible
	if DebugPanel != null:
		DebugPanel.visible = WeatherDebugAllowed and not teamBarVisible
	if TeamToggle != null:
		TeamToggle.text = "队伍 ▾" if teamBarVisible else "队伍 ▸"


# 设置队伍edit打开 .
func SetTeamEditOpen(open: bool) -> void:
	TeamEditOpen = open
	if TeamEditPanel != null:
		TeamEditPanel.visible = open


# 当队伍editclosed .
func OnTeamEditClosed() -> void:
	SetTeamEditOpen(false)


# 统一输入层,T 开关队伍编辑 .
func InputToggleTeamEdit() -> bool:
	if not loaded or RoomMode:
		return false
	if UIMgr.IsLive() and UIMgr.Instance.IsModalBlocking():
		return false
	SetTeamEditOpen(not TeamEditOpen)
	return true


# 世界roster .
func WorldRoster() -> Array:
	return MetaMgr.Instance.WorldRoster() if MetaMgr.IsLive() else []


# 受控角色初始化（S4）,主控 id 归 sim 的 party.controlled_id .
func InitControlledId(roster: Array) -> void:
	var _fallback := str(roster[0]) if not roster.is_empty() else ""
	var _keep: String = ControlledId
	if _keep.is_empty() or (not roster.is_empty() and not roster.has(_keep)):
		_keep = _fallback
	if not _keep.is_empty() and sim != null and sim.ControlledIdValue() != _keep:
		sim.ApplyCommand({
			"kind": SIM_MODEL.WCMD_CONTROL_SWITCH, "heroId": _keep, "roster": roster,
		})
	if not _keep.is_empty():
		ControlledId = _keep
	SyncTeamFromSim()


# 点击左侧编号槽,切到该队队长（槽=队伍，不是名单下标） .
func OnTeamSlotPressed(index: int) -> void:
	if index < 0 or index >= slotTeams.size():
		return
	var _leader := str((slotTeams[index] as Dictionary).get("leader", ""))
	if _leader.is_empty() or not WorldRoster().has(_leader):
		return
	SwitchControlTo(_leader)


# AI 按钮,开队伍行为面板，喂名单/名字/当前行为 .
func OpenAIPanel() -> void:
	if AIPanel == null or not loaded:
		return
	var _names: Dictionary = {}
	var _data = DataMgr.Instance
	for _heroId in WorldRoster():
		var _def: Dictionary = _data.Hero(str(_heroId)) if DataMgr.IsLive() else {}
		_names[str(_heroId)] = str(_def.get("name", _heroId))
	AIPanel.call("OpenPanel", WorldRoster(), _names, memberAi)


# 挖掘按钮,只挖面前这一格的地面 .
func OnMemberAIChanged(heroId: String, mode: String) -> void:
	memberAi[heroId] = mode
	if sim != null:
		sim.ApplyCommand({"kind": SIM_MODEL.WCMD_MEMBER_AI, "heroId": heroId, "mode": mode})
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
	_control.Abort()
	var _cell: Vector2i = _control.CurrentCell()
	var _token := _unit.get("token") as Control
	var _pos := HeroPos(_cell)
	if _token != null:
		_token.position = _pos
	_control.Adopt(_pos, _cell)
	_unit["cell"] = _cell
	_unit["walkAmount"] = 0.0
	ReportMemberCell(heroId, _cell)
	ResortSprites()


# 队伍行为每帧 tick,每个跟随件用自己的控制器独立行走（亦步亦趋），驻守的站自己格子 .
func TickMemberAI(delta: float) -> void:
	if followerUnits.is_empty() or HeroToken == null:
		return
	var _index := 0
	for _heroId in followerUnits:
		TickFollowerUnit(str(_heroId), followerUnits[_heroId], delta, _index)
		_index += 1


# 单个跟随件,跟随时按节流朝主控身边的编队格补一条 A* 路径，再用自己的 ClickControl 逐格走 .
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
	_control.Tick(delta)
	_token.position = _control.Position()
	var _moving: bool = _control.IsMoving()
	if _moving:
		var _seg: Dictionary = _control.SegmentCells()
		if not _seg.is_empty():
			SetFollowerFacing(unit, WORLD_LOGIC.FacingDir(_seg["from"], _seg["to"]))
	UpdateFollowerWalk(unit, _moving, delta)
	var _cell: Vector2i = _control.CurrentCell()
	if _cell != unit.get("cell"):
		unit["cell"] = _cell
		ReportMemberCell(id, _cell)
		ResortSprites()


# 跟随时补路径,目标=主控当下格+本人编队偏移 .
func FollowerRequestFollow(unit: Dictionary, index: int) -> void:
	var _control = unit.get("control")
	var _token := unit.get("token") as Control
	if _control == null or _token == null:
		return
	var _from: Vector2i = unit.get("cell", HeroCell)
	var _offset: Vector2i = FOLLOWER_OFFSETS[index] if index < FOLLOWER_OFFSETS.size() else Vector2i(2, 2)
	var _slot: Vector2i = HeroCell + _offset
	var _target: Vector2i = _slot
	if not WORLD_LOGIC.InBounds(_target, MapW, MapH) or grid.is_point_solid(_target):
		_target = NearestOpenCell(_slot)
	if _target == _from or _target == HeroCell:
		return
	if maxi(absi(_target.x - _from.x), absi(_target.y - _from.y)) <= FOLLOW_LEASH:
		return
	var _path: Array = FindPathBudgeted(_from, _target, FOLLOW_PATH_NODE_BUDGET)
	if _path.size() < 2:
		return
	SetFollowerFacing(unit, WORLD_LOGIC.FacingDir(_from, _path[1]))
	_control.RequestMove(_path, _token.position)


# 跟随件朝向,原始立绘朝左，朝右镜像 .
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


# 跟随件走路摆动,与主角同一套 walk_pose，相位按这一帧走过的格长推进 .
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
		var _pos: Vector2 = _control.Position()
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


# 名单每人记一个自己的格子（S4 归 sim）,落位规则,邻格挑选,占用判定全在 WorldSim .
func AssignMemberCells() -> void:
	if sim != null:
		sim.AssignMemberCells(WorldRoster())
	SyncTeamFromSim()


# 队伍格/行为从 sim 拉回视图缓存,唯一写者仍是 sim，这里是事件驱动/按需刷新 .
func SyncTeamFromSim() -> void:
	if sim == null:
		return
	MemberCells = sim.MemberCellsMap()
	memberAi = sim.MemberAIMap()
	PendingEncounterId = sim.PendingEncounter()


# 分离队员落格上报,sim 记格并回 member_moved .
func ReportMemberCell(heroId: String, cell: Vector2i) -> void:
	if sim != null:
		sim.ApplyCommand({"kind": SIM_MODEL.WCMD_MEMBER_STEP,
			"heroId": heroId, "cell": [cell.x, cell.y]})
		var _synced: Dictionary = sim.MemberCellsMap()
		if _synced.has(heroId):
			MemberCells[heroId] = _synced[heroId]
			return
	MemberCells[heroId] = cell


# 点槽/编队重置共用（S4 归 sim）,控制权与成员格由 sim 换 .
func SwitchControlTo(id: String) -> void:
	if id.is_empty() or id == ControlledId:
		return
	if HeroController != null:
		HeroController.Abort()
	CancelPathJob()
	moving = false
	TurnMove = false
	DirectWalking = false
	FreeBlocked = false
	SyncHeroCellToPixels()
	var _targetCell: Vector2i = HeroCell
	if sim != null:
		var _result: Dictionary = sim.ApplyCommand({
			"kind": SIM_MODEL.WCMD_CONTROL_SWITCH, "heroId": id, "roster": WorldRoster(),
		})
		var _data: Dictionary = _result.get("data", {})
		var _cellValue: Variant = _data.get("cell", null)
		if _cellValue is Array and (_cellValue as Array).size() >= 2:
			var _arr: Array = _cellValue
			_targetCell = Vector2i(int(_arr[0]), int(_arr[1]))
		match str(_data.get("controlledId", "")):
			"":
				_targetCell = HeroCell
			_:
				ControlledId = str(_data.get("controlledId", id))
		SyncTeamFromSim()
	else:
		ControlledId = id
		_targetCell = MemberCells.get(id, HeroCell)
	RebuildHero()
	CenterOn(_targetCell)
	ApplyHeroCell(_targetCell)
	RefreshFollowers()
	RefreshTeamSlotBar()
	SetHint(IdleHint())


# 队员头上编号 = **队伍编号**（1=主队，2=分离队），不是人头序号,, 分离队两人都显示 2，看起来就是一支队，而不是两个队 .
func TeamSlotOf(heroId: String, fallback: int) -> int:
	if not MetaMgr.IsLive():
		return fallback
	if (MetaMgr.Instance.Team() as Array).has(heroId):
		return 1
	if (MetaMgr.Instance.SplitTeam() as Array).has(heroId):
		return 2
	return fallback


# 分离队员按各自格子站桩生成，带队伍编号 .
func RefreshFollowers() -> void:
	for _token in followerTokens.values():
		if is_instance_valid(_token):
			_token.queue_free()
	followerTokens.clear()
	followerUnits.clear()
	if not loaded or ObjectsLayer == null:
		return
	AssignMemberCells()
	if followerGround == null:
		followerGround = MEDIUM_GROUND.new()
		followerGround.Bind(grid, MapW, MapH)
	var _roster: Array = WorldRoster()
	var _number := 0
	for _heroId in _roster:
		_number += 1
		var _id := str(_heroId)
		if _id == ControlledId:
			continue
		var _cell: Vector2i = MemberCells[_id]
		var _unit: Dictionary = {
			"cell": _cell, "facing": -1, "walkPhase": 0.0, "walkAmount": 0.0,
			"walkLastPos": HeroPos(_cell), "cooldown": 0.0,
			"sprite": null, "upper": null, "legL": null, "legR": null,
			"layerOrigin": Vector2.ZERO,
		}
		var _token := BuildFollowerToken(_id, TeamSlotOf(_id, _number), _unit)
		_token.position = HeroPos(_cell)
		ObjectsLayer.add_child(_token)
		followerTokens[_id] = _token
		_unit["token"] = _token
		_unit["control"] = MakeFollowerControl(_id, _cell, _token.position)
		followerUnits[_id] = _unit
	ResortSprites()


# 跟随件自己的点击移动控制器,模型来自该英雄数据，步行速度跟主控一致（才跟得上） .
func MakeFollowerControl(heroId: String, cell: Vector2i, pos: Vector2):
	var _data = DataMgr.Instance
	var _def: Dictionary = _data.Hero(heroId) if DataMgr.IsLive() else {}
	var _model := LOCOMOTION_MODEL.FromUnit(_def)
	var _speed: float = HeroSpeedPx if HeroSpeedPx > 0.0 else HERO_SPEED_PX
	var _byMode: Dictionary = _model["byMode"]
	var _groundBlock: Dictionary = _byMode["ground"]
	var _tiers: Dictionary = _groundBlock["tiers"]
	var _walk: Dictionary = _tiers["walk"]
	_walk["speed"] = _speed
	var _control = CLICK_CONTROL.new()
	_control.Setup(_model, {"ground": followerGround}, cell,
		func(c: Vector2i) -> Vector2: return HeroPos(c),
		pos,
		func(p: Vector2) -> Vector2i:
			var _feet := p + Vector2(HERO_SIZE.x * 0.5, HERO_SIZE.y - 6.0)
			return WORLD_LOGIC.CellAt(_feet, MapW, MapH, TILE))
	return _control


# 构建follower棋子 .
func BuildFollowerToken(heroId: String, number: int, unit: Dictionary) -> Control:
	var _data = DataMgr.Instance
	var _def: Dictionary = _data.Hero(heroId) if DataMgr.IsLive() else {}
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
	_shadow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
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


# 跟随件三层立绘,与主角同尺寸/支点，但不做光晕/透视描边（跟随件不需要） .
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


# 当前队伍结构,主队=1 槽,分离队=2 槽 .
func TeamSlots() -> Array:
	var _teams: Array = []
	if MetaMgr.IsLive():
		var _mainTeam: Array = MetaMgr.Instance.Team()
		var _split: Array = MetaMgr.Instance.SplitTeam()
		if not _mainTeam.is_empty():
			_teams.append({"leader": str(_mainTeam[0]), "members": _mainTeam.duplicate()})
		if not _split.is_empty():
			_teams.append({"leader": str(_split[0]), "members": _split.duplicate()})
	if _teams.is_empty():
		var _roster: Array = WorldRoster()
		if not _roster.is_empty():
			_teams.append({"leader": str(_roster[0]), "members": _roster.duplicate()})
	return _teams


# 左侧编号槽 = **按队伍**（不是按人头）,主队=1,分离队=2 .
func RefreshTeamSlotBar() -> void:
	if TeamSlotBar == null:
		return
	var _grid := TeamSlotBar.get_node_or_null("Grid") as GridContainer
	if _grid == null:
		return
	var _teams: Array = TeamSlots()
	slotTeams = _teams
	slotIds = _teams.map(func(_team: Dictionary) -> String: return str(_team.get("leader", "")))
	var _data = DataMgr.Instance
	for _child in _grid.get_children():
		var _cell := _child as Button
		if _cell == null:
			continue
		var _n := int(str(_cell.name).trim_prefix("Slot"))
		var _index := _n - 1
		if _index < 0 or _index >= _teams.size():
			_cell.visible = false
			continue
		var _team: Dictionary = _teams[_index]
		var _id := str(_team.get("leader", ""))
		var _members: Array = _team.get("members", [])
		var _def: Dictionary = _data.Hero(_id) if DataMgr.IsLive() else {}
		var _portrait := _cell.get_node_or_null("Portrait") as TextureRect
		if _portrait != null:
			_portrait.texture = HERO_PORTRAIT.Texture(Kernel.Assets, _def)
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
		_num.text = str(_index + 1)
		_cell.text = ""
		_cell.visible = true
		_cell.tooltip_text = "%d队 · %s（%d人）" % [_index + 1, str(_def.get("name", _id)), _members.size()]
		_cell.modulate = Color.WHITE if _members.has(ControlledId) else Color(1, 1, 1, 0.55)


# 编号槽点击只接一次,按节点名 SlotN 绑定到名单下标 N-1 .
func BindTeamSlots() -> void:
	BindHudButtons()
	if TeamSlotBar == null:
		return
	var _grid := TeamSlotBar.get_node_or_null("Grid") as GridContainer
	if _grid == null:
		return
	for _child in _grid.get_children():
		var _cell := _child as Button
		if _cell == null:
			continue
		var _n := int(str(_cell.name).trim_prefix("Slot"))
		if _n >= 1:
			_cell.pressed.connect(OnTeamSlotPressed.bind(_n - 1))


# HUD 装配期接线（第 4 步从组合根搬入）,队伍折叠,编辑面板,AI 行为面板 .
func BindHudButtons() -> void:
	if TeamToggle != null and not TeamToggle.pressed.is_connected(ToggleTeamHud):
		TeamToggle.pressed.connect(ToggleTeamHud)
	if TeamEditPanel != null and not TeamEditPanel.is_connected("Closed", OnTeamEditClosed):
		TeamEditPanel.connect("Closed", OnTeamEditClosed)
	var _aiBtn = Call("getAiButton")
	if _aiBtn is BaseButton and not (_aiBtn as BaseButton).pressed.is_connected(OpenAIPanel):
		(_aiBtn as BaseButton).pressed.connect(OpenAIPanel)
	if AIPanel != null and not AIPanel.is_connected("BehaviorChanged", OnMemberAIChanged):
		AIPanel.connect("BehaviorChanged", OnMemberAIChanged)


## aiSettings.json 加载（缺文件/缺字段用代码内同值默认）。会话内缓存；探针可用假路径
## 验证缺文件分支（每个裸实例首次调用生效，复测换实例）。
