@tool
extends Control
const QUESTTARGETPICKER := preload("res://Addons/DataEditor/QuestTargetPicker.gd")

## Editor 右侧停靠面板「数据编辑器」：左列表 + 右字段表单。
## 仿主工程 DataEditor 的工作流：选中一条记录 -> 改字段 -> 保存；新增/删除/引用跳转/校验。
## 只读写 Assets/Config/data 下的配表；graph_maps / node_types 归地图数据编辑器。
## 属性表每行的 string/int/float/enum 类型定义写在 addons/DataEditor/fieldTypes.json，不进 content。
## 所有写盘都由「保存」触发，写前备份 .bak，写完回读校验。

const SCHEMA = preload("res://Addons/DataEditor/DataSchema.gd")
const STORE = preload("res://Addons/DataEditor/DataStore.gd")
const VALIDATOR = preload("res://Addons/DataEditor/DataValidator.gd")
const TYPESTORE = preload("res://Addons/DataEditor/FieldTypeStore.gd")
const SHAPETABLES = preload("res://Assets/Scripts/Adventure/InteractShapes.gd")
const SHAPECANVASSCRIPT = preload("res://Addons/DataEditor/InteractShapeCanvas.gd")
const GATHEROUTPUTSEDITOR = preload("res://Addons/DataEditor/GatherOutputsEditor.gd")
const CRAFTCOMPONENTSEDITOR = preload("res://Addons/DataEditor/CraftComponentsEditor.gd")
const QUESTENTRIESEDITOR = preload("res://Addons/DataEditor/QuestEntriesEditor.gd")
const STRUCTEDITOR = preload("res://Addons/DataEditor/StructEditor.gd")
const TALENTGRIDEDITOR = preload("res://Addons/DataEditor/TalentGridEditor.gd")

const COLOR_ERROR := Color("d95c52")
const COLOR_WARNING := Color("d8a657")
const COLOR_MUTED := Color(0.62, 0.62, 0.62, 1.0)

## 面板横向可压缩的下限：整块最小宽度、左列表最小宽度、表下拉/搜索框最小宽度。
## 头部按钮行和字段行都是流式容器，窄到下限就折行，不会被挤出可视区。
const MIN_PANEL_WIDTH := 360.0
const MIN_LIST_WIDTH := 160.0
const MIN_FORM_WIDTH := 170.0
const MIN_TABLE_OPTION_WIDTH := 132.0
const MIN_SEARCH_WIDTH := 110.0
## HSplitContainer 分隔条占的宽度，用来算右侧还剩多少可用。
const SPLIT_HANDLE_WIDTH := 4.0

var store: STORE
var typeStore: TYPESTORE
var fieldTypesPath := TYPESTORE.DEFAULT_PATH
var currentTableId := ""
var currentRowId := ""
## 当前行表单底部的交互画布 + 状态刷新（顶层触发参数变了要同步画圈）。
var interactCanvas = null
var interactRefresh: Callable = Callable()
## 立绘显示尺寸的编辑器内覆盖：world_key -> Vector2(宽, 高)，不写盘。
var artSizeCache: Dictionary = {}
var dirty: Dictionary = {}
var newIds: Dictionary = {}
var binding := false
var optionTableIds: Array = []
var listIds: Array = []
var fieldControls: Dictionary = {}
var jsonFields: Array = []
var invalidControls: Dictionary = {}
var findings: Array = []
var itemsIds: Array = []
var itemsLabels: Dictionary = {}
var aiLabelCache: Dictionary = {}

var tableOption: OptionButton
var searchEdit: LineEdit
var categoryOption: OptionButton
var addButton: Button
var insertButton: Button
var duplicateButton: Button
var deleteButton: Button
var saveButton: Button
var saveCurrentButton: Button
var validateButton: Button
var reloadButton: Button
var rowList: ItemList
var split: HSplitContainer
var leftPane: VBoxContainer
var listInfo: Label
var rowTitle: Label
var formScroll: ScrollContainer
var form: VBoxContainer
var statusLabel: Label
var findingList: ItemList

var confirmDialog: ConfirmationDialog
var confirmAction := ""
var confirmPayload: Variant = null

var fileDialog: EditorFileDialog
var imageTarget: Dictionary = {}

var refPopup: PopupPanel
var refPopupTitle: Label
var refPopupSearch: LineEdit
var refPopupList: VBoxContainer
var refPopupChecks: Array = []
var refPopupTarget: Dictionary = {}
var refPopupExclude := ""


func _ready() -> void:
	name = "数据"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	# 根节点不是 Container，默认最小尺寸是 0：坞面板能一路拖到比内容还窄，
	# 头部按钮和画布右边就被挤没了。这里给一个下限，窄到它就停住。
	custom_minimum_size = Vector2(MIN_PANEL_WIDTH, 0)
	store = STORE.new()
	typeStore = TYPESTORE.new(fieldTypesPath)
	BuildShell()
	LoadStore("items")


# ==================== 外壳 ====================

## 有没有没保存的表：重载/卸载前提醒用。
func HasUnsavedChanges() -> bool:
	return not dirty.is_empty()


func BuildShell() -> void:
	var _margin := MarginContainer.new()
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_margin.add_theme_constant_override("margin_left", 8)
	_margin.add_theme_constant_override("margin_top", 8)
	_margin.add_theme_constant_override("margin_right", 8)
	_margin.add_theme_constant_override("margin_bottom", 22)
	add_child(_margin)

	var _root := VBoxContainer.new()
	_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_root.add_theme_constant_override("separation", 6)
	_margin.add_child(_root)

	_root.add_child(BuildHeader())

	var _split := HSplitContainer.new()
	_split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_split.split_offset = 220
	_root.add_child(_split)
	self.split = _split
	# 分栏默认死守 split_offset=220：面板一窄，被压缩的全是中间内容区。
	# 这里改成先削左列表，中间内容始终留够 MIN_FORM_WIDTH，画布才能跟着横向缩。
	_split.resized.connect(KeepFormWidth)

	var _left := VBoxContainer.new()
	_left.custom_minimum_size = Vector2(MIN_LIST_WIDTH, 0)
	_left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_split.add_child(_left)
	leftPane = _left
	listInfo = Label.new()
	listInfo.text = "记录"
	listInfo.add_theme_color_override("font_color", COLOR_MUTED)
	_left.add_child(listInfo)
	rowList = ItemList.new()
	rowList.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rowList.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rowList.item_selected.connect(OnRowSelected)
	_left.add_child(rowList)

	var _right := VBoxContainer.new()
	_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_split.add_child(_right)
	rowTitle = Label.new()
	rowTitle.text = "未选择记录"
	rowTitle.add_theme_font_size_override("font_size", 14)
	_right.add_child(rowTitle)
	var _separator := HSeparator.new()
	_right.add_child(_separator)
	formScroll = ScrollContainer.new()
	formScroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	formScroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	formScroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_right.add_child(formScroll)
	form = VBoxContainer.new()
	form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	form.add_theme_constant_override("separation", 6)
	var _formMargin := MarginContainer.new()
	_formMargin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_formMargin.add_theme_constant_override("margin_right", 18)
	_formMargin.add_theme_constant_override("margin_top", 4)
	_formMargin.add_theme_constant_override("margin_bottom", 44)
	formScroll.add_child(_formMargin)
	_formMargin.add_child(form)

	var _bottom := VBoxContainer.new()
	_bottom.add_theme_constant_override("separation", 4)
	_root.add_child(_bottom)
	statusLabel = Label.new()
	statusLabel.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	statusLabel.text = "准备就绪"
	_bottom.add_child(statusLabel)
	findingList = ItemList.new()
	findingList.custom_minimum_size = Vector2(0, 78)
	findingList.item_activated.connect(OnFindingActivated)
	findingList.hide()
	_bottom.add_child(findingList)


## 面板变窄时重新分配左右：优先削左列表，中间内容区保住 MIN_FORM_WIDTH。
## 只在「当前偏移会让右边不够宽」时下调，不动用户自己拖出来的更窄偏移。
func KeepFormWidth() -> void:
	if split == null or leftPane == null:
		return
	# 刚建好还没排版时 size.x 是 0，这时算出来的上限是负数，
	# 会把左列表压到下限、把 220 的默认偏移毁掉。窄到两边下限都摆不下就不动手，
	# 交给 HSplitContainer 自己夹，等宽度回到可用范围再按上限让位。
	if split.size.x < MIN_LIST_WIDTH + MIN_FORM_WIDTH + SPLIT_HANDLE_WIDTH:
		return
	var _limit := int(split.size.x) - int(MIN_FORM_WIDTH) - int(SPLIT_HANDLE_WIDTH)
	_limit = maxi(_limit, int(MIN_LIST_WIDTH))
	if int(split.split_offset) > _limit:
		split.split_offset = _limit


func BuildHeader() -> VBoxContainer:
	var _header := VBoxContainer.new()
	_header.add_theme_constant_override("separation", 4)

	# 头部两行改成流式容器：坞面板拖窄时按钮自己折行，
	# 不再像 HBox 那样把 8 个按钮的最小宽度累加成一条硬底线，把右边的「保存」挤出可视区。
	var _row1 := HFlowContainer.new()
	_row1.add_theme_constant_override("h_separation", 6)
	_row1.add_theme_constant_override("v_separation", 4)
	tableOption = OptionButton.new()
	tableOption.custom_minimum_size = Vector2(MIN_TABLE_OPTION_WIDTH, 0)
	tableOption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tableOption.tooltip_text = "Assets/Config/data 的表；带 * 表示有未保存修改"
	tableOption.item_selected.connect(OnTableOptionSelected)
	_row1.add_child(tableOption)

	searchEdit = LineEdit.new()
	searchEdit.placeholder_text = "搜索 ID / 名称"
	searchEdit.clear_button_enabled = true
	searchEdit.custom_minimum_size = Vector2(MIN_SEARCH_WIDTH, 0)
	searchEdit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	searchEdit.text_changed.connect(OnSearchChanged)
	_row1.add_child(searchEdit)

	categoryOption = OptionButton.new()
	categoryOption.custom_minimum_size = Vector2(96, 0)
	categoryOption.tooltip_text = "按物品类别筛选；仅物品表显示"
	categoryOption.item_selected.connect(OnCategoryOptionSelected)
	_row1.add_child(categoryOption)
	_header.add_child(_row1)

	var _row2 := HFlowContainer.new()
	_row2.add_theme_constant_override("h_separation", 6)
	_row2.add_theme_constant_override("v_separation", 4)
	addButton = Button.new()
	addButton.text = "新建"
	addButton.tooltip_text = "在所有数据末尾追加一条并选中"
	addButton.pressed.connect(OnAddPressed)
	_row2.add_child(addButton)
	insertButton = Button.new()
	insertButton.text = "插入"
	insertButton.tooltip_text = "在当前选中记录之前插入一条；未选中时插到最上方"
	insertButton.pressed.connect(OnInsertPressed)
	_row2.add_child(insertButton)
	duplicateButton = Button.new()
	duplicateButton.text = "复制"
	duplicateButton.pressed.connect(OnDuplicatePressed)
	_row2.add_child(duplicateButton)
	deleteButton = Button.new()
	deleteButton.text = "删除"
	deleteButton.pressed.connect(OnDeletePressed)
	_row2.add_child(deleteButton)

	var _spacer := Control.new()
	_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_row2.add_child(_spacer)

	validateButton = Button.new()
	validateButton.text = "校验"
	validateButton.tooltip_text = "检查 ID、类型、跨表引用和关键表约定；不写盘"
	validateButton.pressed.connect(OnValidatePressed)
	_row2.add_child(validateButton)
	reloadButton = Button.new()
	reloadButton.text = "重读"
	reloadButton.tooltip_text = "丢弃内存修改，从磁盘重读全部表"
	reloadButton.pressed.connect(OnReloadPressed)
	_row2.add_child(reloadButton)
	saveButton = Button.new()
	saveButton.text = "保存"
	saveButton.tooltip_text = "全量保存：把所有改过的表一起写盘；写前自动备份为 .bak"
	saveButton.pressed.connect(OnSavePressed)
	_row2.add_child(saveButton)
	saveCurrentButton = Button.new()
	saveCurrentButton.text = "保存当前"
	saveCurrentButton.tooltip_text = "只保存当前选中的这张表；其他表不动"
	saveCurrentButton.pressed.connect(OnSaveCurrentPressed)
	_row2.add_child(saveCurrentButton)
	_header.add_child(_row2)
	return _header


# ==================== 装载与表切换 ====================

func LoadStore(preferredTable: String = "") -> void:
	var _previous := currentTableId
	var _result: Dictionary = store.LoadAll()
	var _typeResult: Dictionary = {"ok": true, "error": ""}
	if typeStore != null:
		_typeResult = typeStore.LoadTypes()
	dirty.clear()
	newIds.clear()
	invalidControls.clear()
	RefreshItemsIndex()
	PopulateTableOption()
	var _wanted := preferredTable
	if _wanted.is_empty():
		_wanted = _previous
	if _wanted.is_empty() or SCHEMA.GetTable(_wanted).is_empty():
		_wanted = "items"
		if SCHEMA.GetTable(_wanted).is_empty():
			_wanted = str(SCHEMA.TableIds()[0]) if not SCHEMA.TableIds().is_empty() else ""
	SelectTable(_wanted)
	UpdateSaveButton()
	var _errorCount: int = (store.loadErrors as Dictionary).size()
	if _errorCount > 0:
		SetStatus("加载完成，但有 %d 张表读取失败：%s" % [_errorCount, " / ".join(store.loadErrors.keys())], true)
	elif not bool(_typeResult.get("ok", false)):
		SetStatus("内容已加载，但字段类型定义读取失败：" + str(_typeResult.get("error", "")), true)
	else:
		SetStatus("已加载 %d 张表；字段类型在 fieldTypes.json。编辑只改内存，保存才写盘（先备份 .bak）。" % SCHEMA.AllTables().size(), false)


func RefreshItemsIndex() -> void:
	itemsIds.clear()
	itemsLabels.clear()
	var _index: Dictionary = store.RefIndex().get("items", {})
	for _id in _index.keys():
		itemsIds.append(str(_id))
		itemsLabels[str(_id)] = str(_index[_id])


func PopulateTableOption() -> void:
	binding = true
	tableOption.clear()
	optionTableIds.clear()
	for _groupName in SCHEMA.GROUPS:
		var _headerIndex := tableOption.item_count
		tableOption.add_item("── %s ──" % _groupName)
		tableOption.set_item_disabled(_headerIndex, true)
		optionTableIds.append("")
		for _table in SCHEMA.AllTables():
			if str(_table.get("group", "")) != _groupName:
				continue
			var _tableId := str(_table.get("id", ""))
			var _label := str(_table.get("label", _tableId))
			if dirty.has(_tableId):
				_label += " *"
			tableOption.add_item(_label)
			optionTableIds.append(_tableId)
	binding = false


func SelectTable(tableId: String) -> void:
	var _table := SCHEMA.GetTable(tableId)
	if _table.is_empty():
		return
	if not CanLeaveForm():
		RestoreTableOption()
		return
	currentTableId = tableId
	currentRowId = ""
	binding = true
	searchEdit.text = ""
	binding = false
	RefreshCategoryOptions()
	invalidControls.clear()
	UpdateTableOptionSelection()
	UpdateActionButtons()
	RefreshRowList(true)
	UpdateRowTitle()
	formScroll.scroll_vertical = 0
	UpdateSaveButton()


func OnTableOptionSelected(index: int) -> void:
	if binding:
		return
	if index < 0 or index >= optionTableIds.size():
		return
	var _tableId := str(optionTableIds[index])
	if _tableId.is_empty() or _tableId == currentTableId:
		RestoreTableOption()
		return
	if not CanLeaveForm():
		RestoreTableOption()
		return
	SelectTable(_tableId)


func RestoreTableOption() -> void:
	binding = true
	tableOption.select(IndexOfTableOption(currentTableId))
	binding = false


func IndexOfTableOption(tableId: String) -> int:
	for _index in range(optionTableIds.size()):
		if str(optionTableIds[_index]) == tableId:
			return _index
	return -1


func UpdateTableOptionSelection() -> void:
	binding = true
	tableOption.select(IndexOfTableOption(currentTableId))
	binding = false


func UpdateTableOptionLabel(tableId: String) -> void:
	var _index := IndexOfTableOption(tableId)
	if _index < 0:
		return
	var _table := SCHEMA.GetTable(tableId)
	var _label := str(_table.get("label", tableId))
	if dirty.has(tableId):
		_label += " *"
	tableOption.set_item_text(_index, _label)


func OnSearchChanged(_text: String) -> void:
	if binding:
		return
	RefreshRowList(false, false)


func RefreshCategoryOptions() -> void:
	if categoryOption == null:
		return
	categoryOption.clear()
	categoryOption.add_item("全部")
	categoryOption.set_item_metadata(0, "")
	if currentTableId != "items":
		categoryOption.hide()
		return
	var _table := SCHEMA.GetTable("items")
	var _field: Dictionary = SCHEMA.FieldMap(_table).get("category", {})
	for _raw in _field.get("options", []):
		categoryOption.add_item(SCHEMA.OptionLabel(_raw))
		categoryOption.set_item_metadata(categoryOption.item_count - 1, SCHEMA.OptionValue(_raw))
	categoryOption.select(0)
	categoryOption.show()


func SelectedCategory() -> String:
	if categoryOption == null or not categoryOption.visible or categoryOption.selected < 0:
		return ""
	return str(categoryOption.get_item_metadata(categoryOption.selected))


func OnCategoryOptionSelected(_index: int) -> void:
	if binding:
		return
	RefreshRowList(true, false)


func RefreshRowList(pickFirst: bool, rebuildForm: bool = true) -> void:
	if rowList == null:
		return
	rowList.clear()
	listIds.clear()
	var _table := SCHEMA.GetTable(currentTableId)
	var _data: Variant = store.GetData(currentTableId)
	if _table.is_empty():
		listInfo.text = "未选择表"
		return
	if _data == null:
		listInfo.text = "读取失败"
		var _errorText := str(store.loadErrors.get(currentTableId, "未知错误"))
		AddListItem("读取失败：" + _errorText)
		currentRowId = ""
		RebuildForm()
		UpdateActionButtons()
		return
	var _filter := searchEdit.text.strip_edges().to_lower() if searchEdit != null else ""
	var _categoryFilter := SelectedCategory()
	var _kind := str(_table.get("kind", ""))
	if _kind == SCHEMA.KIND_DICT:
		for _key in (_data as Dictionary).keys():
			var _pool := str(_key)
			var _entries: Variant = (_data as Dictionary)[_key]
			var _count := (_entries as Array).size() if _entries is Array else 0
			if not _filter.is_empty() and not _pool.to_lower().contains(_filter):
				continue
			listIds.append(_pool)
			AddListItem(DictRowLabel(_pool, _count))
	elif _kind == SCHEMA.KIND_SINGLE:
		var _rowId := SCHEMA.RowId(_table, _data)
		if _rowId.is_empty():
			_rowId = str(_table.get("label", "单例"))
		listIds.append(_rowId)
		AddListItem(RowLabel(_table, _rowId, _data))
	else:
		for _row in (_data as Array):
			if not (_row is Dictionary):
				continue
			var _rowId := SCHEMA.RowId(_table, _row)
			var _rowName := SCHEMA.RowName(_table, _row)
			if not _categoryFilter.is_empty() and str(_row.get("category", "")) != _categoryFilter:
				continue
			if not _filter.is_empty():
				var _haystack := (_rowId + " " + _rowName).to_lower()
				if not _haystack.contains(_filter):
					continue
			listIds.append(_rowId)
			AddListItem(RowLabel(_table, _rowId, _row))
	listInfo.text = "%d 条" % listIds.size()
	var _targetIndex := listIds.find(currentRowId)
	var _changed := false
	if _targetIndex < 0 and (pickFirst or currentRowId.is_empty()):
		if not listIds.is_empty():
			_targetIndex = 0
			_changed = true
	if _targetIndex >= 0:
		currentRowId = str(listIds[_targetIndex])
		rowList.select(_targetIndex)
		rowList.call_deferred("ensure_current_is_visible")
		if rebuildForm or _changed:
			RebuildForm()
		else:
			UpdateRowTitle()
	elif pickFirst:
		currentRowId = ""
		RebuildForm()
	else:
		rowList.deselect_all()
		UpdateRowTitle()
	UpdateActionButtons()


