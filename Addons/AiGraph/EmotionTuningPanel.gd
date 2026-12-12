@tool
extends VBoxContainer

## 情绪调参面板：读取/编辑 emotions.json，内置「事件回放」模拟曲线（不依赖游戏运行时）。
## 数据字段全部按 JSON 键自动生成（遍历键，不写死情绪名/性格名/事件名）。
## 模拟直接驱动纯计算层 emotion_model.gd：选事件+性格 → 注入 → tick 衰减 →
## 各通道折线 + 阈值虚线 + 当前情绪名；调阈值/冲量/衰减立刻能看到曲线变化。
## 只在编辑器内工作，游戏运行时不会加载这里。

const EMOTION_MODEL := preload("res://Assets/Scripts/AI/EmotionModel.gd")
const DEFAULT_DATA_PATH := "res://Assets/Config/data/emotions.json"
## 保存写回前的备份后缀（首次保存做快照，之后不覆盖，保住最初原样）。
const BACKUP_SUFFIX := ".bakEmotionPanel_2026-11-14"
## 模拟用 actor key：面板只有一块情绪板。
const ACTOR_KEY := "panelProbe"
## 曲线最多保留的点数，超出从头丢弃。
const HISTORY_CAP := 400
## 通道颜色按 emotions 数组顺序循环取用（数据驱动，颜色只做区分）。
const CHANNEL_COLORS: Array[Color] = [
	Color(0.92, 0.38, 0.34), Color(0.36, 0.62, 0.95), Color(0.42, 0.80, 0.45),
	Color(0.95, 0.78, 0.32), Color(0.78, 0.50, 0.92), Color(0.36, 0.82, 0.80),
	Color(0.94, 0.55, 0.72), Color(0.70, 0.70, 0.72),
]
## 中文显示表（用户定案 2026-11-15：面板显示文字全中文）。JSON 英文键是数据契约——
## 存盘/模拟/探针一律用英文键，中文只做显示层；没收录进表的键回退原键并括注「未翻译」。
const KEY_LABELS := {
	"emotions": "情绪通道",
	"decayPerMinute": "每分钟衰减",
	"thresholds": "情绪阈值",
	"events": "情绪事件",
	"personalities": "性格系数",
	"reunionDays": "重逢判定天数",
}
## 情绪通道中文表：阈值/冲量/系数的子键、图例、当前情绪名共用（calm 是模型的默认档）。
const EMOTION_LABELS := {
	"angry": "愤怒",
	"moved": "感动",
	"fear": "恐惧",
	"happy": "开心",
	"calm": "平静",
}
## 性格中文表（性格下拉显示名 / 行名 / 状态提示共用）。
const PERSONALITY_LABELS := {
	"default": "默认",
	"grumpy": "暴躁",
	"kind": "温和",
}
## 事件中文表（事件下拉显示名 / 行名 / 状态提示共用）。
const EVENT_LABELS := {
	"gift": "送礼",
	"talk": "交谈",
	"reunion": "重逢",
	"attacked": "受威胁",
	"insult": "被侮辱",
}

## 数据文件路径：探针/调试可指向临时副本，默认真实 emotions.json。
var dataPath := DEFAULT_DATA_PATH

## 规则字典：模型与本面板共享同一份引用（见 AttachModel），字段编辑原地生效。
var rules: Dictionary = {}
var model = null
var channelNames: Array = []
## 通道名 -> 历史值数组（与 CurveView 共享引用）。
var history: Dictionary = {}
var personality := ""

var status: Label = null
var currentLabel: Label = null
var eventPicker: OptionButton = null
var personalityPicker: OptionButton = null
var speedSpin: SpinBox = null
var curve: CurveView = null
var legend: HBoxContainer = null
var fieldsBox: VBoxContainer = null
## 字段控件按桶登记，探针经它们走「真实 SpinBox 编辑链路」改值。
var scalarSpins: Dictionary = {}
var thresholdSpins: Dictionary = {}
var eventRows: Dictionary = {}
var eventSpins: Dictionary = {}
var personalityRows: Dictionary = {}
var personalitySpins: Dictionary = {}


