extends UIView

# 心法面板：左侧心法列表，右侧节点树，全部手摆 Control，不套布局容器。
# 修炼：选中节点后读条 1.5 秒，按该心法成功率掷骰；成功该节点 +1 层，成功率降 3~5，下限 1。
# 重置：清空该心法所有节点层数，成功率回 100。

const NODE_CANVAS := preload("res://Assets/Scripts/UI/views/HeartNodeCanvas.gd")
# 心法定义表 读心法列表与节点树 .
const HEART_DEFINE := preload("res://Assets/Scripts/Data/HeartMethodDefine.gd")
# 滚动视口组件 .
const SCROLL_VIEW := preload("res://Assets/Scripts/UI/ScrollView.gd")
# 面板拖动组件 .
const PANEL_DRAG := preload("res://Assets/Scripts/UI/PanelDrag.gd")
# 挖掘同款读条面板 .
const GATHER_LOADING_SCENE := "res://Assets/Resources/UI/World/GatherLoading.tscn"

# 金色 选中与强调 .
const C_GOLD := ConstDefine.COLOR_GOLD
# 正文颜色 .
const C_TEXT := ConstDefine.COLOR_TEXT
# 灰色 提示与未选中 .
const C_MUTED := ConstDefine.COLOR_MUTED
# 面板与按钮底色 .
const C_PANEL2 := ConstDefine.COLOR_PANEL_2
# 默认边框色 .
const C_BORDER := ConstDefine.COLOR_BORDER

# 行高与行距 .
const ROW_H := 52.0
# 相邻行间距 .
const ROW_GAP := 4.0
# 成功率上下限与每次成功的降幅 .
const RATE_START := 100.0
# 成功率下限 .
const RATE_MIN := 1.0
# 每次成功最少降幅 .
const RATE_DROP_MIN := 3.0
# 每次成功最多降幅 .
const RATE_DROP_MAX := 5.0
# 修炼读条秒数 .
const CULTIVATE_SECONDS := 1.5
# 重置二次确认窗口 .
const RESET_CONFIRM_SECONDS := 3.0
# 描述框字号与最小字号，节点半宽 .
const DESC_FONT_SIZE := 13
# 描述框最小字号 .
const DESC_FONT_MIN := 9
# 节点方块半宽 用来给描述框让位 .
const DESC_NODE_HALF := 28.0
# 每角色已掌握心法上限（与 MetaService.MAX_HEART_METHODS 一致） .
const MAX_HEARTS := 10

# 面板底板 .
@onready var board: Panel = %Board
# 四边拖动条 .
@onready var dragStrips: Array = [%DragTop, %DragBottom, %DragLeft, %DragRight]
# 顶部成功率文字 .
@onready var rateLabel: Label = %RateLabel
# 右侧节点树标题 .
@onready var treeTitle: Label = %TreeTitle
# 已激活节点计数 .
@onready var treeActivated: Label = %TreeActivated
# 关闭按钮 .
@onready var closeButton: Button = %CloseButton
# 修炼按钮 .
@onready var cultivateButton: Button = %CultivateButton
# 重置按钮 .
@onready var resetButton: Button = %ResetButton
# 废弃按钮 .
@onready var abandonButton: Button = %AbandonButton
# 角色切换按钮 .
@onready var heroButton: Button = %HeroButton
# 左侧已掌握计数标题 .
@onready var leftCaption: Label = %LeftCaption
# 左侧列表视口容器 .
@onready var leftViewport: Control = %LeftViewport
# 右侧节点树视口容器 .
@onready var rightViewport: Control = %RightViewport
# 节点描述框底板 .
@onready var descPanel: Panel = %NodeDesc
# 节点描述框文本 .
@onready var descText: Label = %NodeDescText

# 面板拖动组件 .
var panelDrag = null
# 左侧滚动视口 .
var leftScroll = null
# 右侧滚动视口 .
var rightScroll = null
# 右侧节点画布 .
var canvas = null
# 左侧行按钮（只列当前角色已掌握的心法） .
var rows: Array = []
# 当前角色已掌握的心法定义列表（与 rows 一一对应） .
var shownHearts: Array = []
# 当前角色与可选角色表（队伍顺序在前） .
var heroId := ""
# 可选角色 id 列表 .
var heroIds: Array = []
# 当前选中心法下标（shownHearts 下标，-1 = 没有可显示的心法） .
var selected := -1
# 按下行时的滚动偏移，用来区分点击和拖动 .
var pressOffset := 0.0
# 当前心法进度副本：rate / nodes .
var progress: Dictionary = {}
# 是否正在读条 .
var cultivating := false
# 读条面板（挖掘同款） .
var gatherLoading: Control = null
# 重置待确认剩余秒数，>0 表示已点过一次 .
var resetConfirmLeft := 0.0
# 修炼判定用随机数 .
var rng := RandomNumberGenerator.new()


