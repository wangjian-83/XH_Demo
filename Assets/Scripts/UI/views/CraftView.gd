extends UIView

# 制作面板: 门类页签加配方列表加详情加读条制作 .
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
# 当前门类 .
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
# 门类页签按钮 .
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
	data = DataMgr.Instance
	BuildPanel()
	resized.connect(PlaceBoard)
	PlaceBoard()
	if not DataMgr.IsLive():
		hint.text = "数据模块没装载"
		return
	Kernel.Events.Subscribe(Topics.INVENTORY_CHANGED, OnInventoryChanged, 0, false, self)
	Kernel.Events.Subscribe(Topics.CRAFT_FINISHED, OnCraftFinished, 0, false, self)
	set_process(true)
	Closed.connect(OnViewClosed)
	var _doors := CRAFT_RULES.Doors(data)
	var _door := str(Args.get("door", "")).strip_edges()
	if not _door.is_empty() and not CRAFT_RULES.Door(_door, data).is_empty():
		SelectDoor(_door)
	elif not _doors.is_empty():
		SelectDoor(str((_doors[0] as Dictionary).get("id", "")))
	# 面板重开时制作还在跑, 锁按钮按持有者进度续显 .
	crafting = ServiceActive()
	if crafting:
		hint.text = "制作中…"
		var _service = Service()
		if _service != null:
			progress.value = float(_service.Progress()) * 100.0
		UpdateCraftState()
	if Ui != null and is_instance_valid(Ui) and not Ui.IsViewOpen(&"character"):
		Ui.OpenPopup(&"character", {}, false)


# 取制作服务 .
func Service():
	return Kernel.GetService(ConstDefine.SERVICE_CRAFT) if Kernel != null else null


# 制作持有者是否在跑 .
func ServiceActive() -> bool:
	var _service = Service()
	return _service != null and bool(_service.IsActive())


# 读条只显示进度, 结算由持有者做 .
func _process(_delta: float) -> void:
	if not crafting:
		return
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
	var _ok := false
	var _message := ""
	var _error := ""
	var _lost := 0
	if payload is Dictionary:
		_ok = bool((payload as Dictionary).get("ok", false))
		_message = str((payload as Dictionary).get("message", ""))
		_error = str((payload as Dictionary).get("error", ""))
		_lost = int((payload as Dictionary).get("lost", 0))
	var _failText := _message if not _message.is_empty() else "制作失败"
	# 描述框自带合成失败前缀, 这里只补损失与退料 .
	if _error == "craftFailed":
		_failText = ("损失 %d 件，其余已退回" % _lost) if _lost > 0 else "材料已按规则处理"
	if door == "synth":
		recipe = {}
		FillCubeDetail()
		# 合成页提示条会被状态刷新清空, 失败信息落描述框 .
		if not _ok:
			ShowDescription("【合成失败】%s" % _failText)
	else:
		RefreshList(RecipeTag(recipe))
	UpdateCraftState()
	if not _ok and door != "synth":
		hint.text = _failText


