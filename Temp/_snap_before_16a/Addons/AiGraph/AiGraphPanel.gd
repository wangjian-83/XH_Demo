@tool
extends VBoxContainer

## AI 行为图编辑器面板：脚本内构建 UI，不依赖 tscn。
## 支持新建/打开/保存/另存为新图/校验行为树，导出到 res://Assets/Config/ai/。
## 界面不出现文件 ID / 节点 ID / 英文类型：打开走顶栏一个图列表，另存为新图在内存复制再保存。
## 插件只在编辑器内工作，游戏运行时不会加载这里。
##
## 2026-11-15 可视化改版（用户定案）：
##   · 参数不再让用户手写 JSON：每个条件/动作的参数由 paramSchema.json 生成中文控件；
##   · 黑板成为一页签：变量可增删改（变量名/中文名/类型/初值），图中用到的键自动列出来；
##   · 顶栏图列表、「引用图」、「指定 NPC / 技能 / 状态 / 物品 / 任务」都按数据表显示中文名；
##   · 面板脚本不写死字段：字段名、中文标签、默认值、取值来源都在参数表里。

const AI_DIR := "res://Assets/Config/ai"
## 参数表：编辑器的唯一词表/字段来源；运行时口径仍是英文键。
const BUSINESS_PATH := "res://Addons/AiGraph/businessConditions.json"
const SCHEMA_PATH := "res://Addons/AiGraph/paramSchema.json"
## 数据表目录：下拉只读这些表，显示中文名，写回英文 id。
const DATA_DIR := "res://Assets/Config/data"
## 轨迹预设窗口：只服务「动作：轨迹」叶子。打开一张以视野为参照的画布，产出的路线写回节点。
const PATH_WINDOW := preload("res://Addons/AiGraph/PathPresetWindow.gd")
## 树形画布：隐藏左右端口曲线，改画底部→总线→顶部的直角连线。
const TREE_GRAPH := preload("res://Addons/AiGraph/TreeGraph.gd")
## 页签二/三的子面板脚本（用户定案 2026-11-15：两面板并入本面板页签，不再注册独立 dock）。
## 子面板保持独立脚本文件，可被单独 new 供探针测试；嵌入只加容器层，不改其对外接口。
const EMOTION_PANEL_SCRIPT := preload("res://Addons/AiGraph/EmotionTuningPanel.gd")
const SETTINGS_PANEL_SCRIPT := preload("res://Addons/AiGraph/AiSettingsPanel.gd")
## 行为树树形布局：固定节点宽 + 叶子间隔 + 层高，父节点居中于子节点。
const BT_NODE_W := 200.0
const BT_H_GAP := 40.0
const BT_V_STEP := 160.0
## 卡片高度与层间空隙：顺序类节点把子节点竖着排，选择类节点把分支横着排。
const BT_NODE_H := 130.0
const BT_V_GAP := 30.0

var graph: GraphEdit = null
## 顶栏只有一个图列表：选中即打开。
var treePicker: OptionButton = null
var treeLabel: Label = null
## 图列表当前填的是哪种模式；模式变了才重扫目录，普通选中不扫盘。
var pickerKind := ""
var addTypePicker: OptionButton = null
var nodeTypePicker: OptionButton = null
## 节点类型的一句话说明（来自参数表 nodeTypes[].desc，只读）。
var typeDescLabel: Label = null
## 当前节点：按钮 + 固定高度列表（可筛选、可滚动），不用记节点 ID。
var nodePicker: Button = null
var nodePanel: PopupPanel = null
var nodeFilter: LineEdit = null
var nodeList: ItemList = null
## 类型区：节点是什么类型，以及一句类型说明（常驻显示）。
var structureBox: VBoxContainer = null
var displayNameEdit: LineEdit = null
var status: Label = null
var message: AcceptDialog = null

var kind := "behaviorTree"
## 这张图给谁用：npc / monster / bird / battle；决定面板只列哪些动作/条件。
var unit := "daily"
## 有没有未保存的改动：新建/打开另一张图前只在真的有未保存改动时才弹确认。
var dirty := false
var treeId := "newBehaviorTree"
## 新图的 ID 是自动生成的（界面不显示）；第一次保存时跟文件名对齐。
var treeIdAuto := false
var displayName := ""
var filePath := ""
var nodes: Dictionary = {}
var edges: Array = []
var selectedId := ""
## 当前选中的是回环引用节点时，记录它指向的原状态；删除时不许误删原状态。
var selectedRef := ""
## 轨迹预设窗口（懒创建，关掉不销毁，下次打开沿用）。
var pathWindow: Window = null
## 轨迹编辑窗口当前在编辑哪个节点：选中切走就收起窗口，避免"保存到节点"写错人。
var pathWindowNodeId := ""
## 侧栏的“轨迹预设…”按钮：只属于「动作：轨迹」叶子，选中其他节点时隐藏。
var pathButton: Button = null
var tidyButton: Button = null
## 行为树布局：自动树形整理；用户手动拖过节点后改为保留手动位置，点「整理布局」恢复自动。
var btManualLayout := false
var applyingBtLayout := false
## 卡片实测尺寸（宽 × 高）：说明/摘要会换行，固定 130 高会让上下两层叠在一起。
## 先按基准排一版，下一帧量到真实尺寸后再排一次（只对自动布局的图生效）。
var btCardSizes: Dictionary = {}
var measureSeq := 0
## 拖动父节点时整棵子树跟随：只有 begin_node_move ~ end_node_move 之间才带动子树，
## 布局/重建这类程序性位移不会把子树一起搬走。
var dragActive := false
var dragSyncing := false
var lastOffsets: Dictionary = {}
## 拖动开始时被选中的节点（GraphEdit 多选拖动会自己搬它们；子树别重复搬）。
var dragMulti: Dictionary = {}
## 参数表（paramSchema.json）：只读一次，整块 UI 都由它生成。
var schema: Dictionary = {}
var checkEntries: Array = []
## 业务条件节点（在雨中 / 靠近主角 …）：独立节点类型，不走框架 checks 表。
var businessEntries: Array = []
var businessIds: Dictionary = {}
var checkIds: Array = []
var checkLabels: Dictionary = {}
var actionEntries: Array = []
var actionIds: Array = []
var kindLabels: Dictionary = {}
var nodeTypeEntries: Dictionary = {}
var typeLabels: Dictionary = {}
var nodeFields: Dictionary = {}
var emotionEvents: Dictionary = {}
var emotionNames: Dictionary = {}
## 技能标签的中文名（参数表里 cast.tag 的 options 作为显示标签表，选项本身来自 skills.json）。
var skillTagLabels: Dictionary = {}
var bbValueSources: Dictionary = {}
var bbTypes: Array = []
var systemKeys: Array = []
var knownKeyNames: Dictionary = {}
## 数据表缓存（npcs / skills / statuses / items / quests）：只读，按文件名缓存。
var dataCache: Dictionary = {}
## 图列表的显示名缓存：id -> name。
var treeMeta: Dictionary = {}
var treeMetaDir := ""
## 本图的黑板变量表：[{key, name, type, default}]；随图存进 JSON 的 blackboard.vars。
var blackboard: Array = []
## 侧栏动态参数区：每次选中节点按参数表重建。
var paramsBox: VBoxContainer = null
## 兼容旧探针的指针：当前生成的下拉/数值框（不存在时为 null）。
var btActionPicker: OptionButton = null
var whenPicker: OptionButton = null
var graphPicker: OptionButton = null
## 程序化回填下拉/数值框时置真，避免信号处理把自己刚写入的值又写一遍。
var structuredSyncing := false
## 顶栏的「新建行为树」按钮，和打开另一张图时的确认框。
var newButton: Button = null
var confirmOpenGraph: ConfirmationDialog = null
var nameToId: Dictionary = {}
var idToName: Dictionary = {}
var typeValues: Array = []
var addTypeValues: Array = []
var importIssues: Array = []
var layoutRow := 0
var suppressPicker := false
var aiDir := AI_DIR
var split: HSplitContainer = null
var splitRatio := 0.66
## 用途下拉（日常 / 战斗）：只决定编辑期能选哪些动作与条件，运行时不读。
var unitPicker: OptionButton = null
var usageLabel: Label = null
var unitTypes: Array = []
var unitLabels: Dictionary = {}
## 各用途共用的动作字段（目前只有 NPC 的 hold）。
var commonActionFields: Dictionary = {}
## 当前表单的下拉值表：索引与下拉项一一对应（按用途过滤后的列表）。
var formActionIds: Array = []
var formCheckIds: Array = []
## 状态动作列表：当前正在编辑第几条、属于哪个节点（切节点归零）。
## 状态条目编辑窗口：侧栏太窄，动作/条件下拉和参数放进独立窗口，避免被挤出可视区。
## 当前参数表单正在写回第几条状态动作（0 = 第一条；非状态节点忽略）。
## 条件组编辑上下文：当前根条件、正在编辑的叶子路径、写回回调。
var condActive := false
var condOwner := ""
var condNodeType := ""
var condRoot: Dictionary = {}
var condPath: Array = []
var condWriter: Callable = Callable()
var condEntryIndex := -1
## 页签容器：行为图 / 黑板 / 情绪调参 / AI 运行参数（TabContainer，页签标题取子节点名）。
var tabs: TabContainer = null
## 页签一「行为图」的内容容器：本面板原有全部 UI 都装在这里（head/工具栏/画布/侧栏/状态栏）。
var graphPage: VBoxContainer = null
## 页签二「黑板」：本图的变量表 + 图中已用键的清单。
var bbPage: VBoxContainer = null
var bbList: VBoxContainer = null
## 黑板变量新增/编辑对话框。
var bbDialog: ConfirmationDialog = null
## 变量内部键（界面不显示）：编辑时沿用原键，新增时自动生成或沿用节点里的键。
var bbPendingKey := ""
var bbNameEdit: LineEdit = null
var bbTypePicker: OptionButton = null
var bbDefaultBox: HBoxContainer = null
var bbEditIndex := -1
## 嵌入的情绪调参页实例（EmotionTuningPanel）。
var emotionPanel: Control = null
## 嵌入的 AI 运行参数页实例（aiSettingsPanel）。
var settingsPanel: Control = null


func _ready() -> void:
	custom_minimum_size = Vector2(420, 360)
	EnsureSchema()
	BuildUi()
	RefreshTreePicker()
	OnNewBt()


## 画布快捷键：Ctrl+0 适应窗口（和常见编辑器一致）。
## 只在鼠标悬停在面板上时吃键，不抢编辑器全局快捷键。
func _shortcut_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not (event as InputEventKey).pressed:
		return
	var _keyEvent: InputEventKey = event
	if not _keyEvent.ctrl_pressed or _keyEvent.keycode != KEY_0:
		return
	if graph == null or not graph.is_visible_in_tree():
		return
	if not get_global_rect().has_point(get_global_mouse_position()):
		return
	FitGraphView()
	get_viewport().set_input_as_handled()


# ------------------------------------------------------------------ 参数表 / 数据表

## 参数表只读一次：失败时面板仍能开，但下拉和字段为空（状态栏会提示）。
func EnsureSchema() -> void:
	if not schema.is_empty():
		return
	if not FileAccess.file_exists(SCHEMA_PATH):
		push_error("AI 参数表不存在：" + SCHEMA_PATH)
		return
	var _parser := JSON.new()
	if _parser.parse(FileAccess.get_file_as_string(SCHEMA_PATH)) != OK or not (_parser.data is Dictionary):
		push_error("AI 参数表解析失败：" + SCHEMA_PATH)
		return
	schema = _parser.data
	checkEntries = AsArray(schema.get("checks", []))
	unitTypes = AsArray(schema.get("unitTypes", []))
	commonActionFields = AsDict(schema.get("commonActionFields", {}))
	actionEntries = AsArray(schema.get("actions", []))
	nodeTypeEntries = AsDict(schema.get("nodeTypes", {}))
	nodeFields = AsDict(schema.get("nodeFields", {}))
	emotionEvents = AsDict(schema.get("emotionEvents", {}))
	emotionNames = AsDict(schema.get("emotionNames", {}))
	bbValueSources = AsDict(schema.get("bbValueSources", {}))
	bbTypes = AsArray(schema.get("bbTypes", []))
	systemKeys = AsArray(schema.get("systemKeys", []))
	knownKeyNames = AsDict(schema.get("knownKeyNames", {}))
	for _entry in unitTypes:
		if _entry is Dictionary:
			unitLabels[str(_entry.get("id", ""))] = str(_entry.get("label", _entry.get("id", "")))
	for _entry in checkEntries:
		if not (_entry is Dictionary):
			continue
		var _check: Dictionary = _entry
		var _id := str(_check.get("id", ""))
		if _id.is_empty():
			continue
		checkIds.append(_id)
		checkLabels[_id] = str(_check.get("label", _id))
	for _entry in actionEntries:
		if not (_entry is Dictionary):
			continue
		var _action: Dictionary = _entry
		var _id := str(_action.get("id", ""))
		if _id.is_empty():
			continue
		# 2026-11-16：编辑器只做行为树，动作下拉就是全部可用动作（含轨迹 path）。
		actionIds.append(_id)
		kindLabels[_id] = str(_action.get("label", _id))
	var _castEntry := SchemaAction("cast")
	for _field in AsArray(_castEntry.get("fields", [])):
		if _field is Dictionary and str((_field as Dictionary).get("key", "")) == "tag":
			for _option in AsArray((_field as Dictionary).get("options", [])):
				if _option is Dictionary:
					skillTagLabels[str((_option as Dictionary).get("value", ""))] = str((_option as Dictionary).get("label", ""))
	for _typeKey in nodeTypeEntries.keys():
		var _entries: Array = AsArray(nodeTypeEntries[_typeKey])
		for _entry in _entries:
			if _entry is Dictionary:
				var _typeId := str(_entry.get("id", ""))
				typeLabels[_typeId] = str(_entry.get("label", _typeId))
	LoadBusinessConditions()


## 业务条件：属于这个游戏自己的判断，登记成独立节点类型（不是框架 checks 里的一条）。
## 参数表不动；以后加一个业务条件 = businessConditions.json 加一条 + 加一个实现文件。
func LoadBusinessConditions() -> void:
	businessEntries = []
	businessIds = {}
	if not FileAccess.file_exists(BUSINESS_PATH):
		return
	var _parser := JSON.new()
	if _parser.parse(FileAccess.get_file_as_string(BUSINESS_PATH)) != OK or not (_parser.data is Dictionary):
		push_error("业务条件表解析失败：" + BUSINESS_PATH)
		return
	for _entry in AsArray((_parser.data as Dictionary).get("nodes", [])):
		if not (_entry is Dictionary):
			continue
		var _node: Dictionary = _entry
		var _id := str(_node.get("id", ""))
		if _id.is_empty():
			continue
		businessEntries.append(_node)
		businessIds[_id] = true
		typeLabels[_id] = str(_node.get("label", _id))
		checkLabels[_id] = str(_node.get("label", _id))
		nodeFields[_id] = AsArray(_node.get("fields", []))
		var _typeEntries: Array = nodeTypeEntries.get("behaviorTree", [])
		_typeEntries.append({
			"id": _id,
			"label": str(_node.get("label", _id)),
			"group": "业务条件",
			"desc": str(_node.get("desc", "")),
			"units": _node.get("units", []),
		})
		nodeTypeEntries["behaviorTree"] = _typeEntries


func SchemaCheck(checkId: String) -> Dictionary:
	for _entry in checkEntries:
		if _entry is Dictionary and str(_entry.get("id", "")) == checkId:
			return _entry
	# 业务条件的叶子（组合条件里）也按 id 找得到：字段/标签走它自己的登记。
	for _entry in businessEntries:
		if _entry is Dictionary and str((_entry as Dictionary).get("id", "")) == checkId:
			return _entry
	return {}


func SchemaAction(actionId: String) -> Dictionary:
	for _entry in actionEntries:
		if _entry is Dictionary and str(_entry.get("id", "")) == actionId:
			return _entry
	return {}


func SchemaTypes(kind: String) -> Array:
	return AsArray(nodeTypeEntries.get(kind, []))


func TypeLabel(typeName: String) -> String:
	return str(typeLabels.get(typeName, "未知类型"))


## 参数表里这个节点类型的说明（没有就返回空串）。
func TypeDesc(typeName: String) -> String:
	for _entry in SchemaTypes(kind):
		if _entry is Dictionary and str((_entry as Dictionary).get("id", "")) == typeName:
			return str((_entry as Dictionary).get("desc", ""))
	return ""


func KindLabel(kind: String) -> String:
	return str(kindLabels.get(kind, "未知动作"))


func CheckLabel(check: String) -> String:
	return str(checkLabels.get(check, "未知条件"))


func UnitLabel(unitId: String) -> String:
	return str(unitLabels.get(unitId, unitId))


## 词条支持的用途；空 = 所有用途（结构/黑板等通用词条）。
func EntrySupports(entry: Dictionary, unitId: String) -> bool:
	var _units := AsArray(entry.get("units", []))
	return _units.is_empty() or _units.has(unitId)


func UnitCheckEntries() -> Array:
	var _out: Array = []
	for _entry in checkEntries:
		if _entry is Dictionary and EntrySupports(_entry, unit):
			_out.append(_entry)
	# 业务条件（businessConditions.json）同样进「检查条件」下拉：它们是条件叶子，不是独立节点类型。
	for _entry in businessEntries:
		if _entry is Dictionary and EntrySupports(_entry, unit):
			_out.append(_entry)
	return _out


func UnitCheckIds() -> Array:
	var _out: Array = []
	for _entry in UnitCheckEntries():
		_out.append(str((_entry as Dictionary).get("id", "")))
	return _out


func UnitActionEntries() -> Array:
	var _out: Array = []
	for _entry in actionEntries:
		if not (_entry is Dictionary):
			continue
		if not EntrySupports(_entry, unit):
			continue
		_out.append(_entry)
	return _out


func UnitActionIds() -> Array:
	var _out: Array = []
	for _entry in UnitActionEntries():
		_out.append(str((_entry as Dictionary).get("id", "")))
	return _out


## 当前用途的默认动作：取用途词表里的第一个（新建动作不必再猜某个动作所有用途都有）。
func DefaultActionKind() -> String:
	var _ids := UnitActionIds()
	if _ids.is_empty():
		return str(actionIds[0]) if not actionIds.is_empty() else ""
	return str(_ids[0])


## 当前值不在过滤后的列表里时，补到末尾（保留原值，校验会报“不支持当前用途”）。
func IdsWithCurrent(ids: Array, current: String) -> Array:
	var _out := ids.duplicate()
	if not current.is_empty() and not _out.has(current):
		_out.append(current)
	return _out


## 条件条目里第一个 value 字段（条件值）；没有就是不带数值的条件。
func ValueFieldOf(check: Dictionary) -> Dictionary:
	for _field in AsArray(check.get("fields", [])):
		if _field is Dictionary and str((_field as Dictionary).get("key", "")) == "value":
			return _field
	return {}


func FieldDefault(field: Dictionary) -> Variant:
	var _value: Variant = field.get("default", null)
	if _value is Array:
		return (_value as Array).duplicate(true)
	return _value


## 读数据表（数组）。缓存按文件名，不含界面状态。
func DataRows(fileName: String) -> Array:
	if dataCache.has(fileName):
		return dataCache[fileName]
	var _path := DATA_DIR + "/" + fileName
	var _rows: Array = []
	if FileAccess.file_exists(_path):
		var _parser := JSON.new()
		if _parser.parse(FileAccess.get_file_as_string(_path)) == OK and _parser.data is Array:
			_rows = _parser.data
	dataCache[fileName] = _rows
	return _rows


func NpcOptions() -> Array:
	var _out: Array = [{"value": "", "label": "（留空 = 最近任意）"}]
	for _row in DataRows("npcs.json"):
		if _row is Dictionary and not str(_row.get("id", "")).is_empty():
			_out.append({"value": str(_row.get("id", "")), "label": str(_row.get("name", _row.get("id", "")))})
	return _out


func SkillOptions() -> Array:
	var _out: Array = [{"value": "", "label": "（不指定）"}]
	for _row in DataRows("skills.json"):
		if _row is Dictionary and not IdText(_row.get("id", "")).is_empty():
			_out.append({"value": IdText(_row.get("id", "")), "label": str(_row.get("name", IdText(_row.get("id", ""))))})
	return _out


func StatusOptions() -> Array:
	var _out: Array = [{"value": "", "label": "（未选择）"}]
	for _row in DataRows("statuses.json"):
		if _row is Dictionary:
			var _key := str(_row.get("tag", "")).strip_edges()
			if _key.is_empty():
				_key = IdText(_row.get("id", ""))
			if _key.is_empty():
				continue
			_out.append({"value": _key, "label": str(_row.get("name", _key))})
	return _out


func ItemOptions() -> Array:
	var _out: Array = [{"value": "", "label": "（未选择）"}]
	for _row in DataRows("items.json"):
		if _row is Dictionary and not IdText(_row.get("id", "")).is_empty():
			_out.append({"value": IdText(_row.get("id", "")), "label": str(_row.get("name", IdText(_row.get("id", ""))))})
	return _out


func QuestOptions() -> Array:
	var _out: Array = [{"value": "", "label": "（未选择）"}]
	for _row in DataRows("quests.json"):
		if _row is Dictionary and not IdText(_row.get("id", "")).is_empty():
			_out.append({"value": IdText(_row.get("id", "")), "label": str(_row.get("name", IdText(_row.get("id", ""))))})
	return _out


## 情绪事件下拉：选项来自数据表 emotions.json（数据编辑器加事件，这里自动出现）；
## 中文名来自参数表的 emotionEvents（缺名的显示「未命名事件」）。
func EventOptions() -> Array:
	var _out: Array = []
	var _events := AsDict(DataDict("emotions.json").get("events", {}))
	var _unnamed := 0
	for _eventId in _events.keys():
		var _id := str(_eventId)
		var _label := str(emotionEvents.get(_id, "")).strip_edges()
		if _label.is_empty():
			_unnamed += 1
			_label = "未命名事件 %d" % _unnamed
		_out.append({"value": _id, "label": _label})
	if _out.is_empty():
		# 数据表缺失时的兜底：仍然只给中文名，不回到手填。
		for _key in emotionEvents.keys():
			_out.append({"value": str(_key), "label": str(emotionEvents[_key])})
	return _out


## 读数据表（对象）。缓存按文件名，不含界面状态。
func DataDict(fileName: String) -> Dictionary:
	var _cacheKey := "dict:" + fileName
	if dataCache.has(_cacheKey):
		return dataCache[_cacheKey]
	var _path := DATA_DIR + "/" + fileName
	var _out: Dictionary = {}
	if FileAccess.file_exists(_path):
		var _parser := JSON.new()
		if _parser.parse(FileAccess.get_file_as_string(_path)) == OK and _parser.data is Dictionary:
			_out = _parser.data
	dataCache[_cacheKey] = _out
	return _out


## 台词行下拉：显示中文首句，存稳定 ID；数据来自 npcSpeech.json 顶层 lines。
func SpeechLineOptions() -> Array:
	var _out: Array = [{"value": "", "label": "（未选择台词）"}]
	var _lines := AsDict(DataDict("npcSpeech.json").get("lines", {}))
	for _rawId in _lines.keys():
		var _lineId := str(_rawId)
		var _row: Dictionary = AsDict(_lines[_rawId])
		var _preview := SpeechLinePreview(_row)
		_out.append({"value": _lineId, "label": _lineId + "：" + _preview})
	return _out


func SpeechLinePreview(row: Dictionary) -> String:
	var _rawText: Variant = row.get("text", "")
	var _first := ""
	if _rawText is Array and (_rawText as Array).size() > 0:
		_first = str((_rawText as Array)[0])
	else:
		_first = str(_rawText)
	_first = _first.strip_edges()
	if _first.length() > 18:
		_first = _first.substr(0, 18) + "…"
	return _first if not _first.is_empty() else "（无文本）"


func BbOptions() -> Array:
	var _out: Array = [{"value": "", "label": "（未选择）"}]
	for _varData in blackboard:
		if _varData is Dictionary:
			var _key := str(_varData.get("key", ""))
			if _key.is_empty():
				continue
			_out.append({"value": _key, "label": BbDisplay(_varData)})
	return _out


func BbDisplay(varData: Dictionary) -> String:
	var _name := str(varData.get("name", "")).strip_edges()
	return _name if not _name.is_empty() else "未命名变量"


## 系统键的中文显示：emotion.angry → 愤怒（情绪）；target.npc → 社交目标。
func SystemKeyLabel(key: String) -> String:
	if key.begins_with("emotion."):
		var _emotion := key.trim_prefix("emotion.")
		return "%s（情绪）" % str(emotionNames.get(_emotion, _emotion))
	if key == "target.npc":
		return "社交目标"
	if key.begins_with("cd."):
		return "冷却键"
	return ""


## 黑板键的显示名：已登记用中文名，系统键用约定的中文，其余回退英文键。
func BbKeyDisplay(key: String) -> String:
	var _varData := BbVarOf(key)
	if not _varData.is_empty():
		return BbDisplay(_varData)
	var _sysLabel := SystemKeyLabel(key)
	return _sysLabel if not _sysLabel.is_empty() else "未登记变量"


func SystemKeyOptions() -> Array:
	var _out: Array = []
	var _unnamed := 0
	for _emotion in EmotionList():
		var _name := str(_emotion)
		var _label := str(emotionNames.get(_name, "")).strip_edges()
		if _label.is_empty():
			_unnamed += 1
			_label = "未命名情绪 %d" % _unnamed
		_out.append({"value": "emotion." + _name, "label": "%s（情绪）" % _label})
	_out.append({"value": "target.npc", "label": "社交目标"})
	return _out


## 情绪名单来自数据表 emotions.json（数据编辑器加情绪，这里自动出现）。
func EmotionList() -> Array:
	var _names := AsArray(DataDict("emotions.json").get("emotions", []))
	if _names.is_empty():
		return emotionNames.keys()
	return _names


## 技能标签下拉：选项来自 skills.json 的 tags，中文名来自参数表（缺名显示未命名）。
func SkillTagOptions() -> Array:
	var _out: Array = [{"value": "", "label": "不按标签"}]
	var _seen := {"": true}
	var _unnamed := 0
	for _row in DataRows("skills.json"):
		if not (_row is Dictionary):
			continue
		for _rawTag in AsArray((_row as Dictionary).get("tags", [])):
			var _tag := str(_rawTag).strip_edges()
			if _tag.is_empty() or bool(_seen.get(_tag, false)):
				continue
			_seen[_tag] = true
			var _label := str(skillTagLabels.get(_tag, "")).strip_edges()
			if _label.is_empty():
				_unnamed += 1
				_label = "未命名标签 %d" % _unnamed
			_out.append({"value": _tag, "label": _label})
	if _out.size() <= 1:
		# 数据表缺失时用参数表里的标签表兜底。
		for _tag in skillTagLabels.keys():
			if str(_tag).is_empty():
				continue
			_out.append({"value": str(_tag), "label": str(skillTagLabels[_tag])})
	return _out


