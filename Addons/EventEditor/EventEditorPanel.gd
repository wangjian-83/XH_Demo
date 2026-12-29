@tool
extends VBoxContainer

## 事件编辑器面板, 脚本内构建 UI, 不依赖 tscn.
## 可视化编辑 NPC 对话 / 战斗 / 奖励事件图, 保存到 res 下的 Assets/Config/data/dialogues/ 目录.
## 插件只在编辑器内工作, 游戏运行时不会加载这里.

const STORE_SCRIPT := preload("res://Addons/EventEditor/EventGraphStore.gd")
# 事件图画布脚本, 直角折线连线
const EVENT_GRAPH_CANVAS := preload("res://Addons/EventEditor/EventGraphCanvas.gd")
# 可搜索选择器, 与数据编辑器/随机地图面板同一款.
const PICKER := preload("res://Addons/DataEditor/QuestTargetPicker.gd")

# 事件图数据的默认存放目录.
const DIALOGUE_DIR := "res://Assets/Config/data/dialogues"
# 对话节点在键与元数据里使用的种类名.
const KIND_DIALOGUE := "dialogue"
# 动作节点在键与元数据里使用的种类名.
const KIND_TRIGGER := "trigger"
# 添加节点下拉可创建的类型顺序表.
const ADD_TYPES := ["dialogue", "battle", "reward", "teleport", "imprison", "quest", "panel", "request"]
# 与添加类型顺序对应的中文标签.
const ADD_TYPE_LABELS := ["对话节点", "战斗触发", "奖励触发", "传送节点", "禁锢节点", "任务触发", "打开功能面板", "交付请求"]
## 事件"打开功能面板", 面板编号 对应 参数键 与 候选来源表.
## 候选都读数据编辑器维护的 data 表; 事件里只做下拉选择.
const PANEL_DEFS := {
	"npcShop": {"label": "NPC 商店", "argKey": "shop", "table": "npcShops", "keyField": "tagOrName"},
	"learnList": {"label": "学习列表", "argKey": "teach", "table": "npcTeach", "keyField": "tagOrName"},
	"craft": {"label": "制作面板", "argKey": "door", "table": "craftDoors", "keyField": "id"},
}
# 输入端口颜色, 偏蓝色.
const INPUT_COLOR := Color(0.55, 0.8, 1.0)
# 输出端口颜色, 偏橙色.
const OUTPUT_COLOR := Color(1.0, 0.75, 0.4)
# 图节点最小宽度.
const LABEL_WIDTH := 240.0
# 节点种类与编号拼接用的分隔符.
const KEY_SEP := "\u0001"

# 事件图存储脚本实例, 负责读写与校验数据.
var store: RefCounted = null
# 当前编辑的事件图数据字典.
var data: Dictionary = {}
# 当前事件图文件路径, 空串表示未保存.
var filePath := ""
# 左右分栏容器.
var split: HSplitContainer = null
# 事件图画布控件.
var graphEdit: GraphEdit = null
# 右侧属性栏容器.
var propsBox: VBoxContainer = null
# 对话选项编辑区容器.
var optionsBox: VBoxContainer = null
# 顶部文件信息标签.
var fileLabel: Label = null
# 底部状态栏标签.
var status: Label = null
# 顶部标签输入框.
var tagEdit: LineEdit = null
# 节点类型选择下拉.
var addTypePicker: OptionButton = null
# 打开事件图的文件对话框.
var openDialog: EditorFileDialog = null
# 另存为的文件对话框.
var saveDialog: EditorFileDialog = null
# 通用消息弹窗.
var message: AcceptDialog = null
# 新建事件图确认框.
var newDialog: ConfirmationDialog = null
# 新建对话框里的标签输入框.
var newTagEdit: LineEdit = null
# 图右键弹出菜单.
var addMenu: PopupMenu = null
# 弹出添加菜单时记录的图坐标.
var popupGraphPos := Vector2.ZERO

# 节点唯一键到图节点名字的映射.
var keyToName: Dictionary = {}
# 图节点名字到唯一键的映射.
var nameToKey: Dictionary = {}
# 当前选中节点种类.
var selectedKind := ""
# 当前选中节点编号.
var selectedId := ""
# 当前所有选中节点的键集合.
var selectedKeys: Dictionary = {}

# 对话属性栏, 说话人输入框.
var fSpeaker: LineEdit = null
# 对话属性栏, 对话文本输入框.
var fText: TextEdit = null
# 对话属性栏, 立绘路径输入框.
var fPortrait: LineEdit = null
# 对话属性栏, 界面类型数值框.
var fUitype: SpinBox = null
# 对话属性栏, 无选项时的继续对话编号选择器.
var fContinue: Button = null
# 战斗属性栏, 敌人行容器与各行选择器.
var fEnemiesBox: VBoxContainer = null
var fEnemyRows: Array = []
# 战斗属性栏, 等级数值框.
var fLevel: SpinBox = null
# 战斗属性栏, 胜利条件下拉.
var fRequire: OptionButton = null
# 战斗属性栏, 回合上限数值框.
var fMaxRounds: SpinBox = null
# 战斗属性栏, 金币奖励数值框.
var fGold: SpinBox = null
# 战斗属性栏, 物品行容器与各行状态.
var fItemsBox: VBoxContainer = null
var fItemRows: Array = []
# 传送属性栏, 目标横坐标数值框.
var fX: SpinBox = null
# 传送属性栏, 目标纵坐标数值框.
var fY: SpinBox = null
# 禁锢属性栏, 禁锢方式下拉.
var fMode: OptionButton = null
# 禁锢属性栏, 按时间秒数数值框.
var fTime: SpinBox = null
# 禁锢属性栏, 按回合数数值框.
var fTurns: SpinBox = null
# 任务属性栏, 任务选择器.
var fQuestId: Button = null
# 任务属性栏, 材料爆率倍率数值框.
var fLootBonus: SpinBox = null
# 交付请求属性栏, 需求物品行容器与各行状态.
var fReqItemsBox: VBoxContainer = null
var fReqItemRows: Array = []
# 交付请求属性栏, 物品不足与交付完成分支的对话选择器.
var fPoorNode: Button = null
var fDoneNode: Button = null
# 面板属性栏, 面板编号下拉.
var fPanelId: OptionButton = null
# 面板属性栏, 面板参数候选下拉.
var fPanelArg: OptionButton = null
# 面板属性栏, 参数下拉的容器.
var fPanelArgBox: VBoxContainer = null
# 面板属性栏, 面板定义之外保留的参数副本.
var fPanelExtra: Dictionary = {}
# 奖励属性栏, 奖励行容器.
var fRewardsBox: VBoxContainer = null
# 奖励属性栏, 各行状态列表.
var fRewardRows: Array = []
# 约束属性栏, 约束行容器.
var fConstraintsBox: VBoxContainer = null
# 约束属性栏, 各行状态列表.
var fConstraintRows: Array = []
# 候选选择弹窗.
var pickPopup: PopupPanel = null
# 候选选择弹窗的标题标签.
var pickTitle: Label = null
# 候选选择弹窗的搜索框.
var pickSearch: LineEdit = null
# 候选选择弹窗的候选列表.
var pickList: ItemList = null
# 当前正在编辑的奖励或约束行.
var pickRow: Dictionary = {}
# 已加载数据表的缓存.
var rewardTables: Dictionary = {}
# 属性栏底部的错误提示标签.
var fError: Label = null
# 对话属性栏, 选项行状态列表.
var fOptionRows: Array = []


# 控件就绪后创建存储脚本与界面, 并加载初始事件图.
func _ready() -> void:
	custom_minimum_size = Vector2(540, 420)
	store = STORE_SCRIPT.new()
	BuildUi()
	LoadInitial()


# ------------------------------------------------------------------ UI 搭建

func BuildUi() -> void:
	# 创建面板标题标签.
	var _head := Label.new()
	_head.text = "事件编辑器"
	_head.add_theme_font_size_override("font_size", 18)
	add_child(_head)

	# 创建工具栏容器并添加操作按钮.
	var _toolbar := HFlowContainer.new()
	_toolbar.add_theme_constant_override("h_separation", 6)
	_toolbar.add_theme_constant_override("v_separation", 4)
	add_child(_toolbar)
	AddButton(_toolbar, "新建", OnNewPressed)
	AddButton(_toolbar, "打开", OnOpenPressed)
	AddButton(_toolbar, "保存", OnSave)
	AddButton(_toolbar, "另存为", OnSaveAs)
	AddButton(_toolbar, "校验", OnValidate)

	# 创建节点类型工具栏.
	var _nodeBar := HFlowContainer.new()
	_nodeBar.add_theme_constant_override("h_separation", 6)
	_nodeBar.add_theme_constant_override("v_separation", 4)
	add_child(_nodeBar)
	# 节点类型提示标签.
	var _typeLabel := Label.new()
	_typeLabel.text = "节点类型："
	_nodeBar.add_child(_typeLabel)
	addTypePicker = OptionButton.new()
	addTypePicker.custom_minimum_size = Vector2(130, 0)
	# 按添加类型标签填充下拉选项.
	for _labelText in ADD_TYPE_LABELS:
		addTypePicker.add_item(str(_labelText))
	_nodeBar.add_child(addTypePicker)
	AddButton(_nodeBar, "添加节点", OnAddNode)
	AddButton(_nodeBar, "删除选中", OnDeleteSelected)

	# 创建标签栏容器.
	var _tagBar := HBoxContainer.new()
	_tagBar.add_theme_constant_override("h_separation", 6)
	add_child(_tagBar)
	# 标签输入提示.
	var _tagLabel := Label.new()
	_tagLabel.text = "标签："
	_tagBar.add_child(_tagLabel)
	tagEdit = LineEdit.new()
	tagEdit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tagEdit.text_changed.connect(OnTagChanged)
	_tagBar.add_child(tagEdit)

	fileLabel = Label.new()
	fileLabel.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fileLabel.modulate = Color(0.75, 0.85, 0.95)
	add_child(fileLabel)

	split = HSplitContainer.new()
	split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(split)

	graphEdit = EVENT_GRAPH_CANVAS.new() as GraphEdit
	graphEdit.custom_minimum_size = Vector2(230, 260)
	graphEdit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	graphEdit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# 开启裁剪与网格显示, 调整吸附距离并关闭小地图.
	graphEdit.clip_contents = true
	graphEdit.show_grid = true
	graphEdit.snapping_enabled = true
	graphEdit.snapping_distance = 20
	graphEdit.minimap_enabled = false
	graphEdit.add_valid_connection_type(0, 0)
	# 绑定连线 断开 右键菜单 删除 选择与拖动结束等画布信号.
	graphEdit.connection_request.connect(OnConnectionRequest)
	graphEdit.disconnection_request.connect(OnDisconnectionRequest)
	graphEdit.popup_request.connect(OnGraphPopupRequest)
	graphEdit.delete_nodes_request.connect(OnDeleteNodesRequest)
	graphEdit.node_selected.connect(OnNodeSelected)
	graphEdit.node_deselected.connect(OnNodeDeselected)
	graphEdit.end_node_move.connect(OnEndNodeMove)
	graphEdit.connect("RouteEdited", Callable(self, "OnRouteEdited"))
	graphEdit.connect("AnchorEdited", Callable(self, "OnAnchorEdited"))
	split.add_child(graphEdit)

	# 创建右侧属性栏的滚动容器.
	var _sideScroll := ScrollContainer.new()
	_sideScroll.custom_minimum_size = Vector2(250, 0)
	_sideScroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_sideScroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	split.add_child(_sideScroll)
	propsBox = VBoxContainer.new()
	propsBox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sideScroll.add_child(propsBox)

	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.modulate = Color(0.75, 0.85, 0.95)
	add_child(status)

	message = AcceptDialog.new()
	message.title = "事件编辑器"
	add_child(message)

	addMenu = PopupMenu.new()
	addMenu.add_item("生成", 1000)
	addMenu.set_item_disabled(0, true)
	addMenu.add_separator()
	# 填充右键菜单里的添加类型条目.
	for _i in range(ADD_TYPE_LABELS.size()):
		addMenu.add_item(str(ADD_TYPE_LABELS[_i]), _i)
	addMenu.id_pressed.connect(OnAddMenuId)
	add_child(addMenu)

	pickPopup = PopupPanel.new()
	pickPopup.size = Vector2i(380, 460)
	# 创建候选弹窗的内容容器.
	var _pickBox := VBoxContainer.new()
	_pickBox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pickBox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_pickBox.add_theme_constant_override("separation", 4)
	pickPopup.add_child(_pickBox)
	# 创建弹窗标题标签并挂到内容容器.
	pickTitle = Label.new()
	_pickBox.add_child(pickTitle)
	pickSearch = LineEdit.new()
	pickSearch.placeholder_text = "搜索编号或名称"
	pickSearch.text_changed.connect(OnRewardPickSearch)
	_pickBox.add_child(pickSearch)
	# 创建候选列表并绑定选中回调, 最后挂出弹窗.
	pickList = ItemList.new()
	pickList.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pickList.item_selected.connect(OnRewardPickSelected)
	_pickBox.add_child(pickList)
	add_child(pickPopup)

	newDialog = ConfirmationDialog.new()
	newDialog.title = "新建事件图"
	newDialog.ok_button_text = "新建"
	newDialog.confirmed.connect(OnNewConfirmed)
	# 创建新建对话框的内容容器.
	var _newBox := VBoxContainer.new()
	_newBox.add_theme_constant_override("separation", 6)
	# 新建对话框里的标签提示.
	var _newLabel := Label.new()
	_newLabel.text = "标签（同时作为默认文件名）"
	_newBox.add_child(_newLabel)
	newTagEdit = LineEdit.new()
	newTagEdit.custom_minimum_size = Vector2(320, 0)
	_newBox.add_child(newTagEdit)
	newDialog.add_child(_newBox)
	add_child(newDialog)

	if Engine.is_editor_hint():
		openDialog = EditorFileDialog.new()
		openDialog.title = "打开事件图"
		openDialog.file_mode = EditorFileDialog.FILE_MODE_OPEN_FILE
		openDialog.access = EditorFileDialog.ACCESS_RESOURCES
		openDialog.filters = PackedStringArray(["*.json ; 事件图数据"])
		openDialog.current_dir = DIALOGUE_DIR
		openDialog.file_selected.connect(OnOpenFileSelected)
		add_child(openDialog)

		saveDialog = EditorFileDialog.new()
		saveDialog.title = "事件图另存为"
		saveDialog.file_mode = EditorFileDialog.FILE_MODE_SAVE_FILE
		saveDialog.access = EditorFileDialog.ACCESS_RESOURCES
		saveDialog.filters = PackedStringArray(["*.json ; 事件图数据"])
		saveDialog.current_dir = DIALOGUE_DIR
		saveDialog.file_selected.connect(OnSaveFileSelected)
		add_child(saveDialog)

	# 创建底部留白占位控件.
	var _tail := Control.new()
	_tail.custom_minimum_size = Vector2(0, 14)
	_tail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_tail)


# 创建按钮并绑定回调, 返回按钮实例.
func AddButton(parent: Node, text: String, callback: Callable) -> Button:
	# 创建按钮实例并设置文字与回调.
	var _button := Button.new()
	_button.text = text
	_button.pressed.connect(callback)
	parent.add_child(_button)
	return _button


# 在属性栏添加分隔线与小节标题.
func AddSection(text: String) -> void:
	# 创建小节分隔线.
	var _separator := HSeparator.new()
	propsBox.add_child(_separator)
	# 创建小节标题标签.
	var _label := Label.new()
	_label.text = text
	_label.add_theme_font_size_override("font_size", 15)
	propsBox.add_child(_label)