# 建面板结构 .
func BuildPanel() -> void:
	board = Panel.new()
	board.name = "Board"
	var _style := StyleBoxFlat.new()
	_style.bg_color = Color(0.078, 0.102, 0.149, 0.97)
	_style.border_color = Color(ConstDefine.COLOR_GOLD, 0.6)
	_style.set_border_width_all(2)
	_style.set_corner_radius_all(10)
	_style.shadow_color = Color(0, 0, 0, 0.55)
	_style.shadow_size = 8
	board.add_theme_stylebox_override("panel", _style)
	add_child(board)

	var _margin := MarginContainer.new()
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for _side in ["left", "top", "right", "bottom"]:
		_margin.add_theme_constant_override("margin_" + _side, 12)
	board.add_child(_margin)

	var _column := VBoxContainer.new()
	_column.add_theme_constant_override("separation", 8)
	_margin.add_child(_column)

	var _header := HBoxContainer.new()
	_column.add_child(_header)
	var _title := Label.new()
	_title.text = "制 作"
	_title.add_theme_font_size_override("font_size", 18)
	_title.add_theme_color_override("font_color", ConstDefine.COLOR_GOLD)
	_header.add_child(_title)
	var _headerGrow := Control.new()
	_headerGrow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_headerGrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_header.add_child(_headerGrow)
	var _closeButton := Button.new()
	_closeButton.text = "×"
	_closeButton.pressed.connect(func() -> void: Close())
	_header.add_child(_closeButton)

	var _tabs := HBoxContainer.new()
	_tabs.add_theme_constant_override("separation", 4)
	_column.add_child(_tabs)
	for _entry in CRAFT_RULES.Doors(data):
		var _doorId := str(_entry.get("id", ""))
		var _tab := Button.new()
		_tab.text = str(_entry.get("name", _doorId))
		_tab.toggle_mode = true
		_tab.focus_mode = Control.FOCUS_NONE
		_tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_tab.add_theme_font_size_override("font_size", 12)
		_tab.pressed.connect(SelectDoor.bind(_doorId))
		_tabs.add_child(_tab)
		tabButtons[_doorId] = _tab

	var _body := HBoxContainer.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 10)
	_column.add_child(_body)

	var _listScroll := ScrollContainer.new()
	_listScroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_listScroll.size_flags_stretch_ratio = 0.46
	_listScroll.custom_minimum_size = Vector2(176, 0)
	_listScroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body.add_child(_listScroll)
	listScroll = _listScroll
	recipeBox = VBoxContainer.new()
	recipeBox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	recipeBox.add_theme_constant_override("separation", 4)
	_listScroll.add_child(recipeBox)

	var _detail := VBoxContainer.new()
	_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail.size_flags_stretch_ratio = 0.54
	_detail.add_theme_constant_override("separation", 6)
	_body.add_child(_detail)

	var _detailHead := HBoxContainer.new()
	_detailHead.add_theme_constant_override("separation", 8)
	_detail.add_child(_detailHead)
	detailIcon = TextureRect.new()
	detailIcon.custom_minimum_size = Vector2(48, 48)
	detailIcon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	detailIcon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	detailIcon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detailHead.add_child(detailIcon)
	detailName = Label.new()
	detailName.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detailName.add_theme_font_size_override("font_size", 15)
	detailName.add_theme_color_override("font_color", ConstDefine.COLOR_GOLD)
	detailName.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detailHead.add_child(detailName)
	blueprintBtn = Button.new()
	blueprintBtn.text = "图纸"
	blueprintBtn.toggle_mode = true
	blueprintBtn.focus_mode = Control.FOCUS_NONE
	blueprintBtn.visible = false
	blueprintBtn.add_theme_font_size_override("font_size", 12)
	blueprintBtn.pressed.connect(OnBlueprintToggle)
	_detailHead.add_child(blueprintBtn)

	var _split := HSeparator.new()
	_detail.add_child(_split)

	var _materialsTitle := Label.new()
	_materialsTitle.text = "材料"
	_materialsTitle.add_theme_font_size_override("font_size", 12)
	_materialsTitle.add_theme_color_override("font_color", ConstDefine.COLOR_MUTED)
	_detail.add_child(_materialsTitle)
	materialsTitle = _materialsTitle
	detailMaterials = VBoxContainer.new()
	detailMaterials.add_theme_constant_override("separation", 3)
	_detail.add_child(detailMaterials)

	detailBlueprint = Label.new()
	detailBlueprint.add_theme_font_size_override("font_size", 12)
	_detail.add_child(detailBlueprint)
	detailMeta = Label.new()
	detailMeta.add_theme_font_size_override("font_size", 12)
	detailMeta.add_theme_color_override("font_color", ConstDefine.COLOR_MUTED)
	_detail.add_child(detailMeta)
	detailMeta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	enchantRow = HBoxContainer.new()
	enchantRow.add_theme_constant_override("separation", 6)
	enchantRow.visible = false
	_detail.add_child(enchantRow)
	var _targetLabel := Label.new()
	enchantTargetLabel = _targetLabel
	_targetLabel.text = "目标：点右侧角色面板里的装备"
	_targetLabel.add_theme_font_size_override("font_size", 12)
	enchantRow.add_child(_targetLabel)

	var _spacer := Control.new()
	_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detail.add_child(_spacer)
	detailSpacer = _spacer

	hint = Label.new()
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 12)
	hint.add_theme_color_override("font_color", ConstDefine.COLOR_RED)
	_column.add_child(hint)

	var _footer := HBoxContainer.new()
	_footer.add_theme_constant_override("separation", 8)
	_column.add_child(_footer)
	progress = ProgressBar.new()
	progress.show_percentage = false
	progress.custom_minimum_size = Vector2(0, 22)
	progress.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	progress.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	progress.max_value = 100.0
	var _fill := StyleBoxFlat.new()
	_fill.bg_color = ConstDefine.COLOR_GOLD
	_fill.set_corner_radius_all(4)
	progress.add_theme_stylebox_override("fill", _fill)
	var _bg := StyleBoxFlat.new()
	_bg.bg_color = Color(0, 0, 0, 0.35)
	_bg.set_corner_radius_all(4)
	progress.add_theme_stylebox_override("background", _bg)
	_footer.add_child(progress)
	clearCubeBtn = Button.new()
	clearCubeBtn.text = "清空"
	clearCubeBtn.visible = false
	clearCubeBtn.focus_mode = Control.FOCUS_NONE
	clearCubeBtn.custom_minimum_size = Vector2(96, 34)
	clearCubeBtn.pressed.connect(ClearCubeAll)
	_footer.add_child(clearCubeBtn)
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
	var _boardW := minf(PANEL_WIDTH, maxf(320.0, size.x - EDGE_GAP * 2.0))
	var _boardH := minf(PANEL_HEIGHT, maxf(360.0, size.y - EDGE_GAP * 2.0))
	board.size = Vector2(_boardW, _boardH)
	board.position = Vector2(EDGE_GAP, maxf(EDGE_GAP, (size.y - _boardH) * 0.5))


