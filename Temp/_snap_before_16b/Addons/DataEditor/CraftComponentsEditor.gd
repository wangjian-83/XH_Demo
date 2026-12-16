@tool
extends VBoxContainer

## 合成盒类型格编辑器（替代裸 JSON）：列表形式逐格配置。
## 每格：类型（物品类别）→ 条件子类（装备类型/材料类型/符文类型，按类型出现）
## + 品质要求（0=不限）+ 品质点数阈值。match 里的其他旧键原样保留、只读展示。

signal Changed(Components: Array)

const QUALITY_OPTIONS := [
	[0, "不限"], [1, "白"], [2, "绿"], [3, "蓝"],
	[4, "紫"], [5, "橙"], [6, "红"], [7, "金"],
]
const SUBTYPE_KEYS := {
	"equipment": "equipType",
	"material": "materialType",
	"rune": "runeType",
}
const SUBTYPE_LABELS := {
	"equipType": "装备类型",
	"materialType": "材料类型",
	"runeType": "符文类型",
}

var components: Array = []
var categoryOptions: Array = []
var subtypeOptions: Dictionary = {}
var binding := false


func Setup(row: Dictionary, categoryOptions: Array, subtypeOptions: Dictionary) -> void:
	self.categoryOptions = categoryOptions.duplicate(true)
	self.subtypeOptions = subtypeOptions.duplicate(true)
	var _raw: Variant = row.get("components", [])
	components = (_raw as Array).duplicate(true) if _raw is Array else []
	Rebuild()


func Components() -> Array:
	return components.duplicate(true)


func AddComponent() -> void:
	var _first := str((categoryOptions[0] as Array)[0]) if not categoryOptions.is_empty() else "material"
	components.append({"match": {"category": _first}, "threshold": 1, "qualityMin": 0})
	Rebuild()
	Emit()


func RemoveComponent(index: int) -> void:
	if index < 0 or index >= components.size():
		return
	components.remove_at(index)
	Rebuild()
	Emit()


func SetComponentValue(index: int, key: String, value: Variant) -> void:
	if index < 0 or index >= components.size():
		return
	var _entry: Dictionary = components[index]
	_entry[key] = value
	Emit()


func SetMatchValue(index: int, key: String, value: Variant) -> void:
	if index < 0 or index >= components.size():
		return
	var _entry: Dictionary = components[index]
	var _matchDef: Dictionary = _entry.get("match", {}) if _entry.get("match") is Dictionary else {}
	if key == "category":
		_matchDef["category"] = value
		# 换类型时清掉上一类的子类键，避免残留不匹配条件。
		for _subKey in SUBTYPE_KEYS.values():
			_matchDef.erase(_subKey)
	else:
		_matchDef[key] = value
	_entry["match"] = _matchDef
	Rebuild()
	Emit()


func Emit() -> void:
	if binding:
		return
	Changed.emit(Components())


func Rebuild() -> void:
	binding = true
	for _child in get_children():
		remove_child(_child)
		_child.queue_free()
	for _index in range(components.size()):
		AddRow(_index)
	var _add := Button.new()
	_add.text = "添加类型格"
	_add.pressed.connect(AddComponent)
	add_child(_add)
	binding = false


func AddRow(index: int) -> void:
	var _entry: Dictionary = components[index]
	var _matchDef: Dictionary = _entry.get("match", {}) if _entry.get("match") is Dictionary else {}
	var _category := str(_matchDef.get("category", "material"))

	var _line := HBoxContainer.new()
	_line.add_theme_constant_override("separation", 6)
	var _caption := Label.new()
	_caption.text = "第 %d 格" % (index + 1)
	_caption.custom_minimum_size = Vector2(54, 0)
	_line.add_child(_caption)

	var _categoryPick := OptionButton.new()
	FillOptions(_categoryPick, categoryOptions, _category)
	_categoryPick.item_selected.connect(func(picked: int) -> void:
		SetMatchValue(index, "category", str(categoryOptions[picked][0])))
	_line.add_child(_categoryPick)

	# 子类下拉：只在对应类型出现。
	for _cat in SUBTYPE_KEYS:
		var _subKey := str(SUBTYPE_KEYS[_cat])
		var _options: Array = subtypeOptions.get(_cat, []) if subtypeOptions.get(_cat, []) is Array else []
		if _category != _cat or _options.is_empty():
			continue
		var _subPick := OptionButton.new()
		_subPick.tooltip_text = str(SUBTYPE_LABELS[_subKey])
		var _current := str(_matchDef.get(_subKey, ""))
		FillOptions(_subPick, _options, _current)
		_subPick.item_selected.connect(func(picked: int) -> void:
			SetMatchValue(index, _subKey, str(_options[picked][0])))
		_line.add_child(_subPick)

	# 品质要求：0 = 不限。
	var _qualityPick := OptionButton.new()
	_qualityPick.tooltip_text = "品质要求（放入物品的品质不低于该档）"
	FillOptions(_qualityPick, QUALITY_OPTIONS, str(int(_entry.get("qualityMin", 0))))
	_qualityPick.item_selected.connect(func(picked: int) -> void:
		SetComponentValue(index, "qualityMin", int(QUALITY_OPTIONS[picked][0])))
	_line.add_child(_qualityPick)

	var _thresholdLabel := Label.new()
	_thresholdLabel.text = "阈值"
	_line.add_child(_thresholdLabel)
	var _threshold := SpinBox.new()
	_threshold.min_value = 0
	_threshold.max_value = 99
	_threshold.step = 1
	_threshold.value = int(_entry.get("threshold", 0))
	_threshold.custom_minimum_size = Vector2(64, 0)
	_threshold.value_changed.connect(func(value: float) -> void:
		SetComponentValue(index, "threshold", int(value)))
	_line.add_child(_threshold)

	var _remove := Button.new()
	_remove.text = "×"
	_remove.pressed.connect(RemoveComponent.bind(index))
	_line.add_child(_remove)

	var _box := VBoxContainer.new()
	_box.add_child(_line)
	# 旧的条件键（slot/final/name/tag/merge_key…）不在本控件里编辑，原样保留并展示。
	var _extra: Array = []
	for _key in _matchDef.keys():
		if str(_key) == "category" or SUBTYPE_KEYS.values().has(str(_key)):
			continue
		_extra.append("%s=%s" % [str(_key), str(_matchDef[_key])])
	if not _extra.is_empty():
		var _note := Label.new()
		_note.text = "其他条件（保留）：" + "、".join(_extra)
		_note.add_theme_font_size_override("font_size", 11)
		_note.add_theme_color_override("font_color", Color(0.6, 0.6, 0.6))
		_box.add_child(_note)
	add_child(_box)


func FillOptions(pick: OptionButton, options: Array, current: String) -> void:
	for _i in range(options.size()):
		var _opt: Array = options[_i]
		pick.add_item(str(_opt[1]))
		pick.set_item_metadata(_i, str(_opt[0]))
		if str(_opt[0]) == current:
			pick.select(_i)
