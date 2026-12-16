@tool
extends VBoxContainer

## 任务目标 / 接取条件 / 任务奖励列表编辑器。
## 类型用下拉，对象用可搜索下拉（id / tag / 名称），数量用数字框；奖励另有爆率。不要求手写 JSON。

signal Changed(Entries: Array)

const TARGETPICKER = preload("res://Addons/DataEditor/QuestTargetPicker.gd")

const MODE_OBJECTIVES := "objectives"
const MODE_CONDITIONS := "conditions"
const MODE_REWARDS := "rewards"

const OBJECTIVE_TYPES := [
	{"value": "kill", "label": "击杀敌人", "ref": "enemies"},
	{"value": "collect", "label": "收集物品", "ref": "items"},
]

const CONDITION_TYPES := [
	{"value": "level", "label": "等级要求", "showValue": true, "valueLabel": "等级"},
	{"value": "character", "label": "拥有角色", "ref": "heroes"},
	{"value": "skill", "label": "学会技能", "ref": "skills"},
	{"value": "manual", "label": "修习心法", "ref": "heartMethods"},
	{"value": "item", "label": "持有物品", "ref": "items"},
	{"value": "combatPower", "label": "战斗力要求（未开放）", "showValue": true, "valueLabel": "战斗力"},
	{"value": "sect", "label": "加入门派（未开放）", "targetMode": "text", "textHint": "门派名"},
	{"value": "reputation", "label": "声望要求（未开放）", "targetMode": "text", "textHint": "势力名", "showValue": true, "valueLabel": "声望"},
]

const REWARD_TYPES := [
	{"value": "gold", "label": "金币", "showValue": true, "valueLabel": "数量"},
	{"value": "spirit", "label": "灵气", "showValue": true, "valueLabel": "数量"},
	{"value": "talentPoint", "label": "天赋点", "showValue": true, "valueLabel": "数量"},
	{"value": "manualPoint", "label": "心法点", "showValue": true, "valueLabel": "数量"},
	{"value": "item", "label": "物品", "ref": "items", "showValue": true, "valueLabel": "数量"},
	{"value": "character", "label": "角色", "ref": "heroes", "showValue": true, "valueLabel": "数量"},
	{"value": "skill", "label": "技能", "ref": "skills", "showValue": true, "valueLabel": "数量"},
	{"value": "talent", "label": "天赋", "ref": "talents", "showValue": true, "valueLabel": "数量"},
	{"value": "manual", "label": "心法", "ref": "heartMethods", "showValue": true, "valueLabel": "数量"},
]

var mode := ""
var entries: Array = []
## table_id -> [{key,label,id,tag,aliases}]，由数据编辑器按当前数据表生成。
var candidates: Dictionary = {}
## (table_id, key) -> void：目标下拉的「转到」交给数据编辑器切表。
var jump: Callable = Callable()


func Setup(row: Dictionary, mode: String, candidates: Dictionary, options: Dictionary = {}) -> void:
	self.mode = mode
	self.candidates = candidates
	jump = options.get("jump", Callable()) if options.get("jump") is Callable else Callable()
	var _raw: Variant = row.get(mode, [])
	entries = []
	if _raw is Array:
		for _item in _raw:
			if _item is Dictionary:
				entries.append((_item as Dictionary).duplicate(true))
	Rebuild()


func EntryCount() -> int:
	return entries.size()


func Entries() -> Array:
	return entries.duplicate(true)


func AddEntry() -> void:
	entries.append(DefaultEntry())
	Rebuild()
	Changed.emit(Entries())


## 测试和外部回填用：改一条记录的字段，不重建整行（输入框保持焦点）。
func SetEntryValue(index: int, key: String, value: Variant) -> void:
	if index < 0 or index >= entries.size():
		return
	var _entry: Dictionary = entries[index]
	_entry[key] = value
	Changed.emit(Entries())


func SetEntryType(index: int, newType: String) -> void:
	if index < 0 or index >= entries.size():
		return
	var _entry: Dictionary = entries[index]
	if str(_entry.get("type", "")) == newType:
		return
	_entry["type"] = newType
	ApplyTypeDefaults(_entry, TypeDef(newType, _entry))
	Rebuild()
	Changed.emit(Entries())


func RemoveEntry(index: int) -> void:
	if index < 0 or index >= entries.size():
		return
	entries.remove_at(index)
	Rebuild()
	Changed.emit(Entries())


func DefaultEntry() -> Dictionary:
	match mode:
		MODE_OBJECTIVES:
			var _def: Dictionary = OBJECTIVE_TYPES[0]
			return {"type": str(_def["value"]), "target": FirstKey(str(_def["ref"])), "count": 1}
		MODE_CONDITIONS:
			return {"type": "level", "value": 1}
		MODE_REWARDS:
			return {"type": "gold", "value": 100, "chance": 1.0}
	return {}