# 切门类 .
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
	for _id in tabButtons:
		(tabButtons[_id] as Button).set_pressed_no_signal(str(_id) == doorId)
	recipe = {}
	RefreshList("")


# 重建配方列表 .
func RefreshList(keepTag: String) -> void:
	for _child in recipeBox.get_children():
		recipeBox.remove_child(_child)
		_child.queue_free()
	if not DataMgr.IsLive():
		return
	if door == "synth":
		FillCubeDetail()
		return
	var _rows := CRAFT_RULES.Recipes(data, door)
	var _learnedRows: Array = []
	for _raw in _rows:
		if _raw is Dictionary and RecipeLearned(_raw):
			_learnedRows.append(_raw)
	if door == "enchant":
		_learnedRows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return EnchantSortKey(a) < EnchantSortKey(b))
	if _learnedRows.is_empty():
		var _empty := Label.new()
		_empty.text = "还没有学会这门的手艺。\n背包里双击图纸学习。"
		_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_empty.add_theme_font_size_override("font_size", 12)
		_empty.add_theme_color_override("font_color", ConstDefine.COLOR_MUTED)
		recipeBox.add_child(_empty)
		FillDetail({})
		return
	var _selected: Dictionary = {}
	for _raw in _learnedRows:
		var _row: Dictionary = _raw
		var _tag := RecipeTag(_row)
		var _button := Button.new()
		_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_button.focus_mode = Control.FOCUS_NONE
		_button.custom_minimum_size = Vector2(0, 36)
		_button.add_theme_constant_override("icon_max_width", 26)
		_button.add_theme_font_size_override("font_size", 12)
		_button.text = RecipeLabel(_row)
		_button.icon = FirstOutputTexture(_row)
		_button.tooltip_text = "%s（%s）" % [
			str(_row.get("name", _tag)), CRAFT_RULES.DoorName(str(_row.get("door", door)), data)]
		_button.pressed.connect(SelectRecipe.bind(_row))
		recipeBox.add_child(_button)
		if _tag == keepTag:
			_selected = _row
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
	for _child in detailMaterials.get_children():
		detailMaterials.remove_child(_child)
		_child.queue_free()
	detailIcon.texture = null
	detailName.text = ""
	detailBlueprint.text = ""
	detailMeta.text = ""
	if blueprintBtn != null:
		blueprintBtn.visible = false
	if clearCubeBtn != null:
		clearCubeBtn.visible = false
	detailIcon.visible = true
	detailBlueprint.visible = true
	detailMeta.visible = true
	detailMaterials.size_flags_vertical = Control.SIZE_FILL
	if detailSpacer != null:
		detailSpacer.visible = true
	if recipeData.is_empty():
		detailName.text = "未选中配方"
		materialsTitle.text = "材料"
		enchantRow.visible = false
		UpdateCraftState()
		return
	if CRAFT_RULES.IsEnchantRecipe(recipeData):
		FillEnchantDetail(recipeData)
		return
	enchantRow.visible = false
	var _outputs := CRAFT_RULES.OutputEntries(recipeData)
	if not _outputs.is_empty():
		var _firstDef: Dictionary = data.Item(str(_outputs[0].get("id", "")))
		detailIcon.texture = ItemIcon(_firstDef)
		detailName.text = OutputText(_outputs)
	else:
		detailName.text = str(recipeData.get("name", ""))
		if str(recipeData.get("outputMode", "")) == "generated":
			detailIcon.texture = Kernel.Assets.LoadIcon(str(recipeData.get("genIcon", "")))
	if str(recipeData.get("desc", "")).strip_edges() != "":
		detailName.text += "\n" + str(recipeData.get("desc", "")).strip_edges()
	materialsTitle.text = "材料"
	for _entry in CRAFT_RULES.MaterialEntries(recipeData):
		var _itemId := str(_entry.get("id", ""))
		var _need := int(_entry.get("qty", 0))
		var _have := int(data.CountItem(_itemId))
		var _def: Dictionary = data.Item(_itemId)
		AppendMaterialRow(str(_def.get("name", _itemId)), _def, _have, _need)
	var _blueprint := str(recipeData.get("blueprint", "")).strip_edges()
	var _learned: bool = not _blueprint.is_empty() and bool(data.IsRecipeLearned(_blueprint))
	var _blueprintDef: Dictionary = data.Item(_blueprint) if not _blueprint.is_empty() else {}
	var _blueprintName := str(_blueprintDef.get("name", _blueprint))
	detailBlueprint.text = "图纸：%s" % ("已学会" if _learned else "未学会（%s）" % _blueprintName)
	detailBlueprint.add_theme_color_override("font_color",
		ConstDefine.COLOR_GREEN if _learned else ConstDefine.COLOR_RED)
	var _workbench := str(recipeData.get("workbench", "none"))
	var _duration := float(recipeData.get("durationSeconds", 1.0))
	detailMeta.text = "耗时：%.1f 秒　工作台：%s" % [
		_duration, str(CRAFT_RULES.WORKBENCH_NAMES.get(_workbench, _workbench))]
	if str(recipeData.get("outputMode", "")) == "generated":
		detailMeta.text += "\n" + GeneratedMetaText(recipeData)
	UpdateCraftState()