# 在属性栏添加标签与单行输入框.
func AddLine(labelText: String, value: String) -> LineEdit:
	# 创建字段标签.
	var _label := Label.new()
	_label.text = labelText
	_label.add_theme_font_size_override("font_size", 13)
	propsBox.add_child(_label)
	# 创建单行输入框.
	var _edit := LineEdit.new()
	_edit.text = value
	propsBox.add_child(_edit)
	return _edit


# 在属性栏添加标签与只读值标签.
func AddReadonly(labelText: String, value: String) -> Label:
	# 创建字段标签.
	var _label := Label.new()
	_label.text = labelText
	_label.add_theme_font_size_override("font_size", 13)
	propsBox.add_child(_label)
	# 创建只读值标签.
	var _valueLabel := Label.new()
	_valueLabel.text = value
	_valueLabel.add_theme_font_size_override("font_size", 15)
	_valueLabel.modulate = Color(0.85, 0.9, 0.95)
	propsBox.add_child(_valueLabel)
	return _valueLabel


# 在属性栏添加标签与整数数值框.
func AddSpin(labelText: String, value: int, minValue: int, maxValue: int, step: float = 1.0) -> SpinBox:
	# 创建字段标签.
	var _label := Label.new()
	_label.text = labelText
	_label.add_theme_font_size_override("font_size", 13)
	propsBox.add_child(_label)
	# 创建数值框并设置范围与初值.
	var _spin := SpinBox.new()
	_spin.min_value = minValue
	_spin.max_value = maxValue
	_spin.step = step
	_spin.value = value
	propsBox.add_child(_spin)
	return _spin


# 在横向容器里添加内联数值框.
func AddInlineSpin(parent: HBoxContainer, labelText: String, value: int, maxValue: int) -> SpinBox:
	# 创建单个字段的纵向容器.
	var _box := VBoxContainer.new()
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_box.add_theme_constant_override("separation", 2)
	# 创建内联字段标签.
	var _label := Label.new()
	_label.text = labelText
	_label.add_theme_font_size_override("font_size", 13)
	_box.add_child(_label)
	# 创建内联数值框, 最小值固定为 1.
	var _spin := SpinBox.new()
	_spin.min_value = 1
	_spin.max_value = maxValue
	_spin.step = 1.0
	_spin.value = value
	_box.add_child(_spin)
	parent.add_child(_box)
	return _spin


# 在属性栏添加小节标题标签(无分隔线).
func AddRowSectionTitle(text: String) -> Label:
	var _label := Label.new()
	_label.text = text
	_label.add_theme_font_size_override("font_size", 13)
	propsBox.add_child(_label)
	return _label


## 对话节点选择器 -- 候选为当前事件图里的对话节点, 值写回节点编号.
func AddDialoguePicker(currentId: String) -> Button:
	var _picker := PICKER.new()
	_picker.Setup(DialogueNodeCandidates(), currentId)
	_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_picker.tooltip_text = "当前事件图里的对话节点；可输入 id / 说话人 / 文本筛选"
	propsBox.add_child(_picker)
	return _picker


## 数据表选择器 -- 读 Assets/Config/data/<table>.json, 按 tag / 名称作身份键.
func AddTablePicker(tableName: String, currentId: String, caption: String) -> Button:
	var _picker := PICKER.new()
	_picker.Setup(TableCandidates(tableName), currentId)
	_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_picker.tooltip_text = "%s表；可输入 id / tag / 名称筛选" % caption
	propsBox.add_child(_picker)
	return _picker


## 敌人一条 -- 选择器 + 删除, 记录到 fEnemyRows.
func AddEnemyRow(enemyId: String) -> void:
	var _row := HBoxContainer.new()
	_row.add_theme_constant_override("separation", 4)
	# 敌人队伍选择器.
	var _picker := PICKER.new()
	_picker.Setup(TableCandidates("enemies"), enemyId)
	_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_picker.tooltip_text = "敌人队伍，来自数据编辑器的敌人表"
	_row.add_child(_picker)
	# 删除该敌人行.
	var _remove := Button.new()
	_remove.text = "×"
	_remove.pressed.connect(func() -> void:
		if is_instance_valid(_row):
			_row.get_parent().remove_child(_row)
			_row.queue_free())
	_row.add_child(_remove)
	fEnemiesBox.add_child(_row)
	fEnemyRows.append({"row": _row, "picker": _picker})


## 物品一条 -- 物品选择器 + 数量 + 删除, 记录到 fItemRows.
func AddItemRow(itemId: String, qty: int) -> void:
	var _row := HBoxContainer.new()
	_row.add_theme_constant_override("separation", 4)
	# 物品选择器.
	var _picker := PICKER.new()
	_picker.Setup(TableCandidates("items"), itemId)
	_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_picker.tooltip_text = "物品，来自数据编辑器的物品表"
	_row.add_child(_picker)
	# 数量输入框.
	var _qty := SpinBox.new()
	_qty.min_value = 1
	_qty.max_value = 9999
	_qty.step = 1.0
	_qty.value = maxi(1, qty)
	_qty.custom_minimum_size = Vector2(64, 0)
	_row.add_child(_qty)
	# 删除该物品行.
	var _remove := Button.new()
	_remove.text = "×"
	_remove.pressed.connect(func() -> void:
		if is_instance_valid(_row):
			_row.get_parent().remove_child(_row)
			_row.queue_free())
	_row.add_child(_remove)
	fItemsBox.add_child(_row)
	fItemRows.append({"row": _row, "picker": _picker, "qty": _qty})


# 添加一条空白敌人行.
func OnAddEnemy() -> void:
	if fEnemiesBox != null:
		AddEnemyRow("")


# 添加一条空白物品行.
func OnAddItem() -> void:
	if fItemsBox != null:
		AddItemRow("", 1)


## 交付请求需求物品一条 -- 物品选择器 + 数量 + 删除, 记录到 fReqItemRows.
func AddReqItemRow(itemId: String, qty: int) -> void:
	var _row := HBoxContainer.new()
	_row.add_theme_constant_override("separation", 4)
	# 物品选择器.
	var _picker := PICKER.new()
	_picker.Setup(TableCandidates("items"), itemId)
	_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_picker.tooltip_text = "需求物品，来自数据编辑器的物品表"
	_row.add_child(_picker)
	# 需求数量输入框.
	var _qty := SpinBox.new()
	_qty.min_value = 1
	_qty.max_value = 9999
	_qty.step = 1.0
	_qty.value = maxi(1, qty)
	_qty.custom_minimum_size = Vector2(64, 0)
	_row.add_child(_qty)
	# 删除该需求行.
	var _remove := Button.new()
	_remove.text = "×"
	_remove.pressed.connect(func() -> void:
		if is_instance_valid(_row):
			_row.get_parent().remove_child(_row)
			_row.queue_free())
	_row.add_child(_remove)
	fReqItemsBox.add_child(_row)
	fReqItemRows.append({"row": _row, "picker": _picker, "qty": _qty})


# 添加一条空白需求物品行.
func OnAddReqItem() -> void:
	if fReqItemsBox != null:
		AddReqItemRow("", 1)


# 收集交付请求需求物品行, 空选择跳过.
func CollectReqItems() -> Array:
	var _out: Array = []
	for _rawRow in fReqItemRows:
		# 当前行状态字典
		var _row := AsDict(_rawRow)
		var _picker = _row.get("picker", null)
		var _picked := ""
		if _picker != null and _picker.has_method("GetCurrent"):
			_picked = str(_picker.GetCurrent()).strip_edges()
		if _picked.is_empty():
			continue
		var _qtyNode = _row.get("qty", null)
		var _qty := 1
		if _qtyNode is SpinBox:
			_qty = maxi(1, int((_qtyNode as SpinBox).value))
		_out.append({"Id": _picked, "Value": _qty})
	return _out


## 当前事件图里的对话节点候选, key 为节点编号.
func DialogueNodeCandidates() -> Array:
	var _out: Array = []
	for _rawKey in AsDict(data.get("Nodes", {})).keys():
		var _nodeId := str(_rawKey)
		var _node := AsDict(AsDict(data.get("Nodes", {}))[_rawKey])
		var _speaker := str(_node.get("SpeakerName", "")).strip_edges()
		var _text := str(_node.get("Text", "")).strip_edges().replace("\n", " ")
		if _text.length() > 18:
			_text = _text.substr(0, 18) + "…"
		var _label := _nodeId
		if not _speaker.is_empty():
			_label = "%s · %s" % [_nodeId, _speaker]
		if not _text.is_empty():
			_label += "（%s）" % _text
		_out.append({"key": _nodeId, "id": _nodeId, "tag": _speaker,
			"label": _label, "aliases": [_nodeId, _speaker], "row": _node})
	return _out


## 数据表候选, 身份键与运行时索引一致: tag 优先, 空则名称; 纯 id 表退回 id.
func TableCandidates(tableName: String) -> Array:
	var _out: Array = []
	for _raw in PanelRows(tableName):
		var _row := AsDict(_raw)
		var _key := str(_row.get("tag", "")).strip_edges()
		if _key.is_empty():
			_key = str(_row.get("name", "")).strip_edges()
		if _key.is_empty():
			_key = TableId(_row.get("id", ""))
		if _key.is_empty():
			continue
		var _label := str(_row.get("name", "")).strip_edges()
		if _label.is_empty() or _label == _key:
			_label = _key
		else:
			_label = "%s（%s）" % [_label, _key]
		_out.append({"key": _key, "id": TableId(_row.get("id", "")),
			"tag": str(_row.get("tag", "")), "label": _label,
			"aliases": [_key, TableId(_row.get("id", "")), str(_row.get("name", ""))],
			"row": _row})
	return _out


# 收集敌人行的选择结果, 空值跳过.
func CollectEnemyRows() -> Array:
	var _out: Array = []
	for _rawRow in fEnemyRows:
		var _row := AsDict(_rawRow)
		var _picker = _row.get("picker", null)
		var _picked := ""
		if _picker != null and _picker.has_method("GetCurrent"):
			_picked = str(_picker.GetCurrent()).strip_edges()
		if not _picked.is_empty():
			_out.append(_picked)
	return _out


# 收集物品行的选择结果与数量, 空值跳过.
func CollectItemRows() -> Array:
	var _out: Array = []
	for _rawRow in fItemRows:
		var _row := AsDict(_rawRow)
		var _picker = _row.get("picker", null)
		var _picked := ""
		if _picker != null and _picker.has_method("GetCurrent"):
			_picked = str(_picker.GetCurrent()).strip_edges()
		if _picked.is_empty():
			continue
		var _qtyNode = _row.get("qty", null)
		var _qty := 1
		if _qtyNode is SpinBox:
			_qty = maxi(1, int((_qtyNode as SpinBox).value))
		_out.append({"id": _picked, "qty": _qty})
	return _out


# 读取选择器当前值, 非选择器返回空串.
func PickerValue(picker: Variant) -> String:
	if picker != null and picker.has_method("GetCurrent"):
		return str(picker.GetCurrent()).strip_edges()
	return ""


# 在属性栏添加标签与多行文本框.
func AddText(labelText: String, value: String, height: float) -> TextEdit:
	# 创建字段标签.
	var _label := Label.new()
	_label.text = labelText
	_label.add_theme_font_size_override("font_size", 13)
	propsBox.add_child(_label)
	# 创建多行文本框.
	var _edit := TextEdit.new()
	_edit.text = value
	_edit.custom_minimum_size = Vector2(0, height)
	_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	propsBox.add_child(_edit)
	return _edit


# ------------------------------------------------------------------ 初始数据

func LoadInitial() -> void:
	# 默认示例事件图的文件路径.
	var _sample := DIALOGUE_DIR + "/npc1.json"
	if FileAccess.file_exists(_sample):
		# 读取示例文件内容.
		var _data: Dictionary = store.LoadFile(_sample)
		if not _data.is_empty():
			SetGraphData(_data, _sample)
			SetStatus("已加载示例：" + _sample)
			return
	SetGraphData(store.NewDialogue("npc1"), "")
	SetStatus("已新建空事件图，添加节点后保存。")


# 设置当前事件图数据, 重置选中态并刷新界面.
func SetGraphData(graphData: Dictionary, graphFilePath: String) -> void:
	self.data = graphData
	filePath = graphFilePath
	selectedKind = ""
	selectedId = ""
	selectedKeys.clear()
	# 把数据里的标签同步到输入框, 随后重建图与界面.
	if tagEdit != null:
		tagEdit.text = str(data.get("Tag", ""))
	RebuildGraph()
	ClearSidebar()
	UpdateFileLabel()


# ------------------------------------------------------------------ 图显示

func RebuildGraph() -> void:
	if graphEdit == null:
		return
	SyncPositions()
	graphEdit.clear_connections()
	# 移除画布上旧的图节点.
	for _child in graphEdit.get_children():
		if _child is GraphNode:
			graphEdit.remove_child(_child)
			_child.queue_free()
	keyToName.clear()
	nameToKey.clear()
	selectedKeys.clear()
	# 图节点命名序号.
	var _index := 0
	# 读取对话节点表.
	var _nodes := AsDict(data.get("Nodes", {}))
	# 遍历对话节点创建图节点.
	for _rawKey in _nodes.keys():
		_index = AddDialogueGraphNode(str(_rawKey), AsDict(_nodes[_rawKey]), _index)
	# 读取动作节点表.
	var _triggers := AsDict(data.get("EditorTriggers", {}))
	# 遍历动作节点创建图节点.
	for _rawKey in _triggers.keys():
		_index = AddTriggerGraphNode(str(_rawKey), AsDict(_triggers[_rawKey]), _index)
	ConnectFromData()
	graphEdit.call("SetEdgeRoutes", AsDict(data.get("EditorRoutes", {})))
	graphEdit.call("SetEdgeAnchors", AsDict(data.get("EditorAnchors", {})))
	UpdateFileLabel()
	SetStatus("节点 %d 个，动作 %d 个。" % [_nodes.size(), _triggers.size()])


# 为单个对话节点创建图节点与输出口.
func AddDialogueGraphNode(id: String, node: Dictionary, index: int) -> int:
	# 创建 GraphNode 实例.
	var _graphNode := GraphNode.new()
	# 读取说话人名称.
	var _speaker := str(node.get("SpeakerName", "")).strip_edges()
	# 显示名优先用说话人, 否则用节点编号.
	var _display := _speaker if not _speaker.is_empty() else id
	if _speaker.is_empty():
		_graphNode.title = "对话 · %s" % _display
	else:
		_graphNode.title = "对话 · %s [%s]" % [_display, id]
	_graphNode.resizable = false
	_graphNode.custom_minimum_size = Vector2(LABEL_WIDTH, 0)
	_graphNode.position_offset = PosToVector(node.get("EditorPos", []), Vector2(120, 120))
	# 创建显示对话文本的标签.
	var _body := Label.new()
	# 读取对话正文文本.
	var _text := str(node.get("Text", ""))
	_body.text = _text if not _text.strip_edges().is_empty() else "（空对话）"
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.custom_minimum_size = Vector2(LABEL_WIDTH, 0)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_graphNode.add_child(_body)
	_graphNode.set_slot(0, true, 0, INPUT_COLOR, false, 0, OUTPUT_COLOR)
	# 读取该对话节点的选项数组.
	var _options := AsArray(node.get("Options", []))
	if _options.is_empty():
		AddOutputRow(_graphNode, 1, "继续")
	else:
		# 遍历选项逐个添加输出行.
		for _i in range(_options.size()):
			# 取单个选项字典.
			var _option := AsDict(_options[_i])
			AddOutputRow(_graphNode, 1 + _i, "%d. %s" % [_i + 1, str(_option.get("Text", ""))])
	return RegisterGraphNode(_graphNode, KIND_DIALOGUE, id, index)


