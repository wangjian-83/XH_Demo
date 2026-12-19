@tool
extends VBoxContainer

## 结构化子表单编辑器. 支持单对象 struct 和对象列表两种模式.
## 子字段词表与顶层表单一致, 支持 string/int/float/bool/enum/ref/recipe 以及字符串列表, 浮点表, 档位表和嵌套结构.
## 显示条件按同一行或同一对象里的值判定; 未在字段表里声明的键原样保留, 不丢数据.

signal Changed(value: Variant)

# 节点选择弹窗脚本, 用于 ref 和 recipe 字段的引用选择
const QUESTTARGETPICKER := preload("res://Addons/DataEditor/QuestTargetPicker.gd")
# 数据模式脚本, 提供枚举选项的显示名和原始值转换
const SCHEMA := preload("res://Addons/DataEditor/DataSchema.gd")

# 编辑模式, list 为对象列表, single 为单个对象
var mode := "list"
# 当前层字段定义列表
var specs: Array = []
# 引用字段候选表, 按类型存放可选项
var candidates: Dictionary = {}
# 当前编辑的数据, 列表模式为数组, 单对象模式为字典
var value: Variant = null
# 列表模式下每条数据的显示名称
var itemLabel := "项"
# 是否使用紧凑单行布局显示列表项
var rowLayout := false


# 初始化编辑器, 保存字段定义和配置并规范化数据后重建界面
func Setup(value: Variant, specs: Array, options: Dictionary = {}) -> void:
	mode = str(options.get("mode", "list"))
	self.specs = (specs as Array).duplicate(true) if specs is Array else []
	candidates = options.get("candidates", {}) if options.get("candidates") is Dictionary else {}
	itemLabel = str(options.get("itemLabel", "项"))
	rowLayout = bool(options.get("rowLayout", false))
	self.value = Normal(value)
	Rebuild()


# 按当前模式把原始数据规范成可变副本
func Normal(value: Variant) -> Variant:
	if mode == "single":
		return (value as Dictionary).duplicate(true) if value is Dictionary else {}
	# 收集列表模式下的字典项
	var _rows: Array = []
	if value is Array:
		# 遍历原始数组, 只保留字典类型的项
		for _raw in (value as Array):
			if _raw is Dictionary:
				_rows.append((_raw as Dictionary).duplicate(true))
	return _rows


# 清空并重建整个编辑器界面
func Rebuild() -> void:
	# 逐个移除并释放旧子节点
	for _child in get_children():
		remove_child(_child)
		_child.queue_free()
	if mode == "single":
		BindFields(self, value as Dictionary, specs, EmitRoot)
		return
	# 当前列表数据
	var _rows: Array = value as Array
	# 按行号生成每条数据的编辑卡片或紧凑行
	for _index in range(_rows.size()):
		BuildRowCard(_index)
	# 底部添加按钮
	var _add := Button.new()
	_add.text = "添加%s" % itemLabel
	_add.pressed.connect(AddRow)
	add_child(_add)


# 为列表中的一条数据构建卡片, 紧凑模式下改用单行布局
func BuildRowCard(index: int) -> void:
	if rowLayout:
		BuildRowLine(index)
		return
	# 当前列表数据
	var _rows: Array = value as Array
	# 当前索引对应的数据字典
	var _row: Dictionary = _rows[index]
	# 卡片根容器
	var _card := VBoxContainer.new()
	_card.add_theme_constant_override("separation", 4)
	# 卡片顶部标题栏
	var _head := HBoxContainer.new()
	_head.add_theme_constant_override("separation", 6)
	# 标题标签, 显示名称和序号
	var _title := Label.new()
	_title.text = "%s %d" % [itemLabel, index + 1]
	_title.add_theme_font_size_override("font_size", 12)
	_title.add_theme_color_override("font_color", Color(0.85, 0.75, 0.45))
	_head.add_child(_title)
	# 占位控件, 把删除按钮推到右侧
	var _grow := Control.new()
	_grow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_head.add_child(_grow)
	# 删除本条数据的按钮
	var _remove := Button.new()
	_remove.text = "×"
	_remove.tooltip_text = "删除这一条"
	_remove.pressed.connect(RemoveRow.bind(index))
	_head.add_child(_remove)
	_card.add_child(_head)
	# 字段区域容器
	var _body := VBoxContainer.new()
	_body.add_theme_constant_override("separation", 2)
	_card.add_child(_body)
	BindFields(_body, _row, specs, EmitRoot)
	# 卡片底部分隔线
	var _sep := HSeparator.new()
	_card.add_child(_sep)
	add_child(_card)