func RowLabel(table: Dictionary, rowId: String, row: Variant) -> String:
	if str(table.get("kind", "")) == SCHEMA.KIND_SINGLE:
		var _singleName := SCHEMA.RowName(table, row)
		return rowId if _singleName.is_empty() else "%s  ·  %s" % [rowId, _singleName]
	var _name := SCHEMA.RowName(table, row)
	var _displayId := rowId
	# 列表表的行号 = 当前顺序；左侧列表显示「行号 · 名字」，tag 在右侧表单里编辑。
	if SCHEMA.IdIsInt(table) and row is Dictionary:
		_displayId = str((row as Dictionary).get(str(table.get("idKey", "id")), rowId))
	if _name.is_empty() or _name == _displayId:
		return _displayId
	return "%s  ·  %s" % [_displayId, _name]


func DictRowLabel(pool: String, count: int) -> String:
	return "%s  ·  %d 项" % [pool, count]


func AddListItem(text: String) -> void:
	var _index := rowList.add_item(text)
	rowList.set_item_tooltip(_index, text)


func RetitleCurrentListEntry() -> void:
	if rowList == null or currentRowId.is_empty():
		return
	var _index := listIds.find(currentRowId)
	if _index < 0:
		return
	var _table := SCHEMA.GetTable(currentTableId)
	if str(_table.get("kind", "")) == SCHEMA.KIND_DICT:
		var _data: Variant = store.GetData(currentTableId)
		var _entries: Variant = (_data as Dictionary).get(currentRowId, []) if _data is Dictionary else []
		var _count := (_entries as Array).size() if _entries is Array else 0
		rowList.set_item_text(_index, DictRowLabel(currentRowId, _count))
		return
	var _row: Variant = CurrentRow()
	if _row is Dictionary:
		rowList.set_item_text(_index, RowLabel(_table, currentRowId, _row))


func RetitleAfterIdChange(oldId: String, newId: String) -> void:
	if oldId == newId:
		RetitleCurrentListEntry()
		return
	var _index := listIds.find(oldId)
	if _index < 0:
		return
	listIds[_index] = newId
	var _table := SCHEMA.GetTable(currentTableId)
	if str(_table.get("kind", "")) == SCHEMA.KIND_DICT:
		var _data: Variant = store.GetData(currentTableId)
		var _entries: Variant = (_data as Dictionary).get(newId, []) if _data is Dictionary else []
		var _count := (_entries as Array).size() if _entries is Array else 0
		rowList.set_item_text(_index, DictRowLabel(newId, _count))
	else:
		var _row: Variant = CurrentRow()
		if _row is Dictionary:
			rowList.set_item_text(_index, RowLabel(_table, newId, _row))
	rowList.select(_index)


func OnRowSelected(index: int) -> void:
	if binding:
		return
	if index < 0 or index >= listIds.size():
		return
	var _rowId := str(listIds[index])
	if _rowId == currentRowId:
		return
	if not CanLeaveForm():
		ReselectCurrentRow()
		return
	currentRowId = _rowId
	invalidControls.clear()
	RebuildForm()
	UpdateRowTitle()
	UpdateActionButtons()


func ReselectCurrentRow() -> void:
	var _index := listIds.find(currentRowId)
	if _index >= 0:
		rowList.select(_index)


func SelectRowById(rowId: String, rebuild: bool = true) -> bool:
	if not listIds.has(rowId):
		if searchEdit.text.strip_edges().is_empty():
			return false
		binding = true
		searchEdit.text = ""
		binding = false
		RefreshRowList(false)
		if not listIds.has(rowId):
			return false
	var _index := listIds.find(rowId)
	currentRowId = rowId
	rowList.select(_index)
	rowList.call_deferred("ensure_current_is_visible")
	if rebuild:
		invalidControls.clear()
		RebuildForm()
		UpdateRowTitle()
		UpdateActionButtons()
	return true


func UpdateActionButtons() -> void:
	var _table := SCHEMA.GetTable(currentTableId)
	var _kind := str(_table.get("kind", ""))
	var _hasRow := not currentRowId.is_empty() and store.GetData(currentTableId) != null
	addButton.disabled = _kind == SCHEMA.KIND_SINGLE or store.GetData(currentTableId) == null
	insertButton.disabled = _kind != SCHEMA.KIND_LIST or store.GetData(currentTableId) == null
	duplicateButton.disabled = _kind != SCHEMA.KIND_LIST or not _hasRow
	deleteButton.disabled = _kind == SCHEMA.KIND_SINGLE or not _hasRow


func UpdateRowTitle() -> void:
	if rowTitle == null:
		return
	var _table := SCHEMA.GetTable(currentTableId)
	if _table.is_empty():
		rowTitle.text = "未选择表"
		return
	if currentRowId.is_empty():
		rowTitle.text = "%s · 未选择记录" % str(_table.get("label", currentTableId))
		return
	var _dirty := self.dirty.has(currentTableId)
	if typeStore != null and typeStore.dirty and typeStore.HasTable(currentTableId):
		_dirty = true
	rowTitle.text = "%s · %s%s" % [
		str(_table.get("label", currentTableId)),
		currentRowId,
		"  ·  未保存" if _dirty else "",
	]


func MarkDirty(tableId: String = "") -> void:
	var _target := tableId if not tableId.is_empty() else currentTableId
	if _target.is_empty():
		return
	dirty[_target] = true
	UpdateTableOptionLabel(_target)
	UpdateSaveButton()
	UpdateRowTitle()
	InvalidateFindings()


func UpdateSaveButton() -> void:
	if saveButton == null:
		return
	var _typesDirty := typeStore != null and typeStore.dirty
	var _count := dirty.size() + (1 if _typesDirty else 0)
	saveButton.text = "保存 (%d)" % _count if _count > 0 else "保存"
	saveButton.disabled = _count == 0
	saveButton.tooltip_text = "全量保存：把所有改过的表一起写盘；写前自动备份为 .bak"
	if saveCurrentButton != null:
		saveCurrentButton.disabled = not dirty.has(currentTableId)


func ClearDirty(tableId: String) -> void:
	dirty.erase(tableId)
	UpdateTableOptionLabel(tableId)
	UpdateSaveButton()
	UpdateRowTitle()


# ==================== 表单 ====================

func RebuildForm() -> void:
	if form == null:
		return
	interactCanvas = null
	interactRefresh = Callable()
	for _child in form.get_children():
		form.remove_child(_child)
		_child.queue_free()
	fieldControls.clear()
	jsonFields.clear()
	invalidControls.clear()
	var _table := SCHEMA.GetTable(currentTableId)
	if _table.is_empty():
		AddPlaceholder("选择一张表开始编辑")
		return
	if not store.loadErrors.is_empty() and store.loadErrors.has(currentTableId):
		AddPlaceholder("读取失败：" + str(store.loadErrors[currentTableId]))
		return
	if str(_table.get("kind", "")) == SCHEMA.KIND_DICT:
		BuildLootForm(_table)
		return
	var _row = CurrentRow()
	if not (_row is Dictionary):
		AddPlaceholder("选择左侧一条记录")
		return
	var _rowData: Dictionary = _row
	for _group in _table.get("groups", []):
		if not (_group is Dictionary):
			continue
		var _visibleFields: Array = []
		for _field in _group.get("fields", []):
			if not (_field is Dictionary):
				continue
			if bool(_field.get("legacy", false)) or bool(_field.get("hidden", false)):
				continue
			if not FieldVisible(_field, _rowData):
				continue
			_visibleFields.append(_field)
		if _visibleFields.is_empty():
			continue
		AddSection(str(_group.get("title", "")))
		for _field in _visibleFields:
			BuildField(_table, _rowData, _field)
			if str(_field.get("key", "")) == str(_table.get("idKey", "id")) 					and str(_table.get("kind", "")) == SCHEMA.KIND_LIST 					and not SCHEMA.HasExplicitField(_table, "tag"):
				BuildTagField(_rowData)
	BuildExtraFields(_table, _rowData)
	if IsShapeTable(currentTableId):
		BuildInteractSection(currentTableId, _rowData)
	UpdateRowTitle()


func FieldVisible(field: Dictionary, row: Dictionary) -> bool:
	var _condition: Variant = field.get("visibleIf", null)
	# 支持单条规则或规则数组（数组=全部满足才显示）。
	if _condition is Array:
		for _rawRule in (_condition as Array):
			if _rawRule is Dictionary and not RulePasses(_rawRule, row):
				return false
		return true
	if _condition is Dictionary:
		return RulePasses(_condition, row)
	return true


func RulePasses(rule: Dictionary, row: Dictionary) -> bool:
	var _value := str(row.get(str(rule.get("key", "")), "")).strip_edges()
	if bool(rule.get("notEmpty", false)) and _value.is_empty():
		return false
	if rule.has("in"):
		var _allowed: Array = rule.get("in", [])
		for _candidate in _allowed:
			if str(_candidate) == _value:
				return true
		return false
	return true


## 场景表才挂交互画布：建筑/资源/场景物体的行决定世界里的立绘和入口点/占格/通道。
## 场景物体（山脉/山丘/石堆/单石）没有入口点，画布上只用障碍与通道两把刷子。
func IsShapeTable(tableId: String) -> bool:
	return tableId == "buildings" or tableId == "resources" or tableId == "sceneObjects"


func BuildInteractSection(tableId: String, row: Dictionary) -> void:
	var _key := SHAPETABLES.WorldKeyForRow(tableId, row)
	if _key.is_empty():
		return
	AddSection("交互设定")
	var _note := Label.new()
	_note.text = "触发方式在上面的「交互」字段里改。交互点：按住画布上的黄点/橙点直接拖动对焦；Alt + 左键拖拽：实时调整半径大小（贴哪个点就调哪个圈，否则按当前刷子）。左键刷、右键擦：可交互半径 / 交互半径（点格子按画面距离设半径，1 格 = 44 像素，右键归零）、障碍、通道、门（点一格设寻路落点：玩家点这栋建筑时走到这一格再触发）、清空本格。交互点按立绘 UV 保存，改立绘尺寸时点跟着图走。交互点和通道可以重叠，两类都会顶掉同格障碍。"
	_note.add_theme_font_size_override("font_size", 11)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	form.add_child(_note)

	var _canvas = SHAPECANVASSCRIPT.new()
	_canvas.custom_minimum_size = Vector2(0, 300)
	_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var _sprite := str(row.get("sprite", ""))
	if _sprite.is_empty():
		_sprite = SHAPETABLES.DefaultArt(_key)
	_canvas.SetEntry(SHAPETABLES.CanvasEntry(_key), LoadPreviewTexture("image", _sprite))
	# 编辑器热重载有时只换了页面脚本、画布脚本还是缓存里的旧版：新接口先探测再用，
	# 缺了就退回旧行为——否则这里一报错，整段交互区（含立绘尺寸的锁比例）都建不起来。
	var _canvasNewApi: bool = _canvas.has_method("AutoArtSize")
	var _canvasOffset := func(value: Vector2) -> void:
		if not _canvas.has_method("SetArtOffset"):
			return
		# 走 call() 而不是直接调：旧版画布的 set_art_offset 收的是 float，直接调会编译不过。
		if _canvasNewApi:
			_canvas.call("SetArtOffset", value)
		else:
			_canvas.call("SetArtOffset", value.y)
	var _canvasAutoSize := func() -> Vector2:
		if not _canvasNewApi:
			return _canvas.ArtDisplaySize()
		return _canvas.call("AutoArtSize")
	# 这一行手填的立绘偏移 X/Y：只影响这一张图，别的行不填就是 0。
	_canvasOffset.call(Vector2(float(row.get("artOffsetX", 0.0)),
		float(row.get("artOffsetY", 0.0))))
	# 先把这一行存过的立绘尺寸套上，再读交互形状：老数据只有格坐标时，
	# 要按真实显示尺寸反推 UV，否则会按默认 200 高度算出一个偏掉的点。
	var _rowWidth := float(row.get("artWidth", 0.0))
	var _rowHeight := float(row.get("artHeight", 0.0))
	var _cachedSize: Variant = artSizeCache.get(_key)
	var _artSize: Vector2 = _canvas.ArtDisplaySize()
	if _rowWidth > 0.0 and _rowHeight > 0.0:
		_artSize = Vector2(_rowWidth, _rowHeight)
		_canvas.SetArtOverride(_artSize)
	elif _cachedSize is Vector2:
		_artSize = _cachedSize
		_canvas.SetArtOverride(_artSize)
	var _rawShape: Variant = row.get("interact", {})
	_canvas.SetShape(_rawShape if _rawShape is Dictionary else {})
	_canvas.SetTrigger(str(row.get("trigger", SHAPETABLES.TRIGGER_DEFAULT)))
	_canvas.SetRanges(
		float(row.get("interactRange", SHAPETABLES.INTERACT_RANGE_DEFAULT)),
		float(row.get("clickRange", SHAPETABLES.CLICK_RANGE_DEFAULT)))

	# 立绘尺寸：写回表里的 art_width/art_height，运行时按同一尺寸画；
	# 占地、交互圈和编辑器预览都跟这份尺寸走。0/空 = 按默认高度/宽度上限自动算。
	# 用流式容器：面板窄时自动折行，不会把表单最小宽度顶大。
	var _artRow := HFlowContainer.new()
	_artRow.add_theme_constant_override("h_separation", 4)
	_artRow.add_theme_constant_override("v_separation", 4)
	_artRow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var _artLabel := Label.new()
	_artLabel.text = "立绘尺寸（保存后游戏生效）"
	_artLabel.add_theme_font_size_override("font_size", 11)
	_artRow.add_child(_artLabel)
	var _xSpin := SpinBox.new()
	_xSpin.min_value = 8.0
	_xSpin.max_value = 2000.0
	_xSpin.step = 0.1
	_xSpin.suffix = " X"
	_xSpin.custom_minimum_size = Vector2(82, 0)
	_artRow.add_child(_xSpin)
	var _ySpin := SpinBox.new()
	_ySpin.min_value = 8.0
	_ySpin.max_value = 2000.0
	_ySpin.step = 0.1
	_ySpin.suffix = " Y"
	_ySpin.custom_minimum_size = Vector2(82, 0)
	_artRow.add_child(_ySpin)
	var _ratioLock := CheckBox.new()
	_ratioLock.text = "锁比例"
	_ratioLock.tooltip_text = "打开后改 X，Y 按当前比例跟随；改 Y 同理"
	_ratioLock.button_pressed = true
	_artRow.add_child(_ratioLock)
	var _artReset := Button.new()
	_artReset.text = "自动"
	_artReset.tooltip_text = "恢复按立绘原始尺寸自动适配"
	_artRow.add_child(_artReset)
	# 一眼分清「自动算出来的默认值」和「你设过、存过盘的值」：
	# 两个框里的数字长得一样，只有这里会变。
	var _sizeState := Label.new()
	_sizeState.add_theme_font_size_override("font_size", 11)
	_artRow.add_child(_sizeState)
	var _markSizeState := func(overridden: bool) -> void:
		_sizeState.text = "已设" if overridden else "默认"
		_sizeState.add_theme_color_override("font_color",
			Color(0.62, 0.86, 0.62, 1.0) if overridden else COLOR_MUTED)
	# 存了值但和自动值一样（差不到 1 像素），等于没改：也按「默认」显示，免得以为生效了。
	var _sizeIsCustom := func(a: Vector2, b: Vector2) -> bool:
		return absf(a.x - b.x) > 1.0 or absf(a.y - b.y) > 1.0
	_markSizeState.call(_rowWidth > 0.0 and _rowHeight > 0.0
		and _sizeIsCustom.call(Vector2(_rowWidth, _rowHeight), _canvasAutoSize.call()))
	form.add_child(_artRow)

	_xSpin.set_value_no_signal(_artSize.x)
	_ySpin.set_value_no_signal(_artSize.y)
	var _aspect: Array = [_artSize.y / maxf(1.0, _artSize.x)]

	var _applyArtSize := func() -> void:
		var _target := Vector2(float(_xSpin.value), float(_ySpin.value))
		artSizeCache[_key] = _target
		row["artWidth"] = snappedf(_target.x, 0.1)
		row["artHeight"] = snappedf(_target.y, 0.1)
		MarkDirty(tableId)
		_canvas.SetArtOverride(_target)
		_markSizeState.call(_sizeIsCustom.call(_target, _canvasAutoSize.call()))
	_xSpin.value_changed.connect(func(value: float) -> void:
		if _ratioLock.button_pressed:
			_ySpin.set_value_no_signal(maxf(8.0, value * float(_aspect[0])))
		else:
			_aspect[0] = float(_ySpin.value) / maxf(1.0, float(_xSpin.value))
		_applyArtSize.call())
	_ySpin.value_changed.connect(func(value: float) -> void:
		if _ratioLock.button_pressed:
			_xSpin.set_value_no_signal(maxf(8.0, value / maxf(0.0001, float(_aspect[0]))))
		else:
			_aspect[0] = float(_ySpin.value) / maxf(1.0, float(_xSpin.value))
		_applyArtSize.call())
	_artReset.pressed.connect(func() -> void:
		artSizeCache.erase(_key)
		row.erase("artWidth")
		row.erase("artHeight")
		MarkDirty(tableId)
		_canvas.SetArtOverride(Vector2.ZERO)
		var _auto: Vector2 = _canvas.ArtDisplaySize()
		_xSpin.set_value_no_signal(_auto.x)
		_ySpin.set_value_no_signal(_auto.y)
		_aspect[0] = _auto.y / maxf(1.0, _auto.x)
		_markSizeState.call(false))

	var _status := Label.new()
	_status.add_theme_font_size_override("font_size", 11)
	# 必须换行：否则长文案会把整个表单的最小宽度撑大，把面板右侧顶出可视区。
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var _refresh := func() -> void:
		var _outerPoint: Variant = _canvas.CurrentPoint()
		var _innerPoint: Variant = _canvas.CurrentClickPoint()
		var _outerText := "未设"
		if _outerPoint is Vector2:
			_outerText = "(%.2f, %.2f)" % [_outerPoint.x, _outerPoint.y]
		var _innerText := "与可交互点重合（拖橙点可分开）"
		if _innerPoint is Vector2 and not SHAPETABLES.PointsEqual(_outerPoint, _innerPoint):
			_innerText = "(%.2f, %.2f)" % [_innerPoint.x, _innerPoint.y]
		var _shape: Dictionary = _canvas.GetShape()
		var _blockedText := "障碍 自动"
		if SHAPETABLES.HasBlocked(_shape):
			_blockedText = "障碍 %d 格（手动）" % int(_canvas.BlockCount())
		_status.text = "可交互点 %s · %.1f 格 | 交互点 %s · %.1f 格 | 触发 %s | %s | 通道 %d 格" % [
			_outerText, _canvas.InteractRange(),
			_innerText, _canvas.ClickRange(),
			TriggerLabel(_canvas.Trigger()),
			_blockedText, int(_canvas.PassageCount())]
	var _apply := func() -> void:
		var _shape: Dictionary = _canvas.GetShape()
		if _shape.is_empty():
			row.erase("interact")
		else:
			row["interact"] = _shape
		MarkDirty(tableId)
		_refresh.call()

	form.add_child(_canvas)
	form.add_child(_status)
	_refresh.call()
	interactCanvas = _canvas
	interactRefresh = _refresh
	_canvas.ShapeEdited.connect(func() -> void: _apply.call())
	_canvas.RangeEdited.connect(func(kind: String, value: float) -> void:
		row[kind] = value
		MarkDirty(tableId)
		# 同步上面的数字框，避免切走时旧值把画布刚设的半径覆盖回去。
		var _spin: Variant = fieldControls.get(kind)
		if _spin is SpinBox:
			(_spin as SpinBox).set_value_no_signal(value)
		# 只改半径也要把点数据重写一遍：老行没有 point_uv，不重写就永远不会补上。
		_apply.call()
	)

	var _buttons := HFlowContainer.new()
	_buttons.add_theme_constant_override("h_separation", 4)
	_buttons.add_theme_constant_override("v_separation", 4)
	_buttons.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	form.add_child(_buttons)
	var _group := ButtonGroup.new()
	# 没有单独的「交互点」模式：交互点靠直接拖动黄点定位，半径刷子负责落点与调半径。
	_canvas.SetMode(3)
	var _outerButton := ShapeModeButton("可交互半径", _group, true)
	_outerButton.tooltip_text = "点格子：半径 = 该格到交互点在画面上的距离（1 格 = 44 像素）；还没有交互点时这一下先落点；右键归零"
	_outerButton.pressed.connect(func() -> void: _canvas.SetMode(3))
	_buttons.add_child(_outerButton)
	var _innerButton := ShapeModeButton("交互半径", _group, false)
	_innerButton.tooltip_text = "点格子：半径 = 该格到交互点在画面上的距离（1 格 = 44 像素）；右键归零"
	_innerButton.pressed.connect(func() -> void: _canvas.SetMode(4))
	_buttons.add_child(_innerButton)
	var _blockButton := ShapeModeButton("障碍", _group, false)
	_blockButton.pressed.connect(func() -> void: _canvas.SetMode(1))
	_buttons.add_child(_blockButton)
	# 一键按立绘刷满：手画障碍是「完全替代」自动占地，少画一格人就走进山体里。
	# 这个按钮把立绘真正盖住的格一次刷上（与没画时的自动采样同一套），再手动加减。
	var _fillButton := Button.new()
	_fillButton.text = "按立绘刷满红格"
	_fillButton.tooltip_text = "把立绘真正盖住的格子一次刷成不可走；与没画红格时的自动占地同一套采样，刷完可右键逐格擦"
	_fillButton.pressed.connect(func() -> void:
		var _added: int = _canvas.FillBlockedFromArt()
		_apply.call()
		_status.text = "按立绘刷入 %d 格（现在手动障碍 %d 格）" % [_added, int(_canvas.BlockCount())])
	_buttons.add_child(_fillButton)
	var _doorButton := ShapeModeButton("门", _group, false)
	_doorButton.tooltip_text = "点一格：设为「门」= 寻路落点 + 黄圈圆心。黄圈（click_range）画在门上 = 触发区：进入门上的黄圈后，点击/按键才真正触发；白圈（interact_range）只负责显示“...”图标，与触发无关。最准是点门洞/红格缺口那一格；点在门板上也行，运行时会垂到门前地面再取最近可走格。右键清除"
	_doorButton.pressed.connect(func() -> void: _canvas.SetMode(6))
	_buttons.add_child(_doorButton)
	var _passageButton := ShapeModeButton("通道", _group, false)
	_passageButton.pressed.connect(func() -> void: _canvas.SetMode(2))
	_buttons.add_child(_passageButton)
	var _clearCellButton := ShapeModeButton("清空本格", _group, false)
	_clearCellButton.tooltip_text = "点格子清掉该格的交互点/障碍/通道，可按住左键连拖连清；其他格不动"
	_clearCellButton.pressed.connect(func() -> void: _canvas.SetMode(5))
	_buttons.add_child(_clearCellButton)
	var _clearButton := Button.new()
	_clearButton.text = "清空本物件"
	_clearButton.tooltip_text = "清掉这个物件的全部交互点/障碍/通道"
	_clearButton.pressed.connect(func() -> void: _canvas.ClearCurrent())
	_buttons.add_child(_clearButton)

	# 立绘偏移：一行 X / Y，只影响这一行，改完立刻重画。
	var _offsetRow := HFlowContainer.new()
	_offsetRow.add_theme_constant_override("h_separation", 4)
	_offsetRow.add_theme_constant_override("v_separation", 4)
	_offsetRow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var _offsetTitle := Label.new()
	_offsetTitle.text = "立绘偏移"
	_offsetTitle.add_theme_font_size_override("font_size", 11)
	_offsetTitle.add_theme_color_override("font_color", COLOR_MUTED)
	_offsetRow.add_child(_offsetTitle)
	for _axis in [["X", "artOffsetX", "右"], ["Y", "artOffsetY", "下"]]:
		var _tag := Label.new()
		_tag.text = str(_axis[0])
		_tag.custom_minimum_size = Vector2(12, 0)
		_tag.add_theme_font_size_override("font_size", 11)
		_offsetRow.add_child(_tag)
		var _keyName := str(_axis[1])
		var _spin := SpinBox.new()
		_spin.min_value = -400.0
		_spin.max_value = 400.0
		_spin.step = 1.0
		_spin.custom_minimum_size = Vector2(84, 0)
		_spin.tooltip_text = "整张立绘往%s挪多少像素；0 = 默认位置（可见底边压格心、水平居中）" % str(_axis[2])
		_spin.set_value_no_signal(float(row.get(_keyName, 0.0)))
		_spin.value_changed.connect(func(value: float) -> void:
			row[_keyName] = snappedf(value, 0.1)
			MarkDirty(tableId)
			_canvasOffset.call(Vector2(float(row.get("artOffsetX", 0.0)),
				float(row.get("artOffsetY", 0.0)))))
		_offsetRow.add_child(_spin)
	form.add_child(_offsetRow)


