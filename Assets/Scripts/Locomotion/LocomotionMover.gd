extends RefCounted

## 沿一串像素点匀速推进. 不认识格, 不认识介质, 不碰节点, 也不开 Tween --
## 每帧由调用方喂 delta, 返回走到哪, 第几个路点已完成, 是否到终点.
## 逐帧推进是为了打断/暂停可控 -- Tween 被 kill 后挂起的协程不会恢复,
## 以前世界主角就吃过这个亏(要额外存一个"暂停的补间").

## 距离小于它就直接落到路点上, 避免浮点差一点点永远到不了.
const ARRIVE_EPS := 0.01

# 要依次经过的像素路点列表.
var points := PackedVector2Array()
# 当前已经完成的路点下标.
var index := 0
# 当前所处的像素位置.
var pos := Vector2.ZERO
# 当前移动速度, 单位为像素/秒.
var speed := 0.0
# 是否正在推进路点.
var moving := false
# 是否处于暂停状态.
var paused := false
## 当前这一段的起点(第一段就是 Begin 传进来的真实像素位置).
var segFrom := Vector2.ZERO


## 设置一串新路点并从头开始推进, 路点少于两个时返回 false.
func Begin(points: PackedVector2Array, Speed: float) -> bool:
	if points.size() < 2:
		return false
	self.points = points
	# 重置进度与暂停标记, 速度至少限制为 1 像素/秒.
	index = 0
	pos = points[0]
	segFrom = points[0]
	speed = maxf(Speed, 1.0)
	moving = true
	paused = false
	return true


## 返回 {"pos" 为 Vector2, "Index" 为 int, "done" 为 bool}.
## Index 为已完成的路点数(0 为还在第一段上); 调用方拿它对齐路径格.
## 一帧跨过多个路点时 budget 会接着往下走, 不会丢距离.
func Advance(delta: float) -> Dictionary:
	if not (moving and not paused):
		return {"pos": pos, "Index": index, "done": false}
	# 本帧还能前进的像素预算.
	var _budget := speed * delta
	while _budget > 0.0 and index + 1 < points.size():
		# 下一个要到达的路点.
		var _target := points[index + 1]
		# 当前位置到下一路点的距离.
		var _dist := pos.distance_to(_target)
		if _dist <= ARRIVE_EPS or _dist <= _budget:
			_budget -= _dist
			pos = _target
			index += 1
			segFrom = _target
			continue
		# 预算不够走到下一路点时按比例推进并结束本帧.
		pos += (_target - pos) / _dist * _budget
		_budget = 0.0
	if index + 1 >= points.size():
		moving = false
		return {"pos": points[points.size() - 1], "Index": index, "done": true}
	return {"pos": pos, "Index": index, "done": false}


## 暂停推进, 保留当前位置与路点进度.
func Pause() -> void:
	paused = true


## 从暂停处继续推进.
func Resume() -> void:
	paused = false


## 中止推进并清掉路点与进度.
func Abort() -> void:
	moving = false
	paused = false
	index = 0
	points = PackedVector2Array()


## 是否还有路点正在推进.
func IsMoving() -> bool:
	return moving


## 已完成的路点数(等于当前段起点的下标).
func Index() -> int:
	return index


## 当前这一段走了几成(0..1). 镜头插值要用它, 才能和原来的逐格补间同形.
func SegmentFraction() -> float:
	if index + 1 >= points.size():
		return 1.0
	# 当前段的终点路点.
	var _target := points[index + 1]
	# 当前段的完整长度.
	var _full := segFrom.distance_to(_target)
	if _full <= ARRIVE_EPS:
		return 1.0
	return clampf(segFrom.distance_to(pos) / _full, 0.0, 1.0)


## 是否处于暂停状态.
func IsPaused() -> bool:
	return paused


## 当前所处的像素位置.
func Position() -> Vector2:
	return pos


## 运行中修改速度, 下一帧立刻按新速度推进.
func SetSpeed(Speed: float) -> void:
	speed = maxf(Speed, 1.0)