# 为单个动作节点创建图节点.
func AddTriggerGraphNode(id: String, trigger: Dictionary, index: int) -> int:
	# 创建 GraphNode 实例.
	var _graphNode := GraphNode.new()
	# 读取动作类型文本.
	var _typeText := str(trigger.get("Type", ""))
	# 读取动作名称.
	var _display := str(trigger.get("Name", "")).strip_edges()
	if _display.is_empty():
		_display = id
	# 把动作类型转成中文名称.
	var _typeLabel: String = STORE_SCRIPT.TriggerTypeName(_typeText)
	if _typeText == "root":
		_graphNode.title = "初始节点"
	else:
		_graphNode.title = "%s · %s" % [_typeLabel, _display]
	_graphNode.resizable = false
	_graphNode.custom_minimum_size = Vector2(LABEL_WIDTH, 0)
	_graphNode.position_offset = PosToVector(trigger.get("EditorPos", []), Vector2(420, 120))
	# 创建显示动作摘要的标签.
	var _body := Label.new()
	_body.text = "" if _typeText == "root" else TriggerSummary(trigger)
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.custom_minimum_size = Vector2(LABEL_WIDTH, 0)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_graphNode.add_child(_body)
	# 交付请求有三个输出分支, 其它动作节点只有一个输出口
	var _requestOutput := _typeText == "request"
	_graphNode.set_slot(0, _typeText != "root", 0, INPUT_COLOR, not _requestOutput, 0, OUTPUT_COLOR)
	if _requestOutput:
		# 读取三个分支目标文本
		var _poorText := IdText(trigger.get("PoorNodeId", null))
		var _doneText := IdText(trigger.get("DoneNodeId", null))
		var _nextText := IdText(trigger.get("NextNodeId", null))
		AddOutputRow(_graphNode, 1, "物品不足 → " + (_poorText if not _poorText.is_empty() else "（未连线）"))
		AddOutputRow(_graphNode, 2, "交付完成 → " + (_doneText if not _doneText.is_empty() else "（未连线）"))
		AddOutputRow(_graphNode, 3, "下一步 → " + (_nextText if not _nextText.is_empty() else "（未连线）"))
	return RegisterGraphNode(_graphNode, KIND_TRIGGER, id, index)


# 为图节点添加一行带文字的输出口.
func AddOutputRow(graphNode: GraphNode, slot: int, text: String) -> void:
	# 输出行容器.
	var _rowBox := HBoxContainer.new()
	_rowBox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rowBox.custom_minimum_size = Vector2(LABEL_WIDTH, 0)
	_rowBox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rowBox.add_theme_constant_override("h_separation", 4)
	# 输出口文字标签.
	var _label := Label.new()
	_label.text = text
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.custom_minimum_size = Vector2(LABEL_WIDTH - 14, 0)
	_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rowBox.add_child(_label)
	graphNode.add_child(_rowBox)
	graphNode.set_slot(slot, false, 0, INPUT_COLOR, true, 0, OUTPUT_COLOR)


# 把图节点登记到名字映射并挂到图上.
func RegisterGraphNode(graphNode: GraphNode, kind: String, id: String, index: int) -> int:
	graphNode.name = StringName("ev_%d" % index)
	graphNode.set_meta("evKind", kind)
	graphNode.set_meta("evId", id)
	# 拼出节点在图映射里的唯一键.
	var _key := MakeKey(kind, id)
	keyToName[_key] = str(graphNode.name)
	nameToKey[str(graphNode.name)] = _key
	graphEdit.add_child(graphNode)
	return index + 1


# 根据数据里的节点与动作重建全部连线.
func ConnectFromData() -> void:
	# 读取对话节点表.
	var _nodes := AsDict(data.get("Nodes", {}))
	# 遍历对话节点.
	for _rawKey in _nodes.keys():
		# 取当前对话节点编号.
		var _nodeId := str(_rawKey)
		# 取当前对话节点数据.
		var _node := AsDict(_nodes[_rawKey])
		# 查图节点名字, 空表示未显示.
		var _fromName := str(keyToName.get(MakeKey(KIND_DIALOGUE, _nodeId), ""))
		if _fromName.is_empty():
			continue
		# 读取该节点的选项数组.
		var _options := AsArray(_node.get("Options", []))
		if _options.is_empty():
			# 无选项时读取继续对话编号.
			var _nextId := IdText(_node.get("NextNodeId", null))
			if not _nextId.is_empty():
				ConnectNames(_fromName, 0, str(keyToName.get(MakeKey(KIND_DIALOGUE, _nextId), "")))
		else:
			# 遍历选项, 连接对话与动作目标.
			for _i in range(_options.size()):
				# 取单个选项数据.
				var _option := AsDict(_options[_i])
				# 读取选项衔接的对话编号.
				var _nextId := IdText(_option.get("NextNodeId", null))
				if not _nextId.is_empty():
					ConnectNames(_fromName, _i, str(keyToName.get(MakeKey(KIND_DIALOGUE, _nextId), "")))
				# 读取选项触发的动作编号.
				var _triggerId := IdText(_option.get("TriggerEventId", null))
				if not _triggerId.is_empty():
					ConnectNames(_fromName, _i, str(keyToName.get(MakeKey(KIND_TRIGGER, _triggerId), "")))
	# 读取动作节点表.
	var _triggers := AsDict(data.get("EditorTriggers", {}))
	# 遍历动作节点.
	for _rawKey in _triggers.keys():
		# 取当前动作节点编号.
		var _triggerId := str(_rawKey)
		# 取当前动作节点数据.
		var _trigger := AsDict(_triggers[_rawKey])
		# 查动作节点对应的图节点名字.
		var _fromName := str(keyToName.get(MakeKey(KIND_TRIGGER, _triggerId), ""))
		if _fromName.is_empty():
			continue
		# 交付请求按三个输出口连: 0 物品不足 / 1 交付完成 / 2 下一步
		if str(_trigger.get("Type", "")).strip_edges().to_lower() == "request":
			for _pair in [[0, "PoorNodeId"], [1, "DoneNodeId"], [2, "NextNodeId"]]:
				# 当前分支的目标对话编号
				var _branchId := IdText(_trigger.get(str(_pair[1]), null))
				if not _branchId.is_empty():
					ConnectNames(_fromName, int(_pair[0]), str(keyToName.get(MakeKey(KIND_DIALOGUE, _branchId), "")))
			continue
		# 读取动作的下一跳对话编号.
		var _nextNode := IdText(_trigger.get("NextNodeId", null))
		if not _nextNode.is_empty():
			ConnectNames(_fromName, 0, str(keyToName.get(MakeKey(KIND_DIALOGUE, _nextNode), "")))
		# 读取动作的下一跳动作编号.
		var _nextTrigger := IdText(_trigger.get("NextTriggerId", null))
		if not _nextTrigger.is_empty():
			ConnectNames(_fromName, 0, str(keyToName.get(MakeKey(KIND_TRIGGER, _nextTrigger), "")))


# 按键与端口连接两个图节点, 已连或名字为空时跳过.
func ConnectNames(fromName: String, fromPort: int, toName: String) -> void:
	if fromName.is_empty() or toName.is_empty():
		return
	if graphEdit.is_node_connected(StringName(fromName), fromPort, StringName(toName), 0):
		return
	graphEdit.connect_node(StringName(fromName), fromPort, StringName(toName), 0)


# 生成动作节点的多行文字摘要.
func TriggerSummary(trigger: Dictionary) -> String:
	# 读取动作类型文本.
	var _typeText := str(trigger.get("Type", ""))
	# 摘要输出行列表.
	var _lines: Array = []
	match _typeText:
		"battle":
			# 收集战斗敌人编号列表.
			var _names: Array = []
			# 遍历敌人数组.
			for _entry in AsArray(trigger.get("Enemies", [])):
				# 取单个敌人编号并去空白.
				var _enemy := str(_entry).strip_edges()
				if not _enemy.is_empty():
					_names.append(_enemy)
			_lines.append("敌人：" + (", ".join(_names) if not _names.is_empty() else "（未配置）"))
			_lines.append("等级：%d" % int(trigger.get("Level", 1)))
			# 读取战斗胜利条件文本.
			var _requireText := str(trigger.get("Require", ""))
			if not _requireText.is_empty():
				# 胜利条件码到中文名称的映射.
				var _requireNames := {"victory": "必须胜利", "defeat": "必须失败", "timeout": "必须超时"}
				_lines.append("要求：%s" % str(_requireNames.get(_requireText, _requireText)))
			if int(trigger.get("MaxRounds", 0)) > 0:
				_lines.append("回合上限：%d" % int(trigger.get("MaxRounds", 0)))
			# 读取战斗金币奖励.
			var _battleGold := int(trigger.get("Gold", 0))
			# 读取战斗物品奖励数组.
			var _battleItems := AsArray(trigger.get("Items", []))
			if _battleGold > 0:
				_lines.append("金币：%d" % _battleGold)
			if not _battleItems.is_empty():
				_lines.append("物品：%d 件" % _battleItems.size())
		"reward":
			# 读取奖励条目数组.
			var _rewards := AsArray(trigger.get("Rewards", []))
			if _rewards.is_empty():
				_lines.append("奖励：（空）")
			# 遍历每条奖励.
			for _entry in _rewards:
				# 取单条奖励数据.
				var _reward := AsDict(_entry)
				# 取奖励类型.
				var _rewardType := str(_reward.get("Type", ""))
				# 查奖励类型的中文标签.
				var _rewardLabel := str(STORE_SCRIPT.REWARD_LABELS.get(_rewardType, _rewardType))
				if STORE_SCRIPT.REWARD_NUMERIC.has(_rewardType):
					_lines.append("%s：%d" % [_rewardLabel, int(_reward.get("Value", 0))])
				elif _rewardType == "item":
					_lines.append("%s：%s×%d" % [_rewardLabel, str(_reward.get("Id", "")), int(_reward.get("Value", 1))])
				else:
					_lines.append("%s：%s" % [_rewardLabel, str(_reward.get("Id", ""))])
		# 传送与禁锢动作的摘要条目.
		"teleport":
			_lines.append("目标格：(%d, %d)（当前地图）" % [
				int(trigger.get("X", 1)), int(trigger.get("Y", 1))])
		"imprison":
			if str(trigger.get("Mode", "time")).strip_edges().to_lower() == "turn":
				_lines.append("禁锢：%d 回合（探索）" % int(trigger.get("Turns", 1)))
			else:
				_lines.append("禁锢：%d 秒" % int(trigger.get("Time", 10)))
		"quest":
			# 读取任务编号.
			var _questId := str(trigger.get("QuestId", "")).strip_edges()
			_lines.append("任务编号：" + (_questId if not _questId.is_empty() else "（未配置）"))
		"request":
			# 交付请求摘要: 任务, 需求物品与两个结果分支
			var _requestQuest := str(trigger.get("QuestId", "")).strip_edges()
			_lines.append("任务编号：" + (_requestQuest if not _requestQuest.is_empty() else "（未配置）"))
			var _reqTexts: Array = []
			for _entry in AsArray(trigger.get("ReqItems", [])):
				# 单条需求物品
				var _reqRow := AsDict(_entry)
				var _reqId := str(_reqRow.get("Id", "")).strip_edges()
				if _reqId.is_empty():
					continue
				_reqTexts.append("%s×%d" % [_reqId, maxi(1, int(_reqRow.get("Value", 1)))])
			_lines.append("需求物品：" + (" / ".join(_reqTexts) if not _reqTexts.is_empty() else "（按任务自身需求）"))
			var _poorId := IdText(trigger.get("PoorNodeId", null))
			var _doneId := IdText(trigger.get("DoneNodeId", null))
			_lines.append("物品不足：" + (_poorId if not _poorId.is_empty() else "（未配置）"))
			_lines.append("交付完成：" + (_doneId if not _doneId.is_empty() else "（未配置）"))
		"constraint":
			# 读取约束条目数组.
			var _constraints := AsArray(trigger.get("Constraints", []))
			if _constraints.is_empty():
				_lines.append("约束：（空）")
			# 遍历每条约束.
			for _entry in _constraints:
				# 取单条约束数据.
				var _constraint := AsDict(_entry)
				# 取约束类型.
				var _constraintType := str(_constraint.get("Type", ""))
				# 查约束类型的中文标签.
				var _constraintLabel := TypeLabel(_constraintType, true)
				if STORE_SCRIPT.CONSTRAINT_NUMERIC.has(_constraintType):
					_lines.append("%s：%d" % [_constraintLabel, int(_constraint.get("Value", 0))])
				else:
					_lines.append("%s：%s" % [_constraintLabel, str(_constraint.get("Id", ""))])
		"root":
			# 读取初始节点的约束条目数组.
			var _constraints := AsArray(trigger.get("Constraints", []))
			if _constraints.is_empty():
				_lines.append("约束：无")
			# 遍历每条约束.
			for _entry in _constraints:
				# 取单条约束数据.
				var _constraint := AsDict(_entry)
				# 取约束类型.
				var _constraintType := str(_constraint.get("Type", ""))
				# 查约束类型的中文标签.
				var _constraintLabel := TypeLabel(_constraintType, true)
				if STORE_SCRIPT.CONSTRAINT_NUMERIC.has(_constraintType):
					_lines.append("%s：%d" % [_constraintLabel, int(_constraint.get("Value", 0))])
				else:
					_lines.append("%s：%s" % [_constraintLabel, str(_constraint.get("Id", ""))])
		_:
			_lines.append("类型未设置")
	# 读取下一跳对话编号.
	var _nextNode := IdText(trigger.get("NextNodeId", null))
	# 读取下一跳动作编号.
	var _nextTrigger := IdText(trigger.get("NextTriggerId", null))
	if not _nextNode.is_empty():
		_lines.append("下一步：对话 " + _nextNode)
	elif not _nextTrigger.is_empty():
		_lines.append("下一步：动作 " + _nextTrigger)
	else:
		_lines.append("下一步：无")
	return "\n".join(_lines)


# ------------------------------------------------------------------ 位置同步

func SyncPositions() -> void:
	if graphEdit == null:
		return
	# 遍历已登记的图节点.
	for _rawKey in keyToName.keys():
		# 取节点唯一键.
		var _key := str(_rawKey)
		# 取节点对应图名字.
		var _nodeName := str(keyToName[_rawKey])
		# 按名字查找图节点.
		var _graphNode := graphEdit.get_node_or_null(NodePath(_nodeName))
		if _graphNode is GraphNode:
			WritePos(_key, (_graphNode as GraphNode).position_offset)


# 把指定键的节点位置写回数据里的 EditorPos.
func WritePos(key: String, pos: Vector2) -> void:
	# 拆出节点种类.
	var _kind := KeyKind(key)
	# 拆出节点编号.
	var _id := KeyId(key)
	# 坐标取整成两个整数.
	var _position := [int(round(pos.x)), int(round(pos.y))]
	match _kind:
		KIND_DIALOGUE:
			# 对话节点写进 Nodes 表.
			var _nodes := AsDict(data.get("Nodes", {}))
			if _nodes.has(_id):
				AsDict(_nodes[_id])["EditorPos"] = _position
		KIND_TRIGGER:
			# 动作节点写进 EditorTriggers 表.
			var _triggers := AsDict(data.get("EditorTriggers", {}))
			if _triggers.has(_id):
				AsDict(_triggers[_id])["EditorPos"] = _position


# 节点拖动结束后同步位置到数据.
func OnEndNodeMove() -> void:
	SyncPositions()


# ------------------------------------------------------------------ 连线

