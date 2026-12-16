@tool
extends VBoxContainer

## AI 运行参数面板：读取/编辑 aiSettings.json（LOD 分级 / 感知半径 / 情绪调制）。
## 数据字段全部按 JSON 键自动生成（遍历键，不写死字段名以外的结构）：
##   布尔键 → CheckBox；数字键 → SpinBox（整数字段 step=1，写回不漂型）；
##   嵌套字典 → 分组标题后递归；数组 → 只读一行；未知新键自动多出一行，无需改面板。
## 加载沿用情绪调参面板验证过的 str_to_var 优先（整数落 int、小数落 float，保存写回不漂型），
## 解不动再退 JSON.parse_string；保存用 JSON.stringify，首次保存先做备份快照。
## 只在编辑器内工作，游戏运行时不会加载这里；世界侧唯一加载点仍是 WorldNpcView.AISettings
##（换图不重读，改完参数要重进世界才吃到——状态栏里提示）。

const DEFAULT_DATA_PATH := "res://Assets/Config/data/aiSettings.json"
## 保存写回前的备份后缀（首次保存做快照，之后不覆盖，保住最初原样）。
const BACKUP_SUFFIX := ".bakAiSettings_2026-11-14"

## 已知键的中文显示表（用户定案 2026-11-15：面板显示文字全中文）。没写进这里的键
## 回退原键并括注「未翻译」。JSON 英文键是数据契约——存盘/世界侧/探针一律用英文键，
## 中文只做显示层。
const KEY_LABELS := {
	"enabled": "总开关",
	"nearDecisionInterval": "视野内决策间隔（秒）",
	"farDecisionInterval": "视野外决策间隔（秒）",
	"viewHysteresisCells": "视野滞回边距（格）",
	"perceiveRadiusCells": "感知半径（格）",
	"monsterThinkBudgetMs": "怪物思考预算（毫秒/帧）",
	"monsterPathNodeBudget": "怪物寻路节点预算",
	"npcWalkSpeedScale": "人物走路速度倍率（相对主角）",
	"npcSocialScanRadius": "人物社交扫描半径（格）",
	"npcPauseOnDialogue": "对话时暂停人物 AI",
	"npcDialogueResumeBuffer": "对话结束恢复缓冲（秒）",
	"npcDialogueEventTtl": "NPC对话事件有效期（秒）",
	"npcDefaultAi": "人物默认 AI 图",
	"modulation": "情绪调制",
	"angerSpeedBonus": "愤怒移速加成",
	"fearSpeedBonus": "恐惧移速加成",
	"angerWanderRadiusBonus": "愤怒闲逛半径加成",
}

## 数据文件路径：探针/调试可指向临时副本，默认真实 aiSettings.json。
var dataPath := DEFAULT_DATA_PATH

## 数据字典：字段控件直接原地改这份（保存时整体写回）。
var data: Dictionary = {}

var status: Label = null
var fieldsBox: VBoxContainer = null
## 字段控件按桶登记，探针经它们走「真实 CheckBox/SpinBox 编辑链路」改值。
var boolChecks: Dictionary = {}
var scalarSpins: Dictionary = {}
## 嵌套字典段：段键 -> {子键 -> SpinBox}。
var nestedSpins: Dictionary = {}


func _ready() -> void:
	custom_minimum_size = Vector2(430, 200)
	BuildUi()
	DebugLoad()


# ------------------------------------------------------------------ UI

func BuildUi() -> void:
	var _head := Label.new()
	# 标题带版本标记：还显示旧标题就说明停靠面板还在跑旧脚本，需要重载一次。
	_head.text = "AI 运行参数（aiSettings.json v1）"
	_head.add_theme_font_size_override("font_size", 16)
	add_child(_head)

	var _toolbar := HFlowContainer.new()
	_toolbar.add_theme_constant_override("h_separation", 6)
	_toolbar.add_theme_constant_override("v_separation", 4)
	add_child(_toolbar)
	_toolbar.add_child(MakeButton("加载", OnReload))
	_toolbar.add_child(MakeButton("保存", OnSave))
	status = Label.new()
	status.text = "未加载"
	status.custom_minimum_size = Vector2(0, 22)
	add_child(status)

	# ---- 数据字段区（可滚动，字段按 JSON 键自动生成）
	var _scroll := ScrollContainer.new()
	_scroll.custom_minimum_size = Vector2(0, 160)
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	fieldsBox = VBoxContainer.new()
	fieldsBox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fieldsBox.add_theme_constant_override("separation", 4)
	_scroll.add_child(fieldsBox)

	var _hint := Label.new()
	_hint.text = "改完要重进世界才吃到（WorldView 进图时读一次，会话内不重读）"
	_hint.modulate = Color(1.0, 1.0, 1.0, 0.6)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_hint)


