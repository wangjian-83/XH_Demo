@tool
extends VBoxContainer

## 结构化子表单编辑器：单对象（struct）或对象列表（struct_list）。
## 子字段词表与顶层表单一致（string/int/float/bool/enum/ref/recipe/string_list/float_map/tiers/struct）；
## visible_if 按同一行/同一对象里的值判定；未在字段表里声明的键原样保留，不丢数据。

signal Changed(value: Variant)

const QUESTTARGETPICKER := preload("res://Addons/DataEditor/QuestTargetPicker.gd")
const SCHEMA := preload("res://Addons/DataEditor/DataSchema.gd")

var mode := "list"
var specs: Array = []
var candidates: Dictionary = {}
var value: Variant = null
var itemLabel := "项"
var rowLayout := false


func Setup(value: Variant, specs: Array, options: Dictionary = {}) -> void:
	mode = str(options.get("mode", "list"))
	self.specs = (specs as Array).duplicate(true) if specs is Array else []
	candidates = options.get("candidates", {}) if options.get("candidates") is Dictionary else {}
	itemLabel = str(options.get("itemLabel", "项"))
	rowLayout = bool(options.get("rowLayout", false))
	self.value = Normal(value)
	Rebuild()


func Normal(value: Variant) -> Variant:
	if mode == "single":
		return (value as Dictionary).duplicate(true) if value is Dictionary else {}
	var _rows: Array = []
	if value is Array:
		for _raw in (value as Array):
			if _raw is Dictionary:
				_rows.append((_raw as Dictionary).duplicate(true))
	return _rows


func Rebuild() -> void:
	for _child in get_children():
		remove_child(_child)
		_child.queue_free()
	if mode == "single":
		BindFields(self, value as Dictionary, specs, EmitRoot)
		return
	var _rows: Array = value as Array
	for _index in range(_rows.size()):
		BuildRowCard(_index)
	var _add := Button.new()
	_add.text = "添加%s" % itemLabel
	_add.pressed.connect(AddRow)
	add_child(_add)


func BuildRowCard(index: int) -> void:
	if rowLayout:
		BuildRowLine(index)
		return
	var _rows: Array = value as Array
	var _row: Dictionary = _rows[index]
	var _card := VBoxContainer.new()
	_card.add_theme_constant_override("separation", 4)
	var _head := HBoxContainer.new()
	_head.add_theme_constant_override("separation", 6)
	var _title := Label.new()
	_title.text = "%s %d" % [itemLabel, index + 1]
	_title.add_theme_font_size_override("font_size", 12)
	_title.add_theme_color_override("font_color", Color(0.85, 0.75, 0.45))
	_head.add_child(_title)
	var _grow := Control.new()
	_grow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_head.add_child(_grow)
	var _remove := Button.new()
	_remove.text = "×"
	_remove.tooltip_text = "删除这一条"
	_remove.pressed.connect(RemoveRow.bind(index))
	_head.add_child(_remove)
	_card.add_child(_head)
	var _body := VBoxContainer.new()
	_body.add_theme_constant_override("separation", 2)
	_card.add_child(_body)
	BindFields(_body, _row, specs, EmitRoot)
	var _sep := HSeparator.new()
	_card.add_child(_sep)
	add_child(_card)


## 紧凑行：全部字段和删除按钮排在同一行，不再显示标题。
func BuildRowLine(index: int) -> void:
	var _rows: Array = value as Array
	var _row: Dictionary = _rows[index]
	var _line := HBoxContainer.new()
	_line.add_theme_constant_override("separation", 6)
	BindInlineRow(_line, _row, specs, EmitRoot)
	var _remove := Button.new()
	_remove.text = "×"
	_remove.tooltip_text = "删除这一条"
	_remove.pressed.connect(RemoveRow.bind(index))
	_line.add_child(_remove)
	add_child(_line)


func BindInlineRow(container: HBoxContainer, dict: Dictionary, specs: Array, attach: Callable) -> void:
	for _rawSpec in specs:
		if not (_rawSpec is Dictionary):
			continue
		var _spec: Dictionary = _rawSpec
		if not Visible(_spec, dict):
			continue
		var _key := str(_spec.get("key", ""))
		var _label := Label.new()
		_label.text = str(_spec.get("label", _key))
		_label.custom_minimum_size = Vector2(44, 0)
		_label.add_theme_font_size_override("font_size", 11)
		_label.tooltip_text = str(_spec.get("hint", ""))
		container.add_child(_label)
		var _control := BuildControl(_spec, dict, attach)
		if _control != null:
			_control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			container.add_child(_control)


