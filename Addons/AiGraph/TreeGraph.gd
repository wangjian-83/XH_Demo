@tool
extends GraphEdit

## 行为树画布, GraphEdit 自带连线是左右端口加曲线, 树形结构看起来会斜着交叉.
## 这里隐藏自带连线, 按树形习惯画 "父节点底部 > 水平总线 > 子节点顶部" 的直角折线,
## 线宽按屏幕像素固定, 缩小时也不会细到看不见.

const LINE_COLOR := Color(0.80, 0.74, 0.55)
## 连接线外描边颜色, 用深色描边衬出浅色折线.
const LINE_OUTLINE := Color(0.03, 0.04, 0.06, 0.9)
## 连接线主色线宽, 按屏幕像素固定不随缩放变细.
const LINE_WIDTH := 2.0
## 连接线端点和总线中点的圆点半径.
const DOT_RADIUS := 3.0
## 小地图里的节点缩到 3 到 5px, 深色底加深色节点几乎看不见; 换成白色描边.
const MINIMAP_NODE_BORDER := Color(0.93, 0.95, 0.99, 0.95)

## 是否正在拖动节点, 拖动期间每帧重画连线.
var moving := false
## 上一帧记录的缩放值, 用于检测缩放变化并重画.
var lastZoom := 0.0
## 上一帧记录的滚动偏移, 用于检测画布平移并重画.
var lastScroll := Vector2.ZERO


## 初始化树形画布, 隐藏引擎自带连线并接上重画信号.
func _ready() -> void:
	# 自带连线必须整层隐藏, 单靠把连接线粗细设为 0 隐藏不了,
	# Godot 4.5 的线宽按连接线粗细乘基础缩放再加 4.0 (最少 4px),
	# 而我们的端口颜色是透明的, 只剩描边 rim 的深色, 看起来就是一堆乱黑线.
	# 隐藏后连接数据仍保留, get connection list 照常可用.
	var _builtInLayer := get_node_or_null("_connection_layer") as CanvasItem
	if _builtInLayer != null:
		_builtInLayer.visible = false
	connection_lines_thickness = 0.0
	# 滚动, 尺寸, 拖动以及帧刷新信号都接到重画入口, 保证连线紧跟节点位置.
	scroll_offset_changed.connect(func(_offset: Vector2) -> void: queue_redraw())
	resized.connect(queue_redraw)
	begin_node_move.connect(OnBeginMove)
	end_node_move.connect(OnEndMove)
	set_process(true)
	StyleMinimap()


## 小地图节点样式, 引擎只改每个节点的填充色, 描边保留主题里的设置,
## 所以在内部小地图控件上覆盖一份带白边的 node 样式即可.
func StyleMinimap() -> void:
	# 取内部小地图控件, 找不到时跳过样式覆盖.
	var _minimap := MinimapControl()
	if _minimap == null:
		return
	# 构造一份带浅色描边的节点样式盒, 覆盖小地图节点默认样式.
	var _box := StyleBoxFlat.new()
	_box.bg_color = Color(0.25, 0.28, 0.34, 1.0)  # 会被各节点自己的面板色覆盖
	_box.border_color = MINIMAP_NODE_BORDER
	_box.set_border_width_all(1)
	_box.set_corner_radius_all(2)
	_minimap.add_theme_stylebox_override("node", _box)


## 在自身节点树里递归查找内部小地图控件.
func MinimapControl() -> Control:
	# 小地图挂在内部顶层节点下 (不是 GraphEdit 的直接子节点), 要递归找.
	return FindMinimap(self)


## 递归遍历子节点寻找 GraphEditMinimap 控件, 找到后返回.
func FindMinimap(node: Node) -> Control:
	# 遍历包括内部子节点在内的所有子节点.
	for _child in node.get_children(true):
		if _child.get_class() == "GraphEditMinimap":
			return _child as Control
		# 当前子节点不是小地图时继续向下一层递归查找.
		var _deeper := FindMinimap(_child)
		if _deeper != null:
			return _deeper
	return null


