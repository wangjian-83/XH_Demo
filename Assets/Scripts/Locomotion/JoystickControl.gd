extends "res://Assets/Scripts/Locomotion/RoleControlBase.gd"

## 摇杆移动业务：按屏幕任意角度连续推像素，不再吸附八方向。
## 只管“方向 + 速度 + 当前位置能不能站”，位置/格/状态/介质/速度都从父类拿；
## 不能站时先沿屏幕横/竖滑，滑不动就停住并发 blocked，具体提示由上层显示。

## 每个小步最多挪多少像素再判一次碰撞：卡帧时也不会一帧穿过整格。
const MAX_STEP_PX := 24.0

var direction := Vector2.ZERO
var blockedLast := false


## 上层每帧喂一次摇杆原始方向；零向量 = 松手/死区，立刻回 idle。
func SetDirection(Direction: Vector2) -> void:
	direction = Direction.normalized() if Direction.length() > 0.0001 else Vector2.ZERO
	if direction == Vector2.ZERO:
		if IsActive():
			SetIdle()
			Finished.emit(cell)
		return
	if not CanMove():
		Blocked.emit("mode")
		return
	if not IsMoving():
		SetMoving()
		blockedLast = false
		Started.emit()


func Direction() -> Vector2:
	return direction


func TickImpl(delta: float) -> void:
	if not CanMove() or direction.length() <= 0.0001:
		return
	var _remaining := direction * Speed() * delta
	var _movedTotal := Vector2.ZERO
	while _remaining.length() > 0.0001:
		var _stepVec := _remaining.limit_length(MAX_STEP_PX)
		var _actual := TryStep(_stepVec)
		if _actual.length() <= 0.0001:
			break
		_movedTotal += _actual
		_remaining -= _actual
		# 这一小步发生了滑墙：本帧先停，下一帧按当前方向再试，避免贴着墙抖。
		if _actual.distance_to(_stepVec) > 0.01:
			break
	if _movedTotal.length() <= 0.0001:
		if not blockedLast:
			blockedLast = true
			Blocked.emit("cell")
		return
	blockedLast = false
	var _cell := CellAtPosition(position)
	if _cell != cell:
		self.cell = _cell
		StepReached.emit(_cell)
	Moved.emit(_movedTotal)


## 试走一小步：先整步，撞住再按屏幕横向/竖向滑；返回实际走了多少。
func TryStep(deltaPx: Vector2) -> Vector2:
	var _start := position
	if CanStand(_start + deltaPx):
		position = _start + deltaPx
		return deltaPx
	var _slideX := Vector2(deltaPx.x, 0.0)
	var _slideY := Vector2(0.0, deltaPx.y)
	var _preferX := absf(deltaPx.x) >= absf(deltaPx.y)
	var _first := _slideX if _preferX else _slideY
	var _second := _slideY if _preferX else _slideX
	if _first.length() > 0.0001 and CanStand(_start + _first):
		position = _start + _first
		return _first
	if _second.length() > 0.0001 and CanStand(_start + _second):
		position = _start + _second
		return _second
	return Vector2.ZERO


## 能不能站：位置先换成脚下格，通行判据归当前介质（地面/水面/空中/地下）。
func CanStand(pos: Vector2) -> bool:
	return CanEnterCell(CellAtPosition(pos))


func OnAbort() -> void:
	direction = Vector2.ZERO
	blockedLast = false


func OnAdopt() -> void:
	direction = Vector2.ZERO
	blockedLast = false