## 紧凑行. 全部字段和删除按钮排在同一行, 不再显示标题.
func BuildRowLine(index: int) -> void:
	# 当前列表数据
	var _rows: Array = value as Array
	# 当前索引对应的数据字典
	var _row: Dictionary = _rows[index]
	# 紧凑行容器
	var _line := HBoxContainer.new()
	_line.add_theme_constant_override("separation", 6)
	BindInlineRow(_line, _row, specs, EmitRoot)
	# 删除本条数据的按钮
	var _remove := Button.new()
	_remove.text = "×"
	_remove.tooltip_text = "删除这一条"
	_remove.pressed.connect(RemoveRow.bind(index))
	_line.add_child(_remove)
	add_child(_line)


# 把一行字段按字段表横向绑定到容器, 用于紧凑行布局
func BindInlineRow(container: HBoxContainer, dict: Dictionary, specs: Array, attach: Callable) -> void:
	# 遍历字段定义
	for _rawSpec in specs:
		if not (_rawSpec is Dictionary):
			continue
		# 当前字段定义字典
		var _spec: Dictionary = _rawSpec
		if not Visible(_spec, dict):
			continue
		# 当前字段的键名
		var _key := str(_spec.get("key", ""))
		# 字段名标签
		var _label := Label.new()
		_label.text = str(_spec.get("label", _key))
		_label.custom_minimum_size = Vector2(44, 0)
		_label.add_theme_font_size_override("font_size", 11)
		_label.tooltip_text = str(_spec.get("hint", ""))
		container.add_child(_label)
		# 根据字段类型创建对应控件
		var _control := BuildControl(_spec, dict, attach)
		if _control != null:
			_control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			container.add_child(_control)


# 新增一条空白数据并刷新界面
func AddRow() -> void:
	# 新数据字典, 先填入各字段默认值
	var _row: Dictionary = {}
	# 遍历字段定义, 复制默认值
	for _spec in specs:
		if _spec is Dictionary and (_spec as Dictionary).has("default"):
			_row[str((_spec as Dictionary).get("key", ""))] = CopyValue((_spec as Dictionary)["default"])
	(value as Array).append(_row)
	Changed.emit(value)
	Rebuild()


# 删除指定索引的数据行
func RemoveRow(index: int) -> void:
	if index < 0 or index >= (value as Array).size():
		return
	(value as Array).remove_at(index)
	Changed.emit(value)
	Rebuild()


# 向外广播当前数据已变更
func EmitRoot() -> void:
	Changed.emit(value)


