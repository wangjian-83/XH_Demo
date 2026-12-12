@tool
extends VBoxContainer

## 事件编辑器面板：脚本内构建 UI，不依赖 tscn。
## 可视化编辑 NPC 对话 / 战斗 / 奖励事件图，保存到 res://Assets/Config/data/dialogues/。
## 插件只在编辑器内工作，游戏运行时不会加载这里。

const STORE_SCRIPT := preload("res://Addons/EventEditor/EventGraphStore.gd")

const DIALOGUE_DIR := "res://Assets/Config/data/dialogues"
const KIND_DIALOGUE := "dialogue"
const KIND_TRIGGER := "trigger"
const ADD_TYPES := ["dialogue", "battle", "reward", "teleport", "imprison", "quest", "panel"]
const ADD_TYPE_LABELS := ["对话节点", "战斗触发", "奖励触发", "传送节点", "禁锢节点", "任务触发", "打开功能面板"]
## 事件「打开功能面板」：面板编号 → 参数键 + 候选来源表。
## 候选都读数据编辑器维护的 data 表；事件里只做下拉选择。
const PANEL_DEFS := {
	"npcShop": {"label": "NPC 商店", "argKey": "shop", "table": "npcShops", "keyField": "tagOrName"},
	"learnList": {"label": "学习列表", "argKey": "teach", "table": "npcTeach", "keyField": "tagOrName"},
	"craft": {"label": "制作面板", "argKey": "door", "table": "craftDoors", "keyField": "id"},
}
const INPUT_COLOR := Color(0.55, 0.8, 1.0)
const OUTPUT_COLOR := Color(1.0, 0.75, 0.4)
const LABEL_WIDTH := 240.0
const KEY_SEP := "\u0001"

var store: RefCounted = null
var data: Dictionary = {}
var filePath := ""
var split: HSplitContainer = null
var graphEdit: GraphEdit = null
var propsBox: VBoxContainer = null
var optionsBox: VBoxContainer = null
var fileLabel: Label = null
var status: Label = null
var tagEdit: LineEdit = null
var addTypePicker: OptionButton = null
var openDialog: EditorFileDialog = null
var saveDialog: EditorFileDialog = null
var message: AcceptDialog = null
var newDialog: ConfirmationDialog = null
var newTagEdit: LineEdit = null
var addMenu: PopupMenu = null
var popupGraphPos := Vector2.ZERO

var keyToName: Dictionary = {}
var nameToKey: Dictionary = {}
var selectedKind := ""
var selectedId := ""
var selectedKeys: Dictionary = {}

var fSpeaker: LineEdit = null
var fText: TextEdit = null
var fPortrait: LineEdit = null
var fUitype: SpinBox = null
var fContinue: LineEdit = null
var fEnemies: LineEdit = null
var fLevel: SpinBox = null
var fRequire: OptionButton = null
var fMaxRounds: SpinBox = null
var fGold: SpinBox = null
var fItems: TextEdit = null
var fX: SpinBox = null
var fY: SpinBox = null
var fMode: OptionButton = null
var fTime: SpinBox = null
var fTurns: SpinBox = null
var fQuestId: LineEdit = null
var fLootBonus: LineEdit = null
var fPanelId: OptionButton = null
var fPanelArg: OptionButton = null
var fPanelArgBox: VBoxContainer = null
var fPanelExtra: Dictionary = {}
var fRewardsBox: VBoxContainer = null
var fRewardRows: Array = []
var fConstraintsBox: VBoxContainer = null
var fConstraintRows: Array = []
var pickPopup: PopupPanel = null
var pickTitle: Label = null
var pickSearch: LineEdit = null
var pickList: ItemList = null
var pickRow: Dictionary = {}
var rewardTables: Dictionary = {}
var fError: Label = null
var fOptionRows: Array = []


func _ready() -> void:
	custom_minimum_size = Vector2(540, 420)
	store = STORE_SCRIPT.new()
	BuildUi()
	LoadInitial()


# ------------------------------------------------------------------ UI 搭建

func BuildUi() -> void:
	var _head := Label.new()
	_head.text = "事件编辑器"
	_head.add_theme_font_size_override("font_size", 18)
	add_child(_head)

	var _toolbar := HFlowContainer.new()
	_toolbar.add_theme_constant_override("h_separation", 6)
	_toolbar.add_theme_constant_override("v_separation", 4)
	add_child(_toolbar)
	AddButton(_toolbar, "新建", OnNewPressed)
	AddButton(_toolbar, "打开", OnOpenPressed)
	AddButton(_toolbar, "保存", OnSave)
	AddButton(_toolbar, "另存为", OnSaveAs)
	AddButton(_toolbar, "校验", OnValidate)

	var _nodeBar := HFlowContainer.new()
	_nodeBar.add_theme_constant_override("h_separation", 6)
	_nodeBar.add_theme_constant_override("v_separation", 4)
	add_child(_nodeBar)
	var _typeLabel := Label.new()
	_typeLabel.text = "节点类型："
	_nodeBar.add_child(_typeLabel)
	addTypePicker = OptionButton.new()
	addTypePicker.custom_minimum_size = Vector2(130, 0)
	for _labelText in ADD_TYPE_LABELS:
		addTypePicker.add_item(str(_labelText))
	_nodeBar.add_child(addTypePicker)
	AddButton(_nodeBar, "添加节点", OnAddNode)
	AddButton(_nodeBar, "删除选中", OnDeleteSelected)

	var _tagBar := HBoxContainer.new()
	_tagBar.add_theme_constant_override("h_separation", 6)
	add_child(_tagBar)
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

	graphEdit = GraphEdit.new()
	graphEdit.custom_minimum_size = Vector2(230, 260)
	graphEdit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	graphEdit.size_flags_vertical = Control.SIZE_EXPAND_FILL
	graphEdit.clip_contents = true
	graphEdit.show_grid = true
	graphEdit.snapping_enabled = true
	graphEdit.snapping_distance = 20
	graphEdit.minimap_enabled = false
	graphEdit.add_valid_connection_type(0, 0)
	graphEdit.connection_request.connect(OnConnectionRequest)
	graphEdit.disconnection_request.connect(OnDisconnectionRequest)
	graphEdit.popup_request.connect(OnGraphPopupRequest)
	graphEdit.delete_nodes_request.connect(OnDeleteNodesRequest)
	graphEdit.node_selected.connect(OnNodeSelected)
	graphEdit.node_deselected.connect(OnNodeDeselected)
	graphEdit.end_node_move.connect(OnEndNodeMove)
	split.add_child(graphEdit)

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
	for _i in range(ADD_TYPE_LABELS.size()):
		addMenu.add_item(str(ADD_TYPE_LABELS[_i]), _i)
	addMenu.id_pressed.connect(OnAddMenuId)
	add_child(addMenu)

	pickPopup = PopupPanel.new()
	pickPopup.size = Vector2i(380, 460)
	var _pickBox := VBoxContainer.new()
	_pickBox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pickBox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_pickBox.add_theme_constant_override("separation", 4)
	pickPopup.add_child(_pickBox)
	pickTitle = Label.new()
	_pickBox.add_child(pickTitle)
	pickSearch = LineEdit.new()
	pickSearch.placeholder_text = "搜索编号或名称"
	pickSearch.text_changed.connect(OnRewardPickSearch)
	_pickBox.add_child(pickSearch)
	pickList = ItemList.new()
	pickList.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pickList.item_selected.connect(OnRewardPickSelected)
	_pickBox.add_child(pickList)
	add_child(pickPopup)

	newDialog = ConfirmationDialog.new()
	newDialog.title = "新建事件图"
	newDialog.ok_button_text = "新建"
	newDialog.confirmed.connect(OnNewConfirmed)
	var _newBox := VBoxContainer.new()
	_newBox.add_theme_constant_override("separation", 6)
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

	var _tail := Control.new()
	_tail.custom_minimum_size = Vector2(0, 14)
	_tail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_tail)


func AddButton(parent: Node, text: String, callback: Callable) -> Button:
	var _button := Button.new()
	_button.text = text
	_button.pressed.connect(callback)
	parent.add_child(_button)
	return _button


func AddSection(text: String) -> void:
	var _separator := HSeparator.new()
	propsBox.add_child(_separator)
	var _label := Label.new()
	_label.text = text
	_label.add_theme_font_size_override("font_size", 15)
	propsBox.add_child(_label)


func AddLine(labelText: String, value: String) -> LineEdit:
	var _label := Label.new()
	_label.text = labelText
	_label.add_theme_font_size_override("font_size", 13)
	propsBox.add_child(_label)
	var _edit := LineEdit.new()
	_edit.text = value
	propsBox.add_child(_edit)
	return _edit


func AddReadonly(labelText: String, value: String) -> Label:
	var _label := Label.new()
	_label.text = labelText
	_label.add_theme_font_size_override("font_size", 13)
	propsBox.add_child(_label)
	var _valueLabel := Label.new()
	_valueLabel.text = value
	_valueLabel.add_theme_font_size_override("font_size", 15)
	_valueLabel.modulate = Color(0.85, 0.9, 0.95)
	propsBox.add_child(_valueLabel)
	return _valueLabel


func AddSpin(labelText: String, value: int, minValue: int, maxValue: int, step: float = 1.0) -> SpinBox:
	var _label := Label.new()
	_label.text = labelText
	_label.add_theme_font_size_override("font_size", 13)
	propsBox.add_child(_label)
	var _spin := SpinBox.new()
	_spin.min_value = minValue
	_spin.max_value = maxValue
	_spin.step = step
	_spin.value = value
	propsBox.add_child(_spin)
	return _spin


