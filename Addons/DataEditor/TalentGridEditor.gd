@tool
extends VBoxContainer

## 天赋节点网格. 一行一个激活等级加 5 个节点格.
## 等级行不写死: 按数据里的等级升序排出, 网格下方的按钮可新增等级行.
## 点击节点格直接打开节点选择面板: 已填格换节点, 空格补节点, 面板首项可清空该格.
## 数据形状是数组, 每项包含 level 和 nodeIds 两个键, 只保存有节点的行.

signal Changed(value: Variant)

# 节点选择弹窗脚本, 用于挑选天赋节点
const QUESTTARGETPICKER := preload("res://Addons/DataEditor/QuestTargetPicker.gd")

# 每行最多可放的节点格数量
const SLOT_COUNT := 5

# 清空当前格选项的存储键
const CLEAR_KEY := ""
# 清空当前格选项的显示文字
const CLEAR_LABEL := "（清空此格）"

# 节点格背景色
const C_CELL := Color(0.13, 0.15, 0.19)
# 悬停节点格背景色
const C_HOVER := Color(0.19, 0.21, 0.26)
# 按下节点格背景色
const C_PRESSED := Color(0.36, 0.31, 0.15)
# 普通边框色
const C_BORDER := Color(0.28, 0.31, 0.36)
# 悬停与按下时的金色边框
const C_GOLD := Color(0.85, 0.75, 0.45)
# 普通文字颜色
const C_TEXT := Color(0.85, 0.87, 0.9)
# 空格占位文字颜色
const C_MUTED := Color(0.5, 0.53, 0.58)

# 当前编辑的天赋行数据数组
var value: Array = []
# 可选天赋节点候选列表
var candidates: Array = []

# 等级行容器
var rowsBox: VBoxContainer = null
# 网格下方的新增等级行按钮
var addRowButton: Button = null
# 已构建的行控件信息列表
var rows: Array = []
# 节点选择弹窗实例
var picker = null
# 等待接收选择结果的行索引
var pendingRow := -1
# 等待接收选择结果的格索引
var pendingSlot := -1


# 初始化编辑器, 保存候选节点后重建界面
func Setup(pvalue: Variant, pcandidates: Array) -> void:
	value = NormalizeValue(pvalue)
	candidates = (pcandidates as Array).duplicate() if pcandidates is Array else []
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
	rowsBox = null
	addRowButton = null
	picker = null
	pendingRow = -1
	pendingSlot = -1
	add_theme_constant_override("separation", 6)
	# 等级行容器, 新增行也加到这里
	rowsBox = VBoxContainer.new()
	rowsBox.add_theme_constant_override("separation", 3)
	rowsBox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(rowsBox)
	# 按等级整理好的行状态列表
	var _states := BuildRowStates()
	# 按下标逐行构建界面
	for _index in range(_states.size()):
		BuildRow(_index, _states[_index])
	# 网格下方的新增等级行按钮
	addRowButton = Button.new()
	addRowButton.text = "＋ 新增等级行"
	addRowButton.tooltip_text = "新增一行激活等级和天赋节点，等级和节点都可改"
	addRowButton.focus_mode = Control.FOCUS_NONE
	addRowButton.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	addRowButton.pressed.connect(OnAddRowPressed)
	add_child(addRowButton)
	BuildPicker()
	RefreshAll()


# 按数据里已有的等级升序整理每一行的初始状态
func BuildRowStates() -> Array:
	# 等级到节点编号数组的映射
	var _byLevel: Dictionary = {}
	# 遍历已有数据, 按等级收集节点编号
	for _row in value:
		_byLevel[int((_row as Dictionary).get("level", 1))] = ((_row as Dictionary).get("nodeIds", []) as Array).duplicate()
	# 已有等级升序排列
	var _keys: Array = _byLevel.keys()
	_keys.sort()
	# 最终的行状态数组
	var _states: Array = []
	for _key in _keys:
		_states.append({"level": int(_key), "nodeIds": _byLevel[_key]})
	return _states


