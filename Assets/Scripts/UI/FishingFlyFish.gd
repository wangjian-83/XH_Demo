extends Node2D

# 收杆上鱼过场: 小鱼从鱼点沿抛物弧线飞到鱼篓, 落点发 Arrived 后自毁 .
# 坐标是面板局部空间, 由面板换算传入 .

# 飞行结束信号 .
signal Arrived

# 飞行总时长秒 .
const FLY_TIME := 0.55
# 弧线基础拱高 .
const ARC_LIFT_BASE := 40.0
# 拱高随弦长比例 .
const ARC_LIFT_RATIO := 0.35
# 鱼身颜色 .
const BODY_COLOR := Color(0.86, 0.6, 0.32, 1.0)
# 尾鳍颜色 .
const TAIL_COLOR := Color(1.0, 0.82, 0.48, 1.0)
# 眼睛颜色 .
const EYE_COLOR := Color(0.12, 0.1, 0.08, 1.0)

# 起飞点 .
var startPoint := Vector2.ZERO
# 落点 .
var endPoint := Vector2.ZERO
# 已飞时间比例 .
var elapsedT := 0.0
# 朝向角 .
var angle := 0.0
# 是否在飞 .
var flying := false


# 起飞, from/to 都是面板局部坐标 .
func Fly(from: Vector2, to: Vector2) -> void:
	startPoint = from
	endPoint = to
	position = from
	elapsedT = 0.0
	flying = true


# 逐帧推进弧线, 到达即发信号自毁 .
func _process(delta: float) -> void:
	if not flying:
		return
	elapsedT += delta / FLY_TIME
	# 当前飞行进度 0 到 1 .
	var _u := clampf(elapsedT, 0.0, 1.0)
	# 抛物弧, 弦上线性插值加正弦拱起 .
	var _chord := startPoint.distance_to(endPoint)
	# 弦上插值位置 .
	var _pos := startPoint.lerp(endPoint, _u)
	_pos.y -= sin(_u * PI) * (ARC_LIFT_BASE + _chord * ARC_LIFT_RATIO)
	# 起点到终点的方向向量 .
	var _dir := endPoint - startPoint
	angle = _dir.angle() if _dir.length() > 1.0 else 0.0
	position = _pos
	queue_redraw()
	if _u >= 1.0:
		flying = false
		Arrived.emit()
		queue_free()


# 画一条朝飞行方向的小鱼 .
func _draw() -> void:
	draw_set_transform(Vector2.ZERO, angle, Vector2.ONE)
	draw_circle(Vector2.ZERO, 6.0, BODY_COLOR)
	draw_colored_polygon(PackedVector2Array([
		Vector2(-4.0, 0.0), Vector2(-11.5, -5.5), Vector2(-11.5, 5.5)]), TAIL_COLOR)
	draw_circle(Vector2(2.6, -1.2), 1.3, EYE_COLOR)
