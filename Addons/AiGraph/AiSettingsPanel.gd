@tool
extends VBoxContainer

## AI 运行参数面板, 读取和编辑 aiSettings.json (LOD 分级 / 感知半径 / 情绪调制).
## 数据字段全部按 JSON 键自动生成 (遍历键, 不写死字段名以外的结构)
##   布尔键对应 CheckBox; 数字键对应 SpinBox (整数字段 step 为 1, 写回不漂型);
##   嵌套字典先出分组标题再递归; 数组只读一行; 未知新键自动多出一行, 无需改面板.
## 加载沿用情绪调参面板验证过的变量文本解析优先 (整数落 int, 小数落 float, 保存写回不漂型),
## 解不动再退 JSON 解析; 保存用 JSON.stringify, 首次保存先做备份快照.
## 只在编辑器内工作, 游戏运行时不会加载这里; 世界侧唯一加载点仍是 WorldNpcView.AISettings
## (换图不重读, 改完参数要重进世界才吃到, 状态栏里提示).

const DEFAULT_DATA_PATH := "res://Assets/Config/data/aiSettings.json"
## 保存写回前的备份后缀 (首次保存做快照, 之后不覆盖, 保住最初原样).
const BACKUP_SUFFIX := ".bakAiSettings_2026-11-14"

## 已知键的中文显示表 (用户定案 2026.11.15, 面板显示文字全中文). 没写进这里的键
## 回退原键并括注 "未翻译". JSON 英文键是数据契约, 存盘/世界侧/探针一律用英文键,
## 中文只做显示层.
const KEY_LABELS := {
	"enabled": "总开关",
	"nearDecisionInterval": "视野内决策间隔（秒）",
	"farDecisionInterval": "视野外决策间隔（秒）",
	"viewHysteresisCells": "视野滞回边距（格）",
	"perceiveRadiusCells": "感知半径（格）",
	"worldActiveWindowBlocks": "活跃窗口块半径（块，每块 32 格）",
	# 怪物和 NPC 行为参数, 包含思考预算, 寻路节点, 走路速度, 社交扫描和对话相关开关.
	"monsterThinkBudgetMs": "怪物思考预算（毫秒/帧）",
	"monsterPathNodeBudget": "怪物寻路节点预算",
	"npcWalkSpeedScale": "人物走路速度倍率（相对主角）",
	"npcSocialScanRadius": "人物社交扫描半径（格）",
	"npcPauseOnDialogue": "对话时暂停人物 AI",
	"npcDialogueResumeBuffer": "对话结束恢复缓冲（秒）",
	"npcDialogueEventTtl": "NPC对话事件有效期（秒）",
	"npcDefaultAi": "人物默认 AI 图",
	"monsterAiDefault": "怪物兜底日常 AI 图",
	"battleAiDefault": "战斗兜底 AI 图",
	# 情绪调制段, 控制愤怒和恐惧下的移速与闲逛半径加成.
	"modulation": "情绪调制",
	"angerSpeedBonus": "愤怒移速加成",
	"fearSpeedBonus": "恐惧移速加成",
	"angerWanderRadiusBonus": "愤怒闲逛半径加成",
	# 扩展库开关段, 按库名逐项开关.
	"libraries": "扩展库开关",
	"place": "地点库",
	"relation": "关系库",
	"knowledge": "知识库",
}

## 数据文件路径, 探针/调试可指向临时副本, 默认真实 aiSettings.json.
var dataPath := DEFAULT_DATA_PATH

## 数据字典, 字段控件直接原地改这份 (保存时整体写回).
var data: Dictionary = {}

## 面板状态提示标签, 显示加载, 保存结果和错误信息.
var status: Label = null
## 容纳全部自动生成字段的竖向容器.
var fieldsBox: VBoxContainer = null
## 字段控件按桶登记, 探针经它们走 "真实 CheckBox/SpinBox 编辑链路" 改值.
var boolChecks: Dictionary = {}
## 顶层标量输入框登记表, 键为字段名, 值为对应 SpinBox.
var scalarSpins: Dictionary = {}
## 顶层文本输入框登记表, 键为字段名, 值为对应 LineEdit.
var textEdits: Dictionary = {}
## 嵌套字典段, 段键映射到 {子键对应控件 SpinBox 或 CheckBox}.
var nestedSpins: Dictionary = {}


## 面板进入场景树时搭建界面并默认加载一次数据配置.
func _ready() -> void:
	custom_minimum_size = Vector2(430, 200)
	BuildUi()
	DebugLoad()


# ------------------------------------------------------------------ UI

