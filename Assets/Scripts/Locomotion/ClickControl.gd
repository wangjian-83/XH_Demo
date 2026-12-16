extends "res://Assets/Scripts/Locomotion/RoleControlBase.gd"

## 点击移动业务 -- 沿一条格子路径逐格走. A* 是上层的寻路服务, 这里只负责把路径走完;
## 公共位置/状态/速度/介质都在父类, 点击实现只管一串路点与逐格到点.
## 路径由 WorldView 的窗口 A* 算好后交进来, 控制器不反向依赖地图.

const MOVER_SCRIPT := preload("res://Assets/Scripts/Locomotion/LocomotionMover.gd")

# 负责沿像素路点匀速推进的位移器.
var mover = MOVER_SCRIPT.new()
# 本次移动的格子路径, 与路点一一对应.
var cells: Array = []
# 已经通过 StepReached 上报过的路点下标.
var emitted := 0


## 初始化时新建位移器实例, 每个控制器各持一个.
func SetupImpl() -> void:
	mover = MOVER_SCRIPT.new()


## 增益改速 -- 正在走的这一段也换新速度, 不打断路径.
func ApplyLiveSpeed(pxPerSecond: float) -> void:
	if mover.IsMoving():
		mover.SetSpeed(pxPerSecond)


## path[0] 必须是当前格; startPx 是角色此刻的真实像素位置.
func RequestMove(path: Array, startPx: Vector2, tierName := "") -> bool:
	if path.size() < 2:
		return false
	if not CanMove():
		Blocked.emit("mode")
		return false
	# 从第二格开始逐格检查能否进入.
	for _i in range(1, path.size()):
		# 当前要检查的路径格.
		var _cell: Vector2i = path[_i]
		if not CanEnterCell(_cell):
			Blocked.emit("cell")
			return false
	# 路点数组以角色当前真实像素位置开头.
	var _points := PackedVector2Array([startPx])
	# 把路径里每一格投影成屏幕像素路点.
	for _i in range(1, path.size()):
		_points.append(ProjectCell(path[_i]))
	# 取本次档位对应的移动速度, 缺省 300 像素/秒.
	var _walkSpeed := float(Tier(tierName).get("speed", 300.0))
	if mover.IsMoving():
		mover.Abort()
	cell = path[0]
	position = startPx
	cells = path.duplicate()
	emitted = 0
	# 旧位移先中止, 重置路径与上报进度后再启动新位移.
	if not mover.Begin(_points, _walkSpeed):
		return false
	SetMoving()
	Started.emit()
	return true


## 给上层一个"到某格"的口子 -- A* 由 Callable 注入, 控制器不认地图/门缝/窗口.
func RequestTo(target: Vector2i, pathProvider: Callable, tierName := "") -> bool:
	if not pathProvider.is_valid():
		return false
	# 向上层注入的寻路回调要一条从当前格到目标的路径.
	var _path: Variant = pathProvider.call(cell, target)
	if not (_path is Array):
		return false
	return RequestMove(_path, position, tierName)


## 每帧推进位移器, 同步当前格并上报到格与走完信号.
func TickImpl(delta: float) -> void:
	# 位移器返回新位置, 已完成路点数与是否到达终点.
	var _result: Dictionary = mover.Advance(delta)
	# 本帧走完的路点下标.
	var _reached := int(_result.get("Index", 0))
	while emitted < _reached and emitted + 1 < cells.size():
		emitted += 1
		cell = cells[emitted]
		position = mover.Position()
		StepReached.emit(cell)
	# 到终点后切回空闲并发出完成信号, 否则只同步最新位置.
	position = mover.Position()
	if bool(_result.get("done", false)):
		SetIdle()
		Finished.emit(cell)


## 父类切入暂停时, 让位移器也暂停.
func OnPause() -> void:
	mover.Pause()


## 父类恢复移动时, 让位移器继续推进.
func OnResume() -> void:
	mover.Resume()


## 中止移动时清掉位移器状态与已缓存的路径.
func OnAbort() -> void:
	mover.Abort()
	cells = []
	emitted = 0


## 被接管位置时同样中止旧的位移并清空路径.
func OnAdopt() -> void:
	mover.Abort()
	cells = []
	emitted = 0


## 踏进当前格之后还要去的下一格; 没有下一格就返回当前格.
func NextCell() -> Vector2i:
	if emitted + 1 < cells.size():
		return cells[emitted + 1]
	return cell


## 当前这一段的起止格与进度 -- 镜头按这两端插值.
func SegmentCells() -> Dictionary:
	if cells.size() < 2 or not mover.IsMoving():
		return {}
	# 当前正在走的段对应路点下标, 越界时夹到最后一段.
	var _i := mover.Index()
	if _i + 1 >= cells.size():
		_i = cells.size() - 2
	return {"from": cells[_i], "to": cells[_i + 1], "t": mover.SegmentFraction(), "Index": _i}
