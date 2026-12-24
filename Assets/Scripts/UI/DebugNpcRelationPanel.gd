extends Control

# NPC 关系调试面板（正式游戏不可见, 按 F10 开关）。
# 三栏结构：
#   左：全部 NPC 列表, 点一个进入它的关系图
#   中：关系图 —— 左边是他自己, 右边是所有和他有关系的 NPC, 用线连起来; 支持滚轮缩放与拖拽平移
#   右：点关系图里某个关联 NPC, 显示这个 NPC 对当前 NPC 的全部关系轴数值
# 只读调试面板, 不改任何运行时数据。

# 关系门面 .
const RELATION_MGR := preload("res://Assets/Scripts/AI/libraries/relation/RelationMgr.gd")
# 角色范围名单（受控角色 / NPC / 怪 / 精英）：左栏列出全部可当关系对象的身份
const ROLE_SCOPE := preload("res://Assets/Scripts/AI/RoleScope.gd")
# 开关热键
const TOGGLE_KEY := KEY_F10
# 衰减类持续变化的显示刷新间隔（秒）；事件触发的即时变化仍立刻刷新
const DECAY_REFRESH_SECONDS := 5.0

# 当前选中的 NPC 表 id
var currentNpcId := ""
# 当前选中的关联 NPC 表 id
var currentTargetId := ""
# 关系图缩放
var zoom := 1.0
# 关系图平移
var pan := Vector2.ZERO
# 是否正在拖拽画布
var dragging := false
# 拖拽起点
var dragLast := Vector2.ZERO
# 关系图节点矩形：npcId -> Rect2（当前视口坐标, 每帧重建）
var nodeRects: Dictionary = {}

# 左列表
var npcList: ItemList = null
# 中关系图
var graph: Control = null
# 右详情
var detail: RichTextLabel = null
# 标题
var titleLabel: Label = null
# 当前订阅了变更信号的关系服务
var boundService = null
# 衰减类持续变化的节流刷新计时器与脏标记
var _decayTimer: Timer = null
var _decayDirty := false
# 人物表缓存（npcs.json 不在 DataService 必需表里，面板自己读一次）
var npcRowsCache: Array = []
var npcRowsLoaded := false


# 建界面：三栏 + 关系图画布。
func _ready() -> void:
	# 调试面板默认不可见, 按 F10 才打开
	visible = false
	# 铺满屏幕, 半透明底
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var _bg := ColorRect.new()
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.color = Color(0.06, 0.07, 0.09, 0.96)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)

	var _root := HBoxContainer.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.offset_left = 12
	_root.offset_top = 44
	_root.offset_right = -12
	_root.offset_bottom = -12
	_root.add_theme_constant_override("separation", 8)
	add_child(_root)

	# 标题
	titleLabel = Label.new()
	titleLabel.position = Vector2(14, 12)
	titleLabel.text = "NPC 关系调试（F10 关闭）"
	titleLabel.add_theme_font_size_override("font_size", 16)
	add_child(titleLabel)

	# 左：NPC 列表
	var _left := VBoxContainer.new()
	_left.custom_minimum_size = Vector2(200, 0)
	var _leftTitle := Label.new()
	_leftTitle.text = "NPC"
	_left.add_child(_leftTitle)
	npcList = ItemList.new()
	npcList.size_flags_vertical = Control.SIZE_EXPAND_FILL
	npcList.item_selected.connect(OnNpcPicked)
	_left.add_child(npcList)
	_root.add_child(_left)

	# 中：关系图
	var _mid := VBoxContainer.new()
	_mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var _midTitle := Label.new()
	_midTitle.text = "关系图（滚轮缩放 / 拖动平移 / 点右侧节点看详情）"
	_mid.add_child(_midTitle)
	graph = Control.new()
	graph.size_flags_vertical = Control.SIZE_EXPAND_FILL
	graph.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	graph.clip_contents = true
	graph.mouse_filter = Control.MOUSE_FILTER_STOP
	graph.draw.connect(DrawGraph)
	graph.gui_input.connect(OnGraphInput)
	_mid.add_child(graph)
	_root.add_child(_mid)

	# 右：详情
	var _right := VBoxContainer.new()
	_right.custom_minimum_size = Vector2(300, 0)
	var _rightTitle := Label.new()
	_rightTitle.text = "关系详情"
	_right.add_child(_rightTitle)
	detail = RichTextLabel.new()
	detail.bbcode_enabled = true
	detail.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail.custom_minimum_size = Vector2(300, 0)
	_right.add_child(detail)
	_root.add_child(_right)

	RefreshNpcList()
	# 衰减类持续变化按固定间隔节流刷新显示，不随每条衰减通知重绘
	_decayTimer = Timer.new()
	_decayTimer.one_shot = true
	_decayTimer.wait_time = DECAY_REFRESH_SECONDS
	_decayTimer.timeout.connect(OnDecayRefresh)
	add_child(_decayTimer)
	# 关系值一变就刷新（消息驱动, 不定时轮询）
	BindRelationSignal()


