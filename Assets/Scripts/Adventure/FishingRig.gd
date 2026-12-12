extends Node2D

# 钓鱼竿 + 鱼线 + 鱼漂（纯表现，不含任何钓鱼规则） .

# 常量: rodcolor .
const ROD_COLOR := Color(0.45, 0.3, 0.18, 1.0)
# 常量: rodtipcolor .
const ROD_TIP_COLOR := Color(0.62, 0.46, 0.28, 1.0)
# 鱼线,纯白细线，明显能从水面/衣物上分辨出来 .
const LINE_COLOR := Color(1.0, 1.0, 1.0, 0.92)
# 常量: linewidth .
const LINE_WIDTH := 1.6
# 常量: float身体 .
const FLOAT_BODY := Color(0.96, 0.96, 0.93, 1.0)
# 常量: float顶 .
const FLOAT_TOP := Color(0.85, 0.22, 0.2, 1.0)
# 常量: rodlength .
const ROD_LENGTH := 105.0
# 竿尾从拳头后侧露出的一小截,手是握住竿的，竿不该正好从掌心断掉 .
const ROD_BUTT := 11.0
# 常量: rodhandwidth .
const ROD_HAND_WIDTH := 4.0
# 常量: rodtipwidth .
const ROD_TIP_WIDTH := 2.0
# 鱼线下垂量,基础下垂 + 随距离变长，保证竿梢到鱼点是一条明显的下弧线 .
const LINE_SAG_BASE := 18.0
# 常量: linesag每像素 .
const LINE_SAG_PER_PX := 0.09
# 常量: linesegments .
const LINE_SEGMENTS := 14

# hand .
var hand := Vector2.ZERO
# 目标 .
var target := Vector2.ZERO
# time .
var time := 0.0
# 竿是否由本件画,姿态图自带竿时为 false（anchor=竿梢，只拉线） .
var drawRod := true
# 咬钩扑腾,鱼漂快速上下点动,整体下沉，线自动跟着漂头走 .
var bite := false


# 装配 .
func Setup(anchor: Vector2, target: Vector2, drawRod := true) -> void:
	hand = anchor
	self.target = target
	self.drawRod = drawRod
	queue_redraw()


# 设置目标 .
func SetTarget(target: Vector2) -> void:
	self.target = target
	queue_redraw()


# 咬钩窗口开关（2 秒）,开着鱼漂扑腾，关掉回到轻漂 .
func SetBite(on: bool) -> void:
	bite = on
	queue_redraw()


# process .
func _process(delta: float) -> void:
	time += delta
	queue_redraw()


# draw .
func _draw() -> void:
	var _tip := hand
	if drawRod:
		var _dir := target - hand
		if _dir.length() < 1.0:
			_dir = Vector2.LEFT
		_dir = _dir.normalized()
		# 竿尾在拳后露出一小截，竿梢朝鱼点：手看起来是握住而不是托着。
		var _butt := hand - _dir * ROD_BUTT
		_tip = hand + _dir * ROD_LENGTH + Vector2(0.0, -6.0)
		# 竿：手部粗、竿梢细，两段折线（中段略抬，像举在身前）。
		var _mid := hand.lerp(_tip, 0.55) + Vector2(0.0, -3.0)
		draw_line(_butt, hand, ROD_COLOR, ROD_HAND_WIDTH * 0.8, true)
		draw_line(hand, _mid, ROD_COLOR, ROD_HAND_WIDTH, true)
		draw_line(_mid, _tip, ROD_TIP_COLOR, ROD_TIP_WIDTH, true)
	# 鱼漂位置：平时轻微浮动；咬钩时快速上下扑腾并往下沉一截。
	var _bob := target
	if bite:
		_bob += Vector2(sin(time * 16.0) * 3.5, sin(time * 13.0) * 4.5 - 2.0)
	else:
		_bob += Vector2(0.0, sin(time * 2.0) * 1.6)
	# 线：竿梢到鱼漂，二次贝塞尔向下垂；距离越远垂得越多（下弧线）。
	var _sag := LINE_SAG_BASE + _tip.distance_to(_bob) * LINE_SAG_PER_PX
	var _ctrl := (_tip + _bob) * 0.5 + Vector2(0.0, _sag)
	var _prev := _tip
	for _i in range(1, LINE_SEGMENTS + 1):
		var _t := float(_i) / float(LINE_SEGMENTS)
		var _point := Quadratic(_tip, _ctrl, _bob, _t)
		draw_line(_prev, _point, LINE_COLOR, LINE_WIDTH, true)
		_prev = _point
	# 鱼漂：白身红顶。
	draw_circle(_bob, 4.5, FLOAT_BODY)
	draw_circle(_bob + Vector2(0.0, -2.2), 2.6, FLOAT_TOP)


# quadratic .
func Quadratic(a: Vector2, control: Vector2, b: Vector2, t: float) -> Vector2:
	var _inv := 1.0 - t
	return _inv * _inv * a + 2.0 * _inv * t * control + t * t * b