func _ready() -> void:
	custom_minimum_size = Vector2(430, 430)
	BuildUi()
	DebugLoad()


func _process(delta: float) -> void:
	# 编辑器内每帧推进模拟：倍速 0 = 暂停（探针会关掉 process 手动 tick）。
	if speedSpin == null:
		return
	TickSimulation(delta * speedSpin.value)


# ------------------------------------------------------------------ UI

func BuildUi() -> void:
	var _head := Label.new()
	# 标题带版本标记：还显示旧标题就说明停靠面板还在跑旧脚本，需要重载一次。
	_head.text = "情绪调参（emotions.json · 曲线回放 v1）"
	_head.add_theme_font_size_override("font_size", 16)
	add_child(_head)

	var _toolbar := HFlowContainer.new()
	_toolbar.add_theme_constant_override("h_separation", 6)
	_toolbar.add_theme_constant_override("v_separation", 4)
	add_child(_toolbar)
	_toolbar.add_child(MakeButton("加载", OnReload))
	_toolbar.add_child(MakeButton("保存", OnSave))
	_toolbar.add_child(MakeButton("重置模拟", OnResetPressed))
	status = Label.new()
	status.text = "未加载"
	status.custom_minimum_size = Vector2(0, 22)
	add_child(status)

	# ---- 模拟回放区
	var _simBar := HFlowContainer.new()
	_simBar.add_theme_constant_override("h_separation", 6)
	_simBar.add_theme_constant_override("v_separation", 4)
	add_child(_simBar)
	_simBar.add_child(MakePlainLabel("事件"))
	eventPicker = OptionButton.new()
	eventPicker.custom_minimum_size = Vector2(110, 0)
	_simBar.add_child(eventPicker)
	_simBar.add_child(MakePlainLabel("性格"))
	personalityPicker = OptionButton.new()
	personalityPicker.custom_minimum_size = Vector2(100, 0)
	personalityPicker.item_selected.connect(OnPersonalitySelected)
	_simBar.add_child(personalityPicker)
	_simBar.add_child(MakeButton("注入", OnInjectPressed))
	_simBar.add_child(MakePlainLabel("倍速"))
	speedSpin = SpinBox.new()
	speedSpin.min_value = 0.0
	speedSpin.max_value = 1000.0
	speedSpin.step = 1.0
	speedSpin.value = 60.0
	speedSpin.custom_minimum_size = Vector2(70, 0)
	speedSpin.tooltip_text = "0 = 暂停；60 = 现实 1 秒 ≈ 游戏 1 分钟"
	_simBar.add_child(speedSpin)

	currentLabel = Label.new()
	currentLabel.text = "当前情绪：—"
	add_child(currentLabel)

	legend = HBoxContainer.new()
	legend.add_theme_constant_override("h_separation", 8)
	add_child(legend)

	curve = CurveView.new()
	curve.custom_minimum_size = Vector2(430, 200)
	curve.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	curve.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(curve)

	# ---- 数据字段区（可滚动，字段按 JSON 键自动生成）
	var _scroll := ScrollContainer.new()
	_scroll.custom_minimum_size = Vector2(0, 240)
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	fieldsBox = VBoxContainer.new()
	fieldsBox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fieldsBox.add_theme_constant_override("separation", 4)
	_scroll.add_child(fieldsBox)


func OnReload() -> void:
	DebugLoad()


func OnSave() -> void:
	DebugSave()


func OnResetPressed() -> void:
	DebugReset()
	SetStatus("模拟已重置（规则改动保留）")


func OnInjectPressed() -> void:
	if model == null:
		SetStatus("数据未加载，先点「加载」")
		return
	if eventPicker == null or eventPicker.selected < 0:
		SetStatus("没有可选事件（events 为空）")
		return
	# 下拉显示中文、元数据存英文键：注入/存盘/模拟一律用英文键（数据契约）。
	var _eventId := str(eventPicker.get_item_metadata(eventPicker.selected))
	ApplyEvent(_eventId)
	SetStatus("已注入事件 %s（性格 %s）" % [
		Translated(_eventId, EVENT_LABELS), Translated(personality, PERSONALITY_LABELS)])


