@tool
extends VBoxContainer

## 任务目标 / 接取条件 / 任务奖励列表编辑器.
## 类型用下拉, 对象用可搜索下拉(id / tag / 名称), 数量用数字框; 奖励另有爆率. 不要求手写 JSON.

signal Changed(Entries: Array)

# 可搜索目标下拉组件脚本.
const TARGETPICKER = preload("res://Addons/DataEditor/QuestTargetPicker.gd")

# 任务目标模式的栏目名.
const MODE_OBJECTIVES := "objectives"
# 接取条件模式的栏目名.
const MODE_CONDITIONS := "conditions"
# 任务奖励模式的栏目名.
const MODE_REWARDS := "rewards"

# 任务目标类型定义, 支持击杀敌人和收集物品.
const OBJECTIVE_TYPES := [
	{"value": "kill", "label": "击杀敌人", "ref": "enemies"},
	{"value": "collect", "label": "收集物品", "ref": "items"},
]

# 接取条件类型定义, 含等级, 角色, 技能, 心法, 物品及未开放条件.
const CONDITION_TYPES := [
	{"value": "level", "label": "等级要求", "showValue": true, "valueLabel": "等级"},
	{"value": "character", "label": "拥有角色", "ref": "heroes"},
	{"value": "skill", "label": "学会技能", "ref": "skills"},
	{"value": "manual", "label": "修习心法", "ref": "heartMethods"},
	{"value": "item", "label": "持有物品", "ref": "items"},
	# 以下三项是尚未开放的条件, 用文本或数值占位.
	{"value": "combatPower", "label": "战斗力要求（未开放）", "showValue": true, "valueLabel": "战斗力"},
	{"value": "sect", "label": "加入门派（未开放）", "targetMode": "text", "textHint": "门派名"},
	{"value": "reputation", "label": "声望要求（未开放）", "targetMode": "text", "textHint": "势力名", "showValue": true, "valueLabel": "声望"},
]

# 任务奖励类型定义, 含金币, 灵气, 天赋点, 心法点及各类引用表奖励.
const REWARD_TYPES := [
	{"value": "gold", "label": "金币", "showValue": true, "valueLabel": "数量"},
	{"value": "spirit", "label": "灵气", "showValue": true, "valueLabel": "数量"},
	{"value": "talentPoint", "label": "天赋点", "showValue": true, "valueLabel": "数量"},
	{"value": "manualPoint", "label": "心法点", "showValue": true, "valueLabel": "数量"},
	# 以下奖励需要引用物品, 角色, 技能, 天赋或心法表.
	{"value": "item", "label": "物品", "ref": "items", "showValue": true, "valueLabel": "数量"},
	{"value": "character", "label": "角色", "ref": "heroes", "showValue": true, "valueLabel": "数量"},
	{"value": "skill", "label": "技能", "ref": "skills", "showValue": true, "valueLabel": "数量"},
	{"value": "talent", "label": "天赋", "ref": "talents", "showValue": true, "valueLabel": "数量"},
	{"value": "manual", "label": "心法", "ref": "heartMethods", "showValue": true, "valueLabel": "数量"},
]

# 当前编辑模式, 取三个 MODE 常量之一.
var mode := ""
# 当前编辑的记录列表.
var entries: Array = []
## table id 映射到 [{key,label,id,tag,aliases}], 由数据编辑器按当前数据表生成.
var candidates: Dictionary = {}
## (table id, key) 到 void, 目标下拉的"转到"交给数据编辑器切表.
var jump: Callable = Callable()


# 用一行数据和模式初始化编辑器, 载入候选表并重建界面.
func Setup(row: Dictionary, mode: String, candidates: Dictionary, options: Dictionary = {}) -> void:
	self.mode = mode
	self.candidates = candidates
	jump = options.get("jump", Callable()) if options.get("jump") is Callable else Callable()
	# 读取行数据里当前模式对应的原始数组.
	var _raw: Variant = row.get(mode, [])
	entries = []
	if _raw is Array:
		# 只接收字典类型的记录, 逐条深拷贝到内部列表.
		for _item in _raw:
			if _item is Dictionary:
				entries.append((_item as Dictionary).duplicate(true))
	Rebuild()


# 返回当前记录数量.
func EntryCount() -> int:
	return entries.size()


# 返回记录列表的深拷贝.
func Entries() -> Array:
	return entries.duplicate(true)


# 追加一条默认记录, 重建界面并通知面板.
func AddEntry() -> void:
	entries.append(DefaultEntry())
	Rebuild()
	Changed.emit(Entries())


## 测试和外部回填用, 改一条记录的字段, 不重建整行, 输入框保持焦点.
func SetEntryValue(index: int, key: String, value: Variant) -> void:
	if index < 0 or index >= entries.size():
		return
	# 要修改字段的条目数据.
	var _entry: Dictionary = entries[index]
	_entry[key] = value
	Changed.emit(Entries())


