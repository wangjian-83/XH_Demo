@tool
extends VBoxContainer

## 情绪调参面板, 读取/编辑 emotions.json, 内置 "事件回放" 模拟曲线 (不依赖游戏运行时).
## 数据字段全部按 JSON 键自动生成 (遍历键, 不写死情绪名/性格名/事件名).
## 模拟直接驱动纯计算层 EmotionModel.gd, 选事件和性格后注入, 再 tick 衰减,
## 显示各通道折线, 阈值虚线和当前情绪名; 调阈值/冲量/衰减立刻能看到曲线变化.
## 只在编辑器内工作, 游戏运行时不会加载这里.

const EMOTION_MODEL := preload("res://Assets/Scripts/AI/EmotionModel.gd")
## 情绪规则 JSON 默认路径, 探针可改 dataPath 指向临时副本.
const DEFAULT_DATA_PATH := "res://Assets/Config/data/emotions.json"
## 保存写回前的备份后缀 (首次保存做快照, 之后不覆盖, 保住最初原样).
const BACKUP_SUFFIX := ".bakEmotionPanel_2026-11-14"
## 模拟用 actor key, 面板只有一块情绪板.
const ACTOR_KEY := "panelProbe"
## 曲线最多保留的点数, 超出从头丢弃.
const HISTORY_CAP := 400
## 通道颜色按 emotions 数组顺序循环取用 (数据驱动, 颜色只做区分).
const CHANNEL_COLORS: Array[Color] = [
	Color(0.92, 0.38, 0.34), Color(0.36, 0.62, 0.95), Color(0.42, 0.80, 0.45),
	Color(0.95, 0.78, 0.32), Color(0.78, 0.50, 0.92), Color(0.36, 0.82, 0.80),
	Color(0.94, 0.55, 0.72), Color(0.70, 0.70, 0.72),
]
## 中文显示表 (用户定案 2026.11.15, 面板显示文字全中文). JSON 英文键是数据契约,
## 存盘/模拟/探针一律用英文键, 中文只做显示层; 没收录进表的键回退原键并括注 "未翻译".
const KEY_LABELS := {
	"emotions": "情绪通道",
	"decayPerMinute": "每分钟衰减",
	"thresholds": "情绪阈值",
	"events": "情绪事件",
	"personalities": "性格系数",
	"reunionDays": "重逢判定天数",
}
## 性格中文表 (性格下拉显示名 / 行名 / 状态提示共用; 与数据编辑器人物表性格枚举译文一致).
const PERSONALITY_LABELS := {
	"default": "默认",
	"grumpy": "暴躁",
	"kind": "和善",
	"rogue": "泼皮",
	"shrewd": "精明",
}
## 参数表路径: 情绪名与情绪事件的显示中文统一从参数表取 (与数据编辑器 / 行为图面板同源).
const PARAM_SCHEMA_PATH := "res://Addons/AiGraph/paramSchema.json"
## 参数表显示名缓存: {emotion: {英文键: 中文}, event: {英文键: 中文}}.
static var schemaLabelCache: Dictionary = {}


## 取参数表里的情绪 / 事件显示中文 (缺文件时退空表, 由调用方回退原键并标未翻译).
static func SchemaLabels() -> Dictionary:
	if not schemaLabelCache.is_empty():
		return schemaLabelCache
	var _out := {"emotion": {}, "event": {}}
	if FileAccess.file_exists(PARAM_SCHEMA_PATH):
		var _parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PARAM_SCHEMA_PATH))
		if _parsed is Dictionary:
			var _em: Variant = (_parsed as Dictionary).get("emotionNames", null)
			if _em is Dictionary:
				for _k in (_em as Dictionary).keys():
					_out["emotion"][str(_k)] = str((_em as Dictionary)[_k])
			var _ev: Variant = (_parsed as Dictionary).get("emotionEvents", null)
			if _ev is Dictionary:
				for _k in (_ev as Dictionary).keys():
					_out["event"][str(_k)] = str((_ev as Dictionary)[_k])
	# calm 是模型的默认档 (阈值以下), 不在通道表里, 单独补一条显示名.
	if not (_out["emotion"] as Dictionary).has("calm"):
		_out["emotion"]["calm"] = "平静"
	schemaLabelCache = _out
	return schemaLabelCache


## 情绪通道中文表 (参数表 emotionNames + calm 默认档).
static func EmotionLabels() -> Dictionary:
	return SchemaLabels()["emotion"]


## 情绪事件中文表 (参数表 emotionEvents).
static func EventLabels() -> Dictionary:
	return SchemaLabels()["event"]

## 数据文件路径, 探针/调试可指向临时副本, 默认真实 emotions.json.
var dataPath := DEFAULT_DATA_PATH

## 规则字典, 模型与本面板共享同一份引用 (见 AttachModel), 字段编辑原地生效.
var rules: Dictionary = {}
## 模拟用情绪模型实例, 与面板共享规则字典引用.
var model = null
## 当前规则里的情绪通道名列表, 顺序与 emotions 数组一致.
var channelNames: Array = []
## 通道名对应历史值数组 (与 CurveView 共享引用).
var history: Dictionary = {}
## 当前选中的性格英文键, 注入事件时作为系数来源.
var personality := ""

