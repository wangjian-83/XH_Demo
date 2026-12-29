extends UIView

# 制作面板 , 包含制作分类页签，配方列表，配方详情和制作读条 .
# 右边复用角色面板, 本视图打开时若它没开就先开 .
# 配方材料产物图纸全读配方表, 不写死任何一条 .

# 制作规则 .
const CRAFT_RULES := preload("res://Assets/Scripts/Craft/CraftRules.gd")
# 角色头像 .
const HERO_PORTRAIT := preload("res://Assets/Scripts/UI/HeroPortrait.gd")
# 阶位取色 .
const ITEM_GRADE := preload("res://Assets/Scripts/UI/ItemGrade.gd")

# 屏幕边距 .
const EDGE_GAP := 8.0
# 面板宽 .
const PANEL_WIDTH := 470.0
# 面板高 .
const PANEL_HEIGHT := 655.0

# 合成盒列数 .
const CUBE_COLUMNS := 5
# 合成盒格数 .
const CUBE_CELLS := 25

# 合成盒格子显示名 .
const STAT_LABELS := {
	"maxHp": "生命", "maxMp": "法力", "atk": "攻击", "def": "防御",
	"speed": "速度", "crit": "暴击", "dodge": "闪避", "critDamage": "暴伤", "thorns": "反伤",
}

# 自动生成产物分类显示名 .
const GENERATED_CATEGORY_NAMES := {"consumable": "消耗品", "material": "材料", "rune": "符文"}

# 数据服务 .
var data = null
# 当前选中的制作分类 .
var door := ""
# 当前配方 .
var recipe: Dictionary = {}
# 是否制作中 .
var crafting := false
# 是否在选附魔目标 .
var pickingTarget := false
# 待附魔装备 uid .
var pendingEnchantUid := ""

# 合成盒内容, 空字典为空格 .
var synthPicks: Array = []
# 是否正在批量退回 .
var synthRestoring := false
# 图纸面板是否展开 .
var blueprintsOpen := false
# 选中的合成格 .
var selectedCube := -1

# 面板底板 .
var board: Panel
# 制作分类页签按钮列表 .
var tabButtons: Dictionary = {}
# 配方滚动区 .
var listScroll: ScrollContainer
# 配方列表容器 .
var recipeBox: VBoxContainer
# 详情图标 .
var detailIcon: TextureRect
# 详情名 .
var detailName: Label
# 材料容器 .
var detailMaterials: VBoxContainer
# 材料标题 .
var materialsTitle: Label
# 图纸行 .
var detailBlueprint: Label
# 详情元信息 .
var detailMeta: Label
# 附魔目标行 .
var enchantRow: HBoxContainer
# 附魔目标标签 .
var enchantTargetLabel: Label
# 图纸开关 .
var blueprintBtn: Button
# 合成盒外层 .
var cubeWrap: Control
# 合成盒格子 .
var cubeGrid: GridContainer
# 图纸滚动区 .
var blueprintScroll: ScrollContainer
# 图纸列表 .
var blueprintBox: VBoxContainer
# 描述框 .
var descLabel: Label
# 清空按钮 .
var clearCubeBtn: Button
# 详情占位 .
var detailSpacer: Control
# 进度条 .
var progress: ProgressBar
# 制作按钮 .
var craftButton: Button
# 提示行 .
var hint: Label


# 装配面板并接订阅 .
func OnOpen() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 读取数据服务 , 创建界面并连接尺寸变化事件 .
	data = DataMgr.Instance
	BuildPanel()
	resized.connect(PlaceBoard)
	PlaceBoard()
	# 数据模块没有装载时显示提示并退出 .
	if not DataMgr.IsLive():
		hint.text = "数据模块没装载"
		return
	# 订阅背包变化和制作完成事件 .
	Kernel.Events.Subscribe(Topics.INVENTORY_CHANGED, OnInventoryChanged, 0, false, self)
	Kernel.Events.Subscribe(Topics.CRAFT_FINISHED, OnCraftFinished, 0, false, self)
	# 开启每帧刷新进度条 .
	set_process(true)
	Closed.connect(OnViewClosed)
	# 读取全部制作分类 , 用于确定默认选中项 .
	var _doors := CRAFT_RULES.Doors(data)
	# 从打开参数里取指定的制作分类 .
	var _door := str(Args.get("door", "")).strip_edges()
	if not _door.is_empty() and not CRAFT_RULES.Door(_door, data).is_empty():
		SelectDoor(_door)
	elif not _doors.is_empty():
		SelectDoor(str((_doors[0] as Dictionary).get("id", "")))
	# 面板重开时制作还在跑, 锁按钮按持有者进度续显 .
	crafting = ServiceActive()
	if crafting:
		hint.text = "制作中…"
		# 取当前制作服务 .
		var _service = Service()
		if _service != null:
			progress.value = float(_service.Progress()) * 100.0
		UpdateCraftState()
	# 制作面板需要角色面板配合 , 角色面板没打开时先打开 .
	if Ui != null and is_instance_valid(Ui) and not Ui.IsViewOpen(&"character"):
		Ui.OpenPopup(&"character", {}, false)


# 取制作服务 .
func Service():
	return Kernel.GetService(ConstDefine.SERVICE_CRAFT) if Kernel != null else null


# 制作持有者是否在跑 .
func ServiceActive() -> bool:
	# 取制作服务 .
	var _service = Service()
	return _service != null and bool(_service.IsActive())


# 读条只显示进度, 结算由持有者做 .
func _process(_delta: float) -> void:
	if not crafting:
		return
	# 取当前制作服务 .
	var _service = Service()
	if _service == null or not bool(_service.IsActive()):
		crafting = false
		progress.value = 0.0
		UpdateCraftState()
		return
	progress.value = float(_service.Progress()) * 100.0


# 持有者结算完成, 刷新提示与列表 .
func OnCraftFinished(payload: Variant) -> void:
	crafting = false
	progress.value = 0.0
	# 是否制作成功 .
	var _ok := false
	# 结算提示文字 .
	var _message := ""
	# 错误类型 .
	var _error := ""
	# 失败损失数量 .
	var _lost := 0
	# 从结算消息中读取结果字段 .
	if payload is Dictionary:
		_ok = bool((payload as Dictionary).get("ok", false))
		_message = str((payload as Dictionary).get("message", ""))
		_error = str((payload as Dictionary).get("error", ""))
		_lost = int((payload as Dictionary).get("lost", 0))
	# 组装失败提示文字 .
	var _failText := _message if not _message.is_empty() else "制作失败"
	# 描述框自带合成失败前缀, 这里只补损失与退料 .
	if _error == "craftFailed":
		_failText = ("损失 %d 件，其余已退回" % _lost) if _lost > 0 else "材料已按规则处理"
	# 合成页没有固定配方 , 清空配方并刷新合成盒详情 .
	if door == "synth":
		recipe = {}
		FillCubeDetail()
		# 合成页提示条会被状态刷新清空, 失败信息落描述框 .
		if not _ok:
			ShowDescription("【合成失败】%s" % _failText)
	else:
		# 其他制作分类刷新配方列表 .
		RefreshList(RecipeTag(recipe))
	UpdateCraftState()
	# 非合成页失败时在底部显示失败原因 .
	if not _ok and door != "synth":
		hint.text = _failText