func AddRow() -> void:
	var _row: Dictionary = {}
	for _spec in specs:
		if _spec is Dictionary and (_spec as Dictionary).has("default"):
			_row[str((_spec as Dictionary).get("key", ""))] = CopyValue((_spec as Dictionary)["default"])
	(value as Array).append(_row)
	Changed.emit(value)
	Rebuild()


func RemoveRow(index: int) -> void:
	if index < 0 or index >= (value as Array).size():
		return
	(value as Array).remove_at(index)
	Changed.emit(value)
	Rebuild()


func EmitRoot() -> void:
	Changed.emit(value)


## 在容器里按字段表铺一行行「小标签 + 控件」。attach：改动后把这一层写回上层并广播。
## inline=true 的字段不给新行，跟上一个字段并排（如价格 + 货币）。
func BindFields(container: Control, dict: Dictionary, specs: Array, attach: Callable) -> void:
	var _lastLine: HFlowContainer = null
	for _rawSpec in specs:
		if not (_rawSpec is Dictionary):
			continue
		var _spec: Dictionary = _rawSpec
		if not Visible(_spec, dict):
			continue
		var _type := str(_spec.get("type", ""))
		var _key := str(_spec.get("key", ""))
		if _type == "struct":
			_lastLine = null
			var _caption := Label.new()
			_caption.text = str(_spec.get("label", _key))
			_caption.add_theme_font_size_override("font_size", 12)
			_caption.add_theme_color_override("font_color", Color(0.7, 0.75, 0.85))
			container.add_child(_caption)
			var _child: Dictionary = dict.get(_key, {}) if dict.get(_key, {}) is Dictionary else {}
			var _box := VBoxContainer.new()
			_box.add_theme_constant_override("separation", 2)
			container.add_child(_box)
			var _nestedAttach := func() -> void:
				dict[_key] = _child
				attach.call()
			BindFields(_box, _child, _spec.get("fields", []) if _spec.get("fields") is Array else [],
				_nestedAttach)
			continue
		var _inline := bool(_spec.get("inline", false))
		var _line: HFlowContainer = _lastLine if _inline else null
		if _line == null:
			_line = HFlowContainer.new()
			_line.add_theme_constant_override("h_separation", 6)
			_line.add_theme_constant_override("v_separation", 2)
			container.add_child(_line)
		_lastLine = _line
		var _label := Label.new()
		_label.text = str(_spec.get("label", _key))
		_label.custom_minimum_size = Vector2(44 if _inline else 96, 0)
		_label.add_theme_font_size_override("font_size", 11)
		_label.tooltip_text = str(_spec.get("hint", ""))
		_line.add_child(_label)
		var _control := BuildControl(_spec, dict, attach)
		if _control != null:
			if bool(_spec.get("compact", false)):
				_control.size_flags_horizontal = Control.SIZE_FILL
			else:
				_control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			if _inline and _spec.has("inlineMinWidth"):
				_control.custom_minimum_size.x = float(_spec.get("inlineMinWidth"))
			_line.add_child(_control)


