extends Node2D

# 鱼窝的水面标记,一圈半透明涟漪环 + 中心点，纯 _draw 无素材 .

# 常量: ringcolor .
const RING_COLOR := Color(0.72, 0.95, 1.0, 0.55)
# 常量: ringinnercolor .
const RING_INNER_COLOR := Color(0.72, 0.95, 1.0, 0.22)
# 常量: hilitecolor .
const HILITE_COLOR := Color(1.0, 0.84, 0.45, 0.95)
# 常量: hiliteinner .
const HILITE_INNER := Color(1.0, 0.84, 0.45, 0.4)
# 常量: hilitehalo .
const HILITE_HALO := Color(1.0, 0.84, 0.45, 0.16)
# 常量: ringradius .
const RING_RADIUS := 34.0
# 常量: ringwidth .
const RING_WIDTH := 3.0
# 常量: hilitewidth .
const HILITE_WIDTH := 4.5
# 常量: dotradius .
const DOT_RADIUS := 3.5
# 常量: pulse .
const PULSE := 2.5
# 咬钩翻腾,中心白点上下点动的幅度（屏幕纵向）与频率,涟漪外扩速度与圈数 .
const BITE_BOB := 3.0
# 常量: bite起伏速度 .
const BITE_BOB_SPEED := 2.3
# 常量: biteripple速度 .
const BITE_RIPPLE_SPEED := 8.0
# 常量: biteripples .
const BITE_RIPPLES := 3
# 常量: bitewavecolor .
const BITE_WAVE_COLOR := Color(0.78, 0.96, 1.0)

# 相位 .
var phase := 0.0
# ripple .
var ripple := 0.0
# highlighted .
var highlighted := false
# bite .
var bite := false


# 设置highlighted .
func SetHighlighted(on: bool) -> void:
	if highlighted == on:
		return
	highlighted = on
	queue_redraw()


# 是否highlighted .
func IsHighlighted() -> bool:
	return highlighted


# 咬钩扑腾开关,开=急促翻腾（点动+快速外扩涟漪），关=回到普通呼吸涟漪 .
func SetBite(on: bool) -> void:
	if bite == on:
		return
	bite = on
	ripple = 0.0
	queue_redraw()


# 是否biting .
func IsBiting() -> bool:
	return bite


# process .
func _process(delta: float) -> void:
	phase = fmod(phase + delta * (9.0 if bite else 2.2), TAU)
	if bite:
		ripple = fmod(ripple + delta * BITE_RIPPLE_SPEED, TAU)
	queue_redraw()


# draw .
func _draw() -> void:
	var _radius := RING_RADIUS + sin(phase) * PULSE
	# 等距透视：x 不变、y 压一半，圆环变成贴水面的椭圆。
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.0, 0.5))
	if bite:
		# 急促翻腾：三圈错相的外扩涟漪，快速扩散、边扩边淡。
		for _i in range(BITE_RIPPLES):
			var _t := fposmod(ripple / TAU + float(_i) / float(BITE_RIPPLES), 1.0)
			var _rippleR := lerpf(DOT_RADIUS + 2.0, RING_RADIUS + 12.0, _t)
			draw_arc(Vector2.ZERO, _rippleR, 0.0, TAU, 40,
				Color(BITE_WAVE_COLOR, (1.0 - _t) * 0.8), 2.2, true)
	elif highlighted:
		draw_arc(Vector2.ZERO, _radius + 7.0, 0.0, TAU, 56, HILITE_HALO, 7.0, true)
		draw_arc(Vector2.ZERO, _radius, 0.0, TAU, 48, HILITE_COLOR, HILITE_WIDTH, true)
		draw_arc(Vector2.ZERO, _radius * 0.55, 0.0, TAU, 32, HILITE_INNER, 2.0, true)
	else:
		draw_arc(Vector2.ZERO, _radius, 0.0, TAU, 48, RING_COLOR, RING_WIDTH, true)
		draw_arc(Vector2.ZERO, _radius * 0.55, 0.0, TAU, 32, RING_INNER_COLOR, 1.5, true)
	# 中心点：咬钩时快速上下点动（屏幕纵向，不受水面压扁影响），像被鱼在下面拽。
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	var _dotBob := sin(phase * BITE_BOB_SPEED) * BITE_BOB if bite else 0.0
	if highlighted and not bite:
		draw_circle(Vector2(0.0, -_dotBob), DOT_RADIUS + 1.0, HILITE_COLOR)
	else:
		draw_circle(Vector2(0.0, -_dotBob), DOT_RADIUS + (1.5 if bite else 0.0),
			BITE_WAVE_COLOR if bite else RING_COLOR)