func OnReload() -> void:
	DebugLoad()


func OnSave() -> void:
	DebugSave()


# ------------------------------------------------------------------ 数据加载 / 保存

func DebugLoad() -> bool:
	var _path := NormalizePath(dataPath)
	if not FileAccess.file_exists(_path):
		SetStatus("找不到数据文件：" + _path)
		return false
	var _text := FileAccess.get_file_as_string(_path)
	# 与情绪调参面板同一条经验：JSON.parse_string 会把所有数字读成 float，保存时整数字段
	# 会漂成 1.0 的写法。str_to_var 用 Godot 变量文本解析同一份数据：整数落 int、小数落
	# float，保存写回不漂型。JSON 数据是变量文本的子集，解不动再退 JSON.parse_string。
	var _typed: Variant = str_to_var(_text)
	if _typed is Dictionary:
		LoadData(_typed as Dictionary)
		return true
	var _parsed: Variant = JSON.parse_string(_text)
	if not (_parsed is Dictionary):
		SetStatus("JSON 解析失败（不是字典）：" + _path)
		return false
	LoadData(_parsed as Dictionary)
	return true


## 手动塞数据：不经过磁盘，探针/调试用。
func DebugLoadDict(data: Dictionary) -> bool:
	LoadData(data)
	return true


func DebugSave() -> bool:
	if data.is_empty():
		SetStatus("没有可保存的数据，先点「加载」")
		return false
	var _path := NormalizePath(dataPath)
	var _backupPath := _path + BACKUP_SUFFIX
	# 首次保存做快照；之后不覆盖备份，保住最初原样。
	if not FileAccess.file_exists(_backupPath):
		var _backup := FileAccess.open(_backupPath, FileAccess.WRITE)
		if _backup == null:
			SetStatus("备份写入失败：%s（错误码 %d）" % [_backupPath, FileAccess.get_open_error()])
			return false
		_backup.store_string(FileAccess.get_file_as_string(_path))
		_backup.close()
	var _file := FileAccess.open(_path, FileAccess.WRITE)
	if _file == null:
		SetStatus("无法写入文件：%s（错误码 %d）" % [_path, FileAccess.get_open_error()])
		return false
	_file.store_string(JSON.stringify(data, "  ", false) + "\n")
	_file.close()
	SetStatus("已保存 %s（备份 %s）·重进世界生效" % [_path, BACKUP_SUFFIX])
	return true


func LoadData(source: Dictionary) -> void:
	data = source.duplicate(true)
	RebuildFields()
	SetStatus(LoadStatusText())


func LoadStatusText() -> String:
	var _fieldCount := boolChecks.size() + scalarSpins.size() + CountNested(nestedSpins)
	return "已加载 %s（%d 布尔 / %d 标量 / %d 组嵌套 / 共 %d 个字段）" % [
		dataPath, boolChecks.size(), scalarSpins.size(),
		nestedSpins.size(), _fieldCount,
	]


# ------------------------------------------------------------------ 字段生成（按 JSON 键自动生成）

func RebuildFields() -> void:
	ClearChildren(fieldsBox)
	boolChecks.clear()
	scalarSpins.clear()
	nestedSpins.clear()
	if data.is_empty():
		var _hint := Label.new()
		_hint.text = "未加载数据：点「加载」读取 aiSettings.json"
		fieldsBox.add_child(_hint)
		return
	for _key in data.keys():
		BuildValueRow(fieldsBox, str(_key), data[_key], data, str(_key), 0)