## 面板状态提示标签, 显示加载, 保存和注入结果.
var status: Label = null
## 当前情绪文字标签, 随模拟结果实时刷新.
var currentLabel: Label = null
## 模拟事件下拉框, 显示中文名, 元数据保存英文事件键.
var eventPicker: OptionButton = null
## 性格下拉框, 显示中文名, 元数据保存英文性格键.
var personalityPicker: OptionButton = null
## 模拟倍速输入框, 0 表示暂停, 60 表示现实 1 秒约等于游戏 1 分钟.
var speedSpin: SpinBox = null
## 折线曲线自绘控件, 显示各通道历史值和阈值虚线.
var curve: CurveView = null
## 曲线上方的图例容器, 按通道顺序放色块和中文名.
var legend: HBoxContainer = null
## 可滚动区域里的字段容器, 承载自动生成的参数控件.
var fieldsBox: VBoxContainer = null
## 字段控件按桶登记, 探针经它们走 "真实 SpinBox 编辑链路" 改值.
var scalarSpins: Dictionary = {}
## 情绪阈值输入框登记表, 键为情绪通道英文名.
var thresholdSpins: Dictionary = {}
## 事件行容器登记表, 键为事件英文键, 供探针定位行.
var eventRows: Dictionary = {}
## 事件冲动输入框表, 段键为事件名, 子键为情绪通道名.
var eventSpins: Dictionary = {}
## 性格行容器登记表, 键为性格英文键, 供探针定位行.
var personalityRows: Dictionary = {}
## 性格系数输入框表, 段键为性格名, 子键为情绪通道名.
var personalitySpins: Dictionary = {}


## 面板进入场景树时搭建界面并默认加载一次情绪规则.
func _ready() -> void:
	custom_minimum_size = Vector2(430, 430)
	BuildUi()
	DebugLoad()


## 编辑器内每帧按倍速推进模拟并记录曲线采样点.
func _process(delta: float) -> void:
	# 编辑器内每帧推进模拟, 倍速 0 表示暂停 (探针会关掉 process 手动 tick).
	if speedSpin == null:
		return
	TickSimulation(delta * speedSpin.value)


# ------------------------------------------------------------------ UI

func BuildUi() -> void:
	# 顶部标题标签, 显示面板名和配置文件版本.
	var _head := Label.new()
	# 标题带版本标记, 还显示旧标题就说明停靠面板还在跑旧脚本, 需要重载一次.
	_head.text = "情绪调参（emotions.json · 曲线回放 v1）"
	_head.add_theme_font_size_override("font_size", 16)
	add_child(_head)

	# 顶部工具条, 放加载, 保存和重置模拟按钮.
	var _toolbar := HFlowContainer.new()
	_toolbar.add_theme_constant_override("h_separation", 6)
	_toolbar.add_theme_constant_override("v_separation", 4)
	add_child(_toolbar)
	_toolbar.add_child(MakeButton("加载", OnReload))
	_toolbar.add_child(MakeButton("保存", OnSave))
	_toolbar.add_child(MakeButton("重置模拟", OnResetPressed))
	# 状态标签显示当前加载或保存结果.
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
	# 事件下拉和性格下拉并排, 选好事件后点注入按钮回放情绪变化.
	_simBar.add_child(MakePlainLabel("性格"))
	personalityPicker = OptionButton.new()
	personalityPicker.custom_minimum_size = Vector2(100, 0)
	personalityPicker.item_selected.connect(OnPersonalitySelected)
	_simBar.add_child(personalityPicker)
	_simBar.add_child(MakeButton("注入", OnInjectPressed))
	_simBar.add_child(MakePlainLabel("倍速"))
	# 倍速输入框控制模拟推进速度, 0 为暂停, 60 为现实 1 秒对应游戏 1 分钟.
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

	# ---- 数据字段区 (可滚动, 字段按 JSON 键自动生成)
	var _scroll := ScrollContainer.new()
	_scroll.custom_minimum_size = Vector2(0, 240)
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	fieldsBox = VBoxContainer.new()
	fieldsBox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fieldsBox.add_theme_constant_override("separation", 4)
	_scroll.add_child(fieldsBox)


## 加载按钮回调, 重新读取情绪规则文件并重建界面.
func OnReload() -> void:
	DebugLoad()


## 保存按钮回调, 把当前规则写回文件并先做首次备份.
func OnSave() -> void:
	DebugSave()


## 重置模拟按钮回调, 清空情绪值和曲线但保留规则改动.
func OnResetPressed() -> void:
	DebugReset()
	SetStatus("模拟已重置（规则改动保留）")


