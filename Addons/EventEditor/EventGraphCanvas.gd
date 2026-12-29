@tool
extends GraphEdit

# 端口圆点顶层绘制层: 节点会把自身画在画布自绘之上, 自定义锚点的圆点需要单独一层盖在节点上
class PortDotLayer:
	extends Control
	# 外层事件图画布
	var canvas: Node = null

	func _draw() -> void:
		if canvas != null and is_instance_valid(canvas):
			canvas.call("DrawPortDots", self)

## 事件图画布. GraphEdit 自带连线是左右端口间的曲线, 节点一多就绕成一团.
## 这里隐藏自带连线层, 按直角折线画线: 输出口向右引出, 经竖直干线与水平通道折入目标输入口并画箭头.
## 每条连线的每一段都可以点选并拖拽改道, 手工走向存在图数据的 EditorRoutes 里.
## 线宽按屏幕像素固定, 缩小时也不会细到看不见.

signal RouteEdited(edgeKey: String, points: Array)
signal AnchorEdited(edgeKey: String, anchors: Dictionary)

const STORE_SCRIPT := preload("res://Addons/EventEditor/EventGraphStore.gd")

# 连线主色, 与行为树画布同一套暖色
const LINE_COLOR := Color(0.80, 0.74, 0.55)
# 选中连线的主色
const LINE_SELECTED := Color(1.0, 0.92, 0.66)
# 连线外描边色
const LINE_OUTLINE := Color(0.03, 0.04, 0.06, 0.9)
# 连线主色线宽
const LINE_WIDTH := 2.0
# 选中连线主色线宽
const LINE_WIDTH_SELECTED := 3.0
# 外描边比主色多出的宽度
const OUTLINE_EXTRA := 2.5
# 目标输入口前箭头长度
const ARROW_LENGTH := 8.0
# 目标输入口前箭头半宽
const ARROW_HALF_WIDTH := 4.0
# 箭头尖与输入口圆点的间隔, 让箭头不被圆点盖住
const PORT_DOT_OFFSET := 5.0
# 源节点右侧竖直干线默认外扩距离
const STUB := 16.0
# 水平绕行通道离节点默认留出的空隙
const LANE_GAP := 14.0
# 贴边通道的最小空隙
const RECT_PAD := 2.0
# 贴边通道的额外代价, 有宽松通道时优先用宽松的
const TIGHT_PENALTY := 30.0
# 拐入目标输入口前横线的最小长度, 要放得下箭头
const MIN_ENTRY := 14.0
# 不同输出口的干线最小间距, 空隙不够就共用一条干线
const MIN_LANE_SPACING := 12.0
# 穿过已有连线的惩罚, 有空闲通道时优先绕开
const CROSS_PENALTY := 160.0
# 进入输入口前可选的接入竖线退让距离
const APPROACH_OFFSETS := [14.0, 16.0, 20.0]
# 起始引出横线的最小长度
const EXIT_MIN := 4.0
# 输出口圆点的避让半径, 点在端口上时让 GraphEdit 自己拖新连线
const PORT_SKIP_OUTPUT := 9.0
# 输入口圆点的避让半径, 点在圆点上时让 GraphEdit 自己处理
const PORT_SKIP_INPUT := 5.0
# 点击连线的命中容差, 按屏幕像素计
const HIT_TOLERANCE := 9.0
# 点击端点手柄的命中容差, 按屏幕像素计
const ENDPOINT_HIT_TOLERANCE := 7.0
# 点击折点手柄的命中容差, 按屏幕像素计
const VERTEX_HIT_TOLERANCE := 7.0
# 输出口圆点颜色, 与事件编辑器面板一致
const OUTPUT_DOT_COLOR := Color(1.0, 0.75, 0.4)
# 输入口圆点颜色, 与事件编辑器面板一致
const INPUT_DOT_COLOR := Color(0.55, 0.8, 1.0)
# 端口圆点半径(图坐标)
const PORT_DOT_RADIUS := 4.8

# 按住 Alt 精调时临时关闭节点拖动网格吸附; 记录原开关值用于恢复
var altSnapActive := false
var altSnapSaved := true
# 上一帧的画布内容签名, 用来发现节点移动与连线变化
var lastSignature := ""
# 上一帧记录的缩放值
var lastZoom := 0.0
# 上一帧记录的滚动偏移
var lastScroll := Vector2.ZERO

# 手工调整过的连线走向: 连线键到中间折点坐标数组
var edgeRoutes: Dictionary = {}
# 手工调整过的连线端点锚点: 连线键到 {"from"/"to": {"side": 边, "t": 0..1}}
var edgeAnchors: Dictionary = {}
# 当前选中的连线键
var selectedEdgeKey := ""
# 自定义锚点圆点的顶层绘制层与缓存
var portDotLayer: Control = null
var portDotCache: Array = []
# 没有连线的端口缓存, 鼠标悬停时临时显示圆点以便拉新连线
var hiddenPortCache: Array = []
# 鼠标当前图坐标与悬停的无线端口键
var hoverPointGraph := Vector2(INF, INF)
var hoverPortKey := ""
# 最近一次绘制缓存的连线几何, 供点击命中与拖拽使用
var wireCache: Array = []
# 最近一次绘制缓存的可见节点矩形
var nodeRectsCache: Dictionary = {}
# 最近一次绘制缓存的输出口位置
var outputPortsCache: Array = []
# 最近一次绘制缓存的输入口位置
var inputPortsCache: Array = []

# 本次拖拽是否按在已经选中的连线上, 松开未拖动时用来轮换重叠连线
var draggingClickSelected := false
# 正在拖拽的连线键, 空串表示没有在拖拽
var draggingKey := ""
# 正在拖拽的连线源与目标节点名字及端口序号
var draggingFromName := ""
var draggingFromPort := 0
var draggingToName := ""
var draggingToPort := 0
# 正在拖拽的线段下标
var draggingSegment := 0
# 正在拖拽的连线两端固定端口位置
var draggingStart := Vector2.ZERO
var draggingEnd := Vector2.ZERO
# 拖拽按下时的图坐标
var draggingPress := Vector2.ZERO
# 拖拽开始时的折线点快照
var draggingOrigin: Array = []
# 拖拽过程中的折线点
var draggingPoints: Array = []
# 本次拖拽是否真的发生了位移
var draggingMoved := false
# 正在拖拽的内部折点下标, -1 表示按线段拖
var draggingVertex := -1
# 折点拖拽开始时的中间折点列表
var draggingWaypointsOrigin: Array = []
# 正在拖拽的端点名: 空串不拖端点, "from"/"to" 拖对应端点
var draggingAnchorEnd := ""
# 正在拖拽的端点所属节点名字
var draggingAnchorNode := ""
# 当前拖拽连线的起点法线与终点进入方向, 折点预览用
var draggingExitNormal := Vector2(1, 0)
var draggingEntryDir := Vector2(1, 0)
# 当前拖拽连线两端是否手工锚点
var draggingFromCustom := false
var draggingToCustom := false
# 是否整线拖动(不按修饰键拖线体)
var draggingWhole := false
# 整线拖动开始时的锚点快照
var draggingOriginAnchors: Dictionary = {}
# 整线拖动是否改了端点锚点
var draggingWholeAnchorsDirty := false


# 隐藏引擎自带连线层并接上重画信号
func _ready() -> void:
	# 自带连线整层隐藏, 单靠把线宽设 0 藏不掉;
	# 隐藏后连接数据仍由 GraphEdit 维护, get_connection_list 与拖拽预览照常可用.
	var _builtInLayer := get_node_or_null("_connection_layer") as CanvasItem
	if _builtInLayer != null:
		_builtInLayer.visible = false
	connection_lines_thickness = 0.0
	scroll_offset_changed.connect(func(_offset: Vector2) -> void: queue_redraw())
	resized.connect(queue_redraw)
	mouse_exited.connect(_OnMouseExited)
	# 顶层圆点层盖在节点节点纸上, 不拦截鼠标
	var _layer := PortDotLayer.new()
	_layer.name = "WirePortDotLayer"
	_layer.canvas = self
	_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layer.z_index = 100
	add_child(_layer)
	portDotLayer = _layer
	set_process(true)


# 由面板设置当前图的手工连线走向
func SetEdgeRoutes(routes: Dictionary) -> void:
	edgeRoutes = routes.duplicate(true)
	selectedEdgeKey = ""
	wireCache.clear()
	_ClearDragState()
	queue_redraw()


# 由面板设置当前图的手工端点锚点
func SetEdgeAnchors(anchors: Dictionary) -> void:
	edgeAnchors = anchors.duplicate(true)
	queue_redraw()


# 节点拖动, 缩放, 平移以及连线增删时重画连线
func _process(_delta: float) -> void:
	# 当前画布内容签名
	var _signature := Signature()
	if _signature != lastSignature or not is_equal_approx(zoom, lastZoom) or scroll_offset != lastScroll:
		lastSignature = _signature
		lastZoom = zoom
		lastScroll = scroll_offset
		queue_redraw()


# 汇总图节点位置尺寸与连线表, 任一项变化都会改变签名
func Signature() -> String:
	# 签名片段列表
	var _parts: PackedStringArray = []
	for _child in get_children():
		if not (_child is GraphNode):
			continue
		# 当前图节点
		var _node := _child as GraphNode
		_parts.append("%s@%d,%d:%d,%d" % [
			str(_node.name), int(round(_node.position.x)), int(round(_node.position.y)),
			int(round(_node.size.x)), int(round(_node.size.y)),
		])
	for _rawConn in get_connection_list():
		# 当前连线字典
		var _conn: Dictionary = _rawConn
		_parts.append("%s.%d>%s.%d" % [
			str(_conn.get("from_node", "")), int(_conn.get("from_port", 0)),
			str(_conn.get("to_node", "")), int(_conn.get("to_port", 0)),
		])
	return "\n".join(_parts)


# 鼠标移出画布时清掉无线端口的悬停临时圆点
func _OnMouseExited() -> void:
	hoverPointGraph = Vector2(INF, INF)
	if not hoverPortKey.is_empty():
		hoverPortKey = ""
		queue_redraw()


# 按住 Alt 时关闭节点拖动网格吸附, 松开后恢复原值
func _SyncAltSnap(active: bool) -> void:
	if active == altSnapActive:
		return
	if active:
		altSnapSaved = snapping_enabled
		altSnapActive = true
		snapping_enabled = false
	else:
		snapping_enabled = altSnapSaved
		altSnapActive = false


# 鼠标事件入口: 点中连线段或箭头时接管拖拽改道, 其余交给 GraphEdit
func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventKey:
		# 跟踪 Alt 按下与松开, 供节点拖动关闭网格吸附
		var _key := event as InputEventKey
		if _key.keycode == KEY_ALT or _key.physical_keycode == KEY_ALT:
			_SyncAltSnap(_key.pressed)
		return
	if event is InputEventMouseButton:
		# 当前鼠标按键事件
		var _button := event as InputEventMouseButton
		if _button.button_index != MOUSE_BUTTON_LEFT:
			return
		# 同步 Alt 状态, 让节点拖动与连线拖动都用同一套精调口径
		_SyncAltSnap(_button.alt_pressed or Input.is_key_pressed(KEY_ALT))
		# 事件位置换算到画布本地坐标
		var _localPos := _LocalMouse(_button)
		if _button.pressed:
			if not get_rect().has_point(_localPos):
				return
			# 记录修饰键: Ctrl 分段拖线段, Alt 精调线段
			_OnMousePress(LocalToGraph(_localPos), _button.ctrl_pressed or Input.is_key_pressed(KEY_CTRL), _button.alt_pressed or Input.is_key_pressed(KEY_ALT))
		else:
			_OnMouseRelease(LocalToGraph(_localPos))
	elif event is InputEventMouseMotion:
		# 当前鼠标移动事件
		var _motion := event as InputEventMouseMotion
		# 同步 Alt 状态, 节点拖动时立即切换吸附
		_SyncAltSnap(_motion.alt_pressed or Input.is_key_pressed(KEY_ALT))
		# 事件位置换算到画布本地坐标
		var _localPos := _LocalMouse(_motion)
		if not draggingKey.is_empty():
			# 按住 Alt 时精调, 不吸附网格
			_OnMouseDrag(LocalToGraph(_localPos), _motion.alt_pressed or Input.is_key_pressed(KEY_ALT))
			get_viewport().set_input_as_handled()
		elif _motion.button_mask == 0 and get_rect().has_point(_localPos):
			_UpdateHover(LocalToGraph(_localPos))


