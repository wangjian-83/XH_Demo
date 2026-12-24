extends RefCounted

# 怪侧世界适配：薄壳, 把旧怪物执行器接口翻译到一个统一网格执行器实例与一只怪的单位字典上.
# 动作实现, 分档决策, 情绪调制与上下文组装全部在 GridBrain 里, 这里只保留逐怪生命周期与公开查询接口.

const GRID_BRAIN := preload("res://Assets/Scripts/Adventure/GridBrain.gd")

# 统一执行器实例.
var core = null
# 这只怪的单位状态字典, 键与 NPC 单位同口径.
var unit: Dictionary = {}
# 怪物世界门面, 由外部注入.
var world = null
# 测试注入的 AI 服务, 不给就退回 AIMgr.Instance .
var service = null
# 仓库里这件怪的数据.
var obj: Dictionary = {}
# 这只怪的唯一标识, 用于播种随机数和保存行为树进度.
var uid := ""
# 这只怪专属的随机数生成器.
var rng := RandomNumberGenerator.new()

# 旧字段访问口: 当前动作类别读写单位字典.
var kind: String:
	get:
		return str(unit.get("aiKind", ""))
	set(value):
		unit["aiKind"] = value
# 旧字段访问口: 当前动作字典读写单位字典.
var action: Dictionary:
	get:
		var _raw: Variant = unit.get("aiAction", {})
		return _raw if _raw is Dictionary else {}
	set(value):
		unit["aiAction"] = value
# 旧字段访问口: 对外状态名读写单位字典.
var state: String:
	get:
		return str(unit.get("aiState", ""))
	set(value):
		unit["aiState"] = value
# 旧字段访问口: 行为树 id 读写单位字典, 挂空后不再向 AI 询问.
var ai: String:
	get:
		return str(unit.get("ai", ""))
	set(value):
		unit["ai"] = value
# 旧字段访问口: 迈步目标格读写单位字典.
var stepTo: Vector2i:
	get:
		var _raw: Variant = unit.get("stepTo", Vector2i(-1, -1))
		return _raw if _raw is Vector2i else Vector2i(-1, -1)
	set(value):
		unit["stepTo"] = value
# 旧字段访问口: 迈步已走秒数读写单位字典.
var stepT: float:
	get:
		return float(unit.get("stepT", 0.0))
	set(value):
		unit["stepT"] = value
# 旧字段访问口: 分档和情绪调制参数留在统一执行器里.
var lod: Dictionary:
	get:
		return core.lod if core != null else {}


# 绑定世界门面与这只怪的初始状态, 建立统一执行器实例.
func Setup(worldParam, objParam: Dictionary, aiId: String, uidParam: String,
		homeCell: Vector2i, serviceParam = null) -> void:
	core = GRID_BRAIN.new()
	world = worldParam
	obj = objParam
	uid = uidParam
	service = serviceParam
	core.service = serviceParam
	core.Setup(worldParam)
	rng.seed = hash(uidParam)
	var _cell := Vector2i(int(obj.get("x", -1)), int(obj.get("y", -1)))
	var _home := homeCell if homeCell.x >= 0 else _cell
	unit = {
		"_stepMode": true,
		"_rng": rng,
		"_uid": uidParam,
		"_brainHandle": self,
		"obj": obj,
		"row": {},
		"ai": aiId,
		"cell": _cell,
		"home": _home,
		"chaseOrigin": Vector2i(-1, -1),
		"chaseTarget": Vector2i(-1, -1),
		"facing": 0,
		"aiState": "",
		"aiKind": "",
		"aiAction": {},
		"aiStateTime": 0.0,
		"thinkDelta": 0.0,
		"aiIdle": 0.0,
		"aiRepath": 0.0,
		"aiActLeft": 0.0,
		"aiHold": 0.0,
		"aiRoll": 0.0,
		"aiViewNear": false,
		"aiAskAcc": 0.0,
		"path": [],
		"pathI": 0,
		"stepTo": Vector2i(-1, -1),
		"stepT": 0.0,
		"stepDur": 0.0,
		"gotoTarget": Vector2i(-1, -1),
		"aiPoints": [],
		"aiPatrolI": 0,
		"aiPoint": Vector2i(-1, -1),
		"workDone": false,
		"workToken": null,
		"workSprite": null,
		"workMark": null,
		"workBaseRotation": 0.0,
		"workBasePosition": Vector2.ZERO,
		"watchingHero": false,
		"sightRadiusCached": -1.0,
	}