## 注入按钮回调, 按当前事件和性格向模型施加一次情绪冲量.
func OnInjectPressed() -> void:
	if model == null:
		SetStatus("数据未加载，先点「加载」")
		return
	if eventPicker == null or eventPicker.selected < 0:
		SetStatus("没有可选事件（events 为空）")
		return
	# 下拉显示中文, 元数据存英文键; 注入/存盘/模拟一律用英文键 (数据契约).
	var _eventId := str(eventPicker.get_item_metadata(eventPicker.selected))
	ApplyEvent(_eventId)
	SetStatus("已注入事件 %s（性格 %s）" % [
		Translated(_eventId, EventLabels()), Translated(personality, PERSONALITY_LABELS)])


## 性格下拉选择回调, 把选中的英文性格键记录到当前状态.
func OnPersonalitySelected(index: int) -> void:
	if personalityPicker != null:
		personality = str(personalityPicker.get_item_metadata(index))


# ------------------------------------------------------------------ 数据加载 / 保存

func DebugLoad() -> bool:
	# 规范化数据文件路径, 统一成正斜杠形式.
	var _path := NormalizePath(dataPath)
	if not FileAccess.file_exists(_path):
		SetStatus("找不到数据文件：" + _path)
		return false
	# 读取规则文件全文, 后续交给变量文本解析.
	var _text := FileAccess.get_file_as_string(_path)
	# JSON 解析会把所有数字读成 float (4.5 实测), 保存时整数字段 (阈值/冲量/
	# 重逢天数这类字段) 会漂成 60.0 的写法, 把整份文件的数字格式全改了. 变量文本解析用 Godot
	# 解析同一份数据, 整数落成 int, 小数落成 float, 保存写回不漂型.
	# JSON 数据是变量文本的子集 (数字/字符串/布尔/null/数组/字典), 能解就用它;
	# 解不动 (比如带 Unicode 转义) 再退回 JSON 解析.
	var _typed: Variant = str_to_var(_text)
	if _typed is Dictionary:
		LoadRules(_typed as Dictionary)
		return true
	# 变量文本解析失败时回退到 JSON 解析, 结果不是字典就提示错误.
	var _parsed: Variant = JSON.parse_string(_text)
	if not (_parsed is Dictionary):
		SetStatus("JSON 解析失败（不是字典）：" + _path)
		return false
	LoadRules(_parsed as Dictionary)
	return true


## 手动塞数据, 不经过磁盘, 探针/调试用.
func DebugLoadDict(rulesData: Dictionary) -> bool:
	LoadRules(rulesData)
	return true


## 把内存规则写回 JSON 文件, 首次保存前先留一份备份快照.
func DebugSave() -> bool:
	if rules.is_empty():
		SetStatus("没有可保存的数据，先点「加载」")
		return false
	# 规范化目标文件路径, 准备备份和写入.
	var _path := NormalizePath(dataPath)
	# 备份路径由目标路径加固定备份后缀组成.
	var _backupPath := _path + BACKUP_SUFFIX
	# 首次保存做快照; 之后不覆盖备份, 保住最初原样.
	if not FileAccess.file_exists(_backupPath):
		# 备份文件不存在时打开备份文件写入首次快照.
		var _backup := FileAccess.open(_backupPath, FileAccess.WRITE)
		if _backup == null:
			SetStatus("备份写入失败：%s（错误码 %d）" % [_backupPath, FileAccess.get_open_error()])
			return false
		_backup.store_string(FileAccess.get_file_as_string(_path))
		_backup.close()
	# 打开目标文件准备整体写回格式化后的 JSON 文本.
	var _file := FileAccess.open(_path, FileAccess.WRITE)
	if _file == null:
		SetStatus("无法写入文件：%s（错误码 %d）" % [_path, FileAccess.get_open_error()])
		return false
	_file.store_string(JSON.stringify(rules, "  ", false) + "\n")
	_file.close()
	SetStatus("已保存 %s（备份 %s）" % [_path, BACKUP_SUFFIX])
	return true


## 复制一份规则数据并重建模拟模型, 下拉, 图例和字段区.
func LoadRules(rulesData: Dictionary) -> void:
	rules = rulesData.duplicate(true)
	channelNames.clear()
	# 取规则里的情绪通道数组, 只在是数组时继续读取.
	var _emotions: Variant = rules.get("emotions", [])
	if _emotions is Array:
		# 逐个收集通道英文名, 保持与数组顺序一致.
		for _entry in _emotions:
			channelNames.append(str(_entry))
	AttachModel()
	RebuildAll()
	SetStatus(LoadStatusText())


## 新建纯计算层模型并按引用挂上规则字典, 清空历史采样.
func AttachModel() -> void:
	# 不走 Setup(), 它会 duplicate 一份规则并清空情绪值, 调参字段的修改就传不进模拟了.
	# 面板是调参前端, 把规则字典按引用塞给纯计算层 (对私有成员的一次性写入, 仅此一处);
	# 之后字段编辑原地改 rules, 模型下一拍 / 下一次注入 / 下一次 Current() 立刻看到新值.
	model = EMOTION_MODEL.new()
	model.ruleTable = rules
	history.clear()


## 生成当前加载状态文字, 汇总通道, 事件, 性格和可调字段数.
func LoadStatusText() -> String:
	# 统计标量, 阈值和嵌套表中的可调字段数量.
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


