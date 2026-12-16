@tool
extends VBoxContainer

## 天赋节点网格. 一行一个激活等级, 5 个节点格, 以及添加和删除按钮.
## 数据形状是数组, 每项包含 level 和 nodeIds 两个键, 只保存有节点的行.

signal Changed(value: Variant)

# 节点选择弹窗脚本, 用于挑选天赋节点
const QUESTTARGETPICKER := preload("res://Addons/DataEditor/QuestTargetPicker.gd")

# 每行最多可放的节点格数量
const SLOT_COUNT := 5
# 未提供等级列表时使用的默认激活等级
const DEFAULT_LEVELS := [1, 4, 7, 10, 13, 16, 20, 24, 28, 30]

# 选中状态的金色
const C_GOLD := Color(0.85, 0.75, 0.45)
# 普通文字颜色
const C_TEXT := Color(0.85, 0.87, 0.9)
# 节点格背景色
const C_CELL := Color(0.13, 0.15, 0.19)
# 选中节点格背景色
const C_SELECTED := Color(0.36, 0.31, 0.15)
# 节点格边框色
const C_BORDER := Color(0.28, 0.31, 0.36)

# 当前编辑的天赋行数据数组
var value: Array = []
# 可选天赋节点候选列表
var candidates: Array = []
# 要显示的激活等级列表
var levels: Array = []

# 已构建的行控件信息列表
var rows: Array = []
# 当前选中节点所在行索引, 负数为未选中
var selectedRow := -1
# 当前选中节点所在格索引, 负数为未选中
var selectedSlot := -1
# 节点选择弹窗实例
var picker = null
# 等待接收选择结果的行索引
var pendingRow := -1


# 初始化编辑器, 保存候选节点和等级列表后重建界面
func Setup(pvalue: Variant, pcandidates: Array, plevels: Array) -> void:
	value = NormalizeValue(pvalue)
	candidates = (pcandidates as Array).duplicate() if pcandidates is Array else []
	levels = (plevels as Array).duplicate() if plevels is Array and not (plevels as Array).is_empty() else DEFAULT_LEVELS.duplicate()
	Rebuild()


# 把原始数据规范成只含 level 和 nodeIds 的行数组
func NormalizeValue(raw: Variant) -> Array:
	# 规范化后的结果数组
	var _out: Array = []
	if not (raw is Array):
		return _out
	# 遍历原始数组, 只处理字典项
	for _entry in (raw as Array):
		if not (_entry is Dictionary):
			continue
		# 当前原始行字典
		var _row: Dictionary = _entry
		# 收集当前行有效的节点编号
		var _ids: Array = []
		if _row.get("nodeIds") is Array:
			# 遍历节点编号, 去空白并限制数量
			for _id in (_row.get("nodeIds") as Array):
				# 去掉首尾空白的节点编号
				var _text := str(_id).strip_edges()
				if not _text.is_empty() and _ids.size() < SLOT_COUNT:
					_ids.append(_text)
		_out.append({"level": int(_row.get("level", 1)), "nodeIds": _ids})
	return _out


# 清空并重建整个天赋网格界面
func Rebuild() -> void:
	# 逐个移除并释放旧子节点
	for _child in get_children():
		remove_child(_child)
		_child.queue_free()
	rows.clear()
	selectedRow = -1
	selectedSlot = -1
	picker = null
	pendingRow = -1
	add_theme_constant_override("separation", 3)
	# 按等级整理好的行状态列表
	var _states := BuildRowStates()
	# 按下标逐行构建界面
	for _index in range(_states.size()):
		BuildRow(_index, _states[_index])
	BuildPicker()
	RefreshAll()


# 按等级列表和额外等级整理每一行的初始状态
func BuildRowStates() -> Array:
	# 等级到节点编号数组的映射
	var _byLevel: Dictionary = {}
	# 遍历已有数据, 按等级收集节点编号
	for _row in value:
		_byLevel[int((_row as Dictionary).get("level", 1))] = ((_row as Dictionary).get("nodeIds", []) as Array).duplicate()
	# 最终的行状态数组
	var _states: Array = []
	# 先按等级列表顺序生成行
	for _level in levels:
		# 当前等级的整数键
		var _key := int(_level)
		# 该等级对应的节点编号副本
		var _ids: Array = _byLevel.get(_key, [])
		_byLevel.erase(_key)
		_states.append({"level": _key, "nodeIds": _ids})
	# 追加不在等级列表里的额外等级行
	for _key in _byLevel.keys():
		_states.append({"level": int(_key), "nodeIds": _byLevel[_key]})
	return _states


