extends Control

# 大地图可视窗,Stage 保持 2 比 1 的整图比例,默认放大 1.5 倍显示 .
@export_range(1.0, 2.0, 0.05) var zoom := 1.5

# 左键点击且没有拖动时发出目标格 .
signal CellPicked(cell: Vector2i)

# 舞台根节点,承载整张大地图的缩放和偏移 .
@onready var stage: Control = get_node_or_null("Stage")
# 英雄节点,用来把视图自动居中到英雄 .
@onready var hero: Control = get_node_or_null("Stage/BigMapHero")
# 标记层节点,负责绘制大地图上的城镇和物件标记 .
@onready var markers: Control = get_node_or_null("Stage/BigMapMarkers")

# 舞台相对可视窗的平移偏移 .
var offset := Vector2.ZERO
# 是否正在按住左键拖动 .
var dragging := false
# 左键按下时的鼠标位置 .
var pressPos := Vector2.ZERO
# 按下后是否移动超过阈值,用来区分点击和拖动 .
var pressMoved := false
# 鼠标悬停时显示格坐标的标签 .
var coordLabel: Label


# 初始化拖拽光标,信号连接,坐标标签和舞台布局 .
func _ready() -> void:
	mouse_default_cursor_shape = Control.CURSOR_DRAG
	resized.connect(LayoutStage)
	visibility_changed.connect(OnVisibilityChanged)
	mouse_exited.connect(HideCoordLabel)
	MakeCoordLabel()
	LayoutStage()
	OnVisibilityChanged()


# 让舞台尺寸和缩放跟随控件,并在首次布局时居中到英雄 .
func LayoutStage() -> void:
	if stage == null:
		return
	# 记录布局前舞台宽度是否还是零,用来判断是不是第一次布局 .
	var _wasEmpty := stage.size.x <= 0.0
	stage.size = size
	stage.pivot_offset = size * 0.5
	stage.scale = Vector2(zoom, zoom)
	ApplyOffset()
	if _wasEmpty and size.x > 0.0 and is_visible_in_tree():
		call_deferred("CenterOnHero")


# 把偏移限制在可拖动范围内并应用到舞台位置 .
func ApplyOffset() -> void:
	if stage == null:
		return
	# 缩放后允许的最大平移距离 .
	var _limit := size * (zoom - 1.0) * 0.5
	offset.x = clampf(offset.x, -_limit.x, _limit.x)
	offset.y = clampf(offset.y, -_limit.y, _limit.y)
	stage.position = offset


# 可见性变化时收起坐标标签,重新可见时再居中到英雄 .
func OnVisibilityChanged() -> void:
	if not is_visible_in_tree():
		HideCoordLabel()
	elif is_visible_in_tree():
		call_deferred("CenterOnHero")


# 把偏移调整到舞台中心对准英雄中心 .
func CenterOnHero() -> void:
	if stage == null or not is_visible_in_tree():
		return
	# 默认以控件中心为目标点,英雄有效时改用它中心 .
	var _target := size * 0.5
	if hero != null and hero.size.x > 0.0:
		_target = hero.position + hero.size * 0.5
	offset = (size * 0.5 - _target) * zoom
	ApplyOffset()


# 处理鼠标左键按下,抬起和移动,实现拖动和点选 .
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		# 当前鼠标按键事件 .
		var _button := event as InputEventMouseButton
		if _button.button_index == MOUSE_BUTTON_LEFT:
			if _button.pressed:
				dragging = true
				pressPos = _button.position
				pressMoved = false
			else:
				# 记录抬起前的拖动状态 .
				var _wasDragging := dragging
				dragging = false
				# 没拖过的左键算点选,发出目标格给世界,自由镜头跳镜头,普通模式自动寻路 .
				if _wasDragging and not pressMoved:
					CellPicked.emit(CellAt(_button.position))
			accept_event()
	elif event is InputEventMouseMotion:
		# 当前鼠标移动事件 .
		var _motion := event as InputEventMouseMotion
		if dragging:
			offset += _motion.relative
			ApplyOffset()
			if _motion.position.distance_to(pressPos) > 4.0:
				pressMoved = true
		UpdateCoordLabel(_motion.position)
		accept_event()