# 加一行材料 .
func AppendMaterialRow(display: String, def: Dictionary, have: int, need: int) -> void:
	var _row := HBoxContainer.new()
	_row.add_theme_constant_override("separation", 6)
	var _icon := TextureRect.new()
	_icon.custom_minimum_size = Vector2(18, 18)
	_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_icon.texture = ItemIcon(def)
	_icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.add_child(_icon)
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
	for _child in detailMaterials.get_children():
		detailMaterials.remove_child(_child)
		_child.queue_free()
	# 合成页内容可纵向滚动, 窗口矮也不顶出按钮 .
	detailMaterials.size_flags_vertical = Control.SIZE_EXPAND_FILL
	if detailSpacer != null:
		detailSpacer.visible = false
	detailIcon.visible = false
	detailName.text = "熔炉"
	detailBlueprint.visible = false
	detailMeta.visible = false
	detailBlueprint.text = ""
	detailMeta.text = ""
	enchantRow.visible = false
	blueprintBtn.visible = true
	if clearCubeBtn != null:
		clearCubeBtn.visible = true
	materialsTitle.text = "把要合成的物品拖进来"
	var _scroll := ScrollContainer.new()
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.custom_minimum_size = Vector2(0, 120)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	detailMaterials.add_child(_scroll)
	var _content := VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.add_theme_constant_override("separation", 8)
	_scroll.add_child(_content)
	var _row := HBoxContainer.new()
	_row.add_theme_constant_override("separation", 8)
	_row.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_content.add_child(_row)
	cubeWrap = BuildCubeWrap()
	_row.add_child(cubeWrap)
	blueprintScroll = ScrollContainer.new()
	blueprintScroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	blueprintScroll.size_flags_stretch_ratio = 0.62
	blueprintScroll.custom_minimum_size = Vector2(150, 226)
	blueprintScroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	blueprintBox = VBoxContainer.new()
	blueprintBox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	blueprintBox.add_theme_constant_override("separation", 3)
	blueprintScroll.add_child(blueprintBox)
	_row.add_child(blueprintScroll)
	var _descBox := VBoxContainer.new()
	_descBox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_descBox.add_theme_constant_override("separation", 6)
	_content.add_child(_descBox)
	descLabel = Label.new()
	descLabel.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	descLabel.add_theme_font_size_override("font_size", 12)
	descLabel.add_theme_color_override("font_color", ConstDefine.COLOR_TEXT)
	descLabel.text = "点击物品或图纸查看详细描述"
	descLabel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_descBox.add_child(descLabel)
	selectedCube = -1
	RefreshBlueprintList()
	ApplyBlueprintLayout()
	UpdateCraftState()


# 用合成盒内容反查合成图纸 .
func MatchSynthRecipe() -> Dictionary:
	if not DataMgr.IsLive():
		return {}
	var _rows: Array = []
	for _raw in CRAFT_RULES.Recipes(data, "synth"):
		if _raw is Dictionary and CRAFT_RULES.IsComponentRecipe(_raw):
			_rows.append(_raw)
	return CRAFT_RULES.MatchRecipe(data, _rows, synthPicks)


