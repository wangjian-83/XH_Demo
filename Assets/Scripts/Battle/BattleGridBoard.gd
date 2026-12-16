class_name BattleGridBoard
extends Control

# 等距菱形方格战场: 只画地形与高亮, 棋子是子节点, 点击换算回格子坐标 .

# 格子左键 .
signal CellClicked(cell: Vector2i)
# 格子右键 .
signal CellRightClicked(cell: Vector2i)

# 格宽 .
const TW := 88.0
# 格高 .
const TH := 44.0
# 棋子脚本 .
const TOKEN_SCRIPT := preload("res://Assets/Scripts/Battle/BattleUnitToken.gd")
# 高亮层脚本 .
const OVERLAY_SCRIPT := preload("res://Assets/Scripts/Battle/BattleOverlay.gd")
# 飘字场景 .
const FLOAT_SCENE := preload("res://Assets/Resources/Prefab/Battle/FloatText.tscn")
# 同一目标同时飘字时的纵向间隔 .
const FLOAT_STACK_GAP := 40.0
# 棋盘逻辑 .
@warning_ignore("shadowed_global_identifier")
# 预加载棋盘几何脚本 .
const BATTLE_BOARD_LOGIC := preload("res://Assets/Scripts/Battle/BattleBoardLogic.gd")

# 棋盘底色甲 .
const COLOR_TILE_A := Color("3f5b34")
# 棋盘底色乙 .
const COLOR_TILE_B := Color("47663a")
# 棋盘格边 .
const COLOR_TILE_EDGE := Color(0.08, 0.12, 0.07, 0.55)
# 可移动格填充 .
const COLOR_MOVE := Color(0.30, 0.55, 0.95, 0.25)
# 目标格填充 .
const COLOR_TARGET_FILL := Color(0.40, 0.95, 0.55, 0.22)
# 目标格边 .
const COLOR_TARGET_EDGE := Color(0.45, 1.0, 0.60, 0.95)
# 当前行动色 .
const COLOR_CURRENT := Color("e8c77a")
# 当前可移动色 .
const COLOR_CURRENT_MOVE := Color("5cf08c")
# 悬停色 .
const COLOR_HOVER := Color(1, 1, 1, 0.85)
# 选中格填充 .
const COLOR_SELECT_FILL := Color(0.60, 0.34, 0.96, 0.45)
# 选中格边 .
const COLOR_SELECT_EDGE := Color(0.82, 0.55, 1.0, 1.0)

# 同一目标/格子的活跃飘字，按出现顺序纵向叠加 .
var floatStacks: Dictionary = {}
# 可移动格 .
var MoveCells: Dictionary = {}
# 目标格 .
var TargetCells: Dictionary = {}
# 选中格 .
var SelectedCells: Dictionary = {}
# 目标整块标红格 .
var TargetRedCells: Dictionary = {}
# 目标占地列表 .
var TargetFootprints: Array = []
# 当前占地格 .
var CurrentCells: Dictionary = {}
# 当前占地色 .
var CurrentColor := COLOR_CURRENT
# 悬停格 .
var HoverCell := Vector2i(-1, -1)
# 是否悬停预览 .
var HoverPreview := false
# 按下格 .
var pressCell := Vector2i(-1, -1)

# uid 到棋子 .
var tokens: Dictionary = {}
# uid 到占地尺寸 .
var tokenSizes: Dictionary = {}
# uid 到占地信息 .
var unitFootprints: Dictionary = {}
# 高亮层 .
var overlay: Control


# 建高亮层并接尺寸变化 .
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	resized.connect(OnResized)
	overlay = OVERLAY_SCRIPT.new()
	overlay.set("Board", self)
	add_child(overlay)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	queue_redraw()


# 尺寸变化时重绘并重排棋子 .
func OnResized() -> void:
	queue_redraw()
	if overlay != null and is_instance_valid(overlay):
		overlay.queue_redraw()
	RepositionTokens()


# 按占地重新落位所有棋子 .
func RepositionTokens() -> void:
	# 逐个棋子重新落位 .
	for _rawUid in tokens.keys():
		# 该棋子节点 .
		var _token: Control = tokens[_rawUid]
		if _token == null or not is_instance_valid(_token):
			continue
		# 该单位当前占地 .
		var _foot: Dictionary = unitFootprints.get(_rawUid, {})
		if _foot.is_empty():
			continue
		# 占地锚点 .
		var _anchor: Vector2i = _foot.get("anchor", Vector2i(-1, -1))
		# 占地尺寸 .
		var _size: Vector2i = _foot.get("size", Vector2i(1, 1))
		_token.position = TokenPositionFor(_anchor, _size)
		_token.z_index = ZFor(_anchor, _size)