func SkillTagLabel(tag: String) -> String:
	for _option in SkillTagOptions():
		if _option is Dictionary and str((_option as Dictionary).get("value", "")) == tag:
			return str((_option as Dictionary).get("label", "未命名标签"))
	return "未命名标签"


## 可写的系统键：情绪只能由情绪层写，行为图里只有「社交目标」可以由 set/add 写。
func WritableSystemKeyOptions() -> Array:
	return [{"value": "target.npc", "label": "社交目标"}]


func BbVarOf(key: String) -> Dictionary:
	for _varData in blackboard:
		if _varData is Dictionary and str((_varData as Dictionary).get("key", "")) == key:
			return _varData
	return {}


func BbTypeLabel(typeId: String) -> String:
	for _entry in bbTypes:
		if _entry is Dictionary and str(_entry.get("id", "")) == typeId:
			return str(_entry.get("label", typeId))
	return typeId


## 顶栏图列表 / 「引用图」下拉：显示图里的中文 name（缺名才回退 id）。
## 图列表：include_sub=false 时只列能单独挂载的主 AI（子流程是别的图的阶段体，不并列）。
func TreeOptions(includeMeta := false, filterUnit := "", filterType := "",
		showType := true, includeSub := false) -> Array:
	EnsureTreeMeta(false)
	var _out: Array = []
	var _counts: Dictionary = {}
	for _treeId in ScanTrees():
		var _id := str(_treeId)
		var _meta := AsDict(treeMeta.get(_id, {}))
		var _treeUnit := str(_meta.get("unit", ""))
		if not filterType.is_empty() and str(_meta.get("type", "behaviorTree")) != filterType:
			continue
		if not includeSub and bool(_meta.get("sub", false)):
			continue
		if not filterUnit.is_empty() and not _treeUnit.is_empty() and _treeUnit != filterUnit:
			continue
		var _name := str(_meta.get("name", "")).strip_edges()
		if _name.is_empty():
			_name = "未命名图"
		var _isSub := bool(_meta.get("sub", false))
		if _isSub and includeSub:
			# 子流程只出现在「引用图」这类列表里：标出来，免得被当成能单独挂载的 AI。
			_name = "%s（子流程）" % _name
		elif includeMeta:
			var _unitText := UnitLabel(_treeUnit) if not _treeUnit.is_empty() else "未设置用途"
			# 名字本身就叫用途时（"飞鸟"+飞鸟）不再叠一层括号，免得出现「飞鸟（飞鸟）」。
			if _name == _unitText:
				pass
			elif showType:
				_name = "行为树 · %s（%s）" % [_name, _unitText]
			else:
				_name = "%s（%s）" % [_name, _unitText]
		_counts[_name] = int(_counts.get(_name, 0)) + 1
		if int(_counts[_name]) > 1:
			_name = "%s %d" % [_name, int(_counts[_name])]
		_out.append({"value": _id, "label": _name})
	return _out


func TreeDisplay(treeId: String) -> String:
	EnsureTreeMeta(false)
	var _meta := AsDict(treeMeta.get(treeId, {}))
	var _name := str(_meta.get("name", "")).strip_edges()
	return _name if not _name.is_empty() else "未命名图"


func EnsureTreeMeta(force: bool) -> void:
	if treeMetaDir != aiDir:
		force = true
	if not force and not treeMeta.is_empty():
		return
	treeMeta.clear()
	treeMetaDir = aiDir
	for _treeId in ScanTrees():
		var _id := str(_treeId)
		var _path := aiDir + "/" + _id + ".json"
		if not FileAccess.file_exists(_path):
			continue
		var _parser := JSON.new()
		if _parser.parse(FileAccess.get_file_as_string(_path)) == OK and _parser.data is Dictionary:
			var _raw: Dictionary = _parser.data
			treeMeta[_id] = {
				"name": str(_raw.get("name", "")).strip_edges(),
				"desc": str(_raw.get("desc", "")).strip_edges(),
				"type": str(_raw.get("type", "behaviorTree")).to_lower(),
				"unit": str(_raw.get("unit", "")).to_lower().strip_edges(),
				# 子流程：只被别的图当阶段体引用，不能单独挂给单位——列表里不跟主 AI 并列。
				"sub": bool(_raw.get("sub", false)),
			}


# ------------------------------------------------------------------ UI

func BuildUi() -> void:
	# 四页签结构：行为图 / 黑板 / 情绪调参 / AI 运行参数。
	tabs = TabContainer.new()
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.tab_changed.connect(OnTabChanged)
	add_child(tabs)
	graphPage = VBoxContainer.new()
	# 页签标题 = 子节点名；非当前页签的内容隐藏但子面板照常存活。
	graphPage.name = "行为图"
	graphPage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	graphPage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.add_child(graphPage)
	BuildBlackboardPage()
	emotionPanel = EMOTION_PANEL_SCRIPT.new() as Control
	emotionPanel.name = "情绪调参"
	emotionPanel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	emotionPanel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.add_child(emotionPanel)
	settingsPanel = SETTINGS_PANEL_SCRIPT.new() as Control
	settingsPanel.name = "AI 运行参数"
	settingsPanel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	settingsPanel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.add_child(settingsPanel)

	var _head := Label.new()
	# 标题带版本标记：还显示旧标题就说明停靠面板还在跑旧脚本，需要重载一次。
	# 2026-11-17 布局 v2：并列横排 / 先后竖排（旧脚本会把并列分支竖着排）。
	_head.text = "AI 行为图编辑器（行为图 · 黑板 · 情绪调参 · AI 运行参数 四页签 · 布局v3 同级并排）"
	_head.add_theme_font_size_override("font_size", 18)
	graphPage.add_child(_head)

	var _toolbar := HFlowContainer.new()
	_toolbar.add_theme_constant_override("h_separation", 6)
	_toolbar.add_theme_constant_override("v_separation", 4)
	graphPage.add_child(_toolbar)
	newButton = AddButton(_toolbar, "新建行为树", OnNewBt)
	AddButton(_toolbar, "保存", OnSave)
	AddButton(_toolbar, "另存为新图", OnSaveAs)
	AddButton(_toolbar, "校验", OnValidate)
	# 只保留一个图列表，选中即打开。
	treeLabel = Label.new()
	treeLabel.text = "  行为树："
	_toolbar.add_child(treeLabel)
	treePicker = MakeGraphPicker("（选择行为树）")
	treePicker.item_selected.connect(func(index: int) -> void:
		OnGraphPickerSelected(treePicker, index))
	_toolbar.add_child(treePicker)
	AddButton(_toolbar, "刷新列表", RefreshTreePicker)

	var _nodeBar := HFlowContainer.new()
	_nodeBar.add_theme_constant_override("h_separation", 6)
	_nodeBar.add_theme_constant_override("v_separation", 4)
	graphPage.add_child(_nodeBar)
	addTypePicker = OptionButton.new()
	addTypePicker.custom_minimum_size = Vector2(170, 0)
	_nodeBar.add_child(addTypePicker)
	AddButton(_nodeBar, "添加节点", OnAddNode)
	AddButton(_nodeBar, "删除选中", OnDeleteSelected)
	tidyButton = AddButton(_nodeBar, "整理布局", OnTidyLayout)
	tidyButton.tooltip_text = "按树形重新排列（会覆盖手动拖动）"
	# 适应窗口：把整张图缩放到刚好装满可视区。大树（60+ 节点）不用再手动滚来滚去。
	var _fitButton := AddButton(_nodeBar, "适应窗口", OnFitView)
	_fitButton.tooltip_text = "缩放到能看见整张图（快捷键：Ctrl+0）"
	# 定位节点：图很宽（7~9:1），卡片可能在屏幕外；按名字找比平移快。
	nodePicker = AddButton(_nodeBar, "定位节点…", OpenNodePicker)
	nodePicker.tooltip_text = "按名字找到并选中一个节点（可筛选、可滚动）"

	var _split := HSplitContainer.new()
	_split.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_split.dragged.connect(OnSplitDragged)
	_split.resized.connect(ApplySplitRatio)
	split = _split
	graphPage.add_child(_split)

	graph = TREE_GRAPH.new() as GraphEdit
	graph.custom_minimum_size = Vector2(160, 200)
	graph.size_flags_vertical = Control.SIZE_EXPAND_FILL
	graph.show_grid = true
	graph.snapping_enabled = true
	graph.snapping_distance = 20
	graph.connection_lines_curvature = 0.0
	graph.connection_lines_thickness = 0.0
	# 小地图：图一宽（monsterGuardBt 55 个节点横成一排）就看不全，右下角给一张全图缩略，
	# 点/拖缩略图能快速跳转，缩到最小也不用瞎找。
	graph.minimap_enabled = true
	graph.minimap_size = Vector2(200, 140)
	graph.minimap_opacity = 0.85
	# 缩放范围放宽：默认最小 0.25 对大图还是看不清全貌，放到 0.1 能一屏看完再放大看细节。
	graph.zoom_min = 0.05
	graph.zoom_max = 2.5
	graph.end_node_move.connect(OnGraphEndMove)
	graph.begin_node_move.connect(OnGraphBeginMove)
	graph.add_valid_connection_type(0, 0)
	graph.connection_request.connect(OnConnectionRequest)
	graph.disconnection_request.connect(OnDisconnectionRequest)
	graph.delete_nodes_request.connect(OnDeleteNodesRequest)
	graph.node_selected.connect(OnNodeSelected)
	graph.node_deselected.connect(OnNodeDeselected)
	_split.add_child(graph)

	var _sideScroll := ScrollContainer.new()
	_sideScroll.custom_minimum_size = Vector2(230, 0)
	_sideScroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_sideScroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_split.add_child(_sideScroll)
	var _side := VBoxContainer.new()
	_side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_side.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_sideScroll.add_child(_side)

	_side.add_child(MakeLabel("图名称"))
	displayNameEdit = LineEdit.new()
	displayNameEdit.text_changed.connect(OnDisplayNameChanged)
	_side.add_child(displayNameEdit)
	_side.add_child(MakeLabel("用途（决定可用动作/条件）"))
	unitPicker = OptionButton.new()
	unitPicker.fit_to_longest_item = false
	unitPicker.clip_text = true
	for _entry in unitTypes:
		if _entry is Dictionary:
			unitPicker.add_item(str(_entry.get("label", _entry.get("id", ""))))
			unitPicker.set_item_metadata(unitPicker.item_count - 1, str(_entry.get("id", "")))
	unitPicker.item_selected.connect(OnUnitChanged)
	_side.add_child(unitPicker)
	usageLabel = Label.new()
	usageLabel.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	usageLabel.modulate = Color(0.72, 0.82, 0.95)
	_side.add_child(usageLabel)

	var _divider := HSeparator.new()
	_side.add_child(_divider)
	var _nodeTitle := Label.new()
	_nodeTitle.text = "节点属性"
	_side.add_child(_nodeTitle)
	# 类型直接摆在节点属性最上面：先看清这是什么节点，再看它在做什么。
	structureBox = VBoxContainer.new()
	structureBox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_side.add_child(structureBox)
	structureBox.add_child(MakeLabel("类型"))
	nodeTypePicker = OptionButton.new()
	nodeTypePicker.fit_to_longest_item = false
	nodeTypePicker.clip_text = true
	# 类型下拉即时生效：选中即转换节点，属性按新类型重置，画布/按钮一起跟上。
	nodeTypePicker.item_selected.connect(OnNodeTypeChanged)
	structureBox.add_child(nodeTypePicker)
	# 类型说明：选中节点就把「顺序/选择/条件…」这类节点类型是干什么的写在下面，
	# 和下面那个「说明」框（这个节点自己的话）分开，避免只看到一个类型名猜用途。
	typeDescLabel = Label.new()
	typeDescLabel.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	typeDescLabel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	typeDescLabel.add_theme_font_size_override("font_size", 11)
	typeDescLabel.modulate = Color(0.72, 0.76, 0.82)
	structureBox.add_child(typeDescLabel)
	# 节点清单不是节点属性：放到画布工具栏的「定位节点」里，侧栏只留这个节点自己的设置。
	nodePanel = PopupPanel.new()
	# 弹窗背景给个实心底：主题里没有 PopupPanel 的 panel 样式，不铺就是透明的。
	var _popStyle := StyleBoxFlat.new()
	_popStyle.bg_color = Color(0.10, 0.12, 0.15)
	_popStyle.border_color = Color(0.42, 0.47, 0.55)
	_popStyle.set_border_width_all(1)
	_popStyle.set_corner_radius_all(4)
	_popStyle.set_content_margin_all(8)
	nodePanel.add_theme_stylebox_override("panel", _popStyle)
	add_child(nodePanel)
	var _nodeBox := VBoxContainer.new()
	_nodeBox.custom_minimum_size = Vector2(360, 420)
	nodePanel.add_child(_nodeBox)
	nodeFilter = LineEdit.new()
	nodeFilter.placeholder_text = "筛选：输入节点名里的字"
	nodeFilter.text_changed.connect(func(_text: String) -> void: FillNodePickerList())
	_nodeBox.add_child(nodeFilter)
	nodeList = ItemList.new()
	nodeList.custom_minimum_size = Vector2(360, 340)
	nodeList.max_columns = 1
	nodeList.item_activated.connect(OnNodeListActivated)
	_nodeBox.add_child(nodeList)

	paramsBox = VBoxContainer.new()
	paramsBox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_side.add_child(paramsBox)
	# 轨迹编辑面板是「动作：轨迹」叶子的专属功能：默认隐藏，选中它才出现。
	pathButton = AddButton(_side, "轨迹编辑面板…", OnOpenPathPreset)
	pathButton.visible = false


	status = Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.modulate = Color(0.75, 0.85, 0.95)
	graphPage.add_child(status)

	message = AcceptDialog.new()
	message.title = "AI 行为图"
	graphPage.add_child(message)


	confirmOpenGraph = ConfirmationDialog.new()
	confirmOpenGraph.title = "打开另一张图"
	confirmOpenGraph.ok_button_text = "放弃改动并打开"
	confirmOpenGraph.cancel_button_text = "取消"
	confirmOpenGraph.confirmed.connect(OnOpenGraphConfirmed)
	confirmOpenGraph.canceled.connect(SyncTreePicker)
	confirmOpenGraph.close_requested.connect(SyncTreePicker)
	graphPage.add_child(confirmOpenGraph)

	RefreshVisibility()
	RefreshTypeOptions()
	RefreshAddTypes()
	BuildBbDialog()
	var _tail := Control.new()
	_tail.custom_minimum_size = Vector2(0, 14)
	_tail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	graphPage.add_child(_tail)


func AddButton(parent: Node, text: String, callback: Callable) -> Button:
	var _button := Button.new()
	_button.text = text
	_button.pressed.connect(callback)
	parent.add_child(_button)
	return _button


func MakeLabel(text: String) -> Label:
	var _label := Label.new()
	_label.text = text
	# 侧栏窄：长中文标签自动换行，别把控件挤出可视区。
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return _label


## 顶栏图列表：第一项是占位，选中真实项即打开。
func MakeGraphPicker(placeholder: String) -> OptionButton:
	var _picker := OptionButton.new()
	_picker.custom_minimum_size = Vector2(180, 0)
	_picker.clip_text = true
	_picker.tooltip_text = "选中即打开"
	_picker.add_item(placeholder)
	_picker.set_item_metadata(0, "")
	_picker.select(0)
	return _picker


func OnTabChanged(tab: int) -> void:
	if bbPage != null and tab == bbPage.get_index():
		RefreshBlackboardPage()


# ------------------------------------------------------------------ 黑板页签

func BuildBlackboardPage() -> void:
	bbPage = VBoxContainer.new()
	bbPage.name = "黑板"
	bbPage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bbPage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.add_child(bbPage)

	var _head := Label.new()
	_head.text = "本图的黑板变量"
	_head.add_theme_font_size_override("font_size", 16)
	bbPage.add_child(_head)
	var _desc := Label.new()
	_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc.modulate = Color(0.75, 0.85, 0.95)
	_desc.text = "每个单位第一次跑这张图时，按这里的初值把变量补进它的黑板；之后由「写变量 / 累加变量」动作与执行器改写。"
	_desc.text += "\n情绪值由情绪层写入，行为图只读；「社交目标」是挑衅 / 安抚的默认目标。"
	bbPage.add_child(_desc)

	var _buttons := HFlowContainer.new()
	_buttons.add_theme_constant_override("h_separation", 6)
	bbPage.add_child(_buttons)
	AddButton(_buttons, "＋ 新增变量", func() -> void: OpenBbDialog(-1, ""))
	AddButton(_buttons, "从图中收集未登记变量", CollectBbKeys)
	AddButton(_buttons, "刷新", RefreshBlackboardPage)

	var _scroll := ScrollContainer.new()
	# 变量表列多，停靠面板窄时允许横向滚动，别把「编辑 / 删除」挤出屏幕。
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bbPage.add_child(_scroll)
	bbList = VBoxContainer.new()
	bbList.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bbList.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.add_child(bbList)

	BuildBbDialog()


func BuildBbDialog() -> void:
	if bbDialog != null:
		return
	bbDialog = ConfirmationDialog.new()
	bbDialog.title = "黑板变量"
	bbDialog.ok_button_text = "保存"
	bbDialog.cancel_button_text = "取消"
	bbDialog.confirmed.connect(OnBbDialogConfirmed)
	add_child(bbDialog)
	var _box := VBoxContainer.new()
	_box.custom_minimum_size = Vector2(360, 0)
	bbDialog.add_child(_box)
	_box.add_child(MakeLabel("变量名（中文）"))
	bbNameEdit = LineEdit.new()
	_box.add_child(bbNameEdit)
	_box.add_child(MakeLabel("类型"))
	bbTypePicker = OptionButton.new()
	for _entry in bbTypes:
		if _entry is Dictionary:
			bbTypePicker.add_item(str(_entry.get("label", _entry.get("id", ""))))
			bbTypePicker.set_item_metadata(bbTypePicker.item_count - 1, str(_entry.get("id", "")))
	bbTypePicker.item_selected.connect(OnBbTypeChanged)
	_box.add_child(bbTypePicker)
	_box.add_child(MakeLabel("初值（单位第一次跑这张图时补进黑板）"))
	bbDefaultBox = HBoxContainer.new()
	_box.add_child(bbDefaultBox)


func BbTypeId() -> String:
	if bbTypePicker == null or bbTypePicker.selected < 0:
		return "number"
	return str(bbTypePicker.get_item_metadata(bbTypePicker.selected))


func OpenBbDialog(index: int, prefillKey: String) -> void:
	if bbDialog == null:
		return
	bbEditIndex = index
	var _varData: Dictionary = {}
	if index >= 0 and index < blackboard.size() and blackboard[index] is Dictionary:
		_varData = blackboard[index]
	bbPendingKey = str(_varData.get("key", ""))
	if bbPendingKey.is_empty():
		# 从节点参数里点「＋」：沿用节点当前的键，登记后原来的引用直接生效。
		bbPendingKey = prefillKey.strip_edges()
	if bbPendingKey.is_empty():
		bbPendingKey = NewBbKey()
	var _prefillName := str(_varData.get("name", "")).strip_edges()
	if _prefillName.is_empty():
		_prefillName = str(knownKeyNames.get(prefillKey, "")).strip_edges()
	if _prefillName.is_empty():
		_prefillName = UniqueBbName("变量")
	bbNameEdit.text = _prefillName
	var _typeId := str(_varData.get("type", "number"))
	var _typeIndex := 0
	for _i in range(bbTypePicker.item_count):
		if str(bbTypePicker.get_item_metadata(_i)) == _typeId:
			_typeIndex = _i
			break
	bbTypePicker.select(_typeIndex)
	RebuildBbDefault(_varData.get("default", BbTypeDefault(_typeId)))
	bbDialog.popup_centered(Vector2i(420, 300))


func NewBbKey() -> String:
	var _counter := 1
	while true:
		var _candidate := "var%d" % _counter
		var _used := false
		for _varData in blackboard:
			if _varData is Dictionary and str((_varData as Dictionary).get("key", "")) == _candidate:
				_used = true
				break
		if not _used:
			return _candidate
		_counter += 1
	return "var1"


func UniqueBbName(base: String) -> String:
	var _name := base
	var _counter := 2
	while true:
		var _used := false
		for _varData in blackboard:
			if _varData is Dictionary and str((_varData as Dictionary).get("name", "")) == _name:
				_used = true
				break
		if not _used:
			return _name
		_name = "%s %d" % [base, _counter]
		_counter += 1
	return _name


func BbTypeDefault(typeId: String) -> Variant:
	match typeId:
		"string":
			return ""
		"bool":
			return false
		_:
			return 0


func OnBbTypeChanged(_index: int) -> void:
	RebuildBbDefault(BbTypeDefault(BbTypeId()))


## 初值控件跟着类型走：数值 SpinBox / 文本 LineEdit / 开关 CheckButton。
func RebuildBbDefault(value: Variant) -> void:
	for _child in bbDefaultBox.get_children():
		bbDefaultBox.remove_child(_child)
		_child.queue_free()
	match BbTypeId():
		"string":
			var _edit := LineEdit.new()
			_edit.text = str(value)
			bbDefaultBox.add_child(_edit)
		"bool":
			var _check := CheckButton.new()
			_check.button_pressed = bool(value)
			bbDefaultBox.add_child(_check)
		_:
			var _spin := SpinBox.new()
			_spin.min_value = -1000000
			_spin.max_value = 1000000
			_spin.step = 1
			_spin.value = float(value) if (value is int or value is float) else 0
			bbDefaultBox.add_child(_spin)


func BbDefaultValue() -> Variant:
	if bbDefaultBox == null or bbDefaultBox.get_child_count() == 0:
		return BbTypeDefault(BbTypeId())
	var _control := bbDefaultBox.get_child(0)
	if _control is SpinBox:
		return int(round((_control as SpinBox).value))
	if _control is CheckButton:
		return bool((_control as CheckButton).button_pressed)
	if _control is LineEdit:
		return str((_control as LineEdit).text)
	return BbTypeDefault(BbTypeId())


func OnBbDialogConfirmed() -> void:
	var _key := bbPendingKey.strip_edges()
	if _key.is_empty():
		_key = NewBbKey()
	if _key.begins_with("emotion.") or _key.begins_with("cd."):
		SetStatus("情绪值由情绪层写、冷却标记由冷却节点写，不能登记成用户变量。")
		return
	var _name := bbNameEdit.text.strip_edges()
	if _name.is_empty():
		_name = UniqueBbName("变量")
	for _i in range(blackboard.size()):
		if _i == bbEditIndex:
			continue
		if str((blackboard[_i] as Dictionary).get("name", "")) == _name:
			SetStatus("这个中文名已经用过，换一个。")
			return
	var _varData := {
		"key": _key,
		"name": _name,
		"type": BbTypeId(),
		"default": BbDefaultValue(),
	}
	if bbEditIndex >= 0 and bbEditIndex < blackboard.size():
		blackboard[bbEditIndex] = _varData
	else:
		blackboard.append(_varData)
	MarkDirty()
	RefreshBlackboardPage()
	if not selectedId.is_empty() and nodes.has(selectedId):
		LoadNodeIntoSidebar(selectedId)
	SetStatus("黑板变量已保存：" + BbDisplay(_varData))


func RefreshBlackboardPage() -> void:
	if bbList == null:
		return
	for _child in bbList.get_children():
		bbList.remove_child(_child)
		_child.queue_free()
	var _used := UsedBbKeys()
	if blackboard.is_empty() and _used.is_empty():
		var _empty := Label.new()
		_empty.text = "图中还没有用到黑板变量。点「＋ 新增变量」先定变量，再在节点参数里选它。"
		_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		bbList.add_child(_empty)
	var _header := HBoxContainer.new()
	bbList.add_child(_header)
	_header.add_child(BbCell("变量名", 160))
	_header.add_child(BbCell("类型", 70))
	_header.add_child(BbCell("初值", 110))
	_header.add_child(BbCell("使用处", 0))
	for _i in range(blackboard.size()):
		var _varData: Dictionary = blackboard[_i]
		var _row := HBoxContainer.new()
		bbList.add_child(_row)
		var _key := str(_varData.get("key", ""))
		_row.add_child(BbCell(BbDisplay(_varData), 160))
		_row.add_child(BbCell(BbTypeLabel(str(_varData.get("type", "number"))), 70))
		_row.add_child(BbCell(FormatBbDefault(_varData.get("default", "")), 110))
		_row.add_child(BbCell(UsageText(_used.get(_key, [])), 0))
		var _editButton := Button.new()
		_editButton.text = "编辑"
		var _index := _i
		_editButton.pressed.connect(func() -> void: OpenBbDialog(_index, ""))
		_row.add_child(_editButton)
		var _delButton := Button.new()
		_delButton.text = "删除"
		var _delKey := _key
		_delButton.pressed.connect(func() -> void: DeleteBbVar(_delKey))
		_row.add_child(_delButton)
	# 图中已用、但没登记的键：亮出来；系统键只展示，普通键可一键登记。
	var _undeclaredIndex := 0
	for _key in _used.keys():
		if not BbVarOf(str(_key)).is_empty():
			continue
		var _keyText := str(_key)
		var _sysLabel := SystemKeyLabel(_keyText)
		var _displayName := _sysLabel
		if _displayName.is_empty():
			_undeclaredIndex += 1
			_displayName = "未登记变量 %d" % _undeclaredIndex
		var _row := HBoxContainer.new()
		bbList.add_child(_row)
		var _nameCell := BbCell(_displayName, 160)
		_nameCell.modulate = Color(0.72, 0.82, 0.95) if not _sysLabel.is_empty() else Color(1.0, 0.75, 0.45)
		_row.add_child(_nameCell)
		_row.add_child(BbCell("系统键" if not _sysLabel.is_empty() else "—", 70))
		_row.add_child(BbCell("—", 110))
		_row.add_child(BbCell(UsageText(_used[_key]), 0))
		if _sysLabel.is_empty():
			var _addButton := Button.new()
			_addButton.text = "登记"
			_addButton.pressed.connect(func() -> void: OpenBbDialog(-1, _keyText))
			_row.add_child(_addButton)
	var _sep := HSeparator.new()
	bbList.add_child(_sep)
	var _sysTitle := Label.new()
	_sysTitle.text = "系统键（只读约定）"
	bbList.add_child(_sysTitle)
	for _entry in systemKeys:
		if _entry is Dictionary:
			var _line := Label.new()
			_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			_line.text = "· " + str(_entry.get("label", ""))
			_line.modulate = Color(0.72, 0.78, 0.88)
			bbList.add_child(_line)
	var _emotionHint := Label.new()
	_emotionHint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var _emotionParts: Array = []
	for _emotion in emotionNames.keys():
		_emotionParts.append(str(emotionNames[_emotion]))
	_emotionHint.text = "对白可按情绪区分：" + "、".join(_emotionParts) + "（在内容数据中配置）"
	_emotionHint.modulate = Color(0.72, 0.78, 0.88)
	bbList.add_child(_emotionHint)


func BbCell(text: String, minWidth: int) -> Label:
	var _label := Label.new()
	_label.text = text
	_label.clip_text = true
	_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if minWidth > 0:
		_label.custom_minimum_size = Vector2(minWidth, 0)
	else:
		_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return _label


func FormatBbDefault(value: Variant) -> String:
	if value is bool:
		return "开" if bool(value) else "关"
	return str(value)