func AddInlineSpin(parent: HBoxContainer, labelText: String, value: int, maxValue: int) -> SpinBox:
	var _box := VBoxContainer.new()
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_box.add_theme_constant_override("separation", 2)
	var _label := Label.new()
	_label.text = labelText
	_label.add_theme_font_size_override("font_size", 13)
	_box.add_child(_label)
	var _spin := SpinBox.new()
	_spin.min_value = 1
	_spin.max_value = maxValue
	_spin.step = 1.0
	_spin.value = value
	_box.add_child(_spin)
	parent.add_child(_box)
	return _spin


func AddText(labelText: String, value: String, height: float) -> TextEdit:
	var _label := Label.new()
	_label.text = labelText
	_label.add_theme_font_size_override("font_size", 13)
	propsBox.add_child(_label)
	var _edit := TextEdit.new()
	_edit.text = value
	_edit.custom_minimum_size = Vector2(0, height)
	_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	propsBox.add_child(_edit)
	return _edit


# ------------------------------------------------------------------ 初始数据

func LoadInitial() -> void:
	var _sample := DIALOGUE_DIR + "/npc1.json"
	if FileAccess.file_exists(_sample):
		var _data: Dictionary = store.LoadFile(_sample)
		if not _data.is_empty():
			SetGraphData(_data, _sample)
			SetStatus("已加载示例：" + _sample)
			return
	SetGraphData(store.NewDialogue("npc1"), "")
	SetStatus("已新建空事件图，添加节点后保存。")


func SetGraphData(data: Dictionary, filePath: String) -> void:
	data = data
	filePath = filePath
	selectedKind = ""
	selectedId = ""
	selectedKeys.clear()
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
	for _child in graphEdit.get_children():
		if _child is GraphNode:
			graphEdit.remove_child(_child)
			_child.queue_free()
	keyToName.clear()
	nameToKey.clear()
	selectedKeys.clear()
	var _index := 0
	var _nodes := AsDict(data.get("Nodes", {}))
	for _rawKey in _nodes.keys():
		_index = AddDialogueGraphNode(str(_rawKey), AsDict(_nodes[_rawKey]), _index)
	var _triggers := AsDict(data.get("EditorTriggers", {}))
	for _rawKey in _triggers.keys():
		_index = AddTriggerGraphNode(str(_rawKey), AsDict(_triggers[_rawKey]), _index)
	ConnectFromData()
	UpdateFileLabel()
	SetStatus("节点 %d 个，动作 %d 个。" % [_nodes.size(), _triggers.size()])


func AddDialogueGraphNode(id: String, node: Dictionary, index: int) -> int:
	var _graphNode := GraphNode.new()
	var _speaker := str(node.get("SpeakerName", "")).strip_edges()
	var _display := _speaker if not _speaker.is_empty() else id
	if _speaker.is_empty():
		_graphNode.title = "对话 · %s" % _display
	else:
		_graphNode.title = "对话 · %s [%s]" % [_display, id]
	_graphNode.resizable = false
	_graphNode.custom_minimum_size = Vector2(LABEL_WIDTH, 0)
	_graphNode.position_offset = PosToVector(node.get("EditorPos", []), Vector2(120, 120))
	var _body := Label.new()
	var _text := str(node.get("Text", ""))
	_body.text = _text if not _text.strip_edges().is_empty() else "（空对话）"
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.custom_minimum_size = Vector2(LABEL_WIDTH, 0)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_graphNode.add_child(_body)
	_graphNode.set_slot(0, true, 0, INPUT_COLOR, false, 0, OUTPUT_COLOR)
	var _options := AsArray(node.get("Options", []))
	if _options.is_empty():
		AddOutputRow(_graphNode, 1, "继续")
	else:
		for _i in range(_options.size()):
			var _option := AsDict(_options[_i])
			AddOutputRow(_graphNode, 1 + _i, "%d. %s" % [_i + 1, str(_option.get("Text", ""))])
	return RegisterGraphNode(_graphNode, KIND_DIALOGUE, id, index)


func AddTriggerGraphNode(id: String, trigger: Dictionary, index: int) -> int:
	var _graphNode := GraphNode.new()
	var _typeText := str(trigger.get("Type", ""))
	var _display := str(trigger.get("Name", "")).strip_edges()
	if _display.is_empty():
		_display = id
	var _typeLabel: String = STORE_SCRIPT.TriggerTypeName(_typeText)
	if _typeText == "root":
		_graphNode.title = "初始节点"
	else:
		_graphNode.title = "%s · %s" % [_typeLabel, _display]
	_graphNode.resizable = false
	_graphNode.custom_minimum_size = Vector2(LABEL_WIDTH, 0)
	_graphNode.position_offset = PosToVector(trigger.get("EditorPos", []), Vector2(420, 120))
	var _body := Label.new()
	_body.text = "" if _typeText == "root" else TriggerSummary(trigger)
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.custom_minimum_size = Vector2(LABEL_WIDTH, 0)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_graphNode.add_child(_body)
	_graphNode.set_slot(0, _typeText != "root", 0, INPUT_COLOR, true, 0, OUTPUT_COLOR)
	return RegisterGraphNode(_graphNode, KIND_TRIGGER, id, index)


func AddOutputRow(graphNode: GraphNode, slot: int, text: String) -> void:
	var _rowBox := HBoxContainer.new()
	_rowBox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rowBox.custom_minimum_size = Vector2(LABEL_WIDTH, 0)
	_rowBox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rowBox.add_theme_constant_override("h_separation", 4)
	var _label := Label.new()
	_label.text = text
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.custom_minimum_size = Vector2(LABEL_WIDTH - 14, 0)
	_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rowBox.add_child(_label)
	graphNode.add_child(_rowBox)
	graphNode.set_slot(slot, false, 0, INPUT_COLOR, true, 0, OUTPUT_COLOR)


func RegisterGraphNode(graphNode: GraphNode, kind: String, id: String, index: int) -> int:
	graphNode.name = StringName("ev_%d" % index)
	graphNode.set_meta("evKind", kind)
	graphNode.set_meta("evId", id)
	var _key := MakeKey(kind, id)
	keyToName[_key] = str(graphNode.name)
	nameToKey[str(graphNode.name)] = _key
	graphEdit.add_child(graphNode)
	return index + 1


func ConnectFromData() -> void:
	var _nodes := AsDict(data.get("Nodes", {}))
	for _rawKey in _nodes.keys():
		var _nodeId := str(_rawKey)
		var _node := AsDict(_nodes[_rawKey])
		var _fromName := str(keyToName.get(MakeKey(KIND_DIALOGUE, _nodeId), ""))
		if _fromName.is_empty():
			continue
		var _options := AsArray(_node.get("Options", []))
		if _options.is_empty():
			var _nextId := IdText(_node.get("NextNodeId", null))
			if not _nextId.is_empty():
				ConnectNames(_fromName, 0, str(keyToName.get(MakeKey(KIND_DIALOGUE, _nextId), "")))
		else:
			for _i in range(_options.size()):
				var _option := AsDict(_options[_i])
				var _nextId := IdText(_option.get("NextNodeId", null))
				if not _nextId.is_empty():
					ConnectNames(_fromName, _i, str(keyToName.get(MakeKey(KIND_DIALOGUE, _nextId), "")))
				var _triggerId := IdText(_option.get("TriggerEventId", null))
				if not _triggerId.is_empty():
					ConnectNames(_fromName, _i, str(keyToName.get(MakeKey(KIND_TRIGGER, _triggerId), "")))
	var _triggers := AsDict(data.get("EditorTriggers", {}))
	for _rawKey in _triggers.keys():
		var _triggerId := str(_rawKey)
		var _trigger := AsDict(_triggers[_rawKey])
		var _fromName := str(keyToName.get(MakeKey(KIND_TRIGGER, _triggerId), ""))
		if _fromName.is_empty():
			continue
		var _nextNode := IdText(_trigger.get("NextNodeId", null))
		if not _nextNode.is_empty():
			ConnectNames(_fromName, 0, str(keyToName.get(MakeKey(KIND_DIALOGUE, _nextNode), "")))
		var _nextTrigger := IdText(_trigger.get("NextTriggerId", null))
		if not _nextTrigger.is_empty():
			ConnectNames(_fromName, 0, str(keyToName.get(MakeKey(KIND_TRIGGER, _nextTrigger), "")))


func ConnectNames(fromName: String, fromPort: int, toName: String) -> void:
	if fromName.is_empty() or toName.is_empty():
		return
	if graphEdit.is_node_connected(StringName(fromName), fromPort, StringName(toName), 0):
		return
	graphEdit.connect_node(StringName(fromName), fromPort, StringName(toName), 0)


