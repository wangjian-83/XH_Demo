extends Control

# 心法节点画布：手摆坐标绘制连线与方块节点，整体水平居中，每列留出分叉间距。
# 节点状态由面板注入的进度计算：已修炼(金) / 可修炼(绿) / 锁定(灰)，右下角显示层数。
# 节点树数据（含真实效果字段）来自 HeartMethodDefine.TREES。

signal NodePicked(index: int)
signal NodePressed(index: int)
signal NodeReleased

const HEART_DEFINE := preload("res://Assets/Scripts/Data/HeartMethodDefine.gd")

const C_GOLD := ConstDefine.COLOR_GOLD
const C_JADE := ConstDefine.COLOR_GREEN
const C_MUTED := ConstDefine.COLOR_MUTED
const C_PANEL2 := ConstDefine.COLOR_PANEL_2
const C_BORDER := ConstDefine.COLOR_BORDER

# 方块边长、行距、最大列距、顶底留白 .
const NODE_SIZE := 56.0
const ROW_GAP := 112.0
const COL_GAP := 150.0
const PAD_TOP := 40.0
const PAD_BOTTOM := 40.0
# 点击与拖动的分界距离 .
const CLICK_SLOP := 8.0
# 节点默认可激活层数，节点上写 max 可单独覆盖 .
const NODE_MAX_LEVEL := 3

# 每套心法的节点树（共享定义） .
const HEART_TREES := HEART_DEFINE.TREES

# 当前这套心法的节点与边 .
var nodes: Array = []
var edges: Array = []
# 已修炼层数：节点下标 -> 层数 .
var levels: Dictionary = {}
# 当前选中节点下标，-1 表示未选 .
var selected := -1

# 按下位置，用来区分点击与拖动 .
var pressPos := Vector2.ZERO
var pressValid := false
var pressMoved := false


func _ready() -> void:
	# 点击自己处理，拖动放行给外层滚动视口 .
	mouse_filter = Control.MOUSE_FILTER_PASS


# 注入要画的心法节点，按内容算高 .
func SetTree(def: Dictionary, levelMap: Dictionary) -> void:
	nodes = def.get("nodes", [])
	edges = def.get("edges", [])
	levels = levelMap
	var _maxRow := 0
	for _n in nodes:
		_maxRow = maxi(_maxRow, int((_n as Dictionary).get("r", 0)))
	custom_minimum_size = Vector2(0, PAD_TOP + _maxRow * ROW_GAP + NODE_SIZE + PAD_BOTTOM)
	queue_redraw()


# 刷新层数与选中状态 .
func SetLevels(levelMap: Dictionary) -> void:
	levels = levelMap
	queue_redraw()


# 选中某个节点 .
func SetSelected(index: int) -> void:
	selected = index
	queue_redraw()


# 行中心 y .
func RowY(r: int) -> float:
	return PAD_TOP + r * ROW_GAP + NODE_SIZE * 0.5


# 列中心 x：整体居中，窄屏时收列距 .
func ColX(c: int) -> float:
	var _gap := minf(COL_GAP, maxf(96.0, (size.x - NODE_SIZE - 24.0) / 4.0))
	return size.x * 0.5 + (c - 2) * _gap


# 节点中心点 .
func NodeCenter(index: int) -> Vector2:
	var _n: Dictionary = nodes[index]
	return Vector2(ColX(int(_n.get("c", 0))), RowY(int(_n.get("r", 0))))


# 是否根节点（第 0 层默认开启，不用修炼） .
func IsBase(index: int) -> bool:
	return int((nodes[index] as Dictionary).get("r", 0)) <= 0


# 节点当前层数：根节点恒为 1（默认开启） .
func LevelOf(index: int) -> int:
	if IsBase(index):
		return 1
	return int(levels.get(str(index), 0))


# 节点可激活层数上限：根节点 1 层 .
func MaxLevelOf(index: int) -> int:
	if IsBase(index):
		return 1
	return maxi(1, int((nodes[index] as Dictionary).get("max", NODE_MAX_LEVEL)))


# 该节点是否已练满（根节点恒满，不可修炼） .
func IsFull(index: int) -> bool:
	return LevelOf(index) >= MaxLevelOf(index)


# 该节点是否可修炼：未练满，且按连线有已开启的父节点 .
func IsTrainable(index: int) -> bool:
	if IsFull(index):
		return false
	return IsUnlocked(index)


