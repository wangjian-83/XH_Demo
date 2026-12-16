@tool
extends VBoxContainer

## 合成盒类型格编辑器 (替代裸 JSON) -- 列表形式逐格配置.
## 每格 -- 类型 (物品类别) 再选条件子类 (装备类型/材料类型/符文类型, 按类别出现)
## 另含品质要求 (0 表示不限) 与品质点数阈值. match 里的其他旧键原样保留, 只读展示.

signal Changed(Components: Array)

# 品质下拉选项, 每项为数值和中文标签.
const QUALITY_OPTIONS := [
	[0, "不限"], [1, "白"], [2, "绿"], [3, "蓝"],
	[4, "紫"], [5, "橙"], [6, "红"], [7, "金"],
]
# 物品类别到对应子类条件键的映射.
const SUBTYPE_KEYS := {
	"equipment": "equipType",
	"material": "materialType",
	"rune": "runeType",
}
# 子类条件键到中文标签的映射.
const SUBTYPE_LABELS := {
	"equipType": "装备类型",
	"materialType": "材料类型",
	"runeType": "符文类型",
}

# 当前编辑的类型格数组.
var components: Array = []
# 类别下拉候选, 每项为值和标签.
var categoryOptions: Array = []
# 各类别下的子类候选映射.
var subtypeOptions: Dictionary = {}
# 重建界面期间屏蔽变更信号.
var binding := false


# 从行数据初始化类型格并重建界面.
func Setup(row: Dictionary, categoryOptions: Array, subtypeOptions: Dictionary) -> void:
	self.categoryOptions = categoryOptions.duplicate(true)
	self.subtypeOptions = subtypeOptions.duplicate(true)
	# 读取行里的原始 components 字段.
	var _raw: Variant = row.get("components", [])
	components = (_raw as Array).duplicate(true) if _raw is Array else []
	Rebuild()


# 返回类型格数据的深拷贝.
func Components() -> Array:
	return components.duplicate(true)


# 追加一个默认类型格并通知外部.
func AddComponent() -> void:
	# 首个可用类别, 没有候选时退回 material.
	var _first := str((categoryOptions[0] as Array)[0]) if not categoryOptions.is_empty() else "material"
	components.append({"match": {"category": _first}, "threshold": 1, "qualityMin": 0})
	Rebuild()
	Emit()


# 删除指定序号的类型格并通知外部.
func RemoveComponent(index: int) -> void:
	if index < 0 or index >= components.size():
		return
	components.remove_at(index)
	Rebuild()
	Emit()


# 修改类型格的阈值或品质要求并通知外部.
func SetComponentValue(index: int, key: String, value: Variant) -> void:
	if index < 0 or index >= components.size():
		return
	# 取得要修改的类型格字典引用.
	var _entry: Dictionary = components[index]
	_entry[key] = value
	Emit()


# 修改类型格的 match 条件并重建界面.
func SetMatchValue(index: int, key: String, value: Variant) -> void:
	if index < 0 or index >= components.size():
		return
	# 取得要修改的类型格字典引用.
	var _entry: Dictionary = components[index]
	# 取出类型格里的 match 条件字典.
	var _matchDef: Dictionary = _entry.get("match", {}) if _entry.get("match") is Dictionary else {}
	if key == "category":
		_matchDef["category"] = value
		# 换类型时清掉上一类的子类键, 避免残留不匹配条件.
		for _subKey in SUBTYPE_KEYS.values():
			_matchDef.erase(_subKey)
	else:
		_matchDef[key] = value
	_entry["match"] = _matchDef
	Rebuild()
	Emit()


# 非重建状态下向外部发出变更信号.
func Emit() -> void:
	if binding:
		return
	Changed.emit(Components())


# 清空并重建所有类型格行和添加按钮.
func Rebuild() -> void:
	binding = true
	# 逐个移除并释放旧的子节点.
	for _child in get_children():
		remove_child(_child)
		_child.queue_free()
	# 按类型格数量逐行重建.
	for _index in range(components.size()):
		AddRow(_index)
	# 添加类型格的按钮.
	var _add := Button.new()
	_add.text = "添加类型格"
	_add.pressed.connect(AddComponent)
	add_child(_add)
	binding = false


