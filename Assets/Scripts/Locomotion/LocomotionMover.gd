extends RefCounted

## 沿一串像素点匀速推进。不认识格、不认识介质、不碰节点、也不开 Tween：
## 每帧由调用方喂 delta，返回走到哪、第几个路点已完成、是否到终点。
## 逐帧推进是为了打断/暂停可控——Tween 被 kill 后挂起的协程不会恢复，
## 以前世界主角就吃过这个亏（要额外存一个"暂停的补间"）。

## 距离小于它就直接落到路点上，避免浮点差一点点永远到不了。
const ARRIVE_EPS := 0.01

var points := PackedVector2Array()
var index := 0
var pos := Vector2.ZERO
var speed := 0.0
var moving := false
var paused := false
## 当前这一段的起点（第一段就是 Begin 传进来的真实像素位置）。
var segFrom := Vector2.ZERO


func Begin(points: PackedVector2Array, Speed: float) -> bool:
	if points.size() < 2:
		return false
	self.points = points
	index = 0
	pos = points[0]
	segFrom = points[0]
	speed = maxf(Speed, 1.0)
	moving = true
	paused = false
	return true


## 返回 {"pos": Vector2, "Index": int, "done": bool}。
## Index = 已完成的路点数（0 = 还在第一段上）；调用方拿它对齐路径格。
## 一帧跨过多个路点时 budget 会接着往下走，不会丢距离。
func Advance(delta: float) -> Dictionary:
	if not (moving and not paused):
		return {"pos": pos, "Index": index, "done": false}
	var _budget := speed * delta
	while _budget > 0.0 and index + 1 < points.size():
		var _target := points[index + 1]
		var _dist := pos.distance_to(_target)
		if _dist <= ARRIVE_EPS or _dist <= _budget:
			_budget -= _dist
			pos = _target
			index += 1
			segFrom = _target
			continue
		pos += (_target - pos) / _dist * _budget
		_budget = 0.0
	if index + 1 >= points.size():
		moving = false
		return {"pos": points[points.size() - 1], "Index": index, "done": true}
	return {"pos": pos, "Index": index, "done": false}


func Pause() -> void:
	paused = true


func Resume() -> void:
	paused = false


func Abort() -> void:
	moving = false
	paused = false
	index = 0
	points = PackedVector2Array()


func IsMoving() -> bool:
	return moving


## 已完成的路点数（= 当前段起点的下标）。
func Index() -> int:
	return index


## 当前这一段走了几成（0..1）。镜头插值要用它，才能和原来的逐格补间同形。
func SegmentFraction() -> float:
	if index + 1 >= points.size():
		return 1.0
	var _target := points[index + 1]
	var _full := segFrom.distance_to(_target)
	if _full <= ARRIVE_EPS:
		return 1.0
	return clampf(segFrom.distance_to(pos) / _full, 0.0, 1.0)


func IsPaused() -> bool:
	return paused


func Position() -> Vector2:
	return pos


func SetSpeed(Speed: float) -> void:
	speed = maxf(Speed, 1.0)