# 建面板结构 .
func BuildPanel() -> void:
	board = Panel.new()
	board.name = "Board"
	# 设置面板底板样式 , 包括底色，边框，圆角和阴影 .
	var _style := StyleBoxFlat.new()
	_style.bg_color = Color(0.078, 0.102, 0.149, 0.97)
	_style.border_color = Color(ConstDefine.COLOR_GOLD, 0.6)
	_style.set_border_width_all(2)
	_style.set_corner_radius_all(10)
	_style.shadow_color = Color(0, 0, 0, 0.55)
	_style.shadow_size = 8
	board.add_theme_stylebox_override("panel", _style)
	add_child(board)

	# 创建四周留白的内边距容器 .
	var _margin := MarginContainer.new()
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# 四个方向统一设置 12 像素边距 .
	for _side in ["left", "top", "right", "bottom"]:
		_margin.add_theme_constant_override("margin_" + _side, 12)
	board.add_child(_margin)

	# 创建纵向主布局 , 依次放置标题，页签，主体和底栏 .
	var _column := VBoxContainer.new()
	_column.add_theme_constant_override("separation", 8)
	_margin.add_child(_column)

	# 创建顶部标题栏容器 .
	var _header := HBoxContainer.new()
	_column.add_child(_header)
	# 创建标题文字 .
	var _title := Label.new()
	_title.text = "制 作"
	_title.add_theme_font_size_override("font_size", 18)
	_title.add_theme_color_override("font_color", ConstDefine.COLOR_GOLD)
	_header.add_child(_title)
	# 用可拉伸空白把关闭按钮推到右侧 .
	var _headerGrow := Control.new()
	_headerGrow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_headerGrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header.add_child(_headerGrow)
	# 创建关闭按钮 .
	var _closeButton := Button.new()
	_closeButton.text = "×"
	_closeButton.pressed.connect(func() -> void: Close())
	_header.add_child(_closeButton)

	# 创建制作分类页签容器 .
	var _tabs := HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 4)
	_column.add_child(_tabs)
	# 按制作分类配置生成每个页签按钮 .
	for _entry in CRAFT_RULES.Doors(data):
		# 当前制作分类编号 .
		var _doorId := str(_entry.get("id", ""))
		# 当前分类的切换按钮 .
		var _tab := Button.new()
		_tab.text = str(_entry.get("name", _doorId))
		_tab.toggle_mode = true
		_tab.focus_mode = Control.FOCUS_NONE
		_tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_tab.add_theme_font_size_override("font_size", 12)
		_tab.pressed.connect(SelectDoor.bind(_doorId))
		_tabs.add_child(_tab)
		# 记录分类编号和页签按钮 , 方便后续刷新选中状态 .
		tabButtons[_doorId] = _tab

	# 创建主体区域 , 左边是配方列表 , 右边是详情 .
	var _body := HBoxContainer.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 10)
	_column.add_child(_body)

	# 创建左侧配方列表滚动区 .
	var _listScroll := ScrollContainer.new()
	_listScroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_listScroll.size_flags_stretch_ratio = 0.46
	_listScroll.custom_minimum_size = Vector2(176, 0)
	_listScroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body.add_child(_listScroll)
	listScroll = _listScroll
	# 创建配方按钮列表容器并放进滚动区 .
	recipeBox = VBoxContainer.new()
	recipeBox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	recipeBox.add_theme_constant_override("separation", 4)
	_listScroll.add_child(recipeBox)

	# 创建右侧配方详情区 .
	var _detail := VBoxContainer.new()
	_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail.size_flags_stretch_ratio = 0.54
	_detail.add_theme_constant_override("separation", 6)
	_body.add_child(_detail)

	# 创建详情顶部标题行 , 放图标，名称和图纸按钮 .
	var _detailHead := HBoxContainer.new()
	_detailHead.add_theme_constant_override("separation", 8)
	_detail.add_child(_detailHead)
	# 创建产物图标控件 , 固定为 48 像素大小 .
	detailIcon = TextureRect.new()
	detailIcon.custom_minimum_size = Vector2(48, 48)
	detailIcon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	detailIcon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	detailIcon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detailHead.add_child(detailIcon)
	# 创建产物名称标签 , 自动换行并使用金色文字 .
	detailName = Label.new()
	detailName.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detailName.add_theme_font_size_override("font_size", 15)
	detailName.add_theme_color_override("font_color", ConstDefine.COLOR_GOLD)
	detailName.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detailHead.add_child(detailName)
	# 创建图纸开关按钮 , 只有需要时显示 .
	blueprintBtn = Button.new()
	blueprintBtn.text = "图纸"
	blueprintBtn.toggle_mode = true
	blueprintBtn.focus_mode = Control.FOCUS_NONE
	blueprintBtn.visible = false
	blueprintBtn.add_theme_font_size_override("font_size", 12)
	blueprintBtn.pressed.connect(OnBlueprintToggle)
	_detailHead.add_child(blueprintBtn)

	# 添加分隔线 , 区分标题区和材料区 .
	var _split := HSeparator.new()
	_detail.add_child(_split)

	# 创建材料标题 .
	var _materialsTitle := Label.new()
	_materialsTitle.text = "材料"
	_materialsTitle.add_theme_font_size_override("font_size", 12)
	_materialsTitle.add_theme_color_override("font_color", ConstDefine.COLOR_MUTED)
	_detail.add_child(_materialsTitle)
	materialsTitle = _materialsTitle
	# 创建材料行容器 .
	detailMaterials = VBoxContainer.new()
	detailMaterials.add_theme_constant_override("separation", 3)
	_detail.add_child(detailMaterials)

	# 创建图纸状态说明标签 .
	detailBlueprint = Label.new()
	detailBlueprint.add_theme_font_size_override("font_size", 12)
	_detail.add_child(detailBlueprint)
	# 创建配方附加信息标签 .
	detailMeta = Label.new()
	detailMeta.add_theme_font_size_override("font_size", 12)
	detailMeta.add_theme_color_override("font_color", ConstDefine.COLOR_MUTED)
	_detail.add_child(detailMeta)
	detailMeta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	# 创建附魔目标提示行 , 默认隐藏 .
	enchantRow = HBoxContainer.new()
	enchantRow.add_theme_constant_override("separation", 6)
	enchantRow.visible = false
	_detail.add_child(enchantRow)
	# 创建附魔目标提示标签 .
	var _targetLabel := Label.new()
	enchantTargetLabel = _targetLabel
	_targetLabel.text = "目标：点右侧角色面板里的装备"
	_targetLabel.add_theme_font_size_override("font_size", 12)
	enchantRow.add_child(_targetLabel)

	# 创建可拉伸占位 , 把后续内容推到底部 .
	var _spacer := Control.new()
	_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detail.add_child(_spacer)
	detailSpacer = _spacer

	# 创建底部提示文字 , 用于显示失败原因和操作提示 .
	hint = Label.new()
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", ConstDefine.COLOR_RED)
	_column.add_child(hint)

	# 创建底栏 , 放进度条，清空按钮和制作按钮 .
	var _footer := HBoxContainer.new()
	_footer.add_theme_constant_override("separation", 8)
	_column.add_child(_footer)
	# 创建制作进度条 , 隐藏百分比文字 .
	progress = ProgressBar.new()
	progress.show_percentage = false
	progress.custom_minimum_size = Vector2(0, 22)
	progress.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	progress.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	progress.max_value = 100.0
	# 设置进度条已填充部分的样式 .
	var _fill := StyleBoxFlat.new()
	_fill.bg_color = ConstDefine.COLOR_GOLD
	_fill.set_corner_radius_all(4)
	progress.add_theme_stylebox_override("fill", _fill)
	# 设置进度条背景样式 .
	var _bg := StyleBoxFlat.new()
	_bg.bg_color = Color(0, 0, 0, 0.35)
	_bg.set_corner_radius_all(4)
	progress.add_theme_stylebox_override("background", _bg)
	_footer.add_child(progress)
	# 创建清空合成盒按钮 , 只在合成页显示 .
	clearCubeBtn = Button.new()
	clearCubeBtn.text = "清空"
	clearCubeBtn.visible = false
	clearCubeBtn.focus_mode = Control.FOCUS_NONE
	clearCubeBtn.custom_minimum_size = Vector2(96, 34)
	clearCubeBtn.pressed.connect(ClearCubeAll)
	_footer.add_child(clearCubeBtn)
	# 创建制作按钮 .
	craftButton = Button.new()
	craftButton.text = "制 作"
	craftButton.focus_mode = Control.FOCUS_NONE
	craftButton.custom_minimum_size = Vector2(112, 34)
	craftButton.pressed.connect(StartCraft)
	_footer.add_child(craftButton)