## 向模型注入一次指定事件, 按当前性格系数施加冲量并记录采样.
func ApplyEvent(eventId: String) -> void:
	model.ApplyEvent(ACTOR_KEY, eventId, model.PersonalityCoeffs(personality))
	RecordSnapshot()


## 记录当前所有通道的情绪值到历史数组, 超出上限从头部丢弃.
func RecordSnapshot() -> void:
	if model == null:
		return
	# 读取面板唯一情绪板的各通道当前值.
	var _board: Dictionary = model.Values(ACTOR_KEY)
	# 逐个通道追加到历史序列, 供曲线控件绘制.
	for _channel in channelNames:
		if not history.has(_channel):
			history[_channel] = []
		# 取当前通道的历史数组, 首次访问时先建立空数组.
		var _series: Array = history[_channel]
		_series.append(float(_board.get(_channel, 0.0)))
		while _series.size() > HISTORY_CAP:
			_series.pop_front()
	UpdateCurrentLabel()
	if curve != null:
		curve.queue_redraw()


## 根据模型当前最高情绪更新顶部文字, 模型为空时显示占位符.
func UpdateCurrentLabel() -> void:
	if currentLabel == null:
		return
	if model == null:
		currentLabel.text = "当前情绪：—"
		return
	currentLabel.text = "当前情绪：" + Translated(model.Current(ACTOR_KEY), EmotionLabels())


## 重建模拟相关的下拉, 图例, 字段区和曲线引用.
func RebuildAll() -> void:
	history.clear()
	FillPickers()
	RebuildLegend()
	BuildFields()
	UpdateCurrentLabel()
	# 曲线控件就绪时同步通道名, 颜色, 历史引用和阈值引用.
	if curve == null:
		return
	curve.channels = channelNames.duplicate()
	curve.colors = ChannelColors()
	curve.history = history
	# 取规则里的阈值字典, 不是字典时给空字典避免曲线报错.
	var _thresholdsRef: Variant = rules.get("thresholds", {})
	curve.thresholds = _thresholdsRef if _thresholdsRef is Dictionary else {}
	curve.queue_redraw()


## 按随机抽一条的规则重新填充事件和性格下拉框.
func FillPickers() -> void:
	# 下拉显示中文, 元数据存英文键; 选中前后都按英文键对账 (SelectedKey).
	var _priorEvent := SelectedKey(eventPicker)
	# 记录选中前的英文性格键, 重建后尽量保持原选择.
	var _priorPersonality := SelectedKey(personalityPicker)
	eventPicker.clear()
	# 读取事件字典并清空事件下拉, 准备重新填充.
	var _events: Dictionary = DictOf(rules, "events")
	# 逐个事件添加中文显示名, 元数据保存英文事件键.
	for _eventId in _events.keys():
		eventPicker.add_item(Translated(str(_eventId), EventLabels()))
		eventPicker.set_item_metadata(eventPicker.item_count - 1, str(_eventId))
	PickSelection(eventPicker, _priorEvent, "")
	personalityPicker.clear()
	# 读取性格字典并清空性格下拉, 准备重新填充.
	var _personalities: Dictionary = DictOf(rules, "personalities")
	# 逐个性格添加中文显示名, 元数据保存英文性格键.
	for _personality in _personalities.keys():
		personalityPicker.add_item(Translated(str(_personality), PERSONALITY_LABELS))
		personalityPicker.set_item_metadata(personalityPicker.item_count - 1, str(_personality))
	PickSelection(personalityPicker, _priorPersonality, "default")
	personality = SelectedKey(personalityPicker)


## 按当前通道重建图例, 每项一个色块加中文通道名.
func RebuildLegend() -> void:
	ClearChildren(legend)
	# 取当前通道配色表, 顺序与通道名列表一致.
	var _colors := ChannelColors()
	if channelNames.is_empty():
		# 没有通道时显示占位标签并提前返回.
		var _hint := Label.new()
		_hint.text = "（无通道）"
		legend.add_child(_hint)
		return
	# 逐个通道创建色块和名称标签.
	for _channel in channelNames:
		# 色块取该通道对应颜色, 固定为小方块.
		var _swatch := ColorRect.new()
		_swatch.color = _colors[str(_channel)]
		_swatch.custom_minimum_size = Vector2(12, 12)
		legend.add_child(_swatch)
		# 通道名标签走情绪中文表翻译.
		var _label := Label.new()
		_label.text = Translated(str(_channel), EmotionLabels())
		legend.add_child(_label)


# ------------------------------------------------------------------ 字段生成 (按 JSON 键自动生成)

func BuildFields() -> void:
	ClearChildren(fieldsBox)
	scalarSpins.clear()
	thresholdSpins.clear()
	eventRows.clear()
	eventSpins.clear()
	personalityRows.clear()
	personalitySpins.clear()
	if rules.is_empty():
		# 规则为空时显示提示标签, 引导先点加载按钮.
		var _hint := Label.new()
		_hint.text = "未加载数据：点「加载」读取 emotions.json"
		fieldsBox.add_child(_hint)
		return
	# 逐项遍历顶层键, 按值类型决定用字典段, 数组行还是标量行.
	for _key in rules.keys():
		# 取出顶层键对应的值.
		var _value: Variant = rules[_key]
		if _value is Dictionary:
			BuildDictSection(fieldsBox, str(_key), _value, 0, str(_key))
		elif _value is Array:
			BuildArrayRow(fieldsBox, str(_key), _value)
		else:
			BuildScalarRow(fieldsBox, LabelFor(str(_key)), rules, str(_key), true)