## 测试入口, 小地图当前用的节点样式 (找不到返回 null).
func DebugMinimapNodeStyle() -> StyleBoxFlat:
	# 取小地图控件, 拿不到就返回空样式.
	var _minimap := MinimapControl()
	if _minimap == null:
		return null
	return _minimap.get_theme_stylebox("node") as StyleBoxFlat


## 节点开始拖动时标记移动状态并请求重画连线.
func OnBeginMove() -> void:
	moving = true
	queue_redraw()


## 节点结束拖动时清除移动状态并请求重画连线.
func OnEndMove() -> void:
	moving = false
	queue_redraw()


## 拖动节点, 缩放或平移变化时持续刷新树形连线.
func _process(_delta: float) -> void:
	if moving or not is_equal_approx(zoom, lastZoom) or scroll_offset != lastScroll:
		lastZoom = zoom
		lastScroll = scroll_offset
		queue_redraw()


## 自绘所有父子连接线, 父节点底部经水平总线折到子节点顶部.
func _draw() -> void:
	# 当前画布的全局变换逆矩阵, 用来把节点矩形换算到本地坐标.
	var _inverse := get_global_transform().affine_inverse()
	# 逐条读取 GraphEdit 里的连接数据绘制折线.
	for _connection in get_connection_list():
		# 连接起点对应的父节点控件.
		var _fromNode := get_node_or_null(NodePath(str(_connection.get("from_node", "")))) as Control
		# 连接终点对应的子节点控件.
		var _toNode := get_node_or_null(NodePath(str(_connection.get("to_node", "")))) as Control
		if _fromNode == null or _toNode == null:
			continue
		# 折叠隐藏的节点不画连线 (连接数据仍保留在 GraphEdit 里).
		if not _fromNode.is_visible_in_tree() or not _toNode.is_visible_in_tree():
			continue
		# 父节点矩形换算到当前画布本地坐标.
		var _fromRect := LocalRect(_fromNode, _inverse)
		# 子节点矩形换算到当前画布本地坐标.
		var _toRect := LocalRect(_toNode, _inverse)
		# 折线起点取父节点底边水平中点.
		var _start := Vector2(_fromRect.position.x + _fromRect.size.x * 0.5, _fromRect.end.y)
		# 折线终点取子节点顶边水平中点.
		var _end := Vector2(_toRect.position.x + _toRect.size.x * 0.5, _toRect.position.y)
		# 待绘制的折线点集合.
		var _points := PackedVector2Array()
		# 子节点在父节点下方足够距离时走水平总线折线, 否则当作回边.
		var _forward := _end.y > _start.y + 10.0
		if _forward:
			# 水平总线取父子节点之间的纵向中点.
			var _busY := (_start.y + _end.y) * 0.5
			_points = PackedVector2Array([
				_start,
				Vector2(_start.x, _busY),
				Vector2(_end.x, _busY),
				_end,
			])
		else:
			# 手动布局下的回边, 直接连, 避免折线绕图.
			_points = PackedVector2Array([_start, _end])
		draw_polyline(_points, LINE_OUTLINE, LINE_WIDTH + 2.5, true)
		draw_polyline(_points, LINE_COLOR, LINE_WIDTH, true)
		draw_circle(_start, DOT_RADIUS, LINE_COLOR)
		draw_circle(_end, DOT_RADIUS, LINE_COLOR)
		if _forward:
			draw_circle(Vector2(_start.x, (_start.y + _end.y) * 0.5), DOT_RADIUS - 1.0, LINE_COLOR)


## 把控件全局矩形换算到指定逆变换下的本地矩形.
func LocalRect(control: Control, inverse: Transform2D) -> Rect2:
	# 读取控件在画布上的全局矩形.
	var _global := control.get_global_rect()
	# 矩形左上角换算成本地坐标.
	var _a := inverse * _global.position
	# 矩形右下角换算成本地坐标.
	var _b := inverse * _global.end
	return Rect2(_a, _b - _a)
