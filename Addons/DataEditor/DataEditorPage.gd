@tool
extends Control
# 任务目标选择器脚本预加载
const QUESTTARGETPICKER := preload("res://Addons/DataEditor/QuestTargetPicker.gd")
const EMOTION_PANEL_SCRIPT := preload("res://Addons/AiGraph/EmotionTuningPanel.gd")
# 角色范围名单（受控角色 / NPC / 怪 / 精英）：初始关系的对象名单从这里来
const ROLE_SCOPE := preload("res://Assets/Scripts/AI/RoleScope.gd")

## Editor 右侧停靠面板 "数据编辑器" -- 左列表加右字段表单.
## 仿主工程 DataEditor 的工作流 -- 选中一条记录, 改字段, 保存; 新增/删除/引用跳转/校验.
## 只读写 Assets/Config/data 下的配表; graph maps / node types 归地图数据编辑器.
## 属性表每行的 string/int/float/enum 类型定义写在 addons/DataEditor/fieldTypes.json, 不进 content.
## 所有写盘都由 "保存" 触发, 写前备份 .bak, 写完回读校验.

const SCHEMA = preload("res://Addons/DataEditor/DataSchema.gd")
# 配表读写存储脚本预加载
const STORE = preload("res://Addons/DataEditor/DataStore.gd")
# 配表校验脚本预加载
const VALIDATOR = preload("res://Addons/DataEditor/DataValidator.gd")
# 字段类型定义读写脚本预加载
const TYPESTORE = preload("res://Addons/DataEditor/FieldTypeStore.gd")
# 交互形状数据表脚本预加载
const SHAPETABLES = preload("res://Assets/Scripts/Adventure/InteractShapes.gd")
# 交互形状画布脚本预加载
const SHAPECANVASSCRIPT = preload("res://Addons/DataEditor/InteractShapeCanvas.gd")
# 采集产出子编辑器脚本预加载
const GATHEROUTPUTSEDITOR = preload("res://Addons/DataEditor/GatherOutputsEditor.gd")
# 合成材料子编辑器脚本预加载
const CRAFTCOMPONENTSEDITOR = preload("res://Addons/DataEditor/CraftComponentsEditor.gd")
# 任务条目子编辑器脚本预加载
const QUESTENTRIESEDITOR = preload("res://Addons/DataEditor/QuestEntriesEditor.gd")
# 结构化对象子编辑器脚本预加载
const STRUCTEDITOR = preload("res://Addons/DataEditor/StructEditor.gd")
# 天赋节点网格子编辑器脚本预加载
const TALENTGRIDEDITOR = preload("res://Addons/DataEditor/TalentGridEditor.gd")

# 错误提示文字颜色
const COLOR_ERROR := Color("d95c52")
# 警告提示文字颜色
const COLOR_WARNING := Color("d8a657")
# 次要说明文字颜色
const COLOR_MUTED := Color(0.62, 0.62, 0.62, 1.0)

## 面板横向可压缩的下限 -- 整块最小宽度, 左列表最小宽度, 表下拉/搜索框最小宽度.
## 头部按钮行和字段行都是流式容器, 窄到下限就折行, 不会被挤出可视区.
const MIN_PANEL_WIDTH := 360.0
# 左列表最小宽度
const MIN_LIST_WIDTH := 160.0
# 右侧表单内容最小宽度
const MIN_FORM_WIDTH := 170.0
# 表下拉框最小宽度
const MIN_TABLE_OPTION_WIDTH := 132.0
# 搜索框最小宽度
const MIN_SEARCH_WIDTH := 110.0
## HSplitContainer 分隔条占的宽度, 用来算右侧还剩多少可用.
const SPLIT_HANDLE_WIDTH := 4.0
# 初始关系画布世界布局：原NPC 固定在左侧, 关系节点默认排在右侧一列
const SEED_SELF_WORLD := Rect2(-120.0, -24.0, 96.0, 48.0)
# 关系节点屏幕尺寸（不随缩放变化, 只有位置跟 zoom 走）
const SEED_NODE_SIZE := Vector2(128.0, 50.0)
# 关系节点默认世界 X
const SEED_NODE_X := 0.0
# 关系节点默认纵向间距（世界坐标）
const SEED_NODE_GAP := 60.0

# 配表数据存储对象
var store: STORE
# 字段类型定义存储对象
var typeStore: TYPESTORE
# 字段类型定义文件路径
var fieldTypesPath := TYPESTORE.DEFAULT_PATH
# 当前选中的表 id
var currentTableId := ""
# 当前选中的行 id
var currentRowId := ""
## 当前行表单底部的交互画布与状态刷新 (顶层触发参数变了要同步画圈).
var interactCanvas = null
# 交互画布刷新回调
var interactRefresh: Callable = Callable()
## 立绘显示尺寸的编辑器内覆盖 -- world key 到 Vector2(宽, 高), 不写盘.
var artSizeCache: Dictionary = {}
# 按表记录未保存改动的标记
var dirty: Dictionary = {}
# 按表记录本次新建行的 id 集合
var newIds: Dictionary = {}
# 是否正在把行数据绑定到控件, 防止回写触发递归
var binding := false
# 表下拉框对应的表 id 列表
# 表名索引输入框：输入文字即筛选下面的表选择下拉
# 表选择下拉是否处于“已筛选”状态
# 左列表各行的行 id 列表
var listIds: Array = []
# 字段名到编辑控件的映射
var fieldControls: Dictionary = {}
# 当前行 JSON 字段编辑控件列表
var jsonFields: Array = []
# 字段名到非法值控件列表的映射
var invalidControls: Dictionary = {}
# 当前校验发现的问题列表
var findings: Array = []
# 物品表行 id 列表
var itemsIds: Array = []
# 物品表行 id 到显示名称的映射
var itemsLabels: Dictionary = {}
# AI 模板 id 到显示名称的缓存
var aiLabelCache: Dictionary = {}

# 表选择下拉框
# 顶部当前表按钮
var tableButton: Button = null
# 表选择弹出框
var tablePicker: PopupPanel = null
# 表选择框里的索引输入框
var tablePickerIndex: LineEdit = null
# 表选择框里的列表
var tablePickerList: ItemList = null
# 表选择框列表对应的表 id
var tablePickerIds: Array = []
# 列表搜索输入框
var searchEdit: LineEdit
# 列表分类筛选下拉框
var categoryOption: OptionButton
# 新增按钮
var addButton: Button
# 插入按钮
var insertButton: Button
# 复制按钮
var duplicateButton: Button
# 删除按钮
var deleteButton: Button
# 保存全部按钮
var saveButton: Button
# 保存当前表按钮
var saveCurrentButton: Button
# 校验按钮
var validateButton: Button
# 重新加载按钮
var reloadButton: Button
# 左侧记录列表
var rowList: ItemList
# 左右分栏容器
var split: HSplitContainer
# 左侧列表容器
var leftPane: VBoxContainer
# 左列表可见时记录的宽度, 单例表隐藏左栏后恢复用
var leftPaneWidth := 220
# 左侧记录数量提示
var listInfo: Label
# 右侧当前行标题
var rowTitle: Label
# 右侧表单滚动容器
var formScroll: ScrollContainer
# 右侧字段表单容器
var form: VBoxContainer
# 右侧固定底栏（不随表单滚动）
var formFooter: HBoxContainer
# 底部状态提示文字
var statusLabel: Label
# 底部校验问题列表
var findingList: ItemList

# 通用确认对话框
var confirmDialog: ConfirmationDialog
# 确认对话框待执行的动作标识
var confirmAction := ""
# 确认对话框动作携带的数据
var confirmPayload: Variant = null
# 通用文本输入对话框
var textDialog: AcceptDialog = null
# 文本输入框
var textDialogEdit: LineEdit = null
# 文本输入确认后的回调
var textDialogCallback: Callable = Callable()
# 事件选择对话框
var eventPickDialog: AcceptDialog = null
# 事件选择下拉
var eventPickOption: OptionButton = null
# 事件选择的自定义事件名输入框
var eventPickCustom: LineEdit = null
# 知识库选择 NPC 的弹窗
var knowerPickDialog: AcceptDialog = null
var knowerPickOption: OptionButton = null
# 知识库「NPC 掌握」的类别配置弹框（共享一个, 按当前 NPC 行刷新）
var knowerItemsPopup: PopupPanel = null
# 弹框里的筛选输入框
var knowerItemsFilter: LineEdit = null
# 弹框里的类别选择行容器
var knowerItemsList: VBoxContainer = null
# 当前弹框对应的 NPC 行：{knowers, npcId, row, types, items, button}
var knowerItemsTarget: Dictionary = {}
# 关系库初始关系页（仿 F10 三栏图编辑器）状态, 只在编辑器内存里, 不写盘
# 当前选中的原NPC id
var seedNpcId := ""
# 当前选中的关系节点（对象 NPC id）
var seedSelectedTarget := ""
# 关系节点摆位：键 原NPC>对象 -> Vector2（画布世界坐标）
var seedNodePos: Dictionary = {}
# 画布缩放与平移
var seedZoom := 1.0
var seedPan := Vector2.ZERO
# 左栏 NPC 列表 / 中栏画布 / 右栏参数面板
var seedNpcList: ItemList = null
var seedCanvas: Control = null
# 画布里的世界层：整体缩放/平移都作用在它身上（节点、连线、下拉一起缩）
var seedWorld: Control = null
var seedDetailBox: VBoxContainer = null
# 关系节点上的 NPC 下拉：对象 id -> OptionButton
var seedPicks: Dictionary = {}
# 正在拖的关系节点 / 是否正在拖空白平移
var seedDragTarget := ""
var seedPanning := false
var seedMiddlePan := false
var seedDragLast := Vector2.ZERO
# 规则表当前页签：axis = 感受维度(参数), events = 行为(数据)
var ruleTab := "events"
# 事件选择确认后的回调
var eventPickCallback: Callable = Callable()

# 图片选择文件对话框
var fileDialog: EditorFileDialog
# 图片选择的目标信息
var imageTarget: Dictionary = {}

# 引用选择弹出面板
var refPopup: PopupPanel
# 引用选择面板标题
var refPopupTitle: Label
# 引用选择面板搜索框
var refPopupSearch: LineEdit
# 引用选择面板选项容器
var refPopupList: VBoxContainer
# 引用选择面板当前勾选状态列表
var refPopupChecks: Array = []
# 引用选择面板目标字段信息
var refPopupTarget: Dictionary = {}
# 引用选择面板排除的当前值
var refPopupExclude := ""


# 面板就绪后初始化存储并搭建界面
func _ready() -> void:
	name = "数据"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	# 根节点不是 Container, 默认最小尺寸是 0 -- 坞面板能一路拖到比内容还窄,
	# 头部按钮和画布右边就被挤没了. 这里给一个下限, 窄到它就停住.
	custom_minimum_size = Vector2(MIN_PANEL_WIDTH, 0)
	store = STORE.new()
	typeStore = TYPESTORE.new(fieldTypesPath)
	BuildShell()
	LoadStore("items")


# ==================== 外壳 ====================

## 有没有没保存的表 -- 重载/卸载前提醒用.
func HasUnsavedChanges() -> bool:
	return not dirty.is_empty()


# 搭建面板整体外壳布局
func BuildShell() -> void:
	# 根边距容器
	var _margin := MarginContainer.new()
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_margin.add_theme_constant_override("margin_left", 8)
	_margin.add_theme_constant_override("margin_top", 8)
	_margin.add_theme_constant_override("margin_right", 8)
	_margin.add_theme_constant_override("margin_bottom", 22)
	add_child(_margin)

	# 主纵向布局容器
	var _root := VBoxContainer.new()
	_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_root.add_theme_constant_override("separation", 6)
	_margin.add_child(_root)

	_root.add_child(BuildHeader())

	# 左右分栏容器
	var _split := HSplitContainer.new()
	_split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_split.split_offset = 220
	_root.add_child(_split)
	self.split = _split
	# 分栏默认死守 split offset 220 -- 面板一窄, 被压缩的全是中间内容区.
	# 这里改成先削左列表, 中间内容始终留够最小表单宽度, 画布才能跟着横向缩.
	_split.resized.connect(KeepFormWidth)

	# 左侧列表纵向容器
	var _left := VBoxContainer.new()
	_left.custom_minimum_size = Vector2(MIN_LIST_WIDTH, 0)
	_left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_split.add_child(_left)
	leftPane = _left
	listInfo = Label.new()
	listInfo.text = "记录"
	listInfo.add_theme_color_override("font_color", COLOR_MUTED)
	_left.add_child(listInfo)
	# 创建记录列表并绑定选中事件
	rowList = ItemList.new()
	rowList.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rowList.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rowList.item_selected.connect(OnRowSelected)
	_left.add_child(rowList)

	# 右侧表单纵向容器
	var _right := VBoxContainer.new()
	_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_split.add_child(_right)
	rowTitle = Label.new()
	rowTitle.text = "未选择记录"
	rowTitle.add_theme_font_size_override("font_size", 14)
	_right.add_child(rowTitle)
	# 右侧标题下方分隔线
	var _separator := HSeparator.new()
	_right.add_child(_separator)
	formScroll = ScrollContainer.new()
	formScroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	formScroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	formScroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_right.add_child(formScroll)
	form = VBoxContainer.new()
	form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# 设置表单纵向间距
	form.add_theme_constant_override("separation", 6)
	# 右侧固定底栏: 不随表单滚动, 规则表的添加按钮放这里
	formFooter = HBoxContainer.new()
	formFooter.add_theme_constant_override("separation", 4)
	_right.add_child(formFooter)
	# 表单外边距容器
	var _formMargin := MarginContainer.new()
	_formMargin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# 纵向也撑满: 初始关系页的三栏图编辑器要占满剩余高度
	_formMargin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_formMargin.add_theme_constant_override("margin_right", 18)
	_formMargin.add_theme_constant_override("margin_top", 4)
	_formMargin.add_theme_constant_override("margin_bottom", 44)
	formScroll.add_child(_formMargin)
	_formMargin.add_child(form)

	# 底部状态与问题列表容器
	var _bottom := VBoxContainer.new()
	_bottom.add_theme_constant_override("separation", 4)
	_root.add_child(_bottom)
	statusLabel = Label.new()
	statusLabel.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	statusLabel.text = "准备就绪"
	_bottom.add_child(statusLabel)
	findingList = ItemList.new()
	findingList.custom_minimum_size = Vector2(0, 78)
	# 绑定校验问题激活事件并默认隐藏
	findingList.item_activated.connect(OnFindingActivated)
	findingList.hide()
	_bottom.add_child(findingList)


## 单例表(只有一条记录)隐藏左侧列表, 把宽度让给表单; 普通表恢复。
func UpdateLeftPaneVisible() -> void:
	if split == null or leftPane == null:
		return
	# 当前表的存储类型
	var _table := SCHEMA.GetTable(currentTableId)
	var _single := str(_table.get("kind", "")) == SCHEMA.KIND_SINGLE
	if _single:
		if leftPane.visible:
			# 记住用户拖过的宽度, 切回普通表时还原
			leftPaneWidth = maxi(int(split.split_offset), int(MIN_LIST_WIDTH))
			leftPane.visible = false
			split.split_offset = 0
	else:
		if not leftPane.visible:
			leftPane.visible = true
			split.split_offset = leftPaneWidth


## 面板变窄时重新分配左右 -- 优先削左列表, 中间内容区保住最小表单宽度.
## 只在 "当前偏移会让右边不够宽" 时下调, 不动用户自己拖出来的更窄偏移.
func KeepFormWidth() -> void:
	if split == null or leftPane == null:
		return
	# 刚建好还没排版时 size.x 是 0, 这时算出来的上限是负数,
	# 会把左列表压到下限, 把 220 的默认偏移毁掉. 窄到两边下限都摆不下就不动手,
	# 交给 HSplitContainer 自己夹, 等宽度回到可用范围再按上限让位.
	if split.size.x < MIN_LIST_WIDTH + MIN_FORM_WIDTH + SPLIT_HANDLE_WIDTH:
		return
	# 分栏偏移允许的上限
	var _limit := int(split.size.x) - int(MIN_FORM_WIDTH) - int(SPLIT_HANDLE_WIDTH)
	_limit = maxi(_limit, int(MIN_LIST_WIDTH))
	if int(split.split_offset) > _limit:
		split.split_offset = _limit


# 搭建顶部工具栏
func BuildHeader() -> VBoxContainer:
	# 顶部工具栏纵向容器
	var _header := VBoxContainer.new()
	_header.add_theme_constant_override("separation", 4)

	# 头部两行改成流式容器 -- 坞面板拖窄时按钮自己折行,
	# 不再像 HBox 那样把 8 个按钮的最小宽度累加成一条硬底线, 把右边的 "保存" 挤出可视区.
	var _row1 := HFlowContainer.new()
	_row1.add_theme_constant_override("h_separation", 6)
	_row1.add_theme_constant_override("v_separation", 4)
	# 当前表按钮: 点开弹出表选择框(框内带索引与固定高度列表)
	tableButton = Button.new()
	tableButton.custom_minimum_size = Vector2(MIN_TABLE_OPTION_WIDTH, 0)
	tableButton.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tableButton.tooltip_text = "选择要编辑的表；带 * 表示有未保存修改"
	tableButton.pressed.connect(OpenTablePicker)
	_row1.add_child(tableButton)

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

	# 第二行流式按钮容器
	var _row2 := HFlowContainer.new()
	_row2.add_theme_constant_override("h_separation", 6)
	_row2.add_theme_constant_override("v_separation", 4)
	addButton = Button.new()
	addButton.text = "新建"
	addButton.tooltip_text = "在所有数据末尾追加一条并选中"
	addButton.pressed.connect(OnAddPressed)
	_row2.add_child(addButton)
	insertButton = Button.new()
	# 配置插入按钮文字, 提示与点击事件
	insertButton.text = "插入"
	insertButton.tooltip_text = "在当前选中记录之前插入一条；未选中时插到最上方"
	insertButton.pressed.connect(OnInsertPressed)
	_row2.add_child(insertButton)
	duplicateButton = Button.new()
	duplicateButton.text = "复制"
	duplicateButton.pressed.connect(OnDuplicatePressed)
	_row2.add_child(duplicateButton)
	deleteButton = Button.new()
	# 配置删除按钮并绑定点击事件
	deleteButton.text = "删除"
	deleteButton.pressed.connect(OnDeletePressed)
	_row2.add_child(deleteButton)

	# 把后四个按钮推到右侧的弹簧占位控件
	var _spacer := Control.new()
	_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_row2.add_child(_spacer)

	validateButton = Button.new()
	validateButton.text = "校验"
	validateButton.tooltip_text = "检查 ID，类型，跨表引用和关键表约定；不写盘"
	validateButton.pressed.connect(OnValidatePressed)
	_row2.add_child(validateButton)
	reloadButton = Button.new()
	reloadButton.text = "重读"
	reloadButton.tooltip_text = "丢弃内存修改，从磁盘重读全部表"
	reloadButton.pressed.connect(OnReloadPressed)
	# 绑定重读按钮并配置保存按钮
	_row2.add_child(reloadButton)
	saveButton = Button.new()
	saveButton.text = "保存"
	saveButton.tooltip_text = "全量保存：把所有改过的表一起写盘；写前自动备份为 .bak"
	saveButton.pressed.connect(OnSavePressed)
	_row2.add_child(saveButton)
	saveCurrentButton = Button.new()
	saveCurrentButton.text = "保存当前"
	saveCurrentButton.tooltip_text = "只保存当前选中的这张表；其他表不动"
	# 绑定保存当前按钮并返回工具栏容器
	saveCurrentButton.pressed.connect(OnSaveCurrentPressed)
	_row2.add_child(saveCurrentButton)
	_header.add_child(_row2)
	return _header


# ==================== 装载与表切换 ====================

func LoadStore(preferredTable: String = "") -> void:
	# 记住切换前的表 id, 重读后优先回到原表
	var _previous := currentTableId
	# 读取全部配表数据
	var _result: Dictionary = store.LoadAll()
	# 字段类型定义的读取结果, 默认成功
	var _typeResult: Dictionary = {"ok": true, "error": ""}
	if typeStore != null:
		_typeResult = typeStore.LoadTypes()
	dirty.clear()
	newIds.clear()
	invalidControls.clear()
	RefreshItemsIndex()
	UpdateTableOptionSelection()
	# 期望切换到的表 id
	var _wanted := preferredTable
	if _wanted.is_empty():
		_wanted = _previous
	if _wanted.is_empty() or SCHEMA.GetTable(_wanted).is_empty():
		_wanted = "items"
		if SCHEMA.GetTable(_wanted).is_empty():
			_wanted = str(SCHEMA.TableIds()[0]) if not SCHEMA.TableIds().is_empty() else ""
	SelectTable(_wanted)
	UpdateSaveButton()
	# 加载失败的表数量
	var _errorCount: int = (store.loadErrors as Dictionary).size()
	if _errorCount > 0:
		SetStatus("加载完成，但有 %d 张表读取失败：%s" % [_errorCount, " / ".join(store.loadErrors.keys())], true)
	elif not bool(_typeResult.get("ok", false)):
		SetStatus("内容已加载，但字段类型定义读取失败：" + str(_typeResult.get("error", "")), true)
	else:
		SetStatus("已加载 %d 张表；字段类型在 fieldTypes.json。编辑只改内存，保存才写盘（先备份 .bak）。" % SCHEMA.AllTables().size(), false)


# 刷新物品表的 id 与名称索引
func RefreshItemsIndex() -> void:
	itemsIds.clear()
	itemsLabels.clear()
	# 物品表的索引数据
	var _index: Dictionary = store.RefIndex().get("items", {})
	# 遍历物品索引条目
	for _id in _index.keys():
		itemsIds.append(str(_id))
		itemsLabels[str(_id)] = str(_index[_id])


# 表选择框：弹出带索引输入与固定高度列表的选择框
func OpenTablePicker() -> void:
	if tablePicker == null:
		tablePicker = PopupPanel.new()
		var _box := VBoxContainer.new()
		_box.set_anchors_preset(Control.PRESET_FULL_RECT)
		_box.add_theme_constant_override("separation", 4)
		tablePickerIndex = LineEdit.new()
		tablePickerIndex.placeholder_text = "索引：表名 / 库名"
		tablePickerIndex.clear_button_enabled = true
		tablePickerIndex.tooltip_text = "按表名、表 id 或库名（分组名）筛选；清空恢复全部"
		tablePickerIndex.text_changed.connect(func(_text: String) -> void:
			RefreshTablePickerList())
		_box.add_child(tablePickerIndex)
		tablePickerList = ItemList.new()
		tablePickerList.custom_minimum_size = Vector2(300, 0)
		tablePickerList.size_flags_vertical = Control.SIZE_EXPAND_FILL
		tablePickerList.item_activated.connect(func(index: int) -> void:
			PickTableFromList(index))
		tablePickerList.item_selected.connect(func(index: int) -> void:
			PickTableFromList(index))
		_box.add_child(tablePickerList)
		tablePicker.add_child(_box)
		add_child(tablePicker)
	tablePickerIndex.text = ""
	RefreshTablePickerList()
	ShowTablePicker()
	tablePickerIndex.grab_focus()


# 把表选择框贴在表按钮正下方弹出：宽度跟按钮一致, 高度按窗口剩余空间给满
func ShowTablePicker() -> void:
	if tablePicker == null or tableButton == null:
		return
	# 表按钮相对视口的位置与尺寸
	var _buttonPos := tableButton.get_global_position()
	var _buttonSize := tableButton.size
	# 视口尺寸
	var _viewport := get_viewport_rect().size
	# 上边距（按钮下沿 + 4）
	var _top := _buttonPos.y + _buttonSize.y + 4.0
	# 高度：到视口底部留 16, 最少 320
	var _height := maxf(_viewport.y - _top - 16.0, 320.0)
	# 宽度跟按钮一致, 至少 260
	var _width := maxf(_buttonSize.x, 260.0)
	# 右边越界时往左收
	var _left := clampf(_buttonPos.x, 0.0, maxf(_viewport.x - _width - 8.0, 0.0))
	# 先按目标尺寸弹出, 再定位（popup 会按内容重算尺寸）
	tablePicker.popup(Rect2i(Vector2i(int(_left), int(_top)), Vector2i(int(_width), int(_height))))
	tablePicker.size = Vector2i(int(_width), int(_height))
	tablePicker.position = Vector2i(int(_left), int(_top))


# 按索引文字刷新表选择框列表
func RefreshTablePickerList() -> void:
	if tablePickerList == null:
		return
	# 小写关键字
	var _filter := tablePickerIndex.text.strip_edges().to_lower() if tablePickerIndex != null else ""
	tablePickerList.clear()
	tablePickerIds.clear()
	# 逐组列表面板
	for _groupName in SCHEMA.GROUPS:
		# 组名是否命中索引关键字（命中则整组都列出）
		var _groupHit := not _filter.is_empty() and str(_groupName).to_lower().contains(_filter)
		# 本组匹配项
		var _matched: Array = []
		for _table in SCHEMA.AllTables():
			if str(_table.get("group", "")) != _groupName:
				continue
			var _tableId := str(_table.get("id", ""))
			var _label := str(_table.get("label", _tableId))
			if not _filter.is_empty() and not _groupHit:
				if not _label.to_lower().contains(_filter) and not _tableId.to_lower().contains(_filter):
					continue
			_matched.append({"id": _tableId, "label": _label})
		if _matched.is_empty():
			continue
		# 分组标题项
		var _headerIndex := tablePickerList.add_item("── %s ──" % _groupName)
		tablePickerList.set_item_selectable(_headerIndex, false)
		tablePickerList.set_item_custom_fg_color(_headerIndex, COLOR_MUTED)
		tablePickerIds.append("")
		for _entry in _matched:
			var _tableId := str((_entry as Dictionary)["id"])
			var _label := str((_entry as Dictionary)["label"])
			if dirty.has(_tableId):
				_label += " *"
			tablePickerList.add_item(_label)
			tablePickerIds.append(_tableId)
	# 选中当前表
	var _current := tablePickerIds.find(currentTableId)
	if _current >= 0:
		tablePickerList.select(_current)
		tablePickerList.ensure_current_is_visible()


# 选择框里点一条表
func PickTableFromList(index: int) -> void:
	if index < 0 or index >= tablePickerIds.size():
		return
	var _tableId := str(tablePickerIds[index])
	if _tableId.is_empty() or _tableId == currentTableId:
		if tablePicker != null:
			tablePicker.hide()
		return
	if tablePicker != null:
		tablePicker.hide()
	SelectTable(_tableId)


# 把表按钮恢复为当前表（取消切表时用）
func RestoreTableOption() -> void:
	UpdateTableOptionSelection()


# 查找表 id 在列表里的下标（兼容旧调用）
func IndexOfTableOption(tableId: String) -> int:
	return tablePickerIds.find(tableId)


# 同步表按钮文字为当前表
func UpdateTableOptionSelection() -> void:
	if tableButton == null:
		return
	var _table := SCHEMA.GetTable(currentTableId)
	var _label := str(_table.get("label", currentTableId)) if not _table.is_empty() else "选择表"
	if dirty.has(currentTableId):
		_label += " *"
	tableButton.text = _label + "  ▾"


# 更新表按钮上的未保存标记
func UpdateTableOptionLabel(tableId: String) -> void:
	if tableButton == null or tableId != currentTableId:
		return
	UpdateTableOptionSelection()


# 切换当前编辑的表并刷新列表与表单
func SelectTable(tableId: String) -> void:
	# 目标表的 schema 定义
	var _table := SCHEMA.GetTable(tableId)
	if _table.is_empty():
		return
	if not CanLeaveForm():
		RestoreTableOption()
		return
	currentTableId = tableId
	currentRowId = ""
	# 切表时回到行为页签（数据主视图）
	ruleTab = "events"
	# 单例表只有一条记录, 左侧列表没得选, 直接收起来把宽度让给表单
	UpdateLeftPaneVisible()
	binding = true
	# 清空搜索框并刷新分类, 按钮与列表
	searchEdit.text = ""
	binding = false
	RefreshCategoryOptions()
	invalidControls.clear()
	UpdateTableOptionSelection()
	UpdateActionButtons()
	RefreshRowList(true)
	UpdateRowTitle()
	formScroll.scroll_vertical = 0
	# 刷新保存按钮状态
	UpdateSaveButton()




# 搜索框内容变化时刷新列表
func OnSearchChanged(_text: String) -> void:
	if binding:
		return
	RefreshRowList(false, false)


# 刷新物品表顶部的分类筛选项
func RefreshCategoryOptions() -> void:
	if categoryOption == null:
		return
	categoryOption.clear()
	categoryOption.add_item("全部")
	categoryOption.set_item_metadata(0, "")
	if currentTableId != "items":
		categoryOption.hide()
		return
	# 物品表的 schema 定义
	var _table := SCHEMA.GetTable("items")
	# 物品表的 category 字段定义
	var _field: Dictionary = SCHEMA.FieldMap(_table).get("category", {})
	# 遍历分类选项原始值
	for _raw in _field.get("options", []):
		categoryOption.add_item(SCHEMA.OptionLabel(_raw))
		categoryOption.set_item_metadata(categoryOption.item_count - 1, SCHEMA.OptionValue(_raw))
	categoryOption.select(0)
	categoryOption.show()


# 读取当前选中的分类筛选值
func SelectedCategory() -> String:
	if categoryOption == null or not categoryOption.visible or categoryOption.selected < 0:
		return ""
	return str(categoryOption.get_item_metadata(categoryOption.selected))


# 分类筛选变化时刷新列表
func OnCategoryOptionSelected(_index: int) -> void:
	if binding:
		return
	RefreshRowList(true, false)


# 按搜索和分类条件刷新左侧记录列表
func RefreshRowList(pickFirst: bool, rebuildForm: bool = true) -> void:
	if rowList == null:
		return
	rowList.clear()
	listIds.clear()
	# 当前表的 schema 定义
	var _table := SCHEMA.GetTable(currentTableId)
	# 当前表的配表数据
	var _data: Variant = store.GetData(currentTableId)
	if _table.is_empty():
		listInfo.text = "未选择表"
		return
	if _data == null:
		listInfo.text = "读取失败"
		# 当前表的读取错误文本
		var _errorText := str(store.loadErrors.get(currentTableId, "未知错误"))
		AddListItem("读取失败：" + _errorText)
		currentRowId = ""
		RebuildForm()
		UpdateActionButtons()
		return
	# 搜索框关键字, 统一转小写
	var _filter := searchEdit.text.strip_edges().to_lower() if searchEdit != null else ""
	# 当前选中的分类筛选值
	var _categoryFilter := SelectedCategory()
	# 当前表的存储类型
	var _kind := str(_table.get("kind", ""))
	if _kind == SCHEMA.KIND_DICT:
		# 遍历字典表的池名
		for _key in (_data as Dictionary).keys():
			# 当前掉落池名称
			var _pool := str(_key)
			# 当前掉落池的条目数据
			var _entries: Variant = (_data as Dictionary)[_key]
			# 当前掉落池的条目数量
			var _count := (_entries as Array).size() if _entries is Array else 0
			if not _filter.is_empty() and not _pool.to_lower().contains(_filter):
				continue
			listIds.append(_pool)
			AddListItem(DictRowLabel(_pool, _count))
	elif _kind == SCHEMA.KIND_SINGLE:
		# 单例表的行 id
		var _rowId := SCHEMA.RowId(_table, _data)
		if _rowId.is_empty():
			_rowId = str(_table.get("label", "单例"))
		listIds.append(_rowId)
		AddListItem(RowLabel(_table, _rowId, _data))
	else:
		# 遍历列表表的每一行
		for _row in (_data as Array):
			if not (_row is Dictionary):
				continue
			# 当前行的身份键
			var _rowId := SCHEMA.RowId(_table, _row)
			# 当前行的显示名称
			var _rowName := SCHEMA.RowName(_table, _row)
			if not _categoryFilter.is_empty() and str(_row.get("category", "")) != _categoryFilter:
				continue
			if not _filter.is_empty():
				# 搜索用的小写文本, 含 id 与名称
				var _haystack := (_rowId + " " + _rowName).to_lower()
				if not _haystack.contains(_filter):
					continue
			listIds.append(_rowId)
			AddListItem(RowLabel(_table, _rowId, _row))
	listInfo.text = "%d 条" % listIds.size()
	# 当前行在过滤后列表中的下标
	var _targetIndex := listIds.find(currentRowId)
	# 是否因过滤而自动改了选中行
	var _changed := false
	if _targetIndex < 0 and (pickFirst or currentRowId.is_empty()):
		if not listIds.is_empty():
			_targetIndex = 0
			_changed = true
	if _targetIndex >= 0:
		currentRowId = str(listIds[_targetIndex])
		rowList.select(_targetIndex)
		rowList.call_deferred("ensure_current_is_visible")
		# 按需要重建表单或只刷新标题
		if rebuildForm or _changed:
			RebuildForm()
		else:
			UpdateRowTitle()
	elif pickFirst:
		currentRowId = ""
		RebuildForm()
	else:
		rowList.deselect_all()
		# 更新标题并刷新操作按钮状态
		UpdateRowTitle()
	UpdateActionButtons()


# 生成左侧列表某行的显示文本
func RowLabel(table: Dictionary, rowId: String, row: Variant) -> String:
	if str(table.get("kind", "")) == SCHEMA.KIND_SINGLE:
		# 单例表的显示名称
		var _singleName := SCHEMA.RowName(table, row)
		return rowId if _singleName.is_empty() else "%s  ·  %s" % [rowId, _singleName]
	# 当前行名称
	var _name := SCHEMA.RowName(table, row)
	# 列表行标签里显示的 id
	var _displayId := rowId
	# 列表表的行号等于当前顺序; 左侧列表显示 "行号 / 名字", tag 在右侧表单里编辑.
	if SCHEMA.IdIsInt(table) and row is Dictionary:
		_displayId = str((row as Dictionary).get(str(table.get("idKey", "id")), rowId))
	if _name.is_empty() or _name == _displayId:
		return _displayId
	return "%s  ·  %s" % [_displayId, _name]


# 生成字典表池行的显示文本
func DictRowLabel(pool: String, count: int) -> String:
	return "%s  ·  %d 项" % [pool, count]


# 向记录列表追加一项并设置提示
func AddListItem(text: String) -> void:
	# 新列表项的下标
	var _index := rowList.add_item(text)
	rowList.set_item_tooltip(_index, text)


# 刷新当前选中行在左侧列表里的标题
func RetitleCurrentListEntry() -> void:
	if rowList == null or currentRowId.is_empty():
		return
	# 当前行在列表中的下标
	var _index := listIds.find(currentRowId)
	if _index < 0:
		return
	# 当前表的 schema 定义
	var _table := SCHEMA.GetTable(currentTableId)
	if str(_table.get("kind", "")) == SCHEMA.KIND_DICT:
		# 当前表的配表数据
		var _data: Variant = store.GetData(currentTableId)
		# 当前池的条目数据
		var _entries: Variant = (_data as Dictionary).get(currentRowId, []) if _data is Dictionary else []
		# 当前池的条目数量
		var _count := (_entries as Array).size() if _entries is Array else 0
		rowList.set_item_text(_index, DictRowLabel(currentRowId, _count))
		return
	# 当前行的数据
	var _row: Variant = CurrentRow()
	if _row is Dictionary:
		rowList.set_item_text(_index, RowLabel(_table, currentRowId, _row))


# 行 id 改名后同步左侧列表的标签与选中项
func RetitleAfterIdChange(oldId: String, newId: String) -> void:
	if oldId == newId:
		RetitleCurrentListEntry()
		return
	# 旧 id 在列表中的下标
	var _index := listIds.find(oldId)
	if _index < 0:
		return
	listIds[_index] = newId
	# 当前表的 schema 定义
	var _table := SCHEMA.GetTable(currentTableId)
	if str(_table.get("kind", "")) == SCHEMA.KIND_DICT:
		# 当前表的配表数据
		var _data: Variant = store.GetData(currentTableId)
		# 新池名下的条目数据
		var _entries: Variant = (_data as Dictionary).get(newId, []) if _data is Dictionary else []
		# 新池的条目数量
		var _count := (_entries as Array).size() if _entries is Array else 0
		rowList.set_item_text(_index, DictRowLabel(newId, _count))
	else:
		# 当前行的数据
		var _row: Variant = CurrentRow()
		if _row is Dictionary:
			rowList.set_item_text(_index, RowLabel(_table, newId, _row))
	rowList.select(_index)


# 左侧列表选中行变化时切换当前行
func OnRowSelected(index: int) -> void:
	if binding:
		return
	if index < 0 or index >= listIds.size():
		return
	# 选中项对应的行 id
	var _rowId := str(listIds[index])
	if _rowId == currentRowId:
		return
	if not CanLeaveForm():
		ReselectCurrentRow()
		return
	currentRowId = _rowId
	invalidControls.clear()
	RebuildForm()
	# 更新行标题与按钮状态
	UpdateRowTitle()
	UpdateActionButtons()


# 取消离开表单后恢复选中原来那一行
func ReselectCurrentRow() -> void:
	# 当前行在列表中的下标
	var _index := listIds.find(currentRowId)
	if _index >= 0:
		rowList.select(_index)


# 按行 id 选中记录, 必要时先清空搜索
func SelectRowById(rowId: String, rebuild: bool = true) -> bool:
	if not listIds.has(rowId):
		if searchEdit.text.strip_edges().is_empty():
			return false
		binding = true
		searchEdit.text = ""
		binding = false
		RefreshRowList(false)
		if not listIds.has(rowId):
			# 清空搜索后仍找不到则失败返回
			return false
	# 目标行在列表中的下标
	var _index := listIds.find(rowId)
	currentRowId = rowId
	rowList.select(_index)
	rowList.call_deferred("ensure_current_is_visible")
	if rebuild:
		invalidControls.clear()
		RebuildForm()
		UpdateRowTitle()
		UpdateActionButtons()
	# 重建完成后返回选中成功
	return true


# 刷新新建/插入/复制/删除按钮的可用状态
func UpdateActionButtons() -> void:
	# 当前表的 schema 定义
	var _table := SCHEMA.GetTable(currentTableId)
	# 当前表的存储类型
	var _kind := str(_table.get("kind", ""))
	# 当前是否有可操作的行数据
	var _hasRow := not currentRowId.is_empty() and store.GetData(currentTableId) != null
	addButton.disabled = _kind == SCHEMA.KIND_SINGLE or store.GetData(currentTableId) == null
	insertButton.disabled = _kind != SCHEMA.KIND_LIST or store.GetData(currentTableId) == null
	duplicateButton.disabled = _kind != SCHEMA.KIND_LIST or not _hasRow
	deleteButton.disabled = _kind == SCHEMA.KIND_SINGLE or not _hasRow


# 刷新右侧当前行标题
func UpdateRowTitle() -> void:
	if rowTitle == null:
		return
	# 当前表的 schema 定义
	var _table := SCHEMA.GetTable(currentTableId)
	if _table.is_empty():
		rowTitle.text = "未选择表"
		return
	if currentRowId.is_empty():
		rowTitle.text = "%s · 未选择记录" % str(_table.get("label", currentTableId))
		return
	# 当前表是否有未保存改动
	var _dirty := self.dirty.has(currentTableId)
	if typeStore != null and typeStore.dirty and typeStore.HasTable(currentTableId):
		_dirty = true
	rowTitle.text = "%s · %s%s" % [
		str(_table.get("label", currentTableId)),
		currentRowId,
		"  ·  未保存" if _dirty else "",
	]