func UsageText(nodeIds: Variant) -> String:
	if not (nodeIds is Array) or (nodeIds as Array).is_empty():
		return "未使用"
	var _ids: Array = nodeIds
	var _labels := NodeLabels()
	var _names: Array = []
	for _nodeId in _ids:
		_names.append(str(_labels.get(str(_nodeId), NodeDisplay(str(_nodeId)))))
	if _names.size() <= 3:
		return "%d 处（%s）" % [_names.size(), "、".join(_names)]
	return "%d 处（%s…）" % [_names.size(), "、".join(_names.slice(0, 3))]


## 扫描图里所有读写黑板的地方：返回 key -> [node_id...]。
func UsedBbKeys() -> Dictionary:
	var _used: Dictionary = {}
	for _nodeId in nodes.keys():
		var _nodeData: Dictionary = nodes[_nodeId]
		var _nodeType := str(_nodeData.get("type", ""))
		var _props := AsDict(_nodeData.get("props", {}))
		var _key := ""
		if _nodeType == "condition":
			CollectBbCondKeys(_props, _used, str(_nodeId))
		elif _nodeType == "action":
			if IsBlackboardWrite(_props):
				_key = str(_props.get("key", ""))
			elif IsSocialAction(_props) and str(_props.get("target", "")).is_empty():
				_key = "target.npc"
		TrackBbUse(_used, _key, str(_nodeId))
	return _used


## 组合条件里也把 bb_* 键找出来（all / any / not 递归），黑板页签才看得到全貌。
func CollectBbCondKeys(cond: Variant, used: Dictionary, nodeId: String) -> void:
	if cond is Array:
		for _entry in cond:
			CollectBbCondKeys(_entry, used, nodeId)
		return
	if not (cond is Dictionary):
		return
	var _d: Dictionary = cond
	for _wrapper in ["all", "any"]:
		if _d.get(_wrapper) is Array:
			for _entry in _d[_wrapper]:
				CollectBbCondKeys(_entry, used, nodeId)
	if _d.has("not"):
		CollectBbCondKeys(_d.get("not"), used, nodeId)
	if str(_d.get("left", "")) == "bb":
		TrackBbUse(used, str(_d.get("key", "")), nodeId)


func TrackBbUse(used: Dictionary, key: String, nodeId: String) -> void:
	if key.is_empty():
		return
	if not used.has(key):
		used[key] = []
	if not (used[key] as Array).has(nodeId):
		(used[key] as Array).append(nodeId)


func IsBlackboardWrite(props: Dictionary) -> bool:
	var _kind := str(props.get("action", ""))
	return _kind == "set" or _kind == "add"


func IsSocialAction(props: Dictionary) -> bool:
	var _kind := str(props.get("action", ""))
	return _kind == "provoke" or _kind == "soothe"


## 从图里收集未登记的键：类型按 set 写入值推断（文本 / 数值），默认值给类型零值。
func CollectBbKeys() -> void:
	var _used := UsedBbKeys()
	var _added := 0
	for _key in _used.keys():
		var _keyText := str(_key)
		if not BbVarOf(_keyText).is_empty():
			continue
		# 系统键（情绪镜像 / 社交目标 / 冷却时间戳）不登记成用户变量。
		if _keyText.begins_with("emotion.") or _keyText.begins_with("cd.") or _keyText == "target.npc":
			continue
		var _typeId := InferBbType(_keyText)
		var _displayName := str(knownKeyNames.get(_keyText, "")).strip_edges()
		if _displayName.is_empty():
			_displayName = UniqueBbName("变量")
		blackboard.append({
			"key": _keyText,
			"name": _displayName,
			"type": _typeId,
			"default": BbTypeDefault(_typeId),
		})
		_added += 1
	blackboard.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("key", "")) < str(b.get("key", "")))
	if _added > 0:
		MarkDirty()
	RefreshBlackboardPage()
	SetStatus("已登记 %d 个黑板变量。" % _added)


func InferBbType(key: String) -> String:
	var _isText := key == "target.npc"
	for _nodeId in nodes.keys():
		var _nodeData: Dictionary = nodes[_nodeId]
		var _props := AsDict(_nodeData.get("props", {}))
		var _entries: Array = [_props]
		for _entry in _entries:
			if not (_entry is Dictionary):
				continue
			if IsBlackboardWrite(_entry) and str((_entry as Dictionary).get("key", "")) == key:
				var _value: Variant = (_entry as Dictionary).get("value", 0)
				if _value is String:
					_isText = true
				elif _value is bool:
					return "bool"
	return "string" if _isText else "number"


func DeleteBbVar(key: String) -> void:
	var _varData := BbVarOf(key)
	var _label := BbDisplay(_varData) if not _varData.is_empty() else "未登记变量"
	for _i in range(blackboard.size() - 1, -1, -1):
		if str((blackboard[_i] as Dictionary).get("key", "")) == key:
			blackboard.remove_at(_i)
	MarkDirty()
	RefreshBlackboardPage()
	if not selectedId.is_empty() and nodes.has(selectedId):
		LoadNodeIntoSidebar(selectedId)
	SetStatus("已删除黑板变量：" + _label)


# ------------------------------------------------------------------ 布局 / 模式

func OnSplitDragged(offset: int) -> void:
	if split == null or split.size.x <= 1.0:
		return
	splitRatio = clampf(float(offset) / split.size.x, 0.15, 0.85)


func ApplySplitRatio() -> void:
	if split == null:
		return
	var _total := split.size.x
	if _total <= 1.0:
		return
	split.split_offset = int(round(_total * splitRatio))


func RefreshVisibility() -> void:
	if tidyButton != null:
		tidyButton.visible = true


func RefreshTypeOptions() -> void:
	typeValues = []
	nodeTypePicker.clear()
	for _entry in SchemaTypes(kind):
		if not (_entry is Dictionary):
			continue
		var _typeId := str(_entry.get("id", ""))
		typeValues.append(_typeId)
		nodeTypePicker.add_item(str(_entry.get("label", _typeId)))
		nodeTypePicker.set_item_metadata(nodeTypePicker.item_count - 1, _typeId)


func RefreshAddTypes() -> void:
	addTypeValues = []
	addTypePicker.clear()
	var _entries := SchemaTypes(kind)
	# 参数表里的 _group 决定下拉分组，nodeGroupOrder 决定先显示哪组。
	# 分组标题是禁用项，不占真实类型（addTypeValues 里用空串占位）。
	var _groups: Array = []
	for _groupValue in AsArray(schema.get("nodeGroupOrder", [])):
		var _wanted := str(_groupValue)
		if _wanted.is_empty() or _groups.has(_wanted):
			continue
		for _entry in _entries:
			if _entry is Dictionary and str((_entry as Dictionary).get("group", "")) == _wanted:
				_groups.append(_wanted)
				break
	for _entry in _entries:
		if not (_entry is Dictionary):
			continue
		var _group := str((_entry as Dictionary).get("group", ""))
		if not _group.is_empty() and not _groups.has(_group):
			_groups.append(_group)
	var _added: Dictionary = {}
	for _group in _groups:
		addTypePicker.add_item("── %s ──" % _group)
		addTypePicker.set_item_disabled(addTypePicker.item_count - 1, true)
		addTypeValues.append("")
		for _entry in _entries:
			if not (_entry is Dictionary):
				continue
			if str((_entry as Dictionary).get("group", "")) != _group:
				continue
			var _typeId := str((_entry as Dictionary).get("id", ""))
			# 通用「条件」由下面那张条件清单替代：添加时直接选具体条件，不再先加空壳。
			if _typeId == "condition":
				_added[_typeId] = true
				continue
			# 业务条件按用途过滤：日常图不列棋战专用的那几个。
			if businessIds.has(_typeId) and not EntrySupports(_entry, unit):
				_added[_typeId] = true
				continue
			addTypeValues.append(_typeId)
			addTypePicker.add_item(str((_entry as Dictionary).get("label", _typeId)))
			addTypePicker.set_item_metadata(addTypePicker.item_count - 1, _typeId)
			_added[_typeId] = true
	for _entry in _entries:
		if not (_entry is Dictionary):
			continue
		var _typeId := str((_entry as Dictionary).get("id", ""))
		if _added.has(_typeId) or _typeId == "condition":
			continue
		addTypeValues.append(_typeId)
		addTypePicker.add_item(str((_entry as Dictionary).get("label", _typeId)))
		addTypePicker.set_item_metadata(addTypePicker.item_count - 1, _typeId)
	# 条件单独列成一组：在雨中 / 靠近主角 / 大于 / 小于…… 想用哪个直接加哪个，
	# 加出来就是图里一个条件节点，再和别的节点连线。
	addTypePicker.add_item("── 条件 ──")
	addTypePicker.set_item_disabled(addTypePicker.item_count - 1, true)
	addTypeValues.append("")
	for _checkEntry in AsArray(schema.get("checks", [])):
		if not (_checkEntry is Dictionary):
			continue
		var _checkId := str((_checkEntry as Dictionary).get("id", ""))
		if not EntrySupports(_checkEntry, unit):
			continue
		addTypeValues.append("cond:" + _checkId)
		addTypePicker.add_item(str((_checkEntry as Dictionary).get("label", _checkId)))
		addTypePicker.set_item_metadata(addTypePicker.item_count - 1, "cond:" + _checkId)
	# 默认选中第一个真实类型，避免默认停在分组标题上点“添加节点”没反应。
	for _i in range(addTypeValues.size()):
		if not str(addTypeValues[_i]).is_empty():
			addTypePicker.select(_i)
			break


## 新建行为树后标脏，交给保存流程。
func MarkDirty() -> void:
	dirty = true


func OnNewBt() -> void:
	ResetModel()
	kind = "behaviorTree"
	# 内部 ID 自动生成（界面不显示）；第一次保存时跟文件名对齐。
	treeId = NewAutoTreeId()
	treeIdAuto = true
	displayName = "新建行为树"
	filePath = ""
	nodes["root"] = {
		"type": "sequence",
		"props": {},
		"pos": Vector2(80, 80),
	}
	selectedId = "root"
	SyncEditors()
	RebuildGraph()
	CenterGraphView.call_deferred()
	LoadNodeIntoSidebar("root")
	SetStatus("已新建行为树：添加节点后在画布上从父节点拖一条线接到它，就是父子关系。")


func ResetModel() -> void:
	nodes.clear()
	edges.clear()
	nameToId.clear()
	idToName.clear()
	selectedId = ""
	selectedRef = ""
	importIssues.clear()
	treeId = ""
	displayName = ""
	filePath = ""
	layoutRow = 0
	dirty = false
	blackboard.clear()
	btManualLayout = false
	btCardSizes.clear()
	measureSeq += 1
	dragActive = false
	dragSyncing = false
	dragMulti.clear()
	lastOffsets.clear()
	if pathButton != null:
		pathButton.visible = false
	ClearParams()
	if bbList != null:
		RefreshBlackboardPage()


func SyncEditors() -> void:
	structuredSyncing = true
	displayNameEdit.text = displayName
	if unitPicker != null:
		for _i in range(unitPicker.item_count):
			if str(unitPicker.get_item_metadata(_i)) == unit:
				unitPicker.select(_i)
				break
	structuredSyncing = false
	SyncTreePicker()
	RefreshUsageLabel()
	RefreshVisibility()
	RefreshTypeOptions()
	RefreshAddTypes()


## 这张图被哪些人物使用 + 对白表覆盖（读 npcs.json / npcSpeech.json，只读）。
func RefreshUsageLabel() -> void:
	if usageLabel == null:
		return
	if unit == "battle":
		# 棋战图挂在数据上：敌人用 enemies.json 的 ai，英雄用 _role 推成 role_<_role>。
		var _enemyNames: Array = []
		for _row in DataRows("enemies.json"):
			if _row is Dictionary and str((_row as Dictionary).get("ai", "")) == treeId:
				_enemyNames.append(str((_row as Dictionary).get("name", (_row as Dictionary).get("id", ""))))
		var _heroNames: Array = []
		for _row in DataRows("heroes.json"):
			if not (_row is Dictionary):
				continue
			var _role := str((_row as Dictionary).get("role", "")).strip_edges()
			if not _role.is_empty() and "role" + str(_role).to_pascal_case() == treeId:
				_heroNames.append(str((_row as Dictionary).get("name", (_row as Dictionary).get("id", ""))))
		var _parts: Array = []
		if not _enemyNames.is_empty():
			_parts.append("敌人：" + "、".join(_enemyNames))
		if not _heroNames.is_empty():
			_parts.append("英雄：" + "、".join(_heroNames))
		usageLabel.text = "使用此图的单位：战斗 · " + ("；".join(_parts) if not _parts.is_empty()
			else "暂无（在 enemies.json 的 ai 字段、或英雄的 role 上挂载）")
		return
	# 日常图：人物按 _npcs.json 的 ai 字段挂；怪和鸟走执行器里的默认图，不按人物表挂。
	var _npcs := DataRows("npcs.json")
	var _names: Array = []
	var _speakers: Array = []
	var _speech := DataDict("npcSpeech.json")
	var _stateIds: Array = []
	# 行为树图没有“状态”概念；对白覆盖只按情绪/动作名看，这里保持空表即不显示覆盖率。
	for _row in _npcs:
		if not (_row is Dictionary):
			continue
		if str((_row as Dictionary).get("ai", "")) != treeId:
			continue
		var _npcName := str((_row as Dictionary).get("name", (_row as Dictionary).get("id", "")))
		_names.append(_npcName)
		var _npcId := str((_row as Dictionary).get("id", ""))
		var _speechRow := AsDict(_speech.get(_npcId, {}))
		if _speechRow.is_empty():
			_speakers.append("%s（无对白表）" % _npcName)
		elif not _stateIds.is_empty():
			var _stateKeys := AsDict(_speechRow.get("states", {}))
			var _covered := 0
			for _stateId in _stateIds:
				if _stateKeys.has(str(_stateId)):
					_covered += 1
			_speakers.append("%s（状态 %d/%d）" % [_npcName, _covered, _stateIds.size()])
		else:
			_speakers.append(_npcName)
	# 日常图既能挂人物，也能是怪/鸟的默认图；没有任何人物挂载时如实说清楚。
	var _text := "使用此图的单位：日常 · 人物：" + ("、".join(_names) if not _names.is_empty()
		else "暂无（人物在 npcs.json 的 ai 字段挂；怪/鸟用执行器里的默认图）")
	if not _speakers.is_empty():
		_text += "
对白覆盖：" + "、".join(_speakers)
	usageLabel.text = _text


## 图选择下拉的选中项同步（模式变了就按新模式重填列表）。
func SyncTreePicker() -> void:
	if treePicker == null:
		return
	# 模式变了（打开/新建了另一类图）就按新模式重填列表；同一模式只挪选中项。
	if pickerKind != kind:
		RefreshTreePicker()
		return
	suppressPicker = true
	var _found := 0
	for _i in range(treePicker.item_count):
		if not treeId.is_empty() and str(treePicker.get_item_metadata(_i)) == treeId:
			_found = _i
			break
	treePicker.select(_found)
	suppressPicker = false


func OpenPath(filePath: String) -> void:
	var _normalized := filePath.replace("\\", "/")
	if not _normalized.begins_with(aiDir + "/"):
		ShowMessage("只能打开 AI 图目录下的文件。")
		return
	if not FileAccess.file_exists(_normalized):
		ShowMessage("文件不存在。")
		return
	var _text := FileAccess.get_file_as_string(_normalized)
	var _parser := JSON.new()
	if _parser.parse(_text) != OK:
		ShowMessage("文件格式有误（第 %d 行）。" % _parser.get_error_line())
		return
	if not (_parser.data is Dictionary):
		ShowMessage("AI 图格式不正确。")
		return
	LoadFromData(_parser.data, _normalized)
	SetStatus("已打开《%s》。" % displayName)


## 旧图没有 unit 时按词表推断：出现棋战动作/条件就是战斗图，其余一律日常。
func InferUnit(raw: Dictionary) -> String:
	var _actions := {}
	var _checks := {}
	CollectVocab(raw, _actions, _checks)
	for _kind in ["cast", "defend", "retreat", "useItem"]:
		if _actions.has(_kind):
			return "battle"
	return "daily"


func CollectVocab(value: Variant, actions: Dictionary, checks: Dictionary) -> void:
	if value is Dictionary:
		for _key in (value as Dictionary).keys():
			var _keyText := str(_key)
			if _keyText == "action" and value[_key] is String:
				actions[str(value[_key])] = true
			elif _keyText == "check" and value[_key] is String:
				checks[str(value[_key])] = true
			CollectVocab(value[_key], actions, checks)
	elif value is Array:
		for _entry in value:
			CollectVocab(_entry, actions, checks)


func LoadFromData(raw: Dictionary, sourcePath: String) -> void:
	ResetModel()
	filePath = sourcePath
	kind = "behaviorTree"
	var _rawUnit := str(raw.get("unit", "")).to_lower().strip_edges()
	unit = _rawUnit if unitLabels.has(_rawUnit) else InferUnit(raw)
	var _rawName := str(raw.get("id", "")).strip_edges()
	if _rawName.is_empty():
		_rawName = sourcePath.get_file().get_basename()
	treeId = _rawName
	treeIdAuto = false
	displayName = str(raw.get("name", "")).strip_edges()
	if displayName.is_empty():
		displayName = "未命名图"
	blackboard = []
	for _entry in AsArray(AsDict(raw.get("blackboard", {})).get("vars", [])):
		if _entry is Dictionary and not str((_entry as Dictionary).get("key", "")).strip_edges().is_empty():
			blackboard.append({
				"key": str((_entry as Dictionary).get("key", "")).strip_edges(),
				"name": str((_entry as Dictionary).get("name", "")),
				"type": str((_entry as Dictionary).get("type", "number")),
				"default": (_entry as Dictionary).get("default", 0),
			})
	var _editorMeta := {}
	if raw.get("editor") is Dictionary:
		_editorMeta = raw.get("editor")
	ImportBt(raw)
	ApplyPositions(_editorMeta)
	selectedId = FirstNodeId()
	SyncEditors()
	RebuildGraph()
	if not btManualLayout:
		CenterGraphView.call_deferred()
	if not selectedId.is_empty():
		LoadNodeIntoSidebar(selectedId)
	RefreshBlackboardPage()
	dirty = false


func ImportBt(raw: Dictionary) -> void:
	var _tree: Variant = raw.get("tree", null)
	var _root: Variant = null
	if _tree is Dictionary:
		var _treeDict: Dictionary = _tree
		_root = _treeDict.get("root", null)
		if _root == null and _treeDict.has("type"):
			_root = _treeDict
	elif raw.get("root") is Dictionary:
		_root = raw.get("root")
	if not (_root is Dictionary):
		importIssues.append("行为树缺少根节点。")
		return
	ImportBtNode(_root, "", 0)


func ImportBtNode(node: Dictionary, parentId: String, depth: int) -> void:
	if depth > 64:
		importIssues.append("行为树层级过深，已截断")
		return
	var _nodeId := str(node.get("id", "")).strip_edges()
	if _nodeId.is_empty():
		_nodeId = "node%d" % (nodes.size() + 1)
	while nodes.has(_nodeId):
		importIssues.append("有重复的节点标识，已自动改名。")
		_nodeId = _nodeId + "Dup"
	var _nodeType := str(node.get("type", "action")).to_lower().strip_edges()
	var _props: Dictionary = {}
	if node.get("props") is Dictionary:
		_props = (node.get("props") as Dictionary).duplicate(true)
	else:
		for _key in node.keys():
			var _keyText := str(_key)
			if _keyText != "id" and _keyText != "type" and _keyText != "children":
				_props[_keyText] = node[_key]
	var _pos := Vector2(80 + depth * 240, 80 + layoutRow * 130)
	layoutRow += 1
	nodes[_nodeId] = {"type": _nodeType, "props": _props, "pos": _pos}
	if not parentId.is_empty():
		AddEdge(parentId, _nodeId)
	var _children: Variant = node.get("children", [])
	if _children is Array:
		for _child in _children:
			if _child is Dictionary:
				ImportBtNode(_child, _nodeId, depth + 1)


## 把编辑器的位置/折叠等视图状态写回节点。
func ApplyPositions(editorMeta: Variant) -> void:
	if not (editorMeta is Dictionary):
		return
	var _metaDict: Dictionary = editorMeta
	btManualLayout = bool(_metaDict.get("layoutManual", false))
	ApplyCollapsedMeta(_metaDict.get("collapsed", []))
	ApplyNoteFoldMeta(_metaDict.get("collapsedNotes", []))
	ApplyCardCollapsedMeta(_metaDict.get("cardCollapsed", []))
	var _positions: Variant = _metaDict.get("positions", null)
	if not (_positions is Dictionary):
		return
	var _positionMap: Dictionary = _positions
	for _nodeId in _positionMap.keys():
		var _key := str(_nodeId)
		if not nodes.has(_key):
			continue
		var _value: Variant = _positionMap[_nodeId]
		if _value is Array:
			var _pair: Array = _value
			if _pair.size() >= 2:
				nodes[_key]["pos"] = Vector2(float(_pair[0]), float(_pair[1]))
		elif _value is Dictionary:
			var _pairDict: Dictionary = _value
			nodes[_key]["pos"] = Vector2(float(_pairDict.get("x", 80)), float(_pairDict.get("y", 80)))


## 折叠状态属于编辑器视图：只从 editor.collapsed 读，不进运行时树数据。
func ApplyCollapsedMeta(raw: Variant) -> void:
	if not (raw is Array):
		return
	for _entry in raw:
		var _key := str(_entry)
		if nodes.has(_key):
			(nodes[_key] as Dictionary)["collapsed"] = true


## 说明折叠：同样只存在 editor.collapsed_notes 里。
func ApplyNoteFoldMeta(raw: Variant) -> void:
	if not (raw is Array):
		return
	for _entry in raw:
		var _key := str(_entry)
		if nodes.has(_key):
			(nodes[_key] as Dictionary)["noteFolded"] = true


## 卡片正文折叠（只留标题）：存在 editor.card_collapsed，和整支折叠分开。
func ApplyCardCollapsedMeta(raw: Variant) -> void:
	if not (raw is Array):
		return
	for _entry in raw:
		var _key := str(_entry)
		if nodes.has(_key):
			(nodes[_key] as Dictionary)["cardCollapsed"] = true


# ------------------------------------------------------------------ 保存

func OnDisplayNameChanged(text: String) -> void:
	if structuredSyncing:
		return
	displayName = text.strip_edges()
	MarkDirty()


## 改用途：只改过滤，不动已有节点；已有不支持的动作/条件由校验报出，避免静默丢。
func OnUnitChanged(index: int) -> void:
	if structuredSyncing or index < 0 or unitPicker == null:
		return
	var _unit := str(unitPicker.get_item_metadata(index))
	if _unit.is_empty() or _unit == unit:
		return
	unit = _unit
	MarkDirty()
	if not selectedId.is_empty() and nodes.has(selectedId):
		LoadNodeIntoSidebar(selectedId)
	RefreshNodePicker()
	SetStatus("用途已改为「%s」；当前图里不支持的动作/条件会在校验里报出。" % UnitLabel(unit))


func OnSave() -> void:
	if treeId.is_empty():
		treeId = "aiTree"
	if filePath.is_empty():
		var _defaultPath := aiDir + "/" + SafeFileId(treeId) + ".json"
		WriteFile(_defaultPath)
	else:
		WriteFile(filePath)


## 「另存为新图」= 在内存里复制一张新图（新内部 ID + 「副本」名），点「保存」才落盘。
## 不再弹英文文件对话框：文件 ID 自动生成，界面只认中文图名。
func OnSaveAs() -> void:
	filePath = ""
	treeId = NewAutoTreeId()
	treeIdAuto = true
	displayName = (displayName + " 副本").strip_edges()
	structuredSyncing = true
	displayNameEdit.text = displayName
	structuredSyncing = false
	SyncTreePicker()
	dirty = true
	SetStatus("已复制为新图「%s」，点「保存」写入 AI 图目录。" % displayName)


## 新图/副本的内部 ID：时间戳 + 冲突序号（界面不显示）。
func NewAutoTreeId() -> String:
	var _base := "aiTree%d" % int(Time.get_unix_time_from_system())
	var _candidate := _base
	var _counter := 2
	while FileAccess.file_exists(aiDir + "/" + _candidate + ".json"):
		_candidate = "%s%d" % [_base, _counter]
		_counter += 1
	return _candidate


func WriteFile(targetPath: String) -> void:
	var _normalized := targetPath.replace("\\", "/")
	if not _normalized.begins_with(aiDir + "/"):
		ShowMessage("只能保存到 AI 图目录。")
		return
	if not _normalized.to_lower().ends_with(".json"):
		_normalized = _normalized + ".json"
	SyncPositions()
	var _errors := ValidateModel()
	if not _errors.is_empty():
		ShowMessage("校验未通过，已取消保存：\n" + "\n".join(_errors))
		return
	var _baseName := _normalized.get_file().get_basename()
	if treeId.is_empty() or treeIdAuto or treeId.begins_with("new"):
		treeId = _baseName
		treeIdAuto = false
	displayName = displayNameEdit.text.strip_edges()
	if displayName.is_empty():
		displayName = "未命名图"
	var _dirPath := _normalized.get_base_dir()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_dirPath))
	var _file := FileAccess.open(_normalized, FileAccess.WRITE)
	if _file == null:
		ShowMessage("无法写入文件（错误码 %d）。" % FileAccess.get_open_error())
		return
	var _data := ExportData()
	_file.store_string(JSON.stringify(_data, "  ", false) + "\n")
	_file.close()
	filePath = _normalized
	displayName = str(_data.get("name", treeId))
	structuredSyncing = true
	displayNameEdit.text = displayName
	structuredSyncing = false
	dirty = false
	RefreshTreePicker()
	RefreshBlackboardPage()
	RefreshUsageLabel()
	SetStatus("已保存《%s》。" % displayName)
	ShowMessage("保存成功。\n《%s》" % displayName)


func ExportData() -> Dictionary:
	return ExportBt()


func ExportBt() -> Dictionary:
	var _data := {
		"version": 1,
		"type": "behaviorTree",
		"unit": unit,
		"id": treeId,
		"name": displayName if not displayName.is_empty() else "未命名图",
		"tree": {},
	}
	var _rootId := FindBtRoot()
	if not _rootId.is_empty():
		_data["tree"] = {"root": ExportBtNode(_rootId, {}, 0)}
	_data["editor"] = {"positions": ExportPositions(), "layoutManual": btManualLayout}
	# 折叠是编辑器视图状态（不进运行时树）；只存节点 ID，读回时恢复。
	var _collapsed := CollapsedIds()
	if not _collapsed.is_empty():
		(_data["editor"] as Dictionary)["collapsed"] = _collapsed
	# 说明的折叠也是编辑器视图状态，和子节点折叠分开存。
	var _foldedNotes := NoteFoldedIds()
	if not _foldedNotes.is_empty():
		(_data["editor"] as Dictionary)["collapsedNotes"] = _foldedNotes
	# 卡片正文折叠（只留标题）也是编辑器视图状态，与整支折叠分开存。
	var _cardCollapsed := CardCollapsedIds()
	if not _cardCollapsed.is_empty():
		(_data["editor"] as Dictionary)["cardCollapsed"] = _cardCollapsed
	AttachBlackboard(_data)
	return _data