# 面板贴左垂直居中 .
func PlaceBoard() -> void:
	if board == null:
		return
	# 计算面板宽度 , 不能小于 320 像素 .
	var _boardW := minf(PANEL_WIDTH, maxf(320.0, size.x - EDGE_GAP * 2.0))
	# 计算面板高度 , 不能小于 360 像素 .
	var _boardH := minf(PANEL_HEIGHT, maxf(360.0, size.y - EDGE_GAP * 2.0))
	board.size = Vector2(_boardW, _boardH)
	board.position = Vector2(EDGE_GAP, maxf(EDGE_GAP, (size.y - _boardH) * 0.5))


# 切换制作分类 .
func SelectDoor(doorId: String) -> void:
	if crafting or doorId.is_empty():
		return
	if pickingTarget:
		CancelEnchantPick()
	RestoreCube()
	door = doorId
	if listScroll != null:
		# 合成页不显示配方列表, 只留合成盒 .
		listScroll.visible = doorId != "synth"
	# 刷新所有页签按钮的选中状态 .
	for _id in tabButtons:
		(tabButtons[_id] as Button).set_pressed_no_signal(str(_id) == doorId)
	recipe = {}
	RefreshList("")


# 重建配方列表 .
func RefreshList(keepTag: String) -> void:
	# 清空旧的配方按钮 .
	for _child in recipeBox.get_children():
		recipeBox.remove_child(_child)
		_child.queue_free()
	if not DataMgr.IsLive():
		return
	if door == "synth":
		FillCubeDetail()
		return
	# 读取当前制作分类下的全部配方 .
	var _rows := CRAFT_RULES.Recipes(data, door)
	# 筛选出已经学会的配方 .
	var _learnedRows: Array = []
	# 逐条判断配方是否已学会 .
	for _raw in _rows:
		if _raw is Dictionary and RecipeLearned(_raw):
			_learnedRows.append(_raw)
	if door == "enchant":
		_learnedRows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return EnchantSortKey(a) < EnchantSortKey(b))
	if _learnedRows.is_empty():
		# 创建空列表提示文字 .
		var _empty := Label.new()
		_empty.text = "还没有学会这门的手艺。\n背包里双击图纸学习。"
		_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_empty.add_theme_font_size_override("font_size", 12)
		_empty.add_theme_color_override("font_color", ConstDefine.COLOR_MUTED)
		recipeBox.add_child(_empty)
		FillDetail({})
		return
	# 记录需要保持选中的配方 .
	var _selected: Dictionary = {}
	# 为每条已学会的配方创建按钮 .
	for _raw in _learnedRows:
		# 当前配方数据 .
		var _row: Dictionary = _raw
		# 当前配方标识 .
		var _tag := RecipeTag(_row)
		# 当前配方按钮 .
		var _button := Button.new()
		_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_button.focus_mode = Control.FOCUS_NONE
		_button.custom_minimum_size = Vector2(0, 36)
		_button.add_theme_constant_override("icon_max_width", 26)
		_button.add_theme_font_size_override("font_size", 12)
		_button.text = RecipeLabel(_row)
		_button.icon = FirstOutputTexture(_row)
		# 设置悬停提示 , 显示配方名和所属制作分类 .
		_button.tooltip_text = "%s（%s）" % [
			str(_row.get("name", _tag)), CRAFT_RULES.DoorName(str(_row.get("door", door)), data)]
		_button.pressed.connect(SelectRecipe.bind(_row))
		recipeBox.add_child(_button)
		# 如果这是需要保持选中的配方 , 先记下来 .
		if _tag == keepTag:
			_selected = _row
	# 没有可保持的配方时默认选中第一条 .
	if _selected.is_empty():
		_selected = _learnedRows[0]
	SelectRecipe(_selected)


# 选配方 .
func SelectRecipe(recipeData: Dictionary) -> void:
	if crafting:
		return
	if pickingTarget:
		CancelEnchantPick()
	recipe = recipeData
	FillDetail(recipeData)


# 填配方详情 .
func FillDetail(recipeData: Dictionary) -> void:
	progress.visible = true
	# 清空旧的材料行 .
	for _child in detailMaterials.get_children():
		detailMaterials.remove_child(_child)
		_child.queue_free()
	# 重置详情图标，名称，图纸和附加信息 .
	detailIcon.texture = null
	detailName.text = ""
	detailBlueprint.text = ""
	detailMeta.text = ""
	if blueprintBtn != null:
		blueprintBtn.visible = false
	if clearCubeBtn != null:
		clearCubeBtn.visible = false
	# 恢复普通配方需要显示的控件 .
	detailIcon.visible = true
	detailBlueprint.visible = true
	detailMeta.visible = true
	detailMaterials.size_flags_vertical = Control.SIZE_FILL
	if detailSpacer != null:
		detailSpacer.visible = true
	# 没有选中配方时显示占位提示 .
	if recipeData.is_empty():
		detailName.text = "未选中配方"
		materialsTitle.text = "材料"
		enchantRow.visible = false
		UpdateCraftState()
		return
	# 附魔配方使用单独的详情界面 .
	if CRAFT_RULES.IsEnchantRecipe(recipeData):
		FillEnchantDetail(recipeData)
		return
	enchantRow.visible = false
	# 读取配方产物列表 .
	var _outputs := CRAFT_RULES.OutputEntries(recipeData)
	if not _outputs.is_empty():
		# 取第一件产物的定义 .
		var _firstDef: Dictionary = data.Item(str(_outputs[0].get("id", "")))
		detailIcon.texture = ItemIcon(_firstDef)
		# 显示产物图标和产物文字 .
		detailName.text = OutputText(_outputs)
	else:
		detailName.text = str(recipeData.get("name", ""))
		# 自动生成产物没有固定物品定义 , 使用配置里的图标 .
		if str(recipeData.get("outputMode", "")) == "generated":
			detailIcon.texture = Kernel.Assets.LoadIcon(str(recipeData.get("genIcon", "")))
	# 配方带描述时追加到详情名称下方 .
	if str(recipeData.get("desc", "")).strip_edges() != "":
		detailName.text += "\n" + str(recipeData.get("desc", "")).strip_edges()
	materialsTitle.text = "材料"
	# 逐项列出配方材料 .
	for _entry in CRAFT_RULES.MaterialEntries(recipeData):
		# 材料物品编号 .
		var _itemId := str(_entry.get("id", ""))
		# 需要数量 .
		var _need := int(_entry.get("qty", 0))
		# 当前拥有数量 .
		var _have := int(data.CountItem(_itemId))
		# 材料物品定义 .
		var _def: Dictionary = data.Item(_itemId)
		AppendMaterialRow(str(_def.get("name", _itemId)), _def, _have, _need)
	# 配方需要的图纸编号 .
	var _blueprint := str(recipeData.get("blueprint", "")).strip_edges()
	# 是否已经学会这张图纸 .
	var _learned: bool = not _blueprint.is_empty() and bool(data.IsRecipeLearned(_blueprint))
	# 图纸物品定义 .
	var _blueprintDef: Dictionary = data.Item(_blueprint) if not _blueprint.is_empty() else {}
	# 图纸显示名称 .
	var _blueprintName := str(_blueprintDef.get("name", _blueprint))
	# 显示图纸学习状态 , 已学会显示绿色 , 未学会显示红色 .
	detailBlueprint.text = "图纸：%s" % ("已学会" if _learned else "未学会（%s）" % _blueprintName)
	detailBlueprint.add_theme_color_override("font_color",
		ConstDefine.COLOR_GREEN if _learned else ConstDefine.COLOR_RED)
	# 配方需要的工作台编号 .
	var _workbench := str(recipeData.get("workbench", "none"))
	# 配方制作耗时 .
	var _duration := float(recipeData.get("durationSeconds", 1.0))
	# 显示制作耗时和工作台名称 .
	detailMeta.text = "耗时：%.1f 秒　工作台：%s" % [
		_duration, str(CRAFT_RULES.WORKBENCH_NAMES.get(_workbench, _workbench))]
	# 自动生成产物追加生成规则说明 .
	if str(recipeData.get("outputMode", "")) == "generated":
		detailMeta.text += "\n" + GeneratedMetaText(recipeData)
	UpdateCraftState()