func OnPersonalitySelected(index: int) -> void:
	if personalityPicker != null:
		personality = str(personalityPicker.get_item_metadata(index))


# ------------------------------------------------------------------ 数据加载 / 保存

func DebugLoad() -> bool:
	var _path := NormalizePath(dataPath)
	if not FileAccess.file_exists(_path):
		SetStatus("找不到数据文件：" + _path)
		return false
	var _text := FileAccess.get_file_as_string(_path)
	# JSON.parse_string 会把所有数字读成 float（4.5 实测），保存时整数字段（阈值/冲量/
	# reunion_days）会漂成 60.0 的写法，把整份文件的数字格式全改了。str_to_var 用 Godot
	# 变量文本解析同一份数据：整数落成 int、小数落成 float，保存写回不漂型。
	# JSON 数据是变量文本的子集（数字/字符串/布尔/null/数组/字典），能解就用它；
	# 解不动（比如带 \uXXXX 转义）再退回 JSON.parse_string。
	var _typed: Variant = str_to_var(_text)
	if _typed is Dictionary:
		LoadRules(_typed as Dictionary)
		return true
	var _parsed: Variant = JSON.parse_string(_text)
	if not (_parsed is Dictionary):
		SetStatus("JSON 解析失败（不是字典）：" + _path)
		return false
	LoadRules(_parsed as Dictionary)
	return true


## 手动塞数据：不经过磁盘，探针/调试用。
func DebugLoadDict(rulesData: Dictionary) -> bool:
	LoadRules(rulesData)
	return true


func DebugSave() -> bool:
	if rules.is_empty():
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
	_file.store_string(JSON.stringify(rules, "  ", false) + "\n")
	_file.close()
	SetStatus("已保存 %s（备份 %s）" % [_path, BACKUP_SUFFIX])
	return true


func LoadRules(rulesData: Dictionary) -> void:
	rules = rulesData.duplicate(true)
	channelNames.clear()
	var _emotions: Variant = rules.get("emotions", [])
	if _emotions is Array:
		for _entry in _emotions:
			channelNames.append(str(_entry))
	AttachModel()
	RebuildAll()
	SetStatus(LoadStatusText())


func AttachModel() -> void:
	# 不走 Setup()：它会 duplicate 一份规则并清空情绪值，调参字段的修改就传不进模拟了。
	# 面板是调参前端，把规则字典按引用塞给纯计算层（对私有成员的一次性写入，仅此一处）；
	# 之后字段编辑原地改 rules，模型下一拍 / 下一次注入 / 下一次 Current() 立刻看到新值。
	model = EMOTION_MODEL.new()
	model.ruleTable = rules
	history.clear()


func LoadStatusText() -> String:
	var _fieldCount := scalarSpins.size() + thresholdSpins.size() \
		+ CountNested(eventSpins) + CountNested(personalitySpins)
	return "已加载 %s（%d 通道 / %d 事件 / %d 性格 / %d 个可调字段）" % [
		dataPath, channelNames.size(), DictOf(rules, "events").size(),
		DictOf(rules, "personalities").size(), _fieldCount,
	]


# ------------------------------------------------------------------ 模拟回放

func TickSimulation(deltaSeconds: float) -> void:
	if model == null or deltaSeconds <= 0.0:
		return
	model.Tick(deltaSeconds)
	RecordSnapshot()


func ApplyEvent(eventId: String) -> void:
	model.ApplyEvent(ACTOR_KEY, eventId, model.PersonalityCoeffs(personality))
	RecordSnapshot()