# 把鼠标事件换算成画布本地坐标
func _LocalMouse(event: InputEventMouse) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * event.position


# 鼠标按下: 端点或折点手柄优先; 直接拖线体调整当前线段, Alt 精调当前线段
func _OnMousePress(pos: Vector2, _ctrlPressed: bool = false, _altPressed: bool = false) -> void:
	# 已选连线端点手柄优先: 拖动端点围绕所属节点边框滑动
	if not selectedEdgeKey.is_empty():
		var _endHit := PickSelectedEndpoint(pos)
		if not _endHit.is_empty():
			_BeginEndpointDrag(_endHit, pos)
			return
		# 已选连线的折点手柄
		var _selectedVertex := PickVertex(pos, selectedEdgeKey)
		if not _selectedVertex.is_empty() and str(((_selectedVertex.get("wire", {}) as Dictionary)).get("key", "")) == selectedEdgeKey:
			_BeginVertexDrag(_selectedVertex, pos)
			return
	# 点在节点或端口上时优先让 GraphEdit 处理节点拖动与端口连线
	if _BlockedByNodeOrPort(pos):
		_SelectEdge("")
		return
	# 命中最近的一段连线; 点的位置也压在已选中的线上时优先继续拖它
	var _hits := PickWireHits(pos)
	if _hits.is_empty():
		_SelectEdge("")
		return
	# 本次按下选中的候选
	var _pick: Dictionary = _hits[0]
	if not selectedEdgeKey.is_empty():
		for _i in range(_hits.size()):
			# 当前候选连线键
			var _hitKey := str((((_hits[_i] as Dictionary).get("wire", {}) as Dictionary).get("key", "")))
			if _hitKey == selectedEdgeKey and float((_hits[_i] as Dictionary).get("distance", 0.0)) <= float(_pick.get("distance", 0.0)) + 1.5:
				_pick = _hits[_i]
				break
	# 命中的连线缓存
	var _wire: Dictionary = _pick.get("wire", {})
	draggingClickSelected = str(_wire.get("key", "")) == selectedEdgeKey
	_SetupWireDrag(_wire, pos)
	draggingSegment = int(_pick.get("segment", 0))
	# 直接拖线体只调整当前线段; 整线平移不再抢占线段调整
	draggingWhole = false
	selectedEdgeKey = draggingKey
	queue_redraw()
	get_viewport().set_input_as_handled()


# 设置一次连线拖拽的公共状态
func _SetupWireDrag(wire: Dictionary, pos: Vector2) -> void:
	draggingKey = str(wire.get("key", ""))
	draggingFromName = str(wire.get("fromName", ""))
	draggingFromPort = int(wire.get("fromPort", 0))
	draggingToName = str(wire.get("toName", ""))
	draggingToPort = int(wire.get("toPort", 0))
	draggingStart = wire.get("start", Vector2.ZERO)
	draggingEnd = wire.get("end", Vector2.ZERO)
	draggingPress = pos
	draggingOrigin = _PointsToArray(wire.get("points", PackedVector2Array()))
	draggingPoints = draggingOrigin.duplicate()
	draggingMoved = false
	draggingSegment = -1
	draggingVertex = -1
	draggingWaypointsOrigin = []
	draggingAnchorEnd = ""
	draggingAnchorNode = ""
	draggingExitNormal = wire.get("exitNormal", Vector2(1, 0))
	draggingEntryDir = wire.get("entryDir", Vector2(1, 0))
	draggingFromCustom = bool(wire.get("fromCustom", false))
	draggingToCustom = bool(wire.get("toCustom", false))
	draggingWhole = false
	draggingOriginAnchors = {}
	draggingWholeAnchorsDirty = false


# 开始拖动连线端点手柄
func _BeginEndpointDrag(hit: Dictionary, pos: Vector2) -> void:
	# 命中端点所在连线
	var _wire: Dictionary = hit.get("wire", {})
	_SetupWireDrag(_wire, pos)
	draggingAnchorEnd = str(hit.get("end", "from"))
	draggingAnchorNode = draggingFromName if draggingAnchorEnd == "from" else draggingToName
	selectedEdgeKey = draggingKey
	queue_redraw()
	get_viewport().set_input_as_handled()


# 开始拖动连线内部折点, 折点可在画布任意位置
func _BeginVertexDrag(hit: Dictionary, pos: Vector2) -> void:
	# 命中折点所在连线
	var _wire: Dictionary = hit.get("wire", {})
	var _index := int(hit.get("index", -1))
	_SetupWireDrag(_wire, pos)
	# 内部折点下标减掉起点
	draggingVertex = _index - 1
	# 提取内部折点列表
	var _pts: PackedVector2Array = _wire.get("points", PackedVector2Array())
	draggingWaypointsOrigin = []
	for _i in range(1, _pts.size() - 1):
		draggingWaypointsOrigin.append(_pts[_i])
	selectedEdgeKey = draggingKey
	queue_redraw()
	get_viewport().set_input_as_handled()


# 拖动中的鼠标移动: 端点沿节点边框滑动 / 折点任意位置 / 线段改道, fine 为真时按住 Alt 精调
func _OnMouseDrag(pos: Vector2, fine: bool = false) -> void:
	if draggingKey.is_empty():
		return
	if not draggingAnchorEnd.is_empty():
		_DragEndpoint(pos, fine)
		return
	# 相对按下点的总位移
	var _delta := pos - draggingPress
	if draggingVertex >= 0:
		if not draggingMoved and _delta.length() < 1.0:
			return
		# 折点按网格吸附, Alt 时 1 像素精调
		var _step := _SnapStep(fine)
		var _originPoint: Vector2 = draggingWaypointsOrigin[draggingVertex]
		var _moved := Vector2(snapped(_originPoint.x + _delta.x, _step), snapped(_originPoint.y + _delta.y, _step))
		var _waypoints: Array = draggingWaypointsOrigin.duplicate()
		_waypoints[draggingVertex] = _moved
		# 线自动补直角拐弯并保持首尾从节点法线方向进出
		var _preview := BuildManualRoute(draggingStart, draggingEnd, _waypoints, draggingExitNormal, draggingEntryDir, draggingFromCustom, draggingToCustom)
		draggingPoints = _PointsToArray(_preview)
		draggingMoved = true
		queue_redraw()
		return
	if draggingWhole:
		if not draggingMoved and _delta.length() < 1.0:
			return
		_DragWhole(pos, fine)
		return
	if not draggingMoved and _delta.length() < 1.0:
		return
	draggingMoved = true
	draggingPoints = DragSegment(draggingOrigin, draggingSegment, _delta, draggingStart, draggingEnd, fine)
	queue_redraw()


# 拖动端点: 投影到所属节点边框并吸附, 直接带动相邻线段一起变形
func _DragEndpoint(pos: Vector2, fine: bool) -> void:
	# 端点所属节点矩形(图坐标)
	var _rect: Rect2 = nodeRectsCache.get(draggingAnchorNode, Rect2())
	if _rect.size.x <= 0.0 or _rect.size.y <= 0.0:
		return
	var _projected := ProjectAnchor(_rect, pos, fine)
	# 当前连线的锚点表
	var _key := draggingKey
	var _rawEnds: Variant = edgeAnchors.get(_key, {})
	var _ends: Dictionary = (_rawEnds as Dictionary).duplicate(true) if _rawEnds is Dictionary else {}
	# 新锚点数据
	var _newSpec := {"side": str(_projected.get("side", "right")), "t": float(_projected.get("t", 0.5))}
	# 与旧锚点比较, 有变化才算拖动
	var _oldSpec: Variant = _ends.get(draggingAnchorEnd, null)
	var _changed := true
	if _oldSpec is Dictionary and str((_oldSpec as Dictionary).get("side", "")) == str(_newSpec["side"]) \
			and absf(float((_oldSpec as Dictionary).get("t", -1.0)) - float(_newSpec["t"])) <= 0.00005:
		_changed = false
	if not _changed:
		return
	draggingMoved = true
	_ends[draggingAnchorEnd] = _newSpec
	edgeAnchors[_key] = _ends
	# 新锚点解析后的位置与法线
	var _resolved := AnchorFromSpec(_rect, _newSpec)
	var _dragPoint: Vector2 = _resolved.get("point", _projected.get("point", Vector2.ZERO))
	var _dragNormal: Vector2 = _resolved.get("normal", _projected.get("normal", Vector2(1, 0)))
	# 两端法线与自定义状态
	var _fromCustom := _ends.get("from", null) is Dictionary
	var _toCustom := _ends.get("to", null) is Dictionary
	var _exitNormal := draggingExitNormal
	var _entryDir := draggingEntryDir
	if draggingAnchorEnd == "from":
		_exitNormal = _dragNormal
	else:
		_entryDir = -_dragNormal
	# 按原折线直接重排相邻线段, 不引入额外拆段
	var _base := _PointsToArray(draggingOrigin)
	var _edited := EditEndpointPath(_base, draggingAnchorEnd == "from", _dragPoint, _exitNormal, _entryDir, _fromCustom, _toCustom)
	if _edited.size() < 2:
		return
	draggingStart = _edited[0]
	draggingEnd = _edited[_edited.size() - 1]
	draggingExitNormal = _exitNormal
	draggingEntryDir = _entryDir
	draggingFromCustom = _fromCustom
	draggingToCustom = _toCustom
	draggingPoints = _edited
	queue_redraw()


# 按拖拽端点后的新位置重排折线: 相邻线段随之滑动, 换边时才补必要拐弯
func EditEndpointPath(base: Array, atStart: bool, newPoint: Vector2, exitNormal: Vector2, entryDir: Vector2, fromCustom: bool, toCustom: bool) -> Array:
	# 只有直线段时交给直角补拐
	if base.size() < 3:
		var _start: Vector2 = newPoint if atStart else (base[0] as Vector2)
		var _end: Vector2 = (base[base.size() - 1] as Vector2) if atStart else newPoint
		var _fallback := BuildManualRoute(_start, _end, [], exitNormal, entryDir, fromCustom, toCustom)
		return _PointsToArray(_fallback)
	# 起点切线方向与主轴
	var _tangent := exitNormal if atStart else entryDir
	var _newHorizontal := absf(_tangent.x) >= absf(_tangent.y)
	if atStart:
		# 旧首段与首拐点
		var _oldStart: Vector2 = base[0]
		var _firstBend: Vector2 = base[1]
		var _oldHorizontal := absf(_firstBend.y - _oldStart.y) <= absf(_firstBend.x - _oldStart.x)
		if _oldHorizontal == _newHorizontal:
			# 同轴换边: 首拐点跟着端点坐标平移, 后面整段一起动
			var _moved := Vector2(_firstBend.x, newPoint.y) if _newHorizontal else Vector2(newPoint.x, _firstBend.y)
			if (_moved - newPoint).dot(_tangent) > 0.5:
				var _result: Array = [newPoint, _moved]
				for _i in range(2, base.size()):
					_result.append(base[_i])
				return CleanPath(_result)
			# 端点越过首拐点, 去掉旧首拐点重新补拐
			var _waypoints: Array = []
			for _i in range(2, base.size() - 1):
				_waypoints.append(base[_i])
			return _PointsToArray(BuildManualRoute(newPoint, base[base.size() - 1], _waypoints, exitNormal, entryDir, true, toCustom))
		# 换轴: 沿新法线先出短桩再汇入原首段
		var _exitPoint := newPoint + _tangent * STUB
		var _movedBend := Vector2(_exitPoint.x, _firstBend.y) if _newHorizontal else Vector2(_firstBend.x, _exitPoint.y)
		var _result2: Array = [newPoint, _exitPoint, _movedBend]
		for _i in range(2, base.size()):
			_result2.append(base[_i])
		return CleanPath(_result2)
	# 终点: 旧末段与末拐点
	var _lastIndex := base.size() - 1
	var _oldEnd: Vector2 = base[_lastIndex]
	var _lastBend: Vector2 = base[_lastIndex - 1]
	var _oldEndHorizontal := absf(_oldEnd.y - _lastBend.y) <= absf(_oldEnd.x - _lastBend.x)
	if _oldEndHorizontal == _newHorizontal:
		# 同轴换边: 末拐点跟着端点坐标平移, 末段整体跟随端点
		var _movedEnd := Vector2(_lastBend.x, newPoint.y) if _newHorizontal else Vector2(newPoint.x, _lastBend.y)
		if (newPoint - _movedEnd).dot(_tangent) > 0.5:
			var _result3: Array = []
			for _i in range(0, _lastIndex - 1):
				_result3.append(base[_i])
			_result3.append(_movedEnd)
			_result3.append(newPoint)
			return CleanPath(_result3)
		# 端点越过末拐点, 去掉旧末拐点重新补拐
		var _waypoints2: Array = []
		for _i in range(1, _lastIndex - 1):
			_waypoints2.append(base[_i])
		return _PointsToArray(BuildManualRoute(base[0], newPoint, _waypoints2, exitNormal, entryDir, fromCustom, true))
	# 换轴: 沿新入口反方向先留短桩再汇入原末段
	var _entryPoint := newPoint - _tangent * STUB
	var _movedEndBend := Vector2(_lastBend.x, _entryPoint.y) if not _newHorizontal else Vector2(_entryPoint.x, _lastBend.y)
	var _result4: Array = []
	for _i in range(0, _lastIndex - 1):
		_result4.append(base[_i])
	_result4.append(_movedEndBend)
	_result4.append(_entryPoint)
	_result4.append(newPoint)
	return CleanPath(_result4)