# 标记指定表有未保存改动并刷新界面状态
func MarkDirty(tableId: String = "") -> void:
	# 要标记的表 id, 未传入则用当前表
	var _target := tableId if not tableId.is_empty() else currentTableId
	if _target.is_empty():
		return
	dirty[_target] = true
	UpdateTableOptionLabel(_target)
	UpdateSaveButton()
	UpdateRowTitle()
	InvalidateFindings()


# 刷新保存按钮的文字和可用状态
func UpdateSaveButton() -> void:
	if saveButton == null:
		return
	# 字段类型定义是否有未保存改动
	var _typesDirty := typeStore != null and typeStore.dirty
	# 待保存的未保存项总数
	var _count := dirty.size() + (1 if _typesDirty else 0)
	saveButton.text = "保存 (%d)" % _count if _count > 0 else "保存"
	saveButton.disabled = _count == 0
	saveButton.tooltip_text = "全量保存：把所有改过的表一起写盘；写前自动备份为 .bak"
	if saveCurrentButton != null:
		saveCurrentButton.disabled = not dirty.has(currentTableId)


# 清除指定表的未保存标记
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
	# 遍历并回收表单里的旧控件
	for _child in form.get_children():
		form.remove_child(_child)
		_child.queue_free()
	fieldControls.clear()
	jsonFields.clear()
	invalidControls.clear()
	# 固定底栏跟着表单一起重建
	if formFooter != null:
		for _child in formFooter.get_children():
			formFooter.remove_child(_child)
			_child.queue_free()
	# 当前表的 schema 定义
	var _table := SCHEMA.GetTable(currentTableId)
	if _table.is_empty():
		AddPlaceholder("选择一张表开始编辑")
		return
	if not store.loadErrors.is_empty() and store.loadErrors.has(currentTableId):
		AddPlaceholder("读取失败：" + str(store.loadErrors[currentTableId]))
		return
	if str(_table.get("kind", "")) == SCHEMA.KIND_DICT:
		BuildLootForm(_table)
		# 字典表交由掉落池表单处理并返回
		return
	# 规则表(关系)走值轴专用表单: 轴列表 + 事件矩阵, 全部控件操作
	if str(_table.get("editor", "")) == "axis":
		BuildAxisRuleForm(_table)
		return
	# 知识库规则: 知识类别 / 条目 / 每个 NPC 掌握
	if str(_table.get("editor", "")) == "knowledge":
		BuildKnowledgeRuleForm(_table)
		return
	# 性格库规则: 性格维度 / 每个 NPC 的维度分
	if str(_table.get("editor", "")) == "personality":
		BuildPersonalityRuleForm(_table)
		return
	# 当前选中的行数据
	var _row = CurrentRow()
	if not (_row is Dictionary):
		AddPlaceholder("选择左侧一条记录")
		return
	# 当前行数据, 已确认是字典
	var _rowData: Dictionary = _row
	# 遍历 schema 定义的字段分组
	for _group in _table.get("groups", []):
		if not (_group is Dictionary):
			continue
		# 当前分组里可见的字段列表
		var _visibleFields: Array = []
		# 遍历分组里的每个字段
		for _field in _group.get("fields", []):
			if not (_field is Dictionary):
				continue
			if bool(_field.get("legacy", false)) or bool(_field.get("hidden", false)):
				continue
			if not FieldVisible(_field, _rowData):
				continue
			_visibleFields.append(_field)
		# 空分组跳过, 否则添加分组标题
		if _visibleFields.is_empty():
			continue
		AddSection(str(_group.get("title", "")))
		# 遍历可见字段并逐个构建编辑控件
		for _field in _visibleFields:
			BuildField(_table, _rowData, _field)
			if str(_field.get("key", "")) == str(_table.get("idKey", "id")) 					and str(_table.get("kind", "")) == SCHEMA.KIND_LIST 					and not SCHEMA.HasExplicitField(_table, "tag"):
				BuildTagField(_rowData)
	BuildExtraFields(_table, _rowData)
	if IsShapeTable(currentTableId):
		BuildInteractSection(currentTableId, _rowData)
	UpdateRowTitle()


# 判断字段在当前行下是否显示
func FieldVisible(field: Dictionary, row: Dictionary) -> bool:
	# 字段的显示条件规则
	var _condition: Variant = field.get("visibleIf", null)
	# 支持单条规则或规则数组 (数组为全部满足才显示).
	if _condition is Array:
		# 数组条件里的每条规则
		for _rawRule in (_condition as Array):
			if _rawRule is Dictionary and not RulePasses(_rawRule, row):
				return false
		return true
	if _condition is Dictionary:
		return RulePasses(_condition, row)
	return true


# 判断单条显示条件规则是否满足
func RulePasses(rule: Dictionary, row: Dictionary) -> bool:
	# 规则指定字段的当前值
	var _value := str(row.get(str(rule.get("key", "")), "")).strip_edges()
	if bool(rule.get("notEmpty", false)) and _value.is_empty():
		return false
	if rule.has("in"):
		# 规则允许的取值列表
		var _allowed: Array = rule.get("in", [])
		# 遍历允许的取值
		for _candidate in _allowed:
			if str(_candidate) == _value:
				return true
		return false
	return true


## 场景表才挂交互画布 -- 建筑/副本/资源/场景物体的行决定世界里的立绘和入口点/占格/通道.
## 场景物体 (山脉/山丘/石堆/单石) 没有入口点, 画布上只用障碍与通道两把刷子.
func IsShapeTable(tableId: String) -> bool:
	return tableId == "buildings" or tableId == "caves" or tableId == "resources" or tableId == "sceneObjects"


# 为场景表构建交互画布与立绘尺寸设置区
func BuildInteractSection(tableId: String, row: Dictionary) -> void:
	# 当前行对应的世界对象键
	var _key := SHAPETABLES.WorldKeyForRow(tableId, row)
	if _key.is_empty():
		return
	AddSection("交互设定")
	# 交互操作说明文字
	var _note := Label.new()
	_note.text = "触发方式在上面的「交互」字段里改。交互点：按住画布上的黄点/橙点直接拖动对焦；Alt + 左键拖拽：实时调整半径大小（贴哪个点就调哪个圈，否则按当前刷子）。左键刷，右键擦：可交互半径 / 交互半径（点格子按画面距离设半径，1 格 = 44 像素，右键归零），障碍，通道，门（点一格设寻路落点：玩家点这栋建筑时走到这一格再触发），清空本格。交互点按立绘 UV 保存，改立绘尺寸时点跟着图走。交互点和通道可以重叠，两类都会顶掉同格障碍。"
	_note.add_theme_font_size_override("font_size", 11)
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	form.add_child(_note)

	# 交互形状画布实例
	var _canvas = SHAPECANVASSCRIPT.new()
	_canvas.custom_minimum_size = Vector2(0, 300)
	_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# 当前行的立绘路径
	var _sprite := str(row.get("sprite", ""))
	if _sprite.is_empty():
		_sprite = SHAPETABLES.DefaultArt(_key)
	_canvas.SetEntry(SHAPETABLES.CanvasEntry(_key), LoadPreviewTexture("image", _sprite))
	# 编辑器热重载有时只换了页面脚本, 画布脚本还是缓存里的旧版 -- 新接口先探测再用,
	# 缺了就退回旧行为, 否则这里一报错, 整段交互区 (含立绘尺寸的锁比例) 都建不起来.
	var _canvasNewApi: bool = _canvas.has_method("AutoArtSize")
	# 把立绘偏移同步给画布的回调
	var _canvasOffset := func(value: Vector2) -> void:
		if not _canvas.has_method("SetArtOffset"):
			return
		# 走 call() 而不是直接调 -- 旧版画布的 set art offset 收的是 float, 直接调会编译不过.
		if _canvasNewApi:
			_canvas.call("SetArtOffset", value)
		else:
			_canvas.call("SetArtOffset", value.y)
	# 读取画布自动算出的立绘显示尺寸
	var _canvasAutoSize := func() -> Vector2:
		if not _canvasNewApi:
			return _canvas.ArtDisplaySize()
		return _canvas.call("AutoArtSize")
	# 这一行手填的立绘偏移 X/Y -- 只影响这一张图, 别的行不填就是 0.
	_canvasOffset.call(Vector2(float(row.get("artOffsetX", 0.0)),
		float(row.get("artOffsetY", 0.0))))
	# 先把这一行存过的立绘尺寸套上, 再读交互形状 -- 老数据只有格坐标时,
	# 要按真实显示尺寸反推 UV, 否则会按默认 200 高度算出一个偏掉的点.
	var _rowWidth := float(row.get("artWidth", 0.0))
	# 当前行保存的立绘高度
	var _rowHeight := float(row.get("artHeight", 0.0))
	# 缓存里的立绘显示尺寸
	var _cachedSize: Variant = artSizeCache.get(_key)
	# 当前立绘显示尺寸
	var _artSize: Vector2 = _canvas.ArtDisplaySize()
	if _rowWidth > 0.0 and _rowHeight > 0.0:
		_artSize = Vector2(_rowWidth, _rowHeight)
		_canvas.SetArtOverride(_artSize)
	elif _cachedSize is Vector2:
		_artSize = _cachedSize
		_canvas.SetArtOverride(_artSize)
	# 当前行保存的交互形状数据
	var _rawShape: Variant = row.get("interact", {})
	_canvas.SetShape(_rawShape if _rawShape is Dictionary else {})
	_canvas.SetTrigger(str(row.get("trigger", SHAPETABLES.TRIGGER_DEFAULT)))
	_canvas.SetRanges(
		float(row.get("interactRange", SHAPETABLES.INTERACT_RANGE_DEFAULT)),
		float(row.get("clickRange", SHAPETABLES.CLICK_RANGE_DEFAULT)))

	# 立绘尺寸 -- 写回表里的 art width / art height, 运行时按同一尺寸画;
	# 占地, 交互圈和编辑器预览都跟这份尺寸走. 0 或空按默认高度/宽度上限自动算.
	# 用流式容器 -- 面板窄时自动折行, 不会把表单最小宽度顶大.
	var _artRow := HFlowContainer.new()
	_artRow.add_theme_constant_override("h_separation", 4)
	_artRow.add_theme_constant_override("v_separation", 4)
	_artRow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# 立绘尺寸设置行的标题文字
	var _artLabel := Label.new()
	_artLabel.text = "立绘尺寸（保存后游戏生效）"
	_artLabel.add_theme_font_size_override("font_size", 11)
	_artRow.add_child(_artLabel)
	# 立绘宽度输入框
	var _xSpin := SpinBox.new()
	_xSpin.min_value = 8.0
	_xSpin.max_value = 2000.0
	_xSpin.step = 0.1
	_xSpin.suffix = " X"
	_xSpin.custom_minimum_size = Vector2(82, 0)
	_artRow.add_child(_xSpin)
	# 立绘高度输入框
	var _ySpin := SpinBox.new()
	_ySpin.min_value = 8.0
	_ySpin.max_value = 2000.0
	_ySpin.step = 0.1
	_ySpin.suffix = " Y"
	_ySpin.custom_minimum_size = Vector2(82, 0)
	_artRow.add_child(_ySpin)
	# 锁定立绘宽高比例的勾选框
	var _ratioLock := CheckBox.new()
	_ratioLock.text = "锁比例"
	_ratioLock.tooltip_text = "打开后改 X，Y 按当前比例跟随；改 Y 同理"
	_ratioLock.button_pressed = true
	_artRow.add_child(_ratioLock)
	# 恢复自动立绘尺寸的按钮
	var _artReset := Button.new()
	_artReset.text = "自动"
	_artReset.tooltip_text = "恢复按立绘原始尺寸自动适配"
	_artRow.add_child(_artReset)
	# 一眼分清 "自动算出来的默认值" 和 "你设过, 存过盘的值" --
	# 两个框里的数字长得一样, 只有这里会变.
	var _sizeState := Label.new()
	_sizeState.add_theme_font_size_override("font_size", 11)
	_artRow.add_child(_sizeState)
	# 刷新立绘尺寸状态文字的闭包
	var _markSizeState := func(overridden: bool) -> void:
		_sizeState.text = "已设" if overridden else "默认"
		_sizeState.add_theme_color_override("font_color",
			Color(0.62, 0.86, 0.62, 1.0) if overridden else COLOR_MUTED)
	# 存了值但和自动值一样 (差不到 1 像素), 等于没改 -- 也按 "默认" 显示, 免得以为生效了.
	var _sizeIsCustom := func(a: Vector2, b: Vector2) -> bool:
		return absf(a.x - b.x) > 1.0 or absf(a.y - b.y) > 1.0
	_markSizeState.call(_rowWidth > 0.0 and _rowHeight > 0.0
		and _sizeIsCustom.call(Vector2(_rowWidth, _rowHeight), _canvasAutoSize.call()))
	form.add_child(_artRow)

	_xSpin.set_value_no_signal(_artSize.x)
	_ySpin.set_value_no_signal(_artSize.y)
	# 当前宽高比, 用于锁比例联动
	var _aspect: Array = [_artSize.y / maxf(1.0, _artSize.x)]

	# 应用立绘尺寸修改的闭包
	var _applyArtSize := func() -> void:
		# 新的立绘目标尺寸
		var _target := Vector2(float(_xSpin.value), float(_ySpin.value))
		artSizeCache[_key] = _target
		row["artWidth"] = snappedf(_target.x, 0.1)
		row["artHeight"] = snappedf(_target.y, 0.1)
		MarkDirty(tableId)
		_canvas.SetArtOverride(_target)
		_markSizeState.call(_sizeIsCustom.call(_target, _canvasAutoSize.call()))
	_xSpin.value_changed.connect(func(value: float) -> void:
		if _ratioLock.button_pressed:
			# 宽度变化时按锁比例联动高度, 否则刷新宽高比
			_ySpin.set_value_no_signal(maxf(8.0, value * float(_aspect[0])))
		else:
			_aspect[0] = float(_ySpin.value) / maxf(1.0, float(_xSpin.value))
		_applyArtSize.call())
	_ySpin.value_changed.connect(func(value: float) -> void:
		if _ratioLock.button_pressed:
			_xSpin.set_value_no_signal(maxf(8.0, value / maxf(0.0001, float(_aspect[0]))))
		else:
			_aspect[0] = float(_ySpin.value) / maxf(1.0, float(_xSpin.value))
		# 高度变化后应用尺寸, 下面绑定自动重置按钮
		_applyArtSize.call())
	_artReset.pressed.connect(func() -> void:
		artSizeCache.erase(_key)
		row.erase("artWidth")
		row.erase("artHeight")
		MarkDirty(tableId)
		_canvas.SetArtOverride(Vector2.ZERO)
		# 自动计算出的立绘尺寸
		var _auto: Vector2 = _canvas.ArtDisplaySize()
		_xSpin.set_value_no_signal(_auto.x)
		_ySpin.set_value_no_signal(_auto.y)
		_aspect[0] = _auto.y / maxf(1.0, _auto.x)
		_markSizeState.call(false))

	# 画布下方状态说明文字
	var _status := Label.new()
	_status.add_theme_font_size_override("font_size", 11)
	# 必须换行 -- 否则长文案会把整个表单的最小宽度撑大, 把面板右侧顶出可视区.
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# 刷新交互状态说明的闭包
	var _refresh := func() -> void:
		# 当前可交互点坐标
		var _outerPoint: Variant = _canvas.CurrentPoint()
		# 当前交互点坐标
		var _innerPoint: Variant = _canvas.CurrentClickPoint()
		# 可交互点的显示文字
		var _outerText := "未设"
		if _outerPoint is Vector2:
			_outerText = "(%.2f, %.2f)" % [_outerPoint.x, _outerPoint.y]
		# 交互点的显示文字
		var _innerText := "与可交互点重合（拖橙点可分开）"
		if _innerPoint is Vector2 and not SHAPETABLES.PointsEqual(_outerPoint, _innerPoint):
			_innerText = "(%.2f, %.2f)" % [_innerPoint.x, _innerPoint.y]
		# 当前交互形状数据
		var _shape: Dictionary = _canvas.GetShape()
		# 障碍格数的显示文字
		var _blockedText := "障碍 自动"
		if SHAPETABLES.HasBlocked(_shape):
			_blockedText = "障碍 %d 格（手动）" % int(_canvas.BlockCount())
		_status.text = "可交互点 %s · %.1f 格 | 交互点 %s · %.1f 格 | 触发 %s | %s | 通道 %d 格" % [
			_outerText, _canvas.InteractRange(),
			_innerText, _canvas.ClickRange(),
			TriggerLabel(_canvas.Trigger()),
			_blockedText, int(_canvas.PassageCount())]
	# 把画布形状写回行数据并刷新的闭包
	var _apply := func() -> void:
		# 当前交互形状数据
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
		# 同步上面的数字框, 避免切走时旧值把画布刚设的半径覆盖回去.
		var _spin: Variant = fieldControls.get(kind)
		if _spin is SpinBox:
			(_spin as SpinBox).set_value_no_signal(value)
		# 只改半径也要把点数据重写一遍 -- 老行没有 point uv, 不重写就永远不会补上.
		_apply.call()
	)

	# 交互画布模式按钮容器
	var _buttons := HFlowContainer.new()
	_buttons.add_theme_constant_override("h_separation", 4)
	_buttons.add_theme_constant_override("v_separation", 4)
	_buttons.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	form.add_child(_buttons)
	# 画布模式按钮互斥组
	var _group := ButtonGroup.new()
	# 没有单独的 "交互点" 模式 -- 交互点靠直接拖动黄点定位, 半径刷子负责落点与调半径.
	_canvas.SetMode(3)
	# 可交互半径模式按钮
	var _outerButton := ShapeModeButton("可交互半径", _group, true)
	_outerButton.tooltip_text = "点格子：半径 = 该格到交互点在画面上的距离（1 格 = 44 像素）；还没有交互点时这一下先落点；右键归零"
	_outerButton.pressed.connect(func() -> void: _canvas.SetMode(3))
	_buttons.add_child(_outerButton)
	# 交互半径模式按钮
	var _innerButton := ShapeModeButton("交互半径", _group, false)
	_innerButton.tooltip_text = "点格子：半径 = 该格到交互点在画面上的距离（1 格 = 44 像素）；右键归零"
	_innerButton.pressed.connect(func() -> void: _canvas.SetMode(4))
	_buttons.add_child(_innerButton)
	# 障碍模式按钮
	var _blockButton := ShapeModeButton("障碍", _group, false)
	_blockButton.pressed.connect(func() -> void: _canvas.SetMode(1))
	_buttons.add_child(_blockButton)
	# 一键按立绘刷满 -- 手画障碍是 "完全替代" 自动占地, 少画一格人就走进山体里.
	# 这个按钮把立绘真正盖住的格一次刷上 (与没画时的自动采样同一套), 再手动加减.
	var _fillButton := Button.new()
	_fillButton.text = "按立绘刷满红格"
	_fillButton.tooltip_text = "把立绘真正盖住的格子一次刷成不可走；与没画红格时的自动占地同一套采样，刷完可右键逐格擦"
	_fillButton.pressed.connect(func() -> void:
		# 本次按立绘刷入的障碍格数
		var _added: int = _canvas.FillBlockedFromArt()
		_apply.call()
		_status.text = "按立绘刷入 %d 格（现在手动障碍 %d 格）" % [_added, int(_canvas.BlockCount())])
	_buttons.add_child(_fillButton)
	# 门模式按钮
	var _doorButton := ShapeModeButton("门", _group, false)
	_doorButton.tooltip_text = "点一格：设为「门」= 寻路落点 + 黄圈圆心。黄圈（click_range）画在门上 = 触发区：进入门上的黄圈后，点击/按键才真正触发；白圈（interact_range）只负责显示“...”图标，与触发无关。最准是点门洞/红格缺口那一格；点在门板上也行，运行时会垂到门前地面再取最近可走格。右键清除"
	_doorButton.pressed.connect(func() -> void: _canvas.SetMode(6))
	_buttons.add_child(_doorButton)
	# 通道模式按钮
	var _passageButton := ShapeModeButton("通道", _group, false)
	_passageButton.pressed.connect(func() -> void: _canvas.SetMode(2))
	_buttons.add_child(_passageButton)
	# 清空本格模式按钮
	var _clearCellButton := ShapeModeButton("清空本格", _group, false)
	_clearCellButton.tooltip_text = "点格子清掉该格的交互点/障碍/通道，可按住左键连拖连清；其他格不动"
	_clearCellButton.pressed.connect(func() -> void: _canvas.SetMode(5))
	_buttons.add_child(_clearCellButton)
	# 清空本物件按钮
	var _clearButton := Button.new()
	_clearButton.text = "清空本物件"
	_clearButton.tooltip_text = "清掉这个物件的全部交互点/障碍/通道"
	_clearButton.pressed.connect(func() -> void: _canvas.ClearCurrent())
	_buttons.add_child(_clearButton)

	# 立绘偏移 -- 一行 X / Y, 只影响这一行, 改完立刻重画.
	var _offsetRow := HFlowContainer.new()
	_offsetRow.add_theme_constant_override("h_separation", 4)
	_offsetRow.add_theme_constant_override("v_separation", 4)
	_offsetRow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# 立绘偏移标题文字
	var _offsetTitle := Label.new()
	_offsetTitle.text = "立绘偏移"
	_offsetTitle.add_theme_font_size_override("font_size", 11)
	_offsetTitle.add_theme_color_override("font_color", COLOR_MUTED)
	_offsetRow.add_child(_offsetTitle)
	# 遍历 X 和 Y 两个偏移轴
	for _axis in [["X", "artOffsetX", "右"], ["Y", "artOffsetY", "下"]]:
		# 当前偏移轴标签
		var _tag := Label.new()
		_tag.text = str(_axis[0])
		_tag.custom_minimum_size = Vector2(12, 0)
		_tag.add_theme_font_size_override("font_size", 11)
		_offsetRow.add_child(_tag)
		# 当前偏移轴对应的字段名
		var _keyName := str(_axis[1])
		# 当前偏移轴输入框
		var _spin := SpinBox.new()
		_spin.min_value = -400.0
		_spin.max_value = 400.0
		_spin.step = 1.0
		_spin.custom_minimum_size = Vector2(84, 0)
		_spin.tooltip_text = "整张立绘往%s挪多少像素；0 = 默认位置（可见底边压格心，水平居中）" % str(_axis[2])
		_spin.set_value_no_signal(float(row.get(_keyName, 0.0)))
		_spin.value_changed.connect(func(value: float) -> void:
			row[_keyName] = snappedf(value, 0.1)
			# 立绘偏移改动后标记脏并同步画布
			MarkDirty(tableId)
			_canvasOffset.call(Vector2(float(row.get("artOffsetX", 0.0)),
				float(row.get("artOffsetY", 0.0)))))
		_offsetRow.add_child(_spin)
	form.add_child(_offsetRow)


# 生成交互区小号说明标签
func InteractLabel(text: String) -> Label:
	# 说明标签实例
	var _label := Label.new()
	_label.text = text
	_label.add_theme_font_size_override("font_size", 11)
	return _label


# 生成交互区数值输入框
func InteractSpin(parent: HBoxContainer, labelText: String, value: float) -> SpinBox:
	parent.add_child(InteractLabel(labelText))
	# 数值输入框实例
	var _spin := SpinBox.new()
	_spin.min_value = 0.0
	_spin.max_value = 12.0
	_spin.step = 1.0
	_spin.value = value
	_spin.suffix = " 格"
	_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(_spin)
	return _spin


# 让下拉框选中指定的触发方式
func SelectTrigger(option: OptionButton, Trigger: String) -> void:
	# 遍历下拉框选项
	for _index in range(option.item_count):
		if str(option.get_item_metadata(_index)) == Trigger:
			option.select(_index)
			return
	option.select(2)


# 把触发方式键转成中文标签
func TriggerLabel(Trigger: String) -> String:
	match Trigger:
		"enter":
			return "进入"
		"key":
			return "按键"
		_:
			return "鼠标点击"


# 生成画布模式切换按钮
func ShapeModeButton(text: String, group: ButtonGroup, pressed: bool) -> Button:
	# 模式按钮实例
	var _button := Button.new()
	_button.text = text
	_button.toggle_mode = true
	_button.button_group = group
	_button.button_pressed = pressed
	_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	return _button


# 在表单里添加占位提示文字
func AddPlaceholder(text: String) -> void:
	# 占位提示标签
	var _label := Label.new()
	_label.text = text
	_label.add_theme_color_override("font_color", COLOR_MUTED)
	# 长说明自动换行, 否则最小宽度会把整个表单撑宽, 右侧控件被挤出可视区
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	form.add_child(_label)


# 在表单里添加分组标题和分隔线
func AddSection(title: String) -> void:
	if title.is_empty():
		return
	# 分组标题标签
	var _label := Label.new()
	_label.text = title
	_label.add_theme_font_size_override("font_size", 14)
	_label.add_theme_color_override("font_color", COLOR_MUTED)
	form.add_child(_label)
	# 标题下方分隔线
	var _line := HSeparator.new()
	form.add_child(_line)


# 按字段定义构建单个表单编辑控件
func BuildField(table: Dictionary, row: Dictionary, field: Dictionary) -> void:
	# 字段键名
	var _key := str(field.get("key", ""))
	# 字段类型
	var _type := str(field.get("type", ""))
	match _type:
		"id":
			BuildIdField(table, row, field)
		"string":
			BuildLineField(row, field)
		"text":
			BuildTextField(row, field)
		"int", "float":
			# 数值, 布尔, 枚举与 AI 模板等字段控件分支
			BuildNumberField(row, field, _type)
		"bool":
			BuildBoolField(row, field)
		"enum":
			BuildEnumField(row, field)
		"aiGraph":
			BuildAiGraphField(row, field)
		"ref":
			BuildRefField(row, field)
		# 引用列表, 等级映射与各类列表字段控件分支
		"refList":
			BuildRefListField(row, field)
		"refLevelMap":
			BuildRefLevelMapField(row, field)
		"stringList":
			BuildStringListField(row, field)
		"intList":
			BuildIntListField(row, field)
		"numMap":
			# 数字映射, 采集产出, 合成材料与结构化字段分支
			BuildNumMapField(row, field)
		"gatherOutputs":
			BuildGatherOutputsField(row, field)
		"craftComponents":
			BuildCraftComponentsField(row, field)
		"struct":
			BuildStructField(row, field)
		"structList":
			BuildStructListField(row, field)
		# 天赋网格与任务目标, 条件, 奖励字段分支
		"talentGrid":
			BuildTalentGridField(row, field)
		"questObjectives":
			BuildQuestEntriesField(row, field, QUESTENTRIESEDITOR.MODE_OBJECTIVES)
		"questConditions":
			BuildQuestEntriesField(row, field, QUESTENTRIESEDITOR.MODE_CONDITIONS)
		"questRewards":
			BuildQuestEntriesField(row, field, QUESTENTRIESEDITOR.MODE_REWARDS)
		"json":
			# JSON, 角色选择, 数量范围与图片字段分支
			BuildJsonField(row, field)
		"heroPick":
			BuildHeroPickField(row, field)
		"heroPickList":
			BuildHeroPickListField(row, field)
		"intRange":
			BuildIntRangeField(row, field)
		"icon", "image":
			BuildImageField(row, field)
		# 颜色字段与默认单行文本兜底分支
		"color":
			BuildColorField(row, field)
		_:
			BuildLineField(row, field)


# 构建身份 id 字段的编辑控件
func BuildIdField(table: Dictionary, row: Dictionary, field: Dictionary) -> void:
	# 字段键名
	var _key := str(field.get("key", ""))
	# 当前行是否为本次新建
	var _isNew := IsNew(currentTableId, currentRowId)
	# id 是否为整数行号
	var _intId := SCHEMA.IdIsInt(table)
	# 字段外层容器
	var _box := VBoxContainer.new()
	# id 输入框
	var _edit := LineEdit.new()
	_edit.text = str(row.get(_key, ""))
	_edit.editable = _isNew and not _intId and not bool(field.get("readonly", false))
	_edit.tooltip_text = "int 行号：按列表顺序自动排 1..N，删行后自动顺移，不可改" if _intId else ("新建时可改；保存后 ID 作为引用键只读" if not _isNew else "新 ID，保存后锁定")
	_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# 字段错误提示标签
	var _error := MakeErrorLabel()
	_edit.text_changed.connect(func(text: String) -> void:
		if binding or not _isNew or _intId:
			return
		ApplyNewId(table, row, _key, text, _error)
	)
	_edit.focus_exited.connect(func() -> void:
		if not _isNew or _intId:
			return
		# 当前行里已经应用的 id
		var _applied := str(row.get(_key, ""))
		if _edit.text.strip_edges() != _applied:
			binding = true
			_edit.text = _applied
			binding = false
			ClearInvalid("f:" + _key, _error)
	)
	_box.add_child(_edit)
	_box.add_child(_error)
	# 注册 id 输入控件并加入表单
	fieldControls[_key] = _edit
	AddFormRow(field, _box)


# 为列表表补充 tag 输入控件
func BuildTagField(row: Dictionary) -> void:
	# tag 输入框
	var _edit := LineEdit.new()
	_edit.text = str(row.get("tag", ""))
	_edit.placeholder_text = "留空：按名称识别，不写入标识"
	_edit.tooltip_text = "查找索引；留空保存时不写标识，运行时按显示名称识别"
	_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_edit.text_changed.connect(func(text: String) -> void:
		if binding:
			return
		SetFieldValue(row, "tag", text)
	# 绑定 tag 输入事件并注册控件
	)
	fieldControls["tag"] = _edit
	# tag 字段的展示定义
	var _field := SCHEMA.TagField()
	_field["hint"] = "查找索引；留空保存时不写标识，运行时按显示名称识别"
	AddFormRow(_field, _edit)


# 校验并应用本次新建行修改后的 id
func ApplyNewId(table: Dictionary, row: Dictionary, key: String, text: String, error: Label) -> void:
	if SCHEMA.IdIsInt(table):
		return
	# 去掉首尾空白的新 id
	var _newId := text.strip_edges()
	# 当前表 id
	var _tableId := currentTableId
	# 修改前的旧 id
	var _oldId := currentRowId
	if _newId.is_empty():
		MarkInvalid("f:" + key, "编号不能为空", fieldControls.get(key), error)
		return
	# 当前表已有的全部 id
	var _ids: Array = store.ExistingIds(_tableId)
	if _newId != _oldId and _ids.has(_newId):
		MarkInvalid("f:" + key, "编号已存在", fieldControls.get(key), error)
		return
	if _newId == _oldId:
		ClearInvalid("f:" + key, error)
		return
	# 当前表的配置数据
	var _data: Variant = store.GetData(_tableId)
	if str(table.get("kind", "")) == SCHEMA.KIND_DICT:
		# 字典表的数据字典
		var _dict: Dictionary = _data
		if not _dict.has(_oldId):
			return
		# 旧池名对应的池数据
		var _value: Variant = _dict[_oldId]
		# 重建后的数据字典
		var _rebuilt: Dictionary = {}
		# 遍历字典的既有键
		for _existingKey in _dict.keys():
			if str(_existingKey) == _oldId:
				_rebuilt[_newId] = _value
			else:
				_rebuilt[str(_existingKey)] = _dict[_existingKey]
		_dict.clear()
		# 按重建后的顺序回填字典
		for _existingKey in _rebuilt.keys():
			_dict[_existingKey] = _rebuilt[_existingKey]
	else:
		row[key] = _newId
	if newIds.has(_tableId) and (newIds[_tableId] as Dictionary).has(_oldId):
		(newIds[_tableId] as Dictionary).erase(_oldId)
		(newIds[_tableId] as Dictionary)[_newId] = true
	currentRowId = _newId
	ClearInvalid("f:" + key, error)
	# 改名后标记脏, 刷新列表项与标题
	MarkDirty(_tableId)
	RetitleAfterIdChange(_oldId, _newId)
	UpdateRowTitle()


# 构建普通单行文本字段控件
func BuildLineField(row: Dictionary, field: Dictionary) -> void:
	# 字段键名
	var _key := str(field.get("key", ""))
	# 单行输入框
	var _edit := LineEdit.new()
	# 字段初始值
	var _initial: Variant = row.get(_key, "")
	if str(_initial).strip_edges().is_empty() and field.has("fallbackKey"):
		_initial = row.get(str(field.get("fallbackKey", "")), "")
	_edit.text = str(_initial)
	_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_edit.text_changed.connect(func(text: String) -> void:
		if not binding:
			SetFieldValue(row, _key, text)
	)
	# 注册单行文本控件并加入表单
	fieldControls[_key] = _edit
	AddFormRow(field, _edit)


## 颜色字段 -- 点击色板打开取色器, 存 6 位十六进制 RGB (不带井号), 与旧数据兼容.
func BuildColorField(row: Dictionary, field: Dictionary) -> void:
	# 字段键名
	var _key := str(field.get("key", ""))
	# 当前颜色的规范十六进制值
	var _hex := ColorHex(row.get(_key, field.get("default", "")))
	# 颜色控件外层容器
	var _box := HBoxContainer.new()
	_box.add_theme_constant_override("separation", 8)
	# 颜色选择按钮
	var _picker := ColorPickerButton.new()
	_picker.edit_alpha = false
	_picker.custom_minimum_size = Vector2(72, 26)
	_picker.color = Color.html(_hex) if not _hex.is_empty() else Color.WHITE
	_picker.tooltip_text = "点击打开色板选择颜色"
	# 当前颜色值的文字标签
	var _hexLabel := Label.new()
	_hexLabel.text = ("#" + _hex) if not _hex.is_empty() else "未设置"
	_hexLabel.add_theme_color_override("font_color", COLOR_MUTED)
	_hexLabel.tooltip_text = "保存值：6 位十六进制 RGB（不带 #）"
	_box.add_child(_picker)
	_box.add_child(_hexLabel)
	_picker.color_changed.connect(func(color: Color) -> void:
		if binding:
			return
		# 选中的新颜色十六进制文本
		var _text := color.to_html(false)
		_hexLabel.text = "#" + _text
		SetFieldValue(row, _key, _text)
	)
	fieldControls[_key] = _picker
	AddFormRow(field, _box)


## 把数据里的颜色值规范成 6 位小写十六进制; 3 位缩写自动展开, 非法值给空串.
static func ColorHex(raw: Variant) -> String:
	# 去掉井号并转小写后的颜色文本
	var _text := str(raw).strip_edges().trim_prefix("#").to_lower()
	if _text.length() == 3:
		_text = "%s%s%s%s%s%s" % [_text[0], _text[0], _text[1], _text[1], _text[2], _text[2]]
	if _text.length() != 6:
		return ""
	# 校验六个十六进制字符
	for _i in range(6):
		if not "0123456789abcdef".contains(_text[_i]):
			return ""
	return _text


# 构建多行文本字段控件
func BuildTextField(row: Dictionary, field: Dictionary) -> void:
	# 字段键名
	var _key := str(field.get("key", ""))
	# 多行文本框
	var _edit := TextEdit.new()
	_edit.text = str(row.get(_key, ""))
	_edit.custom_minimum_size = Vector2(0, 78)
	_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_edit.text_changed.connect(func() -> void:
		if not binding:
			SetFieldValue(row, _key, _edit.text)
	)
	# 注册多行文本控件并加入表单
	fieldControls[_key] = _edit
	AddStackedRow(field, _edit)


# 构建数字字段控件, 支持整数和浮点
func BuildNumberField(row: Dictionary, field: Dictionary, type: String) -> void:
	# 字段键名
	var _key := str(field.get("key", ""))
	# 数字输入框
	var _spin := SpinBox.new()
	_spin.min_value = -999999999.0
	_spin.max_value = 999999999.0
	_spin.allow_greater = true
	_spin.allow_lesser = true
	_spin.step = 1.0 if type == "int" else float(field.get("step", 0.001))
	_spin.rounded = type == "int"
	_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_spin.value = float(row.get(_key, 0.0))
	# 设置数字提示并绑定数值变化回写
	_spin.tooltip_text = "整数" if type == "int" else "浮点"
	_spin.value_changed.connect(func(value: float) -> void:
		if binding:
			return
		if type == "int":
			SetFieldValue(row, _key, int(roundf(value)))
		else:
			SetFieldValue(row, _key, value)
	)
	# 注册数字输入控件并加入表单
	fieldControls[_key] = _spin
	AddFormRow(field, _spin)


# 构建布尔字段的勾选控件
func BuildBoolField(row: Dictionary, field: Dictionary) -> void:
	# 字段键名
	var _key := str(field.get("key", ""))
	# 布尔勾选框
	var _check := CheckBox.new()
	_check.button_pressed = bool(row.get(_key, false))
	_check.text = "启用"
	_check.toggled.connect(func(pressed: bool) -> void:
		if not binding:
			SetFieldValue(row, _key, pressed)
	)
	fieldControls[_key] = _check
	AddFormRow(field, _check)


# 构建枚举字段的下拉选择控件
func BuildEnumField(row: Dictionary, field: Dictionary) -> void:
	# 字段键名
	var _key := str(field.get("key", ""))
	# 枚举原始值列表
	var _values: Array = []
	# 遍历枚举选项
	for _option in field.get("options", []):
		_values.append(SCHEMA.OptionRawValue(_option))
	# 字段当前值
	var _current: Variant = row.get(_key, "")
	# JSON 回来的整数枚举是 1.0; 先转成 int, 避免下拉显示成 "1.0" 而不是 "白".
	if _current is float and is_equal_approx(float(_current), roundf(float(_current))):
		_current = int(_current)
		row[_key] = _current
	# 当前值的枚举比较键
	var _currentKey := EnumKey(_current)
	# 枚举显示文字列表
	var _labels: Array = []
	# 遍历枚举选项
	for _option in field.get("options", []):
		_labels.append(SCHEMA.OptionLabel(_option))
	# 当前值是否在选项里
	var _matched := false
	# 遍历全部枚举值
	for _value in _values:
		if EnumKey(_value) == _currentKey:
			_matched = true
			break
	if _currentKey.is_empty():
		_values.append("")
		_labels.append("（空）")
	elif not _matched:
		_values.append(_current)
		# 未匹配时把当前值补进下拉选项
		_labels.append("（当前）" + EnumLabel(_current))
	# 枚举下拉框
	var _optionButton := OptionButton.new()
	_optionButton.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# 遍历选项并添加下拉项
	for _index in range(_values.size()):
		_optionButton.add_item(str(_labels[_index]))
	# 当前值选中的下拉下标
	var _selected := -1
	# 再遍历一次找出选中项
	for _index in range(_values.size()):
		if EnumKey(_values[_index]) == _currentKey:
			_selected = _index
			break
	_optionButton.select(_selected if _selected >= 0 else 0)
	_optionButton.item_selected.connect(func(_index: int) -> void:
		if binding:
			return
		SetFieldValue(row, _key, _values[_index])
	# 绑定枚举选择事件并注册下拉控件
	)
	fieldControls[_key] = _optionButton
	AddFormRow(field, _optionButton)


## 枚举比较键 -- 整数与整值浮点按同一个键比较, 避免 1.0 与 1 掉成两项.
static func EnumKey(value: Variant) -> String:
	if value is float and is_equal_approx(float(value), roundf(float(value))):
		return str(int(value))
	if value is int:
		return str(value)
	return str(value).strip_edges()


## 未匹配值显示 -- 整值浮点不显示小数点.
static func EnumLabel(value: Variant) -> String:
	if value is float and is_equal_approx(float(value), roundf(float(value))):
		return str(int(value))
	return str(value)