## 字典段, 全标量时单行内联 (thresholds 一行, 每个事件/性格一行);
## 还有子字典时, 分组标题后逐项递归 (events / personalities 的外层).
func BuildDictSection(parent: Control, key: String, dict: Dictionary, depth: int, sectionKey: String) -> void:
	# 先假设段内全是标量, 出现字典或数组就改为分组展示.
	var _allScalar := true
	# 检查每个子键的值, 发现嵌套结构时切换成非内联布局.
	for _childKey in dict.keys():
		if dict[_childKey] is Dictionary or dict[_childKey] is Array:
			_allScalar = false
			break
	if _allScalar:
		# 标量段用一行横向排列, 行名加各子键标签和输入框.
		var _row := HBoxContainer.new()
		parent.add_child(_row)
		# 行名, depth 0 走顶层键中文表 (阈值一行); depth 1 是事件行/性格行, 按段查表.
		_row.add_child(MakeNameLabel(LabelFor(key) if depth == 0 else SectionLabel(sectionKey, key)))
		# 逐个标量子键创建标签和数值输入框.
		for _childKey in dict.keys():
			# 子键 (阈值/冲量/系数里的情绪通道) 统一走情绪中文表.
			_row.add_child(MakeDimLabel(Translated(str(_childKey), EmotionLabels())))
			# 生成该子键的数值输入框.
			var _spin := MakeScalarSpin(dict, str(_childKey), dict[_childKey])
			_row.add_child(_spin)
			match sectionKey:
				"thresholds":
					thresholdSpins[str(_childKey)] = _spin
				"events":
					# 事件段的子键按事件名建二级表, 每格存对应情绪冲量输入框.
					if not eventSpins.has(str(key)):
						eventSpins[str(key)] = {}
					(eventSpins[str(key)] as Dictionary)[str(_childKey)] = _spin
				"personalities":
					if not personalitySpins.has(str(key)):
						personalitySpins[str(key)] = {}
					(personalitySpins[str(key)] as Dictionary)[str(_childKey)] = _spin
		# 阈值, 事件, 性格三类字段按段放入各自登记表, depth 1 再记录行容器.
		if depth == 1:
			match sectionKey:
				"events":
					eventRows[key] = _row
				"personalities":
					personalityRows[key] = _row
		return
	# 还有子字典或数组时先显示分组标题, 再逐项展开.
	var _header := Label.new()
	_header.text = LabelFor(key)
	_header.add_theme_font_size_override("font_size", 14)
	parent.add_child(_header)
	# 逐个子键按类型决定递归字典段, 数组行或标量行.
	for _childKey in dict.keys():
		# 取出当前子键的值.
		var _child: Variant = dict[_childKey]
		if _child is Dictionary:
			BuildDictSection(parent, str(_childKey), _child, depth + 1, sectionKey)
		elif _child is Array:
			BuildArrayRow(parent, str(_childKey), _child)
		else:
			BuildScalarRow(parent, Translated(str(_childKey), EmotionLabels()), dict, str(_childKey), false)


## registerScalar, 只有顶层标量 (decayPerMinute / reunionDays 这类) 进 scalarSpins 桶,
## 嵌套字典里的散落标量不入桶, 避免和顶层键撞名.
func BuildScalarRow(parent: Control, title: String, target: Dictionary, key: String, registerScalar: bool) -> void:
	# 标量行用横向容器, 左侧放字段名, 右侧放数值输入框.
	var _row := HBoxContainer.new()
	parent.add_child(_row)
	_row.add_child(MakeNameLabel(title))
	# 生成绑定目标字典的数值输入框并挂到行里.
	var _spin := MakeScalarSpin(target, key, target.get(key, 0.0))
	_row.add_child(_spin)
	if registerScalar:
		scalarSpins[key] = _spin


## 只读数组行, 把数组元素翻译后拼成一行展示.
func BuildArrayRow(parent: Control, key: String, value: Array) -> void:
	# 新建横向行容器并挂到父节点.
	var _row := HBoxContainer.new()
	parent.add_child(_row)
	# 收集翻译后的数组元素文本.
	var _parts := PackedStringArray()
	# 逐个元素翻译成中文显示文本.
	for _entry in value:
		# 情绪通道数组 (emotions) 逐项翻译; 未知项回退原键并标未翻译.
		_parts.append(Translated(str(_entry), EmotionLabels()))
	# 只读标签显示字段名和拼接后的内容.
	var _label := Label.new()
	_label.text = "%s：%s（只读）" % [LabelFor(key), " / ".join(_parts)]
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_row.add_child(_label)