# 拖动整条线: 内部折点整体平移, 两端沿原所在节点边框滑动, 保持一条干净折线
func _DragWhole(pos: Vector2, fine: bool) -> void:
	# 起点与终点节点矩形(图坐标)
	var _fromRect: Rect2 = nodeRectsCache.get(draggingFromName, Rect2())
	var _toRect: Rect2 = nodeRectsCache.get(draggingToName, Rect2())
	if _fromRect.size.x <= 0.0 or _fromRect.size.y <= 0.0 or _toRect.size.x <= 0.0 or _toRect.size.y <= 0.0:
		return
	var _step := _SnapStep(fine)
	var _rawDelta := pos - draggingPress
	var _snapDelta := Vector2(snapped(_rawDelta.x, _step), snapped(_rawDelta.y, _step))
	if draggingOrigin.size() < 2:
		return
	var _origStart: Vector2 = draggingOrigin[0]
	var _origEnd: Vector2 = draggingOrigin[draggingOrigin.size() - 1]
	var _origFromSpec: Variant = draggingOriginAnchors.get("from", null)
	var _origToSpec: Variant = draggingOriginAnchors.get("to", null)
	# 两端保持原所在边, 只沿该边滑动
	var _fromProj := ProjectOntoEdge(_fromRect, AnchorSide(_fromRect, _origStart, _origFromSpec), _origStart + _snapDelta)
	var _toProj := ProjectOntoEdge(_toRect, AnchorSide(_toRect, _origEnd, _origToSpec), _origEnd + _snapDelta)
	# 起点锚点与离开方向
	var _fromSpec: Variant = _origFromSpec
	var _newStart := _origStart
	var _newExitNormal := Vector2(1, 0)
	var _fromCustom := _origFromSpec is Dictionary
	if _origFromSpec is Dictionary:
		_newStart = _fromProj.get("point", _origStart)
		_newExitNormal = _fromProj.get("normal", Vector2(1, 0))
		_fromSpec = {"side": str(_fromProj.get("side", "right")), "t": float(_fromProj.get("t", 0.5))}
	else:
		var _pFrom: Vector2 = _fromProj.get("point", _origStart)
		var _nFrom: Vector2 = _fromProj.get("normal", Vector2(1, 0))
		if _pFrom.distance_to(_origStart) > 0.01 or _nFrom.distance_to(Vector2(1, 0)) > 0.01:
			_fromCustom = true
			_newStart = _pFrom
			_newExitNormal = _nFrom
			_fromSpec = {"side": str(_fromProj.get("side", "right")), "t": float(_fromProj.get("t", 0.5))}
	# 终点锚点与进入方向
	var _toSpec: Variant = _origToSpec
	var _newEnd := _origEnd
	var _newEntryDir := Vector2(1, 0)
	var _toCustom := _origToSpec is Dictionary
	if _origToSpec is Dictionary:
		_newEnd = _toProj.get("point", _origEnd)
		_newEntryDir = -(_toProj.get("normal", Vector2(-1, 0)) as Vector2)
		_toSpec = {"side": str(_toProj.get("side", "left")), "t": float(_toProj.get("t", 0.5))}
	else:
		var _pTo: Vector2 = _toProj.get("point", _origEnd)
		var _nTo: Vector2 = _toProj.get("normal", Vector2(-1, 0))
		if _pTo.distance_to(_origEnd) > 0.01 or _nTo.distance_to(Vector2(-1, 0)) > 0.01:
			_toCustom = true
			_newEnd = _pTo
			_newEntryDir = -_nTo
			_toSpec = {"side": str(_toProj.get("side", "left")), "t": float(_toProj.get("t", 0.5))}
	# 写入锚点表供顶层圆点层立即跟随
	var _newEnds: Dictionary = {}
	if _fromCustom and _fromSpec is Dictionary:
		_newEnds["from"] = _fromSpec
	if _toCustom and _toSpec is Dictionary:
		_newEnds["to"] = _toSpec
	if _newEnds.is_empty():
		edgeAnchors.erase(draggingKey)
	else:
		edgeAnchors[draggingKey] = _newEnds
	# 所有内部折点整体平移
	var _interior: Array = []
	for _i in range(1, draggingOrigin.size() - 1):
		var _pt: Vector2 = draggingOrigin[_i]
		_interior.append(_pt + _snapDelta)
	# 生成干净的预览折线
	var _preview := BuildManualRoute(_newStart, _newEnd, _interior, _newExitNormal, _newEntryDir, _fromCustom, _toCustom)
	var _clean := CleanPath(_PointsToArray(_preview))
	if _clean.size() >= 2:
		_clean[0] = _newStart
		_clean[_clean.size() - 1] = _newEnd
	draggingStart = _newStart
	draggingEnd = _newEnd
	draggingExitNormal = _newExitNormal
	draggingEntryDir = _newEntryDir
	draggingFromCustom = _fromCustom
	draggingToCustom = _toCustom
	draggingPoints = _clean
	draggingWholeAnchorsDirty = not _SameAnchors(_newEnds, draggingOriginAnchors)
	draggingMoved = not _SamePath(draggingPoints, draggingOrigin) or draggingWholeAnchorsDirty
	queue_redraw()


# 判断两份端点锚点表是否一致
func _SameAnchors(a: Dictionary, b: Dictionary) -> bool:
	for _endName in ["from", "to"]:
		var _sa: Variant = a.get(_endName, null)
		var _sb: Variant = b.get(_endName, null)
		if (_sa is Dictionary) != (_sb is Dictionary):
			return false
		if _sa is Dictionary:
			if str((_sa as Dictionary).get("side", "")) != str((_sb as Dictionary).get("side", "")):
				return false
			if absf(float((_sa as Dictionary).get("t", 0.0)) - float((_sb as Dictionary).get("t", 0.0))) > 0.0005:
				return false
	return true


# 鼠标松开: 端点提交锚点 / 折点与线段提交走向
func _OnMouseRelease(_pos: Vector2) -> void:
	if draggingKey.is_empty():
		return
	if not draggingAnchorEnd.is_empty():
		if draggingMoved:
			# 先提交重排后的走向, 保证松手后与拖拽预览完全一致
			var _endClean := CleanPath(draggingPoints)
			if _endClean.size() >= 2:
				_endClean[0] = draggingStart
				_endClean[_endClean.size() - 1] = draggingEnd
				draggingPoints = _endClean
				_CommitDragRoute()
			# 当前连线的手工锚点副本
			var _rawEnds: Variant = edgeAnchors.get(draggingKey, {})
			var _ends: Dictionary = (_rawEnds as Dictionary).duplicate(true) if _rawEnds is Dictionary else {}
			AnchorEdited.emit(draggingKey, _ends)
		_ClearDragState()
		queue_redraw()
		get_viewport().set_input_as_handled()
		return
	if draggingMoved:
		# 清理后的折线
		var _clean := CleanPath(draggingPoints)
		if _clean.size() >= 2:
			_clean[0] = draggingStart
			_clean[_clean.size() - 1] = draggingEnd
			# 几何没有变化时不冻结成手工走向
			if not _SamePath(_clean, draggingOrigin):
				draggingPoints = _clean
				_CommitDragRoute()
		# 整线拖动改了端点锚点时一并提交
		if draggingWhole and draggingWholeAnchorsDirty:
			var _rawEnds: Variant = edgeAnchors.get(draggingKey, {})
			var _ends: Dictionary = (_rawEnds as Dictionary).duplicate(true) if _rawEnds is Dictionary else {}
			AnchorEdited.emit(draggingKey, _ends)
	elif draggingClickSelected and draggingVertex < 0 and not draggingKey.is_empty() and draggingPress.distance_to(_pos) < 1.0:
		# 点在已选中的连线上没拖动: 若该处有多条重叠连线则轮换到下一条
		var _hits := PickWireHits(draggingPress)
		if _hits.size() > 1:
			for _i in range(_hits.size()):
				# 当前候选连线键
				var _hitKey := str((((_hits[_i] as Dictionary).get("wire", {}) as Dictionary).get("key", "")))
				if _hitKey == draggingKey:
					var _nextHit: Dictionary = _hits[(_i + 1) % _hits.size()]
					selectedEdgeKey = str(((_nextHit.get("wire", {}) as Dictionary)).get("key", ""))
					break
	# 清空拖拽状态并重画
	_ClearDragState()
	queue_redraw()
	get_viewport().set_input_as_handled()


# 计算吸附步长: 默认网格吸附, Alt 精调时 1 像素
func _SnapStep(fine: bool) -> float:
	if fine:
		return 1.0
	if snapping_enabled and snapping_distance > 0:
		return float(snapping_distance)
	return 1.0


# 把鼠标位置投影到节点矩形边框上, 并沿所在边吸附
func ProjectAnchor(rect: Rect2, point: Vector2, fine: bool) -> Dictionary:
	return _ProjectAnchorWithStep(rect, point, _SnapStep(fine))


# 把点投影到节点矩形边框上, 不吸附(整线拖动时保持点连续滑动)
func ProjectAnchorRaw(rect: Rect2, point: Vector2) -> Dictionary:
	return _ProjectAnchorWithStep(rect, point, 0.0)


# 取端点当前所在边, 优先沿用已保存锚点的边
func AnchorSide(rect: Rect2, point: Vector2, spec: Variant) -> String:
	if spec is Dictionary:
		return str((spec as Dictionary).get("side", "right"))
	# 点到四条边的距离
	var _dTop := absf(point.y - rect.position.y)
	var _dBottom := absf(point.y - rect.end.y)
	var _dLeft := absf(point.x - rect.position.x)
	var _dRight := absf(point.x - rect.end.x)
	var _best := _dRight
	var _side := "right"
	if _dLeft < _best:
		_best = _dLeft
		_side = "left"
	if _dTop < _best:
		_best = _dTop
		_side = "top"
	if _dBottom < _best:
		_side = "bottom"
	return _side