func InteractLabel(text: String) -> Label:
	var _label := Label.new()
	_label.text = text
	_label.add_theme_font_size_override("font_size", 11)
	return _label


func InteractSpin(parent: HBoxContainer, labelText: String, value: float) -> SpinBox:
	parent.add_child(InteractLabel(labelText))
	var _spin := SpinBox.new()
	_spin.min_value = 0.0
	_spin.max_value = 12.0
	_spin.step = 1.0
	_spin.value = value
	_spin.suffix = " 格"
	_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(_spin)
	return _spin


func SelectTrigger(option: OptionButton, Trigger: String) -> void:
	for _index in range(option.item_count):
		if str(option.get_item_metadata(_index)) == Trigger:
			option.select(_index)
			return
	option.select(2)


func TriggerLabel(Trigger: String) -> String:
	match Trigger:
		"enter":
			return "进入"
		"key":
			return "按键"
		_:
			return "鼠标点击"


func ShapeModeButton(text: String, group: ButtonGroup, pressed: bool) -> Button:
	var _button := Button.new()
	_button.text = text
	_button.toggle_mode = true
	_button.button_group = group
	_button.button_pressed = pressed
	_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return _button


func AddPlaceholder(text: String) -> void:
	var _label := Label.new()
	_label.text = text
	_label.add_theme_color_override("font_color", COLOR_MUTED)
	form.add_child(_label)


func AddSection(title: String) -> void:
	if title.is_empty():
		return
	var _label := Label.new()
	_label.text = title
	_label.add_theme_font_size_override("font_size", 14)
	_label.add_theme_color_override("font_color", COLOR_MUTED)
	form.add_child(_label)
	var _line := HSeparator.new()
	form.add_child(_line)


func BuildField(table: Dictionary, row: Dictionary, field: Dictionary) -> void:
	var _key := str(field.get("key", ""))
	var _type := str(field.get("type", ""))
	match _type:
		"id":
			BuildIdField(table, row, field)
		"string":
			BuildLineField(row, field)
		"text":
			BuildTextField(row, field)
		"int", "float":
			BuildNumberField(row, field, _type)
		"bool":
			BuildBoolField(row, field)
		"enum":
			BuildEnumField(row, field)
		"aiGraph":
			BuildAiGraphField(row, field)
		"ref":
			BuildRefField(row, field)
		"refList":
			BuildRefListField(row, field)
		"refLevelMap":
			BuildRefLevelMapField(row, field)
		"stringList":
			BuildStringListField(row, field)
		"intList":
			BuildIntListField(row, field)
		"numMap":
			BuildNumMapField(row, field)
		"gatherOutputs":
			BuildGatherOutputsField(row, field)
		"craftComponents":
			BuildCraftComponentsField(row, field)
		"struct":
			BuildStructField(row, field)
		"structList":
			BuildStructListField(row, field)
		"talentGrid":
			BuildTalentGridField(row, field)
		"questObjectives":
			BuildQuestEntriesField(row, field, QUESTENTRIESEDITOR.MODE_OBJECTIVES)
		"questConditions":
			BuildQuestEntriesField(row, field, QUESTENTRIESEDITOR.MODE_CONDITIONS)
		"questRewards":
			BuildQuestEntriesField(row, field, QUESTENTRIESEDITOR.MODE_REWARDS)
		"json":
			BuildJsonField(row, field)
		"heroPick":
			BuildHeroPickField(row, field)
		"heroPickList":
			BuildHeroPickListField(row, field)
		"intRange":
			BuildIntRangeField(row, field)
		"icon", "image":
			BuildImageField(row, field)
		"color":
			BuildColorField(row, field)
		_:
			BuildLineField(row, field)


func BuildIdField(table: Dictionary, row: Dictionary, field: Dictionary) -> void:
	var _key := str(field.get("key", ""))
	var _isNew := IsNew(currentTableId, currentRowId)
	var _intId := SCHEMA.IdIsInt(table)
	var _box := VBoxContainer.new()
	var _edit := LineEdit.new()
	_edit.text = str(row.get(_key, ""))
	_edit.editable = _isNew and not _intId and not bool(field.get("readonly", false))
	_edit.tooltip_text = "int 行号：按列表顺序自动排 1..N，删行后自动顺移，不可改" if _intId else ("新建时可改；保存后 ID 作为引用键只读" if not _isNew else "新 ID，保存后锁定")
	_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var _error := MakeErrorLabel()
	_edit.text_changed.connect(func(text: String) -> void:
		if binding or not _isNew or _intId:
			return
		ApplyNewId(table, row, _key, text, _error)
	)
	_edit.focus_exited.connect(func() -> void:
		if not _isNew or _intId:
			return
		var _applied := str(row.get(_key, ""))
		if _edit.text.strip_edges() != _applied:
			binding = true
			_edit.text = _applied
			binding = false
			ClearInvalid("f:" + _key, _error)
	)
	_box.add_child(_edit)
	_box.add_child(_error)
	fieldControls[_key] = _edit
	AddFormRow(field, _box)


func BuildTagField(row: Dictionary) -> void:
	var _edit := LineEdit.new()
	_edit.text = str(row.get("tag", ""))
	_edit.placeholder_text = "留空：按名称识别，不写入 tag"
	_edit.tooltip_text = "查找索引；留空保存时不写 tag，运行时按显示名称识别"
	_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_edit.text_changed.connect(func(text: String) -> void:
		if binding:
			return
		SetFieldValue(row, "tag", text)
	)
	fieldControls["tag"] = _edit
	var _field := SCHEMA.TagField()
	_field["hint"] = "查找索引；留空保存时不写 tag，运行时按显示名称识别"
	AddFormRow(_field, _edit)


func ApplyNewId(table: Dictionary, row: Dictionary, key: String, text: String, error: Label) -> void:
	if SCHEMA.IdIsInt(table):
		return
	var _newId := text.strip_edges()
	var _tableId := currentTableId
	var _oldId := currentRowId
	if _newId.is_empty():
		MarkInvalid("f:" + key, "ID 不能为空", fieldControls.get(key), error)
		return
	var _ids: Array = store.ExistingIds(_tableId)
	if _newId != _oldId and _ids.has(_newId):
		MarkInvalid("f:" + key, "ID 已存在", fieldControls.get(key), error)
		return
	if _newId == _oldId:
		ClearInvalid("f:" + key, error)
		return
	var _data: Variant = store.GetData(_tableId)
	if str(table.get("kind", "")) == SCHEMA.KIND_DICT:
		var _dict: Dictionary = _data
		if not _dict.has(_oldId):
			return
		var _value: Variant = _dict[_oldId]
		var _rebuilt: Dictionary = {}
		for _existingKey in _dict.keys():
			if str(_existingKey) == _oldId:
				_rebuilt[_newId] = _value
			else:
				_rebuilt[str(_existingKey)] = _dict[_existingKey]
		_dict.clear()
		for _existingKey in _rebuilt.keys():
			_dict[_existingKey] = _rebuilt[_existingKey]
	else:
		row[key] = _newId
	if newIds.has(_tableId) and (newIds[_tableId] as Dictionary).has(_oldId):
		(newIds[_tableId] as Dictionary).erase(_oldId)
		(newIds[_tableId] as Dictionary)[_newId] = true
	currentRowId = _newId
	ClearInvalid("f:" + key, error)
	MarkDirty(_tableId)
	RetitleAfterIdChange(_oldId, _newId)
	UpdateRowTitle()


func BuildLineField(row: Dictionary, field: Dictionary) -> void:
	var _key := str(field.get("key", ""))
	var _edit := LineEdit.new()
	var _initial: Variant = row.get(_key, "")
	if str(_initial).strip_edges().is_empty() and field.has("fallbackKey"):
		_initial = row.get(str(field.get("fallbackKey", "")), "")
	_edit.text = str(_initial)
	_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_edit.text_changed.connect(func(text: String) -> void:
		if not binding:
			SetFieldValue(row, _key, text)
	)
	fieldControls[_key] = _edit
	AddFormRow(field, _edit)


## 颜色字段：点击色板打开取色器，存 6 位十六进制 RGB（不带 #），与旧数据兼容。
func BuildColorField(row: Dictionary, field: Dictionary) -> void:
	var _key := str(field.get("key", ""))
	var _hex := ColorHex(row.get(_key, field.get("default", "")))
	var _box := HBoxContainer.new()
	_box.add_theme_constant_override("separation", 8)
	var _picker := ColorPickerButton.new()
	_picker.edit_alpha = false
	_picker.custom_minimum_size = Vector2(72, 26)
	_picker.color = Color.html(_hex) if not _hex.is_empty() else Color.WHITE
	_picker.tooltip_text = "点击打开色板选择颜色"
	var _hexLabel := Label.new()
	_hexLabel.text = ("#" + _hex) if not _hex.is_empty() else "未设置"
	_hexLabel.add_theme_color_override("font_color", COLOR_MUTED)
	_hexLabel.tooltip_text = "保存值：6 位十六进制 RGB（不带 #）"
	_box.add_child(_picker)
	_box.add_child(_hexLabel)
	_picker.color_changed.connect(func(color: Color) -> void:
		if binding:
			return
		var _text := color.to_html(false)
		_hexLabel.text = "#" + _text
		SetFieldValue(row, _key, _text)
	)
	fieldControls[_key] = _picker
	AddFormRow(field, _box)


## 把数据里的颜色值规范成 6 位小写十六进制；3 位缩写自动展开，非法值给空串。
static func ColorHex(raw: Variant) -> String:
	var _text := str(raw).strip_edges().trim_prefix("#").to_lower()
	if _text.length() == 3:
		_text = "%s%s%s%s%s%s" % [_text[0], _text[0], _text[1], _text[1], _text[2], _text[2]]
	if _text.length() != 6:
		return ""
	for _i in range(6):
		if not "0123456789abcdef".contains(_text[_i]):
			return ""
	return _text


func BuildTextField(row: Dictionary, field: Dictionary) -> void:
	var _key := str(field.get("key", ""))
	var _edit := TextEdit.new()
	_edit.text = str(row.get(_key, ""))
	_edit.custom_minimum_size = Vector2(0, 78)
	_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_edit.text_changed.connect(func() -> void:
		if not binding:
			SetFieldValue(row, _key, _edit.text)
	)
	fieldControls[_key] = _edit
	AddStackedRow(field, _edit)


func BuildNumberField(row: Dictionary, field: Dictionary, type: String) -> void:
	var _key := str(field.get("key", ""))
	var _spin := SpinBox.new()
	_spin.min_value = -999999999.0
	_spin.max_value = 999999999.0
	_spin.allow_greater = true
	_spin.allow_lesser = true
	_spin.step = 1.0 if type == "int" else float(field.get("step", 0.001))
	_spin.rounded = type == "int"
	_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_spin.value = float(row.get(_key, 0.0))
	_spin.tooltip_text = "整数" if type == "int" else "浮点"
	_spin.value_changed.connect(func(value: float) -> void:
		if binding:
			return
		if type == "int":
			SetFieldValue(row, _key, int(roundf(value)))
		else:
			SetFieldValue(row, _key, value)
	)
	fieldControls[_key] = _spin
	AddFormRow(field, _spin)


func BuildBoolField(row: Dictionary, field: Dictionary) -> void:
	var _key := str(field.get("key", ""))
	var _check := CheckBox.new()
	_check.button_pressed = bool(row.get(_key, false))
	_check.text = "启用"
	_check.toggled.connect(func(pressed: bool) -> void:
		if not binding:
			SetFieldValue(row, _key, pressed)
	)
	fieldControls[_key] = _check
	AddFormRow(field, _check)


func BuildEnumField(row: Dictionary, field: Dictionary) -> void:
	var _key := str(field.get("key", ""))
	var _values: Array = []
	for _option in field.get("options", []):
		_values.append(SCHEMA.OptionRawValue(_option))
	var _current: Variant = row.get(_key, "")
	# JSON 回来的整数枚举是 1.0；先归成 int，避免下拉显示成“1.0”而不是“白”。
	if _current is float and is_equal_approx(float(_current), roundf(float(_current))):
		_current = int(_current)
		row[_key] = _current
	var _currentKey := EnumKey(_current)
	var _labels: Array = []
	for _option in field.get("options", []):
		_labels.append(SCHEMA.OptionLabel(_option))
	var _matched := false
	for _value in _values:
		if EnumKey(_value) == _currentKey:
			_matched = true
			break
	if _currentKey.is_empty():
		_values.append("")
		_labels.append("（空）")
	elif not _matched:
		_values.append(_current)
		_labels.append("（当前）" + EnumLabel(_current))
	var _optionButton := OptionButton.new()
	_optionButton.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for _index in range(_values.size()):
		_optionButton.add_item(str(_labels[_index]))
	var _selected := -1
	for _index in range(_values.size()):
		if EnumKey(_values[_index]) == _currentKey:
			_selected = _index
			break
	_optionButton.select(_selected if _selected >= 0 else 0)
	_optionButton.item_selected.connect(func(_index: int) -> void:
		if binding:
			return
		SetFieldValue(row, _key, _values[_index])
	)
	fieldControls[_key] = _optionButton
	AddFormRow(field, _optionButton)


## 枚举比较键：整数与整值浮点按同一个键比较，避免 1.0 与 1 掉成两项。
static func EnumKey(value: Variant) -> String:
	if value is float and is_equal_approx(float(value), roundf(float(value))):
		return str(int(value))
	if value is int:
		return str(value)
	return str(value).strip_edges()


## 未匹配值显示：整值浮点不显示小数点。
static func EnumLabel(value: Variant) -> String:
	if value is float and is_equal_approx(float(value), roundf(float(value))):
		return str(int(value))
	return str(value)