# 建 25 格合成盒 .
func BuildCubeWrap() -> Control:
	var _wrap := CenterContainer.new()
	_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var _frame := PanelContainer.new()
	var _style := StyleBoxFlat.new()
	_style.bg_color = Color(0, 0, 0, 0.35)
	_style.border_color = Color(ConstDefine.COLOR_GOLD, 0.55)
	_style.set_border_width_all(2)
	_style.set_corner_radius_all(8)
	_style.content_margin_left = 8.0
	_style.content_margin_top = 8.0
	_style.content_margin_right = 8.0
	_style.content_margin_bottom = 8.0
	_frame.add_theme_stylebox_override("panel", _style)
	_wrap.add_child(_frame)
	var _grid := GridContainer.new()
	_grid.columns = CUBE_COLUMNS
	_grid.add_theme_constant_override("h_separation", 4)
	_grid.add_theme_constant_override("v_separation", 4)
	_grid.set_drag_forwarding(Callable(), Callable(self, "CubeCanDrop"), Callable(self, "CubeDrop"))
	_frame.add_child(_grid)
	cubeGrid = _grid
	for _i in range(CUBE_CELLS):
		var _cell := Button.new()
		_cell.custom_minimum_size = Vector2(42, 42)
		_cell.focus_mode = Control.FOCUS_NONE
		_cell.set_drag_forwarding(Callable(self, "CubeDragData").bind(_i),
			Callable(self, "CubeCanDrop"), Callable(self, "CubeDrop"))
		_cell.clip_contents = true
		if _i < synthPicks.size():
			var _unit: Dictionary = synthPicks[_i]
			# 图标用子节点贴满格子, 不用 Button.icon 撑大按钮 .
			var _iconRect := TextureRect.new()
			_iconRect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			_iconRect.offset_left = 4
			_iconRect.offset_top = 4
			_iconRect.offset_right = -4
			_iconRect.offset_bottom = -4
			_iconRect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			_iconRect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			_iconRect.texture = ItemIcon(data.Item(str(_unit.get("defId", ""))))
			_iconRect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_cell.add_child(_iconRect)
			_cell.tooltip_text = "%s（%s，点击查看）" % [
				str(_unit.get("name", "")), QualityText(int(_unit.get("quality", 1)))]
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
	for _child in blueprintBox.get_children():
		blueprintBox.remove_child(_child)
		_child.queue_free()
	var _rows: Array = []
	for _raw in CRAFT_RULES.Recipes(data, "synth"):
		if _raw is Dictionary and CRAFT_RULES.IsComponentRecipe(_raw):
			_rows.append(_raw)
	if _rows.is_empty():
		var _empty := Label.new()
		_empty.text = "还没有合成图纸。"
		_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_empty.add_theme_font_size_override("font_size", 12)
		_empty.add_theme_color_override("font_color", ConstDefine.COLOR_MUTED)
		blueprintBox.add_child(_empty)
		return
	for _raw in _rows:
		var _row: Dictionary = _raw
		var _bpId := str(_row.get("blueprint", "")).strip_edges()
		var _bpDef: Dictionary = data.Item(_bpId) if not _bpId.is_empty() else {}
		var _label := str(_bpDef.get("name", _bpId))
		if _label.is_empty():
			_label = str(_row.get("name", "图纸"))
		var _button := Button.new()
		_button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_button.focus_mode = Control.FOCUS_NONE
		_button.add_theme_font_size_override("font_size", 12)
		_button.text = _label
		_button.pressed.connect(DescribeBlueprint.bind(_row))
		blueprintBox.add_child(_button)


# 显示一张图纸描述 .
func DescribeBlueprint(recipeData: Dictionary) -> void:
	selectedCube = -1
	var _bpId := str(recipeData.get("blueprint", "")).strip_edges()
	var _bpDef: Dictionary = data.Item(_bpId) if not _bpId.is_empty() else {}
	var _title := str(_bpDef.get("name", "")).strip_edges()
	if _title.is_empty():
		_title = str(recipeData.get("name", "图纸"))
	var _lines: Array = ["【图纸】%s" % _title]
	var _desc := str(_bpDef.get("desc", "")).strip_edges()
	if _desc.is_empty():
		_desc = str(recipeData.get("desc", "")).strip_edges()
	if not _desc.is_empty():
		_lines.append(_desc)
	if str(recipeData.get("outputMode", "")) == "generated":
		_lines.append(GeneratedMetaText(recipeData))
	ShowDescription("\n".join(_lines))


# 显示一个合成格的描述 .
func DescribeCubeUnit(index: int) -> void:
	if index < 0 or index >= synthPicks.size():
		return
	selectedCube = index
	var _unit: Dictionary = synthPicks[index]
	var _def: Dictionary = data.Item(str(_unit.get("defId", "")))
	var _lines: Array = ["%s（%s）" % [
		str(_unit.get("name", _def.get("name", ""))), QualityText(int(_unit.get("quality", 1)))]]
	var _category := str(_def.get("categoryName", ""))
	if not _category.is_empty():
		_lines.append(_category)
	var _desc := ITEM_GRADE.DescText(_def)
	if not _desc.is_empty():
		_lines.append(_desc)
	var _payload: Dictionary = {}
	if str(_unit.get("kind", "")) == "instance" and _unit.get("instance") is Dictionary:
		_payload = _unit.get("instance", {})
	elif _unit.get("equip") is Dictionary:
		_payload = _unit.get("equip", {})
	if not _payload.is_empty():
		var _stats: Dictionary = _payload.get("stats", {}) if _payload.get("stats") is Dictionary else {}
		if not _stats.is_empty():
			_lines.append("属性：%s" % StatsText(_stats))
		var _affixNames: Array = []
		for _affixId in (_payload.get("affixes", []) as Array):
			_affixNames.append(str(data.Affix(str(_affixId)).get("name", _affixId)))
		if not _affixNames.is_empty():
			_lines.append("词条：%s" % "、".join(_affixNames))
	_lines.append("拖到右侧背包可单独放回，或点右下角“清空”全部放回。")
	ShowDescription("\n".join(_lines))


# 按格号把那一件还回背包 .
func ReturnCubeUnitByIndex(index: int) -> void:
	if index < 0 or index >= synthPicks.size():
		return
	RestoreCubeUnit(synthPicks[index])
	synthPicks.remove_at(index)
	PersistCube()
	selectedCube = -1
	NotifyInventory("synthCubeOut")
	FillCubeDetail()
	ShowDescription("已放回背包。")