# 刷新高亮层 .
func RedrawOverlay() -> void:
	if overlay != null and is_instance_valid(overlay):
		overlay.queue_redraw()


# 清掉悬停 .
func ClearHover() -> void:
	if HoverCell.x < 0:
		return
	HoverCell = Vector2i(-1, -1)
	queue_redraw()
	RedrawOverlay()
	RefreshTargetOutline()


# 刷新金红白描边与目标整块标红 .
func RefreshTargetOutline() -> void:
	# 选中格命中的目标 uid 集合 .
	var _selectedUids: Dictionary = {}
	# 遍历选中格 .
	for _rawCell in SelectedCells.keys():
		CollectTargetUid(_rawCell, _selectedUids)
	# 悬停格上的单位 uid .
	var _hoverUid := UnitUidAt(HoverCell)
	# 需要标红的格子集合 .
	var _redCells: Dictionary = {}
	if not _hoverUid.is_empty() and IsTargetUid(_hoverUid):
		AddFootprintCells(_hoverUid, _redCells)
	# 选中目标整块标红 .
	for _rawUid in _selectedUids.keys():
		AddFootprintCells(str(_rawUid), _redCells)
	TargetRedCells = _redCells
	# 当前行动单位的 uid .
	var _currentUid := UidForCells(CurrentCells.keys())
	# 遍历棋子刷新描边 .
	for _rawUid in tokens.keys():
		# 该棋子节点 .
		var _token: Control = tokens[_rawUid]
		if _token == null or not is_instance_valid(_token) or not _token.has_method("SetOutlineMode"):
			continue
		# 棋子的 uid 文本 .
		var _uid := str(_rawUid)
		# 描边模式, 空表示无描边 .
		var _mode := ""
		if _selectedUids.has(_uid):
			_mode = "red"
		elif _uid == _currentUid:
			_mode = "gold"
		elif _uid == _hoverUid:
			_mode = "white"
		_token.call("SetOutlineMode", _mode)
	RedrawOverlay()


# 是否目标 uid .
func IsTargetUid(uid: String) -> bool:
	# 逐个目标条目比对 uid .
	for _entry in TargetFootprints:
		if str((_entry as Dictionary).get("uid", "")) == uid:
			return true
	return false


# 把单位的占地格写进字典 .
func AddFootprintCells(uid: String, cells: Dictionary) -> void:
	# 单位的占地信息 .
	var _foot: Dictionary = unitFootprints.get(uid, {})
	if _foot.is_empty():
		return
	# 占地锚点 .
	var _anchor: Vector2i = _foot.get("anchor", Vector2i(-1, -1))
	# 占地尺寸 .
	var _size: Vector2i = _foot.get("size", Vector2i(1, 1))
	# 逐格写入字典 .
	for _cell in BATTLE_BOARD_LOGIC.FootprintCells(_anchor, _size):
		cells[_cell] = true


# 用高亮格子反查单位 .
func UidForCells(cells: Array) -> String:
	return BATTLE_BOARD_LOGIC.UidForCells(cells, unitFootprints)


# 收集格子上的目标 uid .
func CollectTargetUid(cell: Vector2i, uids: Dictionary) -> void:
	# 该格命中的目标 uid .
	var _targetUid := BATTLE_BOARD_LOGIC.TargetUidAt(cell, TargetFootprints)
	if not _targetUid.is_empty():
		uids[_targetUid] = true


# 格子上的单位 uid .
func UnitUidAt(cell: Vector2i) -> String:
	return BATTLE_BOARD_LOGIC.UnitUidAt(cell, unitFootprints)


# 格子中心 .
func CellCenter(cell: Vector2i) -> Vector2:
	return BATTLE_BOARD_LOGIC.CellCenter(cell, Origin(), TW, TH)


# 设置可移动格 .
func SetMoveCells(cells: Dictionary) -> void:
	MoveCells = cells
	queue_redraw()


# 设置目标格 .
func SetTargetCells(cells: Dictionary) -> void:
	TargetCells = cells
	if TargetCells.is_empty():
		HoverPreview = false
	queue_redraw()
	RedrawOverlay()


# 选点阶段让攻击点跟随鼠标, 打开时生效 .
func SetHoverPreview(on: bool) -> void:
	HoverPreview = on
	RedrawOverlay()