func RecordSnapshot() -> void:
	if model == null:
		return
	var _board: Dictionary = model.Values(ACTOR_KEY)
	for _channel in channelNames:
		if not history.has(_channel):
			history[_channel] = []
		var _series: Array = history[_channel]
		_series.append(float(_board.get(_channel, 0.0)))
		while _series.size() > HISTORY_CAP:
			_series.pop_front()
	UpdateCurrentLabel()
	if curve != null:
		curve.queue_redraw()


func UpdateCurrentLabel() -> void:
	if currentLabel == null:
		return
	if model == null:
		currentLabel.text = "当前情绪：—"
		return
	currentLabel.text = "当前情绪：" + Translated(model.Current(ACTOR_KEY), EMOTION_LABELS)


func RebuildAll() -> void:
	history.clear()
	FillPickers()
	RebuildLegend()
	BuildFields()
	UpdateCurrentLabel()
	if curve == null:
		return
	curve.channels = channelNames.duplicate()
	curve.colors = ChannelColors()
	curve.history = history
	var _thresholdsRef: Variant = rules.get("thresholds", {})
	curve.thresholds = _thresholdsRef if _thresholdsRef is Dictionary else {}
	curve.queue_redraw()


func FillPickers() -> void:
	# 下拉显示中文、元数据存英文键；选中前后都按英文键对账（SelectedKey）。
	var _priorEvent := SelectedKey(eventPicker)
	var _priorPersonality := SelectedKey(personalityPicker)
	eventPicker.clear()
	var _events: Dictionary = DictOf(rules, "events")
	for _eventId in _events.keys():
		eventPicker.add_item(Translated(str(_eventId), EVENT_LABELS))
		eventPicker.set_item_metadata(eventPicker.item_count - 1, str(_eventId))
	PickSelection(eventPicker, _priorEvent, "")
	personalityPicker.clear()
	var _personalities: Dictionary = DictOf(rules, "personalities")
	for _personality in _personalities.keys():
		personalityPicker.add_item(Translated(str(_personality), PERSONALITY_LABELS))
		personalityPicker.set_item_metadata(personalityPicker.item_count - 1, str(_personality))
	PickSelection(personalityPicker, _priorPersonality, "default")
	personality = SelectedKey(personalityPicker)


func RebuildLegend() -> void:
	ClearChildren(legend)
	var _colors := ChannelColors()
	if channelNames.is_empty():
		var _hint := Label.new()
		_hint.text = "（无通道）"
		legend.add_child(_hint)
		return
	for _channel in channelNames:
		var _swatch := ColorRect.new()
		_swatch.color = _colors[str(_channel)]
		_swatch.custom_minimum_size = Vector2(12, 12)
		legend.add_child(_swatch)
		var _label := Label.new()
		_label.text = Translated(str(_channel), EMOTION_LABELS)
		legend.add_child(_label)


# ------------------------------------------------------------------ 字段生成（按 JSON 键自动生成）

func BuildFields() -> void:
	ClearChildren(fieldsBox)
	scalarSpins.clear()
	thresholdSpins.clear()
	eventRows.clear()
	eventSpins.clear()
	personalityRows.clear()
	personalitySpins.clear()
	if rules.is_empty():
		var _hint := Label.new()
		_hint.text = "未加载数据：点「加载」读取 emotions.json"
		fieldsBox.add_child(_hint)
		return
	for _key in rules.keys():
		var _value: Variant = rules[_key]
		if _value is Dictionary:
			BuildDictSection(fieldsBox, str(_key), _value, 0, str(_key))
		elif _value is Array:
			BuildArrayRow(fieldsBox, str(_key), _value)
		else:
			BuildScalarRow(fieldsBox, LabelFor(str(_key)), rules, str(_key), true)


