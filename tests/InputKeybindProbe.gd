extends Node

## 改键链路探针：InputMap 默认键、运行中改键、冲突清理、A 双绑、存档、面板监听。

const INPUT_MODEL := preload("res://Assets/Scripts/Input/InputModel.gd")
const KEYBIND_SCENE := "res://Assets/Resources/UI/Views/KeybindView.tscn"

var passCount := 0
var fail := 0
var service = null
var view: Control = null


func _ready() -> void:
	call_deferred("Run")


func Run() -> void:
	var _path := "user://saves/inputKeybindSlot.json"
	if FileAccess.file_exists(_path):
		DirAccess.remove_absolute(_path)
	Kernel.Saves.SlotId = "inputKeybindSlot"
	Kernel.Saves.Data = Kernel.Saves.DefaultData()
	Kernel.Saves.MarkDirty()
	Kernel.Saves.Flush()
	Check(await Kernel.Boot(), "Kernel.boot")
	service = Kernel.GetService("input")
	Check(service != null, "input 服务存在")

	Check(KeycodeOf("gameMap") == KEY_M, "默认大地图 = M")
	Check(INPUT_MODEL.ActionOf(Key(KEY_M)) == INPUT_MODEL.ACTION_MAP, "M 走 InputMap 翻成 map")

	var _removed: Array = service.SetKey(INPUT_MODEL.ACTION_MAP, 0, KEY_Z)
	Check(_removed.is_empty(), "M 改 Z 没有冲突")
	Check(KeycodeOf("gameMap") == KEY_Z, "InputMap 立即更新为 Z")
	Check(INPUT_MODEL.ActionOf(Key(KEY_Z)) == INPUT_MODEL.ACTION_MAP, "Z 翻成 map")
	Check(INPUT_MODEL.ActionOf(Key(KEY_M)) == &"", "M 不再翻成 map")

	_removed = service.SetKey(INPUT_MODEL.ACTION_CHARACTER, 0, KEY_Z)
	Check(_removed.has(INPUT_MODEL.ACTION_MAP), "角色抢 Z：报告从大地图移除")
	Check(KeycodeOf("gameMap") == 0, "大地图 Z 被清空")
	Check(KeycodeOf("gameCharacter") == KEY_Z, "角色得到 Z")

	service.ResetBindings()
	Check(KeycodeOf("gameMap") == KEY_M and KeycodeOf("gameCharacter") == KEY_B, "恢复默认")

	Check(HasKey(INPUT_MODEL.ACTION_MOVE_RANGE, KEY_A), "移动范围默认 A")
	Check(HasKey(INPUT_MODEL.ACTION_MOVE_LEFT, KEY_A), "向左默认 A（允许双绑）")
	_removed = service.SetKey(INPUT_MODEL.ACTION_MAP, 0, KEY_A)
	Check(_removed.has(INPUT_MODEL.ACTION_MOVE_RANGE), "大地图抢 A：移动范围被移除")
	Check(_removed.has(INPUT_MODEL.ACTION_MOVE_LEFT), "大地图抢 A：向左被移除")
	Check(KeycodeOf("gameMap") == KEY_A, "大地图得到 A")
	service.ResetBindings()

	service.SetKey(INPUT_MODEL.ACTION_MAP, 0, KEY_Z)
	var _saved: Variant = Kernel.Saves.GetValue("settings/keybinds", {})
	var _savedMap := 0
	if _saved is Dictionary and (_saved as Dictionary).get("map", []) is Array:
		var _row: Array = (_saved as Dictionary)["map"]
		if not _row.is_empty():
			_savedMap = int(_row[0])
	Check(_savedMap == KEY_Z, "改键写进 settings/keybinds")
	var _bindingsScript := preload("res://Assets/Scripts/Input/InputBindings.gd")
	var _reloaded = _bindingsScript.new()
	_reloaded.Setup(Kernel.Saves)
	Check(_reloaded.KeyText(INPUT_MODEL.ACTION_MAP, 0) == "Z", "重新读存档键位")
	service.ResetBindings()

	view = (load(KEYBIND_SCENE) as PackedScene).instantiate() as Control
	get_tree().root.add_child(view)
	view.call("Open", {}, null)
	await WaitFrames(2)
	var _mapButton := view.find_child("MapKey", true, false) as Button
	Check(_mapButton != null, "按键面板有大地图槽位")

	view.call("OnSlotPressed", INPUT_MODEL.ACTION_MAP, 0)
	Check(bool(view.call("IsListening")), "点槽位进入监听")
	Input.parse_input_event(Key(KEY_Z))
	await WaitFrames(2)
	Check(not bool(view.call("IsListening")), "按键后退出监听")
	Check(KeycodeOf("gameMap") == KEY_Z, "面板改键写进 InputMap")
	Check(_mapButton.text == "Z", "槽位显示新键 Z")

	view.call("OnSlotPressed", INPUT_MODEL.ACTION_MAP, 0)
	await WaitFrames(1)
	Input.parse_input_event(Key(KEY_ESCAPE))
	await WaitFrames(2)
	Check(not bool(view.call("IsListening")), "监听中 Esc 取消")
	Check(KeycodeOf("gameMap") == KEY_Z, "取消后键位不变")

	var _resetButton := view.find_child("ResetButton", true, false) as Button
	_resetButton.pressed.emit()
	await WaitFrames(2)
	Check(KeycodeOf("gameMap") == KEY_M, "面板恢复默认")

	UIMgr.Instance.OpenPopup(&"settings")
	await WaitFrames(2)
	var _settingsView := get_tree().root.find_child("SettingsView", true, false)
	Check(_settingsView != null, "设置面板已打开")
	if _settingsView != null:
		var _keybindEntry := _settingsView.find_child("KeybindButton", true, false) as Button
		Check(_keybindEntry != null, "设置面板有按键设置入口")
		if _keybindEntry != null:
			_keybindEntry.pressed.emit()
			await WaitFrames(2)
			Check(UIMgr.Instance.IsViewOpen(&"keybind"), "入口打开按键设置")
	UIMgr.Instance.CloseAll()
	await WaitFrames(1)

	view.call("Close")
	service.ResetBindings()
	Finish()


func Key(code: int) -> InputEventKey:
	var _event := InputEventKey.new()
	_event.physical_keycode = code
	_event.keycode = code
	_event.pressed = true
	return _event


func KeycodeOf(actionName: String) -> int:
	if not InputMap.has_action(actionName):
		return 0
	var _events := InputMap.action_get_events(actionName)
	if _events.is_empty():
		return 0
	return int((_events[0] as InputEventKey).physical_keycode)


func HasKey(action: StringName, code: int) -> bool:
	return service.BindingKeys(action).has(code)


func WaitFrames(count: int) -> void:
	for _i in range(count):
		await get_tree().process_frame


func Check(ok: bool, text: String) -> void:
	if ok:
		passCount += 1
		print("  PASS " + text)
	else:
		fail += 1
		print("  FAIL " + text)


func Finish() -> void:
	print("")
	print("RESULT: %d passed, %d failed" % [passCount, fail])
	get_tree().quit(0 if fail == 0 else 1)
