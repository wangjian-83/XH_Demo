extends UIView

# 按键设置, 每个动作一行, 点槽位后按新键, Esc 取消监听 .
# 只写输入模块的键位表, 改完立即重放 InputMap .

# 输入模型 .
const INPUT_MODEL := preload("res://Assets/Scripts/Input/InputModel.gd")
# 输入管理器脚本 .
const INPUT_MGR_SCRIPT := preload("res://Assets/Scripts/Input/InputMgr.gd")
# 面板拖拽件 .
const PANEL_DRAG := preload("res://Assets/Scripts/UI/PanelDrag.gd")
# 改键监听单元 .
const KEYBIND_INPUT := preload("res://Assets/Scripts/UI/KeybindInput.gd")

# 居中容器 .
@onready var center: Control = $Center
# 面板框 .
@onready var panelFrame: PanelContainer = $Center/Panel
# 拖拽边条 .
@onready var dragStrips: Array = [%DragTop, %DragBottom, %DragLeft, %DragRight]
# 状态行 .
@onready var statusLabel: Label = %Status
# 重置按钮 .
@onready var resetButton: Button = %ResetButton
# 关闭按钮 .
@onready var closeButton: Button = %CloseButton

# 动作到槽位按钮 .
var slots: Dictionary = {}
# 正在监听的动作 .
var listeningAction: StringName = &""
# 正在监听的槽位 .
var listeningSlot := -1
# 监听单元 .
var inputUnit: Node = null
# 拖拽件 .
var panelDrag = null


# 建槽位表与监听单元, 挂拖拽件 .
func OnOpen() -> void:
	slots = {
		INPUT_MODEL.ACTION_CANCEL: [%CancelKey],
		INPUT_MODEL.ACTION_MAP: [%MapKey],
		INPUT_MODEL.ACTION_CHARACTER: [%CharacterKey],
		INPUT_MODEL.ACTION_TEAM_EDIT: [%TeamKey],
		INPUT_MODEL.ACTION_INTERACT: [%InteractKey],
		INPUT_MODEL.ACTION_MOVE_RANGE: [%MoveRangeKey],
		INPUT_MODEL.ACTION_CONFIRM: [%ConfirmKey],
		INPUT_MODEL.ACTION_QUEST: [%QuestKey],
		INPUT_MODEL.ACTION_TALENT: [%TalentKey],
		INPUT_MODEL.ACTION_HEART_METHOD: [%HeartMethodKey],
		INPUT_MODEL.ACTION_MOVE_LEFT: [%MoveLeftKey0, %MoveLeftKey1],
		INPUT_MODEL.ACTION_MOVE_RIGHT: [%MoveRightKey0, %MoveRightKey1],
		INPUT_MODEL.ACTION_MOVE_UP: [%MoveUpKey0, %MoveUpKey1],
		INPUT_MODEL.ACTION_MOVE_DOWN: [%MoveDownKey0, %MoveDownKey1],
	}
	for _action in slots.keys():
		var _buttons: Array = slots[_action]
		for _i in range(_buttons.size()):
			(_buttons[_i] as Button).pressed.connect(OnSlotPressed.bind(_action, _i))
	resetButton.pressed.connect(OnResetPressed)
	closeButton.pressed.connect(Close)
	inputUnit = KEYBIND_INPUT.new()
	inputUnit.name = "KeybindInput"
	add_child(inputUnit)
	panelDrag = PANEL_DRAG.new()
	add_child(panelDrag)
	panelDrag.Setup(center, panelFrame, self, dragStrips)
	Refresh()
	if INPUT_MGR_SCRIPT.IsLive():
		statusLabel.text = ""
	else:
		statusLabel.text = "输入模块未装载，只能查看默认键位。"


# 是否正在监听 .
func IsListening() -> bool:
	return listeningAction != &""


# 点槽位开始监听 .
func OnSlotPressed(action: StringName, slot: int) -> void:
	if not INPUT_MGR_SCRIPT.IsLive():
		return
	listeningAction = action
	listeningSlot = slot
	statusLabel.text = "按下新按键…（Esc 取消）"
	Refresh()


# 监听单元送键进来, Esc 取消, 修饰键不绑, 其余立即写入 .
func CaptureKey(key: InputEventKey) -> bool:
	if listeningAction == &"":
		return false
	var _code := key.physical_keycode
	if _code == 0:
		_code = key.keycode
	if _code == KEY_ESCAPE and listeningAction != INPUT_MODEL.ACTION_CANCEL:
		StopListening()
		Refresh()
		statusLabel.text = "已取消改键"
		return true
	if _code in [KEY_SHIFT, KEY_CTRL, KEY_ALT, KEY_META, KEY_CAPSLOCK, KEY_NUMLOCK]:
		return true
	if _code <= 0:
		return true
	var _action := listeningAction
	var _slot := listeningSlot
	var _removed: Array = []
	if INPUT_MGR_SCRIPT.IsLive():
		_removed = INPUT_MGR_SCRIPT.Instance.SetKey(_action, _slot, _code)
	StopListening()
	var _text := "「%s」已改为 %s" % [INPUT_MODEL.ActionLabel(_action), INPUT_MODEL.KeyLabel(_code)]
	if not _removed.is_empty():
		var _labels: Array = []
		for _other in _removed:
			_labels.append(INPUT_MODEL.ActionLabel(_other))
		_text += "；已从「%s」移除" % "、".join(_labels)
	statusLabel.text = _text
	Refresh()
	return true


# 恢复默认键位 .
func OnResetPressed() -> void:
	if INPUT_MGR_SCRIPT.IsLive():
		INPUT_MGR_SCRIPT.Instance.ResetBindings()
	StopListening()
	Refresh()
	statusLabel.text = "已恢复默认键位"


# 停止监听 .
func StopListening() -> void:
	listeningAction = &""
	listeningSlot = -1


# 刷新槽位按钮文字 .
func Refresh() -> void:
	for _action in slots.keys():
		var _buttons: Array = slots[_action]
		for _i in range(_buttons.size()):
			var _button := _buttons[_i] as Button
			if _action == listeningAction and _i == listeningSlot:
				_button.text = "按下新按键…"
			else:
				_button.text = KeyText(_action, _i)


# 取槽位按键显示文字 .
func KeyText(action: StringName, slot: int) -> String:
	if INPUT_MGR_SCRIPT.IsLive():
		return INPUT_MGR_SCRIPT.Instance.KeyText(action, slot)
	var _keys: Array = INPUT_MODEL.DEFAULT_KEYS.get(action, [])
	if slot >= 0 and slot < _keys.size():
		var _code := int(_keys[slot])
		return INPUT_MODEL.KeyLabel(_code) if _code > 0 else "未绑定"
	return "未绑定"


# 返回键先取消监听再关闭 .
func OnBack() -> bool:
	if IsListening():
		StopListening()
		Refresh()
		statusLabel.text = "已取消改键"
		return true
	Close()
	return true