## AI 模板下拉 -- 选项来自 Assets/Config/ai 的 JSON, 空值为通用默认 AI; 可输入 id/名称筛选.
func BuildAiGraphField(row: Dictionary, field: Dictionary) -> void:
	# 字段键名
	var _key := str(field.get("key", ""))
	# 当前 AI 模板 id
	var _current := str(row.get(_key, "")).strip_edges()
	# 候选列表, 首项为空默认 AI
	var _candidates: Array = [{"key": "", "id": "", "tag": "", "label": "（默认 AI）", "row": {}}]
	# 遍历可选的 AI 模板
	for _treeId in ScanAiTrees():
		# 模板的完整显示名
		var _fullLabel := AiTreeLabel(str(_treeId))
		# 去掉 id 前缀后的显示名
		var _display := _fullLabel.trim_prefix(str(_treeId) + " · ")
		_candidates.append({"key": str(_treeId), "id": str(_treeId), "tag": "",
			"label": _display, "row": {}})
	# 可搜索的目标选择器
	var _picker := QUESTTARGETPICKER.new()
	_picker.Setup(_candidates, _current)
	_picker.Picked.connect(func(pickedKey: String) -> void:
		if not binding:
			SetFieldValue(row, _key, pickedKey)
	)
	fieldControls[_key] = _picker
	AddFormRow(field, _picker)


# 扫描 AI 模板目录下的 JSON 文件名
func ScanAiTrees() -> Array:
	# 模板 id 结果列表
	var _result: Array = []
	# AI 模板目录
	var _dir := DirAccess.open("res://Assets/Config/ai")
	if _dir == null:
		return _result
	_dir.list_dir_begin()
	# 目录里的当前文件名, 第一项
	var _fileName := _dir.get_next()
	while not _fileName.is_empty():
		if not _dir.current_is_dir() and _fileName.get_extension().to_lower() == "json":
			_result.append(_fileName.get_basename())
		_fileName = _dir.get_next()
	_dir.list_dir_end()
	_result.sort()
	return _result


# 读取 AI 模板的显示名称
func AiTreeLabel(treeId: String) -> String:
	if aiLabelCache.has(treeId):
		return str(aiLabelCache[treeId])
	# 默认用模板 id 作显示名
	var _label := treeId
	# 模板 JSON 文件路径
	var _path := "res://Assets/Config/ai/%s.json" % treeId
	if FileAccess.file_exists(_path):
		# JSON 解析器
		var _parser := JSON.new()
		if _parser.parse(FileAccess.get_file_as_string(_path)) == OK and _parser.data is Dictionary:
			# 模板里配置的显示名称
			var _display := str((_parser.data as Dictionary).get("name", "")).strip_edges()
			if not _display.is_empty():
				_label = "%s · %s" % [treeId, _display]
	aiLabelCache[treeId] = _label
	return _label


# 构建单条引用字段控件
func BuildRefField(row: Dictionary, field: Dictionary) -> void:
	# 字段键名
	var _key := str(field.get("key", ""))
	# 引用的目标表 id
	var _target := str(field.get("ref", ""))
	# 是否允许空引用
	var _allowEmpty := bool(field.get("allowEmpty", true))
	# 当前引用值
	var _current := str(row.get(_key, ""))
	# 引用筛选条件
	var _filter: Dictionary = field.get("refFilter", {}) if field.has("refFilter") else {}
	# 候选列表
	var _candidates := PickerCandidates(_target, _filter, str(field.get("refKey", "")))
	if _allowEmpty or _current.is_empty():
		_candidates.push_front({"key": "", "id": "", "tag": "", "label": "（空）", "row": {}})
	# 引用控件外层容器
	var _box := HBoxContainer.new()
	_box.add_theme_constant_override("separation", 4)
	# 可搜索的目标选择器
	var _picker := QUESTTARGETPICKER.new()
	_picker.Setup(_candidates, _current)
	_picker.SetJumpEnabled(true)
	_picker.Picked.connect(func(pickedKey: String) -> void:
		if not binding:
			SetFieldValue(row, _key, pickedKey)
	)
	_picker.JumpRequested.connect(func(pickedKey: String) -> void:
		if not pickedKey.is_empty():
			# 跳转请求时切到目标记录并挂入选择器
			JumpToRef(_target, pickedKey)
	)
	_box.add_child(_picker)
	# 跳转到引用目标行的按钮
	var _jump := Button.new()
	_jump.text = "转到"
	_jump.tooltip_text = "切到目标表并选中这一条"
	_jump.pressed.connect(func() -> void:
		# 当前行的引用 id
		var _refId := str(row.get(_key, ""))
		if _refId.is_empty():
			SetStatus("当前引用为空", true)
		else:
			JumpToRef(_target, _refId)
	)
	_box.add_child(_jump)
	fieldControls[_key] = _picker
	AddFormRow(field, _box)


## 可筛选下拉的候选 -- key 为身份键 (tag 到 name 到 id), 并带 id/tag/名称供搜索和显示.
func PickerCandidates(target: String, filter: Dictionary = {}, keyMode: String = "") -> Array:
	# 目标表的 schema 定义
	var _table := SCHEMA.GetTable(target)
	# 目标表的配表数据
	var _data: Variant = store.GetData(target)
	# 候选结果列表
	var _out: Array = []
	if _table.is_empty() or _data == null:
		return _out
	# 目标表的存储类型
	var _kind := str(_table.get("kind", ""))
	if _kind == SCHEMA.KIND_DICT:
		# 遍历字典表的池名
		for _key in (_data as Dictionary).keys():
			_out.append({"key": str(_key), "id": str(_key), "tag": "", "label": str(_key), "row": {}})
		return _out
	if _kind == SCHEMA.KIND_SINGLE:
		if _data is Dictionary:
			# 单例表的身份键
			var _singleKey := SCHEMA.RowId(_table, _data)
			if not _singleKey.is_empty():
				_out.append(PickerCandidate(_table, _data, _singleKey))
		return _out
	# 遍历列表表的每一行
	for _rawRow in (_data as Array):
		if not (_rawRow is Dictionary):
			continue
		# 当前行字典, 已确认类型
		var _row: Dictionary = _rawRow
		# 当前行是否满足全部筛选条件
		var _matched := true
		# 遍历筛选条件
		for _filterKey in filter.keys():
			if str(_row.get(str(_filterKey), "")) != str(filter[_filterKey]):
				_matched = false
				break
		if not _matched:
			continue
		# 当前行的候选身份键
		var _key := str(_row.get(str(_table.get("idKey", "id")), "")) if keyMode == "id" else SCHEMA.RowId(_table, _row)
		if _key.is_empty():
			continue
		_out.append(PickerCandidate(_table, _row, _key))
	return _out


# 生成单个候选项的字典数据
func PickerCandidate(table: Dictionary, row: Dictionary, key: String) -> Dictionary:
	# 当前行的 tag 值
	var _tag := str(row.get(str(table.get("tagKey", "tag")), "")).strip_edges()
	# 当前行的显示名称
	var _name := SCHEMA.RowName(table, row)
	return {
		"key": key,
		"id": row.get(str(table.get("idKey", "id")), ""),
		"tag": _tag,
		"label": _name if not _name.is_empty() else key,
		"row": row,
	}


# 构建引用列表字段控件
func BuildRefListField(row: Dictionary, field: Dictionary) -> void:
	# 字段键名
	var _key := str(field.get("key", ""))
	# 引用的目标表 id
	var _target := str(field.get("ref", ""))
	# 当前引用 id 列表原始值
	var _current: Variant = row.get(_key, [])
	# 当前引用 id 列表
	var _ids: Array = _current if _current is Array else []
	# 引用列表控件外层容器
	var _box := HBoxContainer.new()
	_box.add_theme_constant_override("separation", 4)
	# 打开引用选择面板的按钮
	var _pick := Button.new()
	_pick.text = "选择… (%d 项)" % _ids.size()
	_pick.pressed.connect(func() -> void:
		OpenRefPopup(_target, _key, row, field)
	)
	_box.add_child(_pick)
	# 当前已选引用的预览文字
	var _preview := Label.new()
	_preview.text = IdsPreview(_ids)
	_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview.add_theme_color_override("font_color", COLOR_MUTED)
	_box.add_child(_preview)
	# 清空引用列表的按钮
	var _clearButton := Button.new()
	_clearButton.text = "清空"
	_clearButton.pressed.connect(func() -> void:
		AskConfirm(
			"确定清空「%s」的选择？\n清空只改内存，点保存后写盘。" % str(field.get("label", "引用")),
			"callback",
			func() -> void:
				SetFieldValue(row, _key, [])
				RebuildForm()
		# 清空按钮加入引用列表行并注册控件
		)
	)
	_box.add_child(_clearButton)
	fieldControls[_key] = _pick
	AddFormRow(field, _box)


# 构建等级映射表的编辑区
func BuildRefLevelMapField(row: Dictionary, field: Dictionary) -> void:
	# 字段键名
	var _key := str(field.get("key", ""))
	# 当前字段的映射数据
	var _map: Dictionary
	if row.get(_key) is Dictionary:
		_map = row[_key]
	else:
		_map = {}
		row[_key] = _map
	# 字段外层容器
	var _box := VBoxContainer.new()
	_box.add_theme_constant_override("separation", 3)
	# 映射条目行容器
	var _rowsBox := VBoxContainer.new()
	_rowsBox.name = "Rows"
	_rowsBox.add_theme_constant_override("separation", 3)
	_box.add_child(_rowsBox)
	# 添加条目的回调
	var _addCallback := func() -> void:
		if ConfigAddEntry(row, field):
			RebuildConfigRows(_rowsBox, row, field)
			MarkDirty()
	# 清空条目的回调
	var _clearCallback := func() -> void:
		(row.get(_key, {}) as Dictionary).clear()
		RebuildConfigRows(_rowsBox, row, field)
		MarkDirty()
	_box.add_child(MakeAddClearPair(
		"添加",
		"清空",
		_addCallback,
		"确定清空「%s」的全部条目？\n清空只改内存，点保存后写盘。" % str(field.get("label", "配置")),
		# 组装添加与清空按钮并首次渲染配置行
		_clearCallback
	))
	RebuildConfigRows(_rowsBox, row, field)
	fieldControls[_key] = _rowsBox
	AddFormRow(field, _box)


# 生成添加与清空两个按钮的组合
func MakeAddClearPair(addText: String, clearText: String, onAdd: Callable, confirmText: String, onClear: Callable) -> HBoxContainer:
	# 按钮组合容器
	var _pair := HBoxContainer.new()
	_pair.add_theme_constant_override("separation", 2)
	# 添加按钮
	var _add := Button.new()
	_add.text = addText
	_add.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_add.pressed.connect(onAdd)
	_pair.add_child(_add)
	# 清空按钮
	var _clear := Button.new()
	_clear.text = clearText
	_clear.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_clear.pressed.connect(func() -> void:
		AskConfirm(confirmText, "callback", onClear)
	)
	_pair.add_child(_clear)
	return _pair


## 单条引用的可选项 -- 带 ref filter 时按行过滤 (键用 ref key/tag), 否则用全表 tag 索引.
func RefEntriesFor(field: Dictionary) -> Dictionary:
	# 引用筛选条件
	var _filter: Dictionary = field.get("refFilter", {}) if field.has("refFilter") else {}
	if _filter.is_empty():
		return RefEntries(str(field.get("ref", "")))
	# 过滤后的候选 id 列表
	var _ids: Array = []
	# 过滤后的候选显示文字列表
	var _labels: Array = []
	# 遍历过滤后的引用候选项
	for _entry in RefRows(str(field.get("ref", "")), _filter, str(field.get("refKey", ""))):
		_ids.append(str(_entry.get("key", "")))
		_labels.append(str(_entry.get("label", "")))
	return {"ids": _ids, "labels": _labels}


# 读取配置表单可选的引用条目
func ConfigEntries(field: Dictionary) -> Array:
	# 引用的目标表 id
	var _target := str(field.get("ref", ""))
	# 引用筛选条件
	var _filter: Dictionary = field.get("refFilter", {}) if field.has("refFilter") else {}
	return RefRows(_target, _filter, str(field.get("refKey", "")))


# 向配置映射里追加第一个未使用的条目
func ConfigAddEntry(row: Dictionary, field: Dictionary) -> bool:
	# 字段键名
	var _key := str(field.get("key", ""))
	# 当前字段的映射数据
	var _map: Dictionary = row.get(_key, {})
	# 已使用的条目键集合
	var _used: Dictionary = {}
	# 遍历已使用的条目键
	for _rawKey in _map.keys():
		_used[str(_rawKey)] = true
	# 遍历可添加的引用条目
	for _rawEntry in ConfigEntries(field):
		# 当前候选条目字典
		var _entry: Dictionary = _rawEntry
		# 当前候选条目的键
		var _entryKey := str(_entry.get("key", ""))
		if _entryKey.is_empty() or _used.has(_entryKey):
			continue
		_map[_entryKey] = 1
		return true
	SetStatus("没有更多可添加的%s" % str(field.get("label", "数据")), true)
	return false


# 重建配置映射的每一行编辑控件
func RebuildConfigRows(rowsBox: VBoxContainer, row: Dictionary, field: Dictionary) -> void:
	# 遍历并回收旧的映射行控件
	for _child in rowsBox.get_children():
		rowsBox.remove_child(_child)
		_child.queue_free()
	# 字段键名
	var _key := str(field.get("key", ""))
	# 当前字段的映射数据
	var _map: Dictionary = row.get(_key, {})
	if _map.is_empty():
		# 空映射时的占位标签
		var _empty := Label.new()
		_empty.text = "（空）"
		_empty.add_theme_color_override("font_color", COLOR_MUTED)
		rowsBox.add_child(_empty)
		return
	# 引用筛选条件
	var _refFilter: Dictionary = field.get("refFilter", {}) if field.has("refFilter") else {}
	# 引用候选项列表
	var _candidates := PickerCandidates(str(field.get("ref", "")), _refFilter, str(field.get("refKey", "")))
	# 遍历映射里的每个条目
	for _rawKey in _map.keys():
		# 当前条目的键
		var _entryKey := str(_rawKey)
		# 当前条目的编辑行
		var _line := HBoxContainer.new()
		_line.add_theme_constant_override("separation", 4)
		# 当前条目的引用选择器
		var _picker := QUESTTARGETPICKER.new()
		_picker.Setup(_candidates, _entryKey)
		_picker.SetJumpEnabled(true)
		_picker.Picked.connect(func(pickedKey: String) -> void:
			OnConfigKeyPicked(pickedKey, rowsBox, row, field, _entryKey, _map))
		_picker.JumpRequested.connect(func(pickedKey: String) -> void:
			if not pickedKey.is_empty():
				JumpToRef(str(field.get("ref", "")), pickedKey))
		_line.add_child(_picker)
		# 等级文字标签
		var _levelLabel := Label.new()
		_levelLabel.text = "等级"
		_levelLabel.add_theme_color_override("font_color", COLOR_MUTED)
		_line.add_child(_levelLabel)
		# 等级数值输入框
		var _levelSpin := SpinBox.new()
		_levelSpin.min_value = float(field.get("minLevel", 0))
		_levelSpin.max_value = 9999
		_levelSpin.step = 1
		_levelSpin.value = int(_map.get(_entryKey, 1))
		_levelSpin.custom_minimum_size = Vector2(84, 0)
		_levelSpin.value_changed.connect(OnConfigLevelChanged.bind(_map, _entryKey))
		_line.add_child(_levelSpin)
		# 删除当前条目的按钮
		var _remove := Button.new()
		_remove.text = "×"
		_remove.tooltip_text = "删除这一条"
		_remove.pressed.connect(OnConfigRowRemoved.bind(_map, _entryKey, rowsBox, row, field))
		_line.add_child(_remove)
		rowsBox.add_child(_line)


# 配置条目的引用键被改选时迁移数据
func OnConfigKeyPicked(newKey: String, rowsBox: VBoxContainer, row: Dictionary,
		field: Dictionary, oldKey: String, map: Dictionary) -> void:
	if binding or newKey.is_empty() or newKey == oldKey:
		return
	if map.has(newKey):
		SetStatus("该%s已经在配置里" % str(field.get("label", "数据")), true)
		return
	# 旧条目对应的等级值
	var _level: Variant = map.get(oldKey, 1)
	map.erase(oldKey)
	map[newKey] = _level
	MarkDirty()
	RebuildConfigRows(rowsBox, row, field)


# 配置条目的等级值变化时写回映射
func OnConfigLevelChanged(value: float, map: Dictionary, key: String) -> void:
	if binding:
		return
	map[key] = int(value)
	MarkDirty()


# 删除配置映射里的指定条目
func OnConfigRowRemoved(map: Dictionary, key: String, rowsBox: VBoxContainer, row: Dictionary, field: Dictionary) -> void:
	map.erase(key)
	MarkDirty()
	RebuildConfigRows(rowsBox, row, field)


# 构建字符串列表字段控件 -- 一行一条, 可下拉的给下拉, 纯文本给输入框, 底部加一条
func BuildStringListField(row: Dictionary, field: Dictionary) -> void:
	# 字段键名
	var _key := str(field.get("key", ""))
	# 当前字段的列表值
	var _current: Variant = row.get(_key, [])
	# 字段外层容器
	var _box := VBoxContainer.new()
	_box.add_theme_constant_override("separation", 3)
	# 逐条生成列表行
	for _item in (_current if _current is Array else []):
		AddStringListRow(_box, row, field, str(_item))
	# 添加一条的按钮
	var _add := Button.new()
	_add.text = "添加一条"
	_add.pressed.connect(func() -> void:
		# 下拉型取第一个候选, 文本型先留空行
		var _seed := ""
		if _StringListHasOptions(field):
			var _options: Array = field.get("options", [])
			if not _options.is_empty():
				_seed = SCHEMA.OptionValue(_options[0])
		AddStringListRow(_box, row, field, _seed)
		SyncStringList(_box, row, _key)
		MarkDirty()
	)
	_box.add_child(_add)
	fieldControls[_key] = _box
	AddStackedRow(field, _box)


# 字符串列表的一条: 下拉或文本输入框 + 删除按钮
func AddStringListRow(box: VBoxContainer, row: Dictionary, field: Dictionary, value: String) -> void:
	# 字段键名
	var _key := str(field.get("key", ""))
	# 单行容器
	var _line := HBoxContainer.new()
	_line.add_theme_constant_override("separation", 4)
	box.add_child(_line)
	if _StringListHasOptions(field):
		# 枚举型下拉, metadata 存原始值
		var _picker := OptionButton.new()
		_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		# 遍历字段选项填入下拉
		for _option in field.get("options", []):
			_picker.add_item(SCHEMA.OptionLabel(_option))
			_picker.set_item_metadata(_picker.item_count - 1, SCHEMA.OptionRawValue(_option))
		# 定位当前值
		var _selected := -1
		for _i in range(_picker.item_count):
			if str(_picker.get_item_metadata(_i)) == value:
				_selected = _i
				break
		# 表里没有的旧值保留一项, 不静默丢
		if _selected < 0 and not value.is_empty():
			_picker.add_item(value + "（不在选项里）")
			_picker.set_item_metadata(_picker.item_count - 1, value)
			_selected = _picker.item_count - 1
		if _picker.item_count > 0:
			_picker.select(maxi(_selected, 0))
		_picker.item_selected.connect(func(_index: int) -> void:
			SyncStringList(box, row, _key)
			MarkDirty()
		)
		_line.add_child(_picker)
	elif _StringListHasRef(field):
		# 引用型下拉, 候选来自目标表
		var _picker := QUESTTARGETPICKER.new()
		var _candidates := PickerCandidates(str(field.get("ref", "")),
			field.get("refFilter", {}) if field.get("refFilter") is Dictionary else {},
			str(field.get("refKey", "")))
		_picker.Setup(_candidates, value)
		_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_picker.Picked.connect(func(_picked: String) -> void:
			SyncStringList(box, row, _key)
			MarkDirty()
		)
		_line.add_child(_picker)
	else:
		# 纯文本输入框
		var _edit := LineEdit.new()
		_edit.text = value
		_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_edit.text_changed.connect(func(_text: String) -> void:
			if binding:
				return
			SyncStringList(box, row, _key)
			MarkDirty()
		)
		_line.add_child(_edit)
	# 删除该条
	var _remove := Button.new()
	_remove.text = "×"
	_remove.tooltip_text = "删除这一条"
	_remove.pressed.connect(func() -> void:
		if is_instance_valid(_line):
			box.remove_child(_line)
			_line.queue_free()
			SyncStringList(box, row, _key)
			MarkDirty()
	)
	_line.add_child(_remove)


# 从列表行容器收集字符串并写回行数据, 空值跳过
func SyncStringList(box: VBoxContainer, row: Dictionary, key: String) -> void:
	# 收集到的字符串列表
	var _out: Array = []
	for _line in box.get_children():
		if not (_line is HBoxContainer):
			continue
		# 该行的编辑控件
		var _control: Control = null
		for _child in _line.get_children():
			if _child is OptionButton or _child is LineEdit or _child is Button and _child.has_method("GetCurrent"):
				_control = _child
				break
		if _control == null:
			continue
		var _value := ""
		if _control is OptionButton:
			var _picker := _control as OptionButton
			if _picker.selected >= 0:
				_value = str(_picker.get_item_metadata(_picker.selected))
		elif _control.has_method("GetCurrent"):
			_value = str(_control.GetCurrent())
		else:
			_value = (_control as LineEdit).text.strip_edges()
		if not _value.is_empty():
			_out.append(_value)
	SetFieldValue(row, key, _out)


# 字段是否配了固定选项
func _StringListHasOptions(field: Dictionary) -> bool:
	var _options: Variant = field.get("options", [])
	return _options is Array and not (_options as Array).is_empty()


# 字段是否配了引用目标表
func _StringListHasRef(field: Dictionary) -> bool:
	return not str(field.get("ref", "")).is_empty()


# 构建整数列表字段控件 -- 一行一个数字框, 底部加一条
func BuildIntListField(row: Dictionary, field: Dictionary) -> void:
	# 字段键名
	var _key := str(field.get("key", ""))
	# 当前字段的列表值
	var _current: Variant = row.get(_key, [])
	# 字段外层容器
	var _box := VBoxContainer.new()
	_box.add_theme_constant_override("separation", 3)
	# 逐条生成数字行
	for _item in (_current if _current is Array else []):
		AddIntListRow(_box, row, field, int(_item))
	# 添加一条的按钮
	var _add := Button.new()
	_add.text = "添加一条"
	_add.pressed.connect(func() -> void:
		AddIntListRow(_box, row, field, 0)
		SyncIntList(_box, row, _key)
		MarkDirty()
	)
	_box.add_child(_add)
	fieldControls[_key] = _box
	AddStackedRow(field, _box)


# 整数列表的一条: 数字框 + 删除
func AddIntListRow(box: VBoxContainer, row: Dictionary, field: Dictionary, value: int) -> void:
	# 字段键名
	var _key := str(field.get("key", ""))
	# 单行容器
	var _line := HBoxContainer.new()
	_line.add_theme_constant_override("separation", 4)
	box.add_child(_line)
	# 数字框
	var _spin := SpinBox.new()
	_spin.min_value = float(field.get("min", -99999))
	_spin.max_value = float(field.get("max", 99999))
	_spin.step = 1.0
	_spin.value = value
	_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_spin.value_changed.connect(func(_v: float) -> void:
		if binding:
			return
		SyncIntList(box, row, _key)
		MarkDirty()
	)
	_line.add_child(_spin)
	# 删除该条
	var _remove := Button.new()
	_remove.text = "×"
	_remove.pressed.connect(func() -> void:
		if is_instance_valid(_line):
			box.remove_child(_line)
			_line.queue_free()
			SyncIntList(box, row, _key)
			MarkDirty()
	)
	_line.add_child(_remove)


# 从列表行容器收集整数并写回行数据
func SyncIntList(box: VBoxContainer, row: Dictionary, key: String) -> void:
	var _out: Array = []
	for _line in box.get_children():
		if not (_line is HBoxContainer):
			continue
		for _child in _line.get_children():
			if _child is SpinBox:
				_out.append(int((_child as SpinBox).value))
				break
	SetFieldValue(row, key, _out)