func TriggerSummary(trigger: Dictionary) -> String:
	var _typeText := str(trigger.get("Type", ""))
	var _lines: Array = []
	match _typeText:
		"battle":
			var _names: Array = []
			for _entry in AsArray(trigger.get("Enemies", [])):
				var _enemy := str(_entry).strip_edges()
				if not _enemy.is_empty():
					_names.append(_enemy)
			_lines.append("敌人：" + (", ".join(_names) if not _names.is_empty() else "（未配置）"))
			_lines.append("等级：%d" % int(trigger.get("Level", 1)))
			var _requireText := str(trigger.get("Require", ""))
			if not _requireText.is_empty():
				var _requireNames := {"victory": "必须胜利", "defeat": "必须失败", "timeout": "必须超时"}
				_lines.append("要求：%s" % str(_requireNames.get(_requireText, _requireText)))
			if int(trigger.get("MaxRounds", 0)) > 0:
				_lines.append("回合上限：%d" % int(trigger.get("MaxRounds", 0)))
			var _battleGold := int(trigger.get("Gold", 0))
			var _battleItems := AsArray(trigger.get("Items", []))
			if _battleGold > 0:
				_lines.append("金币：%d" % _battleGold)
			if not _battleItems.is_empty():
				_lines.append("物品：%d 件" % _battleItems.size())
		"reward":
			var _rewards := AsArray(trigger.get("Rewards", []))
			if _rewards.is_empty():
				_lines.append("奖励：（空）")
			for _entry in _rewards:
				var _reward := AsDict(_entry)
				var _rewardType := str(_reward.get("Type", ""))
				var _rewardLabel := str(STORE_SCRIPT.REWARD_LABELS.get(_rewardType, _rewardType))
				if STORE_SCRIPT.REWARD_NUMERIC.has(_rewardType):
					_lines.append("%s：%d" % [_rewardLabel, int(_reward.get("Value", 0))])
				elif _rewardType == "item":
					_lines.append("%s：%s×%d" % [_rewardLabel, str(_reward.get("Id", "")), int(_reward.get("Value", 1))])
				else:
					_lines.append("%s：%s" % [_rewardLabel, str(_reward.get("Id", ""))])
		"teleport":
			_lines.append("目标格：(%d, %d)（当前地图）" % [
				int(trigger.get("X", 1)), int(trigger.get("Y", 1))])
		"imprison":
			if str(trigger.get("Mode", "time")).strip_edges().to_lower() == "turn":
				_lines.append("禁锢：%d 回合（探索）" % int(trigger.get("Turns", 1)))
			else:
				_lines.append("禁锢：%d 秒" % int(trigger.get("Time", 10)))
		"quest":
			var _questId := str(trigger.get("QuestId", "")).strip_edges()
			_lines.append("任务编号：" + (_questId if not _questId.is_empty() else "（未配置）"))
		"constraint":
			var _constraints := AsArray(trigger.get("Constraints", []))
			if _constraints.is_empty():
				_lines.append("约束：（空）")
			for _entry in _constraints:
				var _constraint := AsDict(_entry)
				var _constraintType := str(_constraint.get("Type", ""))
				var _constraintLabel := TypeLabel(_constraintType, true)
				if STORE_SCRIPT.CONSTRAINT_NUMERIC.has(_constraintType):
					_lines.append("%s：%d" % [_constraintLabel, int(_constraint.get("Value", 0))])
				else:
					_lines.append("%s：%s" % [_constraintLabel, str(_constraint.get("Id", ""))])
		"root":
			var _constraints := AsArray(trigger.get("Constraints", []))
			if _constraints.is_empty():
				_lines.append("约束：无")
			for _entry in _constraints:
				var _constraint := AsDict(_entry)
				var _constraintType := str(_constraint.get("Type", ""))
				var _constraintLabel := TypeLabel(_constraintType, true)
				if STORE_SCRIPT.CONSTRAINT_NUMERIC.has(_constraintType):
					_lines.append("%s：%d" % [_constraintLabel, int(_constraint.get("Value", 0))])
				else:
					_lines.append("%s：%s" % [_constraintLabel, str(_constraint.get("Id", ""))])
		_:
			_lines.append("类型未设置")
	var _nextNode := IdText(trigger.get("NextNodeId", null))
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
	for _rawKey in keyToName.keys():
		var _key := str(_rawKey)
		var _nodeName := str(keyToName[_rawKey])
		var _graphNode := graphEdit.get_node_or_null(NodePath(_nodeName))
		if _graphNode is GraphNode:
			WritePos(_key, (_graphNode as GraphNode).position_offset)


func WritePos(key: String, pos: Vector2) -> void:
	var _kind := KeyKind(key)
	var _id := KeyId(key)
	var _position := [int(round(pos.x)), int(round(pos.y))]
	match _kind:
		KIND_DIALOGUE:
			var _nodes := AsDict(data.get("Nodes", {}))
			if _nodes.has(_id):
				AsDict(_nodes[_id])["EditorPos"] = _position
		KIND_TRIGGER:
			var _triggers := AsDict(data.get("EditorTriggers", {}))
			if _triggers.has(_id):
				AsDict(_triggers[_id])["EditorPos"] = _position


func OnEndNodeMove() -> void:
	SyncPositions()


# ------------------------------------------------------------------ 连线

func OnConnectionRequest(fromNode: StringName, fromPort: int, toNode: StringName, toPort: int) -> void:
	var _source := LookupNodeName(str(fromNode))
	var _target := LookupNodeName(str(toNode))
	if _source.is_empty() or _target.is_empty():
		return
	var _sourceKind := str(_source.get("kind", ""))
	var _sourceId := str(_source.get("id", ""))
	var _targetKind := str(_target.get("kind", ""))
	var _targetId := str(_target.get("id", ""))
	if _targetKind == KIND_TRIGGER and TriggerType(_targetId) == "root":
		SetStatus("初始节点只能作为起点，不能被连入。")
		return
	if _sourceKind == _targetKind and _sourceId == _targetId:
		SetStatus("节点不能连接自身。")
		return
	# from_port 是输出口序号（0 起，跳过无输出的槽），不是 GraphNode 的槽位号。
	if _sourceKind == KIND_TRIGGER:
		if fromPort != 0:
			return
		var _triggers := AsDict(data.get("EditorTriggers", {}))
		if not _triggers.has(_sourceId):
			return
		var _trigger := AsDict(_triggers[_sourceId])
		if _targetKind == KIND_DIALOGUE:
			_trigger["NextNodeId"] = _targetId
			_trigger["NextTriggerId"] = null
		elif _targetKind == KIND_TRIGGER:
			_trigger["NextTriggerId"] = _targetId
			_trigger["NextNodeId"] = null
		else:
			return
	elif _sourceKind == KIND_DIALOGUE:
		var _nodes := AsDict(data.get("Nodes", {}))
		if not _nodes.has(_sourceId):
			return
		var _node := AsDict(_nodes[_sourceId])
		var _options := AsArray(_node.get("Options", []))
		if _options.is_empty():
			if fromPort != 0:
				return
			if _targetKind == KIND_DIALOGUE:
				_node["NextNodeId"] = _targetId
			else:
				SetStatus("“继续”口只能连到对话节点。")
				return
		else:
			var _optionIndex := fromPort
			if _optionIndex < 0 or _optionIndex >= _options.size():
				return
			var _option := AsDict(_options[_optionIndex])
			match _targetKind:
				KIND_DIALOGUE:
					_option["NextNodeId"] = _targetId
				KIND_TRIGGER:
					_option["TriggerEventId"] = _targetId
				_:
					return
	else:
		return
	PrunePort(fromNode, fromPort, _targetKind, str(toNode))
	if not graphEdit.is_node_connected(fromNode, fromPort, toNode, toPort):
		graphEdit.connect_node(fromNode, fromPort, toNode, toPort)
	RefreshSidebar()
	SetStatus("已连线：%s → %s" % [_sourceId, _targetId])


func OnDisconnectionRequest(fromNode: StringName, fromPort: int, toNode: StringName, toPort: int) -> void:
	var _source := LookupNodeName(str(fromNode))
	var _target := LookupNodeName(str(toNode))
	if _target.is_empty() or _source.is_empty():
		DisconnectConnection({"fromNode": fromNode, "fromPort": fromPort, "toNode": toNode, "toPort": toPort})
		return
	var _sourceKind := str(_source.get("kind", ""))
	var _targetKind := str(_target.get("kind", ""))
	var _targetId := str(_target.get("id", ""))
	if _sourceKind == KIND_TRIGGER:
		var _triggers := AsDict(data.get("EditorTriggers", {}))
		var _triggerId := str(_source.get("id", ""))
		if _triggers.has(_triggerId):
			var _trigger := AsDict(_triggers[_triggerId])
			if _targetKind == KIND_DIALOGUE and IdText(_trigger.get("NextNodeId", null)) == _targetId:
				_trigger["NextNodeId"] = null
			if _targetKind == KIND_TRIGGER and IdText(_trigger.get("NextTriggerId", null)) == _targetId:
				_trigger["NextTriggerId"] = null
		DisconnectConnection({"fromNode": fromNode, "fromPort": fromPort, "toNode": toNode, "toPort": toPort})
		RefreshSidebar()
		SetStatus("已删除连线。")
		return
	if _sourceKind != KIND_DIALOGUE:
		DisconnectConnection({"fromNode": fromNode, "fromPort": fromPort, "toNode": toNode, "toPort": toPort})
		return
	var _nodeId := str(_source.get("id", ""))
	var _nodes := AsDict(data.get("Nodes", {}))
	if _nodes.has(_nodeId):
		var _node := AsDict(_nodes[_nodeId])
		var _options := AsArray(_node.get("Options", []))
		if _options.is_empty():
			if _targetKind == KIND_DIALOGUE and IdText(_node.get("NextNodeId", null)) == _targetId:
				_node["NextNodeId"] = null
		else:
			var _optionIndex := fromPort
			if _optionIndex >= 0 and _optionIndex < _options.size():
				var _option := AsDict(_options[_optionIndex])
				if _targetKind == KIND_DIALOGUE and IdText(_option.get("NextNodeId", null)) == _targetId:
					_option["NextNodeId"] = null
				if _targetKind == KIND_TRIGGER and IdText(_option.get("TriggerEventId", null)) == _targetId:
					_option["TriggerEventId"] = null
	DisconnectConnection({"fromNode": fromNode, "fromPort": fromPort, "toNode": toNode, "toPort": toPort})
	RefreshSidebar()
	SetStatus("已删除连线。")


func PrunePort(fromNode: StringName, fromPort: int, keepKind: String, keepName: String) -> void:
	var _source := LookupNodeName(str(fromNode))
	var _sourceKind := str(_source.get("kind", ""))
	for _rawConn in graphEdit.get_connection_list():
		var _conn := AsDict(_rawConn)
		if str(_conn.get("fromNode", "")) != str(fromNode) or int(_conn.get("fromPort", -1)) != fromPort:
			continue
		var _targetName := str(_conn.get("toNode", ""))
		if _targetName == keepName:
			continue
		var _target := LookupNodeName(_targetName)
		var _kind := str(_target.get("kind", ""))
		if _sourceKind == KIND_TRIGGER:
			# 动作节点只有一个后继。
			DisconnectConnection(_conn)
		elif _kind == keepKind:
			# 一个选项最多接一个对话节点 + 一个动作节点。
			DisconnectConnection(_conn)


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
	var _info := LookupNodeName(str(node.name))
	if _info.is_empty():
		return
	selectedKind = str(_info.get("kind", ""))
	selectedId = str(_info.get("id", ""))
	selectedKeys[MakeKey(selectedKind, selectedId)] = true
	BuildSidebar()