## 按数据值类型创建数值输入框, 整数步进为 1, 小数步进为 0.1.
func MakeScalarSpin(target: Dictionary, key: String, value: Variant) -> SpinBox:
	# 新建数值输入框并设置可调范围.
	var _spin := SpinBox.new()
	_spin.min_value = -1000.0
	_spin.max_value = 1000.0
	# 判断原值是否为整数, 决定写回类型和步进.
	var _isInt := value is int
	_spin.step = 1.0 if _isInt else 0.1
	_spin.value = float(value)
	_spin.custom_minimum_size = Vector2(92, 0)
	_spin.value_changed.connect(OnFieldValueChanged.bind(target, key, _isInt))
	return _spin


## 所有字段编辑的唯一写入口, 原地改 rules 的对应字典 (与模型共享引用).
func OnFieldValueChanged(newValue: float, target: Dictionary, key: String, isInt: bool) -> void:
	target[key] = int(round(newValue)) if isInt else newValue


# ------------------------------------------------------------------ 小工具

func MakeButton(text: String, handler: Callable) -> Button:
	# 新建按钮并绑定点击回调.
	var _button := Button.new()
	_button.text = text
	_button.pressed.connect(handler)
	return _button


## 创建普通文本标签, 不做宽度和对齐限制.
func MakePlainLabel(text: String) -> Label:
	# 新建标签并写入文本.
	var _label := Label.new()
	_label.text = text
	return _label


## 创建字段名标签, 固定宽度让左侧名称对齐.
func MakeNameLabel(text: String) -> Label:
	# 新建标签并设置固定最小宽度.
	var _label := Label.new()
	_label.text = text
	_label.custom_minimum_size = Vector2(120, 0)
	return _label


## 创建情绪通道小标签, 降低透明度并固定宽度.
func MakeDimLabel(text: String) -> Label:
	# 新建标签并设置半透明调制和最小宽度.
	var _label := Label.new()
	_label.text = text
	_label.modulate = Color(1.0, 1.0, 1.0, 0.65)
	_label.custom_minimum_size = Vector2(52, 0)
	return _label


## 更新状态栏文字, 状态标签存在时才写入.
func SetStatus(text: String) -> void:
	if status != null:
		status.text = text


## 把顶层字段键翻成中文显示名, 未收录时回退原键.
func LabelFor(key: String) -> String:
	return Translated(key, KEY_LABELS)


## 中文显示名统一入口, 表里命中返回中文; 未收录键回退原键并括注 "未翻译" (显示层专用,
## 模拟/存盘仍用英文键).
func Translated(key: String, table: Dictionary) -> String:
	if table.has(key):
		return str(table[key])
	return key + "（未翻译）"


## depth 1 行名 (事件行/性格行), 按段查对应中文表; 未知段回退原键并标未翻译.
func SectionLabel(sectionKey: String, key: String) -> String:
	match sectionKey:
		"events":
			return Translated(key, EventLabels())
		"personalities":
			return Translated(key, PERSONALITY_LABELS)
	return Translated(key, {})


## 安全读取字典里的子字典, 类型不符时返回空字典.
func DictOf(source: Dictionary, key: String) -> Dictionary:
	# 取出指定键的值, 不是字典时后续返回空字典.
	var _value: Variant = source.get(key, {})
	return _value if _value is Dictionary else {}


## 选中项的原始英文键 (下拉显示中文, 元数据存英文键, 模拟/存盘一律用英文键).
func SelectedKey(picker: OptionButton) -> String:
	if picker == null or picker.selected < 0 or picker.item_count == 0:
		return ""
	return str(picker.get_item_metadata(picker.selected))


## 在下拉框里优先选中之前记录的英文键, 找不到再选回退键.
func PickSelection(picker: OptionButton, prior: String, fallback: String) -> void:
	# 依次尝试原选择和回退键, 空键直接跳过.
	for _candidate in [prior, fallback]:
		if _candidate.is_empty():
			continue
		# 遍历下拉项, 用元数据里的英文键匹配目标.
		for _i in range(picker.item_count):
			if str(picker.get_item_metadata(_i)) == _candidate:
				picker.select(_i)
				return
	if picker.item_count > 0:
		picker.select(0)


## 按通道顺序循环分配配色, 返回通道名到颜色的映射.
func ChannelColors() -> Dictionary:
	# 新建空字典收集通道配色.
	var _out := {}
	# 按通道下标取颜色并循环使用配色表.
	for _i in range(channelNames.size()):
		_out[channelNames[_i]] = CHANNEL_COLORS[_i % CHANNEL_COLORS.size()]
	return _out


## 统计嵌套字典表里的子字段总数, 用于状态栏和探针汇总.
func CountNested(source: Dictionary) -> int:
	# 累加所有嵌套段里的子键数量.
	var _total := 0
	# 遍历外层段键, 取出段内值.
	for _key in source.keys():
		# 只有段内值是字典时才计入子字段.
		var _inner: Variant = source[_key]
		if _inner is Dictionary:
			_total += (_inner as Dictionary).size()
	return _total