# 加一行材料 .
func AppendMaterialRow(display: String, def: Dictionary, have: int, need: int) -> void:
	# 创建材料行容器 .
	var _row := HBoxContainer.new()
	_row.add_theme_constant_override("separation", 6)
	# 创建材料图标 .
	var _icon := TextureRect.new()
	_icon.custom_minimum_size = Vector2(18, 18)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.texture = ItemIcon(def)
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.add_child(_icon)
	# 创建材料名称和数量文本 .
	var _label := Label.new()
	_label.text = "%s  %d / %d" % [display, have, need]
	_label.add_theme_font_size_override("font_size", 12)
	_label.add_theme_color_override("font_color",
		ConstDefine.COLOR_TEXT if have >= need else ConstDefine.COLOR_RED)
	_row.add_child(_label)
	detailMaterials.add_child(_row)


# 合成页, 只显示合成盒与合成按钮 .
func FillCubeDetail() -> void:
	progress.visible = true
	# 清空普通配方的材料行 .
	for _child in detailMaterials.get_children():
		detailMaterials.remove_child(_child)
		_child.queue_free()
	# 合成页内容可纵向滚动, 窗口矮也不顶出按钮 .
	detailMaterials.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if detailSpacer != null:
		detailSpacer.visible = false
	# 隐藏普通配方详情控件 , 改为显示合成盒内容 .
	detailIcon.visible = false
	# 设置熔炉标题 , 隐藏图标，图纸和附加信息 .
	detailName.text = "熔炉"
	detailBlueprint.visible = false
	detailMeta.visible = false
	detailBlueprint.text = ""
	detailMeta.text = ""
	enchantRow.visible = false
	# 合成页显示图纸开关和清空按钮 .
	blueprintBtn.visible = true
	if clearCubeBtn != null:
		clearCubeBtn.visible = true
	materialsTitle.text = "把要合成的物品拖进来"
	# 创建合成盒内容滚动区 .
	var _scroll := ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.custom_minimum_size = Vector2(0, 120)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	detailMaterials.add_child(_scroll)
	# 创建合成盒内容纵向容器 .
	var _content := VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 8)
	_scroll.add_child(_content)
	# 创建一行 , 左边放合成盒 , 右边放图纸列表 .
	var _row := HBoxContainer.new()
	_row.add_theme_constant_override("separation", 8)
	_row.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_content.add_child(_row)
	# 创建 25 格合成盒 .
	cubeWrap = BuildCubeWrap()
	_row.add_child(cubeWrap)
	# 创建图纸列表滚动区 .
	blueprintScroll = ScrollContainer.new()
	blueprintScroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	blueprintScroll.size_flags_stretch_ratio = 0.62
	blueprintScroll.custom_minimum_size = Vector2(150, 226)
	blueprintScroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	# 创建图纸按钮容器 .
	blueprintBox = VBoxContainer.new()
	blueprintBox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	blueprintBox.add_theme_constant_override("separation", 3)
	blueprintScroll.add_child(blueprintBox)
	_row.add_child(blueprintScroll)
	# 创建底部描述区容器 .
	var _descBox := VBoxContainer.new()
	_descBox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_descBox.add_theme_constant_override("separation", 6)
	_content.add_child(_descBox)
	# 创建描述标签 , 默认显示操作提示 .
	descLabel = Label.new()
	descLabel.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	descLabel.add_theme_font_size_override("font_size", 12)
	descLabel.add_theme_color_override("font_color", ConstDefine.COLOR_TEXT)
	descLabel.text = "点击物品或图纸查看详细描述"
	descLabel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_descBox.add_child(descLabel)
	# 重置选中格 , 刷新图纸列表和布局 .
	selectedCube = -1
	RefreshBlueprintList()
	ApplyBlueprintLayout()
	UpdateCraftState()


# 用合成盒内容反查合成图纸 .
func MatchSynthRecipe() -> Dictionary:
	if not DataMgr.IsLive():
		return {}
	# 收集所有带物品类型要求的合成配方 .
	var _rows: Array = []
	# 逐个筛选可用的合成配方 .
	for _raw in CRAFT_RULES.Recipes(data, "synth"):
		if _raw is Dictionary and CRAFT_RULES.IsComponentRecipe(_raw):
			_rows.append(_raw)
	return CRAFT_RULES.MatchRecipe(data, _rows, synthPicks)


# 建 25 格合成盒 .
func BuildCubeWrap() -> Control:
	# 创建居中容器 .
	var _wrap := CenterContainer.new()
	_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# 创建合成盒边框面板 .
	var _frame := PanelContainer.new()
	# 设置合成盒面板的底色，边框和边距 .
	var _style := StyleBoxFlat.new()
	_style.bg_color = Color(0, 0, 0, 0.35)
	_style.border_color = Color(ConstDefine.COLOR_GOLD, 0.55)
	_style.set_border_width_all(2)
	_style.set_corner_radius_all(8)
	_style.content_margin_left = 8.0
	_style.content_margin_top = 8.0
	_style.content_margin_right = 8.0
	_style.content_margin_bottom = 8.0
	# 把样式应用到边框面板并加入居中容器 .
	_frame.add_theme_stylebox_override("panel", _style)
	_wrap.add_child(_frame)
	# 创建 5 列网格容器 .
	var _grid := GridContainer.new()
	_grid.columns = CUBE_COLUMNS
	_grid.add_theme_constant_override("h_separation", 4)
	_grid.add_theme_constant_override("v_separation", 4)
	# 给网格容器本身接上拖拽回调 .
	_grid.set_drag_forwarding(Callable(), Callable(self, "CubeCanDrop"), Callable(self, "CubeDrop"))
	_frame.add_child(_grid)
	cubeGrid = _grid
	# 逐个创建合成格 .
	for _i in range(CUBE_CELLS):
		# 当前合成格按钮 .
		var _cell := Button.new()
		_cell.custom_minimum_size = Vector2(42, 42)
		_cell.focus_mode = Control.FOCUS_NONE
		_cell.set_drag_forwarding(Callable(self, "CubeDragData").bind(_i),
			Callable(self, "CubeCanDrop"), Callable(self, "CubeDrop"))
		_cell.clip_contents = true
		if _i < synthPicks.size():
			# 当前格子里的合成物品 .
			var _unit: Dictionary = synthPicks[_i]
			# 图标用子节点贴满格子, 不用 Button.icon 撑大按钮 .
			var _iconRect := TextureRect.new()
			_iconRect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			_iconRect.offset_left = 4
			_iconRect.offset_top = 4
			_iconRect.offset_right = -4
			_iconRect.offset_bottom = -4
			# 图标按比例居中显示 , 并忽略鼠标事件 .
			_iconRect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			_iconRect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			_iconRect.texture = ItemIcon(data.Item(str(_unit.get("defId", ""))))
			_iconRect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_cell.add_child(_iconRect)
			# 设置悬停提示 , 显示物品名和品质 .
			_cell.tooltip_text = "%s（%s，点击查看）" % [
				str(_unit.get("name", "")), QualityText(int(_unit.get("quality", 1)))]
			# 点击已放入的物品时显示描述 .
			_cell.pressed.connect(OnCubeCellPressed.bind(_i))
		else:
			_cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_grid.add_child(_cell)
	return _wrap