func ExportBtNode(nodeId: String, visiting: Dictionary, depth: int) -> Dictionary:
	if depth > 64 or visiting.has(nodeId) or not nodes.has(nodeId):
		return {}
	visiting[nodeId] = true
	var _nodeData: Dictionary = nodes[nodeId]
	var _result := {
		"id": nodeId,
		"type": str(_nodeData.get("type", "action")),
		"props": AsDict(_nodeData.get("props", {})).duplicate(true),
	}
	var _children: Array = []
	for _edge in edges:
		if str(_edge.get("from", "")) == nodeId:
			var _childId := str(_edge.get("to", ""))
			if nodes.has(_childId) and not visiting.has(_childId):
				var _childData := ExportBtNode(_childId, visiting, depth + 1)
				if not _childData.is_empty():
					_children.append(_childData)
	if not _children.is_empty():
		_result["children"] = _children
	visiting.erase(nodeId)
	return _result


func AttachBlackboard(data: Dictionary) -> void:
	if blackboard.is_empty():
		return
	var _vars: Array = []
	for _varData in blackboard:
		if not (_varData is Dictionary):
			continue
		var _key := str((_varData as Dictionary).get("key", "")).strip_edges()
		if _key.is_empty():
			continue
		_vars.append({
			"key": _key,
			"name": str((_varData as Dictionary).get("name", "")),
			"type": str((_varData as Dictionary).get("type", "number")),
			"default": (_varData as Dictionary).get("default", 0),
		})
	if not _vars.is_empty():
		data["blackboard"] = {"vars": _vars}


func ExportPositions() -> Dictionary:
	var _positions := {}
	for _nodeId in nodes.keys():
		var _nodeData: Dictionary = nodes[_nodeId]
		var _posValue: Variant = _nodeData.get("pos", Vector2(80, 80))
		var _pos := _posValue if _posValue is Vector2 else Vector2(80, 80)
		_positions[str(_nodeId)] = [_pos.x, _pos.y]
	return _positions


# ------------------------------------------------------------------ 图显示

func NodeDisplay(nodeId: String) -> String:
	if not nodes.has(nodeId):
		return "未知节点"
	var _nodeData: Dictionary = nodes[nodeId]
	var _nodeType := str(_nodeData.get("type", ""))
	var _props := AsDict(_nodeData.get("props", {}))
	match _nodeType:
		"condition":
			if ConditionIsComplex(_props):
				return "条件：组合条件"
			return "条件：" + CheckLabel(str(_props.get("check", "always")))
		"action":
			return "动作：" + KindLabel(str(_props.get("action", "cast")))
		"subtree":
			var _ref := str(_props.get("tree", "")).strip_edges()
			return "子树：" + (TreeDisplay(_ref) if not _ref.is_empty() else "未选引用图")
		_:
			return TypeLabel(_nodeType)


## 下拉里怎么认节点：条件/动作的名字本身就具体（「条件：怒气大于 59」）；
## 结构节点只有类型名（选择/顺序/子树…），一张树里好几个同名，补上说明首句才分得清。
func NodePickerDisplay(nodeId: String) -> String:
	var _base := NodeDisplay(nodeId)
	var _nodeData: Dictionary = nodes.get(nodeId, {})
	var _nodeType := str(_nodeData.get("type", ""))
	if _nodeType == "action":
		return _base
	if _nodeType == "condition":
		if bool(SchemaCheck(str((_nodeData.get("props", {}) as Dictionary).get("check", ""))).get("operator", false)):
			pass
		else:
			return _base
	var _note := NodeNoteOf(_nodeData).replace("\n", " ").strip_edges()
	if _note.is_empty():
		return _base
	if _note.length() > 14:
		_note = _note.substr(0, 14) + "…"
	return "%s · %s" % [_base, _note]


## 节点 ID -> 中文显示名；重名时加序号，保证下拉里能区分。
func NodeLabels() -> Dictionary:
	var _labels := {}
	var _counts := {}
	for _nodeId in nodes.keys():
		var _base := NodePickerDisplay(str(_nodeId))
		_counts[_base] = int(_counts.get(_base, 0)) + 1
		if int(_counts[_base]) > 1:
			_labels[str(_nodeId)] = "%s（%d）" % [_base, int(_counts[_base])]
		else:
			_labels[str(_nodeId)] = _base
	return _labels


## 过渡的来源/目标状态（从连线反查）。
func ParentOf(nodeId: String) -> String:
	for _edge in edges:
		if str(_edge.get("to", "")) == nodeId and nodes.has(str(_edge.get("from", ""))):
			return str(_edge.get("from", ""))
	return ""


## 按钮上只写现在选中了谁；清单在弹窗里（固定高度、可滚、可筛）。
func RefreshNodePicker() -> void:
	if nodePicker == null:
		return
	nodePicker.disabled = nodes.is_empty()
	FillNodePickerList()


func FillNodePickerList() -> void:
	if nodeList == null:
		return
	nodeList.clear()
	var _labels := NodeLabels()
	var _query := ""
	if nodeFilter != null:
		_query = nodeFilter.text.strip_edges()
	for _nodeId in nodes.keys():
		var _id := str(_nodeId)
		var _text := str(_labels.get(_id, NodeDisplay(_id)))
		if not _query.is_empty() and not _text.contains(_query):
			continue
		nodeList.add_item(_text)
		nodeList.set_item_metadata(nodeList.item_count - 1, _id)
		nodeList.set_item_tooltip(nodeList.item_count - 1, _text)
		if _id == selectedId:
			nodeList.select(nodeList.item_count - 1)


func OpenNodePicker() -> void:
	if nodePanel == null or nodes.is_empty():
		return
	if nodeFilter != null:
		nodeFilter.text = ""
		nodeFilter.placeholder_text = "筛选：这张图共 %d 个节点" % nodes.size()
	FillNodePickerList()
	nodePanel.size = Vector2i(380, 440)
	var _anchor := nodePicker.get_screen_position()
	nodePanel.popup(Rect2i(Vector2i(_anchor) + Vector2i(0, int(nodePicker.size.y) + 2),
		Vector2i(380, 440)))


func OnNodeListActivated(index: int) -> void:
	if nodeList == null or index < 0:
		return
	var _nodeId := str(nodeList.get_item_metadata(index))
	if nodePanel != null:
		nodePanel.hide()
	if _nodeId.is_empty() or not nodes.has(_nodeId):
		return
	selectedRef = ""
	if _nodeId == selectedId:
		return
	selectedId = _nodeId
	LoadNodeIntoSidebar(_nodeId)
	RebuildGraph()


## 用户手动拖过节点：保留当前位置，不再每次重建都自动整理。
func OnGraphEndMove() -> void:
	dragActive = false
	dragSyncing = false
	if applyingBtLayout:
		return
	SyncPositions()
	btManualLayout = true
	MarkDirty()


## 拖动开始：记下每个节点此刻的图坐标，之后按差值同步整棵子树。
func OnGraphBeginMove() -> void:
	dragActive = true
	dragSyncing = false
	SnapshotOffsets()
	dragMulti.clear()
	if graph == null:
		return
	for _nodeId in idToName.keys():
		var _graphNode := graph.get_node_or_null(NodePath(str(idToName[_nodeId])))
		if _graphNode is GraphNode and (_graphNode as GraphNode).selected:
			dragMulti[str(_nodeId)] = true


func SnapshotOffsets() -> void:
	lastOffsets.clear()
	if graph == null:
		return
	for _nodeId in idToName.keys():
		var _graphNode := graph.get_node_or_null(NodePath(str(idToName[_nodeId])))
		if _graphNode is GraphNode:
			lastOffsets[str(_nodeId)] = (_graphNode as GraphNode).position_offset


## 某个节点被移动：拖动期间把位移原样传给它的所有子孙（折叠隐藏的也算）。
## 布局/重建里的程序性位移只更新基准，不带动子树。
func OnGraphNodeMoved(nodeId: String) -> void:
	if graph == null or dragSyncing:
		return
	var _nodeName := str(idToName.get(nodeId, ""))
	if _nodeName.is_empty():
		return
	var _graphNode := graph.get_node_or_null(NodePath(_nodeName))
	if not (_graphNode is GraphNode):
		return
	var _now: Vector2 = (_graphNode as GraphNode).position_offset
	var _last: Variant = lastOffsets.get(nodeId, _now)
	if not (_last is Vector2):
		lastOffsets[nodeId] = _now
		return
	var _delta: Vector2 = _now - (_last as Vector2)
	lastOffsets[nodeId] = _now
	if _delta.length_squared() < 0.0001 or not dragActive:
		return
	dragSyncing = true
	var _moved := DescendantsOf(nodeId)
	# 多选拖动：被选中的子孙由它自己的事件搬，避免同一棵子树被搬两遍。
	var _blocked := {}
	if dragMulti.size() > 1:
		var _movedSet := {}
		for _childId in _moved:
			_movedSet[_childId] = true
		for _selId in dragMulti.keys():
			var _sid := str(_selId)
			if _sid == nodeId or not _movedSet.has(_sid):
				continue
			_blocked[_sid] = true
			for _childId in DescendantsOf(_sid):
				_blocked[_childId] = true
	for _childId in _moved:
		if _blocked.has(_childId):
			continue
		var _childName := str(idToName.get(_childId, ""))
		if _childName.is_empty():
			continue
		var _childNode := graph.get_node_or_null(NodePath(_childName))
		if _childNode is GraphNode:
			var _target := _childNode as GraphNode
			_target.position_offset += _delta
			lastOffsets[_childId] = _target.position_offset
	dragSyncing = false
	# 连线由 tree_graph 按节点实时位置重画，这里立刻重绘一次让拖动中也是连着的。
	graph.queue_redraw()


## 工具栏「整理布局」：放弃手动位置，恢复树形自动排列。
func OnTidyLayout() -> void:
	btManualLayout = false
	MarkDirty()
	RebuildGraph()
	CenterGraphView.call_deferred()
	SetStatus("已按树形整理行为树布局。")


## 树形布局（BT 习惯的形状）：
##   · 顺序 / 并行 / 重复 / 取反 / 冷却 / 强制成功失败：子节点竖着排（一条链往下走）；
##   · 选择 / 优先级选择 / 随机选择：分支横着排（一块挨一块），父节点居中在各块上方；
##   · 叶子只是一个卡片。
## 只写 nodes[*].pos，不碰 GraphNode；由 RebuildGraph 统一落位。
func ApplyBtLayout() -> void:
	if kind != "behaviorTree" or nodes.is_empty():
		return
	applyingBtLayout = true
	var _children: Dictionary = {}
	var _hasParent: Dictionary = {}
	var _order: Array = []
	for _nodeId in nodes.keys():
		var _id := str(_nodeId)
		_children[_id] = []
		_hasParent[_id] = false
		_order.append(_id)
	for _edge in edges:
		if not (_edge is Dictionary):
			continue
		var _fromId := str((_edge as Dictionary).get("from", ""))
		var _toId := str((_edge as Dictionary).get("to", ""))
		if _children.has(_fromId) and nodes.has(_toId):
			(_children[_fromId] as Array).append(_toId)
			_hasParent[_toId] = true
	var _roots: Array = []
	for _id in _order:
		if not bool(_hasParent[_id]):
			_roots.append(_id)
	if _roots.is_empty() and not _order.is_empty():
		_roots.append(_order[0])
	var _memo := {}
	var _placed := {}
	var _cursorX := 80.0
	var _maxY := 80.0
	for _root in _roots:
		var _rootId := str(_root)
		if _placed.has(_rootId):
			continue
		var _size := BtMeasure(_rootId, _children, _memo, {})
		BtPlace(_rootId, Vector2(_cursorX, 80.0), _children, _memo, _placed)
		_cursorX += _size.x + BT_H_GAP
		_maxY = maxf(_maxY, 80.0 + _size.y)
	# 环/孤立节点兜底：排到最底下一行，避免没有位置。
	var _fallbackY := _maxY + BT_V_STEP
	for _id in _order:
		if _placed.has(_id):
			continue
		(nodes[_id] as Dictionary)["pos"] = Vector2(_cursorX, _fallbackY)
		_cursorX += BtCardSize(str(_id)).x + BT_H_GAP
	applyingBtLayout = false


## 卡片实测尺寸；还没量到（新图首帧）时退回固定基准，保证先有位置可画。
func BtCardSize(nodeId: String) -> Vector2:
	var _measured: Variant = btCardSizes.get(nodeId, null)
	if _measured is Vector2 and (_measured as Vector2).x > 1.0 and (_measured as Vector2).y > 1.0:
		return _measured
	return Vector2(BT_NODE_W, BT_NODE_H)


## 量出一棵子树的包围盒（宽 × 高），带记忆避免重复计算。
## 节点自身的高宽取实测卡片尺寸：说明文字换行后卡片会比基准高，层距必须按真实高度算。
func BtMeasure(nodeId: String, children: Dictionary, memo: Dictionary, visiting: Dictionary) -> Vector2:
	if memo.has(nodeId):
		return memo[nodeId]
	if visiting.has(nodeId):
		return BtCardSize(nodeId)
	visiting[nodeId] = true
	var _kids := AsArray(children.get(nodeId, []))
	var _own := BtCardSize(nodeId)
	var _size: Vector2
	if _kids.is_empty():
		_size = _own
	else:
		# 孩子一律铺成一行：它们都是同一个父节点下的平级兄弟。
		var _width := 0.0
		var _height := 0.0
		for _kid in _kids:
			var _childSize := BtMeasure(str(_kid), children, memo, visiting)
			_width += _childSize.x
			_height = maxf(_height, _childSize.y)
		_width += BT_H_GAP * float(maxi(_kids.size() - 1, 0))
		_size = Vector2(maxf(_width, _own.x), _own.y + BT_V_GAP + _height)
	visiting.erase(nodeId)
	memo[nodeId] = _size
	return _size


## 按「origin = 这棵子树左上角」落位；父节点在块内水平居中，子节点按链/分支规则摆。
func BtPlace(nodeId: String, origin: Vector2, children: Dictionary,
		memo: Dictionary, placed: Dictionary) -> void:
	if placed.has(nodeId):
		return
	placed[nodeId] = true
	var _own := BtCardSize(nodeId)
	var _size: Vector2 = memo.get(nodeId, _own)
	var _kids := AsArray(children.get(nodeId, []))
	var _posX := origin.x + (_size.x - _own.x) * 0.5
	if not _kids.is_empty():
		# 居中于首尾子节点的中心（窄子块不会把父节点拉偏）。
		var _firstW: float = (memo.get(str(_kids[0]), BtCardSize(str(_kids[0]))) as Vector2).x
		var _lastW: float = (memo.get(str(_kids[_kids.size() - 1]),
			BtCardSize(str(_kids[_kids.size() - 1]))) as Vector2).x
		var _totalW := 0.0
		for _kid in _kids:
			_totalW += (memo.get(str(_kid), BtCardSize(str(_kid))) as Vector2).x + BT_H_GAP
		_totalW -= BT_H_GAP
		var _firstCenter := origin.x + _firstW * 0.5
		var _lastCenter := origin.x + _totalW - _lastW * 0.5
		_posX = (_firstCenter + _lastCenter) * 0.5 - _own.x * 0.5
	if nodes.has(nodeId):
		(nodes[nodeId] as Dictionary)["pos"] = Vector2(roundf(_posX), roundf(origin.y))
	if _kids.is_empty():
		return
	var _rowY := origin.y + _own.y + BT_V_GAP
	var _colX := origin.x
	for _kid in _kids:
		var _kidId := str(_kid)
		var _childSize: Vector2 = memo.get(_kidId, BtCardSize(_kidId))
		BtPlace(_kidId, Vector2(_colX, _rowY), children, memo, placed)
		_colX += _childSize.x + BT_H_GAP


## 自动布局后延迟一帧量卡片真实尺寸（说明换行后高度不一致），再排一次。
## 只对自动布局生效；手动布局、正在拖动的图都不碰。
func ScheduleMeasuredLayout() -> void:
	if graph == null or btManualLayout:
		return
	measureSeq += 1
	RelayoutWithMeasuredCards.call_deferred(measureSeq)


func RelayoutWithMeasuredCards(seq: int) -> void:
	if not is_inside_tree() or graph == null:
		return
	await get_tree().process_frame
	if seq != measureSeq or graph == null or btManualLayout or dragActive:
		return
	var _sizes := {}
	for _nodeId in nodes.keys():
		var _graphNode := graph.get_node_or_null(
			NodePath(str(idToName.get(str(_nodeId), "")))) as GraphNode
		if _graphNode == null:
			continue
		var _card := _graphNode.get_combined_minimum_size()
		if _card.x < 1.0 or _card.y < 1.0:
			continue
		_sizes[str(_nodeId)] = _card
	if _sizes.is_empty():
		return
	btCardSizes = _sizes
	ApplyBtLayout()
	applyingBtLayout = true
	for _nodeId in nodes.keys():
		var _graphNode := graph.get_node_or_null(
			NodePath(str(idToName.get(str(_nodeId), "")))) as GraphNode
		var _posValue: Variant = (nodes[_nodeId] as Dictionary).get("pos", Vector2.ZERO)
		if _graphNode != null and _posValue is Vector2:
			_graphNode.position_offset = _posValue
	applyingBtLayout = false
	SnapshotOffsets()
	graph.queue_redraw()


## 适应窗口：按所有节点的包围盒算出刚好装满的缩放与滚动位置。
## 上限 1.0（不放大到失真），下限用画布允许的最小缩放（大图就是缩到能看全）。
func OnFitView() -> void:
	FitGraphView()


func FitGraphView() -> void:
	if graph == null or nodes.is_empty():
		return
	var _minPos := Vector2(INF, INF)
	var _maxPos := Vector2(-INF, -INF)
	for _nodeId in nodes.keys():
		var _p: Variant = (nodes[_nodeId] as Dictionary).get("pos", Vector2.ZERO)
		if not (_p is Vector2):
			continue
		var _pos: Vector2 = _p
		var _card := BtCardSize(str(_nodeId))
		_minPos = Vector2(minf(_minPos.x, _pos.x), minf(_minPos.y, _pos.y))
		# 卡片高度是实测值：说明换行的节点更高，包围盒按真实尺寸算。
		_maxPos = Vector2(maxf(_maxPos.x, _pos.x + _card.x), maxf(_maxPos.y, _pos.y + _card.y))
	if _minPos.x == INF or graph.size.x <= 1.0 or graph.size.y <= 1.0:
		return
	var _margin := 40.0
	var _span := _maxPos - _minPos
	var _zoomX := (graph.size.x - _margin * 2.0) / maxf(_span.x, 1.0)
	var _zoomY := (graph.size.y - _margin * 2.0) / maxf(_span.y, 1.0)
	var _target := clampf(minf(_zoomX, _zoomY), graph.zoom_min, 1.0)
	graph.zoom = _target
	# 滚动偏移用图坐标：缩小后整图落进视口，居中留边。
	var _view := graph.size / _target
	graph.scroll_offset = Vector2(
		maxf(0.0, _minPos.x - (_view.x - _span.x) * 0.5),
		maxf(0.0, _minPos.y - (_view.y - _span.y) * 0.5))
	SetStatus("已适应窗口：缩放 %.2f×（%d 个节点）。" % [_target, nodes.size()])


## 打开/整理后把根节点放到画布可视区中间，避免根在右边看不见。
func CenterGraphView() -> void:
	if graph == null or graph.size.x <= 0.0:
		return
	var _rootId := FindBtRoot()
	if _rootId.is_empty() or not nodes.has(_rootId):
		return
	var _p: Vector2 = (nodes[_rootId] as Dictionary).get("pos", Vector2.ZERO)
	var _zoom := maxf(graph.zoom, 0.01)
	var _viewW := graph.size.x / _zoom
	var _rootW := BtCardSize(_rootId).x
	var _targetX := maxf(0.0, _p.x + _rootW * 0.5 - _viewW * 0.5)
	var _targetY := maxf(0.0, _p.y - 40.0 / _zoom)
	graph.scroll_offset = Vector2(_targetX, _targetY)


func RebuildGraph() -> void:
	if graph == null:
		return
	selectedRef = ""
	SyncPositions()
	if not btManualLayout:
		ApplyBtLayout()
	graph.clear_connections()
	for _child in graph.get_children():
		if _child is GraphNode:
			graph.remove_child(_child)
			_child.queue_free()
	nameToId.clear()
	idToName.clear()
	var _index := 0
	for _nodeId in nodes.keys():
		var _nodeData: Dictionary = nodes[_nodeId]
		var _graphNode := GraphNode.new()
		_graphNode.name = StringName("aiNode%d" % _index)
		_index += 1
		var _title := TypeLabel(str(_nodeData.get("type", "")))
		_graphNode.title = _title
		_graphNode.custom_minimum_size = Vector2(190, 0)
		# 标题栏两个按钮，职责分开：
		#   · "-" 整支折叠：隐藏子孙节点，卡片本身不动；
		#   · "▾" 只收起这张卡片的内容（只留标题），子节点依然显示。
		var _titlebar := _graphNode.get_titlebar_hbox()
		if _titlebar != null:
			if HasChildren(str(_nodeId)):
				_titlebar.add_child(MakeFoldButton(str(_nodeId)))
			_titlebar.add_child(MakeCardFoldButton(str(_nodeId)))
		var _posValue: Variant = _nodeData.get("pos", Vector2(80, 80))
		_graphNode.position_offset = _posValue if _posValue is Vector2 else Vector2(80, 80)
		_graphNode.set_meta("aiId", str(_nodeId))
		var _label := Label.new()
		_label.text = NodeSummary(str(_nodeId), _nodeData)
		_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_label.custom_minimum_size = Vector2(170, 0)
		_graphNode.add_child(_label)
		# 节点说明：选中侧栏可改，画布上以小字直接显示，不用点开就知道这个节点干什么。
		var _noteText := NodeNoteOf(_nodeData)
		if not _noteText.is_empty():
			# 说明区有自己的折叠三角：只收起说明文字，不动节点的子节点。
			var _noteFolded := bool(_nodeData.get("noteFolded", false))
			var _noteBar := HBoxContainer.new()
			_noteBar.add_theme_constant_override("separation", 4)
			var _noteTitle := Label.new()
			_noteTitle.text = "说明"
			_noteTitle.modulate = Color(0.60, 0.66, 0.76)
			_noteTitle.add_theme_font_size_override("font_size", 11)
			_noteBar.add_child(_noteTitle)
			var _noteSpacer := Control.new()
			_noteSpacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_noteBar.add_child(_noteSpacer)
			var _noteToggle := Button.new()
			_noteToggle.name = "noteToggle"
			_noteToggle.flat = true
			_noteToggle.focus_mode = Control.FOCUS_NONE
			_noteToggle.custom_minimum_size = Vector2(18, 16)
			_noteToggle.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			_noteToggle.text = "▸" if _noteFolded else "▾"
			_noteToggle.add_theme_font_size_override("font_size", 12)
			_noteToggle.add_theme_color_override("font_color", Color(0.84, 0.78, 0.58))
			_noteToggle.tooltip_text = "展开说明" if _noteFolded else "折叠说明"
			_noteToggle.pressed.connect(OnToggleNoteFold.bind(str(_nodeId)))
			_noteBar.add_child(_noteToggle)
			_graphNode.add_child(_noteBar)
			if not _noteFolded:
				var _noteLabel := Label.new()
				_noteLabel.name = "aiNote"
				_noteLabel.text = _noteText
				_noteLabel.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				_noteLabel.custom_minimum_size = Vector2(170, 0)
				_noteLabel.modulate = Color(0.68, 0.76, 0.88)
				_noteLabel.add_theme_font_size_override("font_size", 11)
				_graphNode.add_child(_noteLabel)
		_graphNode.set_slot(0, true, 0, Color(0, 0, 0, 0), true, 0, Color(0, 0, 0, 0))
		# 只收起卡片正文（标题栏保留）；子节点是独立 GraphNode，不受影响。
		if IsCardCollapsed(str(_nodeId)):
			var _titlebarRef := _graphNode.get_titlebar_hbox()
			for _sub in _graphNode.get_children():
				if _sub == _titlebarRef:
					continue
				if _sub is CanvasItem:
					(_sub as CanvasItem).visible = false
		graph.add_child(_graphNode)
		nameToId[str(_graphNode.name)] = str(_nodeId)
		idToName[str(_nodeId)] = str(_graphNode.name)
		_graphNode.position_offset_changed.connect(OnGraphNodeMoved.bind(str(_nodeId)))
		lastOffsets[str(_nodeId)] = _graphNode.position_offset
		if str(_nodeId) == selectedId:
			_graphNode.selected = true
	for _edge in edges:
			var _fromName := str(idToName.get(str(_edge.get("from", "")), ""))
			var _toName := str(idToName.get(str(_edge.get("to", "")), ""))
			if _fromName.is_empty() or _toName.is_empty():
				continue
			graph.connect_node(StringName(_fromName), 0, StringName(_toName), 0)
	ApplyCollapseVisibility()
	SnapshotOffsets()
	graph.queue_redraw()
	RefreshNodePicker()
	if graph.get_child_count() > 0:
		SetStatus("节点 %d 个，连接 %d 条。" % [nodes.size(), edges.size()])
	if not btManualLayout:
		ScheduleMeasuredLayout()


# ------------------------------------------------------------------ 折叠 / 子树拖动

## 直接子节点（按连线顺序）。
func ChildrenIds(nodeId: String) -> Array:
	var _out: Array = []
	for _edge in edges:
		if str(_edge.get("from", "")) == nodeId:
			var _toId := str(_edge.get("to", ""))
			if nodes.has(_toId):
				_out.append(_toId)
	return _out


func HasChildren(nodeId: String) -> bool:
	return not ChildrenIds(nodeId).is_empty()


## 所有子孙（不含自己；折叠隐藏的也算，拖动时要一起走）。
func DescendantsOf(nodeId: String) -> Array:
	var _out: Array = []
	var _seen := {nodeId: true}
	var _stack: Array = ChildrenIds(nodeId)
	while not _stack.is_empty():
		var _cur := str(_stack.pop_back())
		if _seen.has(_cur):
			continue
		_seen[_cur] = true
		_out.append(_cur)
		_stack.append_array(ChildrenIds(_cur))
	return _out


func IsCollapsed(nodeId: String) -> bool:
	var _nodeData: Dictionary = nodes.get(nodeId, {}) as Dictionary
	return bool(_nodeData.get("collapsed", false))


## 只收起卡片正文（标题仍显示），子节点不受影响。
func IsCardCollapsed(nodeId: String) -> bool:
	var _nodeData: Dictionary = nodes.get(nodeId, {}) as Dictionary
	return bool(_nodeData.get("cardCollapsed", false))


func CollapsedIds() -> Array:
	var _ids: Array = []
	for _nodeId in nodes.keys():
		if bool((nodes[_nodeId] as Dictionary).get("collapsed", false)):
			_ids.append(str(_nodeId))
	_ids.sort()
	return _ids