# 清空合成盒, 全部还回背包 .
func ClearCubeAll() -> void:
	if synthPicks.is_empty():
		return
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
	var _parts: Array = []
	for _key in stats.keys():
		var _label := str(STAT_LABELS.get(str(_key), str(_key)))
		var _value := float(stats[_key])
		if str(_key) in ["crit", "dodge", "thorns"]:
			_parts.append("%s +%d%%" % [_label, int(round(_value * 100.0))])
		else:
			_parts.append("%s +%s" % [_label, NumberText(_value)])
	return "，".join(_parts)


# 数值文本, 去掉多余小数 .
func NumberText(value: float) -> String:
	var _text := "%.2f" % value
	_text = _text.trim_suffix("0").trim_suffix("0").trim_suffix(".")
	return _text


# 品质显示名 .
func QualityText(quality: int) -> String:
	return ITEM_GRADE.TierText({"quality": clampi(quality, 1, 7)})


# 自动生成配方的产物说明 .
func GeneratedMetaText(recipeData: Dictionary) -> String:
	var _parts: Array = []
	var _baseName := str(recipeData.get("genName", "")).strip_edges()
	if not _baseName.is_empty():
		_parts.append("产物：%s" % _baseName)
	var _category := str(recipeData.get("genCategory", "equipment"))
	if _category.is_empty():
		_category = "equipment"
	if _category == "equipment":
		_parts.append("品级：按投入品质（平均值四舍五入为上限，最多向下浮动 %d 档，不低于投入最低品质）"
			% maxi(0, int(recipeData.get("qualitySpread", 2))))
		var _slot := str(recipeData.get("genSlot", ""))
		_parts.append("部位：%s" % str(MetaModelDefine.SLOT_NAMES.get(_slot, _slot)))
		var _pool: Array = recipeData.get("genAffixPool", []) if recipeData.get("genAffixPool", []) is Array else []
		var _names: Array = []
		for _raw in _pool:
			_names.append(str(_raw))
		_parts.append("词条池：%s" % ("全部词条" if _names.is_empty() else "、".join(_names)))
	else:
		_parts.append("类型：%s" % str(GENERATED_CATEGORY_NAMES.get(_category, _category)))
	return "\n".join(_parts)


# 从合成盒拖出数据 .
func CubeDragData(_atPosition: Vector2, index: int) -> Variant:
	if crafting or index < 0 or index >= synthPicks.size():
		return null
	var _unit: Dictionary = synthPicks[index]
	if get_viewport() != null and get_viewport().gui_is_dragging():
		var _ghost := TextureRect.new()
		_ghost.texture = ItemIcon(data.Item(str(_unit.get("defId", ""))))
		_ghost.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_ghost.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_ghost.custom_minimum_size = Vector2(42, 42)
		_ghost.size = Vector2(42, 42)
		_ghost.position = Vector2(-21, -21)
		_ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
		set_drag_preview(_ghost)
	return {"kind": "cubeUnit", "uid": str(_unit.get("uid", "")),
		"defId": str(_unit.get("defId", "")), "cubeIndex": index, "craftView": self}


# 判断拖拽能否投进合成盒 .
func CubeCanDrop(_atPosition: Vector2, dragData: Variant) -> bool:
	if crafting or synthPicks.size() >= CUBE_CELLS or not (dragData is Dictionary):
		return false
	if str((dragData as Dictionary).get("kind", "")) == "cubeUnit":
		return false
	var _uid := str((dragData as Dictionary).get("uid", ""))
	if _uid.is_empty():
		return false
	if str((dragData as Dictionary).get("kind", "stack")) == "instance":
		return MetaMgr.IsLive() and not MetaMgr.Instance.EquipmentInstance(_uid).is_empty() \
			and str(MetaMgr.Instance.EquipmentOwner(_uid)).is_empty()
	return not data.StackByUid(_uid).is_empty()


# 把拖拽物真正收进合成盒 .
func CubeDrop(_atPosition: Vector2, dragData: Variant) -> void:
	if not CubeCanDrop(_atPosition, dragData):
		return
	var _drag: Dictionary = dragData
	var _uid := str(_drag.get("uid", ""))
	if str(_drag.get("kind", "stack")) == "instance":
		var _instance: Dictionary = MetaMgr.Instance.EquipmentInstance(_uid)
		var _snapshot: Dictionary = _instance.duplicate(true)
		if not MetaMgr.Instance.ConsumeEquipmentInstance(_uid):
			return
		synthPicks.append({"kind": "instance", "uid": _uid,
			"defId": str(_snapshot.get("defId", "")),
			"name": str(_snapshot.get("name", "")),
			"quality": clampi(int(_snapshot.get("quality", 1)), 1, 7),
			"instance": _snapshot})
	else:
		var _stack: Dictionary = data.StackByUid(_uid)
		var _defId := str(_stack.get("defId", ""))
		var _unit := {"kind": "stack", "uid": _uid, "defId": _defId,
			"name": str(data.Item(_defId).get("name", _defId)),
			"quality": CRAFT_RULES.StackQuality(data, _stack)}
		if _stack.get("equip") is Dictionary and not (_stack.get("equip") as Dictionary).is_empty():
			_unit["equip"] = (_stack.get("equip") as Dictionary).duplicate(true)
		if not data.RemoveUid(_uid, 1):
			return
		synthPicks.append(_unit)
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


