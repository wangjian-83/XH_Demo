extends UIView

# 战斗物品独立面板: 药品与战斗道具两类, 选中后回调战斗界面继续选目标 .

# 面板尺寸 .
const PANEL_SIZE := Vector2(620, 520)
# 视图逻辑 .
const VIEW_LOGIC := preload("res://Assets/Scripts/Battle/BattleViewLogic.gd")

# 物品条目 .
var items: Array = []
# 当前分类 .
var category := "medicine"
# 选中回调 .
var onSelect := Callable()
# 面板底板 .
var board: Panel
# 列表容器 .
var list: VBoxContainer
# 分类页签 .
var tabs: Dictionary = {}


# 读参数建面板 .
func OnOpen() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	items = Args.get("items", []) as Array
	onSelect = Args.get("onSelect", Callable())
	BuildPanel()


# 建面板结构 .
func BuildPanel() -> void:
	board = Panel.new()
	board.name = "Board"
	board.custom_minimum_size = PANEL_SIZE
	# 锚点在面板中心, 偏移取尺寸的一半 .
	board.anchor_left = 0.5
	board.anchor_top = 0.5
	board.anchor_right = 0.5
	board.anchor_bottom = 0.5
	board.offset_left = -PANEL_SIZE.x * 0.5
	board.offset_top = -PANEL_SIZE.y * 0.5
	board.offset_right = PANEL_SIZE.x * 0.5
	board.offset_bottom = PANEL_SIZE.y * 0.5
	# 面板底板样式 .
	var _style := StyleBoxFlat.new()
	_style.bg_color = Color(0.078, 0.102, 0.149, 0.98)
	_style.border_color = Color(ConstDefine.COLOR_GOLD, 0.65)
	_style.set_border_width_all(2)
	_style.set_corner_radius_all(10)
	_style.shadow_color = Color(0, 0, 0, 0.55)
	_style.shadow_size = 10
	board.add_theme_stylebox_override("panel", _style)
	add_child(board)

	# 四边留白容器 .
	var _margin := MarginContainer.new()
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# 四边统一留白 14 .
	for _side in ["left", "top", "right", "bottom"]:
		_margin.add_theme_constant_override("margin_" + _side, 14)
	board.add_child(_margin)

	# 纵向主布局 .
	var _column := VBoxContainer.new()
	_column.add_theme_constant_override("separation", 10)
	_margin.add_child(_column)

	# 顶部标题栏 .
	var _header := HBoxContainer.new()
	_column.add_child(_header)
	# 面板标题 .
	var _title := Label.new()
	_title.text = "使用物品"
	_title.add_theme_font_size_override("font_size", 20)
	_title.add_theme_color_override("font_color", ConstDefine.COLOR_GOLD)
	_header.add_child(_title)
	# 中间撑开, 把关闭钮推到右侧 .
	var _spacer := Control.new()
	_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header.add_child(_spacer)
	# 关闭按钮 .
	var _closeButton := Button.new()
	_closeButton.text = "×"
	_closeButton.pressed.connect(func() -> void: Close())
	_header.add_child(_closeButton)

	# 分类页签行 .
	var _tabs := HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 8)
	_column.add_child(_tabs)
	tabs["medicine"] = MakeTab("药品", "medicine", _tabs)
	tabs["battle"] = MakeTab("战斗道具", "battle", _tabs)

	# 物品列表滚动区 .
	var _scroll := ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_column.add_child(_scroll)
	list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	_scroll.add_child(list)
	Refresh()


# 建一个分类页签 .
func MakeTab(text: String, tabCategory: String, parent: HBoxContainer) -> Button:
	# 页签按钮 .
	var _button := Button.new()
	_button.text = text
	_button.toggle_mode = true
	_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button.custom_minimum_size = Vector2(0, 40)
	_button.pressed.connect(func() -> void: SelectCategory(tabCategory))
	parent.add_child(_button)
	return _button