# 应用图纸面板布局 .
func ApplyBlueprintLayout() -> void:
	if cubeWrap == null or blueprintScroll == null or blueprintBtn == null:
		return
	blueprintScroll.visible = blueprintsOpen
	cubeWrap.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN \
		if blueprintsOpen else Control.SIZE_EXPAND_FILL
	blueprintBtn.button_pressed = blueprintsOpen


# 图纸面板开关 .
func OnBlueprintToggle() -> void:
	blueprintsOpen = blueprintBtn.button_pressed
	ApplyBlueprintLayout()


# 重建合成图纸列表 .
func RefreshBlueprintList() -> void:
	if blueprintBox == null:
		return
	# 清空旧的图纸按钮 .
	for _child in blueprintBox.get_children():
		blueprintBox.remove_child(_child)
		_child.queue_free()
	# 收集所有带物品类型要求的合成配方 .
	var _rows: Array = []
	# 筛选可用的合成配方 .
	for _raw in CRAFT_RULES.Recipes(data, "synth"):
		if _raw is Dictionary and CRAFT_RULES.IsComponentRecipe(_raw):
			_rows.append(_raw)
	if _rows.is_empty():
		# 没有合成图纸时显示提示 .
		var _empty := Label.new()
		_empty.text = "还没有合成图纸。"
		_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_empty.add_theme_font_size_override("font_size", 12)
		_empty.add_theme_color_override("font_color", ConstDefine.COLOR_MUTED)
		blueprintBox.add_child(_empty)
		return
	# 为每张合成图纸创建按钮 .
	for _raw in _rows:
		# 当前合成配方 .
		var _row: Dictionary = _raw
		# 配方需要的图纸编号 .
		var _bpId := str(_row.get("blueprint", "")).strip_edges()
		# 图纸物品定义 .
		var _bpDef: Dictionary = data.Item(_bpId) if not _bpId.is_empty() else {}
		# 图纸显示名称 .
		var _label := str(_bpDef.get("name", _bpId))
		if _label.is_empty():
			_label = str(_row.get("name", "图纸"))
		# 当前图纸按钮 .
		var _button := Button.new()
		_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_button.focus_mode = Control.FOCUS_NONE
		_button.add_theme_font_size_override("font_size", 12)
		_button.text = _label
		# 点击图纸按钮显示图纸描述 .
		_button.pressed.connect(DescribeBlueprint.bind(_row))
		blueprintBox.add_child(_button)


# 显示一张图纸描述 .
func DescribeBlueprint(recipeData: Dictionary) -> void:
	selectedCube = -1
	# 配方需要的图纸编号 .
	var _bpId := str(recipeData.get("blueprint", "")).strip_edges()
	# 图纸物品定义 .
	var _bpDef: Dictionary = data.Item(_bpId) if not _bpId.is_empty() else {}
	# 图纸标题 .
	var _title := str(_bpDef.get("name", "")).strip_edges()
	if _title.is_empty():
		_title = str(recipeData.get("name", "图纸"))
	# 组装描述文本行 .
	var _lines: Array = ["【图纸】%s" % _title]
	# 图纸描述文字 .
	var _desc := str(_bpDef.get("desc", "")).strip_edges()
	if _desc.is_empty():
		_desc = str(recipeData.get("desc", "")).strip_edges()
	if not _desc.is_empty():
		_lines.append(_desc)
	# 自动生成产物追加生成规则说明 .
	if str(recipeData.get("outputMode", "")) == "generated":
		_lines.append(GeneratedMetaText(recipeData))
	ShowDescription("\n".join(_lines))


# 显示一个合成格的描述 .
func DescribeCubeUnit(index: int) -> void:
	if index < 0 or index >= synthPicks.size():
		return
	selectedCube = index
	# 当前合成格里的物品 .
	var _unit: Dictionary = synthPicks[index]
	# 物品定义数据 .
	var _def: Dictionary = data.Item(str(_unit.get("defId", "")))
	# 组装描述文本行 .
	var _lines: Array = ["%s（%s）" % [
		str(_unit.get("name", _def.get("name", ""))), QualityText(int(_unit.get("quality", 1)))]]
	# 物品分类名称 .
	var _category := str(_def.get("categoryName", ""))
	if not _category.is_empty():
		_lines.append(_category)
	# 物品描述文字 .
	var _desc := ITEM_GRADE.DescText(_def)
	if not _desc.is_empty():
		_lines.append(_desc)
	# 物品附带的装备实例数据 .
	var _payload: Dictionary = {}
	if str(_unit.get("kind", "")) == "instance" and _unit.get("instance") is Dictionary:
		_payload = _unit.get("instance", {})
	elif _unit.get("equip") is Dictionary:
		_payload = _unit.get("equip", {})
	if not _payload.is_empty():
		# 装备实例基础属性 .
		var _stats: Dictionary = _payload.get("stats", {}) if _payload.get("stats") is Dictionary else {}
		if not _stats.is_empty():
			_lines.append("属性：%s" % StatsText(_stats))
		# 词条名称列表 .
		var _affixNames: Array = []
		# 逐个读取词条名称 .
		for _affixId in (_payload.get("affixes", []) as Array):
			_affixNames.append(str(data.Affix(str(_affixId)).get("name", _affixId)))
		if not _affixNames.is_empty():
			_lines.append("词条：%s" % " / ".join(_affixNames))
	_lines.append("拖到右侧背包可单独放回，或点右下角“清空”全部放回。")
	ShowDescription("\n".join(_lines))


# 按格号把那一件还回背包 .
func ReturnCubeUnitByIndex(index: int) -> void:
	if index < 0 or index >= synthPicks.size():
		return
	RestoreCubeUnit(synthPicks[index])
	synthPicks.remove_at(index)
	# 清空选中状态并通知界面刷新 .
	PersistCube()
	selectedCube = -1
	NotifyInventory("synthCubeOut")
	FillCubeDetail()
	ShowDescription("已放回背包。")


# 清空合成盒, 全部还回背包 .
func ClearCubeAll() -> void:
	if synthPicks.is_empty():
		return
	# 逐个把合成盒物品退回背包 .
	for _unit in synthPicks:
		RestoreCubeUnit(_unit)
	synthPicks.clear()
	PersistCube()
	selectedCube = -1
	NotifyInventory("synthCubeClear")
	FillCubeDetail()
	ShowDescription("已全部放回背包。")


# 写描述框 .
func ShowDescription(text: String) -> void:
	if descLabel != null:
		descLabel.text = text


# 属性数值连成一段 .
func StatsText(stats: Dictionary) -> String:
	# 属性文本片段列表 .
	var _parts: Array = []
	# 逐项格式化属性 .
	for _key in stats.keys():
		# 属性显示名 .
		var _label := str(STAT_LABELS.get(str(_key), str(_key)))
		# 属性数值 .
		var _value := float(stats[_key])
		if str(_key) in ["crit", "dodge", "thorns"]:
			_parts.append("%s +%d%%" % [_label, int(round(_value * 100.0))])
		else:
			_parts.append("%s +%s" % [_label, NumberText(_value)])
	return "，".join(_parts)


# 数值文本, 去掉多余小数 .
func NumberText(value: float) -> String:
	# 格式化后的数值文本 .
	var _text := "%.2f" % value
	_text = _text.trim_suffix("0").trim_suffix("0").trim_suffix(".")
	return _text


# 品质显示名 .
func QualityText(quality: int) -> String:
	return ITEM_GRADE.TierText({"quality": clampi(quality, 1, 7)})


