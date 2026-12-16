@tool
extends VBoxContainer

## 天赋节点网格：一行一个激活等级 + 5 个节点格 + 添加/删除按钮。
## 数据形状：[{ "level": 1, "nodeIds": ["n1", "n2"] }]，只保存有节点的行。

signal Changed(value: Variant)

const QUESTTARGETPICKER := preload("res://Addons/DataEditor/QuestTargetPicker.gd")

const SLOT_COUNT := 5
const DEFAULT_LEVELS := [1, 4, 7, 10, 13, 16, 20, 24, 28, 30]

const C_GOLD := Color(0.85, 0.75, 0.45)
const C_TEXT := Color(0.85, 0.87, 0.9)
const C_CELL := Color(0.13, 0.15, 0.19)
const C_SELECTED := Color(0.36, 0.31, 0.15)
const C_BORDER := Color(0.28, 0.31, 0.36)

var value: Array = []
var candidates: Array = []
var levels: Array = []

var rows: Array = []
var selectedRow := -1
var selectedSlot := -1
var picker = null
var pendingRow := -1


func Setup(pvalue: Variant, pcandidates: Array, plevels: Array) -> void:
	value = NormalizeValue(pvalue)
	candidates = (pcandidates as Array).duplicate() if pcandidates is Array else []
	levels = (plevels as Array).duplicate() if plevels is Array and not (plevels as Array).is_empty() else DEFAULT_LEVELS.duplicate()
	Rebuild()


func NormalizeValue(raw: Variant) -> Array:
	var _out: Array = []
	if not (raw is Array):
		return _out
	for _entry in (raw as Array):
		if not (_entry is Dictionary):
			continue
		var _row: Dictionary = _entry
		var _ids: Array = []
		if _row.get("nodeIds") is Array:
			for _id in (_row.get("nodeIds") as Array):
				var _text := str(_id).strip_edges()
				if not _text.is_empty() and _ids.size() < SLOT_COUNT:
					_ids.append(_text)
		_out.append({"level": int(_row.get("level", 1)), "nodeIds": _ids})
	return _out


func Rebuild() -> void:
	for _child in get_children():
		remove_child(_child)
		_child.queue_free()
	rows.clear()
	selectedRow = -1
	selectedSlot = -1
	picker = null
	pendingRow = -1
	add_theme_constant_override("separation", 3)
	var _states := BuildRowStates()
	for _index in range(_states.size()):
		BuildRow(_index, _states[_index])
	BuildPicker()
	RefreshAll()


func BuildRowStates() -> Array:
	var _byLevel: Dictionary = {}
	for _row in value:
		_byLevel[int((_row as Dictionary).get("level", 1))] = ((_row as Dictionary).get("nodeIds", []) as Array).duplicate()
	var _states: Array = []
	for _level in levels:
		var _key := int(_level)
		var _ids: Array = _byLevel.get(_key, [])
		_byLevel.erase(_key)
		_states.append({"level": _key, "nodeIds": _ids})
	for _key in _byLevel.keys():
		_states.append({"level": int(_key), "nodeIds": _byLevel[_key]})
	return _states


func BuildRow(index: int, state: Dictionary) -> void:
	var _line := HBoxContainer.new()
	_line.add_theme_constant_override("separation", 4)
	add_child(_line)
	var _levelEdit := LineEdit.new()
	_levelEdit.text = str(int(state.get("level", 1)))
	_levelEdit.custom_minimum_size = Vector2(56, 0)
	_levelEdit.max_length = 3
	_levelEdit.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_levelEdit.tooltip_text = "激活等级"
	_levelEdit.text_changed.connect(func(textValue: String) -> void:
		var _text := textValue.strip_edges()
		if not _text.is_valid_int() or int(_text) < 1:
			return
		(rows[index] as Dictionary)["level"] = int(_text)
		EmitValue())
	_levelEdit.focus_exited.connect(func() -> void:
		_levelEdit.text = str(int((rows[index] as Dictionary).get("level", 1))))
	_line.add_child(_levelEdit)
	var _slots: Array = []
	for _slotIndex in range(SLOT_COUNT):
		var _slot := Button.new()
		_slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_slot.focus_mode = Control.FOCUS_NONE
		_slot.clip_text = true
		_slot.pressed.connect(OnSlotPressed.bind(index, _slotIndex))
		_line.add_child(_slot)
		_slots.append(_slot)
	var _add := Button.new()
	_add.text = "+"
	_add.tooltip_text = "添加天赋节点（每行最多 5 个）"
	_add.custom_minimum_size = Vector2(30, 0)
	_add.focus_mode = Control.FOCUS_NONE
	_add.pressed.connect(OnAddPressed.bind(index))
	_line.add_child(_add)
	var _remove := Button.new()
	_remove.text = "X"
	_remove.tooltip_text = "删除选中的天赋节点"
	_remove.custom_minimum_size = Vector2(30, 0)
	_remove.focus_mode = Control.FOCUS_NONE
	_remove.pressed.connect(OnRemovePressed.bind(index))
	_line.add_child(_remove)
	rows.append({
		"level": int(state.get("level", 1)),
		"nodeIds": (state.get("nodeIds", []) as Array).duplicate(),
		"levelEdit": _levelEdit,
		"slots": _slots,
		"add": _add,
		"remove": _remove,
	})