# 非读条状态把合成盒写进存档 .
func PersistCube() -> void:
	if ServiceActive():
		return
	var _saves = Kernel.Saves
	if _saves == null:
		return
	_saves.Data["craftCube"] = synthPicks.duplicate(true)
	_saves.MarkDirty()


# 组件配方的合成盒内容, 非组件为空 .
func SynthPicksFor(recipeData: Dictionary) -> Array:
	return synthPicks if CRAFT_RULES.IsComponentRecipe(recipeData) else []


# 填附魔配方详情 .
func FillEnchantDetail(recipeData: Dictionary) -> void:
	enchantRow.visible = true
	progress.visible = false
	var _enchantId := str(recipeData.get("output", ""))
	var _enchantDef: Dictionary = data.Enchantment(_enchantId)
	detailIcon.texture = Kernel.Assets.LoadIcon(str(_enchantDef.get("icon", "")))
	detailName.text = "%s · %s" % [EnchantSlotName(_enchantDef), EnchantTypeName(_enchantDef)]
	var _desc := str(_enchantDef.get("desc", recipeData.get("desc", ""))).strip_edges()
	if not _desc.is_empty():
		detailName.text += "\n" + _desc
	var _cost: Dictionary = recipeData.get("cost", {})
	for _key in _cost.keys():
		var _need := int(_cost[_key])
		var _have: int = data.GetCurrency(str(_key))
		var _row := HBoxContainer.new()
		_row.add_theme_constant_override("separation", 6)
		var _label := Label.new()
		_label.text = "%s  %d / %d" % [CurrencyName(str(_key)), _have, _need]
		_label.add_theme_font_size_override("font_size", 12)
		_label.add_theme_color_override("font_color",
			ConstDefine.COLOR_TEXT if _have >= _need else ConstDefine.COLOR_RED)
		_row.add_child(_label)
		detailMaterials.add_child(_row)
	var _blueprint := str(recipeData.get("blueprint", "")).strip_edges()
	var _learned: bool = not _blueprint.is_empty() and bool(data.IsRecipeLearned(_blueprint))
	var _blueprintDef: Dictionary = data.Item(_blueprint) if not _blueprint.is_empty() else {}
	detailBlueprint.text = "图纸：%s" % ("已学会" if _learned else "未学会（%s）" % str(_blueprintDef.get("name", _blueprint)))
	detailBlueprint.add_theme_color_override("font_color",
		ConstDefine.COLOR_GREEN if _learned else ConstDefine.COLOR_RED)
	var _workbench := str(recipeData.get("workbench", "none"))
	var _slotName := EnchantSlotName(_enchantDef)
	var _typeName := EnchantTypeName(_enchantDef)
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
			return key


# 按当前门类与配方刷新按钮状态 .
func UpdateCraftState() -> void:
	if door == "synth":
		# 合成页只留合成盒, 按钮常亮, 条件不满足点了没反应 .
		craftButton.text = "合 成"
		craftButton.disabled = crafting or not DataMgr.IsLive()
		if not crafting:
			hint.text = ""
		return
	craftButton.text = "制 作"
	if crafting:
		craftButton.disabled = true
		return
	if recipe.is_empty() or not DataMgr.IsLive():
		craftButton.disabled = true
		return
	if CRAFT_RULES.IsEnchantRecipe(recipe):
		enchantRow.visible = true
		craftButton.text = "附 魔"
		var _check := CRAFT_RULES.Check(data, recipe, CraftCapabilities(), SynthPicksFor(recipe))
		if not bool(_check.get("ok", false)):
			craftButton.disabled = true
			hint.text = str(_check.get("message", ""))
			return
		var _cost: Dictionary = recipe.get("cost", {})
		for _key in _cost.keys():
			if data.GetCurrency(str(_key)) < int(_cost[_key]):
				craftButton.disabled = true
				hint.text = "材料不足：%s" % CurrencyName(str(_key))
				return
		craftButton.disabled = pickingTarget
		hint.text = "请点击角色面板里的装备进行附魔" if pickingTarget else ""
		return
	enchantRow.visible = false
	craftButton.text = "制 作"
	var _check := CRAFT_RULES.Check(data, recipe, CraftCapabilities(), SynthPicksFor(recipe))
	craftButton.disabled = not bool(_check.get("ok", false))
	hint.text = "" if bool(_check.get("ok", false)) else str(_check.get("message", ""))


