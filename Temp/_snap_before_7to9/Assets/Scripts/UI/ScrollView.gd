extends Control

# 手摆滚动视口：裁剪内容 + 滚轮/按住拖动 + 右侧滚动条 .
# 内容节点由外部按绝对坐标摆放，不套任何布局容器 .

# 拖动判定阈值 .
const DEADZONE := 8.0
# 滚轮一格滚动量 .
const WHEEL_STEP := 64.0
# 滚动条宽度与内边距 .
const BAR_W := 8.0
const BAR_PAD := 4.0

# 内容宿主 .
var content: Control = null
# 当前纵向偏移 .
var offsetY := 0.0

# 是否按住 .
var dragging := false
# 是否已越过阈值 .
var moved := false
# 按下点 .
var startMouse := Vector2.ZERO
# 按下时的偏移 .
var startOffset := 0.0
# 滚动条 .
var bar: Panel = null


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	content = Control.new()
	content.name = "Content"
	content.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(content)
	bar = Panel.new()
	bar.name = "Bar"
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var _style := StyleBoxFlat.new()
	_style.bg_color = Color(0.27, 0.31, 0.39)
	_style.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("panel", _style)
	add_child(bar)
	resized.connect(OnResized)


# 内容宿主，外部往里加节点 .
func GetContent() -> Control:
	return content


# 设置内容高度，宽度跟随视口 .
func SetContentHeight(height: float) -> void:
	if content == null:
		return
	content.size = Vector2(size.x, maxf(height, size.y))
	ClampOffset()


# 可滚动距离 .
func MaxOffset() -> float:
	return maxf(0.0, content.size.y - size.y)


# 夹住偏移并同步内容位置与滚动条 .
func ClampOffset() -> void:
	offsetY = clampf(offsetY, 0.0, MaxOffset())
	content.position = Vector2(0.0, -offsetY)
	UpdateBar()


# 视口尺寸变化时内容宽度跟随 .
func OnResized() -> void:
	if content == null:
		return
	content.size.x = size.x
	ClampOffset()


# 刷新滚动条位置与长度 .
func UpdateBar() -> void:
	if bar == null:
		return
	var _max := MaxOffset()
	bar.visible = _max > 0.0
	if not bar.visible:
		return
	var _track := size.y - BAR_PAD * 2.0
	var _barH := maxf(_track * size.y / content.size.y, 32.0)
	var _t := offsetY / _max
	bar.position = Vector2(size.x - BAR_W - BAR_PAD, BAR_PAD + (_track - _barH) * _t)
	bar.size = Vector2(BAR_W, _barH)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var _button := event as InputEventMouseButton
		if _button.pressed and _button.button_index == MOUSE_BUTTON_WHEEL_UP:
			offsetY -= WHEEL_STEP
			ClampOffset()
			accept_event()
		elif _button.pressed and _button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			offsetY += WHEEL_STEP
			ClampOffset()
			accept_event()
		elif _button.button_index == MOUSE_BUTTON_LEFT:
			if _button.pressed:
				dragging = true
				moved = false
				startMouse = _button.global_position
				startOffset = offsetY
			else:
				dragging = false
	elif event is InputEventMouseMotion and dragging:
		var _motion := event as InputEventMouseMotion
		var _dy := _motion.global_position.y - startMouse.y
		if not moved and absf(_dy) < DEADZONE:
			return
		moved = true
		offsetY = startOffset - _dy
		ClampOffset()
		accept_event()