# 订阅关系服务的变更与衰减信号；换库时重新订阅。
func BindRelationSignal() -> void:
	UnbindRelationSignal()
	if RELATION_MGR.IsLive():
		var _svc = RELATION_MGR.Instance
		if _svc != null and _svc.has_signal("Changed") and not _svc.Changed.is_connected(OnRelationChanged):
			_svc.Changed.connect(OnRelationChanged)
			boundService = _svc
		if _svc != null and _svc.has_signal("Decayed") and not _svc.Decayed.is_connected(OnRelationDecayed):
			_svc.Decayed.connect(OnRelationDecayed)


# 退订关系服务信号；停止未到期的衰减节流计时
func UnbindRelationSignal() -> void:
	if boundService != null and is_instance_valid(boundService):
		if boundService.has_signal("Changed") and boundService.Changed.is_connected(OnRelationChanged):
			boundService.Changed.disconnect(OnRelationChanged)
		if boundService.has_signal("Decayed") and boundService.Decayed.is_connected(OnRelationDecayed):
			boundService.Decayed.disconnect(OnRelationDecayed)
	boundService = null
	if _decayTimer != null:
		_decayTimer.stop()
	_decayDirty = false


# 关系值即时变更：只有涉及当前查看的 NPC 才重绘, 避免无关事件刷屏
func OnRelationChanged(holder: String, target: String) -> void:
	if not visible:
		return
	# 当前查看的 NPC 与变更有关（自己→别人, 或别人→自己）才刷新
	var _relevant := holder == currentNpcId or target == currentNpcId 		or holder == currentTargetId or target == currentTargetId
	# 左侧列表里的关系数量也要跟着变
	RefreshNpcList()
	if _relevant:
		RefreshGraph()


# 关系值因衰减连续变化：标脏并启动 5 秒节流计时（不立即重绘）
func OnRelationDecayed(holder: String, target: String) -> void:
	if not visible:
		return
	if holder == currentNpcId or target == currentNpcId 		or holder == currentTargetId or target == currentTargetId:
		MarkDecayDirty()


# 衰减脏标记：只有第一次变化时启动计时器，到点统一刷一次显示
func MarkDecayDirty() -> void:
	_decayDirty = true
	if _decayTimer != null and _decayTimer.is_stopped():
		_decayTimer.start()


# 衰减节流计时到点：统一刷新一次显示
func OnDecayRefresh() -> void:
	if not visible or not _decayDirty:
		return
	_decayDirty = false
	RefreshNpcList()
	RefreshGraph()


# 每帧检查热键（面板自己常驻, 由外部 add_child）。
func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if (event as InputEventKey).physical_keycode == TOGGLE_KEY:
			visible = not visible
			if visible:
				BindRelationSignal()
				RefreshNpcList()
				RefreshGraph()
			if not visible:
				UnbindRelationSignal()
			get_viewport().set_input_as_handled()


# 刷新左侧 NPC 列表：人物表里的全部 NPC + 有关系的 NPC
func RefreshNpcList() -> void:
	if npcList == null:
		return
	npcList.clear()
	for _npcId in NpcIds():
		var _label := NpcLabel(str(_npcId))
		var _relCount := RelationTargets(str(_npcId)).size()
		npcList.add_item("%s（%d 个关系）" % [_label, _relCount])
		npcList.set_item_metadata(npcList.item_count - 1, str(_npcId))
		if str(_npcId) == currentNpcId:
			npcList.select(npcList.item_count - 1)