func BuildPicker() -> void:
	var _holder := Control.new()
	_holder.custom_minimum_size = Vector2(0, 0)
	_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_holder)
	picker = QUESTTARGETPICKER.new()
	picker.Setup(candidates, "")
	picker.modulate = Color(1, 1, 1, 0)
	picker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picker.focus_mode = Control.FOCUS_NONE
	picker.Picked.connect(OnNodePicked)
	_holder.add_child(picker)


func OnAddPressed(index: int) -> void:
	var _row: Dictionary = rows[index]
	if (_row.get("nodeIds", []) as Array).size() >= SLOT_COUNT or picker == null:
		return
	var _button: Button = _row.get("add")
	pendingRow = index
	picker.global_position = _button.get_screen_position() + Vector2(0, _button.size.y + 2)
	picker.Open()


func OnNodePicked(pickedKey: String) -> void:
	var _rowIndex := pendingRow
	pendingRow = -1
	if _rowIndex < 0 or _rowIndex >= rows.size() or pickedKey.is_empty():
		return
	var _row: Dictionary = rows[_rowIndex]
	var _ids: Array = _row.get("nodeIds", [])
	if _ids.size() >= SLOT_COUNT or _ids.has(pickedKey):
		return
	_ids.append(pickedKey)
	EmitValue()
	RefreshRow(_rowIndex)


func OnSlotPressed(rowIndex: int, slotIndex: int) -> void:
	var _row: Dictionary = rows[rowIndex]
	if slotIndex >= (_row.get("nodeIds", []) as Array).size():
		return
	selectedRow = rowIndex
	selectedSlot = slotIndex
	RefreshAll()


func OnRemovePressed(rowIndex: int) -> void:
	if selectedRow != rowIndex or selectedSlot < 0:
		return
	var _row: Dictionary = rows[rowIndex]
	var _ids: Array = _row.get("nodeIds", [])
	if selectedSlot >= _ids.size():
		return
	_ids.remove_at(selectedSlot)
	selectedRow = -1
	selectedSlot = -1
	EmitValue()
	RefreshAll()


func RefreshAll() -> void:
	for _index in range(rows.size()):
		RefreshRow(_index)


func RefreshRow(index: int) -> void:
	if index < 0 or index >= rows.size():
		return
	var _row: Dictionary = rows[index]
	var _ids: Array = _row.get("nodeIds", [])
	var _slots: Array = _row.get("slots", [])
	for _slotIndex in range(_slots.size()):
		var _slot: Button = _slots[_slotIndex]
		var _filled := _slotIndex < _ids.size()
		_slot.disabled = not _filled
		_slot.text = NodeLabel(str(_ids[_slotIndex])) if _filled else ""
		var _selected := _filled and selectedRow == index and selectedSlot == _slotIndex
		ApplySlotStyle(_slot, _selected)
	var _hasSelection := selectedRow == index and selectedSlot >= 0 and selectedSlot < _ids.size()
	(_row.get("add") as Button).disabled = _ids.size() >= SLOT_COUNT
	(_row.get("remove") as Button).disabled = not _hasSelection


func ApplySlotStyle(button: Button, selected: bool) -> void:
	var _style := StyleBoxFlat.new()
	_style.bg_color = C_SELECTED if selected else C_CELL
	_style.border_color = C_GOLD if selected else C_BORDER
	_style.set_border_width_all(1)
	_style.set_corner_radius_all(3)
	button.add_theme_stylebox_override("normal", _style)
	button.add_theme_stylebox_override("disabled", _style)
	button.add_theme_stylebox_override("hover", _style)
	button.add_theme_stylebox_override("pressed", _style)
	button.add_theme_color_override("font_color", C_GOLD if selected else C_TEXT)
	button.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0))


func NodeLabel(nodeId: String) -> String:
	for _candidate in candidates:
		if _candidate is Dictionary and str((_candidate as Dictionary).get("key", "")) == nodeId:
			return str((_candidate as Dictionary).get("label", nodeId))
	return nodeId


func EmitValue() -> void:
	var _out: Array = []
	for _row in rows:
		var _ids: Array = (_row as Dictionary).get("nodeIds", [])
		if _ids.is_empty():
			continue
		_out.append({"level": int((_row as Dictionary).get("level", 1)), "nodeIds": _ids.duplicate()})
	value = _out.duplicate(true)
	Changed.emit(_out)