# 自动生成配方的产物说明 .
func GeneratedMetaText(recipeData: Dictionary) -> String:
	# 产物说明文本片段 .
	var _parts: Array = []
	# 自动生成产物的名称 .
	var _baseName := str(recipeData.get("genName", "")).strip_edges()
	if not _baseName.is_empty():
		_parts.append("产物：%s" % _baseName)
	# 自动生成产物的分类 .
	var _category := str(recipeData.get("genCategory", "equipment"))
	if _category.is_empty():
		_category = "equipment"
	if _category == "equipment":
		_parts.append("品级：按投入品质（平均值四舍五入为上限，最多向下浮动 %d 档，不低于投入最低品质）"
			% maxi(0, int(recipeData.get("qualitySpread", 2))))
		# 自动生成装备的槽位 .
		var _slot := str(recipeData.get("genSlot", ""))
		_parts.append("部位：%s" % str(MetaModelDefine.SLOT_NAMES.get(_slot, _slot)))
		# 生成装备使用的词条池 .
		var _pool: Array = recipeData.get("genAffixPool", []) if recipeData.get("genAffixPool", []) is Array else []
		# 词条名称列表 .
		var _names: Array = []
		# 收集词条显示名 .
		for _raw in _pool:
			_names.append(str(_raw))
		_parts.append("词条池：%s" % ("全部散装词条" if _names.is_empty() else " / ".join(_names)))
	else:
		_parts.append("类型：%s" % str(GENERATED_CATEGORY_NAMES.get(_category, _category)))
	return "\n".join(_parts)


# 从合成盒拖出数据 .
func CubeDragData(_atPosition: Vector2, index: int) -> Variant:
	if crafting or index < 0 or index >= synthPicks.size():
		return null
	# 被拖动的合成盒物品 .
	var _unit: Dictionary = synthPicks[index]
	if get_viewport() != null and get_viewport().gui_is_dragging():
		# 创建跟随鼠标的拖拽图标 .
		var _ghost := TextureRect.new()
		_ghost.texture = ItemIcon(data.Item(str(_unit.get("defId", ""))))
		_ghost.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_ghost.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_ghost.custom_minimum_size = Vector2(42, 42)
		_ghost.size = Vector2(42, 42)
		_ghost.position = Vector2(-21, -21)
		_ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_drag_preview(_ghost)
	# 返回拖拽数据 , 包含来源格和面板引用 .
	return {"kind": "cubeUnit", "uid": str(_unit.get("uid", "")),
		"defId": str(_unit.get("defId", "")), "cubeIndex": index, "craftView": self}


# 判断拖拽能否投进合成盒 .
func CubeCanDrop(_atPosition: Vector2, dragData: Variant) -> bool:
	if crafting or synthPicks.size() >= CUBE_CELLS or not (dragData is Dictionary):
		return false
	if str((dragData as Dictionary).get("kind", "")) == "cubeUnit":
		return false
	# 拖拽物品的 uid .
	var _uid := str((dragData as Dictionary).get("uid", ""))
	if _uid.is_empty():
		return false
	# 装备实例必须存在且没有穿戴 .
	if str((dragData as Dictionary).get("kind", "stack")) == "instance":
		return MetaMgr.IsLive() and not MetaMgr.Instance.EquipmentInstance(_uid).is_empty() \
			and str(MetaMgr.Instance.EquipmentOwner(_uid)).is_empty()
	# 普通堆叠必须在背包中存在 .
	return not data.StackByUid(_uid).is_empty()


# 把拖拽物真正收进合成盒 .
func CubeDrop(_atPosition: Vector2, dragData: Variant) -> void:
	if not CubeCanDrop(_atPosition, dragData):
		return
	# 当前拖拽数据 .
	var _drag: Dictionary = dragData
	# 拖拽物品的 uid .
	var _uid := str(_drag.get("uid", ""))
	if str(_drag.get("kind", "stack")) == "instance":
		# 被拖入的装备实例 .
		var _instance: Dictionary = MetaMgr.Instance.EquipmentInstance(_uid)
		# 装备实例快照 , 用于放进合成盒后保留原始数据 .
		var _snapshot: Dictionary = _instance.duplicate(true)
		if not MetaMgr.Instance.ConsumeEquipmentInstance(_uid):
			return
		# 把装备实例从养成库取出并加入合成盒 .
		synthPicks.append({"kind": "instance", "uid": _uid,
			"defId": str(_snapshot.get("defId", "")),
			"name": str(_snapshot.get("name", "")),
			"quality": clampi(int(_snapshot.get("quality", 1)), 1, 7),
			"instance": _snapshot})
	else:
		# 背包中的堆叠数据 .
		var _stack: Dictionary = data.StackByUid(_uid)
		# 堆叠物品定义编号 .
		var _defId := str(_stack.get("defId", ""))
		# 组装合成盒物品条目 .
		var _unit := {"kind": "stack", "uid": _uid, "defId": _defId,
			"name": str(data.Item(_defId).get("name", _defId)),
			"quality": CRAFT_RULES.StackQuality(data, _stack)}
		if _stack.get("equip") is Dictionary and not (_stack.get("equip") as Dictionary).is_empty():
			_unit["equip"] = (_stack.get("equip") as Dictionary).duplicate(true)
		if not data.RemoveUid(_uid, 1):
			return
		synthPicks.append(_unit)
	# 保存合成盒变化 , 通知背包刷新并重画合成盒 .
	PersistCube()
	NotifyInventory("synthCubeIn")
	FillCubeDetail()


# 点合成盒物品, 只显示描述 .
func OnCubeCellPressed(index: int) -> void:
	if crafting or index < 0 or index >= synthPicks.size():
		return
	DescribeCubeUnit(index)


# 换配方或换门或关面板, 盒内全部退回背包 .
func RestoreCube() -> void:
	if synthPicks.is_empty():
		return
	# 逐个退回合成盒物品 .
	for _unit in synthPicks:
		RestoreCubeUnit(_unit)
	synthPicks.clear()
	PersistCube()
	synthRestoring = true
	Kernel.Events.Dispatch(Topics.INVENTORY_CHANGED, {"source": "synthCubeReturn"})
	synthRestoring = false


# 退回一格内容 .
func RestoreCubeUnit(unit: Dictionary) -> void:
	if str(unit.get("kind", "")) == "instance":
		if MetaMgr.IsLive():
			MetaMgr.Instance.RestoreEquipmentInstance(unit.get("instance", {}))
		return
	if unit.get("equip") is Dictionary and not (unit.get("equip") as Dictionary).is_empty():
		data.AddInstanceItem(unit.get("equip"))
		return
	data.AddItem(str(unit.get("defId", "")), 1)


# 发背包变化消息 .
func NotifyInventory(source: String) -> void:
	Kernel.Events.Dispatch(Topics.INVENTORY_CHANGED, {"source": source})


# 面板关闭时退回盒内物品, 制作中不退回 .
func OnViewClosed(_view: UIView, _result: Dictionary) -> void:
	if ServiceActive():
		return
	RestoreCube()


# 非读条状态把合成盒写进存档（放入白名单 flags/craftCube，确保随云存档上传防丢） .
func PersistCube() -> void:
	if ServiceActive():
		return
	# 存档仓库 .
	var _saves = Kernel.Saves
	if _saves == null:
		return
	var _flags: Dictionary = _saves.Data.get("flags", {}) if _saves.Data.get("flags", null) is Dictionary else {}
	if synthPicks.is_empty():
		_flags.erase("craftCube")
	else:
		_flags["craftCube"] = synthPicks.duplicate(true)
	_saves.Data["flags"] = _flags
	_saves.Data.erase("craftCube")
	_saves.MarkDirty()


# 组件配方的合成盒内容, 非组件为空 .
func SynthPicksFor(recipeData: Dictionary) -> Array:
	return synthPicks if CRAFT_RULES.IsComponentRecipe(recipeData) else []


