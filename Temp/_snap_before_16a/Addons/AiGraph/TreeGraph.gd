@tool
extends GraphEdit

## 行为树画布：GraphEdit 自带连线是左右端口 + 曲线，树形结构看起来会斜着交叉。
## 这里隐藏自带连线，按树形习惯画「父节点底部 → 水平总线 → 子节点顶部」的直角折线，
## 线宽按屏幕像素固定，缩小时也不会细到看不见。

const LINE_COLOR := Color(0.80, 0.74, 0.55)
const LINE_OUTLINE := Color(0.03, 0.04, 0.06, 0.9)
const LINE_WIDTH := 2.0
const DOT_RADIUS := 3.0
## 小地图里的节点缩到 3~5px，深色底 + 深色节点几乎看不见；换成白色描边。
const MINIMAP_NODE_BORDER := Color(0.93, 0.95, 0.99, 0.95)

var moving := false
var lastZoom := 0.0
var lastScroll := Vector2.ZERO


func _ready() -> void:
	# 自带连线必须整层隐藏，单靠 connection_lines_thickness = 0 隐藏不了：
	# Godot 4.5 的线宽 = connection_lines_thickness * base_scale + 4.0（最少 4px），
	# 而我们的端口颜色是透明的，只剩描边 rim 的深色，看起来就是一堆乱黑线。
	# 隐藏后连接数据仍保留，get_connection_list 照常可用。
	var _builtInLayer := get_node_or_null("_connection_layer") as CanvasItem
	if _builtInLayer != null:
		_builtInLayer.visible = false
	connection_lines_thickness = 0.0
	scroll_offset_changed.connect(func(_offset: Vector2) -> void: queue_redraw())
	resized.connect(queue_redraw)
	begin_node_move.connect(OnBeginMove)
	end_node_move.connect(OnEndMove)
	set_process(true)
	StyleMinimap()


## 小地图节点样式：引擎只改每个节点的填充色，描边保留主题里的设置，
## 所以在内部小地图控件上覆盖一份带白边的 node 样式即可。
func StyleMinimap() -> void:
	var _minimap := MinimapControl()
	if _minimap == null:
		return
	var _box := StyleBoxFlat.new()
	_box.bg_color = Color(0.25, 0.28, 0.34, 1.0)  # 会被各节点自己的面板色覆盖
	_box.border_color = MINIMAP_NODE_BORDER
	_box.set_border_width_all(1)
	_box.set_corner_radius_all(2)
	_minimap.add_theme_stylebox_override("node", _box)


func MinimapControl() -> Control:
	# 小地图挂在内部 top_layer 下（不是 GraphEdit 的直接子节点），要递归找。
	return FindMinimap(self)


func FindMinimap(node: Node) -> Control:
	for _child in node.get_children(true):
		if _child.get_class() == "GraphEditMinimap":
			return _child as Control
		var _deeper := FindMinimap(_child)
		if _deeper != null:
			return _deeper
	return null


## 测试入口：小地图当前用的节点样式（找不到返回 null）。
func DebugMinimapNodeStyle() -> StyleBoxFlat:
	var _minimap := MinimapControl()
	if _minimap == null:
		return null
	return _minimap.get_theme_stylebox("node") as StyleBoxFlat


func OnBeginMove() -> void:
	moving = true
	queue_redraw()


func OnEndMove() -> void:
	moving = false
	queue_redraw()


func _process(_delta: float) -> void:
	if moving or not is_equal_approx(zoom, lastZoom) or scroll_offset != lastScroll:
		lastZoom = zoom
		lastScroll = scroll_offset
		queue_redraw()


func _draw() -> void:
	var _inverse := get_global_transform().affine_inverse()
	for _connection in get_connection_list():
		var _fromNode := get_node_or_null(NodePath(str(_connection.get("from_node", "")))) as Control
		var _toNode := get_node_or_null(NodePath(str(_connection.get("to_node", "")))) as Control
		if _fromNode == null or _toNode == null:
			continue
		# 折叠隐藏的节点不画连线（连接数据仍保留在 GraphEdit 里）。
		if not _fromNode.is_visible_in_tree() or not _toNode.is_visible_in_tree():
			continue
		var _fromRect := LocalRect(_fromNode, _inverse)
		var _toRect := LocalRect(_toNode, _inverse)
		var _start := Vector2(_fromRect.position.x + _fromRect.size.x * 0.5, _fromRect.end.y)
		var _end := Vector2(_toRect.position.x + _toRect.size.x * 0.5, _toRect.position.y)
		var _points := PackedVector2Array()
		var _forward := _end.y > _start.y + 10.0
		if _forward:
			var _busY := (_start.y + _end.y) * 0.5
			_points = PackedVector2Array([
				_start,
				Vector2(_start.x, _busY),
				Vector2(_end.x, _busY),
				_end,
			])
		else:
			# 手动布局下的回边：直接连，避免折线绕图。
			_points = PackedVector2Array([_start, _end])
		draw_polyline(_points, LINE_OUTLINE, LINE_WIDTH + 2.5, true)
		draw_polyline(_points, LINE_COLOR, LINE_WIDTH, true)
		draw_circle(_start, DOT_RADIUS, LINE_COLOR)
		draw_circle(_end, DOT_RADIUS, LINE_COLOR)
		if _forward:
			draw_circle(Vector2(_start.x, (_start.y + _end.y) * 0.5), DOT_RADIUS - 1.0, LINE_COLOR)


func LocalRect(control: Control, inverse: Transform2D) -> Rect2:
	var _global := control.get_global_rect()
	var _a := inverse * _global.position
	var _b := inverse * _global.end
	return Rect2(_a, _b - _a)
