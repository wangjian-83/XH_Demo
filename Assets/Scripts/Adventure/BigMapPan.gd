extends Control

# 大地图可视窗,Stage 保持 2:1 整图，默认放大 1.2 倍显示 .
@export_range(1.0, 2.0, 0.05) var zoom := 1.5

# 大地图点击（未拖动）,发出目标格 .
signal CellPicked(cell: Vector2i)

# stage .
@onready var stage: Control = get_node_or_null("Stage")
# 英雄节点 .
@onready var hero: Control = get_node_or_null("Stage/BigMapHero")
# 标记节点 .
@onready var markers: Control = get_node_or_null("Stage/BigMapMarkers")

# offset .
var offset := Vector2.ZERO
# dragging .
var dragging := false
# press位置 .
var pressPos := Vector2.ZERO
# pressmoved .
var pressMoved := false
# coord标签 .
var coordLabel: Label


# 就绪 .
func _ready() -> void:
	mouse_default_cursor_shape = Control.CURSOR_DRAG
	resized.connect(LayoutStage)
	visibility_changed.connect(OnVisibilityChanged)
	mouse_exited.connect(HideCoordLabel)
	MakeCoordLabel()
	LayoutStage()
	OnVisibilityChanged()


# layoutstage .
func LayoutStage() -> void:
	if stage == null:
		return
	var _wasEmpty := stage.size.x <= 0.0
	stage.size = size
	stage.pivot_offset = size * 0.5
	stage.scale = Vector2(zoom, zoom)
	ApplyOffset()
	if _wasEmpty and size.x > 0.0 and is_visible_in_tree():
		call_deferred("CenterOnHero")


# applyoffset .
func ApplyOffset() -> void:
	if stage == null:
		return
	var _limit := size * (zoom - 1.0) * 0.5
	offset.x = clampf(offset.x, -_limit.x, _limit.x)
	offset.y = clampf(offset.y, -_limit.y, _limit.y)
	stage.position = offset


# onvisibilitychanged .
func OnVisibilityChanged() -> void:
	if not is_visible_in_tree():
		HideCoordLabel()
	elif is_visible_in_tree():
		call_deferred("CenterOnHero")


# 中心onhero .
func CenterOnHero() -> void:
	if stage == null or not is_visible_in_tree():
		return
	var _target := size * 0.5
	if hero != null and hero.size.x > 0.0:
		_target = hero.position + hero.size * 0.5
	offset = (size * 0.5 - _target) * zoom
	ApplyOffset()


# guiinput .
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var _button := event as InputEventMouseButton
		if _button.button_index == MOUSE_BUTTON_LEFT:
			if _button.pressed:
				dragging = true
				pressPos = _button.position
				pressMoved = false
			else:
				var _wasDragging := dragging
				dragging = false
				# 没拖过的左键 = 点选：发目标格给世界（自由镜头跳镜头；普通模式自动寻路）。
				if _wasDragging and not pressMoved:
					CellPicked.emit(CellAt(_button.position))
			accept_event()
	elif event is InputEventMouseMotion:
		var _motion := event as InputEventMouseMotion
		if dragging:
			offset += _motion.relative
			ApplyOffset()
			if _motion.position.distance_to(pressPos) > 4.0:
				pressMoved = true
		UpdateCoordLabel(_motion.position)
		accept_event()


# 制作coord标签 .
func MakeCoordLabel() -> void:
	coordLabel = Label.new()
	coordLabel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	coordLabel.visible = false
	coordLabel.add_theme_font_size_override("font_size", 13)
	coordLabel.add_theme_color_override("font_color", Color("ffe9b8"))
	coordLabel.add_theme_color_override("font_outline_color", Color(0.02, 0.03, 0.05, 0.95))
	coordLabel.add_theme_constant_override("outline_size", 4)
	var _sb := StyleBoxFlat.new()
	_sb.bg_color = Color(0.02, 0.03, 0.05, 0.82)
	_sb.set_corner_radius_all(4)
	_sb.content_margin_left = 7.0
	_sb.content_margin_right = 7.0
	_sb.content_margin_top = 3.0
	_sb.content_margin_bottom = 3.0
	coordLabel.add_theme_stylebox_override("normal", _sb)
	add_child(coordLabel)


# hidecoord标签 .
func HideCoordLabel() -> void:
	if coordLabel != null:
		coordLabel.visible = false


# updatecoord标签 .
func UpdateCoordLabel(pos: Vector2) -> void:
	if coordLabel == null or stage == null:
		return
	var _cell := CellAt(pos)
	if _cell.x < 0:
		HideCoordLabel()
		return
	coordLabel.text = "%d, %d" % [_cell.x + 1, _cell.y + 1]
	coordLabel.visible = true
	var _labelSize := coordLabel.get_minimum_size()
	var _p := pos + Vector2(14.0, 18.0)
	_p.x = clampf(_p.x, 4.0, maxf(size.x - _labelSize.x - 4.0, 4.0))
	_p.y = clampf(_p.y, 4.0, maxf(size.y - _labelSize.y - 4.0, 4.0))
	coordLabel.position = _p


# 格在 .
func CellAt(pos: Vector2) -> Vector2i:
	if markers == null or stage.size.x <= 0.0 or stage.size.y <= 0.0:
		return Vector2i(-1, -1)
	var _ms: Vector2i = markers.call("MapSize")
	if _ms.x <= 0 or _ms.y <= 0:
		return Vector2i(-1, -1)
	# 缩放绕 stage 中心（pivot_offset = size*0.5）：屏幕点先反解回 stage 局部，
	# 再归一化成 uv；少了 pivot 项会整体偏 (zoom-1)*size/2（约四分之一个屏）。
	var _pivot := stage.size * 0.5
	var _local := _pivot + (pos - offset - _pivot) / zoom
	var _uv := _local / stage.size
	var _span := float(_ms.x + _ms.y)
	var _a := _uv.x * _span - float(_ms.y)  # cx - cy	var _a := _uv.x * _span - float(_ms.y)  	var _a := _uv.x * _span - float(_ms.y)  
	var _b := _uv.y * _span - 1.0          # cx + cy	var _b := _uv.y * _span - 1.0          	var _b := _uv.y * _span - 1.0          
	return Vector2i(
		clampi(roundi((_a + _b) * 0.5), 0, _ms.x - 1),
		clampi(roundi((_b - _a) * 0.5), 0, _ms.y - 1))