## AI 模板下拉：选项来自 Assets/Config/ai 的 JSON，空值=通用默认 AI；可输入 id/名称筛选。
func BuildAiGraphField(row: Dictionary, field: Dictionary) -> void:
	var _key := str(field.get("key", ""))
	var _current := str(row.get(_key, "")).strip_edges()
	var _candidates: Array = [{"key": "", "id": "", "tag": "", "label": "（默认 AI）", "row": {}}]
	for _treeId in ScanAiTrees():
		var _fullLabel := AiTreeLabel(str(_treeId))
		var _display := _fullLabel.trim_prefix(str(_treeId) + " · ")
		_candidates.append({"key": str(_treeId), "id": str(_treeId), "tag": "",
			"label": _display, "row": {}})
	var _picker := QUESTTARGETPICKER.new()
	_picker.Setup(_candidates, _current)
	_picker.Picked.connect(func(pickedKey: String) -> void:
		if not binding:
			SetFieldValue(row, _key, pickedKey)
	)
	fieldControls[_key] = _picker
	AddFormRow(field, _picker)


func ScanAiTrees() -> Array:
	var _result: Array = []
	var _dir := DirAccess.open("res://Assets/Config/ai")
	if _dir == null:
		return _result
	_dir.list_dir_begin()
	var _fileName := _dir.get_next()
	while not _fileName.is_empty():
		if not _dir.current_is_dir() and _fileName.get_extension().to_lower() == "json":
			_result.append(_fileName.get_basename())
		_fileName = _dir.get_next()
	_dir.list_dir_end()
	_result.sort()
	return _result


func AiTreeLabel(treeId: String) -> String:
	if aiLabelCache.has(treeId):
		return str(aiLabelCache[treeId])
	var _label := treeId
	var _path := "res://Assets/Config/ai/%s.json" % treeId
	if FileAccess.file_exists(_path):
		var _parser := JSON.new()
		if _parser.parse(FileAccess.get_file_as_string(_path)) == OK and _parser.data is Dictionary:
			var _display := str((_parser.data as Dictionary).get("name", "")).strip_edges()
			if not _display.is_empty():
				_label = "%s · %s" % [treeId, _display]
	aiLabelCache[treeId] = _label
	return _label


func BuildRefField(row: Dictionary, field: Dictionary) -> void:
	var _key := str(field.get("key", ""))
	var _target := str(field.get("ref", ""))
	var _allowEmpty := bool(field.get("allowEmpty", true))
	var _current := str(row.get(_key, ""))
	var _filter: Dictionary = field.get("refFilter", {}) if field.has("refFilter") else {}
	var _candidates := PickerCandidates(_target, _filter, str(field.get("refKey", "")))
	if _allowEmpty or _current.is_empty():
		_candidates.push_front({"key": "", "id": "", "tag": "", "label": "（空）", "row": {}})
	var _box := HBoxContainer.new()
	_box.add_theme_constant_override("separation", 4)
	var _picker := QUESTTARGETPICKER.new()
	_picker.Setup(_candidates, _current)
	_picker.SetJumpEnabled(true)
	_picker.Picked.connect(func(pickedKey: String) -> void:
		if not binding:
			SetFieldValue(row, _key, pickedKey)
	)
	_picker.JumpRequested.connect(func(pickedKey: String) -> void:
		if not pickedKey.is_empty():
			JumpToRef(_target, pickedKey)
	)
	_box.add_child(_picker)
	var _jump := Button.new()
	_jump.text = "转到"
	_jump.tooltip_text = "切到目标表并选中这一条"
	_jump.pressed.connect(func() -> void:
		var _refId := str(row.get(_key, ""))
		if _refId.is_empty():
			SetStatus("当前引用为空", true)
		else:
			JumpToRef(_target, _refId)
	)
	_box.add_child(_jump)
	fieldControls[_key] = _picker
	AddFormRow(field, _box)


## 可筛选下拉的候选：key = 身份键（tag→name→id），并带 id/tag/名称供搜索和显示。
func PickerCandidates(target: String, filter: Dictionary = {}, keyMode: String = "") -> Array:
	var _table := SCHEMA.GetTable(target)
	var _data: Variant = store.GetData(target)
	var _out: Array = []
	if _table.is_empty() or _data == null:
		return _out
	var _kind := str(_table.get("kind", ""))
	if _kind == SCHEMA.KIND_DICT:
		for _key in (_data as Dictionary).keys():
			_out.append({"key": str(_key), "id": str(_key), "tag": "", "label": str(_key), "row": {}})
		return _out
	if _kind == SCHEMA.KIND_SINGLE:
		if _data is Dictionary:
			var _singleKey := SCHEMA.RowId(_table, _data)
			if not _singleKey.is_empty():
				_out.append(PickerCandidate(_table, _data, _singleKey))
		return _out
	for _rawRow in (_data as Array):
		if not (_rawRow is Dictionary):
			continue
		var _row: Dictionary = _rawRow
		var _matched := true
		for _filterKey in filter.keys():
			if str(_row.get(str(_filterKey), "")) != str(filter[_filterKey]):
				_matched = false
				break
		if not _matched:
			continue
		var _key := str(_row.get(str(_table.get("idKey", "id")), "")) if keyMode == "id" else SCHEMA.RowId(_table, _row)
		if _key.is_empty():
			continue
		_out.append(PickerCandidate(_table, _row, _key))
	return _out


func PickerCandidate(table: Dictionary, row: Dictionary, key: String) -> Dictionary:
	var _tag := str(row.get(str(table.get("tagKey", "tag")), "")).strip_edges()
	var _name := SCHEMA.RowName(table, row)
	return {
		"key": key,
		"id": row.get(str(table.get("idKey", "id")), ""),
		"tag": _tag,
		"label": _name if not _name.is_empty() else key,
		"row": row,
	}


func BuildRefListField(row: Dictionary, field: Dictionary) -> void:
	var _key := str(field.get("key", ""))
	var _target := str(field.get("ref", ""))
	var _current: Variant = row.get(_key, [])
	var _ids: Array = _current if _current is Array else []
	var _box := HBoxContainer.new()
	_box.add_theme_constant_override("separation", 4)
	var _pick := Button.new()
	_pick.text = "选择… (%d 项)" % _ids.size()
	_pick.pressed.connect(func() -> void:
		OpenRefPopup(_target, _key, row, field)
	)
	_box.add_child(_pick)
	var _preview := Label.new()
	_preview.text = IdsPreview(_ids)
	_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview.add_theme_color_override("font_color", COLOR_MUTED)
	_box.add_child(_preview)
	var _clearButton := Button.new()
	_clearButton.text = "清空"
	_clearButton.pressed.connect(func() -> void:
		AskConfirm(
			"确定清空「%s」的选择？\n清空只改内存，点保存后写盘。" % str(field.get("label", "引用")),
			"callback",
			func() -> void:
				SetFieldValue(row, _key, [])
				RebuildForm()
		)
	)
	_box.add_child(_clearButton)
	fieldControls[_key] = _pick
	AddFormRow(field, _box)


func BuildRefLevelMapField(row: Dictionary, field: Dictionary) -> void:
	var _key := str(field.get("key", ""))
	var _map: Dictionary
	if row.get(_key) is Dictionary:
		_map = row[_key]
	else:
		_map = {}
		row[_key] = _map
	var _box := VBoxContainer.new()
	_box.add_theme_constant_override("separation", 3)
	var _rowsBox := VBoxContainer.new()
	_rowsBox.name = "Rows"
	_rowsBox.add_theme_constant_override("separation", 3)
	_box.add_child(_rowsBox)
	var _addCallback := func() -> void:
		if ConfigAddEntry(row, field):
			RebuildConfigRows(_rowsBox, row, field)
			MarkDirty()
	var _clearCallback := func() -> void:
		(row.get(_key, {}) as Dictionary).clear()
		RebuildConfigRows(_rowsBox, row, field)
		MarkDirty()
	_box.add_child(MakeAddClearPair(
		"添加",
		"清空",
		_addCallback,
		"确定清空「%s」的全部条目？\n清空只改内存，点保存后写盘。" % str(field.get("label", "配置")),
		_clearCallback
	))
	RebuildConfigRows(_rowsBox, row, field)
	fieldControls[_key] = _rowsBox
	AddFormRow(field, _box)


func MakeAddClearPair(addText: String, clearText: String, onAdd: Callable, confirmText: String, onClear: Callable) -> HBoxContainer:
	var _pair := HBoxContainer.new()
	_pair.add_theme_constant_override("separation", 2)
	var _add := Button.new()
	_add.text = addText
	_add.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add.pressed.connect(onAdd)
	_pair.add_child(_add)
	var _clear := Button.new()
	_clear.text = clearText
	_clear.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_clear.pressed.connect(func() -> void:
		AskConfirm(confirmText, "callback", onClear)
	)
	_pair.add_child(_clear)
	return _pair


## 单条引用的可选项：带 ref_filter 时按行过滤（键用 ref_key/tag），否则用全表 tag 索引。
func RefEntriesFor(field: Dictionary) -> Dictionary:
	var _filter: Dictionary = field.get("refFilter", {}) if field.has("refFilter") else {}
	if _filter.is_empty():
		return RefEntries(str(field.get("ref", "")))
	var _ids: Array = []
	var _labels: Array = []
	for _entry in RefRows(str(field.get("ref", "")), _filter, str(field.get("refKey", ""))):
		_ids.append(str(_entry.get("key", "")))
		_labels.append(str(_entry.get("label", "")))
	return {"ids": _ids, "labels": _labels}


func ConfigEntries(field: Dictionary) -> Array:
	var _target := str(field.get("ref", ""))
	var _filter: Dictionary = field.get("refFilter", {}) if field.has("refFilter") else {}
	return RefRows(_target, _filter, str(field.get("refKey", "")))


func ConfigAddEntry(row: Dictionary, field: Dictionary) -> bool:
	var _key := str(field.get("key", ""))
	var _map: Dictionary = row.get(_key, {})
	var _used: Dictionary = {}
	for _rawKey in _map.keys():
		_used[str(_rawKey)] = true
	for _rawEntry in ConfigEntries(field):
		var _entry: Dictionary = _rawEntry
		var _entryKey := str(_entry.get("key", ""))
		if _entryKey.is_empty() or _used.has(_entryKey):
			continue
		_map[_entryKey] = 1
		return true
	SetStatus("没有更多可添加的%s" % str(field.get("label", "数据")), true)
	return false


func RebuildConfigRows(rowsBox: VBoxContainer, row: Dictionary, field: Dictionary) -> void:
	for _child in rowsBox.get_children():
		rowsBox.remove_child(_child)
		_child.queue_free()
	var _key := str(field.get("key", ""))
	var _map: Dictionary = row.get(_key, {})
	if _map.is_empty():
		var _empty := Label.new()
		_empty.text = "（空）"
		_empty.add_theme_color_override("font_color", COLOR_MUTED)
		rowsBox.add_child(_empty)
		return
	var _refFilter: Dictionary = field.get("refFilter", {}) if field.has("refFilter") else {}
	var _candidates := PickerCandidates(str(field.get("ref", "")), _refFilter, str(field.get("refKey", "")))
	for _rawKey in _map.keys():
		var _entryKey := str(_rawKey)
		var _line := HBoxContainer.new()
		_line.add_theme_constant_override("separation", 4)
		var _picker := QUESTTARGETPICKER.new()
		_picker.Setup(_candidates, _entryKey)
		_picker.SetJumpEnabled(true)
		_picker.Picked.connect(func(pickedKey: String) -> void:
			OnConfigKeyPicked(pickedKey, rowsBox, row, field, _entryKey, _map))
		_picker.JumpRequested.connect(func(pickedKey: String) -> void:
			if not pickedKey.is_empty():
				JumpToRef(str(field.get("ref", "")), pickedKey))
		_line.add_child(_picker)
		var _levelLabel := Label.new()
		_levelLabel.text = "Lv."
		_levelLabel.add_theme_color_override("font_color", COLOR_MUTED)
		_line.add_child(_levelLabel)
		var _levelSpin := SpinBox.new()
		_levelSpin.min_value = 0
		_levelSpin.max_value = 9999
		_levelSpin.step = 1
		_levelSpin.value = int(_map.get(_entryKey, 1))
		_levelSpin.custom_minimum_size = Vector2(84, 0)
		_levelSpin.value_changed.connect(OnConfigLevelChanged.bind(_map, _entryKey))
		_line.add_child(_levelSpin)
		var _remove := Button.new()
		_remove.text = "X"
		_remove.tooltip_text = "删除这一条"
		_remove.pressed.connect(OnConfigRowRemoved.bind(_map, _entryKey, rowsBox, row, field))
		_line.add_child(_remove)
		rowsBox.add_child(_line)


func OnConfigKeyPicked(newKey: String, rowsBox: VBoxContainer, row: Dictionary,
		field: Dictionary, oldKey: String, map: Dictionary) -> void:
	if binding or newKey.is_empty() or newKey == oldKey:
		return
	if map.has(newKey):
		SetStatus("该%s已经在配置里" % str(field.get("label", "数据")), true)
		return
	var _level: Variant = map.get(oldKey, 1)
	map.erase(oldKey)
	map[newKey] = _level
	MarkDirty()
	RebuildConfigRows(rowsBox, row, field)


func OnConfigLevelChanged(value: float, map: Dictionary, key: String) -> void:
	if binding:
		return
	map[key] = int(value)
	MarkDirty()


func OnConfigRowRemoved(map: Dictionary, key: String, rowsBox: VBoxContainer, row: Dictionary, field: Dictionary) -> void:
	map.erase(key)
	MarkDirty()
	RebuildConfigRows(rowsBox, row, field)


func BuildStringListField(row: Dictionary, field: Dictionary) -> void:
	var _key := str(field.get("key", ""))
	var _current: Variant = row.get(_key, [])
	var _edit := LineEdit.new()
	_edit.text = JoinList(_current)
	_edit.placeholder_text = "逗号分隔"
	_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_edit.text_changed.connect(func(text: String) -> void:
		if binding:
			return
		SetFieldValue(row, _key, SplitList(text))
	)
	fieldControls[_key] = _edit
	AddFormRow(field, _edit)


func BuildIntListField(row: Dictionary, field: Dictionary) -> void:
	var _key := str(field.get("key", ""))
	var _current: Variant = row.get(_key, [])
	var _box := VBoxContainer.new()
	var _edit := LineEdit.new()
	_edit.text = JoinList(_current)
	_edit.placeholder_text = "整数，逗号分隔"
	_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var _error := MakeErrorLabel()
	_edit.text_changed.connect(func(text: String) -> void:
		if binding:
			return
		var _parsed := ParseIntList(text)
		if not bool(_parsed.get("ok", false)):
			MarkInvalid("f:" + _key, str(_parsed.get("error", "整数格式错误")), _edit, _error)
			return
		ClearInvalid("f:" + _key, _error)
		SetFieldValue(row, _key, _parsed.get("value", []))
	)
	_box.add_child(_edit)
	_box.add_child(_error)
	fieldControls[_key] = _edit
	AddStackedRow(field, _box)


func BuildNumMapField(row: Dictionary, field: Dictionary) -> void:
	var _fieldKey := str(field.get("key", ""))
	var _tableId := currentTableId
	var _value: Variant = row.get(_fieldKey, {})
	if not (_value is Dictionary):
		_value = {}
	var _map: Dictionary = _value
	var _box := VBoxContainer.new()
	_box.add_theme_constant_override("separation", 3)
	if _map.is_empty():
		var _emptyLabel := Label.new()
		_emptyLabel.text = "（空表）"
		_emptyLabel.add_theme_color_override("font_color", COLOR_MUTED)
		_box.add_child(_emptyLabel)
	for _mapKey in _map.keys():
		var _model := {"key": str(_mapKey)}
		var _rowBox := VBoxContainer.new()
		_rowBox.add_theme_constant_override("separation", 2)
		var _line := HBoxContainer.new()
		_line.add_theme_constant_override("separation", 4)
		var _keyEdit := LineEdit.new()
		_keyEdit.text = str(_mapKey)
		_keyEdit.custom_minimum_size = Vector2(120, 0)
		_keyEdit.tooltip_text = "属性键；改名会同步移动类型定义"
		var _error := MakeErrorLabel()
		var _valueType := MapType(_tableId, _fieldKey, str(_mapKey), _map[_mapKey])
		var _valueControl := BuildMapValueControl(_tableId, _fieldKey, _map, _model, _valueType, _error)
		var _typeOption := OptionButton.new()
		_typeOption.custom_minimum_size = Vector2(86, 0)
		_typeOption.tooltip_text = "值的类型；定义保存在 fieldTypes.json，不写 Assets/Config/data"
		for _typeName in TYPESTORE.TYPES:
			_typeOption.add_item(str(_typeName))
		var _typeIndex := TYPESTORE.TYPES.find(_valueType)
		_typeOption.select(_typeIndex if _typeIndex >= 0 else 0)
		var _remove := Button.new()
		_remove.text = "删除"
		_remove.custom_minimum_size = Vector2(44, 0)
		_line.add_child(_keyEdit)
		_line.add_child(_valueControl)
		_line.add_child(_typeOption)
		_line.add_child(_remove)
		_rowBox.add_child(_line)
		_rowBox.add_child(_error)
		if _valueType == "enum":
			_rowBox.add_child(BuildEnumOptionsRow(_tableId, _fieldKey, _model))
		_box.add_child(_rowBox)

		_keyEdit.text_changed.connect(func(text: String) -> void:
			if binding:
				return
			var _oldKey := str(_model.get("key", ""))
			var _newKey := text.strip_edges()
			if _newKey.is_empty():
				MarkInvalid("m:" + _fieldKey + ":" + _oldKey, "键不能为空", _keyEdit, _error)
				return
			if _newKey != _oldKey and _map.has(_newKey):
				MarkInvalid("m:" + _fieldKey + ":" + _oldKey, "键已存在", _keyEdit, _error)
				return
			if _newKey == _oldKey:
				ClearInvalid("m:" + _fieldKey + ":" + _oldKey, _error)
				return
			RenameMapKey(_map, _oldKey, _newKey)
			if typeStore != null:
				typeStore.RenameKey(_tableId, _fieldKey, _oldKey, _newKey)
			_model["key"] = _newKey
			ClearInvalid("m:" + _fieldKey + ":" + _oldKey, _error)
			MarkDirty()
			UpdateSaveButton()
		)
		_typeOption.item_selected.connect(func(index: int) -> void:
			if binding:
				return
			ChangeMapType(_tableId, _fieldKey, str(_model.get("key", "")), str(TYPESTORE.TYPES[index]))
		)
		_remove.pressed.connect(func() -> void:
			var _currentKey := str(_model.get("key", ""))
			_map.erase(_currentKey)
			if typeStore != null:
				typeStore.RemoveKey(_tableId, _fieldKey, _currentKey)
			MarkDirty()
			UpdateSaveButton()
			RebuildForm()
		)
	var _addCallback := func() -> void:
		var _newKey := "newKey"
		var _suffix := 2
		while _map.has(_newKey):
			_newKey = "new_key_%d" % _suffix
			_suffix += 1
		_map[_newKey] = 0
		if typeStore != null:
			typeStore.SetEntry(_tableId, _fieldKey, _newKey, "int")
		MarkDirty()
		UpdateSaveButton()
		RebuildForm()
	var _clearCallback := func() -> void:
		for _rawKey in _map.keys():
			if typeStore != null:
				typeStore.RemoveKey(_tableId, _fieldKey, str(_rawKey))
		_map.clear()
		MarkDirty()
		UpdateSaveButton()
		RebuildForm()
	_box.add_child(MakeAddClearPair(
		"添加",
		"清空",
		_addCallback,
		"确定清空「%s」的全部条目？\n清空只改内存，点保存后写盘。" % str(field.get("label", "属性配置")),
		_clearCallback
	))
	fieldControls[_fieldKey] = _box
	AddStackedRow(field, _box)