# 构建单行控件, 含等级输入框, 节点格和添加删除按钮
func BuildRow(index: int, state: Dictionary) -> void:
	# 行容器
	var _line := HBoxContainer.new()
	_line.add_theme_constant_override("separation", 4)
	add_child(_line)
	# 激活等级输入框
	var _levelEdit := LineEdit.new()
	_levelEdit.text = str(int(state.get("level", 1)))
	_levelEdit.custom_minimum_size = Vector2(56, 0)
	_levelEdit.max_length = 3
	_levelEdit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_levelEdit.tooltip_text = "激活等级"
	_levelEdit.text_changed.connect(func(textValue: String) -> void:
		# 去掉首尾空白的输入文本
		var _text := textValue.strip_edges()
		if not _text.is_valid_int() or int(_text) < 1:
			return
		(rows[index] as Dictionary)["level"] = int(_text)
		EmitValue())
	_levelEdit.focus_exited.connect(func() -> void:
		_levelEdit.text = str(int((rows[index] as Dictionary).get("level", 1))))
	_line.add_child(_levelEdit)
	# 本行的节点格按钮数组
	var _slots: Array = []
	# 按固定数量创建节点格
	for _slotIndex in range(SLOT_COUNT):
		# 当前节点格按钮
		var _slot := Button.new()
		_slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_slot.focus_mode = Control.FOCUS_NONE
		_slot.clip_text = true
		_slot.pressed.connect(OnSlotPressed.bind(index, _slotIndex))
		_line.add_child(_slot)
		_slots.append(_slot)
	# 添加节点按钮
	var _add := Button.new()
	_add.text = "+"
	_add.tooltip_text = "添加天赋节点（每行最多 5 个）"
	_add.custom_minimum_size = Vector2(30, 0)
	_add.focus_mode = Control.FOCUS_NONE
	_add.pressed.connect(OnAddPressed.bind(index))
	_line.add_child(_add)
	# 删除选中节点按钮
	var _remove := Button.new()
	_remove.text = "X"
	_remove.tooltip_text = "删除选中的天赋节点"
	_remove.custom_minimum_size = Vector2(30, 0)
	_remove.focus_mode = Control.FOCUS_NONE
	_remove.pressed.connect(OnRemovePressed.bind(index))
	_line.add_child(_remove)
	# 记录本行控件引用, 供刷新和事件处理使用
	rows.append({
		"level": int(state.get("level", 1)),
		"nodeIds": (state.get("nodeIds", []) as Array).duplicate(),
		"levelEdit": _levelEdit,
		"slots": _slots,
		"add": _add,
		"remove": _remove,
	})


# 在隐藏容器里创建节点选择弹窗
func BuildPicker() -> void:
	# 弹窗占位容器, 不拦截鼠标
	var _holder := Control.new()
	_holder.custom_minimum_size = Vector2(0, 0)
	_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_holder)
	picker = QUESTTARGETPICKER.new()
	# 初始化弹窗为完全透明且不拦截鼠标, 只作为弹出选择层
	picker.Setup(candidates, "")
	picker.modulate = Color(1, 1, 1, 0)
	picker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picker.focus_mode = Control.FOCUS_NONE
	picker.Picked.connect(OnNodePicked)
	_holder.add_child(picker)


# 点击添加按钮时打开节点选择弹窗
func OnAddPressed(index: int) -> void:
	# 当前行控件信息
	var _row: Dictionary = rows[index]
	if (_row.get("nodeIds", []) as Array).size() >= SLOT_COUNT or picker == null:
		return
	# 当前行的添加按钮
	var _button: Button = _row.get("add")
	pendingRow = index
	picker.global_position = _button.get_screen_position() + Vector2(0, _button.size.y + 2)
	picker.Open()


# 选择节点后追加到对应行并刷新
func OnNodePicked(pickedKey: String) -> void:
	# 记录选择前等待的行索引
	var _rowIndex := pendingRow
	pendingRow = -1
	if _rowIndex < 0 or _rowIndex >= rows.size() or pickedKey.is_empty():
		return
	# 目标行的控件信息
	var _row: Dictionary = rows[_rowIndex]
	# 目标行的节点编号数组
	var _ids: Array = _row.get("nodeIds", [])
	if _ids.size() >= SLOT_COUNT or _ids.has(pickedKey):
		return
	_ids.append(pickedKey)
	EmitValue()
	RefreshRow(_rowIndex)