# 把点投影到节点矩形的指定边并限制在边范围内
func ProjectOntoEdge(rect: Rect2, side: String, point: Vector2) -> Dictionary:
	var _left := rect.position.x
	var _right := rect.end.x
	var _top := rect.position.y
	var _bottom := rect.end.y
	var _width := maxf(_right - _left, 0.001)
	var _height := maxf(_bottom - _top, 0.001)
	match side:
		"top":
			var _x := clampf(point.x, _left, _right)
			return {"side": "top", "point": Vector2(_x, _top), "t": clampf((_x - _left) / _width, 0.0, 1.0), "normal": Vector2(0, -1)}
		"bottom":
			var _x := clampf(point.x, _left, _right)
			return {"side": "bottom", "point": Vector2(_x, _bottom), "t": clampf((_x - _left) / _width, 0.0, 1.0), "normal": Vector2(0, 1)}
		"left":
			var _y := clampf(point.y, _top, _bottom)
			return {"side": "left", "point": Vector2(_left, _y), "t": clampf((_y - _top) / _height, 0.0, 1.0), "normal": Vector2(-1, 0)}
		_:
			var _y := clampf(point.y, _top, _bottom)
			return {"side": "right", "point": Vector2(_right, _y), "t": clampf((_y - _top) / _height, 0.0, 1.0), "normal": Vector2(1, 0)}


# 按指定吸附步长把点投影到节点矩形四边, 返回边名, 比例 t, 坐标与朝向
func _ProjectAnchorWithStep(rect: Rect2, point: Vector2, step: float) -> Dictionary:
	var _left := rect.position.x
	var _right := rect.end.x
	var _top := rect.position.y
	var _bottom := rect.end.y
	var _width := maxf(_right - _left, 0.001)
	var _height := maxf(_bottom - _top, 0.001)
	# 四边上的投影坐标(步长大于 0 时沿边吸附)
	var _tx := clampf(point.x, _left, _right)
	var _ly := clampf(point.y, _top, _bottom)
	if step > 0.0:
		_tx = clampf(snapped(_tx, step), _left, _right)
		_ly = clampf(snapped(_ly, step), _top, _bottom)
	# 四条边的候选投影
	var _candidates: Array = [
		{"side": "top", "point": Vector2(_tx, _top), "t": clampf((_tx - _left) / _width, 0.0, 1.0), "normal": Vector2(0, -1)},
		{"side": "bottom", "point": Vector2(_tx, _bottom), "t": clampf((_tx - _left) / _width, 0.0, 1.0), "normal": Vector2(0, 1)},
		{"side": "left", "point": Vector2(_left, _ly), "t": clampf((_ly - _top) / _height, 0.0, 1.0), "normal": Vector2(-1, 0)},
		{"side": "right", "point": Vector2(_right, _ly), "t": clampf((_ly - _top) / _height, 0.0, 1.0), "normal": Vector2(1, 0)},
	]
	# 最近的边框投影
	var _best: Dictionary = _candidates[0]
	var _bestDist := INF
	for _rawCandidate in _candidates:
		var _candidate: Dictionary = _rawCandidate
		var _distance := point.distance_to((_candidate.get("point", Vector2.ZERO) as Vector2))
		if _distance < _bestDist - 0.001:
			_bestDist = _distance
			_best = _candidate
	return _best


# 按节点矩形与边偏移算出锚点坐标及朝外的法线
func AnchorFromSpec(rect: Rect2, spec: Dictionary) -> Dictionary:
	var _side := str(spec.get("side", "right")).strip_edges().to_lower()
	var _t := clampf(float(spec.get("t", 0.5)), 0.0, 1.0)
	match _side:
		"top":
			return {"point": Vector2(rect.position.x + rect.size.x * _t, rect.position.y), "normal": Vector2(0, -1)}
		"bottom":
			return {"point": Vector2(rect.position.x + rect.size.x * _t, rect.end.y), "normal": Vector2(0, 1)}
		"left":
			return {"point": Vector2(rect.position.x, rect.position.y + rect.size.y * _t), "normal": Vector2(-1, 0)}
		_:
			return {"point": Vector2(rect.end.x, rect.position.y + rect.size.y * _t), "normal": Vector2(1, 0)}


# 找已选连线上的端点手柄
func PickSelectedEndpoint(pos: Vector2) -> Dictionary:
	# 已选连线的绘制缓存
	var _wire := _WireByKey(selectedEdgeKey)
	if _wire.is_empty():
		return {}
	var _tolerance := ENDPOINT_HIT_TOLERANCE / maxf(zoom, 0.1)
	var _start: Vector2 = _wire.get("start", Vector2.ZERO)
	var _end: Vector2 = _wire.get("end", Vector2.ZERO)
	var _dStart := pos.distance_to(_start)
	var _dEnd := pos.distance_to(_end)
	if minf(_dStart, _dEnd) > _tolerance:
		return {}
	return {"wire": _wire, "end": "from" if _dStart <= _dEnd else "to"}


# 按连线键取绘制缓存
func _WireByKey(key: String) -> Dictionary:
	for _rawWire in wireCache:
		# 当前连线缓存
		var _wire: Dictionary = _rawWire
		if str(_wire.get("key", "")) == key:
			return _wire
	return {}


# 找容差内最近的内部折点, preferKey 命中的连线可稍微优先
func PickVertex(pos: Vector2, preferKey: String = "") -> Dictionary:
	var _tolerance := VERTEX_HIT_TOLERANCE / maxf(zoom, 0.1)
	# 容差内每条连线的最近折点
	var _hits: Array = []
	var _order := 0
	for _rawWire in wireCache:
		var _wire: Dictionary = _rawWire
		var _points: PackedVector2Array = _wire.get("points", PackedVector2Array())
		var _bestIndex := -1
		var _bestDistance := INF
		for _i in range(1, _points.size() - 1):
			var _distance := pos.distance_to(_points[_i])
			if _distance <= _tolerance and _distance < _bestDistance:
				_bestDistance = _distance
				_bestIndex = _i
		if _bestIndex >= 0:
			_hits.append({"wire": _wire, "index": _bestIndex, "distance": _bestDistance, "order": _order})
		_order += 1
	if _hits.is_empty():
		return {}
	_hits.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var _da := float(a.get("distance", 0.0))
		var _db := float(b.get("distance", 0.0))
		if not is_equal_approx(_da, _db):
			return _da < _db
		return int(a.get("order", 0)) < int(b.get("order", 0)))
	if not preferKey.is_empty():
		for _rawHit in _hits:
			var _hit: Dictionary = _rawHit
			if str(((_hit.get("wire", {}) as Dictionary)).get("key", "")) == preferKey \
					and float(_hit.get("distance", 0.0)) <= float((_hits[0] as Dictionary).get("distance", 0.0)) + 2.0:
				return _hit
	return _hits[0]


# 判断两条折线的点列是否基本一致
func _SamePath(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for _i in range(a.size()):
		# 同位置点
		var _pa: Vector2 = a[_i]
		var _pb: Vector2 = b[_i]
		if _pa.distance_to(_pb) > 0.6:
			return false
	return true


# 把当前拖拽折线的中间点写进手工走向并广播, 拖拽点本身就是图坐标
func _CommitDragRoute() -> void:
	# 中间折点坐标列表
	var _interior: Array = []
	for _i in range(1, draggingPoints.size() - 1):
		# 当前中间折点
		var _point: Vector2 = draggingPoints[_i]
		_interior.append([int(round(_point.x)), int(round(_point.y))])
	# 更新本地走向表供立即重画
	if _interior.is_empty():
		edgeRoutes.erase(draggingKey)
	else:
		edgeRoutes[draggingKey] = _interior.duplicate(true)
	RouteEdited.emit(draggingKey, _interior)


# 清空拖拽状态, 选中态保留
func _ClearDragState() -> void:
	draggingKey = ""
	draggingFromName = ""
	draggingFromPort = 0
	draggingToName = ""
	draggingToPort = 0
	draggingSegment = 0
	draggingStart = Vector2.ZERO
	draggingEnd = Vector2.ZERO
	draggingPress = Vector2.ZERO
	draggingOrigin = []
	draggingPoints = []
	draggingMoved = false
	draggingClickSelected = false
	draggingVertex = -1
	draggingWaypointsOrigin = []
	draggingAnchorEnd = ""
	draggingAnchorNode = ""
	draggingExitNormal = Vector2(1, 0)
	draggingEntryDir = Vector2(1, 0)
	draggingFromCustom = false
	draggingToCustom = false
	draggingWhole = false
	draggingOriginAnchors = {}
	draggingWholeAnchorsDirty = false


# 切换选中的连线, 空串为取消选中
func _SelectEdge(key: String) -> void:
	if selectedEdgeKey == key:
		return
	selectedEdgeKey = key
	queue_redraw()


# 鼠标悬停在已选连线的端点/折点手柄或连线上时给手型提示
func _UpdateHover(pos: Vector2) -> void:
	# 更新无线端口悬停临时圆点
	hoverPointGraph = pos
	var _hoverTol := 12.0 / maxf(zoom, 0.1)
	var _foundPort := ""
	for _rawHidden in hiddenPortCache:
		var _hidden: Dictionary = _rawHidden
		if pos.distance_to((_hidden.get("pos", Vector2.ZERO) as Vector2)) <= _hoverTol:
			_foundPort = str(_hidden.get("key", ""))
			break
	if _foundPort != hoverPortKey:
		hoverPortKey = _foundPort
		queue_redraw()
	if not selectedEdgeKey.is_empty():
		if not PickSelectedEndpoint(pos).is_empty():
			mouse_default_cursor_shape = Control.CURSOR_MOVE
			return
		var _selectedVertex := PickVertex(pos, selectedEdgeKey)
		if not _selectedVertex.is_empty() and str(((_selectedVertex.get("wire", {}) as Dictionary)).get("key", "")) == selectedEdgeKey:
			mouse_default_cursor_shape = Control.CURSOR_MOVE
			return
	if _BlockedByNodeOrPort(pos):
		mouse_default_cursor_shape = Control.CURSOR_ARROW
		return
	var _hit := PickWire(pos)
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if not _hit.is_empty() else Control.CURSOR_ARROW


# 判断点是否落在节点矩形或端口圆点附近, 这些位置交给 GraphEdit 处理
func _BlockedByNodeOrPort(pos: Vector2) -> bool:
	# 当前缩放, 防止除以零
	var _safeZoom := maxf(zoom, 0.1)
	for _rawName in nodeRectsCache.keys():
		# 可见节点矩形
		var _rect: Rect2 = nodeRectsCache[_rawName]
		if _rect.grow(1.0 / _safeZoom).has_point(pos):
			return true
	for _rawPos in outputPortsCache:
		# 输出口位置
		var _outPos: Vector2 = _rawPos
		if _outPos.distance_to(pos) <= PORT_SKIP_OUTPUT / _safeZoom:
			return true
	for _rawPos in inputPortsCache:
		# 输入口位置
		var _inPos: Vector2 = _rawPos
		if _inPos.distance_to(pos) <= PORT_SKIP_INPUT / _safeZoom:
			return true
	return false


# 找离鼠标最近的一段连线
func PickWire(pos: Vector2) -> Dictionary:
	var _hits := PickWireHits(pos)
	return {} if _hits.is_empty() else (_hits[0] as Dictionary)


# 按当前绘制缓存找容差内的全部连线, 每条连线只留最近的一段并按距离排序
func PickWireHits(pos: Vector2) -> Array:
	# 按屏幕像素换算命中容差
	var _tolerance := HIT_TOLERANCE / maxf(zoom, 0.1)
	# 容差内的命中候选, 每条连线只留最近一段
	var _hits: Array = []
	# 连线在缓存里的顺序, 同距时稳定排序
	var _order := 0
	for _rawWire in wireCache:
		# 当前连线绘制信息
		var _wire: Dictionary = _rawWire
		# 当前连线顺序号
		var _wireOrder := _order
		_order += 1
		var _points: PackedVector2Array = _wire.get("points", PackedVector2Array())
		# 本连线最近的一段
		var _bestSegment := -1
		var _bestDistance := INF
		for _i in range(_points.size() - 1):
			# 点到线段的距离
			var _distance := _PointSegmentDistance(pos, _points[_i], _points[_i + 1])
			if _distance <= _tolerance and _distance < _bestDistance:
				_bestDistance = _distance
				_bestSegment = _i
		if _bestSegment >= 0:
			_hits.append({"wire": _wire, "segment": _bestSegment, "distance": _bestDistance, "order": _wireOrder})
	if _hits.is_empty():
		return _hits
	# 距离近的排前面, 同距离按连线顺序
	_hits.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var _da := float(a.get("distance", 0.0))
		var _db := float(b.get("distance", 0.0))
		if not is_equal_approx(_da, _db):
			return _da < _db
		return int(a.get("order", 0)) < int(b.get("order", 0)))
	return _hits