func BuildUi() -> void:
	# 顶部标题标签, 显示面板名和配置文件版本.
	var _head := Label.new()
	# 标题带版本标记, 还显示旧标题就说明停靠面板还在跑旧脚本, 需要重载一次.
	_head.text = "AI 运行参数（aiSettings.json v1）"
	_head.add_theme_font_size_override("font_size", 16)
	add_child(_head)

	# 顶部工具条, 放加载和保存按钮, 下面紧跟状态提示标签.
	var _toolbar := HFlowContainer.new()
	_toolbar.add_theme_constant_override("h_separation", 6)
	_toolbar.add_theme_constant_override("v_separation", 4)
	add_child(_toolbar)
	_toolbar.add_child(MakeButton("加载", OnReload))
	_toolbar.add_child(MakeButton("保存", OnSave))
	# 状态标签显示当前加载或保存的结果.
	status = Label.new()
	status.text = "未加载"
	status.custom_minimum_size = Vector2(0, 22)
	add_child(status)

	# ---- 数据字段区 (可滚动, 字段按 JSON 键自动生成)
	var _scroll := ScrollContainer.new()
	_scroll.custom_minimum_size = Vector2(0, 160)
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	fieldsBox = VBoxContainer.new()
	fieldsBox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fieldsBox.add_theme_constant_override("separation", 4)
	_scroll.add_child(fieldsBox)

	# 底部提示标签, 说明参数修改后需要重进世界才生效.
	var _hint := Label.new()
	_hint.text = "改完要重进世界才吃到（WorldView 进图时读一次，会话内不重读）"
	_hint.modulate = Color(1.0, 1.0, 1.0, 0.6)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_hint)


## 加载按钮回调, 重新读取数据文件并重建字段.
func OnReload() -> void:
	DebugLoad()


## 保存按钮回调, 把当前数据写回文件并先做首次备份.
func OnSave() -> void:
	DebugSave()


# ------------------------------------------------------------------ 数据加载 / 保存

func DebugLoad() -> bool:
	# 规范化数据路径, 统一成正斜杠形式.
	var _path := NormalizePath(dataPath)
	if not FileAccess.file_exists(_path):
		SetStatus("找不到数据文件：" + _path)
		return false
	# 读取配置文件全文, 后续交给变量文本解析.
	var _text := FileAccess.get_file_as_string(_path)
	# 与情绪调参面板同一条经验, JSON 解析会把所有数字读成 float, 保存时整数字段
	# 会漂成 1.0 的写法. 变量文本解析借 Godot 解析同一份数据, 整数落 int, 小数落
	# float, 保存写回不漂型. JSON 数据是变量文本的子集, 解不动再退 JSON 解析.
	var _typed: Variant = str_to_var(_text)
	if _typed is Dictionary:
		LoadData(_typed as Dictionary)
		return true
	# 变量文本解析失败时回退到 JSON 解析, 结果不是字典就提示错误.
	var _parsed: Variant = JSON.parse_string(_text)
	if not (_parsed is Dictionary):
		SetStatus("JSON 解析失败（不是字典）：" + _path)
		return false
	LoadData(_parsed as Dictionary)
	return true


## 手动塞数据, 不经过磁盘, 探针/调试用.
func DebugLoadDict(data: Dictionary) -> bool:
	LoadData(data)
	return true


## 把内存里的数据写回 JSON 文件, 首次保存前先留一份备份快照.
func DebugSave() -> bool:
	if data.is_empty():
		SetStatus("没有可保存的数据，先点「加载」")
		return false
	# 规范化目标文件路径, 准备备份和写入.
	var _path := NormalizePath(dataPath)
	# 备份文件路径由目标路径加固定备份后缀组成.
	var _backupPath := _path + BACKUP_SUFFIX
	# 首次保存做快照; 之后不覆盖备份, 保住最初原样.
	if not FileAccess.file_exists(_backupPath):
		# 备份不存在时先打开备份文件写入首次快照.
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
	_file.store_string(JSON.stringify(data, "  ", false) + "\n")
	_file.close()
	SetStatus("已保存 %s（备份 %s）·重进世界生效" % [_path, BACKUP_SUFFIX])
	return true


## 接收一份数据字典, 复制后重建字段并更新状态栏.
func LoadData(source: Dictionary) -> void:
	data = source.duplicate(true)
	RebuildFields()
	SetStatus(LoadStatusText())