func BuildControl(spec: Dictionary, dict: Dictionary, attach: Callable) -> Control:
	var _key := str(spec.get("key", ""))
	match str(spec.get("type", "")):
		"string", "text":
			var _edit := LineEdit.new()
			_edit.text = str(dict.get(_key, spec.get("default", "")))
			_edit.text_changed.connect(func(text: String) -> void:
				dict[_key] = text
				NotifyAfterChange(_key, attach))
			return _edit
		"int", "float":
			var _isInt := str(spec.get("type", "")) == "int"
			var _spin := SpinBox.new()
			_spin.min_value = float(spec.get("min", -999999))
			_spin.max_value = float(spec.get("max", 999999))
			_spin.step = float(spec.get("step", 1.0 if _isInt else 0.01))
			_spin.value = float(dict.get(_key, spec.get("default", 0)))
			_spin.value_changed.connect(func(value: float) -> void:
				dict[_key] = int(round(value)) if _isInt else value
				NotifyAfterChange(_key, attach))
			return _spin
		"bool":
			var _check := CheckBox.new()
			_check.button_pressed = bool(dict.get(_key, spec.get("default", false)))
			_check.toggled.connect(func(pressed: bool) -> void:
				dict[_key] = pressed
				NotifyAfterChange(_key, attach))
			return _check
		"enum":
			var _picker := OptionButton.new()
			var _options: Array = spec.get("options", []) if spec.get("options") is Array else []
			var _selected := 0
			var _current: Variant = dict.get(_key, spec.get("default", null))
			for _i in range(_options.size()):
				_picker.add_item(SCHEMA.OptionLabel(_options[_i]))
				_picker.set_item_metadata(_i, SCHEMA.OptionRawValue(_options[_i]))
				if _current != null and SCHEMA.OptionRawValue(_options[_i]) == _current:
					_selected = _i
			_picker.select(_selected)
			_picker.item_selected.connect(func(index: int) -> void:
				dict[_key] = _picker.get_item_metadata(index)
				NotifyAfterChange(_key, attach))
			return _picker
		"ref", "recipe":
			var _target := str(spec.get("ref", ""))
			var _lookup := "recipe" if str(spec.get("type", "")) == "recipe" else _target
			var _candidates: Array = self.candidates.get(_lookup, []) if self.candidates.get(_lookup, []) is Array else []
			_candidates = (_candidates as Array).duplicate()
			if bool(spec.get("allowEmpty", true)):
				_candidates.push_front({"key": "", "id": "", "tag": "", "label": "（空）", "row": {}})
			var _pick := QUESTTARGETPICKER.new()
			_pick.Setup(_candidates, str(dict.get(_key, "")))
			_pick.Picked.connect(func(pickedKey: String) -> void:
				dict[_key] = pickedKey
				NotifyAfterChange(_key, attach))
			return _pick
		"stringList":
			var _edit := LineEdit.new()
			_edit.text = JoinList(dict.get(_key, spec.get("default", [])))
			_edit.placeholder_text = "逗号分隔"
			_edit.text_changed.connect(func(text: String) -> void:
				dict[_key] = SplitList(text)
				NotifyAfterChange(_key, attach))
			return _edit
		"floatMap":
			return BuildFloatMap(spec, dict, attach)
		"tiers":
			return BuildTiers(spec, dict, attach)
	return null


## 单键浮点表：一行一个 键 + 数值（用于 buff 属性加成 mods）。
func BuildFloatMap(spec: Dictionary, dict: Dictionary, attach: Callable) -> Control:
	var _key := str(spec.get("key", ""))
	if not (dict.get(_key) is Dictionary):
		dict[_key] = {}
	var _map: Dictionary = dict[_key]
	var _box := VBoxContainer.new()
	var _rowsBox := VBoxContainer.new()
	_box.add_child(_rowsBox)
	var _add := Button.new()
	_add.text = "添加属性"
	_add.pressed.connect(FloatMapAdd.bind(_rowsBox, _map, _key, attach))
	_box.add_child(_add)
	RefreshFloatRows(_rowsBox, _map, _key, attach)
	return _box


func RefreshFloatRows(rowsBox: Control, map: Dictionary, key: String, attach: Callable) -> void:
	for _child in rowsBox.get_children():
		rowsBox.remove_child(_child)
		_child.queue_free()
	for _mapKey in map.keys():
		var _entryKey := str(_mapKey)
		var _line := HBoxContainer.new()
		_line.add_theme_constant_override("separation", 4)
		var _nameEdit := LineEdit.new()
		_nameEdit.text = _entryKey
		_nameEdit.custom_minimum_size = Vector2(120, 0)
		_nameEdit.text_submitted.connect(func(text: String) -> void:
			RenameFloatKey(_nameEdit, map, _entryKey, rowsBox, key, attach))
		_nameEdit.focus_exited.connect(RenameFloatKey.bind(_nameEdit, map, _entryKey, rowsBox, key, attach))
		_line.add_child(_nameEdit)
		var _valueSpin := SpinBox.new()
		_valueSpin.step = 0.01
		_valueSpin.min_value = -999999
		_valueSpin.max_value = 999999
		_valueSpin.value = float(map.get(_entryKey, 0.0))
		_valueSpin.value_changed.connect(FloatMapSet.bind(map, _entryKey, key, attach))
		_line.add_child(_valueSpin)
		var _remove := Button.new()
		_remove.text = "×"
		_remove.pressed.connect(FloatMapRemove.bind(rowsBox, map, _entryKey, key, attach))
		_line.add_child(_remove)
		rowsBox.add_child(_line)