# 填附魔配方详情 .
func FillEnchantDetail(recipeData: Dictionary) -> void:
	enchantRow.visible = true
	progress.visible = false
	# 附魔编号 .
	var _enchantId := str(recipeData.get("output", ""))
	# 附魔定义数据 .
	var _enchantDef: Dictionary = data.Affix(_enchantId)
	# 显示附魔图标，部位和效果类型 .
	detailIcon.texture = Kernel.Assets.LoadIcon(str(_enchantDef.get("icon", "")))
	detailName.text = "%s · %s" % [EnchantSlotName(_enchantDef), EnchantTypeName(_enchantDef)]
	# 附魔描述文字 .
	var _desc := str(_enchantDef.get("desc", recipeData.get("desc", ""))).strip_edges()
	if not _desc.is_empty():
		detailName.text += "\n" + _desc
	# 附魔需要的货币成本 .
	var _cost: Dictionary = recipeData.get("cost", {})
	# 逐项显示需要的货币和当前数量 .
	for _key in _cost.keys():
		# 需要的货币数量 .
		var _need := int(_cost[_key])
		# 当前拥有的货币数量 .
		var _have: int = data.GetCurrency(str(_key))
		# 货币行容器 .
		var _row := HBoxContainer.new()
		_row.add_theme_constant_override("separation", 6)
		# 货币名称和数量文本 .
		var _label := Label.new()
		_label.text = "%s  %d / %d" % [CurrencyName(str(_key)), _have, _need]
		_label.add_theme_font_size_override("font_size", 12)
		_label.add_theme_color_override("font_color",
			ConstDefine.COLOR_TEXT if _have >= _need else ConstDefine.COLOR_RED)
		_row.add_child(_label)
		detailMaterials.add_child(_row)
	# 配方需要的图纸编号 .
	var _blueprint := str(recipeData.get("blueprint", "")).strip_edges()
	# 是否已经学会这张图纸 .
	var _learned: bool = not _blueprint.is_empty() and bool(data.IsRecipeLearned(_blueprint))
	# 图纸物品定义 .
	var _blueprintDef: Dictionary = data.Item(_blueprint) if not _blueprint.is_empty() else {}
	# 显示图纸学习状态 .
	detailBlueprint.text = "图纸：%s" % ("已学会" if _learned else "未学会（%s）" % str(_blueprintDef.get("name", _blueprint)))
	detailBlueprint.add_theme_color_override("font_color",
		ConstDefine.COLOR_GREEN if _learned else ConstDefine.COLOR_RED)
	# 配方需要的工作台编号 .
	var _workbench := str(recipeData.get("workbench", "none"))
	# 附魔适用部位名称 .
	var _slotName := EnchantSlotName(_enchantDef)
	# 附魔效果类型名称 .
	var _typeName := EnchantTypeName(_enchantDef)
	# 显示附魔目标提示和适用信息 .
	enchantTargetLabel.text = "目标：点右侧角色面板里的%s" % _slotName
	detailMeta.text = "适用部位：%s　类型：%s　工作台：%s" % [
		_slotName, _typeName, str(CRAFT_RULES.WORKBENCH_NAMES.get(_workbench, _workbench))]
	UpdateCraftState()


# 货币显示名 .
func CurrencyName(key: String) -> String:
	match key:
		"gold":
			return "金币"
		"enchantDust":
			return "附魔尘"
		"shard":
			return "碎片"
		_:
			# 没有配置显示名的货币直接返回原键 .
			return key


# 根据当前制作分类和配方刷新按钮状态 .
func UpdateCraftState() -> void:
	if door == "synth":
		# 合成页只留合成盒, 按钮常亮, 条件不满足点了没反应 .
		craftButton.text = "合 成"
		craftButton.disabled = crafting or not DataMgr.IsLive()
		if not crafting:
			hint.text = ""
		return
	# 普通制作根据制作状态决定按钮是否可用 .
	craftButton.text = "制 作"
	if crafting:
		craftButton.disabled = true
		return
	if recipe.is_empty() or not DataMgr.IsLive():
		craftButton.disabled = true
		return
	# 附魔配方显示附魔按钮并检查目标与货币 .
	if CRAFT_RULES.IsEnchantRecipe(recipe):
		enchantRow.visible = true
		craftButton.text = "附 魔"
		# 配方校验结果 .
		var _check := CRAFT_RULES.Check(data, recipe, CraftCapabilities(), SynthPicksFor(recipe))
		if not bool(_check.get("ok", false)):
			craftButton.disabled = true
			hint.text = str(_check.get("message", ""))
			return
		# 附魔需要的货币成本 .
		var _cost: Dictionary = recipe.get("cost", {})
		# 逐项核对货币是否足够 .
		for _key in _cost.keys():
			if data.GetCurrency(str(_key)) < int(_cost[_key]):
				craftButton.disabled = true
				hint.text = "材料不足：%s" % CurrencyName(str(_key))
				return
		craftButton.disabled = pickingTarget
		hint.text = "请点击角色面板里的装备进行附魔" if pickingTarget else ""
		return
	# 普通配方显示制作按钮 , 按校验结果决定是否可点 .
	enchantRow.visible = false
	craftButton.text = "制 作"
	# 配方校验结果 .
	var _check := CRAFT_RULES.Check(data, recipe, CraftCapabilities(), SynthPicksFor(recipe))
	craftButton.disabled = not bool(_check.get("ok", false))
	hint.text = "" if bool(_check.get("ok", false)) else str(_check.get("message", ""))


# 开始制作或附魔 .
func StartCraft() -> void:
	if crafting or ServiceActive():
		return
	# 取制作服务 .
	var _service = Service()
	if _service == null:
		return
	if door == "synth":
		# 合成配方隐匿, 按盒内物品反查, 查不到静默 .
		var _matched := MatchSynthRecipe()
		if _matched.is_empty():
			return
		# 向制作服务提交启动请求 .
		var _start: Dictionary = _service.Start(_matched, CraftCapabilities(),
			{"synthPicks": synthPicks, "preRemoved": true})
		if not bool(_start.get("ok", false)):
			return
		recipe = _matched
		# 投入物所有权交给持有者, 关面板不退回 .
		synthPicks = []
		crafting = true
		FillCubeDetail()
		hint.text = "制作中…"
		UpdateCraftState()
		return
	if recipe.is_empty():
		return
	# 配方校验结果 .
	var _check := CRAFT_RULES.Check(data, recipe, CraftCapabilities(), SynthPicksFor(recipe))
	if not bool(_check.get("ok", false)):
		hint.text = str(_check.get("message", "不能制作"))
		return
	if CRAFT_RULES.IsEnchantRecipe(recipe):
		# 附魔需要的货币成本 .
		var _cost: Dictionary = recipe.get("cost", {})
		# 逐项核对货币是否足够 .
		for _key in _cost.keys():
			if data.GetCurrency(str(_key)) < int(_cost[_key]):
				hint.text = "材料不足：%s" % CurrencyName(str(_key))
				return
		BeginPickEnchantTarget()
		return
	# 向制作服务提交启动请求 .
	var _started: Dictionary = _service.Start(recipe, CraftCapabilities(), {})
	if not bool(_started.get("ok", false)):
		hint.text = str(_started.get("message", "不能制作"))
		return
	crafting = true
	UpdateCraftState()
	hint.text = "制作中…"
	progress.value = 0.0


# 进入附魔选目标 .
func BeginPickEnchantTarget() -> void:
	if pickingTarget:
		return
	pickingTarget = true
	pendingEnchantUid = ""
	hint.text = "请点击角色面板里的装备进行附魔"
	progress.visible = false
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	# 打开角色面板并让玩家选择附魔目标 .
	var _characterView = OpenCharacter()
	if _characterView != null and _characterView.has_method("BeginEnchantTargetPick"):
		_characterView.BeginEnchantTargetPick(Callable(self, "OnEnchantTargetPicked"))


