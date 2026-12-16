extends RefCounted

## 角色移动中控 -- 只做选择与转发.
## 点击(ClickControl)和摇杆(JoystickControl)都继承 RoleControlBase,
## 公共位置/格/状态/速度/介质在父类; 这里按移动方式选一个具体实现,
## 把上层喂来的"路径"或"方向"转给对应的类, 并把到格/走完/被挡/位移信号统一发回去.
## 不认识节点, 相机, 输入或地图.

const CLICK_CONTROL := preload("res://Assets/Scripts/Locomotion/ClickControl.gd")
## 摇杆移动实现的脚本引用.
const JOYSTICK_CONTROL := preload("res://Assets/Scripts/Locomotion/JoystickControl.gd")

## 点击寻路方式标识.
const KIND_CLICK := "click"
## 摇杆直推方式标识.
const KIND_DIRECT := "direct"

## 角色走到了路径中的下一格.
signal StepReached(cell: Vector2i)
## 本次移动完成, 参数为终点格.
signal Finished(cell: Vector2i)
## 移动被挡, 参数说明是介质还是格子不可进.
signal Blocked(reason: String)
## 摇杆推进产生实际位移, 参数为这一帧的位移量.
signal Moved(actual: Vector2)
## 角色开始移动时发出.
signal Started()

## 点击移动实现实例.
var click = CLICK_CONTROL.new()
## 摇杆移动实现实例.
var joystick = JOYSTICK_CONTROL.new()
## 当前生效的移动方式标识.
var activeKind := KIND_CLICK


## 把模型, 介质表, 起始位置与坐标换算回调交给两个实现并接好信号.
func Setup(model: Dictionary, mediums: Dictionary, startCell: Vector2i,
		cellToPx: Callable, startPos: Variant = null,
		posToCell := Callable()) -> void:
	click.Setup(model, mediums, startCell, cellToPx, startPos, posToCell)
	joystick.Setup(model, mediums, startCell, cellToPx, startPos, posToCell)
	ConnectControl(click)
	ConnectControl(joystick)
	activeKind = KIND_CLICK


## 把某个实现的到格, 走完, 被挡, 位移, 起步信号转接到中控.
func ConnectControl(control) -> void:
	control.StepReached.connect(OnControlStep)
	control.Finished.connect(OnControlFinished)
	control.Blocked.connect(OnControlBlocked)
	control.Moved.connect(OnControlMoved)
	control.Started.connect(OnControlStarted)


## 转发点击或摇杆的到格事件.
func OnControlStep(cell: Vector2i) -> void:
	StepReached.emit(cell)


## 转发点击或摇杆的完成事件.
func OnControlFinished(cell: Vector2i) -> void:
	Finished.emit(cell)


## 转发点击或摇杆的被挡事件.
func OnControlBlocked(reason: String) -> void:
	Blocked.emit(reason)


## 转发摇杆的位移事件.
func OnControlMoved(actual: Vector2) -> void:
	Moved.emit(actual)


## 转发起步事件.
func OnControlStarted() -> void:
	Started.emit()


## 世界退场时断开两个实现回到中控的信号, 避免 RefCounted 互相引用留下环.
func Teardown() -> void:
	DisconnectControl(click)
	DisconnectControl(joystick)
	click = null
	joystick = null


## 安全断开某个实现挂在中控上的全部信号, 空对象直接跳过.
func DisconnectControl(control) -> void:
	if control == null:
		return
	# 逐个检查连接后再断开, 避免对未连接的信号做操作.
	if control.StepReached.is_connected(OnControlStep):
		control.StepReached.disconnect(OnControlStep)
	if control.Finished.is_connected(OnControlFinished):
		control.Finished.disconnect(OnControlFinished)
	# 被挡, 位移与起步信号同样逐个检查后断开.
	if control.Blocked.is_connected(OnControlBlocked):
		control.Blocked.disconnect(OnControlBlocked)
	if control.Moved.is_connected(OnControlMoved):
		control.Moved.disconnect(OnControlMoved)
	if control.Started.is_connected(OnControlStarted):
		control.Started.disconnect(OnControlStarted)


## 返回当前生效的移动方式标识.
func ActiveKind() -> String:
	return activeKind


## 返回当前生效的移动实现实例.
func Active():
	if activeKind == KIND_CLICK:
		return click
	return joystick