# 修改指定记录的类型, 套用该类型默认字段后重建界面.
func SetEntryType(index: int, newType: String) -> void:
	if index < 0 or index >= entries.size():
		return
	# 要修改类型的条目数据.
	var _entry: Dictionary = entries[index]
	if str(_entry.get("type", "")) == newType:
		return
	_entry["type"] = newType
	ApplyTypeDefaults(_entry, TypeDef(newType, _entry))
	Rebuild()
	Changed.emit(Entries())


# 删除指定下标的记录并重建界面.
func RemoveEntry(index: int) -> void:
	if index < 0 or index >= entries.size():
		return
	entries.remove_at(index)
	Rebuild()
	Changed.emit(Entries())


# 返回当前模式新建记录时的默认字段值.
func DefaultEntry() -> Dictionary:
	match mode:
		MODE_OBJECTIVES:
			# 任务目标默认取第一种定义.
			var _def: Dictionary = OBJECTIVE_TYPES[0]
			return {"type": str(_def["value"]), "target": FirstKey(str(_def["ref"])), "count": 1}
		MODE_CONDITIONS:
			return {"type": "level", "value": 1}
		MODE_REWARDS:
			return {"type": "gold", "value": 100, "chance": 1.0}
	return {}


# 重建整个编辑器界面, 包括提示, 空状态, 各记录行和添加按钮.
func Rebuild() -> void:
	# 清空并释放旧的所有子控件.
	for _child in get_children():
		remove_child(_child)
		_child.queue_free()
	# 顶部输入提示标签, 自动换行并使用小号灰字.
	var _inputHint := Label.new()
	_inputHint.text = InputHint()
	_inputHint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inputHint.add_theme_font_size_override("font_size", 11)
	_inputHint.add_theme_color_override("font_color", Color(0.62, 0.62, 0.62, 1.0))
	add_child(_inputHint)
	if entries.is_empty():
		# 没有记录时显示的提示标签.
		var _empty := Label.new()
		_empty.text = "（还没有内容，点下方按钮添加）"
		_empty.add_theme_color_override("font_color", Color(0.62, 0.62, 0.62, 1.0))
		add_child(_empty)
	# 为每条记录创建编辑行并加入容器.
	for _index in range(entries.size()):
		add_child(BuildEntryRow(_index))
	# 底部添加条目的按钮.
	var _add := Button.new()
	_add.text = AddText()
	_add.pressed.connect(AddEntry)
	add_child(_add)


# 返回当前模式的输入提示文字.
func InputHint() -> String:
	match mode:
		MODE_OBJECTIVES:
			return "目标下拉里输入 id / tag / 名称会跳到对应行，列表不过滤；↑↓ 调整，回车确认。选中后按 tag 保存。"
		MODE_CONDITIONS:
			return "角色/技能/心法/物品下拉里输入 id / tag / 名称会跳到对应行；↑↓ 调整，回车确认。"
		MODE_REWARDS:
			return "目标下拉里输入 id / tag / 名称会跳到对应行；↑↓ 调整，回车确认。选中后按 tag 保存。"
	return ""


# 构建单条记录编辑行, 包含类型, 目标, 数值, 爆率和删除按钮.
func BuildEntryRow(index: int) -> VBoxContainer:
	# 当前要构建的条目数据.
	var _entry: Dictionary = entries[index]
	# 当前类型对应的定义.
	var _def := TypeDef(str(_entry.get("type", "")), _entry)
	# 单条记录的外层纵向容器.
	var _box := VBoxContainer.new()
	_box.add_theme_constant_override("separation", 2)
	# 横向排列类型, 目标, 数值, 爆率和删除按钮的行容器.
	var _line := HFlowContainer.new()
	_line.add_theme_constant_override("h_separation", 4)
	_line.add_theme_constant_override("v_separation", 4)
	_line.add_child(TypePicker(index, _entry))
	# 目标输入控件, 不需要目标时为 null.
	var _target := TargetControl(index, _entry, _def)
	if _target != null:
		_line.add_child(_target)
	# 数值输入框, 不显示数值时为 null.
	var _value := ValueControl(index, _entry, _def)
	if _value != null:
		_line.add_child(_value)
	# 任务奖励的爆率输入框, 其他模式为 null.
	var _chance := ChanceControl(index, _entry)
	if _chance != null:
		_line.add_child(_chance)
	# 删除这一条记录的按钮.
	var _remove := Button.new()
	_remove.name = "Remove%d" % index
	_remove.text = "×"
	_remove.tooltip_text = "删除这一条"
	_remove.pressed.connect(RemoveEntry.bind(index))
	_line.add_child(_remove)
	_box.add_child(_line)
	return _box