# 构建数字映射表字段的编辑区
func BuildNumMapField(row: Dictionary, field: Dictionary) -> void:
	# 字段键名
	var _fieldKey := str(field.get("key", ""))
	# 当前表 id
	var _tableId := currentTableId
	# 字段当前值
	var _value: Variant = row.get(_fieldKey, {})
	if not (_value is Dictionary):
		_value = {}
	# 当前字段的映射字典
	var _map: Dictionary = _value
	# 字段外层容器
	var _box := VBoxContainer.new()
	_box.add_theme_constant_override("separation", 3)
	if _map.is_empty():
		# 空映射时的占位标签
		var _emptyLabel := Label.new()
		_emptyLabel.text = "（空表）"
		_emptyLabel.add_theme_color_override("font_color", COLOR_MUTED)
		_box.add_child(_emptyLabel)
	# 遍历映射里的每个键
	for _mapKey in _map.keys():
		# 当前条目的数据模型
		var _model := {"key": str(_mapKey)}
		# 当前条目的纵向容器
		var _rowBox := VBoxContainer.new()
		_rowBox.add_theme_constant_override("separation", 2)
		# 当前条目的编辑行
		var _line := HBoxContainer.new()
		_line.add_theme_constant_override("separation", 4)
		# 当前条目的错误提示标签
		var _error := MakeErrorLabel()
		# 属性键控件 -- 字段配了 keys 用下拉, 否则退回可改名的输入框
		var _keyEdit: Control = null
		var _keyOptions: Array = field.get("keys", []) if field.get("keys") is Array else []
		if not _keyOptions.is_empty():
			var _keyPicker := OptionButton.new()
			_keyPicker.custom_minimum_size = Vector2(140, 0)
			_keyPicker.tooltip_text = "属性键；只在下面列出的键里选"
			# 逐个填入允许的键, 下拉显示中文属性名, 元数据保留英文键
			for _optKey in _keyOptions:
				_keyPicker.add_item(SCHEMA.StatKeyLabel(str(_optKey)))
				_keyPicker.set_item_metadata(_keyPicker.item_count - 1, str(_optKey))
			# 定位当前键, 表外旧键追加保留项
			var _foundIdx := -1
			for _i in range(_keyPicker.item_count):
				if str(_keyPicker.get_item_metadata(_i)) == str(_mapKey):
					_foundIdx = _i
					break
			if _foundIdx < 0:
				_keyPicker.add_item(SCHEMA.StatKeyLabel(str(_mapKey)) + "（不在列表）")
				_keyPicker.set_item_metadata(_keyPicker.item_count - 1, str(_mapKey))
				_foundIdx = _keyPicker.item_count - 1
			_keyPicker.select(_foundIdx)
			_keyPicker.item_selected.connect(func(index: int) -> void:
				if binding:
					return
				# 选中的新键名
				var _newKey := str(_keyPicker.get_item_metadata(index))
				# 修改前的旧键名
				var _oldKey := str(_model.get("key", ""))
				if _newKey == _oldKey:
					return
				if _map.has(_newKey):
					MarkInvalid("m:" + _fieldKey + ":" + _oldKey, "键已存在", _keyPicker, _error)
					# 回退到旧键对应的下标
					for _j in range(_keyPicker.item_count):
						if str(_keyPicker.get_item_metadata(_j)) == _oldKey:
							_keyPicker.select(_j)
							break
					return
				ClearInvalid("m:" + _fieldKey + ":" + _oldKey, _error)
				RenameMapKey(_map, _oldKey, _newKey)
				if typeStore != null:
					typeStore.RenameKey(_tableId, _fieldKey, _oldKey, _newKey)
				_model["key"] = _newKey
				MarkDirty()
				UpdateSaveButton()
				RebuildForm()
			)
			_keyEdit = _keyPicker
		else:
			var _keyText := LineEdit.new()
			_keyText.text = str(_mapKey)
			_keyText.custom_minimum_size = Vector2(120, 0)
			_keyText.tooltip_text = "属性键；改名会同步移动类型定义"
			_keyText.text_changed.connect(func(text: String) -> void:
				if binding:
					return
				# 修改前的旧键名
				var _oldKey := str(_model.get("key", ""))
				# 去掉首尾空白的新键名
				var _newKey := text.strip_edges()
				if _newKey.is_empty():
					MarkInvalid("m:" + _fieldKey + ":" + _oldKey, "键不能为空", _keyText, _error)
					return
				if _newKey != _oldKey and _map.has(_newKey):
					MarkInvalid("m:" + _fieldKey + ":" + _oldKey, "键已存在", _keyText, _error)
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
			_keyEdit = _keyText
		# 当前属性值的类型
		var _valueType := MapType(_tableId, _fieldKey, str(_mapKey), _map[_mapKey])
		# 当前属性值的编辑控件
		var _valueControl := BuildMapValueControl(_tableId, _fieldKey, _map, _model, _valueType, _error)
		# 当前属性值的类型下拉框
		var _typeOption := OptionButton.new()
		_typeOption.custom_minimum_size = Vector2(86, 0)
		_typeOption.tooltip_text = "值的类型；定义保存在 fieldTypes.json，不写 Assets/Config/data"
		# 遍历可选的值类型, 下拉显示中文类型名
		for _typeName in TYPESTORE.TYPES:
			_typeOption.add_item(TYPESTORE.TypeLabel(str(_typeName)))
		# 当前值类型在下拉框中的下标
		var _typeIndex := TYPESTORE.TYPES.find(_valueType)
		_typeOption.select(_typeIndex if _typeIndex >= 0 else 0)
		# 删除当前条目的按钮
		var _remove := Button.new()
		_remove.text = "删除"
		_remove.custom_minimum_size = Vector2(44, 0)
		_line.add_child(_keyEdit)
		_line.add_child(_valueControl)
		_line.add_child(_typeOption)
		_line.add_child(_remove)
		_rowBox.add_child(_line)
		_rowBox.add_child(_error)
		# 枚举类型追加选项编辑行并挂入容器
		if _valueType == "enum":
			_rowBox.add_child(BuildEnumOptionsRow(_tableId, _fieldKey, _model))
		_box.add_child(_rowBox)

		# 绑定类型切换与条目删除事件
		_typeOption.item_selected.connect(func(index: int) -> void:
			if binding:
				return
			ChangeMapType(_tableId, _fieldKey, str(_model.get("key", "")), str(TYPESTORE.TYPES[index]))
		)
		_remove.pressed.connect(func() -> void:
			# 当前条目正在使用的键名
			var _currentKey := str(_model.get("key", ""))
			_map.erase(_currentKey)
			if typeStore != null:
				typeStore.RemoveKey(_tableId, _fieldKey, _currentKey)
			MarkDirty()
			UpdateSaveButton()
			RebuildForm()
		)
	# 添加新映射条目的回调
	var _addCallback := func() -> void:
		# 新条目的默认键名
		var _newKey := ""
		# 字段配了候选键时取第一个未使用的键, 否则退回英文占位键
		var _candidateKeys: Array = field.get("keys", []) if field.get("keys") is Array else []
		if not _candidateKeys.is_empty():
			for _optKey in _candidateKeys:
				if not _map.has(str(_optKey)):
					_newKey = str(_optKey)
					break
			if _newKey.is_empty():
				return
		else:
			_newKey = "newKey"
			var _suffix := 2
			while _map.has(_newKey):
				_newKey = "new_key_%d" % _suffix
				_suffix += 1
		_map[_newKey] = 0
		if typeStore != null:
			typeStore.SetEntry(_tableId, _fieldKey, _newKey, "int")
		MarkDirty()
		UpdateSaveButton()
		# 新建条目后重建表单
		RebuildForm()
	# 清空全部映射条目的回调
	var _clearCallback := func() -> void:
		# 遍历当前全部映射键
		for _rawKey in _map.keys():
			if typeStore != null:
				typeStore.RemoveKey(_tableId, _fieldKey, str(_rawKey))
		_map.clear()
		MarkDirty()
		UpdateSaveButton()
		RebuildForm()
	_box.add_child(MakeAddClearPair(
		"添加",
		# 组装清空按钮并注册属性映射控件
		"清空",
		_addCallback,
		"确定清空「%s」的全部条目？\n清空只改内存，点保存后写盘。" % str(field.get("label", "属性配置")),
		_clearCallback
	))
	fieldControls[_fieldKey] = _box
	AddStackedRow(field, _box)


# 按值类型构建映射值的编辑控件
func BuildMapValueControl(tableId: String, fieldKey: String, map: Dictionary, model: Dictionary, valueType: String, error: Label) -> Control:
	# 属性键对应的当前值
	var _current: Variant = map.get(str(model.get("key", "")), null)
	match valueType:
		"string":
			# 字符串值输入框
			var _textEdit := LineEdit.new()
			_textEdit.text = str(_current)
			_textEdit.custom_minimum_size = Vector2(100, 0)
			_textEdit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_textEdit.text_changed.connect(func(text: String) -> void:
				if binding:
					return
				# 当前属性名
				var _currentKey := str(model.get("key", ""))
				ClearInvalid("m:" + fieldKey + ":" + _currentKey, error)
				map[_currentKey] = text
				MarkDirty()
			)
			return _textEdit
		"int":
			# 整数值输入框
			var _intEdit := LineEdit.new()
			_intEdit.text = FormatInt(_current)
			_intEdit.custom_minimum_size = Vector2(100, 0)
			_intEdit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_intEdit.text_changed.connect(func(text: String) -> void:
				if binding:
					return
				# 当前属性名
				var _currentKey := str(model.get("key", ""))
				# 解析出的数字结果
				var _parsed := ParseNumber(text)
				if not bool(_parsed.get("ok", false)):
					MarkInvalid("m:" + fieldKey + ":" + _currentKey, "需要整数", _intEdit, error)
					return
				# 解析出的数字值
				var _number: Variant = _parsed.get("value")
				if _number is float and not is_equal_approx(float(_number), roundf(float(_number))):
					MarkInvalid("m:" + fieldKey + ":" + _currentKey, "需要整数", _intEdit, error)
					return
				ClearInvalid("m:" + fieldKey + ":" + _currentKey, error)
				map[_currentKey] = int(round(float(_number)))
				MarkDirty()
			)
			return _intEdit
		# 整数值写回映射后进入枚举分支
		"enum":
			# 当前属性的枚举选项列表
			var _options := typeStore.OptionsFor(tableId, fieldKey, str(model.get("key", ""))) if typeStore != null else []
			if _options.is_empty():
				# 选项为空时的临时输入框
				var _enumEdit := LineEdit.new()
				_enumEdit.text = str(_current)
				_enumEdit.custom_minimum_size = Vector2(100, 0)
				_enumEdit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				_enumEdit.placeholder_text = "enum 选项为空，先在下行填写"
				_enumEdit.text_changed.connect(func(text: String) -> void:
					if binding:
						return
					map[str(model.get("key", ""))] = text
					# 枚举文本改动后标记脏并返回输入框
					MarkDirty()
				)
				return _enumEdit
			# 枚举选项下拉框
			var _optionButton := OptionButton.new()
			_optionButton.custom_minimum_size = Vector2(100, 0)
			_optionButton.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			# 下拉框选项 id 列表
			var _optionIds: Array = _options.duplicate()
			# 下拉框选项显示文字列表
			var _optionLabels: Array = []
			# 遍历选项 id 生成显示文字
			for _option in _optionIds:
				_optionLabels.append(str(_option))
			# 当前值对应的文本
			var _currentText := str(_current)
			if not _optionIds.has(_currentText):
				_optionIds.push_front(_currentText)
				_optionLabels.push_front("（当前）" + _currentText)
			# 遍历选项并添加下拉项
			for _index in range(_optionIds.size()):
				_optionButton.add_item(str(_optionLabels[_index]))
			_optionButton.select(_optionIds.find(_currentText))
			_optionButton.item_selected.connect(func(_index: int) -> void:
				if binding:
					return
				map[str(model.get("key", ""))] = str(_optionIds[_index])
				MarkDirty()
			)
			# 返回枚举下拉框并进入浮点默认分支
			return _optionButton
		_:
			# 浮点值输入框
			var _floatEdit := LineEdit.new()
			_floatEdit.text = FormatNumber(_current)
			_floatEdit.custom_minimum_size = Vector2(100, 0)
			_floatEdit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_floatEdit.text_changed.connect(func(text: String) -> void:
				if binding:
					return
				# 当前属性名
				var _currentKey := str(model.get("key", ""))
				# 解析出的数字结果
				var _parsed := ParseNumber(text)
				if not bool(_parsed.get("ok", false)):
					MarkInvalid("m:" + fieldKey + ":" + _currentKey, "需要数字", _floatEdit, error)
					return
				ClearInvalid("m:" + fieldKey + ":" + _currentKey, error)
				map[_currentKey] = float(_parsed.get("value"))
				MarkDirty()
			)
			return _floatEdit


# 构建映射枚举值的选项编辑行
func BuildEnumOptionsRow(tableId: String, fieldKey: String, model: Dictionary) -> Control:
	# 选项行外层容器
	var _box := VBoxContainer.new()
	_box.add_theme_constant_override("separation", 1)
	# 选项输入行
	var _line := HBoxContainer.new()
	_line.add_theme_constant_override("separation", 4)
	# 选项文字标签
	var _label := Label.new()
	_label.text = "选项"
	_label.custom_minimum_size = Vector2(48, 0)
	_label.add_theme_color_override("font_color", COLOR_MUTED)
	# 枚举选项输入框
	var _optionsEdit := LineEdit.new()
	_optionsEdit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_optionsEdit.placeholder_text = "逗号分隔，如 flame, ice"
	_optionsEdit.text = ", ".join(typeStore.OptionsFor(tableId, fieldKey, str(model.get("key", ""))) if typeStore != null else [])
	# 应用选项修改的按钮
	var _apply := Button.new()
	_apply.text = "应用"
	_apply.custom_minimum_size = Vector2(44, 0)
	# 应用选项后的提示文字
	var _hint := Label.new()
	_hint.text = "点应用后生效；不在选项里的值会落到第一项"
	_hint.add_theme_font_size_override("font_size", 11)
	_hint.add_theme_color_override("font_color", COLOR_MUTED)
	# 解析并应用枚举选项的闭包
	var _applyOptions := func() -> void:
		if binding:
			return
		# 当前属性的键名
		var _mapKey := str(model.get("key", ""))
		# 解析后的选项列表
		var _options := ParseOptions(_optionsEdit.text)
		typeStore.SetEntry(tableId, fieldKey, _mapKey, "enum", _options)
		# 把已有值转换到新选项后的改动条数
		var _changed := ConvertMapValues(tableId, fieldKey, _mapKey, "enum", _options)
		UpdateSaveButton()
		UpdateRowTitle()
		InvalidateFindings()
		RebuildForm()
		SetStatus("选项已更新：%s（调整 %d 条值）；保存后写入 fieldTypes.json" % [", ".join(_options), _changed], false)
	_apply.pressed.connect(_applyOptions)
	_optionsEdit.text_submitted.connect(func(text: String) -> void: _applyOptions.call())
	_line.add_child(_label)
	# 把选项输入控件挂入行容器并返回
	_line.add_child(_optionsEdit)
	_line.add_child(_apply)
	_box.add_child(_line)
	_box.add_child(_hint)
	return _box


# 判断映射值应使用的类型
func MapType(tableId: String, fieldKey: String, mapKey: String, value: Variant) -> String:
	if typeStore != null:
		# 类型定义文件里登记的类型
		var _defined := typeStore.TypeFor(tableId, fieldKey, mapKey)
		if TYPESTORE.TYPES.has(_defined):
			return _defined
	# schema 里给出的类型提示
	var _hinted := SCHEMA.TypeHint(fieldKey, mapKey)
	if TYPESTORE.TYPES.has(_hinted):
		return _hinted
	return InferMapType(value)


# 按值本身推断映射值类型
func InferMapType(value: Variant) -> String:
	if value is int:
		return "int"
	if value is float:
		return "float"
	if value is String:
		return "string"
	return "string"


# 切换映射值的类型并转换已有数据
func ChangeMapType(tableId: String, fieldKey: String, mapKey: String, newType: String) -> void:
	if not TYPESTORE.TYPES.has(newType):
		return
	# 当前属性的枚举选项
	var _options: Array = []
	if typeStore != null:
		_options = typeStore.OptionsFor(tableId, fieldKey, mapKey)
		typeStore.SetEntry(tableId, fieldKey, mapKey, newType, _options)
	# 类型切换后调整的值条数
	var _changed := ConvertMapValues(tableId, fieldKey, mapKey, newType, _options)
	UpdateSaveButton()
	UpdateRowTitle()
	InvalidateFindings()
	RebuildForm()
	SetStatus("字段类型 %s.%s.%s = %s，调整 %d 条值；保存后写入 fieldTypes.json（不改 content 的字段名）" % [
		tableId, fieldKey, mapKey, newType, _changed,
	], false)


# 把变更同步到所有配置行的映射值, 返回调整条数
func ConvertMapValues(tableId: String, fieldKey: String, mapKey: String, typeName: String, options: Array) -> int:
	# 目标表的 schema 定义
	var _table := SCHEMA.GetTable(tableId)
	# 目标表的配表数据
	var _data: Variant = store.GetData(tableId)
	if _table.is_empty() or _data == null:
		return 0
	# 调整过的值条数
	var _changed := 0
	if str(_table.get("kind", "")) == SCHEMA.KIND_SINGLE:
		if ConvertRowMap(_data as Dictionary, fieldKey, mapKey, typeName, options):
			_changed = 1
	elif str(_table.get("kind", "")) == SCHEMA.KIND_LIST:
		# 遍历列表表的每一行
		for _row in (_data as Array):
			if _row is Dictionary and ConvertRowMap(_row as Dictionary, fieldKey, mapKey, typeName, options):
				_changed += 1
	if _changed > 0:
		MarkDirty(tableId)
	return _changed


# 转换单行映射表里的一个值, 返回是否有改动
func ConvertRowMap(row: Dictionary, fieldKey: String, mapKey: String, typeName: String, options: Array) -> bool:
	# 该行字段的映射数据
	var _map: Variant = row.get(fieldKey, null)
	if not (_map is Dictionary) or not (_map as Dictionary).has(mapKey):
		return false
	# 修改前的旧值
	var _oldValue: Variant = (_map as Dictionary)[mapKey]
	# 按新类型转换后的值
	var _newValue: Variant = ConvertMapValue(_oldValue, typeName, options)
	if typeof(_newValue) != typeof(_oldValue) or _newValue != _oldValue:
		(_map as Dictionary)[mapKey] = _newValue
		return true
	return false


# 把单个值转换成指定类型
func ConvertMapValue(value: Variant, typeName: String, options: Array) -> Variant:
	match typeName:
		"string":
			return str(value)
		"int":
			if value is int:
				return value
			if value is float:
				return int(roundf(float(value)))
			# 整型分支兼容整数字符串与浮点字符串
			if value is String and str(value).strip_edges().is_valid_int():
				return int(str(value).strip_edges())
			if value is String and str(value).strip_edges().is_valid_float():
				return int(roundf(float(str(value).strip_edges())))
			return 0
		"float":
			if value is int or value is float:
				return float(value)
			if value is String and str(value).strip_edges().is_valid_float():
				# 浮点分支兼容数字字符串并转入枚举分支
				return float(str(value).strip_edges())
			return 0.0
		"enum":
			# 待转换值的文本形式
			var _text := str(value)
			if options.has(_text):
				return _text
			if not options.is_empty():
				return str(options[0])
			return _text
		_:
			return value


# 把整数显示成不带小数点的文本
func FormatInt(value: Variant) -> String:
	if value is int:
		return str(value)
	if value is float:
		if is_equal_approx(float(value), roundf(float(value))):
			return str(int(roundf(float(value))))
		return str(value)
	if value is String:
		# 去掉首尾空白后的文本
		var _text := str(value).strip_edges()
		if _text.is_valid_float() and is_equal_approx(float(_text), roundf(float(_text))):
			return str(int(roundf(float(_text))))
	return str(value)


# 解析逗号分隔的选项文本, 去重保序
func ParseOptions(text: String) -> Array:
	# 解析后的选项列表
	var _result: Array = []
	# 已出现过的选项集合
	var _seen: Dictionary = {}
	# 按中英文逗号切分选项
	for _raw in text.replace("，", ",").split(",", false):
		# 当前选项去掉首尾空白
		var _token := _raw.strip_edges()
		if _token.is_empty() or _seen.has(_token):
			continue
		_seen[_token] = true
		_result.append(_token)
	return _result


# 构建采集产出字段的编辑控件
func BuildGatherOutputsField(row: Dictionary, field: Dictionary) -> void:
	# 字段键名
	var _key := str(field.get("key", ""))
	# 引用的物品表 id
	var _target := str(field.get("ref", "items"))
	# 当前字段的引用条目
	var _entries := RefEntriesFor(field)
	# 引用筛选条件
	var _filter: Dictionary = field.get("refFilter", {}) if field.has("refFilter") else {}
	# 采集产出子编辑器实例
	var _editor := GATHEROUTPUTSEDITOR.new()
	# 物品候选项列表
	var _candidates := PickerCandidates(_target, _filter, str(field.get("refKey", "")))
	# 字段额外配置的候选项
	var _extra: Variant = field.get("extraCandidates", [])
	if _extra is Array:
		# 遍历额外候选项
		for _rawExtra in (_extra as Array):
			if _rawExtra is Dictionary:
				_candidates.append({
					"key": str((_rawExtra as Dictionary).get("key", "")),
					"id": "", "tag": "",
					"label": str((_rawExtra as Dictionary).get("label", "")),
					"row": {},
				})
	_editor.Setup(row, _entries.get("ids", []), _entries.get("labels", []), {
		# 传入候选与跳转回调, 绑定变更事件并加入表单
		"candidates": _candidates,
		"jump": func(pickedKey: String) -> void: JumpToRef(_target, pickedKey),
	})
	_editor.Changed.connect(func(values: Array) -> void:
		if not binding:
			SetFieldValue(row, _key, values)
	)
	fieldControls[_key] = _editor
	AddFormRow(field, _editor)


## 合成盒类型格 -- 结构化列表 (类型/子类/品质要求/阈值), 选项直接取自物品表 schema, 避免两处词表.
func BuildCraftComponentsField(row: Dictionary, field: Dictionary) -> void:
	# 字段键名, 默认 components
	var _key := str(field.get("key", "components"))
	# 合成盒类型格子编辑器实例
	var _editor := CRAFTCOMPONENTSEDITOR.new()
	_editor.Setup(row, ItemsFieldOptions("category"), {
		"equipment": ItemsFieldOptions("equipType"),
		"material": ItemsFieldOptions("materialType"),
		"rune": ItemsFieldOptions("runeType"),
	})
	_editor.Changed.connect(func(values: Array) -> void:
		if not binding:
			SetFieldValue(row, _key, values)
	# 绑定合成材料变更事件并注册控件
	)
	fieldControls[_key] = _editor
	AddFormRow(field, _editor)


## 结构化单对象 -- 字段表描述子字段, 下拉/引用都走候选表; 未声明的键原样保留.
func BuildStructField(row: Dictionary, field: Dictionary) -> void:
	# 字段键名
	var _key := str(field.get("key", ""))
	# 子字段定义列表
	var _specs: Array = field.get("fields", []) if field.get("fields") is Array else []
	# 结构化对象编辑器实例
	var _editor := STRUCTEDITOR.new()
	_editor.Setup(row.get(_key, {}), _specs, {
		"mode": "single",
		"candidates": StructCandidates(_specs),
	})
	_editor.Changed.connect(func(value: Variant) -> void:
		if not binding:
			SetFieldValue(row, _key, value))
	fieldControls[_key] = _editor
	# 结构化单对象控件加入表单
	AddStackedRow(field, _editor)


## 天赋节点网格 -- 一行一个激活等级加 5 格节点, 右侧添加/删除.
func BuildTalentGridField(row: Dictionary, field: Dictionary) -> void:
	# 字段键名
	var _key := str(field.get("key", ""))
	# 天赋节点网格编辑器实例
	var _editor := TALENTGRIDEDITOR.new()
	# 天赋节点候选项列表
	var _candidates := PickerCandidates(str(field.get("ref", "talentNodes")), {}, str(field.get("refKey", "")))
	_editor.Setup(row.get(_key, []), _candidates)
	_editor.Changed.connect(func(value: Variant) -> void:
		if not binding:
			SetFieldValue(row, _key, value))
	fieldControls[_key] = _editor
	AddStackedRow(field, _editor)


## 结构化对象列表 -- 一行一条, 添加/删除按钮; 子字段同样支持下拉与引用.
func BuildStructListField(row: Dictionary, field: Dictionary) -> void:
	# 字段键名
	var _key := str(field.get("key", ""))
	# 子字段定义列表
	var _specs: Array = field.get("fields", []) if field.get("fields") is Array else []
	# 结构化对象列表编辑器实例
	var _editor := STRUCTEDITOR.new()
	_editor.Setup(row.get(_key, []), _specs, {
		"mode": "list",
		"itemLabel": str(field.get("itemLabel", "项")),
		"rowLayout": bool(field.get("rowLayout", false)),
		"candidates": StructCandidates(_specs),
	})
	_editor.Changed.connect(func(value: Variant) -> void:
		if not binding:
			# 结构化列表变更回写并加入表单
			SetFieldValue(row, _key, value))
	fieldControls[_key] = _editor
	AddStackedRow(field, _editor)


# 收集结构化字段用到的候选表
func StructCandidates(specs: Array) -> Dictionary:
	# 输出字典, 目标表 id 到候选列表
	var _out: Dictionary = {}
	CollectStructCandidates(specs, _out)
	return _out


# 递归收集结构化字段里的引用候选
func CollectStructCandidates(specs: Array, out: Dictionary) -> void:
	# 遍历子字段定义
	for _raw in specs:
		if not (_raw is Dictionary):
			continue
		# 当前子字段定义字典
		var _spec: Dictionary = _raw
		# 当前子字段类型
		var _type := str(_spec.get("type", ""))
		if _type == "ref":
			# 引用的目标表 id
			var _target := str(_spec.get("ref", ""))
			if not _target.is_empty() and not out.has(_target):
				# 引用筛选条件
				var _filter: Dictionary = _spec.get("refFilter", {}) if _spec.get("refFilter") is Dictionary else {}
				out[_target] = PickerCandidates(_target, _filter, str(_spec.get("refKey", "")))
		elif _type == "recipe":
			if not out.has("recipe"):
				out["recipe"] = RecipeCandidates()
		# 子字段嵌套的字段列表
		var _fields: Variant = _spec.get("fields", [])
		if _fields is Array:
			CollectStructCandidates(_fields, out)


## 传授列表的配方候选 -- 全部配方表; 键为 tag 到名称 (与运行期 find recipe 一致).
func RecipeCandidates() -> Array:
	# 配方候选项结果列表
	var _out: Array = []
	# 需要扫描的配方表 id 列表
	var _tables: Array = ["alchemyRecipes", "forgeRecipes", "tailorRecipes",
		"talismanRecipes", "synthRecipes", "enchantRecipes", "craftRecipes"]
	# 配方表编号到制作分类名称的映射 .
	var _doorNames: Dictionary = {}
	# 制作分类配置数据 .
	var _doors: Variant = store.GetData("craftDoors")
	if _doors is Array:
		# 遍历制作分类条目 .
		for _raw in (_doors as Array):
			if not (_raw is Dictionary):
				continue
			# 当前制作分类条目字典 .
			var _door: Dictionary = _raw
			# 制作分类对应的配方表编号 .
			var _tableName := str(_door.get("table", "")).strip_edges()
			if _tableName.is_empty():
				continue
			_doorNames[_tableName] = str(_door.get("name", _door.get("id", "")))
			if not _tables.has(_tableName):
				_tables.append(_tableName)
	# 遍历全部配方表
	for _tableName in _tables:
		# 当前配方表的行数据
		var _rows: Variant = store.GetData(_tableName)
		if not (_rows is Array):
			continue
		# 当前配方表对应的制作分类名称前缀 .
		var _prefix := str(_doorNames.get(_tableName, ""))
		# 遍历配方表的每一行
		for _rawRow in (_rows as Array):
			if not (_rawRow is Dictionary):
				continue
			# 当前配方行字典
			var _recipe: Dictionary = _rawRow
			# 配方身份键, 优先 tag
			var _recipeKey := str(_recipe.get("tag", "")).strip_edges()
			if _recipeKey.is_empty():
				_recipeKey = str(_recipe.get("name", "")).strip_edges()
			if _recipeKey.is_empty():
				continue
			# 配方显示名称
			var _label := str(_recipe.get("name", _recipeKey))
			if not _prefix.is_empty():
				_label += "（%s）" % _prefix
			_out.append({
				"key": _recipeKey,
				"id": _recipe.get("id", ""),
				"tag": str(_recipe.get("tag", "")),
				"label": _label,
				"row": _recipe,
			# 收束配方候选项并返回列表
			})
	return _out


## 从物品表 schema 的枚举字段取选项 (value/label 对).
func ItemsFieldOptions(key: String) -> Array:
	# 物品表的 schema 定义
	var _table := SCHEMA.GetTable("items")
	# 遍历物品表的字段分组
	for _group in _table.get("groups", []):
		if not (_group is Dictionary):
			continue
		# 遍历分组里的每个字段
		for _f in (_group as Dictionary).get("fields", []):
			if not (_f is Dictionary) or str((_f as Dictionary).get("key", "")) != key:
				continue
			# 枚举选项的 value 与 label 对列表
			var _out: Array = []
			# 遍历枚举选项
			for _opt in (_f as Dictionary).get("options", []):
				_out.append([SCHEMA.OptionRawValue(_opt), SCHEMA.OptionLabel(_opt)])
			return _out
	return []


## 角色下拉候选 -- key/id/tag/名称 都能搜 (QuestTargetPicker 的候选形状).
func HeroPickCandidates() -> Array:
	# 角色表的 schema 定义
	var _table := SCHEMA.GetTable("heroes")
	# 角色候选项结果列表
	var _out: Array = []
	# 遍历角色表的引用行
	for _entry in RefRows("heroes"):
		# 当前角色行数据
		var _row: Dictionary = _entry.get("row", {})
		if _row.is_empty():
			continue
		# 当前角色的身份键
		var _key := SCHEMA.RowId(_table, _row)
		if _key.is_empty():
			continue
		# 当前角色的显示名称
		var _display := SCHEMA.RowName(_table, _row)
		_out.append({
			"key": _key,
			"id": str(_row.get("id", "")),
			"tag": str(_row.get("tag", "")),
			"label": _display if not _display.is_empty() else _key,
		})
	return _out


## 队长 -- 可输入 id/tag/名称 定位的下拉, 带 "转到".
func BuildHeroPickField(row: Dictionary, field: Dictionary) -> void:
	# 字段键名
	var _key := str(field.get("key", ""))
	# 角色可搜索选择器
	var _picker := QUESTTARGETPICKER.new()
	_picker.Setup(HeroPickCandidates(), str(row.get(_key, "")))
	_picker.SetJumpEnabled(true)
	_picker.Picked.connect(func(pickedKey: String) -> void:
		if not binding:
			SetFieldValue(row, _key, pickedKey))
	_picker.JumpRequested.connect(func(pickedKey: String) -> void:
		if not pickedKey.is_empty():
			JumpToRef("heroes", pickedKey))
	# 注册队长选择器并加入表单
	fieldControls[_key] = _picker
	AddStackedRow(field, _picker)


## 队员列表 -- 每行一个同样的角色下拉加删除; 底部添加按钮.
func BuildHeroPickListField(row: Dictionary, field: Dictionary) -> void:
	# 字段键名
	var _key := str(field.get("key", ""))
	# 队员列表外层容器
	var _block := VBoxContainer.new()
	_block.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_block.add_theme_constant_override("separation", 3)
	# 队员行容器
	var _list := VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_block.add_child(_list)
	fieldControls[_key] = _block
	# 向队员列表追加一行的闭包
	var _addRow := func(value: String) -> void:
		# 当前队员编辑行
		var _line := HBoxContainer.new()
		_line.add_theme_constant_override("separation", 4)
		# 当前队员的角色选择器
		var _picker := QUESTTARGETPICKER.new()
		_picker.Setup(HeroPickCandidates(), value)
		_picker.SetJumpEnabled(true)
		# 删除当前队员的按钮
		var _remove := Button.new()
		_remove.text = "×"
		_line.add_child(_picker)
		_line.add_child(_remove)
		_list.add_child(_line)
		_picker.JumpRequested.connect(func(pickedKey: String) -> void:
			if not pickedKey.is_empty():
				JumpToRef("heroes", pickedKey))
		_picker.Picked.connect(func(pickedKey: String) -> void:
			# 选择器回写前检查绑定状态
			if binding:
				return
			# 当前队员行的下标
			var _idx := _line.get_index()
			# 当前队员 id 列表
			var _arr: Array = row.get(_key, [])
			if _idx >= 0 and _idx < _arr.size():
				_arr[_idx] = pickedKey
				SetFieldValue(row, _key, _arr))
		_remove.pressed.connect(func() -> void:
			if binding:
				return
			# 当前队员行的下标
			var _idx := _line.get_index()
			# 当前队员 id 列表
			var _arr: Array = row.get(_key, [])
			if _idx >= 0 and _idx < _arr.size():
				_arr.remove_at(_idx)
				SetFieldValue(row, _key, _arr)
			_list.remove_child(_line)
			_line.queue_free())
	# 当前字段的队员 id 值
	var _values: Variant = row.get(_key, [])
	if _values is Array:
		# 遍历已有队员 id
		for _raw in _values:
			_addRow.call(str(_raw))
	# 添加队员按钮
	var _add := Button.new()
	_add.text = "+ 添加队员"
	_add.pressed.connect(func() -> void:
		if binding:
			return
		# 当前队员 id 列表
		var _arr: Array = row.get(_key, [])
		_arr.append("")
		SetFieldValue(row, _key, _arr)
		_addRow.call(""))
	_block.add_child(_add)
	AddStackedRow(field, _block)


## 数量范围 -- 一排 [最小] 到 [最大]; 只有队员模式为随机时显示.
func BuildIntRangeField(row: Dictionary, field: Dictionary) -> void:
	# 字段配置的最小与最大字段名
	var _keys: Array = field.get("keys", ["memberMin", "memberMax"])
	# 最小值的字段名
	var _loKey := str(_keys[0]) if _keys.size() > 0 else "memberMin"
	# 最大值的字段名
	var _hiKey := str(_keys[1]) if _keys.size() > 1 else "memberMax"
	# 范围字段外层容器
	var _block := VBoxContainer.new()
	_block.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# 范围字段的标题标签
	var _label := Label.new()
	_label.text = SCHEMA.FieldLabel(field)
	_label.tooltip_text = SCHEMA.FieldHint(field)
	_block.add_child(_label)
	# 最小值与最大值输入行
	var _line := HBoxContainer.new()
	_line.add_theme_constant_override("separation", 6)
	# 允许的最小数量
	var _minValue := float(field.get("minValue", field.get("min", 0)))
	# 允许的最大数量
	var _maxValue := float(field.get("maxValue", field.get("max", 8)))
	# 最小值输入框
	var _lo := SpinBox.new()
	_lo.min_value = _minValue
	_lo.max_value = _maxValue
	_lo.step = 1.0
	_lo.value = float(row.get(_loKey, int(_minValue)))
	# 范围分隔符标签
	var _dash := Label.new()
	_dash.text = "-"
	# 最大值输入框
	var _hi := SpinBox.new()
	_hi.min_value = _minValue
	_hi.max_value = _maxValue
	_hi.step = 1.0
	_hi.value = float(row.get(_hiKey, int(_maxValue)))
	_line.add_child(_lo)
	_line.add_child(_dash)
	_line.add_child(_hi)
	_block.add_child(_line)
	# 把范围值写回行数据的闭包
	var _commit := func() -> void:
		if binding:
			return
		# 当前最小值
		var _a := int(_lo.value)
		# 校正后的最大值, 不小于最小值
		var _b := maxi(_a, int(_hi.value))
		_hi.set_value_no_signal(float(_b))
		SetFieldValue(row, _loKey, _a)
		SetFieldValue(row, _hiKey, _b)
	_lo.value_changed.connect(func(v: float) -> void: _commit.call())
	_hi.value_changed.connect(func(v: float) -> void: _commit.call())
	# 队员模式下拉控件
	var _modeCtl := fieldControls.get("memberMode", null) as OptionButton
	# 同步范围字段显隐的闭包
	var _syncVisible := func() -> void:
		if _modeCtl == null:
			_block.visible = true
			return
		# 当前是否为随机数量模式
		var _isRandom := false
		if _modeCtl.selected >= 0:
			# 当前选中模式的元数据
			var _meta: Variant = _modeCtl.get_item_metadata(_modeCtl.selected)
			_isRandom = str(_meta) == "random" or _modeCtl.get_item_text(_modeCtl.selected).contains("随机")
		_block.visible = _isRandom
	if _modeCtl != null:
		_modeCtl.item_selected.connect(func(i: int) -> void: _syncVisible.call())
	_syncVisible.call()
	form.add_child(_block)


# 构建任务目标/条件/奖励条目编辑区
func BuildQuestEntriesField(row: Dictionary, field: Dictionary, mode: String) -> void:
	# 字段键名
	var _key := str(field.get("key", ""))
	# 任务条目子编辑器实例
	var _editor := QUESTENTRIESEDITOR.new()
	_editor.Setup(row, mode, QuestCandidates(), {
		"jump": func(tableId: String, pickedKey: String) -> void:
			JumpToRef(tableId, pickedKey),
	})
	_editor.Changed.connect(func(values: Array) -> void:
		if not binding:
			SetFieldValue(row, _key, values)
	)
	# 注册任务条目编辑器, 奖励模式用折叠区块
	fieldControls[_key] = _editor
	if mode == QUESTENTRIESEDITOR.MODE_REWARDS:
		AddCollapsibleRewardsBlock(field, _editor)
	else:
		AddStackedRow(field, _editor)


## 任务奖励整块折叠 -- 标题行常显, 收起时隐藏提示, 奖励行和添加按钮, 只留条数.
func AddCollapsibleRewardsBlock(field: Dictionary, editor: Control) -> void:
	# 可折叠奖励区块容器
	var _block := VBoxContainer.new()
	_block.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_block.add_theme_constant_override("separation", 2)
	# 奖励区块标题行
	var _header := HBoxContainer.new()
	_header.add_theme_constant_override("separation", 6)
	# 字段标题标签
	var _label := Label.new()
	_label.text = SCHEMA.FieldLabel(field)
	_label.tooltip_text = SCHEMA.FieldHint(field)
	_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header.add_child(_label)
	# 奖励条数标签
	var _count := Label.new()
	_count.name = "RewardsCount"
	_count.add_theme_font_size_override("font_size", 11)
	_count.add_theme_color_override("font_color", COLOR_MUTED)
	_header.add_child(_count)
	# 折叠与展开按钮
	var _fold := Button.new()
	_fold.name = "FoldRewards"
	_fold.text = "−"
	_fold.flat = true
	_fold.custom_minimum_size = Vector2(26, 0)
	_fold.tooltip_text = "折叠任务奖励"
	_fold.add_theme_font_size_override("font_size", 16)
	_header.add_child(_fold)
	_block.add_child(_header)
	# 奖励内容容器
	var _body := VBoxContainer.new()
	_body.name = "RewardsBody"
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 2)
	editor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_child(editor)
	# 字段提示文字
	var _hintText := SCHEMA.FieldHint(field)
	if not _hintText.is_empty():
		# 提示文字标签
		var _hint := Label.new()
		_hint.text = _hintText
		_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_hint.add_theme_font_size_override("font_size", 11)
		_hint.add_theme_color_override("font_color", COLOR_MUTED)
		_body.add_child(_hint)
	_block.add_child(_body)
	# 刷新奖励条数的闭包
	var _refreshCount := func() -> void:
		# 当前奖励总条数
		var _total := int(editor.call("EntryCount"))
		if _body.visible:
			_count.text = "%d 条" % _total
		else:
			_count.text = "%d 条（已折叠）" % _total
	_fold.pressed.connect(func() -> void:
		# 当前是否处于展开状态
		var _collapsing := _body.visible
		_body.visible = not _collapsing
		_fold.text = "+" if _collapsing else "−"
		_fold.tooltip_text = "展开任务奖励" if _collapsing else "折叠任务奖励"
		_refreshCount.call()
	)
	editor.Changed.connect(func(values: Array) -> void: _refreshCount.call())
	_refreshCount.call()
	form.add_child(_block)


## 任务字段的候选项 -- 敌人 / 物品 / 角色 / 技能 / 心法 / 天赋, 带 id 与 tag 两种别名.
func QuestCandidates() -> Dictionary:
	# 候选结果字典
	var _result: Dictionary = {}
	# 遍历需要提供候选的表 id
	for _tableId in ["enemies", "items", "heroes", "skills", "heartMethods", "talents"]:
		# 当前表的 schema 定义
		var _table := SCHEMA.GetTable(_tableId)
		# 当前表的候选列表
		var _candidates: Array = []
		# 遍历当前表的引用行
		for _entry in RefRows(_tableId):
			# 当前行数据
			var _row: Dictionary = _entry.get("row", {})
			if _row.is_empty():
				continue
			# 当前行的身份键
			var _key := SCHEMA.RowId(_table, _row)
			if _key.is_empty():
				continue
			# 当前行的显示名称
			var _display := SCHEMA.RowName(_table, _row)
			# 候选项显示文字
			var _label := _key if _display.is_empty() else _display
			# 当前行的 id 文本
			var _rowId := str(_row.get(str(_table.get("idKey", "id")), "")).strip_edges()
			# 当前行的 tag 文本
			var _rowTag := str(_row.get(str(_table.get("tagKey", "tag")), "")).strip_edges()
			# 可用于搜索的别名列表
			var _aliases: Array = []
			# 遍历 id, tag 与身份键
			for _rawAlias in [_rowId, _rowTag, _key]:
				# 当前别名的文本
				var _alias := str(_rawAlias).strip_edges()
				if not _alias.is_empty() and not _aliases.has(_alias):
					_aliases.append(_alias)
			_candidates.append({
				"key": _key,
				"label": _label,
				"id": _rowId,
				"tag": _rowTag,
				"aliases": _aliases,
			# 收束候选字典并记录到结果表
			})
		_result[_tableId] = _candidates
	return _result


# 构建 JSON 字段的多行编辑控件
func BuildJsonField(row: Dictionary, field: Dictionary) -> void:
	# 字段键名
	var _key := str(field.get("key", ""))
	# JSON 多行输入框
	var _edit := TextEdit.new()
	_edit.custom_minimum_size = Vector2(0, float(field.get("minHeight", 96)))
	_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_edit.add_theme_font_size_override("font_size", 12)
	# 字段当前值
	var _value: Variant = row.get(_key, null)
	binding = true
	_edit.text = JSON.stringify(_value, "  ", false) if _value != null else ""
	binding = false
	# JSON 格式错误提示标签
	var _error := MakeErrorLabel()
	# JSON 字段的校验记录
	var _entry := {
		"row": row,
		"key": _key,
		"edit": _edit,
		"error": _error,
		"expect": str(field.get("expect", "")),
		"initial": _edit.text,
		"valid": true,
	}
	# 记录 JSON 字段并绑定失焦与输入事件
	jsonFields.append(_entry)
	_edit.focus_exited.connect(func() -> void:
		ApplyJsonEntry(_entry)
	)
	_edit.text_changed.connect(func() -> void:
		if not binding:
			_error.text = ""
			_error.hide()
			_entry["valid"] = true
	# 输入变化后清错并注册 JSON 控件
	)
	fieldControls[_key] = _edit
	# JSON 编辑区外层容器
	var _box := VBoxContainer.new()
	_box.add_child(_edit)
	_box.add_child(_error)
	# JSON 应用时机提示文字
	var _applyHint := Label.new()
	_applyHint.text = "失焦或保存时应用；非法 JSON 会阻止离开当前记录。"
	_applyHint.add_theme_font_size_override("font_size", 11)
	_applyHint.add_theme_color_override("font_color", COLOR_MUTED)
	_box.add_child(_applyHint)
	AddStackedRow(field, _box)


## 图标/立绘 -- 只显示选中的图片本身 (缩略图按钮), 不再摆路径文本; 点击换图.
func BuildImageField(row: Dictionary, field: Dictionary) -> void:
	# 字段键名
	var _key := str(field.get("key", ""))
	# 图片字段类型
	var _type := str(field.get("type", ""))
	# 当前图片路径
	var _value := str(row.get(_key, ""))
	# 图片缩略图按钮
	var _thumb := Button.new()
	_thumb.custom_minimum_size = Vector2(64, 64)
	_thumb.expand_icon = true
	_thumb.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# 当前图片的预览纹理
	var _texture := LoadPreviewTexture(_type, _value)
	if _texture != null:
		_thumb.icon = _texture
		_thumb.tooltip_text = "点击更换图片\n" + _value
	else:
		_thumb.text = "选图"
		_thumb.tooltip_text = "点击选择图片" if _value.is_empty() \
			else "点击更换图片\n当前文件找不到：" + _value
	_thumb.pressed.connect(func() -> void:
		# 点击缩略图打开选图对话框并注册控件
		OpenImageDialog(_type, _key, row)
	)
	fieldControls[_key] = _thumb
	AddFormRow(field, _thumb)


## 未登记字段不显示 -- 数据里多余的键保存时原样保留, 界面不再列出.
func BuildExtraFields(_table: Dictionary, _row: Dictionary) -> void:
	return


# 向表单追加一行标签加控件
func AddFormRow(field: Dictionary, control: Control) -> void:
	# 流式 -- 面板拖窄到放不下 "标签加控件" 时, 控件折到下一行占满宽度,
	# 而不是横向溢出把控件右半边挤出可视区.
	var _line := HFlowContainer.new()
	_line.add_theme_constant_override("h_separation", 6)
	_line.add_theme_constant_override("v_separation", 4)
	# 字段标签
	var _label := Label.new()
	_label.text = SCHEMA.FieldLabel(field)
	_label.custom_minimum_size = Vector2(130, 0)
	_label.tooltip_text = SCHEMA.FieldHint(field)
	_line.add_child(_label)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_line.add_child(control)
	form.add_child(_line)
	if not SCHEMA.FieldHint(field).is_empty():
		# 字段提示文字标签
		var _hint := Label.new()
		_hint.text = SCHEMA.FieldHint(field)
		_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_hint.add_theme_font_size_override("font_size", 11)
		_hint.add_theme_color_override("font_color", COLOR_MUTED)
		form.add_child(_hint)


# 向表单追加一段上下排列的标签与控件
func AddStackedRow(field: Dictionary, control: Control) -> void:
	# 字段标签
	var _label := Label.new()
	_label.text = SCHEMA.FieldLabel(field)
	_label.tooltip_text = SCHEMA.FieldHint(field)
	form.add_child(_label)
	control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	form.add_child(control)
	if not SCHEMA.FieldHint(field).is_empty():
		# 字段提示文字标签
		var _hint := Label.new()
		_hint.text = SCHEMA.FieldHint(field)
		_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_hint.add_theme_font_size_override("font_size", 11)
		_hint.add_theme_color_override("font_color", COLOR_MUTED)
		form.add_child(_hint)


# 生成默认隐藏的字段错误提示标签
func MakeErrorLabel() -> Label:
	# 错误提示标签实例
	var _label := Label.new()
	_label.add_theme_color_override("font_color", COLOR_ERROR)
	_label.add_theme_font_size_override("font_size", 11)
	_label.visible = false
	_label.text = ""
	return _label


# 把字段新值写回行数据并同步状态
func SetFieldValue(row: Dictionary, key: String, value: Variant) -> void:
	if binding:
		return
	if row.has(key) and typeof(row[key]) == typeof(value) and row[key] == value:
		return
	row[key] = value
	# 当前表的 schema 定义
	var _table := SCHEMA.GetTable(currentTableId)
	# 列表表的身份键 -- tag 优先, tag 留空时是 name; 改了哪个都要同步 current row id,
	# 否则后续 current row() 找不到行, 表现为 "无法编辑, 无法删除".
	var _listTable := str(_table.get("kind", "")) == SCHEMA.KIND_LIST
	# 表配置的 tag 字段名
	var _tagKey := str(_table.get("tagKey", "tag"))
	if _listTable and key == _tagKey:
		# tag 清空时身份退回名称, 再退回行号, 不能停在旧 tag 上.
		var _tagIdentity := str(value).strip_edges()
		if _tagIdentity.is_empty():
			_tagIdentity = SCHEMA.RowName(_table, row)
		if _tagIdentity.is_empty():
			_tagIdentity = str(row.get(str(_table.get("idKey", "id")), ""))
		SyncIdentityKey(_tagIdentity)
	if key == str(_table.get("nameKey", "")):
		RetitleCurrentListEntry()
		if _listTable and str(row.get(_tagKey, "")).strip_edges().is_empty():
			# 用名称作身份键的文本
			var _nameIdentity := str(value).strip_edges()
			if _nameIdentity.is_empty():
				_nameIdentity = str(row.get(str(_table.get("idKey", "id")), ""))
			SyncIdentityKey(_nameIdentity)
	UpdateRowTitle()
	MarkDirty()
	# 有 visible if 依赖这个字段的 (物品类别到装备类型/材料类型/符文类型, 战斗物品类型到范围字段...),
	# 改完延迟重建表单, 让条件字段即时显示/隐藏.
	if HasVisibleIfDependents(_table, key):
		call_deferred("RebuildForm")
	# 触发方式/双半径是画布圈的参数 -- 表单里改完立刻同步画布.
	if key == "trigger" or key == "interactRange" or key == "clickRange":
		SyncInteractCanvas()


## 这张表里是否有字段的 visible if 依赖给定键 (决定改值后要不要重建表单).
func HasVisibleIfDependents(table: Dictionary, key: String) -> bool:
	# 遍历表里的字段分组
	for _group in table.get("groups", []):
		if not (_group is Dictionary):
			continue
		# 遍历分组里的字段
		for _field in _group.get("fields", []):
			if not (_field is Dictionary):
				continue
			# 字段的显示条件
			var _condition: Variant = _field.get("visibleIf", null)
			if _condition is Dictionary and str((_condition as Dictionary).get("key", "")) == key:
				return true
			if _condition is Array:
				# 遍历数组条件里的规则
				for _rawRule in (_condition as Array):
					if _rawRule is Dictionary and str((_rawRule as Dictionary).get("key", "")) == key:
						return true
	return false


## 身份键被改名后, 把 current row id, 列表项和 "新建" 标记一起迁到新键.
func SyncIdentityKey(rawValue: String) -> void:
	# 去掉首尾空白的新身份键
	var _newId := rawValue.strip_edges()
	# 修改前的旧身份键
	var _oldId := currentRowId
	if _newId.is_empty() or _newId == _oldId:
		return
	# 旧身份键在列表中的下标
	var _index := listIds.find(_oldId)
	currentRowId = _newId
	if _index >= 0:
		listIds[_index] = _newId
	if newIds.has(currentTableId):
		# 当前表的本次新建标记集合
		var _marks: Dictionary = newIds[currentTableId]
		if _marks.has(_oldId):
			_marks.erase(_oldId)
			_marks[_newId] = true
	RetitleCurrentListEntry()


## 兜底对账 -- current row id 指向已不存在的旧键时, 按列表选中项纠正.
func ReconcileCurrentRowId() -> void:
	if rowList == null or currentRowId.is_empty():
		return
	# 当前表的 schema 定义
	var _table := SCHEMA.GetTable(currentTableId)
	if str(_table.get("kind", "")) != SCHEMA.KIND_LIST:
		return
	if CurrentRow() is Dictionary:
		return
	# 列表当前选中的下标列表
	var _selected := rowList.get_selected_items()
	if _selected.is_empty():
		return
	# 首个选中项的下标
	var _index: int = _selected[0]
	if _index >= 0 and _index < listIds.size():
		currentRowId = str(listIds[_index])


# 把当前行的触发参数同步到交互画布
func SyncInteractCanvas() -> void:
	if interactCanvas == null or not is_instance_valid(interactCanvas):
		return
	# 当前行数据
	var _row: Variant = CurrentRow()
	if not (_row is Dictionary):
		return
	# 当前行字典, 已确认类型
	var _data: Dictionary = _row
	interactCanvas.SetTrigger(str(_data.get("trigger", SHAPETABLES.TRIGGER_DEFAULT)))
	interactCanvas.SetRanges(
		float(_data.get("interactRange", SHAPETABLES.INTERACT_RANGE_DEFAULT)),
		float(_data.get("clickRange", SHAPETABLES.CLICK_RANGE_DEFAULT)))
	interactCanvas.CommitShape()
	if interactRefresh.is_valid():
		interactRefresh.call()


# 读取当前选中的一行数据
func CurrentRow() -> Variant:
	# 当前表的 schema 定义
	var _table := SCHEMA.GetTable(currentTableId)
	# 当前表的配表数据
	var _data: Variant = store.GetData(currentTableId)
	if _table.is_empty() or _data == null:
		return null
	if str(_table.get("kind", "")) == SCHEMA.KIND_SINGLE:
		return _data
	if str(_table.get("kind", "")) == SCHEMA.KIND_DICT:
		if _data is Dictionary:
			return (_data as Dictionary).get(currentRowId, null)
		return null
	# 遍历列表表的每一行
	for _row in (_data as Array):
		if _row is Dictionary and SCHEMA.RowId(_table, _row) == currentRowId:
			return _row
	return null


# ==================== JSON / 数字 / 引用 ====================

func ApplyJsonEntry(Entry: Dictionary) -> bool:
	# JSON 文本框当前内容
	var _text: String = str((Entry["edit"] as TextEdit).text)
	if _text == str(Entry.get("initial", "")):
		(Entry["error"] as Label).text = ""
		(Entry["error"] as Label).hide()
		Entry["valid"] = true
		return true
	# JSON 解析器
	var _parsed := JSON.new()
	# 解析结果错误码
	var _err := _parsed.parse(_text)
	if _err != OK:
		(Entry["error"] as Label).text = "JSON 解析失败（第 %d 行）：%s" % [_parsed.get_error_line(), _parsed.get_error_message()]
		(Entry["error"] as Label).show()
		Entry["valid"] = false
		return false
	# 解析出的 JSON 数据
	var _value: Variant = _parsed.data
	# 期望的 JSON 顶层类型
	var _expect := str(Entry.get("expect", ""))
	if _expect == "array" and not (_value is Array):
		(Entry["error"] as Label).text = "这里需要 JSON 数组"
		(Entry["error"] as Label).show()
		Entry["valid"] = false
		return false
	if _expect == "object" and not (_value is Dictionary):
		(Entry["error"] as Label).text = "这里需要 JSON 对象"
		(Entry["error"] as Label).show()
		# 期望对象类型不符时显示错误并失败返回
		Entry["valid"] = false
		return false
	# 所属行数据
	var _row: Dictionary = Entry["row"]
	# 字段键名
	var _key: String = str(Entry["key"])
	# 修改前的旧 JSON 文本
	var _oldText := JSON.stringify(_row.get(_key, null), "", false)
	_row[_key] = _value
	(Entry["error"] as Label).text = ""
	(Entry["error"] as Label).hide()
	Entry["valid"] = true
	Entry["initial"] = _text
	if JSON.stringify(_value, "", false) != _oldText:
		MarkDirty()
	return true