# 构建单行控件, 含等级输入框和 5 个可点选的节点格
func BuildRow(index: int, state: Dictionary) -> void:
	# 行容器
	var _line := HBoxContainer.new()
	_line.add_theme_constant_override("separation", 4)
	rowsBox.add_child(_line)
	# 激活等级输入框
	var _levelEdit := LineEdit.new()
	_levelEdit.text = str(int(state.get("level", 1)))
	_levelEdit.custom_minimum_size = Vector2(46, 0)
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
	# 按固定数量创建节点格, 点格子直接打开节点选择面板
	for _slotIndex in range(SLOT_COUNT):
		# 当前节点格按钮
		var _slot := Button.new()
		_slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_slot.focus_mode = Control.FOCUS_NONE
		_slot.clip_text = true
		_slot.pressed.connect(OnSlotPressed.bind(index, _slotIndex))
		_line.add_child(_slot)
		_slots.append(_slot)
	# 删除整行按钮
	var _remove := Button.new()
	_remove.text = "×"
	_remove.tooltip_text = "删除该等级行"
	_remove.custom_minimum_size = Vector2(24, 0)
	_remove.focus_mode = Control.FOCUS_NONE
	_remove.pressed.connect(OnRemoveRowPressed.bind(index))
	_line.add_child(_remove)
	# 记录本行控件引用, 供刷新和事件处理使用
	rows.append({
		"level": int(state.get("level", 1)),
		"nodeIds": (state.get("nodeIds", []) as Array).duplicate(),
		"levelEdit": _levelEdit,
		"slots": _slots,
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


# 点击行尾 × 时删除整行等级和节点
func OnRemoveRowPressed(index: int) -> void:
	if index < 0 or index >= rows.size():
		return
	rows.remove_at(index)
	EmitValue()
	Rebuild()


# 点击网格下方按钮时新增一行空的等级行
func OnAddRowPressed() -> void:
	if rowsBox == null:
		return
	# 新行默认等级取现有最大等级加一
	var _maxLevel := 0
	for _row in rows:
		_maxLevel = maxi(_maxLevel, int((_row as Dictionary).get("level", 1)))
	# 新行下标
	var _index := rows.size()
	BuildRow(_index, {"level": _maxLevel + 1, "nodeIds": []})
	RefreshRow(_index)


# 点击节点格时按该格行列打开节点选择面板
func OnSlotPressed(index: int, slotIndex: int) -> void:
	if picker == null:
		return
	# 当前行的控件信息
	var _row: Dictionary = rows[index]
	# 当前行的节点编号数组
	var _ids: Array = _row.get("nodeIds", [])
	# 点已填格换该格节点, 点空格补到行尾
	var _targetSlot := mini(slotIndex, _ids.size())
	# 本行其它格已占用的节点编号, 不重复提供
	var _used: Array = []
	for _slotNumber in range(_ids.size()):
		if _slotNumber != _targetSlot:
			_used.append(str(_ids[_slotNumber]))
	# 本次弹窗的候选列表
	var _options: Array = []
	if _targetSlot < _ids.size():
		_options.append({"key": CLEAR_KEY, "id": "", "tag": "", "label": CLEAR_LABEL, "row": {}})
	for _candidate in candidates:
		if not (_candidate is Dictionary):
			continue
		# 候选节点的存储键
		var _candidateKey := str((_candidate as Dictionary).get("key", ""))
		if not _used.has(_candidateKey):
			_options.append(_candidate)
	pendingRow = index
	pendingSlot = _targetSlot
	picker.candidates = _options
	picker.current = str(_ids[_targetSlot]) if _targetSlot < _ids.size() else ""
	# 面板贴在被点击的节点格下方
	var _slot: Button = _row.get("slots")[slotIndex]
	picker.global_position = _slot.get_screen_position() + Vector2(0, _slot.size.y + 2)
	picker.Open()


# 选择节点后替换或追加到对应行并刷新
func OnNodePicked(pickedKey: String) -> void:
	# 记录选择前等待的行和格索引
	var _rowIndex := pendingRow
	var _slotIndex := pendingSlot
	pendingRow = -1
	pendingSlot = -1
	if _rowIndex < 0 or _rowIndex >= rows.size():
		return
	# 目标行的控件信息
	var _row: Dictionary = rows[_rowIndex]
	# 目标行的节点编号数组
	var _ids: Array = _row.get("nodeIds", [])
	# 目标格是否已有节点
	var _hasSlot := _slotIndex >= 0 and _slotIndex < _ids.size()
	# 选了清空项时移除该格节点
	if pickedKey.is_empty():
		if _hasSlot:
			_ids.remove_at(_slotIndex)
			EmitValue()
			RefreshRow(_rowIndex)
		return
	if _hasSlot:
		if str(_ids[_slotIndex]) == pickedKey:
			return
		_ids[_slotIndex] = pickedKey
	elif _ids.size() < SLOT_COUNT and not _ids.has(pickedKey):
		_ids.append(pickedKey)
	else:
		return
	EmitValue()
	RefreshRow(_rowIndex)


# 刷新所有行的显示状态
func RefreshAll() -> void:
	# 逐行刷新
	for _index in range(rows.size()):
		RefreshRow(_index)


# 刷新单行的节点格文字, 样式和提示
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
		# 该格已有节点时显示的节点名称
		var _label := NodeLabel(str(_ids[_slotIndex])) if _filled else ""
		_slot.disabled = false
		_slot.text = _label if _filled else "＋"
		_slot.tooltip_text = (_label + "\n点击更换节点，可选清空此格") if _filled else "点击选择天赋节点"
		ApplySlotStyle(_slot, _filled)


# 按已填或空格状态给节点格应用背景, 边框和文字颜色
func ApplySlotStyle(button: Button, filled: bool) -> void:
	button.add_theme_stylebox_override("normal", SlotStyle(C_CELL, C_BORDER))
	button.add_theme_stylebox_override("hover", SlotStyle(C_HOVER, C_GOLD))
	button.add_theme_stylebox_override("pressed", SlotStyle(C_PRESSED, C_GOLD))
	button.add_theme_stylebox_override("focus", SlotStyle(C_CELL, C_BORDER))
	button.add_theme_color_override("font_color", C_TEXT if filled else C_MUTED)
	button.add_theme_color_override("font_hover_color", C_TEXT if filled else C_GOLD)
	button.add_theme_color_override("font_pressed_color", C_GOLD)


# 生成指定背景和边框颜色的节点格样式盒
func SlotStyle(background: Color, border: Color) -> StyleBoxFlat:
	# 节点格样式盒
	var _style := StyleBoxFlat.new()
	_style.bg_color = background
	_style.border_color = border
	_style.set_border_width_all(1)
	_style.set_corner_radius_all(3)
	# 收窄左右内边距, 给 4 字节点名留出显示宽度
	_style.content_margin_left = 2.0
	_style.content_margin_right = 2.0
	return _style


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