## 字典段：全标量 → 单行内联（thresholds 一行、每个事件/性格一行）；
## 还有子字典 → 分组标题后逐项递归（events / personalities 的外层）。
func BuildDictSection(parent: Control, key: String, dict: Dictionary, depth: int, sectionKey: String) -> void:
	var _allScalar := true
	for _childKey in dict.keys():
		if dict[_childKey] is Dictionary or dict[_childKey] is Array:
			_allScalar = false
			break
	if _allScalar:
		var _row := HBoxContainer.new()
		parent.add_child(_row)
		# 行名：depth 0 走顶层键中文表（阈值一行）；depth 1 是事件行/性格行，按段查表。
		_row.add_child(MakeNameLabel(LabelFor(key) if depth == 0 else SectionLabel(sectionKey, key)))
		for _childKey in dict.keys():
			# 子键（阈值/冲量/系数里的情绪通道）统一走情绪中文表。
			_row.add_child(MakeDimLabel(Translated(str(_childKey), EMOTION_LABELS)))
			var _spin := MakeScalarSpin(dict, str(_childKey), dict[_childKey])
			_row.add_child(_spin)
			match sectionKey:
				"thresholds":
					thresholdSpins[str(_childKey)] = _spin
				"events":
					if not eventSpins.has(str(key)):
						eventSpins[str(key)] = {}
					(eventSpins[str(key)] as Dictionary)[str(_childKey)] = _spin
				"personalities":
					if not personalitySpins.has(str(key)):
						personalitySpins[str(key)] = {}
					(personalitySpins[str(key)] as Dictionary)[str(_childKey)] = _spin
		if depth == 1:
			match sectionKey:
				"events":
					eventRows[key] = _row
				"personalities":
					personalityRows[key] = _row
		return
	var _header := Label.new()
	_header.text = LabelFor(key)
	_header.add_theme_font_size_override("font_size", 14)
	parent.add_child(_header)
	for _childKey in dict.keys():
		var _child: Variant = dict[_childKey]
		if _child is Dictionary:
			BuildDictSection(parent, str(_childKey), _child, depth + 1, sectionKey)
		elif _child is Array:
			BuildArrayRow(parent, str(_childKey), _child)
		else:
			BuildScalarRow(parent, Translated(str(_childKey), EMOTION_LABELS), dict, str(_childKey), false)


## register_scalar：只有顶层标量（decay_per_minute / reunion_days 这类）进 scalarSpins 桶，
## 嵌套字典里的散落标量不入桶，避免和顶层键撞名。
func BuildScalarRow(parent: Control, title: String, target: Dictionary, key: String, registerScalar: bool) -> void:
	var _row := HBoxContainer.new()
	parent.add_child(_row)
	_row.add_child(MakeNameLabel(title))
	var _spin := MakeScalarSpin(target, key, target.get(key, 0.0))
	_row.add_child(_spin)
	if registerScalar:
		scalarSpins[key] = _spin


func BuildArrayRow(parent: Control, key: String, value: Array) -> void:
	var _row := HBoxContainer.new()
	parent.add_child(_row)
	var _parts := PackedStringArray()
	for _entry in value:
		# 情绪通道数组（emotions）逐项翻译；未知项回退原键 + 未翻译。
		_parts.append(Translated(str(_entry), EMOTION_LABELS))
	var _label := Label.new()
	_label.text = "%s：%s（只读）" % [LabelFor(key), "、".join(_parts)]
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_row.add_child(_label)


func MakeScalarSpin(target: Dictionary, key: String, value: Variant) -> SpinBox:
	var _spin := SpinBox.new()
	_spin.min_value = -1000.0
	_spin.max_value = 1000.0
	var _isInt := value is int
	_spin.step = 1.0 if _isInt else 0.1
	_spin.value = float(value)
	_spin.custom_minimum_size = Vector2(92, 0)
	_spin.value_changed.connect(OnFieldValueChanged.bind(target, key, _isInt))
	return _spin


## 所有字段编辑的唯一写入口：原地改 rules 的对应字典（与模型共享引用）。
func OnFieldValueChanged(newValue: float, target: Dictionary, key: String, isInt: bool) -> void:
	target[key] = int(round(newValue)) if isInt else newValue


# ------------------------------------------------------------------ 小工具

func MakeButton(text: String, handler: Callable) -> Button:
	var _button := Button.new()
	_button.text = text
	_button.pressed.connect(handler)
	return _button