# 打开面板时装配样式 交互 列表与节点树 .
func OnOpen() -> void:
	rng.randomize()
	# 套用关闭键 操作按钮与描述框样式 .
	StyleCloseButton()
	StyleActionButtons()
	StyleDescPanel()
	EnsureGatherLoading()
	# 连接关闭 修炼 重置 废弃 角色切换按钮 .
	closeButton.pressed.connect(func() -> void: Close())
	cultivateButton.pressed.connect(OnCultivatePressed)
	resetButton.pressed.connect(OnResetPressed)
	abandonButton.pressed.connect(OnAbandonPressed)
	heroButton.pressed.connect(OnHeroPressed)
	# 组装角色列表 左侧心法列表与右侧节点树 .
	BuildHeroList()
	BuildLeftList()
	BuildTree()
	# 挂上面板拖动组件并开启每帧刷新 .
	panelDrag = PANEL_DRAG.new()
	add_child(panelDrag)
	panelDrag.Setup(board, board, self, dragStrips)
	set_process(true)


# 角色列表：队伍顺序优先，其余已拥有角色跟随 .
func BuildHeroList() -> void:
	heroIds = []
	if MetaMgr.IsLive():
		# 养成模块实例 .
		var _meta = MetaMgr.Instance
		# 先按队伍顺序收集已拥有角色 .
		for _raw in _meta.Team():
			# 队伍中的角色 id .
			var _id := str(_raw)
			if _meta.OwnsHero(_id) and not heroIds.has(_id):
				heroIds.append(_id)
		# 再补上其余已拥有角色 .
		for _raw in _meta.OwnedHeroIds():
			# 已拥有角色 id .
			var _id := str(_raw)
			if not heroIds.has(_id):
				heroIds.append(_id)
	if heroIds.is_empty():
		heroIds.append("剑客")
	heroId = str(heroIds[0])


# 当前角色已掌握的心法（按心法表顺序） .
func ComputeShownHearts() -> Array:
	# 该角色已掌握的心法名列表 .
	var _learned: Array = MetaMgr.Instance.HeroHeartMethods(heroId) if MetaMgr.IsLive() else []
	# 按心法表顺序整理后的结果 .
	var _shown: Array = []
	# 按心法表顺序筛选已掌握的心法 .
	for _def in HEART_DEFINE.HEARTS:
		if _learned.has(str((_def as Dictionary).get("name", ""))):
			_shown.append(_def)
	return _shown


# 左侧列表：滚动视口 + 逐行手摆按钮（只列已掌握心法；未掌握的不显示） .
func BuildLeftList() -> void:
	if leftScroll == null:
		leftScroll = SCROLL_VIEW.new()
		leftScroll.name = "LeftScrollView"
		leftViewport.add_child(leftScroll)
		leftScroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		leftScroll.resized.connect(func() -> void: LayoutRows())
	shownHearts = ComputeShownHearts()
	rows = []
	# 滚动内容容器 .
	var _content: Control = leftScroll.GetContent()
	# 清空旧的行控件 .
	for _child in _content.get_children():
		_content.remove_child(_child)
		_child.queue_free()
	leftScroll.set("offsetY", 0.0)
	leftScroll.call("ClampOffset")
	pressOffset = 0.0
	if shownHearts.is_empty():
		# 没有已掌握心法时的空提示 .
		var _empty := AddRowLabel(_content, Vector2(4, 10), Vector2(188, 52),
			"未掌握任何心法\n用 NPC 或心法秘籍学习", 12, C_MUTED)
		_empty.name = "EmptyHint"
		leftScroll.SetContentHeight(64.0)
		SelectHeart(-1)
		return
	# 逐条已掌握心法生成行按钮 .
	for _i in range(shownHearts.size()):
		# 当前心法定义 .
		var _def: Dictionary = shownHearts[_i]
		# 行按钮 .
		var _row := Button.new()
		_row.name = "HeartRow%d" % _i
		_row.focus_mode = Control.FOCUS_NONE
		# 行仍可点选，同时把拖动事件放行给外层滚动视口 .
		_row.mouse_filter = Control.MOUSE_FILTER_PASS
		_row.position = Vector2(0, _i * (ROW_H + ROW_GAP))
		_row.size = Vector2(_content.size.x, ROW_H)
		_row.pressed.connect(SelectHeart.bind(_i))
		_row.button_down.connect(func() -> void: pressOffset = float(leftScroll.get("offsetY")))
		_content.add_child(_row)
		AddRowLabel(_row, Vector2(6, 8), Vector2(36, 36), str(_def.get("el", "")), 16, C_GOLD)
		# 心法名标签 .
		var _name := AddRowLabel(_row, Vector2(48, 6), Vector2(150, 22), str(_def.get("name", "")), 14, C_TEXT)
		_name.name = "HeartName"
		# 该心法的激活计数标签 .
		var _state := AddRowLabel(_row, Vector2(48, 28), Vector2(150, 20), "", 11, C_MUTED)
		_state.name = "State"
		rows.append(_row)
	leftScroll.SetContentHeight(shownHearts.size() * (ROW_H + ROW_GAP))
	LayoutRows()
	SelectHeart(clampi(selected, 0, shownHearts.size() - 1))


