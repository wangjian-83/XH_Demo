@tool
extends VBoxContainer

## 采集资源产出列表编辑器 -- 物品, 出现概率, 数量模式, 最小/最大数量.

signal Changed(Outputs: Array)

# 通用带搜索和跳转的目标选择控件脚本.
const QUESTTARGETPICKER := preload("res://Addons/DataEditor/QuestTargetPicker.gd")

# 当前编辑的产出条目数组.
var outputs: Array = []
# 物品 id 候选列表.
var itemIds: Array = []
# 物品显示名候选列表, 与 itemIds 一一对应.
var itemLabels: Array = []
# 外部传入的完整候选数据, 为空时用物品 id 和显示名生成.
var candidates: Array = []
# 点击 "转到" 时调用的回调.
var jump: Callable = Callable()
## 行级默认产出模式 -- 条目没单独设 "固定/动态" 时用它.
var defaultMode := "fixed"


# 从行数据初始化产出列表并重建界面.
func Setup(row: Dictionary, itemIds: Array, itemLabels: Array, options: Dictionary = {}) -> void:
	self.itemIds = itemIds.duplicate()
	self.itemLabels = itemLabels.duplicate()
	candidates = (options.get("candidates", []) as Array).duplicate() if options.get("candidates") is Array else []
	jump = options.get("jump", Callable()) if options.get("jump") is Callable else Callable()
	defaultMode = str(row.get("mode", "fixed"))
	# 读取行里的原始 outputs 字段.
	var _raw: Variant = row.get("outputs", [])
	outputs = (_raw as Array).duplicate(true) if _raw is Array else []
	Rebuild()


# 返回当前产出条目数量.
func OutputCount() -> int:
	return outputs.size()


# 返回产出数据的深拷贝.
func Outputs() -> Array:
	return outputs.duplicate(true)


# 追加一条默认产出并通知外部.
func AddOutput() -> void:
	# 新条目默认选中第一个物品, 没有候选时为空.
	var _itemId := str(itemIds[0]) if not itemIds.is_empty() else ""
	# 新建产出的默认字段, 出现概率为 1 且数量固定为 1.
	var _output := {"item": _itemId, "mode": defaultMode, "chance": 1.0,
		"quantityMode": "fixed", "min": 1, "max": 1}
	outputs.append(_output)
	Rebuild()
	Changed.emit(Outputs())


# 修改指定产出条目的某个字段并通知外部.
func SetOutputValue(index: int, key: String, value: Variant) -> void:
	if index < 0 or index >= outputs.size():
		return
	# 取得要修改的产出字典引用.
	var _output: Dictionary = outputs[index]
	_output[key] = value
	if key == "min" and int(_output.get("min", 1)) > int(_output.get("max", 1)):
		_output["max"] = int(_output["min"])
	if key == "max" and int(_output.get("max", 1)) < int(_output.get("min", 1)):
		_output["min"] = int(_output["max"])
	Changed.emit(Outputs())


# 清空并重建全部产出行和添加按钮.
func Rebuild() -> void:
	# 逐个移除并释放旧的子节点.
	for _child in get_children():
		remove_child(_child)
		_child.queue_free()
	# 按产出数量逐行创建编辑控件.
	for _index in range(outputs.size()):
		AddOutputRow(_index)
	# 添加产出的按钮.
	var _add := Button.new()
	_add.text = "添加产出"
	_add.pressed.connect(AddOutput)
	add_child(_add)


# 为指定序号创建一行产出编辑控件.
func AddOutputRow(index: int) -> void:
	# 当前序号对应的产出字典.
	var _output: Dictionary = outputs[index]
	# 当前条目的产出模式, 缺省用行级默认模式.
	var _entryMode := str(_output.get("mode", defaultMode))
	# 删除当前条目的小按钮.
	var _remove := Button.new()
	_remove.text = "×"
	_remove.tooltip_text = "删除这项产出"
	_remove.pressed.connect(RemoveOutput.bind(index))
	# 顶部横排容器, 放物品选择, 模式选择和删除按钮.
	var _top := HBoxContainer.new()
	_top.add_theme_constant_override("separation", 4)
	_top.add_child(ItemPicker(index, _output))
	_top.add_child(ModePicker(index, _entryMode))
	_top.add_child(_remove)
	add_child(_top)
	# 第二行横排容器, 放几率, 数量模式和数量范围.
	var _row := HBoxContainer.new()
	_row.add_theme_constant_override("separation", 4)
	# 动态才出 "产出几率"; 固定直接必出.
	if _entryMode == "random":
		_row.add_child(Spin(index, "chance", float(_output.get("chance", 1.0)), 0.0, 1.0, 0.05))
	_row.add_child(QuantityMode(index, _output))
	_row.add_child(Spin(index, "min", int(_output.get("min", 1)), 1, 999, 1))
	_row.add_child(Spin(index, "max", int(_output.get("max", 1)), 1, 999, 1))
	add_child(_row)