func OnNodeDeselected(node: Node) -> void:
	if not (node is GraphNode):
		return
	var _info := LookupNodeName(str(node.name))
	if _info.is_empty():
		return
	var _key := MakeKey(str(_info.get("kind", "")), str(_info.get("id", "")))
	selectedKeys.erase(_key)
	if _key != MakeKey(selectedKind, selectedId):
		return
	if selectedKeys.is_empty():
		selectedKind = ""
		selectedId = ""
		ClearSidebar()
		return
	for _rawKey in selectedKeys.keys():
		var _remaining := str(_rawKey)
		selectedKind = KeyKind(_remaining)
		selectedId = KeyId(_remaining)
		BuildSidebar()
		return


func OnDeleteNodesRequest(nodes: Array) -> void:
	var _keys: Array = []
	for _rawName in nodes:
		var _info := LookupNodeName(str(_rawName))
		if not _info.is_empty():
			_keys.append(MakeKey(str(_info.get("kind", "")), str(_info.get("id", ""))))
	DeleteKeys(_keys)


func OnDeleteSelected() -> void:
	var _keys: Array = selectedKeys.keys()
	if _keys.is_empty() and not selectedId.is_empty():
		_keys.append(MakeKey(selectedKind, selectedId))
	DeleteKeys(_keys)


func DeleteKeys(keys: Array) -> void:
	if keys.is_empty():
		SetStatus("没有选中的节点。")
		return
	var _filtered: Array = []
	var _blockedRoot := false
	for _rawKey in keys:
		var _key := str(_rawKey)
		if KeyKind(_key) == KIND_TRIGGER and TriggerType(KeyId(_key)) == "root":
			_blockedRoot = true
			continue
		_filtered.append(_key)
	keys = _filtered
	if keys.is_empty():
		SetStatus("初始节点不能删除。")
		return
	var _nodes := AsDict(data.get("Nodes", {}))
	var _triggers := AsDict(data.get("EditorTriggers", {}))
	var _removedNodes: Array = []
	var _removedTriggers: Array = []
	for _rawKey in keys:
		var _key := str(_rawKey)
		var _kind := KeyKind(_key)
		var _id := KeyId(_key)
		match _kind:
			KIND_DIALOGUE:
				if _nodes.has(_id):
					_nodes.erase(_id)
					_removedNodes.append(_id)
			KIND_TRIGGER:
				if _triggers.has(_id):
					_triggers.erase(_id)
					_removedTriggers.append(_id)
	for _rawKey in _nodes.keys():
		var _node := AsDict(_nodes[_rawKey])
		if _removedNodes.has(IdText(_node.get("NextNodeId", null))):
			_node["NextNodeId"] = null
		for _entry in AsArray(_node.get("Options", [])):
			var _option := AsDict(_entry)
			if _removedNodes.has(IdText(_option.get("NextNodeId", null))):
				_option["NextNodeId"] = null
			if _removedTriggers.has(IdText(_option.get("TriggerEventId", null))):
				_option["TriggerEventId"] = null
	for _rawKey in _triggers.keys():
		var _trigger := AsDict(_triggers[_rawKey])
		if _removedNodes.has(IdText(_trigger.get("NextNodeId", null))):
			_trigger["NextNodeId"] = null
		if _removedTriggers.has(IdText(_trigger.get("NextTriggerId", null))):
			_trigger["NextTriggerId"] = null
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


func ClearSidebar() -> void:
	fSpeaker = null
	fText = null
	fPortrait = null
	fUitype = null
	fContinue = null
	fEnemies = null
	fLevel = null
	fRequire = null
	fMaxRounds = null
	fGold = null
	fItems = null
	fX = null
	fY = null
	fMode = null
	fTime = null
	fTurns = null
	fQuestId = null
	fLootBonus = null
	fPanelId = null
	fPanelArg = null
	fPanelArgBox = null
	fPanelExtra = {}
	fRewardsBox = null
	fRewardRows.clear()
	fConstraintsBox = null
	fConstraintRows.clear()
	fError = null
	fOptionRows.clear()
	optionsBox = null
	if propsBox == null:
		return
	for _child in propsBox.get_children():
		propsBox.remove_child(_child)
		_child.queue_free()


func RefreshSidebar() -> void:
	if selectedKind.is_empty() or propsBox == null:
		return
	BuildSidebar()


func BuildDialogueSidebar() -> void:
	var _nodes := AsDict(data.get("Nodes", {}))
	if not _nodes.has(selectedId):
		return
	var _node := AsDict(_nodes[selectedId])
	AddSection("对话节点")
	AddReadonly("节点编号", str(_node.get("Id", selectedId)))
	fSpeaker = AddLine("说话人", str(_node.get("SpeakerName", "")))
	fText = AddText("对话文本", str(_node.get("Text", "")), 90)
	var _portrait: Variant = _node.get("PortraitPath", null)
	fPortrait = AddLine("立绘", "" if _portrait == null else str(_portrait))
	fUitype = AddSpin("界面类型", int(_node.get("UIType", 0)), 0, 99, 1.0)
	AddSection("选项（每个选项一个输出口）")
	optionsBox = VBoxContainer.new()
	optionsBox.add_theme_constant_override("separation", 6)
	optionsBox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	propsBox.add_child(optionsBox)
	var _options := AsArray(_node.get("Options", []))
	if _options.is_empty():
		fContinue = AddLine("继续对话编号（可手填）", IdText(_node.get("NextNodeId", null)))
		var _hint := Label.new()
		_hint.text = "无选项时，输出口连线会自动设为继续对话。"
		_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_hint.add_theme_font_size_override("font_size", 12)
		_hint.modulate = Color(0.7, 0.8, 0.9)
		propsBox.add_child(_hint)
	else:
		for _entry in _options:
			AddOptionRow(AsDict(_entry))
	AddButton(propsBox, "添加选项", OnAddOption)
	AddButton(propsBox, "应用修改", OnApplyNode)
	fError = Label.new()
	fError.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fError.modulate = Color(1.0, 0.55, 0.45)
	propsBox.add_child(fError)


func AddOptionRow(option: Dictionary) -> void:
	var _box := VBoxContainer.new()
	_box.add_theme_constant_override("separation", 2)
	var _header := HBoxContainer.new()
	var _title := Label.new()
	_title.text = "选项 %d" % (fOptionRows.size() + 1)
	_header.add_child(_title)
	var _removeButton := Button.new()
	_removeButton.text = "删除"
	_removeButton.pressed.connect(OnRemoveOption.bind(_box))
	_header.add_child(_removeButton)
	_box.add_child(_header)
	var _textEdit := LineEdit.new()
	_textEdit.text = str(option.get("Text", ""))
	_textEdit.placeholder_text = "选项文字"
	_box.add_child(_textEdit)
	var _current := IdText(option.get("TriggerEventId", null))
	var _nextId := IdText(option.get("NextNodeId", null))
	var _nextLabel := Label.new()
	_nextLabel.text = "衔接对话：" + (_nextId if not _nextId.is_empty() else "（未连线）")
	_nextLabel.add_theme_font_size_override("font_size", 12)
	_nextLabel.modulate = Color(0.7, 0.85, 1.0)
	_box.add_child(_nextLabel)
	_box.add_child(HSeparator.new())
	var _parent := optionsBox if optionsBox != null else propsBox
	_parent.add_child(_box)
	fOptionRows.append({
		"box": _box,
		"text": _textEdit,
		"trigger": null if _current.is_empty() else _current,
		"next": null if _nextId.is_empty() else _nextId,
	})


func OnAddOption() -> void:
	AddOptionRow({"Text": "", "NextNodeId": null, "TriggerEventId": null})


func OnRemoveOption(box: Node) -> void:
	for _i in range(fOptionRows.size() - 1, -1, -1):
		if AsDict(fOptionRows[_i]).get("box") == box:
			fOptionRows.remove_at(_i)
			break
	if box.get_parent() != null:
		box.get_parent().remove_child(box)
	box.queue_free()
	for _i in range(fOptionRows.size()):
		var _rowBox := AsDict(fOptionRows[_i]).get("box") as VBoxContainer
		if _rowBox == null or _rowBox.get_child_count() == 0:
			continue
		var _header := _rowBox.get_child(0) as HBoxContainer
		if _header != null and _header.get_child_count() > 0:
			(_header.get_child(0) as Label).text = "选项 %d" % (_i + 1)


func AddRewardRow(reward: Dictionary) -> void:
	AddValueRow(reward, STORE_SCRIPT.REWARD_TYPES, fRewardsBox, fRewardRows, true, false)


func AddConstraintRow(constraint: Dictionary) -> void:
	AddValueRow(constraint, STORE_SCRIPT.CONSTRAINT_TYPES, fConstraintsBox, fConstraintRows, false, true)


