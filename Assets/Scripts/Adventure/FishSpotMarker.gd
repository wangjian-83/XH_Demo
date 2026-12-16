extends Node2D

# 鱼窝的水面标记 , 由一圈半透明涟漪环和中心点组成 , 全部用绘制接口实现 .

# 普通涟漪环颜色 .
const RING_COLOR := Color(0.72, 0.95, 1.0, 0.55)
# 普通涟漪内圈颜色 .
const RING_INNER_COLOR := Color(0.72, 0.95, 1.0, 0.22)
# 高亮涟漪环颜色 .
const HILITE_COLOR := Color(1.0, 0.84, 0.45, 0.95)
# 高亮涟漪内圈颜色 .
const HILITE_INNER := Color(1.0, 0.84, 0.45, 0.4)
# 高亮外圈光晕颜色 .
const HILITE_HALO := Color(1.0, 0.84, 0.45, 0.16)
# 普通涟漪半径 .
const RING_RADIUS := 34.0
# 涟漪环线宽 .
const RING_WIDTH := 3.0
# 高亮涟漪线宽 .
const HILITE_WIDTH := 4.5
# 中心点半径 .
const DOT_RADIUS := 3.5
# 普通涟漪呼吸幅度 .
const PULSE := 2.5
# 咬钩翻腾时中心点上下点动的幅度 , 频率 , 涟漪外扩速度和圈数 .
const BITE_BOB := 3.0
# 咬钩时中心点起伏速度 .
const BITE_BOB_SPEED := 2.3
# 咬钩涟漪外扩速度 .
const BITE_RIPPLE_SPEED := 8.0
# 咬钩涟漪圈数 .
const BITE_RIPPLES := 3
# 咬钩涟漪颜色 .
const BITE_WAVE_COLOR := Color(0.78, 0.96, 1.0)

# 普通涟漪的动画相位 .
var phase := 0.0
# 咬钩涟漪的动画相位 .
var ripple := 0.0
# 是否处于鼠标高亮状态 .
var highlighted := false
# 是否处于咬钩翻腾状态 .
var bite := false


# 设置鼠标悬停高亮状态 .
func SetHighlighted(on: bool) -> void:
	if highlighted == on:
		return
	highlighted = on
	queue_redraw()


# 当前是否处于高亮状态 .
func IsHighlighted() -> bool:
	return highlighted


# 设置咬钩扑腾开关 , 开启时急促翻腾 , 关闭时恢复普通呼吸涟漪 .
func SetBite(on: bool) -> void:
	if bite == on:
		return
	bite = on
	ripple = 0.0
	queue_redraw()


# 当前是否处于咬钩扑腾状态 .
func IsBiting() -> bool:
	return bite


# 推进动画相位并请求重绘 .
func _process(delta: float) -> void:
	phase = fmod(phase + delta * (9.0 if bite else 2.2), TAU)
	if bite:
		ripple = fmod(ripple + delta * BITE_RIPPLE_SPEED, TAU)
	queue_redraw()


# 绘制涟漪环和中心点 .
func _draw() -> void:
	# 当前普通涟漪半径 .
	var _radius := RING_RADIUS + sin(phase) * PULSE
	# 等距透视 , x 不变 , y 压一半 , 圆环变成贴水面的椭圆 .
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.5))
	if bite:
		# 急促翻腾 , 三圈错相的外扩涟漪 , 快速扩散 , 边扩边淡 .
		for _i in range(BITE_RIPPLES):
			# 当前圈涟漪的相位进度 .
			var _t := fposmod(ripple / TAU + float(_i) / float(BITE_RIPPLES), 1.0)
			# 当前圈涟漪的绘制半径 .
			var _rippleR := lerpf(DOT_RADIUS + 2.0, RING_RADIUS + 12.0, _t)
			draw_arc(Vector2.ZERO, _rippleR, 0.0, TAU, 40,
				Color(BITE_WAVE_COLOR, (1.0 - _t) * 0.8), 2.2, true)
	# 高亮状态绘制三圈金色涟漪 .
	elif highlighted:
		draw_arc(Vector2.ZERO, _radius + 7.0, 0.0, TAU, 56, HILITE_HALO, 7.0, true)
		draw_arc(Vector2.ZERO, _radius, 0.0, TAU, 48, HILITE_COLOR, HILITE_WIDTH, true)
		draw_arc(Vector2.ZERO, _radius * 0.55, 0.0, TAU, 32, HILITE_INNER, 2.0, true)
	# 普通状态绘制两圈淡蓝色涟漪 .
	else:
		draw_arc(Vector2.ZERO, _radius, 0.0, TAU, 48, RING_COLOR, RING_WIDTH, true)
		draw_arc(Vector2.ZERO, _radius * 0.55, 0.0, TAU, 32, RING_INNER_COLOR, 1.5, true)
	# 中心点 , 咬钩时上下快速点动 , 不受水面压扁影响 , 像被鱼在下面拽 .
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# 中心点上下点动的偏移 .
	var _dotBob := sin(phase * BITE_BOB_SPEED) * BITE_BOB if bite else 0.0
	if highlighted and not bite:
		draw_circle(Vector2(0.0, -_dotBob), DOT_RADIUS + 1.0, HILITE_COLOR)
	else:
		draw_circle(Vector2(0.0, -_dotBob), DOT_RADIUS + (1.5 if bite else 0.0),
			BITE_WAVE_COLOR if bite else RING_COLOR)