func BuildMapValueControl(tableId: String, fieldKey: String, map: Dictionary, model: Dictionary, valueType: String, error: Label) -> Control:
	var _current: Variant = map.get(str(model.get("key", "")), null)
	match valueType:
		"string":
			var _textEdit := LineEdit.new()
			_textEdit.text = str(_current)
			_textEdit.custom_minimum_size = Vector2(100, 0)
			_textEdit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_textEdit.text_changed.connect(func(text: String) -> void:
				if binding:
					return
				var _currentKey := str(model.get("key", ""))
				ClearInvalid("m:" + fieldKey + ":" + _currentKey, error)
				map[_currentKey] = text
				MarkDirty()
			)
			return _textEdit
		"int":
			var _intEdit := LineEdit.new()
			_intEdit.text = FormatInt(_current)
			_intEdit.custom_minimum_size = Vector2(100, 0)
			_intEdit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_intEdit.text_changed.connect(func(text: String) -> void:
				if binding:
					return
				var _currentKey := str(model.get("key", ""))
				var _parsed := ParseNumber(text)
				if not bool(_parsed.get("ok", false)):
					MarkInvalid("m:" + fieldKey + ":" + _currentKey, "需要整数", _intEdit, error)
					return
				var _number: Variant = _parsed.get("value")
				if _number is float and not is_equal_approx(float(_number), roundf(float(_number))):
					MarkInvalid("m:" + fieldKey + ":" + _currentKey, "需要整数", _intEdit, error)
					return
				ClearInvalid("m:" + fieldKey + ":" + _currentKey, error)
				map[_currentKey] = int(round(float(_number)))
				MarkDirty()
			)
			return _intEdit
		"enum":
			var _options := typeStore.OptionsFor(tableId, fieldKey, str(model.get("key", ""))) if typeStore != null else []
			if _options.is_empty():
				var _enumEdit := LineEdit.new()
				_enumEdit.text = str(_current)
				_enumEdit.custom_minimum_size = Vector2(100, 0)
				_enumEdit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				_enumEdit.placeholder_text = "enum 选项为空，先在下行填写"
				_enumEdit.text_changed.connect(func(text: String) -> void:
					if binding:
						return
					map[str(model.get("key", ""))] = text
					MarkDirty()
				)
				return _enumEdit
			var _optionButton := OptionButton.new()
			_optionButton.custom_minimum_size = Vector2(100, 0)
			_optionButton.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var _optionIds: Array = _options.duplicate()
			var _optionLabels: Array = []
			for _option in _optionIds:
				_optionLabels.append(str(_option))
			var _currentText := str(_current)
			if not _optionIds.has(_currentText):
				_optionIds.push_front(_currentText)
				_optionLabels.push_front("（当前）" + _currentText)
			for _index in range(_optionIds.size()):
				_optionButton.add_item(str(_optionLabels[_index]))
			_optionButton.select(_optionIds.find(_currentText))
			_optionButton.item_selected.connect(func(_index: int) -> void:
				if binding:
					return
				map[str(model.get("key", ""))] = str(_optionIds[_index])
				MarkDirty()
			)
			return _optionButton
		_:
			var _floatEdit := LineEdit.new()
			_floatEdit.text = FormatNumber(_current)
			_floatEdit.custom_minimum_size = Vector2(100, 0)
			_floatEdit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_floatEdit.text_changed.connect(func(text: String) -> void:
				if binding:
					return
				var _currentKey := str(model.get("key", ""))
				var _parsed := ParseNumber(text)
				if not bool(_parsed.get("ok", false)):
					MarkInvalid("m:" + fieldKey + ":" + _currentKey, "需要数字", _floatEdit, error)
					return
				ClearInvalid("m:" + fieldKey + ":" + _currentKey, error)
				map[_currentKey] = float(_parsed.get("value"))
				MarkDirty()
			)
			return _floatEdit


func BuildEnumOptionsRow(tableId: String, fieldKey: String, model: Dictionary) -> Control:
	var _box := VBoxContainer.new()
	_box.add_theme_constant_override("separation", 1)
	var _line := HBoxContainer.new()
	_line.add_theme_constant_override("separation", 4)
	var _label := Label.new()
	_label.text = "选项"
	_label.custom_minimum_size = Vector2(48, 0)
	_label.add_theme_color_override("font_color", COLOR_MUTED)
	var _optionsEdit := LineEdit.new()
	_optionsEdit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_optionsEdit.placeholder_text = "逗号分隔，如 flame, ice"
	_optionsEdit.text = ", ".join(typeStore.OptionsFor(tableId, fieldKey, str(model.get("key", ""))) if typeStore != null else [])
	var _apply := Button.new()
	_apply.text = "应用"
	_apply.custom_minimum_size = Vector2(44, 0)
	var _hint := Label.new()
	_hint.text = "点应用后生效；不在选项里的值会落到第一项"
	_hint.add_theme_font_size_override("font_size", 11)
	_hint.add_theme_color_override("font_color", COLOR_MUTED)
	var _applyOptions := func() -> void:
		if binding:
			return
		var _mapKey := str(model.get("key", ""))
		var _options := ParseOptions(_optionsEdit.text)
		typeStore.SetEntry(tableId, fieldKey, _mapKey, "enum", _options)
		var _changed := ConvertMapValues(tableId, fieldKey, _mapKey, "enum", _options)
		UpdateSaveButton()
		UpdateRowTitle()
		InvalidateFindings()
		RebuildForm()
		SetStatus("选项已更新：%s（调整 %d 条值）；保存后写入 fieldTypes.json" % [", ".join(_options), _changed], false)
	_apply.pressed.connect(_applyOptions)
	_optionsEdit.text_submitted.connect(func(text: String) -> void: _applyOptions.call())
	_line.add_child(_label)
	_line.add_child(_optionsEdit)
	_line.add_child(_apply)
	_box.add_child(_line)
	_box.add_child(_hint)
	return _box


func MapType(tableId: String, fieldKey: String, mapKey: String, value: Variant) -> String:
	if typeStore != null:
		var _defined := typeStore.TypeFor(tableId, fieldKey, mapKey)
		if TYPESTORE.TYPES.has(_defined):
			return _defined
	var _hinted := SCHEMA.TypeHint(fieldKey, mapKey)
	if TYPESTORE.TYPES.has(_hinted):
		return _hinted
	return InferMapType(value)


func InferMapType(value: Variant) -> String:
	if value is int:
		return "int"
	if value is float:
		return "float"
	if value is String:
		return "string"
	return "string"


func ChangeMapType(tableId: String, fieldKey: String, mapKey: String, newType: String) -> void:
	if not TYPESTORE.TYPES.has(newType):
		return
	var _options: Array = []
	if typeStore != null:
		_options = typeStore.OptionsFor(tableId, fieldKey, mapKey)
		typeStore.SetEntry(tableId, fieldKey, mapKey, newType, _options)
	var _changed := ConvertMapValues(tableId, fieldKey, mapKey, newType, _options)
	UpdateSaveButton()
	UpdateRowTitle()
	InvalidateFindings()
	RebuildForm()
	SetStatus("字段类型 %s.%s.%s = %s，调整 %d 条值；保存后写入 fieldTypes.json（不改 content 的字段名）" % [
		tableId, fieldKey, mapKey, newType, _changed,
	], false)


func ConvertMapValues(tableId: String, fieldKey: String, mapKey: String, typeName: String, options: Array) -> int:
	var _table := SCHEMA.GetTable(tableId)
	var _data: Variant = store.GetData(tableId)
	if _table.is_empty() or _data == null:
		return 0
	var _changed := 0
	if str(_table.get("kind", "")) == SCHEMA.KIND_SINGLE:
		if ConvertRowMap(_data as Dictionary, fieldKey, mapKey, typeName, options):
			_changed = 1
	elif str(_table.get("kind", "")) == SCHEMA.KIND_LIST:
		for _row in (_data as Array):
			if _row is Dictionary and ConvertRowMap(_row as Dictionary, fieldKey, mapKey, typeName, options):
				_changed += 1
	if _changed > 0:
		MarkDirty(tableId)
	return _changed


func ConvertRowMap(row: Dictionary, fieldKey: String, mapKey: String, typeName: String, options: Array) -> bool:
	var _map: Variant = row.get(fieldKey, null)
	if not (_map is Dictionary) or not (_map as Dictionary).has(mapKey):
		return false
	var _oldValue: Variant = (_map as Dictionary)[mapKey]
	var _newValue: Variant = ConvertMapValue(_oldValue, typeName, options)
	if typeof(_newValue) != typeof(_oldValue) or _newValue != _oldValue:
		(_map as Dictionary)[mapKey] = _newValue
		return true
	return false


func ConvertMapValue(value: Variant, typeName: String, options: Array) -> Variant:
	match typeName:
		"string":
			return str(value)
		"int":
			if value is int:
				return value
			if value is float:
				return int(roundf(float(value)))
			if value is String and str(value).strip_edges().is_valid_int():
				return int(str(value).strip_edges())
			if value is String and str(value).strip_edges().is_valid_float():
				return int(roundf(float(str(value).strip_edges())))
			return 0
		"float":
			if value is int or value is float:
				return float(value)
			if value is String and str(value).strip_edges().is_valid_float():
				return float(str(value).strip_edges())
			return 0.0
		"enum":
			var _text := str(value)
			if options.has(_text):
				return _text
			if not options.is_empty():
				return str(options[0])
			return _text
		_:
			return value


func FormatInt(value: Variant) -> String:
	if value is int:
		return str(value)
	if value is float:
		if is_equal_approx(float(value), roundf(float(value))):
			return str(int(roundf(float(value))))
		return str(value)
	if value is String:
		var _text := str(value).strip_edges()
		if _text.is_valid_float() and is_equal_approx(float(_text), roundf(float(_text))):
			return str(int(roundf(float(_text))))
	return str(value)


func ParseOptions(text: String) -> Array:
	var _result: Array = []
	var _seen: Dictionary = {}
	for _raw in text.replace("，", ",").split(",", false):
		var _token := _raw.strip_edges()
		if _token.is_empty() or _seen.has(_token):
			continue
		_seen[_token] = true
		_result.append(_token)
	return _result


func BuildGatherOutputsField(row: Dictionary, field: Dictionary) -> void:
	var _key := str(field.get("key", ""))
	var _target := str(field.get("ref", "items"))
	var _entries := RefEntriesFor(field)
	var _filter: Dictionary = field.get("refFilter", {}) if field.has("refFilter") else {}
	var _editor := GATHEROUTPUTSEDITOR.new()
	var _candidates := PickerCandidates(_target, _filter, str(field.get("refKey", "")))
	var _extra: Variant = field.get("extraCandidates", [])
	if _extra is Array:
		for _rawExtra in (_extra as Array):
			if _rawExtra is Dictionary:
				_candidates.append({
					"key": str((_rawExtra as Dictionary).get("key", "")),
					"id": "", "tag": "",
					"label": str((_rawExtra as Dictionary).get("label", "")),
					"row": {},
				})
	_editor.Setup(row, _entries.get("ids", []), _entries.get("labels", []), {
		"candidates": _candidates,
		"jump": func(pickedKey: String) -> void: JumpToRef(_target, pickedKey),
	})
	_editor.Changed.connect(func(values: Array) -> void:
		if not binding:
			SetFieldValue(row, _key, values)
	)
	fieldControls[_key] = _editor
	AddFormRow(field, _editor)


## 合成盒类型格：结构化列表（类型/子类/品质要求/阈值），选项直接取自物品表 schema，避免两处词表。
func BuildCraftComponentsField(row: Dictionary, field: Dictionary) -> void:
	var _key := str(field.get("key", "components"))
	var _editor := CRAFTCOMPONENTSEDITOR.new()
	_editor.Setup(row, ItemsFieldOptions("category"), {
		"equipment": ItemsFieldOptions("equipType"),
		"material": ItemsFieldOptions("materialType"),
		"rune": ItemsFieldOptions("runeType"),
	})
	_editor.Changed.connect(func(values: Array) -> void:
		if not binding:
			SetFieldValue(row, _key, values)
	)
	fieldControls[_key] = _editor
	AddFormRow(field, _editor)


## 结构化单对象：字段表描述子字段，下拉/引用都走候选表；未声明的键原样保留。
func BuildStructField(row: Dictionary, field: Dictionary) -> void:
	var _key := str(field.get("key", ""))
	var _specs: Array = field.get("fields", []) if field.get("fields") is Array else []
	var _editor := STRUCTEDITOR.new()
	_editor.Setup(row.get(_key, {}), _specs, {
		"mode": "single",
		"candidates": StructCandidates(_specs),
	})
	_editor.Changed.connect(func(value: Variant) -> void:
		if not binding:
			SetFieldValue(row, _key, value))
	fieldControls[_key] = _editor
	AddStackedRow(field, _editor)


## 天赋节点网格：一行一个激活等级 + 5 格节点，右侧添加/删除。
func BuildTalentGridField(row: Dictionary, field: Dictionary) -> void:
	var _key := str(field.get("key", ""))
	var _editor := TALENTGRIDEDITOR.new()
	var _candidates := PickerCandidates(str(field.get("ref", "talentNodes")), {}, str(field.get("refKey", "")))
	var _levels: Array = field.get("levels", []) if field.get("levels") is Array else []
	_editor.Setup(row.get(_key, []), _candidates, _levels)
	_editor.Changed.connect(func(value: Variant) -> void:
		if not binding:
			SetFieldValue(row, _key, value))
	fieldControls[_key] = _editor
	AddStackedRow(field, _editor)


## 结构化对象列表：一行一条，添加/删除按钮；子字段同样支持下拉与引用。
func BuildStructListField(row: Dictionary, field: Dictionary) -> void:
	var _key := str(field.get("key", ""))
	var _specs: Array = field.get("fields", []) if field.get("fields") is Array else []
	var _editor := STRUCTEDITOR.new()
	_editor.Setup(row.get(_key, []), _specs, {
		"mode": "list",
		"itemLabel": str(field.get("itemLabel", "项")),
		"rowLayout": bool(field.get("rowLayout", false)),
		"candidates": StructCandidates(_specs),
	})
	_editor.Changed.connect(func(value: Variant) -> void:
		if not binding:
			SetFieldValue(row, _key, value))
	fieldControls[_key] = _editor
	AddStackedRow(field, _editor)


func StructCandidates(specs: Array) -> Dictionary:
	var _out: Dictionary = {}
	CollectStructCandidates(specs, _out)
	return _out


func CollectStructCandidates(specs: Array, out: Dictionary) -> void:
	for _raw in specs:
		if not (_raw is Dictionary):
			continue
		var _spec: Dictionary = _raw
		var _type := str(_spec.get("type", ""))
		if _type == "ref":
			var _target := str(_spec.get("ref", ""))
			if not _target.is_empty() and not out.has(_target):
				var _filter: Dictionary = _spec.get("refFilter", {}) if _spec.get("refFilter") is Dictionary else {}
				out[_target] = PickerCandidates(_target, _filter, str(_spec.get("refKey", "")))
		elif _type == "recipe":
			if not out.has("recipe"):
				out["recipe"] = RecipeCandidates()
		var _fields: Variant = _spec.get("fields", [])
		if _fields is Array:
			CollectStructCandidates(_fields, out)


## 传授列表的配方候选：所有门类配方表；键=tag→名称（与运行期 find_recipe 一致）。
func RecipeCandidates() -> Array:
	var _out: Array = []
	var _tables: Array = ["alchemyRecipes", "forgeRecipes", "tailorRecipes",
		"talismanRecipes", "synthRecipes", "enchantRecipes", "craftRecipes"]
	var _doorNames: Dictionary = {}
	var _doors: Variant = store.GetData("craftDoors")
	if _doors is Array:
		for _raw in (_doors as Array):
			if not (_raw is Dictionary):
				continue
			var _door: Dictionary = _raw
			var _tableName := str(_door.get("table", "")).strip_edges()
			if _tableName.is_empty():
				continue
			_doorNames[_tableName] = str(_door.get("name", _door.get("id", "")))
			if not _tables.has(_tableName):
				_tables.append(_tableName)
	for _tableName in _tables:
		var _rows: Variant = store.GetData(_tableName)
		if not (_rows is Array):
			continue
		var _prefix := str(_doorNames.get(_tableName, ""))
		for _rawRow in (_rows as Array):
			if not (_rawRow is Dictionary):
				continue
			var _recipe: Dictionary = _rawRow
			var _recipeKey := str(_recipe.get("tag", "")).strip_edges()
			if _recipeKey.is_empty():
				_recipeKey = str(_recipe.get("name", "")).strip_edges()
			if _recipeKey.is_empty():
				continue
			var _label := str(_recipe.get("name", _recipeKey))
			if not _prefix.is_empty():
				_label += "（%s）" % _prefix
			_out.append({
				"key": _recipeKey,
				"id": _recipe.get("id", ""),
				"tag": str(_recipe.get("tag", "")),
				"label": _label,
				"row": _recipe,
			})
	return _out


## 从物品表 schema 的枚举字段取选项（value/label 对）。
func ItemsFieldOptions(key: String) -> Array:
	var _table := SCHEMA.GetTable("items")
	for _group in _table.get("groups", []):
		if not (_group is Dictionary):
			continue
		for _f in (_group as Dictionary).get("fields", []):
			if not (_f is Dictionary) or str((_f as Dictionary).get("key", "")) != key:
				continue
			var _out: Array = []
			for _opt in (_f as Dictionary).get("options", []):
				_out.append([SCHEMA.OptionRawValue(_opt), SCHEMA.OptionLabel(_opt)])
			return _out
	return []


## 角色下拉候选：key/id/tag/名称 都能搜（QuestTargetPicker 的候选形状）。
func HeroPickCandidates() -> Array:
	var _table := SCHEMA.GetTable("heroes")
	var _out: Array = []
	for _entry in RefRows("heroes"):
		var _row: Dictionary = _entry.get("row", {})
		if _row.is_empty():
			continue
		var _key := SCHEMA.RowId(_table, _row)
		if _key.is_empty():
			continue
		var _display := SCHEMA.RowName(_table, _row)
		_out.append({
			"key": _key,
			"id": str(_row.get("id", "")),
			"tag": str(_row.get("tag", "")),
			"label": _display if not _display.is_empty() else _key,
		})
	return _out


## 队长：可输入 id/tag/名称 定位的下拉，带「转到」。
func BuildHeroPickField(row: Dictionary, field: Dictionary) -> void:
	var _key := str(field.get("key", ""))
	var _picker := QUESTTARGETPICKER.new()
	_picker.Setup(HeroPickCandidates(), str(row.get(_key, "")))
	_picker.SetJumpEnabled(true)
	_picker.Picked.connect(func(pickedKey: String) -> void:
		if not binding:
			SetFieldValue(row, _key, pickedKey))
	_picker.JumpRequested.connect(func(pickedKey: String) -> void:
		if not pickedKey.is_empty():
			JumpToRef("heroes", pickedKey))
	fieldControls[_key] = _picker
	AddStackedRow(field, _picker)


## 队员列表：每行一个同样的角色下拉 + 删除；底部添加按钮。
func BuildHeroPickListField(row: Dictionary, field: Dictionary) -> void:
	var _key := str(field.get("key", ""))
	var _block := VBoxContainer.new()
	_block.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_block.add_theme_constant_override("separation", 3)
	var _list := VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_block.add_child(_list)
	fieldControls[_key] = _block
	var _addRow := func(value: String) -> void:
		var _line := HBoxContainer.new()
		_line.add_theme_constant_override("separation", 4)
		var _picker := QUESTTARGETPICKER.new()
		_picker.Setup(HeroPickCandidates(), value)
		_picker.SetJumpEnabled(true)
		var _remove := Button.new()
		_remove.text = "×"
		_line.add_child(_picker)
		_line.add_child(_remove)
		_list.add_child(_line)
		_picker.JumpRequested.connect(func(pickedKey: String) -> void:
			if not pickedKey.is_empty():
				JumpToRef("heroes", pickedKey))
		_picker.Picked.connect(func(pickedKey: String) -> void:
			if binding:
				return
			var _idx := _line.get_index()
			var _arr: Array = row.get(_key, [])
			if _idx >= 0 and _idx < _arr.size():
				_arr[_idx] = pickedKey
				SetFieldValue(row, _key, _arr))
		_remove.pressed.connect(func() -> void:
			if binding:
				return
			var _idx := _line.get_index()
			var _arr: Array = row.get(_key, [])
			if _idx >= 0 and _idx < _arr.size():
				_arr.remove_at(_idx)
				SetFieldValue(row, _key, _arr)
			_list.remove_child(_line)
			_line.queue_free())
	var _values: Variant = row.get(_key, [])
	if _values is Array:
		for _raw in _values:
			_addRow.call(str(_raw))
	var _add := Button.new()
	_add.text = "+ 添加队员"
	_add.pressed.connect(func() -> void:
		if binding:
			return
		var _arr: Array = row.get(_key, [])
		_arr.append("")
		SetFieldValue(row, _key, _arr)
		_addRow.call(""))
	_block.add_child(_add)
	AddStackedRow(field, _block)