# 切换分类并刷新 .
func SelectCategory(categoryName: String) -> void:
	category = categoryName
	# 同步各页签按下态 .
	for _key in tabs:
		tabs[_key].set_pressed_no_signal(_key == category)
	Refresh()


# 当前显示条目数 .
func ItemCount() -> int:
	return list.get_child_count() if list != null else 0


# 选中物品并回调, 然后关闭 .
func ChooseItem(itemId: String) -> void:
	if onSelect.is_valid():
		onSelect.call(itemId)
	Close()


# 按分类重建物品列表 .
func Refresh() -> void:
	if list == null:
		return
	# 先清掉旧条目 .
	for _child in list.get_children():
		list.remove_child(_child)
		_child.queue_free()
	# 实际显示的条目数 .
	var _shown := 0
	# 逐条筛出当前分类 .
	for _raw in items:
		if not (_raw is Dictionary):
			continue
		# 条目字段 .
		var _entry: Dictionary = _raw
		# 条目所属分类 .
		var _itemCategory := str(_entry.get("type", "medicine"))
		# 是否属于当前页签 .
		var _matches := _itemCategory == category
		if category == "battle":
			_matches = _itemCategory == "weapon" or _itemCategory == "rune"
		if not _matches:
			continue
		# 物品 id .
		var _itemId := str(_entry.get("id", ""))
		if _itemId.is_empty():
			continue
		# 武器与符文多显示一行距离信息 .
		var _weaponLike := _itemCategory == "weapon" or _itemCategory == "rune"
		# 整条物品按钮 .
		var _button := Button.new()
		_button.custom_minimum_size = Vector2(0, 92 if _weaponLike else 76)
		_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		# 按钮内边距 .
		var _margin := MarginContainer.new()
		_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# 四边统一留白 10 .
		for _side in ["left", "top", "right", "bottom"]:
			_margin.add_theme_constant_override("margin_" + _side, 10)
		_button.add_child(_margin)
		# 名称加描述纵向排布 .
		var _column := VBoxContainer.new()
		_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_column.add_theme_constant_override("separation", 2)
		_margin.add_child(_column)
		# 物品名与数量 .
		var _nameLabel := Label.new()
		_nameLabel.text = "%s ×%d" % [str(_entry.get("name", _itemId)), int(_entry.get("qty", 0))]
		_nameLabel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_nameLabel.add_theme_font_size_override("font_size", 16)
		_nameLabel.add_theme_color_override("font_color", ConstDefine.COLOR_TEXT)
		_column.add_child(_nameLabel)
		if _weaponLike:
			# 武器符文显示释放距离与范围 .
			var _infoLabel := Label.new()
			_infoLabel.text = "释放距离 %d · %s" % [
				int(_entry.get("range", 1)),
				VIEW_LOGIC.ShapeTextWithAoe(str(_entry.get("shape", "point")), int(_entry.get("radius", 0))),
			]
			_infoLabel.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_infoLabel.add_theme_font_size_override("font_size", 12)
			_infoLabel.add_theme_color_override("font_color", ConstDefine.COLOR_GOLD)
			_column.add_child(_infoLabel)
		# 物品描述 .
		var _descLabel := Label.new()
		_descLabel.text = str(_entry.get("desc", ""))
		_descLabel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_descLabel.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_descLabel.add_theme_font_size_override("font_size", 12)
		_descLabel.add_theme_color_override("font_color", ConstDefine.COLOR_MUTED)
		_column.add_child(_descLabel)
		# 点击后选中并关闭面板 .
		_button.pressed.connect(func() -> void: ChooseItem(_itemId))
		list.add_child(_button)
		_shown += 1
	if _shown == 0:
		# 空列表提示 .
		var _empty := Label.new()
		_empty.text = "没有可用物品"
		_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_empty.add_theme_color_override("font_color", ConstDefine.COLOR_MUTED)
		list.add_child(_empty)