## 在容器里按字段表铺一行行 小标签 加 控件. attach 是改动后把这一层写回上层并广播的回调.
## inline 为 true 的字段不给新行, 跟上一个字段并排(如价格和货币).
func BindFields(container: Control, dict: Dictionary, specs: Array, attach: Callable) -> void:
	# 上一个字段所在的行容器, 供并排字段复用
	var _lastLine: HFlowContainer = null
	# 遍历字段定义
	for _rawSpec in specs:
		if not (_rawSpec is Dictionary):
			continue
		# 当前字段定义字典
		var _spec: Dictionary = _rawSpec
		if not Visible(_spec, dict):
			continue
		# 字段类型
		var _type := str(_spec.get("type", ""))
		# 字段键名
		var _key := str(_spec.get("key", ""))
		if _type == "struct":
			_lastLine = null
			# 嵌套结构的标题标签
			var _caption := Label.new()
			_caption.text = str(_spec.get("label", _key))
			_caption.add_theme_font_size_override("font_size", 12)
			_caption.add_theme_color_override("font_color", Color(0.7, 0.75, 0.85))
			container.add_child(_caption)
			# 嵌套结构的子字典, 不存在时新建空字典
			var _child: Dictionary = dict.get(_key, {}) if dict.get(_key, {}) is Dictionary else {}
			# 嵌套字段的容器
			var _box := VBoxContainer.new()
			_box.add_theme_constant_override("separation", 2)
			container.add_child(_box)
			# 嵌套层的写回回调, 把子字典挂回父字典再广播
			var _nestedAttach := func() -> void:
				dict[_key] = _child
				attach.call()
			BindFields(_box, _child, _spec.get("fields", []) if _spec.get("fields") is Array else [],
				_nestedAttach)
			continue
		# 是否与上一个字段并排显示
		var _inline := bool(_spec.get("inline", false))
		# 当前字段使用的行容器
		var _line: HFlowContainer = _lastLine if _inline else null
		if _line == null:
			_line = HFlowContainer.new()
			_line.add_theme_constant_override("h_separation", 6)
			_line.add_theme_constant_override("v_separation", 2)
			container.add_child(_line)
		_lastLine = _line
		# 字段名标签
		var _label := Label.new()
		_label.text = str(_spec.get("label", _key))
		_label.custom_minimum_size = Vector2(44 if _inline else 96, 0)
		_label.add_theme_font_size_override("font_size", 11)
		_label.tooltip_text = str(_spec.get("hint", ""))
		_line.add_child(_label)
		# 根据字段类型创建对应控件
		var _control := BuildControl(_spec, dict, attach)
		if _control != null:
			if bool(_spec.get("compact", false)):
				_control.size_flags_horizontal = Control.SIZE_FILL
			else:
				_control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			if _inline and _spec.has("inlineMinWidth"):
				_control.custom_minimum_size.x = float(_spec.get("inlineMinWidth"))
			_line.add_child(_control)


# 根据字段类型创建对应编辑控件并绑定写回逻辑
func BuildControl(spec: Dictionary, dict: Dictionary, attach: Callable) -> Control:
	# 字段键名
	var _key := str(spec.get("key", ""))
	match str(spec.get("type", "")):
		"string", "text":
			# 单行文本输入框
			var _edit := LineEdit.new()
			_edit.text = str(dict.get(_key, spec.get("default", "")))
			_edit.text_changed.connect(func(text: String) -> void:
				dict[_key] = text
				NotifyAfterChange(_key, attach))
			return _edit
		"int", "float":
			# 是否为整数类型
			var _isInt := str(spec.get("type", "")) == "int"
			# 数值调节框
			var _spin := SpinBox.new()
			_spin.min_value = float(spec.get("min", -999999))
			_spin.max_value = float(spec.get("max", 999999))
			_spin.step = float(spec.get("step", 1.0 if _isInt else 0.01))
			_spin.value = float(dict.get(_key, spec.get("default", 0)))
			# 数值变动时写回字典并通知上层
			_spin.value_changed.connect(func(value: float) -> void:
				dict[_key] = int(round(value)) if _isInt else value
				NotifyAfterChange(_key, attach))
			return _spin
		"bool":
			# 布尔勾选框
			var _check := CheckBox.new()
			_check.button_pressed = bool(dict.get(_key, spec.get("default", false)))
			_check.toggled.connect(func(pressed: bool) -> void:
				dict[_key] = pressed
				NotifyAfterChange(_key, attach))
			return _check
		"enum":
			# 枚举下拉选择框
			var _picker := OptionButton.new()
			# 枚举选项数组
			var _options: Array = spec.get("options", []) if spec.get("options") is Array else []
			# 当前选中项索引
			var _selected := 0
			# 当前字段值
			var _current: Variant = dict.get(_key, spec.get("default", null))
			# 逐项填充下拉选项并定位当前值
			for _i in range(_options.size()):
				_picker.add_item(SCHEMA.OptionLabel(_options[_i]))
				_picker.set_item_metadata(_i, SCHEMA.OptionRawValue(_options[_i]))
				if _current != null and SCHEMA.OptionRawValue(_options[_i]) == _current:
					_selected = _i
			_picker.select(_selected)
			# 选中项变化时把原始值写回字典并通知上层
			_picker.item_selected.connect(func(index: int) -> void:
				dict[_key] = _picker.get_item_metadata(index)
				NotifyAfterChange(_key, attach))
			return _picker
		"ref", "recipe":
			# 引用目标类型
			var _target := str(spec.get("ref", ""))
			# 候选表查找键, recipe 类型固定查配方表
			var _lookup := "recipe" if str(spec.get("type", "")) == "recipe" else _target
			# 当前字段的可选候选列表
			var _candidates: Array = self.candidates.get(_lookup, []) if self.candidates.get(_lookup, []) is Array else []
			_candidates = (_candidates as Array).duplicate()
			if bool(spec.get("allowEmpty", true)):
				_candidates.push_front({"key": "", "id": "", "tag": "", "label": "（空）", "row": {}})
			# 引用选择器控件
			var _pick := QUESTTARGETPICKER.new()
			_pick.Setup(_candidates, str(dict.get(_key, "")))
			_pick.Picked.connect(func(pickedKey: String) -> void:
				dict[_key] = pickedKey
				NotifyAfterChange(_key, attach))
			return _pick
		"stringList":
			# 字符串列表 -- 一行一条, 可下拉/引用/文本, 底部加一条
			return BuildStringList(spec, dict, attach)
		# 复杂类型转交专用构建函数, 未知类型返回空
		"floatMap":
			return BuildFloatMap(spec, dict, attach)
		"tiers":
			return BuildTiers(spec, dict, attach)
	return null