# 开启资格按连线判：根层随意；其余层要求至少有一个有线连到它的上层节点已开启 .
func IsUnlocked(index: int) -> bool:
	var _row := int((nodes[index] as Dictionary).get("r", 0))
	if _row <= 0:
		return true
	for _e in edges:
		var _pair: Array = _e
		var _from := int(_pair[0])
		var _to := int(_pair[1])
		if _to == index and LevelOf(_from) > 0:
			return true
	return false


# 命中测试：返回点到的节点下标，没点到返回 -1 .
func HitTest(pos: Vector2) -> int:
	for _i in range(nodes.size()):
		var _rect := Rect2(NodeCenter(_i) - Vector2(NODE_SIZE, NODE_SIZE) * 0.5, Vector2(NODE_SIZE, NODE_SIZE))
		if _rect.has_point(pos):
			return _i
	return -1


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var _button := event as InputEventMouseButton
		if _button.button_index != MOUSE_BUTTON_LEFT:
			return
		if _button.pressed:
			pressPos = _button.position
			var _hit := HitTest(_button.position)
			pressValid = _hit >= 0
			pressMoved = false
			if pressValid:
				NodePressed.emit(_hit)
			return
		var _wasValid := pressValid and not pressMoved
		pressValid = false
		NodeReleased.emit()
		if _wasValid:
			var _index := HitTest(_button.position)
			if _index >= 0 and _index == HitTest(pressPos):
				NodePicked.emit(_index)
		return
	if event is InputEventMouseMotion and pressValid:
		if (_event_position(event) - pressPos).length() > CLICK_SLOP:
			pressMoved = true
			NodeReleased.emit()


func _event_position(event: InputEvent) -> Vector2:
	var _motion := event as InputEventMouseMotion
	return _motion.position if _motion != null else Vector2.ZERO


func _draw() -> void:
	for _e in edges:
		var _a := int((_e as Array)[0])
		var _b := int((_e as Array)[1])
		var _from := NodeCenter(_a) + Vector2(0, NODE_SIZE * 0.5)
		var _to := NodeCenter(_b) + Vector2(0, -NODE_SIZE * 0.5)
		var _color := C_GOLD if LevelOf(_a) > 0 else C_BORDER
		draw_line(_from, _to, _color, 2.0, true)
	for _i in range(nodes.size()):
		DrawNode(_i)


# 画一个方块节点 .
func DrawNode(index: int) -> void:
	var _n: Dictionary = nodes[index]
	var _center := NodeCenter(index)
	var _rect := Rect2(_center - Vector2(NODE_SIZE, NODE_SIZE) * 0.5, Vector2(NODE_SIZE, NODE_SIZE))
	var _level := LevelOf(index)
	var _bg := C_PANEL2
	var _border := C_BORDER
	var _tc := C_MUTED
	if _level > 0:
		_bg = Color(C_GOLD.r, C_GOLD.g, C_GOLD.b, 0.22)
		_border = C_GOLD
		_tc = C_GOLD
	elif IsUnlocked(index):
		_bg = Color(C_JADE.r, C_JADE.g, C_JADE.b, 0.10)
		_border = C_JADE
		_tc = C_JADE
	draw_rect(_rect, _bg, true)
	draw_rect(_rect, _border, false, 2.0)
	if index == selected:
		draw_rect(_rect.grow(3.0), C_GOLD, false, 2.0)
	var _font := get_theme_font("font", "Label")
	if _font == null:
		_font = ThemeDB.fallback_font
	var _title := str(_n.get("t", ""))
	var _tsize := 12
	var _tw := _font.get_string_size(_title, HORIZONTAL_ALIGNMENT_LEFT, -1, _tsize).x
	draw_string(_font, Vector2(_center.x - _tw * 0.5, _center.y - 1), _title,
			HORIZONTAL_ALIGNMENT_LEFT, -1, _tsize, _tc)
	var _sub := str(_n.get("s", ""))
	var _ssize := 10
	var _sw := _font.get_string_size(_sub, HORIZONTAL_ALIGNMENT_LEFT, -1, _ssize).x
	draw_string(_font, Vector2(_center.x - _sw * 0.5, _center.y + 17), _sub,
			HORIZONTAL_ALIGNMENT_LEFT, -1, _ssize, C_MUTED)
	if _level > 0 and not IsBase(index):
		var _badge := "%d/%d" % [_level, MaxLevelOf(index)]
		var _bsize := 10
		var _bw := _font.get_string_size(_badge, HORIZONTAL_ALIGNMENT_LEFT, -1, _bsize).x
		draw_string(_font, Vector2(_rect.end.x - _bw - 3, _rect.end.y - 3), _badge,
				HORIZONTAL_ALIGNMENT_LEFT, -1, _bsize, C_GOLD if IsFull(index) else _tc)