## 移除节点下全部子节点并排队释放.
func ClearChildren(node: Node) -> void:
	# 逐个断开父节点关系并释放子节点.
	for _child in node.get_children():
		node.remove_child(_child)
		_child.queue_free()


## 把路径统一成正斜杠形式, 兼容 Windows 反斜杠路径.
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
		# 汇总各登记表数量并附上当前性格和最高情绪, 供探针核对.
		"eventCount": eventRows.size(),
		"eventFieldCount": CountNested(eventSpins),
		"personalityCount": personalityRows.size(),
		"personalityFieldCount": CountNested(personalitySpins),
		"personality": personality,
		"currentEmotion": model.Current(ACTOR_KEY) if model != null else "",
	}


## 返回面板当前各通道情绪值的拷贝, 模型未加载时返回空字典.
func DebugValues() -> Dictionary:
	if model == null:
		return {}
	# 读取唯一情绪板的当前通道数值.
	var _board: Dictionary = model.Values(ACTOR_KEY)
	return _board.duplicate()


## 测试注入入口, 事件存在时直接触发一次注入.
func DebugInject(eventId: String) -> bool:
	if model == null:
		return false
	if not DictOf(rules, "events").has(eventId):
		return false
	ApplyEvent(eventId)
	return true


## 测试推进入口, 按给定秒数手动推进模拟并记录采样.
func DebugTick(deltaSeconds: float) -> void:
	TickSimulation(deltaSeconds)


## 测试重置入口, 清空模型情绪值和历史曲线.
func DebugReset() -> void:
	if model != null:
		model.Clear()
	history.clear()
	UpdateCurrentLabel()
	if curve != null:
		curve.queue_redraw()


## 测试选择性格入口, 支持英文键或中文显示名匹配下拉项.
func DebugSetPersonality(personalityKey: String) -> bool:
	if personalityPicker == null:
		return false
	# 遍历性格下拉项, 找到匹配项后选中并更新当前性格键.
	for _i in range(personalityPicker.item_count):
		# 英文键 (元数据) 或中文显示名都能选中; 落进 personality 的仍是英文键.
		if str(personalityPicker.get_item_metadata(_i)) == personalityKey \
				or personalityPicker.get_item_text(_i) == personalityKey:
			personalityPicker.select(_i)
			personality = str(personalityPicker.get_item_metadata(_i))
			return true
	return false


## 测试修改阈值入口, 通过真实输入框写入指定情绪阈值.
func DebugSetThreshold(emotion: String, value: float) -> bool:
	return SetSpinValue(thresholdSpins.get(emotion, null), value)


## 测试修改衰减入口, 通过真实输入框写入每分钟衰减值.
func DebugSetDecay(value: float) -> bool:
	return SetSpinValue(scalarSpins.get("decayPerMinute", null), value)


## 测试修改事件冲量入口, 通过真实输入框写入指定事件和情绪的冲量.
func DebugSetEventImpulse(eventId: String, emotion: String, value: float) -> bool:
	# 取指定事件的冲量输入框表, 不是字典就返回失败.
	var _raw: Variant = eventSpins.get(eventId, null)
	if not (_raw is Dictionary):
		return false
	return SetSpinValue((_raw as Dictionary).get(emotion, null), value)


## 经真实 SpinBox 改值, 程序赋值同样触发 value changed, 走面板的正式编辑链路.
func SetSpinValue(spin: Variant, value: float) -> bool:
	if not (spin is SpinBox):
		return false
	(spin as SpinBox).value = value
	return true


# ------------------------------------------------------------------ 曲线自绘控件