# 创建记录的类型下拉, 当前值不在列表时补一个未知项.
func TypePicker(index: int, Entry: Dictionary) -> OptionButton:
	# 类型下拉控件, 宽 130 像素.
	var _picker := OptionButton.new()
	_picker.name = "Type%d" % index
	_picker.custom_minimum_size = Vector2(130, 0)
	_picker.tooltip_text = "类型"
	# 当前模式可选的类型定义列表.
	var _defs := TypeDefs()
	# 当前记录的已有类型值.
	var _current := str(Entry.get("type", ""))
	# 当前选中项在列表里的下标, 初始值表示未选中.
	var _selected := -1
	# 遍历类型定义, 把每个类型加进下拉并找到当前项.
	for _i in range(_defs.size()):
		# 当前遍历到的类型定义.
		var _def: Dictionary = _defs[_i]
		# 把类型标签加入下拉, 并把类型值存到该项元数据.
		_picker.add_item(str(_def["label"]))
		_picker.set_item_metadata(_i, str(_def["value"]))
		if str(_def["value"]) == _current:
			_selected = _i
	# 当前值不在已知类型里时补一个未知项并选中它.
	if _selected < 0:
		_picker.add_item("（未知）" + _current)
		_picker.set_item_metadata(_picker.item_count - 1, _current)
		_selected = _picker.item_count - 1
	_picker.select(_selected)
	_picker.item_selected.connect(func(itemIndex: int) -> void:
		SetEntryType(index, str(_picker.get_item_metadata(itemIndex)))
	)
	return _picker


# 按类型定义创建目标输入控件, 可能是输入框或可搜索下拉.
func TargetControl(index: int, Entry: Dictionary, def: Dictionary) -> Control:
	# 目标输入方式, none 表示不需要目标控件.
	var _targetMode := TargetMode(def)
	if _targetMode == "none":
		return null
	# 目标字段的键名.
	var _targetKey := TargetKey()
	# 当前保存的目标值.
	var _current := str(Entry.get(_targetKey, ""))
	if _targetMode == "text":
		# 目标方式为 text 时使用的直接输入框.
		var _edit := LineEdit.new()
		# 设置输入框名称, 当前值和占位提示.
		_edit.name = "Target%d" % index
		_edit.text = _current
		_edit.placeholder_text = str(def.get("textHint", "名称"))
		_edit.tooltip_text = "直接填名称"
		_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_edit.custom_minimum_size = Vector2(140, 0)
		# 输入变化时把文本写回目标的保存键.
		_edit.text_changed.connect(func(text: String) -> void:
			SetEntryValue(index, _targetKey, text)
		)
		return _edit
	# 目标下拉引用的数据表编号.
	var _tableId := str(def.get("ref", ""))
	# 可搜索目标下拉, 候选来自对应数据表.
	var _picker := TARGETPICKER.new()
	# 设置下拉控件名称和横向扩展, 载入候选与当前值.
	_picker.name = "Target%d" % index
	_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_picker.Setup(candidates.get(_tableId, []), _current)
	_picker.Picked.connect(func(key: String) -> void:
		SetEntryValue(index, _targetKey, key)
	)
	# 面板支持跳转时启用转到按钮, 并把跳转请求转给面板.
	if jump.is_valid():
		_picker.SetJumpEnabled(true)
		_picker.JumpRequested.connect(func(key: String) -> void:
			if not key.is_empty():
				jump.call(_tableId, key))
	return _picker


# 为显示数值的类型创建数字输入框, 不显示时返回 null.
func ValueControl(index: int, Entry: Dictionary, def: Dictionary) -> SpinBox:
	if not ShowValue(def):
		return null
	# 数值字段的键名.
	var _valueKey := ValueKey()
	# 创建数值数字框, 任务条件允许 0 起步, 其他模式从 1 起步.
	var _spin := SpinBox.new()
	_spin.name = "Value%d" % index
	# 设置取值范围, 步进和整数约束, 任务条件允许 0 起步.
	_spin.min_value = 0.0 if mode == MODE_CONDITIONS else 1.0
	_spin.max_value = 9999999.0
	_spin.allow_greater = true
	_spin.step = 1.0
	_spin.rounded = true
	# 填入当前值, 前缀和提示文字, 宽度 96 像素.
	_spin.value = float(Entry.get(_valueKey, 1.0))
	_spin.prefix = ValueLabel(def) + " "
	_spin.custom_minimum_size = Vector2(96, 0)
	_spin.tooltip_text = ValueLabel(def)
	_spin.value_changed.connect(func(value: float) -> void:
		SetEntryValue(index, _valueKey, int(roundf(value)))
	)
	return _spin