# 设置目标占地列表 .
func SetTargetFootprints(list: Array) -> void:
	TargetFootprints = list
	queue_redraw()
	RedrawOverlay()
	RefreshTargetOutline()


# 设置选中格 .
func SetSelectedCells(cells: Array) -> void:
	SelectedCells = {}
	# 逐格标记选中 .
	for _cell in cells:
		SelectedCells[_cell] = true
	queue_redraw()
	RedrawOverlay()
	RefreshTargetOutline()


# 设置当前占地格与颜色 .
func SetCurrentCells(cells: Array, color: Color = COLOR_CURRENT) -> void:
	CurrentCells = {}
	# 逐格标记当前行动占地 .
	for _cell in cells:
		CurrentCells[_cell] = true
	CurrentColor = color
	queue_redraw()
	RedrawOverlay()
	RefreshTargetOutline()


# 清空全部高亮 .
func ClearHighlights() -> void:
	# 依次清空移动, 目标, 选中, 当前与悬停状态 .
	MoveCells = {}
	TargetCells = {}
	SelectedCells = {}
	TargetFootprints = []
	CurrentCells = {}
	HoverPreview = false
	queue_redraw()
	RedrawOverlay()
	RefreshTargetOutline()


# 按单位列表重建棋子 .
func BuildTokens(units: Array) -> void:
	# 先释放旧棋子 .
	for _token in tokens.values():
		if is_instance_valid(_token):
			_token.queue_free()
	tokens.clear()
	tokenSizes.clear()
	unitFootprints.clear()
	# 逐单位建棋子 .
	for _unit in units:
		if float(_unit.get("hp", 0.0)) <= 0.0:
			continue
		# 新建棋子节点 .
		var _token: Control = TOKEN_SCRIPT.new()
		add_child(_token)
		_token.call("Setup", _unit)
		# 单位 uid .
		var _uid := str(_unit.get("uid", ""))
		# 单位锚点格 .
		var _cell: Vector2i = _unit.get("pos", Vector2i(-1, -1))
		# 单位占地尺寸 .
		var _size := UnitSize(_unit)
		tokenSizes[_uid] = _size
		unitFootprints[_uid] = {"anchor": _cell, "size": _size}
		_token.position = UnitTokenPosition(_unit)
		_token.z_index = ZFor(_cell, _size)
		tokens[_uid] = _token


# 按单位列表刷新棋子 .
func UpdateTokens(units: Array) -> void:
	# 逐单位刷新棋子 .
	for _unit in units:
		# 单位 uid .
		var _uid := str(_unit.get("uid", ""))
		# 找到对应棋子 .
		var _token: Control = tokens.get(_uid)
		if _token == null or not is_instance_valid(_token):
			continue
		_token.call("UpdateFrom", _unit)
		if float(_unit.get("hp", 0.0)) <= 0.0:
			unitFootprints.erase(_uid)
			continue
		# 单位锚点格 .
		var _cell: Vector2i = _unit.get("pos", Vector2i(-1, -1))
		# 单位占地尺寸 .
		var _size := UnitSize(_unit)
		tokenSizes[_uid] = _size
		unitFootprints[_uid] = {"anchor": _cell, "size": _size}
		_token.position = UnitTokenPosition(_unit)
		_token.z_index = ZFor(_cell, _size)


# 取棋子位置 .
func TokenPosition(uid: String) -> Vector2:
	# 按 uid 取棋子 .
	var _token: Control = tokens.get(uid)
	return _token.position if _token != null and is_instance_valid(_token) else size * 0.5


# 沿路径播放移动动画 .
func AnimateMove(uid: String, path: Array) -> void:
	# 按 uid 取棋子 .
	var _token: Control = tokens.get(uid)
	if _token == null or not is_instance_valid(_token) or path.size() < 2:
		return
	# 走位用到的占地尺寸 .
	var _size: Vector2i = tokenSizes.get(uid, Vector2i(1, 1))
	# 逐格补间移动 .
	var _tween := create_tween()
	# 跳过起点, 逐格推进 .
	for _i in range(1, path.size()):
		# 当前要到达的格子 .
		var _cell: Vector2i = path[_i]
		_tween.tween_property(_token, "position", TokenPositionFor(_cell, _size), 0.12)
	await _tween.finished
	# 终点格 .
	var _last: Vector2i = path[path.size() - 1]
	_token.z_index = ZFor(_last, _size)


