extends Control

# 浮动虚拟摇杆, 不接输入, 只负责在屏幕任意位置画底座和旋钮 .
# 触摸由世界输入入口收, 再调 BeginAt/UpdatePointer/EndDrag .

# 方向变化信号 .
signal DirectionChanged(direction: Vector2)

# 摇杆盘半径像素, 拖到边缘即满方向 .
const RADIUS := 62.0
# 死区占半径比例, 不到死区回中 .
const DEADZONE := 0.2

# 旋钮 .
@onready var knob: Control = %Knob

# 是否按下激活 .
var active := false


# 接尺寸变化并先隐藏 .
func _ready() -> void:
	resized.connect(CenterKnob)
	CenterKnob()
	hide()


# 在屏幕坐标按下, 底座居中, 先不产生方向 .
func BeginAt(viewportPos: Vector2) -> void:
	# 取视口尺寸并把按下点夹在屏幕内
	var _view := get_viewport_rect().size
	# 底座中心落在按下点, 限制在视口范围
	var _center := Vector2(
		clampf(viewportPos.x, 0.0, _view.x),
		clampf(viewportPos.y, 0.0, _view.y))
	position = _center - size * 0.5
	active = true
	show()
	CenterKnob()
	DirectionChanged.emit(Vector2.ZERO)


# 拖到哪算到哪, 不到死区回中归零 .
func UpdatePointer(viewportPos: Vector2) -> void:
	if not active:
		return
	# 指针相对摇杆中心的偏移
	var _offset := viewportPos - (position + size * 0.5)
	# 偏移长度, 超过半径就拉回边缘
	var _distance := _offset.length()
	if _distance > RADIUS:
		_offset = _offset / _distance * RADIUS
	if _offset.length() < RADIUS * DEADZONE:
		CenterKnob()
		DirectionChanged.emit(Vector2.ZERO)
		return
	knob.position = size * 0.5 + _offset - knob.size * 0.5
	DirectionChanged.emit(_offset / RADIUS)


# 松手, 底座收掉, 方向归零 .
func EndDrag() -> void:
	if not active:
		return
	active = false
	CenterKnob()
	hide()
	DirectionChanged.emit(Vector2.ZERO)


# 强制复位 .
func ResetStick() -> void:
	active = false
	CenterKnob()
	hide()
	DirectionChanged.emit(Vector2.ZERO)


# 旋钮回中 .
func CenterKnob() -> void:
	if knob == null:
		return
	knob.position = (size - knob.size) * 0.5
