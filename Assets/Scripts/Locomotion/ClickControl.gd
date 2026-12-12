extends "res://Assets/Scripts/Locomotion/RoleControlBase.gd"

## 点击移动业务：沿一条格子路径逐格走。A* 是上层的寻路服务，这里只负责把路径走完；
## 公共位置/状态/速度/介质都在父类，点击实现只管“一串路点 + 逐格到点”。
## 路径由 WorldView 的窗口 A* 算好后交进来，控制器不反向依赖地图。

const MOVER_SCRIPT := preload("res://Assets/Scripts/Locomotion/LocomotionMover.gd")

var mover = MOVER_SCRIPT.new()
var cells: Array = []
var emitted := 0


func SetupImpl() -> void:
	mover = MOVER_SCRIPT.new()


## 增益改速：正在走的这一段也换新速度，不打断路径。
func ApplyLiveSpeed(pxPerSecond: float) -> void:
	if mover.IsMoving():
		mover.SetSpeed(pxPerSecond)


## path[0] 必须是当前格；startPx 是角色此刻的真实像素位置。
func RequestMove(path: Array, startPx: Vector2, tierName := "") -> bool:
	if path.size() < 2:
		return false
	if not CanMove():
		Blocked.emit("mode")
		return false
	for _i in range(1, path.size()):
		var _cell: Vector2i = path[_i]
		if not CanEnterCell(_cell):
			Blocked.emit("cell")
			return false
	var _points := PackedVector2Array([startPx])
	for _i in range(1, path.size()):
		_points.append(ProjectCell(path[_i]))
	var _walkSpeed := float(Tier(tierName).get("speed", 300.0))
	if mover.IsMoving():
		mover.Abort()
	cell = path[0]
	position = startPx
	cells = path.duplicate()
	emitted = 0
	if not mover.Begin(_points, _walkSpeed):
		return false
	SetMoving()
	Started.emit()
	return true


## 给上层一个“到某格”的口子：A* 由 Callable 注入，控制器不认地图/门缝/窗口。
func RequestTo(target: Vector2i, pathProvider: Callable, tierName := "") -> bool:
	if not pathProvider.is_valid():
		return false
	var _path: Variant = pathProvider.call(cell, target)
	if not (_path is Array):
		return false
	return RequestMove(_path, position, tierName)


func TickImpl(delta: float) -> void:
	var _result: Dictionary = mover.Advance(delta)
	var _reached := int(_result.get("Index", 0))
	while emitted < _reached and emitted + 1 < cells.size():
		emitted += 1
		cell = cells[emitted]
		position = mover.Position()
		StepReached.emit(cell)
	position = mover.Position()
	if bool(_result.get("done", false)):
		SetIdle()
		Finished.emit(cell)


func OnPause() -> void:
	mover.Pause()


func OnResume() -> void:
	mover.Resume()


func OnAbort() -> void:
	mover.Abort()
	cells = []
	emitted = 0


func OnAdopt() -> void:
	mover.Abort()
	cells = []
	emitted = 0


## 踏进当前格之后还要去的下一格；没有下一格就返回当前格。
func NextCell() -> Vector2i:
	if emitted + 1 < cells.size():
		return cells[emitted + 1]
	return cell


## 当前这一段的起止格与进度：镜头按这两端插值。
func SegmentCells() -> Dictionary:
	if cells.size() < 2 or not mover.IsMoving():
		return {}
	var _i := mover.Index()
	if _i + 1 >= cells.size():
		_i = cells.size() - 2
	return {"from": cells[_i], "to": cells[_i + 1], "t": mover.SegmentFraction(), "Index": _i}