func NoteFoldedIds() -> Array:
	var _ids: Array = []
	for _nodeId in nodes.keys():
		if bool((nodes[_nodeId] as Dictionary).get("noteFolded", false)):
			_ids.append(str(_nodeId))
	_ids.sort()
	return _ids


## 卡片正文折叠的节点（只留标题）；与整支折叠、说明折叠分开存。
func CardCollapsedIds() -> Array:
	var _ids: Array = []
	for _nodeId in nodes.keys():
		if bool((nodes[_nodeId] as Dictionary).get("cardCollapsed", false)):
			_ids.append(str(_nodeId))
	_ids.sort()
	return _ids


## 被折叠祖先盖住的节点集合（这些节点在画布上隐藏，连线也一并隐藏）。
func HiddenByCollapse() -> Dictionary:
	var _hidden := {}
	for _nodeId in nodes.keys():
		var _id := str(_nodeId)
		if not IsCollapsed(_id):
			continue
		for _childId in DescendantsOf(_id):
			_hidden[_childId] = true
	return _hidden


func ApplyCollapseVisibility() -> void:
	if graph == null:
		return
	var _hidden := HiddenByCollapse()
	for _nodeId in idToName.keys():
		var _id := str(_nodeId)
		var _graphNode := graph.get_node_or_null(NodePath(str(idToName[_id])))
		if _graphNode is GraphNode:
			(_graphNode as GraphNode).visible = not _hidden.has(_id)
	graph.queue_redraw()


## 只折叠说明文字：节点和子节点都不动。
func OnToggleNoteFold(nodeId: String) -> void:
	if not nodes.has(nodeId):
		return
	var _nodeData: Dictionary = nodes[nodeId]
	if bool(_nodeData.get("noteFolded", false)):
		_nodeData.erase("noteFolded")
	else:
		_nodeData["noteFolded"] = true
	MarkDirty()
	RebuildGraph()


func OnToggleCollapse(nodeId: String) -> void:
	if not nodes.has(nodeId):
		return
	var _nodeData: Dictionary = nodes[nodeId]
	var _fold := not bool(_nodeData.get("collapsed", false))
	if _fold:
		_nodeData["collapsed"] = true
	else:
		_nodeData.erase("collapsed")
	MarkDirty()
	ApplyCollapseVisibility()
	RefreshFoldButton(nodeId)
	if _fold:
		SetStatus("已折叠「%s」：%d 个子孙节点隐藏（数据保留，点 + 展开）。"
			% [NodeDisplay(nodeId), DescendantsOf(nodeId).size()])
	else:
		SetStatus("已展开「%s」。" % NodeDisplay(nodeId))


## 只收起这张卡片的正文（标题和子节点都保留）。
func OnToggleCardCollapse(nodeId: String) -> void:
	if not nodes.has(nodeId):
		return
	var _nodeData: Dictionary = nodes[nodeId]
	if bool(_nodeData.get("cardCollapsed", false)):
		_nodeData.erase("cardCollapsed")
		SetStatus("已展开「%s」的卡片内容。" % NodeDisplay(nodeId))
	else:
		_nodeData["cardCollapsed"] = true
		SetStatus("已收起「%s」的卡片内容（子节点仍显示，点 ▸ 展开）。"
			% NodeDisplay(nodeId))
	MarkDirty()
	RebuildGraph()


## 标题栏 "-" 按钮：折叠整支（隐藏子孙），卡片本身不动。
func MakeFoldButton(nodeId: String) -> Button:
	var _fold := Button.new()
	_fold.name = "foldButton"
	_fold.flat = true
	_fold.focus_mode = Control.FOCUS_NONE
	_fold.custom_minimum_size = Vector2(20, 20)
	_fold.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_fold.text = "+" if IsCollapsed(nodeId) else "-"
	_fold.add_theme_font_size_override("font_size", 16)
	_fold.add_theme_color_override("font_color", Color(0.84, 0.78, 0.58))
	_fold.add_theme_color_override("font_hover_color", Color(1.0, 0.94, 0.72))
	_fold.tooltip_text = "展开整支" if IsCollapsed(nodeId) else "折叠整支（隐藏子孙节点）"
	_fold.pressed.connect(OnToggleCollapse.bind(nodeId))
	return _fold


## 标题栏 "▾" 按钮：只收起卡片正文，子节点仍然显示。
func MakeCardFoldButton(nodeId: String) -> Button:
	var _fold := Button.new()
	_fold.name = "cardFoldButton"
	_fold.flat = true
	_fold.focus_mode = Control.FOCUS_NONE
	_fold.custom_minimum_size = Vector2(20, 20)
	_fold.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_fold.text = "▸" if IsCardCollapsed(nodeId) else "▾"
	_fold.add_theme_font_size_override("font_size", 16)
	_fold.add_theme_color_override("font_color", Color(0.84, 0.78, 0.58))
	_fold.add_theme_color_override("font_hover_color", Color(1.0, 0.94, 0.72))
	_fold.tooltip_text = "展开卡片内容" if IsCardCollapsed(nodeId) else "只收起卡片内容（子节点仍显示）"
	_fold.pressed.connect(OnToggleCardCollapse.bind(nodeId))
	return _fold


func RefreshFoldButton(nodeId: String) -> void:
	if graph == null:
		return
	var _nodeName := str(idToName.get(nodeId, ""))
	if _nodeName.is_empty():
		return
	var _graphNode := graph.get_node_or_null(NodePath(_nodeName)) as GraphNode
	if _graphNode == null:
		return
	var _titlebar := _graphNode.get_titlebar_hbox()
	if _titlebar == null:
		return
	var _fold := _titlebar.get_node_or_null("foldButton") as Button
	var _hasChildren := HasChildren(nodeId)
	if _hasChildren and _fold == null:
		# 连线上新增子节点：补上 "-" 按钮，并保持在 "▾" 左边。
		var _cardFold := _titlebar.get_node_or_null("cardFoldButton") as Button
		var _button := MakeFoldButton(nodeId)
		_titlebar.add_child(_button)
		if _cardFold != null:
			_titlebar.move_child(_button, _cardFold.get_index())
	elif not _hasChildren and _fold != null:
		_titlebar.remove_child(_fold)
		_fold.queue_free()
	elif _fold != null:
		var _folded := IsCollapsed(nodeId)
		_fold.text = "+" if _folded else "-"
		_fold.tooltip_text = "展开整支" if _folded else "折叠整支（隐藏子孙节点）"


## 节点说明：props.note 是用户在面板里手写/修改的说明。
## 兼容早期写进 props.desc 的节点（只读回退，不改写数据）。
func NodeNoteOf(nodeData: Dictionary) -> String:
	var _props := AsDict(nodeData.get("props", {}))
	var _note := str(_props.get("note", "")).strip_edges()
	if _note.is_empty():
		_note = str(_props.get("desc", "")).strip_edges()
	return _note


## 写节点说明：空串就删掉这个键，保持数据干净。
func SetNodeNote(ownerId: String, text: String) -> void:
	if ownerId.is_empty() or not nodes.has(ownerId):
		return
	var _nodeData: Dictionary = nodes[ownerId]
	var _props := AsDict(_nodeData.get("props", {})).duplicate(true)
	var _trimmed := text.strip_edges()
	if _trimmed.is_empty():
		_props.erase("note")
	else:
		_props["note"] = text
	_nodeData["props"] = _props
	nodes[ownerId] = _nodeData
	MarkDirty()
	RebuildGraph()


func NodeSummary(nodeId: String, nodeData: Dictionary) -> String:
	var _nodeType := str(nodeData.get("type", ""))
	var _props := AsDict(nodeData.get("props", {}))
	var _childCount := 0
	for _edge in edges:
		if str(_edge.get("from", "")) == nodeId:
			_childCount += 1
	match _nodeType:
		"condition":
			if ConditionIsComplex(_props):
				return "名称：组合条件"
			return CheckSummary(_props)
		_:
			pass
	if businessIds.has(_nodeType):
		return BusinessSummary(_nodeType, _props)
	match _nodeType:
		"action":
			return ActionSummary(_props)
		"subtree":
			var _ref := str(_props.get("tree", "")).strip_edges()
			return "引用图：" + (TreeDisplay(_ref) if not _ref.is_empty() else "（未选）")
		"sequence":
			if _childCount == 0:
				return "还没接子节点：按顺序执行，全部成功才算成功"
			return "按顺序执行下面 %d 步：每步成功才继续" % _childCount
		"selector":
			if _childCount == 0:
				return "还没接子节点：从上往下试，命中一个就停"
			return "从上往下试 %d 个分支：命中一个就停" % _childCount
		"prioritySelector":
			return "按优先级从大到小选（%d 个分支）" % _childCount
		"parallel":
			return "同时跑 %d 个分支（动作只取第一个）" % _childCount
		"randomSelector":
			return "随机挑 1 个分支（共 %d 个）" % _childCount
		"inverter":
			return "把子节点的结果反过来（成功变失败）"
		"cooldown":
			return "冷却中整支失败（%d 个子节点）" % _childCount
		"forceSuccess":
			return "子节点失败也当成功（%d 个子节点）" % _childCount
		"forceFail":
			return "子节点成功也当失败（%d 个子节点）" % _childCount
		"repeat":
			return "把子节点重复 %s 次" % str(_props.get("times", 1))
		_:
			return "子节点：%d" % _childCount


## 业务条件节点摘要：节点名 + 它自己的参数（按业务表里的字段走）。
func BusinessSummary(nodeType: String, props: Dictionary) -> String:
	var _text := "名称：" + TypeLabel(nodeType)
	for _field in AsArray(nodeFields.get(nodeType, [])):
		if not (_field is Dictionary):
			continue
		var _key := str((_field as Dictionary).get("key", ""))
		if not props.has(_key):
			continue
		_text += "
%s：%s" % [str((_field as Dictionary).get("label", _key)),
			ValueDisplay(_field, props.get(_key))]
	return _text


## 条件摘要：中文条件名 + 目标（NPC/状态/技能/物品/任务）+ 数值（带单位）。
func CheckSummary(cond: Dictionary) -> String:
	var _check := str(cond.get("check", "always"))
	var _text := "名称：" + CheckLabel(_check)
	var _entry := SchemaCheck(_check)
	if bool(_entry.get("operator", false)):
		var _leftId := str(cond.get("left", ""))
		var _leftLabel := _leftId
		for _item in AsArray(schema.get("leftValues", [])):
			if _item is Dictionary and str((_item as Dictionary).get("id", "")) == _leftId:
				_leftLabel = str((_item as Dictionary).get("label", _leftId))
				break
		_text += "
左值：" + _leftLabel
		var _theKey := str(cond.get("key", "")).strip_edges()
		if not _theKey.is_empty():
			_text += " · " + BbKeyDisplay(_theKey)
		if _check != "exists":
			_text += "
数值：" + str(cond.get("value", ""))
		return _text
	var _fields := AsArray(_entry.get("fields", []))
	for _field in _fields:
		if not (_field is Dictionary):
			continue
		var _key := str((_field as Dictionary).get("key", ""))
		if not cond.has(_key):
			continue
		var _value: Variant = cond.get(_key)
		if _key == "key":
			_text += "\n目标：" + ValueDisplay(_field, _value)
		elif _key == "value":
			_text += "\n数值：" + ValueDisplay(_field, _value)
	return _text


## 动作摘要：中文动作名 + 关键参数（写变量 / 引用图 / 技能 / 道具）。
func ActionSummary(props: Dictionary) -> String:
	var _kind := str(props.get("action", "cast"))
	var _text := "名称：" + KindLabel(_kind)
	if _kind == "cast":
		var _skill := str(props.get("skillId", ""))
		if not _skill.is_empty():
			_text += "\n技能：" + SkillDisplay(_skill)
		else:
			_text += "\n按标签：" + SkillTagLabel(str(props.get("tag", "attack")))
	elif _kind == "set" or _kind == "add":
		_text += "\n" + BbWriteSummary(props)
	elif _kind == "useItem":
		var _item := str(props.get("item", ""))
		_text += "\n道具：" + (ItemDisplay(_item) if not _item.is_empty() else "（自动挑）")
	return _text


func BbWriteSummary(props: Dictionary) -> String:
	var _key := str(props.get("key", ""))
	var _valueText := ValueText(props.get("value", ""))
	if str(bbValueSources.get(_key, "")) == "npc":
		_valueText = NpcDisplay(str(props.get("value", "")))
	return "变量：%s = %s" % [BbKeyDisplay(_key), _valueText]


func NpcDisplay(npcId: String) -> String:
	for _option in NpcOptions():
		if _option is Dictionary and SameValue((_option as Dictionary).get("value", ""), npcId):
			return str((_option as Dictionary).get("label", "未知人物"))
	return "未知人物"


func SkillDisplay(skillId: String) -> String:
	for _option in SkillOptions():
		if _option is Dictionary and SameValue((_option as Dictionary).get("value", ""), skillId):
			return str((_option as Dictionary).get("label", "未知技能"))
	return "未知技能"


func ItemDisplay(itemId: String) -> String:
	for _option in ItemOptions():
		if _option is Dictionary and SameValue((_option as Dictionary).get("value", ""), itemId):
			return str((_option as Dictionary).get("label", "未知物品"))
	return "未知物品"


## 字段值的中文显示：下拉类走数据表/黑板中文名，数值带单位。
func ValueDisplay(field: Dictionary, value: Variant) -> String:
	var _fieldType := str(field.get("type", "text"))
	match _fieldType:
		"npc":
			for _option in NpcOptions():
				if _option is Dictionary and SameValue((_option as Dictionary).get("value", ""), value):
					return str((_option as Dictionary).get("label", "未知人物"))
			return "未知人物"
		"status":
			for _option in StatusOptions():
				if _option is Dictionary and SameValue((_option as Dictionary).get("value", ""), value):
					return str((_option as Dictionary).get("label", "未知状态"))
			return "未知状态"
		"skill":
			return SkillDisplay(IdText(value))
		"item":
			return ItemDisplay(IdText(value))
		"quest":
			for _option in QuestOptions():
				if _option is Dictionary and SameValue((_option as Dictionary).get("value", ""), value):
					return str((_option as Dictionary).get("label", "未知任务"))
			return "未知任务"
		"tree":
			return TreeDisplay(str(value))
		"bbKey":
			return BbKeyDisplay(str(value))
		"event":
			return str(emotionEvents.get(str(value), "未知事件"))
		"speechLine":
			for _option in SpeechLineOptions():
				if _option is Dictionary and SameValue((_option as Dictionary).get("value", ""), value):
					return str((_option as Dictionary).get("label", "未知台词"))
			return "未知台词"
		"skillTag":
			return SkillTagLabel(str(value))
		"enum":
			for _option in AsArray(field.get("options", [])):
				if _option is Dictionary and SameValue((_option as Dictionary).get("value", ""), value):
					return str((_option as Dictionary).get("label", "未知选项"))
			return "未知选项"
	var _suffix := str(field.get("suffix", ""))
	if value is Array:
		return "%s ~ %s%s" % [
			ValueText(value[0]) if value.size() > 0 else "",
			ValueText(value[1]) if value.size() > 1 else "", _suffix]
	return ValueText(value) + _suffix


## 数值显示：整数值不显示 .0；其余保留两位以内。
func ValueText(value: Variant) -> String:
	if value is int:
		return str(value)
	if value is float:
		if is_equal_approx(value, roundf(value)):
			return str(int(roundf(value)))
		return String.num(value, 2)
	if value is bool:
		return "开" if bool(value) else "关"
	return str(value)


func SyncPositions() -> void:
	if graph == null:
		return
	for _nodeId in idToName.keys():
		var _nodeName := str(idToName[_nodeId])
		var _graphNode := graph.get_node_or_null(NodePath(_nodeName))
		if _graphNode is GraphNode:
			if nodes.has(_nodeId):
				var _newPos: Vector2 = (_graphNode as GraphNode).position_offset
				var _oldPos: Variant = (nodes[_nodeId] as Dictionary).get("pos", Vector2(80, 80))
				if not (_oldPos is Vector2) or (_oldPos as Vector2).distance_to(_newPos) > 0.5:
					nodes[_nodeId]["pos"] = _newPos
					MarkDirty()


func OnNodeSelected(node: Node) -> void:
	if not (node is GraphNode):
		return
	var _nodeId := str(node.get_meta("aiId", ""))
	if _nodeId.is_empty() or not nodes.has(_nodeId):
		return
	selectedRef = ""
	if _nodeId == selectedId:
		return
	selectedId = _nodeId
	LoadNodeIntoSidebar(_nodeId)


func OnNodeDeselected(node: Node) -> void:
	if node is GraphNode:
		pass


func OnDeleteSelected() -> void:
	if selectedId.is_empty():
		SetStatus("没有选中的节点。")
		return
	DeleteIds([selectedId])


func DeleteIds(ids: Array) -> void:
	if ids.is_empty():
		return
	importIssues.clear()
	for _nodeId in ids:
		nodes.erase(str(_nodeId))
	edges = edges.filter(func(edge: Dictionary) -> bool:
		return not ids.has(str(edge.get("from", ""))) and not ids.has(str(edge.get("to", "")))
	)
	MarkDirty()
	if ids.has(selectedId):
		selectedId = ""
		ClearParams()
		if pathButton != null:
			pathButton.visible = false
		SyncPathEditorTarget()
	RebuildGraph()
	SetStatus("已删除 %d 个节点。" % ids.size())


func OnConnectionRequest(fromNode: StringName, fromPort: int, toNode: StringName, toPort: int) -> void:
	var _fromId := str(nameToId.get(str(fromNode), ""))
	var _toId := str(nameToId.get(str(toNode), ""))
	if _fromId.is_empty() or _toId.is_empty():
		return
	if _fromId == _toId:
		SetStatus("节点不能连接到自己。")
		return
	if HasEdge(_fromId, _toId):
		return
	importIssues.clear()
	edges.append({"from": _fromId, "to": _toId})
	MarkDirty()
	graph.connect_node(fromNode, fromPort, toNode, toPort)
	RefreshFoldButton(_fromId)
	ApplyCollapseVisibility()
	SetStatus("已添加连接：%s → %s" % [NodeDisplay(_fromId), NodeDisplay(_toId)])


func OnDisconnectionRequest(fromNode: StringName, fromPort: int, toNode: StringName, toPort: int) -> void:
	var _fromId := str(nameToId.get(str(fromNode), ""))
	var _toId := str(nameToId.get(str(toNode), ""))
	importIssues.clear()
	for _i in range(edges.size() - 1, -1, -1):
		var _edge: Dictionary = edges[_i]
		if str(_edge.get("from", "")) == _fromId and str(_edge.get("to", "")) == _toId:
			edges.remove_at(_i)
			break
	MarkDirty()
	graph.disconnect_node(fromNode, fromPort, toNode, toPort)
	RefreshFoldButton(_fromId)
	ApplyCollapseVisibility()
	SetStatus("已删除连接：%s → %s" % [NodeDisplay(_fromId), NodeDisplay(_toId)])


func OnDeleteNodesRequest(nodeNames: Array) -> void:
	var _ids: Array = []
	for _nodeName in nodeNames:
		var _nodeId := str(nameToId.get(str(_nodeName), ""))
		if not _nodeId.is_empty():
			_ids.append(_nodeId)
	DeleteIds(_ids)


# ------------------------------------------------------------------ 节点属性编辑

func LoadNodeIntoSidebar(nodeId: String) -> void:
	if not nodes.has(nodeId):
		return
	selectedId = nodeId
	var _nodeData: Dictionary = nodes[nodeId]
	RefreshTypeOptions()
	var _nodeType := str(_nodeData.get("type", ""))
	var _typeIndex := typeValues.find(_nodeType)
	if _typeIndex < 0:
		typeValues.append(_nodeType)
		nodeTypePicker.add_item(TypeLabel(_nodeType))
		nodeTypePicker.set_item_metadata(nodeTypePicker.item_count - 1, _nodeType)
		_typeIndex = typeValues.size() - 1
	structuredSyncing = true
	nodeTypePicker.select(_typeIndex)
	structuredSyncing = false
	var _props := AsDict(_nodeData.get("props", {}))
	# 轨迹预设按钮只跟着「动作：轨迹」叶子走，其他节点上没有这个功能。
	if pathButton != null:
		pathButton.visible = _nodeType == "action" and str(_props.get("action", "")) == "path"
	RebuildParams(_nodeType, _props)
	RefreshNodePicker()
	# 类型说明放在 RebuildParams 之后写（重建参数区会先清空这块）。
	if typeDescLabel != null:
		typeDescLabel.text = TypeDesc(_nodeType)
	# 选中/类型变化后，轨迹编辑窗口还开着但目标已经不是它编辑的节点就收起来。
	SyncPathEditorTarget()


## 收起动态参数区（没有选中节点时）。
func ClearParams() -> void:
	if typeDescLabel != null:
		typeDescLabel.text = ""
	if paramsBox == null:
		return
	for _child in paramsBox.get_children():
		paramsBox.remove_child(_child)
		_child.queue_free()
	btActionPicker = null
	whenPicker = null
	graphPicker = null
	condActive = false
	condWriter = Callable()
	condRoot = {}
	condPath = []


func OnAddNode() -> void:
	importIssues.clear()
	var _index := addTypePicker.selected
	if _index < 0 or _index >= addTypeValues.size():
		return
	var _rawType := str(addTypeValues[_index])
	if _rawType.is_empty():
		return
	var _nodeType := _rawType
	var _presetCheck := ""
	if _rawType.begins_with("cond:"):
		_nodeType = "condition"
		_presetCheck = _rawType.trim_prefix("cond:")
	CreateNode(_nodeType, _presetCheck)


## 建一个节点并选中它（添加列表和探针共用；preset_check 只对条件节点生效）。
func CreateNode(nodeType: String, presetCheck: String = "") -> String:
	var _nodeId := UniqueId(nodeType + "1")
	var _props := NewNodeProps(nodeType)
	if not presetCheck.is_empty():
		_props["check"] = presetCheck
		FillConditionDefaults(_props, presetCheck)
	# 冷却键是内部标识（界面不显示）：新节点直接用节点 id，避免让用户填英文键。
	if nodeType == "cooldown" and str(_props.get("key", "")).is_empty():
		_props["key"] = _nodeId
	# 新节点自带一句说明（来自参数表的 desc），用户可以改成自己的话。
	var _autoNote := SchemaDescOf(nodeType, _props)
	if not _autoNote.is_empty():
		_props["note"] = _autoNote
	var _pos := Vector2(80 + (nodes.size() % 4) * 240, 80 + int(nodes.size() / 4) * 140)
	nodes[_nodeId] = {"type": nodeType, "props": _props, "pos": _pos}
	MarkDirty()
	selectedId = _nodeId
	RebuildGraph()
	LoadNodeIntoSidebar(_nodeId)
	SetStatus("已添加：%s" % NodeDisplay(_nodeId))
	return _nodeId


## 新算子条件的默认左值：挑第一个不需要键的（状态时长 / 敌人数 / 回合数…），
## 免得刚选完「大于」就红一条“左值还缺一个目标”。
func DefaultLeftId() -> String:
	for _entry in LeftValueEntries():
		var _item: Dictionary = _entry
		if str(_item.get("needsKey", "")).is_empty():
			return str(_item.get("id", ""))
	var _lefts := LeftValueEntries()
	return str((_lefts[0] as Dictionary).get("id", "")) if not _lefts.is_empty() else ""


## 条件节点的默认参数：算子补左值（和比较值），专用条件补它自己字段的默认。
func FillConditionDefaults(props: Dictionary, check: String) -> void:
	var _entry := SchemaCheck(check)
	if bool(_entry.get("operator", false)):
		props["left"] = DefaultLeftId()
		if check != "exists":
			props["value"] = "" if (check == "eq" or check == "neq") else 0
		return
	for _field in AsArray(_entry.get("fields", [])):
		if not (_field is Dictionary):
			continue
		if not bool((_field as Dictionary).get("auto", true)):
			continue
		props[str((_field as Dictionary).get("key", ""))] = FieldDefault(_field)


## 新节点的默认属性：动作/状态用参数表里的规范动作；结构节点用参数表默认字段。
func NewNodeProps(nodeType: String) -> Dictionary:
	match nodeType:
		"condition":
			return {"check": "always"}
		"action":
			return CanonicalAction(DefaultActionKind(), {})
		"subtree":
			return {"tree": ""}
		"repeat":
			return FieldsDefaults(AsArray(nodeFields.get("repeat", [])))
		"cooldown":
			return FieldsDefaults(AsArray(nodeFields.get("cooldown", [])))
	# 业务条件节点：自己的字段默认值（距离/概率…）直接按业务表生成。
	if businessIds.has(nodeType):
		return FieldsDefaults(AsArray(nodeFields.get(nodeType, [])))
	return {}


func FieldsDefaults(fields: Array) -> Dictionary:
	var _out: Dictionary = {}
	for _field in fields:
		if not (_field is Dictionary):
			continue
		var _key := str((_field as Dictionary).get("key", ""))
		if _key.is_empty():
			continue
		if str((_field as Dictionary).get("type", "")) == "point":
			continue
		_out[_key] = FieldDefault(_field)
	return _out


## 节点类型下拉即时生效：选中即转换，不靠"应用修改"。
## 属性按新类型重置；画布标题、摘要、轨迹预设按钮一起跟上。
func OnNodeTypeChanged(index: int) -> void:
	if structuredSyncing:
		return
	if index < 0 or index >= typeValues.size():
		return
	if selectedId.is_empty() or not nodes.has(selectedId):
		return
	var _newType := str(typeValues[index])
	var _nodeData: Dictionary = nodes[selectedId]
	var _oldType := str(_nodeData.get("type", ""))
	if _newType == _oldType:
		return
	importIssues.clear()
	_nodeData["type"] = _newType
	_nodeData["props"] = ConvertedProps(_oldType, _newType, AsDict(_nodeData.get("props", {})))
	if _newType == "cooldown":
		(_nodeData["props"] as Dictionary)["key"] = selectedId
	nodes[selectedId] = _nodeData
	MarkDirty()
	RebuildGraph()
	LoadNodeIntoSidebar(selectedId)
	SetStatus("节点类型已切换：%s → %s，属性已按新类型重置。" % [TypeLabel(_oldType), TypeLabel(_newType)])


## 类型转换规则：展示字段（name/desc）尽量保留，其余按新类型的参数表重建。
func ConvertedProps(oldType: String, newType: String, props: Dictionary) -> Dictionary:
	var _keep := {}
	for _key in ["name", "desc"]:
		if props.has(_key):
			_keep[_key] = props[_key]
	match newType:
		"condition":
			return {"check": "always"}
		"action":
			var _action := CanonicalAction(DefaultActionKind(), {})
			for _key in _keep.keys():
				_action[_key] = _keep[_key]
			return _action
		"repeat":
			_keep["times"] = int(props.get("times", 1))
			return _keep
		"subtree":
			_keep["tree"] = str(props.get("tree", ""))
			return _keep
		"cooldown":
			_keep["key"] = str(props.get("key", ""))
			_keep["seconds"] = float(props.get("seconds", 5))
			return _keep
		_:
			return _keep