## 字符串列表. 一行一条, 可下拉/引用/文本, 底部加一条.
func BuildStringList(spec: Dictionary, dict: Dictionary, attach: Callable) -> Control:
	# 字段键名
	var _key := str(spec.get("key", ""))
	# 当前列表值
	var _list: Array = dict.get(_key, spec.get("default", [])) if dict.get(_key, spec.get("default", [])) is Array else []
	# 列表整体容器
	var _box := VBoxContainer.new()
	_box.add_theme_constant_override("separation", 2)
	# 行容器
	var _rowsBox := VBoxContainer.new()
	_box.add_child(_rowsBox)
	# 逐条生成列表行
	for _item in _list:
		StringListRow(_rowsBox, _list, _key, str(_item), spec, attach)
	# 添加一条按钮
	var _add := Button.new()
	_add.text = "添加一条"
	_add.pressed.connect(func() -> void:
		# 下拉型取第一个候选, 其余留空
		var _seed := ""
		var _options: Array = spec.get("options", []) if spec.get("options") is Array else []
		if not _options.is_empty():
			_seed = SCHEMA.OptionValue(_options[0])
		_list.append(_seed)
		NotifyAfterChange(_key, attach)
		Rebuild()
	)
	_box.add_child(_add)
	return _box


# 字符串列表的一条: 下拉/引用/文本 + 删除
func StringListRow(rowsBox: Control, list: Array, key: String, value: String,
		spec: Dictionary, attach: Callable) -> void:
	# 单行容器
	var _line := HBoxContainer.new()
	_line.add_theme_constant_override("separation", 4)
	rowsBox.add_child(_line)
	# 当前值在列表里的下标
	var _index := list.find(value)
	var _options: Array = spec.get("options", []) if spec.get("options") is Array else []
	if not _options.is_empty():
		# 枚举型下拉
		var _picker := OptionButton.new()
		_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for _option in _options:
			_picker.add_item(SCHEMA.OptionLabel(_option))
			_picker.set_item_metadata(_picker.item_count - 1, SCHEMA.OptionRawValue(_option))
		# 定位当前值, 表外旧值保留
		var _selected := -1
		for _i in range(_picker.item_count):
			if str(_picker.get_item_metadata(_i)) == value:
				_selected = _i
				break
		if _selected < 0 and not value.is_empty():
			_picker.add_item(value + "（不在选项里）")
			_picker.set_item_metadata(_picker.item_count - 1, value)
			_selected = _picker.item_count - 1
		if _picker.item_count > 0:
			_picker.select(maxi(_selected, 0))
		_picker.item_selected.connect(func(_i: int) -> void:
			if _index >= 0 and _index < list.size():
				list[_index] = str(_picker.get_item_metadata(_i))
				NotifyAfterChange(key, attach)
		)
		_line.add_child(_picker)
	elif not str(spec.get("ref", "")).is_empty():
		# 引用型下拉
		var _picker := QUESTTARGETPICKER.new()
		var _candidates: Array = self.candidates.get(str(spec.get("ref", "")), []) if self.candidates.get(str(spec.get("ref", "")), []) is Array else []
		_picker.Setup(_candidates, value)
		_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_picker.Picked.connect(func(pickedKey: String) -> void:
			if _index >= 0 and _index < list.size():
				list[_index] = pickedKey
				NotifyAfterChange(key, attach)
		)
		_line.add_child(_picker)
	else:
		# 纯文本输入框
		var _edit := LineEdit.new()
		_edit.text = value
		_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_edit.text_changed.connect(func(text: String) -> void:
			if _index >= 0 and _index < list.size():
				list[_index] = text.strip_edges()
				NotifyAfterChange(key, attach)
		)
		_line.add_child(_edit)
	# 删除该条
	var _remove := Button.new()
	_remove.text = "×"
	_remove.pressed.connect(func() -> void:
		if _index >= 0 and _index < list.size():
			list.remove_at(_index)
			NotifyAfterChange(key, attach)
			Rebuild()
	)
	_line.add_child(_remove)