func OnConnectionRequest(fromNode: StringName, fromPort: int, toNode: StringName, toPort: int) -> void:
	# 查连线源节点信息.
	var _source := LookupNodeName(str(fromNode))
	# 查连线目标节点信息.
	var _target := LookupNodeName(str(toNode))
	if _source.is_empty() or _target.is_empty():
		return
	# 取源节点种类.
	var _sourceKind := str(_source.get("kind", ""))
	# 取源节点编号.
	var _sourceId := str(_source.get("id", ""))
	# 取目标节点种类.
	var _targetKind := str(_target.get("kind", ""))
	# 取目标节点编号.
	var _targetId := str(_target.get("id", ""))
	if _targetKind == KIND_TRIGGER and TriggerType(_targetId) == "root":
		SetStatus("初始节点只能作为起点，不能被连入。")
		return
	if _sourceKind == _targetKind and _sourceId == _targetId:
		SetStatus("节点不能连接自身。")
		return
	# from port 是输出口序号 (0 起, 跳过无输出的槽), 不是 GraphNode 的槽位号.
	if _sourceKind == KIND_TRIGGER:
		# 读取动作节点表.
		var _triggers := AsDict(data.get("EditorTriggers", {}))
		if not _triggers.has(_sourceId):
			return
		# 取源动作节点数据.
		var _trigger := AsDict(_triggers[_sourceId])
		if str(_trigger.get("Type", "")).strip_edges().to_lower() == "request":
			# 交付请求三个输出口分别写物品不足 / 交付完成 / 下一步
			if _targetKind != KIND_DIALOGUE:
				SetStatus("交付请求的分支只能连到对话节点。")
				return
			match fromPort:
				0:
					_trigger["PoorNodeId"] = _targetId
				1:
					_trigger["DoneNodeId"] = _targetId
				2:
					_trigger["NextNodeId"] = _targetId
				_:
					return
		elif fromPort != 0:
			return
		elif _targetKind == KIND_DIALOGUE:
			_trigger["NextNodeId"] = _targetId
			_trigger["NextTriggerId"] = null
		# 目标为动作节点时写入下一跳动作并清空对话编号.
		elif _targetKind == KIND_TRIGGER:
			_trigger["NextTriggerId"] = _targetId
			_trigger["NextNodeId"] = null
		else:
			return
	elif _sourceKind == KIND_DIALOGUE:
		# 读取对话节点表.
		var _nodes := AsDict(data.get("Nodes", {}))
		if not _nodes.has(_sourceId):
			return
		# 取源对话节点数据.
		var _node := AsDict(_nodes[_sourceId])
		# 读取源节点的选项数组.
		var _options := AsArray(_node.get("Options", []))
		if _options.is_empty():
			if fromPort != 0:
				return
			# 只有目标为对话节点时才写入继续对话编号.
			if _targetKind == KIND_DIALOGUE:
				_node["NextNodeId"] = _targetId
			else:
				SetStatus("“继续”口只能连到对话节点。")
				return
		else:
			# 输出口序号即选项下标.
			var _optionIndex := fromPort
			if _optionIndex < 0 or _optionIndex >= _options.size():
				return
			# 取对应的选项数据.
			var _option := AsDict(_options[_optionIndex])
			# 按目标种类把连线写入选项的对话或动作字段.
			match _targetKind:
				KIND_DIALOGUE:
					_option["NextNodeId"] = _targetId
				KIND_TRIGGER:
					_option["TriggerEventId"] = _targetId
				_:
					return
	# 清理旧连线并建立新连线, 然后刷新侧栏与状态.
	else:
		return
	PrunePort(fromNode, fromPort, _targetKind, str(toNode))
	if not graphEdit.is_node_connected(fromNode, fromPort, toNode, toPort):
		graphEdit.connect_node(fromNode, fromPort, toNode, toPort)
	RefreshSidebar()
	SetStatus("已连线：%s → %s" % [_sourceId, _targetId])


# 处理断开连线请求, 清掉数据里的对应引用.
func OnDisconnectionRequest(fromNode: StringName, fromPort: int, toNode: StringName, toPort: int) -> void:
	# 查源节点信息.
	var _source := LookupNodeName(str(fromNode))
	# 查目标节点信息.
	var _target := LookupNodeName(str(toNode))
	if _target.is_empty() or _source.is_empty():
		DisconnectConnection({"fromNode": fromNode, "fromPort": fromPort, "toNode": toNode, "toPort": toPort})
		return
	# 取源节点种类.
	var _sourceKind := str(_source.get("kind", ""))
	# 取目标节点种类.
	var _targetKind := str(_target.get("kind", ""))
	# 取目标节点编号.
	var _targetId := str(_target.get("id", ""))
	if _sourceKind == KIND_TRIGGER:
		# 读取动作节点表.
		var _triggers := AsDict(data.get("EditorTriggers", {}))
		# 取源动作节点编号.
		var _triggerId := str(_source.get("id", ""))
		if _triggers.has(_triggerId):
			# 取源动作节点数据.
			var _trigger := AsDict(_triggers[_triggerId])
			if str(_trigger.get("Type", "")).strip_edges().to_lower() == "request":
				# 交付请求按输出口清掉对应分支
				match fromPort:
					0:
						if IdText(_trigger.get("PoorNodeId", null)) == _targetId:
							_trigger["PoorNodeId"] = null
					1:
						if IdText(_trigger.get("DoneNodeId", null)) == _targetId:
							_trigger["DoneNodeId"] = null
					2:
						if IdText(_trigger.get("NextNodeId", null)) == _targetId:
							_trigger["NextNodeId"] = null
			else:
				if _targetKind == KIND_DIALOGUE and IdText(_trigger.get("NextNodeId", null)) == _targetId:
					_trigger["NextNodeId"] = null
				if _targetKind == KIND_TRIGGER and IdText(_trigger.get("NextTriggerId", null)) == _targetId:
					_trigger["NextTriggerId"] = null
		# 断开图上连线并刷新侧栏, 非对话节点在此返回.
		DisconnectConnection({"fromNode": fromNode, "fromPort": fromPort, "toNode": toNode, "toPort": toPort})
		RefreshSidebar()
		SetStatus("已删除连线。")
		return
	if _sourceKind != KIND_DIALOGUE:
		DisconnectConnection({"fromNode": fromNode, "fromPort": fromPort, "toNode": toNode, "toPort": toPort})
		return
	# 取源对话节点编号.
	var _nodeId := str(_source.get("id", ""))
	# 读取对话节点表.
	var _nodes := AsDict(data.get("Nodes", {}))
	if _nodes.has(_nodeId):
		# 取源对话节点数据.
		var _node := AsDict(_nodes[_nodeId])
		# 读取源节点的选项数组.
		var _options := AsArray(_node.get("Options", []))
		if _options.is_empty():
			if _targetKind == KIND_DIALOGUE and IdText(_node.get("NextNodeId", null)) == _targetId:
				_node["NextNodeId"] = null
		else:
			# 输出口序号即选项下标.
			var _optionIndex := fromPort
			if _optionIndex >= 0 and _optionIndex < _options.size():
				# 取对应的选项数据.
				var _option := AsDict(_options[_optionIndex])
				if _targetKind == KIND_DIALOGUE and IdText(_option.get("NextNodeId", null)) == _targetId:
					_option["NextNodeId"] = null
				if _targetKind == KIND_TRIGGER and IdText(_option.get("TriggerEventId", null)) == _targetId:
					_option["TriggerEventId"] = null
	DisconnectConnection({"fromNode": fromNode, "fromPort": fromPort, "toNode": toNode, "toPort": toPort})
	RefreshSidebar()
	SetStatus("已删除连线。")


# 同一输出口改为连接新目标后, 断开该口多余的旧连线.
func PrunePort(fromNode: StringName, fromPort: int, keepKind: String, keepName: String) -> void:
	# 查源节点信息.
	var _source := LookupNodeName(str(fromNode))
	# 取源节点种类.
	var _sourceKind := str(_source.get("kind", ""))
	# 遍历图上的现有连线.
	for _rawConn in graphEdit.get_connection_list():
		# 取单条连线字典.
		var _conn := AsDict(_rawConn)
		if str(_conn.get("fromNode", "")) != str(fromNode) or int(_conn.get("fromPort", -1)) != fromPort:
			continue
		# 取连线目标节点名字.
		var _targetName := str(_conn.get("toNode", ""))
		if _targetName == keepName:
			continue
		# 查目标节点信息.
		var _target := LookupNodeName(_targetName)
		# 取目标节点种类.
		var _kind := str(_target.get("kind", ""))
		if _sourceKind == KIND_TRIGGER:
			# 动作节点只有一个后继.
			DisconnectConnection(_conn)
		elif _kind == keepKind:
			# 一个选项最多接一个对话节点 与 一个动作节点.
			DisconnectConnection(_conn)


# 从图上断开指定连线.
func DisconnectConnection(conn: Dictionary) -> void:
	graphEdit.disconnect_node(
		StringName(str(conn.get("fromNode", ""))),
		int(conn.get("fromPort", 0)),
		StringName(str(conn.get("toNode", ""))),
		int(conn.get("toPort", 0))
	)


# ------------------------------------------------------------------ 选择 / 删除

func OnNodeSelected(node: Node) -> void:
	if not (node is GraphNode):
		return
	# 查被选中节点的种类与编号.
	var _info := LookupNodeName(str(node.name))
	if _info.is_empty():
		return
	selectedKind = str(_info.get("kind", ""))
	selectedId = str(_info.get("id", ""))
	selectedKeys[MakeKey(selectedKind, selectedId)] = true
	BuildSidebar()


# 取消选中图节点时更新选中集合与侧栏.
func OnNodeDeselected(node: Node) -> void:
	if not (node is GraphNode):
		return
	# 查被取消选中节点的信息.
	var _info := LookupNodeName(str(node.name))
	if _info.is_empty():
		return
	# 拼出该节点的唯一键.
	var _key := MakeKey(str(_info.get("kind", "")), str(_info.get("id", "")))
	selectedKeys.erase(_key)
	if _key != MakeKey(selectedKind, selectedId):
		return
	if selectedKeys.is_empty():
		selectedKind = ""
		selectedId = ""
		ClearSidebar()
		return
	# 从剩余选中键里恢复一个选中项.
	for _rawKey in selectedKeys.keys():
		# 取剩余选中键文本.
		var _remaining := str(_rawKey)
		selectedKind = KeyKind(_remaining)
		selectedId = KeyId(_remaining)
		BuildSidebar()
		return


# 响应图上的删除节点请求, 收集节点键后删除.
func OnDeleteNodesRequest(nodes: Array) -> void:
	# 收集待删节点键.
	var _keys: Array = []
	# 遍历被请求删除的图节点名字.
	for _rawName in nodes:
		# 查图名字对应的节点信息.
		var _info := LookupNodeName(str(_rawName))
		if not _info.is_empty():
			_keys.append(MakeKey(str(_info.get("kind", "")), str(_info.get("id", ""))))
	DeleteKeys(_keys)


# 响应删除选中按钮, 删除当前选中的节点.
func OnDeleteSelected() -> void:
	# 收集选中集合里的键.
	var _keys: Array = selectedKeys.keys()
	if _keys.is_empty() and not selectedId.is_empty():
		_keys.append(MakeKey(selectedKind, selectedId))
	DeleteKeys(_keys)


# 删除选中的对话与动作节点, 清理指向它们的连线引用.
func DeleteKeys(keys: Array) -> void:
	if keys.is_empty():
		SetStatus("没有选中的节点。")
		return
	# 过滤初始节点后的待删键列表.
	var _filtered: Array = []
	# 标记是否包含不可删除的初始节点.
	var _blockedRoot := false
	# 遍历待删键, 跳过初始节点.
	for _rawKey in keys:
		# 取单个待删键文本.
		var _key := str(_rawKey)
		if KeyKind(_key) == KIND_TRIGGER and TriggerType(KeyId(_key)) == "root":
			_blockedRoot = true
			continue
		_filtered.append(_key)
	keys = _filtered
	if keys.is_empty():
		SetStatus("初始节点不能删除。")
		return
	# 读取对话节点表.
	var _nodes := AsDict(data.get("Nodes", {}))
	# 读取动作节点表.
	var _triggers := AsDict(data.get("EditorTriggers", {}))
	# 记录已删除的对话节点编号.
	var _removedNodes: Array = []
	# 记录已删除的动作节点编号.
	var _removedTriggers: Array = []
	# 遍历有效待删键执行删除.
	for _rawKey in keys:
		# 取单个待删键文本.
		var _key := str(_rawKey)
		# 拆出节点种类.
		var _kind := KeyKind(_key)
		# 拆出节点编号.
		var _id := KeyId(_key)
		match _kind:
			KIND_DIALOGUE:
				if _nodes.has(_id):
					_nodes.erase(_id)
					_removedNodes.append(_id)
			# 动作节点从动作节点表中移除并记录编号.
			KIND_TRIGGER:
				if _triggers.has(_id):
					_triggers.erase(_id)
					_removedTriggers.append(_id)
	# 清理对话节点里指向已删节点的引用.
	for _rawKey in _nodes.keys():
		# 取单个对话节点数据.
		var _node := AsDict(_nodes[_rawKey])
		if _removedNodes.has(IdText(_node.get("NextNodeId", null))):
			_node["NextNodeId"] = null
		# 遍历该对话节点的选项列表.
		for _entry in AsArray(_node.get("Options", [])):
			# 取单个选项数据.
			var _option := AsDict(_entry)
			if _removedNodes.has(IdText(_option.get("NextNodeId", null))):
				_option["NextNodeId"] = null
			if _removedTriggers.has(IdText(_option.get("TriggerEventId", null))):
				_option["TriggerEventId"] = null
	# 清理动作节点里指向已删节点的引用.
	for _rawKey in _triggers.keys():
		# 取单个动作节点数据.
		var _trigger := AsDict(_triggers[_rawKey])
		if _removedNodes.has(IdText(_trigger.get("NextNodeId", null))):
			_trigger["NextNodeId"] = null
		if _removedNodes.has(IdText(_trigger.get("PoorNodeId", null))):
			_trigger["PoorNodeId"] = null
		if _removedNodes.has(IdText(_trigger.get("DoneNodeId", null))):
			_trigger["DoneNodeId"] = null
		if _removedTriggers.has(IdText(_trigger.get("NextTriggerId", null))):
			_trigger["NextTriggerId"] = null
	# 起始节点被删或失效时改选第一个对话节点.
	var _start := str(data.get("StartNodeId", ""))
	if _removedNodes.has(_start) or (not _nodes.is_empty() and not _nodes.has(_start)):
		data["StartNodeId"] = "" if _nodes.is_empty() else str(_nodes.keys()[0])
	selectedKind = ""
	selectedId = ""
	selectedKeys.clear()
	ClearSidebar()
	RebuildGraph()
	SetStatus("已删除 %d 个节点。" % keys.size())


# ------------------------------------------------------------------ 属性栏

func BuildSidebar() -> void:
	ClearSidebar()
	match selectedKind:
		KIND_DIALOGUE:
			BuildDialogueSidebar()
		KIND_TRIGGER:
			BuildTriggerSidebar()


# 清空右侧属性栏并重置所有字段引用.
func ClearSidebar() -> void:
	fSpeaker = null
	fText = null
	fPortrait = null
	fUitype = null
	fContinue = null
	# 清空战斗属性栏的字段引用.
	fEnemiesBox = null
	fEnemyRows.clear()
	fLevel = null
	fRequire = null
	fMaxRounds = null
	fGold = null
	fItemsBox = null
	fItemRows.clear()
	fX = null
	# 清空传送与禁锢属性栏的字段引用.
	fY = null
	fMode = null
	fTime = null
	fTurns = null
	fQuestId = null
	fLootBonus = null
	# 清空交付请求属性栏的字段引用.
	fReqItemsBox = null
	fReqItemRows.clear()
	fPoorNode = null
	fDoneNode = null
	fPanelId = null	# 清空面板属性栏的参数相关引用.
	fPanelArg = null
	fPanelArgBox = null
	fPanelExtra = {}
	fRewardsBox = null
	fRewardRows.clear()
	fConstraintsBox = null
	# 清空奖励约束与错误提示引用, 并重置选项区.
	fConstraintRows.clear()
	fError = null
	fOptionRows.clear()
	optionsBox = null
	if propsBox == null:
		return
	# 遍历属性栏子节点并逐个释放.
	for _child in propsBox.get_children():
		propsBox.remove_child(_child)
		_child.queue_free()