# 打开或取回角色面板 .
func OpenCharacter():
	if Ui == null or not is_instance_valid(Ui):
		return null
	if Ui.IsViewOpen(&"character"):
		# 在界面栈中查找已经打开的角色面板 .
		for _entry in (Ui.get("stack") as Array):
			if _entry is Dictionary and str((_entry as Dictionary).get("id", "")) == "character":
				return (_entry as Dictionary).get("view")
		return null
	return Ui.OpenPopup(&"character", {}, false)


# 选好附魔目标 .
func OnEnchantTargetPicked(equipmentUid: String) -> void:
	if not pickingTarget or crafting:
		return
	if equipmentUid.is_empty():
		return
	pendingEnchantUid = equipmentUid
	pickingTarget = false
	mouse_default_cursor_shape = Control.CURSOR_ARROW
	# 取角色面板并结束选目标状态 .
	var _characterView = OpenCharacter()
	if _characterView != null and _characterView.has_method("EndEnchantTargetPick"):
		_characterView.EndEnchantTargetPick()
	# 目标装备实例 .
	var _instance: Dictionary = MetaMgr.Instance.EquipmentInstance(equipmentUid)
	# 当前附魔定义 .
	var _enchantDef: Dictionary = data.Affix(str(recipe.get("output", "")))
	# 检查附魔适用部位和装备槽位是否一致 .
	if str(_enchantDef.get("slot", "")) != str(_instance.get("slot", "")):
		pendingEnchantUid = ""
		hint.text = "附魔部位与装备不匹配"
		UpdateCraftState()
		return
	# 目标装备已有附魔时先询问是否覆盖 .
	if not str(_instance.get("enchantId", "")).is_empty():
		if UIMgr.IsLive():
			UIMgr.Instance.Confirm("重附附魔", "旧附魔会直接消失，确定要重附吗？",
				Callable(self, "StartEnchantProgress"), Callable(self, "CancelReenchant"), "确定重附", "取消")
		else:
			StartEnchantProgress()
		return
	StartEnchantProgress()


# 开始附魔读条 .
func StartEnchantProgress() -> void:
	if pendingEnchantUid.is_empty():
		return
	# 取制作服务 .
	var _service = Service()
	if _service == null:
		return
	# 向制作服务提交附魔请求 .
	var _started: Dictionary = _service.Start(recipe, CraftCapabilities(),
		{"equipmentUid": pendingEnchantUid})
	if not bool(_started.get("ok", false)):
		hint.text = str(_started.get("message", "不能附魔"))
		UpdateCraftState()
		return
	# 提交成功后进入附魔读条状态 .
	crafting = true
	UpdateCraftState()
	hint.text = "附魔中…"
	progress.visible = true
	progress.value = 0.0


# 取消附魔选目标 .
func CancelEnchantPick() -> void:
	if not pickingTarget:
		return
	pickingTarget = false
	pendingEnchantUid = ""
	mouse_default_cursor_shape = Control.CURSOR_ARROW
	hint.text = ""
	# 取角色面板并结束选目标状态 .
	var _characterView = OpenCharacter()
	if _characterView != null and _characterView.has_method("EndEnchantTargetPick"):
		_characterView.EndEnchantTargetPick()


# 取消重附 .
func CancelReenchant() -> void:
	crafting = false
	progress.value = 0.0
	pendingEnchantUid = ""
	hint.text = ""
	UpdateCraftState()


# 背包变化时刷新列表, 批量退回与制作中跳过 .
func OnInventoryChanged(_payload: Variant) -> void:
	if crafting or synthRestoring or not DataMgr.IsLive():
		return
	RefreshList(RecipeTag(recipe))


# 返回键先取消选目标 .
func OnBack() -> bool:
	if pickingTarget:
		CancelEnchantPick()
		return true
	return super.OnBack()


# 取当前工作台能力 .
func CraftCapabilities() -> Array:
	if AdventureMgr.Instance == null:
		return []
	return AdventureMgr.Instance.CraftCapabilities()


# 配方身份 tag 到名称到 id .
func RecipeTag(recipeData: Dictionary) -> String:
	if recipeData.is_empty():
		return ""
	# 优先使用配方 tag , 没有时退回名称或编号 .
	var _key := str(recipeData.get("tag", "")).strip_edges()
	if _key.is_empty():
		_key = str(recipeData.get("name", "")).strip_edges()
	if _key.is_empty():
		_key = str(recipeData.get("id", "")).strip_edges()
	return _key


# 配方列表行文字 .
func RecipeLabel(recipeData: Dictionary) -> String:
	if CRAFT_RULES.IsEnchantRecipe(recipeData):
		# 附魔定义数据 .
		var _enchantDef: Dictionary = data.Affix(str(recipeData.get("output", "")))
		return "%s · %s" % [EnchantSlotName(_enchantDef), EnchantTypeName(_enchantDef)]
	# 配方产物条目 .
	var _outputs := CRAFT_RULES.OutputEntries(recipeData)
	return OutputText(_outputs) if not _outputs.is_empty() else str(recipeData.get("name", "配方"))


# 附魔适用槽位名 .
func EnchantSlotName(enchantDef: Dictionary) -> String:
	# 附魔配置里的装备槽位 .
	var _slot := str(enchantDef.get("slot", ""))
	return str(MetaModelDefine.SLOT_NAMES.get(_slot, _slot))


# 附魔类型名 .
func EnchantTypeName(enchantDef: Dictionary) -> String:
	# 附魔配置里的触发技能列表 .
	var _skills: Variant = enchantDef.get("skills", [])
	return "触发效果" if _skills is Array and not (_skills as Array).is_empty() else "属性"


# 附魔排序键, 按槽位再按类型 .
func EnchantSortKey(recipeData: Dictionary) -> String:
	# 附魔定义数据 .
	var _enchantDef: Dictionary = data.Affix(str(recipeData.get("output", "")))
	# 附魔适用装备槽位 .
	var _slot := str(_enchantDef.get("slot", ""))
	# 装备槽位排序下标 .
	var _slotIndex := maxi(0, MetaModelDefine.EQUIP_SLOTS.find(_slot))
	# 附魔触发技能列表 .
	var _skills: Variant = _enchantDef.get("skills", [])
	# 效果类型排序值 .
	var _typeOrder := 1 if _skills is Array and not (_skills as Array).is_empty() else 0
	return "%02d_%d" % [_slotIndex, _typeOrder]


# 配方是否已学会 .
func RecipeLearned(recipeData: Dictionary) -> bool:
	# 配方需要的图纸编号 .
	var _blueprint := str(recipeData.get("blueprint", "")).strip_edges()
	return not _blueprint.is_empty() and bool(data.IsRecipeLearned(_blueprint))


# 产物文本 .
func OutputText(outputs: Array) -> String:
	# 产物文本片段列表 .
	var _parts: Array = []
	# 逐项拼接产物名称和数量 .
	for _entry in outputs:
		# 产物物品编号 .
		var _itemId := str(_entry.get("id", ""))
		# 产物物品定义 .
		var _def: Dictionary = data.Item(_itemId)
		# 产物显示名称 .
		var _name := str(_def.get("name", _itemId))
		_parts.append(_name if int(_entry.get("qty", 1)) <= 1 else "%s ×%d" % [_name, int(_entry.get("qty", 1))])
	return " / ".join(_parts)


# 首产物图标 .
func FirstOutputTexture(recipeData: Dictionary) -> Texture2D:
	# 配方产物条目 .
	var _outputs := CRAFT_RULES.OutputEntries(recipeData)
	if _outputs.is_empty():
		return null
	return ItemIcon(data.Item(str(_outputs[0].get("id", ""))))


# 物品图标 .
func ItemIcon(def: Dictionary) -> Texture2D:
	if def.is_empty():
		return null
	return HERO_PORTRAIT.ItemTexture(Kernel.Assets, data, def)