## 数量范围：一排 [最小] - [最大]；只有队员模式=随机 时显示。
func BuildIntRangeField(row: Dictionary, field: Dictionary) -> void:
	var _keys: Array = field.get("keys", ["memberMin", "memberMax"])
	var _loKey := str(_keys[0]) if _keys.size() > 0 else "memberMin"
	var _hiKey := str(_keys[1]) if _keys.size() > 1 else "memberMax"
	var _block := VBoxContainer.new()
	_block.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var _label := Label.new()
	_label.text = SCHEMA.FieldLabel(field)
	_label.tooltip_text = SCHEMA.FieldHint(field)
	_block.add_child(_label)
	var _line := HBoxContainer.new()
	_line.add_theme_constant_override("separation", 6)
	var _minValue := float(field.get("minValue", field.get("min", 0)))
	var _maxValue := float(field.get("maxValue", field.get("max", 8)))
	var _lo := SpinBox.new()
	_lo.min_value = _minValue
	_lo.max_value = _maxValue
	_lo.step = 1.0
	_lo.value = float(row.get(_loKey, int(_minValue)))
	var _dash := Label.new()
	_dash.text = "-"
	var _hi := SpinBox.new()
	_hi.min_value = _minValue
	_hi.max_value = _maxValue
	_hi.step = 1.0
	_hi.value = float(row.get(_hiKey, int(_maxValue)))
	_line.add_child(_lo)
	_line.add_child(_dash)
	_line.add_child(_hi)
	_block.add_child(_line)
	var _commit := func() -> void:
		if binding:
			return
		var _a := int(_lo.value)
		var _b := maxi(_a, int(_hi.value))
		_hi.set_value_no_signal(float(_b))
		SetFieldValue(row, _loKey, _a)
		SetFieldValue(row, _hiKey, _b)
	_lo.value_changed.connect(func(v: float) -> void: _commit.call())
	_hi.value_changed.connect(func(v: float) -> void: _commit.call())
	var _modeCtl := fieldControls.get("memberMode", null) as OptionButton
	var _syncVisible := func() -> void:
		if _modeCtl == null:
			_block.visible = true
			return
		var _isRandom := false
		if _modeCtl.selected >= 0:
			var _meta: Variant = _modeCtl.get_item_metadata(_modeCtl.selected)
			_isRandom = str(_meta) == "random" or _modeCtl.get_item_text(_modeCtl.selected).contains("随机")
		_block.visible = _isRandom
	if _modeCtl != null:
		_modeCtl.item_selected.connect(func(i: int) -> void: _syncVisible.call())
	_syncVisible.call()
	form.add_child(_block)


func BuildQuestEntriesField(row: Dictionary, field: Dictionary, mode: String) -> void:
	var _key := str(field.get("key", ""))
	var _editor := QUESTENTRIESEDITOR.new()
	_editor.Setup(row, mode, QuestCandidates(), {
		"jump": func(tableId: String, pickedKey: String) -> void:
			JumpToRef(tableId, pickedKey),
	})
	_editor.Changed.connect(func(values: Array) -> void:
		if not binding:
			SetFieldValue(row, _key, values)
	)
	fieldControls[_key] = _editor
	if mode == QUESTENTRIESEDITOR.MODE_REWARDS:
		AddCollapsibleRewardsBlock(field, _editor)
	else:
		AddStackedRow(field, _editor)


## 任务奖励整块折叠：标题行常显，收起时隐藏提示、奖励行和添加按钮，只留条数。
func AddCollapsibleRewardsBlock(field: Dictionary, editor: Control) -> void:
	var _block := VBoxContainer.new()
	_block.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_block.add_theme_constant_override("separation", 2)
	var _header := HBoxContainer.new()
	_header.add_theme_constant_override("separation", 6)
	var _label := Label.new()
	_label.text = SCHEMA.FieldLabel(field)
	_label.tooltip_text = SCHEMA.FieldHint(field)
	_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header.add_child(_label)
	var _count := Label.new()
	_count.name = "RewardsCount"
	_count.add_theme_font_size_override("font_size", 11)
	_count.add_theme_color_override("font_color", COLOR_MUTED)
	_header.add_child(_count)
	var _fold := Button.new()
	_fold.name = "FoldRewards"
	_fold.text = "−"
	_fold.flat = true
	_fold.custom_minimum_size = Vector2(26, 0)
	_fold.tooltip_text = "折叠任务奖励"
	_fold.add_theme_font_size_override("font_size", 16)
	_header.add_child(_fold)
	_block.add_child(_header)
	var _body := VBoxContainer.new()
	_body.name = "RewardsBody"
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 2)
	editor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_child(editor)
	var _hintText := SCHEMA.FieldHint(field)
	if not _hintText.is_empty():
		var _hint := Label.new()
		_hint.text = _hintText
		_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_hint.add_theme_font_size_override("font_size", 11)
		_hint.add_theme_color_override("font_color", COLOR_MUTED)
		_body.add_child(_hint)
	_block.add_child(_body)
	var _refreshCount := func() -> void:
		var _total := int(editor.call("EntryCount"))
		if _body.visible:
			_count.text = "%d 条" % _total
		else:
			_count.text = "%d 条（已折叠）" % _total
	_fold.pressed.connect(func() -> void:
		var _collapsing := _body.visible
		_body.visible = not _collapsing
		_fold.text = "+" if _collapsing else "−"
		_fold.tooltip_text = "展开任务奖励" if _collapsing else "折叠任务奖励"
		_refreshCount.call()
	)
	editor.Changed.connect(func(values: Array) -> void: _refreshCount.call())
	_refreshCount.call()
	form.add_child(_block)


## 任务字段的候选项：敌人 / 物品 / 角色 / 技能 / 心法 / 天赋，带 id 与 tag 两种别名。
func QuestCandidates() -> Dictionary:
	var _result: Dictionary = {}
	for _tableId in ["enemies", "items", "heroes", "skills", "heartMethods", "talents"]:
		var _table := SCHEMA.GetTable(_tableId)
		var _candidates: Array = []
		for _entry in RefRows(_tableId):
			var _row: Dictionary = _entry.get("row", {})
			if _row.is_empty():
				continue
			var _key := SCHEMA.RowId(_table, _row)
			if _key.is_empty():
				continue
			var _display := SCHEMA.RowName(_table, _row)
			var _label := _key if _display.is_empty() else _display
			var _rowId := str(_row.get(str(_table.get("idKey", "id")), "")).strip_edges()
			var _rowTag := str(_row.get(str(_table.get("tagKey", "tag")), "")).strip_edges()
			var _aliases: Array = []
			for _rawAlias in [_rowId, _rowTag, _key]:
				var _alias := str(_rawAlias).strip_edges()
				if not _alias.is_empty() and not _aliases.has(_alias):
					_aliases.append(_alias)
			_candidates.append({
				"key": _key,
				"label": _label,
				"id": _rowId,
				"tag": _rowTag,
				"aliases": _aliases,
			})
		_result[_tableId] = _candidates
	return _result


func BuildJsonField(row: Dictionary, field: Dictionary) -> void:
	var _key := str(field.get("key", ""))
	var _edit := TextEdit.new()
	_edit.custom_minimum_size = Vector2(0, float(field.get("minHeight", 96)))
	_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_edit.add_theme_font_size_override("font_size", 12)
	var _value: Variant = row.get(_key, null)
	binding = true
	_edit.text = JSON.stringify(_value, "  ", false) if _value != null else ""
	binding = false
	var _error := MakeErrorLabel()
	var _entry := {
		"row": row,
		"key": _key,
		"edit": _edit,
		"error": _error,
		"expect": str(field.get("expect", "")),
		"initial": _edit.text,
		"valid": true,
	}
	jsonFields.append(_entry)
	_edit.focus_exited.connect(func() -> void:
		ApplyJsonEntry(_entry)
	)
	_edit.text_changed.connect(func() -> void:
		if not binding:
			_error.text = ""
			_error.hide()
			_entry["valid"] = true
	)
	fieldControls[_key] = _edit
	var _box := VBoxContainer.new()
	_box.add_child(_edit)
	_box.add_child(_error)
	var _applyHint := Label.new()
	_applyHint.text = "失焦或保存时应用；非法 JSON 会阻止离开当前记录。"
	_applyHint.add_theme_font_size_override("font_size", 11)
	_applyHint.add_theme_color_override("font_color", COLOR_MUTED)
	_box.add_child(_applyHint)
	AddStackedRow(field, _box)


## 图标/立绘：只显示选中的图片本身（缩略图按钮），不再摆路径文本；点击换图。
func BuildImageField(row: Dictionary, field: Dictionary) -> void:
	var _key := str(field.get("key", ""))
	var _type := str(field.get("type", ""))
	var _value := str(row.get(_key, ""))
	var _thumb := Button.new()
	_thumb.custom_minimum_size = Vector2(64, 64)
	_thumb.expand_icon = true
	_thumb.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var _texture := LoadPreviewTexture(_type, _value)
	if _texture != null:
		_thumb.icon = _texture
		_thumb.tooltip_text = "点击更换图片\n" + _value
	else:
		_thumb.text = "选图"
		_thumb.tooltip_text = "点击选择图片" if _value.is_empty() \
			else "点击更换图片\n当前文件找不到：" + _value
	_thumb.pressed.connect(func() -> void:
		OpenImageDialog(_type, _key, row)
	)
	fieldControls[_key] = _thumb
	AddFormRow(field, _thumb)


## 未登记字段不显示：数据里多余的键保存时原样保留，界面不再列出。
func BuildExtraFields(_table: Dictionary, _row: Dictionary) -> void:
	return


func AddFormRow(field: Dictionary, control: Control) -> void:
	# 流式：面板拖窄到放不下「标签 + 控件」时，控件折到下一行占满宽度，
	# 而不是横向溢出把控件右半边挤出可视区。
	var _line := HFlowContainer.new()
	_line.add_theme_constant_override("h_separation", 6)
	_line.add_theme_constant_override("v_separation", 4)
	var _label := Label.new()
	_label.text = SCHEMA.FieldLabel(field)
	_label.custom_minimum_size = Vector2(130, 0)
	_label.tooltip_text = SCHEMA.FieldHint(field)
	_line.add_child(_label)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_line.add_child(control)
	form.add_child(_line)
	if not SCHEMA.FieldHint(field).is_empty():
		var _hint := Label.new()
		_hint.text = SCHEMA.FieldHint(field)
		_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_hint.add_theme_font_size_override("font_size", 11)
		_hint.add_theme_color_override("font_color", COLOR_MUTED)
		form.add_child(_hint)


func AddStackedRow(field: Dictionary, control: Control) -> void:
	var _label := Label.new()
	_label.text = SCHEMA.FieldLabel(field)
	_label.tooltip_text = SCHEMA.FieldHint(field)
	form.add_child(_label)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	form.add_child(control)
	if not SCHEMA.FieldHint(field).is_empty():
		var _hint := Label.new()
		_hint.text = SCHEMA.FieldHint(field)
		_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_hint.add_theme_font_size_override("font_size", 11)
		_hint.add_theme_color_override("font_color", COLOR_MUTED)
		form.add_child(_hint)


func MakeErrorLabel() -> Label:
	var _label := Label.new()
	_label.add_theme_color_override("font_color", COLOR_ERROR)
	_label.add_theme_font_size_override("font_size", 11)
	_label.visible = false
	_label.text = ""
	return _label


func SetFieldValue(row: Dictionary, key: String, value: Variant) -> void:
	if binding:
		return
	if row.has(key) and typeof(row[key]) == typeof(value) and row[key] == value:
		return
	row[key] = value
	var _table := SCHEMA.GetTable(currentTableId)
	# 列表表的身份键：tag 优先，tag 留空时是 name：改了哪个都要同步 _current_row_id，
	# 否则后续 _current_row() 找不到行，表现为「无法编辑、无法删除」。
	var _listTable := str(_table.get("kind", "")) == SCHEMA.KIND_LIST
	var _tagKey := str(_table.get("tagKey", "tag"))
	if _listTable and key == _tagKey:
		# tag 清空时身份退回名称，再退回行号，不能停在旧 tag 上。
		var _tagIdentity := str(value).strip_edges()
		if _tagIdentity.is_empty():
			_tagIdentity = SCHEMA.RowName(_table, row)
		if _tagIdentity.is_empty():
			_tagIdentity = str(row.get(str(_table.get("idKey", "id")), ""))
		SyncIdentityKey(_tagIdentity)
	if key == str(_table.get("nameKey", "")):
		RetitleCurrentListEntry()
		if _listTable and str(row.get(_tagKey, "")).strip_edges().is_empty():
			var _nameIdentity := str(value).strip_edges()
			if _nameIdentity.is_empty():
				_nameIdentity = str(row.get(str(_table.get("idKey", "id")), ""))
			SyncIdentityKey(_nameIdentity)
	UpdateRowTitle()
	MarkDirty()
	# 有 visible_if 依赖这个字段的（物品类别→装备类型/材料类型/符文类型、战斗物品类型→范围字段…），
	# 改完延迟重建表单，让条件字段即时显示/隐藏。
	if HasVisibleIfDependents(_table, key):
		call_deferred("RebuildForm")
	# 触发方式/双半径是画布圈的参数：表单里改完立刻同步画布。
	if key == "trigger" or key == "interactRange" or key == "clickRange":
		SyncInteractCanvas()


## 这张表里是否有字段的 visible_if 依赖给定键（决定改值后要不要重建表单）。
func HasVisibleIfDependents(table: Dictionary, key: String) -> bool:
	for _group in table.get("groups", []):
		if not (_group is Dictionary):
			continue
		for _field in _group.get("fields", []):
			if not (_field is Dictionary):
				continue
			var _condition: Variant = _field.get("visibleIf", null)
			if _condition is Dictionary and str((_condition as Dictionary).get("key", "")) == key:
				return true
			if _condition is Array:
				for _rawRule in (_condition as Array):
					if _rawRule is Dictionary and str((_rawRule as Dictionary).get("key", "")) == key:
						return true
	return false


## 身份键被改名后，把 _current_row_id、列表项和「新建」标记一起迁到新键。
func SyncIdentityKey(rawValue: String) -> void:
	var _newId := rawValue.strip_edges()
	var _oldId := currentRowId
	if _newId.is_empty() or _newId == _oldId:
		return
	var _index := listIds.find(_oldId)
	currentRowId = _newId
	if _index >= 0:
		listIds[_index] = _newId
	if newIds.has(currentTableId):
		var _marks: Dictionary = newIds[currentTableId]
		if _marks.has(_oldId):
			_marks.erase(_oldId)
			_marks[_newId] = true
	RetitleCurrentListEntry()


## 兜底对账：_current_row_id 指向已不存在的旧键时，按列表选中项纠正。
func ReconcileCurrentRowId() -> void:
	if rowList == null or currentRowId.is_empty():
		return
	var _table := SCHEMA.GetTable(currentTableId)
	if str(_table.get("kind", "")) != SCHEMA.KIND_LIST:
		return
	if CurrentRow() is Dictionary:
		return
	var _selected := rowList.get_selected_items()
	if _selected.is_empty():
		return
	var _index: int = _selected[0]
	if _index >= 0 and _index < listIds.size():
		currentRowId = str(listIds[_index])


func SyncInteractCanvas() -> void:
	if interactCanvas == null or not is_instance_valid(interactCanvas):
		return
	var _row: Variant = CurrentRow()
	if not (_row is Dictionary):
		return
	var _data: Dictionary = _row
	interactCanvas.SetTrigger(str(_data.get("trigger", SHAPETABLES.TRIGGER_DEFAULT)))
	interactCanvas.SetRanges(
		float(_data.get("interactRange", SHAPETABLES.INTERACT_RANGE_DEFAULT)),
		float(_data.get("clickRange", SHAPETABLES.CLICK_RANGE_DEFAULT)))
	interactCanvas.CommitShape()
	if interactRefresh.is_valid():
		interactRefresh.call()


func CurrentRow() -> Variant:
	var _table := SCHEMA.GetTable(currentTableId)
	var _data: Variant = store.GetData(currentTableId)
	if _table.is_empty() or _data == null:
		return null
	if str(_table.get("kind", "")) == SCHEMA.KIND_SINGLE:
		return _data
	if str(_table.get("kind", "")) == SCHEMA.KIND_DICT:
		if _data is Dictionary:
			return (_data as Dictionary).get(currentRowId, null)
		return null
	for _row in (_data as Array):
		if _row is Dictionary and SCHEMA.RowId(_table, _row) == currentRowId:
			return _row
	return null


# ==================== JSON / 数字 / 引用 ====================

func ApplyJsonEntry(Entry: Dictionary) -> bool:
	var _text: String = str((Entry["edit"] as TextEdit).text)
	if _text == str(Entry.get("initial", "")):
		(Entry["error"] as Label).text = ""
		(Entry["error"] as Label).hide()
		Entry["valid"] = true
		return true
	var _parsed := JSON.new()
	var _err := _parsed.parse(_text)
	if _err != OK:
		(Entry["error"] as Label).text = "JSON 解析失败（第 %d 行）：%s" % [_parsed.get_error_line(), _parsed.get_error_message()]
		(Entry["error"] as Label).show()
		Entry["valid"] = false
		return false
	var _value: Variant = _parsed.data
	var _expect := str(Entry.get("expect", ""))
	if _expect == "array" and not (_value is Array):
		(Entry["error"] as Label).text = "这里需要 JSON 数组"
		(Entry["error"] as Label).show()
		Entry["valid"] = false
		return false
	if _expect == "object" and not (_value is Dictionary):
		(Entry["error"] as Label).text = "这里需要 JSON 对象"
		(Entry["error"] as Label).show()
		Entry["valid"] = false
		return false
	var _row: Dictionary = Entry["row"]
	var _key: String = str(Entry["key"])
	var _oldText := JSON.stringify(_row.get(_key, null), "", false)
	_row[_key] = _value
	(Entry["error"] as Label).text = ""
	(Entry["error"] as Label).hide()
	Entry["valid"] = true
	Entry["initial"] = _text
	if JSON.stringify(_value, "", false) != _oldText:
		MarkDirty()
	return true


func FlushJsonFields() -> bool:
	var _firstInvalid: TextEdit = null
	for _entry in jsonFields:
		if not ApplyJsonEntry(_entry):
			if _firstInvalid == null:
				_firstInvalid = _entry["edit"] as TextEdit
	if _firstInvalid != null:
		_firstInvalid.grab_focus()
		SetStatus("有 JSON 字段解析失败，先修正红色的那一项", true)
		return false
	return true


func CanLeaveForm() -> bool:
	ReconcileCurrentRowId()
	if not FlushJsonFields():
		return false
	if not invalidControls.is_empty():
		var _first: Dictionary = invalidControls.values()[0]
		var _control: Variant = _first.get("control")
		if _control is Control and is_instance_valid(_control):
			(_control as Control).grab_focus()
		SetStatus("有未完成的输入：" + str(_first.get("message", "请先修正")), true)
		return false
	return true