## 生成当前加载状态文字, 汇总布尔, 标量和嵌套字段数量.
func LoadStatusText() -> String:
	# 统计布尔, 顶层标量和嵌套字典里的字段总数.
	var _fieldCount := boolChecks.size() + scalarSpins.size() + CountNested(nestedSpins)
	return "已加载 %s（%d 布尔 / %d 标量 / %d 组嵌套 / 共 %d 个字段）" % [
		dataPath, boolChecks.size(), scalarSpins.size(),
		nestedSpins.size(), _fieldCount,
	]


# ------------------------------------------------------------------ 字段生成 (按 JSON 键自动生成)

func RebuildFields() -> void:
	ClearChildren(fieldsBox)
	boolChecks.clear()
	scalarSpins.clear()
	textEdits.clear()
	nestedSpins.clear()
	if data.is_empty():
		# 数据为空时在字段区显示提示标签.
		var _hint := Label.new()
		_hint.text = "未加载数据：点「加载」读取 aiSettings.json"
		fieldsBox.add_child(_hint)
		return
	# 逐项遍历顶层键, 为每个字段生成对应编辑行.
	for _key in data.keys():
		BuildValueRow(fieldsBox, str(_key), data[_key], data, str(_key), 0)


## 通用一行, 布尔对应 CheckBox; 数字对应 SpinBox; 文本对应 LineEdit; 字典对应分组标题加递归; 数组只读.
func BuildValueRow(parent: Control, key: String, value: Variant,
		target: Dictionary, sectionKey: String, depth: int) -> void:
	if value is bool:
		# 布尔字段行, 左边中文名, 右边复选框.
		var _row := HBoxContainer.new()
		parent.add_child(_row)
		_row.add_child(MakeNameLabel(LabelFor(key)))
		# 复选框切换时把新值写回数据字典.
		var _check := CheckBox.new()
		_check.button_pressed = bool(value)
		_check.toggled.connect(OnBoolToggled.bind(target, key))
		_row.add_child(_check)
		if depth == 0:
			boolChecks[key] = _check
		else:
			# 嵌套段里的布尔同样登记, 状态栏汇总才和 JSON 字段数一致.
			if not nestedSpins.has(sectionKey):
				nestedSpins[sectionKey] = {}
			(nestedSpins[sectionKey] as Dictionary)[key] = _check
		return
	if value is int or value is float:
		# 数值字段行, 左边中文名, 右边数值输入框.
		var _row := HBoxContainer.new()
		parent.add_child(_row)
		_row.add_child(MakeNameLabel(LabelFor(key)))
		# 按当前数值类型生成整数或小数步进的输入框.
		var _spin := MakeScalarSpin(target, key, value)
		_row.add_child(_spin)
		# 顶层标量按字段名登记, 嵌套段字段按段键和子键分别登记.
		if depth == 0:
			scalarSpins[key] = _spin
		elif sectionKey != key:
			if not nestedSpins.has(sectionKey):
				nestedSpins[sectionKey] = {}
			(nestedSpins[sectionKey] as Dictionary)[key] = _spin
		return
	if value is Dictionary:
		# 字典字段先显示分组标题, 再递归展开子字段.
		var _header := Label.new()
		_header.text = LabelFor(key)
		_header.add_theme_font_size_override("font_size", 14)
		parent.add_child(_header)
		# 递归处理字典里的每个子键, 层级加一.
		for _childKey in (value as Dictionary).keys():
			BuildValueRow(parent, str(_childKey), (value as Dictionary)[_childKey],
				value, str(key), depth + 1)
		return
	if value is String:
		# 文本字段行, 左边中文名, 右边文本输入框 (如默认 AI 图名).
		var _row := HBoxContainer.new()
		parent.add_child(_row)
		_row.add_child(MakeNameLabel(LabelFor(key)))
		var _edit := LineEdit.new()
		_edit.text = str(value)
		_edit.custom_minimum_size = Vector2(180, 0)
		_edit.text_changed.connect(func(newText: String) -> void: target[key] = newText)
		_row.add_child(_edit)
		if depth == 0:
			textEdits[key] = _edit
		return
	# 数组等非调参值, 只读展示, 不生成编辑控件.
	var _row := HBoxContainer.new()
	parent.add_child(_row)
	# 只读值标签, 显示未支持编辑的数组字段.
	var _label := Label.new()
	_label.text = "%s：%s（只读）" % [LabelFor(key), str(value)]
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_row.add_child(_label)