# 行宽度跟随视口宽度，右侧留出滚动条位置 .
func LayoutRows() -> void:
	if leftScroll == null:
		return
	# 滚动内容容器 .
	var _content: Control = leftScroll.GetContent()
	# 行宽等于内容宽减滚动条留白 .
	var _w := _content.size.x - 12.0
	# 逐行设置宽度 .
	for _row in rows:
		(_row as Button).size = Vector2(_w, ROW_H)


# 给行加一个手摆文字 .
func AddRowLabel(row: Control, pos: Vector2, box: Vector2, text: String, fontSize: int, color: Color) -> Label:
	# 新建标签 .
	var _label := Label.new()
	_label.position = pos
	_label.size = box
	_label.text = text
	_label.add_theme_font_size_override("font_size", fontSize)
	_label.add_theme_color_override("font_color", color)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(_label)
	return _label


# 当前心法名（没有已掌握心法时为 ""） .
func CurrentHeartName() -> String:
	if selected < 0 or selected >= shownHearts.size():
		return ""
	return str((shownHearts[selected] as Dictionary).get("name", ""))


# 当前角色是否已掌握某心法 .
func IsLearned(heartName: String) -> bool:
	if heartName.is_empty() or not MetaMgr.IsLive():
		return false
	return MetaMgr.Instance.HeroHeartMethods(heroId).has(heartName)


# 切换选中的心法，重载进度并重建右侧节点树；刚拖动过就只当滚动 .
func SelectHeart(index: int) -> void:
	if index < 0 or index >= shownHearts.size():
		selected = -1
		resetConfirmLeft = 0.0
		if descPanel != null:
			descPanel.visible = false
		progress = {"rate": RATE_START, "nodes": {}}
		# 清空所有行的选中样式 .
		for _i in range(rows.size()):
			StyleRow(rows[_i], false)
		treeTitle.text = "未掌握任何心法"
		# 重置右侧树标题并清空画布 .
		if canvas != null:
			canvas.SetTree({}, {})
			canvas.SetSelected(-1)
			OnRightResized()
		RefreshRowStates()
		RefreshHeader()
		return
	# 拖动过或正在读条时不切换 .
	if leftScroll != null and absf(float(leftScroll.get("offsetY")) - pressOffset) > 4.0:
		return
	if cultivating:
		return
	selected = index
	resetConfirmLeft = 0.0
	if descPanel != null:
		descPanel.visible = false
	# 当前选中的心法名 .
	var _name := CurrentHeartName()
	progress = LoadProgress(_name)
	# 刷新行选中样式 .
	for _i in range(rows.size()):
		StyleRow(rows[_i], _i == index)
	RefreshRowStates()
	treeTitle.text = "%s · 节点树" % _name
	if canvas != null:
		canvas.SetTree(HEART_DEFINE.TREES.get(_name, {}), progress.get("nodes", {}))
		canvas.SetSelected(-1)
		OnRightResized()
	RefreshHeader()


# 读该心法在当前角色名下的进度，缺键时按初始值 .
func LoadProgress(heartName: String) -> Dictionary:
	# 养成存档里的原始进度 .
	var _raw: Dictionary = MetaMgr.Instance.HeartProgress(heroId, heartName)
	# 整理后的节点层数字典 .
	var _nodes: Dictionary = {}
	if _raw.get("nodes") is Dictionary:
		# 逐键复制节点层数 .
		for _key in (_raw["nodes"] as Dictionary).keys():
			_nodes[str(_key)] = int((_raw["nodes"] as Dictionary)[_key])
	return {
		"rate": clampf(float(_raw.get("rate", RATE_START)), RATE_MIN, RATE_START),
		"nodes": _nodes,
	}