## 下拉选动作后生成的规范动作：默认参数全部来自参数表（面板不写死动作字段）。
func CanonicalAction(kind: String, oldAction: Dictionary) -> Dictionary:
	if str(oldAction.get("action", "")) == kind:
		return oldAction.duplicate(true)
	var _out := {"action": kind}
	var _entry := SchemaAction(kind)
	for _field in AsArray(_entry.get("fields", [])):
		if not (_field is Dictionary):
			continue
		if not bool((_field as Dictionary).get("auto", true)):
			continue
		var _fieldType := str((_field as Dictionary).get("type", "text"))
		if _fieldType == "point":
			if bool((_field as Dictionary).get("optional", false)):
				continue
			_out[str((_field as Dictionary).get("xKey", "x"))] = (_field as Dictionary).get("defaultX", 0)
			_out[str((_field as Dictionary).get("yKey", "y"))] = (_field as Dictionary).get("defaultY", 0)
			continue
		_out[str((_field as Dictionary).get("key", ""))] = FieldDefault(_field)
	return _out




func WhenOf(props: Dictionary) -> Dictionary:
	var _when: Variant = props.get("when", {})
	return _when if _when is Dictionary else {}


# ------------------------------------------------------------------ 参数表单

## 只有「优先级选择」的直接子节点才显示优先级；其它节点不出现这个字段。
func AddPriorityField(ownerId: String, props: Dictionary, nodeType: String) -> void:
	if kind != "behaviorTree":
		return
	var _parentId := ParentOf(ownerId)
	if _parentId.is_empty() or not nodes.has(_parentId):
		return
	if str((nodes[_parentId] as Dictionary).get("type", "")) != "prioritySelector":
		return
	var _field := AsDict(schema.get("btPriorityField", {}))
	if _field.is_empty():
		return
	AddField(_field, props, ownerId, nodeType)


## 过渡的来源/目标状态由下拉决定：先清同类连线，再按选择接上。
func RebuildParams(nodeType: String, props: Dictionary) -> void:
	ClearParams()
	if paramsBox == null or selectedId.is_empty() or not nodes.has(selectedId):
		return
	var _ownerId := selectedId
	formActionIds = UnitActionIds()
	formCheckIds = UnitCheckIds()
	# 所有节点通用的「说明」：写一句这个节点在做什么。改完立刻落到画布卡片上。
	RenderNodeNote(_ownerId)
	match nodeType:
		"condition":
			AddPriorityField(_ownerId, props, nodeType)
			RenderConditionEditor(_ownerId, "condition", props)
		"action":
			AddPriorityField(_ownerId, props, nodeType)
			var _kind := str(props.get("action", "cast"))
			btActionPicker = AddChoicePicker("动作",
				IdsWithCurrent(formActionIds, _kind), KindLabel, _kind,
				func(index: int) -> void: OnBtActionChanged(index))
			RenderActionFields(_ownerId, nodeType, _kind, props)
		_:
			AddPriorityField(_ownerId, props, nodeType)
			if nodeType == "prioritySelector":
				AddNotice("优先级选择：子节点按「优先级」从大到小依次判断；数字相同按连线顺序。选中子节点可改优先级。")
			RenderFields(AsArray(nodeFields.get(nodeType, [])), props, _ownerId, nodeType)


## 节点说明编辑：多行文本，失焦或回车提交；空 = 不显示说明。
func RenderNodeNote(ownerId: String) -> void:
	if paramsBox == null:
		return
	var _nodeData: Dictionary = nodes.get(ownerId, {})
	var _edit := TextEdit.new()
	_edit.name = "fieldNote"
	_edit.text = NodeNoteOf(_nodeData)
	_edit.placeholder_text = "这个节点在做什么（会显示在画布上）"
	_edit.custom_minimum_size = Vector2(0, 54)
	_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_edit.scroll_fit_content_height = true
	_edit.focus_exited.connect(func() -> void:
		SetNodeNote(ownerId, _edit.text))
	paramsBox.add_child(MakeLabel("说明"))
	paramsBox.add_child(_edit)


func AddNotice(text: String) -> void:
	var _note := Label.new()
	_note.text = text
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.modulate = Color(1.0, 0.82, 0.55)
	paramsBox.add_child(_note)


## 组合条件（多条件与/或/取反）：参数表单不拆，原样保留，避免把语义改掉。
func ConditionIsComplex(cond: Dictionary) -> bool:
	return cond.has("all") or cond.has("any") or cond.has("not")


func ConditionShape(cond: Variant) -> String:
	if cond is Array:
		return "all"
	if cond is Dictionary:
		if (cond as Dictionary).has("all"):
			return "all"
		if (cond as Dictionary).has("any"):
			return "any"
		if (cond as Dictionary).has("not"):
			return "not"
	return "single"


func ConditionChildren(cond: Variant) -> Array:
	if cond is Array:
		return (cond as Array).duplicate(true)
	if cond is Dictionary:
		if cond.get("all") is Array:
			return (cond["all"] as Array).duplicate(true)
		if cond.get("any") is Array:
			return (cond["any"] as Array).duplicate(true)
		if cond.has("not"):
			return [cond.get("not")]
	return []


func CondAt(root: Variant, path: Array) -> Variant:
	var _current: Variant = root
	for _step in path:
		if _step is int:
			if not (_current is Array) or int(_step) < 0 or int(_step) >= (_current as Array).size():
				return null
			_current = (_current as Array)[int(_step)]
		else:
			if not (_current is Dictionary) or not (_current as Dictionary).has(str(_step)):
				return null
			_current = (_current as Dictionary)[str(_step)]
	return _current


func CondSetAt(root: Variant, path: Array, value: Variant) -> void:
	if path.is_empty():
		return
	var _parent := CondAt(root, path.slice(0, path.size() - 1))
	if _parent == null:
		return
	var _last: Variant = path[path.size() - 1]
	if _last is int and _parent is Array:
		var _arr: Array = _parent
		var _index := int(_last)
		if _index >= 0 and _index < _arr.size():
			_arr[_index] = value
	elif _last is String and _parent is Dictionary:
		(_parent as Dictionary)[str(_last)] = value


func CondRemoveAt(root: Variant, path: Array) -> void:
	if path.is_empty():
		return
	var _parent := CondAt(root, path.slice(0, path.size() - 1))
	if _parent == null:
		return
	var _last: Variant = path[path.size() - 1]
	if _last is int and _parent is Array:
		var _index := int(_last)
		if _index >= 0 and _index < (_parent as Array).size():
			(_parent as Array).remove_at(_index)
	elif _last is String and _parent is Dictionary:
		(_parent as Dictionary).erase(str(_last))


func CondFirstLeaf(cond: Variant) -> Dictionary:
	if cond is Dictionary:
		var _shape := ConditionShape(cond)
		if _shape == "single":
			return (cond as Dictionary).duplicate(true)
		for _child in ConditionChildren(cond):
			var _leaf := CondFirstLeaf(_child)
			if not _leaf.is_empty():
				return _leaf
	return {}


func CondLeafPaths(cond: Variant, path: Array) -> Array:
	var _shape := ConditionShape(cond)
	if _shape == "single":
		return [path]
	var _out: Array = []
	if cond is Array:
		for _i in range((cond as Array).size()):
			_out.append_array(CondLeafPaths((cond as Array)[_i], path + [_i]))
	elif cond is Dictionary:
		var _d: Dictionary = cond
		if _d.get("all") is Array:
			for _i in range((_d["all"] as Array).size()):
				_out.append_array(CondLeafPaths((_d["all"] as Array)[_i], path + ["all", _i]))
		elif _d.get("any") is Array:
			for _i in range((_d["any"] as Array).size()):
				_out.append_array(CondLeafPaths((_d["any"] as Array)[_i], path + ["any", _i]))
		elif _d.has("not"):
			_out.append_array(CondLeafPaths(_d.get("not"), path + ["not"]))
	return _out


func ConditionWriter(ownerId: String, nodeType: String, entryIndex: int) -> Callable:
	return func(newCond: Dictionary) -> void:
		if not nodes.has(ownerId):
			return
		var _nodeData: Dictionary = nodes[ownerId]
		var _props := AsDict(_nodeData.get("props", {})).duplicate(true)
		match nodeType:
			"condition":
				_props = newCond.duplicate(true)
			_:
				return
		_nodeData["props"] = _props
		nodes[ownerId] = _nodeData
		MarkDirty()
		RebuildGraph()


func CommitCondition(newRoot: Dictionary, rebuildSidebar: bool) -> void:
	condRoot = newRoot.duplicate(true)
	if condWriter.is_valid():
		condWriter.call(condRoot)
	if rebuildSidebar and not selectedId.is_empty() and nodes.has(selectedId):
		LoadNodeIntoSidebar(selectedId)


func WriteCondLeaf(key: String, value: Variant) -> void:
	if not condActive:
		return
	var _root := condRoot.duplicate(true)
	var _leafV: Variant = CondAt(_root, condPath)
	if not (_leafV is Dictionary):
		return
	var _leaf: Dictionary = _leafV
	_leaf[key] = value
	CondSetAt(_root, condPath, _leaf)
	CommitCondition(_root, false)


func RenderConditionEditor(ownerId: String, nodeType: String, root: Dictionary, entryIndex := -1) -> void:
	condActive = true
	condOwner = ownerId
	condNodeType = nodeType
	condEntryIndex = entryIndex
	condRoot = root.duplicate(true)
	condWriter = ConditionWriter(ownerId, nodeType, entryIndex)
	if ConditionShape(condRoot) == "single":
		condPath = []
		AddCondModeRow(ownerId, nodeType, [], "single")
		RenderConditionSimple(ownerId, nodeType, condRoot, entryIndex)
		return
	var _leaves := CondLeafPaths(condRoot, [])
	var _selectedOk := false
	for _leafPath in _leaves:
		if _leafPath == condPath:
			_selectedOk = true
			break
	if not _selectedOk:
		condPath = _leaves[0] if not _leaves.is_empty() else []
	RenderConditionTree(ownerId, nodeType, condRoot, [], 0)
	if not condPath.is_empty():
		RenderConditionLeafEditor(ownerId, nodeType)


func AddCondModeRow(ownerId: String, nodeType: String, path: Array, current: String) -> OptionButton:
	paramsBox.add_child(MakeLabel("条件模式"))
	var _picker := OptionButton.new()
	_picker.fit_to_longest_item = false
	var _modes := [["single", "单一条件"], ["all", "全部满足（AND）"], ["any", "任一满足（OR）"], ["not", "取反（NOT）"]]
	var _selected := 0
	for _i in range(_modes.size()):
		_picker.add_item(str(_modes[_i][1]))
		_picker.set_item_metadata(_i, str(_modes[_i][0]))
		if str(_modes[_i][0]) == current:
			_selected = _i
	_picker.select(_selected)
	_picker.item_selected.connect(func(index: int) -> void:
		ChangeCondMode(ownerId, nodeType, path, str(_picker.get_item_metadata(index))))
	paramsBox.add_child(_picker)
	return _picker


func RenderConditionSimple(ownerId: String, nodeType: String, cond: Dictionary, entryIndex: int) -> void:
	var _check := str(cond.get("check", "always"))
	whenPicker = AddChoicePicker("检查条件",
		IdsWithCurrent(formCheckIds, _check), CheckLabel, _check,
		func(index: int) -> void: OnWhenChanged(index))
	RenderCheckFields(ownerId, nodeType, _check, cond)
	AddEmotionThresholdHint(_check, cond)


## 情绪阈值提示（不阻止保存）：图里的 bb_gt/bb_lt 与 emotions.json 的阈值不一致时亮一句。
func AddEmotionThresholdHint(check: String, cond: Dictionary) -> void:
	if str(cond.get("left", "")) != "bb" or (check != "gt" and check != "lt"):
		return
	var _key := str(cond.get("key", "")).strip_edges()
	if not _key.begins_with("emotion."):
		return
	var _emotion := _key.trim_prefix("emotion.")
	var _thresholds := AsDict(DataDict("emotions.json").get("thresholds", {}))
	if not _thresholds.has(_emotion):
		return
	var _threshold := float(_thresholds[_emotion])
	var _value := float(cond.get("value", 0))
	var _label := str(emotionNames.get(_emotion, _emotion))
	if check == "gt" and not is_equal_approx(_value, _threshold):
		AddNotice("提示：「%s」的情绪层阈值是 %s，图里进入值是 %s；对白/社交判定按情绪层阈值。" % [_label, str(_threshold), str(_value)])
	elif check == "lt" and _value >= _threshold:
		AddNotice("提示：「%s」的离开值 %s 不应高于进入阈值 %s，否则状态可能来回抖。" % [_label, str(_value), str(_threshold)])


func RenderConditionTree(ownerId: String, nodeType: String, cond: Variant, path: Array, depth: int) -> void:
	var _shape := ConditionShape(cond)
	var _prefix := "　".repeat(depth)
	var _row := HBoxContainer.new()
	_row.add_theme_constant_override("separation", 4)
	paramsBox.add_child(_row)
	var _marker := "▶ " if path == condPath else _prefix
	var _title := ""
	match _shape:
		"all":
			_title = "组：全部满足"
		"any":
			_title = "组：任一满足"
		"not":
			_title = "组：取反"
		_:
			_title = "条件：" + CheckLabel(str((cond as Dictionary).get("check", "always"))) if cond is Dictionary else "条件"
	var _label := Label.new()
	_label.text = _marker + _title
	_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label.clip_text = true
	_row.add_child(_label)
	var _modePicker := OptionButton.new()
	_modePicker.fit_to_longest_item = false
	var _modes := [["single", "单一"], ["all", "全部满足"], ["any", "任一满足"], ["not", "取反"]]
	var _selected := 0
	for _i in range(_modes.size()):
		_modePicker.add_item(str(_modes[_i][1]))
		_modePicker.set_item_metadata(_i, str(_modes[_i][0]))
		if str(_modes[_i][0]) == _shape:
			_selected = _i
	_modePicker.select(_selected)
	_modePicker.item_selected.connect(func(index: int) -> void:
		ChangeCondMode(ownerId, nodeType, path, str(_modePicker.get_item_metadata(index))))
	_row.add_child(_modePicker)
	if _shape == "single":
		var _edit := Button.new()
		_edit.text = "编辑"
		var _selectPath := path.duplicate()
		_edit.pressed.connect(func() -> void:
			condPath = _selectPath
			if not selectedId.is_empty() and nodes.has(selectedId):
				LoadNodeIntoSidebar(selectedId))
		_row.add_child(_edit)
	else:
		var _addLeaf := Button.new()
		_addLeaf.text = "＋条件"
		var _addPath := path.duplicate()
		_addLeaf.pressed.connect(func() -> void: AddCondChild(ownerId, nodeType, _addPath, false))
		_row.add_child(_addLeaf)
		var _addGroup := Button.new()
		_addGroup.text = "＋子组"
		var _groupPath := path.duplicate()
		_addGroup.pressed.connect(func() -> void: AddCondChild(ownerId, nodeType, _groupPath, true))
		_row.add_child(_addGroup)
	if not path.is_empty():
		var _del := Button.new()
		_del.text = "删除"
		var _delPath := path.duplicate()
		_del.pressed.connect(func() -> void: DeleteCondNode(ownerId, nodeType, _delPath))
		_row.add_child(_del)
	if _shape == "single":
		return
	if cond is Array:
		for _i in range((cond as Array).size()):
			RenderConditionTree(ownerId, nodeType, (cond as Array)[_i], path + [_i], depth + 1)
	elif cond is Dictionary:
		var _d: Dictionary = cond
		if _d.get("all") is Array:
			for _i in range((_d["all"] as Array).size()):
				RenderConditionTree(ownerId, nodeType, (_d["all"] as Array)[_i], path + ["all", _i], depth + 1)
		elif _d.get("any") is Array:
			for _i in range((_d["any"] as Array).size()):
				RenderConditionTree(ownerId, nodeType, (_d["any"] as Array)[_i], path + ["any", _i], depth + 1)
		elif _d.has("not"):
			RenderConditionTree(ownerId, nodeType, _d.get("not"), path + ["not"], depth + 1)


func RenderConditionLeafEditor(ownerId: String, nodeType: String) -> void:
	var _leafV: Variant = CondAt(condRoot, condPath)
	if not (_leafV is Dictionary):
		AddNotice("选中的是条件组，不是叶子条件；在上面的组里点「编辑」选一个条件。")
		return
	var _leaf: Dictionary = _leafV
	var _check := str(_leaf.get("check", "always"))
	paramsBox.add_child(MakeLabel("正在编辑：%s" % CheckLabel(_check)))
	AddChoicePicker("条件", IdsWithCurrent(formCheckIds, _check), CheckLabel, _check,
		func(index: int) -> void: ChangeCondLeafCheck(ownerId, nodeType, condPath, index))
	RenderCheckFields(ownerId, nodeType, _check, _leaf)
	AddEmotionThresholdHint(_check, _leaf)


func ChangeCondMode(ownerId: String, nodeType: String, path: Array, mode: String) -> void:
	var _root := condRoot.duplicate(true)
	var _current: Variant = CondAt(_root, path)
	if _current == null:
		return
	var _replacement: Variant = _current
	var _shape := ConditionShape(_current)
	match mode:
		"single":
			_replacement = CondFirstLeaf(_current)
			if _replacement.is_empty():
				_replacement = {"check": "always"}
		"all", "any":
			var _children := ConditionChildren(_current)
			if _shape == "single":
				_children = [_current]
			_replacement = {mode: _children}
		"not":
			if _shape != "not":
				_replacement = {"not": _current}
	if path.is_empty():
		_root = _replacement if _replacement is Dictionary else {"check": "always"}
	else:
		CondSetAt(_root, path, _replacement)
	condPath = []
	CommitCondition(_root, true)


func AddCondChild(ownerId: String, nodeType: String, path: Array, isGroup: bool) -> void:
	var _root := condRoot.duplicate(true)
	var _current: Variant = CondAt(_root, path)
	if _current == null:
		return
	var _shape := ConditionShape(_current)
	if _shape == "single":
		var _wrapped := {"all": [_current]}
		if path.is_empty():
			_root = _wrapped
		else:
			CondSetAt(_root, path, _wrapped)
		_current = _wrapped
		_shape = "all"
	if _shape != "all" and _shape != "any":
		return
	var _newChild: Variant = {"check": "always"} if not isGroup else {"all": [{"check": "always"}]}
	var _childPath: Array = []
	if _current is Array:
		(_current as Array).append(_newChild)
		_childPath = path + [(_current as Array).size() - 1]
	else:
		var _key := "all" if (_current as Dictionary).get("all") is Array else "any"
		var _arr: Array = _current[_key]
		_arr.append(_newChild)
		_current[_key] = _arr
		_childPath = path + [_key, _arr.size() - 1]
	condPath = _childPath
	CommitCondition(_root, true)


func DeleteCondNode(ownerId: String, nodeType: String, path: Array) -> void:
	if path.is_empty():
		return
	var _root := condRoot.duplicate(true)
	CondRemoveAt(_root, path)
	condPath = []
	CommitCondition(_root, true)


func ChangeCondLeafCheck(ownerId: String, nodeType: String, path: Array, index: int) -> void:
	var _ids := formCheckIds if not formCheckIds.is_empty() else checkIds
	if index < 0 or index >= _ids.size() or path.is_empty():
		return
	var _check := str(_ids[index])
	var _leaf := {"check": _check}
	var _schema := SchemaCheck(_check)
	for _field in AsArray(_schema.get("fields", [])):
		if not (_field is Dictionary):
			continue
		if not bool((_field as Dictionary).get("auto", true)):
			continue
		if str((_field as Dictionary).get("type", "")) == "bbValue":
			continue
		_leaf[str((_field as Dictionary).get("key", ""))] = FieldDefault(_field)
	if bool(_schema.get("operator", false)):
		FillConditionDefaults(_leaf, _check)
	var _root := condRoot.duplicate(true)
	CondSetAt(_root, path, _leaf)
	CommitCondition(_root, true)


func AddChoicePicker(title: String, ids: Array, labeler: Callable, current: String, callback: Callable) -> OptionButton:
	paramsBox.add_child(MakeLabel(title))
	var _picker := OptionButton.new()
	_picker.fit_to_longest_item = false
	_picker.clip_text = true
	_picker.custom_minimum_size = Vector2(0, 0)
	_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var _selected := 0
	for _i in range(ids.size()):
		var _id := str(ids[_i])
		_picker.add_item(str(labeler.call(_id)))
		_picker.set_item_metadata(_i, _id)
		if _id == current:
			_selected = _i
	if _picker.item_count > 0:
		_picker.select(_selected)
	_picker.item_selected.connect(callback)
	paramsBox.add_child(_picker)
	return _picker


func RenderCheckFields(ownerId: String, nodeType: String, check: String, cond: Dictionary) -> void:
	var _entry := SchemaCheck(check)
	if bool(_entry.get("operator", false)):
		RenderOperatorFields(ownerId, nodeType, check, cond)
		return
	if not _entry.is_empty() and not EntrySupports(_entry, unit):
		AddNotice("当前用途（%s）不支持这个检查条件；请换掉，或把图用途改成支持它的类型。" % UnitLabel(unit))
	var _fields := AsArray(_entry.get("fields", []))
	if _fields.is_empty():
		var _hint := Label.new()
		_hint.text = "（这个条件没有参数）"
		_hint.modulate = Color(0.7, 0.75, 0.85)
		paramsBox.add_child(_hint)
		return
	RenderFields(_fields, cond, ownerId, nodeType)


## 算子条件：左值（数据表里的 leftValues）+ 比较值；左值需要键时再多一个键下拉。
## 左值换了就重建这块表单（键下拉和有/无、数值/文本跟着变）。
func RenderOperatorFields(ownerId: String, nodeType: String, check: String, cond: Dictionary) -> void:
	var _lefts := LeftValueEntries()
	if _lefts.is_empty():
		AddNotice("当前用途（%s）没有可用的左值。" % UnitLabel(unit))
		return
	var _currentLeft := str(cond.get("left", "")).strip_edges()
	if _currentLeft.is_empty():
		_currentLeft = DefaultLeftId()
	var _leftEntry := {}
	for _entry in _lefts:
		if str((_entry as Dictionary).get("id", "")) == _currentLeft:
			_leftEntry = _entry
			break
	paramsBox.add_child(MakeLabel("左值"))
	var _picker := OptionButton.new()
	_picker.name = FieldControlName("left")
	_picker.fit_to_longest_item = false
	_picker.clip_text = true
	_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for _i in range(_lefts.size()):
		var _item: Dictionary = _lefts[_i]
		_picker.add_item(str(_item.get("label", _item.get("id", ""))))
		_picker.set_item_metadata(_i, str(_item.get("id", "")))
		if str(_item.get("id", "")) == _currentLeft:
			_picker.select(_i)
	_picker.item_selected.connect(func(index: int) -> void:
		OnLeftValueChanged(ownerId, nodeType, str(_picker.get_item_metadata(index))))
	paramsBox.add_child(_picker)
	var _needs := str(_leftEntry.get("needsKey", ""))
	if not _needs.is_empty():
		AddField({"key": "key", "label": str(_leftEntry.get("keyLabel", "目标")), "type": _needs},
			cond, ownerId, nodeType, cond.get("key", ""))
	if check != "exists":
		var _valueType := "text" if (check == "eq" or check == "neq") else "float"
		var _defaultValue: Variant = "" if _valueType == "text" else 0
		AddField({"key": "value", "label": "比较值", "type": _valueType, "default": _defaultValue},
			cond, ownerId, nodeType, cond.get("value", _defaultValue))
	# 老节点没有左值时补一个默认，保证运行时能解析。
	if str(cond.get("left", "")).strip_edges().is_empty():
		WriteField(ownerId, nodeType, "left", _currentLeft, false)


func OnLeftValueChanged(ownerId: String, nodeType: String, leftId: String) -> void:
	var _needs := ""
	for _entry in LeftValueEntries():
		if str((_entry as Dictionary).get("id", "")) == leftId:
			_needs = str((_entry as Dictionary).get("needsKey", ""))
			break
	WriteField(ownerId, nodeType, "left", leftId, false)
	if _needs.is_empty():
		WriteField(ownerId, nodeType, "key", "", false)
	var _props := AsDict((nodes.get(ownerId, {}) as Dictionary).get("props", {}))
	RebuildParams(nodeType, _props)


## 某个条件能用（算子 = 它的 units 里包含当前用途）。
func LeftValueEntries() -> Array:
	var _out: Array = []
	for _entry in AsArray(schema.get("leftValues", [])):
		if _entry is Dictionary and EntrySupports(_entry, unit):
			_out.append(_entry)
	return _out


func RenderActionFields(ownerId: String, nodeType: String, kind: String, action: Dictionary) -> void:
	var _entry := SchemaAction(kind)
	if not _entry.is_empty() and not EntrySupports(_entry, unit):
		AddNotice("当前用途（%s）不支持这个动作；请换掉，或把图用途改成支持它的类型。" % UnitLabel(unit))
	var _fields := AsArray(_entry.get("fields", []))
	if _fields.is_empty():
		var _hint := Label.new()
		_hint.text = "（这个动作没有参数）"
		_hint.modulate = Color(0.7, 0.75, 0.85)
		paramsBox.add_child(_hint)
		return
	var _usedKeys := {}
	for _field in _fields:
		if not (_field is Dictionary):
			continue
		var _fieldType := str((_field as Dictionary).get("type", "text"))
		_usedKeys[str((_field as Dictionary).get("key", ""))] = true
		if _fieldType == "bbValue":
			AddBbValueField(_field, action, ownerId, nodeType)
			continue
		if kind == "add" and str((_field as Dictionary).get("key", "")) == "value":
			AddAddValueField(_field, action, ownerId, nodeType)
			continue
		AddField(_field, action, ownerId, nodeType)
	# 当前用途共用的动作字段（目前只有 NPC 的最短持续 hold）。
	for _field in AsArray(commonActionFields.get(unit, [])):
		if _field is Dictionary and not _usedKeys.has(str((_field as Dictionary).get("key", ""))):
			AddField(_field, action, ownerId, nodeType)


func RenderFields(fields: Array, values: Dictionary, ownerId: String, nodeType: String) -> void:
	for _field in fields:
		if not (_field is Dictionary):
			continue
		var _key := str((_field as Dictionary).get("key", ""))
		var _current: Variant = values.get(_key, FieldDefault(_field))
		AddField(_field, values, ownerId, nodeType, _current)