## 按数据值的类型创建数值输入框, 整数步进为 1, 小数步进为 0.05.
func MakeScalarSpin(target: Dictionary, key: String, value: Variant) -> SpinBox:
	# 新建数值输入框并设置可调范围.
	var _spin := SpinBox.new()
	_spin.min_value = -1000.0
	_spin.max_value = 1000.0
	# 整数类型步进设为 1, 小数类型用更细步进, 写回时保持原类型.
	var _isInt := value is int
	_spin.step = 1.0 if _isInt else 0.05
	_spin.value = float(value)
	_spin.custom_minimum_size = Vector2(92, 0)
	_spin.value_changed.connect(OnFieldValueChanged.bind(target, key, _isInt))
	return _spin


## 所有字段编辑的唯一写入口, 原地改 data 的对应字典.
func OnFieldValueChanged(newValue: float, target: Dictionary, key: String, isInt: bool) -> void:
	target[key] = int(round(newValue)) if isInt else newValue


## 复选框切换回调, 把布尔值原地写回目标字典.
func OnBoolToggled(pressed: bool, target: Dictionary, key: String) -> void:
	target[key] = pressed


# ------------------------------------------------------------------ 小工具

func MakeButton(text: String, handler: Callable) -> Button:
	# 新建按钮并绑定点击回调.
	var _button := Button.new()
	_button.text = text
	_button.pressed.connect(handler)
	return _button


## 创建固定宽度的字段名标签, 让左侧中文名对齐.
func MakeNameLabel(text: String) -> Label:
	# 新建标签并设置固定最小宽度.
	var _label := Label.new()
	_label.text = text
	_label.custom_minimum_size = Vector2(150, 0)
	return _label


## 更新状态栏文字, 状态标签存在时才写入.
func SetStatus(text: String) -> void:
	if status != null:
		status.text = text


## 中文显示名, 表里命中返回中文; 未收录键回退原键并括注 "未翻译" (显示层专用,
## 存盘仍用英文键).
func LabelFor(key: String) -> String:
	if KEY_LABELS.has(key):
		return str(KEY_LABELS[key])
	return key + "（未翻译）"


## 统计嵌套字典段里的子字段总数, 用于状态栏汇总.
func CountNested(source: Dictionary) -> int:
	# 累加嵌套段里的键数量.
	var _total := 0
	# 遍历嵌套字典段的每个段键.
	for _key in source.keys():
		# 取出段内字典, 只有字典值才计入字段总数.
		var _inner: Variant = source[_key]
		if _inner is Dictionary:
			_total += (_inner as Dictionary).size()
	return _total


## 移除节点下的全部子节点并排队释放.
func ClearChildren(node: Node) -> void:
	# 逐个遍历子节点, 先断开父子关系再释放.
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
		"loaded": not data.is_empty(),
		"boolCount": boolChecks.size(),
		# 汇总各桶登记数量, 供探针核对当前面板加载状态.
		"scalarCount": scalarSpins.size(),
		"sectionCount": nestedSpins.size(),
		"nestedFieldCount": CountNested(nestedSpins),
		"fieldTotal": boolChecks.size() + scalarSpins.size() + CountNested(nestedSpins),
	}


## 返回当前数据的深拷贝, 供探针读取面板里的最新数值.
func DebugValues() -> Dictionary:
	return data.duplicate(true)


## 经真实 CheckBox 改布尔, 程序赋值同样触发 toggled, 走面板的正式编辑链路.
func DebugSetBool(key: String, value: bool) -> bool:
	if not (boolChecks.get(key, null) is CheckBox):
		return false
	(boolChecks[key] as CheckBox).button_pressed = value
	return true


## 经真实 SpinBox 改顶层标量, 程序赋值同样触发 value changed, 走面板的正式编辑链路.
func DebugSetScalar(key: String, value: float) -> bool:
	return SetSpinValue(scalarSpins.get(key, null), value)


## 经真实 LineEdit 改顶层文本 (如 npcDefaultAi / monsterAiDefault).
func DebugSetText(key: String, value: String) -> bool:
	if not (textEdits.get(key, null) is LineEdit):
		return false
	var _edit: LineEdit = textEdits[key] as LineEdit
	if _edit.text == value:
		return true
	_edit.text = value
	_edit.text_changed.emit(value)
	return true


## 经真实 SpinBox 改嵌套字段 (modulation 段这类).
func DebugSetNested(section: String, key: String, value: float) -> bool:
	# 取目标嵌套段的输入框表, 不是字典就返回失败.
	var _raw: Variant = nestedSpins.get(section, null)
	if not (_raw is Dictionary):
		return false
	return SetSpinValue((_raw as Dictionary).get(key, null), value)


## 通过真实输入框控件写入数值, 触发面板的正式编辑链路.
func SetSpinValue(spin: Variant, value: float) -> bool:
	if not (spin is SpinBox):
		return false
	(spin as SpinBox).value = value
	return true