# 角色范围名单里的全部身份（受控角色 / NPC / 怪 / 精英；统一用表 int id 的文本，去重）
func NpcIds() -> Array:
	var _out: Array = []
	for _rawRole in ROLE_SCOPE.Roles():
		var _key := str((_rawRole as Dictionary).get("key", "")).strip_edges()
		if not _key.is_empty() and not _out.has(_key):
			_out.append(_key)
	return _out


# 角色中文名，人物表查不到再按范围名单查，最后回退 id
func NpcLabel(npcId: String) -> String:
	var _name := str(NpcRow(npcId).get("name", "")).strip_edges()
	if not _name.is_empty():
		return _name
	var _scopeLabel := ROLE_SCOPE.LabelOf(npcId)
	return _scopeLabel if _scopeLabel != npcId else npcId


# 从人物表取一行
func NpcRow(npcId: String) -> Dictionary:
	var _wanted := ConstDefine.IdText(npcId)
	for _raw in NpcRows():
		if _raw is Dictionary and ConstDefine.IdText((_raw as Dictionary).get("id", "")) == _wanted:
			return _raw as Dictionary
	return {}


# 读人物表（npcs.json 不在 DataService 的必需表里，这里读一次并缓存）
func NpcRows() -> Array:
	if npcRowsLoaded:
		return npcRowsCache
	npcRowsLoaded = true
	var _path := "res://Assets/Config/data/npcs.json"
	if FileAccess.file_exists(_path):
		var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(_path))
		if _parsed is Array:
			npcRowsCache = _parsed
	return npcRowsCache


# 某个 NPC 有关系的全部对象 id（从运行时关系值里取非零轴的）
func RelationTargets(npcId: String) -> Array:
	var _out: Array = []
	if npcId.is_empty() or not RELATION_MGR.IsLive():
		return _out
	var _snap: Dictionary = RELATION_MGR.Instance.Snapshot(npcId)
	for _targetId in _snap.keys():
		var _board: Variant = _snap[_targetId]
		if not (_board is Dictionary):
			continue
		# 只要有一根轴不为 0 就算有关系
		var _hasValue := false
		for _axis in (_board as Dictionary).keys():
			if not is_zero_approx(float((_board as Dictionary)[_axis])):
				_hasValue = true
				break
		if _hasValue:
			_out.append(str(_targetId))
	_out.sort()
	return _out


# 左侧点了一个 NPC
func OnNpcPicked(index: int) -> void:
	if index < 0 or index >= npcList.item_count:
		return
	currentNpcId = str(npcList.get_item_metadata(index))
	currentTargetId = ""
	zoom = 1.0
	pan = Vector2.ZERO
	RefreshGraph()
	RefreshDetail()


# 刷新关系图
func RefreshGraph() -> void:
	nodeRects.clear()
	if graph != null:
		graph.queue_redraw()
	RefreshDetail()


# 只重画关系图（滚轮缩放 / 拖拽平移用），不重新读取数值文本
func RedrawGraph() -> void:
	nodeRects.clear()
	if graph != null:
		graph.queue_redraw()


# 世界坐标 → 画布屏幕坐标：整张关系图以画布中心为原点，统一乘 zoom 再加 pan
func GraphPoint(local: Vector2) -> Vector2:
	var _center := graph.size * 0.5 if graph != null else Vector2.ZERO
	return _center + pan + local * zoom


# 世界坐标矩形 → 画布屏幕矩形
func GraphRect(local: Rect2) -> Rect2:
	return Rect2(GraphPoint(local.position), local.size * zoom)