# 计算点到线段的距离
func _PointSegmentDistance(point: Vector2, segA: Vector2, segB: Vector2) -> float:
	# 线段长度平方
	var _lengthSquared := segA.distance_squared_to(segB)
	if _lengthSquared <= 0.0001:
		return point.distance_to(segA)
	# 投影比例
	var _t := clampf((point - segA).dot(segB - segA) / _lengthSquared, 0.0, 1.0)
	return point.distance_to(segA.lerp(segB, _t))


# 自绘全部连线与选中手柄
func _draw() -> void:
	# 当前画布的全局变换逆矩阵, 用来把节点与端口换算到本地坐标
	var _inverse := get_global_transform().affine_inverse()
	# 可见图节点名字到控件与图坐标矩形的映射
	var _nodes: Dictionary = {}
	var _rects: Dictionary = {}
	nodeRectsCache = {}
	outputPortsCache = []
	inputPortsCache = []
	for _child in get_children():
		if not (_child is GraphNode):
			continue
		# 当前图节点
		var _node := _child as GraphNode
		if not _node.is_visible_in_tree():
			continue
		# 节点名字文本
		var _nodeName := str(_node.name)
		_nodes[_nodeName] = _node
		# 节点在图坐标系的矩形
		var _rect := GraphRect(LocalRect(_node, _inverse))
		_rects[_nodeName] = _rect
		nodeRectsCache[_nodeName] = _rect
		for _port in range(_node.get_output_port_count()):
			outputPortsCache.append(GraphPort(_node, _node.get_output_port_position(_port), _inverse))
		for _port in range(_node.get_input_port_count()):
			inputPortsCache.append(GraphPort(_node, _node.get_input_port_position(_port), _inverse))
	wireCache = []
	portDotCache = []
	hiddenPortCache = []
	if _nodes.is_empty():
		if is_instance_valid(portDotLayer):
			portDotLayer.queue_redraw()
		return
	# 源节点到它最靠左的右侧目标节点左沿的距离, 用来决定竖直干线位置
	var _sourceMinLeft: Dictionary = {}
	# 源节点名字到右沿位置的映射
	var _sourceRight: Dictionary = {}
	# 每条待绘制连线的两端端口与节点矩形
	var _edges: Array = []
	for _rawConn in get_connection_list():
		# 当前连线字典
		var _conn: Dictionary = _rawConn
		var _fromName := str(_conn.get("from_node", ""))
		var _toName := str(_conn.get("to_node", ""))
		if not _nodes.has(_fromName) or not _nodes.has(_toName):
			continue
		# 源节点控件与输出口序号
		var _fromNode := _nodes[_fromName] as GraphNode
		var _fromPort := int(_conn.get("from_port", 0))
		if _fromPort < 0 or _fromPort >= _fromNode.get_output_port_count():
			continue
		# 目标节点控件与输入口序号
		var _toNode := _nodes[_toName] as GraphNode
		var _toPort := int(_conn.get("to_port", 0))
		if _toPort < 0 or _toPort >= _toNode.get_input_port_count():
			continue
		# 输出口与输入口在图坐标系里的默认位置
		var _portStart := GraphPort(_fromNode, _fromNode.get_output_port_position(_fromPort), _inverse)
		var _portEnd := GraphPort(_toNode, _toNode.get_input_port_position(_toPort), _inverse)
		var _fromRect: Rect2 = _rects[_fromName]
		var _toRect: Rect2 = _rects[_toName]
		_sourceRight[_fromName] = _fromRect.end.x
		if _toRect.position.x > _fromRect.end.x:
			_sourceMinLeft[_fromName] = minf(float(_sourceMinLeft.get(_fromName, INF)), _toRect.position.x)
		# 连线稳定键, 与数据里的 EditorRoutes / EditorAnchors 对应
		var _edgeKey := STORE_SCRIPT.EdgeRouteKey(
			str(_fromNode.get_meta("evKind", "")), str(_fromNode.get_meta("evId", "")), _fromPort,
			str(_toNode.get_meta("evKind", "")), str(_toNode.get_meta("evId", "")), _toPort)
		# 当前连线的端点锚点配置
		var _rawEnds: Variant = edgeAnchors.get(_edgeKey, {})
		var _ends: Dictionary = _rawEnds if _rawEnds is Dictionary else {}
		# 起点锚点: 默认取输出口, 拖过则按节点边框边偏移计算
		var _fromCustom := _ends.get("from", null) is Dictionary
		var _start := _portStart
		var _exitNormal := Vector2(1, 0)
		if _fromCustom:
			var _fromResolved := AnchorFromSpec(_fromRect, _ends["from"])
			_start = _fromResolved.get("point", _portStart)
			_exitNormal = _fromResolved.get("normal", Vector2(1, 0))
		# 终点锚点: 默认取输入口, 进入方向默认向右
		var _toCustom := _ends.get("to", null) is Dictionary
		var _end := _portEnd
		var _entryDir := Vector2(1, 0)
		if _toCustom:
			var _toResolved := AnchorFromSpec(_toRect, _ends["to"])
			_end = _toResolved.get("point", _portEnd)
			_entryDir = -(_toResolved.get("normal", Vector2(-1, 0)) as Vector2)
		_edges.append({
			"key": _edgeKey,
			"fromName": _fromName,
			"fromPort": _fromPort,
			"fromRect": _fromRect,
			"toName": _toName,
			"toPort": _toPort,
			"toRect": _toRect,
			"start": _start,
			"end": _end,
			"portStart": _portStart,
			"portEnd": _portEnd,
			"exitNormal": _exitNormal,
			"entryDir": _entryDir,
			"fromCustom": _fromCustom,
			"toCustom": _toCustom,
		})
	# 源节点各输出口到右侧竖直干线位置的映射
	var _trunkByPort: Dictionary = {}
	BuildTrunkMap(_edges, _sourceRight, _sourceMinLeft, _trunkByPort)
	# 已用的水平总线通道, 防止不同来源的线并到同一高度
	var _usedBuses: Array = []
	# 已画的全部自动连线线段, 后续自动走线尽量不穿过它们
	var _usedWires: Array = []
	# 自动走线基准: 总是按自动规则把所有连线算一遍, 手工改道不影响其它线的自动布局
	var _autoPoints: Dictionary = {}
	for _rawEdge in _edges:
		# 当前连线信息
		var _edge: Dictionary = _rawEdge
		var _key := str(_edge.get("key", ""))
		var _fromName := str(_edge.get("fromName", ""))
		var _fromPort := int(_edge.get("fromPort", 0))
		var _toName := str(_edge.get("toName", ""))
		var _start: Vector2 = _edge.get("start")
		var _end: Vector2 = _edge.get("end")
		var _fromCustom := bool(_edge.get("fromCustom", false))
		var _toCustom := bool(_edge.get("toCustom", false))
		# 本连线的自动走线点
		var _auto := PackedVector2Array()
		if _fromCustom or _toCustom:
			# 端点拖到节点其它边时按节点法线方向自动进出, 不再套用左右端口走线
			_auto = BuildManualRoute(_start, _end, [], _edge.get("exitNormal", Vector2(1, 0)), _edge.get("entryDir", Vector2(1, 0)), _fromCustom, _toCustom)
		else:
			# 当前输出口的干线位置
			var _trunkX := float(_trunkByPort.get("%s#%d" % [_fromName, _fromPort], float((_edge.get("fromRect") as Rect2).end.x) + STUB))
			_auto = RouteConnection(_start, _end, _trunkX, _fromName, _fromPort, _toName, _rects, _usedBuses, _usedWires)
		_autoPoints[_key] = _auto
		RecordWireSegments(_usedWires, _auto)
	# 本次要绘制的连线记录
	var _draws: Array = []
	# 逐条取最终折线: 拖拽预览优先, 其次手工走向, 最后自动走向
	for _rawEdge in _edges:
		# 当前连线信息
		var _edge: Dictionary = _rawEdge
		var _key := str(_edge.get("key", ""))
		var _fromName := str(_edge.get("fromName", ""))
		var _fromPort := int(_edge.get("fromPort", 0))
		var _toName := str(_edge.get("toName", ""))
		var _toPort := int(_edge.get("toPort", 0))
		var _start: Vector2 = _edge.get("start")
		var _end: Vector2 = _edge.get("end")
		# 本连线的最终折线点(图坐标)
		var _points := PackedVector2Array()
		if not draggingKey.is_empty() and _key == draggingKey and draggingMoved:
			_points = _ArrayToPoints(draggingPoints)
		elif edgeRoutes.has(_key):
			# 手工走向直接存图坐标, 进出方向按端点锚点所在边决定
			_points = BuildManualRoute(_start, _end, edgeRoutes[_key], _edge.get("exitNormal", Vector2(1, 0)), _edge.get("entryDir", Vector2(1, 0)), bool(_edge.get("fromCustom", false)), bool(_edge.get("toCustom", false)))
		elif _autoPoints.has(_key):
			_points = _autoPoints[_key]
		if _points.size() < 2:
			continue
		# 终点进入方向
		var _entryDir: Vector2 = _edge.get("entryDir", Vector2(1, 0))
		_draws.append({
			"key": _key,
			"points": _points,
			"end": _end,
			"entryDir": _entryDir,
			"toCustom": bool(_edge.get("toCustom", false)),
			"selected": _key == selectedEdgeKey,
		})
		wireCache.append({
			"key": _key,
			"fromName": _fromName,
			"fromPort": _fromPort,
			"toName": _toName,
			"toPort": _toPort,
			"start": _start,
			"end": _end,
			"points": _points,
			"exitNormal": _edge.get("exitNormal", Vector2(1, 0)),
			"entryDir": _entryDir,
			"fromCustom": bool(_edge.get("fromCustom", false)),
			"toCustom": bool(_edge.get("toCustom", false)),
		})
	# 收集自定义锚点圆点, 并在端口全部连线都拖离原端口时隐藏原生端口圆点
	var _portStates: Dictionary = {}
	for _rawWire in wireCache:
		# 当前连线缓存
		var _w: Dictionary = _rawWire
		var _wKey := str(_w.get("key", ""))
		# 起点端口状态
		var _fromKey := "o:%s#%d" % [str(_w.get("fromName", "")), int(_w.get("fromPort", 0))]
		var _fromState: Dictionary = _portStates.get(_fromKey, {"hasAny": false, "hasDefault": false})
		_fromState["hasAny"] = true
		if bool(_w.get("fromCustom", false)):
			portDotCache.append({"pos": GraphToLocal(_w.get("start", Vector2.ZERO)), "color": OUTPUT_DOT_COLOR, "selected": _wKey == selectedEdgeKey})
		else:
			_fromState["hasDefault"] = true
		_portStates[_fromKey] = _fromState
		# 终点端口状态
		var _toKey := "i:%s#%d" % [str(_w.get("toName", "")), int(_w.get("toPort", 0))]
		var _toState: Dictionary = _portStates.get(_toKey, {"hasAny": false, "hasDefault": false})
		_toState["hasAny"] = true
		if bool(_w.get("toCustom", false)):
			portDotCache.append({"pos": GraphToLocal(_w.get("end", Vector2.ZERO)), "color": INPUT_DOT_COLOR, "selected": _wKey == selectedEdgeKey})
		else:
			_toState["hasDefault"] = true
		_portStates[_toKey] = _toState
	# 同步每个节点端口圆点显隐: 只有连着默认端口的端口才显示原生圆点;
	# 没连线的端口平时隐藏, 悬停时再临时显示以便拉新连线
	for _rawName in _nodes.keys():
		var _nodeName := str(_rawName)
		var _node := _nodes[_nodeName] as GraphNode
		for _portIndex in range(_node.get_input_port_count()):
			var _slotIndex := _node.get_input_port_slot(_portIndex)
			var _state: Variant = _portStates.get("i:%s#%d" % [_nodeName, _portIndex], null)
			var _hasDefault := _state is Dictionary and bool((_state as Dictionary).get("hasDefault", false))
			var _color := INPUT_DOT_COLOR if _hasDefault else Color(0, 0, 0, 0)
			if _node.get_slot_color_left(_slotIndex) != _color:
				_node.set_slot_color_left(_slotIndex, _color)
			if not _hasDefault and not (_state is Dictionary and bool((_state as Dictionary).get("hasAny", false))):
				hiddenPortCache.append({
					"pos": GraphPort(_node, _node.get_input_port_position(_portIndex), _inverse),
					"color": INPUT_DOT_COLOR,
					"key": "%s#i%d" % [_nodeName, _portIndex],
				})
		for _portIndex in range(_node.get_output_port_count()):
			var _slotIndex := _node.get_output_port_slot(_portIndex)
			var _state: Variant = _portStates.get("o:%s#%d" % [_nodeName, _portIndex], null)
			var _hasDefault := _state is Dictionary and bool((_state as Dictionary).get("hasDefault", false))
			var _color := OUTPUT_DOT_COLOR if _hasDefault else Color(0, 0, 0, 0)
			if _node.get_slot_color_right(_slotIndex) != _color:
				_node.set_slot_color_right(_slotIndex, _color)
			if not _hasDefault and not (_state is Dictionary and bool((_state as Dictionary).get("hasAny", false))):
				hiddenPortCache.append({
					"pos": GraphPort(_node, _node.get_output_port_position(_portIndex), _inverse),
					"color": OUTPUT_DOT_COLOR,
					"key": "%s#o%d" % [_nodeName, _portIndex],
				})
	# 鼠标悬停在没连线的端口附近时临时画出圆点
	var _hoverTolerance := 12.0 / maxf(zoom, 0.1)
	for _rawHidden in hiddenPortCache:
		var _hidden: Dictionary = _rawHidden
		if hoverPointGraph.distance_to((_hidden.get("pos", Vector2.ZERO) as Vector2)) <= _hoverTolerance:
			portDotCache.append({
				"pos": GraphToLocal((_hidden.get("pos", Vector2.ZERO) as Vector2)),
				"color": _hidden.get("color", OUTPUT_DOT_COLOR),
				"selected": false,
			})
			break
	if is_instance_valid(portDotLayer):
		portDotLayer.queue_redraw()
	# 先画未选中的连线, 选中的放最后盖在最上面
	for _rawDraw in _draws:
		# 当前绘制记录
		var _draw := _rawDraw as Dictionary
		if bool(_draw.get("selected", false)):
			continue
		DrawWire(GraphPointsToLocal(_draw.get("points", PackedVector2Array())), GraphToLocal(_draw.get("end", Vector2.ZERO)), false, _draw.get("entryDir", Vector2(1, 0)), bool(_draw.get("toCustom", false)))
	for _rawDraw in _draws:
		# 当前绘制记录
		var _draw := _rawDraw as Dictionary
		if not bool(_draw.get("selected", false)):
			continue
		DrawWire(GraphPointsToLocal(_draw.get("points", PackedVector2Array())), GraphToLocal(_draw.get("end", Vector2.ZERO)), true, _draw.get("entryDir", Vector2(1, 0)), bool(_draw.get("toCustom", false)))