func AddValueRow(data: Dictionary, types: Array, container: VBoxContainer, rowsArray: Array, withItemCount: bool, constraintStyle: bool) -> void:
	var _defaultType := str(types[0]) if not types.is_empty() else "gold"
	var _row := {
		"type": str(data.get("Type", _defaultType)).strip_edges().to_lower(),
		"id": IdText(data.get("Id", null)),
		"value": maxi(1, int(data.get("Value", 1))),
		"withItemCount": withItemCount,
		"constraintStyle": constraintStyle,
	}
	if not types.has(_row["type"]):
		_row["type"] = _defaultType
	var _box := VBoxContainer.new()
	_box.add_theme_constant_override("separation", 2)
	var _head := HBoxContainer.new()
	var _typePicker := OptionButton.new()
	_typePicker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for _key in types:
		var _itemIndex := _typePicker.item_count
		_typePicker.add_item(TypeLabel(str(_key), constraintStyle), _itemIndex)
		_typePicker.set_item_metadata(_itemIndex, str(_key))
		if str(_key) == str(_row["type"]):
			_typePicker.select(_itemIndex)
	_typePicker.item_selected.connect(OnValueTypeChanged.bind(_row))
	_head.add_child(_typePicker)
	var _removeButton := Button.new()
	_removeButton.text = "删除"
	_removeButton.pressed.connect(OnRemoveValueRow.bind(_row, rowsArray))
	_head.add_child(_removeButton)
	_box.add_child(_head)
	var _valueHost := VBoxContainer.new()
	_box.add_child(_valueHost)
	_box.add_child(HSeparator.new())
	_row["box"] = _box
	_row["typePicker"] = _typePicker
	_row["valueHost"] = _valueHost
	container.add_child(_box)
	rowsArray.append(_row)
	RebuildValueRow(_row)


func RebuildValueRow(row: Dictionary) -> void:
	var _host := row.get("valueHost") as VBoxContainer
	if _host == null:
		return
	for _child in _host.get_children():
		_host.remove_child(_child)
		_child.queue_free()
	row["pickButton"] = null
	var _typeText := str(row.get("type", ""))
	if ValueHasTable(_typeText):
		var _constraintStyle := bool(row.get("constraintStyle", false))
		var _pickLabel := Label.new()
		_pickLabel.text = "选择" + TypeLabel(_typeText, _constraintStyle)
		_pickLabel.add_theme_font_size_override("font_size", 12)
		_host.add_child(_pickLabel)
		var _pickButton := Button.new()
		_pickButton.alignment = HORIZONTAL_ALIGNMENT_LEFT
		_pickButton.text = PickDisplayText(_typeText, str(row.get("id", "")))
		_pickButton.pressed.connect(OnValuePickPressed.bind(row, _pickButton))
		_host.add_child(_pickButton)
		row["pickButton"] = _pickButton
	if ValueIsNumeric(_typeText) or (bool(row.get("withItemCount", false)) and _typeText == "item"):
		var _valueLabel := Label.new()
		_valueLabel.text = "数量" if _typeText == "item" else "数值"
		_valueLabel.add_theme_font_size_override("font_size", 12)
		_host.add_child(_valueLabel)
		var _valueSpin := SpinBox.new()
		_valueSpin.min_value = 1
		_valueSpin.max_value = 999999
		_valueSpin.step = 1.0
		_valueSpin.value = maxi(1, int(row.get("value", 1)))
		row["value"] = int(_valueSpin.value)
		_valueSpin.value_changed.connect(func(value: float) -> void:
			row["value"] = int(value))
		_host.add_child(_valueSpin)


func TypeLabel(typeText: String, constraintStyle: bool = false) -> String:
	if constraintStyle and STORE_SCRIPT.CONSTRAINT_LABELS.has(typeText):
		return str(STORE_SCRIPT.CONSTRAINT_LABELS[typeText])
	if STORE_SCRIPT.REWARD_LABELS.has(typeText):
		return str(STORE_SCRIPT.REWARD_LABELS[typeText])
	if STORE_SCRIPT.CONSTRAINT_LABELS.has(typeText):
		return str(STORE_SCRIPT.CONSTRAINT_LABELS[typeText])
	return typeText


func ValueIsNumeric(typeText: String) -> bool:
	return STORE_SCRIPT.REWARD_NUMERIC.has(typeText) or STORE_SCRIPT.CONSTRAINT_NUMERIC.has(typeText)


func ValueHasTable(typeText: String) -> bool:
	return STORE_SCRIPT.REWARD_TABLES.has(typeText) or STORE_SCRIPT.CONSTRAINT_TABLES.has(typeText)


func OnValueTypeChanged(index: int, row: Dictionary) -> void:
	var _picker := row.get("typePicker") as OptionButton
	if _picker == null:
		return
	row["type"] = str(_picker.get_item_metadata(index))
	row["id"] = ""
	row["value"] = 1
	RebuildValueRow(row)


func OnAddReward() -> void:
	if fRewardsBox == null:
		return
	AddRewardRow({"Type": "gold", "Value": 1})


func OnAddConstraint() -> void:
	if fConstraintsBox == null:
		return
	AddConstraintRow({"Type": "level", "Value": 1})


func OnRemoveValueRow(row: Dictionary, rowsArray: Array) -> void:
	for _i in range(rowsArray.size() - 1, -1, -1):
		if is_same(rowsArray[_i], row):
			rowsArray.remove_at(_i)
			break
	var _box := row.get("box") as VBoxContainer
	if _box != null:
		if _box.get_parent() != null:
			_box.get_parent().remove_child(_box)
		_box.queue_free()


func OnValuePickPressed(row: Dictionary, button: Button) -> void:
	pickRow = row
	var _kind := str(row.get("type", ""))
	pickTitle.text = "选择" + TypeLabel(_kind, bool(row.get("constraintStyle", false)))
	pickSearch.text = ""
	FillPickList("")
	pickPopup.reset_size()
	pickPopup.popup(Rect2i(Vector2i(button.get_screen_position()), Vector2i(380, 460)))


func OnRewardPickSearch(text: String) -> void:
	FillPickList(text)


func FillPickList(filterText: String) -> void:
	pickList.clear()
	var _kind := str(pickRow.get("type", ""))
	var _needle := filterText.strip_edges().to_lower()
	for _entry in DataTable(_kind):
		var _data := AsDict(_entry)
		var _id := TableId(_data.get("tag", _data.get("id", "")))
		var _displayName := str(_data.get("name", ""))
		if not _needle.is_empty() and not (_id.to_lower().contains(_needle) or _displayName.to_lower().contains(_needle)):
			continue
		var _index := pickList.add_item("%s（%s）" % [_displayName, _id] if not _displayName.is_empty() else _id)
		pickList.set_item_metadata(_index, _id)
	if pickList.item_count > 0:
		pickList.select(0)


func TableId(value: Variant) -> String:
	if value is float and is_equal_approx(value, round(value)):
		return str(int(value))
	return str(value)


func OnRewardPickSelected(index: int) -> void:
	var _id := str(pickList.get_item_metadata(index))
	if pickRow.is_empty() or _id.is_empty():
		return
	pickRow["id"] = _id
	var _button := pickRow.get("pickButton") as Button
	if _button != null:
		_button.text = PickDisplayText(str(pickRow.get("type", "")), _id)
	pickPopup.hide()


func PickDisplayText(kind: String, id: String) -> String:
	if id.is_empty():
		return "（未选择）"
	var _displayName := DataEntryName(kind, id)
	return id if _displayName == id else "%s（%s）" % [_displayName, id]


func DataEntryName(kind: String, id: String) -> String:
	for _entry in DataTable(kind):
		var _data := AsDict(_entry)
		if TableId(_data.get("tag", _data.get("id", ""))) == id:
			var _displayName := str(_data.get("name", ""))
			return _displayName if not _displayName.is_empty() else id
	return id


func DataTable(kind: String) -> Array:
	var _tableName := str(STORE_SCRIPT.REWARD_TABLES.get(kind, STORE_SCRIPT.CONSTRAINT_TABLES.get(kind, "")))
	if _tableName.is_empty():
		return []
	if rewardTables.has(_tableName):
		return rewardTables[_tableName]
	var _rows: Array = []
	var _path := "res://Assets/Config/data/%s.json" % _tableName
	if FileAccess.file_exists(_path):
		var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(_path))
		if _parsed is Array:
			_rows = _parsed
	rewardTables[_tableName] = _rows
	return _rows


## 面板参数候选表：与数据编辑器共用同一份 data（事件编辑器只读）。
func PanelRows(tableName: String) -> Array:
	if rewardTables.has(tableName):
		return rewardTables[tableName]
	var _rows: Array = []
	var _path := "res://Assets/Config/data/%s.json" % tableName
	if FileAccess.file_exists(_path):
		var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(_path))
		if _parsed is Array:
			_rows = _parsed
	rewardTables[tableName] = _rows
	return _rows


## 一条候选：key 是写进 PanelArgs 的值（与运行时查表键一致），label 给下拉显示。
func PanelArgOptions(def: Dictionary) -> Array:
	var _keyField := str(def.get("keyField", "tagOrName"))
	var _out: Array = []
	for _raw in PanelRows(str(def.get("table", ""))):
		var _row := AsDict(_raw)
		var _key := ""
		if _keyField == "id":
			_key = str(_row.get("id", "")).strip_edges()
		else:
			_key = str(_row.get("tag", "")).strip_edges()
			if _key.is_empty():
				_key = str(_row.get("name", "")).strip_edges()
		if _key.is_empty():
			continue
		var _label := str(_row.get("name", "")).strip_edges()
		if _label.is_empty() or _label == _key:
			_label = _key
		else:
			_label = "%s（%s）" % [_label, _key]
		_out.append({"key": _key, "label": _label})
	return _out