# 画关系图：整张图按世界坐标布局（不随 zoom 变形），再统一做缩放 + 平移
func DrawGraph() -> void:
	nodeRects.clear()
	if graph == null:
		return
	var _size := graph.size
	if currentNpcId.is_empty():
		graph.draw_string(ThemeDB.fallback_font, Vector2(16, 28), "左侧选一个 NPC 看关系", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.7, 0.75, 0.85))
		return
	# 世界坐标布局：自己节点在左，关联 NPC 在右竖排（间距与尺寸不乘 zoom，整体由 GraphRect 缩放）
	var _selfRect := GraphRect(Rect2(Vector2(-240.0, -26.0), Vector2(140.0, 52.0)))
	nodeRects[currentNpcId] = _selfRect
	# 关联 NPC 列表
	var _targets: Array = RelationTargets(currentNpcId)
	if _targets.is_empty():
		graph.draw_string(ThemeDB.fallback_font, Vector2(16, 28), "这个 NPC 还没有任何关系值", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.7, 0.75, 0.85))
	# 右侧竖排
	var _gap := 70.0
	var _total := float(_targets.size()) * _gap
	var _startY := -_total * 0.5
	for _i in range(_targets.size()):
		var _targetId := str(_targets[_i])
		var _local := Rect2(Vector2(100.0, _startY + float(_i) * _gap), Vector2(140.0, 44.0))
		var _rect := GraphRect(_local)
		nodeRects[_targetId] = _rect
		# 连线：从自己右边缘到目标左边缘
		var _from := Vector2(_selfRect.end.x, _selfRect.get_center().y)
		var _to := Vector2(_rect.position.x, _rect.get_center().y)
		var _highlight := _targetId == currentTargetId
		var _color := Color(0.95, 0.78, 0.35) if _highlight else Color(0.42, 0.52, 0.68)
		graph.draw_line(_from, _to, _color, (2.0 if _highlight else 1.4) * clampf(zoom, 0.6, 2.0), true)
		# 线中点写最主要的轴数值
		var _mainAxis := MainAxisOf(currentNpcId, _targetId)
		if not _mainAxis.is_empty():
			var _mid := (_from + _to) * 0.5
			graph.draw_string(ThemeDB.fallback_font, _mid - Vector2(24, 4) * zoom,
				"%s %s" % [_mainAxis["label"], _mainAxis["value"]],
				HORIZONTAL_ALIGNMENT_LEFT, -1, int(maxf(roundf(12.0 * zoom), 1.0)), _color)
	# 目标节点
	for _i in range(_targets.size()):
		var _targetId := str(_targets[_i])
		var _rect: Rect2 = nodeRects[_targetId]
		var _fill := Color(0.22, 0.26, 0.34) if _targetId != currentTargetId else Color(0.36, 0.30, 0.14)
		graph.draw_rect(_rect, _fill, true)
		graph.draw_rect(_rect, Color(0.55, 0.62, 0.75), false, 1.2)
		graph.draw_string(ThemeDB.fallback_font, _rect.position + Vector2(8, 20) * zoom,
			NpcLabel(_targetId), HORIZONTAL_ALIGNMENT_LEFT, int(maxf(_rect.size.x - 12.0 * zoom, 1.0)),
			int(maxf(roundf(12.0 * zoom), 1.0)), Color(0.92, 0.93, 0.96))
	# 自己节点最后画, 压在上面
	graph.draw_rect(_selfRect, Color(0.18, 0.34, 0.28), true)
	graph.draw_rect(_selfRect, Color(0.45, 0.80, 0.62), false, 1.6)
	graph.draw_string(ThemeDB.fallback_font, _selfRect.position + Vector2(8, 20) * zoom,
		NpcLabel(currentNpcId), HORIZONTAL_ALIGNMENT_LEFT, int(maxf(_selfRect.size.x - 12.0 * zoom, 1.0)),
		int(maxf(roundf(13.0 * zoom), 1.0)), Color(0.95, 1.0, 0.96))
	# 缩放提示
	graph.draw_string(ThemeDB.fallback_font, Vector2(10, _size.y - 10),
		"缩放 %.2f" % zoom, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.55, 0.6, 0.7))


# 取两个 NPC 之间绝对值最大的那根轴，用于线上标注
func MainAxisOf(fromId: String, toId: String) -> Dictionary:
	if not RELATION_MGR.IsLive():
		return {}
	var _board: Dictionary = RELATION_MGR.Instance.Values(fromId, toId)
	var _best := ""
	var _bestAbs := -1.0
	for _axis in _board.keys():
		var _value := float(_board[_axis])
		if absf(_value) > _bestAbs:
			_bestAbs = absf(_value)
			_best = str(_axis)
	if _best.is_empty():
		return {}
	return {"label": AxisLabel(_best), "value": _fmt(_board[_best])}