# 给每个源节点的各个输出口分配右侧竖直干线位置, 空隙够就分多条, 不够就共用一条
func BuildTrunkMap(edges: Array, sourceRight: Dictionary, sourceMinLeft: Dictionary, out: Dictionary) -> void:
	# 源节点名字到它的输出口序号列表
	var _portsBySource: Dictionary = {}
	for _rawEdge in edges:
		# 当前连线信息
		var _edge: Dictionary = _rawEdge
		var _fromName := str(_edge.get("fromName", ""))
		var _fromPort := int(_edge.get("fromPort", 0))
		if not _portsBySource.has(_fromName):
			_portsBySource[_fromName] = []
		# 该源节点的输出口序号列表
		var _ports: Array = _portsBySource[_fromName]
		if not _ports.has(_fromPort):
			_ports.append(_fromPort)
	for _rawName in _portsBySource.keys():
		var _fromName := str(_rawName)
		# 当前源节点的输出口序号列表
		var _ports: Array = _portsBySource[_rawName]
		_ports.sort()
		# 源节点右沿位置
		var _right := float(sourceRight.get(_fromName, 0.0))
		# 到最左右侧目标节点左沿的横向空隙
		var _span := 0.0
		if sourceMinLeft.has(_fromName):
			_span = float(sourceMinLeft[_fromName]) - _right
		# 各输出口的干线偏移序列
		var _offsets := PortOffsets(_ports.size(), _span)
		for _i in range(_ports.size()):
			out["%s#%d" % [_fromName, int(_ports[_i])]] = _right + float(_offsets[_i])


# 按输出口数量与右侧空隙算出各输出口的干线偏移, 空隙够就每口一条, 不够就共用一条中线
func PortOffsets(portCount: int, span: float) -> Array:
	if portCount <= 0:
		return []
	# 没有右侧目标时按默认外扩单线
	if span <= 0.0:
		# 缺少右侧目标时的偏移列表
		var _fallback: Array = []
		for _i in range(portCount):
			_fallback.append(STUB)
		return _fallback
	# 允许的最右干线偏移, 给箭头留出位置
	var _cap := STUB if portCount == 1 else STUB * float(portCount - 1)
	var _rightLimit := maxf(minf(span - MIN_ENTRY, _cap), 4.0)
	if portCount == 1:
		if _rightLimit >= 8.0:
			return [clampf(span * 0.4, 6.0, _rightLimit)]
		return [maxf(2.0, span - MIN_ENTRY)]
	# 多口时检查空隙够不够每个口一条独立干线
	var _spacing := (_rightLimit - 5.0) / float(portCount - 1)
	if _spacing >= MIN_LANE_SPACING:
		var _result: Array = []
		for _i in range(portCount):
			_result.append(5.0 + (_rightLimit - 5.0) * float(_i) / float(portCount - 1))
		return _result
	# 空隙太窄排不开多条干线时共用中线, 走成一条竖线再分支
	var _shared := clampf(span * 0.4, 2.0, minf(STUB, maxf(4.0, span - MIN_ENTRY)))
	var _sharedOffsets: Array = []
	for _i in range(portCount):
		_sharedOffsets.append(_shared)
	return _sharedOffsets


# 计算一条自动连线从输出口到目标输入口的直角折线点
func RouteConnection(start: Vector2, end: Vector2, trunkX: float, fromName: String, fromPort: int, targetName: String, rects: Dictionary, usedSegments: Array, usedWires: Array) -> PackedVector2Array:
	# 直接折线候选
	var _directPoints := PackedVector2Array([
		start,
		Vector2(trunkX, start.y),
		Vector2(trunkX, end.y),
		end,
	])
	# 目标在干线右侧且直接折线不穿过节点也不穿过已有连线时, 直接采用
	if end.x - trunkX >= MIN_ENTRY:
		if VerticalClear(trunkX, start.y, end.y, rects, []) \
				and HorizontalClear(end.y, trunkX, end.x, rects, [targetName]) \
				and not BusConflicts(end.y, trunkX, end.x, fromName, fromPort, targetName, usedSegments) \
				and PolylineCrossings(_directPoints, usedWires) == 0:
			RecordBus(usedSegments, fromName, fromPort, targetName, end.y, trunkX, end.x)
			return _directPoints
	# 绕行路线: 主干线先折到一条水平通道, 到目标左侧再竖直到输入口高度
	var _bestPoints := PackedVector2Array()
	var _bestCost := INF
	var _bestLaneY := end.y
	var _bestApproachX := end.x
	for _rawOffset in APPROACH_OFFSETS:
		# 进入输入口前的接入竖线位置
		var _approachX := end.x - float(_rawOffset)
		if end.x > trunkX and _approachX <= trunkX + RECT_PAD:
			continue
		# 候选水平通道高度与松弛度代价
		var _lanes: Array = [{"y": end.y, "penalty": 0.0}]
		for _key in rects.keys():
			var _rect: Rect2 = rects[_key]
			_lanes.append({"y": _rect.position.y - LANE_GAP, "penalty": 0.0})
			_lanes.append({"y": _rect.end.y + LANE_GAP, "penalty": 0.0})
			_lanes.append({"y": _rect.position.y - RECT_PAD, "penalty": TIGHT_PENALTY})
			_lanes.append({"y": _rect.end.y + RECT_PAD, "penalty": TIGHT_PENALTY})
		for _rawLane in _lanes:
			# 当前候选通道
			var _lane: Dictionary = _rawLane
			var _laneY := float(_lane.get("y", end.y))
			if not VerticalClear(trunkX, start.y, _laneY, rects, []):
				continue
			if not HorizontalClear(_laneY, trunkX, _approachX, rects, []):
				continue
			if not VerticalClear(_approachX, _laneY, end.y, rects, []):
				continue
			if not HorizontalClear(end.y, _approachX, end.x, rects, [targetName]):
				continue
			if BusConflicts(_laneY, trunkX, _approachX, fromName, fromPort, targetName, usedSegments):
				continue
			# 折线点: 输出口 -> 干线 -> 通道 -> 接入竖线 -> 输入口
			var _points := PackedVector2Array([
				start,
				Vector2(trunkX, start.y),
				Vector2(trunkX, _laneY),
				Vector2(_approachX, _laneY),
			])
			if not is_equal_approx(_laneY, end.y):
				_points.append(Vector2(_approachX, end.y))
			_points.append(end)
			# 规整折线并统计穿过已有连线的次数
			var _clean := SimplifyPoints(_points)
			# 穿过已有连线的代价
			var _crossCost := float(PolylineCrossings(_clean, usedWires)) * CROSS_PENALTY
			# 路径长度加通道贴边代价加穿线代价
			var _cost := absf(start.y - _laneY) + absf(end.y - _laneY) + absf(trunkX - _approachX) + absf(_approachX - end.x) \
				+ float(_lane.get("penalty", 0.0)) + _crossCost
			if _cost < _bestCost:
				_bestCost = _cost
				_bestPoints = _clean
				_bestLaneY = _laneY
				_bestApproachX = _approachX
	if not _bestPoints.is_empty():
		RecordBus(usedSegments, fromName, fromPort, targetName, _bestLaneY, trunkX, _bestApproachX)
		return _bestPoints
	# 极端布局兜底: 画最短三段折线, 保证连接始终可见
	RecordBus(usedSegments, fromName, fromPort, targetName, end.y, trunkX, end.x)
	return _directPoints