## 通用一行：布尔 → CheckBox；数字 → SpinBox；字典 → 分组标题 + 递归；数组 → 只读；其余 → 文本行。
func BuildValueRow(parent: Control, key: String, value: Variant,
		target: Dictionary, sectionKey: String, depth: int) -> void:
	if value is bool:
		var _row := HBoxContainer.new()
		parent.add_child(_row)
		_row.add_child(MakeNameLabel(LabelFor(key)))
		var _check := CheckBox.new()
		_check.button_pressed = bool(value)
		_check.toggled.connect(OnBoolToggled.bind(target, key))
		_row.add_child(_check)
		if depth == 0:
			boolChecks[key] = _check
		return
	if value is int or value is float:
		var _row := HBoxContainer.new()
		parent.add_child(_row)
		_row.add_child(MakeNameLabel(LabelFor(key)))
		var _spin := MakeScalarSpin(target, key, value)
		_row.add_child(_spin)
		if depth == 0:
			scalarSpins[key] = _spin
		elif sectionKey != key:
			if not nestedSpins.has(sectionKey):
				nestedSpins[sectionKey] = {}
			(nestedSpins[sectionKey] as Dictionary)[key] = _spin
		return
	if value is Dictionary:
		var _header := Label.new()
		_header.text = LabelFor(key)
		_header.add_theme_font_size_override("font_size", 14)
		parent.add_child(_header)
		for _childKey in (value as Dictionary).keys():
			BuildValueRow(parent, str(_childKey), (value as Dictionary)[_childKey],
				value, str(key), depth + 1)
		return
	# 数组/字符串等非调参值：只读展示，不生成编辑控件。
	var _row := HBoxContainer.new()
	parent.add_child(_row)
	var _label := Label.new()
	_label.text = "%s：%s（只读）" % [LabelFor(key), str(value)]
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_row.add_child(_label)


func MakeScalarSpin(target: Dictionary, key: String, value: Variant) -> SpinBox:
	var _spin := SpinBox.new()
	_spin.min_value = -1000.0
	_spin.max_value = 1000.0
	var _isInt := value is int
	_spin.step = 1.0 if _isInt else 0.05
	_spin.value = float(value)
	_spin.custom_minimum_size = Vector2(92, 0)
	_spin.value_changed.connect(OnFieldValueChanged.bind(target, key, _isInt))
	return _spin


## 所有字段编辑的唯一写入口：原地改 _data 的对应字典。
func OnFieldValueChanged(newValue: float, target: Dictionary, key: String, isInt: bool) -> void:
	target[key] = int(round(newValue)) if isInt else newValue


func OnBoolToggled(pressed: bool, target: Dictionary, key: String) -> void:
	target[key] = pressed


# ------------------------------------------------------------------ 小工具

func MakeButton(text: String, handler: Callable) -> Button:
	var _button := Button.new()
	_button.text = text
	_button.pressed.connect(handler)
	return _button


func MakeNameLabel(text: String) -> Label:
	var _label := Label.new()
	_label.text = text
	_label.custom_minimum_size = Vector2(150, 0)
	return _label


func SetStatus(text: String) -> void:
	if status != null:
		status.text = text


## 中文显示名：表里命中返回中文；未收录键回退原键并括注「未翻译」（显示层专用，
## 存盘仍用英文键）。
func LabelFor(key: String) -> String:
	if KEY_LABELS.has(key):
		return str(KEY_LABELS[key])
	return key + "（未翻译）"


func CountNested(source: Dictionary) -> int:
	var _total := 0
	for _key in source.keys():
		var _inner: Variant = source[_key]
		if _inner is Dictionary:
			_total += (_inner as Dictionary).size()
	return _total


func ClearChildren(node: Node) -> void:
	for _child in node.get_children():
		node.remove_child(_child)
		_child.queue_free()


func NormalizePath(path: String) -> String:
	return path.replace("\\", "/")


# ------------------------------------------------------------------ 探针 / 调试入口

func DebugState() -> Dictionary:
	return {
		"dataPath": dataPath,
		"loaded": not data.is_empty(),
		"boolCount": boolChecks.size(),
		"scalarCount": scalarSpins.size(),
		"sectionCount": nestedSpins.size(),
		"nestedFieldCount": CountNested(nestedSpins),
		"fieldTotal": boolChecks.size() + scalarSpins.size() + CountNested(nestedSpins),
	}


func DebugValues() -> Dictionary:
	return data.duplicate(true)


## 经真实 CheckBox 改布尔：程序赋值同样触发 toggled，走面板的正式编辑链路。
func DebugSetBool(key: String, value: bool) -> bool:
	if not (boolChecks.get(key, null) is CheckBox):
		return false
	(boolChecks[key] as CheckBox).button_pressed = value
	return true


## 经真实 SpinBox 改顶层标量：程序赋值同样触发 value_changed，走面板的正式编辑链路。
func DebugSetScalar(key: String, value: float) -> bool:
	return SetSpinValue(scalarSpins.get(key, null), value)


## 经真实 SpinBox 改嵌套字段（modulation 段这类）。
func DebugSetNested(section: String, key: String, value: float) -> bool:
	var _raw: Variant = nestedSpins.get(section, null)
	if not (_raw is Dictionary):
		return false
	return SetSpinValue((_raw as Dictionary).get(key, null), value)


func SetSpinValue(spin: Variant, value: float) -> bool:
	if not (spin is SpinBox):
		return false
	(spin as SpinBox).value = value
	return true