# 选中节点仍存在时重建右侧属性栏.
func RefreshSidebar() -> void:
	if selectedKind.is_empty() or propsBox == null:
		return
	BuildSidebar()


# 构建对话节点的属性栏内容.
func BuildDialogueSidebar() -> void:
	# 读取对话节点表, 找不到选中项时返回.
	var _nodes := AsDict(data.get("Nodes", {}))
	if not _nodes.has(selectedId):
		return
	# 取当前选中的对话节点数据.
	var _node := AsDict(_nodes[selectedId])
	AddSection("对话节点")
	AddReadonly("节点编号", str(_node.get("Id", selectedId)))
	fSpeaker = AddLine("说话人", str(_node.get("SpeakerName", "")))
	fText = AddText("对话文本", str(_node.get("Text", "")), 90)
	# 读取立绘路径, 允许为空.
	var _portrait: Variant = _node.get("PortraitPath", null)
	fPortrait = AddLine("立绘", "" if _portrait == null else str(_portrait))
	fUitype = AddSpin("界面类型", int(_node.get("UIType", 0)), 0, 99, 1.0)
	AddSection("选项（每个选项一个输出口）")
	optionsBox = VBoxContainer.new()
	optionsBox.add_theme_constant_override("separation", 6)
	optionsBox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	propsBox.add_child(optionsBox)
	# 读取该节点的选项数组.
	var _options := AsArray(_node.get("Options", []))
	if _options.is_empty():
		# 无选项时用下拉选继续对话的节点, 不再手填编号.
		var _continueLabel := Label.new()
		_continueLabel.text = "继续对话"
		_continueLabel.add_theme_font_size_override("font_size", 13)
		propsBox.add_child(_continueLabel)
		fContinue = AddDialoguePicker(IdText(_node.get("NextNodeId", null)))
		# 无选项时显示继续对话的提示标签.
		var _hint := Label.new()
		_hint.text = "无选项时，输出口连线会自动设为继续对话。"
		_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_hint.add_theme_font_size_override("font_size", 12)
		_hint.modulate = Color(0.7, 0.8, 0.9)
		propsBox.add_child(_hint)
	else:
		# 逐个选项创建编辑行.
		for _entry in _options:
			AddOptionRow(AsDict(_entry))
	AddButton(propsBox, "添加选项", OnAddOption)
	AddButton(propsBox, "应用修改", OnApplyNode)
	fError = Label.new()
	fError.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fError.modulate = Color(1.0, 0.55, 0.45)
	propsBox.add_child(fError)


# 在选项区添加一行选项编辑器.
func AddOptionRow(option: Dictionary) -> void:
	# 选项行的外层容器.
	var _box := VBoxContainer.new()
	_box.add_theme_constant_override("separation", 2)
	# 选项行头部的标题与删除按钮容器.
	var _header := HBoxContainer.new()
	# 选项序号标题标签.
	var _title := Label.new()
	_title.text = "选项 %d" % (fOptionRows.size() + 1)
	_header.add_child(_title)
	# 删除当前选项的按钮.
	var _removeButton := Button.new()
	_removeButton.text = "删除"
	_removeButton.pressed.connect(OnRemoveOption.bind(_box))
	_header.add_child(_removeButton)
	_box.add_child(_header)
	# 选项文字输入框.
	var _textEdit := LineEdit.new()
	_textEdit.text = str(option.get("Text", ""))
	_textEdit.placeholder_text = "选项文字"
	_box.add_child(_textEdit)
	# 读取已有的触发动作编号.
	var _current := IdText(option.get("TriggerEventId", null))
	# 读取已有的下一跳对话编号.
	var _nextId := IdText(option.get("NextNodeId", null))
	# 显示衔接对话状态的标签.
	var _nextLabel := Label.new()
	_nextLabel.text = "衔接对话：" + (_nextId if not _nextId.is_empty() else "（未连线）")
	_nextLabel.add_theme_font_size_override("font_size", 12)
	_nextLabel.modulate = Color(0.7, 0.85, 1.0)
	_box.add_child(_nextLabel)
	_box.add_child(HSeparator.new())
	# 优先挂到选项区, 否则挂到属性栏.
	var _parent := optionsBox if optionsBox != null else propsBox
	_parent.add_child(_box)
	fOptionRows.append({
		"box": _box,
		"text": _textEdit,
		"trigger": null if _current.is_empty() else _current,
		"next": null if _nextId.is_empty() else _nextId,
	})


# 添加一条空白选项编辑行.
func OnAddOption() -> void:
	AddOptionRow({"Text": "", "NextNodeId": null, "TriggerEventId": null})


# 删除指定选项行并重排剩余选项序号.
func OnRemoveOption(box: Node) -> void:
	# 倒序查找该选项行在状态列表的下标.
	for _i in range(fOptionRows.size() - 1, -1, -1):
		if AsDict(fOptionRows[_i]).get("box") == box:
			fOptionRows.remove_at(_i)
			break
	if box.get_parent() != null:
		box.get_parent().remove_child(box)
	box.queue_free()
	# 重新编号剩余选项的标题.
	for _i in range(fOptionRows.size()):
		# 取剩余选项行的外层容器.
		var _rowBox := AsDict(fOptionRows[_i]).get("box") as VBoxContainer
		if _rowBox == null or _rowBox.get_child_count() == 0:
			continue
		# 取选项行头部容器.
		var _header := _rowBox.get_child(0) as HBoxContainer
		if _header != null and _header.get_child_count() > 0:
			(_header.get_child(0) as Label).text = "选项 %d" % (_i + 1)


# 创建一条奖励编辑行.
func AddRewardRow(reward: Dictionary) -> void:
	AddValueRow(reward, STORE_SCRIPT.REWARD_TYPES, fRewardsBox, fRewardRows, true, false)


# 创建一条约束编辑行.
func AddConstraintRow(constraint: Dictionary) -> void:
	AddValueRow(constraint, STORE_SCRIPT.CONSTRAINT_TYPES, fConstraintsBox, fConstraintRows, false, true)


# 创建通用的值类型编辑行, 奖励与约束共用.
func AddValueRow(data: Dictionary, types: Array, container: VBoxContainer, rowsArray: Array, withItemCount: bool, constraintStyle: bool) -> void:
	# 默认类型取类型表首项, 否则用金币.
	var _defaultType := str(types[0]) if not types.is_empty() else "gold"
	# 编辑行状态字典, 保存类型 编号与数值.
	var _row := {
		"type": str(data.get("Type", _defaultType)).strip_edges().to_lower(),
		"id": IdText(data.get("Id", null)),
		"value": maxi(1, int(data.get("Value", 1))),
		"withItemCount": withItemCount,
		"constraintStyle": constraintStyle,
	}
	if not types.has(_row["type"]):
		_row["type"] = _defaultType
	# 编辑行外层容器.
	var _box := VBoxContainer.new()
	_box.add_theme_constant_override("separation", 2)
	# 编辑行头部容器, 放类型下拉与删除按钮.
	var _head := HBoxContainer.new()
	# 值类型下拉框.
	var _typePicker := OptionButton.new()
	_typePicker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# 遍历可选类型填充下拉.
	for _key in types:
		# 新下拉项的序号.
		var _itemIndex := _typePicker.item_count
		_typePicker.add_item(TypeLabel(str(_key), constraintStyle), _itemIndex)
		_typePicker.set_item_metadata(_itemIndex, str(_key))
		if str(_key) == str(_row["type"]):
			_typePicker.select(_itemIndex)
	_typePicker.item_selected.connect(OnValueTypeChanged.bind(_row))
	_head.add_child(_typePicker)
	# 删除该值行的按钮.
	var _removeButton := Button.new()
	_removeButton.text = "删除"
	_removeButton.pressed.connect(OnRemoveValueRow.bind(_row, rowsArray))
	_head.add_child(_removeButton)
	_box.add_child(_head)
	# 数值与候选按钮的挂载容器.
	var _valueHost := VBoxContainer.new()
	_box.add_child(_valueHost)
	_box.add_child(HSeparator.new())
	_row["box"] = _box
	_row["typePicker"] = _typePicker
	_row["valueHost"] = _valueHost
	container.add_child(_box)
	rowsArray.append(_row)
	RebuildValueRow(_row)


# 根据当前类型重建值行的输入控件.
func RebuildValueRow(row: Dictionary) -> void:
	# 取值行里的控件挂载容器.
	var _host := row.get("valueHost") as VBoxContainer
	if _host == null:
		return
	# 清空旧的输入控件.
	for _child in _host.get_children():
		_host.remove_child(_child)
		_child.queue_free()
	row["pickButton"] = null
	# 读取值行的类型文本.
	var _typeText := str(row.get("type", ""))
	if ValueHasTable(_typeText):
		# 是否为约束样式.
		var _constraintStyle := bool(row.get("constraintStyle", false))
		# 候选选择按钮上方的标签.
		var _pickLabel := Label.new()
		_pickLabel.text = "选择" + TypeLabel(_typeText, _constraintStyle)
		_pickLabel.add_theme_font_size_override("font_size", 12)
		_host.add_child(_pickLabel)
		# 打开候选选择弹窗的按钮.
		var _pickButton := Button.new()
		_pickButton.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_pickButton.text = PickDisplayText(_typeText, str(row.get("id", "")))
		_pickButton.pressed.connect(OnValuePickPressed.bind(row, _pickButton))
		_host.add_child(_pickButton)
		row["pickButton"] = _pickButton
	if ValueIsNumeric(_typeText) or (bool(row.get("withItemCount", false)) and _typeText == "item"):
		# 数值输入的标签.
		var _valueLabel := Label.new()
		_valueLabel.text = "数量" if _typeText == "item" else "数值"
		_valueLabel.add_theme_font_size_override("font_size", 12)
		_host.add_child(_valueLabel)
		# 数值输入框, 范围 1 到 999999.
		var _valueSpin := SpinBox.new()
		_valueSpin.min_value = 1
		_valueSpin.max_value = 999999
		_valueSpin.step = 1.0
		_valueSpin.value = maxi(1, int(row.get("value", 1)))
		row["value"] = int(_valueSpin.value)
		_valueSpin.value_changed.connect(func(value: float) -> void:
			row["value"] = int(value))
		_host.add_child(_valueSpin)


# 把类型键翻译成中文标签, 约束样式优先查约束表.
func TypeLabel(typeText: String, constraintStyle: bool = false) -> String:
	if constraintStyle and STORE_SCRIPT.CONSTRAINT_LABELS.has(typeText):
		return str(STORE_SCRIPT.CONSTRAINT_LABELS[typeText])
	if STORE_SCRIPT.REWARD_LABELS.has(typeText):
		return str(STORE_SCRIPT.REWARD_LABELS[typeText])
	if STORE_SCRIPT.CONSTRAINT_LABELS.has(typeText):
		return str(STORE_SCRIPT.CONSTRAINT_LABELS[typeText])
	return typeText


# 判断类型是否直接使用数值.
func ValueIsNumeric(typeText: String) -> bool:
	return STORE_SCRIPT.REWARD_NUMERIC.has(typeText) or STORE_SCRIPT.CONSTRAINT_NUMERIC.has(typeText)


# 判断类型是否需要查数据表选择候选.
func ValueHasTable(typeText: String) -> bool:
	return STORE_SCRIPT.REWARD_TABLES.has(typeText) or STORE_SCRIPT.CONSTRAINT_TABLES.has(typeText)


# 值类型下拉切换后重置该行编号与数值.
func OnValueTypeChanged(index: int, row: Dictionary) -> void:
	# 取该行的类型下拉框.
	var _picker := row.get("typePicker") as OptionButton
	if _picker == null:
		return
	row["type"] = str(_picker.get_item_metadata(index))
	row["id"] = ""
	row["value"] = 1
	RebuildValueRow(row)


# 添加一条默认金币奖励行.
func OnAddReward() -> void:
	if fRewardsBox == null:
		return
	AddRewardRow({"Type": "gold", "Value": 1})


# 添加一条默认等级约束行.
func OnAddConstraint() -> void:
	if fConstraintsBox == null:
		return
	AddConstraintRow({"Type": "level", "Value": 1})


# 从状态列表与界面移除指定值行.
func OnRemoveValueRow(row: Dictionary, rowsArray: Array) -> void:
	# 倒序查找该值行在列表中的位置.
	for _i in range(rowsArray.size() - 1, -1, -1):
		if is_same(rowsArray[_i], row):
			rowsArray.remove_at(_i)
			break
	# 取值行的外层容器.
	var _box := row.get("box") as VBoxContainer
	if _box != null:
		if _box.get_parent() != null:
			_box.get_parent().remove_child(_box)
		_box.queue_free()


# 打开候选选择弹窗并定位到按钮下方.
func OnValuePickPressed(row: Dictionary, button: Button) -> void:
	pickRow = row
	# 取当前值行的类型文本.
	var _kind := str(row.get("type", ""))
	pickTitle.text = "选择" + TypeLabel(_kind, bool(row.get("constraintStyle", false)))
	pickSearch.text = ""
	FillPickList("")
	pickPopup.reset_size()
	pickPopup.popup(Rect2i(Vector2i(button.get_screen_position()), Vector2i(380, 460)))


# 搜索框输入变化时刷新候选列表.
func OnRewardPickSearch(text: String) -> void:
	FillPickList(text)


# 按筛选文本重填奖励或约束候选列表.
func FillPickList(filterText: String) -> void:
	pickList.clear()
	# 取当前编辑行的值类型.
	var _kind := str(pickRow.get("type", ""))
	# 统一筛选关键字为小写去空白文本.
	var _needle := filterText.strip_edges().to_lower()
	# 遍历该类型对应的数据表.
	for _entry in DataTable(_kind):
		# 取单条数据记录.
		var _data := AsDict(_entry)
		# 读取候选编号, tag 优先于 id.
		var _id := TableId(_data.get("tag", _data.get("id", "")))
		# 读取候选显示名称.
		var _displayName := str(_data.get("name", ""))
		if not _needle.is_empty() and not (_id.to_lower().contains(_needle) or _displayName.to_lower().contains(_needle)):
			continue
		# 有名称时显示 名称与编号, 否则只显示编号.
		var _index := pickList.add_item("%s（%s）" % [_displayName, _id] if not _displayName.is_empty() else _id)
		pickList.set_item_metadata(_index, _id)
	if pickList.item_count > 0:
		pickList.select(0)


# 把数值型编号转成整数文本, 避免浮点尾巴.
func TableId(value: Variant) -> String:
	if value is float and is_equal_approx(value, round(value)):
		return str(int(value))
	return str(value)


# 候选列表选中后把编号写回编辑行并刷新按钮文字.
func OnRewardPickSelected(index: int) -> void:
	# 读取选中项的编号元数据.
	var _id := str(pickList.get_item_metadata(index))
	if pickRow.is_empty() or _id.is_empty():
		return
	pickRow["id"] = _id
	# 取编辑行对应的选择按钮.
	var _button := pickRow.get("pickButton") as Button
	if _button != null:
		_button.text = PickDisplayText(str(pickRow.get("type", "")), _id)
	pickPopup.hide()


# 生成选择按钮的显示文本, 空编号显示未选择, 否则显示名称与编号.
func PickDisplayText(kind: String, id: String) -> String:
	if id.is_empty():
		return "（未选择）"
	# 查候选显示名称用于拼接按钮文本.
	var _displayName := DataEntryName(kind, id)
	return id if _displayName == id else "%s（%s）" % [_displayName, id]


# 在数据表中按编号查找显示名称.
func DataEntryName(kind: String, id: String) -> String:
	# 遍历对应数据表.
	for _entry in DataTable(kind):
		# 取单条数据记录.
		var _data := AsDict(_entry)
		if TableId(_data.get("tag", _data.get("id", ""))) == id:
			# 读取记录显示名称.
			var _displayName := str(_data.get("name", ""))
			return _displayName if not _displayName.is_empty() else id
	return id