# 校验并应用全部 JSON 字段, 有错则阻止离开
func FlushJsonFields() -> bool:
	# 第一个非法 JSON 输入框
	var _firstInvalid: TextEdit = null
	# 遍历当前表单的 JSON 字段记录
	for _entry in jsonFields:
		if not ApplyJsonEntry(_entry):
			if _firstInvalid == null:
				_firstInvalid = _entry["edit"] as TextEdit
	if _firstInvalid != null:
		_firstInvalid.grab_focus()
		SetStatus("有 JSON 字段解析失败，先修正红色的那一项", true)
		return false
	return true


# 判断当前表单能否离开, 先校验 JSON 与非法输入
func CanLeaveForm() -> bool:
	ReconcileCurrentRowId()
	if not FlushJsonFields():
		return false
	if not invalidControls.is_empty():
		# 第一条非法输入记录
		var _first: Dictionary = invalidControls.values()[0]
		# 非法输入对应的控件
		var _control: Variant = _first.get("control")
		if _control is Control and is_instance_valid(_control):
			(_control as Control).grab_focus()
		SetStatus("有未完成的输入：" + str(_first.get("message", "请先修正")), true)
		return false
	return true


# 标记字段输入非法并显示错误
func MarkInvalid(key: String, message: String, control: Variant, error: Label) -> void:
	invalidControls[key] = {"message": message, "control": control}
	if error != null:
		error.text = message
		error.show()


# 清除字段非法标记和错误提示
func ClearInvalid(key: String, error: Label) -> void:
	invalidControls.erase(key)
	if error != null:
		error.text = ""
		error.hide()


# 重命名映射字典的键并保持顺序
func RenameMapKey(map: Dictionary, oldKey: String, newKey: String) -> void:
	# 重建后的映射字典
	var _rebuilt: Dictionary = {}
	# 遍历原映射的键
	for _key in map.keys():
		if str(_key) == oldKey:
			_rebuilt[newKey] = map[_key]
		else:
			_rebuilt[_key] = map[_key]
	map.clear()
	# 按重建后的顺序回填映射
	for _key in _rebuilt.keys():
		map[_key] = _rebuilt[_key]


# 解析数字文本, 返回成功标记与值或错误
func ParseNumber(text: String) -> Dictionary:
	# 去掉首尾空白后的文本
	var _trimmed := text.strip_edges()
	if _trimmed.is_empty():
		return {"ok": false, "error": "数值为空"}
	if _trimmed.is_valid_int():
		return {"ok": true, "value": int(_trimmed)}
	if _trimmed.is_valid_float():
		return {"ok": true, "value": float(_trimmed)}
	return {"ok": false, "error": "不是数字：" + _trimmed}


# 把数字格式化成文本
func FormatNumber(value: Variant) -> String:
	if value is int:
		return str(value)
	if value is float:
		return str(value)
	return str(value)


# 生成引用 id 列表的简短预览
func IdsPreview(ids: Array) -> String:
	if ids.is_empty():
		return "（空）"
	# 预览片段列表
	var _parts: Array = []
	# 最多取前五项做预览
	for _index in range(mini(ids.size(), 5)):
		_parts.append(str(ids[_index]))
	# 用逗号拼接后的预览文本
	var _text := ", ".join(_parts)
	if ids.size() > 5:
		_text += " …"
	return _text


# 读取目标表的引用 id 与显示文字
func RefEntries(target: String) -> Dictionary:
	# 目标表的引用索引
	var _index: Dictionary = store.RefIndex().get(target, {})
	# 引用 id 列表
	var _ids: Array = []
	# 引用显示文字列表
	var _labels: Array = []
	# 遍历引用索引的键
	for _id in _index.keys():
		# 当前引用 id
		var _refId := str(_id)
		# 当前引用显示名称
		var _name := str(_index[_id])
		_ids.append(_refId)
		_labels.append(_refId if _name.is_empty() or _name == _refId else "%s  ·  %s" % [_refId, _name])
	return {"ids": _ids, "labels": _labels}


# 切换到引用目标表并选中对应行
func JumpToRef(target: String, refId: String) -> void:
	if SCHEMA.GetTable(target).is_empty():
		SetStatus("目标表不在数据编辑器里：" + target, true)
		return
	if not CanLeaveForm():
		return
	SelectTable(target)
	if not SelectRowById(refId):
		SetStatus("目标表里找不到记录：" + refId, true)
	# 找到目标行时提示已跳转
	else:
		SetStatus("已转到 %s / %s" % [target, refId], false)


# 读取目标表的引用行, 支持筛选与键覆盖
func RefRows(target: String, filter: Dictionary = {}, keyOverride: String = "") -> Array:
	# 目标表的 schema 定义
	var _table := SCHEMA.GetTable(target)
	# 目标表的配表数据
	var _data: Variant = store.GetData(target)
	# 引用条目结果列表
	var _entries: Array = []
	if _table.is_empty() or _data == null:
		return _entries
	# 目标表的存储类型
	var _kind := str(_table.get("kind", ""))
	if _kind == SCHEMA.KIND_DICT:
		# 遍历字典表的池名
		for _key in (_data as Dictionary).keys():
			_entries.append({"id": _key, "key": str(_key), "label": str(_key), "row": {}})
		return _entries
	if _kind == SCHEMA.KIND_SINGLE:
		# 单例表的身份键
		var _singleId := SCHEMA.RowId(_table, _data)
		if _singleId.is_empty():
			return _entries
		# 单例表的显示名称
		var _singleName := SCHEMA.RowName(_table, _data)
		_entries.append({"id": _singleId, "key": _singleId, "label": _singleId if _singleName.is_empty() else "%s  ·  %s" % [_singleId, _singleName], "row": _data})
		return _entries
	# 默认的 id 字段名
	var _idKey := str(_table.get("idKey", "id"))
	if not keyOverride.is_empty():
		_idKey = keyOverride
	# 遍历列表表的每一行
	for _rawRow in (_data as Array):
		if not (_rawRow is Dictionary):
			continue
		# 当前行字典, 已确认类型
		var _row: Dictionary = _rawRow
		# 当前行是否满足全部筛选条件
		var _matched := true
		# 遍历筛选条件
		for _filterKey in filter.keys():
			if str(_row.get(str(_filterKey), "")) != str(filter[_filterKey]):
				_matched = false
				break
		if not _matched:
			continue
		# 当前行的原始 id 值
		var _rawId: Variant = _row.get(_idKey, "")
		# 当前行的身份键文本
		var _key := str(_rawId)
		if _key.is_empty():
			continue
		# 当前行的显示名称
		var _name := SCHEMA.RowName(_table, _row)
		_entries.append({
			"id": _rawId,
			"key": _key,
			"label": _key if _name.is_empty() else "%s  ·  %s" % [_key, _name],
			"row": _row,
		})
	return _entries


# 打开引用多选弹出面板
func OpenRefPopup(target: String, key: String, row: Dictionary, field: Dictionary) -> void:
	if refPopup == null:
		BuildRefPopup()
	# 引用筛选条件
	var _filter: Dictionary = field.get("refFilter", {}) if field.has("refFilter") else {}
	# 引用条目列表
	var _entries := RefRows(target, _filter, str(field.get("refKey", "")))
	refPopupTarget = {"target": target, "key": key, "row": row, "field": field, "entries": _entries}
	refPopupExclude = currentRowId if target == currentTableId else ""
	refPopupTitle.text = "选择%s（可搜索，可多选）" % str(field.get("label", "引用"))
	binding = true
	refPopupSearch.text = ""
	binding = false
	RefreshRefPopupList()
	refPopup.popup_centered(Vector2i(460, 560))


# 按搜索词刷新引用面板的候选列表
func RefreshRefPopupList() -> void:
	if refPopupList == null:
		return
	# 遍历并回收旧的候选控件
	for _child in refPopupList.get_children():
		refPopupList.remove_child(_child)
		_child.queue_free()
	refPopupChecks.clear()
	# 当前引用选择的目标信息
	var _target: Dictionary = refPopupTarget
	# 目标字段所属的行数据
	var _row: Variant = _target.get("row")
	if not (_row is Dictionary):
		return
	# 目标字段的键名
	var _key := str(_target.get("key", ""))
	# 当前已选的引用值
	var _current: Variant = (_row as Dictionary).get(_key, [])
	# 当前已选的引用 id 列表
	var _currentIds: Array = _current if _current is Array else []
	# 搜索关键字, 统一转小写
	var _query := refPopupSearch.text.strip_edges().to_lower()
	# 已经生成过候选的键集合
	var _known: Dictionary = {}
	# 遍历候选条目
	for _rawEntry in _target.get("entries", []):
		# 当前候选条目字典
		var _entry: Dictionary = _rawEntry
		# 当前候选条目的键
		var _entryKey := str(_entry.get("key", ""))
		if _entryKey == refPopupExclude:
			continue
		# 当前候选条目的显示文字
		var _label := str(_entry.get("label", _entryKey))
		if not _query.is_empty() and not _label.to_lower().contains(_query) and not _entryKey.to_lower().contains(_query):
			continue
		# 当前候选是否已选中
		var _selected := false
		# 遍历当前已选引用 id
		for _rawId in _currentIds:
			if str(_rawId) == _entryKey:
				_selected = true
				break
		# 当前候选的勾选框
		var _check := CheckBox.new()
		_check.text = _label
		_check.button_pressed = _selected
		refPopupList.add_child(_check)
		refPopupChecks.append({"id": _entry.get("id"), "key": _entryKey, "check": _check})
		_known[_entryKey] = true
	# 遍历当前已选引用 id, 补上缺失项
	for _rawId in _currentIds:
		# 当前缺失的引用键
		var _missingKey := str(_rawId)
		if _known.has(_missingKey) or _missingKey == refPopupExclude:
			continue
		# 缺失引用项的勾选框
		var _check := CheckBox.new()
		_check.text = "（缺失）" + _missingKey
		_check.button_pressed = true
		refPopupList.add_child(_check)
		refPopupChecks.append({"id": _rawId, "key": _missingKey, "check": _check})
	if refPopupChecks.is_empty():
		# 没有候选时的占位标签
		var _empty := Label.new()
		_empty.text = "没有可选项" if _query.is_empty() else "没有匹配项"
		_empty.add_theme_color_override("font_color", COLOR_MUTED)
		refPopupList.add_child(_empty)


# 首次构建引用多选弹出面板
func BuildRefPopup() -> void:
	refPopup = PopupPanel.new()
	refPopup.name = "RefPicker"
	add_child(refPopup)
	# 弹出面板的主纵向容器
	var _box := VBoxContainer.new()
	_box.name = "VBox"
	_box.add_theme_constant_override("separation", 6)
	refPopup.add_child(_box)
	refPopupTitle = Label.new()
	refPopupTitle.text = "选择引用（可多选）"
	_box.add_child(refPopupTitle)
	refPopupSearch = LineEdit.new()
	refPopupSearch.placeholder_text = "搜索 ID / 名称"
	# 搜索框内容变化时刷新候选并加入面板
	refPopupSearch.text_changed.connect(func(text: String) -> void:
		RefreshRefPopupList()
	)
	_box.add_child(refPopupSearch)
	# 候选列表滚动容器
	var _scroll := ScrollContainer.new()
	_scroll.name = "Scroll"
	_scroll.custom_minimum_size = Vector2(440, 420)
	_box.add_child(_scroll)
	refPopupList = VBoxContainer.new()
	refPopupList.name = "List"
	refPopupList.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(refPopupList)
	# 底部确定与取消按钮行
	var _buttons := HBoxContainer.new()
	_box.add_child(_buttons)
	# 确定按钮
	var _ok := Button.new()
	_ok.text = "确定"
	_ok.pressed.connect(ConfirmRefPopup)
	_buttons.add_child(_ok)
	# 取消按钮
	var _cancel := Button.new()
	_cancel.text = "取消"
	_cancel.pressed.connect(func() -> void:
		refPopup.hide()
	)
	_buttons.add_child(_cancel)


# 确认引用面板的勾选结果并写回字段
func ConfirmRefPopup() -> void:
	# 当前引用选择的目标信息
	var _target: Dictionary = refPopupTarget
	# 目标字段所属的行数据
	var _row: Variant = _target.get("row")
	if not (_row is Dictionary):
		refPopup.hide()
		return
	# 新的引用 id 结果列表
	var _result: Array = []
	# 遍历面板里的每个勾选项
	for _entry in refPopupChecks:
		# 当前勾选框控件
		var _check: CheckBox = _entry.get("check")
		if _check != null and _check.button_pressed:
			_result.append(_entry.get("id", ""))
	# 目标字段的键名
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


# 把相对内容路径解析成工程内的绝对路径
static func ContentAbs(rel: String) -> String:
	# 遍历内容路径前缀
	for _prefix in CONTENT_ROOTS:
		if rel.begins_with(_prefix):
			return str(CONTENT_ROOTS[_prefix]) + rel.trim_prefix(_prefix)
	return "res://Assets/" + rel


# 加载字段的预览纹理, 支持图标与立绘
func LoadPreviewTexture(type: String, value: String) -> Texture2D:
	# 去掉首尾空白的资源名
	var _name := value.strip_edges()
	if _name.is_empty():
		return null
	# 候选资源路径列表
	var _candidates: Array = []
	if type == "icon":
		# 图标可能使用的三种扩展名
		for _ext in [".svg", ".png", ".webp"]:
			_candidates.append("res://Assets/Resources/Texture/icons/%s%s" % [_name, _ext])
	else:
		if _name.begins_with("res://"):
			_candidates.append(_name)
		else:
			_candidates.append(ContentAbs(_name))
	# 遍历候选资源路径
	for _path in _candidates:
		# 当前候选资源路径文本
		var _resourcePath := str(_path)
		if ResourceLoader.exists(_resourcePath):
			# 加载后的资源对象
			var _resource: Variant = load(_resourcePath)
			if _resource is Texture2D:
				return _resource as Texture2D
		if FileAccess.file_exists(_resourcePath):
			# 从磁盘读取的图片对象
			var _image := Image.load_from_file(_resourcePath)
			if _image != null and not _image.is_empty():
				return ImageTexture.create_from_image(_image)
	return null


# 打开图片选择文件对话框
func OpenImageDialog(type: String, key: String, row: Dictionary) -> void:
	if fileDialog == null:
		fileDialog = EditorFileDialog.new()
		fileDialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
		fileDialog.access = EditorFileDialog.ACCESS_RESOURCES
		fileDialog.add_filter("*.svg, *.png, *.webp, *.jpg, *.jpeg", "图片")
		fileDialog.file_selected.connect(OnImageFileSelected)
		add_child(fileDialog)
	imageTarget = {"type": type, "key": key, "row": row}
	# 按字段类型设置初始目录并弹出文件框
	fileDialog.current_dir = "res://Assets/Resources/Texture/icons" if type == "icon" else "res://Assets/Resources/Texture"
	fileDialog.popup_centered_ratio(0.6)


# 图片文件选中后写回字段路径
func OnImageFileSelected(path: String) -> void:
	# 当前图片选择的目标信息
	var _target: Dictionary = imageTarget
	# 目标字段所属的行数据
	var _row: Variant = _target.get("row")
	if not (_row is Dictionary):
		return
	# 写回字段的相对路径值
	var _value := ""
	if str(_target.get("type", "")) == "icon":
		_value = path.get_file().get_basename()
	else:
		# 立绘资源根目录
		var _textureRoot := "res://Assets/Resources/Texture/"
		if not path.begins_with(_textureRoot):
			SetStatus("图片必须放在 Assets/Resources/Texture 目录内：" + path, true)
			return
		_value = "art/" + path.trim_prefix(_textureRoot)
	(_row as Dictionary)[str(_target.get("key", ""))] = _value
	MarkDirty()
	RebuildForm()


# ==================== 规则表（关系） ====================

## 规则表的表头说明。
func AxisRuleIntro() -> String:
	return "关系库：每个 NPC 对每个对象各存一份感受值。下面每条「行为」是一个单元 —— " \
		+ "发生这件事时，各感受（好感 / 信任 / 恐惧 / 怨气）各增减多少。" \
		+ "感受本身的取值范围、初始值和衰减速度在下方折叠的「感受维度」里改。" \
		+ "行为树里读 relation.好感（对社交目标 target.npc 的值）来决策。"


## 规则表里「感受维度」的说法。
func RuleAxisWord() -> String:
	return "维度"


## 规则表里「行为」的说法。
func RuleEventWord() -> String:
	return "行为"


## 主区标题：行为 -> 感受。
func RuleEventSectionTitle() -> String:
	return "行为 → 感受"


## 附区标题：感受维度定义（默认折叠）。
func RuleAxisSectionTitle(count: int) -> String:
	return "感受维度（%d 条，点开可改范围与衰减）" % count


## 规则表页签：axis = 感受维度(参数), events = 行为(数据)。
func RuleAxisTabLabel(count: int) -> String:
	return "感受维度（参数 · %d）" % count


## 行为页签标签。
func RuleEventTabLabel(count: int) -> String:
	return "%s（数据 · %d）" % [RuleEventWord(), count]


## 把表单滚动到第 index 个子节点（下一帧布局算完再滚, 不用 await 也能生效）。
func ScrollToFormChild(index: int) -> void:
	if formScroll == null or form == null:
		return
	var _target: Control = form.get_child(clampi(index, 0, maxi(form.get_child_count() - 1, 0))) as Control
	if _target == null:
		return
	# 等布局完成后再按位置滚动
	ScrollToControl.call_deferred(_target)


## 滚到表单里最新的一张卡片（添加数据后调用）：等两帧布局与弹窗关闭都结束后再重取卡片。
func ScrollToNewestCard() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if form == null:
		return
	# 卡片总是挂在添加按钮之前, 找最后一张卡片（重建后要重新取引用）
	for _i in range(form.get_child_count() - 1, -1, -1):
		var _child := form.get_child(_i) as Control
		if _child is PanelContainer:
			ScrollToControl(_child)
			return


## 真正执行滚动：控件挂到表单里才拿得到正确坐标。
func ScrollToControl(target: Control) -> void:
	if formScroll == null or not is_instance_valid(target) or not is_instance_valid(formScroll):
		return
	if not target.is_inside_tree():
		return
	formScroll.scroll_vertical = int(target.position.y)


## 可折叠分区：标题行（带 +/-）常显, 内容默认收起。返回内容容器, 往里 add_child。
func AddCollapsibleSection(title: String, expanded: bool) -> VBoxContainer:
	# 标题按钮, 点一下展开/收起
	var _toggle := Button.new()
	_toggle.text = ("− " if expanded else "+ ") + title
	_toggle.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_toggle.add_theme_font_size_override("font_size", 13)
	form.add_child(_toggle)
	# 内容容器
	var _box := VBoxContainer.new()
	_box.add_theme_constant_override("separation", 4)
	_box.visible = expanded
	form.add_child(_box)
	# 点击切换显隐
	_toggle.pressed.connect(func() -> void:
		_box.visible = not _box.visible
		_toggle.text = ("− " if _box.visible else "+ ") + title)
	return _box


## 读规则表里某条轴的中文名，没配回退轴名。
func AxisRuleLabel(fileName: String, axis: String) -> String:
	# 规则表里的轴定义段
	var _axes: Variant = store.GetData(fileName.get_basename())
	if _axes is Dictionary:
		var _axisTable: Variant = (_axes as Dictionary).get("axes", null)
		if _axisTable is Dictionary and (_axisTable as Dictionary).has(axis):
			var _def: Variant = (_axisTable as Dictionary)[axis]
			if _def is Dictionary:
				return str((_def as Dictionary).get("label", axis))
	return axis


## 事件的中文名：先查当前规则表的 labels 段（本库专用事件名），再查参数表 emotionEvents，都没有就用 id。
func EventLabel(eventId: String) -> String:
	# 当前规则表里的专用中文名
	var _table: Variant = store.GetData(currentTableId)
	if _table is Dictionary:
		var _labels: Variant = (_table as Dictionary).get("labels", null)
		if _labels is Dictionary and (_labels as Dictionary).has(eventId):
			return str((_labels as Dictionary)[eventId])
	return str(EmotionEventLabels().get(eventId, eventId))


## 事件中文名总表：当前规则表的 labels 段优先, 其余从参数表 emotionEvents 补。
func EventNameTable() -> Dictionary:
	var _out: Dictionary = EmotionEventLabels().duplicate()
	var _table: Variant = store.GetData(currentTableId)
	if _table is Dictionary:
		var _labels: Variant = (_table as Dictionary).get("labels", null)
		if _labels is Dictionary:
			for _key in (_labels as Dictionary).keys():
				_out[str(_key)] = str((_labels as Dictionary)[_key])
	return _out


## 情绪事件中文名表, 来自 Addons/AiGraph/paramSchema.json 的 emotionEvents.
func EmotionEventLabels() -> Dictionary:
	var _path := "res://Addons/AiGraph/paramSchema.json"
	if not FileAccess.file_exists(_path):
		return {}
	var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(_path))
	if not (_parsed is Dictionary):
		return {}
	var _events: Variant = (_parsed as Dictionary).get("emotionEvents", null)
	return _events if _events is Dictionary else {}


## 值轴规则表专用表单：轴列表（名字 / 中文名 / 上下限 / 初始 / 衰减 / 方向 / 删除）
## 加事件矩阵（事件名 + 每轴一个数值 + 删除）。全部是控件操作, 不手写 JSON。
## 数据形状与运行时一致: {axes: {轴: {label,min,max,initial,decayPerMinute,decayMode}}, events: {事件: {轴: 增量}}}。
func BuildAxisRuleForm(table: Dictionary) -> void:
	# 当前表的配置数据
	var _data: Variant = store.GetData(currentTableId)
	if not (_data is Dictionary):
		AddPlaceholder("规则表读取失败")
		return
	# 规则表数据字典
	var _rules: Dictionary = _data
	# 轴定义段
	if not (_rules.get("axes", null) is Dictionary):
		_rules["axes"] = {}
	# 事件段
	if not (_rules.get("events", null) is Dictionary):
		_rules["events"] = {}
	# 轴定义字典
	var _axes: Dictionary = _rules["axes"]
	# 事件字典
	var _events: Dictionary = _rules["events"]
	# 初始关系段只有关系库规则表有（键为 持有者>对象，值各轴初值）
	var _hasSeeds := currentTableId == "valueAxes"
	var _seeds: Dictionary = {}
	if _hasSeeds:
		if not (_rules.get("seeds", null) is Dictionary):
			_rules["seeds"] = {}
		_seeds = _rules["seeds"]

	# 页签固定在底栏最左：感受(参数) / 行为(数据) / 初始关系(数据), 一次只显示一个
	var _tabGroup := ButtonGroup.new()
	var _axisTab := ShapeModeButton(RuleAxisTabLabel(_axes.size()), _tabGroup, ruleTab == "axis")
	var _eventTab := ShapeModeButton(RuleEventTabLabel(_events.size()), _tabGroup,
		ruleTab != "axis" and not (_hasSeeds and ruleTab == "seeds"))
	_axisTab.tooltip_text = "感受的维度：有哪些、取值范围、初始值、衰减速度（参数）"
	_eventTab.tooltip_text = RuleEventWord() + "：发生这件事时各感受增减多少（数据）"
	_axisTab.pressed.connect(func() -> void:
		ruleTab = "axis"
		RebuildForm())
	_eventTab.pressed.connect(func() -> void:
		ruleTab = "events"
		RebuildForm())
	formFooter.add_child(_axisTab)
	formFooter.add_child(_eventTab)
	if _hasSeeds:
		var _seedTab := ShapeModeButton("初始关系（数据 · %d）" % _seeds.size(), _tabGroup,
			ruleTab == "seeds")
		_seedTab.tooltip_text = "每个角色对某个对象的初始关系值；没列出的按各轴初始值"
		_seedTab.pressed.connect(func() -> void:
			ruleTab = "seeds"
			RebuildForm())
		formFooter.add_child(_seedTab)
	# 底栏右侧留白把添加按钮推到右边
	var _spacer := Control.new()
	_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	formFooter.add_child(_spacer)

	if ruleTab == "axis":
		# 感受区：维度定义 + 添加
		if _axes.is_empty():
			AddPlaceholder("（还没有" + RuleAxisWord() + "）点下面「添加" + RuleAxisWord() + "」")
		for _rawAxis in _axes.keys():
			var _axisName := str(_rawAxis)
			var _def: Dictionary = _axes[_axisName] if _axes[_axisName] is Dictionary else {}
			BuildAxisRow(form, _axes, _axisName, _def)
		var _addAxis := Button.new()
		_addAxis.text = "添加" + RuleAxisWord()
		_addAxis.size_flags_horizontal = Control.SIZE_SHRINK_END
		_addAxis.pressed.connect(func() -> void:
			if binding:
				return
			AskText("添加" + RuleAxisWord(), "中文名（例如：体力）", "", func(text: String) -> void:
				var _label := text.strip_edges()
				if _label.is_empty():
					return
				var _key := SCHEMA.UniqueId("axis", _axes.keys())
				_axes[_key] = {"label": _label, "min": 0, "max": 100, "initial": 0,
					"decayPerMinute": 0.0, "decayMode": "down", "decay": true}
				MarkDirty()
				UpdateSaveButton()
				RebuildForm()
				# 滚到新加的维度卡片
				ScrollToNewestCard()))
		formFooter.add_child(_addAxis)
	elif _hasSeeds and ruleTab == "seeds":
		BuildSeedRows(_seeds, _axes)
	else:
		# 行为区：每条行为对各感受的增减 + 添加
		if _events.is_empty():
			AddPlaceholder("（还没有" + RuleEventWord() + "）点下面「添加" + RuleEventWord() + "」")
		for _rawEvent in _events.keys():
			var _eventName := str(_rawEvent)
			var _deltas: Dictionary = _events[_eventName] if _events[_eventName] is Dictionary else {}
			BuildEventRow(_events, _axes, _eventName, _deltas)
		var _addEvent := Button.new()
		_addEvent.text = "添加" + RuleEventWord()
		_addEvent.size_flags_horizontal = Control.SIZE_SHRINK_END
		_addEvent.pressed.connect(func() -> void:
			if binding:
				return
			AskEventPick(_events))
		formFooter.add_child(_addEvent)


## 初始关系页（关系库规则表）：仿 F10 的三栏图编辑器。
## 左：NPC 列表（点一个成为原NPC）；中：可缩放画布（原NPC 固定不可拖 + 关系节点可拖, 节点内下拉选 NPC, 自动连线）；
## 右：点关系节点后出现纵向参数面板, 编辑「原NPC → 关系节点」这条初始关系各轴数值；选中节点按 Del 删除。
func BuildSeedRows(seeds: Dictionary, axes: Dictionary) -> void:
	# 旧画布/下拉引用作废（RebuildForm 重建时旧控件已释放）
	seedPicks.clear()
	seedCanvas = null
	seedWorld = null
	seedNpcList = null
	seedDetailBox = null
	# 角色范围名单：受控角色 / NPC / 怪与精英统一用名字当身份键，都能当原对象或关系对象
	var _npcLabels: Dictionary = {}
	var _npcIds: Array = []
	for _rawRole in ROLE_SCOPE.Roles():
		var _role: Dictionary = _rawRole
		var _rkey := str(_role.get("key", "")).strip_edges()
		if _rkey.is_empty():
			continue
		_npcLabels[_rkey] = str(_role.get("label", _rkey))
		if not _npcIds.has(_rkey):
			_npcIds.append(_rkey)
	# seeds 里出现但不在名单里的持有者补到末尾（不丢旧数据；旧数据用显示名查不到时保留原键）
	for _rawKey in seeds.keys():
		var _pairKey := str(_rawKey)
		var _sepAt := _pairKey.find(">")
		var _holder := _pairKey if _sepAt < 0 else _pairKey.substr(0, _sepAt)
		if not _holder.is_empty() and not _npcIds.has(_holder):
			_npcIds.append(_holder)
	# 当前原NPC 不在候选里时默认选第一个
	if not _npcIds.has(seedNpcId):
		seedNpcId = str(_npcIds[0]) if not _npcIds.is_empty() else ""
		seedSelectedTarget = ""
		seedZoom = 1.0
		seedPan = Vector2.ZERO
	# 每条初始关系的值统一成字典
	for _rawKey in seeds.keys():
		var _pairKey := str(_rawKey)
		if not (seeds[_pairKey] is Dictionary):
			seeds[_pairKey] = {}
	# 原NPC 的关系节点（对象 id, 按 seeds 顺序）
	var _targets: Array = SeedTargetsOf(seedNpcId)
	if not seedSelectedTarget.is_empty() and not _targets.has(seedSelectedTarget):
		seedSelectedTarget = ""
	# 关系节点默认摆位：右侧一列竖排（拖过的用 seedNodePos 里的位置）
	var _startY := -float(maxi(_targets.size() - 1, 0)) * SEED_NODE_GAP * 0.5
	for _i in range(_targets.size()):
		var _pairKey := seedNpcId + ">" + str(_targets[_i])
		if not seedNodePos.has(_pairKey):
			seedNodePos[_pairKey] = Vector2(SEED_NODE_X, _startY + float(_i) * SEED_NODE_GAP)

	# 三栏根容器（撑满表单剩余高度）
	var _root := HBoxContainer.new()
	_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_root.add_theme_constant_override("separation", 6)
	form.add_child(_root)

	# 左栏：纵向 NPC 列表
	var _left := VBoxContainer.new()
	_left.custom_minimum_size = Vector2(104, 0)
	_left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var _leftTitle := Label.new()
	_leftTitle.text = "NPC"
	_leftTitle.add_theme_color_override("font_color", COLOR_MUTED)
	_left.add_child(_leftTitle)
	seedNpcList = ItemList.new()
	seedNpcList.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	seedNpcList.size_flags_vertical = Control.SIZE_EXPAND_FILL
	seedNpcList.item_selected.connect(OnSeedNpcPicked)
	_left.add_child(seedNpcList)
	for _rawId in _npcIds:
		var _npcId := str(_rawId)
		var _label := str(_npcLabels.get(_npcId, "未知：" + _npcId))
		seedNpcList.add_item(_label)
		seedNpcList.set_item_metadata(seedNpcList.item_count - 1, _npcId)
		seedNpcList.set_item_tooltip(seedNpcList.item_count - 1,
			"%s（%d 个关系）" % [_label, SeedTargetsOf(_npcId).size()])
		if _npcId == seedNpcId:
			seedNpcList.select(seedNpcList.item_count - 1)
	_root.add_child(_left)

	# 中栏：添加节点按钮 + 可缩放画布
	var _mid := VBoxContainer.new()
	_mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_mid.add_theme_constant_override("separation", 4)
	var _midHead := HBoxContainer.new()
	_midHead.add_theme_constant_override("separation", 4)
	var _midHint := Label.new()
	_midHint.text = "点节点看参数；选中按 Del 删除"
	_midHint.add_theme_font_size_override("font_size", 11)
	_midHint.add_theme_color_override("font_color", COLOR_MUTED)
	_midHint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_midHint.clip_text = true
	_midHint.tooltip_text = "滚轮缩放 / 中键拖拽平移（拖空白也可平移）；拖动关系节点摆位；原NPC 固定不可拖；选中关系节点按 Delete 删除"
	_midHead.add_child(_midHint)
	var _addNode := Button.new()
	_addNode.text = "添加节点"
	_addNode.tooltip_text = "给原NPC添加一个关系节点（节点内下拉选人物表里的 NPC，同一个 NPC 不能重复）"
	_addNode.pressed.connect(OnSeedAddNode)
	_midHead.add_child(_addNode)
	_mid.add_child(_midHead)
	seedCanvas = Control.new()
	seedCanvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	seedCanvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	seedCanvas.custom_minimum_size = Vector2(250, 240)
	seedCanvas.clip_contents = true
	seedCanvas.mouse_filter = Control.MOUSE_FILTER_STOP
	seedCanvas.draw.connect(DrawSeedCanvas)
	seedCanvas.gui_input.connect(OnSeedCanvasInput)
	seedCanvas.resized.connect(OnSeedCanvasResized)
	_mid.add_child(seedCanvas)
	# 世界层：节点/连线/下拉都在这一层, 缩放时整层一起缩（节点不会粘在一起）
	seedWorld = Control.new()
	seedWorld.mouse_filter = Control.MOUSE_FILTER_IGNORE
	seedWorld.draw.connect(DrawSeedWorld)
	seedCanvas.add_child(seedWorld)
	# 每个关系节点上的 NPC 下拉（挂世界层, 跟着节点一起缩放）
	for _rawTarget in _targets:
		var _target := str(_rawTarget)
		var _pick := NpcPickOption(_npcLabels, _target)
		_pick.fit_to_longest_item = false
		_pick.clip_text = true
		_pick.tooltip_text = "关系节点选哪个 NPC（人物表）"
		_pick.item_selected.connect(func(index: int) -> void:
			OnSeedTargetPicked(_target, _pick, index))
		_pick.gui_input.connect(func(event: InputEvent) -> void:
			if event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
				SelectSeedNode(_target))
		seedWorld.add_child(_pick)
		seedPicks[_target] = _pick
	_root.add_child(_mid)

	# 右栏：关系参数纵向面板
	var _right := VBoxContainer.new()
	_right.custom_minimum_size = Vector2(140, 0)
	_right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_right.add_theme_constant_override("separation", 4)
	var _rightTitle := Label.new()
	_rightTitle.text = "关系参数"
	_rightTitle.add_theme_color_override("font_color", COLOR_MUTED)
	_right.add_child(_rightTitle)
	var _rightScroll := ScrollContainer.new()
	_rightScroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rightScroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_right.add_child(_rightScroll)
	seedDetailBox = VBoxContainer.new()
	seedDetailBox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	seedDetailBox.add_theme_constant_override("separation", 4)
	_rightScroll.add_child(seedDetailBox)
	_root.add_child(_right)
	RefreshSeedDetail()
	# 等布局算完再摆下拉位置并重画画布
	RefreshSeedCanvasView.call_deferred()


# 初始关系页：原NPC 的关系节点（对象 id, 按 seeds 顺序）
func SeedTargetsOf(holder: String) -> Array:
	var _out: Array = []
	if holder.is_empty():
		return _out
	var _data: Variant = store.GetData(currentTableId)
	if not (_data is Dictionary):
		return _out
	var _seeds: Variant = (_data as Dictionary).get("seeds", null)
	if not (_seeds is Dictionary):
		return _out
	for _rawKey in (_seeds as Dictionary).keys():
		var _pairKey := str(_rawKey)
		var _sepAt := _pairKey.find(">")
		if _sepAt > 0 and _pairKey.substr(0, _sepAt) == holder:
			_out.append(_pairKey.substr(_sepAt + 1))
	return _out


# 初始关系页里的角色显示名（范围名单/人物表查不到回退「未知：id」）
func SeedNpcLabel(npcId: String) -> String:
	if npcId.is_empty():
		return ""
	var _npcMap := NpcLabelMap()
	if _npcMap.has(npcId):
		return str(_npcMap[npcId])
	var _scopeLabel := ROLE_SCOPE.LabelOf(npcId)
	return _scopeLabel if _scopeLabel != npcId else "未知：" + npcId


# 左栏点了一个 NPC：成为原NPC, 清掉选中节点并复位视图
func OnSeedNpcPicked(index: int) -> void:
	if seedNpcList == null or index < 0 or index >= seedNpcList.item_count:
		return
	var _picked := str(seedNpcList.get_item_metadata(index))
	if _picked == seedNpcId:
		return
	seedNpcId = _picked
	seedSelectedTarget = ""
	seedZoom = 1.0
	seedPan = Vector2.ZERO
	# 推迟到帧末再重建：同步重建会把本列表从树上摘掉, ItemList 发完 item_selected 还会在本控件上取鼠标位置, 会报 viewport 为空 .
	call_deferred("RebuildForm")


# 添加节点：给原NPC加一个关系节点, 下拉默认取第一个还没用过的 NPC
func OnSeedAddNode() -> void:
	if binding or seedNpcId.is_empty():
		return
	var _data: Variant = store.GetData(currentTableId)
	if not (_data is Dictionary):
		return
	if not ((_data as Dictionary).get("seeds", null) is Dictionary):
		(_data as Dictionary)["seeds"] = {}
	var _seeds: Dictionary = (_data as Dictionary)["seeds"]
	var _picked := ""
	# 关系节点候选：同一份角色范围名单（受控角色 / NPC / 怪 / 精英, 统一用名字），跳过原对象自己与已有关系
	for _rawRole in ROLE_SCOPE.Roles():
		var _role: Dictionary = _rawRole
		var _npcId := str(_role.get("key", "")).strip_edges()
		if _npcId.is_empty() or _npcId == seedNpcId or _seeds.has(seedNpcId + ">" + _npcId):
			continue
		_picked = _npcId
		break
	if _picked.is_empty():
		SetStatus("人物表里的 NPC 都已经是关系节点了", true)
		return
	var _pairKey := seedNpcId + ">" + _picked
	_seeds[_pairKey] = {}
	# 新节点默认排在列尾
	var _targets := SeedTargetsOf(seedNpcId)
	var _index := _targets.find(_picked)
	var _startY := -float(maxi(_targets.size() - 1, 0)) * SEED_NODE_GAP * 0.5
	seedNodePos[_pairKey] = Vector2(SEED_NODE_X, _startY + float(_index) * SEED_NODE_GAP)
	seedSelectedTarget = _picked
	MarkDirty()
	UpdateSaveButton()
	RebuildForm()


# 关系节点下拉换了 NPC：键 原NPC>旧对象 → 原NPC>新对象, 重名或选到原NPC自己则拒绝
func OnSeedTargetPicked(oldTarget: String, pick: OptionButton, index: int) -> void:
	if binding or seedNpcId.is_empty():
		return
	var _newTarget := str(pick.get_item_metadata(index))
	if _newTarget == oldTarget:
		return
	if _newTarget == seedNpcId:
		SetStatus("关系节点不能选原NPC自己", true)
		RebuildForm()
		return
	var _data: Variant = store.GetData(currentTableId)
	if not (_data is Dictionary):
		return
	var _seeds: Variant = (_data as Dictionary).get("seeds", null)
	if not (_seeds is Dictionary):
		return
	var _oldKey := seedNpcId + ">" + oldTarget
	var _newKey := seedNpcId + ">" + _newTarget
	if (_seeds as Dictionary).has(_newKey):
		SetStatus("关系节点「%s」已存在，不能重复" % SeedNpcLabel(_newTarget), true)
		RebuildForm()
		return
	# 保持顺序重建键
	var _rebuilt: Dictionary = {}
	for _rawKey in (_seeds as Dictionary).keys():
		if str(_rawKey) == _oldKey:
			_rebuilt[_newKey] = (_seeds as Dictionary)[_rawKey]
		else:
			_rebuilt[str(_rawKey)] = (_seeds as Dictionary)[_rawKey]
	(_seeds as Dictionary).clear()
	for _rawKey in _rebuilt.keys():
		(_seeds as Dictionary)[_rawKey] = _rebuilt[_rawKey]
	# 摆位跟着节点走
	if seedNodePos.has(_oldKey):
		seedNodePos[_newKey] = seedNodePos[_oldKey]
		seedNodePos.erase(_oldKey)
	if seedSelectedTarget == oldTarget:
		seedSelectedTarget = _newTarget
	MarkDirty()
	UpdateSaveButton()
	RebuildForm()


# 画布世界坐标 → 画布屏幕坐标：以画布中心为原点, 乘 zoom 加 pan
func SeedGraphPoint(world: Vector2) -> Vector2:
	var _center := seedCanvas.size * 0.5 if seedCanvas != null else Vector2.ZERO
	return _center + seedPan + world * seedZoom