## 一个字段：标签 + 控件；控件变化立刻写回节点属性（不用再点"应用"）。
func AddField(field: Dictionary, values: Dictionary, ownerId: String, nodeType: String,
		currentOverride: Variant = null) -> void:
	var _key := str(field.get("key", ""))
	var _label := str(field.get("label", _key))
	var _fieldType := str(field.get("type", "text"))
	var _current: Variant = currentOverride
	if _current == null:
		_current = values.get(_key, FieldDefault(field))
	paramsBox.add_child(MakeLabel(_label))
	var _refresh := SummaryRefreshes(_fieldType, _key)
	match _fieldType:
		"int", "percent":
			var _spin := SpinBox.new()
			_spin.name = FieldControlName(_key)
			_spin.min_value = float(field.get("min", -1000000))
			_spin.max_value = float(field.get("max", 1000000))
			_spin.step = 1
			_spin.suffix = str(field.get("suffix", ""))
			_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_spin.value = float(_current) if (_current is int or _current is float) else 0.0
			_spin.value_changed.connect(func(valueNow: float) -> void:
				WriteField(ownerId, nodeType, _key, int(round(valueNow)), _refresh))
			paramsBox.add_child(_spin)
		"float":
			var _spin := SpinBox.new()
			_spin.name = FieldControlName(_key)
			_spin.min_value = float(field.get("min", -1000000))
			_spin.max_value = float(field.get("max", 1000000))
			_spin.step = float(field.get("step", 0.5))
			_spin.suffix = str(field.get("suffix", ""))
			_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_spin.value = float(_current) if (_current is int or _current is float) else 0.0
			_spin.value_changed.connect(func(valueNow: float) -> void:
				WriteField(ownerId, nodeType, _key, valueNow, _refresh))
			paramsBox.add_child(_spin)
		"range":
			var _pair := AsArray(_current)
			var _row := HBoxContainer.new()
			_row.add_theme_constant_override("separation", 4)
			paramsBox.add_child(_row)
			var _low := MakeRangeSpin(field, FieldControlName(_key) + "Min", 0, _row)
			var _high := MakeRangeSpin(field, FieldControlName(_key) + "Max", 1, _row)
			if _pair.size() >= 2:
				_low.value = float(_pair[0]) if (_pair[0] is int or _pair[0] is float) else 0.0
				_high.value = float(_pair[1]) if (_pair[1] is int or _pair[1] is float) else 0.0
			_low.value_changed.connect(func(valueNow: float) -> void:
				WriteField(ownerId, nodeType, _key, [valueNow, _high.value], _refresh))
			_high.value_changed.connect(func(valueNow: float) -> void:
				WriteField(ownerId, nodeType, _key, [_low.value, valueNow], _refresh))
		"bool":
			var _check := CheckButton.new()
			_check.name = FieldControlName(_key)
			_check.button_pressed = bool(_current)
			_check.text = "开" if bool(_current) else "关"
			_check.toggled.connect(func(on: bool) -> void:
				_check.text = "开" if on else "关"
				WriteField(ownerId, nodeType, _key, on, _refresh))
			paramsBox.add_child(_check)
		"multiline":
			var _edit := TextEdit.new()
			_edit.name = FieldControlName(_key)
			_edit.custom_minimum_size = Vector2(0, 64)
			_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
			_edit.text = str(_current)
			_edit.text_changed.connect(func() -> void:
				WriteField(ownerId, nodeType, _key, _edit.text, false))
			paramsBox.add_child(_edit)
		"text":
			var _edit := LineEdit.new()
			_edit.name = FieldControlName(_key)
			_edit.text = str(_current)
			_edit.text_changed.connect(func(textNow: String) -> void:
				WriteField(ownerId, nodeType, _key, textNow.strip_edges(), false))
			paramsBox.add_child(_edit)
		"enum":
			var _picker := AddOptionControl(_key, AsArray(field.get("options", [])), _current)
			_picker.item_selected.connect(func(index: int) -> void:
				var _raw: Variant = _picker.get_item_metadata(index)
				WriteField(ownerId, nodeType, _key, _raw, _refresh))
		"skillTag":
			AddDataPicker(_key, SkillTagOptions(), _current, ownerId, nodeType, _refresh, "")
		"npc":
			AddDataPicker(_key, NpcOptions(), _current, ownerId, nodeType, _refresh, str(field.get("emptyLabel", "")))
		"skill":
			AddDataPicker(_key, SkillOptions(), _current, ownerId, nodeType, _refresh, str(field.get("emptyLabel", "")))
		"status":
			AddDataPicker(_key, StatusOptions(), _current, ownerId, nodeType, _refresh, str(field.get("emptyLabel", "")))
		"item":
			AddDataPicker(_key, ItemOptions(), _current, ownerId, nodeType, _refresh, str(field.get("emptyLabel", "")))
		"quest":
			AddDataPicker(_key, QuestOptions(), _current, ownerId, nodeType, _refresh, str(field.get("emptyLabel", "")))
		"event":
			AddDataPicker(_key, EventOptions(), _current, ownerId, nodeType, _refresh, "")
		"speechLine":
			AddDataPicker(_key, SpeechLineOptions(), _current, ownerId, nodeType, _refresh, "")
		"tree":
			AddTreePicker(_key, _current, ownerId, nodeType)
		"bbKey":
			AddBbKeyPicker(_key, _current, ownerId, nodeType)
		"point":
			AddPointField(field, values, ownerId, nodeType)
		"points":
			AddPointsField(field, values, ownerId, nodeType)
		"landKinds":
			AddLandKindsField(field, values, ownerId, nodeType)
		_:
			var _edit := LineEdit.new()
			_edit.name = FieldControlName(_key)
			_edit.text = str(_current)
			_edit.text_changed.connect(func(textNow: String) -> void:
				WriteField(ownerId, nodeType, _key, textNow, false))
			paramsBox.add_child(_edit)


func MakeRangeSpin(field: Dictionary, controlName: String, _index: int, parent: Node) -> SpinBox:
	var _spin := SpinBox.new()
	_spin.name = controlName
	_spin.min_value = float(field.get("min", -1000000))
	_spin.max_value = float(field.get("max", 1000000))
	_spin.step = float(field.get("step", 0.5))
	_spin.suffix = str(field.get("suffix", ""))
	_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(_spin)
	return _spin


func AddOptionControl(key: String, options: Array, current: Variant) -> OptionButton:
	var _picker := OptionButton.new()
	_picker.name = FieldControlName(key)
	_picker.fit_to_longest_item = false
	_picker.clip_text = true
	_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_picker.custom_minimum_size = Vector2(0, 0)
	var _selected := -1
	for _i in range(options.size()):
		if not (options[_i] is Dictionary):
			continue
		var _option: Dictionary = options[_i]
		var _text := str(_option.get("label", _option.get("value", "")))
		_picker.add_item(_text)
		_picker.set_item_metadata(_picker.item_count - 1, _option.get("value", ""))
		if SameValue(_option.get("value", ""), current):
			_selected = _picker.item_count - 1
	if _selected < 0 and options.size() > 0:
		_selected = 0
	if _picker.item_count > 0:
		_picker.select(maxi(_selected, 0))
	paramsBox.add_child(_picker)
	return _picker


## 数据表下拉：显示中文名，写回英文 id；当前值已不在表里时也保留一项，不静默丢值。
func AddDataPicker(key: String, options: Array, current: Variant, ownerId: String,
		nodeType: String, refresh: bool, emptyLabel: String) -> void:
	var _picker := OptionButton.new()
	_picker.name = FieldControlName(key)
	_picker.fit_to_longest_item = false
	_picker.clip_text = true
	_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var _selected := 0
	for _i in range(options.size()):
		if not (options[_i] is Dictionary):
			continue
		var _option: Dictionary = options[_i]
		var _label := str(_option.get("label", _option.get("value", "")))
		if _i == 0 and not emptyLabel.is_empty():
			_label = emptyLabel
		_picker.add_item(_label)
		_picker.set_item_metadata(_picker.item_count - 1, _option.get("value", ""))
		if SameValue(_option.get("value", ""), current):
			_selected = _picker.item_count - 1
	if not current is String or (current is String and not str(current).is_empty()):
		var _found := false
		for _i in range(_picker.item_count):
			if SameValue(_picker.get_item_metadata(_i), current):
				_found = true
				break
		if not _found:
			_picker.add_item("（原值未识别，已保留）")
			_picker.set_item_metadata(_picker.item_count - 1, IdText(current))
			_selected = _picker.item_count - 1
	if _picker.item_count > 0:
		_picker.select(_selected)
	_picker.item_selected.connect(func(index: int) -> void:
		WriteField(ownerId, nodeType, key, _picker.get_item_metadata(index), refresh))
	paramsBox.add_child(_picker)


func AddTreePicker(key: String, current: Variant, ownerId: String, nodeType: String) -> void:
	var _picker := OptionButton.new()
	_picker.name = FieldControlName(key)
	_picker.fit_to_longest_item = false
	_picker.clip_text = true
	_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_picker.add_item("（未选）")
	_picker.set_item_metadata(0, "")
	var _selected := 0
	# 「引用图」是选阶段体/子流程的地方，子流程要能在这里选到。
	var _options := TreeOptions(false, unit, "behaviorTree", true, true)
	for _i in range(_options.size()):
		var _option: Dictionary = _options[_i]
		_picker.add_item(str(_option.get("label", "")))
		_picker.set_item_metadata(_picker.item_count - 1, str(_option.get("value", "")))
		if str(_option.get("value", "")) == str(current):
			_selected = _picker.item_count - 1
	_picker.select(_selected)
	_picker.item_selected.connect(func(index: int) -> void:
		var _treeId := str(_picker.get_item_metadata(index))
		WriteField(ownerId, nodeType, key, _treeId, true))
	var _row := HBoxContainer.new()
	_row.add_theme_constant_override("separation", 4)
	paramsBox.add_child(_row)
	_row.add_child(_picker)
	var _openButton := Button.new()
	_openButton.text = "打开行为树"
	_openButton.tooltip_text = "打开选中的引用行为树"
	_openButton.pressed.connect(func() -> void:
		if _picker.selected >= 0:
			OpenReferencedTree(str(_picker.get_item_metadata(_picker.selected))))
	_row.add_child(_openButton)
	graphPicker = _picker


func OpenReferencedTree(treeId: String) -> void:
	if treeId.is_empty():
		return
	OpenPath(aiDir + "/" + treeId + ".json")


func AddBbKeyPicker(key: String, current: Variant, ownerId: String, nodeType: String) -> void:
	var _row := HBoxContainer.new()
	_row.add_theme_constant_override("separation", 4)
	paramsBox.add_child(_row)
	var _picker := OptionButton.new()
	_picker.name = FieldControlName(key)
	_picker.fit_to_longest_item = false
	_picker.clip_text = true
	_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var _options := BbOptions()
	var _selected := 0
	var _currentText := str(current)
	for _i in range(_options.size()):
		var _option: Dictionary = _options[_i]
		_picker.add_item(str(_option.get("label", "")))
		_picker.set_item_metadata(_picker.item_count - 1, str(_option.get("value", "")))
		if str(_option.get("value", "")) == _currentText:
			_selected = _picker.item_count - 1
	# 读类节点（条件/过渡）可以直接选全部系统键；写类节点只开放「社交目标」。
	var _sysOptions: Array = []
	if nodeType == "condition":
		_sysOptions = SystemKeyOptions()
	elif nodeType == "action":
		_sysOptions = WritableSystemKeyOptions()
	if not _sysOptions.is_empty():
		var _added := false
		for _option in _sysOptions:
			if not (_option is Dictionary):
				continue
			var _sysKey := str((_option as Dictionary).get("value", ""))
			var _dup := false
			for _i in range(_picker.item_count):
				if str(_picker.get_item_metadata(_i)) == _sysKey:
					_dup = true
					break
			if _dup:
				continue
			if not _added:
				_picker.add_separator("系统键（只读）" if nodeType == "condition" else "系统键")
				_added = true
			_picker.add_item(str((_option as Dictionary).get("label", "")))
			_picker.set_item_metadata(_picker.item_count - 1, _sysKey)
			if _sysKey == _currentText:
				_selected = _picker.item_count - 1
	if not _currentText.is_empty() and BbVarOf(_currentText).is_empty():
		var _dupCurrent := false
		for _i in range(_picker.item_count):
			if str(_picker.get_item_metadata(_i)) == _currentText:
				_dupCurrent = true
				break
		if not _dupCurrent:
			var _currentLabel := SystemKeyLabel(_currentText)
			if _currentLabel.is_empty():
				_currentLabel = "（未登记变量）"
			_picker.add_item(_currentLabel)
			_picker.set_item_metadata(_picker.item_count - 1, _currentText)
			_selected = _picker.item_count - 1
	_picker.select(_selected)
	_picker.item_selected.connect(func(index: int) -> void:
		WriteField(ownerId, nodeType, key, str(_picker.get_item_metadata(index)), true)
		LoadNodeIntoSidebar(ownerId))
	_row.add_child(_picker)
	var _addButton := Button.new()
	_addButton.text = "＋"
	_addButton.tooltip_text = "新增黑板变量"
	_addButton.pressed.connect(func() -> void: OpenBbDialog(-1, _currentText))
	_row.add_child(_addButton)


## 写黑板的值控件：按变量的声明类型换控件；没登记的键按文本输入，数字自动转数值。
func AddBbValueField(field: Dictionary, action: Dictionary, ownerId: String, nodeType: String) -> void:
	var _key := str(field.get("key", "value"))
	var _label := str(field.get("label", "写入值"))
	var _varKey := str(action.get("key", ""))
	var _varData := BbVarOf(_varKey)
	var _typeId := str(_varData.get("type", ""))
	if _varKey.is_empty():
		AddNotice("先在「黑板变量」下拉里选一个变量；没有就点旁边的「＋」新建。")
		return
	if _varKey.begins_with("emotion."):
		AddNotice("情绪值只能由情绪层写，行为图里不能直接赋值。")
		return
	var _current: Variant = action.get(_key, FieldDefault(field))
	# 系统键的取值来源（target.npc = NPC 表 id）：用中文 NPC 下拉，别让用户敲 id。
	if str(bbValueSources.get(_varKey, "")) == "npc":
		paramsBox.add_child(MakeLabel(_label))
		AddDataPicker(_key, NpcOptions(), _current, ownerId, nodeType, true, "（最近）")
		return
	if _varData.is_empty():
		# 没登记就不给自由输入：先去「黑板」页签把变量（中文名 / 类型 / 初值）定下来。
		AddNotice("这个变量还没登记：先到「黑板」页签登记（中文名 / 类型 / 初值），这里才会出现对应的输入控件。")
		var _registerButton := Button.new()
		_registerButton.text = "登记这个变量"
		var _registerKey := _varKey
		_registerButton.pressed.connect(func() -> void: OpenBbDialog(-1, _registerKey))
		paramsBox.add_child(_registerButton)
		return
	_label += "（%s）" % BbTypeLabel(_typeId)
	paramsBox.add_child(MakeLabel(_label))
	match _typeId:
		"string":
			var _edit := LineEdit.new()
			_edit.name = FieldControlName(_key)
			_edit.text = str(_current)
			_edit.text_changed.connect(func(textNow: String) -> void:
				WriteField(ownerId, nodeType, _key, textNow, true))
			paramsBox.add_child(_edit)
		"bool":
			var _check := CheckButton.new()
			_check.name = FieldControlName(_key)
			_check.button_pressed = bool(_current)
			_check.text = "开" if bool(_current) else "关"
			_check.toggled.connect(func(on: bool) -> void:
				_check.text = "开" if on else "关"
				WriteField(ownerId, nodeType, _key, on, true))
			paramsBox.add_child(_check)
		"number":
			var _spin := SpinBox.new()
			_spin.name = FieldControlName(_key)
			_spin.min_value = -1000000
			_spin.max_value = 1000000
			_spin.step = 1
			_spin.value = float(_current) if (_current is int or _current is float) else 0.0
			_spin.value_changed.connect(func(valueNow: float) -> void:
				WriteField(ownerId, nodeType, _key, int(round(valueNow)), true))
			paramsBox.add_child(_spin)
		_:
			var _edit := LineEdit.new()
			_edit.name = FieldControlName(_key)
			_edit.text = str(_current)
			_edit.text_changed.connect(func(textNow: String) -> void:
				WriteField(ownerId, nodeType, _key, CoerceNumber(textNow), true))
			paramsBox.add_child(_edit)


## 累加变量：只对已登记的「数值」变量开放；没登记就先去黑板登记。
func AddAddValueField(field: Dictionary, action: Dictionary, ownerId: String, nodeType: String) -> void:
	var _varKey := str(action.get("key", ""))
	if _varKey.is_empty():
		AddNotice("先在「黑板变量」下拉里选一个变量；没有就点旁边的「＋」新建。")
		return
	if _varKey.begins_with("emotion."):
		AddNotice("情绪值只能由情绪层写，行为图里不能直接累加。")
		return
	if _varKey == "target.npc":
		AddNotice("「社交目标」不是数值变量，不能累加。")
		return
	var _varData := BbVarOf(_varKey)
	if _varData.is_empty():
		AddNotice("这个变量还没登记：先到「黑板」页签登记（中文名 / 类型 / 初值），这里才会出现累加控件。")
		var _registerButton := Button.new()
		_registerButton.text = "登记这个变量"
		var _registerKey := _varKey
		_registerButton.pressed.connect(func() -> void: OpenBbDialog(-1, _registerKey))
		paramsBox.add_child(_registerButton)
		return
	if str(_varData.get("type", "number")) != "number":
		AddNotice("累加只对「数值」变量有效；当前变量是「%s」。" % BbTypeLabel(str(_varData.get("type", ""))))
		return
	paramsBox.add_child(MakeLabel(str(field.get("label", "累加量"))))
	var _spin := SpinBox.new()
	_spin.name = FieldControlName("value")
	_spin.min_value = -1000000
	_spin.max_value = 1000000
	_spin.step = 1
	_spin.suffix = str(field.get("suffix", ""))
	_spin.value = float(action.get("value", FieldDefault(field)))
	_spin.value_changed.connect(func(valueNow: float) -> void:
		WriteField(ownerId, nodeType, "value", valueNow, false))
	paramsBox.add_child(_spin)


func CoerceNumber(text: String) -> Variant:
	var _trimmed := text.strip_edges()
	if _trimmed.is_valid_int():
		return int(_trimmed)
	if _trimmed.is_valid_float():
		return float(_trimmed)
	return _trimmed


func AddPointField(field: Dictionary, values: Dictionary, ownerId: String, nodeType: String) -> void:
	var _key := str(field.get("key", "point"))
	var _xKey := str(field.get("xKey", "x"))
	var _yKey := str(field.get("yKey", "y"))
	var _optional := bool(field.get("optional", false))
	var _hasPoint := values.has(_xKey) and values.has(_yKey)
	var _row := HBoxContainer.new()
	_row.add_theme_constant_override("separation", 4)
	paramsBox.add_child(_row)
	var _enabled := not _optional or _hasPoint
	if _optional:
		var _toggle := CheckButton.new()
		_toggle.name = FieldControlName(_key) + "On"
		_toggle.text = "指定点位"
		_toggle.button_pressed = _enabled
		_row.add_child(_toggle)
		_toggle.toggled.connect(func(on: bool) -> void:
			if on:
				WriteField(ownerId, nodeType, _xKey, field.get("defaultX", 0), false)
				WriteField(ownerId, nodeType, _yKey, field.get("defaultY", 0), false)
			else:
				EraseFields(ownerId, nodeType, [_xKey, _yKey])
			LoadNodeIntoSidebar(ownerId))
	var _xSpin := SpinBox.new()
	_xSpin.name = FieldControlName(_key) + "X"
	_xSpin.min_value = -100000
	_xSpin.max_value = 100000
	_xSpin.step = 1
	_xSpin.suffix = " X"
	_xSpin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_xSpin.editable = _enabled
	if values.has(_xKey) and (values[_xKey] is int or values[_xKey] is float):
		_xSpin.value = float(values[_xKey])
	_row.add_child(_xSpin)
	var _ySpin := SpinBox.new()
	_ySpin.name = FieldControlName(_key) + "Y"
	_ySpin.min_value = -100000
	_ySpin.max_value = 100000
	_ySpin.step = 1
	_ySpin.suffix = " Y"
	_ySpin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ySpin.editable = _enabled
	if values.has(_yKey) and (values[_yKey] is int or values[_yKey] is float):
		_ySpin.value = float(values[_yKey])
	_row.add_child(_ySpin)
	_xSpin.value_changed.connect(func(valueNow: float) -> void:
		WriteField(ownerId, nodeType, _xKey, int(round(valueNow)), false))
	_ySpin.value_changed.connect(func(valueNow: float) -> void:
		WriteField(ownerId, nodeType, _yKey, int(round(valueNow)), false))


func AddPointsField(field: Dictionary, values: Dictionary, ownerId: String, nodeType: String) -> void:
	var _key := str(field.get("key", "points"))
	var _points := AsArray(values.get(_key, []))
	for _index in range(_points.size()):
		if not (_points[_index] is Array) or (_points[_index] as Array).size() < 2:
			continue
		var _pair: Array = _points[_index]
		var _row := HBoxContainer.new()
		_row.add_theme_constant_override("separation", 4)
		paramsBox.add_child(_row)
		var _xSpin := SpinBox.new()
		_xSpin.name = FieldControlName(_key) + str(_index) + "X"
		_xSpin.min_value = -100000
		_xSpin.max_value = 100000
		_xSpin.step = 1
		_xSpin.suffix = " X"
		_xSpin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_xSpin.value = float(_pair[0]) if (_pair[0] is int or _pair[0] is float) else 0.0
		_row.add_child(_xSpin)
		var _ySpin := SpinBox.new()
		_ySpin.name = FieldControlName(_key) + str(_index) + "Y"
		_ySpin.min_value = -100000
		_ySpin.max_value = 100000
		_ySpin.step = 1
		_ySpin.suffix = " Y"
		_ySpin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_ySpin.value = float(_pair[1]) if (_pair[1] is int or _pair[1] is float) else 0.0
		_row.add_child(_ySpin)
		var _pointIndex := _index
		_xSpin.value_changed.connect(func(valueNow: float) -> void:
			WritePoint(_key, _pointIndex, 0, int(round(valueNow)), ownerId, nodeType))
		_ySpin.value_changed.connect(func(valueNow: float) -> void:
			WritePoint(_key, _pointIndex, 1, int(round(valueNow)), ownerId, nodeType))
		var _del := Button.new()
		_del.text = "删除"
		_del.pressed.connect(func() -> void:
			RemovePoint(_key, _pointIndex, ownerId, nodeType))
		_row.add_child(_del)
	var _add := Button.new()
	_add.name = FieldControlName(_key) + "Add"
	_add.text = "＋ 添加巡逻点"
	_add.pressed.connect(func() -> void: AddPoint(_key, ownerId, nodeType))
	paramsBox.add_child(_add)
	if _points.is_empty():
		var _hint := Label.new()
		_hint.text = "（还没有巡逻点）"
		_hint.modulate = Color(0.7, 0.75, 0.85)
		paramsBox.add_child(_hint)


func AddLandKindsField(field: Dictionary, values: Dictionary, ownerId: String, nodeType: String) -> void:
	var _key := str(field.get("key", "kinds"))
	var _options := AsArray(field.get("options", []))
	var _current := AsArray(values.get(_key, []))
	var _flow := HFlowContainer.new()
	_flow.add_theme_constant_override("h_separation", 8)
	paramsBox.add_child(_flow)
	for _option in _options:
		if not (_option is Dictionary):
			continue
		var _kind := str((_option as Dictionary).get("value", ""))
		var _check := CheckButton.new()
		_check.name = FieldControlName(_key) + str(_kind)
		_check.text = str((_option as Dictionary).get("label", _kind))
		_check.button_pressed = _current.has(_kind)
		var _fieldKey := _key
		_check.toggled.connect(func(_on: bool) -> void:
			var _picked: Array = []
			for _child in _flow.get_children():
				if _child is CheckButton and (_child as CheckButton).button_pressed:
					_picked.append(str((_child as CheckButton).name).trim_prefix(FieldControlName(_fieldKey)))
			WriteField(ownerId, nodeType, _fieldKey, _picked, false))
		_flow.add_child(_check)


func SummaryRefreshes(fieldType: String, key: String) -> bool:
	if fieldType in ["npc", "status", "skill", "item", "quest", "tree", "bbKey", "event", "enum", "speechLine"]:
		return true
	if key == "value" or key == "key":
		return true
	return false


# ------------------------------------------------------------------ 写回 / 切换

## 往当前节点正确的层写一个字段：一律写进 props 顶层（条件组的叶子除外）。
func WriteField(ownerId: String, nodeType: String, key: String, value: Variant, refresh: bool) -> void:
	if structuredSyncing or ownerId.is_empty() or not nodes.has(ownerId):
		return
	# 条件组编辑中：叶子字段写进当前叶子的字典，再由 writer 写回节点。
	if condActive and condOwner == ownerId and key != "name" and key != "desc" \
			and key != "priority" and nodeType == "condition":
		WriteCondLeaf(key, value)
		return
	var _nodeData: Dictionary = nodes[ownerId]
	var _props := AsDict(_nodeData.get("props", {})).duplicate(true)
	_props[key] = value
	_nodeData["props"] = _props
	nodes[ownerId] = _nodeData
	MarkDirty()
	if refresh:
		RebuildGraph()
	elif key == "name":
		RefreshNodeTitle(ownerId)
## 可选点位关掉时把 x/y 从 props 里删掉（执行器按"没给点位"处理）。
func EraseFields(ownerId: String, nodeType: String, keys: Array) -> void:
	if structuredSyncing or ownerId.is_empty() or not nodes.has(ownerId):
		return
	var _nodeData: Dictionary = nodes[ownerId]
	var _props := AsDict(_nodeData.get("props", {})).duplicate(true)
	for _key in keys:
		_props.erase(str(_key))
	_nodeData["props"] = _props
	nodes[ownerId] = _nodeData
	MarkDirty()


func RefreshNodeTitle(ownerId: String) -> void:
	if graph == null or not nodes.has(ownerId):
		return
	var _nodeName := str(idToName.get(ownerId, ""))
	if _nodeName.is_empty():
		return
	var _graphNode := graph.get_node_or_null(NodePath(_nodeName))
	if not (_graphNode is GraphNode):
		return
	var _nodeData: Dictionary = nodes[ownerId]
	var _props := AsDict(_nodeData.get("props", {}))
	var _title := "%s / %s" % [TypeLabel(str(_nodeData.get("type", ""))), ownerId]
	var _display := str(_props.get("name", "")).strip_edges()
	if not _display.is_empty():
		_title += " · " + _display
	(_graphNode as GraphNode).title = _title


func WritePoint(key: String, index: int, axis: int, value: int, ownerId: String, nodeType: String) -> void:
	if ownerId.is_empty() or not nodes.has(ownerId):
		return
	var _nodeData: Dictionary = nodes[ownerId]
	var _props := AsDict(_nodeData.get("props", {})).duplicate(true)
	var _points := AsArray(_props.get(key, []))
	if index < 0 or index >= _points.size():
		return
	var _pair: Array = _points[index] if _points[index] is Array else [0, 0]
	while _pair.size() < 2:
		_pair.append(0)
	_pair[axis] = value
	_points[index] = _pair
	WriteField(ownerId, nodeType, key, _points, false)


func AddPoint(key: String, ownerId: String, nodeType: String) -> void:
	if ownerId.is_empty() or not nodes.has(ownerId):
		return
	var _nodeData: Dictionary = nodes[ownerId]
	var _props := AsDict(_nodeData.get("props", {}))
	var _points := AsArray(_props.get(key, [])).duplicate(true)
	_points.append([0, 0])
	WriteField(ownerId, nodeType, key, _points, false)
	LoadNodeIntoSidebar(ownerId)