func MarkInvalid(key: String, message: String, control: Variant, error: Label) -> void:
	invalidControls[key] = {"message": message, "control": control}
	if error != null:
		error.text = message
		error.show()


func ClearInvalid(key: String, error: Label) -> void:
	invalidControls.erase(key)
	if error != null:
		error.text = ""
		error.hide()


func RenameMapKey(map: Dictionary, oldKey: String, newKey: String) -> void:
	var _rebuilt: Dictionary = {}
	for _key in map.keys():
		if str(_key) == oldKey:
			_rebuilt[newKey] = map[_key]
		else:
			_rebuilt[_key] = map[_key]
	map.clear()
	for _key in _rebuilt.keys():
		map[_key] = _rebuilt[_key]


func ParseNumber(text: String) -> Dictionary:
	var _trimmed := text.strip_edges()
	if _trimmed.is_empty():
		return {"ok": false, "error": "数值为空"}
	if _trimmed.is_valid_int():
		return {"ok": true, "value": int(_trimmed)}
	if _trimmed.is_valid_float():
		return {"ok": true, "value": float(_trimmed)}
	return {"ok": false, "error": "不是数字：" + _trimmed}


func FormatNumber(value: Variant) -> String:
	if value is int:
		return str(value)
	if value is float:
		return str(value)
	return str(value)


func ParseIntList(text: String) -> Dictionary:
	var _result: Array = []
	for _token in SplitTokens(text):
		if not _token.is_valid_int():
			return {"ok": false, "error": "不是整数：" + _token}
		_result.append(int(_token))
	return {"ok": true, "value": _result}


func SplitList(text: String) -> Array:
	return SplitTokens(text)


func SplitTokens(text: String) -> Array:
	var _result: Array = []
	for _raw in text.replace("，", ",").split(",", false):
		var _token := _raw.strip_edges()
		if not _token.is_empty():
			_result.append(_token)
	return _result


func JoinList(value: Variant) -> String:
	if not (value is Array):
		return ""
	var _parts: Array = []
	for _item in (value as Array):
		_parts.append(str(_item))
	return ", ".join(_parts)


func IdsPreview(ids: Array) -> String:
	if ids.is_empty():
		return "（空）"
	var _parts: Array = []
	for _index in range(mini(ids.size(), 5)):
		_parts.append(str(ids[_index]))
	var _text := ", ".join(_parts)
	if ids.size() > 5:
		_text += " …"
	return _text


func RefEntries(target: String) -> Dictionary:
	var _index: Dictionary = store.RefIndex().get(target, {})
	var _ids: Array = []
	var _labels: Array = []
	for _id in _index.keys():
		var _refId := str(_id)
		var _name := str(_index[_id])
		_ids.append(_refId)
		_labels.append(_refId if _name.is_empty() or _name == _refId else "%s  ·  %s" % [_refId, _name])
	return {"ids": _ids, "labels": _labels}


func JumpToRef(target: String, refId: String) -> void:
	if SCHEMA.GetTable(target).is_empty():
		SetStatus("目标表不在数据编辑器里：" + target, true)
		return
	if not CanLeaveForm():
		return
	SelectTable(target)
	if not SelectRowById(refId):
		SetStatus("目标表里找不到记录：" + refId, true)
	else:
		SetStatus("已转到 %s / %s" % [target, refId], false)


func RefRows(target: String, filter: Dictionary = {}, keyOverride: String = "") -> Array:
	var _table := SCHEMA.GetTable(target)
	var _data: Variant = store.GetData(target)
	var _entries: Array = []
	if _table.is_empty() or _data == null:
		return _entries
	var _kind := str(_table.get("kind", ""))
	if _kind == SCHEMA.KIND_DICT:
		for _key in (_data as Dictionary).keys():
			_entries.append({"id": _key, "key": str(_key), "label": str(_key), "row": {}})
		return _entries
	if _kind == SCHEMA.KIND_SINGLE:
		var _singleId := SCHEMA.RowId(_table, _data)
		if _singleId.is_empty():
			return _entries
		var _singleName := SCHEMA.RowName(_table, _data)
		_entries.append({"id": _singleId, "key": _singleId, "label": _singleId if _singleName.is_empty() else "%s  ·  %s" % [_singleId, _singleName], "row": _data})
		return _entries
	var _idKey := str(_table.get("idKey", "id"))
	if not keyOverride.is_empty():
		_idKey = keyOverride
	for _rawRow in (_data as Array):
		if not (_rawRow is Dictionary):
			continue
		var _row: Dictionary = _rawRow
		var _matched := true
		for _filterKey in filter.keys():
			if str(_row.get(str(_filterKey), "")) != str(filter[_filterKey]):
				_matched = false
				break
		if not _matched:
			continue
		var _rawId: Variant = _row.get(_idKey, "")
		var _key := str(_rawId)
		if _key.is_empty():
			continue
		var _name := SCHEMA.RowName(_table, _row)
		_entries.append({
			"id": _rawId,
			"key": _key,
			"label": _key if _name.is_empty() else "%s  ·  %s" % [_key, _name],
			"row": _row,
		})
	return _entries


func OpenRefPopup(target: String, key: String, row: Dictionary, field: Dictionary) -> void:
	if refPopup == null:
		BuildRefPopup()
	var _filter: Dictionary = field.get("refFilter", {}) if field.has("refFilter") else {}
	var _entries := RefRows(target, _filter, str(field.get("refKey", "")))
	refPopupTarget = {"target": target, "key": key, "row": row, "field": field, "entries": _entries}
	refPopupExclude = currentRowId if target == currentTableId else ""
	refPopupTitle.text = "选择%s（可搜索，可多选）" % str(field.get("label", "引用"))
	binding = true
	refPopupSearch.text = ""
	binding = false
	RefreshRefPopupList()
	refPopup.popup_centered(Vector2i(460, 560))


func RefreshRefPopupList() -> void:
	if refPopupList == null:
		return
	for _child in refPopupList.get_children():
		refPopupList.remove_child(_child)
		_child.queue_free()
	refPopupChecks.clear()
	var _target: Dictionary = refPopupTarget
	var _row: Variant = _target.get("row")
	if not (_row is Dictionary):
		return
	var _key := str(_target.get("key", ""))
	var _current: Variant = (_row as Dictionary).get(_key, [])
	var _currentIds: Array = _current if _current is Array else []
	var _query := refPopupSearch.text.strip_edges().to_lower()
	var _known: Dictionary = {}
	for _rawEntry in _target.get("entries", []):
		var _entry: Dictionary = _rawEntry
		var _entryKey := str(_entry.get("key", ""))
		if _entryKey == refPopupExclude:
			continue
		var _label := str(_entry.get("label", _entryKey))
		if not _query.is_empty() and not _label.to_lower().contains(_query) and not _entryKey.to_lower().contains(_query):
			continue
		var _selected := false
		for _rawId in _currentIds:
			if str(_rawId) == _entryKey:
				_selected = true
				break
		var _check := CheckBox.new()
		_check.text = _label
		_check.button_pressed = _selected
		refPopupList.add_child(_check)
		refPopupChecks.append({"id": _entry.get("id"), "key": _entryKey, "check": _check})
		_known[_entryKey] = true
	for _rawId in _currentIds:
		var _missingKey := str(_rawId)
		if _known.has(_missingKey) or _missingKey == refPopupExclude:
			continue
		var _check := CheckBox.new()
		_check.text = "（缺失）" + _missingKey
		_check.button_pressed = true
		refPopupList.add_child(_check)
		refPopupChecks.append({"id": _rawId, "key": _missingKey, "check": _check})
	if refPopupChecks.is_empty():
		var _empty := Label.new()
		_empty.text = "没有可选项" if _query.is_empty() else "没有匹配项"
		_empty.add_theme_color_override("font_color", COLOR_MUTED)
		refPopupList.add_child(_empty)


func BuildRefPopup() -> void:
	refPopup = PopupPanel.new()
	refPopup.name = "RefPicker"
	add_child(refPopup)
	var _box := VBoxContainer.new()
	_box.name = "VBox"
	_box.add_theme_constant_override("separation", 6)
	refPopup.add_child(_box)
	refPopupTitle = Label.new()
	refPopupTitle.text = "选择引用（可多选）"
	_box.add_child(refPopupTitle)
	refPopupSearch = LineEdit.new()
	refPopupSearch.placeholder_text = "搜索 ID / 名称"
	refPopupSearch.text_changed.connect(func(text: String) -> void:
		RefreshRefPopupList()
	)
	_box.add_child(refPopupSearch)
	var _scroll := ScrollContainer.new()
	_scroll.name = "Scroll"
	_scroll.custom_minimum_size = Vector2(440, 420)
	_box.add_child(_scroll)
	refPopupList = VBoxContainer.new()
	refPopupList.name = "List"
	refPopupList.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(refPopupList)
	var _buttons := HBoxContainer.new()
	_box.add_child(_buttons)
	var _ok := Button.new()
	_ok.text = "确定"
	_ok.pressed.connect(ConfirmRefPopup)
	_buttons.add_child(_ok)
	var _cancel := Button.new()
	_cancel.text = "取消"
	_cancel.pressed.connect(func() -> void:
		refPopup.hide()
	)
	_buttons.add_child(_cancel)


func ConfirmRefPopup() -> void:
	var _target: Dictionary = refPopupTarget
	var _row: Variant = _target.get("row")
	if not (_row is Dictionary):
		refPopup.hide()
		return
	var _result: Array = []
	for _entry in refPopupChecks:
		var _check: CheckBox = _entry.get("check")
		if _check != null and _check.button_pressed:
			_result.append(_entry.get("id", ""))
	var _key := str(_target.get("key", ""))
	(_row as Dictionary)[_key] = _result
	refPopup.hide()
	MarkDirty()
	RebuildForm()


# ==================== 图片 ====================

const CONTENT_ROOTS := {
	"config/": "res://Assets/Config/",
	"data/": "res://Assets/Config/data/",
	"ai/": "res://Assets/Config/ai/",
	"art/": "res://Assets/Resources/Texture/",
	"adventureMaps/": "res://Assets/Resources/MapData/",
}


static func ContentAbs(rel: String) -> String:
	for _prefix in CONTENT_ROOTS:
		if rel.begins_with(_prefix):
			return str(CONTENT_ROOTS[_prefix]) + rel.trim_prefix(_prefix)
	return "res://Assets/" + rel


func LoadPreviewTexture(type: String, value: String) -> Texture2D:
	var _name := value.strip_edges()
	if _name.is_empty():
		return null
	var _candidates: Array = []
	if type == "icon":
		for _ext in [".svg", ".png", ".webp"]:
			_candidates.append("res://Assets/Resources/Texture/icons/%s%s" % [_name, _ext])
	else:
		if _name.begins_with("res://"):
			_candidates.append(_name)
		else:
			_candidates.append(ContentAbs(_name))
	for _path in _candidates:
		var _resourcePath := str(_path)
		if ResourceLoader.exists(_resourcePath):
			var _resource: Variant = load(_resourcePath)
			if _resource is Texture2D:
				return _resource as Texture2D
		if FileAccess.file_exists(_resourcePath):
			var _image := Image.load_from_file(_resourcePath)
			if _image != null and not _image.is_empty():
				return ImageTexture.create_from_image(_image)
	return null


func OpenImageDialog(type: String, key: String, row: Dictionary) -> void:
	if fileDialog == null:
		fileDialog = EditorFileDialog.new()
		fileDialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
		fileDialog.access = EditorFileDialog.ACCESS_RESOURCES
		fileDialog.add_filter("*.svg, *.png, *.webp, *.jpg, *.jpeg", "图片")
		fileDialog.file_selected.connect(OnImageFileSelected)
		add_child(fileDialog)
	imageTarget = {"type": type, "key": key, "row": row}
	fileDialog.current_dir = "res://Assets/Resources/Texture/icons" if type == "icon" else "res://Assets/Resources/Texture"
	fileDialog.popup_centered_ratio(0.6)


func OnImageFileSelected(path: String) -> void:
	var _target: Dictionary = imageTarget
	var _row: Variant = _target.get("row")
	if not (_row is Dictionary):
		return
	var _value := ""
	if str(_target.get("type", "")) == "icon":
		_value = path.get_file().get_basename()
	else:
		var _textureRoot := "res://Assets/Resources/Texture/"
		if not path.begins_with(_textureRoot):
			SetStatus("图片必须放在 Assets/Resources/Texture 目录内：" + path, true)
			return
		_value = "art/" + path.trim_prefix(_textureRoot)
	(_row as Dictionary)[str(_target.get("key", ""))] = _value
	MarkDirty()
	RebuildForm()


# ==================== 掉落池 ====================

func BuildLootForm(table: Dictionary) -> void:
	var _data: Variant = store.GetData("loot")
	if not (_data is Dictionary):
		AddPlaceholder("loot 表读取失败")
		return
	var _loot: Dictionary = _data
	if not _loot.has(currentRowId):
		AddPlaceholder("选择左侧一个掉落池")
		return
	var _entriesVariant: Variant = _loot[currentRowId]
	var _entries: Array = _entriesVariant if _entriesVariant is Array else []
	AddSection("掉落池")
	var _keyLine := HBoxContainer.new()
	_keyLine.add_theme_constant_override("separation", 6)
	var _keyLabel := Label.new()
	_keyLabel.text = "池名"
	_keyLabel.custom_minimum_size = Vector2(130, 0)
	_keyLine.add_child(_keyLabel)
	var _poolModel := {"key": currentRowId}
	var _keyEdit := LineEdit.new()
	_keyEdit.text = currentRowId
	_keyEdit.editable = IsNew("loot", currentRowId)
	_keyEdit.tooltip_text = "新建时可改；保存后池名作为引用键只读"
	_keyEdit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var _keyError := MakeErrorLabel()
	_keyEdit.text_changed.connect(func(text: String) -> void:
		if binding or not _keyEdit.editable:
			return
		ApplyNewId(table, {"id": str(_poolModel["key"])}, "id", text, _keyError)
		_poolModel["key"] = currentRowId
	)
	_keyEdit.focus_exited.connect(func() -> void:
		if binding or not _keyEdit.editable:
			return
		if _keyEdit.text.strip_edges() != currentRowId:
			binding = true
			_keyEdit.text = currentRowId
			binding = false
			ClearInvalid("f:id", _keyError)
	)
	_keyLine.add_child(_keyEdit)
	form.add_child(_keyLine)
	form.add_child(_keyError)

	var _mode := LootMode(_entries)
	var _modeLabel := Label.new()
	_modeLabel.add_theme_color_override("font_color", COLOR_MUTED)
	if _mode == "fixed":
		_modeLabel.text = "模式：固定条目（字符串数组，数量会展开成重复项）"
	elif _mode == "weighted":
		_modeLabel.text = "模式：权重条目（{id, weight}）"
	else:
		_modeLabel.text = "模式：混合（每条自选 固定/权重，保存后按各自类型写回）"
	form.add_child(_modeLabel)

	var _models: Array = LootModelsMixed(_entries) if _mode == "mixed" else LootModels(_entries, _mode)
	if _models.is_empty():
		var _empty := Label.new()
		_empty.text = "（空池）点下面「添加条目」"
		_empty.add_theme_color_override("font_color", COLOR_MUTED)
		form.add_child(_empty)
	for _model in _models:
		var _line := HBoxContainer.new()
		_line.add_theme_constant_override("separation", 4)
		var _currentId := str(_model.get("id", ""))
		var _entryMode := str(_model.get("entryMode", _mode if _mode != "mixed" else "fixed"))
		if _mode == "mixed":
			var _modePick := OptionButton.new()
			_modePick.add_item("固定")
			_modePick.set_item_metadata(0, "fixed")
			_modePick.add_item("权重")
			_modePick.set_item_metadata(1, "weighted")
			_modePick.select(1 if _entryMode == "weighted" else 0)
			_modePick.tooltip_text = "这一条的掉落类型"
			_modePick.item_selected.connect(func(index: int) -> void:
				if binding:
					return
				_model["entryMode"] = str(_modePick.get_item_metadata(_modePick.selected))
				_model["count"] = int(_model.get("count", 1))
				_model["weight"] = int(_model.get("weight", 1))
				WriteLoot(_loot, currentRowId, _models, _mode)
				RebuildForm())
			_line.add_child(_modePick)
		var _picker := QUESTTARGETPICKER.new()
		_picker.Setup(PickerCandidates("items"), _currentId)
		_picker.SetJumpEnabled(true)
		_picker.Picked.connect(func(pickedKey: String) -> void:
			if binding:
				return
			_model["id"] = pickedKey
			WriteLoot(_loot, currentRowId, _models, _mode)
		)
		_picker.JumpRequested.connect(func(pickedKey: String) -> void:
			if not pickedKey.is_empty():
				JumpToRef("items", pickedKey))
		var _countSpin := SpinBox.new()
		_countSpin.min_value = 1
		_countSpin.max_value = 9999
		_countSpin.step = 1
		_countSpin.rounded = true
		_countSpin.custom_minimum_size = Vector2(90, 0)
		_countSpin.value = float(_model.get("count", _model.get("weight", 1)))
		_countSpin.tooltip_text = "数量" if _entryMode == "fixed" else "权重"
		_countSpin.value_changed.connect(func(value: float) -> void:
			if binding:
				return
			if _entryMode == "fixed":
				_model["count"] = int(roundf(value))
			else:
				_model["weight"] = int(roundf(value))
			WriteLoot(_loot, currentRowId, _models, _mode)
		)
		var _remove := Button.new()
		_remove.text = "删除"
		_remove.pressed.connect(func() -> void:
			_models.erase(_model)
			WriteLoot(_loot, currentRowId, _models, _mode)
			RebuildForm()
		)
		_line.add_child(_picker)
		_line.add_child(_countSpin)
		_line.add_child(_remove)
		form.add_child(_line)

	var _add := Button.new()
	_add.text = "添加条目"
	_add.pressed.connect(func() -> void:
		if itemsIds.is_empty():
			SetStatus("items 表没有物品，无法添加掉落条目", true)
			return
		var _model := {"id": FirstUnusedItemId(_models)}
		if _mode == "fixed":
			_model["count"] = 1
		elif _mode == "mixed":
			_model["count"] = 1
			_model["weight"] = 1
			_model["entryMode"] = "weighted"
		else:
			_model["weight"] = 1
		_models.append(_model)
		WriteLoot(_loot, currentRowId, _models, _mode)
		RebuildForm()
	)
	form.add_child(_add)
	UpdateRowTitle()


func FirstUnusedItemId(models: Array) -> String:
	var _used: Dictionary = {}
	for _model in models:
		_used[str((_model as Dictionary).get("id", ""))] = true
	for _itemId in itemsIds:
		if not _used.has(str(_itemId)):
			return str(_itemId)
	return str(itemsIds[0])


func LootMode(Entries: Array) -> String:
	if Entries.is_empty():
		return "weighted"
	var _strings := 0
	var _dicts := 0
	for _entry in Entries:
		if _entry is String:
			_strings += 1
		elif _entry is Dictionary:
			_dicts += 1
	if _strings > 0 and _dicts == 0:
		return "fixed"
	if _dicts > 0 and _strings == 0:
		return "weighted"
	return "mixed"


func LootModels(Entries: Array, mode: String) -> Array:
	var _models: Array = []
	if mode == "fixed":
		var _order: Array = []
		var _counts: Dictionary = {}
		for _entry in Entries:
			var _itemId := str(_entry)
			if not _counts.has(_itemId):
				_order.append(_itemId)
				_counts[_itemId] = 0
			_counts[_itemId] = int(_counts[_itemId]) + 1
		for _itemId in _order:
			_models.append({"id": str(_itemId), "count": int(_counts[_itemId])})
	else:
		for _entry in Entries:
			if _entry is Dictionary:
				_models.append({"id": str(_entry.get("id", "")), "weight": int(_entry.get("weight", 1))})
	return _models