func Rebuild() -> void:
	for _child in get_children():
		remove_child(_child)
		_child.queue_free()
	var _inputHint := Label.new()
	_inputHint.text = InputHint()
	_inputHint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_inputHint.add_theme_font_size_override("font_size", 11)
	_inputHint.add_theme_color_override("font_color", Color(0.62, 0.62, 0.62, 1.0))
	add_child(_inputHint)
	if entries.is_empty():
		var _empty := Label.new()
		_empty.text = "（还没有内容，点下方按钮添加）"
		_empty.add_theme_color_override("font_color", Color(0.62, 0.62, 0.62, 1.0))
		add_child(_empty)
	for _index in range(entries.size()):
		add_child(BuildEntryRow(_index))
	var _add := Button.new()
	_add.text = AddText()
	_add.pressed.connect(AddEntry)
	add_child(_add)


func InputHint() -> String:
	match mode:
		MODE_OBJECTIVES:
			return "目标下拉里输入 id / tag / 名称会跳到对应行，列表不过滤；↑↓ 调整，回车确认。选中后按 tag 保存。"
		MODE_CONDITIONS:
			return "角色/技能/心法/物品下拉里输入 id / tag / 名称会跳到对应行；↑↓ 调整，回车确认。"
		MODE_REWARDS:
			return "目标下拉里输入 id / tag / 名称会跳到对应行；↑↓ 调整，回车确认。选中后按 tag 保存。"
	return ""


func BuildEntryRow(index: int) -> VBoxContainer:
	var _entry: Dictionary = entries[index]
	var _def := TypeDef(str(_entry.get("type", "")), _entry)
	var _box := VBoxContainer.new()
	_box.add_theme_constant_override("separation", 2)
	var _line := HFlowContainer.new()
	_line.add_theme_constant_override("h_separation", 4)
	_line.add_theme_constant_override("v_separation", 4)
	_line.add_child(TypePicker(index, _entry))
	var _target := TargetControl(index, _entry, _def)
	if _target != null:
		_line.add_child(_target)
	var _value := ValueControl(index, _entry, _def)
	if _value != null:
		_line.add_child(_value)
	var _chance := ChanceControl(index, _entry)
	if _chance != null:
		_line.add_child(_chance)
	var _remove := Button.new()
	_remove.name = "Remove%d" % index
	_remove.text = "×"
	_remove.tooltip_text = "删除这一条"
	_remove.pressed.connect(RemoveEntry.bind(index))
	_line.add_child(_remove)
	_box.add_child(_line)
	return _box


func TypePicker(index: int, Entry: Dictionary) -> OptionButton:
	var _picker := OptionButton.new()
	_picker.name = "Type%d" % index
	_picker.custom_minimum_size = Vector2(130, 0)
	_picker.tooltip_text = "类型"
	var _defs := TypeDefs()
	var _current := str(Entry.get("type", ""))
	var _selected := -1
	for _i in range(_defs.size()):
		var _def: Dictionary = _defs[_i]
		_picker.add_item(str(_def["label"]))
		_picker.set_item_metadata(_i, str(_def["value"]))
		if str(_def["value"]) == _current:
			_selected = _i
	if _selected < 0:
		_picker.add_item("（未知）" + _current)
		_picker.set_item_metadata(_picker.item_count - 1, _current)
		_selected = _picker.item_count - 1
	_picker.select(_selected)
	_picker.item_selected.connect(func(itemIndex: int) -> void:
		SetEntryType(index, str(_picker.get_item_metadata(itemIndex)))
	)
	return _picker


func TargetControl(index: int, Entry: Dictionary, def: Dictionary) -> Control:
	var _targetMode := TargetMode(def)
	if _targetMode == "none":
		return null
	var _targetKey := TargetKey()
	var _current := str(Entry.get(_targetKey, ""))
	if _targetMode == "text":
		var _edit := LineEdit.new()
		_edit.name = "Target%d" % index
		_edit.text = _current
		_edit.placeholder_text = str(def.get("textHint", "名称"))
		_edit.tooltip_text = "直接填名称"
		_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_edit.custom_minimum_size = Vector2(140, 0)
		_edit.text_changed.connect(func(text: String) -> void:
			SetEntryValue(index, _targetKey, text)
		)
		return _edit
	var _tableId := str(def.get("ref", ""))
	var _picker := TARGETPICKER.new()
	_picker.name = "Target%d" % index
	_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_picker.Setup(candidates.get(_tableId, []), _current)
	_picker.Picked.connect(func(key: String) -> void:
		SetEntryValue(index, _targetKey, key)
	)
	if jump.is_valid():
		_picker.SetJumpEnabled(true)
		_picker.JumpRequested.connect(func(key: String) -> void:
			if not key.is_empty():
				jump.call(_tableId, key))
	return _picker