func RemovePoint(key: String, index: int, ownerId: String, nodeType: String) -> void:
	if ownerId.is_empty() or not nodes.has(ownerId):
		return
	var _nodeData: Dictionary = nodes[ownerId]
	var _props := AsDict(_nodeData.get("props", {}))
	var _points := AsArray(_props.get(key, [])).duplicate(true)
	if index < 0 or index >= _points.size():
		return
	_points.remove_at(index)
	WriteField(ownerId, nodeType, key, _points, false)
	LoadNodeIntoSidebar(ownerId)


## 「动作」下拉：直接换行为树动作叶子的动作，不再手写 JSON 对接。
## 换成 path 时轨迹编辑面板自动弹出。
func OnBtActionChanged(index: int) -> void:
	if structuredSyncing:
		return
	var _ids := formActionIds if not formActionIds.is_empty() else actionIds
	if index < 0 or index >= _ids.size():
		return
	if selectedId.is_empty() or not nodes.has(selectedId):
		return
	var _nodeData: Dictionary = nodes[selectedId]
	if str(_nodeData.get("type", "")) != "action":
		return
	var _kind := str(_ids[index])
	var _props := AsDict(_nodeData.get("props", {})).duplicate(true)
	var _oldAction := _props
	_props = CanonicalAction(_kind, _oldAction)
	_nodeData["props"] = _props
	nodes[selectedId] = _nodeData
	MarkDirty()
	RebuildGraph()
	LoadNodeIntoSidebar(selectedId)
	# 动作改成「轨迹」：直接把轨迹编辑面板带出来，省得再点一次按钮。
	if _kind == "path":
		OpenPathEditorFor(selectedId)
	SetStatus("动作已改为：%s。" % KindLabel(_kind))


## 「过渡条件 / 检查条件」下拉：Transition 改 when.check，BT 条件节点改 props.check；
## 带数值的条件自动预填参数表里的默认值。
func OnWhenChanged(index: int) -> void:
	if structuredSyncing:
		return
	var _ids := formCheckIds if not formCheckIds.is_empty() else checkIds
	if index < 0 or index >= _ids.size():
		return
	if selectedId.is_empty() or not nodes.has(selectedId):
		return
	var _check := str(_ids[index])
	var _nodeData: Dictionary = nodes[selectedId]
	var _nodeType := str(_nodeData.get("type", ""))
	var _cond := {"check": _check}
	var _entry := SchemaCheck(_check)
	for _field in AsArray(_entry.get("fields", [])):
		if not (_field is Dictionary):
			continue
		if not bool((_field as Dictionary).get("auto", true)):
			continue
		var _fieldType := str((_field as Dictionary).get("type", "text"))
		if _fieldType == "bbValue":
			continue
		_cond[str((_field as Dictionary).get("key", ""))] = FieldDefault(_field)
	if bool(_entry.get("operator", false)):
		_cond["left"] = DefaultLeftId()
		if _check != "exists":
			_cond["value"] = "" if (_check == "eq" or _check == "neq") else 0
	var _props := AsDict(_nodeData.get("props", {})).duplicate(true)
	if _nodeType == "condition":
		_props = _cond
	else:
		_props["when"] = _cond
	_nodeData["props"] = _props
	nodes[selectedId] = _nodeData
	MarkDirty()
	RebuildGraph()
	LoadNodeIntoSidebar(selectedId)
	SetStatus("条件已改为：%s。" % CheckLabel(_check))


# ------------------------------------------------------------------ 轨迹预设

## 侧栏按钮入口：选中「动作：轨迹」节点后直接打开轨迹编辑面板。
## 把动作选成「轨迹（画飞行路线）」时面板也会自动弹出。
func OnOpenPathPreset() -> void:
	if selectedId.is_empty() or not nodes.has(selectedId):
		ShowMessage("先在图上选中一个「动作：轨迹」节点。")
		return
	if not IsPathActionNode(selectedId):
		ShowMessage("轨迹编辑面板只属于「动作：轨迹」节点。

当前选中的是「%s」。

要用它：新建一个动作节点，把动作选成「轨迹（画飞行路线）」，面板会自动弹出来。" % [
			NodeDisplay(selectedId)])
		return
	OpenPathEditorFor(selectedId)


## 参数表里这个节点的默认说明：动作/条件按词条 desc，结构节点按类型 desc。
func SchemaDescOf(nodeType: String, props: Dictionary) -> String:
	if nodeType == "action":
		return str(SchemaAction(str(props.get("action", ""))).get("desc", ""))
	if nodeType == "condition":
		return str(SchemaCheck(str(props.get("check", ""))).get("desc", ""))
	for _entry in SchemaTypes("behaviorTree"):
		if _entry is Dictionary and str(_entry.get("id", "")) == nodeType:
			return str(_entry.get("desc", ""))
	return ""


## 这个节点是不是「动作：轨迹」叶子（轨迹编辑面板的服务对象）。
func IsPathActionNode(nodeId: String) -> bool:
	if not nodes.has(nodeId):
		return false
	var _nodeData: Dictionary = nodes[nodeId]
	if str(_nodeData.get("type", "")) != "action":
		return false
	return str(AsDict(_nodeData.get("props", {})).get("action", "")).to_lower() == "path"


## 真正把轨迹编辑窗口带出来（只对「动作：轨迹」生效）。
## 窗口实例跨开关复用；脚本热重载后旧实例可能没有 OpenFor（表现为点了按钮没反应），
## 这时重建一个，别让旧实例卡死入口。
func OpenPathEditorFor(nodeId: String) -> void:
	if nodeId.is_empty() or not nodes.has(nodeId):
		return
	var _nodeData: Dictionary = nodes[nodeId]
	if pathWindow == null or not is_instance_valid(pathWindow) \
			or not pathWindow.has_method("OpenFor"):
		if pathWindow != null and is_instance_valid(pathWindow):
			pathWindow.queue_free()
		pathWindow = PATH_WINDOW.new()
		add_child(pathWindow)
		pathWindow.Applied.connect(OnPathPresetApplied)
	pathWindowNodeId = nodeId
	pathWindow.call("OpenFor", AsDict(_nodeData.get("props", {})))
	SetStatus("轨迹编辑面板已打开（正在编辑：%s）。" % NodeDisplay(nodeId))


## 选中的节点不再是窗口正在编辑的那个「动作：轨迹」节点时，收起窗口：
## 窗口的"保存到节点"写回的是当前选中节点，不收起就会把路线写进别的节点。
func SyncPathEditorTarget() -> void:
	if pathWindow == null or not is_instance_valid(pathWindow) or not pathWindow.visible:
		return
	if not IsPathActionNode(pathWindowNodeId) or selectedId != pathWindowNodeId:
		pathWindow.visible = false
		pathWindowNodeId = ""


## 窗口产出：记录库写进「动作：轨迹」节点的 props（props 本身就是那条 path 动作）。
## 顶层 pick/view/zoom/routes 始终等于当前生效记录——运行时只读顶层，不用改；
## records/record 是编辑器的记录库（新建 N 条 + 浏览以往记录），运行时按 key 取值，多出的键不影响。
func OnPathPresetApplied(data: Dictionary) -> void:
	# 双保险：窗口正在编辑的节点已经不是当前选中（切走/删掉）就不写，防止路线进错节点。
	if pathWindowNodeId.is_empty() or selectedId != pathWindowNodeId:
		return
	if not nodes.has(selectedId):
		return
	var _records: Array = []
	if data.get("records") is Array:
		_records = (data["records"] as Array).duplicate(true)
	if _records.is_empty():
		SetStatus("轨迹数据为空，没有写回。")
		return
	var _active := clampi(int(data.get("active", 0)), 0, _records.size() - 1)
	var _current: Dictionary = _records[_active]
	var _nodeData: Dictionary = nodes[selectedId]
	var _props := AsDict(_nodeData.get("props", {})).duplicate(true)
	_props["action"] = "path"
	_props["pick"] = str(_current.get("pick", "random"))
	var _viewVal: Variant = _current.get("view", [1920.0, 1080.0])
	if _viewVal is Vector2:
		_viewVal = [(_viewVal as Vector2).x, (_viewVal as Vector2).y]
	_props["view"] = _viewVal
	_props["zoom"] = float(_current.get("zoom", 0.5))
	_props["routes"] = (_current.get("routes", []) as Array).duplicate(true)
	_props["records"] = _records
	_props["record"] = _active
	_nodeData["props"] = _props
	nodes[selectedId] = _nodeData
	MarkDirty()
	RebuildGraph()
	if selectedId == pathWindowNodeId:
		RebuildParams(str(_nodeData.get("type", "")), _props)
	SetStatus("轨迹已写入「%s」（共 %d 条记录，当前生效第 %d 条 / %d 条路径）。" % [
		NodeDisplay(selectedId), _records.size(), _active + 1,
		(_current.get("routes", []) as Array).size()])


func OnValidate() -> void:
	SyncPositions()
	var _errors := ValidateModel()
	if _errors.is_empty():
		SetStatus("校验通过：节点 %d 个，连接 %d 条。" % [nodes.size(), edges.size()])
		ShowMessage("校验通过。\n节点 %d 个，连接 %d 条。" % [nodes.size(), edges.size()])
	else:
		SetStatus("校验失败：共 %d 个问题。" % _errors.size())
		ShowMessage("校验失败：\n" + "\n".join(_errors))


func ValidateModel() -> Array:
	var _errors: Array = []
	for _issue in importIssues:
		_errors.append(str(_issue))
	if not unitLabels.has(unit):
		_errors.append("这张图没有有效的用途（人物 / 怪物 / 飞鸟 / 棋战）。")
	if nodes.is_empty():
		_errors.append("图中没有任何节点")
		return _errors
	var _seenIds: Dictionary = {}
	var _allowedTypes: Array = typeValues if not typeValues.is_empty() \
		else (SchemaTypes(kind).map(func(entry: Dictionary) -> String: return str(entry.get("id", ""))))
	for _nodeId in nodes.keys():
		var _idText := str(_nodeId)
		if _idText.strip_edges().is_empty():
			_errors.append("存在空的节点标识。")
		if _seenIds.has(_idText):
			_errors.append("有重复的节点标识：" + NodeDisplay(_idText))
		_seenIds[_idText] = true
		var _nodeData: Dictionary = nodes[_nodeId]
		var _nodeType := str(_nodeData.get("type", ""))
		if not _allowedTypes.has(_nodeType):
			_errors.append("「%s」的类型不受支持。" % NodeDisplay(_idText))
		var _props: Variant = _nodeData.get("props", {})
		if not (_props is Dictionary):
			_errors.append("「%s」的属性必须是对象。" % NodeDisplay(_idText))
			continue
		var _propsDict: Dictionary = _props
		if businessIds.has(_nodeType):
			var _bizEntry := SchemaCheck(_nodeType)
			if _bizEntry.is_empty() or not EntrySupports(_bizEntry, unit):
				_errors.append("「%s」的业务条件「%s」不支持当前用途（%s）。" % [
					NodeDisplay(_idText), TypeLabel(_nodeType), UnitLabel(unit)])
		elif _nodeType == "condition":
			ValidateConditionVocab(_propsDict, _errors, _idText)
		elif _nodeType == "action":
			ValidateActionVocab(_propsDict, _errors, _idText)
		elif _nodeType == "subtree":
			ValidateTreeRef(str(_propsDict.get("tree", "")).strip_edges(), _idText, _errors)
	for _edge in edges:
		var _fromId := str(_edge.get("from", ""))
		var _toId := str(_edge.get("to", ""))
		if not nodes.has(_fromId):
			_errors.append("连接起点不存在（已丢失）。")
		if not nodes.has(_toId):
			_errors.append("连接终点不存在（已丢失）。")
		if not _fromId.is_empty() and _fromId == _toId:
			_errors.append("「%s」不能连接到自己。" % NodeDisplay(_fromId))
	ValidateBt(_errors)
	return _errors


## 条件词表校验：组合条件（数组 / all / any / not）递归，叶子必须是当前用途支持的 check。
func ValidateConditionVocab(cond: Variant, errors: Array, nodeId: String) -> void:
	if cond is Array:
		for _entry in cond:
			ValidateConditionVocab(_entry, errors, nodeId)
		return
	if not (cond is Dictionary):
		return
	var _d: Dictionary = cond
	for _wrapper in ["all", "any"]:
		if _d.get(_wrapper) is Array:
			for _entry in _d.get(_wrapper):
				ValidateConditionVocab(_entry, errors, nodeId)
	if _d.has("not"):
		ValidateConditionVocab(_d.get("not"), errors, nodeId)
	var _check := str(_d.get("check", "")).strip_edges()
	if _check.is_empty():
		return
	var _entry := SchemaCheck(_check)
	if _entry.is_empty() or not EntrySupports(_entry, unit):
		errors.append("「%s」的条件「%s」不支持当前用途（%s）。" % [
			NodeDisplay(nodeId), CheckLabel(_check), UnitLabel(unit)])
	if bool(_entry.get("operator", false)):
		var _leftId := str(_d.get("left", "")).strip_edges()
		if _leftId.is_empty():
			errors.append("「%s」没有选左值。" % NodeDisplay(nodeId))
		else:
			var _needs := ""
			var _known := false
			for _item in AsArray(schema.get("leftValues", [])):
				if _item is Dictionary and str((_item as Dictionary).get("id", "")) == _leftId:
					_known = true
					_needs = str((_item as Dictionary).get("needsKey", ""))
					break
			if not _known:
				errors.append("「%s」的左值「%s」不认识。" % [NodeDisplay(nodeId), _leftId])
			elif not _needs.is_empty() and str(_d.get("key", "")).strip_edges().is_empty():
				errors.append("「%s」的左值还缺一个目标。" % NodeDisplay(nodeId))


## 动作词表校验：动作必须是当前用途支持、且带齐必填字段。
func ValidateActionVocab(action: Dictionary, errors: Array, nodeId: String) -> void:
	var _kind := str(action.get("action", "cast")).strip_edges()
	var _entry := SchemaAction(_kind)
	if _entry.is_empty() or not EntrySupports(_entry, unit):
		errors.append("「%s」的动作「%s」不支持当前用途（%s）。" % [
			NodeDisplay(nodeId), KindLabel(_kind), UnitLabel(unit)])
	if (_kind == "set" or _kind == "add") and str(action.get("key", "")).strip_edges().is_empty():
		errors.append("「%s」缺少黑板变量。" % NodeDisplay(nodeId))


func ValidateTreeRef(ref: String, nodeId: String, errors: Array) -> void:
	if ref.is_empty():
		errors.append("「%s」没有选择引用图。" % NodeDisplay(nodeId))
		return
	if ref == treeId:
		errors.append("「%s」不能引用当前图自己。" % NodeDisplay(nodeId))
		return
	if not FileAccess.file_exists(aiDir + "/" + ref + ".json"):
		errors.append("「%s」引用的图不存在。" % NodeDisplay(nodeId))
		return
	EnsureTreeMeta(false)
	var _meta := AsDict(treeMeta.get(ref, {}))
	if _meta.is_empty():
		errors.append("「%s」引用的图无法解析。" % NodeDisplay(nodeId))
		return
	var _refUnit := str(_meta.get("unit", "")).strip_edges()
	if not _refUnit.is_empty() and _refUnit != unit:
		errors.append("「%s」引用的图用途不一致（%s ≠ %s）。" % [
			NodeDisplay(nodeId), UnitLabel(_refUnit), UnitLabel(unit)])


func ValidateBt(errors: Array) -> void:
	var _roots: Array = []
	var _incoming: Dictionary = {}
	for _edge in edges:
		var _toId := str(_edge.get("to", ""))
		_incoming[_toId] = int(_incoming.get(_toId, 0)) + 1
		if int(_incoming[_toId]) > 1:
			errors.append("「%s」有多个父节点。" % NodeDisplay(_toId))
	for _nodeId in nodes.keys():
		if not _incoming.has(str(_nodeId)):
			_roots.append(str(_nodeId))
	if _roots.is_empty():
		errors.append("行为树缺少根节点（所有节点都有父节点）")
		return
	if _roots.size() > 1:
		var _rootNames: Array = []
		for _rootId in _roots:
			_rootNames.append(NodeDisplay(str(_rootId)))
		errors.append("行为树存在多个根节点：" + "、".join(_rootNames))
		return
	var _rootId := str(_roots[0])
	DetectCycle(_rootId, {}, errors)
	var _reachable: Dictionary = {}
	CollectReachable(_rootId, _reachable)
	for _nodeId in nodes.keys():
		if not _reachable.has(str(_nodeId)):
			errors.append("「%s」从根节点不可达。" % NodeDisplay(str(_nodeId)))


func DetectCycle(nodeId: String, visiting: Dictionary, errors: Array) -> void:
	if visiting.has(nodeId):
		errors.append("行为树存在环：「%s」。" % NodeDisplay(nodeId))
		return
	visiting[nodeId] = true
	for _edge in edges:
		if str(_edge.get("from", "")) == nodeId:
			var _childId := str(_edge.get("to", ""))
			if nodes.has(_childId):
				DetectCycle(_childId, visiting, errors)
	visiting.erase(nodeId)


func CollectReachable(nodeId: String, reachable: Dictionary) -> void:
	if reachable.has(nodeId):
		return
	reachable[nodeId] = true
	for _edge in edges:
		if str(_edge.get("from", "")) == nodeId:
			CollectReachable(str(_edge.get("to", "")), reachable)


# ------------------------------------------------------------------ 下拉框 / 工具

func RefreshTreePicker() -> void:
	if treePicker == null:
		return
	EnsureTreeMeta(true)
	pickerKind = kind
	if treeLabel != null:
		treeLabel.text = "  行为树："
	suppressPicker = true
	var _count := FillGraphPicker(treePicker, "（选择行为树）", "behaviorTree", treeId)
	suppressPicker = false
	SetStatus("图列表已刷新：行为树 %d 个。" % _count)


## 填当前模式的图列表；返回真实图数量（不含占位项）。选中项按 tree_id 定位。
## 子流程不进主列表；但当正打开的就是某个子流程时，把它单独列出来，免得下拉显示成"未选中"。
func FillGraphPicker(picker: OptionButton, placeholder: String, filterType: String,
		selectedTreeId: String) -> int:
	picker.clear()
	picker.add_item(placeholder)
	picker.set_item_metadata(0, "")
	var _selected := 0
	var _count := 0
	var _options := TreeOptions(true, "", filterType, false)
	var _hasSelected := false
	for _option in _options:
		if not (_option is Dictionary):
			continue
		var _value := str((_option as Dictionary).get("value", ""))
		if not selectedTreeId.is_empty() and _value == selectedTreeId:
			_hasSelected = true
	if not _hasSelected and not selectedTreeId.is_empty() \
			and bool(AsDict(treeMeta.get(selectedTreeId, {})).get("sub", false)):
		_options.push_front({"value": selectedTreeId,
			"label": "%s（子流程·当前）" % TreeDisplay(selectedTreeId)})
	for _option in _options:
		if not (_option is Dictionary):
			continue
		var _value := str((_option as Dictionary).get("value", ""))
		picker.add_item(str((_option as Dictionary).get("label", "")))
		var _index := picker.item_count - 1
		picker.set_item_metadata(_index, _value)
		_count += 1
		if not selectedTreeId.is_empty() and _value == selectedTreeId:
			_selected = _index
	picker.select(_selected)
	return _count


func ScanTrees() -> Array:
	var _result: Array = []
	var _dir := DirAccess.open(aiDir)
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


## 图列表选中即打开；当前图有未保存改动时先确认，避免下拉一换就丢改动。
func OnGraphPickerSelected(picker: OptionButton, index: int) -> void:
	if suppressPicker or picker == null:
		return
	if index < 0 or index >= picker.item_count:
		return
	var _treeId := str(picker.get_item_metadata(index))
	if _treeId.is_empty() or _treeId == treeId:
		return
	# 列表只列当前模式，正常不会跨类型；这里仍校验一次，防止外部数据把类型标错。
	if str(treeMeta.get(_treeId, {}).get("type", "behaviorTree")) != kind:
		RefreshTreePicker()
		return
	if dirty:
		confirmOpenGraph.set_meta("treeId", _treeId)
		confirmOpenGraph.dialog_text = "当前图有未保存改动。\n\n打开另一张图会丢掉这些改动；要保留就先取消，用顶栏「保存」。"
		confirmOpenGraph.popup_centered(Vector2i(520, 260))
		SyncTreePicker()
		return
	OpenPath(aiDir + "/" + _treeId + ".json")


func OnOpenGraphConfirmed() -> void:
	var _treeId := str(confirmOpenGraph.get_meta("treeId", ""))
	if _treeId.is_empty():
		return
	OpenPath(aiDir + "/" + _treeId + ".json")


func ShowMessage(text: String) -> void:
	if message == null:
		return
	message.dialog_text = text
	message.popup_centered(Vector2i(520, 260))


func SetStatus(text: String) -> void:
	if status != null:
		status.text = text


# ------------------------------------------------------------------ 小工具

func AddEdge(fromId: String, toId: String) -> void:
	if fromId.is_empty() or toId.is_empty():
		return
	if HasEdge(fromId, toId):
		return
	edges.append({"from": fromId, "to": toId})


func HasEdge(fromId: String, toId: String) -> bool:
	for _edge in edges:
		if str(_edge.get("from", "")) == fromId and str(_edge.get("to", "")) == toId:
			return true
	return false


func FindBtRoot() -> String:
	var _incoming: Dictionary = {}
	for _edge in edges:
		_incoming[str(_edge.get("to", ""))] = true
	for _nodeId in nodes.keys():
		if not _incoming.has(str(_nodeId)):
			return str(_nodeId)
	return ""


func FirstNodeId() -> String:
	for _nodeId in nodes.keys():
		return str(_nodeId)
	return ""


## 生成不重复的节点 id：base / base_2 / base_3 …
func UniqueId(base: String) -> String:
	var _candidate := base
	var _counter := 2
	while nodes.has(_candidate):
		_candidate = "%s%d" % [base, _counter]
		_counter += 1
	return _candidate


func SafeFileId(text: String) -> String:
	var _safe := text.strip_edges()
	if _safe.is_empty():
		_safe = "aiTree"
	for _bad in ["/", "\\", ":", "*", "?", "\"", "<", ">", "|", " "]:
		_safe = _safe.replace(str(_bad), "_")
	return _safe


func AsDict(value: Variant) -> Dictionary:
	return value if value is Dictionary else {}


func AsArray(value: Variant) -> Array:
	return value if value is Array else []


## 参数控件名：field + 键名首字母大写（探针按这个名字找控件）。
func FieldControlName(key: String) -> String:
	return "field" + key.substr(0, 1).to_upper() + key.substr(1)


## 统一 ID 文本：Godot 的 JSON 数字都会变成 float，85.0 要按 "85" 对数据表。
## 与 ConstDefine.IdText 同口径（这里自带一份，编辑器插件不依赖运行时）。
func IdText(value: Variant) -> String:
	if value is int:
		return str(value)
	if value is float and is_equal_approx(value, roundf(value)):
		return str(int(value))
	var _text := str(value).strip_edges()
	if _text.is_valid_int():
		return str(int(_text))
	if _text.is_valid_float():
		var _number := float(_text)
		if is_equal_approx(_number, roundf(_number)):
			return str(int(_number))
	return _text


func SameValue(a: Variant, b: Variant) -> bool:
	if (a is int or a is float) and (b is int or b is float):
		return is_equal_approx(float(a), float(b))
	if a is String and b is String:
		return str(a) == str(b)
	return IdText(a) == IdText(b)


# ------------------------------------------------------------------ 调试接口（测试用）

func DebugState() -> Dictionary:
	return {
		"kind": kind,
		"unit": unit,
		"treeId": treeId,
		"displayName": displayName,
		"nodes": nodes.size(),
		"edges": edges.size(),
		"selected": selectedId,
		"filePath": filePath,
		"blackboard": blackboard.size(),
	}


func DebugNodeIds() -> Array:
	var _ids: Array = nodes.keys()
	_ids.sort()
	return _ids


func DebugEdges() -> Array:
	return edges.duplicate(true)


func DebugIssues() -> Array:
	return importIssues.duplicate()


func DebugValidate() -> Array:
	SyncPositions()
	return ValidateModel()


func DebugExport() -> Dictionary:
	return ExportData()


func DebugAddNode(typeName: String) -> String:
	var _index := addTypeValues.find(typeName)
	if _index >= 0:
		addTypePicker.select(_index)
		OnAddNode()
		return selectedId
	# 添加列表里现在直接列具体条件，通用「条件」不在列表内；按类型名建一个默认条件。
	for _entry in SchemaTypes(kind):
		if _entry is Dictionary and str((_entry as Dictionary).get("id", "")) == typeName:
			return CreateNode(typeName, "")
	return ""


func DebugConnect(fromId: String, toId: String) -> bool:
	if not nodes.has(fromId) or not nodes.has(toId):
		return false
	if fromId == toId or HasEdge(fromId, toId):
		return false
	importIssues.clear()
	edges.append({"from": fromId, "to": toId})
	return true


# ---- 参数表 / 黑板 / 字段控件的测试入口（不写界面逻辑，只读/驱动真实控件）


func DebugChecks() -> Array:
	return UnitCheckIds()


func DebugAllChecks() -> Array:
	return checkIds.duplicate()


func DebugActions() -> Array:
	return UnitActionIds()


func DebugAllActions() -> Array:
	return actionIds.duplicate()


func DebugAllStateActions() -> Array:
	return actionIds.duplicate()


## 测试用：切换图用途并刷新下拉/侧栏。
func DebugSetUnit(unitId: String) -> void:
	if not unitLabels.has(unitId):
		return
	unit = unitId
	SyncEditors()
	if not selectedId.is_empty() and nodes.has(selectedId):
		LoadNodeIntoSidebar(selectedId)
	RefreshNodePicker()


func DebugTypes(kind: String) -> Array:
	var _out: Array = []
	for _entry in SchemaTypes(kind):
		if _entry is Dictionary:
			_out.append(str(_entry.get("id", "")))
	return _out


func DebugKindLabel(kind: String) -> String:
	return KindLabel(kind)


func DebugCheckLabel(check: String) -> String:
	return CheckLabel(check)


func DebugBlackboard() -> Array:
	return blackboard.duplicate(true)


func DebugBlackboardVars() -> Array:
	return blackboard.duplicate(true)


func DebugBlackboardSet(index: int, varData: Dictionary) -> void:
	if index >= 0 and index < blackboard.size():
		blackboard[index] = varData.duplicate(true)
		RefreshBlackboardPage()


func DebugBlackboardAdd(varData: Dictionary) -> void:
	blackboard.append(varData.duplicate(true))
	RefreshBlackboardPage()


## 找当前参数区里的控件（按 field + 键名首字母大写命名）。
func DebugField(controlName: String) -> Control:
	if paramsBox == null:
		return null
	return paramsBox.find_child(controlName, true, false) as Control


## 直接按字段写回（等价于用户改控件）：测试可绕过控件的数值步进。
func DebugWriteField(key: String, value: Variant) -> void:
	if selectedId.is_empty() or not nodes.has(selectedId):
		return
	var _nodeType := str((nodes[selectedId] as Dictionary).get("type", ""))
	WriteField(selectedId, _nodeType, key, value, true)