# 棋子头顶飘字 .
func SpawnFloat(uid: String, text: String, color: Color, big: bool = false) -> void:
	# 按棋子分组的飘字栈键 .
	var _stackKey := "u:" + uid
	# 该棋子的有效飘字列表 .
	var _stack := FloatStackNodes(_stackKey)
	# 实例化飘字节点 .
	var _node := FLOAT_SCENE.instantiate()
	add_child(_node)
	# 棋子当前位置 .
	var _anchor := TokenPosition(uid)
	# 头顶偏移加叠层间隔 .
	var _offset := BATTLE_BOARD_LOGIC.FloatOffset(BattleUnitToken.TOKEN_SIZE) \
		+ Vector2(0.0, -FLOAT_STACK_GAP * float(_stack.size()))
	_node.position = _anchor + _offset
	_node.z_index = 4000
	_node.call("Play", text, color, big)
	# 记入栈并接动画结束回调 .
	_stack.append(_node)
	floatStacks[_stackKey] = _stack
	_node.connect("Finished", func() -> void:
		RemoveFloatNode(_stackKey, _node)
		_node.queue_free(), CONNECT_ONE_SHOT)


# 格子中心飘字 .
func SpawnFloatAt(cell: Vector2i, text: String, color: Color, big: bool = false) -> void:
	# 按格子分组的飘字栈键 .
	var _stackKey := "c:%d:%d" % [cell.x, cell.y]
	# 该格子的有效飘字列表 .
	var _stack := FloatStackNodes(_stackKey)
	# 实例化飘字节点 .
	var _node := FLOAT_SCENE.instantiate()
	add_child(_node)
	# 格子偏移加叠层间隔 .
	var _offset := BATTLE_BOARD_LOGIC.FloatCellOffset() \
		+ Vector2(0.0, -FLOAT_STACK_GAP * float(_stack.size()))
	_node.position = CellCenter(cell) + _offset
	_node.z_index = 4000
	_node.call("Play", text, color, big)
	# 记入栈并接动画结束回调 .
	_stack.append(_node)
	floatStacks[_stackKey] = _stack
	_node.connect("Finished", func() -> void:
		RemoveFloatNode(_stackKey, _node)
		_node.queue_free(), CONNECT_ONE_SHOT)


# 取某组有效飘字并清掉失效节点 .
func FloatStackNodes(stackKey: String) -> Array:
	# 该组已记录的节点 .
	var _nodes: Array = floatStacks.get(stackKey, []) as Array
	# 过滤后的有效节点 .
	var _valid: Array = []
	# 逐个检查节点是否还在 .
	for _node in _nodes:
		if is_instance_valid(_node):
			_valid.append(_node)
	floatStacks[stackKey] = _valid
	return _valid


# 飘字结束后从组里摘掉该节点 .
func RemoveFloatNode(stackKey: String, node: Node) -> void:
	# 该组已记录的节点 .
	var _nodes: Array = floatStacks.get(stackKey, []) as Array
	_nodes.erase(node)
	floatStacks[stackKey] = _nodes


# 受击闪白 .
func FlashToken(uid: String) -> void:
	# 按 uid 取棋子 .
	var _token: Control = tokens.get(uid)
	if _token != null and is_instance_valid(_token):
		_token.call("PlayHit")


# 突进 .
func Lunge(uid: String, fromCell: Vector2i, toCell: Vector2i) -> void:
	# 按 uid 取棋子 .
	var _token: Control = tokens.get(uid)
	if _token == null or not is_instance_valid(_token):
		return
	# 起点到终点中心的单位方向 .
	var _direction := BATTLE_BOARD_LOGIC.Direction(CellCenter(fromCell), CellCenter(toCell))
	_token.call("PlayLunge", _direction)


# 移除棋子, 淡出后再摘引用 .
func KillToken(uid: String) -> void:
	# 按 uid 取棋子 .
	var _token: Control = tokens.get(uid)
	if _token != null and is_instance_valid(_token):
		_token.call("SetDead")
		# 淡出释放后再摘引用, 让同次结算的飘字还能落上去 .
		_token.tree_exiting.connect(func() -> void:
			tokens.erase(uid)
			tokenSizes.erase(uid))
	else:
		tokens.erase(uid)
		tokenSizes.erase(uid)
	unitFootprints.erase(uid)


# 单位数据到棋子位置 .
func UnitTokenPosition(unit: Dictionary) -> Vector2:
	# 单位锚点格 .
	var _anchor: Vector2i = unit.get("pos", Vector2i(-1, -1))
	return TokenPositionFor(_anchor, UnitSize(unit))


