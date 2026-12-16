extends "res://Assets/Scripts/Locomotion/RoleControlBase.gd"

## 摇杆移动业务 -- 按屏幕任意角度连续推像素, 不再吸附八方向.
## 只管方向, 速度与当前位置能不能站, 位置/格/状态/介质/速度都从父类拿;
## 不能站时先沿屏幕横/竖滑, 滑不动就停住并发 blocked, 具体提示由上层显示.

## 每个小步最多挪多少像素再判一次碰撞 -- 卡帧时也不会一帧穿过整格.
const MAX_STEP_PX := 24.0

# 长度已缩到 1 的摇杆方向, 松手时为零向量.
var direction := Vector2.ZERO
# 上一帧是否已经因被挡发过提示, 用来避免每帧重复上报.
var blockedLast := false


## 上层每帧喂一次摇杆原始方向; 零向量 == 松手/死区, 立刻回 idle.
func SetDirection(Direction: Vector2) -> void:
	direction = Direction.normalized() if Direction.length() > 0.0001 else Vector2.ZERO
	if direction == Vector2.ZERO:
		if IsActive():
			SetIdle()
			Finished.emit(cell)
		return
	# 介质未就绪时直接上报 mode 被挡, 不进入移动状态.
	if not CanMove():
		Blocked.emit("mode")
		return
	if not IsMoving():
		SetMoving()
		blockedLast = false
		Started.emit()


## 返回最近一次设置的摇杆方向.
func Direction() -> Vector2:
	return direction


## 每帧按当前方向推进, 分成小步逐次判通行并上报到格与位移.
func TickImpl(delta: float) -> void:
	if not CanMove() or direction.length() <= 0.0001:
		return
	# 本帧剩余要走的像素向量.
	var _remaining := direction * Speed() * delta
	# 累计本帧实际走出的位移.
	var _movedTotal := Vector2.ZERO
	while _remaining.length() > 0.0001:
		# 截取不超过单步上限的小步向量.
		var _stepVec := _remaining.limit_length(MAX_STEP_PX)
		# 实际能走出的位移, 碰墙滑动后会小于请求向量.
		var _actual := TryStep(_stepVec)
		if _actual.length() <= 0.0001:
			break
		_movedTotal += _actual
		_remaining -= _actual
		# 这一小步发生了滑墙 -- 本帧先停, 下一帧按当前方向再试, 避免贴着墙抖.
		if _actual.distance_to(_stepVec) > 0.01:
			break
	if _movedTotal.length() <= 0.0001:
		if not blockedLast:
			blockedLast = true
			Blocked.emit("cell")
		return
	blockedLast = false
	# 用脚下位置算出当前所在格.
	var _cell := CellAtPosition(position)
	if _cell != cell:
		self.cell = _cell
		StepReached.emit(_cell)
	Moved.emit(_movedTotal)


## 试走一小步 -- 先整步, 撞住再按屏幕横向/竖向滑; 返回实际走了多少.
func TryStep(deltaPx: Vector2) -> Vector2:
	# 记下这一小步开始前的位置.
	var _start := position
	if CanStand(_start + deltaPx):
		position = _start + deltaPx
		return deltaPx
	# 只保留横向分量的滑动候选.
	var _slideX := Vector2(deltaPx.x, 0.0)
	# 只保留纵向分量的滑动候选.
	var _slideY := Vector2(0.0, deltaPx.y)
	# 位移更大的轴优先尝试.
	var _preferX := absf(deltaPx.x) >= absf(deltaPx.y)
	# 第一优先尝试的滑动方向.
	var _first := _slideX if _preferX else _slideY
	# 第一方向失败后再试的另一轴.
	var _second := _slideY if _preferX else _slideX
	if _first.length() > 0.0001 and CanStand(_start + _first):
		position = _start + _first
		return _first
	if _second.length() > 0.0001 and CanStand(_start + _second):
		position = _start + _second
		return _second
	return Vector2.ZERO


## 能不能站 -- 位置先换成脚下格, 通行判据归当前介质(地面/水面/空中/地下).
func CanStand(pos: Vector2) -> bool:
	return CanEnterCell(CellAtPosition(pos))


## 中止移动时清掉方向和被挡标记.
func OnAbort() -> void:
	direction = Vector2.ZERO
	blockedLast = false


## 被接管位置时同样清掉方向和被挡标记.
func OnAdopt() -> void:
	direction = Vector2.ZERO
	blockedLast = false