# 为任务奖励创建爆率输入框, 其他模式返回 null.
func ChanceControl(index: int, Entry: Dictionary) -> SpinBox:
	if mode != MODE_REWARDS:
		return null
	# 创建爆率数字框, 按百分比显示并限制在 0 到 100.
	var _spin := SpinBox.new()
	_spin.name = "Chance%d" % index
	# 设置 0 到 100 的范围和 0.1 步进, 把 0 到 1 的概率换算成百分比.
	_spin.min_value = 0.0
	_spin.max_value = 100.0
	_spin.step = 0.1
	_spin.value = clampf(float(Entry.get("chance", 1.0)), 0.0, 1.0) * 100.0
	_spin.prefix = "爆率 "
	_spin.suffix = "%"
	_spin.custom_minimum_size = Vector2(120, 0)
	_spin.tooltip_text = "任务结算时这一项奖励的发放概率；默认 100%"
	# 输入变化时把百分比换算回 0 到 1 并写回记录.
	_spin.value_changed.connect(func(value: float) -> void:
		SetEntryValue(index, "chance", clampf(value / 100.0, 0.0, 1.0))
	)
	return _spin


# 切换类型后按模式补全默认目标与数值字段.
func ApplyTypeDefaults(Entry: Dictionary, def: Dictionary) -> void:
	match mode:
		# 任务目标写入默认目标并补上数量 1.
		MODE_OBJECTIVES:
			Entry["target"] = FirstKey(str(def.get("ref", "")))
			if not Entry.has("count"):
				Entry["count"] = 1
		# 接取条件先清掉旧字段, 再按目标方式和是否显示数值补默认值.
		MODE_CONDITIONS:
			Entry.erase("target")
			Entry.erase("value")
			if TargetMode(def) == "ref":
				Entry["target"] = FirstKey(str(def.get("ref", "")))
			elif TargetMode(def) == "text":
				Entry["target"] = ""
			if bool(def.get("showValue", false)):
				Entry["value"] = 1
		# 任务奖励清掉旧的 id, 按引用补目标 id 并补数量和爆率.
		MODE_REWARDS:
			Entry.erase("id")
			if TargetMode(def) == "ref":
				Entry["id"] = FirstKey(str(def.get("ref", "")))
			if not Entry.has("value"):
				Entry["value"] = 1
			Entry["chance"] = clampf(float(Entry.get("chance", 1.0)), 0.0, 1.0)


# 返回当前编辑器模式对应的类型定义列表.
func TypeDefs() -> Array:
	match mode:
		MODE_OBJECTIVES:
			return OBJECTIVE_TYPES
		MODE_CONDITIONS:
			return CONDITION_TYPES
		MODE_REWARDS:
			return REWARD_TYPES
	return []


# 按类型值查类型定义, 找不到时返回带原值的未知类型定义.
func TypeDef(typeValue: String, Entry: Dictionary) -> Dictionary:
	# 在类型定义表里按 value 查找对应条目.
	for _rawDef in TypeDefs():
		if str((_rawDef as Dictionary).get("value", "")) == typeValue:
			return _rawDef
	# 找不到时返回未知类型定义, 保留原值并按文本输入.
	return {
		"value": typeValue,
		"label": "（未知）" + typeValue,
		"targetMode": "text",
		"textHint": "原值",
		"showValue": Entry.has(ValueKey()),
	}


# 按类型定义判断目标输入方式, 可以是 ref, text 或 none.
func TargetMode(def: Dictionary) -> String:
	if def.has("targetMode"):
		return str(def["targetMode"])
	if def.has("ref"):
		return "ref"
	return "none"


# 目标字段的键名, 任务奖励用 id, 其他模式用 target.
func TargetKey() -> String:
	return "id" if mode == MODE_REWARDS else "target"


# 数值字段的键名, 任务目标用 count, 其他模式用 value.
func ValueKey() -> String:
	return "count" if mode == MODE_OBJECTIVES else "value"


# 当前模式是否显示数值输入框, 任务目标总是显示.
func ShowValue(def: Dictionary) -> bool:
	return mode == MODE_OBJECTIVES or bool(def.get("showValue", false))


# 返回数值字段的标签, 任务目标固定为数量.
func ValueLabel(def: Dictionary) -> String:
	if mode == MODE_OBJECTIVES:
		return "数量"
	return str(def.get("valueLabel", "数值"))


# 从目标表候选中取第一条记录的键, 没有候选时返回空串.
func FirstKey(tableId: String) -> String:
	# 取目标表的第一条候选记录列表.
	var _candidates: Array = self.candidates.get(tableId, [])
	return str((_candidates[0] as Dictionary).get("key", "")) if not _candidates.is_empty() else ""


# 返回当前模式对应的添加按钮文字.
func AddText() -> String:
	match mode:
		MODE_OBJECTIVES:
			return "＋ 添加任务目标"
		MODE_CONDITIONS:
			return "＋ 添加接取条件"
		MODE_REWARDS:
			return "＋ 添加任务奖励"
	return "＋ 添加"