func RenameFloatKey(nameEdit: LineEdit, map: Dictionary, entryKey: String, rowsBox: Control,
		key: String, attach: Callable) -> void:
	var _newKey := nameEdit.text.strip_edges()
	if _newKey.is_empty() or _newKey == entryKey:
		return
	map[_newKey] = map.get(entryKey, 0.0)
	map.erase(entryKey)
	NotifyAfterChange(key, attach)
	RefreshFloatRows(rowsBox, map, key, attach)


func FloatMapSet(value: float, map: Dictionary, entryKey: String, key: String, attach: Callable) -> void:
	map[entryKey] = value
	NotifyAfterChange(key, attach)


func FloatMapRemove(rowsBox: Control, map: Dictionary, entryKey: String, key: String, attach: Callable) -> void:
	map.erase(entryKey)
	NotifyAfterChange(key, attach)
	RefreshFloatRows(rowsBox, map, key, attach)


func FloatMapAdd(rowsBox: Control, map: Dictionary, key: String, attach: Callable) -> void:
	var _index := 1
	var _candidate := "mod"
	while map.has(_candidate):
		_index += 1
		_candidate = "mod_%d" % _index
	map[_candidate] = 0.0
	NotifyAfterChange(key, attach)
	RefreshFloatRows(rowsBox, map, key, attach)


## 档位表：名字 -> {speed, pose}（移动模型的 tiers）。
func BuildTiers(spec: Dictionary, dict: Dictionary, attach: Callable) -> Control:
	var _key := str(spec.get("key", ""))
	if not (dict.get(_key) is Dictionary):
		dict[_key] = {}
	var _tiers: Dictionary = dict[_key]
	var _box := VBoxContainer.new()
	var _rowsBox := VBoxContainer.new()
	_box.add_child(_rowsBox)
	var _add := Button.new()
	_add.text = "添加档位"
	_add.pressed.connect(TiersAdd.bind(_rowsBox, _tiers, _key, attach))
	_box.add_child(_add)
	RefreshTierRows(_rowsBox, _tiers, _key, attach)
	return _box


func RefreshTierRows(rowsBox: Control, tiers: Dictionary, key: String, attach: Callable) -> void:
	for _child in rowsBox.get_children():
		rowsBox.remove_child(_child)
		_child.queue_free()
	for _tierKey in tiers.keys():
		var _tierName := str(_tierKey)
		var _entry: Dictionary = tiers[_tierKey] if tiers[_tierKey] is Dictionary else {}
		tiers[_tierKey] = _entry
		var _line := HBoxContainer.new()
		_line.add_theme_constant_override("separation", 4)
		var _nameEdit := LineEdit.new()
		_nameEdit.text = _tierName
		_nameEdit.custom_minimum_size = Vector2(90, 0)
		_nameEdit.text_submitted.connect(func(text: String) -> void:
			RenameTier(_nameEdit, tiers, _tierName, rowsBox, key, attach))
		_nameEdit.focus_exited.connect(RenameTier.bind(_nameEdit, tiers, _tierName, rowsBox, key, attach))
		_line.add_child(_nameEdit)
		var _speed := SpinBox.new()
		_speed.min_value = 0
		_speed.max_value = 9999
		_speed.step = 1
		_speed.tooltip_text = "速度（像素/秒）"
		_speed.value = float(_entry.get("speed", 300.0))
		_speed.value_changed.connect(TierSetSpeed.bind(tiers, _tierName, _entry, key, attach))
		_line.add_child(_speed)
		var _pose := LineEdit.new()
		_pose.text = str(_entry.get("pose", "walk"))
		_pose.tooltip_text = "姿态标签"
		_pose.custom_minimum_size = Vector2(90, 0)
		_pose.text_changed.connect(TierSetPose.bind(tiers, _tierName, _entry, key, attach))
		_line.add_child(_pose)
		var _remove := Button.new()
		_remove.text = "×"
		_remove.pressed.connect(TiersRemove.bind(rowsBox, tiers, _tierName, key, attach))
		_line.add_child(_remove)
		rowsBox.add_child(_line)