# 灌入分档和情绪调制参数.
func ApplySettings(settings: Dictionary) -> void:
	if core != null:
		core.ApplySettings(settings)


# 兼容旧调用和测试的入口，移动和思考各跑一次。
func Tick(delta: float) -> void:
	TickMotion(delta)
	TickThink()


# 移动相位, 每帧都跑 .
func TickMotion(delta: float) -> void:
	if core != null:
		core.TickUnitMotion(unit, delta)


# 思考相位, 可分帧调用 .
func TickThink() -> void:
	if core != null:
		core.TickUnitThink(unit)


# 出图或死亡或离开活跃窗, 把迈到一半的脚收回格心, 别让棋子停在两格之间 .
func Dispose() -> void:
	WorkVisualExit()
	if core == null:
		return
	if core.world != null:
		core.ResetHeroSight(unit)
		core.SnapToken(unit)
	unit["path"] = []
	unit["pathI"] = 0
	unit["stepTo"] = Vector2i(-1, -1)
	unit["stepT"] = 0.0
	unit["stepDur"] = 0.0
	unit["thinkDelta"] = 0.0
	core.world = null
	world = null


# 退出工作表现并复位贴图变换 .
func WorkVisualExit() -> void:
	if core != null:
		core.WorkVisualExit(unit)


# 是否正在迈步移动 .
func IsMoving() -> bool:
	return core != null and core.IsMoving(unit)


# 返回当前所在格 .
func Cell() -> Vector2i:
	var _raw: Variant = unit.get("cell", Vector2i(-1, -1))
	return _raw if _raw is Vector2i else Vector2i(-1, -1)


# 返回当前对外状态名 .
func State() -> String:
	return str(unit.get("aiState", ""))


# 返回当前动作类别 .
func Kind() -> String:
	return str(unit.get("aiKind", ""))


# 清掉正在看英雄的状态, 新玩家角色挂上来时先让下一次视野检查重发进入事件 .
func ResetHeroSight() -> void:
	if core != null:
		core.ResetHeroSight(unit)


# 不再迈新步, 清空当前路线 .
func StopWalk() -> void:
	if core != null:
		core.StopWalk(unit)


# 把棋子收回脚下格心 .
func SnapToken() -> void:
	if core != null:
		core.SnapToken(unit)


# 英雄进出视野, 只发消息不驱动 AI .
func TickHeroSight() -> void:
	if core != null:
		core.TickHeroSight(unit)


# 出圈回收前回传, 本次追逐有起点且还没回到起点时瞬移到起点或最近的空格 .
func RecallBeforeDrop() -> bool:
	return core != null and core.RecallBeforeDrop(unit)


# 在出生格半径内随机挑一个闲逛点 .
func PickWanderCell(anchor := "home") -> Vector2i:
	if core == null:
		return Vector2i(-1, -1)
	return core.PickWanderCell(unit, anchor)


# 迈步速度, 含情绪调制 .
func Speed() -> float:
	if core == null:
		return 0.0
	return core.Speed(unit)


# 迈步速度的动作取值段, 动作参数优先, 缺省按动作类别 .
func SpeedBase() -> float:
	if core == null:
		return 0.0
	return core.SpeedBase(unit)


# 返回调试用的状态快照，测试读当前状态和路径进度。
func DebugState() -> Dictionary:
	var _path: Array = unit.get("path", [])
	return {
		"state": State(),
		"kind": Kind(),
		"cell": Cell(),
		"home": unit.get("home", Vector2i(-1, -1)),
		"chaseOrigin": unit.get("chaseOrigin", Vector2i(-1, -1)),
		"moving": IsMoving(),
		"path": _path.duplicate(),
		"pathI": int(unit.get("pathI", 0)),
		"stateTime": float(unit.get("aiStateTime", 0.0)),
	}