## 单键浮点表. 每行一个键名加数值, 用于 buff 属性加成 mods.
func BuildFloatMap(spec: Dictionary, dict: Dictionary, attach: Callable) -> Control:
	# 字段键名
	var _key := str(spec.get("key", ""))
	if not (dict.get(_key) is Dictionary):
		dict[_key] = {}
	# 当前浮点表字典
	var _map: Dictionary = dict[_key]
	# 浮点表整体容器
	var _box := VBoxContainer.new()
	# 键值行容器
	var _rowsBox := VBoxContainer.new()
	_box.add_child(_rowsBox)
	# 添加属性按钮
	var _add := Button.new()
	_add.text = "添加属性"
	_add.pressed.connect(FloatMapAdd.bind(_rowsBox, _map, _key, attach, spec))
	_box.add_child(_add)
	RefreshFloatRows(_rowsBox, _map, _key, attach, spec)
	return _box


# 重建浮点表的键值行列表
func RefreshFloatRows(rowsBox: Control, map: Dictionary, key: String, attach: Callable,
		spec: Dictionary = {}) -> void:
	# 清空旧键值行
	for _child in rowsBox.get_children():
		rowsBox.remove_child(_child)
		_child.queue_free()
	# 遍历浮点表的每个键
	for _mapKey in map.keys():
		# 当前键的字符串形式
		var _entryKey := str(_mapKey)
		# 单行键值容器
		var _line := HBoxContainer.new()
		_line.add_theme_constant_override("separation", 4)
		# 键名 -- 配了 keys 用下拉, 否则退回可改名输入框
		var _keyOptions: Array = spec.get("keys", []) if spec.get("keys") is Array else []
		if not _keyOptions.is_empty():
			var _keyPicker := OptionButton.new()
			_keyPicker.custom_minimum_size = Vector2(140, 0)
			# 填入允许的键
			for _optKey in _keyOptions:
				_keyPicker.add_item(str(_optKey))
				_keyPicker.set_item_metadata(_keyPicker.item_count - 1, str(_optKey))
			# 定位当前键, 表外旧键追加保留
			var _foundIdx := -1
			for _i in range(_keyPicker.item_count):
				if str(_keyPicker.get_item_metadata(_i)) == _entryKey:
					_foundIdx = _i
					break
			if _foundIdx < 0:
				_keyPicker.add_item(_entryKey + "（不在列表）")
				_keyPicker.set_item_metadata(_keyPicker.item_count - 1, _entryKey)
				_foundIdx = _keyPicker.item_count - 1
			_keyPicker.select(_foundIdx)
			_keyPicker.item_selected.connect(func(index: int) -> void:
				# 选中的新键名
				var _newKey := str(_keyPicker.get_item_metadata(index))
				if _newKey == _entryKey:
					return
				if map.has(_newKey):
					# 键已存在, 回退到旧键
					for _j in range(_keyPicker.item_count):
						if str(_keyPicker.get_item_metadata(_j)) == _entryKey:
							_keyPicker.select(_j)
							break
					return
				map[_newKey] = map.get(_entryKey, 0.0)
				map.erase(_entryKey)
				NotifyAfterChange(key, attach)
				RefreshFloatRows(rowsBox, map, key, attach, spec)
			)
			_line.add_child(_keyPicker)
		else:
			var _nameEdit := LineEdit.new()
			_nameEdit.text = _entryKey
			_nameEdit.custom_minimum_size = Vector2(120, 0)
			_nameEdit.text_submitted.connect(func(text: String) -> void:
				RenameFloatKey(_nameEdit, map, _entryKey, rowsBox, key, attach))
			_nameEdit.focus_exited.connect(RenameFloatKey.bind(_nameEdit, map, _entryKey, rowsBox, key, attach))
			_line.add_child(_nameEdit)
		# 数值调节框
		var _valueSpin := SpinBox.new()
		_valueSpin.step = 0.01
		_valueSpin.min_value = -999999
		_valueSpin.max_value = 999999
		_valueSpin.value = float(map.get(_entryKey, 0.0))
		_valueSpin.value_changed.connect(FloatMapSet.bind(map, _entryKey, key, attach))
		_line.add_child(_valueSpin)
		# 删除该键的按钮
		var _remove := Button.new()
		_remove.text = "×"
		_remove.pressed.connect(FloatMapRemove.bind(rowsBox, map, _entryKey, key, attach, spec))
		_line.add_child(_remove)
		rowsBox.add_child(_line)