# 为指定序号创建一行类型格编辑控件.
func AddRow(index: int) -> void:
	# 当前序号对应的类型格字典.
	var _entry: Dictionary = components[index]
	# 当前类型格的 match 条件字典.
	var _matchDef: Dictionary = _entry.get("match", {}) if _entry.get("match") is Dictionary else {}
	# 当前类型格选择的类别, 缺省为 material.
	var _category := str(_matchDef.get("category", "material"))

	# 类型格的主横排容器.
	var _line := HBoxContainer.new()
	_line.add_theme_constant_override("separation", 6)
	# 显示第几格的标题标签.
	var _caption := Label.new()
	_caption.text = "第 %d 格" % (index + 1)
	_caption.custom_minimum_size = Vector2(54, 0)
	_line.add_child(_caption)

	# 类别选项控件.
	var _categoryPick := OptionButton.new()
	FillOptions(_categoryPick, categoryOptions, _category)
	_categoryPick.item_selected.connect(func(picked: int) -> void:
		SetMatchValue(index, "category", str(categoryOptions[picked][0])))
	_line.add_child(_categoryPick)

	# 子类下拉 -- 只在对应类型出现.
	for _cat in SUBTYPE_KEYS:
		# 当前遍历类别对应的子类条件键.
		var _subKey := str(SUBTYPE_KEYS[_cat])
		# 当前类别可用的子类候选列表.
		var _options: Array = subtypeOptions.get(_cat, []) if subtypeOptions.get(_cat, []) is Array else []
		if _category != _cat or _options.is_empty():
			continue
		# 子类的选项控件.
		var _subPick := OptionButton.new()
		_subPick.tooltip_text = str(SUBTYPE_LABELS[_subKey])
		# 当前已选的子类值.
		var _current := str(_matchDef.get(_subKey, ""))
		FillOptions(_subPick, _options, _current)
		_subPick.item_selected.connect(func(picked: int) -> void:
			SetMatchValue(index, _subKey, str(_options[picked][0])))
		_line.add_child(_subPick)

	# 品质要求 -- 0 表示不限.
	var _qualityPick := OptionButton.new()
	_qualityPick.tooltip_text = "品质要求（放入物品的品质不低于该档）"
	FillOptions(_qualityPick, QUALITY_OPTIONS, str(int(_entry.get("qualityMin", 0))))
	_qualityPick.item_selected.connect(func(picked: int) -> void:
		SetComponentValue(index, "qualityMin", int(QUALITY_OPTIONS[picked][0])))
	_line.add_child(_qualityPick)

	# 阈值文字标签.
	var _thresholdLabel := Label.new()
	_thresholdLabel.text = "阈值"
	_line.add_child(_thresholdLabel)
	# 品质点数阈值的数值输入框.
	var _threshold := SpinBox.new()
	_threshold.min_value = 0
	_threshold.max_value = 99
	_threshold.step = 1
	_threshold.value = int(_entry.get("threshold", 0))
	_threshold.custom_minimum_size = Vector2(64, 0)
	_threshold.value_changed.connect(func(value: float) -> void:
		SetComponentValue(index, "threshold", int(value)))
	_line.add_child(_threshold)

	# 删除当前类型格的小按钮.
	var _remove := Button.new()
	_remove.text = "×"
	_remove.pressed.connect(RemoveComponent.bind(index))
	_line.add_child(_remove)

	# 单个类型格的纵向容器.
	var _box := VBoxContainer.new()
	_box.add_child(_line)
	# 旧的条件键 (slot/final/name/tag 等) 不在本控件里编辑, 原样保留并展示.
	var _extra: Array = []
	# 遍历 match 条件, 跳过类别和子类键, 收集其余旧条件.
	for _key in _matchDef.keys():
		if str(_key) == "category" or SUBTYPE_KEYS.values().has(str(_key)):
			continue
		_extra.append("%s=%s" % [str(_key), str(_matchDef[_key])])
	if not _extra.is_empty():
		# 展示保留旧条件的提示标签.
		var _note := Label.new()
		_note.text = "其他条件（保留）：" + " / ".join(_extra)
		_note.add_theme_font_size_override("font_size", 11)
		_note.add_theme_color_override("font_color", Color(0.6, 0.6, 0.6))
		_box.add_child(_note)
	add_child(_box)


# 用值和标签填充选项控件并选中当前值.
func FillOptions(pick: OptionButton, options: Array, current: String) -> void:
	# 逐项添加下拉选项.
	for _i in range(options.size()):
		# 当前选项的值和标签数组.
		var _opt: Array = options[_i]
		pick.add_item(str(_opt[1]))
		pick.set_item_metadata(_i, str(_opt[0]))
		if str(_opt[0]) == current:
			pick.select(_i)
