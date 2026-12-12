class_name QuestRewardPlane
extends Control

# 奖励道具平面: 接管滚轮与左键拖拽滚动, 发 Scrolled 增量给详情面板 .
# 格距按 pitch, 滚轮按 WheelStep, 拖拽超过阈值才算拖, 避免和点击抢事件 .

# 滚动增量信号 .
signal Scrolled(delta: float)

# 判定为拖拽的像素阈值 .
const DRAG_THRESHOLD := 8.0

# 每单位像素折算 .
var Pitch := 50.0
# 滚轮一步的增量 .
var WheelStep := 1.0

# 左键是否按下 .
var pressing := false
# 是否构成了拖拽 .
var dragging := false
# 累计位移 .
var accum := Vector2.ZERO


# 处理滚轮与拖拽 .
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var _button := event as InputEventMouseButton
		match _button.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				if _button.pressed:
					Scrolled.emit(-WheelStep)
					accept_event()
			MOUSE_BUTTON_WHEEL_DOWN:
				if _button.pressed:
					Scrolled.emit(WheelStep)
					accept_event()
			MOUSE_BUTTON_LEFT:
				if _button.pressed:
					pressing = true
					dragging = false
					accum = Vector2.ZERO
				else:
					pressing = false
				accept_event()
	elif event is InputEventMouseMotion and pressing:
		var _motion := event as InputEventMouseMotion
		accum += _motion.relative
		if not dragging and accum.length() > DRAG_THRESHOLD:
			dragging = true
		if dragging:
			Scrolled.emit(-_motion.relative.y / maxf(Pitch, 1.0))
			accept_event()