func MakePlainLabel(text: String) -> Label:
	var _label := Label.new()
	_label.text = text
	return _label


func MakeNameLabel(text: String) -> Label:
	var _label := Label.new()
	_label.text = text
	_label.custom_minimum_size = Vector2(120, 0)
	return _label


func MakeDimLabel(text: String) -> Label:
	var _label := Label.new()
	_label.text = text
	_label.modulate = Color(1.0, 1.0, 1.0, 0.65)
	_label.custom_minimum_size = Vector2(52, 0)
	return _label


func SetStatus(text: String) -> void:
	if status != null:
		status.text = text


func LabelFor(key: String) -> String:
	return Translated(key, KEY_LABELS)


## 中文显示名统一入口：表里命中返回中文；未收录键回退原键并括注「未翻译」（显示层专用，
## 模拟/存盘仍用英文键）。
func Translated(key: String, table: Dictionary) -> String:
	if table.has(key):
		return str(table[key])
	return key + "（未翻译）"


## depth 1 行名（事件行/性格行）：按段查对应中文表；未知段回退原键 + 未翻译。
func SectionLabel(sectionKey: String, key: String) -> String:
	match sectionKey:
		"events":
			return Translated(key, EVENT_LABELS)
		"personalities":
			return Translated(key, PERSONALITY_LABELS)
	return Translated(key, {})


func DictOf(source: Dictionary, key: String) -> Dictionary:
	var _value: Variant = source.get(key, {})
	return _value if _value is Dictionary else {}


## 选中项的原始英文键（下拉显示中文，元数据存英文键，模拟/存盘一律用英文键）。
func SelectedKey(picker: OptionButton) -> String:
	if picker == null or picker.selected < 0 or picker.item_count == 0:
		return ""
	return str(picker.get_item_metadata(picker.selected))


func PickSelection(picker: OptionButton, prior: String, fallback: String) -> void:
	for _candidate in [prior, fallback]:
		if _candidate.is_empty():
			continue
		for _i in range(picker.item_count):
			if str(picker.get_item_metadata(_i)) == _candidate:
				picker.select(_i)
				return
	if picker.item_count > 0:
		picker.select(0)


func ChannelColors() -> Dictionary:
	var _out := {}
	for _i in range(channelNames.size()):
		_out[channelNames[_i]] = CHANNEL_COLORS[_i % CHANNEL_COLORS.size()]
	return _out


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
		"loaded": not rules.is_empty(),
		"channels": channelNames.duplicate(),
		"scalarCount": scalarSpins.size(),
		"thresholdCount": thresholdSpins.size(),
		"eventCount": eventRows.size(),
		"eventFieldCount": CountNested(eventSpins),
		"personalityCount": personalityRows.size(),
		"personalityFieldCount": CountNested(personalitySpins),
		"personality": personality,
		"currentEmotion": model.Current(ACTOR_KEY) if model != null else "",
	}


func DebugValues() -> Dictionary:
	if model == null:
		return {}
	var _board: Dictionary = model.Values(ACTOR_KEY)
	return _board.duplicate()


func DebugInject(eventId: String) -> bool:
	if model == null:
		return false
	if not DictOf(rules, "events").has(eventId):
		return false
	ApplyEvent(eventId)
	return true


func DebugTick(deltaSeconds: float) -> void:
	TickSimulation(deltaSeconds)


func DebugReset() -> void:
	if model != null:
		model.Clear()
	history.clear()
	UpdateCurrentLabel()
	if curve != null:
		curve.queue_redraw()


func DebugSetPersonality(personalityKey: String) -> bool:
	if personalityPicker == null:
		return false
	for _i in range(personalityPicker.item_count):
		# 英文键（元数据）或中文显示名都能选中；落进 personality 的仍是英文键。
		if str(personalityPicker.get_item_metadata(_i)) == personalityKey \
				or personalityPicker.get_item_text(_i) == personalityKey:
			personalityPicker.select(_i)
			personality = str(personalityPicker.get_item_metadata(_i))
			return true
	return false