# 点击节点格时切换选中状态
func OnSlotPressed(rowIndex: int, slotIndex: int) -> void:
	# 当前行的控件信息
	var _row: Dictionary = rows[rowIndex]
	if slotIndex >= (_row.get("nodeIds", []) as Array).size():
		return
	selectedRow = rowIndex
	selectedSlot = slotIndex
	RefreshAll()


# 删除当前行选中的节点并刷新
func OnRemovePressed(rowIndex: int) -> void:
	if selectedRow != rowIndex or selectedSlot < 0:
		return
	# 当前行的控件信息
	var _row: Dictionary = rows[rowIndex]
	# 当前行的节点编号数组
	var _ids: Array = _row.get("nodeIds", [])
	if selectedSlot >= _ids.size():
		return
	_ids.remove_at(selectedSlot)
	selectedRow = -1
	selectedSlot = -1
	EmitValue()
	RefreshAll()


# 刷新所有行的显示状态
func RefreshAll() -> void:
	# 逐行刷新
	for _index in range(rows.size()):
		RefreshRow(_index)


# 刷新单行的节点格文字, 样式和按钮可用状态
func RefreshRow(index: int) -> void:
	if index < 0 or index >= rows.size():
		return
	# 当前行的控件信息
	var _row: Dictionary = rows[index]
	# 当前行的节点编号数组
	var _ids: Array = _row.get("nodeIds", [])
	# 当前行的节点格按钮数组
	var _slots: Array = _row.get("slots", [])
	# 逐个刷新节点格
	for _slotIndex in range(_slots.size()):
		# 当前节点格按钮
		var _slot: Button = _slots[_slotIndex]
		# 该格是否已有节点
		var _filled := _slotIndex < _ids.size()
		_slot.disabled = not _filled
		_slot.text = NodeLabel(str(_ids[_slotIndex])) if _filled else ""
		# 该格是否处于选中状态
		var _selected := _filled and selectedRow == index and selectedSlot == _slotIndex
		ApplySlotStyle(_slot, _selected)
	# 本行是否存在有效选中格
	var _hasSelection := selectedRow == index and selectedSlot >= 0 and selectedSlot < _ids.size()
	(_row.get("add") as Button).disabled = _ids.size() >= SLOT_COUNT
	(_row.get("remove") as Button).disabled = not _hasSelection


# 根据选中状态给节点格应用背景边框和文字颜色
func ApplySlotStyle(button: Button, selected: bool) -> void:
	# 节点格样式盒
	var _style := StyleBoxFlat.new()
	_style.bg_color = C_SELECTED if selected else C_CELL
	_style.border_color = C_GOLD if selected else C_BORDER
	_style.set_border_width_all(1)
	_style.set_corner_radius_all(3)
	# 四种状态统一使用同一套样式盒, 选中文字金色, 禁用文字透明
	button.add_theme_stylebox_override("normal", _style)
	button.add_theme_stylebox_override("disabled", _style)
	button.add_theme_stylebox_override("hover", _style)
	button.add_theme_stylebox_override("pressed", _style)
	button.add_theme_color_override("font_color", C_GOLD if selected else C_TEXT)
	button.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0))


# 按节点编号查找显示名称, 找不到时返回编号本身
func NodeLabel(nodeId: String) -> String:
	# 在候选列表中查找匹配项
	for _candidate in candidates:
		if _candidate is Dictionary and str((_candidate as Dictionary).get("key", "")) == nodeId:
			return str((_candidate as Dictionary).get("label", nodeId))
	return nodeId


# 汇总各行数据并广播变更, 空行不输出
func EmitValue() -> void:
	# 要输出的数据数组
	var _out: Array = []
	# 遍历每一行
	for _row in rows:
		# 当前行的节点编号数组
		var _ids: Array = (_row as Dictionary).get("nodeIds", [])
		if _ids.is_empty():
			continue
		_out.append({"level": int((_row as Dictionary).get("level", 1)), "nodeIds": _ids.duplicate()})
	value = _out.duplicate(true)
	Changed.emit(_out)