# 按值类型加载并缓存数据表, 表名来自存储脚本映射.
func DataTable(kind: String) -> Array:
	# 从奖励表或约束表映射里查表名.
	var _tableName := str(STORE_SCRIPT.REWARD_TABLES.get(kind, STORE_SCRIPT.CONSTRAINT_TABLES.get(kind, "")))
	if _tableName.is_empty():
		return []
	if rewardTables.has(_tableName):
		return rewardTables[_tableName]
	# 解析出的数据行列表.
	var _rows: Array = []
	# 拼出数据表 JSON 的 res 路径.
	var _path := "res://Assets/Config/data/%s.json" % _tableName
	if FileAccess.file_exists(_path):
		# 读取并解析表文件内容.
		var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(_path))
		if _parsed is Array:
			_rows = _parsed
	rewardTables[_tableName] = _rows
	return _rows


## 面板参数候选表, 与数据编辑器共用同一份 data (事件编辑器只读).
func PanelRows(tableName: String) -> Array:
	if rewardTables.has(tableName):
		return rewardTables[tableName]
	# 解析出的数据行列表.
	var _rows: Array = []
	# 拼出数据表 JSON 的 res 路径.
	var _path := "res://Assets/Config/data/%s.json" % tableName
	if FileAccess.file_exists(_path):
		# 读取并解析表文件内容.
		var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(_path))
		if _parsed is Array:
			_rows = _parsed
	rewardTables[tableName] = _rows
	return _rows


## 一条候选, key 是写进 PanelArgs 的值 (与运行时查表键一致), label 给下拉显示.
func PanelArgOptions(def: Dictionary) -> Array:
	# 取候选键字段, 默认 tagOrName.
	var _keyField := str(def.get("keyField", "tagOrName"))
	# 候选输出列表.
	var _out: Array = []
	# 遍历面板参数对应的数据表.
	for _raw in PanelRows(str(def.get("table", ""))):
		# 取单条数据记录.
		var _row := AsDict(_raw)
		# 候选键初始为空串.
		var _key := ""
		if _keyField == "id":
			_key = str(_row.get("id", "")).strip_edges()
		else:
			_key = str(_row.get("tag", "")).strip_edges()
			if _key.is_empty():
				_key = str(_row.get("name", "")).strip_edges()
		if _key.is_empty():
			continue
		# 读取记录名称作为下拉显示文本.
		var _label := str(_row.get("name", "")).strip_edges()
		if _label.is_empty() or _label == _key:
			_label = _key
		else:
			_label = "%s（%s）" % [_label, _key]
		_out.append({"key": _key, "label": _label})
	return _out


## 面板参数行, 按当前面板编号重建参数下拉; 未知面板保持原参数不动.
func FillPanelArgRow(currentArgs: Dictionary) -> void:
	fPanelArg = null
	if fPanelArgBox == null:
		return
	# 先清空参数区的旧控件.
	for _child in fPanelArgBox.get_children():
		fPanelArgBox.remove_child(_child)
		_child.queue_free()
	# 面板标识初始为空串.
	var _panelId := ""
	if fPanelId != null and fPanelId.selected >= 0:
		_panelId = str(fPanelId.get_item_metadata(fPanelId.selected))
	if not PANEL_DEFS.has(_panelId):
		# 未知面板时显示只读说明.
		var _note := Label.new()
		_note.text = "未知面板：原参数保持不变，应用时不会改 PanelArgs。"
		_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_note.add_theme_font_size_override("font_size", 12)
		_note.modulate = Color(0.7, 0.8, 0.9)
		fPanelArgBox.add_child(_note)
		return
	# 取面板定义字典.
	var _def: Dictionary = PANEL_DEFS[_panelId]
	# 取该面板的参数键名.
	var _argKey := str(_def.get("argKey", ""))
	# 参数下拉上方的说明标签.
	var _argLabel := Label.new()
	_argLabel.text = "选择" + str(_def.get("label", _panelId))
	_argLabel.add_theme_font_size_override("font_size", 13)
	fPanelArgBox.add_child(_argLabel)
	# 创建参数候选下拉.
	var _picker := OptionButton.new()
	# 第一项为空选项的序号.
	var _emptyIndex := _picker.item_count
	_picker.add_item("（空）", _emptyIndex)
	_picker.set_item_metadata(_emptyIndex, "")
	# 读取当前已保存的参数值.
	var _currentValue := str(currentArgs.get(_argKey, "")).strip_edges()
	# 当前值为空视作已找到空选项.
	var _found := _currentValue.is_empty()
	# 遍历候选选项填充下拉.
	for _option in PanelArgOptions(_def):
		# 新选项的序号.
		var _optionIndex := _picker.item_count
		_picker.add_item(str(_option["label"]), _optionIndex)
		_picker.set_item_metadata(_optionIndex, str(_option["key"]))
		if not _found and str(_option["key"]) == _currentValue:
			_picker.select(_optionIndex)
			_found = true
	if not _found:
		# 旧值不在候选表里时追加保留项.
		var _legacyIndex := _picker.item_count
		_picker.add_item(_currentValue + "（表中不存在）", _legacyIndex)
		_picker.set_item_metadata(_legacyIndex, _currentValue)
		_picker.select(_legacyIndex)
	elif _currentValue.is_empty():
		_picker.select(0)
	fPanelArg = _picker
	fPanelArgBox.add_child(_picker)
	if not fPanelExtra.is_empty():
		# 收集其他保留参数的展示片段.
		var _extraParts: Array = []
		# 遍历面板定义之外的多余参数.
		for _extraKey in fPanelExtra.keys():
			_extraParts.append("%s=%s" % [str(_extraKey), str(fPanelExtra[_extraKey])])
		# 创建其他参数的提示标签.
		var _extraNote := Label.new()
		_extraNote.text = "其他参数（保留）：" + " / ".join(_extraParts)
		_extraNote.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_extraNote.add_theme_font_size_override("font_size", 11)
		_extraNote.modulate = Color(0.6, 0.6, 0.6)
		fPanelArgBox.add_child(_extraNote)


# 把编辑行收集成存档用的奖励或约束数组.
func CollectValueRows(rowsSource: Array, numericTypes: Array, withItemCount: bool) -> Array:
	# 收集结果列表.
	var _rows: Array = []
	# 遍历编辑行状态列表.
	for _rawRow in rowsSource:
		# 取单个编辑行的状态字典.
		var _row := AsDict(_rawRow)
		# 取该行的值类型.
		var _typeText := str(_row.get("type", ""))
		# 输出的单条记录先写入类型.
		var _out := {"Type": _typeText}
		if numericTypes.has(_typeText):
			_out["Value"] = maxi(1, int(_row.get("value", 1)))
		else:
			# 非数值类型读取关联数据编号.
			var _id := str(_row.get("id", "")).strip_edges()
			_out["Id"] = null if _id.is_empty() else _id
			if withItemCount and _typeText == "item":
				_out["Value"] = maxi(1, int(_row.get("value", 1)))
		_rows.append(_out)
	return _rows


# 收集奖励编辑行为存档数组.
func CollectRewardRows() -> Array:
	return CollectValueRows(fRewardRows, STORE_SCRIPT.REWARD_NUMERIC, true)


# 收集约束编辑行为存档数组.
func CollectConstraintRows() -> Array:
	return CollectValueRows(fConstraintRows, STORE_SCRIPT.CONSTRAINT_NUMERIC, false)