# 存盘当前角色的当前心法进度。
func SaveProgress() -> void:
	MetaMgr.Instance.UpdateHeartProgress(heroId, CurrentHeartName(), progress)


# 顶部角色按钮与左侧“已掌握”计数 .
func RefreshHeroHeader() -> void:
	if heroButton != null:
		heroButton.text = "角色：%s ▸" % HeroDisplayName()
	if leftCaption != null:
		# 该角色已掌握的心法数 .
		var _count := 0
		if MetaMgr.IsLive():
			_count = MetaMgr.Instance.HeroHeartMethods(heroId).size()
		leftCaption.text = "已掌握心法 · %d / %d" % [_count, MAX_HEARTS]


# 取当前角色的显示名 .
func HeroDisplayName() -> String:
	if DataMgr.IsLive():
		# 角色数据 .
		var _hero: Dictionary = DataMgr.Instance.Hero(heroId)
		if not _hero.is_empty():
			return str(_hero.get("name", heroId))
	return heroId


# 顶部成功率与按钮可用性 .
func RefreshHeader() -> void:
	rateLabel.text = "成功率 %d%%" % int(round(float(progress.get("rate", RATE_START))))
	# 当前选中节点下标 .
	var _picked := -1 if canvas == null else int(canvas.get("selected"))
	# 当前心法是否已掌握 .
	var _learned := IsLearned(CurrentHeartName())
	# 可修炼条件 不在读条 已掌握 选中且节点可修炼 .
	var _can := not cultivating and _learned and _picked >= 0 and bool(canvas.call("IsTrainable", _picked))
	cultivateButton.disabled = not _can
	cultivateButton.text = "修炼"
	# 按状态切换修炼按钮文字 .
	if cultivating:
		cultivateButton.text = "修炼中…"
	elif not _learned:
		cultivateButton.text = "未掌握"
	elif _picked >= 0 and bool(canvas.call("IsBase", _picked)):
		cultivateButton.text = "默认开启"
	elif _picked >= 0 and bool(canvas.call("IsFull", _picked)):
		cultivateButton.text = "已满层"
	# 刷新已激活计数与重置 废弃按钮状态 .
	treeActivated.text = "已激活 %d / %d" % [ActivatedCount(), canvas.get("nodes").size() if canvas != null else 0]
	resetButton.text = "确认重置" if resetConfirmLeft > 0.0 else "重置"
	resetButton.disabled = cultivating or not _learned
	abandonButton.disabled = cultivating or not _learned
	RefreshHeroHeader()


# 已激活节点数：根节点默认开启，加上已修炼层数 > 0 的节点 .
func ActivatedCount() -> int:
	if not IsLearned(CurrentHeartName()):
		return 0
	# 已激活节点计数 .
	var _count := 0
	# 当前心法的树定义 .
	var _def: Dictionary = HEART_DEFINE.TREES.get(CurrentHeartName(), {})
	# 树里的全部节点 .
	var _treeNodes: Array = _def.get("nodes", [])
	# 该心法各节点层数 .
	var _nodes: Dictionary = progress.get("nodes", {})
	# 遍历每个节点 .
	for _i in range(_treeNodes.size()):
		# 节点所在行号 0 层算根节点 .
		var _r := int((_treeNodes[_i] as Dictionary).get("r", 0))
		if _r <= 0 or int(_nodes.get(str(_i), 0)) > 0:
			_count += 1
	return _count


# 左侧每行（都是已掌握心法）的激活数与选中样式 .
func RefreshRowStates() -> void:
	# 逐行刷新 .
	for _i in range(rows.size()):
		if _i >= shownHearts.size():
			continue
		# 行里的激活计数标签 .
		var _state := (rows[_i] as Button).get_node_or_null("State") as Label
		if _state == null:
			continue
		# 该行对应的心法名 .
		var _heartName := str((shownHearts[_i] as Dictionary).get("name", ""))
		# 读取该心法的进度 .
		var _prog := LoadProgress(_heartName)
		# 节点层数字典 .
		var _nodes: Dictionary = _prog.get("nodes", {})
		# 该心法的全部树节点 .
		var _treeNodes: Array = (HEART_DEFINE.TREES.get(_heartName, {}) as Dictionary).get("nodes", [])
		# 已激活节点数 .
		var _on := 0
		# 逐个节点统计 .
		for _j in range(_treeNodes.size()):
			if int((_treeNodes[_j] as Dictionary).get("r", 0)) <= 0 or int(_nodes.get(str(_j), 0)) > 0:
				_on += 1
		_state.text = "已激活 %d / %d" % [_on, _treeNodes.size()]