# 锚点与尺寸到棋子位置 .
func TokenPositionFor(anchor: Vector2i, size: Vector2i) -> Vector2:
	return BATTLE_BOARD_LOGIC.TokenPosition(anchor, size, Origin(), TW, TH, BattleUnitToken.TOKEN_SIZE)


# 整块占地的像素中心，测试也会调用它。
func BlockCenter(anchor: Vector2i, size: Vector2i) -> Vector2:
	return BATTLE_BOARD_LOGIC.BlockCenter(anchor, size, Origin(), TW, TH)


# 单位占地尺寸 .
func UnitSize(unit: Dictionary) -> Vector2i:
	return BATTLE_BOARD_LOGIC.UnitSize(unit)


# 层序 .
func ZFor(anchor: Vector2i, size: Vector2i) -> int:
	return BATTLE_BOARD_LOGIC.ZFor(anchor, size)


# 棋盘原点 .
func Origin() -> Vector2:
	return BATTLE_BOARD_LOGIC.BoardOrigin(size, BattleModelDefine.COLS, BattleModelDefine.ROWS, TW, TH)


# 画地形与高亮 .
func _draw() -> void:
	# 遍历棋盘列 .
	for _x in range(BattleModelDefine.COLS):
		# 遍历棋盘行 .
		for _y in range(BattleModelDefine.ROWS):
			DrawTile(Vector2i(_x, _y))
	# 画可移动格高亮 .
	for _rawCell in MoveCells.keys():
		# 格子坐标 .
		var _cell: Vector2i = _rawCell
		DrawCellOverlay(_cell, COLOR_MOVE, Color(0.55, 0.75, 1.0, 0.75), 1.0)
	# 画目标格填充 .
	for _rawCell in TargetCells.keys():
		# 格子坐标 .
		var _cell: Vector2i = _rawCell
		DrawCellOverlay(_cell, COLOR_TARGET_FILL, Color(0, 0, 0, 0), 0.0, 0.86)
	if HoverCell.x >= 0:
		DrawCellOverlay(HoverCell, Color(0, 0, 0, 0), COLOR_HOVER, 1.5)


# 画一个地形格 .
func DrawTile(cell: Vector2i) -> void:
	# 该格深浅底色 .
	var _color := BATTLE_BOARD_LOGIC.TileColor(cell, COLOR_TILE_A, COLOR_TILE_B)
	DrawCellOverlay(cell, _color, COLOR_TILE_EDGE, 1.0)


# 画一格填充与边框 .
func DrawCellOverlay(cell: Vector2i, fill: Color, border: Color, borderWidth: float, inset: float = 1.0) -> void:
	# 格子中心 .
	var _center := CellCenter(cell)
	# 菱形四顶点 .
	var _points := BATTLE_BOARD_LOGIC.DiamondPoints(_center, TW, TH, inset)
	if fill.a > 0.0:
		draw_colored_polygon(_points, fill)
	if border.a > 0.0:
		draw_polyline(PackedVector2Array([_points[0], _points[1], _points[2], _points[3], _points[0]]), border, borderWidth)


# 屏幕坐标反查格子 .
func CellAt(local: Vector2) -> Vector2i:
	return BATTLE_BOARD_LOGIC.CellAt(local, Origin(), BattleModelDefine.COLS, BattleModelDefine.ROWS, TW, TH)


# 处理悬停与左右键 .
func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		# 鼠标所在格子 .
		var _cell := CellAt((event as InputEventMouseMotion).position)
		if _cell != HoverCell:
			HoverCell = _cell
			queue_redraw()
			RedrawOverlay()
			RefreshTargetOutline()
		return
	if event is InputEventMouseButton:
		# 转为鼠标按键事件 .
		var _button := event as InputEventMouseButton
		# 按键所在格子 .
		var _cell := CellAt(_button.position)
		if _button.button_index == MOUSE_BUTTON_LEFT:
			if _button.pressed:
				# 按下先出攻击点预览, 抬手才触发 .
				if _cell.x >= 0:
					pressCell = _cell
					if _cell != HoverCell:
						HoverCell = _cell
						queue_redraw()
						RedrawOverlay()
						RefreshTargetOutline()
					accept_event()
			# 抬手时触发左键点击 .
			elif pressCell.x >= 0:
				pressCell = Vector2i(-1, -1)
				CellClicked.emit(_cell)
				ClearHover()
				accept_event()
		# 右键按下直接触发 .
		elif _button.button_index == MOUSE_BUTTON_RIGHT and _button.pressed and _cell.x >= 0:
			CellRightClicked.emit(_cell)
			accept_event()