# 重命名浮点表的键, 空名或同名时忽略
func RenameFloatKey(nameEdit: LineEdit, map: Dictionary, entryKey: String, rowsBox: Control,
		key: String, attach: Callable) -> void:
	# 去掉首尾空白后的新键名
	var _newKey := nameEdit.text.strip_edges()
	if _newKey.is_empty() or _newKey == entryKey:
		return
	map[_newKey] = map.get(entryKey, 0.0)
	map.erase(entryKey)
	NotifyAfterChange(key, attach)
	RefreshFloatRows(rowsBox, map, key, attach)


# 更新浮点表中某个键的数值
func FloatMapSet(value: float, map: Dictionary, entryKey: String, key: String, attach: Callable) -> void:
	map[entryKey] = value
	NotifyAfterChange(key, attach)


# 删除浮点表中的某个键并刷新
func FloatMapRemove(rowsBox: Control, map: Dictionary, entryKey: String, key: String, attach: Callable,
		spec: Dictionary = {}) -> void:
	map.erase(entryKey)
	NotifyAfterChange(key, attach)
	RefreshFloatRows(rowsBox, map, key, attach, spec)


# 新增一个不重复的默认键并刷新
func FloatMapAdd(rowsBox: Control, map: Dictionary, key: String, attach: Callable,
		spec: Dictionary = {}) -> void:
	# 配了 keys 时优先用第一个未占用的键
	var _keyOptions: Array = spec.get("keys", []) if spec.get("keys") is Array else []
	var _candidate := ""
	for _optKey in _keyOptions:
		if not map.has(str(_optKey)):
			_candidate = str(_optKey)
			break
	# 没有可用候选时退回自动序号
	if _candidate.is_empty():
		var _index := 1
		_candidate = "mod"
		while map.has(_candidate):
			_index += 1
			_candidate = "mod_%d" % _index
	map[_candidate] = 0.0
	NotifyAfterChange(key, attach)
	RefreshFloatRows(rowsBox, map, key, attach, spec)