## 面板参数行：按当前面板编号重建参数下拉；未知面板保持原参数不动。
func FillPanelArgRow(currentArgs: Dictionary) -> void:
	fPanelArg = null
	if fPanelArgBox == null:
		return
	for _child in fPanelArgBox.get_children():
		fPanelArgBox.remove_child(_child)
		_child.queue_free()
	var _panelId := ""
	if fPanelId != null and fPanelId.selected >= 0:
		_panelId = str(fPanelId.get_item_metadata(fPanelId.selected))
	if not PANEL_DEFS.has(_panelId):
		var _note := Label.new()
		_note.text = "未知面板：原参数保持不变，应用时不会改 PanelArgs。"
		_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_note.add_theme_font_size_override("font_size", 12)
		_note.modulate = Color(0.7, 0.8, 0.9)
		fPanelArgBox.add_child(_note)
		return
	var _def: Dictionary = PANEL_DEFS[_panelId]
	var _argKey := str(_def.get("argKey", ""))
	var _argLabel := Label.new()
	_argLabel.text = "选择" + str(_def.get("label", _panelId))
	_argLabel.add_theme_font_size_override("font_size", 13)
	fPanelArgBox.add_child(_argLabel)
	var _picker := OptionButton.new()
	var _emptyIndex := _picker.item_count
	_picker.add_item("（空）", _emptyIndex)
	_picker.set_item_metadata(_emptyIndex, "")
	var _currentValue := str(currentArgs.get(_argKey, "")).strip_edges()
	var _found := _currentValue.is_empty()
	for _option in PanelArgOptions(_def):
		var _optionIndex := _picker.item_count
		_picker.add_item(str(_option["label"]), _optionIndex)
		_picker.set_item_metadata(_optionIndex, str(_option["key"]))
		if not _found and str(_option["key"]) == _currentValue:
			_picker.select(_optionIndex)
			_found = true
	if not _found:
		var _legacyIndex := _picker.item_count
		_picker.add_item(_currentValue + "（表中不存在）", _legacyIndex)
		_picker.set_item_metadata(_legacyIndex, _currentValue)
		_picker.select(_legacyIndex)
	elif _currentValue.is_empty():
		_picker.select(0)
	fPanelArg = _picker
	fPanelArgBox.add_child(_picker)
	if not fPanelExtra.is_empty():
		var _extraParts: Array = []
		for _extraKey in fPanelExtra.keys():
			_extraParts.append("%s=%s" % [str(_extraKey), str(fPanelExtra[_extraKey])])
		var _extraNote := Label.new()
		_extraNote.text = "其他参数（保留）：" + "、".join(_extraParts)
		_extraNote.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_extraNote.add_theme_font_size_override("font_size", 11)
		_extraNote.modulate = Color(0.6, 0.6, 0.6)
		fPanelArgBox.add_child(_extraNote)


func CollectValueRows(rowsSource: Array, numericTypes: Array, withItemCount: bool) -> Array:
	var _rows: Array = []
	for _rawRow in rowsSource:
		var _row := AsDict(_rawRow)
		var _typeText := str(_row.get("type", ""))
		var _out := {"Type": _typeText}
		if numericTypes.has(_typeText):
			_out["Value"] = maxi(1, int(_row.get("value", 1)))
		else:
			var _id := str(_row.get("id", "")).strip_edges()
			_out["Id"] = null if _id.is_empty() else _id
			if withItemCount and _typeText == "item":
				_out["Value"] = maxi(1, int(_row.get("value", 1)))
		_rows.append(_out)
	return _rows


func CollectRewardRows() -> Array:
	return CollectValueRows(fRewardRows, STORE_SCRIPT.REWARD_NUMERIC, true)


func CollectConstraintRows() -> Array:
	return CollectValueRows(fConstraintRows, STORE_SCRIPT.CONSTRAINT_NUMERIC, false)


func BuildTriggerSidebar() -> void:
	var _triggers := AsDict(data.get("EditorTriggers", {}))
	if not _triggers.has(selectedId):
		return
	var _trigger := AsDict(_triggers[selectedId])
	var _typeText := str(_trigger.get("Type", ""))
	AddSection(STORE_SCRIPT.TriggerTypeName(_typeText) + "节点")
	AddReadonly("节点编号", str(_trigger.get("Id", selectedId)))
	AddReadonly("名称", str(_trigger.get("Name", "")))
	var _typeLabel := Label.new()
	_typeLabel.text = "类型：" + (STORE_SCRIPT.TriggerTypeName(_typeText) if not _typeText.is_empty() else "（未设置）")
	_typeLabel.add_theme_font_size_override("font_size", 13)
	_typeLabel.modulate = Color(0.75, 0.85, 0.95)
	propsBox.add_child(_typeLabel)
	var _nextNode := IdText(_trigger.get("NextNodeId", null))
	var _nextTrigger := IdText(_trigger.get("NextTriggerId", null))
	var _nextText := "（未连线）"
	if not _nextNode.is_empty():
		_nextText = "对话 " + _nextNode
	elif not _nextTrigger.is_empty():
		_nextText = "动作 " + _nextTrigger
	var _nextLabel := Label.new()
	_nextLabel.text = "下一步：" + _nextText
	_nextLabel.add_theme_font_size_override("font_size", 12)
	_nextLabel.modulate = Color(0.7, 0.85, 1.0)
	propsBox.add_child(_nextLabel)
	match _typeText:
		"battle":
			var _names: Array = []
			for _entry in AsArray(_trigger.get("Enemies", [])):
				_names.append(str(_entry))
			fEnemies = AddLine("敌人（逗号分隔）", ", ".join(_names))
			fLevel = AddSpin("等级", int(_trigger.get("Level", 1)), 1, 99, 1.0)
			# 胜利条件（Require）：空 = 不要求；必须胜利/失败/超时 → 战斗结束按统一结局 outcome 匹配。
			# 选"必须超时"时配合下面的回合上限用（打满 N 回合 = 超时）。
			var _requireLabel := Label.new()
			_requireLabel.text = "胜利条件（战斗结局匹配）"
			_requireLabel.add_theme_font_size_override("font_size", 13)
			propsBox.add_child(_requireLabel)
			fRequire = OptionButton.new()
			for _pair in [["不要求", ""], ["必须胜利", "victory"], ["必须失败", "defeat"], ["必须超时", "timeout"]]:
				var _pairIndex := fRequire.item_count
				fRequire.add_item(str(_pair[0]), _pairIndex)
				fRequire.set_item_metadata(_pairIndex, str(_pair[1]))
			var _wantedRequire := str(_trigger.get("Require", ""))
			for _i in fRequire.item_count:
				if str(fRequire.get_item_metadata(_i)) == _wantedRequire:
					fRequire.select(_i)
					break
			propsBox.add_child(fRequire)
			fMaxRounds = AddSpin("回合上限（0 = 不限）", int(_trigger.get("MaxRounds", 0)), 0, 999, 1.0)
			fGold = AddSpin("金币", int(_trigger.get("Gold", 0)), 0, 999999, 1.0)
			fItems = AddText("物品（每行 编号,数量）", ItemsText(AsArray(_trigger.get("Items", []))), 70)
		"reward":
			var _hint := Label.new()
			_hint.text = "一个奖励节点可以包含多条奖励，每条独立选择类型。"
			_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_hint.add_theme_font_size_override("font_size", 12)
			_hint.modulate = Color(0.7, 0.8, 0.9)
			propsBox.add_child(_hint)
			fRewardsBox = VBoxContainer.new()
			fRewardsBox.add_theme_constant_override("separation", 6)
			fRewardsBox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			propsBox.add_child(fRewardsBox)
			for _entry in AsArray(_trigger.get("Rewards", [])):
				AddRewardRow(AsDict(_entry))
			AddButton(propsBox, "添加奖励", OnAddReward)
		"constraint":
			var _hint := Label.new()
			_hint.text = "触发本次事件前必须满足以下条件；每条独立选择类型。"
			_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_hint.add_theme_font_size_override("font_size", 12)
			_hint.modulate = Color(0.7, 0.8, 0.9)
			propsBox.add_child(_hint)
			fConstraintsBox = VBoxContainer.new()
			fConstraintsBox.add_theme_constant_override("separation", 6)
			fConstraintsBox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			propsBox.add_child(fConstraintsBox)
			for _entry in AsArray(_trigger.get("Constraints", [])):
				AddConstraintRow(AsDict(_entry))
			AddButton(propsBox, "添加约束", OnAddConstraint)
		"root":
			var _hint := Label.new()
			_hint.text = "事件从初始节点开始；下面每条约束都满足后才沿连线继续。"
			_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_hint.add_theme_font_size_override("font_size", 12)
			_hint.modulate = Color(0.7, 0.8, 0.9)
			propsBox.add_child(_hint)
			fConstraintsBox = VBoxContainer.new()
			fConstraintsBox.add_theme_constant_override("separation", 6)
			fConstraintsBox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			propsBox.add_child(fConstraintsBox)
			for _entry in AsArray(_trigger.get("Constraints", [])):
				AddConstraintRow(AsDict(_entry))
			AddButton(propsBox, "添加约束", OnAddConstraint)
		"teleport":
			var _hint := Label.new()
			_hint.text = "传送到当前地图的指定格（1 起，与地图预览的编号一致）。"
			_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_hint.add_theme_font_size_override("font_size", 12)
			_hint.modulate = Color(0.7, 0.8, 0.9)
			propsBox.add_child(_hint)
			var _xyRow := HBoxContainer.new()
			_xyRow.add_theme_constant_override("h_separation", 10)
			fX = AddInlineSpin(_xyRow, "目标格横坐标", int(_trigger.get("X", 1)), 9999)
			fY = AddInlineSpin(_xyRow, "目标格纵坐标", int(_trigger.get("Y", 1)), 9999)
			propsBox.add_child(_xyRow)
		"imprison":
			var _hint := Label.new()
			_hint.text = "对触发本次事件角色生效：禁锢期间玩家无法控制该角色。"
			_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_hint.add_theme_font_size_override("font_size", 12)
			_hint.modulate = Color(0.7, 0.8, 0.9)
			propsBox.add_child(_hint)
			var _modeLabel := Label.new()
			_modeLabel.text = "禁锢方式"
			_modeLabel.add_theme_font_size_override("font_size", 13)
			propsBox.add_child(_modeLabel)
			fMode = OptionButton.new()
			fMode.add_item("按时间（秒）", 0)
			fMode.add_item("按回合（探索动作）", 1)
			fMode.set_item_metadata(0, "time")
			fMode.set_item_metadata(1, "turn")
			var _currentMode := str(_trigger.get("Mode", "time")).strip_edges().to_lower()
			fMode.select(1 if _currentMode == "turn" else 0)
			propsBox.add_child(fMode)
			var _timeBox := VBoxContainer.new()
			_timeBox.add_theme_constant_override("separation", 2)
			var _timeLabel := Label.new()
			_timeLabel.text = "时间（秒）"
			_timeLabel.add_theme_font_size_override("font_size", 13)
			_timeBox.add_child(_timeLabel)
			fTime = SpinBox.new()
			fTime.min_value = 1
			fTime.max_value = 99999
			fTime.step = 1.0
			fTime.value = int(_trigger.get("Time", 10))
			_timeBox.add_child(fTime)
			propsBox.add_child(_timeBox)
			var _turnsBox := VBoxContainer.new()
			_turnsBox.add_theme_constant_override("separation", 2)
			var _turnsLabel := Label.new()
			_turnsLabel.text = "回合数（探索动作）"
			_turnsLabel.add_theme_font_size_override("font_size", 13)
			_turnsBox.add_child(_turnsLabel)
			fTurns = SpinBox.new()
			fTurns.min_value = 1
			fTurns.max_value = 9999
			fTurns.step = 1.0
			fTurns.value = int(_trigger.get("Turns", 1))
			_turnsBox.add_child(fTurns)
			propsBox.add_child(_turnsBox)
			var _turnMode := _currentMode == "turn"
			_timeBox.visible = not _turnMode
			_turnsBox.visible = _turnMode
			fMode.item_selected.connect(func(_index: int) -> void:
				var _useTurn := str(fMode.get_item_metadata(fMode.selected)) == "turn"
				_timeBox.visible = not _useTurn
				_turnsBox.visible = _useTurn)
		"quest":
			var _hint := Label.new()
			_hint.text = "触发后接取该编号对应的任务；任务名称用上面的名称字段填写。"
			_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_hint.add_theme_font_size_override("font_size", 12)
			_hint.modulate = Color(0.7, 0.8, 0.9)
			propsBox.add_child(_hint)
			fQuestId = AddLine("任务编号", str(_trigger.get("QuestId", "")))
			var _bonusLabel := Label.new()
			_bonusLabel.text = "任务期间材料爆率倍率：默认 2 倍，最低 1 倍（正常），上限不限；只作用于该任务 collect 目标材料"
			_bonusLabel.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_bonusLabel.add_theme_font_size_override("font_size", 13)
			propsBox.add_child(_bonusLabel)
			fLootBonus = AddLine("材料爆率倍率（默认 2，最低 1，上限不限）",
				str(snappedf(float(_trigger.get("LootBonus", 2.0)), 0.1)))
		"panel":
			var _panelHint := Label.new()
			_panelHint.text = "打开一个功能面板；面板编号与参数都从下拉选择。商店 / 传授 / 门类的候选来自数据编辑器里的对应表。"
			_panelHint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_panelHint.add_theme_font_size_override("font_size", 12)
			_panelHint.modulate = Color(0.7, 0.8, 0.9)
			propsBox.add_child(_panelHint)
			var _panelLabel := Label.new()
			_panelLabel.text = "面板编号"
			_panelLabel.add_theme_font_size_override("font_size", 13)
			propsBox.add_child(_panelLabel)
			fPanelId = OptionButton.new()
			var _emptyIndex := fPanelId.item_count
			fPanelId.add_item("（未选择）", _emptyIndex)
			fPanelId.set_item_metadata(_emptyIndex, "")
			for _defId in PANEL_DEFS.keys():
				var _itemIndex := fPanelId.item_count
				fPanelId.add_item("%s（%s）" % [str(PANEL_DEFS[_defId]["label"]), str(_defId)], _itemIndex)
				fPanelId.set_item_metadata(_itemIndex, str(_defId))
			var _currentPanel := str(_trigger.get("PanelId", "")).strip_edges()
			var _panelMatched := false
			for _i in fPanelId.item_count:
				if str(fPanelId.get_item_metadata(_i)) == _currentPanel:
					fPanelId.select(_i)
					_panelMatched = true
					break
			if not _panelMatched:
				var _legacyIndex := fPanelId.item_count
				fPanelId.add_item(_currentPanel + "（未知面板，保留原参数）", _legacyIndex)
				fPanelId.set_item_metadata(_legacyIndex, _currentPanel)
				fPanelId.select(_legacyIndex)
			propsBox.add_child(fPanelId)
			var _panelArgs := AsDict(_trigger.get("PanelArgs", {}))
			fPanelExtra = _panelArgs.duplicate(true)
			for _defValue in PANEL_DEFS.values():
				fPanelExtra.erase(str((_defValue as Dictionary).get("argKey", "")))
			fPanelArgBox = VBoxContainer.new()
			fPanelArgBox.add_theme_constant_override("separation", 4)
			propsBox.add_child(fPanelArgBox)
			FillPanelArgRow(_panelArgs)
			fPanelId.item_selected.connect(func(_index: int) -> void:
				FillPanelArgRow(_panelArgs))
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