## 换移动方式 -- 先把当前位置/格交给新实现, 不重置成出生点.
func SetStrategy(kind: String) -> void:
	if kind != KIND_CLICK and kind != KIND_DIRECT:
		return
	if kind == activeKind:
		return
	# 先记下当前位置, 切换后再交给新实现.
	var _pos := Position()
	# 先记下当前脚下格, 避免新实现从旧状态起步.
	var _cell := CurrentCell()
	Active().Abort()
	activeKind = kind
	Active().Adopt(_pos, _cell)


## 每帧只推进当前生效的那个实现.
func Tick(delta: float) -> void:
	Active().Tick(delta)


## 点击业务 -- 路径由上层 A* 服务算好; 中控只转给 ClickControl.
func RequestMove(path: Array, startPx: Vector2, tierName := "") -> bool:
	if activeKind != KIND_CLICK:
		return false
	return click.RequestMove(path, startPx, tierName)


## 点击业务的"到某格"口 -- A* 作为 Callable 注入, 控制器不依赖地图.
func RequestTo(target: Vector2i, pathProvider: Callable, tierName := "") -> bool:
	if activeKind != KIND_CLICK:
		return false
	return click.RequestTo(target, pathProvider, tierName)


## 摇杆业务 -- 任意屏幕角度; 中控只转给 JoystickControl.
func SetDirection(Direction: Vector2) -> void:
	if activeKind == KIND_DIRECT:
		joystick.SetDirection(Direction)


## 点击方式下没有方向, 只有摇杆方式返回当前方向.
func Direction() -> Vector2:
	return joystick.Direction() if activeKind == KIND_DIRECT else Vector2.ZERO


## 当前生效实现持有的角色像素位置.
func Position() -> Vector2:
	return Active().Position()


## 当前生效实现持有的脚下格.
func CurrentCell() -> Vector2i:
	return Active().CurrentCell()


## 当前实现是否正在移动.
func IsMoving() -> bool:
	return Active().IsMoving()


## 当前实现是否处于移动或暂停状态.
func IsActive() -> bool:
	return Active().IsActive()


## 当前实现是否处于暂停状态.
func IsPaused() -> bool:
	return Active().IsPaused()


## 暂停当前实现的移动.
func Pause() -> void:
	Active().Pause()


## 恢复当前实现的移动.
func Resume() -> void:
	Active().Resume()


## 中止当前实现的移动并清理其路径或方向.
func Abort() -> void:
	Active().Abort()


## 点击方式下返回当前段的起止格与进度, 摇杆方式返回空字典.
func SegmentCells() -> Dictionary:
	return click.SegmentCells() if activeKind == KIND_CLICK else {}


## 点击方式下返回下一目标格, 摇杆方式返回当前格.
func NextCell() -> Vector2i:
	return click.NextCell() if activeKind == KIND_CLICK else CurrentCell()


## 取当前实现对应介质的档位参数.
func Tier(tierName := "") -> Dictionary:
	return Active().Tier(tierName)


## 当前实现按当前档位算出的屏幕移动速度.
func Speed() -> float:
	return Active().Speed()


## 两个实现共享同一份模型, 改一次两边都生效 -- 切换移动方式时速度不会跳回原值.
func SetTierSpeed(pxPerSecond: float, tierName := "") -> void:
	click.SetTierSpeed(pxPerSecond, tierName)
	joystick.SetTierSpeed(pxPerSecond, tierName)


## 当前实现正在使用的介质标识.
func ModeId() -> String:
	return Active().ModeId()


## 介质档位对两个实现同时切 -- 下一步走哪边都读同一份当前介质.
func SetMode(ModeId: String) -> bool:
	# 先尝试让点击实现切到目标介质.
	var _clickOk: bool = click.SetMode(ModeId)
	# 再尝试让摇杆实现切到目标介质.
	var _directOk: bool = joystick.SetMode(ModeId)
	return _clickOk or _directOk


## 当前介质是否已就绪, 未就绪时不能移动.
func CanMove() -> bool:
	return Active().CanMove()


## 询问当前实现目标格是否可进入.
func CanEnterCell(cell: Vector2i) -> bool:
	return Active().CanEnterCell(cell)


## 传送/切场景 -- 两边一起落位, 旧路径/旧方向都清掉.
func Teleport(pos: Vector2, cell: Vector2i) -> void:
	click.Abort()
	joystick.Abort()
	click.Adopt(pos, cell)
	joystick.Adopt(pos, cell)


## 同步两个实现的脚下格.
func SetCell(cell: Vector2i) -> void:
	click.SetCell(cell)
	joystick.SetCell(cell)


## 同步两个实现的像素位置.
func SetPosition(pos: Vector2) -> void:
	click.SetPosition(pos)
	joystick.SetPosition(pos)