## 混合池：一条一个模型，自带 entry_mode（fixed/weighted），保存时按各自类型写回。
func LootModelsMixed(Entries: Array) -> Array:
	var _models: Array = []
	for _entry in Entries:
		if _entry is String:
			_models.append({"id": str(_entry), "count": 1, "entryMode": "fixed"})
		elif _entry is Dictionary:
			_models.append({"id": str(_entry.get("id", "")), "weight": int(_entry.get("weight", 1)),
				"entryMode": "weighted"})
	return _models


func WriteLoot(loot: Dictionary, poolKey: String, models: Array, mode: String) -> void:
	var _result: Array = []
	for _model in models:
		var _entryMode := str(_model.get("entryMode", mode))
		if _entryMode == "fixed":
			var _count := maxi(1, int(_model.get("count", 1)))
			for _copy in range(_count):
				_result.append(str(_model.get("id", "")))
		else:
			_result.append({"id": str(_model.get("id", "")), "weight": maxi(1, int(_model.get("weight", 1)))})
	loot[poolKey] = _result
	MarkDirty()
	RetitleCurrentListEntry()


# ==================== 新建 / 插入 / 复制 / 删除 ====================

## 新建：列表表追加到所有数据末尾；字典表新建一个空掉落池。
func OnAddPressed() -> void:
	CreateRow(-1)


## 插入：插到当前选中行之前；未选中时插到最上方（0 号位）。
func OnInsertPressed() -> void:
	if not CanLeaveForm():
		return
	CreateRow(CurrentRowIndex())


## 选中行在数组中的下标；未选中或找不到时返回 0。
func CurrentRowIndex() -> int:
	if currentRowId.is_empty():
		return 0
	var _data: Variant = store.GetData(currentTableId)
	if not (_data is Array):
		return 0
	var _table := SCHEMA.GetTable(currentTableId)
	var _rows: Array = _data
	for _index in range(_rows.size()):
		if _rows[_index] is Dictionary and SCHEMA.RowId(_table, _rows[_index]) == currentRowId:
			return _index
	return 0


## insert_index < 0 追加到末尾；否则插到该下标之前。
func CreateRow(insertIndex: int) -> void:
	if not CanLeaveForm():
		return
	var _table := SCHEMA.GetTable(currentTableId)
	var _kind := str(_table.get("kind", ""))
	var _data: Variant = store.GetData(currentTableId)
	if _table.is_empty() or _data == null:
		SetStatus("当前表不可编辑", true)
		return
	if _kind == SCHEMA.KIND_SINGLE:
		SetStatus("单例表不能新增", true)
		return
	if _kind == SCHEMA.KIND_DICT:
		var _loot: Dictionary = _data
		var _key := SCHEMA.UniqueId(str(_table.get("newKey", "newPool")), _loot.keys())
		_loot[_key] = []
		MarkNew(currentTableId, _key)
		currentRowId = _key
		binding = true
		searchEdit.text = ""
		binding = false
		MarkDirty()
		RefreshRowList(true)
		UpdateRowTitle()
		SetStatus("已新建掉落池：%s（记得加条目并保存）" % _key, false)
		return
	var _rows: Array = _data
	var _row := SCHEMA.MakeRow(_table)
	var _selectedCategory := SelectedCategory()
	if not _selectedCategory.is_empty():
		_row["category"] = _selectedCategory
	var _newTag := ""
	if SCHEMA.IdIsInt(_table):
		# tag 留空：不替用户起名，身份按 tag→name→id 计算。
		_row[str(_table.get("idKey", "id"))] = 1
	else:
		# 字符串主键表（人物）：id 是主键，起一个不重复的新 id。
		var _idKey := str(_table.get("idKey", "id"))
		var _existingIds: Array = []
		for _rawRow in _rows:
			if _rawRow is Dictionary:
				_existingIds.append(SCHEMA.RowId(_table, _rawRow))
		_newTag = SCHEMA.UniqueId(str(_row.get(_idKey, _table.get("idPrefix", "newId"))), _existingIds)
		_row[_idKey] = _newTag
	var _identity := SCHEMA.RowId(_table, _row)
	var _appended := insertIndex < 0 or insertIndex > _rows.size()
	if _appended:
		_rows.append(_row)
	else:
		_rows.insert(insertIndex, _row)
	SCHEMA.RenumberIds(_table, _rows)
	MarkNew(currentTableId, _identity)
	currentRowId = _identity
	binding = true
	searchEdit.text = ""
	binding = false
	MarkDirty()
	RefreshRowList(true)
	UpdateRowTitle()
	var _idNote := "ID 按行号重排" if SCHEMA.IdIsInt(_table) else "ID 可改"
	if _appended:
		SetStatus("已新建：%s（追加到末尾，%s）" % [_identity, _idNote], false)
	else:
		SetStatus("已插入：%s（第 %d 位，%s）" % [_identity, insertIndex + 1, _idNote], false)
	var _focusControl: Variant = fieldControls.get("tag")
	if _focusControl is Control:
		(_focusControl as Control).grab_focus()


func OnDuplicatePressed() -> void:
	if not CanLeaveForm():
		return
	var _table := SCHEMA.GetTable(currentTableId)
	if str(_table.get("kind", "")) != SCHEMA.KIND_LIST:
		return
	var _row: Variant = CurrentRow()
	var _data: Variant = store.GetData(currentTableId)
	if not (_row is Dictionary) or not (_data is Array):
		return
	var _copy: Dictionary = (_row as Dictionary).duplicate(true)
	var _selectedCategory := SelectedCategory()
	if not _selectedCategory.is_empty():
		_copy["category"] = _selectedCategory
	var _nameKey := str(_table.get("nameKey", "name"))
	if _copy.has(_nameKey):
		_copy[_nameKey] = str(_copy[_nameKey]) + " 副本"
	var _newTag := ""
	# 复制体一律不带 tag：原行的 tag 是用户给原行起的，照抄会让两行身份键撞车。
	_copy.erase(str(_table.get("tagKey", "tag")))
	if SCHEMA.IdIsInt(_table):
		# 不自动生成 tag：身份按新名称识别。
		_copy[str(_table.get("idKey", "id"))] = 1
	else:
		# 字符串主键表（人物）：副本换一个新 id，不写 tag。
		var _idKey := str(_table.get("idKey", "id"))
		var _existingIds: Array = []
		for _rawRow in (_data as Array):
			if _rawRow is Dictionary:
				_existingIds.append(SCHEMA.RowId(_table, _rawRow))
		_newTag = SCHEMA.UniqueId(str(_copy.get(_idKey, _table.get("idPrefix", "newId"))), _existingIds)
		_copy[_idKey] = _newTag
	var _identity := SCHEMA.RowId(_table, _copy)
	var _rows: Array = _data
	var _index := _rows.find(_row)
	_rows.insert(_index + 1 if _index >= 0 else 0, _copy)
	SCHEMA.RenumberIds(_table, _rows)
	MarkNew(currentTableId, _identity)
	currentRowId = _identity
	binding = true
	searchEdit.text = ""
	binding = false
	MarkDirty()
	RefreshRowList(true)
	UpdateRowTitle()
	SetStatus("已复制为：%s" % _identity, false)


func OnDeletePressed() -> void:
	if not CanLeaveForm():
		return
	var _table := SCHEMA.GetTable(currentTableId)
	if _table.is_empty() or currentRowId.is_empty():
		return
	var _kind := str(_table.get("kind", ""))
	if _kind == SCHEMA.KIND_SINGLE:
		return
	var _label := "%s · %s" % [str(_table.get("label", currentTableId)), currentRowId]
	AskConfirm("删除 %s？\n删除只改内存，点「保存」后才会写盘。" % _label, "delete", currentRowId)


func DeleteCurrentRow() -> void:
	var _table := SCHEMA.GetTable(currentTableId)
	var _data: Variant = store.GetData(currentTableId)
	if _table.is_empty() or _data == null:
		return
	var _rowId := currentRowId
	if str(_table.get("kind", "")) == SCHEMA.KIND_DICT:
		(_data as Dictionary).erase(_rowId)
	else:
		var _rows: Array = _data
		for _index in range(_rows.size()):
			if _rows[_index] is Dictionary and SCHEMA.RowId(_table, _rows[_index]) == _rowId:
				_rows.remove_at(_index)
				break
	if newIds.has(currentTableId):
		(newIds[currentTableId] as Dictionary).erase(_rowId)
	if str(_table.get("kind", "")) == SCHEMA.KIND_LIST and _data is Array:
		SCHEMA.RenumberIds(_table, _data)
	MarkDirty()
	currentRowId = ""
	RefreshRowList(true)
	UpdateRowTitle()
	SetStatus("已删除：%s（未写盘）" % _rowId, false)


func MarkNew(tableId: String, rowId: String) -> void:
	if not newIds.has(tableId):
		newIds[tableId] = {}
	(newIds[tableId] as Dictionary)[rowId] = true


func IsNew(tableId: String, rowId: String) -> bool:
	if not newIds.has(tableId):
		return false
	return (newIds[tableId] as Dictionary).has(rowId)


# ==================== 校验 / 保存 / 重载 ====================

func OnValidatePressed() -> void:
	if not CanLeaveForm():
		return
	var _types := typeStore.Snapshot() if typeStore != null else {}
	findings = VALIDATOR.Validate(store.tables, store.baseDir, _types)
	ShowFindings(findings)
	var _errors := VALIDATOR.CountLevel(findings, VALIDATOR.LEVEL_ERROR)
	var _warnings := VALIDATOR.CountLevel(findings, VALIDATOR.LEVEL_WARNING)
	if _errors == 0 and _warnings == 0:
		SetStatus("校验通过：没有发现问题", false)
	elif _errors == 0:
		SetStatus("校验完成：0 错误，%d 警告（可以保存）" % _warnings, false)
	else:
		SetStatus("校验完成：%d 错误，%d 警告（保存会被阻止）" % [_errors, _warnings], true)


func OnSavePressed() -> void:
	var _typesDirty := typeStore != null and typeStore.dirty
	if dirty.is_empty() and not _typesDirty:
		SetStatus("没有未保存的修改", false)
		return
	if not CanLeaveForm():
		return
	var _warnings := 0
	if not dirty.is_empty():
		var _types := typeStore.Snapshot() if typeStore != null else {}
		findings = VALIDATOR.Validate(store.tables, store.baseDir, _types)
		ShowFindings(findings)
		var _errors := VALIDATOR.CountLevel(findings, VALIDATOR.LEVEL_ERROR)
		_warnings = VALIDATOR.CountLevel(findings, VALIDATOR.LEVEL_WARNING)
		if _errors > 0:
			SetStatus("有 %d 个错误，已阻止写盘。点下方问题可跳到对应记录。" % _errors, true)
			return
	var _saved: Array = []
	var _failed: Array = []
	for _table in SCHEMA.AllTables():
		var _tableId := str(_table.get("id", ""))
		if not dirty.has(_tableId):
			continue
		NormalizeTableTypes(_tableId)
		SCHEMA.PrepareForSave(_table, store.GetData(_tableId))
		var _result: Dictionary = store.SaveTable(_tableId)
		if bool(_result.get("ok", false)):
			_saved.append(_tableId)
			ClearDirty(_tableId)
			newIds.erase(_tableId)
		else:
			_failed.append("%s：%s" % [_tableId, str(_result.get("error", "写入失败"))])
	var _typesSaved := false
	if _typesDirty:
		var _typeResult: Dictionary = typeStore.SaveTypes()
		if bool(_typeResult.get("ok", false)):
			_typesSaved = true
		else:
			_failed.append("fieldTypes：%s" % str(_typeResult.get("error", "写入失败")))
	RefreshRowList(false, false)
	RebuildForm()
	UpdateSaveButton()
	if _failed.is_empty():
		var _parts: Array = []
		if not _saved.is_empty():
			_parts.append("内容 %d 张表：%s" % [_saved.size(), " / ".join(_saved)])
		if _typesSaved:
			_parts.append("字段类型定义")
		var _suffix := ""
		if _warnings > 0:
			_suffix = "（%d 条警告未阻止保存）" % _warnings
		SetStatus("已保存%s%s。旧文件已备份为 .bak；发布前记得递增 content_version 并运行 tools/build_content.py。" % [_suffix, "：" + "；".join(_parts) if not _parts.is_empty() else ""], false)
	else:
		SetStatus("部分写入失败：" + "；".join(_failed), true)


func OnSaveCurrentPressed() -> void:
	var _tableId := currentTableId
	if _tableId.is_empty() or not dirty.has(_tableId):
		SetStatus("当前表没有未保存修改（全量保存用「保存」）", false)
		return
	if not CanLeaveForm():
		return
	var _types := typeStore.Snapshot() if typeStore != null else {}
	findings = VALIDATOR.Validate(store.tables, store.baseDir, _types)
	ShowFindings(findings)
	var _errors := 0
	for _finding in findings:
		if str(_finding.get("table", "")) == _tableId 				and str(_finding.get("level", "")) == VALIDATOR.LEVEL_ERROR:
			_errors += 1
	if _errors > 0:
		SetStatus("当前表有 %d 个错误，已阻止写盘。" % _errors, true)
		return
	var _table := SCHEMA.GetTable(_tableId)
	NormalizeTableTypes(_tableId)
	SCHEMA.PrepareForSave(_table, store.GetData(_tableId))
	var _result: Dictionary = store.SaveTable(_tableId)
	if bool(_result.get("ok", false)):
		ClearDirty(_tableId)
		newIds.erase(_tableId)
		SetStatus("已保存当前表：%s（旧文件备份 .bak）" % str(_table.get("label", _tableId)), false)
	else:
		SetStatus("当前表保存失败：%s" % str(_result.get("error", "写入失败")), true)
	# prepare_for_save 可能按名称补 name 或删掉空 tag，列表要跟着内存数据重刷，避免键与行脱钩。
	RefreshRowList(false, false)
	RebuildForm()
	UpdateSaveButton()


func NormalizeTableTypes(tableId: String) -> void:
	var _table := SCHEMA.GetTable(tableId)
	var _data: Variant = store.GetData(tableId)
	if _table.is_empty() or _data == null:
		return
	var _rows: Array = []
	var _kind := str(_table.get("kind", ""))
	if _kind == SCHEMA.KIND_SINGLE:
		_rows = [_data]
	elif _kind == SCHEMA.KIND_LIST:
		_rows = _data as Array
	else:
		return
	for _field in SCHEMA.AllFields(_table):
		if str(_field.get("type", "")) != "numMap":
			continue
		var _fieldKey := str(_field.get("key", ""))
		for _row in _rows:
			if not (_row is Dictionary):
				continue
			var _map: Variant = (_row as Dictionary).get(_fieldKey, null)
			if not (_map is Dictionary):
				continue
			for _mapKey in (_map as Dictionary).keys():
				var _value: Variant = (_map as Dictionary)[_mapKey]
				var _typeName := MapType(tableId, _fieldKey, str(_mapKey), _value)
				if _typeName == "int" and _value is float and is_equal_approx(float(_value), roundf(float(_value))):
					(_map as Dictionary)[_mapKey] = int(roundf(float(_value)))
				elif _typeName == "float" and _value is int:
					(_map as Dictionary)[_mapKey] = float(_value)


func OnReloadPressed() -> void:
	if dirty.is_empty() and (typeStore == null or not typeStore.dirty):
		LoadStore()
		return
	AskConfirm("有未保存的修改，重读会全部丢弃。继续？", "reload", null)


func ShowFindings(findings: Array) -> void:
	findingList.clear()
	if findings.is_empty():
		findingList.hide()
		return
	for _finding in findings:
		var _level := str(_finding.get("level", ""))
		var _tableId := str(_finding.get("table", ""))
		var _table := SCHEMA.GetTable(_tableId)
		var _tableLabel := str(_table.get("label", _tableId))
		var _row := str(_finding.get("row", ""))
		var _field := str(_finding.get("field", ""))
		var _prefix := "错误" if _level == VALIDATOR.LEVEL_ERROR else "警告"
		var _text := "[%s] %s" % [_prefix, _tableLabel]
		if not _row.is_empty():
			_text += " · " + _row
		if not _field.is_empty():
			_text += " · " + _field
		_text += "：" + str(_finding.get("message", ""))
		var _index := findingList.add_item(_text)
		findingList.set_item_custom_fg_color(_index, COLOR_ERROR if _level == VALIDATOR.LEVEL_ERROR else COLOR_WARNING)
		findingList.set_item_tooltip(_index, _text)
	findingList.show()


func OnFindingActivated(index: int) -> void:
	if index < 0 or index >= findings.size():
		return
	var _finding: Dictionary = findings[index]
	var _tableId := str(_finding.get("table", ""))
	if SCHEMA.GetTable(_tableId).is_empty():
		SetStatus("%s 由地图数据编辑器维护，本页不编辑" % _tableId, true)
		return
	if not CanLeaveForm():
		return
	SelectTable(_tableId)
	var _row := str(_finding.get("row", ""))
	if not _row.is_empty():
		SelectRowById(_row)
	var _field := str(_finding.get("field", ""))
	if not _field.is_empty():
		var _control: Variant = fieldControls.get(_field)
		if _control is Control and is_instance_valid(_control):
			(_control as Control).grab_focus()


func InvalidateFindings() -> void:
	if findings.is_empty():
		return
	findings.clear()
	findingList.clear()
	findingList.hide()


func SetStatus(text: String, isError: bool) -> void:
	if statusLabel == null:
		return
	statusLabel.text = text
	if isError:
		statusLabel.add_theme_color_override("font_color", COLOR_ERROR)
	else:
		statusLabel.remove_theme_color_override("font_color")


# ==================== 确认框 ====================

func AskConfirm(text: String, action: String, payload: Variant) -> void:
	if confirmDialog == null:
		confirmDialog = ConfirmationDialog.new()
		confirmDialog.title = "请确认"
		confirmDialog.ok_button_text = "确定"
		confirmDialog.cancel_button_text = "取消"
		confirmDialog.confirmed.connect(OnConfirm)
		confirmDialog.canceled.connect(func() -> void:
			confirmAction = ""
			confirmPayload = null
		)
		add_child(confirmDialog)
	confirmAction = action
	confirmPayload = payload
	confirmDialog.dialog_text = text
	confirmDialog.popup_centered(Vector2i(420, 160))


func OnConfirm() -> void:
	var _action := confirmAction
	confirmAction = ""
	if _action == "delete":
		DeleteCurrentRow()
	elif _action == "reload":
		LoadStore()
	elif _action == "callback" and confirmPayload is Callable:
		(confirmPayload as Callable).call()
	confirmPayload = null


# ==================== 测试辅助 ====================

func DebugTableIds() -> Array:
	return SCHEMA.TableIds()


func DebugSelectTable(tableId: String) -> bool:
	if SCHEMA.GetTable(tableId).is_empty():
		return false
	SelectTable(tableId)
	return currentTableId == tableId


func DebugSelectRow(rowId: String) -> bool:
	return SelectRowById(rowId)


func DebugRowIds() -> Array:
	return listIds.duplicate()


func DebugCurrentRowId() -> String:
	return currentRowId


func DebugFormChildCount() -> int:
	return form.get_child_count() if form != null else 0


func DebugDirtyTables() -> Array:
	return dirty.keys()


func DebugFindingCount() -> int:
	return findings.size()


func DebugErrorCount() -> int:
	return VALIDATOR.CountLevel(findings, VALIDATOR.LEVEL_ERROR)


func DebugWarningCount() -> int:
	return VALIDATOR.CountLevel(findings, VALIDATOR.LEVEL_WARNING)