# 开始制作或附魔 .
func StartCraft() -> void:
	if crafting or ServiceActive():
		return
	var _service = Service()
	if _service == null:
		return
	if door == "synth":
		# 合成配方隐匿, 按盒内物品反查, 查不到静默 .
		var _matched := MatchSynthRecipe()
		if _matched.is_empty():
			return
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
	var _check := CRAFT_RULES.Check(data, recipe, CraftCapabilities(), SynthPicksFor(recipe))
	if not bool(_check.get("ok", false)):
		hint.text = str(_check.get("message", "不能制作"))
		return
	if CRAFT_RULES.IsEnchantRecipe(recipe):
		var _cost: Dictionary = recipe.get("cost", {})
		for _key in _cost.keys():
			if data.GetCurrency(str(_key)) < int(_cost[_key]):
				hint.text = "材料不足：%s" % CurrencyName(str(_key))
				return
		BeginPickEnchantTarget()
		return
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
	var _characterView = OpenCharacter()
	if _characterView != null and _characterView.has_method("BeginEnchantTargetPick"):
		_characterView.BeginEnchantTargetPick(Callable(self, "OnEnchantTargetPicked"))


# 打开或取回角色面板 .
func OpenCharacter():
	if Ui == null or not is_instance_valid(Ui):
		return null
	if Ui.IsViewOpen(&"character"):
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
	var _characterView = OpenCharacter()
	if _characterView != null and _characterView.has_method("EndEnchantTargetPick"):
		_characterView.EndEnchantTargetPick()
	var _instance: Dictionary = MetaMgr.Instance.EquipmentInstance(equipmentUid)
	var _enchantDef: Dictionary = data.Enchantment(str(recipe.get("output", "")))
	if str(_enchantDef.get("slot", "")) != str(_instance.get("slot", "")):
		pendingEnchantUid = ""
		hint.text = "附魔部位与装备不匹配"
		UpdateCraftState()
		return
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
	var _service = Service()
	if _service == null:
		return
	var _started: Dictionary = _service.Start(recipe, CraftCapabilities(),
		{"equipmentUid": pendingEnchantUid})
	if not bool(_started.get("ok", false)):
		hint.text = str(_started.get("message", "不能附魔"))
		UpdateCraftState()
		return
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
	var _key := str(recipeData.get("tag", "")).strip_edges()
	if _key.is_empty():
		_key = str(recipeData.get("name", "")).strip_edges()
	if _key.is_empty():
		_key = str(recipeData.get("id", "")).strip_edges()
	return _key


# 配方列表行文字 .
func RecipeLabel(recipeData: Dictionary) -> String:
	if CRAFT_RULES.IsEnchantRecipe(recipeData):
		var _enchantDef: Dictionary = data.Enchantment(str(recipeData.get("output", "")))
		return "%s · %s" % [EnchantSlotName(_enchantDef), EnchantTypeName(_enchantDef)]
	var _outputs := CRAFT_RULES.OutputEntries(recipeData)
	return OutputText(_outputs) if not _outputs.is_empty() else str(recipeData.get("name", "配方"))


# 附魔适用槽位名 .
func EnchantSlotName(enchantDef: Dictionary) -> String:
	var _slot := str(enchantDef.get("slot", ""))
	return str(MetaModelDefine.SLOT_NAMES.get(_slot, _slot))


# 附魔类型名 .
func EnchantTypeName(enchantDef: Dictionary) -> String:
	var _skills: Variant = enchantDef.get("skills", [])
	return "触发效果" if _skills is Array and not (_skills as Array).is_empty() else "属性"


# 附魔排序键, 按槽位再按类型 .
func EnchantSortKey(recipeData: Dictionary) -> String:
	var _enchantDef: Dictionary = data.Enchantment(str(recipeData.get("output", "")))
	var _slot := str(_enchantDef.get("slot", ""))
	var _slotIndex := maxi(0, MetaModelDefine.EQUIP_SLOTS.find(_slot))
	var _skills: Variant = _enchantDef.get("skills", [])
	var _typeOrder := 1 if _skills is Array and not (_skills as Array).is_empty() else 0
	return "%02d_%d" % [_slotIndex, _typeOrder]


# 配方是否已学会 .
func RecipeLearned(recipeData: Dictionary) -> bool:
	var _blueprint := str(recipeData.get("blueprint", "")).strip_edges()
	return not _blueprint.is_empty() and bool(data.IsRecipeLearned(_blueprint))


# 产物文本 .
func OutputText(outputs: Array) -> String:
	var _parts: Array = []
	for _entry in outputs:
		var _itemId := str(_entry.get("id", ""))
		var _def: Dictionary = data.Item(_itemId)
		var _name := str(_def.get("name", _itemId))
		_parts.append(_name if int(_entry.get("qty", 1)) <= 1 else "%s ×%d" % [_name, int(_entry.get("qty", 1))])
	return "、".join(_parts)


# 首产物图标 .
func FirstOutputTexture(recipeData: Dictionary) -> Texture2D:
	var _outputs := CRAFT_RULES.OutputEntries(recipeData)
	if _outputs.is_empty():
		return null
	return ItemIcon(data.Item(str(_outputs[0].get("id", ""))))


# 物品图标 .
func ItemIcon(def: Dictionary) -> Texture2D:
	if def.is_empty():
		return null
	return HERO_PORTRAIT.ItemTexture(Kernel.Assets, data, def)