# 按手工走向的中间折点重建直角折线, 节点移动后也能自动补拐点保持直角
# 端点切线方向优先: 起点沿出口法线引出, 终点沿入口方向汇入; 只在方向受限时补必要短桩
func BuildManualRoute(start: Vector2, end: Vector2, waypoints: Array, exitNormal: Vector2 = Vector2(1, 0), entryDir: Vector2 = Vector2(1, 0), fromCustom: bool = false, toCustom: bool = false) -> PackedVector2Array:
	# 起止切线方向与主轴
	var _exitDir := exitNormal if exitNormal.length() > 0.01 else Vector2(1, 0)
	var _entry := entryDir if entryDir.length() > 0.01 else Vector2(1, 0)
	var _exitHorizontal := absf(_exitDir.x) >= absf(_exitDir.y)
	var _entryHorizontal := absf(_entry.x) >= absf(_entry.y)
	# 中间折点统一转成向量
	var _waypointVecs: Array = []
	for _rawPoint in waypoints:
		if _rawPoint is Vector2:
			_waypointVecs.append(_rawPoint)
		elif _rawPoint is Array and (_rawPoint as Array).size() >= 2:
			var _pair: Array = _rawPoint
			_waypointVecs.append(Vector2(float(_pair[0]), float(_pair[1])))
	# 起点短桩与终点短桩按需补, 正常走线不产生多余分段
	var _prependStub := false
	var _appendStub := false
	# 最终清理后的折线
	var _clean: Array = []
	for _attempt in range(3):
		# 本次尝试的原始序列
		var _raw: Array = [start]
		if _prependStub:
			_raw.append(start + _exitDir * STUB)
		for _rawWaypoint in _waypointVecs:
			_raw.append(_rawWaypoint)
		if _appendStub:
			_raw.append(end - _entry * STUB)
		_raw.append(end)
		# 补齐直角拐点后的序列
		var _ortho: Array = []
		for _i in range(_raw.size()):
			# 当前点
			var _next: Vector2 = _raw[_i]
			if _ortho.is_empty():
				_ortho.append(_next)
				continue
			# 上一个已放置的点
			var _last: Vector2 = _ortho[_ortho.size() - 1]
			if absf(_last.x - _next.x) <= 0.5 or absf(_last.y - _next.y) <= 0.5:
				if _last.distance_to(_next) > 0.5:
					_ortho.append(_next)
				continue
			if _raw.size() == 2:
				# 只有起止两点时同时满足起止切线: 同轴走 Z 字双拐, 异轴走单拐
				if _exitHorizontal and _entryHorizontal:
					var _midX := (_last.x + _next.x) * 0.5
					_ortho.append(Vector2(_midX, _last.y))
					_ortho.append(Vector2(_midX, _next.y))
				elif not _exitHorizontal and not _entryHorizontal:
					var _midY := (_last.y + _next.y) * 0.5
					_ortho.append(Vector2(_last.x, _midY))
					_ortho.append(Vector2(_next.x, _midY))
				elif _exitHorizontal:
					_ortho.append(Vector2(_next.x, _last.y))
				else:
					_ortho.append(Vector2(_last.x, _next.y))
				_ortho.append(_next)
				continue
			if _i == 1:
				# 起段按出口法线方向出线
				_ortho.append(Vector2(_next.x, _last.y) if _exitHorizontal else Vector2(_last.x, _next.y))
			elif _i == _raw.size() - 1:
				# 末段按入口方向进线
				_ortho.append(Vector2(_last.x, _next.y) if _entryHorizontal else Vector2(_next.x, _last.y))
			else:
				# 中间折点按上一段方向交替拐弯
				var _prev: Vector2 = _ortho[_ortho.size() - 2]
				var _prevHorizontal := absf(_prev.y - _last.y) <= absf(_prev.x - _last.x)
				_ortho.append(Vector2(_last.x, _next.y) if _prevHorizontal else Vector2(_next.x, _last.y))
			_ortho.append(_next)
		_clean = CleanPath(_ortho)
		# 校验首尾切线方向, 方向相反时补必要短桩重算
		var _fixStart := _clean.size() >= 2 and ((_clean[1] as Vector2) - (_clean[0] as Vector2)).dot(_exitDir) <= 0.5
		var _fixEnd := _clean.size() >= 2 and ((_clean[_clean.size() - 1] as Vector2) - (_clean[_clean.size() - 2] as Vector2)).dot(_entry) <= 0.5
		if not _fixStart and not _fixEnd:
			break
		if _fixStart and not _prependStub:
			_prependStub = true
			continue
		if _fixEnd and not _appendStub:
			_appendStub = true
			continue
		break
	# 转成打包点数组
	var _out := PackedVector2Array()
	for _point in _clean:
		_out.append(_point)
	return _out


# 按拖拽片段改折线点: 横段上下移动本段/左右平移相邻竖段, 竖段左右移动本段/上下平移相邻横段; 默认吸附网格, fine(Alt) 时 1 像素精调
func DragSegment(origin: Array, segIndex: int, delta: Vector2, start: Vector2, end: Vector2, fine: bool = false) -> Array:
	# 可修改的点副本
	var _points: Array = origin.duplicate()
	# 最后一点下标
	var _lastPoint := _points.size() - 1
	if _points.size() < 2 or segIndex < 0 or segIndex >= _lastPoint:
		return _points
	# 吸附步长: 默认跟随画布网格, Alt 时 1 像素
	var _step := 1.0
	if not fine and snapping_enabled and snapping_distance > 0:
		_step = float(snapping_distance)
	# 当前线段两端
	var _a: Vector2 = _points[segIndex]
	var _b: Vector2 = _points[segIndex + 1]
	# 是否横段
	var _horizontal := absf(_a.y - _b.y) <= 0.5
	var _firstSeg := segIndex == 0
	var _lastSeg := segIndex == _lastPoint - 1
	if _lastPoint == 1:
		if _horizontal:
			# 直连横段: 上下拖出绕行
			if absf(delta.y) < 1.0:
				return _points
			var _newY := snapped(_a.y + delta.y, _step)
			var _margin := minf(16.0, absf(end.x - start.x) * 0.25)
			var _xa := start.x + _margin
			var _xb := end.x - _margin
			if absf(_xb - _xa) < 4.0:
				return _points
			return CleanPath([
				start,
				Vector2(_xa, start.y),
				Vector2(_xa, _newY),
				Vector2(_xb, _newY),
				Vector2(_xb, end.y),
				end,
			])
		# 直连竖段: 左右拖出绕行
		if absf(delta.x) < 1.0:
			return _points
		var _newX := snapped(_a.x + delta.x, _step)
		var _marginY := minf(16.0, absf(end.y - start.y) * 0.25)
		var _ya := start.y + _marginY
		var _yb := end.y - _marginY
		if absf(_yb - _ya) < 4.0:
			return _points
		return CleanPath([
			start,
			Vector2(start.x, _ya),
			Vector2(_newX, _ya),
			Vector2(_newX, _yb),
			Vector2(end.x, _yb),
			end,
		])
	if _horizontal:
		# 沿横段方向左右拖: 平移相邻竖段
		if absf(delta.x) > 0.01:
			if _firstSeg:
				if _lastPoint > 2:
					var _newX1 := snapped((_points[1] as Vector2).x + delta.x, _step)
					_points[1] = Vector2(_newX1, (_points[1] as Vector2).y)
					_points[2] = Vector2(_newX1, (_points[2] as Vector2).y)
			elif _lastSeg:
				if segIndex > 1:
					var _newX2 := snapped(_a.x + delta.x, _step)
					_points[segIndex - 1] = Vector2(_newX2, (_points[segIndex - 1] as Vector2).y)
					_points[segIndex] = Vector2(_newX2, (_points[segIndex] as Vector2).y)
			elif segIndex - 1 > 0 and segIndex + 2 < _lastPoint:
				var _leftOld := (_points[segIndex - 1] as Vector2).x
				var _rightOld := (_points[segIndex + 2] as Vector2).x
				var _leftNew := snapped(_leftOld + delta.x, _step)
				var _rightNew := snapped(_rightOld + delta.x, _step)
				for _idx in [segIndex - 1, segIndex]:
					var _pt: Vector2 = _points[_idx]
					_points[_idx] = Vector2(_leftNew, _pt.y)
				for _idx in [segIndex + 1, segIndex + 2]:
					var _pt2: Vector2 = _points[_idx]
					_points[_idx] = Vector2(_rightNew, _pt2.y)
		# 垂直横段上下拖: 只移动本段, 相邻竖段自动伸缩
		if absf(delta.y) > 0.01 and not _firstSeg and not _lastSeg:
			var _newY2 := snapped(_a.y + delta.y, _step)
			_points[segIndex] = Vector2((_points[segIndex] as Vector2).x, _newY2)
			_points[segIndex + 1] = Vector2((_points[segIndex + 1] as Vector2).x, _newY2)
		return CleanPath(_points)
	# 沿竖段方向上下拖: 平移相邻横段
	if absf(delta.y) > 0.01:
		if _firstSeg:
			if _lastPoint > 2:
				var _newY3 := snapped((_points[1] as Vector2).y + delta.y, _step)
				_points[1] = Vector2((_points[1] as Vector2).x, _newY3)
				_points[2] = Vector2((_points[2] as Vector2).x, _newY3)
		elif _lastSeg:
			if segIndex > 1:
				var _newY4 := snapped(_a.y + delta.y, _step)
				_points[segIndex - 1] = Vector2((_points[segIndex - 1] as Vector2).x, _newY4)
				_points[segIndex] = Vector2((_points[segIndex] as Vector2).x, _newY4)
		elif segIndex - 1 > 0 and segIndex + 2 < _lastPoint:
			var _topOld := (_points[segIndex - 1] as Vector2).y
			var _bottomOld := (_points[segIndex + 2] as Vector2).y
			var _topNew := snapped(_topOld + delta.y, _step)
			var _bottomNew := snapped(_bottomOld + delta.y, _step)
			for _idx in [segIndex - 1, segIndex]:
				var _pt3: Vector2 = _points[_idx]
				_points[_idx] = Vector2(_pt3.x, _topNew)
			for _idx in [segIndex + 1, segIndex + 2]:
				var _pt4: Vector2 = _points[_idx]
				_points[_idx] = Vector2(_pt4.x, _bottomNew)
	# 垂直竖段左右拖: 只移动本段, 相邻横段自动伸缩
	if absf(delta.x) > 0.01 and not _firstSeg and not _lastSeg:
		var _newX3 := snapped(_a.x + delta.x, _step)
		_points[segIndex] = Vector2(_newX3, (_points[segIndex] as Vector2).y)
		_points[segIndex + 1] = Vector2(_newX3, (_points[segIndex + 1] as Vector2).y)
	return CleanPath(_points)


# 按相邻竖直线的方向钳制某条竖线的横坐标, 防止拖过头折返出折痕
func _ClampLaneX(points: Array, segIndex: int, newX: float) -> float:
	if segIndex < 0 or segIndex + 1 >= points.size():
		return newX
	# 当前竖线原横坐标
	var _oldX: float = (points[segIndex] as Vector2).x
	if segIndex > 0:
		var _prevX: float = (points[segIndex - 1] as Vector2).x
		# 起始引出段与普通段的最小横向留白
		var _gapLeft := EXIT_MIN if segIndex - 1 == 0 else 4.0
		if _oldX >= _prevX:
			newX = maxf(newX, _prevX + _gapLeft)
		else:
			newX = minf(newX, _prevX - _gapLeft)
	if segIndex + 2 < points.size():
		var _nextX: float = (points[segIndex + 2] as Vector2).x
		# 箭头入口段要求留够箭头长度
		var _gapRight := MIN_ENTRY if segIndex + 2 == points.size() - 1 else 4.0
		if _nextX >= _oldX:
			newX = minf(newX, _nextX - _gapRight)
		else:
			newX = maxf(newX, _nextX + _gapRight)
	return newX


# 按相邻水平线的方向钳制某条横线的纵坐标, 防止拖过头折返出折痕
func _ClampLaneY(points: Array, segIndex: int, newY: float) -> float:
	if segIndex < 0 or segIndex + 1 >= points.size():
		return newY
	# 当前横线原纵坐标
	var _oldY: float = (points[segIndex] as Vector2).y
	if segIndex > 0:
		var _prevY: float = (points[segIndex - 1] as Vector2).y
		if _oldY >= _prevY:
			newY = maxf(newY, _prevY + 4.0)
		else:
			newY = minf(newY, _prevY - 4.0)
	if segIndex + 2 < points.size():
		var _nextY: float = (points[segIndex + 2] as Vector2).y
		if _nextY >= _oldY:
			newY = minf(newY, _nextY - 4.0)
		else:
			newY = maxf(newY, _nextY + 4.0)
	return newY


# 判断折线里指定线段是否横段
func _IsHorizontal(points: Array, segIndex: int) -> bool:
	if segIndex < 0 or segIndex + 1 >= points.size():
		return false
	var _a: Vector2 = points[segIndex]
	var _b: Vector2 = points[segIndex + 1]
	return absf(_a.y - _b.y) <= 0.5