# 原NPC 节点屏幕矩形（固定位, 不可拖；尺寸随 zoom 一起缩）
func SeedSelfScreenRect() -> Rect2:
	return Rect2(SeedGraphPoint(SEED_SELF_WORLD.position), SEED_SELF_WORLD.size * seedZoom)


# 关系节点世界坐标
func SeedNodeWorldPos(target: String) -> Vector2:
	var _world: Variant = seedNodePos.get(seedNpcId + ">" + target, Vector2.ZERO)
	return _world if _world is Vector2 else Vector2.ZERO


# 关系节点屏幕矩形（节点尺寸与位置都随 zoom 缩放）
func SeedNodeScreenRect(target: String) -> Rect2:
	return Rect2(SeedGraphPoint(SeedNodeWorldPos(target)), SEED_NODE_SIZE * seedZoom)


# 命中测试：返回点到的关系节点对象 id（原NPC 不算）
func SeedNodeAt(pos: Vector2) -> String:
	for _rawTarget in SeedTargetsOf(seedNpcId):
		var _target := str(_rawTarget)
		if SeedNodeScreenRect(_target).has_point(pos):
			return _target
	return ""


# 选中一个关系节点：刷新右栏参数面板并重画高亮
func SelectSeedNode(target: String) -> void:
	if target == seedSelectedTarget:
		return
	seedSelectedTarget = target
	RefreshSeedDetail()
	if seedWorld != null:
		seedWorld.queue_redraw()


# 把关系节点上的 NPC 下拉摆到世界层里的节点框里（世界坐标, 顶部 16px 留给拖动条；缩放由世界层整体变换负责）
func LayoutSeedPicks() -> void:
	for _rawTarget in seedPicks.keys():
		var _pick: Variant = seedPicks[_rawTarget]
		if not (_pick is OptionButton) or not is_instance_valid(_pick):
			continue
		(_pick as OptionButton).position = SeedNodeWorldPos(str(_rawTarget)) + Vector2(4, 16)
		(_pick as OptionButton).size = Vector2(SEED_NODE_SIZE.x - 8, SEED_NODE_SIZE.y - 22)


# 世界层整体变换：以画布中心为原点, 乘 zoom 加 pan（位置、尺寸、文字、下拉一起缩）
func UpdateSeedWorldTransform() -> void:
	if seedCanvas == null or seedWorld == null:
		return
	var _center := seedCanvas.size * 0.5
	seedWorld.position = _center + seedPan
	seedWorld.scale = Vector2(seedZoom, seedZoom)


# 重画画布与世界层（节点下拉摆位 + 整体缩放变换）
func RedrawSeedCanvas() -> void:
	LayoutSeedPicks()
	UpdateSeedWorldTransform()
	if seedWorld != null:
		seedWorld.queue_redraw()
	if seedCanvas != null:
		seedCanvas.queue_redraw()


# 延迟刷新入口：等布局算完再重画（延迟调用时画布可能已重建）
func RefreshSeedCanvasView() -> void:
	RedrawSeedCanvas()


# 画布尺寸变化：重画并重摆下拉
func OnSeedCanvasResized() -> void:
	RedrawSeedCanvas()


# 以光标位置为中心缩放画布
func SeedZoomAt(pos: Vector2, newZoom: float) -> void:
	var _z := clampf(newZoom, 0.4, 3.0)
	if seedCanvas == null or is_equal_approx(_z, seedZoom):
		return
	var _center := seedCanvas.size * 0.5
	var _rel := pos - _center - seedPan
	seedPan = pos - _center - _rel * (_z / seedZoom)
	seedZoom = _z
	RedrawSeedCanvas()


# 画布输入：滚轮缩放 / 拖动关系节点 / 拖空白平移 / 中键拖拽平移
func OnSeedCanvasInput(event: InputEvent) -> void:
	if seedCanvas == null:
		return
	if event is InputEventMouseButton:
		var _mb := event as InputEventMouseButton
		if _mb.button_index == MOUSE_BUTTON_WHEEL_UP and _mb.pressed:
			SeedZoomAt(_mb.position, seedZoom * 1.12)
			seedCanvas.accept_event()
		elif _mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and _mb.pressed:
			SeedZoomAt(_mb.position, seedZoom / 1.12)
			seedCanvas.accept_event()
		elif _mb.button_index == MOUSE_BUTTON_MIDDLE:
			# 中键在画布任意位置按下都进入平移，不挑空白或节点
			if _mb.pressed:
				seedDragTarget = ""
				seedPanning = true
				seedDragLast = _mb.position
			else:
				seedPanning = false
			seedCanvas.accept_event()
		elif _mb.button_index == MOUSE_BUTTON_LEFT:
			if _mb.pressed:
				var _hit := SeedNodeAt(_mb.position)
				if not _hit.is_empty():
					# 点关系节点：选中并开始拖拽
					var _changed := _hit != seedSelectedTarget
					seedSelectedTarget = _hit
					seedDragTarget = _hit
					seedDragLast = _mb.position
					if _changed:
						RefreshSeedDetail()
					RedrawSeedCanvas()
				elif SeedSelfScreenRect().has_point(_mb.position):
					# 原NPC 禁止拖拽, 也不从这里起手平移
					pass
				else:
					seedPanning = true
					seedDragLast = _mb.position
			else:
				seedDragTarget = ""
				seedPanning = false
	elif event is InputEventMouseMotion:
		var _mm := event as InputEventMouseMotion
		if not seedDragTarget.is_empty():
			var _pairKey := seedNpcId + ">" + seedDragTarget
			var _world: Vector2 = seedNodePos.get(_pairKey, Vector2.ZERO)
			seedNodePos[_pairKey] = _world + _mm.relative / maxf(seedZoom, 0.01)
			RedrawSeedCanvas()
		elif seedPanning:
			seedPan += _mm.relative
			RedrawSeedCanvas()


# 中键平移在页面输入层接：落在节点下拉等子控件上时也不被控件吃掉
func _input(event: InputEvent) -> void:
	if not is_inside_tree() or not visible:
		return
	if currentTableId != "valueAxes" or ruleTab != "seeds":
		return
	if seedCanvas == null or not is_instance_valid(seedCanvas) or not seedCanvas.is_visible_in_tree():
		return
	if event is InputEventMouseButton:
		var _mb := event as InputEventMouseButton
		if _mb.button_index != MOUSE_BUTTON_MIDDLE:
			return
		if _mb.pressed:
			if seedCanvas.get_global_rect().has_point(_mb.position):
				seedMiddlePan = true
				seedDragTarget = ""
				seedDragLast = _mb.position
				get_viewport().set_input_as_handled()
		elif seedMiddlePan:
			seedMiddlePan = false
			get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and seedMiddlePan:
		seedPan += (event as InputEventMouseMotion).relative
		RedrawSeedCanvas()
		get_viewport().set_input_as_handled()


# 选中关系节点后按 Delete 删除（输入框里按 Delete 被控件吃掉, 不会走到这里）
func _unhandled_key_input(event: InputEvent) -> void:
	if not is_inside_tree() or not visible:
		return
	if currentTableId != "valueAxes" or ruleTab != "seeds":
		return
	if seedNpcId.is_empty() or seedSelectedTarget.is_empty():
		return
	if event is InputEventKey:
		var _key := event as InputEventKey
		if _key.pressed and not _key.echo and (_key.keycode == KEY_DELETE or _key.physical_keycode == KEY_DELETE):
			DeleteSelectedSeedNode()
			get_viewport().set_input_as_handled()


# 删除当前选中的关系节点（连同它的初始关系一条）
func DeleteSelectedSeedNode() -> void:
	if seedNpcId.is_empty() or seedSelectedTarget.is_empty():
		return
	var _pairKey := seedNpcId + ">" + seedSelectedTarget
	var _data: Variant = store.GetData(currentTableId)
	if _data is Dictionary:
		var _seeds: Variant = (_data as Dictionary).get("seeds", null)
		if _seeds is Dictionary and (_seeds as Dictionary).has(_pairKey):
			(_seeds as Dictionary).erase(_pairKey)
			MarkDirty()
			UpdateSaveButton()
	seedNodePos.erase(_pairKey)
	seedSelectedTarget = ""
	RebuildForm()


# 画布底色与提示（屏幕空间, 不随缩放变）：底色 + 空状态提示 + 缩放读数
func DrawSeedCanvas() -> void:
	if seedCanvas == null:
		return
	var _size := seedCanvas.size
	seedCanvas.draw_rect(Rect2(Vector2.ZERO, _size), Color(0.08, 0.09, 0.12, 1.0), true)
	var _font := ThemeDB.fallback_font
	if seedNpcId.is_empty():
		seedCanvas.draw_string(_font, Vector2(12, 26), "左侧选一个 NPC 作为原NPC", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.7, 0.75, 0.85))
		return
	if SeedTargetsOf(seedNpcId).is_empty():
		seedCanvas.draw_string(_font, Vector2(12, 26), "还没有关系节点，点「添加节点」",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.7, 0.75, 0.85))
	seedCanvas.draw_string(_font, Vector2(8, _size.y - 8), "缩放 %.2f" % seedZoom,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.55, 0.6, 0.7))


# 世界层绘制（世界坐标, 由 seedWorld 的 scale/position 统一缩放平移）：
# 原NPC 固定节点 + 关系节点 + 自动连线（节点上的 NPC 下拉是世界层子控件, 由 LayoutSeedPicks 摆位）
func DrawSeedWorld() -> void:
	if seedWorld == null or seedNpcId.is_empty():
		return
	var _font := ThemeDB.fallback_font
	# 原NPC 节点：固定左侧, 绿框（同 F10 自己节点）
	var _selfRect := Rect2(SEED_SELF_WORLD.position, SEED_SELF_WORLD.size)
	seedWorld.draw_rect(_selfRect, Color(0.18, 0.34, 0.28), true)
	seedWorld.draw_rect(_selfRect, Color(0.45, 0.80, 0.62), false, 1.6)
	seedWorld.draw_string(_font, _selfRect.position + Vector2(6, 19),
		SeedNpcLabel(seedNpcId), HORIZONTAL_ALIGNMENT_LEFT, int(_selfRect.size.x - 10), 12, Color(0.95, 1.0, 0.96))
	seedWorld.draw_string(_font, _selfRect.position + Vector2(6, 38), "原NPC",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.72, 0.88, 0.80))
	# 关系节点 + 连线
	var _data: Variant = store.GetData(currentTableId)
	var _seeds: Variant = (_data as Dictionary).get("seeds", {}) if _data is Dictionary else {}
	for _rawTarget in SeedTargetsOf(seedNpcId):
		var _target := str(_rawTarget)
		var _pairKey := seedNpcId + ">" + _target
		var _rect := Rect2(SeedNodeWorldPos(_target), SEED_NODE_SIZE)
		var _selected := _target == seedSelectedTarget
		# 连线：原NPC 右缘 → 节点左缘（自动连, 无需手动）
		var _from := Vector2(_selfRect.end.x, _selfRect.get_center().y)
		var _to := Vector2(_rect.position.x, _rect.get_center().y)
		var _color := Color(0.95, 0.78, 0.35) if _selected else Color(0.42, 0.52, 0.68)
		seedWorld.draw_line(_from, _to, _color, 2.0 if _selected else 1.4, true)
		# 线中点标绝对值最大的轴数值
		var _row: Dictionary = {}
		if _seeds is Dictionary and (_seeds as Dictionary).get(_pairKey, null) is Dictionary:
			_row = (_seeds as Dictionary)[_pairKey]
		var _main := SeedMainAxis(_row)
		if not _main.is_empty():
			var _mid := (_from + _to) * 0.5
			seedWorld.draw_string(_font, _mid + Vector2(-16, -8),
				"%s %s" % [str(_main["label"]), str(_main["value"])],
				HORIZONTAL_ALIGNMENT_LEFT, -1, 10, _color)
		# 节点底框（下拉子控件画在上面）
		seedWorld.draw_rect(_rect, Color(0.36, 0.30, 0.14) if _selected else Color(0.22, 0.26, 0.34), true)
		seedWorld.draw_rect(_rect, Color(0.95, 0.78, 0.35) if _selected else Color(0.55, 0.62, 0.75), false, 1.2)
		# 顶部拖动条文字
		seedWorld.draw_string(_font, _rect.position + Vector2(6, 13), "关系节点",
			HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.62, 0.66, 0.75))


# 一条初始关系里绝对值最大的轴（连线中点标注用）
func SeedMainAxis(row: Dictionary) -> Dictionary:
	if row.is_empty():
		return {}
	var _bestAxis := ""
	var _bestAbs := 0.0
	for _rawAxis in row.keys():
		var _v := float(row[_rawAxis])
		if absf(_v) > _bestAbs:
			_bestAbs = absf(_v)
			_bestAxis = str(_rawAxis)
	if _bestAxis.is_empty():
		return {}
	var _label := _bestAxis
	var _data: Variant = store.GetData(currentTableId)
	if _data is Dictionary:
		var _axes: Variant = (_data as Dictionary).get("axes", null)
		if _axes is Dictionary and (_axes as Dictionary).get(_bestAxis, null) is Dictionary:
			_label = str(((_axes as Dictionary)[_bestAxis] as Dictionary).get("label", _bestAxis))
	var _value := float(row[_bestAxis])
	var _text := str(int(roundf(_value))) if is_equal_approx(_value, roundf(_value)) else "%.2f" % _value
	return {"label": _label, "value": _text}


# 右栏关系参数面板：选中关系节点后纵向列出各轴数值框, 写回 seeds[原NPC>节点]
func RefreshSeedDetail() -> void:
	if seedDetailBox == null:
		return
	for _child in seedDetailBox.get_children():
		seedDetailBox.remove_child(_child)
		_child.queue_free()
	var _hint := Label.new()
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.add_theme_color_override("font_color", COLOR_MUTED)
	_hint.add_theme_font_size_override("font_size", 12)
	if seedNpcId.is_empty():
		_hint.text = "左侧选一个 NPC 作为原NPC"
		seedDetailBox.add_child(_hint)
		return
	if seedSelectedTarget.is_empty():
		_hint.text = "点画布里的关系节点，调整它与原NPC之间的初始关系值；选中节点按 Del 删除"
		seedDetailBox.add_child(_hint)
		return
	var _data: Variant = store.GetData(currentTableId)
	if not (_data is Dictionary):
		return
	var _seeds: Variant = (_data as Dictionary).get("seeds", null)
	var _axes: Variant = (_data as Dictionary).get("axes", null)
	if not (_seeds is Dictionary) or not (_axes is Dictionary):
		return
	var _pairKey := seedNpcId + ">" + seedSelectedTarget
	if not (_seeds as Dictionary).has(_pairKey):
		return
	if not ((_seeds as Dictionary)[_pairKey] is Dictionary):
		(_seeds as Dictionary)[_pairKey] = {}
	var _row: Dictionary = (_seeds as Dictionary)[_pairKey]
	# 标题：原NPC → 关系节点
	var _title := Label.new()
	_title.text = "%s → %s" % [SeedNpcLabel(seedNpcId), SeedNpcLabel(seedSelectedTarget)]
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	seedDetailBox.add_child(_title)
	# 键名小字
	var _keyHint := Label.new()
	_keyHint.text = _pairKey
	_keyHint.add_theme_font_size_override("font_size", 10)
	_keyHint.add_theme_color_override("font_color", COLOR_MUTED)
	_keyHint.clip_text = true
	seedDetailBox.add_child(_keyHint)
	# 纵向逐轴数值框
	for _rawAxis in (_axes as Dictionary).keys():
		var _axisName := str(_rawAxis)
		var _def: Dictionary = {}
		if (_axes as Dictionary)[_axisName] is Dictionary:
			_def = (_axes as Dictionary)[_axisName]
		seedDetailBox.add_child(RuleValueSpin(str(_def.get("label", _axisName)), _row, _axisName,
			float(_def.get("min", 0.0)), float(_def.get("max", 100.0)),
			float(_def.get("initial", 0.0)), 1.0))


# NPC 下拉框（人物表 + 当前值不在表里时补「未知」项）
func NpcPickOption(npcLabels: Dictionary, npcId: String) -> OptionButton:
	var _pick := OptionButton.new()
	_pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for _key in npcLabels.keys():
		_pick.add_item(str(npcLabels[_key]))
		_pick.set_item_metadata(_pick.item_count - 1, str(_key))
	if not npcLabels.has(npcId):
		_pick.add_item("未知：" + npcId)
		_pick.set_item_metadata(_pick.item_count - 1, npcId)
	for _i in range(_pick.item_count):
		if str(_pick.get_item_metadata(_i)) == npcId:
			_pick.select(_i)
			break
	return _pick


## 知识库表单：知识类别（公共分类）/ 知识条目（公共素材）/ 每个 NPC 的类别→条目索引三页签。
## 数据形状: {types: [{id, name}], knowledge: [{id, typeId, name, text}],
##            knowers: [{id: NPC int id, items: [{typeId, itemId}]}], unknownLine}。
func BuildKnowledgeRuleForm(_table: Dictionary) -> void:
	var _data: Variant = store.GetData(currentTableId)
	if not (_data is Dictionary):
		AddPlaceholder("规则表读取失败")
		return
	var _rules: Dictionary = _data
	if not (_rules.get("types", null) is Array):
		_rules["types"] = []
	if not (_rules.get("knowledge", null) is Array):
		_rules["knowledge"] = []
	if not (_rules.get("knowers", null) is Array):
		_rules["knowers"] = []
	if not _rules.has("unknownLine"):
		_rules["unknownLine"] = "这个我可说不上来。"
	var _types: Array = _rules["types"]
	var _items: Array = _rules["knowledge"]
	var _knowers: Array = _rules["knowers"]

	# 底栏三页签
	var _tabGroup := ButtonGroup.new()
	var _typeTab := ShapeModeButton("知识类别（%d）" % _types.size(), _tabGroup, ruleTab == "knowledgeTypes")
	var _itemTab := ShapeModeButton("知识条目（%d）" % _items.size(), _tabGroup,
		ruleTab != "knowledgeTypes" and ruleTab != "knowers")
	var _knowerTab := ShapeModeButton("NPC 掌握（%d）" % _knowers.size(), _tabGroup, ruleTab == "knowers")
	_typeTab.tooltip_text = "公共知识类别：id 是 int 引用键，name 是中文名"
	_itemTab.tooltip_text = "公共知识条目：每条挂在某个类别下，有自己的中文名与内容"
	_knowerTab.tooltip_text = "每个 NPC 的类别→条目索引：每类只记自己说的是哪一条"
	_typeTab.pressed.connect(func() -> void:
		ruleTab = "knowledgeTypes"
		RebuildForm())
	_itemTab.pressed.connect(func() -> void:
		ruleTab = "knowledgeItems"
		RebuildForm())
	_knowerTab.pressed.connect(func() -> void:
		ruleTab = "knowers"
		RebuildForm())
	formFooter.add_child(_typeTab)
	formFooter.add_child(_itemTab)
	formFooter.add_child(_knowerTab)
	var _spacer := Control.new()
	_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	formFooter.add_child(_spacer)

	if ruleTab == "knowers":
		BuildKnowledgeKnowerTab(_knowers, _types, _items)
	elif ruleTab == "knowledgeTypes":
		BuildKnowledgeTypeTab(_types, _items, _knowers)
	else:
		BuildKnowledgeItemTab(_items, _types, _knowers, _rules)


# 把 raw 值转 int 数据 id：数字取整，数字文本转 int，其余返回 0 .
func KnowledgeInt(raw: Variant) -> int:
	if raw is int or raw is float:
		return int(raw)
	if raw is String:
		var _text := str(raw).strip_edges()
		if _text.is_valid_int():
			return int(_text)
	return 0


# 知识权重可选的打分维度：性格轴（personality.<轴id>）与情绪名（emotion.<情绪名>）.
func ScoreWeightDimensions() -> Array:
	var _personality: Dictionary = {}
	var _pr: Variant = store.GetData("personality")
	if _pr is Dictionary:
		_personality = _pr
	var _emotions: Dictionary = {}
	var _emoPath := "res://Assets/Config/data/emotions.json"
	if store != null and not str(store.baseDir).is_empty():
		var _tmpPath := str(store.baseDir).path_join("emotions.json")
		if FileAccess.file_exists(_tmpPath):
			_emoPath = _tmpPath
	if FileAccess.file_exists(_emoPath):
		var _rawEmotions: Variant = JSON.parse_string(FileAccess.get_file_as_string(_emoPath))
		if _rawEmotions is Dictionary:
			_emotions = _rawEmotions
	return EMOTION_PANEL_SCRIPT.ScoreDimensions(_personality, _emotions)


# 在容器里追加一组权重数值框，直接写回 target[weightsKey] 的 {维度键: 系数}.
func AddScoreWeightsEditor(parent: Control, target: Dictionary, weightsKey: String, titleText: String) -> void:
	var _dims := ScoreWeightDimensions()
	if _dims.is_empty():
		return
	var _box := VBoxContainer.new()
	_box.add_theme_constant_override("separation", 2)
	var _title := Label.new()
	_title.text = titleText
	_title.add_theme_font_size_override("font_size", 12)
	_title.add_theme_color_override("font_color", COLOR_MUTED)
	_box.add_child(_title)
	var _current: Variant = target.get(weightsKey, null)
	var _currentMap: Dictionary = _current if _current is Dictionary else {}
	var _onChange := func(dimKey: String, valueNow: float) -> void:
		if binding:
			return
		var _cur: Variant = target.get(weightsKey, null)
		if not (_cur is Dictionary):
			_cur = {}
			target[weightsKey] = _cur
		if absf(valueNow) < 0.0001:
			(_cur as Dictionary).erase(dimKey)
		else:
			(_cur as Dictionary)[dimKey] = valueNow
		MarkDirty()
		UpdateSaveButton()
	EMOTION_PANEL_SCRIPT.BuildScoreWeightsRows(_box, _dims, _currentMap, _onChange)
	parent.add_child(_box)


# 一组数据行（{id:int, ...}）里下一个可用 int id .
func KnowledgeNextId(rows: Array) -> int:
	var _max := 0
	for _raw in rows:
		if _raw is Dictionary:
			_max = maxi(_max, KnowledgeInt((_raw as Dictionary).get("id", 0)))
	return _max + 1


# 类别 id 的中文名，查不到回退 id 文本 .
func KnowledgeTypeName(types: Array, typeId: int) -> String:
	for _raw in types:
		if _raw is Dictionary and KnowledgeInt((_raw as Dictionary).get("id", 0)) == typeId:
			return str((_raw as Dictionary).get("name", str(typeId)))
	return str(typeId)


# 按 id 取知识条目行 .
func KnowledgeItemDef(items: Array, itemId: int) -> Dictionary:
	for _raw in items:
		if _raw is Dictionary and KnowledgeInt((_raw as Dictionary).get("id", 0)) == itemId:
			return _raw as Dictionary
	return {}


# 条目中文名，查不到给出缺失标注 .
func KnowledgeItemName(items: Array, itemId: int) -> String:
	var _def := KnowledgeItemDef(items, itemId)
	return str(_def.get("name", str(itemId))) if not _def.is_empty() else "（缺失 %d）" % itemId


# 某类别下的全部条目行 .
func KnowledgeItemsOfType(items: Array, typeId: int) -> Array:
	var _out: Array = []
	for _raw in items:
		if _raw is Dictionary and KnowledgeInt((_raw as Dictionary).get("typeId", 0)) == typeId:
			_out.append(_raw)
	return _out


# 知识条目页：公共条目卡片（id / 类别下拉 / 名称 / 内容 / 删除），增条目时自动给 int id 与首个类别。
func BuildKnowledgeItemTab(items: Array, types: Array, knowers: Array, rules: Dictionary) -> void:
	# 说不上来那句
	var _unknownLine := HBoxContainer.new()
	_unknownLine.add_theme_constant_override("separation", 4)
	var _unknownLabel := Label.new()
	_unknownLabel.text = "没掌握时说"
	_unknownLabel.custom_minimum_size = Vector2(96, 0)
	_unknownLine.add_child(_unknownLabel)
	var _unknownEdit := LineEdit.new()
	_unknownEdit.text = str(rules.get("unknownLine", ""))
	_unknownEdit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_unknownEdit.tooltip_text = "NPC 的类别索引没配或条目失效时改说这一句"
	_unknownEdit.text_changed.connect(func(text: String) -> void:
		if binding:
			return
		rules["unknownLine"] = text
		MarkDirty()
		UpdateSaveButton())
	_unknownLine.add_child(_unknownEdit)
	form.add_child(_unknownLine)

	if items.is_empty():
		AddPlaceholder("（还没有知识条目）点下面「添加条目」")
	for _rawItem in items:
		if not (_rawItem is Dictionary):
			continue
		var _itemRow: Dictionary = _rawItem
		var _itemId := KnowledgeInt(_itemRow.get("id", 0))
		var _card := MakeRuleCard()
		# 第一行：名称 + ID + 删除
		var _head := HBoxContainer.new()
		_head.add_theme_constant_override("separation", 4)
		var _headLabel := Label.new()
		_headLabel.text = "条目"
		_headLabel.custom_minimum_size = Vector2(96, 0)
		_head.add_child(_headLabel)
		var _nameEdit := LineEdit.new()
		_nameEdit.text = str(_itemRow.get("name", ""))
		_nameEdit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_nameEdit.tooltip_text = "条目的中文名（类别索引指向它时显示内容）"
		_nameEdit.text_changed.connect(func(text: String) -> void:
			if binding:
				return
			_itemRow["name"] = text.strip_edges()
			MarkDirty()
			UpdateSaveButton())
		_head.add_child(_nameEdit)
		var _keyHint := Label.new()
		_keyHint.text = "编号 %d" % _itemId
		_keyHint.add_theme_font_size_override("font_size", 11)
		_keyHint.add_theme_color_override("font_color", COLOR_MUTED)
		_head.add_child(_keyHint)
		var _remove := Button.new()
		_remove.text = "删除"
		_remove.pressed.connect(func() -> void:
			AskConfirm("删除条目「%s」？各 NPC 候选列表里的它也会清掉，保存后写盘。"
				% KnowledgeItemName(items, _itemId), "callback", func() -> void:
					for _i in range(items.size() - 1, -1, -1):
						var _rowV: Variant = items[_i]
						if _rowV is Dictionary and KnowledgeInt((_rowV as Dictionary).get("id", 0)) == _itemId:
							items.remove_at(_i)
							break
					KnowledgeRemoveItemFromKnowers(knowers, _itemId)
					MarkDirty()
					UpdateSaveButton()
					RebuildForm()))
		_head.add_child(_remove)
		_card.add_child(_head)
		# 第二行：所属类别（int id 下拉）
		var _typeLine := HBoxContainer.new()
		_typeLine.add_theme_constant_override("separation", 4)
		var _typeLabel := Label.new()
		_typeLabel.text = "类别"
		_typeLabel.custom_minimum_size = Vector2(96, 0)
		_typeLine.add_child(_typeLabel)
		var _typePick := OptionButton.new()
		_typePick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_typePick.add_item("（未选类别）")
		_typePick.set_item_metadata(0, 0)
		_typePick.select(0)
		var _oldType := KnowledgeInt(_itemRow.get("typeId", 0))
		for _rawType in types:
			if not (_rawType is Dictionary):
				continue
			var _typeRow: Dictionary = _rawType
			var _typeId := KnowledgeInt(_typeRow.get("id", 0))
			if _typeId <= 0:
				continue
			_typePick.add_item(str(_typeRow.get("name", str(_typeId))))
			_typePick.set_item_metadata(_typePick.item_count - 1, _typeId)
			if _typeId == _oldType:
				_typePick.select(_typePick.item_count - 1)
		_typePick.item_selected.connect(func(index: int) -> void:
			if binding:
				return
			var _newType := KnowledgeInt(_typePick.get_item_metadata(index))
			var _prevType := KnowledgeInt(_itemRow.get("typeId", 0))
			if _newType == _prevType:
				return
			_itemRow["typeId"] = _newType
			# 条目换了类别：各 NPC 候选列表里把它从旧类别挪到新类别
			KnowledgeMoveItemInKnowers(knowers, _itemId, _newType)
			MarkDirty()
			UpdateSaveButton())
		_typeLine.add_child(_typePick)
		_card.add_child(_typeLine)
		# 内容
		var _textEdit := TextEdit.new()
		_textEdit.text = str(_itemRow.get("text", ""))
		_textEdit.custom_minimum_size = Vector2(0, 56)
		_textEdit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_textEdit.tooltip_text = "NPC 的类别索引指向这条时，念出或说出的内容；可写 {place:地点种类}"
		_textEdit.text_changed.connect(func() -> void:
			if binding:
				return
			_itemRow["text"] = _textEdit.text
			MarkDirty()
			UpdateSaveButton())
		_card.add_child(_textEdit)
		AddScoreWeightsEditor(_card, _itemRow, "weights", "性格 / 心情权重（同类别多候选时按分选；合得来记正，合不来记负）")
		form.add_child(RuleCardPanel(_card))
	var _addItem := Button.new()
	_addItem.text = "添加条目"
	_addItem.size_flags_horizontal = Control.SIZE_SHRINK_END
	_addItem.disabled = types.is_empty()
	if types.is_empty():
		_addItem.text = "先添加知识类别"
	_addItem.pressed.connect(func() -> void:
		if binding or types.is_empty():
			return
		AskText("添加知识条目", "条目的中文名（例如：一首关于夕阳的诗）", "", func(text: String) -> void:
			var _labelText := text.strip_edges()
			if _labelText.is_empty():
				return
			var _firstType := 0
			for _rawType in types:
				if _rawType is Dictionary:
					_firstType = KnowledgeInt((_rawType as Dictionary).get("id", 0))
					if _firstType > 0:
						break
			items.append({
				"id": KnowledgeNextId(items),
				"typeId": _firstType,
				"name": _labelText,
				"text": "",
			})
			MarkDirty()
			UpdateSaveButton()
			RebuildForm()
			ScrollToNewestCard()))
	formFooter.add_child(_addItem)


# 知识类别页：每个类别一张卡片（名称 / int ID / 删除）；删除类别连带删掉其条目与各 NPC 对该类的选择。
func BuildKnowledgeTypeTab(types: Array, items: Array, knowers: Array) -> void:
	if types.is_empty():
		AddPlaceholder("（还没有知识类别）点下面「添加类别」")
	for _rawType in types:
		if not (_rawType is Dictionary):
			continue
		var _typeRow: Dictionary = _rawType
		var _typeId := KnowledgeInt(_typeRow.get("id", 0))
		var _card := MakeRuleCard()
		var _head := HBoxContainer.new()
		_head.add_theme_constant_override("separation", 4)
		var _headLabel := Label.new()
		_headLabel.text = "类别"
		_headLabel.custom_minimum_size = Vector2(96, 0)
		_head.add_child(_headLabel)
		var _nameEdit := LineEdit.new()
		_nameEdit.text = str(_typeRow.get("name", ""))
		_nameEdit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_nameEdit.tooltip_text = "类别中文名；条目与行为树的「知识类型」下拉都按这个 int 类别 id 引用"
		_nameEdit.text_changed.connect(func(text: String) -> void:
			if binding:
				return
			_typeRow["name"] = text.strip_edges()
			MarkDirty()
			UpdateSaveButton())
		_head.add_child(_nameEdit)
		var _idHint := Label.new()
		_idHint.text = "编号 %d" % _typeId
		_idHint.add_theme_font_size_override("font_size", 11)
		_idHint.add_theme_color_override("font_color", COLOR_MUTED)
		_head.add_child(_idHint)
		var _remove := Button.new()
		_remove.text = "删除"
		_remove.pressed.connect(func() -> void:
			AskConfirm("删除知识类别「%s」？该类下的条目与各 NPC 对该类的选择也会一起删掉，保存后写盘。"
				% KnowledgeTypeName(types, _typeId), "callback", func() -> void:
					for _i in range(types.size() - 1, -1, -1):
						var _rowV: Variant = types[_i]
						if _rowV is Dictionary and KnowledgeInt((_rowV as Dictionary).get("id", 0)) == _typeId:
							types.remove_at(_i)
							break
					for _i in range(items.size() - 1, -1, -1):
						var _itemV: Variant = items[_i]
						if _itemV is Dictionary and KnowledgeInt((_itemV as Dictionary).get("typeId", 0)) == _typeId:
							items.remove_at(_i)
					for _rawKnower in knowers:
						if not (_rawKnower is Dictionary):
							continue
						var _knowerRow: Dictionary = _rawKnower
						var _kept: Array = []
						for _entryRaw in (_knowerRow.get("items", []) as Array):
							if _entryRaw is Dictionary and KnowledgeInt((_entryRaw as Dictionary).get("typeId", 0)) != _typeId:
								_kept.append(_entryRaw)
						_knowerRow["items"] = _kept
					MarkDirty()
					UpdateSaveButton()
					RebuildForm()))
		_head.add_child(_remove)
		_card.add_child(_head)
		form.add_child(RuleCardPanel(_card))
	var _addType := Button.new()
	_addType.text = "添加类别"
	_addType.size_flags_horizontal = Control.SIZE_SHRINK_END
	_addType.pressed.connect(func() -> void:
		if binding:
			return
		AskText("添加知识类别", "类别中文名（例如：情诗 / 夕阳 / 本地传闻）", "", func(text: String) -> void:
			var _nameText := text.strip_edges()
			if _nameText.is_empty():
				return
			types.append({"id": KnowledgeNextId(types), "name": _nameText})
			MarkDirty()
			UpdateSaveButton()
			RebuildForm()
			ScrollToNewestCard()))
	formFooter.add_child(_addType)


# NPC 掌握页：每个 NPC 一张卡片（NPC 下拉 + 已会摘要按钮 + 删除），点摘要按钮开类别索引弹框。
func BuildKnowledgeKnowerTab(knowers: Array, types: Array, items: Array) -> void:
	if knowers.is_empty():
		AddPlaceholder("（还没有 NPC 掌握记录）点下面「添加 NPC」")
	var _npcLabels := KnowledgeNpcLabelMap()
	for _rawKnower in knowers:
		if not (_rawKnower is Dictionary):
			continue
		var _knowerRow: Dictionary = _rawKnower
		var _npcId := KnowledgeInt(_knowerRow.get("id", 0))
		var _card := MakeRuleCard()
		var _head := HBoxContainer.new()
		_head.add_theme_constant_override("separation", 4)
		var _headLabel := Label.new()
		_headLabel.text = "NPC"
		_headLabel.custom_minimum_size = Vector2(96, 0)
		_head.add_child(_headLabel)
		var _pick := OptionButton.new()
		_pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for _rawKey in _npcLabels.keys():
			var _labelId := KnowledgeInt(_rawKey)
			if _labelId <= 0:
				continue
			_pick.add_item(str(_npcLabels[_rawKey]))
			_pick.set_item_metadata(_pick.item_count - 1, _labelId)
			if _labelId == _npcId:
				_pick.select(_pick.item_count - 1)
		if not _npcLabels.has(_npcId):
			_pick.add_item("未知：%d" % _npcId)
			_pick.set_item_metadata(_pick.item_count - 1, _npcId)
			_pick.select(_pick.item_count - 1)
		_pick.item_selected.connect(func(index: int) -> void:
			if binding:
				return
			var _newId := KnowledgeInt(_pick.get_item_metadata(index))
			if _newId <= 0 or _newId == _npcId:
				return
			for _rawOther in knowers:
				if _rawOther is Dictionary and _rawOther != _knowerRow \
						and KnowledgeInt((_rawOther as Dictionary).get("id", 0)) == _newId:
					SetStatus("NPC「%s」已有掌握记录" % str(_npcLabels.get(_newId, str(_newId))), true)
					RebuildForm()
					return
			_knowerRow["id"] = _newId
			MarkDirty()
			UpdateSaveButton()
			RebuildForm())
		_head.add_child(_pick)
		var _remove := Button.new()
		_remove.text = "删除"
		_remove.pressed.connect(func() -> void:
			AskConfirm("删除 NPC「%s」的掌握记录？保存后写盘。" % str(_npcLabels.get(_npcId, str(_npcId))),
				"callback", func() -> void:
					for _i in range(knowers.size() - 1, -1, -1):
						var _rowV: Variant = knowers[_i]
						if _rowV is Dictionary and KnowledgeInt((_rowV as Dictionary).get("id", 0)) == _npcId:
							knowers.remove_at(_i)
							break
					MarkDirty()
					UpdateSaveButton()
					RebuildForm()))
		_head.add_child(_remove)
		_card.add_child(_head)
		# 掌握索引：点开按类别下拉，每类选一条（可筛选）
		var _selectLine := HBoxContainer.new()
		_selectLine.add_theme_constant_override("separation", 4)
		var _selectLabel := Label.new()
		_selectLabel.text = "掌握"
		_selectLabel.custom_minimum_size = Vector2(96, 0)
		_selectLine.add_child(_selectLabel)
		var _selectBtn := Button.new()
		_selectBtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_selectBtn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_selectBtn.clip_text = true
		_selectBtn.text = KnowerSummaryText(_knowerRow, types, items)
		_selectBtn.tooltip_text = "点开配置这个 NPC 的类别→条目索引（每类一条）" + KnowerSummaryTooltip(_knowerRow, types, items)
		_selectBtn.disabled = types.is_empty()
		if types.is_empty():
			_selectBtn.text = "先在「知识类别」页添加类别"
		_selectBtn.pressed.connect(func() -> void:
			if binding:
				return
			OpenKnowerItemsPopup(_selectBtn, knowers, _npcId, _knowerRow, types, items))
		_selectLine.add_child(_selectBtn)
		_card.add_child(_selectLine)
		form.add_child(RuleCardPanel(_card))
	var _addKnower := Button.new()
	_addKnower.text = "添加 NPC"
	_addKnower.size_flags_horizontal = Control.SIZE_SHRINK_END
	_addKnower.pressed.connect(func() -> void:
		if binding:
			return
		AskKnowerPick(knowers, _npcLabels))
	formFooter.add_child(_addKnower)


# NPC 掌握按钮的摘要文字：已会几类、共几条候选 + 前两项「类别：候选名」。
func KnowerSummaryText(row: Dictionary, types: Array, items: Array) -> String:
	var _map := KnowledgeKnowerMap(row)
	if _map.is_empty():
		return "未掌握任何类别（点此配置）"
	var _parts: Array = []
	var _total := 0
	for _rawType in types:
		if not (_rawType is Dictionary):
			continue
		var _typeId := KnowledgeInt((_rawType as Dictionary).get("id", 0))
		if not _map.has(_typeId):
			continue
		var _ids: Array = _map[_typeId] as Array
		_total += _ids.size()
		var _names: Array = []
		for _rawItemId in _ids:
			_names.append(KnowledgeItemName(items, KnowledgeInt(_rawItemId)))
		if _parts.size() < 2:
			_parts.append("%s：%s" % [KnowledgeTypeName(types, _typeId), " / ".join(_names)])
	var _text := "已会 %d 类共 %d 条：%s" % [_map.size(), _total, "、".join(_parts)]
	if _map.size() > _parts.size():
		_text += "…"
	return _text


# NPC 掌握按钮的悬浮提示：完整类别→候选条目清单。
func KnowerSummaryTooltip(row: Dictionary, types: Array, items: Array) -> String:
	var _map := KnowledgeKnowerMap(row)
	if _map.is_empty():
		return ""
	var _lines: Array = []
	for _rawType in types:
		if not (_rawType is Dictionary):
			continue
		var _typeId := KnowledgeInt((_rawType as Dictionary).get("id", 0))
		if not _map.has(_typeId):
			continue
		var _names: Array = []
		for _rawItemId in (_map[_typeId] as Array):
			_names.append(KnowledgeItemName(items, KnowledgeInt(_rawItemId)))
		_lines.append("%s：%s" % [KnowledgeTypeName(types, _typeId), " / ".join(_names)])
	return "