class CurveView extends Control:

	## 通道名 (emotions 数组顺序).
	var channels: Array = []
	## 通道名对应颜色.
	var colors: Dictionary = {}
	## 通道名对应历史值数组 (与面板共享引用).
	var history: Dictionary = {}
	## 通道名对应阈值 (与 rules.thresholds 共享引用, 改字段立刻反映).
	var thresholds: Dictionary = {}

	## 自绘曲线区域, 依次画背景, 横向网格刻度, 阈值虚线和各通道折线.
	func _draw() -> void:
		# 取控件当前尺寸, 太小时直接跳过绘制.
		var _area := size
		if _area.x <= 20.0 or _area.y <= 20.0:
			return
		draw_rect(Rect2(Vector2.ZERO, _area), Color(0.10, 0.11, 0.13))
		# 纵轴上限至少 100, 并保证高于所有阈值留出余量.
		var _topValue := 100.0
		# 遍历所有阈值, 把纵轴上限抬到阈值加 10 以上.
		for _key in thresholds.keys():
			_topValue = maxf(_topValue, float(thresholds[_key]) + 10.0)
		# 绘图区左右各留出刻度文字边距, 上下留出内边距.
		var _plot := Rect2(Vector2(34.0, 8.0),
			Vector2(maxf(_area.x - 44.0, 10.0), maxf(_area.y - 16.0, 10.0)))
		# 取默认字体用于绘制刻度数字和阈值文字.
		var _font := ThemeDB.fallback_font
		# 横向网格和刻度
		for _gridValue in [0, 25, 50, 75, 100]:
			if float(_gridValue) > _topValue:
				continue
			# 把网格刻度值换算成绘图区纵坐标.
			var _y := ValueY(float(_gridValue), _plot, _topValue)
			# 零基线更亮一些, 其余横向网格线更淡.
			var _lineColor := Color(1.0, 1.0, 1.0, 0.22) if _gridValue == 0 else Color(1.0, 1.0, 1.0, 0.10)
			draw_line(Vector2(_plot.position.x, _y), Vector2(_plot.end.x, _y), _lineColor, 1.0)
			if _font != null:
				draw_string(_font, Vector2(2.0, _y + 4.0), str(_gridValue),
					HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1.0, 1.0, 1.0, 0.45))
		# 阈值虚线 (颜色跟通道)
		for _channel in channels:
			if not thresholds.has(_channel):
				continue
			# 取该通道的绘图颜色, 没有配色时用白色.
			var _channelColor: Color = colors.get(_channel, Color.WHITE)
			# 取该通道的阈值, 决定虚线高度.
			var _threshold := float(thresholds[_channel])
			# 把阈值换算成绘图区里的纵坐标.
			var _y := ValueY(_threshold, _plot, _topValue)
			draw_dashed_line(Vector2(_plot.position.x, _y), Vector2(_plot.end.x, _y),
				Color(_channelColor, 0.6), 1.0, 4.0)
			if _font != null:
				draw_string(_font, Vector2(_plot.end.x - 64.0, _y - 4.0), "阈 %.0f" % _threshold,
					HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(_channelColor, 0.85))
		# 各通道折线
		for _channel in channels:
			# 取该通道的历史值数组, 点数不足两个时跳过折线.
			var _series: Array = history.get(_channel, [])
			if _series.size() < 2:
				continue
			# 取历史点数, 准备同长度的画布坐标数组.
			var _count := _series.size()
			# 新建折线点集合, 长度与历史点数一致.
			var _points := PackedVector2Array()
			_points.resize(_count)
			# 逐个历史点换算横纵坐标.
			for _i in range(_count):
				# 横坐标按点在序列中的比例均匀分布在绘图区.
				var _x := _plot.position.x + _plot.size.x * float(_i) / float(_count - 1)
				_points[_i] = Vector2(_x, ValueY(float(_series[_i]), _plot, _topValue))
			draw_polyline(_points, colors.get(_channel, Color.WHITE), 1.5, true)

	## 把情绪值按纵轴上限映射到绘图区的纵坐标, 顶部为上限值.
	func ValueY(value: float, plot: Rect2, topValue: float) -> float:
		# 把数值限制在 0 到 1 之间, 避免画出绘图区.
		var _ratio := clampf(value / topValue, 0.0, 1.0)
		return plot.end.y - _ratio * plot.size.y


## 汇总打分可用维度（性格轴 + 情绪通道）：key 为 personality.<轴id> / emotion.<情绪名>，供两个权重编辑器共用 .
static func ScoreDimensions(personalityRules: Dictionary, emotionsRules: Dictionary) -> Array:
	var _out: Array = []
	for _rawAxis in personalityRules.get("axes", []):
		if not (_rawAxis is Dictionary):
			continue
		var _axisId := int((_rawAxis as Dictionary).get("id", 0))
		if _axisId <= 0:
			continue
		_out.append({"key": "personality." + str(_axisId),
			"label": "%s（性格）" % str((_rawAxis as Dictionary).get("name", str(_axisId)))})
	for _rawName in emotionsRules.get("emotions", []):
		var _name := str(_rawName).strip_edges()
		if _name.is_empty():
			continue
		var _cn := str(EmotionLabels().get(_name, _name))
		_out.append({"key": "emotion." + _name, "label": "%s（情绪）" % _cn})
	return _out


## 构建权重数值框行（label + SpinBox），值变化回调 (dimKey: String, valueNow: float) .
static func BuildScoreWeightsRows(parent: Control, dimensions: Array, current: Dictionary,
		onValueChanged: Callable, namePrefix: String = "") -> void:
	for _rawDim in dimensions:
		if not (_rawDim is Dictionary):
			continue
		var _dim: Dictionary = _rawDim
		var _dimKey := str(_dim.get("key", ""))
		if _dimKey.is_empty():
			continue
		var _row := HBoxContainer.new()
		_row.add_theme_constant_override("separation", 6)
		var _label := Label.new()
		_label.text = str(_dim.get("label", _dimKey))
		_label.custom_minimum_size = Vector2(112, 0)
		_label.clip_text = true
		_row.add_child(_label)
		var _spin := SpinBox.new()
		if not namePrefix.is_empty():
			_spin.name = namePrefix + "_" + _dimKey.replace(".", "_")
		_spin.min_value = -5.0
		_spin.max_value = 5.0
		_spin.step = 0.1
		_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_spin.value = float(current.get(_dimKey, 0.0))
		_spin.value_changed.connect(func(valueNow: float) -> void:
			if onValueChanged.is_valid():
				onValueChanged.call(_dimKey, valueNow))
		_row.add_child(_spin)
		parent.add_child(_row)
