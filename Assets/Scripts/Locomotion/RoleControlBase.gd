extends RefCounted

## 角色移动控制器的公共父类：位置、脚下格、移动/暂停状态、速度、介质档位、
## 到格/走完/被挡/起步信号都在这里，点击与摇杆两个业务实现只写各自不同的部分。
## 中控（HeroController）持有一个具体实现，按移动方式切换；这里不认识节点、相机、输入或地图。
##
## 介质（地面/空中/水面/地下）是父类的一档，不是第三套移动控制器：
## 两种实现都从 SetMode()/CanEnterCell()/Speed() 取同一份数据，飞行、游泳、遁地
## 接入时只补介质数据，不用复制点击或摇杆的移动代码。

signal StepReached(cell: Vector2i)
signal Finished(cell: Vector2i)
signal Blocked(reason: String)
signal Moved(actual: Vector2)
signal Started()

const MODEL := preload("res://Assets/Scripts/Locomotion/LocomotionModel.gd")

enum State { IDLE, MOVING, PAUSED }

var model: Dictionary = {}
var mediums: Dictionary = {}
var medium = null
var cell := Vector2i.ZERO
var position := Vector2.ZERO
var state := State.IDLE
var cellToPx: Callable = Callable()
var posToCell: Callable = Callable()


## 旧调用点只传四个参数时，startPos 默认取脚下格的投影位置；
## 主角需要“token 左上角 + 脚下偏移 → 格”时，由调用方再传 posToCell。
func Setup(model: Dictionary, mediums: Dictionary, startCell: Vector2i,
		cellToPx: Callable, startPos: Variant = null,
		posToCell := Callable()) -> void:
	self.model = model
	self.mediums = mediums
	cell = startCell
	self.cellToPx = cellToPx
	self.posToCell = posToCell
	position = cellToPx.call(startCell) if startPos == null else startPos
	state = State.IDLE
	RefreshMedium()
	SetupImpl()


## 子类可覆写：初始化自己的路径/位移器。
func SetupImpl() -> void:
	pass


## 每帧由中控调用；只有 MOVING 才往下走。
func Tick(delta: float) -> void:
	if state != State.MOVING:
		return
	TickImpl(delta)


func TickImpl(_delta: float) -> void:
	pass


func IsMoving() -> bool:
	return state == State.MOVING


func IsActive() -> bool:
	return state == State.MOVING or state == State.PAUSED


func IsPaused() -> bool:
	return state == State.PAUSED


func Position() -> Vector2:
	return position


func CurrentCell() -> Vector2i:
	return cell


func SetCell(cell: Vector2i) -> void:
	self.cell = cell


func SetPosition(pos: Vector2) -> void:
	position = pos


## 换控制器/传送时接管当前位置与脚下格，不重置成长途路径。
func Adopt(pos: Vector2, cell: Vector2i) -> void:
	position = pos
	self.cell = cell
	state = State.IDLE
	OnAdopt()


func OnAdopt() -> void:
	pass


func Pause() -> void:
	if state == State.MOVING:
		state = State.PAUSED
		OnPause()


func Resume() -> void:
	if state == State.PAUSED:
		state = State.MOVING
		OnResume()


func Abort() -> void:
	state = State.IDLE
	OnAbort()


func OnPause() -> void:
	pass


func OnResume() -> void:
	pass


func OnAbort() -> void:
	pass


func SetMoving() -> void:
	state = State.MOVING


func SetIdle() -> void:
	state = State.IDLE


func ModeId() -> String:
	return MODEL.ActiveMode(model)


func CanMove() -> bool:
	return medium != null and medium.Ready()


func SetMode(ModeId: String) -> bool:
	if not MODEL.HasMode(model, ModeId):
		return false
	var _medium = mediums.get(ModeId)
	if _medium == null or not _medium.Ready():
		return false
	if not MODEL.SetActive(model, ModeId):
		return false
	RefreshMedium()
	OnModeChanged()
	return true


func OnModeChanged() -> void:
	pass


func CanEnterCell(cell: Vector2i) -> bool:
	return medium != null and medium.Ready() and medium.AllowsCell(cell)


## tierName 留空 = 当前介质的默认档。
func Tier(tierName := "") -> Dictionary:
	return MODEL.Tier(model, ModeId(), tierName)


func Speed(tierName := "") -> float:
	return float(Tier(tierName).get("speed", 300.0))


## 改当前介质某一档的走路速度（增益生效/到期用）。只写模型，不动状态：
## 正在走的那一段要不要立刻改速由子类决定，见 ApplyLiveSpeed。
func SetTierSpeed(pxPerSecond: float, tierName := "") -> void:
	var _modeIdNow := ModeId()
	var _name := MODEL.ResolvedTierName(model, _modeIdNow, tierName)
	var _block: Dictionary = MODEL.ModeBlock(model, _modeIdNow)
	var _tiers: Dictionary = _block.get("tiers", {})
	var _entry: Dictionary = _tiers.get(_name, MODEL.MergedTier(_name, {}))
	_entry = _entry.duplicate()
	_entry["speed"] = maxf(pxPerSecond, 1.0)
	_tiers[_name] = _entry
	_block["tiers"] = _tiers
	ApplyLiveSpeed(_entry["speed"])


## 子类覆写：把新速度推给正在推进的位移器。默认什么都不做。
func ApplyLiveSpeed(_pxPerSecond: float) -> void:
	pass


func ProjectCell(_cell: Vector2i) -> Vector2:
	if cellToPx.is_valid():
		return cellToPx.call(_cell)
	return Vector2.ZERO


## 位置 → 格：主角看脚下点、棋子看格心，由调用方注入。
func CellAtPosition(pos: Vector2) -> Vector2i:
	if posToCell.is_valid():
		return posToCell.call(pos)
	return cell


func RefreshMedium() -> void:
	medium = mediums.get(MODEL.ActiveMode(model))