已会：" + "、".join(_lines)


# 某 NPC 行的类别→候选条目索引表：{typeId(int): [itemId(int), ...]}，非法项跳过。
func KnowledgeKnowerMap(row: Dictionary) -> Dictionary:
	var _out: Dictionary = {}
	var _rawItems: Variant = row.get("items", [])
	if not (_rawItems is Array):
		return _out
	for _raw in (_rawItems as Array):
		if not (_raw is Dictionary):
			continue
		var _typeId := KnowledgeInt((_raw as Dictionary).get("typeId", 0))
		if _typeId <= 0:
			continue
		var _ids: Array = []
		var _rawIds: Variant = (_raw as Dictionary).get("itemIds", null)
		if _rawIds is Array:
			for _rawId in (_rawIds as Array):
				var _itemId := KnowledgeInt(_rawId)
				if _itemId > 0 and not _ids.has(_itemId):
					_ids.append(_itemId)
		if not _ids.is_empty():
			_out[_typeId] = _ids
	return _out


# 把弹框选好的类别→候选条目表写回 NPC 行（按类别顺序重建 items 数组，全部 int）。
func KnowledgeWriteKnowerMap(row: Dictionary, map: Dictionary, types: Array) -> void:
	var _list: Array = []
	for _rawType in types:
		if not (_rawType is Dictionary):
			continue
		var _typeId := KnowledgeInt((_rawType as Dictionary).get("id", 0))
		if _typeId <= 0 or not map.has(_typeId):
			continue
		var _rawIds: Variant = map[_typeId]
		if not (_rawIds is Array):
			continue
		var _ids: Array = []
		for _rawId in (_rawIds as Array):
			var _itemId := KnowledgeInt(_rawId)
			if _itemId > 0 and not _ids.has(_itemId):
				_ids.append(_itemId)
		if not _ids.is_empty():
			_list.append({"typeId": _typeId, "itemIds": _ids})
	row["items"] = _list


# 删除条目时把各 NPC 候选列表里的它清掉，空类别行一起收掉。
func KnowledgeRemoveItemFromKnowers(knowers: Array, itemId: int) -> void:
	for _rawKnower in knowers:
		if not (_rawKnower is Dictionary):
			continue
		var _row: Dictionary = _rawKnower
		var _kept: Array = []
		for _entryRaw in (_row.get("items", []) as Array):
			if not (_entryRaw is Dictionary):
				continue
			var _entry: Dictionary = _entryRaw
			var _ids: Array = []
			for _rawId in (_entry.get("itemIds", []) as Array):
				var _id := KnowledgeInt(_rawId)
				if _id != itemId and _id > 0:
					_ids.append(_id)
			if not _ids.is_empty():
				_entry["itemIds"] = _ids
				_kept.append(_entry)
		_row["items"] = _kept


# 条目换类别时，各 NPC 候选列表里把它从旧类别挪到新类别（同类别已有则不重复）。
func KnowledgeMoveItemInKnowers(knowers: Array, itemId: int, newType: int) -> void:
	for _rawKnower in knowers:
		if not (_rawKnower is Dictionary):
			continue
		var _row: Dictionary = _rawKnower
		var _moved := false
		var _kept: Array = []
		for _entryRaw in (_row.get("items", []) as Array):
			if not (_entryRaw is Dictionary):
				continue
			var _entry: Dictionary = _entryRaw
			var _ids: Array = []
			for _rawId in (_entry.get("itemIds", []) as Array):
				var _id := KnowledgeInt(_rawId)
				if _id == itemId:
					_moved = true
					continue
				if _id > 0:
					_ids.append(_id)
			if not _ids.is_empty():
				_entry["itemIds"] = _ids
				_kept.append(_entry)
		if _moved and newType > 0:
			var _found := false
			for _entryRaw in _kept:
				if _entryRaw is Dictionary and KnowledgeInt((_entryRaw as Dictionary).get("typeId", 0)) == newType:
					var _ids: Array = (_entryRaw as Dictionary).get("itemIds", []) as Array
					if not _ids.has(itemId):
						_ids.append(itemId)
					(_entryRaw as Dictionary)["itemIds"] = _ids
					_found = true
					break
			if not _found:
				_kept.append({"typeId": newType, "itemIds": [itemId]})
		_row["items"] = _kept


# 打开知识类别索引弹框（可筛选；每类可勾多条候选条目）
func OpenKnowerItemsPopup(button: Button, knowers: Array, npcId: int, row: Dictionary, types: Array, items: Array) -> void:
	if knowerItemsPopup == null:
		BuildKnowerItemsPopup()
	knowerItemsTarget = {"knowers": knowers, "npcId": npcId, "row": row,
		"types": types, "items": items, "button": button}
	binding = true
	knowerItemsFilter.text = ""
	binding = false
	RefreshKnowerItemsList()
	knowerItemsPopup.popup(KnowerPopupRect(button))
	knowerItemsFilter.grab_focus()


# 下拉弹框的位置与大小：贴按钮下方, 夹在编辑器窗口范围内；下方放不下就自动向上挪, 保证整块完整显示
func KnowerPopupRect(button: Button) -> Rect2i:
	if knowerItemsPopup == null:
		BuildKnowerItemsPopup()
	# 坐标系跟弹框走：嵌入子窗口用视口坐标, 独立窗口用屏幕坐标（加窗口位置偏移）
	var _origin := Vector2i.ZERO
	if not knowerItemsPopup.is_embedded():
		_origin = Vector2i(get_window().position)
	var _bounds := Rect2i(_origin, Vector2i(get_viewport().get_visible_rect().size))
	var _btn_pos := Vector2i(button.get_global_rect().position) + _origin
	var _margin := 8
	var _width := maxi(int(button.size.x), 340)
	# 高度不超过可用高度
	var _height := mini(380, maxi(_bounds.size.y - _margin * 2, 160))
	# 横向夹在窗口内
	var _x := clampi(_btn_pos.x, _bounds.position.x + _margin,
		maxi(_bounds.end.x - _width - _margin, _bounds.position.x + _margin))
	# 默认贴按钮下方
	var _y := _btn_pos.y + int(button.size.y)
	var _bottom_limit := _bounds.end.y - _margin
	if _y + _height > _bottom_limit:
		# 下方放不下：先翻到按钮上方, 上方也不够就贴着下边距往上顶
		var _above_y := _btn_pos.y - _height
		if _above_y >= _bounds.position.y + _margin:
			_y = _above_y
		else:
			_y = _bottom_limit - _height
	_y = maxi(_y, _bounds.position.y + _margin)
	return Rect2i(Vector2i(_x, _y), Vector2i(_width, _height))


# 首次构建知识类别索引弹框：筛选框 + 可滚动的类别勾选列表
func BuildKnowerItemsPopup() -> void:
	knowerItemsPopup = PopupPanel.new()
	knowerItemsPopup.name = "KnowerItemsPicker"
	add_child(knowerItemsPopup)
	var _box := VBoxContainer.new()
	_box.add_theme_constant_override("separation", 6)
	knowerItemsPopup.add_child(_box)
	var _title := Label.new()
	_title.text = "配置掌握的类别（每类可勾多条候选，不勾 = 不会）"
	_box.add_child(_title)
	knowerItemsFilter = LineEdit.new()
	knowerItemsFilter.placeholder_text = "筛选类别 / 条目名"
	knowerItemsFilter.clear_button_enabled = true
	knowerItemsFilter.text_changed.connect(func(_text: String) -> void:
		if binding:
			return
		RefreshKnowerItemsList())
	_box.add_child(knowerItemsFilter)
	var _scroll := ScrollContainer.new()
	_scroll.custom_minimum_size = Vector2(340, 240)
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_box.add_child(_scroll)
	knowerItemsList = VBoxContainer.new()
	knowerItemsList.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	knowerItemsList.add_theme_constant_override("separation", 6)
	_scroll.add_child(knowerItemsList)
	var _close := Button.new()
	_close.text = "关闭"
	_close.size_flags_horizontal = Control.SIZE_SHRINK_END
	_close.pressed.connect(func() -> void:
		knowerItemsPopup.hide())
	_box.add_child(_close)


# 按筛选词刷新弹框里的类别行；每类下面列出该类的全部条目复选框，勾选立刻写回 NPC 候选列表并更新摘要。
func RefreshKnowerItemsList() -> void:
	if knowerItemsList == null:
		return
	for _child in knowerItemsList.get_children():
		knowerItemsList.remove_child(_child)
		_child.queue_free()
	var _target: Dictionary = knowerItemsTarget
	var _rowV: Variant = _target.get("row", null)
	var _typesV: Variant = _target.get("types", null)
	var _itemsV: Variant = _target.get("items", null)
	if not (_rowV is Dictionary) or not (_typesV is Array) or not (_itemsV is Array):
		return
	var _row: Dictionary = _rowV
	var _types: Array = _typesV
	var _items: Array = _itemsV
	var _query := knowerItemsFilter.text.strip_edges().to_lower() if knowerItemsFilter != null else ""
	var _map := KnowledgeKnowerMap(_row)
	var _shown := 0
	for _rawType in _types:
		if not (_rawType is Dictionary):
			continue
		var _typeRow: Dictionary = _rawType
		var _typeId := KnowledgeInt(_typeRow.get("id", 0))
		if _typeId <= 0:
			continue
		var _typeName := str(_typeRow.get("name", str(_typeId)))
		var _typeItems := KnowledgeItemsOfType(_items, _typeId)
		if not _query.is_empty():
			var _hit := _typeName.to_lower().contains(_query)
			if not _hit:
				for _rawItem in _typeItems:
					if _rawItem is Dictionary and str((_rawItem as Dictionary).get("name", "")).to_lower().contains(_query):
						_hit = true
						break
			if not _hit:
				continue
		var _block := VBoxContainer.new()
		_block.add_theme_constant_override("separation", 2)
		var _typeLabel := Label.new()
		_typeLabel.text = _typeName
		_typeLabel.add_theme_color_override("font_color", COLOR_MUTED)
		_block.add_child(_typeLabel)
		if _typeItems.is_empty():
			var _none := Label.new()
			_none.text = "（该类别下还没有条目）"
			_none.add_theme_color_override("font_color", COLOR_MUTED)
			_block.add_child(_none)
		else:
			var _flow := HFlowContainer.new()
			_flow.add_theme_constant_override("h_separation", 8)
			_flow.add_theme_constant_override("v_separation", 2)
			var _selectedIds: Array = _map.get(_typeId, []) as Array
			for _rawItem in _typeItems:
				if not (_rawItem is Dictionary):
					continue
				var _itemRow: Dictionary = _rawItem
				var _itemId := KnowledgeInt(_itemRow.get("id", 0))
				if _itemId <= 0:
					continue
				var _check := CheckBox.new()
				_check.text = str(_itemRow.get("name", str(_itemId)))
				_check.button_pressed = _selectedIds.has(_itemId)
				_check.toggled.connect(func(pressedNow: bool) -> void:
					if binding:
						return
					var _next := KnowledgeKnowerMap(_row)
					var _ids: Array = []
					if _next.has(_typeId):
						_ids = (_next[_typeId] as Array).duplicate()
					if pressedNow:
						if not _ids.has(_itemId):
							_ids.append(_itemId)
					else:
						_ids.erase(_itemId)
					if _ids.is_empty():
						_next.erase(_typeId)
					else:
						_next[_typeId] = _ids
					KnowledgeWriteKnowerMap(_row, _next, _types)
					MarkDirty()
					UpdateSaveButton()
					var _button: Variant = _target.get("button", null)
					if _button is Button and is_instance_valid(_button):
						(_button as Button).text = KnowerSummaryText(_row, _types, _items)
						(_button as Button).tooltip_text = "点开配置这个 NPC 的类别→候选条目索引" 							+ KnowerSummaryTooltip(_row, _types, _items))
				_flow.add_child(_check)
			_block.add_child(_flow)
		knowerItemsList.add_child(_block)
		_shown += 1
	if _shown == 0:
		var _empty := Label.new()
		_empty.text = "还没有知识类别" if _types.is_empty() else "没有匹配项"
		_empty.add_theme_color_override("font_color", COLOR_MUTED)
		knowerItemsList.add_child(_empty)


# 人物表 NPC 名单（int id -> 显示名），供知识库 NPC 下拉用
func KnowledgeNpcLabelMap() -> Dictionary:
	var _out: Dictionary = {}
	var _labels := NpcLabelMap()
	for _rawKey in _labels.keys():
		var _id := KnowledgeInt(_rawKey)
		if _id > 0:
			_out[_id] = str(_labels[_rawKey])
	return _out


# 选择要加掌握记录的 NPC
func AskKnowerPick(knowers: Array, npcLabels: Dictionary) -> void:
	if knowerPickDialog == null:
		knowerPickDialog = AcceptDialog.new()
		knowerPickDialog.title = "添加 NPC 掌握"
		knowerPickDialog.ok_button_text = "添加"
		knowerPickOption = OptionButton.new()
		knowerPickOption.custom_minimum_size = Vector2(320, 0)
		var _box := VBoxContainer.new()
		var _hint := Label.new()
		_hint.text = "选择要配掌握记录的 NPC（来自人物表）"
		_hint.add_theme_color_override("font_color", COLOR_MUTED)
		_box.add_child(_hint)
		_box.add_child(knowerPickOption)
		knowerPickDialog.add_child(_box)
		knowerPickDialog.confirmed.connect(func() -> void:
			if knowerPickOption.item_count <= 0:
				return
			var _picked := KnowledgeInt(knowerPickOption.get_item_metadata(knowerPickOption.selected))
			if _picked <= 0:
				return
			for _rawRow in knowers:
				if _rawRow is Dictionary and KnowledgeInt((_rawRow as Dictionary).get("id", 0)) == _picked:
					return
			knowers.append({"id": _picked, "items": []})
			MarkDirty()
			UpdateSaveButton()
			RebuildForm()
			ScrollToNewestCard())
		add_child(knowerPickDialog)
	knowerPickOption.clear()
	var _existing: Dictionary = {}
	for _rawRow in knowers:
		if _rawRow is Dictionary:
			_existing[KnowledgeInt((_rawRow as Dictionary).get("id", 0))] = true
	for _rawKey in npcLabels.keys():
		var _npcId := KnowledgeInt(_rawKey)
		if _npcId <= 0 or _existing.has(_npcId):
			continue
		knowerPickOption.add_item(str(npcLabels[_rawKey]))
		knowerPickOption.set_item_metadata(knowerPickOption.item_count - 1, _npcId)
	if knowerPickOption.item_count == 0:
		knowerPickOption.add_item("（人物表里的 NPC 都配过了）")
		knowerPickOption.set_item_metadata(0, 0)
	knowerPickOption.select(0)
	knowerPickDialog.popup_centered(Vector2i(400, 150))


## 性格库表单：性格维度 / 每个 NPC 分数两页签。
## 数据形状: {axes: [{id, name}], scores: [{id: NPC int id, items: [{axisId, value}]}]}。
func BuildPersonalityRuleForm(_table: Dictionary) -> void:
	var _data: Variant = store.GetData(currentTableId)
	if not (_data is Dictionary):
		AddPlaceholder("规则表读取失败")
		return
	var _rules: Dictionary = _data
	if not (_rules.get("axes", null) is Array):
		_rules["axes"] = []
	if not (_rules.get("scores", null) is Array):
		_rules["scores"] = []
	var _axes: Array = _rules["axes"]
	var _scores: Array = _rules["scores"]
	var _tabGroup := ButtonGroup.new()
	var _axesTab := ShapeModeButton("性格维度（%d）" % _axes.size(), _tabGroup, ruleTab != "personalityScores")
	var _scoresTab := ShapeModeButton("NPC 分数（%d）" % _scores.size(), _tabGroup, ruleTab == "personalityScores")
	_axesTab.tooltip_text = "性格维度定义：id 是 int 引用键，name 是中文名"
	_scoresTab.tooltip_text = "每个 NPC 在每个性格维度上的分；行为树用 personality.<维度id> 读"
	_axesTab.pressed.connect(func() -> void:
		ruleTab = "personalityAxes"
		RebuildForm())
	_scoresTab.pressed.connect(func() -> void:
		ruleTab = "personalityScores"
		RebuildForm())
	formFooter.add_child(_axesTab)
	formFooter.add_child(_scoresTab)
	var _spacer := Control.new()
	_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	formFooter.add_child(_spacer)
	if ruleTab == "personalityScores":
		BuildPersonalityScoresTab(_scores, _axes)
	else:
		BuildPersonalityAxesTab(_axes, _scores)


# 某性格维度 id 的中文名，查不到回退 id 文本 .
func PersonalityAxisName(axes: Array, axisId: int) -> String:
	for _raw in axes:
		if _raw is Dictionary and KnowledgeInt((_raw as Dictionary).get("id", 0)) == axisId:
			return str((_raw as Dictionary).get("name", str(axisId)))
	return str(axisId)


# 某 NPC 分行的维度分表：{axisId(int): value(int)} .
func PersonalityScoreMap(row: Dictionary) -> Dictionary:
	var _out: Dictionary = {}
	var _rawItems: Variant = row.get("items", [])
	if not (_rawItems is Array):
		return _out
	for _raw in (_rawItems as Array):
		if not (_raw is Dictionary):
			continue
		var _axisId := KnowledgeInt((_raw as Dictionary).get("axisId", 0))
		if _axisId <= 0:
			continue
		var _rawValue: Variant = (_raw as Dictionary).get("value", 0)
		if _rawValue is int or _rawValue is float:
			_out[_axisId] = int(round(float(_rawValue)))
	return _out


# 把维度分表写回 NPC 行（按维度声明顺序重建 items，axisId 与值都写 int）.
func PersonalityWriteScores(row: Dictionary, map: Dictionary, axes: Array) -> void:
	var _items: Array = []
	for _rawAxis in axes:
		if not (_rawAxis is Dictionary):
			continue
		var _axisId := KnowledgeInt((_rawAxis as Dictionary).get("id", 0))
		if _axisId <= 0:
			continue
		_items.append({"axisId": _axisId, "value": int(round(float(map.get(_axisId, 0))))})
	row["items"] = _items


# 性格维度页：每个维度一张卡片（名称 / int ID / 删除）；删除维度连带删掉各 NPC 上的这一项分。
func BuildPersonalityAxesTab(axes: Array, scores: Array) -> void:
	if axes.is_empty():
		AddPlaceholder("（还没有性格维度）点下面「添加维度」")
	for _rawAxis in axes:
		if not (_rawAxis is Dictionary):
			continue
		var _axisRow: Dictionary = _rawAxis
		var _axisId := KnowledgeInt(_axisRow.get("id", 0))
		var _card := MakeRuleCard()
		var _head := HBoxContainer.new()
		_head.add_theme_constant_override("separation", 4)
		var _headLabel := Label.new()
		_headLabel.text = "维度"
		_headLabel.custom_minimum_size = Vector2(96, 0)
		_head.add_child(_headLabel)
		var _nameEdit := LineEdit.new()
		_nameEdit.text = str(_axisRow.get("name", ""))
		_nameEdit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_nameEdit.tooltip_text = "性格维度中文名；行为树与权重表按这个维度 int id 引用"
		_nameEdit.text_changed.connect(func(text: String) -> void:
			if binding:
				return
			_axisRow["name"] = text.strip_edges()
			MarkDirty()
			UpdateSaveButton())
		_head.add_child(_nameEdit)
		var _idHint := Label.new()
		_idHint.text = "编号 %d" % _axisId
		_idHint.add_theme_font_size_override("font_size", 11)
		_idHint.add_theme_color_override("font_color", COLOR_MUTED)
		_head.add_child(_idHint)
		var _remove := Button.new()
		_remove.text = "删除"
		_remove.pressed.connect(func() -> void:
			AskConfirm("删除性格维度「%s」？各 NPC 在这一维度上的分也会一起删掉，保存后写盘。"
				% PersonalityAxisName(axes, _axisId), "callback", func() -> void:
					for _i in range(axes.size() - 1, -1, -1):
						var _rowV: Variant = axes[_i]
						if _rowV is Dictionary and KnowledgeInt((_rowV as Dictionary).get("id", 0)) == _axisId:
							axes.remove_at(_i)
							break
					for _rawScore in scores:
						if not (_rawScore is Dictionary):
							continue
						var _scoreRow: Dictionary = _rawScore
						var _kept: Array = []
						for _entryRaw in (_scoreRow.get("items", []) as Array):
							if _entryRaw is Dictionary and KnowledgeInt((_entryRaw as Dictionary).get("axisId", 0)) != _axisId:
								_kept.append(_entryRaw)
						_scoreRow["items"] = _kept
					MarkDirty()
					UpdateSaveButton()
					RebuildForm()))
		_head.add_child(_remove)
		_card.add_child(_head)
		form.add_child(RuleCardPanel(_card))
	var _addAxis := Button.new()
	_addAxis.text = "添加维度"
	_addAxis.size_flags_horizontal = Control.SIZE_SHRINK_END
	_addAxis.pressed.connect(func() -> void:
		if binding:
			return
		AskText("添加性格维度", "维度中文名（例如：文雅 / 外向 / 胆大）", "", func(text: String) -> void:
			var _nameText := text.strip_edges()
			if _nameText.is_empty():
				return
			axes.append({"id": KnowledgeNextId(axes), "name": _nameText})
			MarkDirty()
			UpdateSaveButton()
			RebuildForm()
			ScrollToNewestCard()))
	formFooter.add_child(_addAxis)


# NPC 分数页：每个 NPC 一张卡片（NPC 下拉 + 各维度数值框 + 删除）.
func BuildPersonalityScoresTab(scores: Array, axes: Array) -> void:
	if scores.is_empty():
		AddPlaceholder("（还没有 NPC 分数）点下面「添加 NPC」")
	var _npcLabels := KnowledgeNpcLabelMap()
	for _rawScore in scores:
		if not (_rawScore is Dictionary):
			continue
		var _scoreRow: Dictionary = _rawScore
		var _npcId := KnowledgeInt(_scoreRow.get("id", 0))
		var _map := PersonalityScoreMap(_scoreRow)
		var _card := MakeRuleCard()
		var _head := HBoxContainer.new()
		_head.add_theme_constant_override("separation", 4)
		var _headLabel := Label.new()
		_headLabel.text = "NPC"
		_headLabel.custom_minimum_size = Vector2(96, 0)
		_head.add_child(_headLabel)
		var _pick := OptionButton.new()
		_pick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for _rawKey in _npcLabels.keys():
			var _labelId := KnowledgeInt(_rawKey)
			if _labelId <= 0:
				continue
			_pick.add_item(str(_npcLabels[_rawKey]))
			_pick.set_item_metadata(_pick.item_count - 1, _labelId)
			if _labelId == _npcId:
				_pick.select(_pick.item_count - 1)
		if not _npcLabels.has(_npcId):
			_pick.add_item("未知：%d" % _npcId)
			_pick.set_item_metadata(_pick.item_count - 1, _npcId)
			_pick.select(_pick.item_count - 1)
		_pick.item_selected.connect(func(index: int) -> void:
			if binding:
				return
			var _newId := KnowledgeInt(_pick.get_item_metadata(index))
			if _newId <= 0 or _newId == _npcId:
				return
			for _rawOther in scores:
				if _rawOther is Dictionary and _rawOther != _scoreRow \
						and KnowledgeInt((_rawOther as Dictionary).get("id", 0)) == _newId:
					SetStatus("NPC「%s」已有分数记录" % str(_npcLabels.get(_newId, str(_newId))), true)
					RebuildForm()
					return
			_scoreRow["id"] = _newId
			MarkDirty()
			UpdateSaveButton()
			RebuildForm())
		_head.add_child(_pick)
		var _remove := Button.new()
		_remove.text = "删除"
		_remove.pressed.connect(func() -> void:
			AskConfirm("删除 NPC「%s」的性格分？保存后写盘。" % str(_npcLabels.get(_npcId, str(_npcId))),
				"callback", func() -> void:
					for _i in range(scores.size() - 1, -1, -1):
						var _rowV: Variant = scores[_i]
						if _rowV is Dictionary and KnowledgeInt((_rowV as Dictionary).get("id", 0)) == _npcId:
							scores.remove_at(_i)
							break
					MarkDirty()
					UpdateSaveButton()
					RebuildForm()))
		_head.add_child(_remove)
		_card.add_child(_head)
		if axes.is_empty():
			var _noAxes := Label.new()
			_noAxes.text = "（还没有性格维度，先到「性格维度」页添加）"
			_noAxes.add_theme_color_override("font_color", COLOR_MUTED)
			_card.add_child(_noAxes)
		for _rawAxis in axes:
			if not (_rawAxis is Dictionary):
				continue
			var _axisId := KnowledgeInt((_rawAxis as Dictionary).get("id", 0))
			if _axisId <= 0:
				continue
			var _line := HBoxContainer.new()
			_line.add_theme_constant_override("separation", 4)
			var _axisLabel := Label.new()
			_axisLabel.text = PersonalityAxisName(axes, _axisId)
			_axisLabel.custom_minimum_size = Vector2(96, 0)
			_line.add_child(_axisLabel)
			var _spin := SpinBox.new()
			_spin.min_value = 0.0
			_spin.max_value = 100.0
			_spin.step = 1.0
			_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_spin.value = float(_map.get(_axisId, 0))
			_spin.value_changed.connect(func(valueNow: float) -> void:
				if binding:
					return
				var _next := PersonalityScoreMap(_scoreRow)
				_next[_axisId] = int(round(valueNow))
				PersonalityWriteScores(_scoreRow, _next, axes)
				MarkDirty()
				UpdateSaveButton())
			_line.add_child(_spin)
			_card.add_child(_line)
		form.add_child(RuleCardPanel(_card))
	var _addNpc := Button.new()
	_addNpc.text = "添加 NPC"
	_addNpc.size_flags_horizontal = Control.SIZE_SHRINK_END
	_addNpc.pressed.connect(func() -> void:
		if binding:
			return
		AskPersonalityNpcPick(scores, _npcLabels))
	formFooter.add_child(_addNpc)


# 选择要加性格分记录的 NPC
func AskPersonalityNpcPick(scores: Array, npcLabels: Dictionary) -> void:
	var _dlg := AcceptDialog.new()
	_dlg.title = "添加 NPC 性格分"
	_dlg.ok_button_text = "添加"
	var _pick := OptionButton.new()
	_pick.custom_minimum_size = Vector2(320, 0)
	var _box := VBoxContainer.new()
	var _hint := Label.new()
	_hint.text = "选择要配性格分的 NPC（来自人物表）"
	_hint.add_theme_color_override("font_color", COLOR_MUTED)
	_box.add_child(_hint)
	_box.add_child(_pick)
	_dlg.add_child(_box)
	var _existing: Dictionary = {}
	for _rawRow in scores:
		if _rawRow is Dictionary:
			_existing[KnowledgeInt((_rawRow as Dictionary).get("id", 0))] = true
	for _rawKey in npcLabels.keys():
		var _npcId := KnowledgeInt(_rawKey)
		if _npcId <= 0 or _existing.has(_npcId):
			continue
		_pick.add_item(str(npcLabels[_rawKey]))
		_pick.set_item_metadata(_pick.item_count - 1, _npcId)
	if _pick.item_count == 0:
		_pick.add_item("（人物表里的 NPC 都配过了）")
		_pick.set_item_metadata(0, 0)
	_pick.select(0)
	_dlg.confirmed.connect(func() -> void:
		var _picked := KnowledgeInt(_pick.get_item_metadata(_pick.selected))
		if _picked > 0:
			for _rawRow in scores:
				if _rawRow is Dictionary and KnowledgeInt((_rawRow as Dictionary).get("id", 0)) == _picked:
					_dlg.queue_free()
					return
			scores.append({"id": _picked, "items": []})
			MarkDirty()
			UpdateSaveButton()
			RebuildForm()
			ScrollToNewestCard()
		_dlg.queue_free())
	_dlg.canceled.connect(func() -> void:
		_dlg.queue_free())
	add_child(_dlg)
	_dlg.popup_centered(Vector2i(400, 150))


# 规则数值框：标签 + 数值（step 缺省 0.05，初始关系这类整数值传 1.0）
func RuleValueSpin(label: String, values: Dictionary, key: String, minValue: float,
		maxValue: float, fallback: float, step: float = 0.05) -> HBoxContainer:
	var _box := HBoxContainer.new()
	_box.add_theme_constant_override("separation", 3)
	_box.add_child(AxisParamLabel(label))
	var _spin := SpinBox.new()
	_spin.min_value = minValue
	_spin.max_value = maxValue
	_spin.step = step
	_spin.custom_minimum_size = Vector2(72, 0)
	_spin.value = float(values.get(key, fallback))
	_spin.value_changed.connect(func(valueNow: float) -> void:
		if binding:
			return
		values[key] = valueNow
		MarkDirty()
		UpdateSaveButton())
	_box.add_child(_spin)
	return _box


# 人物表 NPC 名单：id -> 显示名
func NpcLabelMap() -> Dictionary:
	var _out: Dictionary = {}
	var _rows: Variant = store.GetData("npcs")
	if _rows is Array:
		for _raw in (_rows as Array):
			if not (_raw is Dictionary):
				continue
			var _id := ConstDefine.IdText((_raw as Dictionary).get("id", ""))
			if _id.is_empty():
				continue
			var _name := str((_raw as Dictionary).get("name", _id)).strip_edges()
			_out[_id] = _name if not _name.is_empty() else _id
	return _out


# 单条轴的编辑行：轴名可改 + 中文名 + 上下限 + 初始 + 衰减 + 方向下拉 + 删除
func BuildAxisRow(parent: Control, axes: Dictionary, axisName: String, def: Dictionary) -> void:
	# 每条轴套一层带底色的卡片, 几条数据一眼分得开
	var _card := MakeRuleCard()
	# 轴名行
	var _nameLine := HBoxContainer.new()
	_nameLine.add_theme_constant_override("separation", 4)
	# 轴名标签（显示中文名，改中文名会同步下面参数里的 label）
	var _nameLabel := Label.new()
	_nameLabel.text = RuleAxisWord()
	_nameLabel.custom_minimum_size = Vector2(96, 0)
	_nameLine.add_child(_nameLabel)
	# 轴名输入框（显示中文名；键名在下面小字里只读展示）
	var _nameEdit := LineEdit.new()
	_nameEdit.text = str(def.get("label", axisName))
	_nameEdit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_nameEdit.tooltip_text = "轴的中文名；事件表里按这条轴配数值，行为树里读 relation.%s" % axisName
	# 轴名错误提示
	var _nameError := MakeErrorLabel()
	_nameEdit.text_changed.connect(func(text: String) -> void:
		if binding:
			return
		# 新中文名
		var _newLabel := text.strip_edges()
		def["label"] = _newLabel if not _newLabel.is_empty() else axisName
		MarkDirty()
		UpdateSaveButton())
	_nameLine.add_child(_nameEdit)
	# 键名只读标签，标明行为树里用的键
	var _keyHint := Label.new()
	_keyHint.text = "键 " + axisName
	_keyHint.add_theme_font_size_override("font_size", 11)
	_keyHint.add_theme_color_override("font_color", COLOR_MUTED)
	_keyHint.tooltip_text = "数据键名（英文），行为树里写 relation.%s" % axisName
	_nameLine.add_child(_keyHint)
	# 删除轴按钮
	var _remove := Button.new()
	_remove.text = "删除"
	_remove.pressed.connect(func() -> void:
		AskConfirm("删除轴「%s」？\n事件表里它的数值会一起删掉，保存后写盘。" % axisName, "callback",
			func() -> void:
				axes.erase(axisName)
				var _events: Variant = store.GetData(currentTableId).get("events", {})
				if _events is Dictionary:
					for _eventName in (_events as Dictionary).keys():
						var _deltas: Variant = (_events as Dictionary)[_eventName]
						if _deltas is Dictionary:
							(_deltas as Dictionary).erase(axisName)
				var _seeds: Variant = store.GetData(currentTableId).get("seeds", null)
				if _seeds is Dictionary:
					for _pairKey in (_seeds as Dictionary).keys():
						var _seedRow: Variant = (_seeds as Dictionary)[_pairKey]
						if _seedRow is Dictionary:
							(_seedRow as Dictionary).erase(axisName)
				MarkDirty()
				UpdateSaveButton()
				RebuildForm()))
	_nameLine.add_child(_remove)
	_card.add_child(_nameLine)
	_card.add_child(_nameError)

	# 轴参数行：下限 / 上限 / 初始 / 衰减 / 方向
	var _paramLine := HFlowContainer.new()
	_paramLine.add_theme_constant_override("h_separation", 6)
	_paramLine.add_theme_constant_override("v_separation", 2)
	# 上下限 / 初始 / 衰减
	_paramLine.add_child(AxisParamSpin("最小值", def, "min", -100000.0, 100000.0, 1.0, 0.0))
	_paramLine.add_child(AxisParamSpin("最大值", def, "max", -100000.0, 100000.0, 1.0, 100.0))
	_paramLine.add_child(AxisParamSpin("初始值", def, "initial", -100000.0, 100000.0, 1.0, 0.0))
	_paramLine.add_child(AxisParamSpin("每分钟变化", def, "decayPerMinute", 0.0, 100000.0, 0.05, 0.0))
	# 衰减方向下拉
	_paramLine.add_child(AxisParamLabel("变化方向"))
	# 方向下拉框
	var _modePicker := OptionButton.new()
	# 方向选项: toward 向初始值回落, up 向上漂, down 向下耗
	var _modes := [["toward", "向初始值回落"], ["up", "向上漂移"], ["down", "向下消耗"]]
	# 当前方向
	var _currentMode := str(def.get("decayMode", "down"))
	# 当前方向的下标
	var _selected := 0
	for _i in range(_modes.size()):
		_modePicker.add_item(str(_modes[_i][1]))
		_modePicker.set_item_metadata(_i, str(_modes[_i][0]))
		if str(_modes[_i][0]) == _currentMode:
			_selected = _i
	_modePicker.select(_selected)
	_modePicker.tooltip_text = "向初始值回落：偏离初始值就往回走；向上漂移：随时间上涨；向下消耗：随时间下降"
	_modePicker.item_selected.connect(func(index: int) -> void:
		if binding:
			return
		def["decayMode"] = str(_modePicker.get_item_metadata(index))
		MarkDirty()
		UpdateSaveButton())
	_paramLine.add_child(_modePicker)
	# 衰减开关：关掉后这条轴不随时间变化（不论每分钟变化写多少）
	var _decayCheck := CheckButton.new()
	_decayCheck.text = "衰减"
	_decayCheck.button_pressed = bool(def.get("decay", true))
	_decayCheck.tooltip_text = "开：按变化方向与每分钟变化推进；关：这条轴不随时间变化"
	_decayCheck.toggled.connect(func(on: bool) -> void:
		if binding:
			return
		def["decay"] = on
		MarkDirty()
		UpdateSaveButton())
	_paramLine.add_child(_decayCheck)
	_card.add_child(_paramLine)
	parent.add_child(RuleCardPanel(_card))


# 规则表里一条数据的卡片：带底色和圆角的竖排容器, 条与条之间留出上下间隙
func MakeRuleCard() -> VBoxContainer:
	# 卡片底色与圆角
	var _style := StyleBoxFlat.new()
	_style.bg_color = Color(1.0, 1.0, 1.0, 0.05)
	_style.set_corner_radius_all(4)
	_style.content_margin_left = 6.0
	_style.content_margin_right = 6.0
	_style.content_margin_top = 4.0
	_style.content_margin_bottom = 4.0
	# 卡片内竖排
	var _box := VBoxContainer.new()
	_box.add_theme_constant_override("separation", 2)
	_box.add_theme_stylebox_override("panel", _style)
	# 用 PanelContainer 包一层才有底色
	var _panel := PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", _style)
	_panel.add_child(_box)
	_box.set_meta("panel", _panel)
	return _box


# 取卡片外层容器（挂到表单用）
func RuleCardPanel(card: VBoxContainer) -> Control:
	var _panel: Variant = card.get_meta("panel", null)
	return _panel as Control if _panel is Control else card


# 轴参数小标签
func AxisParamLabel(text: String) -> Label:
	# 参数名标签
	var _label := Label.new()
	_label.text = text
	_label.custom_minimum_size = Vector2(52, 0)
	_label.add_theme_font_size_override("font_size", 11)
	_label.add_theme_color_override("font_color", COLOR_MUTED)
	return _label


# 轴参数数值框（带小标签），写回 def[key]
func AxisParamSpin(text: String, def: Dictionary, key: String, minValue: float, maxValue: float,
		step: float, fallback: float) -> HBoxContainer:
	# 参数行容器
	var _box := HBoxContainer.new()
	_box.add_theme_constant_override("separation", 3)
	_box.add_child(AxisParamLabel(text))
	# 数值输入框
	var _spin := SpinBox.new()
	_spin.min_value = minValue
	_spin.max_value = maxValue
	_spin.step = step
	_spin.custom_minimum_size = Vector2(74, 0)
	_spin.value = float(def.get(key, fallback))
	_spin.value_changed.connect(func(valueNow: float) -> void:
		if binding:
			return
		def[key] = valueNow
		MarkDirty()
		UpdateSaveButton())
	_box.add_child(_spin)
	return _box