# 根据动作节点类型动态构建右侧属性栏.
func BuildTriggerSidebar() -> void:
	# 读取动作节点表, 找不到选中项时返回.
	var _triggers := AsDict(data.get("EditorTriggers", {}))
	if not _triggers.has(selectedId):
		return
	# 取当前动作节点的数据字典.
	var _trigger := AsDict(_triggers[selectedId])
	# 取动作节点类型文本.
	var _typeText := str(_trigger.get("Type", ""))
	AddSection(STORE_SCRIPT.TriggerTypeName(_typeText) + "节点")
	AddReadonly("节点编号", str(_trigger.get("Id", selectedId)))
	AddReadonly("名称", str(_trigger.get("Name", "")))
	# 创建类型展示标签.
	var _typeLabel := Label.new()
	_typeLabel.text = "类型：" + (STORE_SCRIPT.TriggerTypeName(_typeText) if not _typeText.is_empty() else "（未设置）")
	_typeLabel.add_theme_font_size_override("font_size", 13)
	_typeLabel.modulate = Color(0.75, 0.85, 0.95)
	propsBox.add_child(_typeLabel)
	# 读取下一跳对话编号.
	var _nextNode := IdText(_trigger.get("NextNodeId", null))
	# 读取下一跳动作编号.
	var _nextTrigger := IdText(_trigger.get("NextTriggerId", null))
	# 下一跳默认显示未连线.
	var _nextText := "（未连线）"
	if not _nextNode.is_empty():
		_nextText = "对话 " + _nextNode
	elif not _nextTrigger.is_empty():
		_nextText = "动作 " + _nextTrigger
	# 创建下一跳展示标签.
	var _nextLabel := Label.new()
	_nextLabel.text = "下一步：" + _nextText
	_nextLabel.add_theme_font_size_override("font_size", 12)
	_nextLabel.modulate = Color(0.7, 0.85, 1.0)
	propsBox.add_child(_nextLabel)
	match _typeText:
		"battle":
			# 敌人 -- 一行一个可搜索选择器, 读敌人队伍表.
			AddRowSectionTitle("敌人")
			fEnemiesBox = VBoxContainer.new()
			fEnemiesBox.add_theme_constant_override("separation", 4)
			propsBox.add_child(fEnemiesBox)
			for _entry in AsArray(_trigger.get("Enemies", [])):
				AddEnemyRow(str(_entry))
			AddButton(propsBox, "添加敌人", OnAddEnemy)
			fLevel = AddSpin("等级", int(_trigger.get("Level", 1)), 1, 99, 1.0)
			# 胜利条件 (Require), 空表示不要求; 必须胜利/失败/超时表示战斗结束按统一结局 outcome 匹配.
			# 选"必须超时"时配合下面的回合上限用 (打满 N 回合即超时).
			var _requireLabel := Label.new()
			_requireLabel.text = "胜利条件（战斗结局匹配）"
			_requireLabel.add_theme_font_size_override("font_size", 13)
			propsBox.add_child(_requireLabel)
			fRequire = OptionButton.new()
			# 逐项创建胜利条件下的下拉条目.
			for _pair in [["不要求", ""], ["必须胜利", "victory"], ["必须失败", "defeat"], ["必须超时", "timeout"]]:
				# 新下拉条目的序号.
				var _pairIndex := fRequire.item_count
				fRequire.add_item(str(_pair[0]), _pairIndex)
				fRequire.set_item_metadata(_pairIndex, str(_pair[1]))
			# 读取当前配置要求值.
			var _wantedRequire := str(_trigger.get("Require", ""))
			# 在胜利条件下拉中定位已选值.
			for _i in fRequire.item_count:
				if str(fRequire.get_item_metadata(_i)) == _wantedRequire:
					fRequire.select(_i)
					break
			propsBox.add_child(fRequire)
			fMaxRounds = AddSpin("回合上限（0 = 不限）", int(_trigger.get("MaxRounds", 0)), 0, 999, 1.0)
			fGold = AddSpin("金币", int(_trigger.get("Gold", 0)), 0, 999999, 1.0)
			# 物品 -- 一行一个物品选择器加数量, 不再手打 编号,数量.
			AddRowSectionTitle("物品")
			fItemsBox = VBoxContainer.new()
			fItemsBox.add_theme_constant_override("separation", 4)
			propsBox.add_child(fItemsBox)
			for _entry in AsArray(_trigger.get("Items", [])):
				var _item := AsDict(_entry)
				AddItemRow(str(_item.get("id", "")), maxi(1, int(_item.get("qty", 1))))
			AddButton(propsBox, "添加物品", OnAddItem)
		"reward":
			# 奖励节点的说明标签.
			var _hint := Label.new()
			_hint.text = "一个奖励节点可以包含多条奖励，每条独立选择类型。"
			_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_hint.add_theme_font_size_override("font_size", 12)
			_hint.modulate = Color(0.7, 0.8, 0.9)
			propsBox.add_child(_hint)
			# 创建奖励行容器并挂到属性栏.
			fRewardsBox = VBoxContainer.new()
			fRewardsBox.add_theme_constant_override("separation", 6)
			fRewardsBox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			propsBox.add_child(fRewardsBox)
			# 遍历已配置的奖励条目并创建编辑行.
			for _entry in AsArray(_trigger.get("Rewards", [])):
				AddRewardRow(AsDict(_entry))
			AddButton(propsBox, "添加奖励", OnAddReward)
		"constraint":
			# 约束节点的说明标签.
			var _hint := Label.new()
			_hint.text = "触发本次事件前必须满足以下条件；每条独立选择类型。"
			_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_hint.add_theme_font_size_override("font_size", 12)
			_hint.modulate = Color(0.7, 0.8, 0.9)
			propsBox.add_child(_hint)
			# 创建约束行容器并挂到属性栏.
			fConstraintsBox = VBoxContainer.new()
			fConstraintsBox.add_theme_constant_override("separation", 6)
			fConstraintsBox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			propsBox.add_child(fConstraintsBox)
			# 遍历已配置的约束条目并创建编辑行.
			for _entry in AsArray(_trigger.get("Constraints", [])):
				AddConstraintRow(AsDict(_entry))
			AddButton(propsBox, "添加约束", OnAddConstraint)
		"root":
			# 初始节点的说明标签.
			var _hint := Label.new()
			_hint.text = "事件从初始节点开始；下面每条约束都满足后才沿连线继续。"
			_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_hint.add_theme_font_size_override("font_size", 12)
			_hint.modulate = Color(0.7, 0.8, 0.9)
			propsBox.add_child(_hint)
			# 创建初始节点的约束行容器并挂到属性栏.
			fConstraintsBox = VBoxContainer.new()
			fConstraintsBox.add_theme_constant_override("separation", 6)
			fConstraintsBox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			propsBox.add_child(fConstraintsBox)
			# 遍历初始节点已配置的约束条目.
			for _entry in AsArray(_trigger.get("Constraints", [])):
				AddConstraintRow(AsDict(_entry))
			AddButton(propsBox, "添加约束", OnAddConstraint)
		"teleport":
			# 传送节点的说明标签.
			var _hint := Label.new()
			_hint.text = "传送到当前地图的指定格（1 起，与地图预览的编号一致）。"
			_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_hint.add_theme_font_size_override("font_size", 12)
			_hint.modulate = Color(0.7, 0.8, 0.9)
			propsBox.add_child(_hint)
			# 创建横坐标与纵坐标并排的行容器.
			var _xyRow := HBoxContainer.new()
			_xyRow.add_theme_constant_override("h_separation", 10)
			fX = AddInlineSpin(_xyRow, "目标格横坐标", int(_trigger.get("X", 1)), 9999)
			fY = AddInlineSpin(_xyRow, "目标格纵坐标", int(_trigger.get("Y", 1)), 9999)
			propsBox.add_child(_xyRow)
		"imprison":
			# 禁锢节点的说明标签.
			var _hint := Label.new()
			_hint.text = "对触发本次事件角色生效：禁锢期间玩家无法控制该角色。"
			_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_hint.add_theme_font_size_override("font_size", 12)
			_hint.modulate = Color(0.7, 0.8, 0.9)
			propsBox.add_child(_hint)
			# 禁锢方式选择框上方的标签.
			var _modeLabel := Label.new()
			_modeLabel.text = "禁锢方式"
			_modeLabel.add_theme_font_size_override("font_size", 13)
			propsBox.add_child(_modeLabel)
			fMode = OptionButton.new()
			fMode.add_item("按时间（秒）", 0)
			fMode.add_item("按回合（探索动作）", 1)
			fMode.set_item_metadata(0, "time")
			fMode.set_item_metadata(1, "turn")
			# 读取当前禁锢方式文本.
			var _currentMode := str(_trigger.get("Mode", "time")).strip_edges().to_lower()
			fMode.select(1 if _currentMode == "turn" else 0)
			propsBox.add_child(fMode)
			# 创建按时间模式的输入容器.
			var _timeBox := VBoxContainer.new()
			_timeBox.add_theme_constant_override("separation", 2)
			# 按时间模式的字段标签.
			var _timeLabel := Label.new()
			_timeLabel.text = "时间（秒）"
			_timeLabel.add_theme_font_size_override("font_size", 13)
			_timeBox.add_child(_timeLabel)
			# 创建时间秒数数值框并设置范围与初值.
			fTime = SpinBox.new()
			fTime.min_value = 1
			fTime.max_value = 99999
			fTime.step = 1.0
			fTime.value = int(_trigger.get("Time", 10))
			_timeBox.add_child(fTime)
			propsBox.add_child(_timeBox)
			# 创建按回合模式的输入容器.
			var _turnsBox := VBoxContainer.new()
			_turnsBox.add_theme_constant_override("separation", 2)
			# 按回合模式的字段标签.
			var _turnsLabel := Label.new()
			_turnsLabel.text = "回合数（探索动作）"
			_turnsLabel.add_theme_font_size_override("font_size", 13)
			_turnsBox.add_child(_turnsLabel)
			# 创建回合数数值框并设置范围与初值.
			fTurns = SpinBox.new()
			fTurns.min_value = 1
			fTurns.max_value = 9999
			fTurns.step = 1.0
			fTurns.value = int(_trigger.get("Turns", 1))
			_turnsBox.add_child(fTurns)
			propsBox.add_child(_turnsBox)
			# 当前是否为按回合模式.
			var _turnMode := _currentMode == "turn"
			_timeBox.visible = not _turnMode
			_turnsBox.visible = _turnMode
			fMode.item_selected.connect(func(_index: int) -> void:
				# 下拉切换后判断是否选中按回合模式.
				var _useTurn := str(fMode.get_item_metadata(fMode.selected)) == "turn"
				_timeBox.visible = not _useTurn
				_turnsBox.visible = _useTurn)
		"quest":
			# 任务节点的说明标签.
			var _hint := Label.new()
			_hint.text = "触发后接取选中的任务；任务名称用上面的名称字段填写。"
			_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_hint.add_theme_font_size_override("font_size", 12)
			_hint.modulate = Color(0.7, 0.8, 0.9)
			propsBox.add_child(_hint)
			# 任务 -- 下拉选任务表里的行, 不再手填编号.
			var _questLabel := Label.new()
			_questLabel.text = "任务"
			_questLabel.add_theme_font_size_override("font_size", 13)
			propsBox.add_child(_questLabel)
			fQuestId = AddTablePicker("quests", str(_trigger.get("QuestId", "")), "任务")
			# 材料爆率倍率说明标签.
			var _bonusLabel := Label.new()
			_bonusLabel.text = "任务期间材料爆率倍率：默认 2 倍，最低 1 倍（正常），上限不限；只作用于该任务 collect 目标材料"
			_bonusLabel.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_bonusLabel.add_theme_font_size_override("font_size", 13)
			propsBox.add_child(_bonusLabel)
			# 爆率倍率用数字框, 最低 1 倍, 一位小数.
			var _bonusSpinLabel := Label.new()
			_bonusSpinLabel.text = "材料爆率倍率（默认 2，最低 1，上限不限）"
			_bonusSpinLabel.add_theme_font_size_override("font_size", 13)
			propsBox.add_child(_bonusSpinLabel)
			fLootBonus = SpinBox.new()
			fLootBonus.min_value = 1.0
			fLootBonus.max_value = 99.0
			fLootBonus.step = 0.1
			fLootBonus.value = maxf(1.0, snappedf(float(_trigger.get("LootBonus", 2.0)), 0.1))
			propsBox.add_child(fLootBonus)
		"request":
			# 交付请求节点的说明标签.
			var _reqHint := Label.new()
			_reqHint.text = "触发后校验任务与需求物品：背包不足走物品不足分支，交付成功走交付完成分支；需求物品留空时按任务自身收集需求。"
			_reqHint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_reqHint.add_theme_font_size_override("font_size", 12)
			_reqHint.modulate = Color(0.7, 0.8, 0.9)
			propsBox.add_child(_reqHint)
			# 任务选择器上方的标签.
			var _questLabel := Label.new()
			_questLabel.text = "任务"
			_questLabel.add_theme_font_size_override("font_size", 13)
			propsBox.add_child(_questLabel)
			fQuestId = AddTablePicker("quests", str(_trigger.get("QuestId", "")), "任务")
			# 物品不足分支选择器.
			var _poorLabel := Label.new()
			_poorLabel.text = "物品不足分支（对话节点）"
			_poorLabel.add_theme_font_size_override("font_size", 13)
			propsBox.add_child(_poorLabel)
			fPoorNode = AddDialoguePicker(IdText(_trigger.get("PoorNodeId", null)))
			# 交付完成分支选择器.
			var _doneLabel := Label.new()
			_doneLabel.text = "交付完成分支（对话节点）"
			_doneLabel.add_theme_font_size_override("font_size", 13)
			propsBox.add_child(_doneLabel)
			fDoneNode = AddDialoguePicker(IdText(_trigger.get("DoneNodeId", null)))
			# 需求物品行容器与每行选择器.
			AddRowSectionTitle("需求物品（留空按任务收集需求）")
			fReqItemsBox = VBoxContainer.new()
			fReqItemsBox.add_theme_constant_override("separation", 4)
			propsBox.add_child(fReqItemsBox)
			for _entry in AsArray(_trigger.get("ReqItems", [])):
				# 当前需求物品行
				var _reqRow := AsDict(_entry)
				AddReqItemRow(str(_reqRow.get("Id", "")), maxi(1, int(_reqRow.get("Value", 1))))
			AddButton(propsBox, "添加需求物品", OnAddReqItem)
		"panel":
			# 功能面板节点的说明标签.
			var _panelHint := Label.new()
			_panelHint.text = "打开一个功能面板；面板编号与参数都从下拉选择。商店 / 传授 / 门类的候选来自数据编辑器里的对应表。"
			_panelHint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_panelHint.add_theme_font_size_override("font_size", 12)
			_panelHint.modulate = Color(0.7, 0.8, 0.9)
			propsBox.add_child(_panelHint)
			# 面板编号下拉上方的标签.
			var _panelLabel := Label.new()
			_panelLabel.text = "面板编号"
			_panelLabel.add_theme_font_size_override("font_size", 13)
			propsBox.add_child(_panelLabel)
			fPanelId = OptionButton.new()
			# 第一项为未选择选项的序号.
			var _emptyIndex := fPanelId.item_count
			fPanelId.add_item("（未选择）", _emptyIndex)
			fPanelId.set_item_metadata(_emptyIndex, "")
			# 遍历面板定义追加下拉选项.
			for _defId in PANEL_DEFS.keys():
				# 新选项的序号.
				var _itemIndex := fPanelId.item_count
				fPanelId.add_item("%s（%s）" % [str(PANEL_DEFS[_defId]["label"]), str(_defId)], _itemIndex)
				fPanelId.set_item_metadata(_itemIndex, str(_defId))
			# 读取当前已配置的面板标识.
			var _currentPanel := str(_trigger.get("PanelId", "")).strip_edges()
			# 标记当前面板标识是否在定义表内.
			var _panelMatched := false
			# 在下拉中定位已配置面板.
			for _i in fPanelId.item_count:
				if str(fPanelId.get_item_metadata(_i)) == _currentPanel:
					fPanelId.select(_i)
					_panelMatched = true
					break
			if not _panelMatched:
				# 未知面板时追加保留原参数的选项.
				var _legacyIndex := fPanelId.item_count
				fPanelId.add_item(_currentPanel + "（未知面板，保留原参数）", _legacyIndex)
				fPanelId.set_item_metadata(_legacyIndex, _currentPanel)
				fPanelId.select(_legacyIndex)
			propsBox.add_child(fPanelId)
			# 读取已保存的面板参数并复制一份用于编辑.
			var _panelArgs := AsDict(_trigger.get("PanelArgs", {}))
			fPanelExtra = _panelArgs.duplicate(true)
			# 从额外参数副本里剔除面板定义占用的参数键.
			for _defValue in PANEL_DEFS.values():
				fPanelExtra.erase(str((_defValue as Dictionary).get("argKey", "")))
			fPanelArgBox = VBoxContainer.new()
			fPanelArgBox.add_theme_constant_override("separation", 4)
			propsBox.add_child(fPanelArgBox)
			# 首次填充面板参数下拉并监听面板编号切换.
			FillPanelArgRow(_panelArgs)
			fPanelId.item_selected.connect(func(_index: int) -> void:
				FillPanelArgRow(_panelArgs))
	# 添加应用按钮与错误提示标签.
	AddButton(propsBox, "应用修改", OnApplyNode)
	fError = Label.new()
	fError.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fError.modulate = Color(1.0, 0.55, 0.45)
	propsBox.add_child(fError)


# ------------------------------------------------------------------ 应用修改

func OnApplyNode() -> void:
	match selectedKind:
		KIND_DIALOGUE:
			ApplyDialogue()
		KIND_TRIGGER:
			ApplyTrigger()
		_:
			SetFieldError("请先在图中选中一个节点。")


# 把对话属性栏的输入写回当前选中的对话节点, 并刷新图与侧栏.
func ApplyDialogue() -> void:
	# 读取对话节点表, 目标节点不存在时直接返回.
	var _nodes := AsDict(data.get("Nodes", {}))
	if not _nodes.has(selectedId):
		return
	# 取当前选中对话节点的数据字典.
	var _node := AsDict(_nodes[selectedId])
	_node["SpeakerName"] = fSpeaker.text.strip_edges() if fSpeaker != null else ""
	_node["Text"] = fText.text if fText != null else ""
	# 读取立绘路径输入框, 去掉首尾空白.
	var _portrait := fPortrait.text.strip_edges() if fPortrait != null else ""
	_node["PortraitPath"] = null if _portrait.is_empty() else _portrait
	_node["UIType"] = int(fUitype.value) if fUitype != null else 0
	# 重新收集选项行, 用于重建 Options 数组.
	var _options: Array = []
	# 遍历侧栏里的每个选项编辑行.
	for _rawRow in fOptionRows:
		# 取单个选项行的状态字典.
		var _row := AsDict(_rawRow)
		# 取选项文字输入框.
		var _textEdit := _row.get("text") as LineEdit
		# 组装单个选项数据, 保留原有连线目标.
		var _option := {
			"Text": _textEdit.text.strip_edges() if _textEdit != null else "",
			"NextNodeId": _row.get("next", null),
			"TriggerEventId": _row.get("trigger", null),
		}
		_options.append(_option)
	_node["Options"] = _options
	if _options.is_empty():
		# 无选项时收集继续对话编号, 空串表示没有后续.
		var _continueId := PickerValue(fContinue)
		_node["NextNodeId"] = null if _continueId.is_empty() else _continueId
	else:
		_node["NextNodeId"] = null
	RebuildGraph()
	SelectKey(KIND_DIALOGUE, selectedId)
	SetStatus("对话节点已更新：" + selectedId)


# 按触发节点类型把属性栏输入写回 EditorTriggers 数据.
func ApplyTrigger() -> void:
	# 读取动作节点表, 找不到选中项时返回.
	var _triggers := AsDict(data.get("EditorTriggers", {}))
	if not _triggers.has(selectedId):
		return
	# 取当前选中动作节点的数据字典.
	var _trigger := AsDict(_triggers[selectedId])
	match str(_trigger.get("Type", "")):
		"battle":
			# 写回战斗节点的金币 物品 敌人 等级 胜利条件与回合上限.
			_trigger["Gold"] = int(fGold.value) if fGold != null else 0
			_trigger["Items"] = CollectItemRows()
			_trigger["Enemies"] = CollectEnemyRows()
			_trigger["Level"] = int(fLevel.value) if fLevel != null else 1
			_trigger["Require"] = str(fRequire.get_item_metadata(fRequire.selected)) \
				if fRequire != null and fRequire.selected >= 0 else ""
			_trigger["MaxRounds"] = int(fMaxRounds.value) if fMaxRounds != null else 0
		# 写回奖励与传送节点的字段.
		"reward":
			_trigger["Rewards"] = CollectRewardRows()
		"teleport":
			_trigger["X"] = int(fX.value) if fX != null else 1
			_trigger["Y"] = int(fY.value) if fY != null else 1
		"imprison":
			# 判断禁锢方式下拉是否选中按回合模式.
			var _turnMode := fMode != null and str(fMode.get_item_metadata(fMode.selected)) == "turn"
			_trigger["Mode"] = "turn" if _turnMode else "time"
			_trigger["Time"] = int(fTime.value) if fTime != null else 10
			_trigger["Turns"] = int(fTurns.value) if fTurns != null else 1
		# 写回约束与初始节点的约束数组.
		"constraint":
			_trigger["Constraints"] = CollectConstraintRows()
		"root":
			_trigger["Constraints"] = CollectConstraintRows()
		# 读取任务节点编号并准备校验爆率倍率.
		"quest":
			_trigger["QuestId"] = PickerValue(fQuestId)
			_trigger["LootBonus"] = maxf(1.0, snappedf(float(fLootBonus.value) if fLootBonus != null else 2.0, 0.1))
		"request":
			# 写回交付请求的任务, 需求物品与两个分支
			_trigger["QuestId"] = PickerValue(fQuestId)
			_trigger["ReqItems"] = CollectReqItems()
			var _poorId := PickerValue(fPoorNode)
			_trigger["PoorNodeId"] = null if _poorId.is_empty() else _poorId
			var _doneId := PickerValue(fDoneNode)
			_trigger["DoneNodeId"] = null if _doneId.is_empty() else _doneId
		"panel":
			# 从面板编号下拉读取当前选中的面板标识.
			var _panelId := ""
			if fPanelId != null and fPanelId.selected >= 0:
				_panelId = str(fPanelId.get_item_metadata(fPanelId.selected))
			_trigger["PanelId"] = _panelId
			if PANEL_DEFS.has(_panelId):
				# 查面板定义得到写入 PanelArgs 的参数键.
				var _argKey := str((PANEL_DEFS[_panelId] as Dictionary).get("argKey", ""))
				# 复制面板其余参数, 避免直接改动原字典.
				var _panelArgs: Dictionary = fPanelExtra.duplicate(true)
				# 读取参数下拉选中的候选值.
				var _picked := ""
				if fPanelArg != null and fPanelArg.selected >= 0:
					_picked = str(fPanelArg.get_item_metadata(fPanelArg.selected))
				if not _picked.is_empty():
					_panelArgs[_argKey] = _picked
				_trigger["PanelArgs"] = _panelArgs
	RebuildGraph()
	SelectKey(KIND_TRIGGER, selectedId)
	SetStatus("触发节点已更新：" + selectedId)


# 在属性栏底部显示错误提示, 同时更新状态栏.
func SetFieldError(text: String) -> void:
	if fError != null:
		fError.text = text
	SetStatus(text)


# ------------------------------------------------------------------ 新建 / 打开 / 保存

func OnNewPressed() -> void:
	if newDialog == null:
		return
	newTagEdit.text = DefaultTag()
	newDialog.popup_centered(Vector2i(380, 150))


# 响应新建事件图确认框, 用输入标签创建空图.
func OnNewConfirmed() -> void:
	# 读取对话框里的标签输入并去掉空白.
	var _tag := newTagEdit.text.strip_edges()
	if _tag.is_empty():
		_tag = DefaultTag()
	SetGraphData(store.NewDialogue(_tag), "")
	SetStatus("已新建事件图：" + _tag)