func ApplyDialogue() -> void:
	var _nodes := AsDict(data.get("Nodes", {}))
	if not _nodes.has(selectedId):
		return
	var _node := AsDict(_nodes[selectedId])
	_node["SpeakerName"] = fSpeaker.text.strip_edges() if fSpeaker != null else ""
	_node["Text"] = fText.text if fText != null else ""
	var _portrait := fPortrait.text.strip_edges() if fPortrait != null else ""
	_node["PortraitPath"] = null if _portrait.is_empty() else _portrait
	_node["UIType"] = int(fUitype.value) if fUitype != null else 0
	var _options: Array = []
	for _rawRow in fOptionRows:
		var _row := AsDict(_rawRow)
		var _textEdit := _row.get("text") as LineEdit
		var _option := {
			"Text": _textEdit.text.strip_edges() if _textEdit != null else "",
			"NextNodeId": _row.get("next", null),
			"TriggerEventId": _row.get("trigger", null),
		}
		_options.append(_option)
	_node["Options"] = _options
	if _options.is_empty():
		var _continueText := fContinue.text.strip_edges() if fContinue != null else ""
		_node["NextNodeId"] = null if _continueText.is_empty() else _continueText
	else:
		_node["NextNodeId"] = null
	RebuildGraph()
	SelectKey(KIND_DIALOGUE, selectedId)
	SetStatus("对话节点已更新：" + selectedId)


func ApplyTrigger() -> void:
	var _triggers := AsDict(data.get("EditorTriggers", {}))
	if not _triggers.has(selectedId):
		return
	var _trigger := AsDict(_triggers[selectedId])
	match str(_trigger.get("Type", "")):
		"battle":
			_trigger["Gold"] = int(fGold.value) if fGold != null else 0
			_trigger["Items"] = ParseItems(fItems.text) if fItems != null else []
			_trigger["Enemies"] = ParseEnemies(fEnemies.text) if fEnemies != null else []
			_trigger["Level"] = int(fLevel.value) if fLevel != null else 1
			_trigger["Require"] = str(fRequire.get_item_metadata(fRequire.selected)) \
				if fRequire != null and fRequire.selected >= 0 else ""
			_trigger["MaxRounds"] = int(fMaxRounds.value) if fMaxRounds != null else 0
		"reward":
			_trigger["Rewards"] = CollectRewardRows()
		"teleport":
			_trigger["X"] = int(fX.value) if fX != null else 1
			_trigger["Y"] = int(fY.value) if fY != null else 1
		"imprison":
			var _turnMode := fMode != null and str(fMode.get_item_metadata(fMode.selected)) == "turn"
			_trigger["Mode"] = "turn" if _turnMode else "time"
			_trigger["Time"] = int(fTime.value) if fTime != null else 10
			_trigger["Turns"] = int(fTurns.value) if fTurns != null else 1
		"constraint":
			_trigger["Constraints"] = CollectConstraintRows()
		"root":
			_trigger["Constraints"] = CollectConstraintRows()
		"quest":
			_trigger["QuestId"] = fQuestId.text.strip_edges() if fQuestId != null else ""
			var _bonusText := fLootBonus.text.strip_edges() if fLootBonus != null else ""
			var _bonusValue := 2.0
			if not _bonusText.is_empty():
				if not _bonusText.is_valid_float():
					SetFieldError("材料爆率倍率必须是数字")
					return
				_bonusValue = float(_bonusText)
			if _bonusValue < 1.0:
				SetFieldError("材料爆率倍率最低 1 倍（正常值），上限不限")
				return
			_trigger["LootBonus"] = snappedf(_bonusValue, 0.1)
		"panel":
			var _panelId := ""
			if fPanelId != null and fPanelId.selected >= 0:
				_panelId = str(fPanelId.get_item_metadata(fPanelId.selected))
			_trigger["PanelId"] = _panelId
			if PANEL_DEFS.has(_panelId):
				var _argKey := str((PANEL_DEFS[_panelId] as Dictionary).get("argKey", ""))
				var _panelArgs: Dictionary = fPanelExtra.duplicate(true)
				var _picked := ""
				if fPanelArg != null and fPanelArg.selected >= 0:
					_picked = str(fPanelArg.get_item_metadata(fPanelArg.selected))
				if not _picked.is_empty():
					_panelArgs[_argKey] = _picked
				_trigger["PanelArgs"] = _panelArgs
	RebuildGraph()
	SelectKey(KIND_TRIGGER, selectedId)
	SetStatus("触发节点已更新：" + selectedId)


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