func RenameTier(nameEdit: LineEdit, tiers: Dictionary, tierName: String, rowsBox: Control,
		key: String, attach: Callable) -> void:
	var _newKey := nameEdit.text.strip_edges()
	if _newKey.is_empty() or _newKey == tierName:
		return
	tiers[_newKey] = tiers.get(tierName, {})
	tiers.erase(tierName)
	NotifyAfterChange(key, attach)
	RefreshTierRows(rowsBox, tiers, key, attach)


func TierSetSpeed(value: float, tiers: Dictionary, tierName: String, Entry: Dictionary,
		key: String, attach: Callable) -> void:
	Entry["speed"] = value
	tiers[tierName] = Entry
	NotifyAfterChange(key, attach)


func TierSetPose(text: String, tiers: Dictionary, tierName: String, Entry: Dictionary,
		key: String, attach: Callable) -> void:
	Entry["pose"] = text
	tiers[tierName] = Entry
	NotifyAfterChange(key, attach)


func TiersRemove(rowsBox: Control, tiers: Dictionary, tierName: String, key: String, attach: Callable) -> void:
	tiers.erase(tierName)
	NotifyAfterChange(key, attach)
	RefreshTierRows(rowsBox, tiers, key, attach)


func TiersAdd(rowsBox: Control, tiers: Dictionary, key: String, attach: Callable) -> void:
	var _index := 1
	var _candidate := "walk"
	while tiers.has(_candidate):
		_index += 1
		_candidate = "tier_%d" % _index
	tiers[_candidate] = {"speed": 300.0, "pose": "walk"}
	NotifyAfterChange(key, attach)
	RefreshTierRows(rowsBox, tiers, key, attach)


func NotifyAfterChange(key: String, attach: Callable) -> void:
	attach.call()
	if VisibilityDependsOn(specs, key):
		call_deferred("Rebuild")


func VisibilityDependsOn(specs: Array, key: String) -> bool:
	for _raw in specs:
		if not (_raw is Dictionary):
			continue
		var _spec: Dictionary = _raw
		var _condition: Variant = _spec.get("visibleIf", null)
		if _condition is Dictionary and str((_condition as Dictionary).get("key", "")) == key:
			return true
		if _condition is Array:
			for _rule in (_condition as Array):
				if _rule is Dictionary and str((_rule as Dictionary).get("key", "")) == key:
					return true
		var _fields: Variant = _spec.get("fields", [])
		if _fields is Array and VisibilityDependsOn(_fields, key):
			return true
	return false


func Visible(spec: Dictionary, dict: Dictionary) -> bool:
	var _condition: Variant = spec.get("visibleIf", null)
	if _condition == null:
		return true
	if _condition is Dictionary:
		return RuleOk(_condition, dict)
	if _condition is Array:
		for _rule in (_condition as Array):
			if _rule is Dictionary and not RuleOk(_rule, dict):
				return false
		return true
	return true


func RuleOk(rule: Dictionary, dict: Dictionary) -> bool:
	var _ruleKey := str(rule.get("key", ""))
	var _value: Variant = dict.get(_ruleKey, "")
	if rule.has("in") and rule["in"] is Array:
		return (rule["in"] as Array).has(_value)
	if bool(rule.get("notEmpty", false)):
		return not str(_value).strip_edges().is_empty()
	return true


func JoinList(value: Variant) -> String:
	if not (value is Array):
		return ""
	var _parts: Array = []
	for _item in (value as Array):
		_parts.append(str(_item))
	return ", ".join(_parts)


func SplitList(text: String) -> Array:
	var _result: Array = []
	for _raw in text.replace("，", ",").split(",", false):
		var _token := _raw.strip_edges()
		if not _token.is_empty():
			_result.append(_token)
	return _result


func CopyValue(value: Variant) -> Variant:
	if value is Dictionary:
		return (value as Dictionary).duplicate(true)
	if value is Array:
		return (value as Array).duplicate(true)
	return value