# 行选中/未选中样式 .
func StyleRow(row: Button, on: bool) -> void:
	# 行自绘样式 .
	var _style := StyleBoxFlat.new()
	_style.bg_color = Color(C_GOLD.r, C_GOLD.g, C_GOLD.b, 0.22) if on else C_PANEL2
	_style.border_color = C_GOLD if on else C_BORDER
	_style.set_border_width_all(1)
	_style.set_corner_radius_all(5)
	row.add_theme_stylebox_override("normal", _style)
	# 悬停样式 .
	var _hover := _style.duplicate() as StyleBoxFlat
	_hover.bg_color = ConstDefine.COLOR_BUTTON_HOVER
	_hover.border_color = C_GOLD
	row.add_theme_stylebox_override("hover", _hover)
	row.add_theme_stylebox_override("pressed", _style)
	# 心法名标签 .
	var _name := row.get_node_or_null("HeartName") as Label
	if _name != null:
		_name.add_theme_color_override("font_color", C_GOLD if on else C_TEXT)


# 右侧节点树：滚动视口 + 画布 .
func BuildTree() -> void:
	rightScroll = SCROLL_VIEW.new()
	rightScroll.name = "RightScrollView"
	rightViewport.add_child(rightScroll)
	rightScroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# 创建节点画布并连接点击与按下抬起信号 .
	canvas = NODE_CANVAS.new()
	canvas.name = "NodeCanvas"
	canvas.NodePicked.connect(OnNodePicked)
	canvas.NodePressed.connect(OnNodePressed)
	canvas.NodeReleased.connect(OnNodeReleased)
	rightScroll.GetContent().add_child(canvas)
	# 视口尺寸变化时重排画布 并保证浮层在最上 .
	rightScroll.resized.connect(OnRightResized)
	OnRightResized()
	rightViewport.move_child(descPanel, -1)
	if gatherLoading != null and is_instance_valid(gatherLoading):
		rightViewport.move_child(gatherLoading, -1)
	SelectHeart(selected)


# 画布宽度跟随视口，高度按节点层数 .
func OnRightResized() -> void:
	if canvas == null or rightScroll == null:
		return
	# 滚动内容容器 .
	var _content: Control = rightScroll.GetContent()
	# 画布高度取自定义最小高度 .
	var _h: float = canvas.custom_minimum_size.y
	canvas.position = Vector2(0, 0)
	canvas.size = Vector2(_content.size.x, _h)
	rightScroll.SetContentHeight(_h)
	canvas.queue_redraw()


# 点节点：选中并刷新按钮可用性 .
func OnNodePicked(index: int) -> void:
	if cultivating:
		return
	canvas.SetSelected(index)
	RefreshHeader()


# 按下节点：在左侧弹出描述框（按下显示，抬起隐藏） .
func OnNodePressed(index: int) -> void:
	if canvas == null or index < 0 or index >= (canvas.get("nodes") as Array).size():
		return
	# 按下的节点数据 .
	var _n: Dictionary = (canvas.get("nodes") as Array)[index]
	# 描述框文本行 .
	var _lines: Array = []
	_lines.append(str(_n.get("t", "")))
	# 节点副标题 .
	var _sub := str(_n.get("s", ""))
	if not _sub.is_empty():
		_lines.append(_sub)
	# 当前层数 .
	var _level := int(canvas.call("LevelOf", index))
	# 层数上限 .
	var _max := int(canvas.call("MaxLevelOf", index))
	# 按是否掌握 是否根节点 层数与解锁状态拼提示 .
	if not IsLearned(CurrentHeartName()):
		_lines.append("未掌握：先用 NPC 或心法秘籍让该角色掌握")
	elif bool(canvas.call("IsBase", index)):
		_lines.append("根节点 · 默认开启")
	else:
		# 普通节点显示层数并按满层或可修炼补充状态 .
		_lines.append("已修炼 %d / %d 层" % [_level, _max])
		if bool(canvas.call("IsFull", index)):
			_lines.append("已满层")
		elif bool(canvas.call("IsUnlocked", index)):
			_lines.append("可修炼")
		else:
			_lines.append("未连接已开启的上一层节点，暂不可修炼")
	# 合并提示行写入描述框并重新布局 .
	descText.text = "