# 单条事件的编辑行：事件名可改 + 每轴一个数值 + 删除
func BuildEventRow(events: Dictionary, axes: Dictionary, eventName: String, deltas: Dictionary) -> void:
	# 事件名行
	var _nameLine := HBoxContainer.new()
	_nameLine.add_theme_constant_override("separation", 4)
	# 事件名标签
	var _nameLabel := Label.new()
	_nameLabel.text = RuleEventWord()
	_nameLabel.custom_minimum_size = Vector2(96, 0)
	_nameLine.add_child(_nameLabel)
	# 事件名下拉：显示中文，值仍是事件 id
	var _namePick := OptionButton.new()
	_namePick.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_namePick.tooltip_text = "事件（与情绪事件同名时同一事件同时影响情绪和这里）"
	# 填全部事件（本表专用名 + 情绪事件名），当前事件不在表里时补一项
	var _labels := EventNameTable()
	var _found := false
	for _eventId in _labels.keys():
		var _key := str(_eventId)
		_namePick.add_item(str(_labels[_eventId]))
		_namePick.set_item_metadata(_namePick.item_count - 1, _key)
		if _key == eventName:
			_found = true
	if not _found:
		_namePick.add_item("自定义：" + eventName)
		_namePick.set_item_metadata(_namePick.item_count - 1, eventName)
	# 选中当前事件
	for _i in range(_namePick.item_count):
		if str(_namePick.get_item_metadata(_i)) == eventName:
			_namePick.select(_i)
			break
	_namePick.item_selected.connect(func(index: int) -> void:
		if binding:
			return
		# 选中的事件 id
		var _newName := str(_namePick.get_item_metadata(index))
		if _newName.is_empty() or _newName == eventName:
			return
		if events.has(_newName):
			SetStatus("事件「%s」已在表里" % EventLabel(_newName), true)
			RebuildForm()
			return
		# 重排事件字典, 保持顺序
		var _rebuilt: Dictionary = {}
		for _key in events.keys():
			if str(_key) == eventName:
				_rebuilt[_newName] = events[_key]
			else:
				_rebuilt[str(_key)] = events[_key]
		events.clear()
		for _key in _rebuilt.keys():
			events[_key] = _rebuilt[_key]
		MarkDirty()
		UpdateSaveButton()
		RebuildForm())
	_nameLine.add_child(_namePick)
	# 删除事件按钮
	var _remove := Button.new()
	_remove.text = "删除"
	_remove.pressed.connect(func() -> void:
		AskConfirm("删除事件「%s」？保存后写盘。" % EventLabel(eventName), "callback", func() -> void:
			events.erase(eventName)
			MarkDirty()
			UpdateSaveButton()
			RebuildForm()))
	_nameLine.add_child(_remove)
	# 每条事件也套一层带底色的卡片
	var _card := MakeRuleCard()
	_card.add_child(_nameLine)

	# 每个轴一个数值框
	var _axisLine := HFlowContainer.new()
	_axisLine.add_theme_constant_override("h_separation", 6)
	_axisLine.add_theme_constant_override("v_separation", 2)
	# 没有轴时给提示
	if axes.is_empty():
		var _hint := Label.new()
		_hint.text = "先添加" + RuleAxisWord() + ", 再给" + RuleEventWord() + "配数值"
		_hint.add_theme_color_override("font_color", COLOR_MUTED)
		_axisLine.add_child(_hint)
	# 遍历每个轴
	for _rawAxis in axes.keys():
		# 轴名
		var _axisName := str(_rawAxis)
		# 轴定义, 用来取中文名
		var _def: Dictionary = axes[_axisName] if axes[_axisName] is Dictionary else {}
		# 该轴在事件里的数值行
		var _box := HBoxContainer.new()
		_box.add_theme_constant_override("separation", 3)
		# 轴中文名标签
		var _axisLabel := Label.new()
		_axisLabel.text = str(_def.get("label", _axisName))
		_axisLabel.custom_minimum_size = Vector2(52, 0)
		_axisLabel.add_theme_font_size_override("font_size", 11)
		_axisLabel.add_theme_color_override("font_color", COLOR_MUTED)
		_box.add_child(_axisLabel)
		# 该轴的增量输入框
		var _spin := SpinBox.new()
		_spin.min_value = -100000.0
		_spin.max_value = 100000.0
		_spin.step = 0.5
		_spin.custom_minimum_size = Vector2(70, 0)
		_spin.value = float(deltas.get(_axisName, 0.0))
		_spin.value_changed.connect(func(valueNow: float) -> void:
			if binding:
				return
			if is_zero_approx(valueNow):
				deltas.erase(_axisName)
			else:
				deltas[_axisName] = valueNow
			MarkDirty()
			UpdateSaveButton())
		_box.add_child(_spin)
		_axisLine.add_child(_box)
	_card.add_child(_axisLine)
	form.add_child(RuleCardPanel(_card))


# ==================== 掉落池 ====================

func BuildLootForm(table: Dictionary) -> void:
	# 掉落表的配置数据
	var _data: Variant = store.GetData("loot")
	if not (_data is Dictionary):
		AddPlaceholder("loot 表读取失败")
		return
	# 掉落表的数据字典
	var _loot: Dictionary = _data
	if not _loot.has(currentRowId):
		AddPlaceholder("选择左侧一个掉落池")
		return
	# 当前池的条目数据
	var _entriesVariant: Variant = _loot[currentRowId]
	# 当前池的条目数组
	var _entries: Array = _entriesVariant if _entriesVariant is Array else []
	AddSection("掉落池")
	# 池名编辑行
	var _keyLine := HBoxContainer.new()
	_keyLine.add_theme_constant_override("separation", 6)
	# 池名标签
	var _keyLabel := Label.new()
	_keyLabel.text = "池名"
	_keyLabel.custom_minimum_size = Vector2(130, 0)
	_keyLine.add_child(_keyLabel)
	# 池名的临时模型
	var _poolModel := {"key": currentRowId}
	# 池名输入框
	var _keyEdit := LineEdit.new()
	_keyEdit.text = currentRowId
	_keyEdit.editable = IsNew("loot", currentRowId)
	_keyEdit.tooltip_text = "新建时可改；保存后池名作为引用键只读"
	_keyEdit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# 池名错误提示标签
	var _keyError := MakeErrorLabel()
	_keyEdit.text_changed.connect(func(text: String) -> void:
		if binding or not _keyEdit.editable:
			return
		ApplyNewId(table, {"id": str(_poolModel["key"])}, "id", text, _keyError)
		_poolModel["key"] = currentRowId
	)
	_keyEdit.focus_exited.connect(func() -> void:
		if binding or not _keyEdit.editable:
			# 失焦时若名称未提交则还原输入框文本
			return
		if _keyEdit.text.strip_edges() != currentRowId:
			binding = true
			_keyEdit.text = currentRowId
			binding = false
			ClearInvalid("f:id", _keyError)
	)
	_keyLine.add_child(_keyEdit)
	form.add_child(_keyLine)
	# 把池名错误提示加入表单
	form.add_child(_keyError)

	# 当前掉落池的条目模式
	var _mode := LootMode(_entries)
	# 当前掉落池的模式说明文字
	var _modeLabel := Label.new()
	_modeLabel.add_theme_color_override("font_color", COLOR_MUTED)
	if _mode == "fixed":
		_modeLabel.text = "模式：固定条目（字符串数组，数量会展开成重复项）"
	elif _mode == "weighted":
		_modeLabel.text = "模式：权重条目（{id, weight}）"
	else:
		_modeLabel.text = "模式：混合（每条自选 固定/权重，保存后按各自类型写回）"
	form.add_child(_modeLabel)

	# 当前掉落池的条目模型列表
	var _models: Array = LootModelsMixed(_entries) if _mode == "mixed" else LootModels(_entries, _mode)
	if _models.is_empty():
		# 空池时的占位标签
		var _empty := Label.new()
		_empty.text = "（空池）点下面「添加条目」"
		_empty.add_theme_color_override("font_color", COLOR_MUTED)
		form.add_child(_empty)
	# 遍历掉落池的每个条目模型
	for _model in _models:
		# 当前条目的编辑行
		var _line := HBoxContainer.new()
		_line.add_theme_constant_override("separation", 4)
		# 当前条目的物品 id
		var _currentId := str(_model.get("id", ""))
		# 当前条目的条目模式
		var _entryMode := str(_model.get("entryMode", _mode if _mode != "mixed" else "fixed"))
		if _mode == "mixed":
			# 混合池的单条模式下拉框
			var _modePick := OptionButton.new()
			_modePick.add_item("固定")
			_modePick.set_item_metadata(0, "fixed")
			_modePick.add_item("权重")
			_modePick.set_item_metadata(1, "weighted")
			_modePick.select(1 if _entryMode == "weighted" else 0)
			_modePick.tooltip_text = "这一条的掉落类型"
			_modePick.item_selected.connect(func(index: int) -> void:
				if binding:
					# 条目模式切换后写回掉落数据并重建表单
					return
				_model["entryMode"] = str(_modePick.get_item_metadata(_modePick.selected))
				_model["count"] = int(_model.get("count", 1))
				_model["weight"] = int(_model.get("weight", 1))
				WriteLoot(_loot, currentRowId, _models, _mode)
				RebuildForm())
			_line.add_child(_modePick)
		# 当前条目的物品选择器
		var _picker := QUESTTARGETPICKER.new()
		_picker.Setup(PickerCandidates("items"), _currentId)
		_picker.SetJumpEnabled(true)
		_picker.Picked.connect(func(pickedKey: String) -> void:
			if binding:
				return
			_model["id"] = pickedKey
			WriteLoot(_loot, currentRowId, _models, _mode)
		)
		# 绑定物品选择器的引用跳转
		_picker.JumpRequested.connect(func(pickedKey: String) -> void:
			if not pickedKey.is_empty():
				JumpToRef("items", pickedKey))
		# 当前条目的数量或权重输入框
		var _countSpin := SpinBox.new()
		_countSpin.min_value = 1
		_countSpin.max_value = 9999
		_countSpin.step = 1
		_countSpin.rounded = true
		_countSpin.custom_minimum_size = Vector2(90, 0)
		_countSpin.value = float(_model.get("count", _model.get("weight", 1)))
		_countSpin.tooltip_text = "数量" if _entryMode == "fixed" else "权重"
		_countSpin.value_changed.connect(func(value: float) -> void:
			# 数量或权重变化时回写模型并写回掉落数据
			if binding:
				return
			if _entryMode == "fixed":
				_model["count"] = int(roundf(value))
			else:
				_model["weight"] = int(roundf(value))
			WriteLoot(_loot, currentRowId, _models, _mode)
		)
		# 删除当前条目的按钮
		var _remove := Button.new()
		_remove.text = "删除"
		_remove.pressed.connect(func() -> void:
			_models.erase(_model)
			WriteLoot(_loot, currentRowId, _models, _mode)
			RebuildForm()
		)
		_line.add_child(_picker)
		_line.add_child(_countSpin)
		# 把删除按钮和条目行加入表单
		_line.add_child(_remove)
		form.add_child(_line)

	# 添加掉落条目的按钮
	var _add := Button.new()
	_add.text = "添加条目"
	_add.pressed.connect(func() -> void:
		if itemsIds.is_empty():
			SetStatus("items 表没有物品，无法添加掉落条目", true)
			return
		# 新条目的初始模型
		var _model := {"id": FirstUnusedItemId(_models)}
		if _mode == "fixed":
			_model["count"] = 1
		elif _mode == "mixed":
			_model["count"] = 1
			_model["weight"] = 1
			_model["entryMode"] = "weighted"
		else:
			_model["weight"] = 1
		# 追加新条目模型, 写回并重建表单
		_models.append(_model)
		WriteLoot(_loot, currentRowId, _models, _mode)
		RebuildForm()
	)
	form.add_child(_add)
	UpdateRowTitle()


# 找出第一个尚未使用的物品 id
func FirstUnusedItemId(models: Array) -> String:
	# 已使用的物品 id 集合
	var _used: Dictionary = {}
	# 遍历已有条目模型
	for _model in models:
		_used[str((_model as Dictionary).get("id", ""))] = true
	# 遍历物品 id 找到未使用的
	for _itemId in itemsIds:
		if not _used.has(str(_itemId)):
			return str(_itemId)
	return str(itemsIds[0])


# 判断掉落池条目的存储模式
func LootMode(Entries: Array) -> String:
	if Entries.is_empty():
		return "weighted"
	# 字符串条目数量
	var _strings := 0
	# 字典条目数量
	var _dicts := 0
	# 遍历条目统计类型
	for _entry in Entries:
		if _entry is String:
			_strings += 1
		elif _entry is Dictionary:
			_dicts += 1
	if _strings > 0 and _dicts == 0:
		return "fixed"
	if _dicts > 0 and _strings == 0:
		return "weighted"
	# 两种条目混合时返回混合模式
	return "mixed"


# 把条目数据转成固定或权重模式下的编辑模型
func LootModels(Entries: Array, mode: String) -> Array:
	# 条目模型结果列表
	var _models: Array = []
	if mode == "fixed":
		# 固定模式下物品首次出现的顺序
		var _order: Array = []
		# 固定模式下各物品的数量
		var _counts: Dictionary = {}
		# 遍历固定模式的字符串条目
		for _entry in Entries:
			# 当前字符串物品 id
			var _itemId := str(_entry)
			if not _counts.has(_itemId):
				_order.append(_itemId)
				_counts[_itemId] = 0
			_counts[_itemId] = int(_counts[_itemId]) + 1
		# 按首次出现顺序生成模型
		for _itemId in _order:
			_models.append({"id": str(_itemId), "count": int(_counts[_itemId])})
	else:
		# 遍历权重模式的字典条目
		for _entry in Entries:
			if _entry is Dictionary:
				_models.append({"id": str(_entry.get("id", "")), "weight": int(_entry.get("weight", 1))})
	return _models


## 混合池 -- 一条一个模型, 自带 entry mode (fixed/weighted), 保存时按各自类型写回.
func LootModelsMixed(Entries: Array) -> Array:
	# 混合模式的条目模型列表
	var _models: Array = []
	# 遍历混合模式的每个条目
	for _entry in Entries:
		if _entry is String:
			_models.append({"id": str(_entry), "count": 1, "entryMode": "fixed"})
		elif _entry is Dictionary:
			_models.append({"id": str(_entry.get("id", "")), "weight": int(_entry.get("weight", 1)),
				"entryMode": "weighted"})
	return _models


# 把条目模型按池模式写回掉落数据
func WriteLoot(loot: Dictionary, poolKey: String, models: Array, mode: String) -> void:
	# 写回用的条目结果列表
	var _result: Array = []
	# 遍历条目模型
	for _model in models:
		# 当前条目的写入模式
		var _entryMode := str(_model.get("entryMode", mode))
		if _entryMode == "fixed":
			# 固定模式展开的数量
			var _count := maxi(1, int(_model.get("count", 1)))
			# 按数量展开重复条目
			for _copy in range(_count):
				_result.append(str(_model.get("id", "")))
		else:
			_result.append({"id": str(_model.get("id", "")), "weight": maxi(1, int(_model.get("weight", 1)))})
	loot[poolKey] = _result
	MarkDirty()
	RetitleCurrentListEntry()


# ==================== 新建 / 插入 / 复制 / 删除 ====================

## 新建 -- 列表表追加到所有数据末尾; 字典表新建一个空掉落池.
func OnAddPressed() -> void:
	CreateRow(-1)


## 插入 -- 插到当前选中行之前; 未选中时插到最上方 (0 号位).
func OnInsertPressed() -> void:
	if not CanLeaveForm():
		return
	CreateRow(CurrentRowIndex())


## 选中行在数组中的下标; 未选中或找不到时返回 0.
func CurrentRowIndex() -> int:
	if currentRowId.is_empty():
		return 0
	# 当前表的配置数据
	var _data: Variant = store.GetData(currentTableId)
	if not (_data is Array):
		return 0
	# 当前表的 schema 定义
	var _table := SCHEMA.GetTable(currentTableId)
	# 当前表的行数组
	var _rows: Array = _data
	# 遍历行数组查找当前行
	for _index in range(_rows.size()):
		if _rows[_index] is Dictionary and SCHEMA.RowId(_table, _rows[_index]) == currentRowId:
			return _index
	return 0


## insert index < 0 追加到末尾; 否则插到该下标之前.
func CreateRow(insertIndex: int) -> void:
	if not CanLeaveForm():
		return
	# 当前表的 schema 定义
	var _table := SCHEMA.GetTable(currentTableId)
	# 当前表的存储类型
	var _kind := str(_table.get("kind", ""))
	# 当前表的配置数据
	var _data: Variant = store.GetData(currentTableId)
	if _table.is_empty() or _data == null:
		SetStatus("当前表不可编辑", true)
		return
	if _kind == SCHEMA.KIND_SINGLE:
		SetStatus("单例表不能新增", true)
		return
	if _kind == SCHEMA.KIND_DICT:
		# 掉落表的数据字典
		var _loot: Dictionary = _data
		# 新建掉落池的唯一键名
		var _key := SCHEMA.UniqueId(str(_table.get("newKey", "newPool")), _loot.keys())
		_loot[_key] = []
		MarkNew(currentTableId, _key)
		currentRowId = _key
		binding = true
		searchEdit.text = ""
		binding = false
		MarkDirty()
		RefreshRowList(true)
		# 刷新标题并提示新建掉落池成功
		UpdateRowTitle()
		SetStatus("已新建掉落池：%s（记得加条目并保存）" % _key, false)
		return
	# 当前表的行数组
	var _rows: Array = _data
	# schema 生成的新行模板
	var _row := SCHEMA.MakeRow(_table)
	# 当前选中的分类筛选值
	var _selectedCategory := SelectedCategory()
	if not _selectedCategory.is_empty():
		_row["category"] = _selectedCategory
	# 新行的初始 tag 文本
	var _newTag := ""
	if SCHEMA.IdIsInt(_table):
		# tag 留空 -- 不替用户起名, 身份按 tag 到 name 到 id 计算.
		_row[str(_table.get("idKey", "id"))] = 1
	else:
		# 字符串主键表 (人物) -- id 是主键, 起一个不重复的新 id.
		var _idKey := str(_table.get("idKey", "id"))
		# 已有的身份键列表
		var _existingIds: Array = []
		# 遍历现有行收集身份键
		for _rawRow in _rows:
			if _rawRow is Dictionary:
				_existingIds.append(SCHEMA.RowId(_table, _rawRow))
		_newTag = SCHEMA.UniqueId(str(_row.get(_idKey, _table.get("idPrefix", "newId"))), _existingIds)
		_row[_idKey] = _newTag
	# 新行的身份键
	var _identity := SCHEMA.RowId(_table, _row)
	# 是否追加到行数组末尾
	var _appended := insertIndex < 0 or insertIndex > _rows.size()
	if _appended:
		_rows.append(_row)
	else:
		_rows.insert(insertIndex, _row)
	SCHEMA.RenumberIds(_table, _rows)
	MarkNew(currentTableId, _identity)
	currentRowId = _identity
	binding = true
	# 清空搜索, 标记脏并刷新列表与标题
	searchEdit.text = ""
	binding = false
	MarkDirty()
	RefreshRowList(true)
	UpdateRowTitle()
	# 新建后的 id 说明文字
	var _idNote := "ID 按行号重排" if SCHEMA.IdIsInt(_table) else "ID 可改"
	if _appended:
		SetStatus("已新建：%s（追加到末尾，%s）" % [_identity, _idNote], false)
	else:
		SetStatus("已插入：%s（第 %d 位，%s）" % [_identity, insertIndex + 1, _idNote], false)
	# 自动聚焦到 tag 输入框
	var _focusControl: Variant = fieldControls.get("tag")
	if _focusControl is Control:
		(_focusControl as Control).grab_focus()


# 复制当前行并插入到其后
func OnDuplicatePressed() -> void:
	if not CanLeaveForm():
		return
	# 当前表的 schema 定义
	var _table := SCHEMA.GetTable(currentTableId)
	if str(_table.get("kind", "")) != SCHEMA.KIND_LIST:
		return
	# 当前选中的行数据
	var _row: Variant = CurrentRow()
	# 当前表的配置数据
	var _data: Variant = store.GetData(currentTableId)
	if not (_row is Dictionary) or not (_data is Array):
		return
	# 当前行的深拷贝副本
	var _copy: Dictionary = (_row as Dictionary).duplicate(true)
	# 当前选中的分类筛选值
	var _selectedCategory := SelectedCategory()
	if not _selectedCategory.is_empty():
		_copy["category"] = _selectedCategory
	# 表配置的名称字段名
	var _nameKey := str(_table.get("nameKey", "name"))
	if _copy.has(_nameKey):
		_copy[_nameKey] = str(_copy[_nameKey]) + " 副本"
	# 副本的初始 tag 文本
	var _newTag := ""
	# 复制体一律不带 tag -- 原行的 tag 是用户给原行起的, 照抄会让两行身份键撞车.
	_copy.erase(str(_table.get("tagKey", "tag")))
	if SCHEMA.IdIsInt(_table):
		# 不自动生成 tag -- 身份按新名称识别.
		_copy[str(_table.get("idKey", "id"))] = 1
	else:
		# 字符串主键表 (人物) -- 副本换一个新 id, 不写 tag.
		var _idKey := str(_table.get("idKey", "id"))
		# 已有的身份键列表
		var _existingIds: Array = []
		# 遍历现有行收集身份键
		for _rawRow in (_data as Array):
			if _rawRow is Dictionary:
				_existingIds.append(SCHEMA.RowId(_table, _rawRow))
		_newTag = SCHEMA.UniqueId(str(_copy.get(_idKey, _table.get("idPrefix", "newId"))), _existingIds)
		_copy[_idKey] = _newTag
	# 副本行的身份键
	var _identity := SCHEMA.RowId(_table, _copy)
	# 当前表的行数组
	var _rows: Array = _data
	# 当前行在数组中的下标
	var _index := _rows.find(_row)
	_rows.insert(_index + 1 if _index >= 0 else 0, _copy)
	SCHEMA.RenumberIds(_table, _rows)
	MarkNew(currentTableId, _identity)
	currentRowId = _identity
	binding = true
	searchEdit.text = ""
	binding = false
	MarkDirty()
	# 刷新列表与标题并提示复制成功
	RefreshRowList(true)
	UpdateRowTitle()
	SetStatus("已复制为：%s" % _identity, false)


# 删除当前行的确认入口
func OnDeletePressed() -> void:
	if not CanLeaveForm():
		return
	# 当前表的 schema 定义
	var _table := SCHEMA.GetTable(currentTableId)
	if _table.is_empty() or currentRowId.is_empty():
		return
	# 当前表的存储类型
	var _kind := str(_table.get("kind", ""))
	if _kind == SCHEMA.KIND_SINGLE:
		return
	# 当前行的完整显示名称
	var _label := "%s · %s" % [str(_table.get("label", currentTableId)), currentRowId]
	AskConfirm("删除 %s？\n删除只改内存，点「保存」后才会写盘。" % _label, "delete", currentRowId)


# 从内存数据里删除当前行
func DeleteCurrentRow() -> void:
	# 当前表的 schema 定义
	var _table := SCHEMA.GetTable(currentTableId)
	# 当前表的配置数据
	var _data: Variant = store.GetData(currentTableId)
	if _table.is_empty() or _data == null:
		return
	# 要删除的行 id
	var _rowId := currentRowId
	if str(_table.get("kind", "")) == SCHEMA.KIND_DICT:
		(_data as Dictionary).erase(_rowId)
	else:
		# 当前表的行数组
		var _rows: Array = _data
		# 遍历行数组查找待删行
		for _index in range(_rows.size()):
			if _rows[_index] is Dictionary and SCHEMA.RowId(_table, _rows[_index]) == _rowId:
				_rows.remove_at(_index)
				break
	if newIds.has(currentTableId):
		(newIds[currentTableId] as Dictionary).erase(_rowId)
	if str(_table.get("kind", "")) == SCHEMA.KIND_LIST and _data is Array:
		SCHEMA.RenumberIds(_table, _data)
	MarkDirty()
	# 清空当前行并刷新列表与状态提示
	currentRowId = ""
	RefreshRowList(true)
	UpdateRowTitle()
	SetStatus("已删除：%s（未写盘）" % _rowId, false)


# 把指定行标记为本次新建
func MarkNew(tableId: String, rowId: String) -> void:
	if not newIds.has(tableId):
		newIds[tableId] = {}
	(newIds[tableId] as Dictionary)[rowId] = true


# 判断指定行是否为本次新建
func IsNew(tableId: String, rowId: String) -> bool:
	if not newIds.has(tableId):
		return false
	return (newIds[tableId] as Dictionary).has(rowId)


# ==================== 校验 / 保存 / 重载 ====================

func OnValidatePressed() -> void:
	if not CanLeaveForm():
		return
	# 字段类型定义的快照数据
	var _types := typeStore.Snapshot() if typeStore != null else {}
	findings = VALIDATOR.Validate(store.tables, store.baseDir, _types)
	ShowFindings(findings)
	# 校验发现中的错误数量
	var _errors := VALIDATOR.CountLevel(findings, VALIDATOR.LEVEL_ERROR)
	# 校验发现中的警告数量
	var _warnings := VALIDATOR.CountLevel(findings, VALIDATOR.LEVEL_WARNING)
	if _errors == 0 and _warnings == 0:
		SetStatus("校验通过：没有发现问题", false)
	elif _errors == 0:
		SetStatus("校验完成：0 错误，%d 警告（可以保存）" % _warnings, false)
	else:
		SetStatus("校验完成：%d 错误，%d 警告（保存会被阻止）" % [_errors, _warnings], true)


# 保存全部有改动的表与类型定义
func OnSavePressed() -> void:
	# 字段类型定义是否有未保存改动
	var _typesDirty := typeStore != null and typeStore.dirty
	if dirty.is_empty() and not _typesDirty:
		SetStatus("没有未保存的修改", false)
		return
	if not CanLeaveForm():
		return
	# 校验发现的警告数量
	var _warnings := 0
	if not dirty.is_empty():
		# 字段类型定义的快照数据
		var _types := typeStore.Snapshot() if typeStore != null else {}
		findings = VALIDATOR.Validate(store.tables, store.baseDir, _types)
		ShowFindings(findings)
		# 校验发现中的错误数量
		var _errors := VALIDATOR.CountLevel(findings, VALIDATOR.LEVEL_ERROR)
		_warnings = VALIDATOR.CountLevel(findings, VALIDATOR.LEVEL_WARNING)
		if _errors > 0:
			SetStatus("有 %d 个错误，已阻止写盘。点下方问题可跳到对应记录。" % _errors, true)
			return
	# 保存成功的表 id 列表
	var _saved: Array = []
	# 保存失败的信息列表
	var _failed: Array = []
	# 遍历全部表
	for _table in SCHEMA.AllTables():
		# 当前表的 id
		var _tableId := str(_table.get("id", ""))
		if not dirty.has(_tableId):
			continue
		NormalizeTableTypes(_tableId)
		SCHEMA.PrepareForSave(_table, store.GetData(_tableId))
		# 当前表的保存结果
		var _result: Dictionary = store.SaveTable(_tableId)
		if bool(_result.get("ok", false)):
			_saved.append(_tableId)
			ClearDirty(_tableId)
			newIds.erase(_tableId)
		else:
			_failed.append("%s：%s" % [_tableId, str(_result.get("error", "写入失败"))])
	# 字段类型定义是否保存成功
	var _typesSaved := false
	if _typesDirty:
		# 保存类型定义的结果
		var _typeResult: Dictionary = typeStore.SaveTypes()
		if bool(_typeResult.get("ok", false)):
			_typesSaved = true
		else:
			_failed.append("fieldTypes：%s" % str(_typeResult.get("error", "写入失败")))
	RefreshRowList(false, false)
	RebuildForm()
	UpdateSaveButton()
	if _failed.is_empty():
		# 保存结果说明片段
		var _parts: Array = []
		if not _saved.is_empty():
			_parts.append("内容 %d 张表：%s" % [_saved.size(), " / ".join(_saved)])
		if _typesSaved:
			_parts.append("字段类型定义")
		# 警告数量后缀文字
		var _suffix := ""
		if _warnings > 0:
			_suffix = "（%d 条警告未阻止保存）" % _warnings
		SetStatus("已保存%s%s。旧文件已备份为 .bak；发布前记得递增 content_version 并运行 tools/build_content.py。" % [_suffix, "：" + "；".join(_parts) if not _parts.is_empty() else ""], false)
	else:
		SetStatus("部分写入失败：" + "；".join(_failed), true)


# 只保存当前选中的表
func OnSaveCurrentPressed() -> void:
	# 当前表 id
	var _tableId := currentTableId
	if _tableId.is_empty() or not dirty.has(_tableId):
		SetStatus("当前表没有未保存修改（全量保存用「保存」）", false)
		return
	if not CanLeaveForm():
		return
	# 字段类型定义的快照数据
	var _types := typeStore.Snapshot() if typeStore != null else {}
	findings = VALIDATOR.Validate(store.tables, store.baseDir, _types)
	ShowFindings(findings)
	# 当前表的错误数量
	var _errors := 0
	# 遍历校验发现统计当前表错误
	for _finding in findings:
		if str(_finding.get("table", "")) == _tableId 				and str(_finding.get("level", "")) == VALIDATOR.LEVEL_ERROR:
			_errors += 1
	if _errors > 0:
		SetStatus("当前表有 %d 个错误，已阻止写盘。" % _errors, true)
		return
	# 当前表的 schema 定义
	var _table := SCHEMA.GetTable(_tableId)
	NormalizeTableTypes(_tableId)
	SCHEMA.PrepareForSave(_table, store.GetData(_tableId))
	# 当前表的保存结果
	var _result: Dictionary = store.SaveTable(_tableId)
	if bool(_result.get("ok", false)):
		ClearDirty(_tableId)
		newIds.erase(_tableId)
		SetStatus("已保存当前表：%s（旧文件备份 .bak）" % str(_table.get("label", _tableId)), false)
	else:
		SetStatus("当前表保存失败：%s" % str(_result.get("error", "写入失败")), true)
	# prepare for save 可能按名称补 name 或删掉空 tag, 列表要跟着内存数据重刷, 避免键与行脱钩.
	RefreshRowList(false, false)
	RebuildForm()
	UpdateSaveButton()


# 保存前按类型定义规范化数字映射字段的值
func NormalizeTableTypes(tableId: String) -> void:
	# 当前表的 schema 定义
	var _table := SCHEMA.GetTable(tableId)
	# 当前表的配置数据
	var _data: Variant = store.GetData(tableId)
	if _table.is_empty() or _data == null:
		return
	# 当前表的存储类型
	var _kind := str(_table.get("kind", ""))
	# 知识库 / 性格库自定义单例表：全部 id 字段与分值强制整型，避免 JSON 往返写出 1.0
	if _kind == SCHEMA.KIND_SINGLE and tableId in ["knowledge", "personality"]:
		NormalizeIntFieldsDeep(_data as Dictionary)
		return
	# 需要规范化的行列表
	var _rows: Array = []
	if _kind == SCHEMA.KIND_SINGLE:
		_rows = [_data]
	elif _kind == SCHEMA.KIND_LIST:
		_rows = _data as Array
	else:
		return
	# 遍历表里的全部字段
	for _field in SCHEMA.AllFields(_table):
		if str(_field.get("type", "")) != "numMap":
			continue
		# 当前字段的键名
		var _fieldKey := str(_field.get("key", ""))
		# 遍历需要处理的行
		for _row in _rows:
			if not (_row is Dictionary):
				continue
			# 当前行里该字段的映射值
			var _map: Variant = (_row as Dictionary).get(_fieldKey, null)
			if not (_map is Dictionary):
				continue
			# 遍历映射里的每个键
			for _mapKey in (_map as Dictionary).keys():
				# 当前映射键对应的值
				var _value: Variant = (_map as Dictionary)[_mapKey]
				# 当前映射值应使用的类型
				var _typeName := MapType(tableId, _fieldKey, str(_mapKey), _value)
				if _typeName == "int" and _value is float and is_equal_approx(float(_value), roundf(float(_value))):
					(_map as Dictionary)[_mapKey] = int(roundf(float(_value)))
				elif _typeName == "float" and _value is int:
					(_map as Dictionary)[_mapKey] = float(_value)


# 递归把整数字段里的浮点整数转回 int（id / typeId / axisId / value / itemIds / version）
func NormalizeIntFieldsDeep(value: Variant, parentKey: String = "") -> void:
	if value is Dictionary:
		for _key in (value as Dictionary).keys():
			var _k := str(_key)
			var _child: Variant = (value as Dictionary)[_key]
			if _child is Dictionary or _child is Array:
				NormalizeIntFieldsDeep(_child, _k)
			elif _child is float and _k in ["id", "typeId", "axisId", "value", "version"] and is_equal_approx(float(_child), roundf(float(_child))):
				(value as Dictionary)[_key] = int(roundf(float(_child)))
	elif value is Array:
		if parentKey == "itemIds":
			for _i in range((value as Array).size()):
				var _v: Variant = (value as Array)[_i]
				if _v is float and is_equal_approx(float(_v), roundf(float(_v))):
					(value as Array)[_i] = int(roundf(float(_v)))
		else:
			for _item in (value as Array):
				NormalizeIntFieldsDeep(_item, parentKey)


# 重读前确认是否丢弃未保存修改
func OnReloadPressed() -> void:
	if dirty.is_empty() and (typeStore == null or not typeStore.dirty):
		LoadStore()
		return
	AskConfirm("有未保存的修改，重读会全部丢弃。继续？", "reload", null)


# 在底部列表展示校验发现
func ShowFindings(findings: Array) -> void:
	findingList.clear()
	if findings.is_empty():
		findingList.hide()
		return
	# 遍历校验发现
	for _finding in findings:
		# 当前发现的级别
		var _level := str(_finding.get("level", ""))
		# 当前发现所属的表 id
		var _tableId := str(_finding.get("table", ""))
		# 当前发现所属表的 schema 定义
		var _table := SCHEMA.GetTable(_tableId)
		# 当前发现所属表的显示名称
		var _tableLabel := str(_table.get("label", _tableId))
		# 当前发现对应的行 id
		var _row := str(_finding.get("row", ""))
		# 当前发现对应的字段名
		var _field := str(_finding.get("field", ""))
		# 当前发现的级别文字
		var _prefix := "错误" if _level == VALIDATOR.LEVEL_ERROR else "警告"
		# 问题条目的开头文字
		var _text := "[%s] %s" % [_prefix, _tableLabel]
		if not _row.is_empty():
			_text += " · " + _row
		if not _field.is_empty():
			_text += " · " + _field
		_text += "：" + str(_finding.get("message", ""))
		# 新增问题条目并记录下标
		var _index := findingList.add_item(_text)
		findingList.set_item_custom_fg_color(_index, COLOR_ERROR if _level == VALIDATOR.LEVEL_ERROR else COLOR_WARNING)
		findingList.set_item_tooltip(_index, _text)
	findingList.show()


# 激活校验问题时跳到对应表, 行与字段
func OnFindingActivated(index: int) -> void:
	if index < 0 or index >= findings.size():
		return
	# 当前选中的校验发现
	var _finding: Dictionary = findings[index]
	# 当前发现所属的表 id
	var _tableId := str(_finding.get("table", ""))
	if SCHEMA.GetTable(_tableId).is_empty():
		SetStatus("%s 由地图数据编辑器维护，本页不编辑" % _tableId, true)
		return
	if not CanLeaveForm():
		return
	SelectTable(_tableId)
	# 当前发现对应的行 id
	var _row := str(_finding.get("row", ""))
	if not _row.is_empty():
		SelectRowById(_row)
	# 当前发现对应的字段名
	var _field := str(_finding.get("field", ""))
	if not _field.is_empty():
		# 当前字段对应的编辑控件
		var _control: Variant = fieldControls.get(_field)
		if _control is Control and is_instance_valid(_control):
			(_control as Control).grab_focus()


# 数据改动后清空过期的校验发现
func InvalidateFindings() -> void:
	if findings.is_empty():
		return
	findings.clear()
	findingList.clear()
	findingList.hide()


# 更新底部状态栏文字与颜色
func SetStatus(text: String, isError: bool) -> void:
	if statusLabel == null:
		return
	statusLabel.text = text
	if isError:
		statusLabel.add_theme_color_override("font_color", COLOR_ERROR)
	else:
		statusLabel.remove_theme_color_override("font_color")


# ==================== 确认框 ====================

## 通用文本输入弹窗：标题 + 提示 + 单行输入 + 确定。
func AskText(title: String, hint: String, initial: String, onOk: Callable) -> void:
	if textDialog == null:
		textDialog = AcceptDialog.new()
		textDialog.title = "输入"
		textDialog.ok_button_text = "确定"
		textDialogEdit = LineEdit.new()
		textDialogEdit.custom_minimum_size = Vector2(320, 0)
		var _box := VBoxContainer.new()
		_box.add_child(textDialogEdit)
		textDialog.add_child(_box)
		textDialog.confirmed.connect(func() -> void:
			if textDialogCallback.is_valid():
				textDialogCallback.call(textDialogEdit.text))
		add_child(textDialog)
	textDialog.title = title
	textDialog.dialog_text = hint
	textDialogEdit.text = initial
	textDialogCallback = onOk
	textDialog.popup_centered(Vector2i(380, 140))
	textDialogEdit.grab_focus()


## 事件选择弹窗：从参数表事件名（中文）里挑一条，或输入自定义事件名。
func AskEventPick(events: Dictionary) -> void:
	if eventPickDialog == null:
		eventPickDialog = AcceptDialog.new()
		eventPickDialog.title = "添加事件"
		eventPickDialog.ok_button_text = "添加"
		eventPickOption = OptionButton.new()
		eventPickOption.custom_minimum_size = Vector2(320, 0)
		eventPickCustom = LineEdit.new()
		eventPickCustom.custom_minimum_size = Vector2(320, 0)
		eventPickCustom.placeholder_text = "或输入自定义事件名（英文键，如 sleep / eat）"
		var _box := VBoxContainer.new()
		var _hint := Label.new()
		_hint.text = "选择要配置数值的事件（与情绪事件同名时同一事件同时影响两边）"
		_hint.add_theme_color_override("font_color", COLOR_MUTED)
		_box.add_child(_hint)
		_box.add_child(eventPickOption)
		_box.add_child(eventPickCustom)
		eventPickDialog.add_child(_box)
		eventPickDialog.confirmed.connect(func() -> void:
			if not eventPickCallback.is_valid():
				return
			# 自定义事件名优先
			var _picked := str(eventPickCustom.text).strip_edges()
			if _picked.is_empty() and eventPickOption.item_count > 0:
				_picked = str(eventPickOption.get_item_metadata(eventPickOption.selected))
			if not _picked.is_empty():
				eventPickCallback.call(_picked))
		add_child(eventPickDialog)
	# 重新填选项：规则表专用名 + 参数表事件中文名, 只列尚未配置的
	eventPickOption.clear()
	eventPickCustom.text = ""
	var _labels := EventNameTable()
	for _eventId in _labels.keys():
		var _key := str(_eventId)
		if events.has(_key):
			continue
		eventPickOption.add_item(str(_labels[_eventId]))
		eventPickOption.set_item_metadata(eventPickOption.item_count - 1, _key)
	if eventPickOption.item_count == 0:
		eventPickOption.add_item("（参数表里的事件都配过了，可在下面输入自定义事件名）")
		eventPickOption.set_item_metadata(0, "")
	eventPickOption.select(0)
	eventPickCallback = func(eventId: String) -> void:
		if events.has(eventId):
			SetStatus("事件「%s」已在表里" % EventLabel(eventId), true)
			return
		events[eventId] = {}
		MarkDirty()
		UpdateSaveButton()
		RebuildForm()
		# 滚到新加的行为卡片
		ScrollToNewestCard()
	eventPickDialog.popup_centered(Vector2i(400, 190))


func AskConfirm(text: String, action: String, payload: Variant) -> void:
	if confirmDialog == null:
		confirmDialog = ConfirmationDialog.new()
		confirmDialog.title = "请确认"
		confirmDialog.ok_button_text = "确定"
		confirmDialog.cancel_button_text = "取消"
		confirmDialog.confirmed.connect(OnConfirm)
		confirmDialog.canceled.connect(func() -> void:
			confirmAction = ""
			# 取消时清空动作, 确定时记录动作并弹出确认框
			confirmPayload = null
		)
		add_child(confirmDialog)
	confirmAction = action
	confirmPayload = payload
	confirmDialog.dialog_text = text
	confirmDialog.popup_centered(Vector2i(420, 160))


# 执行确认对话框对应的动作
func OnConfirm() -> void:
	# 取出待执行的动作标识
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


# 测试辅助方法, 切换并选中指定表
func DebugSelectTable(tableId: String) -> bool:
	if SCHEMA.GetTable(tableId).is_empty():
		return false
	SelectTable(tableId)
	return currentTableId == tableId


# 测试辅助方法, 选中指定行
func DebugSelectRow(rowId: String) -> bool:
	return SelectRowById(rowId)


# 测试辅助方法, 取当前列表的行 id
func DebugRowIds() -> Array:
	return listIds.duplicate()


# 测试辅助方法, 取当前选中的行 id
func DebugCurrentRowId() -> String:
	return currentRowId


# 测试辅助方法, 取表单子控件数量
func DebugFormChildCount() -> int:
	return form.get_child_count() if form != null else 0


# 测试辅助方法, 取有未保存改动的表列表
func DebugDirtyTables() -> Array:
	return dirty.keys()


# 测试辅助方法, 取校验发现数量
func DebugFindingCount() -> int:
	return findings.size()


# 测试辅助方法, 取错误数量
func DebugErrorCount() -> int:
	return VALIDATOR.CountLevel(findings, VALIDATOR.LEVEL_ERROR)


# 测试辅助方法, 取警告数量
func DebugWarningCount() -> int:
	return VALIDATOR.CountLevel(findings, VALIDATOR.LEVEL_WARNING)