# 生成未被占用的默认标签 npc 编号.
func DefaultTag() -> String:
	# 从 1 开始探测可用的文件序号.
	var _index := 1
	while FileAccess.file_exists(DIALOGUE_DIR + "/npc_%d.json" % _index):
		_index += 1
	return "npc_%d" % _index


# 弹出打开事件图的文件选择框.
func OnOpenPressed() -> void:
	if openDialog == null:
		return
	openDialog.current_dir = DIALOGUE_DIR
	openDialog.popup_centered_ratio(0.65)


# 处理打开对话框选中的文件, 读取成功则加载到编辑器.
func OnOpenFileSelected(filePath: String) -> void:
	# 把磁盘路径统一成斜杠分隔的 res 路径.
	var _normalized := filePath.replace("\\", "/")
	# 调用存储脚本读取事件图 JSON.
	var _data: Dictionary = store.LoadFile(_normalized)
	if _data.is_empty():
		ShowMessage("打开失败：" + _normalized)
		return
	SetGraphData(_data, _normalized)
	SetStatus("已打开：" + _normalized)


# 保存当前事件图, 没有路径时按标签生成默认路径.
func OnSave() -> void:
	if filePath.is_empty():
		# 取当前标签用于拼默认文件名.
		var _tag := CurrentTag()
		filePath = DIALOGUE_DIR + "/" + SafeFileName(_tag) + ".json"
	WriteFile(filePath)


# 打开另存为对话框并预填默认文件名.
func OnSaveAs() -> void:
	if saveDialog == null:
		return
	saveDialog.current_dir = DIALOGUE_DIR
	saveDialog.current_file = SafeFileName(CurrentTag()) + ".json"
	saveDialog.popup_centered_ratio(0.65)


# 处理另存为对话框选中的目标路径.
func OnSaveFileSelected(filePath: String) -> void:
	WriteFile(filePath)


# 画布上拖拽调整连线走向后写回图数据
func OnRouteEdited(edgeKey: String, points: Array) -> void:
	# 当前事件图数据
	var _routes := AsDict(data.get("EditorRoutes", {}))
	if points.is_empty():
		_routes.erase(edgeKey)
	else:
		_routes[edgeKey] = points
	if _routes.is_empty():
		data.erase("EditorRoutes")
	else:
		data["EditorRoutes"] = _routes
	SetStatus("已调整连线走向，保存后生效。")


# 画布上拖拽连线端点锚点后写回图数据
func OnAnchorEdited(edgeKey: String, anchors: Dictionary) -> void:
	# 当前锚点表
	var _all := AsDict(data.get("EditorAnchors", {}))
	if anchors.is_empty():
		_all.erase(edgeKey)
	else:
		_all[edgeKey] = anchors
	if _all.is_empty():
		data.erase("EditorAnchors")
	else:
		data["EditorAnchors"] = _all
	SetStatus("已调整连线连接点，保存后生效。")


# 清理已不存在连线对应的手工走向与端点锚点
func PruneEdgeRoutes() -> void:
	# 当前手工走向表
	var _routes := AsDict(data.get("EditorRoutes", {}))
	# 当前端点锚点表
	var _anchors := AsDict(data.get("EditorAnchors", {}))
	if _routes.is_empty() and _anchors.is_empty():
		return
	# 当前数据里仍存在的连线键集合
	var _valid: Dictionary = {}
	var _nodes := AsDict(data.get("Nodes", {}))
	for _rawKey in _nodes.keys():
		var _id := str(_rawKey)
		var _node := AsDict(_nodes[_rawKey])
		var _options := AsArray(_node.get("Options", []))
		if _options.is_empty():
			var _next := IdText(_node.get("NextNodeId", null))
			if not _next.is_empty():
				_valid[STORE_SCRIPT.EdgeRouteKey("dialogue", _id, 0, "dialogue", _next, 0)] = true
		else:
			for _i in range(_options.size()):
				var _option := AsDict(_options[_i])
				var _nextNode := IdText(_option.get("NextNodeId", null))
				if not _nextNode.is_empty():
					_valid[STORE_SCRIPT.EdgeRouteKey("dialogue", _id, _i, "dialogue", _nextNode, 0)] = true
				var _nextTrigger := IdText(_option.get("TriggerEventId", null))
				if not _nextTrigger.is_empty():
					_valid[STORE_SCRIPT.EdgeRouteKey("dialogue", _id, _i, "trigger", _nextTrigger, 0)] = true
	var _triggers := AsDict(data.get("EditorTriggers", {}))
	for _rawKey in _triggers.keys():
		var _id := str(_rawKey)
		var _trigger := AsDict(_triggers[_rawKey])
		# 交付请求的三个分支各占一个输出口
		if str(_trigger.get("Type", "")).strip_edges().to_lower() == "request":
			for _pair in [[0, "PoorNodeId"], [1, "DoneNodeId"], [2, "NextNodeId"]]:
				var _branchId := IdText(_trigger.get(str(_pair[1]), null))
				if not _branchId.is_empty():
					_valid[STORE_SCRIPT.EdgeRouteKey("trigger", _id, int(_pair[0]), "dialogue", _branchId, 0)] = true
			continue
		var _nextNode := IdText(_trigger.get("NextNodeId", null))
		if not _nextNode.is_empty():
			_valid[STORE_SCRIPT.EdgeRouteKey("trigger", _id, 0, "dialogue", _nextNode, 0)] = true
		var _nextTrigger := IdText(_trigger.get("NextTriggerId", null))
		if not _nextTrigger.is_empty():
			_valid[STORE_SCRIPT.EdgeRouteKey("trigger", _id, 0, "trigger", _nextTrigger, 0)] = true
	for _routeKey in _routes.keys():
		if not _valid.has(str(_routeKey)):
			_routes.erase(_routeKey)
	if _routes.is_empty():
		data.erase("EditorRoutes")
	else:
		data["EditorRoutes"] = _routes
	for _anchorKey in _anchors.keys():
		if not _valid.has(str(_anchorKey)):
			_anchors.erase(_anchorKey)
	if _anchors.is_empty():
		data.erase("EditorAnchors")
	else:
		data["EditorAnchors"] = _anchors


# 校验目标路径后写入事件图, 并展示校验结果.
func WriteFile(filePath: String) -> void:
	# 统一目标路径的斜杠分隔符.
	var _normalized := filePath.replace("\\", "/")
	if not _normalized.begins_with(DIALOGUE_DIR + "/"):
		ShowMessage("只能保存到事件数据目录。")
		return
	if not _normalized.to_lower().ends_with(".json"):
		_normalized += ".json"
	SyncPositions()
	# 写盘前清掉已断开连线残留的手工走向
	PruneEdgeRoutes()
	# 写文件前把当前标签同步到数据与输入框.
	var _tag := CurrentTag()
	tagEdit.text = _tag
	data["Tag"] = _tag
	if str(data.get("StartNodeId", "")).is_empty():
		# 没有起始节点时取第一个对话节点作为起点.
		var _nodes := AsDict(data.get("Nodes", {}))
		if not _nodes.is_empty():
			data["StartNodeId"] = str(_nodes.keys()[0])
	# 调用存储脚本写盘, 失败则提示并返回.
	var _saved := bool(store.SaveFile(_normalized, data))
	if not _saved:
		ShowMessage("保存失败：" + _normalized)
		return
	filePath = _normalized
	UpdateFileLabel()
	# 写盘后执行一次校验, 有问题时一并提示.
	var _issues: Array = store.Validate(data)
	if _issues.is_empty():
		SetStatus("已保存：" + _normalized)
	else:
		SetStatus("已保存，但有 %d 个校验问题。" % _issues.size())
		ShowMessage("已保存：\n%s\n\n校验发现 %d 个问题：\n%s" % [_normalized, _issues.size(), "\n".join(_issues)])


# 校验当前事件图并在弹窗中列出问题.
func OnValidate() -> void:
	SyncPositions()
	# 调用存储脚本收集校验问题列表.
	var _issues: Array = store.Validate(data)
	if _issues.is_empty():
		SetStatus("校验通过。")
		ShowMessage("校验通过：节点 %d 个，动作 %d 个。" % [
			AsDict(data.get("Nodes", {})).size(),
			AsDict(data.get("EditorTriggers", {})).size(),
		])
	# 校验有问题时显示问题数量与明细.
	else:
		SetStatus("校验发现 %d 个问题。" % _issues.size())
		ShowMessage("校验发现 %d 个问题：\n%s" % [_issues.size(), "\n".join(_issues)])


# 取当前有效标签, 依次回退到数据里的 Tag 与默认值.
func CurrentTag() -> String:
	# 优先读取标签输入框.
	var _tag := tagEdit.text.strip_edges() if tagEdit != null else ""
	if _tag.is_empty():
		_tag = str(data.get("Tag", "")).strip_edges()
	if _tag.is_empty():
		_tag = "npc1"
	return _tag


# 标签输入变化时同步写进数据并刷新文件说明.
func OnTagChanged(newText: String) -> void:
	if data.is_empty():
		return
	data["Tag"] = newText.strip_edges()
	UpdateFileLabel()


# 刷新顶部文件信息, 显示路径 标签 与起始节点.
func UpdateFileLabel() -> void:
	if fileLabel == null:
		return
	# 未保存时用占位文字代替文件路径.
	var _pathText := filePath if not filePath.is_empty() else "（未保存）"
	fileLabel.text = "文件：%s\n标签：%s    起始：%s" % [
		_pathText,
		str(data.get("Tag", "")),
		str(data.get("StartNodeId", "")),
	]


# 在消息弹窗里显示文本.
func ShowMessage(text: String) -> void:
	if message == null:
		return
	message.dialog_text = text
	message.popup_centered(Vector2i(540, 300))


# 更新底部状态栏文本.
func SetStatus(text: String) -> void:
	if status != null:
		status.text = text


# ------------------------------------------------------------------ 添加节点

func OnAddNode() -> void:
	if addTypePicker == null:
		return
	# 读取节点类型下拉的选中序号.
	var _index := addTypePicker.selected
	if _index < 0 or _index >= ADD_TYPES.size():
		return
	CreateNode(str(ADD_TYPES[_index]), NextFreePos())


# 在图上右键时记录图坐标并弹出添加菜单.
func OnGraphPopupRequest(atPosition: Vector2) -> void:
	popupGraphPos = (atPosition + graphEdit.scroll_offset) / graphEdit.zoom
	addMenu.reset_size()
	addMenu.popup(Rect2i(Vector2i(graphEdit.get_screen_position() + atPosition), Vector2i.ZERO))


# 响应添加菜单选项, 在弹出位置创建对应类型节点.
func OnAddMenuId(id: int) -> void:
	if id < 0 or id >= ADD_TYPES.size():
		return
	CreateNode(str(ADD_TYPES[id]), popupGraphPos)


# 在指定图坐标创建对话节点或动作节点并重建图.
func CreateNode(addType: String, graphPos: Vector2) -> void:
	# 复制传入的图坐标.
	var _pos := graphPos
	# 把坐标取整成存档用的两个整数.
	var _position := [int(round(_pos.x)), int(round(_pos.y))]
	# 新建节点的种类键.
	var _kind := ""
	# 新建节点的编号.
	var _newId := ""
	if addType == "dialogue":
		_newId = str(store.NextId(data, "n"))
		# 新建对话节点时取节点表并写回.
		var _nodes := AsDict(data.get("Nodes", {}))
		data["Nodes"] = _nodes
		_nodes[_newId] = store.NewDialogueNode(_newId, _position, "角色", "新的对话")
		_kind = KIND_DIALOGUE
	else:
		_newId = str(store.NextId(data, "t"))
		# 新建动作节点时取动作表并写回.
		var _triggers := AsDict(data.get("EditorTriggers", {}))
		data["EditorTriggers"] = _triggers
		_triggers[_newId] = store.NewTrigger(_newId, addType, "", _position)
		_kind = KIND_TRIGGER
	if _kind == KIND_DIALOGUE:
		# 起始节点无效时把新对话节点设为起点.
		var _startId := str(data.get("StartNodeId", ""))
		if _startId.is_empty() or not AsDict(data.get("Nodes", {})).has(_startId):
			data["StartNodeId"] = _newId
	RebuildGraph()
	SelectKey(_kind, _newId)
	SetStatus("已添加节点 " + _newId)


# 按种类与编号选中节点, 同步图选中态并重建侧栏.
func SelectKey(kind: String, id: String) -> void:
	selectedKind = kind
	selectedId = id
	selectedKeys.clear()
	# 拼出节点在映射表里的查找键.
	var _key := MakeKey(kind, id)
	if keyToName.has(_key):
		selectedKeys[_key] = true
		# 查找对应的图节点并设置选中状态.
		var _graphNode := graphEdit.get_node_or_null(NodePath(str(keyToName[_key])))
		if _graphNode is GraphNode:
			(_graphNode as GraphNode).selected = true
	BuildSidebar()


# 按现有节点总数算出下一个不重叠的默认摆放坐标.
func NextFreePos() -> Vector2:
	# 统计对话节点与动作节点总数.
	var _count := AsDict(data.get("Nodes", {})).size()
	_count += AsDict(data.get("EditorTriggers", {})).size()
	return Vector2(120.0 + float(_count % 3) * 300.0, 120.0 + float(int(_count / 3)) * 200.0)


# ------------------------------------------------------------------ 小工具

func LookupNodeName(nodeName: String) -> Dictionary:
	# 从名字到键的映射反查查找键.
	var _key := str(nameToKey.get(nodeName, ""))
	if _key.is_empty():
		return {}
	return {"kind": KeyKind(_key), "id": KeyId(_key)}


# 查询动作节点的类型文本, 不存在时返回空串.
func TriggerType(triggerId: String) -> String:
	# 读取动作节点表.
	var _triggers := AsDict(data.get("EditorTriggers", {}))
	if not _triggers.has(triggerId):
		return ""
	return str(AsDict(_triggers[triggerId]).get("Type", "")).strip_edges().to_lower()


# 用分隔符把种类与编号拼成唯一键.
func MakeKey(kind: String, id: String) -> String:
	return kind + KEY_SEP + id


# 从唯一键里取出种类部分.
func KeyKind(key: String) -> String:
	return key.get_slice(KEY_SEP, 0)


# 从唯一键里取出编号部分.
func KeyId(key: String) -> String:
	return key.get_slice(KEY_SEP, 1)


# 把存档里的坐标数据转成 Vector2, 无法识别时用回退值.
func PosToVector(value: Variant, fallback: Vector2) -> Vector2:
	if value is Array:
		# 数组坐标按前两个元素解释.
		var _pair: Array = value
		if _pair.size() >= 2:
			return Vector2(float(_pair[0]), float(_pair[1]))
	elif value is Vector2:
		return value
	elif value is Dictionary:
		# 字典坐标按 x 与 y 字段解释.
		var _point: Dictionary = value
		return Vector2(float(_point.get("x", fallback.x)), float(_point.get("y", fallback.y)))
	return fallback


# 把可空值转成去空白的编号文本.
func IdText(value: Variant) -> String:
	if value == null:
		return ""
	return str(value).strip_edges()


# 安全取字典, 非字典类型返回空字典.
func AsDict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


# 安全取数组, 非数组类型返回空数组.
func AsArray(value: Variant) -> Array:
	return value if value is Array else []


# 把标签清理成可用作文件名的文本, 非法字符替换为下划线.
func SafeFileName(text: String) -> String:
	# 复制标签并去掉首尾空白.
	var _safe := text.strip_edges()
	if _safe.is_empty():
		_safe = "npc_event"
	# 逐个替换文件名里不允许的字符.
	for _bad in ["/", "\\", ":", "*", "?", "\"", "<", ">", "|", " "]:
		_safe = _safe.replace(str(_bad), "_")
	return _safe
