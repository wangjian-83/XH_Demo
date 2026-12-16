extends RefCounted

## 角色移动中控：只做选择与转发。
## 点击（CLICK_CONTROL）和摇杆（JOYSTICK_CONTROL）都继承 RoleControlBase，
## 公共位置/格/状态/速度/介质在父类；这里按移动方式选一个具体实现，
## 把上层喂来的“路径”或“方向”转给对应的类，并把到格/走完/被挡/位移信号统一发回去。
## 不认识节点、相机、输入或地图。

const CLICK_CONTROL := preload("res://Assets/Scripts/Locomotion/ClickControl.gd")
const JOYSTICK_CONTROL := preload("res://Assets/Scripts/Locomotion/JoystickControl.gd")

const KIND_CLICK := "click"
const KIND_DIRECT := "direct"

signal StepReached(cell: Vector2i)
signal Finished(cell: Vector2i)
signal Blocked(reason: String)
signal Moved(actual: Vector2)
signal Started()

var click = CLICK_CONTROL.new()
var joystick = JOYSTICK_CONTROL.new()
var activeKind := KIND_CLICK


func Setup(model: Dictionary, mediums: Dictionary, startCell: Vector2i,
		cellToPx: Callable, startPos: Variant = null,
		posToCell := Callable()) -> void:
	click.Setup(model, mediums, startCell, cellToPx, startPos, posToCell)
	joystick.Setup(model, mediums, startCell, cellToPx, startPos, posToCell)
	ConnectControl(click)
	ConnectControl(joystick)
	activeKind = KIND_CLICK


func ConnectControl(control) -> void:
	control.StepReached.connect(OnControlStep)
	control.Finished.connect(OnControlFinished)
	control.Blocked.connect(OnControlBlocked)
	control.Moved.connect(OnControlMoved)
	control.Started.connect(OnControlStarted)


func OnControlStep(cell: Vector2i) -> void:
	StepReached.emit(cell)


func OnControlFinished(cell: Vector2i) -> void:
	Finished.emit(cell)


func OnControlBlocked(reason: String) -> void:
	Blocked.emit(reason)


func OnControlMoved(actual: Vector2) -> void:
	Moved.emit(actual)


func OnControlStarted() -> void:
	Started.emit()


## 世界退场时断开两个实现回到中控的信号，避免 RefCounted 互相引用留下环。
func Teardown() -> void:
	DisconnectControl(click)
	DisconnectControl(joystick)
	click = null
	joystick = null


func DisconnectControl(control) -> void:
	if control == null:
		return
	if control.StepReached.is_connected(OnControlStep):
		control.StepReached.disconnect(OnControlStep)
	if control.Finished.is_connected(OnControlFinished):
		control.Finished.disconnect(OnControlFinished)
	if control.Blocked.is_connected(OnControlBlocked):
		control.Blocked.disconnect(OnControlBlocked)
	if control.Moved.is_connected(OnControlMoved):
		control.Moved.disconnect(OnControlMoved)
	if control.Started.is_connected(OnControlStarted):
		control.Started.disconnect(OnControlStarted)


func ActiveKind() -> String:
	return activeKind


func Active():
	if activeKind == KIND_CLICK:
		return click
	return joystick


## 换移动方式：先把当前位置/格交给新实现，不重置成出生点。
func SetStrategy(kind: String) -> void:
	if kind != KIND_CLICK and kind != KIND_DIRECT:
		return
	if kind == activeKind:
		return
	var _pos := Position()
	var _cell := CurrentCell()
	Active().Abort()
	activeKind = kind
	Active().Adopt(_pos, _cell)


func Tick(delta: float) -> void:
	Active().Tick(delta)


## 点击业务：路径由上层 A* 服务算好；中控只转给 CLICK_CONTROL。
func RequestMove(path: Array, startPx: Vector2, tierName := "") -> bool:
	if activeKind != KIND_CLICK:
		return false
	return click.RequestMove(path, startPx, tierName)


## 点击业务的“到某格”口：A* 作为 Callable 注入，控制器不依赖地图。
func RequestTo(target: Vector2i, pathProvider: Callable, tierName := "") -> bool:
	if activeKind != KIND_CLICK:
		return false
	return click.RequestTo(target, pathProvider, tierName)


## 摇杆业务：任意屏幕角度；中控只转给 JOYSTICK_CONTROL。
func SetDirection(Direction: Vector2) -> void:
	if activeKind == KIND_DIRECT:
		joystick.SetDirection(Direction)


func Direction() -> Vector2:
	return joystick.Direction() if activeKind == KIND_DIRECT else Vector2.ZERO


func Position() -> Vector2:
	return Active().Position()


func CurrentCell() -> Vector2i:
	return Active().CurrentCell()


func IsMoving() -> bool:
	return Active().IsMoving()


func IsActive() -> bool:
	return Active().IsActive()


func IsPaused() -> bool:
	return Active().IsPaused()


func Pause() -> void:
	Active().Pause()


func Resume() -> void:
	Active().Resume()


func Abort() -> void:
	Active().Abort()


func SegmentCells() -> Dictionary:
	return click.SegmentCells() if activeKind == KIND_CLICK else {}


func NextCell() -> Vector2i:
	return click.NextCell() if activeKind == KIND_CLICK else CurrentCell()


func Tier(tierName := "") -> Dictionary:
	return Active().Tier(tierName)


func Speed() -> float:
	return Active().Speed()


## 两个实现共享同一份模型，改一次两边都生效：切换移动方式时速度不会跳回原值。
func SetTierSpeed(pxPerSecond: float, tierName := "") -> void:
	click.SetTierSpeed(pxPerSecond, tierName)
	joystick.SetTierSpeed(pxPerSecond, tierName)


func ModeId() -> String:
	return Active().ModeId()


## 介质档位对两个实现同时切：下一步走哪边都读同一份当前介质。
func SetMode(ModeId: String) -> bool:
	var _clickOk: bool = click.SetMode(ModeId)
	var _directOk: bool = joystick.SetMode(ModeId)
	return _clickOk or _directOk


func CanMove() -> bool:
	return Active().CanMove()


func CanEnterCell(cell: Vector2i) -> bool:
	return Active().CanEnterCell(cell)


## 传送/切场景：两边一起落位，旧路径/旧方向都清掉。
func Teleport(pos: Vector2, cell: Vector2i) -> void:
	click.Abort()
	joystick.Abort()
	click.Adopt(pos, cell)
	joystick.Adopt(pos, cell)


func SetCell(cell: Vector2i) -> void:
	click.SetCell(cell)
	joystick.SetCell(cell)


func SetPosition(pos: Vector2) -> void:
	click.SetPosition(pos)
	joystick.SetPosition(pos)