func OnNewConfirmed() -> void:
	var _tag := newTagEdit.text.strip_edges()
	if _tag.is_empty():
		_tag = DefaultTag()
	SetGraphData(store.NewDialogue(_tag), "")
	SetStatus("已新建事件图：" + _tag)


func DefaultTag() -> String:
	var _index := 1
	while FileAccess.file_exists(DIALOGUE_DIR + "/npc_%d.json" % _index):
		_index += 1
	return "npc_%d" % _index


func OnOpenPressed() -> void:
	if openDialog == null:
		return
	openDialog.current_dir = DIALOGUE_DIR
	openDialog.popup_centered_ratio(0.65)


func OnOpenFileSelected(filePath: String) -> void:
	var _normalized := filePath.replace("\\", "/")
	var _data: Dictionary = store.LoadFile(_normalized)
	if _data.is_empty():
		ShowMessage("打开失败：" + _normalized)
		return
	SetGraphData(_data, _normalized)
	SetStatus("已打开：" + _normalized)


func OnSave() -> void:
	if filePath.is_empty():
		var _tag := CurrentTag()
		filePath = DIALOGUE_DIR + "/" + SafeFileName(_tag) + ".json"
	WriteFile(filePath)


func OnSaveAs() -> void:
	if saveDialog == null:
		return
	saveDialog.current_dir = DIALOGUE_DIR
	saveDialog.current_file = SafeFileName(CurrentTag()) + ".json"
	saveDialog.popup_centered_ratio(0.65)


func OnSaveFileSelected(filePath: String) -> void:
	WriteFile(filePath)


func WriteFile(filePath: String) -> void:
	var _normalized := filePath.replace("\\", "/")
	if not _normalized.begins_with(DIALOGUE_DIR + "/"):
		ShowMessage("只能保存到事件数据目录。")
		return
	if not _normalized.to_lower().ends_with(".json"):
		_normalized += ".json"
	SyncPositions()
	var _tag := CurrentTag()
	tagEdit.text = _tag
	data["Tag"] = _tag
	if str(data.get("StartNodeId", "")).is_empty():
		var _nodes := AsDict(data.get("Nodes", {}))
		if not _nodes.is_empty():
			data["StartNodeId"] = str(_nodes.keys()[0])
	var _saved := bool(store.SaveFile(_normalized, data))
	if not _saved:
		ShowMessage("保存失败：" + _normalized)
		return
	filePath = _normalized
	UpdateFileLabel()
	var _issues: Array = store.Validate(data)
	if _issues.is_empty():
		SetStatus("已保存：" + _normalized)
	else:
		SetStatus("已保存，但有 %d 个校验问题。" % _issues.size())
		ShowMessage("已保存：\n%s\n\n校验发现 %d 个问题：\n%s" % [_normalized, _issues.size(), "\n".join(_issues)])


func OnValidate() -> void:
	SyncPositions()
	var _issues: Array = store.Validate(data)
	if _issues.is_empty():
		SetStatus("校验通过。")
		ShowMessage("校验通过：节点 %d 个，动作 %d 个。" % [
			AsDict(data.get("Nodes", {})).size(),
			AsDict(data.get("EditorTriggers", {})).size(),
		])
	else:
		SetStatus("校验发现 %d 个问题。" % _issues.size())
		ShowMessage("校验发现 %d 个问题：\n%s" % [_issues.size(), "\n".join(_issues)])


func CurrentTag() -> String:
	var _tag := tagEdit.text.strip_edges() if tagEdit != null else ""
	if _tag.is_empty():
		_tag = str(data.get("Tag", "")).strip_edges()
	if _tag.is_empty():
		_tag = "npc1"
	return _tag


func OnTagChanged(newText: String) -> void:
	if data.is_empty():
		return
	data["Tag"] = newText.strip_edges()
	UpdateFileLabel()


func UpdateFileLabel() -> void:
	if fileLabel == null:
		return
	var _pathText := filePath if not filePath.is_empty() else "（未保存）"
	fileLabel.text = "文件：%s\n标签：%s    起始：%s" % [
		_pathText,
		str(data.get("Tag", "")),
		str(data.get("StartNodeId", "")),
	]


func ShowMessage(text: String) -> void:
	if message == null:
		return
	message.dialog_text = text
	message.popup_centered(Vector2i(540, 300))


func SetStatus(text: String) -> void:
	if status != null:
		status.text = text


# ------------------------------------------------------------------ 添加节点

func OnAddNode() -> void:
	if addTypePicker == null:
		return
	var _index := addTypePicker.selected
	if _index < 0 or _index >= ADD_TYPES.size():
		return
	CreateNode(str(ADD_TYPES[_index]), NextFreePos())


func OnGraphPopupRequest(atPosition: Vector2) -> void:
	popupGraphPos = (atPosition + graphEdit.scroll_offset) / graphEdit.zoom
	addMenu.reset_size()
	addMenu.popup(Rect2i(Vector2i(graphEdit.get_screen_position() + atPosition), Vector2i.ZERO))


func OnAddMenuId(id: int) -> void:
	if id < 0 or id >= ADD_TYPES.size():
		return
	CreateNode(str(ADD_TYPES[id]), popupGraphPos)


func CreateNode(addType: String, graphPos: Vector2) -> void:
	var _pos := graphPos
	var _position := [int(round(_pos.x)), int(round(_pos.y))]
	var _kind := ""
	var _newId := ""
	if addType == "dialogue":
		_newId = str(store.NextId(data, "n"))
		var _nodes := AsDict(data.get("Nodes", {}))
		data["Nodes"] = _nodes
		_nodes[_newId] = store.NewDialogueNode(_newId, _position, "角色", "新的对话")
		_kind = KIND_DIALOGUE
	else:
		_newId = str(store.NextId(data, "t"))
		var _triggers := AsDict(data.get("EditorTriggers", {}))
		data["EditorTriggers"] = _triggers
		_triggers[_newId] = store.NewTrigger(_newId, addType, "", _position)
		_kind = KIND_TRIGGER
	if _kind == KIND_DIALOGUE:
		var _startId := str(data.get("StartNodeId", ""))
		if _startId.is_empty() or not AsDict(data.get("Nodes", {})).has(_startId):
			data["StartNodeId"] = _newId
	RebuildGraph()
	SelectKey(_kind, _newId)
	SetStatus("已添加节点 " + _newId)


func SelectKey(kind: String, id: String) -> void:
	selectedKind = kind
	selectedId = id
	selectedKeys.clear()
	var _key := MakeKey(kind, id)
	if keyToName.has(_key):
		selectedKeys[_key] = true
		var _graphNode := graphEdit.get_node_or_null(NodePath(str(keyToName[_key])))
		if _graphNode is GraphNode:
			(_graphNode as GraphNode).selected = true
	BuildSidebar()


func NextFreePos() -> Vector2:
	var _count := AsDict(data.get("Nodes", {})).size()
	_count += AsDict(data.get("EditorTriggers", {})).size()
	return Vector2(120.0 + float(_count % 3) * 300.0, 120.0 + float(int(_count / 3)) * 200.0)


# ------------------------------------------------------------------ 小工具

func LookupNodeName(nodeName: String) -> Dictionary:
	var _key := str(nameToKey.get(nodeName, ""))
	if _key.is_empty():
		return {}
	return {"kind": KeyKind(_key), "id": KeyId(_key)}


func TriggerType(triggerId: String) -> String:
	var _triggers := AsDict(data.get("EditorTriggers", {}))
	if not _triggers.has(triggerId):
		return ""
	return str(AsDict(_triggers[triggerId]).get("Type", "")).strip_edges().to_lower()


func MakeKey(kind: String, id: String) -> String:
	return kind + KEY_SEP + id


func KeyKind(key: String) -> String:
	return key.get_slice(KEY_SEP, 0)


func KeyId(key: String) -> String:
	return key.get_slice(KEY_SEP, 1)


func ItemsText(items: Array) -> String:
	var _lines: Array = []
	for _entry in items:
		var _item := AsDict(_entry)
		_lines.append("%s,%d" % [str(_item.get("id", "")), int(_item.get("qty", 1))])
	return "\n".join(_lines)


func ParseItems(text: String) -> Array:
	var _items: Array = []
	for _rawLine in text.split("\n"):
		var _line := str(_rawLine).strip_edges()
		if _line.is_empty():
			continue
		var _parts := _line.split(",")
		var _itemId := str(_parts[0]).strip_edges()
		if _itemId.is_empty():
			continue
		var _qty := 1
		if _parts.size() > 1:
			var _qtyText := str(_parts[1]).strip_edges()
			if _qtyText.is_valid_int() and _qtyText.to_int() > 0:
				_qty = _qtyText.to_int()
		_items.append({"id": _itemId, "qty": _qty})
	return _items


func ParseEnemies(text: String) -> Array:
	var _enemies: Array = []
	for _rawPart in text.split(","):
		var _enemy := str(_rawPart).strip_edges()
		if not _enemy.is_empty():
			_enemies.append(_enemy)
	return _enemies


func PosToVector(value: Variant, fallback: Vector2) -> Vector2:
	if value is Array:
		var _pair: Array = value
		if _pair.size() >= 2:
			return Vector2(float(_pair[0]), float(_pair[1]))
	elif value is Vector2:
		return value
	elif value is Dictionary:
		var _point: Dictionary = value
		return Vector2(float(_point.get("x", fallback.x)), float(_point.get("y", fallback.y)))
	return fallback


func IdText(value: Variant) -> String:
	if value == null:
		return ""
	return str(value).strip_edges()


func AsDict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


func AsArray(value: Variant) -> Array:
	return value if value is Array else []


func SafeFileName(text: String) -> String:
	var _safe := text.strip_edges()
	if _safe.is_empty():
		_safe = "npc_event"
	for _bad in ["/", "\\", ":", "*", "?", "\"", "<", ">", "|", " "]:
		_safe = _safe.replace(str(_bad), "_")
	return _safe