# 给四段 L 型路线在 newY 高度加一条横向通道, 返回六点路线
func LDoglegPoints(start: Vector2, end: Vector2, newY: float, preferredTrunkX: float) -> Array:
	# 目标入口前的接近竖线位置
	var _approachX := end.x - MIN_ENTRY
	# 源出口附近最近的竖线位置
	var _leftBound := start.x + EXIT_MIN
	if _approachX - _leftBound < 4.0:
		return []
	# 优先沿用原竖线位置, 放不下再贴着源出口挪开
	var _trunkX := preferredTrunkX
	if _trunkX > _approachX - 4.0 or _trunkX < _leftBound:
		_trunkX = maxf(_leftBound, _approachX - 8.0)
	if _approachX - _trunkX < 4.0:
		return []
	return [
		start,
		Vector2(_trunkX, start.y),
		Vector2(_trunkX, newY),
		Vector2(_approachX, newY),
		Vector2(_approachX, end.y),
		end,
	]


# 清理折线: 去掉重复点与共线中间点
func CleanPath(points: Array) -> Array:
	# 去重后的点列
	var _dedup: Array = []
	for _rawPoint in points:
		# 当前点
		var _point := _rawPoint as Vector2
		if _dedup.is_empty() or (_dedup[_dedup.size() - 1] as Vector2).distance_to(_point) > 0.5:
			_dedup.append(_point)
	# 循环合并共线中间点
	var _changed := true
	while _changed and _dedup.size() >= 3:
		_changed = false
		for _i in range(1, _dedup.size() - 1):
			# 连续三点
			var _a: Vector2 = _dedup[_i - 1]
			var _b: Vector2 = _dedup[_i]
			var _c: Vector2 = _dedup[_i + 1]
			if (absf(_a.x - _b.x) < 0.5 and absf(_b.x - _c.x) < 0.5) \
					or (absf(_a.y - _b.y) < 0.5 and absf(_b.y - _c.y) < 0.5):
				_dedup.remove_at(_i)
				_changed = true
				break
	return _dedup


# 由顶层圆点层调用: 在自定义锚点位置画端口圆点
func DrawPortDots(layer: Control) -> void:
	# 圆点随画布缩放
	var _scale := maxf(zoom, 0.05)
	for _rawDot in portDotCache:
		# 当前圆点数据
		var _dot: Dictionary = _rawDot
		var _pos: Vector2 = _dot.get("pos", Vector2.ZERO)
		var _color: Color = _dot.get("color", OUTPUT_DOT_COLOR)
		layer.draw_circle(_pos, PORT_DOT_RADIUS * _scale, _color)
		if bool(_dot.get("selected", false)):
			layer.draw_arc(_pos, (PORT_DOT_RADIUS + 1.6) * _scale, 0.0, TAU, 20, LINE_SELECTED, 1.5, true)


# 绘制单条折线与目标输入口前箭头, 传入坐标为画布本地坐标; 选中时加粗提亮并画折点与端点手柄
func DrawWire(points: PackedVector2Array, end: Vector2, selected: bool, entryDir: Vector2 = Vector2(1, 0), customTarget: bool = false) -> void:
	# 当前线色与线宽
	var _color := LINE_SELECTED if selected else LINE_COLOR
	var _width := LINE_WIDTH_SELECTED if selected else LINE_WIDTH
	# 箭头与手柄跟随画布缩放
	var _scale := maxf(zoom, 0.05)
	draw_polyline(points, LINE_OUTLINE, _width + OUTLINE_EXTRA, true)
	draw_polyline(points, _color, _width, true)
	# 箭头方向按目标锚点所在边的进入方向旋转
	var _dir := entryDir.normalized() if entryDir.length() > 0.01 else Vector2.RIGHT
	var _perp := Vector2(-_dir.y, _dir.x)
	# 自定义锚点不再留圆点避让偏移, 箭头尖直接贴节点边
	var _tip := end if customTarget else end - _dir * (PORT_DOT_OFFSET * _scale)
	var _arrow := PackedVector2Array([
		_tip,
		_tip - _dir * (ARROW_LENGTH * _scale) + _perp * (ARROW_HALF_WIDTH * _scale),
		_tip - _dir * (ARROW_LENGTH * _scale) - _perp * (ARROW_HALF_WIDTH * _scale),
	])
	draw_colored_polygon(_arrow, _color)
	draw_polyline(PackedVector2Array([_arrow[0], _arrow[1], _arrow[2], _arrow[0]]), LINE_OUTLINE, 1.5, true)
	if selected and points.size() >= 2:
		# 选中时在两端画大圆点手柄, 提示可沿节点边框拖动
		for _endIndex in [0, points.size() - 1]:
			draw_circle(points[_endIndex], 4.4 * _scale, LINE_SELECTED)
			draw_arc(points[_endIndex], 4.4 * _scale, 0.0, TAU, 16, LINE_OUTLINE, 1.0, true)
		# 选中时在中间折点画小圆点, 提示可自由拖动
		for _i in range(1, points.size() - 1):
			draw_circle(points[_i], 3.2 * _scale, LINE_SELECTED)
			draw_arc(points[_i], 3.2 * _scale, 0.0, TAU, 12, LINE_OUTLINE, 1.0, true)


# 记录一条折线的所有线段, 供后续自动走线避让
func RecordWireSegments(usedWires: Array, points: PackedVector2Array) -> void:
	for _i in range(points.size() - 1):
		if points[_i].distance_to(points[_i + 1]) > 1.0:
			usedWires.append({"a": points[_i], "b": points[_i + 1]})


# 统计一条折线穿过已有连线的次数, 端点相接和共线不算
func PolylineCrossings(points: PackedVector2Array, usedWires: Array) -> int:
	# 穿过次数
	var _count := 0
	for _i in range(points.size() - 1):
		# 当前折线段
		var _a := points[_i]
		var _b := points[_i + 1]
		if _a.distance_to(_b) < 1.0:
			continue
		# 当前段是否横段
		var _horizontal := absf(_a.y - _b.y) <= 0.5
		for _rawWire in usedWires:
			# 已有连线线段
			var _seg: Dictionary = _rawWire
			var _c: Vector2 = _seg.get("a", Vector2.ZERO)
			var _d: Vector2 = _seg.get("b", Vector2.ZERO)
			if _c.distance_to(_d) < 1.0:
				continue
			# 只统计横竖垂直交叉
			var _otherHorizontal := absf(_c.y - _d.y) <= 0.5
			if _horizontal == _otherHorizontal:
				continue
			# 线段交点
			var _hit: Variant = Geometry2D.segment_intersects_segment(_a, _b, _c, _d)
			if _hit == null:
				continue
			# 交点坐标
			var _cross: Vector2 = _hit
			if _cross.distance_to(_a) <= 4.0 or _cross.distance_to(_b) <= 4.0 \
					or _cross.distance_to(_c) <= 4.0 or _cross.distance_to(_d) <= 4.0:
				continue
			_count += 1
	return _count


# 把点列数组转成打包点数组
func _PointsToArray(points: PackedVector2Array) -> Array:
	# 点列数组
	var _out: Array = []
	for _point in points:
		_out.append(_point)
	return _out


# 把点列数组转成打包点数组
func _ArrayToPoints(points: Array) -> PackedVector2Array:
	# 打包后的点列
	var _out := PackedVector2Array()
	for _rawPoint in points:
		_out.append(_rawPoint as Vector2)
	return _out


# 去掉折线里连续重复的点, 避免零长度线段
func SimplifyPoints(points: PackedVector2Array) -> PackedVector2Array:
	# 去重后的结果点列
	var _out := PackedVector2Array()
	for _point in points:
		if _out.is_empty() or _out[_out.size() - 1].distance_to(_point) > 0.01:
			_out.append(_point)
	# 合并共线中间点
	var _changed := true
	while _changed and _out.size() >= 3:
		_changed = false
		for _i in range(1, _out.size() - 1):
			if (absf(_out[_i - 1].x - _out[_i].x) <= 0.5 and absf(_out[_i].x - _out[_i + 1].x) <= 0.5) \
					or (absf(_out[_i - 1].y - _out[_i].y) <= 0.5 and absf(_out[_i].y - _out[_i + 1].y) <= 0.5):
				_out.remove_at(_i)
				_changed = true
				break
	return _out


# 判断新走线是否会与其它输出口已用的水平总线并到一起
func BusConflicts(y: float, x0: float, x1: float, fromName: String, fromPort: int, targetName: String, usedSegments: Array) -> bool:
	var _left := minf(x0, x1)
	var _right := maxf(x0, x1)
	for _rawSeg in usedSegments:
		# 已用的水平总线段
		var _seg: Dictionary = _rawSeg
		if str(_seg.get("source", "")) == fromName and int(_seg.get("port", -1)) == fromPort:
			continue
		if str(_seg.get("target", "")) == targetName:
			continue
		if absf(y - float(_seg.get("y", 0.0))) >= LANE_GAP:
			continue
		if _right <= float(_seg.get("x0", 0.0)) + 8.0 or _left >= float(_seg.get("x1", 0.0)) - 8.0:
			continue
		return true
	return false


# 记录一条已用的水平总线段, 供后续连线避让
func RecordBus(usedSegments: Array, fromName: String, fromPort: int, targetName: String, y: float, x0: float, x1: float) -> void:
	if absf(x1 - x0) < 24.0:
		return
	usedSegments.append({
		"source": fromName,
		"port": fromPort,
		"target": targetName,
		"y": y,
		"x0": minf(x0, x1),
		"x1": maxf(x0, x1),
	})


# 判断给定水平线段是否不穿过忽略项以外的节点矩形
func HorizontalClear(y: float, x0: float, x1: float, rects: Dictionary, ignore: Array) -> bool:
	var _left := minf(x0, x1)
	var _right := maxf(x0, x1)
	for _key in rects.keys():
		if ignore.has(_key):
			continue
		var _rect: Rect2 = rects[_key]
		if y <= _rect.position.y - RECT_PAD or y >= _rect.end.y + RECT_PAD:
			continue
		if _right <= _rect.position.x - RECT_PAD or _left >= _rect.end.x + RECT_PAD:
			continue
		return false
	return true


# 判断给定竖直线段是否不穿过忽略项以外的节点矩形
func VerticalClear(x: float, y0: float, y1: float, rects: Dictionary, ignore: Array) -> bool:
	var _top := minf(y0, y1)
	var _bottom := maxf(y0, y1)
	for _key in rects.keys():
		if ignore.has(_key):
			continue
		var _rect: Rect2 = rects[_key]
		if x <= _rect.position.x - RECT_PAD or x >= _rect.end.x + RECT_PAD:
			continue
		if _bottom <= _rect.position.y - RECT_PAD or _top >= _rect.end.y + RECT_PAD:
			continue
		return false
	return true


# 图坐标与本次绘制本地坐标互换: 本地 = 图坐标 * 缩放 - 滚动偏移
func GraphToLocal(point: Vector2) -> Vector2:
	return point * zoom - scroll_offset


# 本次绘制本地坐标换回稳定的图坐标
func LocalToGraph(point: Vector2) -> Vector2:
	return (point + scroll_offset) / maxf(zoom, 0.001)


# 把图坐标点列换算成本地绘制点列
func GraphPointsToLocal(points: PackedVector2Array) -> PackedVector2Array:
	# 换算后的本地点列
	var _out := PackedVector2Array()
	for _rawPoint in points:
		_out.append(GraphToLocal(_rawPoint))
	return _out


# 把本地矩形换算成图坐标矩形
func GraphRect(localRect: Rect2) -> Rect2:
	return Rect2(LocalToGraph(localRect.position), localRect.size / maxf(zoom, 0.001))


# 取图节点某个端口在图坐标系里的位置
func GraphPort(node: GraphNode, portLocal: Vector2, inverse: Transform2D) -> Vector2:
	# 端口在画布本地坐标里的位置
	var _local := inverse * (node.get_global_transform() * portLocal)
	return LocalToGraph(_local)


# 把控件全局矩形换算到指定逆变换下的本地矩形
func LocalRect(control: Control, inverse: Transform2D) -> Rect2:
	# 读取控件在画布上的全局矩形
	var _global := control.get_global_rect()
	# 矩形左上角换算成本地坐标
	var _a := inverse * _global.position
	# 矩形右下角换算成本地坐标
	var _b := inverse * _global.end
	return Rect2(_a, _b - _a)
