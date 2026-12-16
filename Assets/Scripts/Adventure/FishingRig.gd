extends Node2D

# 钓鱼竿 , 鱼线和鱼漂表现 , 只负责绘制 , 不包含钓鱼规则 .

# 鱼竿颜色 .
const ROD_COLOR := Color(0.45, 0.3, 0.18, 1.0)
# 竿梢颜色 .
const ROD_TIP_COLOR := Color(0.62, 0.46, 0.28, 1.0)
# 鱼线颜色 , 纯白细线 , 明显能从水面和衣物上分辨 .
const LINE_COLOR := Color(1.0, 1.0, 1.0, 0.92)
# 鱼线宽度 .
const LINE_WIDTH := 1.6
# 鱼漂主体颜色 .
const FLOAT_BODY := Color(0.96, 0.96, 0.93, 1.0)
# 鱼漂顶部颜色 .
const FLOAT_TOP := Color(0.85, 0.22, 0.2, 1.0)
# 鱼竿长度 .
const ROD_LENGTH := 105.0
# 竿尾从手后侧露出的一小截 , 让手看起来握住鱼竿 .
const ROD_BUTT := 11.0
# 手握位置线宽 .
const ROD_HAND_WIDTH := 4.0
# 竿梢线宽 .
const ROD_TIP_WIDTH := 2.0
# 鱼线下垂量 , 基础下垂加随距离增加的额外下垂 .
const LINE_SAG_BASE := 18.0
# 鱼线每像素增加的额外下垂量 .
const LINE_SAG_PER_PX := 0.09
# 鱼线分段数量 .
const LINE_SEGMENTS := 14

# 手部位置 .
var hand := Vector2.ZERO
# 鱼漂目标位置 .
var target := Vector2.ZERO
# 动画累计时间 .
var time := 0.0
# 是否由本组件绘制鱼竿 , 姿态图自带鱼竿时设为 false .
var drawRod := true
# 是否处于咬钩扑腾状态 .
var bite := false


# 设置手部位置 , 目标位置和是否绘制鱼竿 .
func Setup(anchor: Vector2, target: Vector2, drawRod := true) -> void:
	hand = anchor
	self.target = target
	self.drawRod = drawRod
	queue_redraw()


# 更新鱼漂目标位置 .
func SetTarget(target: Vector2) -> void:
	self.target = target
	queue_redraw()


# 设置咬钩状态 , 开启时鱼漂快速扑腾 , 关闭时恢复轻微浮动 .
func SetBite(on: bool) -> void:
	bite = on
	queue_redraw()


# 推进动画时间并请求重绘 .
func _process(delta: float) -> void:
	time += delta
	queue_redraw()


# 绘制鱼竿 , 鱼线和鱼漂 .
func _draw() -> void:
	# 当前竿梢位置 .
	var _tip := hand
	if drawRod:
		# 从手部指向鱼点的方向 .
		var _dir := target - hand
		if _dir.length() < 1.0:
			_dir = Vector2.LEFT
		_dir = _dir.normalized()
		# 竿尾在拳后露出一小截 , 竿梢朝鱼点 , 手看起来是握住而不是托着 .
		var _butt := hand - _dir * ROD_BUTT
		_tip = hand + _dir * ROD_LENGTH + Vector2(0.0, -6.0)
		# 鱼竿 , 手部粗 , 竿梢细 , 中间略抬 , 像举在身前 .
		var _mid := hand.lerp(_tip, 0.55) + Vector2(0.0, -3.0)
		draw_line(_butt, hand, ROD_COLOR, ROD_HAND_WIDTH * 0.8, true)
		draw_line(hand, _mid, ROD_COLOR, ROD_HAND_WIDTH, true)
		draw_line(_mid, _tip, ROD_TIP_COLOR, ROD_TIP_WIDTH, true)
	# 鱼漂位置 , 平时轻微浮动 , 咬钩时快速上下扑腾并往下沉一截 .
	var _bob := target
	if bite:
		_bob += Vector2(sin(time * 16.0) * 3.5, sin(time * 13.0) * 4.5 - 2.0)
	else:
		_bob += Vector2(0.0, sin(time * 2.0) * 1.6)
	# 鱼线从竿梢到鱼漂 , 使用二次贝塞尔曲线向下垂 , 距离越远下垂越多 .
	var _sag := LINE_SAG_BASE + _tip.distance_to(_bob) * LINE_SAG_PER_PX
	# 贝塞尔曲线控制点 .
	var _ctrl := (_tip + _bob) * 0.5 + Vector2(0.0, _sag)
	# 上一条线段起点 .
	var _prev := _tip
	# 分段绘制鱼线 .
	for _i in range(1, LINE_SEGMENTS + 1):
		# 当前分段进度 .
		var _t := float(_i) / float(LINE_SEGMENTS)
		# 当前鱼线处的点 .
		var _point := Quadratic(_tip, _ctrl, _bob, _t)
		draw_line(_prev, _point, LINE_COLOR, LINE_WIDTH, true)
		_prev = _point
	# 鱼漂 , 白色主体和红色顶部 .
	draw_circle(_bob, 4.5, FLOAT_BODY)
	draw_circle(_bob + Vector2(0.0, -2.2), 2.6, FLOAT_TOP)


# 计算二次贝塞尔曲线上的点 .
func Quadratic(a: Vector2, control: Vector2, b: Vector2, t: float) -> Vector2:
	# 二次贝塞尔的补值 .
	var _inv := 1.0 - t
	return _inv * _inv * a + 2.0 * _inv * t * control + t * t * b