# 创建显示格坐标的标签及其背景样式 .
func MakeCoordLabel() -> void:
	coordLabel = Label.new()
	coordLabel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	coordLabel.visible = false
	coordLabel.add_theme_font_size_override("font_size", 13)
	coordLabel.add_theme_color_override("font_color", Color("ffe9b8"))
	coordLabel.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05, 0.95))
	coordLabel.add_theme_constant_override("outline_size", 4)
	# 坐标标签的圆角背景样式 .
	var _sb := StyleBoxFlat.new()
	_sb.bg_color = Color(0.02, 0.03, 0.05, 0.82)
	_sb.set_corner_radius_all(4)
	_sb.content_margin_left = 7.0
	_sb.content_margin_right = 7.0
	_sb.content_margin_top = 3.0
	_sb.content_margin_bottom = 3.0
	coordLabel.add_theme_stylebox_override("normal", _sb)
	add_child(coordLabel)


# 隐藏格坐标标签 .
func HideCoordLabel() -> void:
	if coordLabel != null:
		coordLabel.visible = false


# 更新格坐标标签的文字和位置 .
func UpdateCoordLabel(pos: Vector2) -> void:
	if coordLabel == null or stage == null:
		return
	# 先把鼠标位置换算成世界格坐标 .
	var _cell := CellAt(pos)
	if _cell.x < 0:
		HideCoordLabel()
		return
	coordLabel.text = "%d, %d" % [_cell.x + 1, _cell.y + 1]
	coordLabel.visible = true
	# 标签最小尺寸,用来把标签夹在控件范围内 .
	var _labelSize := coordLabel.get_minimum_size()
	# 标签默认放在鼠标右下方,再按控件边界限制 .
	var _p := pos + Vector2(14.0, 18.0)
	_p.x = clampf(_p.x, 4.0, maxf(size.x - _labelSize.x - 4.0, 4.0))
	_p.y = clampf(_p.y, 4.0, maxf(size.y - _labelSize.y - 4.0, 4.0))
	coordLabel.position = _p


# 把控件内的鼠标位置反解成世界格坐标,无法解析时返回 x 和 y 都为负一的坐标 .
func CellAt(pos: Vector2) -> Vector2i:
	if markers == null or stage.size.x <= 0.0 or stage.size.y <= 0.0:
		return Vector2i(-1, -1)
	# 从标记层取世界地图的格尺寸 .
	var _ms: Vector2i = markers.call("MapSize")
	if _ms.x <= 0 or _ms.y <= 0:
		return Vector2i(-1, -1)
	# 缩放绕 stage 中心进行,中心点取 stage 尺寸的一半,屏幕点先反解回 stage 局部坐标,
	# 再换算成 uv,少了中心偏移项时整体会偏 (zoom 减 1) 乘 size 除以 2,大约是四分之一个屏 .
	var _pivot := stage.size * 0.5
	# 屏幕点先扣掉平移,再绕中心反算回舞台局部坐标 .
	var _local := _pivot + (pos - offset - _pivot) / zoom
	# 舞台局部坐标除以舞台尺寸得到 uv .
	var _uv := _local / stage.size
	# 斜向投影的总跨度,和 CellUv 保持一致 .
	var _span := float(_ms.x + _ms.y)
	# 斜向投影里对应 cx 减 cy 的中间量 .
	var _a := _uv.x * _span - float(_ms.y)  # cx 减 cy
	# 斜向投影里对应 cx 加 cy 的中间量 .
	var _b := _uv.y * _span - 1.0          # cx 加 cy
	return Vector2i(
		clampi(roundi((_a + _b) * 0.5), 0, _ms.x - 1),
		clampi(roundi((_b - _a) * 0.5), 0, _ms.y - 1))
