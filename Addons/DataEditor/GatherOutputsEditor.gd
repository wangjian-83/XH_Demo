@tool
extends VBoxContainer

## 采集资源产出列表编辑器：物品、出现概率、数量模式、最小/最大数量。

signal Changed(Outputs: Array)

const QUESTTARGETPICKER := preload("res://Addons/DataEditor/QuestTargetPicker.gd")

var outputs: Array = []
var itemIds: Array = []
var itemLabels: Array = []
var candidates: Array = []
var jump: Callable = Callable()
## 行级默认产出模式：条目没单独设「固定/动态」时用它。
var defaultMode := "fixed"


func Setup(row: Dictionary, itemIds: Array, itemLabels: Array, options: Dictionary = {}) -> void:
	self.itemIds = itemIds.duplicate()
	self.itemLabels = itemLabels.duplicate()
	candidates = (options.get("candidates", []) as Array).duplicate() if options.get("candidates") is Array else []
	jump = options.get("jump", Callable()) if options.get("jump") is Callable else Callable()
	defaultMode = str(row.get("mode", "fixed"))
	var _raw: Variant = row.get("outputs", [])
	outputs = (_raw as Array).duplicate(true) if _raw is Array else []
	Rebuild()


func OutputCount() -> int:
	return outputs.size()


func Outputs() -> Array:
	return outputs.duplicate(true)


func AddOutput() -> void:
	var _itemId := str(itemIds[0]) if not itemIds.is_empty() else ""
	var _output := {"item": _itemId, "mode": defaultMode, "chance": 1.0,
		"quantityMode": "fixed", "min": 1, "max": 1}
	outputs.append(_output)
	Rebuild()
	Changed.emit(Outputs())


func SetOutputValue(index: int, key: String, value: Variant) -> void:
	if index < 0 or index >= outputs.size():
		return
	var _output: Dictionary = outputs[index]
	_output[key] = value
	if key == "min" and int(_output.get("min", 1)) > int(_output.get("max", 1)):
		_output["max"] = int(_output["min"])
	if key == "max" and int(_output.get("max", 1)) < int(_output.get("min", 1)):
		_output["min"] = int(_output["max"])
	Changed.emit(Outputs())


func Rebuild() -> void:
	for _child in get_children():
		remove_child(_child)
		_child.queue_free()
	for _index in range(outputs.size()):
		AddOutputRow(_index)
	var _add := Button.new()
	_add.text = "添加产出"
	_add.pressed.connect(AddOutput)
	add_child(_add)


func AddOutputRow(index: int) -> void:
	var _output: Dictionary = outputs[index]
	var _entryMode := str(_output.get("mode", defaultMode))
	var _remove := Button.new()
	_remove.text = "×"
	_remove.tooltip_text = "删除这项产出"
	_remove.pressed.connect(RemoveOutput.bind(index))
	var _top := HBoxContainer.new()
	_top.add_theme_constant_override("separation", 4)
	_top.add_child(ItemPicker(index, _output))
	_top.add_child(ModePicker(index, _entryMode))
	_top.add_child(_remove)
	add_child(_top)
	var _row := HBoxContainer.new()
	_row.add_theme_constant_override("separation", 4)
	# 动态才出「产出几率」；固定直接必出。
	if _entryMode == "random":
		_row.add_child(Spin(index, "chance", float(_output.get("chance", 1.0)), 0.0, 1.0, 0.05))
	_row.add_child(QuantityMode(index, _output))
	_row.add_child(Spin(index, "min", int(_output.get("min", 1)), 1, 999, 1))
	_row.add_child(Spin(index, "max", int(_output.get("max", 1)), 1, 999, 1))
	add_child(_row)


## 物品下拉：可输入 id / tag / 名称筛选；带「转到」跳到物品表对应行。
func ItemPicker(index: int, output: Dictionary) -> Control:
	var _candidates := self.candidates
	if _candidates.is_empty():
		for _i in range(itemIds.size()):
			_candidates.append({"key": str(itemIds[_i]), "id": "", "tag": "",
				"label": str(itemLabels[_i]), "row": {}})
	var _picker := QUESTTARGETPICKER.new()
	_picker.name = "Item%d" % index
	_picker.Setup(_candidates, str(output.get("item", "")))
	_picker.Picked.connect(func(pickedKey: String) -> void:
		SetOutputValue(index, "item", pickedKey))
	if jump.is_valid():
		_picker.SetJumpEnabled(true)
		_picker.JumpRequested.connect(func(pickedKey: String) -> void:
			if not pickedKey.is_empty():
				jump.call(pickedKey))
	return _picker


## 单条产出模式：固定=必出；动态=按「产出几率」随机，可能不产出。
func ModePicker(index: int, current: String) -> OptionButton:
	var _picker := OptionButton.new()
	_picker.tooltip_text = "固定=必出；动态=按几率随机产出"
	_picker.custom_minimum_size = Vector2(72, 0)
	_picker.add_item("固定")
	_picker.set_item_metadata(0, "fixed")
	_picker.add_item("动态")
	_picker.set_item_metadata(1, "random")
	_picker.select(1 if current == "random" else 0)
	_picker.item_selected.connect(func(itemIndex: int) -> void:
		SetOutputValue(index, "mode", str(_picker.get_item_metadata(itemIndex)))
		Rebuild()
	)
	return _picker


func QuantityMode(index: int, output: Dictionary) -> OptionButton:
	var _picker := OptionButton.new()
	_picker.tooltip_text = "数量固定或随机"
	_picker.add_item("数量固定")
	_picker.set_item_metadata(0, "fixed")
	_picker.add_item("数量随机")
	_picker.set_item_metadata(1, "random")
	var _current := str(output.get("quantityMode", "fixed"))
	_picker.select(1 if _current == "random" else 0)
	_picker.item_selected.connect(func(itemIndex: int) -> void:
		SetOutputValue(index, "quantityMode", str(_picker.get_item_metadata(itemIndex)))
	)
	return _picker


func Spin(index: int, key: String, value: float, minValue: float, maxValue: float, step: float) -> SpinBox:
	var _spin := SpinBox.new()
	_spin.min_value = minValue
	_spin.max_value = maxValue
	_spin.step = step
	_spin.value = value
	_spin.custom_minimum_size = Vector2(78, 0)
	_spin.tooltip_text = {"chance": "产出几率（动态条目生效）", "min": "最小数量", "max": "最大数量"}.get(key, key)
	_spin.value_changed.connect(func(newValue: float) -> void:
		SetOutputValue(index, key, int(round(newValue)) if key in ["min", "max"] else newValue)
	)
	return _spin


func RemoveOutput(index: int) -> void:
	if index < 0 or index >= outputs.size():
		return
	outputs.remove_at(index)
	Rebuild()
	Changed.emit(Outputs())