## 档位表. 名字对应 {speed, pose} 两项, 用于移动模型的 tiers.
func BuildTiers(spec: Dictionary, dict: Dictionary, attach: Callable) -> Control:
	# 字段键名
	var _key := str(spec.get("key", ""))
	if not (dict.get(_key) is Dictionary):
		dict[_key] = {}
	# 当前档位表字典
	var _tiers: Dictionary = dict[_key]
	# 档位表整体容器
	var _box := VBoxContainer.new()
	# 档位行容器
	var _rowsBox := VBoxContainer.new()
	_box.add_child(_rowsBox)
	# 添加档位按钮
	var _add := Button.new()
	_add.text = "添加档位"
	_add.pressed.connect(TiersAdd.bind(_rowsBox, _tiers, _key, attach))
	_box.add_child(_add)
	RefreshTierRows(_rowsBox, _tiers, _key, attach)
	return _box


# 重建档位表的各行
func RefreshTierRows(rowsBox: Control, tiers: Dictionary, key: String, attach: Callable) -> void:
	# 清空旧档位行
	for _child in rowsBox.get_children():
		rowsBox.remove_child(_child)
		_child.queue_free()
	# 遍历每个档位名
	for _tierKey in tiers.keys():
		# 当前档位名的字符串形式
		var _tierName := str(_tierKey)
		# 当前档位的属性字典
		var _entry: Dictionary = tiers[_tierKey] if tiers[_tierKey] is Dictionary else {}
		tiers[_tierKey] = _entry
		# 单行档位容器
		var _line := HBoxContainer.new()
		_line.add_theme_constant_override("separation", 4)
		# 档位名输入框
		var _nameEdit := LineEdit.new()
		_nameEdit.text = _tierName
		_nameEdit.custom_minimum_size = Vector2(90, 0)
		_nameEdit.text_submitted.connect(func(text: String) -> void:
			RenameTier(_nameEdit, tiers, _tierName, rowsBox, key, attach))
		_nameEdit.focus_exited.connect(RenameTier.bind(_nameEdit, tiers, _tierName, rowsBox, key, attach))
		_line.add_child(_nameEdit)
		# 速度调节框
		var _speed := SpinBox.new()
		_speed.min_value = 0
		_speed.max_value = 9999
		_speed.step = 1
		_speed.tooltip_text = "速度（像素/秒）"
		_speed.value = float(_entry.get("speed", 300.0))
		_speed.value_changed.connect(TierSetSpeed.bind(tiers, _tierName, _entry, key, attach))
		_line.add_child(_speed)
		# 姿态标签输入框
		var _pose := LineEdit.new()
		_pose.text = str(_entry.get("pose", "walk"))
		_pose.tooltip_text = "姿态标签"
		_pose.custom_minimum_size = Vector2(90, 0)
		_pose.text_changed.connect(TierSetPose.bind(tiers, _tierName, _entry, key, attach))
		_line.add_child(_pose)
		# 删除该档位的按钮
		var _remove := Button.new()
		_remove.text = "×"
		_remove.pressed.connect(TiersRemove.bind(rowsBox, tiers, _tierName, key, attach))
		_line.add_child(_remove)
		rowsBox.add_child(_line)


# 重命名档位, 空名或同名时忽略
func RenameTier(nameEdit: LineEdit, tiers: Dictionary, tierName: String, rowsBox: Control,
		key: String, attach: Callable) -> void:
	# 去掉首尾空白后的新档位名
	var _newKey := nameEdit.text.strip_edges()
	if _newKey.is_empty() or _newKey == tierName:
		return
	tiers[_newKey] = tiers.get(tierName, {})
	tiers.erase(tierName)
	NotifyAfterChange(key, attach)
	RefreshTierRows(rowsBox, tiers, key, attach)