func DebugSetThreshold(emotion: String, value: float) -> bool:
	return SetSpinValue(thresholdSpins.get(emotion, null), value)


func DebugSetDecay(value: float) -> bool:
	return SetSpinValue(scalarSpins.get("decayPerMinute", null), value)


func DebugSetEventImpulse(eventId: String, emotion: String, value: float) -> bool:
	var _raw: Variant = eventSpins.get(eventId, null)
	if not (_raw is Dictionary):
		return false
	return SetSpinValue((_raw as Dictionary).get(emotion, null), value)


## 经真实 SpinBox 改值：程序赋值同样触发 value_changed，走面板的正式编辑链路。
func SetSpinValue(spin: Variant, value: float) -> bool:
	if not (spin is SpinBox):
		return false
	(spin as SpinBox).value = value
	return true


# ------------------------------------------------------------------ 曲线自绘控件

class CurveView extends Control:

	## 通道名（emotions 数组顺序）。
	var channels: Array = []
	## 通道名 -> 颜色。
	var colors: Dictionary = {}
	## 通道名 -> 历史值数组（与面板共享引用）。
	var history: Dictionary = {}
	## 通道名 -> 阈值（与 rules.thresholds 共享引用，改字段立刻反映）。
	var thresholds: Dictionary = {}

	func _draw() -> void:
		var _area := size
		if _area.x <= 20.0 or _area.y <= 20.0:
			return
		draw_rect(Rect2(Vector2.ZERO, _area), Color(0.10, 0.11, 0.13))
		var _topValue := 100.0
		for _key in thresholds.keys():
			_topValue = maxf(_topValue, float(thresholds[_key]) + 10.0)
		var _plot := Rect2(Vector2(34.0, 8.0),
			Vector2(maxf(_area.x - 44.0, 10.0), maxf(_area.y - 16.0, 10.0)))
		var _font := ThemeDB.fallback_font
		# 横向网格 + 刻度
		for _gridValue in [0, 25, 50, 75, 100]:
			if float(_gridValue) > _topValue:
				continue
			var _y := ValueY(float(_gridValue), _plot, _topValue)
			var _lineColor := Color(1.0, 1.0, 1.0, 0.22) if _gridValue == 0 else Color(1.0, 1.0, 1.0, 0.10)
			draw_line(Vector2(_plot.position.x, _y), Vector2(_plot.end.x, _y), _lineColor, 1.0)
			if _font != null:
				draw_string(_font, Vector2(2.0, _y + 4.0), str(_gridValue),
					HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1.0, 1.0, 1.0, 0.45))
		# 阈值虚线（颜色跟通道）
		for _channel in channels:
			if not thresholds.has(_channel):
				continue
			var _channelColor: Color = colors.get(_channel, Color.WHITE)
			var _threshold := float(thresholds[_channel])
			var _y := ValueY(_threshold, _plot, _topValue)
			draw_dashed_line(Vector2(_plot.position.x, _y), Vector2(_plot.end.x, _y),
				Color(_channelColor, 0.6), 1.0, 4.0)
			if _font != null:
				draw_string(_font, Vector2(_plot.end.x - 64.0, _y - 4.0), "阈 %.0f" % _threshold,
					HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(_channelColor, 0.85))
		# 各通道折线
		for _channel in channels:
			var _series: Array = history.get(_channel, [])
			if _series.size() < 2:
				continue
			var _count := _series.size()
			var _points := PackedVector2Array()
			_points.resize(_count)
			for _i in range(_count):
				var _x := _plot.position.x + _plot.size.x * float(_i) / float(_count - 1)
				_points[_i] = Vector2(_x, ValueY(float(_series[_i]), _plot, _topValue))
			draw_polyline(_points, colors.get(_channel, Color.WHITE), 1.5, true)

	func ValueY(value: float, plot: Rect2, topValue: float) -> float:
		var _ratio := clampf(value / topValue, 0.0, 1.0)
		return plot.end.y - _ratio * plot.size.y