".join(_lines)
	LayoutDescPanel(index)


# 抬起：隐藏描述框 .
func OnNodeReleased() -> void:
	descPanel.visible = false


# 描述框按内容自适应大小并始终完整落在节点树视口内，纵向跟随按下的节点 .
func LayoutDescPanel(index: int) -> void:
	# 取描述框字体 .
	var _font := descText.get_theme_font("font")
	if _font == null:
		_font = ThemeDB.fallback_font
	# 内边距 .
	var _pad := 12.0
	# 距视口边缘留白 .
	var _margin := 8.0
	# 右侧视口尺寸 .
	var _view := rightViewport.size
	# 可用最大宽度 .
	var _maxW := maxf(96.0, _view.x - _margin * 2.0 - _pad * 2.0)
	# 可用最大高度 .
	var _maxH := maxf(48.0, _view.y - _margin * 2.0 - _pad * 1.6)
	# 描述框当前文本 .
	var _text := descText.text
	# 当前字号 .
	var _fsize := DESC_FONT_SIZE
	# 最长一行的自然宽度；超过可用宽度就换行 .
	var _naturalW := 0.0
	# 逐行量取自然宽度 .
	for _line in _text.split("
"):
		_naturalW = maxf(_naturalW, _font.get_string_size(_line, HORIZONTAL_ALIGNMENT_LEFT, -1, _fsize).x)
	# 是否自动换行 .
	var _wrap := _naturalW > _maxW
	descText.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if _wrap else TextServer.AUTOWRAP_OFF
	# 换行时的文本宽度 .
	var _innerW := minf(maxf(_naturalW, 96.0), _maxW)
	# 高度超出可用高度时逐级缩字号，保证全文完整显示 .
	var _innerSize := Vector2.ZERO
	# 从默认字号起逐级缩小直到全文塞进可用高度 .
	while _fsize >= DESC_FONT_MIN:
		_innerSize = _font.get_multiline_string_size(_text, HORIZONTAL_ALIGNMENT_LEFT,
				_innerW if _wrap else -1.0, _fsize)
		if _innerSize.y <= _maxH:
			break
		_fsize -= 1
	descText.add_theme_font_size_override("font_size", _fsize)
	descText.position = Vector2(_pad, _pad * 0.8)
	descText.size = Vector2(_innerW if _wrap else _innerSize.x, _innerSize.y)
	# 描述框总宽 .
	var _w := (_innerW if _wrap else _innerSize.x) + _pad * 2.0
	# 描述框总高 .
	var _h := _innerSize.y + _pad * 1.6
	descPanel.size = Vector2(_w, _h)
	# 节点在视口里的位置，描述框贴节点左侧并跟随；左侧放不下就翻到右侧，再夹回视口
	var _nodeGlobal: Vector2 = canvas.get_global_transform() * (canvas.call("NodeCenter", index) as Vector2)
	# 节点中心换算到视口坐标 .
	var _nodeLocal: Vector2 = rightViewport.get_global_transform().affine_inverse() * _nodeGlobal
	# 描述框与节点方块的间距 .
	var _gap := 12.0
	# 先尝试放在节点左侧 .
	var _x := _nodeLocal.x - DESC_NODE_HALF - _gap - _w
	if _x < _margin:
		_x = _nodeLocal.x + DESC_NODE_HALF + _gap
	_x = clampf(_x, _margin, maxf(_margin, _view.x - _w - _margin))
	# 纵向居中并夹在视口内 .
	var _y := clampf(_nodeLocal.y - _h * 0.5, _margin, maxf(_margin, _view.y - _h - _margin))
	descPanel.position = Vector2(_x, _y)
	descPanel.visible = true



# 点修炼：底部出现挖掘同款读条，填满后掷骰 .
func OnCultivatePressed() -> void:
	# 当前选中节点下标 .
	var _picked := int(canvas.get("selected"))
	if cultivating or not IsLearned(CurrentHeartName()) or _picked < 0 or not bool(canvas.call("IsTrainable", _picked)):
		return
	cultivating = true
	RefreshHeader()
	# 选中节点的名称 .
	var _name := str((canvas.get("nodes")[_picked] as Dictionary).get("t", ""))
	if gatherLoading != null:
		gatherLoading.call("Begin", CULTIVATE_SECONDS, "修炼中：%s" % _name)


# 每帧递减重置确认倒计时 .
func _process(delta: float) -> void:
	if resetConfirmLeft > 0.0:
		resetConfirmLeft = maxf(0.0, resetConfirmLeft - delta)
		if resetConfirmLeft == 0.0:
			resetButton.text = "重置"


# 读条面板装配（挂在右侧节点树视口下，条在节点面板底部居中） .
func EnsureGatherLoading() -> void:
	if gatherLoading != null and is_instance_valid(gatherLoading):
		return
	# 读条面板场景资源 .
	var _packed := load(GATHER_LOADING_SCENE) as PackedScene
	if _packed == null:
		return
	gatherLoading = _packed.instantiate() as Control
	rightViewport.add_child(gatherLoading)
	gatherLoading.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	gatherLoading.connect(&"Completed", OnCultivateBarDone)
	gatherLoading.connect(&"Cancelled", OnCultivateBarCancelled)


# 读条填满：掷骰结算 .
func OnCultivateBarDone() -> void:
	if not cultivating:
		return
	FinishCultivate()


# 读条被取消：不结算 .
func OnCultivateBarCancelled() -> void:
	cultivating = false
	RefreshHeader()


# 读条结束：按成功率判定 .
func FinishCultivate() -> void:
	cultivating = false
	if gatherLoading != null and bool(gatherLoading.call("IsRunning")):
		gatherLoading.call("Cancel")
	# 当前选中节点下标 .
	var _picked := int(canvas.get("selected"))
	# 当前成功率 .
	var _rate := float(progress.get("rate", RATE_START))
	if not IsLearned(CurrentHeartName()) or not bool(canvas.call("IsTrainable", _picked)):
		RefreshHeader()
		return
	# 按成功率掷骰判定成败 .
	var _success := rng.randf() * 100.0 < _rate
	# 结果提示文字 .
	var _text := ""
	if _success:
		# 该心法各节点层数 .
		var _nodes: Dictionary = progress.get("nodes", {})
		# 当前节点键名 .
		var _key := str(_picked)
		# 成功时该节点加一层 成功率扣减后保存并刷新画布 .
		_nodes[_key] = int(_nodes.get(_key, 0)) + 1
		progress["nodes"] = _nodes
		progress["rate"] = maxf(RATE_MIN, _rate - rng.randf_range(RATE_DROP_MIN, RATE_DROP_MAX))
		SaveProgress()
		canvas.SetLevels(_nodes)
		_text = "修炼成功：%s +1 层" % str((canvas.get("nodes")[_picked] as Dictionary).get("t", ""))
	else:
		_text = "修炼失败，成功率不变"
	# 把结果反馈到读条面板 左侧计数和顶部状态 .
	if gatherLoading != null:
		gatherLoading.call("ShowResult", _success, _text)
	Notify(_text)
	RefreshRowStates()
	RefreshHeader()


# 点重置：第一次进入待确认，3 秒内再点执行 .
func OnResetPressed() -> void:
	if cultivating or not IsLearned(CurrentHeartName()):
		return
	# 第一次点只进入待确认状态 .
	if resetConfirmLeft <= 0.0:
		resetConfirmLeft = RESET_CONFIRM_SECONDS
		resetButton.text = "确认重置"
		return
	# 确认后清空进度并保存 再刷新画布与计数 .
	resetConfirmLeft = 0.0
	progress = {"rate": RATE_START, "nodes": {}}
	SaveProgress()
	if canvas != null:
		canvas.SetLevels({})
		canvas.SetSelected(-1)
	Notify("已重置该心法：节点清空，成功率 100%")
	RefreshRowStates()
	RefreshHeader()


# 点角色按钮：在已拥有角色间循环，列表换成该角色已掌握的心法并重载进度 .
func OnHeroPressed() -> void:
	if cultivating or heroIds.is_empty():
		return
	# 切换前的心法名 .
	var _prevName := CurrentHeartName()
	# 当前角色在列表中的位置 .
	var _index := heroIds.find(heroId)
	heroId = str(heroIds[(_index + 1) % heroIds.size()])
	resetConfirmLeft = 0.0
	if descPanel != null:
		descPanel.visible = false
	shownHearts = ComputeShownHearts()
	selected = -1
	if not _prevName.is_empty():
		# 在新列表里找回原来的心法 .
		for _i in range(shownHearts.size()):
			if str((shownHearts[_i] as Dictionary).get("name", "")) == _prevName:
				selected = _i
				break
	BuildLeftList()


# 点废弃：弹确认框，确定后删除当前角色掌握的这套心法及其进度 .
func OnAbandonPressed() -> void:
	# 待废弃的心法名 .
	var _name := CurrentHeartName()
	if cultivating or not IsLearned(_name):
		return
	if Ui == null or not is_instance_valid(Ui):
		return
	Ui.Confirm("废弃心法",
		"确定废弃「%s」？\n%s 将失去这套心法，修炼进度一并清空。" % [_name, HeroDisplayName()],
		Callable(self, "OnAbandonConfirmed"))


# 确认废弃后从角色身上移除该心法 .
func OnAbandonConfirmed() -> void:
	# 待废弃的心法名 .
	var _name := CurrentHeartName()
	# 记录废弃前的选中位置 .
	var _fromIndex := selected
	if not MetaMgr.IsLive() or _name.is_empty():
		return
	if not MetaMgr.Instance.ForgetHeartMethod(heroId, _name):
		return
	# 废弃后该心法从列表消失；选中项落到原位置（或最后一项），没有剩余心法则清空右侧 .
	shownHearts = ComputeShownHearts()
	selected = mini(_fromIndex, shownHearts.size() - 1) if not shownHearts.is_empty() else -1
	BuildLeftList()
	Notify("已废弃心法：%s" % _name)
	RefreshRowStates()
	RefreshHeader()


# 浮动提示，界面服务不在时退回打印 .
func Notify(text: String) -> void:
	if Ui != null and is_instance_valid(Ui):
		Ui.Toast(text)
	else:
		print(text)


# 描述框底板样式 .
func StyleDescPanel() -> void:
	# 描述框底板样式 .
	var _style := StyleBoxFlat.new()
	_style.bg_color = Color(ConstDefine.COLOR_PANEL.r, ConstDefine.COLOR_PANEL.g, ConstDefine.COLOR_PANEL.b, 0.96)
	_style.border_color = C_GOLD
	_style.set_border_width_all(1)
	_style.set_corner_radius_all(6)
	descPanel.add_theme_stylebox_override("panel", _style)
	descPanel.visible = false


# 关闭键收成固定尺寸，避免主题内边距把按钮撑到面板外压住拖拽边条 .
func StyleCloseButton() -> void:
	StyleFlatButton(closeButton)
	closeButton.custom_minimum_size = Vector2(64, 30)


# 修炼/重置/废弃/角色按钮样式 .
func StyleActionButtons() -> void:
	StyleFlatButton(cultivateButton)
	StyleFlatButton(resetButton)
	StyleFlatButton(abandonButton)
	cultivateButton.custom_minimum_size = Vector2(96, 30)
	resetButton.custom_minimum_size = Vector2(96, 30)
	abandonButton.custom_minimum_size = Vector2(88, 30)
	StyleFlatButton(heroButton)
	heroButton.add_theme_font_size_override("font_size", 13)


# 给按钮套用面板底色与悬停按下样式 .
func StyleFlatButton(btn: Button) -> void:
	# 普通状态样式 .
	var _normal := StyleBoxFlat.new()
	_normal.bg_color = C_PANEL2
	_normal.border_color = C_BORDER
	_normal.set_border_width_all(1)
	_normal.set_corner_radius_all(5)
	_normal.content_margin_left = 8
	_normal.content_margin_right = 8
	_normal.content_margin_top = 4
	_normal.content_margin_bottom = 4
	# 悬停状态样式 .
	var _hover := _normal.duplicate() as StyleBoxFlat
	_hover.bg_color = ConstDefine.COLOR_BUTTON_HOVER
	_hover.border_color = C_GOLD
	# 按下状态样式 .
	var _pressed := _normal.duplicate() as StyleBoxFlat
	_pressed.bg_color = ConstDefine.COLOR_BUTTON_PRESSED
	_pressed.border_color = C_GOLD
	# 禁用状态样式 .
	var _disabled := _normal.duplicate() as StyleBoxFlat
	_disabled.bg_color = C_PANEL2
	_disabled.border_color = C_BORDER
	# 把各状态样式和文字颜色挂到按钮 .
	btn.add_theme_stylebox_override("normal", _normal)
	btn.add_theme_stylebox_override("hover", _hover)
	btn.add_theme_stylebox_override("pressed", _pressed)
	btn.add_theme_stylebox_override("disabled", _disabled)
	btn.add_theme_color_override("font_color", C_TEXT)
	btn.add_theme_color_override("font_disabled_color", C_MUTED)
	btn.add_theme_font_size_override("font_size", 14)