## 物品下拉 -- 可输入 id / tag / 名称筛选; 带 "转到" 跳到物品表对应行.
func ItemPicker(index: int, output: Dictionary) -> Control:
	# 本次构建物品选择控件用的候选列表.
	var _candidates := self.candidates
	if _candidates.is_empty():
		# 用物品 id 和显示名组装候选数据.
		for _i in range(itemIds.size()):
			_candidates.append({"key": str(itemIds[_i]), "id": "", "tag": "",
				"label": str(itemLabels[_i]), "row": {}})
	# 实例化通用目标选择控件.
	var _picker := QUESTTARGETPICKER.new()
	# 设置控件名称, 候选数据和当前选中物品.
	_picker.name = "Item%d" % index
	_picker.Setup(_candidates, str(output.get("item", "")))
	_picker.Picked.connect(func(pickedKey: String) -> void:
		SetOutputValue(index, "item", pickedKey))
	# 开启跳转后把跳转请求转发给外部回调.
	if jump.is_valid():
		_picker.SetJumpEnabled(true)
		_picker.JumpRequested.connect(func(pickedKey: String) -> void:
			if not pickedKey.is_empty():
				jump.call(pickedKey))
	return _picker


## 单条产出模式 -- 固定表示必出; 动态按 "产出几率" 随机, 可能不产出.
func ModePicker(index: int, current: String) -> OptionButton:
	# 创建固定和动态两种产出模式的选项控件.
	var _picker := OptionButton.new()
	# 设置提示文字, 最小宽度和固定与动态两个选项.
	_picker.tooltip_text = "固定=必出；动态=按几率随机产出"
	_picker.custom_minimum_size = Vector2(72, 0)
	_picker.add_item("固定")
	_picker.set_item_metadata(0, "fixed")
	_picker.add_item("动态")
	_picker.set_item_metadata(1, "random")
	_picker.select(1 if current == "random" else 0)
	# 切换模式时写回并重建界面以显示或隐藏几率控件.
	_picker.item_selected.connect(func(itemIndex: int) -> void:
		SetOutputValue(index, "mode", str(_picker.get_item_metadata(itemIndex)))
		Rebuild()
	)
	return _picker


# 创建数量固定或随机的模式选项控件.
func QuantityMode(index: int, output: Dictionary) -> OptionButton:
	# 数量模式选项控件实例.
	var _picker := OptionButton.new()
	_picker.tooltip_text = "数量固定或随机"
	_picker.add_item("数量固定")
	_picker.set_item_metadata(0, "fixed")
	_picker.add_item("数量随机")
	_picker.set_item_metadata(1, "random")
	# 当前条目的数量模式, 缺省为固定.
	var _current := str(output.get("quantityMode", "fixed"))
	_picker.select(1 if _current == "random" else 0)
	_picker.item_selected.connect(func(itemIndex: int) -> void:
		SetOutputValue(index, "quantityMode", str(_picker.get_item_metadata(itemIndex)))
	)
	return _picker


# 创建可配置的数值输入框并绑定写回回调.
func Spin(index: int, key: String, value: float, minValue: float, maxValue: float, step: float) -> SpinBox:
	# 数值输入框实例.
	var _spin := SpinBox.new()
	# 配置数值范围, 步长, 初值和提示文字.
	_spin.min_value = minValue
	_spin.max_value = maxValue
	_spin.step = step
	_spin.value = value
	_spin.custom_minimum_size = Vector2(78, 0)
	_spin.tooltip_text = {"chance": "产出几率（动态条目生效）", "min": "最小数量", "max": "最大数量"}.get(key, key)
	# 数值变化时写回对应字段, 数量键取整.
	_spin.value_changed.connect(func(newValue: float) -> void:
		SetOutputValue(index, key, int(round(newValue)) if key in ["min", "max"] else newValue)
	)
	return _spin


# 删除指定序号的产出条目并通知外部.
func RemoveOutput(index: int) -> void:
	if index < 0 or index >= outputs.size():
		return
	outputs.remove_at(index)
	Rebuild()
	Changed.emit(Outputs())