func ValueControl(index: int, Entry: Dictionary, def: Dictionary) -> SpinBox:
	if not ShowValue(def):
		return null
	var _valueKey := ValueKey()
	var _spin := SpinBox.new()
	_spin.name = "Value%d" % index
	_spin.min_value = 0.0 if mode == MODE_CONDITIONS else 1.0
	_spin.max_value = 9999999.0
	_spin.allow_greater = true
	_spin.step = 1.0
	_spin.rounded = true
	_spin.value = float(Entry.get(_valueKey, 1.0))
	_spin.prefix = ValueLabel(def) + " "
	_spin.custom_minimum_size = Vector2(96, 0)
	_spin.tooltip_text = ValueLabel(def)
	_spin.value_changed.connect(func(value: float) -> void:
		SetEntryValue(index, _valueKey, int(roundf(value)))
	)
	return _spin


func ChanceControl(index: int, Entry: Dictionary) -> SpinBox:
	if mode != MODE_REWARDS:
		return null
	var _spin := SpinBox.new()
	_spin.name = "Chance%d" % index
	_spin.min_value = 0.0
	_spin.max_value = 100.0
	_spin.step = 0.1
	_spin.value = clampf(float(Entry.get("chance", 1.0)), 0.0, 1.0) * 100.0
	_spin.prefix = "爆率 "
	_spin.suffix = "%"
	_spin.custom_minimum_size = Vector2(120, 0)
	_spin.tooltip_text = "任务结算时这一项奖励的发放概率；默认 100%"
	_spin.value_changed.connect(func(value: float) -> void:
		SetEntryValue(index, "chance", clampf(value / 100.0, 0.0, 1.0))
	)
	return _spin


func ApplyTypeDefaults(Entry: Dictionary, def: Dictionary) -> void:
	match mode:
		MODE_OBJECTIVES:
			Entry["target"] = FirstKey(str(def.get("ref", "")))
			if not Entry.has("count"):
				Entry["count"] = 1
		MODE_CONDITIONS:
			Entry.erase("target")
			Entry.erase("value")
			if TargetMode(def) == "ref":
				Entry["target"] = FirstKey(str(def.get("ref", "")))
			elif TargetMode(def) == "text":
				Entry["target"] = ""
			if bool(def.get("showValue", false)):
				Entry["value"] = 1
		MODE_REWARDS:
			Entry.erase("id")
			if TargetMode(def) == "ref":
				Entry["id"] = FirstKey(str(def.get("ref", "")))
			if not Entry.has("value"):
				Entry["value"] = 1
			Entry["chance"] = clampf(float(Entry.get("chance", 1.0)), 0.0, 1.0)


func TypeDefs() -> Array:
	match mode:
		MODE_OBJECTIVES:
			return OBJECTIVE_TYPES
		MODE_CONDITIONS:
			return CONDITION_TYPES
		MODE_REWARDS:
			return REWARD_TYPES
	return []


func TypeDef(typeValue: String, Entry: Dictionary) -> Dictionary:
	for _rawDef in TypeDefs():
		if str((_rawDef as Dictionary).get("value", "")) == typeValue:
			return _rawDef
	return {
		"value": typeValue,
		"label": "（未知）" + typeValue,
		"targetMode": "text",
		"textHint": "原值",
		"showValue": Entry.has(ValueKey()),
	}


func TargetMode(def: Dictionary) -> String:
	if def.has("targetMode"):
		return str(def["targetMode"])
	if def.has("ref"):
		return "ref"
	return "none"


func TargetKey() -> String:
	return "id" if mode == MODE_REWARDS else "target"


func ValueKey() -> String:
	return "count" if mode == MODE_OBJECTIVES else "value"


func ShowValue(def: Dictionary) -> bool:
	return mode == MODE_OBJECTIVES or bool(def.get("showValue", false))


func ValueLabel(def: Dictionary) -> String:
	if mode == MODE_OBJECTIVES:
		return "数量"
	return str(def.get("valueLabel", "数值"))


func FirstKey(tableId: String) -> String:
	var _candidates: Array = self.candidates.get(tableId, [])
	return str((_candidates[0] as Dictionary).get("key", "")) if not _candidates.is_empty() else ""


func AddText() -> String:
	match mode:
		MODE_OBJECTIVES:
			return "＋ 添加任务目标"
		MODE_CONDITIONS:
			return "＋ 添加接取条件"
		MODE_REWARDS:
			return "＋ 添加任务奖励"
	return "＋ 添加"