# 更新指定档位的速度
func TierSetSpeed(value: float, tiers: Dictionary, tierName: String, Entry: Dictionary,
		key: String, attach: Callable) -> void:
	Entry["speed"] = value
	tiers[tierName] = Entry
	NotifyAfterChange(key, attach)


# 更新指定档位的姿态标签
func TierSetPose(text: String, tiers: Dictionary, tierName: String, Entry: Dictionary,
		key: String, attach: Callable) -> void:
	Entry["pose"] = text
	tiers[tierName] = Entry
	NotifyAfterChange(key, attach)


# 删除指定档位并刷新
func TiersRemove(rowsBox: Control, tiers: Dictionary, tierName: String, key: String, attach: Callable) -> void:
	tiers.erase(tierName)
	NotifyAfterChange(key, attach)
	RefreshTierRows(rowsBox, tiers, key, attach)


# 新增一个不重复的默认档位并刷新
func TiersAdd(rowsBox: Control, tiers: Dictionary, key: String, attach: Callable) -> void:
	# 新档位名的序号
	var _index := 1
	# 候选档位名
	var _candidate := "walk"
	while tiers.has(_candidate):
		_index += 1
		_candidate = "tier_%d" % _index
	tiers[_candidate] = {"speed": 300.0, "pose": "walk"}
	NotifyAfterChange(key, attach)
	RefreshTierRows(rowsBox, tiers, key, attach)


# 字段改动后的统一处理, 写回数据并在可见性依赖时重建
func NotifyAfterChange(key: String, attach: Callable) -> void:
	attach.call()
	if VisibilityDependsOn(specs, key):
		call_deferred("Rebuild")


# 判断是否有字段的显示条件依赖指定键
func VisibilityDependsOn(specs: Array, key: String) -> bool:
	# 遍历字段定义
	for _raw in specs:
		if not (_raw is Dictionary):
			continue
		# 当前字段定义字典
		var _spec: Dictionary = _raw
		# 当前字段的显示条件
		var _condition: Variant = _spec.get("visibleIf", null)
		if _condition is Dictionary and str((_condition as Dictionary).get("key", "")) == key:
			return true
		if _condition is Array:
			# 遍历条件数组中的每条规则
			for _rule in (_condition as Array):
				if _rule is Dictionary and str((_rule as Dictionary).get("key", "")) == key:
					return true
		# 嵌套结构的子字段定义
		var _fields: Variant = _spec.get("fields", [])
		if _fields is Array and VisibilityDependsOn(_fields, key):
			return true
	return false


# 判断字段在当前数据下是否显示
func Visible(spec: Dictionary, dict: Dictionary) -> bool:
	# 字段的显示条件
	var _condition: Variant = spec.get("visibleIf", null)
	if _condition == null:
		return true
	if _condition is Dictionary:
		return RuleOk(_condition, dict)
	if _condition is Array:
		# 遍历条件数组, 任一规则不满足即隐藏
		for _rule in (_condition as Array):
			if _rule is Dictionary and not RuleOk(_rule, dict):
				return false
		return true
	return true


# 判断单条显示规则是否满足
func RuleOk(rule: Dictionary, dict: Dictionary) -> bool:
	# 规则检查的字段键名
	var _ruleKey := str(rule.get("key", ""))
	# 被检查字段的当前值
	var _value: Variant = dict.get(_ruleKey, "")
	if rule.has("in") and rule["in"] is Array:
		return (rule["in"] as Array).has(_value)
	if bool(rule.get("notEmpty", false)):
		return not str(_value).strip_edges().is_empty()
	return true


# 深拷贝值, 字典和数组复制副本, 其他值原样返回
func CopyValue(value: Variant) -> Variant:
	if value is Dictionary:
		return (value as Dictionary).duplicate(true)
	if value is Array:
		return (value as Array).duplicate(true)
	return value