# 轴中文名，从关系规则表取
func AxisLabel(axis: String) -> String:
	# 关系服务的规则表里就有中文名, 优先用它（不依赖 DataMgr）
	if RELATION_MGR.IsLive() and RELATION_MGR.Instance.has_method("AxisLabel"):
		var _label := str(RELATION_MGR.Instance.AxisLabel(axis))
		if not _label.is_empty() and _label != axis:
			return _label
	return axis


# 数值显示：去掉多余小数
func _fmt(value: Variant) -> String:
	var _v := float(value)
	if is_equal_approx(_v, roundf(_v)):
		return str(int(roundf(_v)))
	return "%.2f" % _v


# 以光标位置为中心缩放整张关系图（世界坐标布局不变，只改 zoom/pan，像镜头拉近拉远）
func ZoomGraphAt(pos: Vector2, newZoom: float) -> void:
	var _z := clampf(newZoom, 0.4, 3.0)
	if graph == null or is_equal_approx(_z, zoom):
		return
	var _center := graph.size * 0.5
	# 保持光标下的图内点位置不变：光标 = center + pan + local * zoom
	var _rel := pos - _center - pan
	pan = pos - _center - _rel * (_z / zoom)
	zoom = _z
	RedrawGraph()


# 关系图输入：滚轮缩放 / 拖动平移 / 点击选节点
func OnGraphInput(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var _mb := event as InputEventMouseButton
		if _mb.button_index == MOUSE_BUTTON_WHEEL_UP and _mb.pressed:
			ZoomGraphAt(_mb.position, zoom * 1.12)
			graph.accept_event()
		elif _mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and _mb.pressed:
			ZoomGraphAt(_mb.position, zoom / 1.12)
			graph.accept_event()
		elif _mb.button_index == MOUSE_BUTTON_LEFT:
			if _mb.pressed:
				# 先判是不是点在某个节点上
				var _hit := NodeAt(_mb.position)
				if not _hit.is_empty() and _hit != currentNpcId:
					currentTargetId = _hit
					RefreshGraph()
					return
				dragging = true
				dragLast = _mb.position
			else:
				dragging = false
	elif event is InputEventMouseMotion and dragging:
		pan += (event as InputEventMouseMotion).relative
		RedrawGraph()


# 命中测试：返回点到的 NPC id
func NodeAt(pos: Vector2) -> String:
	for _npcId in nodeRects.keys():
		if (nodeRects[_npcId] as Rect2).has_point(pos):
			return str(_npcId)
	return ""


# 刷新右侧详情：当前 NPC 对选中目标的所有关系轴
func RefreshDetail() -> void:
	if detail == null:
		return
	if currentNpcId.is_empty():
		detail.text = "左侧选一个 NPC"
		return
	var _lines: Array = []
	_lines.append("[b]%s[/b] → %s" % [NpcLabel(currentNpcId),
		NpcLabel(currentTargetId) if not currentTargetId.is_empty() else "（未选目标）"])
	if currentTargetId.is_empty():
		_lines.append("")
		_lines.append("点关系图右侧的节点看详细数值")
		detail.text = "\n".join(_lines)
		return
	var _board: Dictionary = RELATION_MGR.Instance.Values(currentNpcId, currentTargetId)
	if _board.is_empty():
		_lines.append("（没有关系值）")
	else:
		for _axis in _board.keys():
			_lines.append("%s：%s" % [AxisLabel(str(_axis)), _fmt(_board[_axis])])
	# 反向关系也列出来, 方便看是否单向
	_lines.append("")
	_lines.append("[b]反向（%s → %s）[/b]" % [NpcLabel(currentTargetId), NpcLabel(currentNpcId)])
	var _reverse: Dictionary = RELATION_MGR.Instance.Values(currentTargetId, currentNpcId)
	if _reverse.is_empty():
		_lines.append("（没有关系值）")
	else:
		for _axis in _reverse.keys():
			_lines.append("%s：%s" % [AxisLabel(str(_axis)), _fmt(_reverse[_axis])])
	detail.text = "\n".join(_lines)
